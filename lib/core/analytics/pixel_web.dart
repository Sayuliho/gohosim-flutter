import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('fbq')
external void _fbq3(String command, String event, JSObject params);

@JS('fbq')
external void _fbq4(String command, String event, JSObject params, JSObject options);

/// Kirim event ke Meta Pixel. Aman dipanggil walau Pixel diblokir (adblock): kegagalan diabaikan.
void pixelTrack(String event, {Map<String, Object?> params = const {}, String? eventId}) {
  try {
    if (!globalContext.has('fbq')) return;
    final p = params.jsify() as JSObject;
    if (eventId == null) {
      _fbq3('track', event, p);
    } else {
      _fbq4('track', event, p, {'eventID': eventId}.jsify() as JSObject);
    }
  } catch (_) {}
}
