import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../core/monitoring/postdee_handled_problems.dart';

/// Which decoder of the phone shows a clip, and what its video chip said
/// when it would not (`DecoderReport` in PostDee's copy of the player).
class PreviewVideoDecoder {
  const PreviewVideoDecoder({
    required this.name,
    required this.software,
    this.surface,
    this.refused,
    this.refusal,
  });

  static PreviewVideoDecoder? fromMap(Map<Object?, Object?>? map) {
    final name = map?['decoder'];
    if (map == null || name is! String) return null;
    String? text(String key) => switch (map[key]) {
          final String value => value,
          _ => null,
        };
    return PreviewVideoDecoder(
      name: name,
      software: map['software'] == true,
      surface: text('surface'),
      refused: text('refused'),
      refusal: text('refusal'),
    );
  }

  final String name;
  final bool software;
  final String? surface;
  final String? refused;
  final String? refusal;

  /// Android's software decoder plays an H.264 or HEVC clip, which every
  /// phone has a chip for. AV1 and VP9 play smoothly in software.
  bool get standsInForChip =>
      software && RegExp('avc|h264|hevc|h265').hasMatch(name.toLowerCase());
}

typedef PreviewVideoDecoderReader = Future<PreviewVideoDecoder?> Function(
    VideoPlayerController player);

const _channel = MethodChannel('com.postdee.postdee_mobile/video_scrubbing');

Future<PreviewVideoDecoder?> _readDecoder(VideoPlayerController player) async {
  try {
    return PreviewVideoDecoder.fromMap(
        await _channel.invokeMapMethod<Object?, Object?>('decoder', {
      // The id the Android plugin keeps the player under, as in
      // video_scrubbing.dart; a wrong id only finds no player.
      // ignore: invalid_use_of_visible_for_testing_member
      'playerId': player.playerId,
    }).timeout(const Duration(seconds: 1)));
  } catch (_) {
    return null;
  }
}

/// Android only; null asks nothing. Tests may replace it.
PreviewVideoDecoderReader? previewVideoDecoderReader =
    !kIsWeb && Platform.isAndroid ? _readDecoder : null;

/// The largest picture a phone that needs the software decoder plays smoothly
/// with it. A Galaxy A12 (the OPPO A15's chip) showed 41 of 120 frames of a
/// 1080x2400 clip, and the A15's owner saw 1920x1080 stutter (2026-12-19).
const _smoothSoftwarePixels = 1280 * 720;

/// A copy takes about as long as the clip, so a longer clip plays as it is.
const _longestClipCopiedForSmoothness = Duration(seconds: 60);

/// Whether a clip that opened would stutter, and is short enough to be worth
/// a small copy that plays smoothly.
bool previewWouldStutter(PreviewVideoDecoder decoder, VideoPlayerValue clip) =>
    decoder.standsInForChip &&
    clip.size.width * clip.size.height > _smoothSoftwarePixels &&
    clip.duration <= _longestClipCopiedForSmoothness;

final _label = RegExp(r'^[A-Za-z0-9._\-]{1,80}$');

/// The report that a phone's chip left a clip to the software decoder. Fixed
/// technical labels only, as in `previewOpenProblem`.
PostDeeHandledProblem previewSoftwareDecoderProblem(
    PreviewVideoDecoder decoder, VideoPlayerValue clip,
    {required bool copied}) {
  String label(String? value) => value == null
      ? 'none'
      : _label.hasMatch(value)
          ? value
          : 'other';
  return PostDeeHandledProblem('preview_software_decoder', {
    'decoder': label(decoder.name),
    'chip': label(decoder.refused),
    'chip_error': label(decoder.refusal),
    'surface': label(decoder.surface),
    'size': '${clip.size.width.round()}x${clip.size.height.round()}',
    'copied': copied ? 'yes' : 'no',
  });
}
