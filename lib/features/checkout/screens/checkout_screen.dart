import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../../core/analytics/pixel.dart';
import '../../../core/api/api_client.dart';
import '../../../core/models/package_model.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/flag_view.dart';

class CheckoutScreen extends StatefulWidget {
  final EsimPackage package;
  final String countryName;

  const CheckoutScreen({super.key, required this.package, required this.countryName});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _promoCtrl = TextEditingController();
  final _emailCtrl = TextEditingController(); // tamu (tanpa akun)
  final _waCtrl    = TextEditingController();
  bool _loading    = false;
  bool _applyingPromo = false;
  String? _error;
  String? _promoMessage;
  bool _promoValid = false;
  int _discount    = 0;

  // ── Varian yang dipilih user (null = default / paket utama) ──
  PackageVariant? _selectedVariant;

  final _idr = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);

  @override
  void initState() {
    super.initState();
    // Langsung set ke variant default jika ada
    if (widget.package.hasVariants) {
      _selectedVariant = widget.package.variants.firstWhere(
        (v) => v.isDefault,
        orElse: () => widget.package.variants.first,
      );
    }
    pixelTrack('InitiateCheckout', params: {
      'value': _finalPrice,
      'currency': 'IDR',
      'content_name': widget.countryName,
      'content_type': 'product',
    });
  }

  @override
  void dispose() {
    _promoCtrl.dispose();
    _emailCtrl.dispose();
    _waCtrl.dispose();
    super.dispose();
  }

  /// Paket efektif yang akan di-checkout (merge dengan varian jika ada)
  EsimPackage get _effectivePkg {
    if (_selectedVariant != null) {
      return widget.package.withVariant(_selectedVariant!);
    }
    return widget.package;
  }

  int get _finalPrice => (_effectivePkg.priceIdr - _discount).clamp(0, _effectivePkg.priceIdr);

  /// Data paket yang dikirim ke server (dipakai untuk cek kode promo dan membuat pembayaran).
  /// Harga TIDAK dikirim: server menghitung sendiri dari katalog.
  Map<String, dynamic> _itemPayload() {
    final pkg = _effectivePkg;
    return {
      'pid':                pkg.packageCode, // ID tersamar dari server (bukan kode supplier)
      'country':            pkg.locationCode,
      'data_gb':            pkg.dataGb,
      'duration_days':      pkg.durationDays,
      'country_name':       widget.countryName,
      'qty':                1,
      'support_topup_type': pkg.topup ? 2 : 0,
      // kirim info varian ke backend untuk logging
      if (_selectedVariant != null) ...{
        'variant_type':  widget.package.variantType,
        'variant_label': _selectedVariant!.label,
        'is_premium':    _selectedVariant!.isPremium,
      },
    };
  }

  /// Cek kode promo ke server. Nominal diskon ditentukan server, bukan aplikasi.
  Future<void> _applyPromo() async {
    final code = _promoCtrl.text.trim();
    if (code.isEmpty) return;
    setState(() { _applyingPromo = true; _promoMessage = null; });

    final user = context.read<AuthProvider>().user;
    Map<String, dynamic> res;
    try {
      res = await ApiClient.post('/promo/validate', {
        'code': code,
        'items': [_itemPayload()],
        'customer_email': user?.email ?? _emailCtrl.text.trim(),
        'customer_wa':    user?.wa ?? _waCtrl.text.trim(),
      }, auth: true);
    } catch (_) {
      res = {'ok': false, 'message': 'Kode promo belum bisa diperiksa. Coba lagi sebentar.'};
    }
    if (!mounted) return;

    final ok   = res['ok'] == true;
    final disc = ok ? ((res['discount_idr'] as num?)?.toInt() ?? 0) : 0;
    setState(() {
      _applyingPromo = false;
      _promoValid = ok && disc > 0;
      _discount = _promoValid ? disc : 0;
      _promoMessage = (res['message'] ?? res['error'] ?? (ok ? 'Kode promo diterapkan' : 'Kode promo tidak valid')).toString();
    });
  }

  Future<void> _checkout() async {
    final user = context.read<AuthProvider>().user;

    // Tamu: email + nomor WA wajib (untuk pengiriman eSIM)
    if (user == null) {
      final email = _emailCtrl.text.trim();
      final wa    = _waCtrl.text.replaceAll(RegExp(r'\D'), '');
      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
        setState(() => _error = 'Isi email dengan benar — eSIM dikirim ke email ini');
        return;
      }
      if (wa.length < 8 || wa.length > 15) {
        setState(() => _error = 'Isi nomor WhatsApp dengan benar');
        return;
      }
    }

    setState(() { _loading = true; _error = null; });

    final res = await ApiClient.post('/midtrans/snap-token', {
      'items': [_itemPayload()],
      'customer_name':  user?.name ?? '',
      'customer_email': user?.email ?? _emailCtrl.text.trim(),
      'customer_wa':    user?.wa ?? _waCtrl.text.trim(),
      'platform':       kIsWeb ? 'web' : 'app',
      if (_promoValid && _promoCtrl.text.isNotEmpty) 'promo_code': _promoCtrl.text.trim(),
    }, auth: true);

    if (!mounted) return;

    if (res['ok'] == true && res['snap_token'] != null) {
      final snapToken = res['snap_token'] as String;
      setState(() => _loading = false);
      if (kIsWeb) {
        // Web: buka halaman pembayaran Midtrans di tab yang sama; setelah bayar kembali ke /pesanan
        final redirect = res['redirect_url'] as String?;
        if (redirect == null) {
          setState(() => _error = 'Gagal membuka halaman pembayaran');
          return;
        }
        await launchUrl(Uri.parse(redirect), webOnlyWindowName: '_self');
        return;
      }
      _guestCart = res['cart_ref'] as String?;
      _guestKey  = res['access_key'] as String?;
      _openSnapPayment(snapToken);
    } else {
      setState(() {
        _loading = false;
        _error = res['error'] ?? 'Gagal membuat order';
      });
    }
  }

  String? _guestCart;
  String? _guestKey;

  // Tujuan setelah bayar: pengguna login -> eSIM saya; tamu -> halaman pesanan (pakai kunci akses)
  void _goAfterPay() {
    final loggedIn = context.read<AuthProvider>().user != null;
    if (loggedIn || _guestCart == null || _guestKey == null) {
      context.go('/my-esims');
    } else {
      context.go('/pesanan?c=$_guestCart&k=$_guestKey');
    }
  }

  void _openSnapPayment(String snapToken) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _SnapWebView(
          snapToken: snapToken,
          onSuccess: (orderRef) {
            Navigator.pop(context);
            _goAfterPay();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('✅ Pembayaran berhasil! eSIM sedang diproses'),
                backgroundColor: AppTheme.success,
              ),
            );
          },
          onPending: () {
            Navigator.pop(context);
            _goAfterPay();
          },
          onError: () {
            Navigator.pop(context);
            setState(() => _error = 'Pembayaran gagal atau dibatalkan');
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pkg = _effectivePkg;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text('Checkout'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0.5,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [

            // ── Paket card ──────────────────────────────────
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8, offset: const Offset(0, 2))],
              ),
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  // Flag
                  FlagView(_countryFlag(pkg.locationCode), size: 44),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.countryName,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${pkg.dataLabel} · ${pkg.durationLabel}',
                          style: TextStyle(color: Colors.grey[600], fontSize: 14),
                        ),
                        Text(
                          pkg.speed,
                          style: TextStyle(color: Colors.grey[500], fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    _idr.format(pkg.priceIdr),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.primary),
                  ),
                ],
              ),
            ),

            // ── Variant selection (tampil hanya jika ada varian) ──
            if (widget.package.hasVariants) ...[
              const SizedBox(height: 12),
              _buildVariantSelector(),
            ],

            const SizedBox(height: 12),

            // ── Data pembeli (tamu tanpa akun) ───────────────
            if (context.watch<AuthProvider>().user == null) ...[
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8, offset: const Offset(0, 2))],
                ),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Kirim eSIM ke', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 4),
                    const Text('Tanpa daftar akun. eSIM (QR) dikirim ke email ini setelah bayar.',
                        style: TextStyle(color: AppTheme.textGrey, fontSize: 12)),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder(), isDense: true),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _waCtrl,
                      keyboardType: TextInputType.phone,
                      autofillHints: const [AutofillHints.telephoneNumber],
                      decoration: const InputDecoration(labelText: 'Nomor WhatsApp', hintText: '08xxxxxxxxxx', border: OutlineInputBorder(), isDense: true),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // ── Promo code ──────────────────────────────────
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8, offset: const Offset(0, 2))],
                border: _promoValid
                    ? Border.all(color: AppTheme.success, width: 1.5)
                    : (_promoMessage != null && !_promoValid)
                        ? Border.all(color: AppTheme.danger, width: 1.5)
                        : null,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  Icon(Icons.local_offer_outlined, color: Colors.grey[500], size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _promoCtrl,
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(
                        hintText: 'Punya kode promo?',
                        hintStyle: TextStyle(color: Colors.grey[400]),
                        border: InputBorder.none,
                      ),
                      onChanged: (_) {
                        if (_promoMessage != null) {
                          setState(() { _promoMessage = null; _promoValid = false; _discount = 0; });
                        }
                      },
                    ),
                  ),
                  TextButton(
                    onPressed: _applyingPromo ? null : _applyPromo,
                    child: _applyingPromo
                        ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(
                            'Pakai',
                            style: TextStyle(
                              color: AppTheme.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ],
              ),
            ),
            if (_promoMessage != null) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  _promoMessage!,
                  style: TextStyle(
                    fontSize: 12,
                    color: _promoValid ? AppTheme.success : AppTheme.danger,
                  ),
                ),
              ),
            ],

            const SizedBox(height: 12),

            // ── Order summary ────────────────────────────────
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8, offset: const Offset(0, 2))],
              ),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Ringkasan Order',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: 14),
                  _summaryRow('Harga eSIM', _idr.format(pkg.priceIdr)),
                  if (_discount > 0) ...[
                    const SizedBox(height: 8),
                    _summaryRow('Diskon Promo', '- ${_idr.format(_discount)}', valueColor: AppTheme.success),
                  ],
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(height: 1),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Total', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      Text(
                        _idr.format(_finalPrice),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppTheme.primary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Pasang eSIM maksimal 30 hari setelah pembelian. Lewat dari itu, eSIM bisa kedaluwarsa dan tidak dapat dipasang lagi.',
                    style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600, height: 1.4),
                  ),
                ],
              ),
            ),

            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.danger.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.danger.withOpacity(0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: AppTheme.danger, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_error!, style: const TextStyle(color: AppTheme.danger, fontSize: 13))),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 24),

            // ── Pay button ───────────────────────────────────
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _loading ? null : _checkout,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: _loading
                    ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                    : const Text('Bayar Sekarang', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
              ),
            ),

            const SizedBox(height: 10),
            Center(
              child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Dengan membayar, kamu setuju dengan ', style: TextStyle(color: AppTheme.textGrey, fontSize: 11)),
                  _legalLink('Syarat & Refund', 'https://gohosim.com/syarat'),
                  const Text(' dan ', style: TextStyle(color: AppTheme.textGrey, fontSize: 11)),
                  _legalLink('Kebijakan Privasi', 'https://gohosim.com/privasi'),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const Center(
              child: Text(
                '🔒 Pembayaran aman via Midtrans\nTransfer Bank · QRIS · Virtual Account · GoPay',
                style: TextStyle(color: AppTheme.textGrey, fontSize: 11),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  // Helper: supplier color
  Color _variantSupplierColor(String supplier) {
    switch (supplier) {
      case 'ir': return const Color(0xFF7C3AED); // iRoamly = ungu
      case 'ec': return const Color(0xFF16A34A); // eSIMCard = hijau
      default:   return const Color(0xFF0EA5E9); // eSIM Access = biru
    }
  }

  String _variantSupplierLabel(String supplier) {
    switch (supplier) {
      case 'ir': return 'iRoamly';
      case 'ec': return 'eSIMCard';
      default:   return 'eSIM Access';
    }
  }

  // ── Widget selector varian ─────────────────────────────────────
  Widget _buildVariantSelector() {
    final vType = widget.package.variantType;
    final variants = widget.package.variants;

    // Label section header
    String sectionTitle;
    switch (vType) {
      case 'speed':
        sectionTitle = 'Pilih Kecepatan';
        break;
      case 'operator':
        sectionTitle = 'Pilih Operator';
        break;
      case 'premium':
        sectionTitle = 'Pilihan Paket';
        break;
      default:
        sectionTitle = 'Pilih Varian';
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            sectionTitle,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 12),
          // Chips dalam Row supaya bisa sama lebar
          Row(
            children: variants.map((v) => Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: v == variants.last ? 0 : 8,
                ),
                child: _buildVariantChip(v),
              ),
            )).toList(),
          ),
          // Info detail varian yang dipilih
          if (_selectedVariant != null) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: Color(0xFFF0F0F0)),
            const SizedBox(height: 10),
            // Top-up badge
            if (kTopupEnabled)
            Row(
              children: [
                // Top-up badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _selectedVariant!.canTopup
                        ? const Color(0xFF059669).withOpacity(0.1)
                        : Colors.grey.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: _selectedVariant!.canTopup
                          ? const Color(0xFF059669).withOpacity(0.4)
                          : Colors.grey.withOpacity(0.3),
                    ),
                  ),
                  child: Text(
                    _selectedVariant!.canTopup ? '✅ Bisa Top Up' : '❌ Tidak Bisa Top Up',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _selectedVariant!.canTopup
                          ? const Color(0xFF059669)
                          : Colors.grey[600],
                    ),
                  ),
                ),
              ],
            ),
            // Jaringan / operator
            if (_selectedVariant!.operators.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.cell_tower_outlined, size: 13, color: Colors.grey[500]),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      'Jaringan: ${_selectedVariant!.operators.toSet().toList().join(' · ')}',
                      style: TextStyle(fontSize: 12, color: Colors.grey[600], height: 1.4),
                    ),
                  ),
                ],
              ),
            ],
            // Speed info
            if ((_selectedVariant!.speed ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(Icons.signal_cellular_alt, size: 13, color: Colors.grey[500]),
                  const SizedBox(width: 5),
                  Text(
                    'Kecepatan: ${_selectedVariant!.speed}',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                ],
              ),
            ],
          ],
          // Info premium tier
          if (_selectedVariant != null && _selectedVariant!.isPremium && _selectedVariant!.premiumNote != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.amber.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber.withOpacity(0.4)),
              ),
              child: Text(
                _selectedVariant!.premiumNote!,
                style: const TextStyle(fontSize: 12, color: Color(0xFF7A5C00)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildVariantChip(PackageVariant v) {
    final isSelected = _selectedVariant?.code == v.code;
    final isPremium = v.isPremium;
    final supplierColor = _variantSupplierColor(v.supplier);

    // Warna chip: selected = warna supplier, unselected = abu-abu
    final chipBorderColor = isSelected
        ? (isPremium ? Colors.amber : supplierColor)
        : Colors.grey[300]!;
    final chipBgColor = isSelected
        ? (isPremium ? const Color(0xFFFFF8E1) : supplierColor.withOpacity(0.08))
        : Colors.grey[50]!;
    final labelColor = isSelected
        ? (isPremium ? const Color(0xFF7A5C00) : supplierColor)
        : Colors.black87;

    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedVariant = v;
          _discount = 0;
          _promoValid = false;
          _promoMessage = null;
          _promoCtrl.clear();
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: chipBgColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: chipBorderColor, width: isSelected ? 2 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Label (4G / 4G/5G / DOCOMO dll)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isPremium) ...[
                  const Text('⭐', style: TextStyle(fontSize: 12)),
                  const SizedBox(width: 3),
                ],
                Flexible(
                  child: Text(
                    v.label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                      color: labelColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            // Harga
            Text(
              _idr.format(v.priceIdr),
              style: TextStyle(
                fontSize: 12,
                color: isSelected ? labelColor : Colors.grey[600],
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            // Dot warna supplier (kecil, di bawah harga)
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: supplierColor,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _legalLink(String label, String url) {
    return InkWell(
      onTap: () => launchUrl(Uri.parse(url), webOnlyWindowName: '_blank'),
      child: Text(label, style: const TextStyle(color: AppTheme.primary, fontSize: 11, decoration: TextDecoration.underline)),
    );
  }

  Widget _summaryRow(String label, String value, {Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(color: Colors.grey[600], fontSize: 13)),
        Text(value, style: TextStyle(fontSize: 13, color: valueColor, fontWeight: valueColor != null ? FontWeight.w600 : FontWeight.normal)),
      ],
    );
  }

  String _countryFlag(String isoCode) {
    if (isoCode.length != 2) return '🌐';
    final base = 0x1F1E6 - 0x41;
    final first = isoCode.toUpperCase().codeUnitAt(0);
    final second = isoCode.toUpperCase().codeUnitAt(1);
    return String.fromCharCode(base + first) + String.fromCharCode(base + second);
  }
}

// ── Midtrans Snap WebView ──────────────────────────────────────
class _SnapWebView extends StatefulWidget {
  final String snapToken;
  final void Function(String? orderRef) onSuccess;
  final VoidCallback onPending;
  final VoidCallback onError;

  const _SnapWebView({
    required this.snapToken,
    required this.onSuccess,
    required this.onPending,
    required this.onError,
  });

  @override
  State<_SnapWebView> createState() => _SnapWebViewState();
}

class _SnapWebViewState extends State<_SnapWebView> {
  late final WebViewController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (req) {
            final url = req.url;
            if (url.contains('gohosim-success') || url.contains('status=success')) {
              widget.onSuccess(null);
              return NavigationDecision.prevent;
            }
            if (url.contains('gohosim-pending') || url.contains('status=pending')) {
              widget.onPending();
              return NavigationDecision.prevent;
            }
            if (url.contains('gohosim-error') || url.contains('status=error')) {
              widget.onError();
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadHtmlString(_buildSnapHtml(widget.snapToken));
  }

  String _buildSnapHtml(String token) => '''
<!DOCTYPE html>
<html>
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <script src="https://app.midtrans.com/snap/snap.js"
    data-client-key="Mid-client-G8k1m.XNF16FU9HZYmjAhdDt"></script>
</head>
<body style="margin:0;padding:0;background:#f5f7fa;">
<script>
  window.onload = function() {
    snap.pay('$token', {
      onSuccess: function(r) { window.location = 'gohosim-success://'; },
      onPending: function(r) { window.location = 'gohosim-pending://'; },
      onError:   function(r) { window.location = 'gohosim-error://'; },
      onClose:   function()  { window.location = 'gohosim-error://'; }
    });
  };
</script>
</body>
</html>
''';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pembayaran'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () { widget.onError(); },
        ),
      ),
      body: WebViewWidget(controller: _ctrl),
    );
  }
}
