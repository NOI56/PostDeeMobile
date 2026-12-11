import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import '../clip_segmenter.dart' show clipSegmentNativeProbe;
import '../native_media_render.dart';
import '../platform_publish_preflight.dart' show PublishMediaMetadata;

// The Smart AI caption preview made by Android's Media3 engine on the
// phone's video hardware instead of FFmpeg's software decoder: the same
// preview (one picture a second, the short side at 480 px, mono 16 kHz
// sound at 64 kbps), as H.264. It is only for clips whose keyframes are too
// far apart for FFmpeg's keyframes-only decode, where FFmpeg must decode
// every frame in software; FFmpeg stays the fallback.

/// The preview's short side, as FFmpeg's `scale=480:480:...increase` makes.
const captionPreviewShortSide = 480;

/// One picture a second: enough for the AI, which samples video at that rate.
const captionPreviewFrameRate = 1;

/// The preview's H.264 bitrate: one detailed 480 px picture a second.
const captionPreviewVideoBitsPerSecond = 300000;

/// The caption sound quality (16 kHz mono at 64 kbps), as Standard sends.
const captionPreviewAudioBitsPerSecond = 64000;

/// How long Media3 may take before the preview falls back to FFmpeg: a
/// fixed start-up allowance plus half the clip's length.
Duration captionPreviewMedia3Timeout(double durationSeconds) => Duration(
    milliseconds: 20000 + (durationSeconds * 500).round().clamp(0, 600000));

/// The preview size for an upright [width] x [height] source: the short side
/// at [captionPreviewShortSide], the long side scaled to keep the shape, both
/// even. Null when the size is unknown or unusable.
({int width, int height})? captionPreviewSize(int? width, int? height) {
  if (width == null || height == null || width <= 0 || height <= 0) {
    return null;
  }
  final short = math.min(width, height);
  final long = math.max(width, height);
  var scaledLong = (long * captionPreviewShortSide / short).round();
  if (scaledLong.isOdd) scaledLong += 1;
  // The native renderer takes sides up to 4096.
  if (scaledLong > 4096) return null;
  return width <= height
      ? (width: captionPreviewShortSide, height: scaledLong)
      : (width: scaledLong, height: captionPreviewShortSide);
}

/// The Media3 request for the whole of [inputPath] as a caption preview.
MediaRenderRequest captionPreviewMedia3Request({
  required String id,
  required String inputPath,
  required String outputPath,
  required double durationSeconds,
  required bool hasAudio,
  required int width,
  required int height,
}) =>
    MediaRenderRequest(
      id: id,
      outputPath: outputPath,
      items: [
        MediaRenderItem(
          inputPath: inputPath,
          startMicroseconds: 0,
          // Rounded up so the last picture is never cut off; Media3 stops at
          // the source's real end.
          endMicroseconds:
              (durationSeconds * Duration.microsecondsPerSecond).ceil(),
        ),
      ],
      fit: MediaRenderFit.fitWhenShapeDiffers,
      width: width,
      height: height,
      frameRate: captionPreviewFrameRate,
      videoBitsPerSecond: captionPreviewVideoBitsPerSecond,
      audio: hasAudio
          ? const MediaRenderAudio(
              mode: MediaRenderAudioMode.aac,
              bitsPerSecond: captionPreviewAudioBitsPerSecond,
              sampleRate: 16000,
              channels: 1,
            )
          : MediaRenderAudio.none,
    );

/// Reads a video's upright size, length and sound; null when unreadable.
typedef CaptionPreviewMediaProbe = Future<PublishMediaMetadata?> Function(
    String path);

Future<PublishMediaMetadata?> _nativeMediaProbe(String path) async {
  final task = await clipSegmentNativeProbe(path);
  return (await task.result)?.metadata;
}

/// Makes the caption preview of [source] at [output] with Media3. True only
/// when Media3 rendered it and the file passed a light check (a picture, the
/// sound when the source has sound, and about the source's length); false
/// whenever FFmpeg should make it instead. Never throws; a cancel through
/// [whenCancelled] stops the render and answers false.
Future<bool> renderCaptionPreviewWithMedia3(
  File source,
  File output, {
  Future<void>? whenCancelled,
  NativeMediaRenderCapabilitiesReader? readCapabilities,
  CaptionPreviewMediaProbe? probe,
  NativeMediaRenderer? render,
  Duration Function(double durationSeconds)? timeoutFor,
}) async {
  try {
    final capabilities =
        await (readCapabilities ?? readNativeMediaRenderCapabilities)();
    if (capabilities == null || !capabilities.constantFrameRate) return false;
    final read = probe ?? _nativeMediaProbe;
    final media = await read(source.path);
    final duration = media?.durationSeconds;
    final pixelShape = media?.pixelAspectRatio;
    if (media == null ||
        !media.hasVideo ||
        // Stretched pixels (a squeezed clip) stay with FFmpeg.
        (pixelShape != null && (pixelShape - 1).abs() > .01) ||
        duration == null ||
        !duration.isFinite ||
        duration <= 0) {
      return false;
    }
    final size = captionPreviewSize(media.width, media.height);
    if (size == null) return false;

    final task =
        await (render ?? startNativeMediaRender)(captionPreviewMedia3Request(
      id: 'caption-preview-${DateTime.now().microsecondsSinceEpoch}',
      inputPath: source.path,
      outputPath: output.path,
      durationSeconds: duration,
      hasAudio: media.hasAudio,
      width: size.width,
      height: size.height,
    ));
    var stopped = false;
    void stop() {
      if (stopped) return;
      stopped = true;
      unawaited(task.task.cancel().catchError((Object _) {}));
    }

    unawaited(whenCancelled?.then((_) => stop()));
    final result = await task.task.result.timeout(
        (timeoutFor ?? captionPreviewMedia3Timeout)(duration), onTimeout: () {
      stop();
      return const MediaRenderResult(ok: false, error: 'timeout');
    });
    if (!result.ok || stopped) return false;
    if (!await output.exists() || await output.length() <= 0) return false;

    final made = await read(output.path);
    final madeDuration = made?.durationSeconds;
    return made != null &&
        made.hasVideo &&
        (!media.hasAudio || made.hasAudio) &&
        madeDuration != null &&
        (madeDuration - duration).abs() <= math.max(1.5, duration * .05);
  } catch (_) {
    return false;
  }
}
