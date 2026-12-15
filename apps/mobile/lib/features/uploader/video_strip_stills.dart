import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../calendar/calendar_legacy_cover_frame.dart';
import 'media3_crash_guard.dart';

// Stills for the frame strips under the sliders (cover picker, clip editor,
// clip split, trim) and the crop screen (owner, 2026-12-16: the strips filled
// slowly on every slider screen). FFmpeg started a fresh run for every still
// and decoded on one CPU thread, 0.4-3 s a still on real phones. On Android
// the phone's own video pipeline reads them instead (VideoStills.kt, Media3:
// the clip stays open between stills, the nearest key frame within a
// tolerance is taken, and the GPU scales and crops); FFmpeg stays as the
// fallback and is the only reader elsewhere.

/// One still asked of the phone's own video pipeline: [width] x [height]
/// pixels, scaled to fill and cut in the middle, at [frameTimeMs]. A key
/// frame up to [toleranceMs] away may stand in; 0 means the exact frame.
@immutable
class NativeVideoStillRequest {
  const NativeVideoStillRequest({
    required this.path,
    required this.frameTimeMs,
    required this.width,
    required this.height,
    this.toleranceMs = 0,
    this.hardware = false,
  });

  final String path;
  final int frameTimeMs;
  final int width;
  final int height;
  final int toleranceMs;

  /// The phone's hardware decoders first instead of its software ones.
  final bool hardware;

  Map<String, Object> toArguments() => {
        'path': path,
        'timeMs': frameTimeMs,
        'width': width,
        'height': height,
        'toleranceMs': toleranceMs,
        'hardware': hardware,
      };
}

/// Reads one still with the phone's own video pipeline; null when it cannot.
typedef NativeVideoStillReader = Future<Uint8List?> Function(
    NativeVideoStillRequest request);

const _videoStillsChannel =
    MethodChannel('com.postdee.postdee_mobile/video_stills');

/// Media3 runs inside the app (its GPU work too), so each still is a job of
/// [Media3CrashGuard]: a phone where the app died twice during Media3 work
/// reads its stills with FFmpeg, like its renders and splits.
Future<Uint8List?> _platformVideoStill(NativeVideoStillRequest request) async {
  final guard = Media3CrashGuard.instance;
  if (!await guard.allowsMedia3()) return null;
  final job = await guard.begin();
  try {
    return await _videoStillsChannel.invokeMethod<Uint8List>(
        'still', request.toArguments());
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  } finally {
    await job.end();
  }
}

/// The phone's own still reader: Android only. Tests may replace it; null
/// means FFmpeg only.
NativeVideoStillReader? nativeVideoStillReader =
    !kIsWeb && Platform.isAndroid ? _platformVideoStill : null;

/// How long one native still may take, opening the clip included. The
/// native reader works one still at a time, so stills are sent one at a time
/// and the clock starts when a still is sent, not while it waits its turn.
/// A clip whose still takes longer goes to FFmpeg; after
/// [_maxNativeTimeouts] such stills the native reader is left unused until
/// the app restarts.
@visibleForTesting
Duration nativeVideoStillTimeout = const Duration(seconds: 6);

// Clips the native reader failed on: FFmpeg reads their stills from then on.
final _refusedPaths = <String>{};
const _maxRefusedPaths = 64;
const _maxNativeTimeouts = 2;
var _nativeTimeouts = 0;
Future<void> _nativeTurn = Future.value();

@visibleForTesting
void resetNativeVideoStillMemory() {
  _refusedPaths.clear();
  _nativeTimeouts = 0;
  _nativeTurn = Future.value();
}

/// Half the gap between neighbouring stills when [count] of them cover a
/// [durationMs] clip: a key frame that close stands in for its tile as well
/// as the exact frame, and costs one decoded frame instead of every frame
/// since the last key frame.
int stripStillToleranceMs(int durationMs, int count) =>
    count < 1 || durationMs <= 0 ? 0 : durationMs ~/ (count * 2);

/// One still of [video]: the phone's own reader first, else [fallback]
/// (FFmpeg), which also reads every later still of a clip the phone's reader
/// failed on.
Future<Uint8List?> readVideoStill(
  File video, {
  required int frameTimeMs,
  required int width,
  required int height,
  int toleranceMs = 0,
  required Future<Uint8List?> Function() fallback,
}) async {
  final native = nativeVideoStillReader;
  final path = video.absolute.path;
  bool usable() =>
      native != null &&
      _nativeTimeouts < _maxNativeTimeouts &&
      !_refusedPaths.contains(path);
  if (usable()) {
    final previous = _nativeTurn;
    final done = Completer<void>();
    _nativeTurn = done.future;
    try {
      await previous;
      // An earlier still of this clip may have failed while this one waited.
      if (usable()) {
        final bytes = await native!(NativeVideoStillRequest(
          path: path,
          frameTimeMs: frameTimeMs,
          width: width,
          height: height,
          toleranceMs: toleranceMs,
        )).timeout(nativeVideoStillTimeout);
        if (bytes != null && bytes.isNotEmpty) return bytes;
        _refuse(path);
      }
    } on TimeoutException {
      _nativeTimeouts++;
      _refuse(path);
    } catch (_) {
      _refuse(path);
    } finally {
      done.complete();
    }
  }
  return fallback();
}

void _refuse(String path) {
  if (_refusedPaths.length >= _maxRefusedPaths) _refusedPaths.clear();
  _refusedPaths.add(path);
}

/// Size of one still in the clip editor's, split screen's and trim screen's
/// strips: 9:16, cut from the middle of the frame.
const stripStillWidth = 72;
const stripStillHeight = 128;

/// One strip still of [video] at [frameTimeMs]; null when it cannot.
/// [isCurrent] stops the FFmpeg fallback once the screen or account is gone.
Future<Uint8List?> readStripStill(
  File video,
  int frameTimeMs, {
  int toleranceMs = 0,
  bool Function()? isCurrent,
}) =>
    readVideoStill(
      video,
      frameTimeMs: frameTimeMs,
      width: stripStillWidth,
      height: stripStillHeight,
      toleranceMs: toleranceMs,
      fallback: () => const FfmpegCalendarLegacyCoverFrame(
              outputWidth: stripStillWidth, outputHeight: stripStillHeight)
          .fromFile(video, frameTimeMs: frameTimeMs, isCurrent: isCurrent),
    );
