import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../shared/theme/app_theme.dart';

/// Ditampilkan di app Android bila versi app lebih lama dari "Versi minimum app" di dashboard.
class UpdateRequiredScreen extends StatelessWidget {
  const UpdateRequiredScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.system_update, size: 64, color: AppTheme.primary),
                const SizedBox(height: 18),
                const Text('Perbarui aplikasi', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                const Text(
                  'Versi GohoSIM di HP kamu sudah terlalu lama. Perbarui dulu supaya pembelian dan eSIM kamu berjalan lancar.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.textGrey, height: 1.5),
                ),
                const SizedBox(height: 22),
                ElevatedButton(
                  onPressed: () => launchUrl(
                    Uri.parse('https://play.google.com/store/apps/details?id=com.gohosim.app'),
                    mode: LaunchMode.externalApplication,
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    minimumSize: const Size(220, 48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Perbarui sekarang', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
