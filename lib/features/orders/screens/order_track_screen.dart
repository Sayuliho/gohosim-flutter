import 'dart:async';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/analytics/pixel.dart';
import '../../../core/api/api_client.dart';
import '../../../core/platform/inapp_browser.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/esim_usage_info.dart';

/// Halaman pesanan tanpa login: /pesanan?c=CART-XXXX&k=KUNCI
/// Menampilkan status pembayaran/eSIM dan, setelah aktif, QR + tombol pasang eSIM.
class OrderTrackScreen extends StatefulWidget {
  final String cart;
  final String accessKey;
  const OrderTrackScreen({super.key, required this.cart, required this.accessKey});

  @override
  State<OrderTrackScreen> createState() => _OrderTrackScreenState();
}

class _OrderTrackScreenState extends State<OrderTrackScreen> {
  final _idr = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;
  Timer? _timer;
  int _polls = 0;

  @override
  void initState() {
    super.initState();
    _load();
    // Pantau otomatis sampai eSIM aktif (maks ± 10 menit)
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      final st = _data?['status'];
      if (st == 'active' || st == 'failed' || st == 'cancelled' || _polls > 150) {
        _timer?.cancel();
        return;
      }
      _load(silent: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    _polls++;
    if (widget.cart.isEmpty || widget.accessKey.isEmpty) {
      setState(() { _loading = false; _error = 'Link pesanan tidak lengkap. Buka lewat link di email kamu.'; });
      _timer?.cancel();
      return;
    }
    final res = await ApiClient.get('/order/track?cart=${Uri.encodeComponent(widget.cart)}&key=${Uri.encodeComponent(widget.accessKey)}');
    if (!mounted) return;
    if (res['ok'] == true) {
      setState(() { _data = res; _error = null; _loading = false; });
      _trackPurchase(res);
    } else if (!silent || _data == null) {
      setState(() {
        _loading = false;
        _error = (res['error'] as String?) ?? 'Gagal memuat pesanan';
      });
      if (res['error'] == 'Pesanan tidak ditemukan') _timer?.cancel();
    }
  }

  bool _pxDone = false;

  /// Purchase dikirim sekali, hanya saat pembeli kembali dari Midtrans dengan pembayaran sukses
  /// (bukan saat membuka ulang link dari email), supaya iklan tidak menghitung dobel.
  Future<void> _trackPurchase(Map<String, dynamic> d) async {
    if (!kIsWeb || _pxDone) return;
    final ts = Uri.base.queryParameters['transaction_status'];
    if (ts != 'settlement' && ts != 'capture') return;
    final value = (d['total_idr'] as num?) ?? 0;
    if (value <= 0) return;
    _pxDone = true;
    try {
      final sp = await SharedPreferences.getInstance();
      final key = 'px_purchase_${widget.cart}';
      if (sp.getBool(key) == true) return;
      await sp.setBool(key, true);
    } catch (_) {}
    pixelTrack('Purchase', params: {
      'value': value,
      'currency': 'IDR',
      'content_type': 'product',
    }, eventId: widget.cart);
  }

  String _lpa(Map e) {
    final code = (e['activation_code'] ?? '').toString();
    if (code.startsWith('LPA:')) return code;
    return 'LPA:1\$${e['smdp_address'] ?? ''}\$$code';
  }

  /// Browser bawaan Instagram/Facebook tidak bisa membuka pemasang eSIM: arahkan pembeli ke Chrome atau pasang manual.
  Future<void> _showInAppHelp(Map e) async {
    final code = (e['activation_code'] ?? '').toString();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Buka di Chrome atau Safari dulu', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text(
            'Browser di dalam Instagram tidak bisa membuka pemasang eSIM. Cara termudah:\n'
            '1. Ketuk titik tiga (\u22ee) di pojok kanan atas.\n'
            '2. Pilih "Open in Chrome" (Android) atau "Open in Safari" (iPhone). Bisa juga tertulis "Buka di browser".\n'
            '3. Di halaman yang terbuka, ketuk Pasang eSIM lagi.',
            style: TextStyle(fontSize: 14, height: 1.5),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: Uri.base.toString()));
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Link halaman disalin. Tempel di Chrome.')));
                }
              },
              icon: const Icon(Icons.link),
              label: const Text('Salin link halaman'),
            ),
          ),
          if (code.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: code));
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Kode aktivasi disalin.')));
                  }
                },
                icon: const Icon(Icons.copy),
                label: const Text('Salin kode aktivasi'),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Atau pasang manual: Pengaturan \u203a Koneksi (Seluler) \u203a Pengelola SIM \u203a Tambah eSIM, lalu scan QR atau masukkan kode aktivasi.',
              style: TextStyle(fontSize: 12, color: AppTheme.textGrey, height: 1.4),
            ),
          ],
        ]),
      ),
    );
  }

  Future<void> _install(Map e) async {
    if (kIsWeb && isInAppBrowser()) {
      await _showInAppHelp(e);
      return;
    }
    // Link dibangun dari LPA sesuai platform. universal_link tersimpan dari supplier kadang bukan link web
    // (mis. teks mentah "LPA:1$..."), jadi hanya dipakai kalau LPA tidak ada dan bentuknya http(s).
    final hasLpa = (e['activation_code'] ?? '').toString().isNotEmpty;
    String? link;
    if (hasLpa) {
      final carddata = _lpa(e);
      link = defaultTargetPlatform == TargetPlatform.iOS
          ? 'https://esimsetup.apple.com/esim_qrcode_provisioning?carddata=$carddata'
          : 'https://esimsetup.android.com/esim_qrcode_provisioning?carddata=$carddata';
    } else {
      final stored = (e['universal_link'] ?? '').toString();
      if (stored.startsWith('http://') || stored.startsWith('https://')) link = stored;
    }
    if (link == null) return;
    await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
  }

  bool get _isDesktopWeb =>
      kIsWeb && defaultTargetPlatform != TargetPlatform.iOS && defaultTargetPlatform != TargetPlatform.android;

  // Web: ke halaman pertama di gohosim.com. Aplikasi: beranda.
  void _goHome() {
    if (kIsWeb) {
      launchUrl(Uri.parse('https://gohosim.com/'), webOnlyWindowName: '_self');
    } else {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text('Pesanan'),
        titleTextStyle: const TextStyle(
            color: Colors.black87, fontSize: 18, fontWeight: FontWeight.w600),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0.5,
        leading: IconButton(icon: const Icon(Icons.home_outlined), onPressed: _goHome),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null && _data == null
                  ? _message(Icons.error_outline, 'Pesanan tidak bisa dibuka', _error!)
                  : _content(),
        ),
      ),
    );
  }

  Widget _message(IconData icon, String title, String body) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 48, color: AppTheme.textGrey),
          const SizedBox(height: 12),
          Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700), textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(body, style: const TextStyle(color: AppTheme.textGrey), textAlign: TextAlign.center),
        ]),
      );

  Widget _content() {
    final d = _data!;
    final status = d['status'] as String? ?? 'pending_payment';
    final esims = (d['esims'] as List? ?? []).cast<Map>();

    String title;
    String sub;
    IconData icon;
    Color color;
    switch (status) {
      case 'active':
        title = 'eSIM kamu siap';
        sub = 'Pasang eSIM sebelum berangkat (butuh internet/WiFi). Aktifkan saat tiba di tujuan. Pasang eSIM maksimal 30 hari setelah pembelian. Lewat dari itu, eSIM bisa kedaluwarsa dan tidak dapat dipasang lagi.';
        icon = Icons.check_circle;
        color = AppTheme.success;
        break;
      case 'processing':
        title = 'Pembayaran diterima';
        sub = 'eSIM sedang disiapkan, biasanya kurang dari 1 menit. Halaman ini otomatis diperbarui.';
        icon = Icons.hourglass_top;
        color = AppTheme.primary;
        break;
      case 'failed':
        title = 'eSIM gagal diproses';
        sub = 'Pembayaran kamu aman. Hubungi kami lewat chat dengan menyebut nomor pesanan ${d['cart_ref']}.';
        icon = Icons.error;
        color = Colors.red;
        break;
      case 'cancelled':
        title = 'Pesanan dibatalkan';
        sub = 'Pesanan ini sudah dibatalkan atau kedaluwarsa.';
        icon = Icons.cancel_outlined;
        color = AppTheme.textGrey;
        break;
      default:
        title = 'Menunggu pembayaran';
        sub = 'Selesaikan pembayaran agar eSIM bisa dikirim. Halaman ini otomatis diperbarui setelah dibayar.';
        icon = Icons.schedule;
        color = Colors.orange;
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(sub, style: const TextStyle(color: AppTheme.textGrey, fontSize: 13)),
                const SizedBox(height: 6),
                Text('No. pesanan ${d['cart_ref']} · ${_idr.format(d['total_idr'] ?? 0)}',
                    style: const TextStyle(fontSize: 12, color: AppTheme.textGrey)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        for (final e in esims) _esimCard(e, status),
        const SizedBox(height: 8),
        const Text(
          'Simpan link halaman ini. Siapa pun yang memegang link ini bisa melihat QR eSIM kamu, jadi jangan dibagikan.',
          style: TextStyle(fontSize: 11, color: AppTheme.textGrey),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _esimCard(Map e, String overall) {
    final active = e['status'] == 'active';
    final gb = e['data_gb'];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('eSIM ${e['country'] ?? ''} · ${gb == 0 || gb == null ? 'Unlimited' : '$gb GB'} · ${e['duration_days']} hari',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        if (!active && e['payment_url'] != null) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => launchUrl(Uri.parse(e['payment_url']), webOnlyWindowName: '_self'),
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
              child: const Text('Lanjut bayar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
        if (active && e['usage'] is Map)
          EsimUsageInfo(usage: Map<String, dynamic>.from(e['usage'] as Map)),
        if (active) ...[
          const SizedBox(height: 14),
          Center(
            child: Container(
              padding: const EdgeInsets.all(10),
              color: Colors.white,
              child: (e['activation_code'] ?? '').toString().isNotEmpty
                  ? QrImageView(data: _lpa(e), size: 200, version: QrVersions.auto)
                  : const SizedBox(
                      width: 200,
                      height: 200,
                      child: Center(
                        child: Text('QR sedang disiapkan.\nMuat ulang halaman ini sebentar lagi.',
                            textAlign: TextAlign.center),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
              _isDesktopWeb
                  ? 'Scan QR ini dari HP: Pengaturan › Seluler › Tambah eSIM'
                  : (kIsWeb && isInAppBrowser()
                      ? 'Kamu membuka dari dalam aplikasi lain. Untuk memasang eSIM, buka halaman ini di Chrome atau Safari (ketuk Pasang eSIM untuk caranya).'
                      : 'Atau pasang langsung dengan tombol di bawah'),
              style: const TextStyle(fontSize: 12, color: AppTheme.textGrey),
            ),
          ),
          if (!_isDesktopWeb) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _install(e),
                icon: const Icon(Icons.sim_card_download_outlined, color: Colors.white),
                label: const Text('Pasang eSIM', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, padding: const EdgeInsets.symmetric(vertical: 12)),
              ),
            ),
          ],
          const SizedBox(height: 12),
          _copyRow('SM-DP+', e['smdp_address']),
          _copyRow('Kode aktivasi', e['activation_code']),
        ],
      ]),
    );
  }

  Widget _copyRow(String label, dynamic value) {
    final v = (value ?? '').toString();
    if (v.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(children: [
        SizedBox(width: 100, child: Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.textGrey))),
        Expanded(child: SelectableText(v, style: const TextStyle(fontSize: 12, fontFamily: 'monospace'))),
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.copy, size: 16),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: v));
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$label disalin')));
          },
        ),
      ]),
    );
  }
}
