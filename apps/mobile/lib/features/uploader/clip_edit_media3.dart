import 'dart:math' as math;

import 'clip_edit_export.dart';
import 'media3_render_check.dart';
import 'native_media_render.dart';
import 'publish_video_plan.dart';

/// The shortest duration tolerance a native edit render is held to; each
/// extra piece may add up to one frame at a seam, up to
/// [clipEditExportDurationToleranceSeconds].
const clipEditNativeDurationToleranceSeconds = 0.25;

/// A native render of a clip edit and what its output must be.
typedef ClipEditNativePlan = ({
  MediaRenderRequest request,
  Media3RenderExpectation expect,
});

int _microseconds(double seconds) =>
    ((seconds.isFinite ? math.max(0.0, seconds) : 0.0) * 1000000).round();

/// The same piece of the upright frame [clipEditExportArguments] keeps.
MediaRenderCrop? clipEditNativeCrop(ClipEditExportInput input) {
  final kept = clipEditExportCrop(input.crop);
  if (kept == null) return null;
  return MediaRenderCrop(
      left: kept.left, top: kept.top, width: kept.width, height: kept.height);
}

/// The native render of SDR [inputs] that matches the FFmpeg export graph:
/// the pieces in order (the same start and length FFmpeg reads), each with
/// its crop, fitted with black bars into [width] x [height], at a constant
/// [frameRate] and [videoBitsPerSecond], with AAC 48 kHz stereo sound and
/// silence for a silent piece. Its expectation compares the first and last
/// piece's middle frame with today's FFmpeg filter for that piece.
ClipEditNativePlan clipEditNativePlan({
  required String id,
  required String outputPath,
  required List<ClipEditExportInput> inputs,
  required int width,
  required int height,
  required int frameRate,
  required int videoBitsPerSecond,
  int? maxSizeBytes,
}) {
  final items = <MediaRenderItem>[];
  final references = <Media3ReferenceFrame>[];
  var durationSeconds = 0.0;
  for (var index = 0; index < inputs.length; index++) {
    final input = inputs[index];
    final start = _microseconds(input.startSeconds);
    items.add(MediaRenderItem(
      inputPath: input.path,
      startMicroseconds: start,
      endMicroseconds: start + _microseconds(input.durationSeconds),
      crop: clipEditNativeCrop(input),
    ));
    if (index == 0 || index == inputs.length - 1) {
      final middle = math.max(0.0, input.durationSeconds) / 2;
      references.add(Media3ReferenceFrame(
        sourcePath: input.path,
        sourceSeconds: start / 1000000 + middle,
        ffmpegVideoFilter:
            clipEditExportPictureFilter(input, width: width, height: height),
        outputSeconds: durationSeconds + middle,
      ));
    }
    durationSeconds += math.max(0.0, input.durationSeconds);
  }
  return (
    request: MediaRenderRequest(
      id: id,
      outputPath: outputPath,
      items: items,
      fit: MediaRenderFit.fit,
      width: width,
      height: height,
      frameRate: frameRate,
      videoBitsPerSecond: videoBitsPerSecond,
      audio: const MediaRenderAudio(
        mode: MediaRenderAudioMode.aac,
        bitsPerSecond: publishAudioBitsPerSecond,
        sampleRate: 48000,
        channels: 2,
        silenceForSilentItems: true,
      ),
    ),
    expect: Media3RenderExpectation(
      width: width,
      height: height,
      frameRate: frameRate,
      durationSeconds: durationSeconds,
      durationToleranceSeconds: math.min(
          clipEditExportDurationToleranceSeconds,
          clipEditNativeDurationToleranceSeconds +
              (inputs.length - 1) / math.max(1, frameRate)),
      hasAudio: true,
      audioSampleRate: 48000,
      audioChannels: 2,
      maxSizeBytes: maxSizeBytes,
      references: references,
    ),
  );
}
