import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('gsTrack')
external void _gsTrack(String name, JSObject params);

/// Kirim event ke PostHog (gsTrack ada di web/index.html).
void phTrack(String event, {Map<String, Object?> params = const {}}) {
  try {
    if (!globalContext.has('gsTrack')) return;
    _gsTrack(event, params.jsify() as JSObject);
  } catch (_) {}
}

@JS('fbq')
external void _fbq3(String command, String event, JSObject params);

@JS('fbq')
external void _fbq4(String command, String event, JSObject params, JSObject options);

/// Kirim event ke Meta Pixel. Aman dipanggil walau Pixel diblokir (adblock): kegagalan diabaikan.
void pixelTrack(String event, {Map<String, Object?> params = const {}, String? eventId}) {
  // Teruskan ke PostHog juga, walau Pixel diblokir.
  if (event == 'InitiateCheckout') phTrack('mulai_checkout', params: params);
  if (event == 'Purchase') phTrack('pembelian', params: params);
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
