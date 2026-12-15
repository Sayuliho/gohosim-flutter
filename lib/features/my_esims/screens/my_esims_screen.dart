import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../../core/api/api_client.dart';
import '../../../core/models/order_model.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/esim_usage_info.dart';

class MyEsimsScreen extends StatefulWidget {
  const MyEsimsScreen({super.key});

  @override
  State<MyEsimsScreen> createState() => _MyEsimsScreenState();
}

class _MyEsimsScreenState extends State<MyEsimsScreen> {
  List<Order> _orders = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final auth = context.read<AuthProvider>();
    if (auth.state != AuthState.authenticated) {
      setState(() { _loading = false; });
      return;
    }
    setState(() { _loading = true; _error = null; });
    final res = await ApiClient.get('/my-esims', auth: true);
    if (!mounted) return;
    if (res['ok'] == true) {
      final list = (res['esims'] as List?)
          ?.map((j) => Order.fromJson(j))
          .where((o) => o.status != 'cancelled')
          .toList() ?? [];
      setState(() { _orders = list; _loading = false; });
    } else {
      setState(() { _error = res['error'] ?? 'Gagal memuat data'; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('eSIM Saya'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: auth.state != AuthState.authenticated
          ? _NotLoggedIn()
          : _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? _ErrorView(error: _error!, onRetry: _load)
                  : _orders.isEmpty
                      ? _EmptyView()
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: _orders.length,
                            itemBuilder: (ctx, i) => _OrderCard(
                              order: _orders[i],
                              onCancelled: () => setState(() {
                                _orders.removeAt(i);
                              }),
                            ),
                          ),
                        ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: 1,
        onDestinationSelected: (i) {
          if (i == 0) context.go('/home');
          if (i == 2) context.push('/profile');
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Beranda'),
          NavigationDestination(icon: Icon(Icons.sim_card_outlined), selectedIcon: Icon(Icons.sim_card), label: 'eSIM Saya'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profil'),
        ],
      ),
    );
  }
}

// ── Detail bottom sheet ───────────────────────────────────────────
Future<void> _launchEsimInstall(BuildContext context, Order order) async {
  final carddata = Uri.encodeComponent('LPA:1\$${order.smdpAddress}\$${order.activationCode}');
  final String urlStr;
  if (defaultTargetPlatform == TargetPlatform.iOS) {
    urlStr = 'https://esimsetup.apple.com/esim_qrcode_provisioning?carddata=$carddata';
  } else {
    urlStr = 'https://esimsetup.android.com/esim_qrcode_provisioning?carddata=$carddata';
  }
  final uri = Uri.parse(urlStr);
  if (await canLaunchUrl(uri)) {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } else {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak bisa membuka installer eSIM. Coba scan QR secara manual.')),
      );
    }
  }
}

void _showEsimDetail(BuildContext context, Order order) {
  showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _EsimDetailSheet(order: order),
  );
}

class _EsimDetailSheet extends StatefulWidget {
  final Order order;
  const _EsimDetailSheet({required this.order});

  @override
  State<_EsimDetailSheet> createState() => _EsimDetailSheetState();
}

class _EsimDetailSheetState extends State<_EsimDetailSheet> {
  Order get order => widget.order;

  void _openTopup(BuildContext context) {
    Navigator.pop(context);
    // Buka pilihan negara (bebas), mode topup — paket dibatasi supplier yang sama
    context.push(
      '/packages',
      extra: {
        'topupMode': true,
        'topupOrderRef': order.orderRef,
        'topupSupplier': order.supplier,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final countryDisplay = order.countryDisplayName;
    final packageSummary = '${order.dataLabel} / ${order.durationLabel}';

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (ctx, controller) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            // Handle bar
            Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Expanded(
              child: ListView(
                controller: controller,
                padding: EdgeInsets.fromLTRB(20, 8, 20, MediaQuery.of(ctx).padding.bottom + 32),
                children: [
                  // Header
                  if (countryDisplay.isNotEmpty)
                    Text(countryDisplay,
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  Text(packageSummary,
                      style: const TextStyle(fontSize: 15, color: AppTheme.textGrey)),
                  const SizedBox(height: 4),
                  Text('#${order.orderRef}',
                      style: const TextStyle(fontSize: 11, color: AppTheme.textGrey, fontFamily: 'monospace')),
                  const SizedBox(height: 20),

                  // QR Code image
                  if (order.qrCodeUrl != null) ...[
                    const Text('Scan QR Code ini untuk install eSIM',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    const SizedBox(height: 12),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey[200]!),
                          boxShadow: [
                            BoxShadow(color: Colors.black.withOpacity(0.06),
                                blurRadius: 12, offset: const Offset(0, 4)),
                          ],
                        ),
                        child: Image.network(
                          order.qrCodeUrl!,
                          width: 220,
                          height: 220,
                          fit: BoxFit.contain,
                          loadingBuilder: (_, child, progress) {
                            if (progress == null) return child;
                            return const SizedBox(
                              width: 220, height: 220,
                              child: Center(child: CircularProgressIndicator()),
                            );
                          },
                          errorBuilder: (_, __, ___) => const SizedBox(
                            width: 220, height: 220,
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.qr_code, size: 64, color: AppTheme.textGrey),
                                  SizedBox(height: 8),
                                  Text('QR tidak bisa dimuat', style: TextStyle(color: AppTheme.textGrey)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Activation Code
                  if (order.activationCode != null) ...[
                    const Text('Activation Code',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey[50],
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey[200]!),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              order.activationCode!,
                              style: const TextStyle(
                                  fontSize: 11, fontFamily: 'monospace', color: AppTheme.textDark),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.copy, size: 18),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: order.activationCode!));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Activation code disalin'),
                                  duration: Duration(seconds: 2),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // ICCID
                  if (order.iccid != null) ...[
                    const Text('ICCID',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey[50],
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey[200]!),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              order.iccid!,
                              style: const TextStyle(
                                  fontSize: 13, fontFamily: 'monospace', color: AppTheme.textDark),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.copy, size: 18),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: order.iccid!));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('ICCID disalin'),
                                  duration: Duration(seconds: 2),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Tombol Topup Data
                  if (kTopupEnabled && order.canTopup && order.isActive) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFF0EA5E9).withOpacity(0.3)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.add_circle_outline, color: Color(0xFF0EA5E9), size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Paket ini mendukung topup data. Kamu bisa tambah kuota tanpa install ulang eSIM.',
                              style: TextStyle(fontSize: 12, color: Color(0xFF0369A1)),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.data_usage, size: 18),
                        label: const Text('Topup Data'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0EA5E9),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(double.infinity, 48),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () => _openTopup(context),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // No install info
                  if (order.qrCodeUrl == null && order.activationCode == null) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.orange.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.orange.withOpacity(0.3)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.info_outline, color: Colors.orange),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Info instalasi eSIM belum tersedia. Hubungi support jika sudah lebih dari 5 menit.',
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Tombol Pasang eSIM langsung
                  if (order.activationCode != null && order.smdpAddress != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.amber.shade300),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'eSIM hanya bisa diinstall 1 kali. Jika sudah diinstall lalu dihapus dari HP, tidak bisa diinstall ulang.',
                              style: TextStyle(fontSize: 12, color: Colors.orange),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.sim_card_download_outlined, size: 18),
                        label: const Text('Pasang eSIM di HP Ini'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(double.infinity, 48),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () => _launchEsimInstall(context, order),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Tekan tombol di atas untuk install eSIM langsung tanpa scan QR.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11, color: AppTheme.textGrey),
                    ),
                  ],

                  // Cara install info
                  if (order.qrCodeUrl != null || order.activationCode != null) ...[
                    const Divider(height: 24),
                    const Text('Cara Install eSIM',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    const SizedBox(height: 8),
                    const Text(
                      '1. Buka Pengaturan → Kartu SIM / Seluler\n'
                      '2. Pilih Tambah eSIM atau Tambah Paket Data\n'
                      '3. Scan QR Code di atas, atau masukkan kode manual\n'
                      '4. Ikuti instruksi di layar untuk mengaktifkan',
                      style: TextStyle(fontSize: 13, color: AppTheme.textGrey, height: 1.6),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Order Card ────────────────────────────────────────────────────
class _OrderCard extends StatefulWidget {
  final Order order;
  final VoidCallback? onCancelled;
  const _OrderCard({required this.order, this.onCancelled});

  @override
  State<_OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends State<_OrderCard> {
  bool _cancelling = false;

  Order get order => widget.order;

  Future<void> _cancelOrder(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Batalkan Order?'),
        content: Text('Order #${order.orderRef} akan dibatalkan dan tidak bisa diaktifkan kembali.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Tidak')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ya, Batalkan', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;
    setState(() => _cancelling = true);
    final res = await ApiClient.patch('/order/${order.orderRef}/cancel', {}, auth: true);
    if (!context.mounted) return;
    setState(() => _cancelling = false);
    if (res['ok'] == true) {
      widget.onCancelled?.call();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res['error'] ?? 'Gagal membatalkan order')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    Color statusColor;
    String statusLabel;
    IconData statusIcon;

    switch (order.status) {
      case 'active':
        statusColor = AppTheme.success;
        statusLabel = 'Aktif';
        statusIcon = Icons.check_circle_outline;
        break;
      case 'pending_payment':
        statusColor = Colors.orange;
        statusLabel = 'Menunggu Bayar';
        statusIcon = Icons.hourglass_empty;
        break;
      case 'processing':
        statusColor = AppTheme.accent;
        statusLabel = 'Diproses';
        statusIcon = Icons.sync;
        break;
      case 'expired':
        statusColor = AppTheme.textGrey;
        statusLabel = 'Kedaluwarsa';
        statusIcon = Icons.timer_off_outlined;
        break;
      default:
        statusColor = AppTheme.textGrey;
        statusLabel = order.status;
        statusIcon = Icons.info_outline;
    }

    final countryDisplay = order.countryDisplayName;
    final packageSummary = '${order.dataLabel} / ${order.durationLabel}';

    // Tap jika ada info eSIM atau status aktif/expired
    final bool tappable = order.status == 'active' || order.status == 'expired' ||
        order.qrCodeUrl != null || order.activationCode != null;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: tappable ? () => _showEsimDetail(context, order) : null,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: nama negara + status badge
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (countryDisplay.isNotEmpty) ...[
                          Text(
                            countryDisplay,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                          ),
                          const SizedBox(height: 2),
                        ],
                        Text(
                          packageSummary,
                          style: TextStyle(
                            fontSize: countryDisplay.isEmpty ? 17 : 14,
                            fontWeight: countryDisplay.isEmpty ? FontWeight.bold : FontWeight.normal,
                            color: countryDisplay.isEmpty ? null : AppTheme.textGrey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: statusColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: statusColor.withOpacity(0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(statusIcon, size: 13, color: statusColor),
                        const SizedBox(width: 4),
                        Text(statusLabel, style: TextStyle(fontSize: 12, color: statusColor, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    '#${order.orderRef}',
                    style: const TextStyle(color: AppTheme.textGrey, fontSize: 11, fontFamily: 'monospace'),
                  ),
                  const Spacer(),
                  if (tappable)
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Lihat Detail', style: TextStyle(fontSize: 11, color: AppTheme.primary)),
                        SizedBox(width: 2),
                        Icon(Icons.chevron_right, size: 14, color: AppTheme.primary),
                      ],
                    ),
                ],
              ),

              // Info sekilas pemakaian eSIM (snapshot, tidak real time)
              if (order.status == 'active' && order.usage != null)
                EsimUsageInfo(usage: order.usage),

              // Tombol aksi untuk pending_payment
              if (order.status == 'pending_payment') ...[
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: () => _resumePayment(context, order),
                  icon: const Icon(Icons.payment, size: 16),
                  label: const Text('Bayar Sekarang'),
                  style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 42)),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _cancelling ? null : () => _cancelOrder(context),
                  icon: _cancelling
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.cancel_outlined, size: 16, color: Colors.red),
                  label: Text(_cancelling ? 'Membatalkan...' : 'Batalkan Order',
                      style: const TextStyle(color: Colors.red)),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 42),
                    side: const BorderSide(color: Colors.red),
                  ),
                ),
              ],

              // Tombol cancel untuk pending biasa
              if (order.status == 'pending') ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _cancelling ? null : () => _cancelOrder(context),
                  icon: _cancelling
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.cancel_outlined, size: 16, color: Colors.red),
                  label: Text(_cancelling ? 'Membatalkan...' : 'Batalkan Order',
                      style: const TextStyle(color: Colors.red)),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 42),
                    side: const BorderSide(color: Colors.red),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _resumePayment(BuildContext context, Order order) async {
    // Web: lanjutkan bayar lewat halaman Midtrans (tidak ada WebView di browser)
    if (kIsWeb) {
      final url = order.paymentUrl;
      if (url != null && url.isNotEmpty) await launchUrl(Uri.parse(url), webOnlyWindowName: '_self');
      return;
    }
    if (order.snapToken == null) return;
    final res = await ApiClient.get(
      '/midtrans/resume-payment?order_ref=${order.orderRef}',
      auth: true,
    );
    if (!context.mounted) return;
    if (res['ok'] == true && res['snap_token'] != null) {
      final snapToken = res['snap_token'] as String;
      final snapUrl   = res['snap_url'] as String? ??
          'https://app.sandbox.midtrans.com/snap/snap.js';
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => _SnapWebView(
            snapToken: snapToken,
            snapUrl: snapUrl,
            onSuccess: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('✅ Pembayaran berhasil! eSIM sedang diproses'),
                  backgroundColor: AppTheme.success,
                ),
              );
            },
            onPending: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Pembayaran pending — cek berkala')),
              );
            },
            onClose: () => Navigator.pop(context),
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res['error'] ?? 'Gagal membuka pembayaran')),
      );
    }
  }
}

class _NotLoggedIn extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_outline, size: 64, color: AppTheme.textGrey),
            const SizedBox(height: 16),
            const Text('Masuk untuk melihat eSIM kamu',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            const Text('Histori pembelian eSIM tersimpan di akunmu',
                style: TextStyle(color: AppTheme.textGrey), textAlign: TextAlign.center),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => context.push('/login'),
              child: const Text('Masuk / Daftar'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.sim_card_outlined, size: 64, color: AppTheme.textGrey),
            const SizedBox(height: 16),
            const Text('Belum ada eSIM', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            const Text('Beli eSIM pertamamu sekarang!',
                style: TextStyle(color: AppTheme.textGrey)),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => context.go('/home'),
              child: const Text('Lihat Paket'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;
  const _ErrorView({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 48, color: AppTheme.danger),
          const SizedBox(height: 12),
          Text(error, style: const TextStyle(color: AppTheme.textGrey)),
          const SizedBox(height: 16),
          ElevatedButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ),
    );
  }
}

// ── Snap WebView untuk resume payment ────────────────────────────
class _SnapWebView extends StatefulWidget {
  final String snapToken;
  final String snapUrl;
  final VoidCallback onSuccess;
  final VoidCallback onPending;
  final VoidCallback onClose;

  const _SnapWebView({
    required this.snapToken,
    required this.snapUrl,
    required this.onSuccess,
    required this.onPending,
    required this.onClose,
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
              widget.onSuccess();
              return NavigationDecision.prevent;
            }
            if (url.contains('gohosim-pending') || url.contains('status=pending')) {
              widget.onPending();
              return NavigationDecision.prevent;
            }
            if (url.contains('gohosim-error') || url.contains('status=error')) {
              widget.onClose();
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadHtmlString(_buildSnapHtml());
  }

  String _buildSnapHtml() => '''
<!DOCTYPE html>
<html>
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <script src="${widget.snapUrl}" data-client-key=""></script>
</head>
<body style="margin:0;padding:0;background:#f5f7fa;">
<script>
  window.onload = function() {
    snap.pay('${widget.snapToken}', {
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
          onPressed: widget.onClose,
        ),
      ),
      body: WebViewWidget(controller: _ctrl),
    );
  }
}
