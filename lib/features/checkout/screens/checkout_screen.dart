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

const _bg = Color(0xFFF5F9F9);
const _line = Color(0xFFE1EAEC);
const _ink = Color(0xFF102D40);
const _sea = Color(0xFF007876);
const _muted = Color(0xFF58717B);

// Warna badge jaringan = penanda supplier (tanpa menyebut namanya).
Color _supplierColor(String supplier) {
  switch (supplier) {
    case 'ir':
      return const Color(0xFF7C3AED); // ungu
    case 'ec':
      return const Color(0xFF16A34A); // hijau
    default:
      return const Color(0xFF0284C7); // biru
  }
}

Widget _badge(String text, String supplier) {
  final color = _supplierColor(supplier);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: color.withOpacity(0.12),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: color.withOpacity(0.45)),
    ),
    child: Text(text,
        style:
            TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color)),
  );
}

class CheckoutScreen extends StatefulWidget {
  final EsimPackage package;
  final String countryName;
  /// Paket lain untuk kuota yang sama; pembeli memilihnya di halaman ini.
  final List<EsimPackage> options;

  const CheckoutScreen({
    super.key,
    required this.package,
    required this.countryName,
    this.options = const [],
  });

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

  // Paket dan varian yang dipilih pembeli (varian null = paket tanpa varian).
  late EsimPackage _selPkg;
  PackageVariant? _selectedVariant;

  final _idr = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);

  @override
  void initState() {
    super.initState();
    _selPkg = widget.package;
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
      return _selPkg.withVariant(_selectedVariant!);
    }
    return _selPkg;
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
        'variant_type':  _selPkg.variantType,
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
    final wide = MediaQuery.of(context).size.width >= 820;
    final guest = context.watch<AuthProvider>().user == null;

    // Kiri (atau atas di HP): paket, pilihan operator, data pembeli.
    final details = <Widget>[
      _packageCard(pkg),
      const SizedBox(height: 14),
      _buildOptionCard(),
      if (guest) ...[
        const SizedBox(height: 14),
        _buyerCard(),
      ],
    ];

    // Kanan (atau bawah di HP): promo, ringkasan, tombol bayar.
    final payment = <Widget>[
      _promoCard(),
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
      const SizedBox(height: 14),
      _summaryCard(pkg),
      if (_error != null) ...[
        const SizedBox(height: 12),
        _errorBox(),
      ],
      const SizedBox(height: 18),
      _payButton(),
      const SizedBox(height: 10),
      _legalText(),
    ];

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(children: [
          _header(),
          Expanded(
            child: SingleChildScrollView(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? 1100 : 640),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 18, 14, 36),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('Checkout',
                            style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                                color: _ink)),
                        const SizedBox(height: 14),
                        if (wide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 16,
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: details),
                              ),
                              const SizedBox(width: 20),
                              Expanded(
                                flex: 11,
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: payment),
                              ),
                            ],
                          )
                        else ...[
                          ...details,
                          const SizedBox(height: 14),
                          ...payment,
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  // Web: kembali ke halaman pertama di gohosim.com. Aplikasi: beranda.
  void _openHomepage() {
    if (kIsWeb) {
      launchUrl(Uri.parse('https://gohosim.com/'), webOnlyWindowName: '_self');
    } else {
      context.go('/home');
    }
  }

  Widget _header() => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(bottom: BorderSide(color: _line)),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(children: [
                InkWell(
                  onTap: _openHomepage,
                  child: Image.asset('assets/images/wordmark.webp',
                      height: 30,
                      errorBuilder: (_, __, ___) => const Text('GohoSIM',
                          style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: _sea))),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () =>
                      context.canPop() ? context.pop() : _openHomepage(),
                  icon: const Icon(Icons.arrow_back, size: 18, color: _sea),
                  label: const Text('Ubah paket',
                      style:
                          TextStyle(color: _sea, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
          ),
        ),
      );

  Widget _card(Widget child, {Color border = _line, EdgeInsets? padding}) =>
      Container(
        padding: padding ?? const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: border),
        ),
        child: child,
      );

  Widget _cardTitle(String text) => Text(text,
      style: const TextStyle(
          fontSize: 17, fontWeight: FontWeight.bold, color: _ink));

  Widget _packageCard(EsimPackage pkg) => _card(Row(
        children: [
          FlagView(_countryFlag(pkg.locationCode), size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.countryName,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        color: _ink)),
                const SizedBox(height: 4),
                Text('${pkg.dataLabel} · ${pkg.durationLabel}',
                    style: const TextStyle(color: _muted, fontSize: 14)),
                const SizedBox(height: 4),
                _badge(pkg.speed, pkg.supplier),
                if (pkg.premiumTier.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('⭐ ${pkg.premiumTier}',
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: _ink)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(_idr.format(pkg.priceIdr),
              style: const TextStyle(
                  fontWeight: FontWeight.bold, fontSize: 17, color: _sea)),
        ],
      ));

  Widget _buyerCard() => _card(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardTitle('Kirim eSIM ke'),
          const SizedBox(height: 4),
          const Text(
              'Tanpa daftar akun. eSIM (QR) dikirim ke email ini setelah bayar.',
              style: TextStyle(color: _muted, fontSize: 12)),
          const SizedBox(height: 14),
          TextField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(labelText: 'Email', isDense: true),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _waCtrl,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            decoration: const InputDecoration(
                labelText: 'Nomor WhatsApp',
                hintText: '08xxxxxxxxxx',
                isDense: true),
          ),
        ],
      ));

  Widget _promoCard() => _card(
        Row(
          children: [
            const Icon(Icons.local_offer_outlined, color: _muted, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _promoCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  hintText: 'Punya kode promo?',
                  hintStyle: TextStyle(color: _muted),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
                onChanged: (_) {
                  if (_promoMessage != null) {
                    setState(() {
                      _promoMessage = null;
                      _promoValid = false;
                      _discount = 0;
                    });
                  }
                },
              ),
            ),
            TextButton(
              onPressed: _applyingPromo ? null : _applyPromo,
              child: _applyingPromo
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Pakai',
                      style:
                          TextStyle(color: _sea, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        border: _promoValid
            ? AppTheme.success
            : (_promoMessage != null ? AppTheme.danger : _line),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      );

  Widget _summaryCard(EsimPackage pkg) => _card(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardTitle('Ringkasan pesanan'),
          const SizedBox(height: 14),
          _summaryRow('Harga eSIM', _idr.format(pkg.priceIdr)),
          if (_discount > 0) ...[
            const SizedBox(height: 8),
            _summaryRow('Diskon Promo', '- ${_idr.format(_discount)}',
                valueColor: AppTheme.success),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: _line),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Total', style: TextStyle(color: _muted)),
              Text(_idr.format(_finalPrice),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 26, color: _sea)),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
              'Pasang eSIM maksimal 30 hari setelah pembelian. Lewat dari itu, eSIM bisa kedaluwarsa dan tidak dapat dipasang lagi.',
              style: TextStyle(fontSize: 11.5, color: _muted, height: 1.4)),
        ],
      ));

  Widget _errorBox() => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppTheme.danger.withOpacity(0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.danger.withOpacity(0.3)),
        ),
        child: Row(children: [
          const Icon(Icons.error_outline, color: AppTheme.danger, size: 18),
          const SizedBox(width: 8),
          Expanded(
              child: Text(_error!,
                  style:
                      const TextStyle(color: AppTheme.danger, fontSize: 13))),
        ]),
      );

  Widget _payButton() => SizedBox(
        width: double.infinity,
        height: 52,
        child: ElevatedButton(
          onPressed: _loading ? null : _checkout,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.cta,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: _loading
              ? const SizedBox(
                  height: 22,
                  width: 22,
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2.5))
              : const Text('Bayar sekarang',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white)),
        ),
      );

  Widget _legalText() => Column(children: [
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Dengan membayar, kamu setuju dengan ',
                style: TextStyle(color: _muted, fontSize: 11)),
            _legalLink('Syarat & Refund', 'https://gohosim.com/syarat'),
            const Text(' dan ', style: TextStyle(color: _muted, fontSize: 11)),
            _legalLink('Kebijakan Privasi', 'https://gohosim.com/privasi'),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          '🔒 Pembayaran aman via Midtrans\nQRIS atau metode lain yang tampil saat pembayaran',
          style: TextStyle(color: _muted, fontSize: 11),
          textAlign: TextAlign.center,
        ),
      ]);

  // Nama yang dilihat pembeli. Kode/nama supplier tidak boleh tampil.
  // Judul pilihan biasa (non-premium). Daftar operator tidak dipakai sebagai
  // judul karena sudah tampil di keterangan di bawahnya.
  String _regularName(EsimPackage item) {
    final choices = _choices;
    final main = _itemOf(choices.first);
    final isMain = item.priceIdr == main.priceIdr &&
        item.durationDays == main.durationDays &&
        _operatorNames(item).join() == _operatorNames(main).join();
    final cheapest = choices.every((c) {
      final other = _itemOf(c);
      return isMain
          ? item.priceIdr <= other.priceIdr
          : item.priceIdr <= other.priceIdr && item.priceIdr < main.priceIdr;
    });
    if (cheapest) return 'Paling Hemat';
    if (isMain) return 'Reguler';
    final operators = _operatorNames(item);
    return operators.isEmpty || operators.length > 2
        ? 'Pilihan Lain'
        : operators.join(' / ');
  }

  // ── Pilihan paket/operator + keterangannya ────────────────────
  // Paling banyak dua: paket yang dipilih di daftar, ditambah satu pilihan
  // lain termurah yang memberi sesuatu yang berbeda.
  List<(EsimPackage, PackageVariant?)> get _choices {
    final PackageVariant? first = widget.package.hasVariants
        ? widget.package.variants.firstWhere(
            (v) => v.isDefault,
            orElse: () => widget.package.variants.first,
          )
        : null;
    final main = (widget.package, first);
    final others = <(EsimPackage, PackageVariant?)>[
      for (final p in widget.options.isEmpty ? [widget.package] : widget.options)
        if (p.hasVariants)
          for (final v in p.variants) (p, v)
        else
          (p, null),
    ]
        .where((c) =>
            !(identical(c.$1, widget.package) && c.$2?.code == first?.code) &&
            _isUseful(_itemOf(c), _itemOf(main)))
        .toList()
      ..sort((a, b) => _itemOf(a).priceIdr.compareTo(_itemOf(b).priceIdr));
    return [main, ...others.take(1)];
  }

  EsimPackage _itemOf((EsimPackage, PackageVariant?) c) =>
      c.$2 == null ? c.$1 : c.$1.withVariant(c.$2!);

  // Layak ditawarkan: lebih murah, masa aktif lebih lama, jaringan lebih bagus,
  // premium, atau ada operator yang tidak dimiliki pilihan utama.
  bool _isUseful(EsimPackage other, EsimPackage main) {
    int network(EsimPackage p) => p.speed.toUpperCase().contains('5G') ? 2 : 1;
    Set<String> operators(EsimPackage p) =>
        _operatorNames(p).map((n) => n.toUpperCase()).toSet();
    return other.priceIdr < main.priceIdr ||
        other.durationDays > main.durationDays ||
        network(other) > network(main) ||
        (other.premiumTier.isNotEmpty &&
            other.premiumTier != main.premiumTier) ||
        operators(other).difference(operators(main)).isNotEmpty;
  }

  // Nama operator tanpa kode supplier.
  List<String> _operatorNames(EsimPackage p) {
    const hidden = {'', 'EC', 'EA', 'IR', 'ESIMCARD', 'ESIM ACCESS', 'IROAMLY'};
    final result = <String, String>{};
    for (final part in p.operators.expand((n) => n.split('/'))) {
      var name = part.trim();
      if (hidden.contains(name.toUpperCase())) continue;
      if (name.toLowerCase() == 'au') name = 'KDDI';
      if (name.toUpperCase() == 'SOFTBANK') name = 'SoftBank';
      result.putIfAbsent(name.toUpperCase(), () => name);
    }
    return result.values.toList();
  }

  Widget _buildOptionCard() {
    final choices = _choices;
    final pkg = _effectivePkg;
    final variant = _selectedVariant;
    final operators = _operatorNames(pkg);
    final daysDiffer =
        choices.map((c) => c.$1.durationDays).toSet().length > 1;

    final String title;
    if (choices.length == 1) {
      title = 'Info paket';
    } else if (widget.options.length <= 1 &&
        widget.package.variantType == 'speed') {
      title = 'Pilih Kecepatan';
    } else if (widget.options.length <= 1 &&
        widget.package.variantType == 'operator') {
      title = 'Pilih Operator';
    } else {
      title = 'Pilih paket';
    }

    return _card(Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cardTitle(title),
        const SizedBox(height: 12),
        if (choices.length > 1) ...[
          // Turun ke baris berikutnya kalau tidak muat, supaya harga tidak terpotong.
          LayoutBuilder(builder: (_, box) {
            final columns = box.maxWidth >= 520 ? 3 : 2;
            final width = (box.maxWidth - 10 * (columns - 1)) / columns;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final c in choices)
                  SizedBox(
                      width: width,
                      child: _buildChoiceChip(c.$1, c.$2, daysDiffer)),
              ],
            );
          }),
          const SizedBox(height: 14),
        ],
        if (operators.isNotEmpty) ...[
          _info(Icons.cell_tower_outlined, 'Jaringan: ${operators.join(' · ')}'),
          const SizedBox(height: 8),
        ],
        _info(Icons.signal_cellular_alt, 'Kecepatan: ${pkg.speed}'),
        const SizedBox(height: 8),
        _info(Icons.event_outlined, 'Masa aktif: ${pkg.durationDays} hari'),
        const SizedBox(height: 8),
        _info(Icons.wifi_tethering,
            'Hotspot: ${pkg.hotspot ? 'Bisa' : 'Tidak'}'),
        if (pkg.premiumTier.isNotEmpty) ...[
          const SizedBox(height: 8),
          _info(Icons.star_outline, 'Premium: ${pkg.premiumTier}'),
        ],
        if (pkg.fup.isNotEmpty) ...[
          const SizedBox(height: 8),
          _info(Icons.speed_outlined, 'Batas wajar (FUP): ${pkg.fup}'),
        ],
        if (kTopupEnabled && variant != null) ...[
          const SizedBox(height: 12),
          Text(variant.canTopup ? '✅ Bisa Top Up' : '❌ Tidak Bisa Top Up',
              style: const TextStyle(fontSize: 12, color: _muted)),
        ],
        // Info premium tier
        if (variant != null &&
            variant.isPremium &&
            variant.premiumNote != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.amber.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.amber.withOpacity(0.4)),
            ),
            child: Text(variant.premiumNote!,
                style: const TextStyle(fontSize: 12, color: Color(0xFF7A5C00))),
          ),
        ],
      ],
    ));
  }

  Widget _info(IconData icon, String text) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 14, color: _muted),
          const SizedBox(width: 6),
          Expanded(
              child: Text(text,
                  style: const TextStyle(
                      fontSize: 12, color: _muted, height: 1.4))),
        ],
      );

  Widget _buildChoiceChip(EsimPackage p, PackageVariant? v, bool showDays) {
    final active =
        identical(_selPkg, p) && _selectedVariant?.code == v?.code;
    final item = v == null ? p : p.withVariant(v);
    final String name;
    if (v != null && v.isPremium) {
      name = '⭐ ${v.label}';
    } else if (v == null && p.premiumTier.isNotEmpty) {
      name = '⭐ ${p.premiumTier}';
    } else {
      name = _regularName(item);
    }

    return Material(
      color: active ? const Color(0xFFE6F8F6) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
            color: active ? AppTheme.primary : const Color(0xFFD5E1E6),
            width: 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          setState(() {
            _selPkg = p;
            _selectedVariant = v;
            _discount = 0;
            _promoValid = false;
            _promoMessage = null;
            _promoCtrl.clear();
          });
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(name,
                  style: TextStyle(
                      color: active ? const Color(0xFF006966) : _ink,
                      fontWeight: active ? FontWeight.bold : FontWeight.w600)),
              const SizedBox(height: 5),
              _badge(item.speed, item.supplier),
              if (showDays) ...[
                const SizedBox(height: 4),
                Text('${p.durationDays} hari',
                    style: const TextStyle(fontSize: 12, color: _muted)),
              ],
              const SizedBox(height: 5),
              Text(_idr.format(item.priceIdr),
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: _sea)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _legalLink(String label, String url) {
    return InkWell(
      onTap: () => launchUrl(Uri.parse(url), webOnlyWindowName: '_blank'),
      child: Text(label, style: const TextStyle(color: _sea, fontSize: 11, decoration: TextDecoration.underline)),
    );
  }

  Widget _summaryRow(String label, String value, {Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: _muted, fontSize: 13)),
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
