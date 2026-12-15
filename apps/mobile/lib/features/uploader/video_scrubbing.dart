import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

/// Turns a player's scrubbing mode on or off; true when it was done.
typedef VideoScrubbingSwitch = Future<bool> Function(
    VideoPlayerController player, bool on);

const _channel = MethodChannel('com.postdee.postdee_mobile/video_scrubbing');

/// ExoPlayer's scrubbing mode for a `video_player` player (`VideoScrubbing.kt`):
/// while it is on, the decoder keeps running between the seeks of a drag
/// instead of starting again from a keyframe for each one, and the sound is
/// skipped. Any failure answers false and the drag works as before.
Future<bool> _platformScrubbing(VideoPlayerController player, bool on) async {
  // The id the Android plugin keeps the player under. `video_player` marks
  // it for tests only; a wrong id finds no player and changes nothing.
  // ignore: invalid_use_of_visible_for_testing_member
  final playerId = player.playerId;
  if (playerId < 0) return false;
  try {
    return await _channel.invokeMethod<bool>(
            'scrubbing', {'playerId': playerId, 'on': on}) ??
        false;
  } on MissingPluginException {
    return false;
  } on PlatformException {
    return false;
  }
}

/// The phone's scrubbing switch: Android only. Tests may replace it; null
/// means plain seeks.
VideoScrubbingSwitch? videoScrubbingSwitch =
    !kIsWeb && Platform.isAndroid ? _platformScrubbing : null;

/// Keeps scrubbing mode on for at most one player at a time, and stops
/// asking once a player could not turn it on.
class VideoScrubbingMode {
  VideoScrubbingMode({VideoScrubbingSwitch? change})
      : change = change ?? videoScrubbingSwitch;

  /// Null on phones without the mode: then nothing is ever asked.
  final VideoScrubbingSwitch? change;

  VideoPlayerController? _player;
  bool _refused = false;

  /// Leaves the mode on for [player] only, or for none when null.
  Future<void> scrubWith(VideoPlayerController? player) async {
    final change = this.change;
    if (change == null) return;
    final turnOn = player != null && !_refused;
    final previous = _player;
    if (identical(previous, turnOn ? player : null)) return;
    _player = turnOn ? player : null;
    if (previous != null) await _switch(change, previous, false);
    if (turnOn && !await _switch(change, player, true)) {
      // This phone or player has no scrubbing mode: plain seeks from now on.
      _refused = true;
      if (identical(_player, player)) _player = null;
    }
  }

  /// Turns the mode off, before playing or for the last, exact seek.
  Future<void> stop() => scrubWith(null);

  /// Forgets the player without asking, when it is let go anyway.
  void forget() => _player = null;

  static Future<bool> _switch(VideoScrubbingSwitch change,
      VideoPlayerController player, bool on) async {
    try {
      return await change(player, on).timeout(const Duration(seconds: 1));
    } catch (_) {
      return false;
    }
  }
}
