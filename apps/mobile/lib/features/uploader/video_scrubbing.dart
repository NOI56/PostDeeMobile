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
