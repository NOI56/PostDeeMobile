import 'dart:async';

import 'package:flutter/services.dart';

import 'clip_segmenter.dart' show ClipSegmentTask;
import 'media3_crash_guard.dart';

/// How Android's own media engine (Media3 Transformer) makes a part.
enum NativeClipCutMode {
  /// Re-encodes only the frames from the cut to the next keyframe and copies
  /// the rest of the source unchanged, so the part keeps the source's size,
  /// frame rate and bitrate.
  copy,

  /// Decodes and encodes the whole part on the phone's video hardware and
  /// GPU, at the size, frame rate and bitrate the split asks for.
  transcode,
}

/// One part for the native cutter. Times are microseconds of the source.
class NativeClipCutRequest {
  const NativeClipCutRequest({
    required this.id,
    required this.inputPath,
    required this.outputPath,
    required this.startMicroseconds,
    required this.endMicroseconds,
    required this.mode,
    required this.videoBitsPerSecond,
    this.width,
    this.height,
    this.frameRate,
    this.dropFrames = false,
    this.audioBitsPerSecond,
  });

  final String id;
  final String inputPath;
  final String outputPath;
  final int startMicroseconds;
  final int endMicroseconds;
  final NativeClipCutMode mode;
  final int videoBitsPerSecond;

  /// Transcode only: the upright output size, frame rate and audio bitrate.
  final int? width;
  final int? height;
  final int? frameRate;
  final bool dropFrames;
  final int? audioBitsPerSecond;

  Map<String, Object> toArguments() => {
        'id': id,
        'inputPath': inputPath,
        'outputPath': outputPath,
        'startUs': startMicroseconds,
        'endUs': endMicroseconds,
        'mode': mode.name,
        'videoBitrate': videoBitsPerSecond,
        if (mode == NativeClipCutMode.transcode) ...{
          'width': width!,
          'height': height!,
          'frameRate': frameRate!,
          'dropFrames': dropFrames,
          'audioBitrate': audioBitsPerSecond!,
        },
      };
}

/// What the native cutter reported. A success still has to pass the
/// split's own file checks before it becomes a part.
class NativeClipCutResult {
  const NativeClipCutResult({
    required this.ok,
    this.optimization,
    this.error,
    this.videoEncoder,
  });

  final bool ok;

  /// Media3's trim optimization outcome, for example `SUCCEEDED`.
  final String? optimization;

  /// A short error code such as `ERROR_CODE_ENCODER_INIT_FAILED`,
  /// `cancelled` or `unavailable`. Never contains file paths.
  final String? error;
  final String? videoEncoder;

  static const unavailable =
      NativeClipCutResult(ok: false, error: 'unavailable');
}

/// A running native cut: its result, its progress (0 to 1, or null when the
/// engine cannot say yet) and a cancel that stops only this cut.
class NativeClipCutTask {
  const NativeClipCutTask({
    required this.task,
    required this.progress,
  });

  final ClipSegmentTask<NativeClipCutResult> task;
  final Future<double?> Function() progress;
}

typedef NativeClipCutter = Future<NativeClipCutTask> Function(
    NativeClipCutRequest request);

/// The MethodChannel the Android app registers in `ClipCutter.kt`.
const nativeClipCutterChannel =
    MethodChannel('com.postdee.postdee_mobile/clip_cutter');

/// Starts [request] on Android's Media3 engine. A missing or failing native
/// side is reported as a failed result, never thrown, so the split can fall
/// back to FFmpeg. Once [guard] blocks Media3 on this phone nothing native
/// runs; otherwise it marks the cut as running until the native side
/// answers.
Future<NativeClipCutTask> startNativeClipCut(NativeClipCutRequest request,
    {MethodChannel channel = nativeClipCutterChannel,
    Media3CrashGuard? guard}) async {
  final result = () async {
    final crashGuard = guard ?? Media3CrashGuard.instance;
    if (!await crashGuard.allowsMedia3()) {
      return NativeClipCutResult.unavailable;
    }
    final running = await crashGuard.begin();
    try {
      final reply = await channel.invokeMapMethod<String, Object?>(
          'cut', request.toArguments());
      if (reply == null) return NativeClipCutResult.unavailable;
      final ok = reply['ok'] == true;
      String? text(String key) {
        final value = reply[key];
        if (value is! String || value.isEmpty) return null;
        return value.length > 80 ? value.substring(0, 80) : value;
      }

      return NativeClipCutResult(
        ok: ok,
        optimization: text('optimization'),
        error: ok ? null : (text('error') ?? 'unknown'),
        videoEncoder: text('videoEncoder'),
      );
    } on MissingPluginException {
      return NativeClipCutResult.unavailable;
    } on PlatformException catch (error) {
      return NativeClipCutResult(ok: false, error: 'platform_${error.code}');
    } finally {
      await running.end();
    }
  }();
  return NativeClipCutTask(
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
        return (percent.clamp(0, 100)) / 100;
      } on MissingPluginException {
        return null;
      } on PlatformException {
        return null;
      }
    },
  );
}
