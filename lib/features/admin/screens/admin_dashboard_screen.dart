import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/api/api_client.dart';
import '../../../shared/theme/app_theme.dart';

// ── Midtrans fee calculator ───────────────────────────────────────
// Biaya yang KITA tanggung (bukan yang kena ke tamu)
// VA/echannel: Rp 4.000 flat + PPN 11% = Rp 4.440
// QRIS: 0.7% dari harga jual (inkl PPN 11%)
// GoPay: 2% dari harga jual
// Kartu kredit: 2.9% + Rp 2.000 (jarang, estimasi)
// Null/unknown: tampilkan "?" — kita tidak tahu
int? midtransFee(String? paymentType, int priceIdr) {
  if (paymentType == null) return null;
  final p = paymentType.toLowerCase();
  if (p == 'bank_transfer' || p == 'echannel') {
    return (4000 * 1.11).round(); // 4.440
  }
  if (p == 'qris') {
    return (priceIdr * 0.007).round();
  }
  if (p == 'gopay' || p == 'shopeepay' || p == 'dana' || p == 'ovo') {
    return (priceIdr * 0.02).round();
  }
  if (p == 'credit_card' || p == 'cimb_clicks' || p == 'bca_klikpay') {
    return (priceIdr * 0.029 + 2000).round();
  }
  return null; // unknown
}

String paymentLabel(String? paymentType) {
  if (paymentType == null) return '-';
  switch (paymentType.toLowerCase()) {
    case 'bank_transfer': return 'VA Bank';
    case 'echannel':      return 'VA Mandiri';
    case 'qris':          return 'QRIS';
    case 'gopay':         return 'GoPay';
    case 'shopeepay':     return 'ShopeePay';
    case 'dana':          return 'DANA';
    case 'ovo':           return 'OVO';
    case 'credit_card':   return 'Kartu Kredit';
    default:              return paymentType;
  }
}

final _idr = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);

class AdminDashboardScreen extends StatefulWidget {
  final String adminToken;
  const AdminDashboardScreen({super.key, required this.adminToken});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  List<Map<String, dynamic>> _orders = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    final res = await ApiClient.getAdmin('/admin/orders', token: widget.adminToken);
    if (!mounted) return;
    if (res['ok'] == true) {
      final list = List<Map<String, dynamic>>.from(res['orders'] ?? []);
      setState(() { _orders = list; _loading = false; });
    } else {
      setState(() { _error = res['error'] ?? 'Gagal memuat data'; _loading = false; });
    }
  }

  // Hitung totals
  Map<String, int> get _totals {
    int totalJual = 0, totalModal = 0, totalFee = 0, totalProfit = 0, feeUnknown = 0;
    for (final o in _orders) {
      final priceIdr = (o['price_idr'] ?? 0) as int;
      final modal = (priceIdr / 1.20).round();
      final fee = midtransFee(o['payment_type'] as String?, priceIdr);
      totalJual  += priceIdr;
      totalModal += modal;
      if (fee != null) {
        totalFee   += fee;
        totalProfit += priceIdr - modal - fee;
      } else {
        feeUnknown++;
        totalProfit += priceIdr - modal; // estimasi tanpa fee
      }
    }
    return {
      'jual': totalJual, 'modal': totalModal,
      'fee': totalFee, 'profit': totalProfit, 'unknown': feeUnknown,
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard Profit'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error_outline, size: 48, color: AppTheme.danger),
                    const SizedBox(height: 12),
                    Text(_error!, style: const TextStyle(color: AppTheme.textGrey)),
                    const SizedBox(height: 16),
                    ElevatedButton(onPressed: _load, child: const Text('Coba lagi')),
                  ],
                ))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _SummaryCard(totals: _totals, orderCount: _orders.length),
                      const SizedBox(height: 16),
                      Text(
                        '${_orders.length} Transaksi (active/processing/expired)',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      const SizedBox(height: 8),
                      ..._orders.map((o) => _OrderProfitCard(order: o)),
                    ],
                  ),
                ),
    );
  }
}

// ── Summary Card (totals) ─────────────────────────────────────────
class _SummaryCard extends StatelessWidget {
  final Map<String, int> totals;
  final int orderCount;
  const _SummaryCard({required this.totals, required this.orderCount});

  @override
  Widget build(BuildContext context) {
    final unknown = totals['unknown'] ?? 0;
    return Card(
      color: AppTheme.primary.withOpacity(0.07),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Ringkasan Total', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const Divider(height: 20),
            _SumRow('Total Penjualan', totals['jual']!, Colors.black87),
            _SumRow('Total Modal', totals['modal']!, Colors.orange.shade700),
            _SumRow('Total Fee Midtrans', totals['fee']!, Colors.red.shade400),
            const Divider(height: 16),
            _SumRow('Profit Bersih*', totals['profit']!, AppTheme.success, bold: true),
            if (unknown > 0) ...[
              const SizedBox(height: 8),
              Text(
                '* $unknown transaksi tanpa data metode bayar — fee tidak dihitung untuk itu.',
                style: TextStyle(fontSize: 11, color: Colors.orange.shade700),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SumRow extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  final bool bold;
  const _SumRow(this.label, this.value, this.color, {this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TextStyle(
            fontSize: 13, color: color,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          ))),
          Text(_idr.format(value), style: TextStyle(
            fontSize: 13, color: color,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          )),
        ],
      ),
    );
  }
}

// ── Per-order card ────────────────────────────────────────────────
class _OrderProfitCard extends StatelessWidget {
  final Map<String, dynamic> order;
  const _OrderProfitCard({required this.order});

  @override
  Widget build(BuildContext context) {
    final priceIdr   = (order['price_idr']  ?? 0) as int;
    final payType    = order['payment_type'] as String?;
    final modal      = (priceIdr / 1.20).round();
    final fee        = midtransFee(payType, priceIdr);
    final profit     = fee != null ? priceIdr - modal - fee : null;
    final country    = (order['country'] ?? '').toString().toUpperCase();
    final dataGb     = (order['data_gb'] ?? 0) as num;
    final days       = (order['duration_days'] ?? 0) as int;
    final dataLabel  = dataGb <= 0 ? 'Unlimited' : '${dataGb % 1 == 0 ? dataGb.toInt() : dataGb} GB';
    final dateStr    = order['created_at'] != null
        ? DateFormat('dd MMM yy HH:mm').format(DateTime.tryParse(order['created_at']) ?? DateTime.now())
        : '-';
    final status     = (order['status'] ?? '').toString();

    Color statusColor = status == 'active' ? AppTheme.success
        : status == 'processing' ? AppTheme.accent : AppTheme.textGrey;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$country  •  $dataLabel / $days hr',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      Text('#${order['order_ref'] ?? '-'}',
                          style: const TextStyle(fontSize: 11, color: AppTheme.textGrey, fontFamily: 'monospace')),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(status, style: TextStyle(fontSize: 11, color: statusColor, fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(height: 2),
                    Text(dateStr, style: const TextStyle(fontSize: 10, color: AppTheme.textGrey)),
                  ],
                ),
              ],
            ),
            const Divider(height: 14),
            // Profit breakdown
            _ProfitRow('Harga Jual', priceIdr, Colors.black87),
            _ProfitRow('Modal (÷1.2)', -modal, Colors.orange.shade700),
            _ProfitRow(
              'Fee Midtrans (${paymentLabel(payType)})',
              fee != null ? -fee : null,
              Colors.red.shade400,
              unknown: fee == null,
            ),
            const Divider(height: 10),
            _ProfitRow(
              'Profit Bersih',
              profit,
              profit != null
                  ? (profit >= 0 ? AppTheme.success : AppTheme.danger)
                  : AppTheme.textGrey,
              bold: true,
              unknown: profit == null,
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfitRow extends StatelessWidget {
  final String label;
  final int? value;
  final Color color;
  final bool bold;
  final bool unknown;
  const _ProfitRow(this.label, this.value, this.color, {this.bold = false, this.unknown = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TextStyle(
            fontSize: 12, color: color,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          ))),
          Text(
            unknown ? '?' : (value != null ? _idr.format(value!) : '-'),
            style: TextStyle(
              fontSize: 12, color: unknown ? Colors.orange.shade600 : color,
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}
