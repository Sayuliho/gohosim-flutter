// Pelacakan Meta Pixel. Hanya aktif di web; di APK semua panggilan tidak melakukan apa-apa.
export 'pixel_stub.dart' if (dart.library.js_interop) 'pixel_web.dart';
