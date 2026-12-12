// Deteksi browser bawaan aplikasi (Instagram, Facebook, TikTok, dll). Hanya relevan di web; di APK selalu false.
export 'inapp_browser_stub.dart' if (dart.library.js_interop) 'inapp_browser_web.dart';
