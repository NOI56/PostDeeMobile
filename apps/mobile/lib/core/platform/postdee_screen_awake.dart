import 'dart:io';

import 'package:flutter/services.dart';

typedef ScreenAwakeSetter = Future<void> Function(bool keepOn);

/// Keeps the phone's screen on while long on-device work runs.
///
/// Clip splitting can take several minutes. When the screen turns off, the
/// app goes to the background and some Android skins (seen on HyperOS) pause
/// it, so the split stalls until the seller comes back. Only Android has a
/// native handler today; elsewhere this does nothing.
class PostDeeScreenAwake {
  PostDeeScreenAwake._();

  static const _channel =
      MethodChannel('com.postdee.postdee_mobile/screen_awake');

  /// Tests may replace this and must restore it afterwards.
  static ScreenAwakeSetter setter = _platformSetter;

  /// Never throws: a screen that turns off must not fail the work itself.
  static Future<void> set(bool keepOn) async {
    try {
      await setter(keepOn);
    } catch (_) {/* The work goes on with the system's screen timeout. */}
  }

  static Future<void> _platformSetter(bool keepOn) async {
    if (!Platform.isAndroid) return;
    await _channel
        .invokeMethod<void>('setKeepScreenOn', {'enabled': keepOn});
  }
}
