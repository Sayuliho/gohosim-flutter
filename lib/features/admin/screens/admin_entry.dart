// Layar admin hanya dikompilasi untuk aplikasi HP (dart.library.io ada).
// Di build web, yang dipakai adalah stub kosong sehingga kode admin tidak ikut terkirim ke browser.
export 'admin_stub.dart' if (dart.library.io) 'admin_dashboard_screen.dart';
