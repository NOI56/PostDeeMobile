import 'dart:async';

import 'package:flutter/services.dart';

import 'clip_segmenter.dart' show ClipSegmentTask;
import 'media3_crash_guard.dart';

/// Android's own media engine (Media3 Transformer) renders a video on the
/// phone's video hardware and GPU: one or more clipped pieces, each with an
/// optional crop, scaled to one size, at an exact constant frame rate, with
/// an optional logo and black padding. It is the first try for the app's
/// full renders (watermark, per-channel publish files, clip editor export);
/// FFmpeg stays the fallback and the only engine on other platforms.
///
/// The Kotlin side is `MediaRenderer.kt`. This file is the contract both
/// sides follow; keep them in step.

/// Turns the whole native render path off (kill switch for a bad release).
const bool nativeMediaRenderEnabled = true;

/// The MethodChannel the Android app registers in `MediaRenderer.kt`.
const nativeMediaRenderChannel =
    MethodChannel('com.postdee.postdee_mobile/media_render');

/// How each piece's picture fills [MediaRenderRequest.width] x
/// [MediaRenderRequest.height].
enum MediaRenderFit {
  /// Scaled to exactly that size, like FFmpeg's `scale=W:H`.
  stretch,

  /// Scaled to fit inside it, keeping its shape, centred on black.
  fit,

  /// Scaled to exactly that size when the picture's shape is within
  /// `publishPictureShapeTolerance` (1%) of it, like [stretch]; a picture of
  /// any other shape is fitted on black like [fit], never squeezed. The
  /// publish files use this: their size is planned from the source's shape,
  /// so a wrong reading of that shape costs black bars, not a squeezed post.
  fitWhenShapeDiffers,
}

/// What happens to the sound.
enum MediaRenderAudioMode {
  /// The source's AAC is kept as it is (one item only).
  copy,

  /// Encoded again as AAC at [MediaRenderAudio.bitsPerSecond].
  aac,

  /// No sound track in the output.
  none,
}

/// A crop of the upright picture, as fractions (0 to 1) of its width and
/// height, measured from the top left.
class MediaRenderCrop {
  const MediaRenderCrop({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final double left;
  final double top;
  final double width;
  final double height;

  Map<String, Object> toArguments() =>
      {'left': left, 'top': top, 'width': width, 'height': height};
}

/// One clipped piece of a source file, in the order it is played. An end
/// past the source's end (a probed length rounded up) is cut to the
/// source's end; the frame grid plans that shorter length.
class MediaRenderItem {
  const MediaRenderItem({
    required this.inputPath,
    required this.startMicroseconds,
    required this.endMicroseconds,
    this.crop,
  });

  final String inputPath;
  final int startMicroseconds;
  final int endMicroseconds;
  final MediaRenderCrop? crop;

  Map<String, Object> toArguments() => {
        'inputPath': inputPath,
        'startUs': startMicroseconds,
        'endUs': endMicroseconds,
        if (crop != null) 'crop': crop!.toArguments(),
      };
}

class MediaRenderAudio {
  const MediaRenderAudio({
    required this.mode,
    this.bitsPerSecond = 192000,
    this.sampleRate,
    this.channels,
    this.silenceForSilentItems = false,
  });

  static const none = MediaRenderAudio(mode: MediaRenderAudioMode.none);

  final MediaRenderAudioMode mode;
  final int bitsPerSecond;

  /// 16000, 44100 or 48000; null keeps the source's rate.
  final int? sampleRate;

  /// 1 or 2; null keeps the source's channels.
  final int? channels;

  /// A piece without sound gets silence, so the output has one continuous
  /// sound track (clip editor joins).
  final bool silenceForSilentItems;

  Map<String, Object> toArguments() => {
        'mode': mode.name,
        'bitrate': bitsPerSecond,
        if (sampleRate != null) 'sampleRate': sampleRate!,
        if (channels != null) 'channels': channels!,
        'silenceForSilentItems': silenceForSilentItems,
      };
}

/// A PNG logo drawn over the picture (before any padding), anchored to its
/// bottom-right corner: the watermark.
class MediaRenderOverlay {
  const MediaRenderOverlay({
    required this.pngPath,
    required this.widthPx,
    required this.marginRightPx,
    required this.marginBottomPx,
    required this.alpha,
  });

  final String pngPath;

  /// The logo's drawn width in output pixels; its height keeps its shape.
  final int widthPx;
  final int marginRightPx;
  final int marginBottomPx;

  /// 0 (invisible) to 1 (opaque).
  final double alpha;

  Map<String, Object> toArguments() => {
        'pngPath': pngPath,
        'widthPx': widthPx,
        'marginRightPx': marginRightPx,
        'marginBottomPx': marginBottomPx,
        'alpha': alpha,
      };
}

/// One render. The output is H.264 in MP4, no B-frames, at exactly
/// [frameRate] frames per second (frames repeated or dropped to the nearest
/// source frame, like FFmpeg's `fps` filter), SDR only.
class MediaRenderRequest {
  const MediaRenderRequest({
    required this.id,
    required this.outputPath,
    required this.items,
    required this.fit,
    required this.width,
    required this.height,
    required this.frameRate,
    required this.videoBitsPerSecond,
    required this.audio,
    this.canvasWidth,
    this.canvasHeight,
    this.overlay,
  });

  /// 1 to 64 characters; used for progress and cancel.
  final String id;

  /// Absolute `.mp4` path that does not exist yet; its folder exists.
  final String outputPath;

  /// 1 to 32 pieces.
  final List<MediaRenderItem> items;
  final MediaRenderFit fit;

  /// The picture size, even numbers from 2 to 4096.
  final int width;
  final int height;

  /// The output frame, when larger than the picture: the picture is centred
  /// on black where FFmpeg's `pad=W:H:(ow-iw)/2:(oh-ih)/2` puts it (offsets
  /// rounded down to even). Even numbers, at least the picture size, at most
  /// 4096.
  final int? canvasWidth;
  final int? canvasHeight;

  /// 1 to 120.
  final int frameRate;

  /// 100,000 to 100,000,000.
  final int videoBitsPerSecond;
  final MediaRenderAudio audio;
  final MediaRenderOverlay? overlay;

  /// The output frame's size (the canvas when there is one).
  int get outputWidth => canvasWidth ?? width;
  int get outputHeight => canvasHeight ?? height;

  Map<String, Object> toArguments() => {
        'id': id,
        'outputPath': outputPath,
        'items': [for (final item in items) item.toArguments()],
        'fit': fit.name,
        'width': width,
        'height': height,
        if (canvasWidth != null) 'canvasWidth': canvasWidth!,
        if (canvasHeight != null) 'canvasHeight': canvasHeight!,
        'frameRate': frameRate,
        'videoBitrate': videoBitsPerSecond,
        'audio': audio.toArguments(),
        if (overlay != null) 'overlay': overlay!.toArguments(),
      };
}

/// What the native renderer reported. A success still has to pass
/// `runCheckedMedia3Render`'s checks before the file is used.
class MediaRenderResult {
  const MediaRenderResult({
    required this.ok,
    this.error,
    this.message,
    this.videoEncoder,
    this.frames,
    this.elapsed,
  });

  final bool ok;

  /// A short code such as `cancelled`, `unavailable`, `unsupported_hdr`,
  /// `unsupported_format`, `bad_args` or a Media3 error code name. Never
  /// holds a file path.
  final String? error;

  /// Up to 200 characters, never a file path. Diagnostics only.
  final String? message;
  final String? videoEncoder;
  final int? frames;
  final Duration? elapsed;

  bool get cancelled => error == 'cancelled';

  static const unavailable = MediaRenderResult(ok: false, error: 'unavailable');
}

/// What the native renderer can do on this phone; null when it is missing.
class MediaRenderCapabilities {
  const MediaRenderCapabilities({
    required this.version,
    required this.constantFrameRate,
    required this.overlay,
  });

  final int version;
  final bool constantFrameRate;
  final bool overlay;
}

/// A running native render: its result, its progress (0 to 1, or null when
/// the engine cannot say yet) and a cancel that stops only this render.
class MediaRenderTask {
  const MediaRenderTask({required this.task, required this.progress});

  final ClipSegmentTask<MediaRenderResult> task;
  final Future<double?> Function() progress;
}

typedef NativeMediaRenderer = Future<MediaRenderTask> Function(
    MediaRenderRequest request);

typedef NativeMediaRenderCapabilitiesReader = Future<MediaRenderCapabilities?>
    Function();

String? _shortText(Object? value, int limit) {
  if (value is! String || value.isEmpty) return null;
  return value.length > limit ? value.substring(0, limit) : value;
}

/// Reads what the native renderer supports, or null when there is none
/// (iOS, web, tests, an old Android build) or it is switched off
/// ([enabled] is the kill switch; tests may turn it off), or after the app
/// died during a Media3 job in this build ([Media3CrashGuard]).
Future<MediaRenderCapabilities?> readNativeMediaRenderCapabilities(
    {MethodChannel channel = nativeMediaRenderChannel,
    bool enabled = nativeMediaRenderEnabled,
    Media3CrashGuard? guard}) async {
  if (!enabled) return null;
  if (!await (guard ?? Media3CrashGuard.instance).allowsMedia3()) return null;
  try {
    final reply =
        await channel.invokeMapMethod<String, Object?>('capabilities');
    if (reply == null) return null;
    final version = reply['version'];
    return MediaRenderCapabilities(
      version: version is int ? version : 0,
      constantFrameRate: reply['cfr'] == true,
      overlay: reply['overlay'] == true,
    );
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}

/// Starts [request] on Android's Media3 engine. A missing or failing native
/// side is reported as a failed result, never thrown, so the caller can fall
/// back to FFmpeg. With the kill switch ([enabled]) off, or once [guard]
/// blocks Media3 on this phone, nothing native runs; otherwise the guard
/// marks the render as running until the native side answers.
Future<MediaRenderTask> startNativeMediaRender(MediaRenderRequest request,
    {MethodChannel channel = nativeMediaRenderChannel,
    bool enabled = nativeMediaRenderEnabled,
    Media3CrashGuard? guard}) async {
  final result = () async {
    if (!enabled) return MediaRenderResult.unavailable;
    final crashGuard = guard ?? Media3CrashGuard.instance;
    if (!await crashGuard.allowsMedia3()) return MediaRenderResult.unavailable;
    final running = await crashGuard.begin();
    try {
      final reply = await channel.invokeMapMethod<String, Object?>(
          'render', request.toArguments());
      if (reply == null) return MediaRenderResult.unavailable;
      final ok = reply['ok'] == true;
      final frames = reply['frames'];
      final elapsedMs = reply['elapsedMs'];
      return MediaRenderResult(
        ok: ok,
        error: ok ? null : (_shortText(reply['error'], 80) ?? 'unknown'),
        message: _shortText(reply['message'], 200),
        videoEncoder: _shortText(reply['videoEncoder'], 80),
        frames: frames is int ? frames : null,
        elapsed: elapsedMs is int ? Duration(milliseconds: elapsedMs) : null,
      );
    } on MissingPluginException {
      return MediaRenderResult.unavailable;
    } on PlatformException catch (error) {
      return MediaRenderResult(ok: false, error: 'platform_${error.code}');
    } finally {
      await running.end();
    }
  }();
  return MediaRenderTask(
    task: ClipSegmentTask(
      result: result,
      cancel: () async {
        try {
          await channel.invokeMethod<void>('cancel', {'id': request.id});
        } on MissingPluginException {
          // Nothing native is running.
        } on PlatformException {
          // Cancel is best effort; the result still arrives once.
        }
      },
    ),
    progress: () async {
      try {
        final percent =
            await channel.invokeMethod<int>('progress', {'id': request.id});
        if (percent == null || percent < 0) return null;
        return percent.clamp(0, 100) / 100;
      } on MissingPluginException {
        return null;
      } on PlatformException {
        return null;
      }
    },
  );
}
