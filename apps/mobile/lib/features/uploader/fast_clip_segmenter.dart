import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit_config.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffprobe_session.dart';
import 'package:ffmpeg_kit_flutter_new_video/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/monitoring/postdee_analytics.dart';
import 'clip_segmenter.dart';
import 'native_clip_cutter.dart';
import 'platform_publish_preflight.dart';
import 'publish_video_plan.dart';

/// Which engine made a part.
enum ClipSplitEngine {
  /// Android Media3: only the frames up to the first keyframe are encoded
  /// again, the rest is copied from the source.
  copy,

  /// Android Media3: the whole part is encoded on the video hardware.
  transcode,

  /// FFmpeg, the engine every platform has. It is the fallback.
  ffmpeg,
}

/// What one split did, for analytics. Counts and short codes only, never
/// file names, paths or clip content.
class ClipSplitEngineReport {
  const ClipSplitEngineReport({
    required this.firstEngine,
    required this.copyParts,
    required this.transcodeParts,
    required this.ffmpegParts,
    required this.joinedParts,
    required this.skipReason,
    required this.fallbackReason,
    required this.succeeded,
    this.optimization,
    this.elapsed = Duration.zero,
    this.splitSeconds = 0,
    this.diagnostics = const [],
  });

  final ClipSplitEngine firstEngine;
  final int copyParts;
  final int transcodeParts;
  final int ffmpegParts;

  /// FFmpeg parts made by joining pieces that were encoded once.
  final int joinedParts;

  /// Why copying was not tried for this source (for example `hdr` or
  /// `copy_bitrate`), or `none`.
  final String skipReason;

  /// Why a Media3 attempt was abandoned (`native_error`, `check_failed`,
  /// `timeout`, `unavailable`), or `none`.
  final String fallbackReason;
  final bool succeeded;

  /// Media3's trim optimization result for the first copy attempt.
  final String? optimization;

  /// How long the whole split took, and how many seconds of video its parts
  /// hold, so the speed per phone model can be compared.
  final Duration elapsed;
  final double splitSeconds;

  /// What each engine attempt did and why a check failed, for test builds'
  /// local log only. Never sent anywhere; never holds paths or file names.
  final List<String> diagnostics;
}

/// An FFmpeg run whose log is read (picture and decode checks).
class ClipCheckRun {
  const ClipCheckRun({required this.succeeded, this.output = ''});
  final bool succeeded;
  final String output;
}

typedef ClipCheckRunner = Future<ClipSegmentTask<ClipCheckRun>> Function(
    List<String> arguments);

Future<ClipSegmentTask<ClipCheckRun>> _nativeCheck(
    List<String> arguments) async {
  final session = await FFmpegSession.create(arguments);
  final id = session.getSessionId();
  if (id == null) throw StateError('Missing clip check session');
  final result = () async {
    await FFmpegKitConfig.ffmpegExecute(session);
    final succeeded = ReturnCode.isSuccess(await session.getReturnCode());
    final output = await session.getOutput() ?? '';
    return ClipCheckRun(
      succeeded: succeeded,
      output: output.length > 65536
          ? output.substring(output.length - 65536)
          : output,
    );
  }();
  return ClipSegmentTask(result: result, cancel: () => FFmpegKit.cancel(id));
}

/// Keyframe positions (seconds from the start of the file) of the first
/// video stream inside [windows] (start and end seconds), or null.
typedef ClipKeyframeReader = Future<ClipSegmentTask<List<double>?>> Function(
    String path, List<(double, double)> windows);

Future<ClipSegmentTask<List<double>?>> _nativeKeyframes(
    String path, List<(double, double)> windows) async {
  final session = await FFprobeSession.create([
    '-v',
    'error',
    '-select_streams',
    'v:0',
    '-read_intervals',
    windows
        .map((window) => '${window.$1.toStringAsFixed(3)}%'
            '${window.$2.toStringAsFixed(3)}')
        .join(','),
    '-show_entries',
    'packet=pts_time,flags:format=start_time',
    '-of',
    'csv=p=0',
    '-i',
    path,
  ]);
  final id = session.getSessionId();
  if (id == null) throw StateError('Missing keyframe probe session');
  final result = () async {
    await FFmpegKitConfig.ffprobeExecute(session);
    if (!ReturnCode.isSuccess(await session.getReturnCode())) return null;
    return parseClipKeyframes(await session.getOutput() ?? '');
  }();
  return ClipSegmentTask(result: result, cancel: () => FFmpegKit.cancel(id));
}

/// Reads FFprobe's `packet=pts_time,flags:format=start_time` CSV: keyframe
/// packet times less the file's start time, without repeats.
List<double>? parseClipKeyframes(String output) {
  final packets = <double>{};
  var startTime = 0.0;
  for (final raw in const LineSplitter().convert(output)) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final fields = line.split(',');
    if (fields.length == 1) {
      final value = double.tryParse(fields.single);
      if (value != null && value.isFinite) startTime = value;
      continue;
    }
    final time = double.tryParse(fields.first);
    if (time == null || !time.isFinite) continue;
    if (fields[1].contains('K')) packets.add(time);
  }
  return [
    for (final time in packets)
      if (time - startTime >= -.0005) math.max(0.0, time - startTime),
  ]..sort();
}

/// Probes an output and counts the pictures decoded in its first two
/// seconds from the video stream alone. Media3's MP4 muxer writes sound in
/// chunks ahead of the picture, and an FFprobe read over all streams stops at
/// the first packet past two seconds, which counted a complete Media3 part
/// as 101 of its 117 frames on a POCO M6 Pro and rejected it.
Future<ClipSegmentTask<ClipSegmentProbeResult?>> _nativeOutputProbe(
    String path) async {
  var cancelled = false;
  ClipSegmentTask<ClipSegmentProbeResult?>? info;
  int? countId;
  final result = () async {
    info = await clipSegmentNativeProbe(path);
    final probed = await info!.result;
    if (probed == null || cancelled) return probed;
    final session = await FFprobeSession.create([
      '-v',
      'error',
      '-select_streams',
      'v:0',
      '-count_frames',
      '-read_intervals',
      '0%+2',
      '-show_entries',
      'stream=nb_read_frames',
      '-of',
      'csv=p=0',
      '-i',
      path,
    ]);
    countId = session.getSessionId();
    if (cancelled) return null;
    await FFmpegKitConfig.ffprobeExecute(session);
    final counted = ReturnCode.isSuccess(await session.getReturnCode())
        ? int.tryParse(
            RegExp(r'\d+').firstMatch(await session.getOutput() ?? '')?[0] ??
                '')
        : null;
    // No count fails the start check, as an unreadable file should.
    return ClipSegmentProbeResult(
        metadata: probed.metadata,
        decodedPrefixFrameCount: counted,
        videoReorderFrames: probed.videoReorderFrames);
  }();
  return ClipSegmentTask(
    result: result,
    cancel: () async {
      cancelled = true;
      await info?.cancel();
      final id = countId;
      if (id != null) await FFmpegKit.cancel(id);
    },
  );
}

/// How many video frames (packets) the file at path has between start and
/// start + seconds, counted from the file's start like the cut points, or
/// null. Reads packet times only; nothing is decoded.
typedef ClipFrameCounter = Future<ClipSegmentTask<int?>> Function(
    String path, double start, double seconds);

Future<ClipSegmentTask<int?>> _nativeFrameCount(
    String path, double start, double seconds) async {
  final session = await FFprobeSession.create([
    '-v',
    'error',
    '-select_streams',
    'v:0',
    '-read_intervals',
    ('${math.max(0.0, start - 2).toStringAsFixed(3)}%'
        '${(start + seconds + .5).toStringAsFixed(3)}'),
    '-show_entries',
    'packet=pts_time,flags:format=start_time',
    '-of',
    'csv=p=0',
    '-i',
    path,
  ]);
  final id = session.getSessionId();
  if (id == null) throw StateError('Missing frame count session');
  final result = () async {
    await FFmpegKitConfig.ffprobeExecute(session);
    if (!ReturnCode.isSuccess(await session.getReturnCode())) return null;
    return countClipFrames(await session.getOutput() ?? '',
        start: start, seconds: seconds);
  }();
  return ClipSegmentTask(result: result, cancel: () => FFmpegKit.cancel(id));
}

/// Counts the packets of FFprobe's `packet=pts_time,flags:format=start_time`
/// CSV whose time from the file start lies in [start, start + seconds).
int countClipFrames(String output,
    {required double start, required double seconds}) {
  final times = <double>{};
  var startTime = 0.0;
  for (final raw in const LineSplitter().convert(output)) {
    final fields = raw.trim().split(',');
    if (fields.length == 1) {
      final value = double.tryParse(fields.single);
      if (value != null && value.isFinite) startTime = value;
      continue;
    }
    final time = double.tryParse(fields.first);
    if (time != null && time.isFinite) times.add(time);
  }
  return times
      .map((time) => time - startTime)
      .where((time) => time >= start - .0005 && time < start + seconds - .0005)
      .length;
}

/// A frame of every Media3 part is compared with the same moment of the
/// source (SSIM over all planes at 256x256). Wrong rotation, broken colours
/// or garbage frames score far below this; ordinary encoding stays well
/// above it.
const clipPictureCheckMinimumSimilarity = 0.5;

/// Pieces shorter than this are not worth encoding separately.
const clipSplitMinimumPieceSeconds = 2.0;

/// The draft store accepts a part this far from its range's length.
const _partDurationTolerance = 1 / 30 + .025;

const _ticksPerSecond = 1000000;

int _ticks(double seconds) => (seconds * _ticksPerSecond).round();

/// The pieces that cover overlapping [ranges] exactly once: every range is
/// cut at every other range's start and end. Returns null when that saves
/// nothing (no overlap), when a piece would be shorter than
/// [clipSplitMinimumPieceSeconds], or when there would be too many pieces.
///
/// For example Facebook's 3 parts and YouTube's 2 parts of a 3:40 clip are
/// 5 encodes covering the clip twice; their 4 pieces cover it once, and each
/// part is then joined from one or two pieces without encoding again.
List<ClipSegmentRange>? clipSplitPieces(List<ClipSegmentRange> ranges) {
  if (ranges.length < 2) return null;
  final cuts = <int>{};
  for (final range in ranges) {
    cuts
      ..add(_ticks(range.startSeconds))
      ..add(_ticks(range.endSeconds));
  }
  final sorted = cuts.toList()..sort();
  final pieces = <ClipSegmentRange>[];
  for (var index = 0; index + 1 < sorted.length; index++) {
    final start = sorted[index];
    final end = sorted[index + 1];
    final covered = ranges.any((range) =>
        _ticks(range.startSeconds) <= start && _ticks(range.endSeconds) >= end);
    if (!covered) continue;
    final seconds = (end - start) / _ticksPerSecond;
    if (seconds < clipSplitMinimumPieceSeconds) return null;
    pieces.add(ClipSegmentRange(
      index: pieces.length,
      startSeconds: start / _ticksPerSecond,
      endSeconds: end / _ticksPerSecond,
      minimumDurationSeconds: 0,
      maximumDurationSeconds: seconds + 1,
    ));
  }
  if (pieces.length > 64) return null;
  final rangeSeconds =
      ranges.fold<double>(0, (sum, range) => sum + range.durationSeconds);
  final pieceSeconds =
      pieces.fold<double>(0, (sum, piece) => sum + piece.durationSeconds);
  // Joining costs a little; only worth it when it saves real encoding.
  if (pieceSeconds > rangeSeconds - 1) return null;
  return pieces;
}

/// The pieces that make up [range], in order, or null when they do not
/// cover it exactly.
List<ClipSegmentRange>? clipSplitPiecesFor(
    ClipSegmentRange range, List<ClipSegmentRange> pieces) {
  final start = _ticks(range.startSeconds);
  final end = _ticks(range.endSeconds);
  final inside = pieces
      .where((piece) =>
          _ticks(piece.startSeconds) >= start &&
          _ticks(piece.endSeconds) <= end)
      .toList()
    ..sort((a, b) => a.startSeconds.compareTo(b.startSeconds));
  if (inside.isEmpty || _ticks(inside.first.startSeconds) != start) {
    return null;
  }
  for (var index = 1; index < inside.length; index++) {
    if (_ticks(inside[index].startSeconds) !=
        _ticks(inside[index - 1].endSeconds)) {
      return null;
    }
  }
  return _ticks(inside.last.endSeconds) == end ? inside : null;
}

/// How many source frames Media3 turns into one picture of a part, or null
/// when it cannot make the part at all.
///
/// Media3's frame dropper keeps the frame nearest each step of its target
/// rate, which in effect keeps every n-th frame: 120 FPS becomes 60, but
/// 40 FPS stays 40 (asking for 30 keeps every frame) and 70 FPS stays 70.
/// So a source up to 60 FPS keeps all its frames (1), a faster one keeps
/// every n-th frame when that lands between 54 and 60.5 FPS, and any other
/// rate (70, 90, 100 or 144 FPS) is left to FFmpeg (null).
int? clipNativeFrameStep(double? fps) {
  if (fps == null || fps <= _maxPartFps) return 1;
  final step = (fps / 60).round();
  final rate = fps / step;
  return rate <= _maxPartFps && rate >= .9 * 60 ? step : null;
}

/// The highest average frame rate a part may have (platforms take 60).
const _maxPartFps = 60.5;

/// How far past its range a Media3 part may run and still have its last
/// picture cut back ([FastClipSegmenter._trimLastPicture]); anything longer
/// is not a held picture and fails the part's length check.
const _maxLastPictureHoldSeconds = 1.0;

/// How far past a chosen cut Media3 encodes a part of a source with
/// B-frames, before the extra is cut off by a stream copy
/// ([FastClipSegmenter._cutBack]). Media3 stops reading at the first frame
/// past the end in decode order, which is the reference frame the B-frames
/// shown just before the cut need, so those pictures were lost: a part cut
/// at 20.4 s came out 20.300 s on every Test Lab phone, failed its length
/// check, and the whole split was made again on FFmpeg (12-15 s lost).
const _reorderedEndPadSeconds = .5;

/// How far a source's video rate may exceed the encode rate and still be
/// copied: a CapCut export at 8.05 Mbps against 8 Mbps took 82 s to encode
/// on a POCO M6 Pro and about 12 s to copy.
const clipSplitCopyBitrateAllowance = 1.1;

/// Whether the MP4 at [path] has its index (`moov`) before its media
/// (`mdat`), so it can be read from the start ("fast start", which Meta asks
/// for). False when the media comes first or the top-level boxes cannot be
/// read. Only box headers are read.
Future<bool> mp4IndexAtFront(String path) async {
  RandomAccessFile? file;
  try {
    file = await File(path).open();
    final length = await file.length();
    var position = 0;
    for (var boxes = 0; boxes < 64 && position + 8 <= length; boxes++) {
      await file.setPosition(position);
      final header = await file.read(16);
      if (header.length < 8) return false;
      var size = header[0] << 24 | header[1] << 16 | header[2] << 8 | header[3];
      final type = String.fromCharCodes(header, 4, 8);
      if (type == 'moov') return true;
      if (type == 'mdat') return false;
      if (size == 1) {
        // A 64-bit size follows the type.
        if (header.length < 16) return false;
        size = 0;
        for (var index = 8; index < 16; index++) {
          size = size << 8 | header[index];
        }
      }
      // Size 0 runs to the end of the file, so nothing follows it.
      if (size < 8) return false;
      position += size;
    }
    return false;
  } catch (_) {
    return false;
  } finally {
    try {
      await file?.close();
    } catch (_) {/* Read only. */}
  }
}

/// How Media3 may make this split's parts, decided from the source alone.
class _NativePlan {
  const _NativePlan({
    required this.copy,
    required this.transcode,
    required this.reason,
    required this.size,
    required this.frameRate,
    required this.videoBitsPerSecond,
    required this.sourceBitsPerSecond,
    required this.frameStep,
    required this.reordersFrames,
  });

  final bool copy;
  final bool transcode;

  /// The source has B-frames, so an encoded part is made past a chosen cut
  /// and cut back ([_reorderedEndPadSeconds]).
  final bool reordersFrames;

  /// Why copy (or both) cannot be used, or `none`.
  final String reason;
  final ({int width, int height}) size;
  final int frameRate;
  final int videoBitsPerSecond;
  final int? sourceBitsPerSecond;

  /// Media3 keeps every [frameStep]-th source frame ([clipNativeFrameStep]).
  final int frameStep;
  bool get dropFrames => frameStep > 1;

  ClipSplitEngine? get first => copy
      ? ClipSplitEngine.copy
      : (transcode ? ClipSplitEngine.transcode : null);
}

class _Progress {
  _Progress(this.request, this.total, this.totalSeconds);

  final ClipSegmentRequest request;
  final int total;
  final double totalSeconds;
  var _completed = 0;
  var _partFraction = 0.0;
  var _overall = 0.0;
  var _reportedParts = 0;
  var _attempt = 1;
  var _methodChanged = false;

  /// Starts the current part's percent over from [completed] finished parts
  /// when the split moves to the next engine. Without it the part the
  /// failed engine had reached 99% on stayed at 99% for the whole redo (seen
  /// on a POCO M6 Pro: about 95 s with no visible change). [methodChanged]
  /// says a faster engine could not make the current part, so the display
  /// can explain why its percent dropped; it clears once that part is done.
  /// The overall work never goes back.
  void restart(
      {required int completed,
      required double overall,
      bool methodChanged = false}) {
    _completed = completed.clamp(0, total);
    _partFraction = 0;
    _attempt = 1;
    _methodChanged = methodChanged && _completed < total;
    report(_completed, 0, overall);
  }

  /// Reports [completed] finished parts, the current part's [partFraction]
  /// and [overall] work. The part percent goes back only when the current
  /// part starts another [attempt] (see also [restart]); finished parts and
  /// [overall] never go back.
  void report(int completed, double partFraction, double overall,
      {int attempt = 1}) {
    completed = completed.clamp(0, total);
    partFraction = partFraction.clamp(0.0, .99).toDouble();
    if (completed > _completed) {
      _completed = completed;
      _partFraction = completed == total ? 0 : partFraction;
      _attempt = attempt;
      _methodChanged = false;
    } else if (completed == _completed) {
      if (attempt != _attempt) {
        // The part is made again (or, for pieces, the next piece follows
        // one that was): its percent starts over.
        _attempt = attempt;
        _partFraction = partFraction;
      } else if (partFraction > _partFraction) {
        _partFraction = partFraction;
      }
    }
    _overall = math.max(_overall, overall.clamp(0.0, 1.0).toDouble());
    final working = _completed < total;
    try {
      request.onPartProgress?.call(ClipSegmentProgress(
        completedParts: _completed,
        totalParts: total,
        partFraction: _partFraction,
        overallFraction: _overall,
        partAttempt: working ? _attempt : 1,
        methodChanged: working && _methodChanged,
      ));
    } catch (_) {/* A progress display must never stop the split. */}
    while (_reportedParts < _completed) {
      _reportedParts += 1;
      try {
        request.onProgress?.call(_reportedParts, total);
      } catch (_) {/* Display only. */}
    }
  }
}

/// Splits a clip with the fastest engine that produces a verified part.
///
/// On Android it first asks Media3 to copy each part (exact cuts, only a few
/// frames encoded), or to encode it on the video hardware when the part must
/// change size, frame rate or bitrate. Every Media3 part is probed, decoded
/// at its seams and compared with the source picture; any failure moves
/// that part and every later one to the next engine, ending with FFmpeg.
/// FFmpeg encodes overlapping channel plans once, as pieces, and joins the
/// pieces into parts.
///
/// Creates local files only. It never uploads, posts, or spends quota.
class FastClipSegmenter {
  FastClipSegmenter({
    UploaderClipSegmenter? ffmpeg,
    NativeClipCutter? nativeCut,
    bool? isAndroid,
    bool? isIOS,
    ClipSegmentProbe? probe,
    ClipSegmentProbe? probeOutput,
    ClipSegmentRunner? run,
    ClipCheckRunner? check,
    ClipKeyframeReader? readKeyframes,
    ClipFrameCounter? countFrames,
    Future<void> Function(File file, String label)? keepRejected,
    ClipSegmentDirectoryCreator? createTemporaryDirectory,
    void Function(ClipSplitEngineReport report)? onReport,
    Future<bool> Function(String path)? readIndexAtFront,
    this.nativeTimeout,
    this.probeTimeout = const Duration(seconds: 30),
    this.checkTimeout = const Duration(seconds: 90),
    this.joinTimeout = const Duration(minutes: 5),
    this.cancelTimeout = const Duration(seconds: 2),
    this.cancellationPollInterval = const Duration(milliseconds: 100),
    this.progressPollInterval = const Duration(milliseconds: 500),
    this.stallTimeout = publishRenderStallTimeout,
  })  : isAndroid = isAndroid ?? Platform.isAndroid,
        isIOS = isIOS ?? Platform.isIOS,
        _ffmpeg = ffmpeg ?? FfmpegClipSegmenter().call,
        _nativeCut =
            nativeCut ?? (Platform.isAndroid ? startNativeClipCut : null),
        _probe = probe ?? clipSegmentNativeProbe,
        _probeOutput = probeOutput ?? probe ?? _nativeOutputProbe,
        _run = run ?? clipSegmentNativeRender,
        _check = check ?? _nativeCheck,
        _readKeyframes = readKeyframes ?? _nativeKeyframes,
        _countFrames = countFrames ?? _nativeFrameCount,
        _keepRejected = keepRejected ??
            (!kReleaseMode && Platform.isAndroid ? _keepRejectedFile : null),
        _createTemporaryDirectory =
            createTemporaryDirectory ?? createClipSplitWorkDirectory,
        _onReport = onReport ?? _logReport,
        _readIndexAtFront = readIndexAtFront ?? mp4IndexAtFront;

  final bool isAndroid;
  final bool isIOS;
  final UploaderClipSegmenter _ffmpeg;
  final NativeClipCutter? _nativeCut;
  final ClipSegmentProbe _probe;
  final ClipSegmentProbe _probeOutput;
  final ClipSegmentRunner _run;
  final ClipCheckRunner _check;
  final ClipKeyframeReader _readKeyframes;
  final ClipFrameCounter _countFrames;

  /// Test builds keep a Media3 part that failed its checks, so it can be
  /// inspected on a computer. Release builds delete it like any other.
  final Future<void> Function(File file, String label)? _keepRejected;

  static Future<void> _keepRejectedFile(File file, String label) async {
    try {
      final support = await getApplicationSupportDirectory();
      final folder = Directory(
          '${support.path}${Platform.pathSeparator}clip-split-rejected');
      await folder.create(recursive: true);
      final kept = await folder
          .list()
          .where((entry) => entry is File)
          .cast<File>()
          .toList();
      kept.sort(
          (a, b) => a.statSync().modified.compareTo(b.statSync().modified));
      // Three are enough to look at; each can be hundreds of megabytes.
      for (final old in kept.take(math.max(0, kept.length - 2))) {
        await old.delete();
      }
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(RegExp(r'[^0-9]'), '')
          .substring(0, 14);
      await file
          .rename('${folder.path}${Platform.pathSeparator}$stamp-$label.mp4');
    } catch (_) {/* Diagnostics only. */}
  }

  final ClipSegmentDirectoryCreator _createTemporaryDirectory;
  final void Function(ClipSplitEngineReport report) _onReport;

  /// [mp4IndexAtFront] on a device; see [ClipSegmentRequest.indexAtFront].
  final Future<bool> Function(String path) _readIndexAtFront;

  /// A fixed limit for every Media3 part. Null scales it with the part.
  final Duration? nativeTimeout;
  final Duration probeTimeout;
  final Duration checkTimeout;
  final Duration joinTimeout;
  final Duration cancelTimeout;
  final Duration cancellationPollInterval;
  final Duration progressPollInterval;

  /// A Media3 part whose progress has not moved for this long is stopped
  /// and handed to the next engine.
  final Duration stallTimeout;

  static var _nextId = 0;

  static void _logReport(ClipSplitEngineReport report) {
    if (!kReleaseMode) {
      debugPrint('PostDee clip split: engine=${report.firstEngine.name} '
          'copy=${report.copyParts} transcode=${report.transcodeParts} '
          'ffmpeg=${report.ffmpegParts} joined=${report.joinedParts} '
          'skip=${report.skipReason} fallback=${report.fallbackReason} '
          'optimization=${report.optimization} ok=${report.succeeded} '
          'elapsedMs=${report.elapsed.inMilliseconds} '
          'videoSeconds=${report.splitSeconds.toStringAsFixed(1)}');
      unawaited(_appendDebugLog(report));
    }
    unawaited(PostDeeAnalytics.instance.logClipSplitEngine(
      firstEngine: report.firstEngine.name,
      copyParts: report.copyParts,
      transcodeParts: report.transcodeParts,
      ffmpegParts: report.ffmpegParts,
      joinedParts: report.joinedParts,
      skipReason: report.skipReason,
      fallbackReason: report.fallbackReason,
      succeeded: report.succeeded,
      optimization: report.optimization,
      elapsed: report.elapsed,
      splitSeconds: report.splitSeconds,
    ));
  }

  /// Test builds keep the last splits' details in `clip-split-debug.log` in
  /// the app support folder, because some phones hide app logs. Release
  /// builds never write it.
  static Future<void> _appendDebugLog(ClipSplitEngineReport report) async {
    try {
      final support = await getApplicationSupportDirectory();
      final file =
          File('${support.path}${Platform.pathSeparator}clip-split-debug.log');
      final lines = [
        ('${DateTime.now().toIso8601String()} engine=${report.firstEngine.name}'
            ' copy=${report.copyParts} transcode=${report.transcodeParts}'
            ' ffmpeg=${report.ffmpegParts} joined=${report.joinedParts}'
            ' skip=${report.skipReason} fallback=${report.fallbackReason}'
            ' ok=${report.succeeded}'
            ' elapsed=${(report.elapsed.inMilliseconds / 1000).toStringAsFixed(1)} s'
            ' video=${report.splitSeconds.toStringAsFixed(1)} s'),
        for (final line in report.diagnostics) '  $line',
      ];
      var previous = await file.exists() ? await file.readAsString() : '';
      if (previous.length > 48000) {
        previous = previous.substring(previous.length - 48000);
      }
      final added = lines.join('\n');
      await file.writeAsString('$previous$added\n', flush: true);
    } catch (_) {/* Diagnostics only. */}
  }

  void _checkCancelled(ClipSegmentRequest request) {
    if (request.isCancelled?.call() ?? false) throw clipSegmentCancelled;
  }

  Future<void> _checkSource(File input, FileStat original) async {
    final current = await input.stat();
    if (current.type != FileSystemEntityType.file ||
        current.size != original.size ||
        current.modified != original.modified) {
      throw const ClipSegmentException(
          'คลิปต้นฉบับเปลี่ยนแล้ว กรุณาเลือกคลิปใหม่');
    }
  }

  Future<ClipSegmentBatchResult> call(ClipSegmentRequest request) async {
    final stopwatch = Stopwatch()..start();
    _checkCancelled(request);
    if (!isAndroid && !isIOS) {
      return _ffmpeg(request);
    }
    var ranges = List<ClipSegmentRange>.of(request.ranges);
    if (ranges.isEmpty || ranges.length > 64) throw clipSegmentFailed;
    final original = await request.inputFile.stat();
    if (original.type != FileSystemEntityType.file || original.size <= 0) {
      throw clipSegmentFailed;
    }
    ClipSegmentProbeResult? sourceProbe;
    try {
      sourceProbe = await _bounded(() => _probe(request.inputFile.path),
          probeTimeout, request, () async {});
    } on TimeoutException {
      sourceProbe = null;
    }
    final source = sourceProbe?.metadata;
    if (source == null || !_validMetadata(source)) {
      // FFmpeg probes again and reports the problem in its own words.
      return _ffmpeg(request);
    }
    checkClipSegmentRanges(ranges, source.durationSeconds!);
    await _checkSource(request.inputFile, original);

    final directory = await _createTemporaryDirectory('postdee-clip-parts-');
    final directoryPath = await directory.resolveSymbolicLinks();
    final sourcePath = await request.inputFile.resolveSymbolicLinks();
    if (sourcePath.toLowerCase().startsWith('${directoryPath.toLowerCase()}'
            '${Platform.pathSeparator}') ||
        await directory.list(followLinks: false).isEmpty == false) {
      throw clipSegmentFailed;
    }

    final batches = <ClipSegmentBatchResult>[];
    Future<void> cleanup() async {
      for (final batch in batches) {
        try {
          await batch.cleanupTemporaryFiles();
        } catch (_) {/* Best effort; stale work is removed later. */}
      }
      try {
        if (await directory.exists()) await directory.delete(recursive: true);
      } catch (_) {/* Best effort. */}
    }

    final totalSeconds =
        ranges.fold<double>(0, (sum, range) => sum + range.durationSeconds);
    final progress = _Progress(request, ranges.length, totalSeconds);
    final done = <int, ClipSegmentResult>{};
    var doneSeconds = 0.0;
    var copyParts = 0;
    var transcodeParts = 0;
    var ffmpegParts = 0;
    var joinedParts = 0;
    // Parts a faster engine tried and could not make.
    final nativeFailed = <int>{};
    String? optimization;
    final plan = _nativeCut != null && isAndroid
        ? _planNative(request, source, ranges,
            reordersFrames: (sourceProbe?.videoReorderFrames ?? 0) > 0)
        : null;
    final skipReason =
        plan?.reason ?? (isAndroid ? 'unavailable' : 'not_android');
    var fallbackReason = 'none';
    final firstEngine = plan?.first ?? ClipSplitEngine.ffmpeg;
    final diagnostics = <String>[
      ('source ${source.videoCodec} ${source.width}x${source.height} '
          '${source.fps?.toStringAsFixed(2)} fps '
          '${PublishVideoSource.fromMediaMetadata(source)?.estimatedVideoBitsPerSecond} bps '
          '${source.durationSeconds?.toStringAsFixed(2)} s, '
          '${ranges.length} parts, plan copy=${plan?.copy} '
          'transcode=${plan?.transcode} skip=$skipReason'),
    ];
    final baseName = _baseName(request.fileName);

    ClipSplitEngineReport report({required bool succeeded}) =>
        ClipSplitEngineReport(
          firstEngine: firstEngine,
          copyParts: copyParts,
          transcodeParts: transcodeParts,
          ffmpegParts: ffmpegParts,
          joinedParts: joinedParts,
          skipReason: skipReason,
          fallbackReason: fallbackReason,
          succeeded: succeeded,
          optimization: optimization,
          elapsed: stopwatch.elapsed,
          splitSeconds: totalSeconds,
          diagnostics: List.unmodifiable(diagnostics),
        );

    try {
      // 1. Copy. Automatic cut points move to the nearest keyframe (within
      // [ClipSegmentRange.keyframeSnapSeconds]), so a part that starts on a
      // keyframe is copied as it is, without encoding. A part whose start
      // is not a keyframe (a cut point the seller chose) is left to the
      // hardware encode. Media3's trim optimization (encode only up to the
      // next keyframe) is not used: on a POCO M6 Pro it never optimised and
      // always encoded the whole part instead.
      if (plan != null &&
          plan.copy &&
          ranges.any((range) => range.copyAllowed)) {
        final keyframes = await _keyframesNear(request, ranges, diagnostics);
        if (keyframes != null) {
          ranges = _snapToKeyframes(ranges, keyframes,
              sourceDuration: source.durationSeconds!,
              diagnostics: diagnostics);
        }
        var streamCopyFailures = 0;
        for (var position = 0; position < ranges.length; position++) {
          final range = ranges[position];
          _checkCancelled(request);
          await _checkSource(request.inputFile, original);
          progress.report(
              position, 0, totalSeconds > 0 ? doneSeconds / totalSeconds : 0);
          final keyframe = keyframes == null
              ? null
              : _keyframeAt(range.startSeconds, keyframes);
          final _NativeOutcome outcome;
          if (range.copyAllowed && keyframe != null && streamCopyFailures < 2) {
            outcome = await _streamCopyPart(
              request: request,
              source: source,
              plan: plan,
              range: range,
              keyframeSeconds: keyframe,
              directory: directory,
              name: '${baseName}_part_${position + 1}.mp4',
            );
            diagnostics.add('stream copy part ${position + 1} '
                '(${range.startSeconds.toStringAsFixed(3)}-'
                '${range.endSeconds.toStringAsFixed(3)}): ${outcome.detail} '
                '(${outcome.seconds.toStringAsFixed(1)} s)');
            if (outcome.part == null) streamCopyFailures += 1;
          } else {
            continue;
          }
          var part = outcome.part;
          var reason = outcome.reason;
          if (part != null && !_accepted(request, range, part)) {
            // Its channels would need a render FFmpeg's part does not.
            diagnostics.add('stream copy part ${position + 1}: not accepted');
            await _delete(part.file);
            part = null;
            reason = 'not_accepted';
            streamCopyFailures += 1;
          }
          if (part == null) {
            if (fallbackReason == 'none') fallbackReason = reason;
            nativeFailed.add(range.index);
            continue;
          }
          done[range.index] = part;
          copyParts += 1;
          doneSeconds += range.durationSeconds;
          progress.report(done.length, 0,
              totalSeconds > 0 ? doneSeconds / totalSeconds : 1);
        }
      }

      // 2. The hardware encode of whatever copy did not make. Overlapping
      // channel plans are encoded once as pieces and joined.
      final afterCopy = ranges
          .where((range) =>
              !done.containsKey(range.index) && range.hardwareAllowed)
          .toList();
      if (plan != null && plan.transcode && afterCopy.isNotEmpty) {
        final finished = done.length;
        progress.restart(
            completed: finished,
            overall: totalSeconds > 0 ? doneSeconds / totalSeconds : 0,
            methodChanged: nativeFailed.contains(afterCopy.first.index));
        final stageSeconds = afterCopy.fold<double>(
            0, (sum, range) => sum + range.durationSeconds);
        final before = doneSeconds;
        final made = await _transcodeStage(
          request: request,
          source: source,
          plan: plan,
          ranges: ranges,
          remaining: afterCopy,
          directory: directory,
          baseName: baseName,
          diagnostics: diagnostics,
          onStage: (completed, partFraction, fraction) => progress.report(
              finished + completed,
              partFraction,
              totalSeconds > 0
                  ? (before + fraction * stageSeconds) / totalSeconds
                  : 0),
        );
        // A part its channels cannot use as made goes to FFmpeg as well.
        final accepted = <int, ClipSegmentResult>{};
        for (final range in afterCopy) {
          final part = made.parts[range.index];
          if (part == null) continue;
          if (_accepted(request, range, part)) {
            accepted[range.index] = part;
          } else {
            diagnostics.add('hardware part ${ranges.indexOf(range) + 1}: '
                'not accepted');
            await _delete(part.file);
            if (fallbackReason == 'none') fallbackReason = 'not_accepted';
          }
        }
        done.addAll(accepted);
        nativeFailed.addAll(afterCopy
            .map((range) => range.index)
            .where((index) => !accepted.containsKey(index)));
        transcodeParts += accepted.length;
        joinedParts += made.joined;
        if (fallbackReason == 'none' && made.failure != null) {
          fallbackReason = made.failure!;
        }
        doneSeconds += afterCopy
            .where((range) => accepted.containsKey(range.index))
            .fold<double>(0, (sum, range) => sum + range.durationSeconds);
      }

      final remaining =
          ranges.where((range) => !done.containsKey(range.index)).toList();
      if (remaining.isNotEmpty) {
        final finished = done.length;
        // A faster engine may have taken parts towards 99% before failing.
        progress.restart(
            completed: finished,
            overall: totalSeconds > 0 ? doneSeconds / totalSeconds : 0,
            methodChanged: nativeFailed.contains(remaining.first.index));
        final stageSeconds = remaining.fold<double>(
            0, (sum, range) => sum + range.durationSeconds);
        final before = doneSeconds;
        void stage(int completed, double partFraction, double fraction,
                {int attempt = 1}) =>
            progress.report(
                finished + completed,
                partFraction,
                totalSeconds > 0
                    ? (before + fraction * stageSeconds) / totalSeconds
                    : 0,
                attempt: attempt);
        final made = await _ffmpegStage(
          request: request,
          source: source,
          ranges: ranges,
          remaining: remaining,
          directory: directory,
          batches: batches,
          baseName: baseName,
          onStage: stage,
        );
        done.addAll(made.parts);
        ffmpegParts += made.parts.length;
        joinedParts += made.joined;
      }
      await _checkSource(request.inputFile, original);
      _checkCancelled(request);
      final parts = [for (final range in ranges) done[range.index]!];
      progress.report(ranges.length, 0, 1);
      _report(report(succeeded: true));
      return ClipSegmentBatchResult(
          parts: List.unmodifiable(parts),
          cleanup: cleanup,
          // Media3 never takes HDR sources, so only FFmpeg can have cut a
          // part without the HDR-to-SDR conversion.
          hdrToneMapSkipped: batches.any((batch) => batch.hdrToneMapSkipped));
    } catch (error) {
      try {
        await cleanup();
      } catch (_) {/* Preserve the failure. */}
      if (!(error is ClipSegmentException && error.isCancelled)) {
        _report(report(succeeded: false));
      }
      if (error is ClipSegmentException) rethrow;
      throw clipSegmentFailed;
    }
  }

  void _report(ClipSplitEngineReport report) {
    try {
      _onReport(report);
    } catch (_) {/* Reporting must never change the split. */}
  }

  /// [ClipSegmentRequest.acceptsFastPart]'s answer for [part] of [range]. A
  /// check that throws refuses the part, which FFmpeg then makes.
  bool _accepted(ClipSegmentRequest request, ClipSegmentRange range,
      ClipSegmentResult part) {
    final accepts = request.acceptsFastPart;
    if (accepts == null) return true;
    try {
      return accepts(range, part.metadata);
    } catch (_) {
      return false;
    }
  }

  String _baseName(String fileName) {
    final sourceName = fileName.replaceAll('\\', '/').split('/').last;
    final base = sourceName.replaceFirst(RegExp(r'\.[^.]+$'), '').trim();
    return base.isEmpty ? 'video' : base;
  }

  bool _validMetadata(PublishMediaMetadata media) =>
      media.hasVideo &&
      media.sizeBytes > 0 &&
      media.width != null &&
      media.width! >= 2 &&
      media.height != null &&
      media.height! >= 2 &&
      media.durationSeconds != null &&
      media.durationSeconds!.isFinite &&
      media.durationSeconds! > 0;

  /// The caller's upright size when it describes this video (the same two
  /// sides as the probe, in either order), else the probed size.
  ({int width, int height}) _upright(
      ClipSegmentRequest request, PublishMediaMetadata source) {
    final width = request.displayWidth;
    final height = request.displayHeight;
    final probedWidth = source.width!;
    final probedHeight = source.height!;
    final sameVideo = width != null &&
        height != null &&
        ((width == probedWidth && height == probedHeight) ||
            (width == probedHeight && height == probedWidth));
    return sameVideo
        ? (width: width, height: height)
        : (width: probedWidth, height: probedHeight);
  }

  _NativePlan? _planNative(ClipSegmentRequest request,
      PublishMediaMetadata source, List<ClipSegmentRange> ranges,
      {required bool reordersFrames}) {
    final upright = _upright(request, source);
    final size = clipSegmentOutputSize(upright.width, upright.height);
    final frameRate = clipSegmentFrameRate(source);
    final longest =
        ranges.map((range) => range.durationSeconds).reduce(math.max);
    final bitrate = clipSegmentVideoBitsPerSecond(
      source: source,
      width: size.width,
      height: size.height,
      frameRate: frameRate,
      partDurationSeconds: longest,
    );
    final publishSource = PublishVideoSource.fromMediaMetadata(source);
    final sourceRate = publishSource?.estimatedVideoBitsPerSecond;
    final fps = source.fps;
    final isHdr = publishSource?.isHdr ?? true;
    final codec = source.videoCodec;
    final container = source.container?.split(',') ?? const <String>[];
    final mp4 = container.contains('mp4') || container.contains('mov');
    final audioOk = !source.hasAudio || source.audioCodec == 'aac';
    final step = clipNativeFrameStep(fps);
    var reason = 'none';
    bool fail(String why) {
      if (reason == 'none') reason = why;
      return false;
    }

    // HDR stays on FFmpeg, whose tone-mapping is known; Media3's GPU
    // tone-mapping differs between phones.
    final transcode = (!isHdr || fail('hdr')) &&
        ((codec == 'h264' || codec == 'hevc') || fail('codec')) &&
        (mp4 || fail('container')) &&
        (step != null || fail('fps'));
    // A copied part keeps the source's bitrate, so copy only when that is
    // about what an encode would use (an export a little over the rate is
    // copied: encoding it again costs time and quality for nothing); a
    // heavier source is encoded to the recommended rate instead, as before.
    // A trim at send time is prepared for its channels afterwards, as an
    // untrimmed clip is, so it is copied up to the limit every copy is
    // checked against ([_verifyNative]).
    final copyRateLimit = request.copyAtSourceRate
        ? instagramReelsMaxVideoBitsPerSecond
        : bitrate * clipSplitCopyBitrateAllowance;
    final copy = transcode &&
        (codec == 'h264' || fail('copy_codec')) &&
        ((size.width == upright.width && size.height == upright.height) ||
            fail('copy_size')) &&
        ((fps != null && fps <= 60.5 && (fps - frameRate).abs() <= 1) ||
            fail('copy_fps')) &&
        ((sourceRate != null && sourceRate <= copyRateLimit) ||
            fail('copy_bitrate')) &&
        (audioOk || fail('copy_audio'));
    if (!transcode && !copy) {
      return _NativePlan(
        copy: false,
        transcode: false,
        reason: reason,
        size: size,
        frameRate: frameRate,
        videoBitsPerSecond: bitrate,
        sourceBitsPerSecond: sourceRate,
        frameStep: 1,
        reordersFrames: reordersFrames,
      );
    }
    return _NativePlan(
      copy: copy,
      transcode: transcode,
      reason: copy ? 'none' : reason,
      size: size,
      frameRate: frameRate,
      videoBitsPerSecond: bitrate,
      sourceBitsPerSecond: sourceRate,
      frameStep: step ?? 1,
      reordersFrames: reordersFrames,
    );
  }

  Future<T> _bounded<T>(
      Future<ClipSegmentTask<T>> Function() start,
      Duration timeout,
      ClipSegmentRequest request,
      Future<void> Function() discard,
      {Future<T> Function()? stalled}) async {
    _checkCancelled(request);
    ClipSegmentTask<T>? task;
    var expired = false;
    final cancelled = Completer<T>();
    final timer = Timer.periodic(cancellationPollInterval, (_) {
      if ((request.isCancelled?.call() ?? false) && !cancelled.isCompleted) {
        cancelled.completeError(clipSegmentCancelled);
      }
    });
    final operation = () async {
      final started = await start();
      if (expired) {
        await _cancel(started, discard);
        await discard();
        throw clipSegmentFailed;
      }
      task = started;
      return started.result;
    }();
    try {
      final result = await Future.any([
        operation,
        cancelled.future,
        if (stalled != null) stalled(),
      ]).timeout(timeout);
      _checkCancelled(request);
      return result;
    } catch (_) {
      expired = true;
      if (task != null) await _cancel(task!, discard);
      rethrow;
    } finally {
      timer.cancel();
    }
  }

  Future<void> _cancel<T>(
      ClipSegmentTask<T> task, Future<void> Function() discard) async {
    unawaited(task.result
        .then<void>((_) => discard(),
            onError: (Object _, StackTrace __) => discard())
        .catchError((_) {}));
    try {
      await task.cancel().timeout(cancelTimeout);
    } catch (_) {/* Best effort. */}
    try {
      await task.result.timeout(cancelTimeout);
    } catch (_) {/* An unresponsive session cannot become a result. */}
  }

  Future<void> _delete(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {/* The work folder is removed with the batch. */}
  }

  Future<ClipSegmentProbeResult?> _probeFile(
      ClipSegmentRequest request, String path) async {
    try {
      return await _bounded(
          () => _probeOutput(path), probeTimeout, request, () async {});
    } on TimeoutException {
      return null;
    }
  }

  Future<ClipCheckRun?> _runCheck(
      ClipSegmentRequest request, List<String> arguments) async {
    try {
      return await _bounded(
          () => _check(arguments), checkTimeout, request, () async {});
    } on TimeoutException {
      return null;
    }
  }

  /// No decoding error in [path] from [start] for [duration] seconds.
  Future<bool> _decodes(ClipSegmentRequest request, String path,
      {required double start, double? duration}) async {
    final run = await _runCheck(request, [
      '-hide_banner',
      '-nostats',
      '-v',
      'error',
      '-xerror',
      '-err_detect',
      'explode',
      if (start > 0) ...['-ss', start.toStringAsFixed(6)],
      '-i',
      path,
      if (duration != null) ...['-t', duration.toStringAsFixed(6)],
      '-map',
      '0:v:0',
      '-f',
      'null',
      '-',
    ]);
    return run?.succeeded ?? false;
  }

  /// SSIM (all planes, 256x256) of the part's picture at [offset] seconds
  /// against the source at the same moment, or null when it cannot be read.
  Future<double?> _pictureSimilarity(ClipSegmentRequest request, String path,
      ClipSegmentRange range, double offset) async {
    const scale = 'scale=256:256:flags=bilinear,format=yuv420p,setsar=1';
    final run = await _runCheck(request, [
      '-hide_banner',
      '-nostats',
      '-v',
      'info',
      '-ss',
      (range.startSeconds + offset).toStringAsFixed(6),
      '-i',
      request.inputFile.path,
      '-ss',
      offset.toStringAsFixed(6),
      '-i',
      path,
      '-filter_complex',
      '[0:v:0]$scale[source];[1:v:0]$scale[part];[source][part]ssim',
      '-frames:v',
      '1',
      '-an',
      '-f',
      'null',
      '-',
    ]);
    if (run == null || !run.succeeded) return null;
    final matches = RegExp(r'All:\s*([0-9.]+)').allMatches(run.output);
    if (matches.isEmpty) return null;
    final similarity = double.tryParse(matches.last.group(1)!);
    return similarity != null && similarity.isFinite ? similarity : null;
  }

  Future<_NativeOutcome> _nativePart({
    required ClipSegmentRequest request,
    required PublishMediaMetadata source,
    required _NativePlan plan,
    required ClipSegmentRange range,
    required NativeClipCutMode mode,
    required Directory directory,
    required String name,
    required void Function(double fraction) onFraction,
  }) async {
    final clock = Stopwatch()..start();
    double seconds() => clock.elapsedMilliseconds / 1000;
    final separator = Platform.pathSeparator;
    final id = 'clip-${DateTime.now().microsecondsSinceEpoch}-${_nextId++}';
    final output = File('${directory.path}$separator$id.mp4');
    Future<void> discard() => _delete(output);
    final copy = mode == NativeClipCutMode.copy;
    // A B-frame source loses the pictures just before a cut that is not its
    // end, so the part is made past the cut and cut back afterwards.
    final sourceEnd = source.durationSeconds ?? range.endSeconds;
    final padEnd =
        !copy && plan.reordersFrames && range.endSeconds < sourceEnd - .001;
    final endSeconds = padEnd
        ? math.min(range.endSeconds + _reorderedEndPadSeconds, sourceEnd)
        : range.endSeconds;
    final cut = NativeClipCutRequest(
      id: id,
      inputPath: request.inputFile.path,
      outputPath: output.path,
      startMicroseconds: _ticks(range.startSeconds),
      endMicroseconds: _ticks(endSeconds),
      mode: mode,
      videoBitsPerSecond: copy
          ? (plan.sourceBitsPerSecond ?? plan.videoBitsPerSecond)
              .clamp(100000, 100000000)
              .toInt()
          : plan.videoBitsPerSecond,
      width: copy ? null : plan.size.width,
      height: copy ? null : plan.size.height,
      frameRate: copy ? null : plan.frameRate,
      dropFrames: !copy && plan.dropFrames,
      audioBitsPerSecond: copy ? null : publishAudioBitsPerSecond,
    );
    final timeout = nativeTimeout ??
        publishVideoRenderTimeout(
          durationSeconds: endSeconds - range.startSeconds,
          width: plan.size.width,
          height: plan.size.height,
          frameRate: plan.frameRate,
          inputWidth: source.width,
          inputHeight: source.height,
          inputFrameRate: source.fps,
        );
    NativeClipCutResult result;
    Timer? poll;
    try {
      final started = await _nativeCut!(cut);
      var last = -1.0;
      var lastMove = DateTime.now();
      var polling = false;
      final stall = Completer<NativeClipCutResult>();
      poll = Timer.periodic(progressPollInterval, (_) async {
        if (polling || stall.isCompleted) return;
        polling = true;
        try {
          final fraction = await started.progress();
          if (fraction != null && fraction > last) {
            last = fraction;
            lastMove = DateTime.now();
            onFraction(math.min(.99, fraction));
          }
          final limit = last < 0
              ? stallTimeout * publishRenderFirstProgressGrace
              : stallTimeout;
          if (DateTime.now().difference(lastMove) > limit &&
              !stall.isCompleted) {
            stall.completeError(TimeoutException('Clip cut stalled'));
          }
        } catch (_) {
          /* Progress is display and stall detection only. */
        } finally {
          polling = false;
        }
      });
      result = await _bounded(
          () async => started.task, timeout, request, discard,
          stalled: () => stall.future);
    } on TimeoutException {
      await discard();
      return _NativeOutcome(
          reason: 'timeout',
          detail: 'timed out or stalled',
          seconds: seconds());
    } on ClipSegmentException {
      await discard();
      rethrow;
    } catch (error) {
      await discard();
      return _NativeOutcome(
          reason: 'native_error',
          detail: 'start error ${error.runtimeType}',
          seconds: seconds());
    } finally {
      poll?.cancel();
    }
    final encoded = seconds();
    if (!result.ok) {
      await discard();
      if (result.error == 'cancelled') _checkCancelled(request);
      return _NativeOutcome(
          reason:
              result.error == 'unavailable' ? 'unavailable' : 'native_error',
          detail: 'native ${result.error}',
          optimization: result.optimization,
          seconds: encoded);
    }
    var cutBack = '';
    if (padEnd) {
      final again = await _cutBack(request, output, range.durationSeconds);
      if (again == null) {
        await discard();
        return _NativeOutcome(
            reason: 'check_failed',
            detail: 'made in ${encoded.toStringAsFixed(1)} s, '
                'encoder ${result.videoEncoder}, check failed: cut back',
            optimization: result.optimization,
            seconds: seconds());
      }
      cutBack = 'made '
          '${(endSeconds - range.endSeconds).toStringAsFixed(3)} s past its '
          'cut and cut back$again, ';
    }
    final verified = await _verifyNative(
        request: request,
        source: source,
        plan: plan,
        range: range,
        mode: mode,
        output: output,
        cutBack: padEnd);
    var probe = verified.probe;
    var detail = 'made in ${encoded.toStringAsFixed(1)} s, '
        'encoder ${result.videoEncoder}, $cutBack${verified.detail}';
    if (probe != null &&
        request.indexAtFront &&
        !await _readIndexAtFront(output.path)) {
      // Media3 writes its index first only while it fits the room it keeps.
      probe = await _moveIndexToFront(request, output)
          ? await _probeFile(request, output.path)
          : null;
      detail += probe == null
          ? ', index not moved to the front'
          : ', index moved to the front';
    }
    if (probe == null) {
      final keep = _keepRejected;
      if (keep != null && await output.exists()) {
        await keep(
            output, '${mode.name}-${range.startSeconds.toStringAsFixed(1)}s');
        detail += ' (kept for inspection)';
      }
      await discard();
      return _NativeOutcome(
          reason: 'check_failed',
          detail: detail,
          optimization: result.optimization,
          seconds: seconds());
    }
    return _NativeOutcome(
      reason: 'none',
      detail: detail,
      optimization: result.optimization,
      seconds: seconds(),
      part: ClipSegmentResult(
        file: output,
        fileName: name,
        index: range.index,
        startSeconds: range.startSeconds,
        endSeconds: range.endSeconds,
        metadata: probe.metadata,
      ),
    );
  }

  /// Rewrites [output] with its index at the front by a stream copy that
  /// replaces it ([ClipSegmentRequest.indexAtFront]). False when it could
  /// not; a cancel still throws.
  Future<bool> _moveIndexToFront(
      ClipSegmentRequest request, File output) async {
    final moved = File('${output.path}.front.mp4');
    Future<void> discard() => _delete(moved);
    try {
      final succeeded = await _bounded(
          () => _run([
                '-y',
                '-i',
                output.path,
                '-map',
                '0',
                '-c',
                'copy',
                '-movflags',
                '+faststart',
                moved.path,
              ]),
          joinTimeout,
          request,
          discard);
      if (!succeeded || !await moved.exists() || await moved.length() <= 0) {
        await discard();
        return false;
      }
      await output.delete();
      await moved.rename(output.path);
      return true;
    } on ClipSegmentException {
      await discard();
      rethrow;
    } catch (_) {
      await discard();
      return false;
    }
  }

  /// Cuts the last picture of a Media3 part back to [seconds], keeping every
  /// picture and the sound, by a stream copy that replaces [output].
  ///
  /// Media3 writes a part's last picture with the gap before it, so a part
  /// that ends in a slow stretch of a variable-rate source (a screen
  /// recording at 10 FPS) ran 84 ms past its range on a POCO M6 Pro and
  /// failed the length check here and in the draft store.
  Future<bool> _trimLastPicture(
      ClipSegmentRequest request, File output, double seconds) async {
    final trimmed = File('${output.path}.trim.mp4');
    Future<void> discard() => _delete(trimmed);
    try {
      final succeeded = await _bounded(
          () => _run([
                '-y',
                '-i',
                output.path,
                '-map',
                '0',
                '-c',
                'copy',
                '-bsf:v',
                ('setts=duration=min(DURATION\\,'
                    '${seconds.toStringAsFixed(6)}/TB-PTS)'),
                if (request.indexAtFront) ...['-movflags', '+faststart'],
                trimmed.path,
              ]),
          joinTimeout,
          request,
          discard);
      if (!succeeded ||
          !await trimmed.exists() ||
          await trimmed.length() <= 0) {
        await discard();
        return false;
      }
      await output.delete();
      await trimmed.rename(output.path);
      return true;
    } on ClipSegmentException {
      await discard();
      rethrow;
    } catch (_) {
      await discard();
      return false;
    }
  }

  /// Cuts a Media3 part made past its cut ([_reorderedEndPadSeconds]) back
  /// to [seconds] by a stream copy that replaces [output]: nothing is
  /// encoded twice. Copying stops by decode order, so if the phone's encoder
  /// wrote B-frames itself a few pictures stay past the end; then it is
  /// copied once more, shorter by what went over, as [_streamCopyPart] does.
  /// Null when it could not, otherwise what was done beyond one copy. A
  /// cancel still throws.
  Future<String?> _cutBack(
      ClipSegmentRequest request, File output, double seconds) async {
    final cut = File('${output.path}.cut.mp4');
    Future<void> discard() => _delete(cut);
    Future<bool> copy(double length) async {
      try {
        final succeeded = await _bounded(
            () => _run([
                  '-y',
                  '-i',
                  output.path,
                  '-t',
                  length.toStringAsFixed(6),
                  '-map',
                  '0',
                  '-c',
                  'copy',
                  if (request.indexAtFront) ...['-movflags', '+faststart'],
                  cut.path,
                ]),
            joinTimeout,
            request,
            discard);
        return succeeded && await cut.exists() && await cut.length() > 0;
      } on ClipSegmentException {
        await discard();
        rethrow;
      } catch (_) {
        return false;
      }
    }

    if (!await copy(seconds)) {
      await discard();
      return null;
    }
    var again = '';
    final first = await _probeFile(request, cut.path);
    final over = (first?.metadata.durationSeconds ?? seconds) - seconds;
    if (over > _partDurationTolerance && over <= _reorderedEndPadSeconds) {
      await discard();
      if (!await copy(seconds - over)) {
        await discard();
        return null;
      }
      again = ', copied again ${over.toStringAsFixed(3)} s shorter';
    }
    try {
      await output.delete();
      await cut.rename(output.path);
    } catch (_) {
      await discard();
      return null;
    }
    return again;
  }

  /// The output's probe when it is a usable part, and what was checked or
  /// which check failed (sizes, rates and codes only). [cutBack] says the
  /// part was cut back by a stream copy ([_cutBack]), so its end is decoded
  /// as a copied part's is.
  Future<({ClipSegmentProbeResult? probe, String detail})> _verifyNative({
    required ClipSegmentRequest request,
    required PublishMediaMetadata source,
    required _NativePlan plan,
    required ClipSegmentRange range,
    required NativeClipCutMode mode,
    required File output,
    bool streamCopy = false,
    bool cutBack = false,
  }) async {
    ({ClipSegmentProbeResult? probe, String detail}) fail(String why) =>
        (probe: null, detail: 'check failed: $why');
    if (!await output.exists()) return fail('no file');
    var sizeBytes = await output.length();
    if (sizeBytes <= 0) return fail('empty file');
    var probe = await _probeFile(request, output.path);
    if (probe == null) return fail('probe');
    final over = (probe.metadata.durationSeconds ?? 0) - range.durationSeconds;
    var trimmed = '';
    if (mode == NativeClipCutMode.transcode &&
        over > _partDurationTolerance &&
        over <= _maxLastPictureHoldSeconds &&
        await _trimLastPicture(request, output, range.durationSeconds)) {
      sizeBytes = await output.length();
      probe = await _probeFile(request, output.path);
      if (probe == null) return fail('probe after trim');
      trimmed = ', last picture cut by ${over.toStringAsFixed(3)} s';
    }
    final media = probe.metadata;
    if (!_validMetadata(media) || media.sizeBytes != sizeBytes) {
      return fail('metadata');
    }
    final duration = media.durationSeconds!;
    final fps = media.fps;
    final copy = mode == NativeClipCutMode.copy;
    final wantWidth = copy ? source.width : plan.size.width;
    final wantHeight = copy ? source.height : plan.size.height;
    final measured = PublishVideoSource.fromMediaMetadata(media)
        ?.estimatedVideoBitsPerSecond;
    final container = media.container?.split(',');
    final decoded = probe.decodedPrefixFrameCount;
    final expectedFrames =
        fps == null ? 0 : (math.min(duration, 2) * fps).round();
    final audio = media.hasAudio ? media.audioCodec : 'none';
    final summary = '${media.videoCodec} ${media.width}x${media.height} '
        '${fps?.toStringAsFixed(3)} fps ${duration.toStringAsFixed(3)} s '
        '(want ${range.durationSeconds.toStringAsFixed(3)}) '
        '$measured bps audio $audio decoded $decoded/$expectedFrames$trimmed';
    if (media.videoCodec != 'h264') return fail('codec, $summary');
    if (media.width != wantWidth || media.height != wantHeight) {
      return fail('size want ${wantWidth}x$wantHeight, $summary');
    }
    Future<int?> sourceFramesIn(double start, double seconds) async {
      try {
        return await _bounded(
            () => _countFrames(request.inputFile.path, start, seconds),
            probeTimeout,
            request,
            () async {});
      } on ClipSegmentException {
        rethrow;
      } catch (_) {
        return null;
      }
    }

    // Media3 keeps the source's own timing (variable on phones: 58.2-59.4
    // FPS averages from 60 FPS recordings) and keeps every n-th frame
    // ([clipNativeFrameStep]), so an encoded part holds at least 90% of
    // the source's rate over that step: a 40 FPS source stays 40 FPS.
    var fpsMatches = fps != null &&
        fps <= _maxPartFps &&
        (copy
            ? source.fps != null &&
                (fps - source.fps!).abs() <= math.max(1.0, source.fps! * .03)
            : true);
    if (fpsMatches && !copy) {
      final average =
          (source.fps ?? plan.frameRate.toDouble()) / plan.frameStep;
      if (fps < .9 * average) {
        // A variable-rate source can be slower in one part than on average
        // (a screen recording idles at low rates: 21 FPS in a part of a
        // 35 FPS one), so the part is compared with the source's own frame
        // count for its range instead.
        final frames =
            await sourceFramesIn(range.startSeconds, range.durationSeconds);
        fpsMatches = frames != null &&
            frames > 0 &&
            fps * duration >= .9 * frames / plan.frameStep;
      }
    }
    if (!fpsMatches) return fail('frame rate, $summary');
    if (container == null || !container.contains('mp4')) {
      return fail('container, $summary');
    }
    if (media.hasAudio != source.hasAudio ||
        (media.hasAudio && media.audioCodec != 'aac')) {
      return fail('audio, $summary');
    }
    // The first two seconds must hold as many pictures as the source has
    // there. A phone's 60 FPS recording is variable (114 frames in its
    // first two seconds, not 120), so an encoded part is compared with the
    // source's own count, not its average rate; a part whose picture starts
    // late (86 of 114 seen from Media3 on a POCO M6 Pro) would freeze or
    // show black at its start and at a join seam.
    var minimumDecoded = math.max(1, expectedFrames - 2);
    if (!streamCopy) {
      final window = math.min(duration, 2.0);
      final sourceFrames = await sourceFramesIn(range.startSeconds, window);
      if (sourceFrames == null || sourceFrames <= 0) {
        return fail('source frame count unreadable, $summary');
      }
      // Frames above the part's rate are dropped on purpose (FrameDropEffect);
      // otherwise every source frame is kept.
      final expected = plan.dropFrames
          ? math.min(sourceFrames, (window * plan.frameRate).ceil())
          : sourceFrames;
      minimumDecoded = math.max(1, expected - 2);
    }
    if (decoded == null || decoded < minimumDecoded) {
      return fail('decoded prefix (need $minimumDecoded), $summary');
    }
    if ((duration - range.durationSeconds).abs() > _partDurationTolerance ||
        duration < range.minimumDurationSeconds ||
        duration > range.maximumDurationSeconds) {
      return fail('duration, $summary');
    }
    if (measured != null && measured > instagramReelsMaxVideoBitsPerSecond) {
      return fail('bitrate, $summary');
    }
    if (sizeBytes > publishUploadMaxBytes) return fail('file size, $summary');
    // Copied parts: the encoded head meets the copied stream at the first
    // keyframe, and the copied tail must not miss reference frames. A part
    // cut back by a copy must not end on pictures whose references were cut.
    if (copy && !streamCopy) {
      if (!await _decodes(request, output.path,
          start: 0, duration: math.min(duration, 4))) {
        return fail('head decode, $summary');
      }
    }
    if (copy || cutBack) {
      if (!await _decodes(request, output.path,
          start: math.max(0, duration - 2))) {
        return fail('tail decode, $summary');
      }
    }
    if (streamCopy) return (probe: probe, detail: 'ok, $summary');
    final similarity = await _pictureSimilarity(
        request, output.path, range, math.min(.5, duration / 2));
    if (similarity == null || similarity < clipPictureCheckMinimumSimilarity) {
      return fail('picture ssim ${similarity?.toStringAsFixed(3)}, $summary');
    }
    return (
      probe: probe,
      detail: 'ok, ssim ${similarity.toStringAsFixed(3)}, $summary'
    );
  }

  /// Keyframe positions, in seconds from the start of the file, near every
  /// part start and every cut point that may move, or null when they cannot
  /// be read (then nothing moves and nothing is stream-copied).
  Future<List<double>?> _keyframesNear(ClipSegmentRequest request,
      List<ClipSegmentRange> ranges, List<String> diagnostics) async {
    final windows = <(double, double)>[];
    for (final range in ranges) {
      final reach = range.keyframeSnapSeconds;
      for (final point in [range.startSeconds, range.endSeconds]) {
        windows.add((math.max(0.0, point - reach - .5), point + reach + .1));
      }
    }
    final clock = Stopwatch()..start();
    List<double>? keyframes;
    try {
      keyframes = await _bounded(
          () => _readKeyframes(request.inputFile.path, windows),
          probeTimeout,
          request,
          () async {});
    } on ClipSegmentException {
      rethrow;
    } catch (_) {
      // Unreadable or timed out: nothing moves and nothing is stream-copied.
      keyframes = null;
    }
    diagnostics.add(keyframes == null
        ? 'keyframes: unreadable'
        : 'keyframes: ${keyframes.length} found in '
            '${(clock.elapsedMilliseconds / 1000).toStringAsFixed(1)} s');
    if (keyframes == null || keyframes.isEmpty) return null;
    return keyframes..sort();
  }

  /// The keyframe a part starting at [startSeconds] can be copied from: one
  /// within a millisecond at or before the start. A part from the very
  /// start uses the first keyframe when it is within a tenth of a second:
  /// audio that starts a little before the picture (AAC priming) moves the
  /// file's start time, so the first picture can sit at about 0.02 s.
  double? _keyframeAt(double startSeconds, List<double> keyframes) {
    if (startSeconds <= .0005 &&
        keyframes.isNotEmpty &&
        keyframes.first <= .1) {
      return keyframes.first;
    }
    for (final keyframe in keyframes) {
      final gap = startSeconds - keyframe;
      if (gap >= -.0005 && gap <= .001) return keyframe;
    }
    return null;
  }

  /// Moves each movable cut point inside the source to the nearest keyframe
  /// within its allowance, keeping every part within its length limits. A
  /// point any fixed range uses stays. Ranges keep their indices; only their
  /// start and end change.
  List<ClipSegmentRange> _snapToKeyframes(
      List<ClipSegmentRange> ranges, List<double> keyframes,
      {required double sourceDuration, required List<String> diagnostics}) {
    final sourceTicks = _ticks(sourceDuration);
    final fixed = <int>{};
    final reach = <int, int>{};
    for (final range in ranges) {
      for (final point in [range.startSeconds, range.endSeconds]) {
        final tick = _ticks(point);
        if (tick <= 0 || tick >= sourceTicks) continue;
        final allowance = _ticks(range.keyframeSnapSeconds);
        if (allowance <= 0) {
          fixed.add(tick);
        } else {
          reach[tick] = math.min(reach[tick] ?? allowance, allowance);
        }
      }
    }
    reach.removeWhere((tick, _) => fixed.contains(tick));
    if (reach.isEmpty) return ranges;
    final keyTicks = [for (final keyframe in keyframes) _ticks(keyframe)];
    final moved = <int, int>{};
    bool fits(ClipSegmentRange range) {
      final start = _ticks(range.startSeconds);
      final end = _ticks(range.endSeconds);
      final duration = (moved[end] ?? end) - (moved[start] ?? start);
      return duration > 0 &&
          duration >= _ticks(range.minimumDurationSeconds) &&
          duration <= _ticks(range.maximumDurationSeconds);
    }

    for (final entry in reach.entries) {
      final point = entry.key;
      final candidates = keyTicks
          .where((key) =>
              (key - point).abs() <= entry.value &&
              key > 0 &&
              key < sourceTicks)
          .toList()
        ..sort((a, b) => (a - point).abs().compareTo((b - point).abs()));
      final touching = ranges.where((range) =>
          _ticks(range.startSeconds) == point ||
          _ticks(range.endSeconds) == point);
      for (final candidate in candidates) {
        moved[point] = candidate;
        if (touching.every(fits)) break;
        moved.remove(point);
      }
    }
    if (moved.isEmpty) {
      diagnostics.add('keyframes: no cut point could move');
      return ranges;
    }
    final snapped = [
      for (final range in ranges)
        ClipSegmentRange(
          index: range.index,
          startSeconds: (moved[_ticks(range.startSeconds)] ??
                  _ticks(range.startSeconds)) /
              _ticksPerSecond,
          endSeconds:
              (moved[_ticks(range.endSeconds)] ?? _ticks(range.endSeconds)) /
                  _ticksPerSecond,
          minimumDurationSeconds: range.minimumDurationSeconds,
          maximumDurationSeconds: range.maximumDurationSeconds,
          keyframeSnapSeconds: range.keyframeSnapSeconds,
          copyAllowed: range.copyAllowed,
          hardwareAllowed: range.hardwareAllowed,
        ),
    ];
    if (!snapped.every((range) {
      final duration = range.durationSeconds;
      return duration > 0 &&
          duration >= range.minimumDurationSeconds &&
          duration <= range.maximumDurationSeconds;
    })) {
      diagnostics.add('keyframes: moving broke a length limit, kept as is');
      return ranges;
    }
    final largest = moved.entries
        .map((entry) => (entry.value - entry.key).abs() / _ticksPerSecond)
        .reduce(math.max);
    diagnostics.add('keyframes: moved ${moved.length} of ${reach.length} '
        'cut points, at most ${largest.toStringAsFixed(3)} s');
    return snapped;
  }

  /// Copies [range] from the source without encoding. [keyframeSeconds] is
  /// the keyframe the part starts on.
  Future<_NativeOutcome> _streamCopyPart({
    required ClipSegmentRequest request,
    required PublishMediaMetadata source,
    required _NativePlan plan,
    required ClipSegmentRange range,
    required double keyframeSeconds,
    required Directory directory,
    required String name,
  }) async {
    final clock = Stopwatch()..start();
    double seconds() => clock.elapsedMilliseconds / 1000;
    final id = 'copy-${DateTime.now().microsecondsSinceEpoch}-${_nextId++}';
    final output = File('${directory.path}${Platform.pathSeparator}$id.mp4');
    Future<void> discard() => _delete(output);
    List<String> arguments(double seconds) => [
          '-y',
          // Seek just past the keyframe's printed time: rounding to six
          // decimals must never land the seek on the keyframe before it.
          '-ss',
          (keyframeSeconds + .0005).toStringAsFixed(6),
          '-i',
          request.inputFile.path,
          '-t',
          seconds.toStringAsFixed(6),
          '-map',
          '0:v:0',
          '-map',
          '0:a?',
          '-c',
          'copy',
          '-avoid_negative_ts',
          'make_zero',
          if (request.indexAtFront) ...['-movflags', '+faststart'],
          output.path,
        ];
    Future<bool> copy(double seconds) async {
      try {
        return await _bounded(
            () => _run(arguments(seconds)), joinTimeout, request, discard);
      } on TimeoutException {
        return false;
      } on ClipSegmentException {
        await discard();
        rethrow;
      } catch (_) {
        return false;
      }
    }

    var succeeded = await copy(range.durationSeconds);
    var retried = '';
    if (succeeded) {
      // With B-frames, copying stops by decode order and keeps a few frames
      // past the end (0.1 s on a POCO M6 Pro test clip). Copy once more,
      // shorter by what went over, so the part ends where the next begins.
      final first = await _probeFile(request, output.path);
      final over = (first?.metadata.durationSeconds ?? range.durationSeconds) -
          range.durationSeconds;
      if (over > _partDurationTolerance && over <= .5) {
        await discard();
        succeeded = await copy(range.durationSeconds - over);
        retried = 'copied again ${over.toStringAsFixed(3)} s shorter, ';
      }
    }
    final made = seconds();
    if (!succeeded) {
      await discard();
      return _NativeOutcome(
          reason: 'native_error', detail: 'copy command failed', seconds: made);
    }
    final verified = await _verifyNative(
        request: request,
        source: source,
        plan: plan,
        range: range,
        mode: NativeClipCutMode.copy,
        output: output,
        streamCopy: true);
    final detail =
        'made in ${made.toStringAsFixed(1)} s, $retried${verified.detail}';
    final probe = verified.probe;
    if (probe == null) {
      await discard();
      return _NativeOutcome(
          reason: 'check_failed', detail: detail, seconds: seconds());
    }
    return _NativeOutcome(
      reason: 'none',
      detail: detail,
      seconds: seconds(),
      part: ClipSegmentResult(
        file: output,
        fileName: name,
        index: range.index,
        startSeconds: range.startSeconds,
        endSeconds: range.endSeconds,
        metadata: probe.metadata,
      ),
    );
  }

  /// Makes [remaining] on the video hardware. Overlapping channel plans are
  /// encoded once as pieces and joined; without overlap each range is
  /// encoded on its own. The first failed encode stops the stage: parts
  /// whose pieces all exist are still joined, the rest go to FFmpeg.
  Future<_StageResult> _transcodeStage({
    required ClipSegmentRequest request,
    required PublishMediaMetadata source,
    required _NativePlan plan,
    required List<ClipSegmentRange> ranges,
    required List<ClipSegmentRange> remaining,
    required Directory directory,
    required String baseName,
    required List<String> diagnostics,
    required void Function(int completed, double partFraction, double fraction)
        onStage,
  }) async {
    String nameFor(ClipSegmentRange range) =>
        '${baseName}_part_${ranges.indexOf(range) + 1}.mp4';
    final pieces = clipSplitPieces(remaining);
    final targets = pieces ?? remaining;
    final targetSeconds =
        targets.fold<double>(0, (sum, target) => sum + target.durationSeconds);
    const joinShare = .05;
    final encodeShare = pieces == null ? 1.0 : 1 - joinShare;
    final made = <int, ClipSegmentResult>{};
    String? failure;
    var doneSeconds = 0.0;
    void report(double fraction) {
      final overall = encodeShare * fraction;
      if (pieces == null) {
        final completed = made.length;
        onStage(completed, 0, overall);
      } else {
        final virtual = overall * remaining.length;
        final completed = math.min(remaining.length - 1, virtual.floor());
        onStage(completed, virtual - completed, overall);
      }
    }

    for (var position = 0; position < targets.length; position++) {
      final target = targets[position];
      _checkCancelled(request);
      final outcome = await _nativePart(
        request: request,
        source: source,
        plan: plan,
        range: target,
        mode: NativeClipCutMode.transcode,
        directory: directory,
        name: pieces == null ? nameFor(target) : 'piece_${position + 1}.mp4',
        onFraction: (fraction) {
          if (pieces == null) {
            onStage(
                made.length,
                fraction,
                targetSeconds > 0
                    ? (doneSeconds + fraction * target.durationSeconds) /
                        targetSeconds
                    : 0);
          } else {
            report(targetSeconds > 0
                ? (doneSeconds + fraction * target.durationSeconds) /
                    targetSeconds
                : 0);
          }
        },
      );
      diagnostics.add('transcode ${pieces == null ? 'part' : 'piece'} '
          '${position + 1}/${targets.length} '
          '(${target.durationSeconds.toStringAsFixed(1)} s): ${outcome.detail} '
          '(${outcome.seconds.toStringAsFixed(1)} s)');
      final part = outcome.part;
      if (part == null) {
        failure = outcome.reason;
        break;
      }
      made[target.index] = part;
      doneSeconds += target.durationSeconds;
      if (pieces == null) {
        onStage(made.length, 0,
            targetSeconds > 0 ? doneSeconds / targetSeconds : 1);
      } else {
        report(targetSeconds > 0 ? doneSeconds / targetSeconds : 1);
      }
    }
    if (pieces == null) return _StageResult(made, 0, failure: failure);

    final parts = <int, ClipSegmentResult>{};
    final usedDirectly = <int>{};
    var joined = 0;
    for (var position = 0; position < remaining.length; position++) {
      _checkCancelled(request);
      final range = remaining[position];
      final members = clipSplitPiecesFor(range, pieces);
      if (members == null ||
          members.any((member) => !made.containsKey(member.index))) {
        continue;
      }
      if (members.length == 1) {
        final piece = made[members.single.index]!;
        usedDirectly.add(members.single.index);
        parts[range.index] = ClipSegmentResult(
          file: piece.file,
          fileName: nameFor(range),
          index: range.index,
          startSeconds: range.startSeconds,
          endSeconds: range.endSeconds,
          metadata: piece.metadata,
        );
      } else {
        final clock = Stopwatch()..start();
        final result = await _join(
          request: request,
          source: source,
          range: range,
          members: [for (final member in members) made[member.index]!],
          directory: directory,
          name: nameFor(range),
          // Pieces of a variable-rate source average their own stretch of it.
          frameRateTolerance: 3,
        );
        diagnostics.add('join part ${ranges.indexOf(range) + 1} from '
            '${members.length} pieces: ${result == null ? 'failed' : 'ok'} '
            '(${(clock.elapsedMilliseconds / 1000).toStringAsFixed(1)} s)');
        if (result != null) {
          parts[range.index] = result;
          joined += 1;
        }
      }
      onStage(position + 1, 0,
          encodeShare + joinShare * (position + 1) / remaining.length);
    }
    for (final entry in made.entries) {
      if (!usedDirectly.contains(entry.key)) await _delete(entry.value.file);
    }
    return _StageResult(parts, joined, failure: failure);
  }

  Future<_StageResult> _ffmpegStage({
    required ClipSegmentRequest request,
    required PublishMediaMetadata source,
    required List<ClipSegmentRange> ranges,
    required List<ClipSegmentRange> remaining,
    required Directory directory,
    required List<ClipSegmentBatchResult> batches,
    required String baseName,
    required void Function(int completed, double partFraction, double fraction,
            {int attempt})
        onStage,
  }) async {
    String nameFor(ClipSegmentRange range) =>
        '${baseName}_part_${ranges.indexOf(range) + 1}.mp4';
    final parts = <int, ClipSegmentResult>{};
    final longest =
        remaining.map((range) => range.durationSeconds).reduce(math.max);

    Future<void> direct(List<ClipSegmentRange> targets,
        {required int completedBefore,
        required double fractionBefore,
        required double fractionShare}) async {
      final batch = await _ffmpeg(ClipSegmentRequest(
        inputFile: request.inputFile,
        fileName: request.fileName,
        ranges: targets,
        isCancelled: request.isCancelled,
        displayWidth: request.displayWidth,
        displayHeight: request.displayHeight,
        onPartProgress: (update) => onStage(
            completedBefore + update.completedParts,
            update.partFraction,
            fractionBefore + update.overallFraction * fractionShare,
            attempt: update.partAttempt),
      ));
      batches.add(batch);
      final byIndex = {for (final part in batch.parts) part.index: part};
      for (final range in targets) {
        final part = byIndex[range.index];
        if (part == null) throw clipSegmentFailed;
        parts[range.index] = ClipSegmentResult(
          file: part.file,
          fileName: nameFor(range),
          index: range.index,
          startSeconds: range.startSeconds,
          endSeconds: range.endSeconds,
          metadata: part.metadata,
        );
      }
    }

    // A part that may not be made on the hardware is FFmpeg's own: encoded
    // on its own at a constant rate, as FfmpegClipSegmenter alone makes it.
    final pieces = remaining.every((range) => range.hardwareAllowed)
        ? clipSplitPieces(remaining)
        : null;
    if (pieces == null) {
      await direct(remaining,
          completedBefore: 0, fractionBefore: 0, fractionShare: 1);
      return _StageResult(parts, 0);
    }

    // Encode every piece once, then join pieces into parts.
    const joinShare = .05;
    final pieceBatch = await _ffmpeg(ClipSegmentRequest(
      inputFile: request.inputFile,
      fileName: request.fileName,
      ranges: pieces,
      isCancelled: request.isCancelled,
      displayWidth: request.displayWidth,
      displayHeight: request.displayHeight,
      bitrateDurationSeconds: longest,
      onPartProgress: (update) {
        final fraction = update.overallFraction * (1 - joinShare);
        final virtual = fraction * remaining.length;
        final completed = math.min(remaining.length - 1, virtual.floor());
        // The overall fraction holds while a piece is made again, so the
        // retried piece's own percent moves instead.
        onStage(
            completed,
            update.partAttempt > 1 ? update.partFraction : virtual - completed,
            fraction,
            attempt: update.partAttempt);
      },
    ));
    batches.add(pieceBatch);
    final pieceFiles = {for (final part in pieceBatch.parts) part.index: part};
    if (pieceFiles.length != pieces.length) throw clipSegmentFailed;
    final retry = <ClipSegmentRange>[];
    final usedDirectly = <int>{};
    var joined = 0;
    for (var position = 0; position < remaining.length; position++) {
      _checkCancelled(request);
      final range = remaining[position];
      final members = clipSplitPiecesFor(range, pieces);
      if (members == null) {
        retry.add(range);
        continue;
      }
      if (members.length == 1) {
        final piece = pieceFiles[members.single.index]!;
        usedDirectly.add(members.single.index);
        parts[range.index] = ClipSegmentResult(
          file: piece.file,
          fileName: nameFor(range),
          index: range.index,
          startSeconds: range.startSeconds,
          endSeconds: range.endSeconds,
          metadata: piece.metadata,
        );
      } else {
        final made = await _join(
          request: request,
          source: source,
          range: range,
          members: [for (final member in members) pieceFiles[member.index]!],
          directory: directory,
          name: nameFor(range),
        );
        if (made == null) {
          retry.add(range);
        } else {
          parts[range.index] = made;
          joined += 1;
        }
      }
      final fraction =
          (1 - joinShare) + joinShare * (position + 1) / remaining.length;
      onStage(position + 1, 0, fraction);
    }
    // Pieces that are not parts themselves are no longer needed.
    for (final entry in pieceFiles.entries) {
      if (!usedDirectly.contains(entry.key)) await _delete(entry.value.file);
    }
    if (retry.isNotEmpty) {
      await direct(retry,
          completedBefore: remaining.length - retry.length,
          fractionBefore: 1,
          fractionShare: 0);
    }
    return _StageResult(parts, joined);
  }

  String _concatPath(String path) => "file '${path.replaceAll("'", r"'\''")}'";

  bool _joinedPartValid(
      ClipSegmentProbeResult probe,
      PublishMediaMetadata source,
      PublishMediaMetadata first,
      double frameRate,
      ClipSegmentRange range,
      int sizeBytes,
      {double frameRateTolerance = .05,
      double? slowest,
      double? fastest}) {
    final media = probe.metadata;
    if (!_validMetadata(media)) return false;
    final duration = media.durationSeconds!;
    final fps = media.fps;
    final decoded = probe.decodedPrefixFrameCount;
    final measured = PublishVideoSource.fromMediaMetadata(media)
        ?.estimatedVideoBitsPerSecond;
    final container = media.container?.split(',');
    return media.sizeBytes == sizeBytes &&
        media.videoCodec == first.videoCodec &&
        media.width == first.width &&
        media.height == first.height &&
        fps != null &&
        fps >= (slowest ?? frameRate) - frameRateTolerance &&
        fps <= (fastest ?? frameRate) + frameRateTolerance &&
        fps <= _maxPartFps &&
        container != null &&
        container.contains('mp4') &&
        media.hasAudio == source.hasAudio &&
        (!media.hasAudio || media.audioCodec == 'aac') &&
        decoded != null &&
        // Joined Media3 pieces (looser frame-rate tolerance) may start their
        // picture a few frames after the sound, as single pieces may.
        decoded >=
            (frameRateTolerance > .05
                ? math.max(1, (math.min(duration, 2) * frameRate * .75).floor())
                : math.max(
                    1, (math.min(duration, 2) * frameRate).round() - 2)) &&
        (duration - range.durationSeconds).abs() <= _partDurationTolerance &&
        duration >= range.minimumDurationSeconds &&
        duration <= range.maximumDurationSeconds &&
        (measured == null || measured <= instagramReelsMaxVideoBitsPerSecond);
  }

  Future<ClipSegmentResult?> _join({
    required ClipSegmentRequest request,
    required PublishMediaMetadata source,
    required ClipSegmentRange range,
    required List<ClipSegmentResult> members,
    required Directory directory,
    required String name,
    double frameRateTolerance = publishFrameRateTolerance,
  }) async {
    final first = members.first.metadata;
    final frameRate = first.fps;
    // Media3 pieces (the looser tolerance) keep the source's own timing, so
    // pieces of a variable-rate source may differ by more than that (a
    // screen recording idles in one piece and moves in the next); only
    // their size and codec must match.
    final sourceTimed = frameRateTolerance > .05;
    // Pieces encoded at different settings (a step down during the batch)
    // cannot be joined without encoding again.
    if (frameRate == null ||
        members.any((member) =>
            member.metadata.width != first.width ||
            member.metadata.height != first.height ||
            member.metadata.videoCodec != first.videoCodec ||
            member.metadata.fps == null ||
            (!sourceTimed &&
                (member.metadata.fps! - frameRate).abs() >
                    frameRateTolerance))) {
      return null;
    }
    final rates = [for (final member in members) member.metadata.fps!];
    final separator = Platform.pathSeparator;
    final id = 'joined-${DateTime.now().microsecondsSinceEpoch}-${_nextId++}';
    final list = File('${directory.path}$separator$id.txt');
    final output = File('${directory.path}$separator$id.mp4');
    Future<void> discard() async {
      await _delete(output);
      await _delete(list);
    }

    try {
      // Each piece starts at its planned place. Without a duration the concat
      // demuxer used each file's longest stream, and a Media3 piece's sound
      // runs about 15 ms past its picture, so the picture moved later at
      // every seam (sound 48 ms early after the second piece on a POCO M6
      // Pro).
      await list.writeAsString([
        'ffconcat version 1.0',
        for (final member in members) ...[
          _concatPath(member.file.path),
          ('duration '
              '${(member.endSeconds - member.startSeconds).toStringAsFixed(6)}'),
        ],
        '',
      ].join('\n'));
      final hasAudio = source.hasAudio;
      final arguments = [
        '-y',
        '-f',
        'concat',
        '-safe',
        '0',
        '-i',
        list.path,
        if (hasAudio) ...[
          '-ss',
          range.startSeconds.toStringAsFixed(6),
          '-t',
          range.durationSeconds.toStringAsFixed(6),
          '-i',
          request.inputFile.path,
        ],
        '-map',
        '0:v:0',
        if (hasAudio) ...['-map', '1:a:0'],
        '-c:v',
        'copy',
        // The demuxer also moves the picture by each piece's earliest sound
        // (a Media3 piece's sound starts 33 ms early), so the picture is
        // moved back to start at 0, presentation and decode times together.
        '-bsf:v',
        'setts=ts=TS-STARTPTS',
        // AAC sound is copied from the source for the part's own range: one
        // continuous track, no seam between pieces and no encode (encoding
        // it took most of a 13-20 s join on a POCO M6 Pro). Other codecs
        // are encoded to AAC.
        if (hasAudio)
          ...(source.audioCodec == 'aac'
              ? ['-c:a', 'copy']
              : ['-c:a', 'aac', '-b:a', '192k']),
        // No output limit: the pieces end the picture and the sound input's
        // own range ends the sound. A limit on the output applied before the
        // move back and dropped the last picture.
        if (request.indexAtFront) ...['-movflags', '+faststart'],
        output.path,
      ];
      bool succeeded;
      try {
        succeeded = await _bounded(
            () => _run(arguments), joinTimeout, request, discard);
      } on TimeoutException {
        succeeded = false;
      }
      await _delete(list);
      if (!succeeded || !await output.exists() || await output.length() <= 0) {
        await discard();
        return null;
      }
      final sizeBytes = await output.length();
      final probe = await _probeFile(request, output.path);
      if (probe == null ||
          !_joinedPartValid(probe, source, first, frameRate, range, sizeBytes,
              frameRateTolerance: math.max(.05, frameRateTolerance),
              slowest: rates.reduce(math.min),
              fastest: rates.reduce(math.max))) {
        await discard();
        return null;
      }
      final media = probe.metadata;
      // Each seam must decode cleanly.
      var seam = 0.0;
      for (final member in members.take(members.length - 1)) {
        seam += member.endSeconds - member.startSeconds;
        if (!await _decodes(request, output.path,
            start: math.max(0, seam - 1), duration: 2)) {
          await discard();
          return null;
        }
      }
      return ClipSegmentResult(
        file: output,
        fileName: name,
        index: range.index,
        startSeconds: range.startSeconds,
        endSeconds: range.endSeconds,
        metadata: media,
      );
    } on ClipSegmentException {
      await discard();
      rethrow;
    } catch (_) {
      await discard();
      return null;
    }
  }
}

class _NativeOutcome {
  const _NativeOutcome({
    required this.reason,
    required this.detail,
    required this.seconds,
    this.optimization,
    this.part,
  });
  final String reason;

  /// What happened, for the test-build log: no paths or file names.
  final String detail;
  final double seconds;
  final String? optimization;
  final ClipSegmentResult? part;
}

class _StageResult {
  const _StageResult(this.parts, this.joined, {this.failure});
  final Map<int, ClipSegmentResult> parts;
  final int joined;

  /// Why the stage stopped early, or null.
  final String? failure;
}
