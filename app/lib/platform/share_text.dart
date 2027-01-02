import 'package:flutter/services.dart';

const _channel = MethodChannel('app.tend/system');

/// Opens the phone's own list of places to send [text]. False when there is
/// none (the web, or a phone that refused), so the caller can copy it instead.
Future<bool> shareText(String text) async {
  try {
    return await _channel.invokeMethod<bool>('share', text) ?? false;
  } on MissingPluginException {
    return false;
  } on PlatformException {
    return false;
  }
}
