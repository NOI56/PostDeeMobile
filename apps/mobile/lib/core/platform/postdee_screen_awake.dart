import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

typedef ScreenAwakeSetter = Future<void> Function(bool keepOn);

/// Keeps the phone's screen on while long on-device work runs.
///
/// Clip splitting, preparing and uploading a post, and waiting for an AI
/// caption can each take minutes. When the screen turns off, the app goes to
/// the background and some Android skins (seen on HyperOS) pause it, so the
/// work stalls until the seller comes back. Android (MainActivity.kt) and iOS
/// (ScreenAwake in AppDelegate.swift) have a native handler; elsewhere this
/// does nothing.
class PostDeeScreenAwake {
  PostDeeScreenAwake._();

  static const _channel =
      MethodChannel('com.postdee.postdee_mobile/screen_awake');

  /// Tests may replace this and must restore it afterwards.
  static ScreenAwakeSetter setter = _platformSetter;

  static int _activeHolds = 0;

  /// The number of holds not released yet.
  @visibleForTesting
  static int get activeHolds => _activeHolds;

  /// Forgets every hold without touching the screen. Tests only.
  @visibleForTesting
  static void resetHoldsForTest() => _activeHolds = 0;

  /// Keeps the screen on until the returned hold is released.
  ///
  /// Several pieces of work may overlap (an AI caption still preparing while
  /// a post is sent, for example). The screen stays on until the last hold is
  /// released, so one finishing never lets the screen sleep under another.
  static PostDeeScreenAwakeHold hold() {
    _activeHolds += 1;
    if (_activeHolds == 1) unawaited(set(true));
    return PostDeeScreenAwakeHold._();
  }

  static void _release() {
    if (_activeHolds == 0) return;
    _activeHolds -= 1;
    if (_activeHolds == 0) unawaited(set(false));
  }

  /// Never throws: a screen that turns off must not fail the work itself.
  ///
  /// Prefer [hold], which keeps overlapping work from switching the screen
  /// off under each other.
  static Future<void> set(bool keepOn) async {
    try {
      await setter(keepOn);
    } catch (_) {/* The work goes on with the system's screen timeout. */}
  }

  static Future<void> _platformSetter(bool keepOn) async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    await _channel
        .invokeMethod<void>('setKeepScreenOn', {'enabled': keepOn});
  }
}

/// One piece of work that needs the screen on. Release it in a `finally`.
class PostDeeScreenAwakeHold {
  PostDeeScreenAwakeHold._();

  bool _released = false;

  bool get isReleased => _released;

  /// Safe to call more than once; only the first call counts.
  void release() {
    if (_released) return;
    _released = true;
    PostDeeScreenAwake._release();
  }
}
