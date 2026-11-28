import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Short result sounds: one ting for success, one low tone when something
/// needs attention. The phone's silent mode decides whether it is heard.
///
/// Every play is fire-and-forget: it never delays, blocks or fails the action
/// that asked for it, and a platform without the native player stays quiet.
abstract final class PostDeeSounds {
  static const channel =
      MethodChannel('com.postdee.postdee_mobile/result_sounds');
  static const enabledKey = 'postdee_result_sounds_enabled';

  /// Several pushes can land together; the same sound waits this long before
  /// it plays again.
  static const repeatGap = Duration(milliseconds: 1500);

  /// The member's "In-app sounds" setting. True until [load] reads a saved
  /// "off".
  static final ValueNotifier<bool> enabled = ValueNotifier<bool>(true);

  static Future<void>? _loading;

  /// Bumped by every explicit choice and reset, so a slower read of the saved
  /// value never overwrites what the member just chose.
  static int _revision = 0;

  static final Map<String, DateTime> _lastPlayed = {};

  /// Reads the saved setting once. Idempotent and never throws.
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    final revision = _revision;
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = preferences.getBool(enabledKey);
      if (saved != null && revision == _revision) enabled.value = saved;
    } catch (_) {
      // Unavailable device settings keep the default: sounds stay on.
    }
  }

  /// Updates [enabled] at once, then saves the choice on the device.
  static Future<void> setEnabled(bool value) async {
    _revision += 1;
    // The member's choice wins over anything still to be read from disk.
    _loading ??= Future<void>.value();
    enabled.value = value;
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(enabledKey, value);
    } catch (_) {
      // The choice still applies until the app closes.
    }
  }

  /// Something went out as asked.
  static void success() => unawaited(_play('success'));

  /// Something failed or needs the member to look.
  static void failure() => unawaited(_play('failure'));

  static Future<void> _play(String sound) async {
    try {
      await load();
      if (!enabled.value) return;
      final now = clock.now();
      final last = _lastPlayed[sound];
      if (last != null && now.difference(last) < repeatGap) return;
      _lastPlayed[sound] = now;
      await channel.invokeMethod<bool>('play', {'sound': sound});
    } on PlatformException {
      // Optional feedback must never interrupt the action.
    } on MissingPluginException {
      // Tests and platforms without the native player.
    } catch (_) {
      // Nothing about a result sound may surface as an error.
    }
  }

  /// Forgets the load state and wait times, and turns sounds back on.
  @visibleForTesting
  static void debugReset() {
    _revision += 1;
    _loading = null;
    _lastPlayed.clear();
    enabled.value = true;
  }
}
