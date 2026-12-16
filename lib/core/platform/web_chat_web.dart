import 'dart:js_interop';
import 'dart:js_interop_unsafe';

bool get webChatAvailable => true;

/// Membuka jendela chat Tawk.to (fungsi `gohoOpenChat` didefinisikan di web/index.html).
/// Aman dipanggil walau Tawk.to belum termuat atau diblokir adblock: kegagalan diabaikan.
void openWebChat() {
  try {
    if (globalContext.has('gohoOpenChat')) {
      globalContext.callMethod('gohoOpenChat'.toJS);
    }
  } catch (_) {}
}
