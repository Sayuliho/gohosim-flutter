import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

/// Di web layar lebar, batasi isi halaman selebar [maxWidth] dan letakkan di tengah.
/// Di HP (lebar <= 600) dan di aplikasi, halaman tampil apa adanya.
class PageFrame extends StatelessWidget {
  final double maxWidth;
  final Widget child;

  const PageFrame({super.key, this.maxWidth = 480, required this.child});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (!kIsWeb || mq.size.width <= 600 || mq.size.width <= maxWidth) return child;
    return ColoredBox(
      color: const Color(0xFFE6ECEF),
      child: Center(
        child: SizedBox(
          width: maxWidth,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              boxShadow: [BoxShadow(color: Color(0x22000000), blurRadius: 24)],
            ),
            child: ClipRect(
              child: MediaQuery(
                data: mq.copyWith(size: Size(maxWidth, mq.size.height)),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
