import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/auth/auth_session.dart';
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

/// How long one native still may take, opening the clip included. A clip
/// whose still takes longer goes to FFmpeg; after [_maxNativeTimeouts] such
/// stills the native reader is left unused until the app restarts.
@visibleForTesting
Duration nativeVideoStillTimeout = const Duration(seconds: 6);

// Clips the native reader failed on: FFmpeg reads their stills from then on.
final _refusedPaths = <String>{};
const _maxRefusedPaths = 64;
const _maxNativeTimeouts = 2;
var _nativeTimeouts = 0;

// The native reader works on one still at a time (Media3 runs one frame
// extraction at a time), and on real phones it and FFmpeg each took about
// 0.2-0.3 s a still (Test Lab, 2026-12-16). So a still asked for while the
// native reader is busy goes to FFmpeg at once: the two work side by side.
var _nativeBusy = false;

/// Stills already read, newest last, so a screen opened again, or another
/// screen showing the same clip, shows them at once.
final _memory = <String, Uint8List>{};
const _maxRememberedStills = 400;

@visibleForTesting
void resetNativeVideoStillMemory() {
  _refusedPaths.clear();
  _nativeTimeouts = 0;
  _nativeBusy = false;
  _memory.clear();
}

/// Half the gap between neighbouring stills when [count] of them cover a
/// [durationMs] clip: a key frame that close stands in for its tile as well
/// as the exact frame, and costs one decoded frame instead of every frame
/// since the last key frame.
int stripStillToleranceMs(int durationMs, int count) =>
    count < 1 || durationMs <= 0 ? 0 : durationMs ~/ (count * 2);

/// The order to read [count] strip stills in: the middle first, then the
/// middles of the halves, and so on, so the whole strip has pictures near
/// every tile early and fills in from there.
List<int> spreadStillOrder(int count) {
  final order = <int>[];
  final seen = <int>{};
  var spans = <(int, int)>[(0, count)];
  while (spans.isNotEmpty) {
    final next = <(int, int)>[];
    for (final (start, end) in spans) {
      if (start >= end) continue;
      final middle = (start + end) ~/ 2;
      if (seen.add(middle)) order.add(middle);
      next
        ..add((start, middle))
        ..add((middle + 1, end));
    }
    spans = next;
  }
  return order;
}

// A still read near its time (a key frame) is kept apart from an exact one.
String _memoryKey(
        String path, int width, int height, int frameTimeMs, bool exact) =>
    '$path|$width|$height|$frameTimeMs|${exact ? 'exact' : 'near'}';

String? _fileVersion(File video) {
  try {
    final stat = video.statSync();
    return '${stat.size}|${stat.modified.microsecondsSinceEpoch}';
  } catch (_) {
    return null;
  }
}

void _remember(String key, Uint8List bytes) {
  _memory.remove(key);
  _memory[key] = bytes;
  while (_memory.length > _maxRememberedStills) {
    _memory.remove(_memory.keys.first);
  }
}

/// One still of [video]: a remembered one, else the phone's own reader when
/// it is free, else [fallback] (FFmpeg), which also reads every later still
/// of a clip the phone's reader failed on.
Future<Uint8List?> readVideoStill(
  File video, {
  required int frameTimeMs,
  required int width,
  required int height,
  int toleranceMs = 0,
  required Future<Uint8List?> Function() fallback,
}) async {
  final path = video.absolute.path;
  final version = _fileVersion(video);
  // Remembered stills belong to the account that read them.
  final owner = PostDeeAuthSessionStore.instance.session.userId;
  final key = version == null
      ? null
      : _memoryKey(
          '$owner|$path|$version', width, height, frameTimeMs, toleranceMs <= 0);
  if (key != null) {
    final remembered = _memory[key];
    if (remembered != null) {
      _remember(key, remembered);
      return remembered;
    }
  }
  final bytes = await _read(path,
      frameTimeMs: frameTimeMs,
      width: width,
      height: height,
      toleranceMs: toleranceMs,
      fallback: fallback);
  if (key != null && bytes != null && bytes.isNotEmpty) _remember(key, bytes);
  return bytes;
}

Future<Uint8List?> _read(
  String path, {
  required int frameTimeMs,
  required int width,
  required int height,
  required int toleranceMs,
  required Future<Uint8List?> Function() fallback,
}) async {
  final native = nativeVideoStillReader;
  if (native != null &&
      !_nativeBusy &&
      _nativeTimeouts < _maxNativeTimeouts &&
      !_refusedPaths.contains(path)) {
    _nativeBusy = true;
    var timedOut = false;
    try {
      final bytes = await native(NativeVideoStillRequest(
        path: path,
        frameTimeMs: frameTimeMs,
        width: width,
        height: height,
        toleranceMs: toleranceMs,
      )).timeout(nativeVideoStillTimeout);
      if (bytes != null && bytes.isNotEmpty) return bytes;
      _refuse(path);
    } on TimeoutException {
      timedOut = true;
      _nativeTimeouts++;
      _refuse(path);
    } catch (_) {
      _refuse(path);
    } finally {
      // A still that timed out may still be running natively; the reader is
      // only offered again once two such stills have not stopped it.
      if (!timedOut || _nativeTimeouts < _maxNativeTimeouts) {
        _nativeBusy = false;
      }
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
      fallback: () => FfmpegCalendarLegacyCoverFrame(
              outputWidth: stripStillWidth,
              outputHeight: stripStillHeight,
              keyframeSeek: toleranceMs > 0)
          .fromFile(video, frameTimeMs: frameTimeMs, isCurrent: isCurrent),
    );
