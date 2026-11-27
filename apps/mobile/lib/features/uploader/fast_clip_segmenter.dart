import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit_config.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new_video/return_code.dart';
import 'package:flutter/foundation.dart';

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
    required this.dropFrames,
  });

  final bool copy;
  final bool transcode;

  /// Why copy (or both) cannot be used, or `none`.
  final String reason;
  final ({int width, int height}) size;
  final int frameRate;
  final int videoBitsPerSecond;
  final int? sourceBitsPerSecond;
  final bool dropFrames;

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

  /// Reports [completed] finished parts, the current part's [partFraction]
  /// and [overall] work. It never goes back.
  void report(int completed, double partFraction, double overall) {
    completed = completed.clamp(0, total);
    partFraction = partFraction.clamp(0.0, .99).toDouble();
    if (completed < _completed ||
        (completed == _completed && partFraction < _partFraction)) {
      completed = _completed;
      partFraction = _partFraction;
    }
    if (completed > _completed) {
      _completed = completed;
      _partFraction = completed == total ? 0 : partFraction;
    } else {
      _partFraction = partFraction;
    }
    _overall = math.max(_overall, overall.clamp(0.0, 1.0).toDouble());
    try {
      request.onPartProgress?.call(ClipSegmentProgress(
        completedParts: _completed,
        totalParts: total,
        partFraction: _partFraction,
        overallFraction: _overall,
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
    ClipSegmentDirectoryCreator? createTemporaryDirectory,
    void Function(ClipSplitEngineReport report)? onReport,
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
        _probeOutput = probeOutput ??
            probe ??
            ((path) => clipSegmentNativeProbe(path, countDecodedFrames: true)),
        _run = run ?? clipSegmentNativeRender,
        _check = check ?? _nativeCheck,
        _createTemporaryDirectory =
            createTemporaryDirectory ?? createClipSplitWorkDirectory,
        _onReport = onReport ?? _logReport;

  final bool isAndroid;
  final bool isIOS;
  final UploaderClipSegmenter _ffmpeg;
  final NativeClipCutter? _nativeCut;
  final ClipSegmentProbe _probe;
  final ClipSegmentProbe _probeOutput;
  final ClipSegmentRunner _run;
  final ClipCheckRunner _check;
  final ClipSegmentDirectoryCreator _createTemporaryDirectory;
  final void Function(ClipSplitEngineReport report) _onReport;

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
    // Trims at send time cut a watermarked copy and keep their own rules.
    if (request.endsMayExceedSource || (!isAndroid && !isIOS)) {
      return _ffmpeg(request);
    }
    final ranges = List<ClipSegmentRange>.of(request.ranges);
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
    String? optimization;
    final plan = _nativeCut != null && isAndroid
        ? _planNative(request, source, ranges)
        : null;
    final skipReason =
        plan?.reason ?? (isAndroid ? 'unavailable' : 'not_android');
    var fallbackReason = 'none';
    final firstEngine = plan?.first ?? ClipSplitEngine.ffmpeg;
    var engine = plan?.first;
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
        );

    try {
      for (var position = 0;
          plan != null && position < ranges.length && engine != null;
          position++) {
        final range = ranges[position];
        while (engine != null) {
          _checkCancelled(request);
          await _checkSource(request.inputFile, original);
          progress.report(
              position, 0, totalSeconds > 0 ? doneSeconds / totalSeconds : 0);
          final outcome = await _nativePart(
            request: request,
            source: source,
            plan: plan,
            range: range,
            mode: engine == ClipSplitEngine.copy
                ? NativeClipCutMode.copy
                : NativeClipCutMode.transcode,
            directory: directory,
            name: '${baseName}_part_${position + 1}.mp4',
            onFraction: (fraction) => progress.report(
                position,
                fraction,
                totalSeconds > 0
                    ? (doneSeconds + fraction * range.durationSeconds) /
                        totalSeconds
                    : 0),
          );
          if (engine == ClipSplitEngine.copy && optimization == null) {
            optimization = outcome.optimization;
          }
          final part = outcome.part;
          if (part != null) {
            done[range.index] = part;
            if (engine == ClipSplitEngine.copy) {
              copyParts += 1;
            } else {
              transcodeParts += 1;
            }
            break;
          }
          if (fallbackReason == 'none') fallbackReason = outcome.reason;
          // A failed engine is skipped for the rest of this split.
          engine = engine == ClipSplitEngine.copy && plan.transcode
              ? ClipSplitEngine.transcode
              : null;
        }
        if (engine == null) break;
        doneSeconds += range.durationSeconds;
        progress.report(
            position + 1, 0, totalSeconds > 0 ? doneSeconds / totalSeconds : 1);
      }

      final remaining =
          ranges.where((range) => !done.containsKey(range.index)).toList();
      if (remaining.isNotEmpty) {
        final finished = done.length;
        final stageSeconds = remaining.fold<double>(
            0, (sum, range) => sum + range.durationSeconds);
        final before = doneSeconds;
        void stage(int completed, double partFraction, double fraction) =>
            progress.report(
                finished + completed,
                partFraction,
                totalSeconds > 0
                    ? (before + fraction * stageSeconds) / totalSeconds
                    : 0);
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
          parts: List.unmodifiable(parts), cleanup: cleanup);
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
      PublishMediaMetadata source, List<ClipSegmentRange> ranges) {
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
    var reason = 'none';
    bool fail(String why) {
      if (reason == 'none') reason = why;
      return false;
    }

    // HDR stays on FFmpeg, whose tone-mapping is known; Media3's GPU
    // tone-mapping differs between phones.
    final transcode = (!isHdr || fail('hdr')) &&
        ((codec == 'h264' || codec == 'hevc') || fail('codec')) &&
        (mp4 || fail('container'));
    // A copied part keeps the source's bitrate, so copy only when that is
    // no more than what an encode would use; a heavier source is encoded to
    // the recommended rate instead, as before.
    final copy = transcode &&
        (codec == 'h264' || fail('copy_codec')) &&
        ((size.width == upright.width && size.height == upright.height) ||
            fail('copy_size')) &&
        ((fps != null && fps <= 60.5 && (fps - frameRate).abs() <= 1) ||
            fail('copy_fps')) &&
        ((sourceRate != null && sourceRate <= bitrate) ||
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
        dropFrames: false,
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
      dropFrames: fps != null && fps > frameRate + 1,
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

  /// The picture at [offset] seconds into the part matches the source at
  /// the same moment.
  Future<bool> _pictureMatches(ClipSegmentRequest request, String path,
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
    if (run == null || !run.succeeded) return false;
    final matches = RegExp(r'All:\s*([0-9.]+)').allMatches(run.output);
    if (matches.isEmpty) return false;
    final similarity = double.tryParse(matches.last.group(1)!);
    return similarity != null &&
        similarity.isFinite &&
        similarity >= clipPictureCheckMinimumSimilarity;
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
    final separator = Platform.pathSeparator;
    final id = 'clip-${DateTime.now().microsecondsSinceEpoch}-${_nextId++}';
    final output = File('${directory.path}$separator$id.mp4');
    Future<void> discard() => _delete(output);
    final copy = mode == NativeClipCutMode.copy;
    final cut = NativeClipCutRequest(
      id: id,
      inputPath: request.inputFile.path,
      outputPath: output.path,
      startMicroseconds: _ticks(range.startSeconds),
      endMicroseconds: _ticks(range.endSeconds),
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
          durationSeconds: range.durationSeconds,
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
      return const _NativeOutcome(reason: 'timeout');
    } on ClipSegmentException {
      await discard();
      rethrow;
    } catch (_) {
      await discard();
      return const _NativeOutcome(reason: 'native_error');
    } finally {
      poll?.cancel();
    }
    if (!result.ok) {
      await discard();
      if (result.error == 'cancelled') _checkCancelled(request);
      return _NativeOutcome(
          reason:
              result.error == 'unavailable' ? 'unavailable' : 'native_error',
          optimization: result.optimization);
    }
    final probe = await _verifyNative(
        request: request,
        source: source,
        plan: plan,
        range: range,
        mode: mode,
        output: output);
    if (probe == null) {
      await discard();
      return _NativeOutcome(
          reason: 'check_failed', optimization: result.optimization);
    }
    return _NativeOutcome(
      reason: 'none',
      optimization: result.optimization,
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

  /// The output's probe when it is a usable part, else null.
  Future<ClipSegmentProbeResult?> _verifyNative({
    required ClipSegmentRequest request,
    required PublishMediaMetadata source,
    required _NativePlan plan,
    required ClipSegmentRange range,
    required NativeClipCutMode mode,
    required File output,
  }) async {
    if (!await output.exists()) return null;
    final sizeBytes = await output.length();
    if (sizeBytes <= 0) return null;
    final probe = await _probeFile(request, output.path);
    if (probe == null) return null;
    final media = probe.metadata;
    if (!_validMetadata(media) || media.sizeBytes != sizeBytes) return null;
    final duration = media.durationSeconds!;
    final fps = media.fps;
    final copy = mode == NativeClipCutMode.copy;
    final sizeMatches = copy
        ? media.width == source.width && media.height == source.height
        : media.width == plan.size.width && media.height == plan.size.height;
    final fpsMatches = fps != null &&
        (copy
            ? source.fps != null &&
                (fps - source.fps!).abs() <= math.max(1.0, source.fps! * .03)
            : (fps - plan.frameRate).abs() <= 1) &&
        fps <= 60.5;
    final measured = PublishVideoSource.fromMediaMetadata(media)
        ?.estimatedVideoBitsPerSecond;
    final container = media.container?.split(',');
    final decoded = probe.decodedPrefixFrameCount;
    final expectedFrames =
        fps == null ? 0 : (math.min(duration, 2) * fps).round();
    final accepted = media.videoCodec == 'h264' &&
        sizeMatches &&
        fpsMatches &&
        container != null &&
        container.contains('mp4') &&
        media.hasAudio == source.hasAudio &&
        (!media.hasAudio || media.audioCodec == 'aac') &&
        decoded != null &&
        decoded >= math.max(1, expectedFrames - 2) &&
        (duration - range.durationSeconds).abs() <= _partDurationTolerance &&
        duration >= range.minimumDurationSeconds &&
        duration <= range.maximumDurationSeconds &&
        (measured == null || measured <= instagramReelsMaxVideoBitsPerSecond) &&
        sizeBytes <= publishUploadMaxBytes;
    if (!accepted) return null;
    // Copied parts: the encoded head meets the copied stream at the first
    // keyframe, and the copied tail must not miss reference frames.
    if (copy) {
      if (!await _decodes(request, output.path,
          start: 0, duration: math.min(duration, 4))) {
        return null;
      }
      if (!await _decodes(request, output.path,
          start: math.max(0, duration - 2))) {
        return null;
      }
    }
    final matches = await _pictureMatches(
        request, output.path, range, math.min(.5, duration / 2));
    return matches ? probe : null;
  }

  Future<_StageResult> _ffmpegStage({
    required ClipSegmentRequest request,
    required PublishMediaMetadata source,
    required List<ClipSegmentRange> ranges,
    required List<ClipSegmentRange> remaining,
    required Directory directory,
    required List<ClipSegmentBatchResult> batches,
    required String baseName,
    required void Function(int completed, double partFraction, double fraction)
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
            fractionBefore + update.overallFraction * fractionShare),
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

    final pieces = clipSplitPieces(remaining);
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
        onStage(completed, virtual - completed, fraction);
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
      int sizeBytes) {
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
        (fps - frameRate).abs() <= .05 &&
        container != null &&
        container.contains('mp4') &&
        media.hasAudio == source.hasAudio &&
        (!media.hasAudio || media.audioCodec == 'aac') &&
        decoded != null &&
        decoded >=
            math.max(1, (math.min(duration, 2) * frameRate).round() - 2) &&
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
  }) async {
    final first = members.first.metadata;
    final frameRate = first.fps;
    // Pieces encoded at different settings (a step down during the batch)
    // cannot be joined without encoding again.
    if (frameRate == null ||
        members.any((member) =>
            member.metadata.width != first.width ||
            member.metadata.height != first.height ||
            member.metadata.videoCodec != first.videoCodec ||
            member.metadata.fps == null ||
            (member.metadata.fps! - frameRate).abs() >
                publishFrameRateTolerance)) {
      return null;
    }
    final separator = Platform.pathSeparator;
    final id = 'joined-${DateTime.now().microsecondsSinceEpoch}-${_nextId++}';
    final list = File('${directory.path}$separator$id.txt');
    final output = File('${directory.path}$separator$id.mp4');
    Future<void> discard() async {
      await _delete(output);
      await _delete(list);
    }

    try {
      await list.writeAsString([
        'ffconcat version 1.0',
        for (final member in members) _concatPath(member.file.path),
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
        if (hasAudio) ...['-c:a', 'aac', '-b:a', '192k'],
        '-t',
        range.durationSeconds.toStringAsFixed(6),
        '-movflags',
        '+faststart',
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
          !_joinedPartValid(
              probe, source, first, frameRate, range, sizeBytes)) {
        await discard();
        return null;
      }
      final media = probe.metadata;
      // Each seam must decode cleanly.
      var seam = 0.0;
      for (final member in members.take(members.length - 1)) {
        seam += member.endSeconds - member.startSeconds;
        if (!await _decodes(request, output.path,
            start: math.max(0, seam - 1.5), duration: 3)) {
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
  const _NativeOutcome({required this.reason, this.optimization, this.part});
  final String reason;
  final String? optimization;
  final ClipSegmentResult? part;
}

class _StageResult {
  const _StageResult(this.parts, this.joined);
  final Map<int, ClipSegmentResult> parts;
  final int joined;
}
