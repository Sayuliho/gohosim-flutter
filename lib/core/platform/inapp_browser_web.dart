import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// True kalau halaman dibuka di browser bawaan aplikasi (Instagram, Facebook, TikTok, LINE, WeChat).
/// Browser seperti ini tidak meneruskan tautan pemasangan eSIM ke pengaturan HP.
bool isInAppBrowser() {
  try {
    final nav = globalContext.getProperty('navigator'.toJS) as JSObject;
    final ua = (nav.getProperty('userAgent'.toJS) as JSString).toDart;
    return RegExp(r'Instagram|FBAN|FBAV|FB_IAB|FBIOS|TikTok|musical_ly|Line/|MicroMessenger', caseSensitive: false).hasMatch(ua);
  } catch (_) {
    return false;
  }
}
