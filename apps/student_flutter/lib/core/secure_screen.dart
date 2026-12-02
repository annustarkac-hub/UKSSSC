import 'package:flutter/services.dart';

/// Android FLAG_SECURE + multi-window detection via a small platform channel
/// (see android/app/src/main/kotlin/.../MainActivity.kt).
///
/// Limitations (documented for students and admins): FLAG_SECURE blocks
/// ordinary screenshots and non-secure screen capture only. It cannot stop an
/// external camera, rooted/modified devices, or every capture path.
class SecureScreen {
  const SecureScreen([this._channel = const MethodChannel('uksssc/secure_screen')]);
  final MethodChannel _channel;

  Future<void> enable() => _invoke('setSecure', {'secure': true});
  Future<void> disable() => _invoke('setSecure', {'secure': false});

  Future<bool> isInMultiWindow() async {
    try {
      return await _channel.invokeMethod<bool>('isInMultiWindow') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> _invoke(String m, Map<String, Object?> args) async {
    try {
      await _channel.invokeMethod<void>(m, args);
    } on MissingPluginException {
      // non-Android platforms / tests
    } on PlatformException {
      // ignore: best effort
    }
  }
}

class NoopSecureScreen extends SecureScreen {
  const NoopSecureScreen();
  @override
  Future<void> enable() async {}
  @override
  Future<void> disable() async {}
  @override
  Future<bool> isInMultiWindow() async => false;
}
