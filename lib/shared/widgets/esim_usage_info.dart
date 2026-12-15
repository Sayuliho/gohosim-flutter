import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Info sekilas pemakaian eSIM (status + kuota). Datanya snapshot dari server yang diperbarui
/// berkala, BUKAN real time, jadi selalu ditampilkan bersama catatan itu.
/// [usage] = objek `usage` dari API: state, data_total_mb, data_used_mb, expires_at, checked_at.
class EsimUsageInfo extends StatelessWidget {
  final Map<String, dynamic>? usage;
  const EsimUsageInfo({Key? key, required this.usage}) : super(key: key);

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

  static String _fmtMb(num mb) {
    if (mb >= 1024) {
      final gb = mb / 1024;
      return '${gb.toStringAsFixed(gb >= 10 ? 0 : 1)} GB';
    }
    return '${mb.round()} MB';
  }

  static String _fmtDate(String? iso, {bool withTime = false}) {
    final d = DateTime.tryParse(iso ?? '');
    if (d == null) return '';
    final l = d.toLocal();
    final base = '${l.day} ${_months[l.month - 1]}${withTime ? '' : ' ${l.year}'}';
    if (!withTime) return base;
    final hh = l.hour.toString().padLeft(2, '0');
    final mm = l.minute.toString().padLeft(2, '0');
    return '$base, $hh.$mm';
  }

  @override
  Widget build(BuildContext context) {
    final u = usage;
    if (u == null) return const SizedBox.shrink();
    final state = (u['state'] ?? 'unknown').toString();

    String label;
    Color color;
    IconData icon;
    switch (state) {
      case 'not_installed':
        label = 'Belum dipasang';
        color = AppTheme.warning;
        icon = Icons.download_for_offline_outlined;
        break;
      case 'installed':
        label = 'Terpasang';
        color = AppTheme.primary;
        icon = Icons.sim_card_outlined;
        break;
      case 'in_use':
        label = 'Sedang dipakai';
        color = AppTheme.success;
        icon = Icons.network_cell;
        break;
      case 'used_up':
        label = 'Kuota habis';
        color = AppTheme.danger;
        icon = Icons.data_usage;
        break;
      case 'expired':
        label = 'Masa aktif berakhir';
        color = AppTheme.textGrey;
        icon = Icons.timer_off_outlined;
        break;
      default:
        // Status tidak jelas dari supplier: jangan menebak, tampilkan catatan saja
        return const SizedBox.shrink();
    }

    final double total = (u['data_total_mb'] as num?)?.toDouble() ?? 0.0;
    final double used = (u['data_used_mb'] as num?)?.toDouble() ?? 0.0;
    final bool hasQuota = total > 0 && u['data_used_mb'] != null;
    final double ratio = hasQuota ? (used / total).clamp(0.0, 1.0).toDouble() : 0.0;
    final expires = _fmtDate(u['expires_at']?.toString());
    final checked = _fmtDate(u['checked_at']?.toString(), withTime: true);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color)),
        ]),
        if (hasQuota && state != 'expired') ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 7,
              backgroundColor: color.withOpacity(0.15),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Terpakai ± ${_fmtMb(used)} dari ${_fmtMb(total)} • sisa ± ${_fmtMb((total - used).clamp(0.0, total).toDouble())}',
            style: const TextStyle(fontSize: 12, color: AppTheme.textDark),
          ),
        ],
        if (expires.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(state == 'not_installed' ? 'Pasang sebelum $expires' : 'Masa aktif sampai $expires', style: const TextStyle(fontSize: 12, color: AppTheme.textGrey)),
        ],
        const SizedBox(height: 6),
        Text(
          checked.isNotEmpty
              ? 'Info sekilas, tidak real time. Terakhir diperbarui $checked. Untuk angka terbaru, cek di pengaturan eSIM di HP kamu.'
              : 'Info sekilas, tidak real time. Untuk angka terbaru, cek di pengaturan eSIM di HP kamu.',
          style: const TextStyle(fontSize: 11, color: AppTheme.textGrey),
        ),
      ]),
    );
  }
}
