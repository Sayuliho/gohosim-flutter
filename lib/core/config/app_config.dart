import 'package:flutter/foundation.dart' show kIsWeb;
import '../api/api_client.dart';

/// Nomor build app ini. Naikkan angka ini setiap kali merilis APK yang perlu
/// dipaksakan ke pengguna (dibandingkan dengan "Versi minimum app" di dashboard).
const int kAppBuild = 1;

/// Pengaturan tampilan yang diatur dari dashboard (GET /config), tanpa rilis ulang.
/// Dibaca sekali saat app/toko dibuka. Kalau gagal dibaca, nilai bawaan di bawah dipakai.
class AppConfig {
  static Set<int> gb = {1, 3, 5, 10, 20, 30};
  static Set<int> days = {3, 5, 7, 10, 15, 30};
  static int minBuild = 0;
  static String announcement = '';

  /// Paksa update hanya berlaku di app Android; toko web selalu versi terbaru.
  static bool get updateRequired => !kIsWeb && minBuild > kAppBuild;

  static Set<int> _ints(dynamic v) {
    if (v is! List) return {};
    return v.map((e) => e is num ? e.toInt() : int.tryParse('$e') ?? 0).where((n) => n > 0).toSet();
  }

  static Future<void> load() async {
    try {
      final res = await ApiClient.get('/config').timeout(const Duration(seconds: 4));
      if (res['ok'] != true) return;
      final g = _ints(res['gb']);
      final d = _ints(res['days']);
      if (g.isNotEmpty) gb = g;
      if (d.isNotEmpty) days = d;
      minBuild = (res['min_build'] is num) ? (res['min_build'] as num).toInt() : 0;
      announcement = (res['announcement'] as String? ?? '').trim();
    } catch (_) {
      // Pakai nilai bawaan
    }
  }
}
