import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

/// Bendera negara dari emoji (contoh '🇯🇵').
/// Di web (terutama browser dalam Instagram) emoji bendera sering tidak tampil,
/// jadi dipakai gambar kecil dari /flags/xx.png. Di app tetap memakai emoji.
class FlagView extends StatelessWidget {
  final String emoji;
  final double size;
  const FlagView(this.emoji, {super.key, this.size = 28});

  static String? _iso(String emoji) {
    final r = emoji.runes.toList();
    if (r.length != 2) return null;
    const base = 0x1F1E6;
    final a = r[0] - base;
    final b = r[1] - base;
    if (a < 0 || a > 25 || b < 0 || b > 25) return null;
    return String.fromCharCodes([97 + a, 97 + b]);
  }

  @override
  Widget build(BuildContext context) {
    final code = kIsWeb ? _iso(emoji) : null;
    final fallback = Text(emoji, style: TextStyle(fontSize: size));
    if (code == null) return fallback;
    final d = size * 1.15;
    return SizedBox(
      width: d,
      height: d,
      child: Image.network(
        '/flags/$code.png',
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => fallback,
      ),
    );
  }
}
