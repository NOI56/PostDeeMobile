import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit_config.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffprobe_session.dart';
import 'package:ffmpeg_kit_flutter_new_video/return_code.dart';
import 'package:path_provider/path_provider.dart';

import 'platform_publish_preflight.dart';
import 'publish_media_probe.dart';
import 'publish_video_plan.dart';
import 'tiktok_video_preparer.dart' show FfmpegRenderWatch;

const _clipTicksPerSecond = 1000000;

/// A part's video bitrate under the shared publish rule: the source's own
/// rate plus 25 percent, kept between the floor and cap for the part's size
/// and frame rate, and lowered so the longest part fits the upload limit.
/// A part may go to Instagram, so it also aims under Instagram's hard limit
/// ([instagramReelsTargetVideoBitsPerSecond]); the recommended caps are lower
/// anyway.
int clipSegmentVideoBitsPerSecond({
  required PublishMediaMetadata source,
  required int width,
  required int height,
  required int frameRate,
  required double partDurationSeconds,
}) {
  final cap = publishVideoBitrateCap(
      width: width, height: height, frameRate: frameRate);
  final publishSource = PublishVideoSource.fromMediaMetadata(source);
  if (publishSource == null) return cap;
  return targetVideoBitsPerSecond(
    source: publishSource,
    width: width,
    height: height,
    frameRate: frameRate,
    audioBitsPerSecond: source.hasAudio ? publishAudioBitsPerSecond : 0,
    maxFileBytes: publishUploadMaxBytes,
    durationSeconds: partDurationSeconds,
    maxVideoBitsPerSecond: instagramReelsTargetVideoBitsPerSecond,
  );
}

/// The constant frame rate of every part: the source's rate kept up to 60.
int clipSegmentFrameRate(PublishMediaMetadata source) => targetFrameRate(
    averageFrameRate: source.fps, realFrameRate: source.realFps);

/// Parts are at most 1080p class: the shorter side never exceeds this.
const clipSegmentMaxShortSide = publish1080ClassShortSide;

/// Output frame size for a part, in display orientation.
///
/// Sources up to 1080p class keep their size (rounded down to even numbers).
/// Larger ones, such as 4K phone recordings, are scaled so the short side is
/// 1080 with the same aspect ratio: Shorts, Reels and TikTok show about 1080
/// wide anyway, and a 4K encode costs roughly four times the work. Capping
/// the short side rather than the long side keeps tall 1080x2400 screen
/// recordings at their full width.
({int width, int height}) clipSegmentOutputSize(int width, int height) =>
    publishShortSideClassSize(width, height,
        maxShortSide: clipSegmentMaxShortSide);

/// Where a batch is, for a progress display.
class ClipSegmentProgress {
  const ClipSegmentProgress({
    required this.completedParts,
    required this.totalParts,
    required this.partFraction,
    required this.overallFraction,
    this.partAttempt = 1,
    this.methodChanged = false,
  });

  /// Parts already encoded and verified.
  final int completedParts;
  final int totalParts;

  /// How far the part now being encoded is, from 0 up to 0.99. It is 0 when
  /// FFmpeg reports no progress, so whole parts still advance the display.
  /// It starts over from 0 when [partAttempt] rises or [methodChanged]
  /// switches on, so a part made again does not sit at the old percent.
  final double partFraction;

  /// Whole-batch progress from 0 to 1, weighted by each part's duration.
  /// It never goes back, not even while a part is made again.
  final double overallFraction;

  /// Which try of the current part this is, from 1. Above 1 the part is
  /// being made again another way (a lower frame rate or bitrate, or no
  /// tone-map) and [partFraction] started over.
  final int partAttempt;

  /// The current part moved to another, slower method after a faster one
  /// could not make it, and [partFraction] started over.
  final bool methodChanged;
}

/// How far past the source's end a range may reach and still be cut to the
/// end: a few frames, which a watermark or re-encode can drop from the tail.
const double clipSegmentEndSlackSeconds = 0.25;

/// How far an automatic cut point may move to reach a keyframe.
const clipSplitKeyframeSnapSeconds = 1.0;

/// An explicit source interval. Different channel plans may overlap.
class ClipSegmentRange {
  const ClipSegmentRange({
    required this.index,
    required this.startSeconds,
    required this.endSeconds,
    required this.minimumDurationSeconds,
    required this.maximumDurationSeconds,
    this.keyframeSnapSeconds = 0,
    this.copyAllowed = true,
    this.hardwareAllowed = true,
  });
  final int index;
  final double startSeconds;
  final double endSeconds;
  final double minimumDurationSeconds;
  final double maximumDurationSeconds;

  /// How far a cut point inside the source may move to the nearest keyframe
  /// so the part can be copied without encoding (automatic splits only; 0
  /// keeps the exact frame). A moved part reports its real range in
  /// [ClipSegmentResult.startSeconds] and [ClipSegmentResult.endSeconds].
  final double keyframeSnapSeconds;

  /// Whether the fast engine may copy this part from the source without
  /// encoding. A trim at send time allows it only when the copy needs no
  /// render that FFmpeg's part would not (see `ChannelTrimCutPlan`).
  final bool copyAllowed;

  /// Whether the fast engine may make this part on the video hardware. When
  /// it may not, a part that is not copied is FFmpeg's own: encoded on its
  /// own at a constant frame rate, never joined from pieces.
  final bool hardwareAllowed;
  int get _durationTicks =>
      (endSeconds * _clipTicksPerSecond).round() -
      (startSeconds * _clipTicksPerSecond).round();

  // Match the planner and FFmpeg's six-decimal source intervals. Subtracting
  // their binary doubles directly can make an exact 90 seconds appear longer.
  double get durationSeconds => _durationTicks / _clipTicksPerSecond;
}

class ClipSegmentRequest {
  const ClipSegmentRequest({
    required this.inputFile,
    required this.fileName,
    required this.ranges,
    this.isCancelled,
    this.onProgress,
    this.onPartProgress,
    this.displayWidth,
    this.displayHeight,
    this.endsMayExceedSource = false,
    this.bitrateDurationSeconds,
    this.copyAtSourceRate = false,
    this.indexAtFront = false,
    this.acceptsFastPart,
  });
  final File inputFile;
  final String fileName;
  final List<ClipSegmentRange> ranges;

  /// Every part is prepared for its channels right after the cut, the way
  /// an untrimmed clip of this source is (trims at send time), so the fast
  /// engine may copy a source at its own video rate, up to Instagram's hard
  /// limit that every copy is checked against. Clip split uploads its parts
  /// as they are and copies only a source near the rate an encode would use.
  final bool copyAtSourceRate;

  /// Every part the fast engine writes has its index (`moov`) at the front
  /// of the file, which Meta asks for, as FFmpeg's parts always have. Trims
  /// at send time need it: their parts are not rewritten afterwards the way
  /// an original or a split part is.
  final bool indexAtFront;

  /// Whether a part the fast engine copied or made on the video hardware
  /// may be used as it is (it is read as [ClipSegmentResult.metadata]). A
  /// refused part is made by the next engine, ending with FFmpeg, whose
  /// parts are always used. Null uses every part that passes its checks.
  final ClipSegmentPartCheck? acceptsFastPart;

  /// The longest file these ranges end up in, when that is longer than any
  /// single range: pieces rendered once and joined into longer parts must
  /// still use a bitrate whose joined part fits the upload limit. Null uses
  /// the longest range.
  final double? bitrateDurationSeconds;

  /// True when [inputFile] is a re-encoded copy (a watermarked clip) of the
  /// file the ranges were checked against: a range may then end up to
  /// [clipSegmentEndSlackSeconds] past this file's end and is cut to its end.
  /// Clip split cuts the file it measured, so a range past its end stays an
  /// error there.
  final bool endsMayExceedSource;

  /// The upright size the seller sees, when the caller knows it. A phone
  /// recording is often stored sideways with a rotate flag that the in-app
  /// FFprobe may not report, while FFmpeg still turns the frames upright; the
  /// parts must then be scaled to this upright size, not the stored one.
  final int? displayWidth;
  final int? displayHeight;
  final bool Function()? isCancelled;
  final void Function(int completed, int total)? onProgress;

  /// Finer progress, including the part now being encoded (trim cuts and
  /// split parts alike). The overall fraction never goes back; a part's
  /// retry starts its part fraction over from 0 and reports the attempt
  /// ([ClipSegmentProgress.partAttempt]). Display only: errors thrown by
  /// this callback are ignored.
  final void Function(ClipSegmentProgress progress)? onPartProgress;
}

class ClipSegmentResult {
  const ClipSegmentResult({
    required this.file,
    required this.fileName,
    required this.index,
    required this.startSeconds,
    required this.endSeconds,
    required this.metadata,
  });
  final File file;
  final String fileName;
  final int index;
  final double startSeconds;
  final double endSeconds;
  final PublishMediaMetadata metadata;
}

class ClipSegmentBatchResult {
  ClipSegmentBatchResult({
    required this.parts,
    this.workingDirectory,
    this.cleanup,
    this.hdrToneMapSkipped = false,
  });
  final List<ClipSegmentResult> parts;

  /// The source was HDR, but at least one part was cut without the
  /// HDR-to-SDR colour conversion, so it may look paler than the original.
  final bool hdrToneMapSkipped;
  final Directory? workingDirectory;
  final Future<void> Function()? cleanup;
  Future<void>? _cleanupFuture;

  Future<void> cleanupTemporaryFiles() => _cleanupFuture ??= cleanup != null
      ? cleanup!()
      : workingDirectory == null
          ? Future.value()
          : _deleteDirectory(workingDirectory!);
}

class ClipSegmentException implements Exception {
  const ClipSegmentException(this.message, {this.isCancelled = false});
  final String message;
  final bool isCancelled;
  @override
  String toString() => message;
}

typedef UploaderClipSegmenter = Future<ClipSegmentBatchResult> Function(
    ClipSegmentRequest request);

/// See [ClipSegmentRequest.acceptsFastPart].
typedef ClipSegmentPartCheck = bool Function(
    ClipSegmentRange range, PublishMediaMetadata part);
typedef ClipSegmentRunner = Future<ClipSegmentTask<bool>> Function(
    List<String> arguments);
typedef ClipSegmentProbe = Future<ClipSegmentTask<ClipSegmentProbeResult?>>
    Function(String path);
typedef ClipSegmentDirectoryCreator = Future<Directory> Function(String prefix);

/// One native session: cancellation must never target unrelated FFmpeg work.
class ClipSegmentTask<T> {
  const ClipSegmentTask({required this.result, required this.cancel});
  final Future<T> result;
  final Future<void> Function() cancel;
}

class ClipSegmentProbeResult {
  const ClipSegmentProbeResult({
    required this.metadata,
    this.decodedPrefixFrameCount,
  });
  final PublishMediaMetadata metadata;
  final int? decodedPrefixFrameCount;
}

Future<ClipSegmentTask<bool>> _nativeRender(List<String> arguments) async {
  final session = await FFmpegSession.create(arguments);
  final id = session.getSessionId();
  if (id == null) throw StateError('Missing clip segmentation session');
  final result = () async {
    // Await this session's MethodChannel completion, not global engine events.
    await FFmpegKitConfig.ffmpegExecute(session);
    return ReturnCode.isSuccess(await session.getReturnCode());
  }();
  return ClipSegmentTask(result: result, cancel: () => FFmpegKit.cancel(id));
}

Future<ClipSegmentTask<ClipSegmentProbeResult?>> _nativeProbe(String path,
    {bool countDecodedFrames = false}) async {
  final session = await FFprobeSession.create([
    '-v',
    'error',
    '-print_format',
    'json',
    '-show_format',
    '-show_streams',
    if (countDecodedFrames) ...['-count_frames', '-read_intervals', '0%+2'],
    '-i',
    path,
  ]);
  final id = session.getSessionId();
  if (id == null) throw StateError('Missing clip probe session');
  final result = () async {
    await FFmpegKitConfig.ffprobeExecute(session);
    if (!ReturnCode.isSuccess(await session.getReturnCode())) return null;
    final output = await session.getOutput();
    if (output == null || output.length > 131072) return null;
    final properties = jsonDecode(output);
    if (properties is! Map) return null;
    final streams = properties['streams'];
    final video = streams is List
        ? streams.whereType<Map>().where((stream) {
            final disposition = stream['disposition'];
            return stream['codec_type'] == 'video' &&
                !(disposition is Map &&
                    '${disposition['attached_pic']}' == '1');
          }).firstOrNull
        : null;
    return ClipSegmentProbeResult(
      metadata: readPublishMediaMetadata(properties,
          sizeBytes: await File(path).length()),
      decodedPrefixFrameCount: int.tryParse('${video?['nb_read_frames']}'),
    );
  }();
  return ClipSegmentTask(result: result, cancel: () => FFmpegKit.cancel(id));
}

/// The FFmpeg session runner every clip-split render uses on a device.
Future<ClipSegmentTask<bool>> clipSegmentNativeRender(List<String> arguments) =>
    _nativeRender(arguments);

/// The FFprobe reader for clip-split sources and outputs. With
/// [countDecodedFrames] it also decodes the first two seconds and reports
/// how many frames came out.
Future<ClipSegmentTask<ClipSegmentProbeResult?>> clipSegmentNativeProbe(
        String path,
        {bool countDecodedFrames = false}) =>
    _nativeProbe(path, countDecodedFrames: countDecodedFrames);

/// Throws the split's own message when [ranges] cannot be cut from a source
/// of [sourceDuration] seconds: empty or more than 64 ranges, repeated
/// indices, empty or reversed ranges, ranges past the end, or a range outside
/// its own length limits.
void checkClipSegmentRanges(
    List<ClipSegmentRange> ranges, double sourceDuration) {
  if (ranges.isEmpty || ranges.length > 64) throw _failed;
  final indices = <int>{};
  for (final range in ranges) {
    if (range.index < 0 ||
        !indices.add(range.index) ||
        !range.startSeconds.isFinite ||
        !range.endSeconds.isFinite ||
        !range.minimumDurationSeconds.isFinite ||
        !range.maximumDurationSeconds.isFinite ||
        range.startSeconds < 0 ||
        range.endSeconds <= range.startSeconds ||
        range.endSeconds > sourceDuration + .001 ||
        range.minimumDurationSeconds < 0 ||
        range.maximumDurationSeconds <= 0 ||
        range.minimumDurationSeconds > range.maximumDurationSeconds) {
      throw const ClipSegmentException(
          'ช่วงเวลาที่แบ่งคลิปไม่ถูกต้อง กรุณาเลือกใหม่');
    }
    if (range._durationTicks <= 0 ||
        range._durationTicks <
            (range.minimumDurationSeconds * _clipTicksPerSecond).round() ||
        range._durationTicks >
            (range.maximumDurationSeconds * _clipTicksPerSecond).round()) {
      throw const ClipSegmentException(
          'ช่วงเวลาที่แบ่งคลิปไม่ถูกต้อง กรุณาเลือกใหม่');
    }
  }
}

/// The split's general failure and cancel messages, shared by every engine.
const clipSegmentFailed = _failed;
const clipSegmentCancelled = _cancelled;

Future<void> _deleteDirectory(Directory directory) async {
  if (await directory.exists()) await directory.delete(recursive: true);
}

/// Parts older than this are leftovers from a split the app never finished.
const clipSplitWorkStaleAfter = Duration(hours: 6);

/// Split parts can be large (a full-length member is as big as the source).
/// Android may delete files in the OS cache folder (`Directory.systemTemp`,
/// which is `code_cache`) while a split is still writing them whenever the
/// device is low on storage. Keep the work in the app support folder, which
/// Android never purges, next to the draft store that adopts the parts.
Future<Directory> createClipSplitWorkDirectory(String prefix,
    {Future<Directory> Function()? supportDirectory,
    DateTime Function()? now}) async {
  final support = await (supportDirectory ?? getApplicationSupportDirectory)();
  final root =
      Directory('${support.path}${Platform.pathSeparator}clip-split-work');
  await root.create(recursive: true);
  await _removeStaleClipSplitWork(root, prefix, (now ?? DateTime.now)());
  return root.createTemp(prefix);
}

Future<void> _removeStaleClipSplitWork(
    Directory root, String prefix, DateTime now) async {
  try {
    await for (final entry in root.list(followLinks: false)) {
      if (entry is! Directory) continue;
      final name = entry.path.split(Platform.pathSeparator).last;
      if (!name.startsWith(prefix)) continue;
      // A part being written keeps updating; judge by the newest file, or by
      // the folder itself while it is still empty.
      DateTime? newest;
      await for (final file in entry.list(followLinks: false)) {
        final modified = (await file.stat()).modified;
        if (newest == null || modified.isAfter(newest)) newest = modified;
      }
      newest ??= (await entry.stat()).modified;
      if (now.difference(newest) > clipSplitWorkStaleAfter) {
        await entry.delete(recursive: true);
      }
    }
  } on FileSystemException {
    // Cleanup is best effort; it must never block a new split.
  }
}

const _cancelled = ClipSegmentException('หยุดแบ่งคลิปแล้ว', isCancelled: true);
const _failed = ClipSegmentException('แบ่งคลิปไม่สำเร็จ กรุณาลองอีกครั้ง');

/// Creates local publish copies only. It never uploads, posts, or spends quota.
class FfmpegClipSegmenter {
  FfmpegClipSegmenter({
    bool? isAndroid,
    bool? isIOS,
    ClipSegmentDirectoryCreator? createTemporaryDirectory,
    ClipSegmentRunner? run,
    ClipSegmentProbe? probe,
    this.renderTimeout,
    this.probeTimeout = const Duration(seconds: 30),
    this.cancelTimeout = const Duration(seconds: 2),
    this.cancellationPollInterval = const Duration(milliseconds: 100),
    this.progressPollInterval = const Duration(milliseconds: 500),
    this.stallTimeout = publishRenderStallTimeout,
  })  : isAndroid = isAndroid ?? Platform.isAndroid,
        isIOS = isIOS ?? Platform.isIOS,
        _createTemporaryDirectory =
            createTemporaryDirectory ?? createClipSplitWorkDirectory,
        _run = run ?? _nativeRender,
        _probe = probe ?? _nativeProbe,
        _probeOutput =
            probe ?? ((path) => _nativeProbe(path, countDecodedFrames: true));

  final bool isAndroid;
  final bool isIOS;
  final ClipSegmentDirectoryCreator _createTemporaryDirectory;
  final ClipSegmentRunner _run;
  final ClipSegmentProbe _probe;
  final ClipSegmentProbe _probeOutput;

  /// A fixed time for every part render. Null (the default) scales each
  /// render with the part, see [publishVideoRenderTimeout].
  final Duration? renderTimeout;
  final Duration probeTimeout;
  final Duration cancelTimeout;
  final Duration cancellationPollInterval;
  final Duration progressPollInterval;

  /// A part render whose FFmpeg progress has not moved for this long is
  /// stopped and treated like one that ran out of time.
  final Duration stallTimeout;

  void _checkCancelled(ClipSegmentRequest request) {
    if (request.isCancelled?.call() ?? false) throw _cancelled;
  }

  Future<void> _cancel<T>(
      ClipSegmentTask<T> task, Future<void> Function() discard) async {
    // Observe and clean up a late native result even after the bounded wait.
    unawaited(task.result
        .then<void>((_) => discard(),
            onError: (Object _, StackTrace __) => discard())
        .catchError((_) {}));
    try {
      await task.cancel().timeout(cancelTimeout);
    } catch (_) {/* Session cancellation is best effort. */}
    try {
      await task.result.timeout(cancelTimeout);
    } catch (_) {/* An unresponsive session cannot become a ready result. */}
  }

  /// Runs one native session within [timeout]. A cancel throws
  /// [ClipSegmentException]; running out of time, or [watch] seeing the
  /// render stall, throws [TimeoutException]. Either way only this session
  /// is cancelled.
  Future<T> _bounded<T>(
      Future<ClipSegmentTask<T>> Function() start,
      Duration timeout,
      ClipSegmentRequest request,
      Future<void> Function() discard,
      {FfmpegRenderWatch? watch}) async {
    _checkCancelled(request);
    ClipSegmentTask<T>? task;
    var expired = false;
    final cancelled = Completer<T>();
    final timer = Timer.periodic(cancellationPollInterval, (_) {
      if ((request.isCancelled?.call() ?? false) && !cancelled.isCompleted) {
        cancelled.completeError(_cancelled);
      }
    });
    final operation = () async {
      final started = await start();
      if (expired) {
        await _cancel(started, discard);
        await discard();
        throw _failed;
      }
      task = started;
      return started.result;
    }();
    try {
      final result = await Future.any([
        operation,
        cancelled.future,
        if (watch != null) watch.failOnStall<T>(),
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

  /// A watermarked or re-encoded copy can come out a few frames shorter than
  /// the original whose length the seller's range was checked against. A
  /// range that ends within [clipSegmentEndSlackSeconds] past this file's end
  /// ends at this file's end instead of failing the whole send.
  void _clampEndsToSource(List<ClipSegmentRange> ranges, double sourceDuration) {
    if (!sourceDuration.isFinite || sourceDuration <= 0) return;
    for (var index = 0; index < ranges.length; index++) {
      final range = ranges[index];
      if (range.endSeconds > sourceDuration &&
          range.endSeconds <= sourceDuration + clipSegmentEndSlackSeconds &&
          range.startSeconds < sourceDuration) {
        ranges[index] = ClipSegmentRange(
          index: range.index,
          startSeconds: range.startSeconds,
          endSeconds: sourceDuration,
          minimumDurationSeconds: range.minimumDurationSeconds,
          maximumDurationSeconds: range.maximumDurationSeconds,
        );
      }
    }
  }

  void _validateRanges(List<ClipSegmentRange> ranges, double sourceDuration) =>
      checkClipSegmentRanges(ranges, sourceDuration);

  /// The caller's upright size, but only when it describes this video: the
  /// same two sides as the probe, in either order.
  ({int width, int height}) _uprightSize(
      ClipSegmentRequest request, int probedWidth, int probedHeight) {
    final width = request.displayWidth;
    final height = request.displayHeight;
    final sameVideo = width != null &&
        height != null &&
        ((width == probedWidth && height == probedHeight) ||
            (width == probedHeight && height == probedWidth));
    return sameVideo
        ? (width: width, height: height)
        : (width: probedWidth, height: probedHeight);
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

  bool _validOutput(
      ClipSegmentProbeResult probe,
      PublishMediaMetadata source,
      ({int width, int height}) size,
      int frameRate,
      ClipSegmentRange range,
      int sizeBytes) {
    final media = probe.metadata;
    if (!_validMetadata(media)) return false;
    final duration = media.durationSeconds!;
    final expectedFrames = (duration.clamp(0, 2) * frameRate).round();
    final decoded = probe.decodedPrefixFrameCount;
    final container = media.container?.split(',');
    bool isTarget(double? rate) =>
        rate != null && (rate - frameRate).abs() < publishFrameRateTolerance;
    return media.sizeBytes == sizeBytes &&
        media.videoCodec == 'h264' &&
        isTarget(media.fps) &&
        (media.realFps == null || isTarget(media.realFps)) &&
        media.width == size.width &&
        media.height == size.height &&
        container != null &&
        container.contains('mp4') &&
        media.hasAudio == source.hasAudio &&
        (!media.hasAudio || media.audioCodec == 'aac') &&
        decoded != null &&
        decoded >= math.max(1, expectedFrames - 2) &&
        decoded <= expectedFrames + 2 &&
        (duration - range.durationSeconds).abs() <= 1 / frameRate + .025 &&
        duration >= range.minimumDurationSeconds &&
        duration <= range.maximumDurationSeconds;
  }

  Future<ClipSegmentBatchResult> call(ClipSegmentRequest request) async {
    Directory? ownedDirectory;
    Future<void> discard() async {
      final directory = ownedDirectory;
      if (directory != null) await _deleteDirectory(directory);
    }

    try {
      _checkCancelled(request);
      final ranges = List<ClipSegmentRange>.of(request.ranges);
      if ((!isAndroid && !isIOS) || ranges.isEmpty || ranges.length > 64) {
        throw _failed;
      }
      final original = await request.inputFile.stat();
      if (original.type != FileSystemEntityType.file || original.size <= 0) {
        throw _failed;
      }
      final sourceProbe = await _bounded(
          () => _probe(request.inputFile.path), probeTimeout, request, discard);
      if (sourceProbe == null || !_validMetadata(sourceProbe.metadata)) {
        throw const ClipSegmentException(
            'ตรวจสอบคลิปต้นฉบับไม่สำเร็จ กรุณาเลือกคลิปใหม่');
      }
      final source = sourceProbe.metadata;
      if (request.endsMayExceedSource) {
        _clampEndsToSource(ranges, source.durationSeconds!);
      }
      _validateRanges(ranges, source.durationSeconds!);
      await _checkSource(request.inputFile, original);
      _checkCancelled(request);
      final directory = await _createTemporaryDirectory('postdee-clip-parts-');
      // Do not assume ownership of an injected, nonempty, or source directory.
      final directoryPath = await directory.resolveSymbolicLinks();
      final sourcePath = await request.inputFile.resolveSymbolicLinks();
      final separator = Platform.pathSeparator;
      if (sourcePath
              .toLowerCase()
              .startsWith('${directoryPath.toLowerCase()}$separator') ||
          await directory.list(followLinks: false).isEmpty == false) {
        throw _failed;
      }
      ownedDirectory = directory;
      final parts = <ClipSegmentResult>[];
      final sourceName = request.fileName.replaceAll('\\', '/').split('/').last;
      final baseName = sourceName.replaceFirst(RegExp(r'\.[^.]+$'), '').trim();
      final upright = _uprightSize(request, source.width!, source.height!);
      final size = clipSegmentOutputSize(upright.width, upright.height);
      final longestRange =
          ranges.map((range) => range.durationSeconds).reduce(math.max);
      final joinedDuration = request.bitrateDurationSeconds;
      final longestPart = joinedDuration != null &&
              joinedDuration.isFinite &&
              joinedDuration > longestRange
          ? joinedDuration
          : longestRange;
      // A part measured above Instagram's hard limit lowers every later
      // part's bitrate by this share as well.
      var bitratePercent = 100;
      int partBitrate(int frameRate) =>
          clipSegmentVideoBitsPerSecond(
            source: source,
            width: size.width,
            height: size.height,
            frameRate: frameRate,
            partDurationSeconds: longestPart,
          ) *
          bitratePercent ~/
          100 ~/
          1000 *
          1000;
      // A failed, unverified, stalled or timed-out part (render or output
      // probe) steps down once per batch: to the lower frame rate (60 to 30,
      // 50 to 25), then without tone-mapping (if HDR). A part measured above
      // Instagram's limit is made once more at a lower bitrate. Each step is
      // kept for the rest of the batch, so attempts stay bounded; parts made
      // before a step keep their higher rate or bitrate.
      var frameRate = clipSegmentFrameRate(source);
      var videoBitsPerSecond = partBitrate(frameRate);
      var triedLowerRate = false;
      var triedLowerBitrate = false;
      // PQ/HLG parts are tone-mapped to SDR like every other publish file,
      // and tagged SDR BT.709 even when an attempt skips the tone-map.
      final isHdr =
          PublishVideoSource.fromMediaMetadata(source)?.isHdr ?? false;
      var toneMap = isHdr;
      // A delivered part was rendered from the HDR source without it.
      var hdrToneMapSkipped = false;
      final totalSeconds =
          ranges.fold<double>(0, (sum, range) => sum + range.durationSeconds);
      var doneSeconds = 0.0;
      // A retry starts its part over, but the batch never goes back.
      var overallFraction = 0.0;
      void report(int completed, double partFraction, double partSeconds,
          {int attempt = 1}) {
        overallFraction = math.max(
            overallFraction,
            totalSeconds > 0
                ? ((doneSeconds + partFraction * partSeconds) / totalSeconds)
                    .clamp(0.0, 1.0)
                    .toDouble()
                : completed / ranges.length);
        try {
          request.onPartProgress?.call(ClipSegmentProgress(
            completedParts: completed,
            totalParts: ranges.length,
            partFraction: partFraction,
            overallFraction: overallFraction,
            partAttempt: attempt,
          ));
        } catch (_) {/* A progress display must never stop the batch. */}
      }

      for (var position = 0; position < ranges.length; position++) {
        _checkCancelled(request);
        await _checkSource(request.inputFile, original);
        final range = ranges[position];
        final name = 'part_${position.toString().padLeft(4, '0')}';
        final output = File('${directory.path}$separator$name.mp4');
        report(position, 0, range.durationSeconds);
        var attemptNumber = 0;
        ClipSegmentProbeResult? verified;
        while (true) {
          attemptNumber += 1;
          final attempt = attemptNumber;
          // Every attempt renders the whole part again, so its percent
          // starts from 0 instead of holding the failed attempt's (often
          // 99%) for the whole redo.
          var partFraction = 0.0;
          if (attempt > 1) {
            report(position, 0, range.durationSeconds, attempt: attempt);
          }
          final attemptToneMap = toneMap;
          final attemptFrameRate = frameRate;
          final attemptBitrate = videoBitsPerSecond;
          // Each attempt writes its own files, so a timed-out session that
          // outlives its cancel cannot overwrite or delete a later attempt.
          final attemptName = '${name}_attempt$attemptNumber';
          final target = File('${directory.path}$separator$attemptName.mp4');
          final progressFile =
              File('${directory.path}$separator$attemptName.progress');
          Future<void> discardAttempt() async {
            try {
              if (await target.exists()) await target.delete();
            } catch (_) {/* The batch folder is removed on failure. */}
          }

          // FFmpeg appends to the progress file while it encodes. Read it
          // rather than its Android statistics events, which do not always
          // reach Flutter even while FFmpeg runs normally. The same file
          // stops a render whose progress has stalled.
          final watch = FfmpegRenderWatch(
            progressFile: progressFile,
            pollInterval: progressPollInterval,
            stallTimeout: stallTimeout,
            onSeconds: (seconds) {
              final fraction =
                  math.min(.99, seconds / range.durationSeconds).toDouble();
              if (fraction > partFraction) {
                partFraction = fraction;
                report(position, fraction, range.durationSeconds,
                    attempt: attempt);
              }
            },
          );
          var succeeded = false;
          try {
            succeeded = await _bounded(
                () => _run([
                      '-y',
                      '-stats_period',
                      '0.5',
                      '-progress',
                      progressFile.path,
                      // Seek on the input. As an output option, -ss decoded
                      // and dropped every frame before the start, so each
                      // later part re-read the whole clip up to its range.
                      // Because parts are re-encoded, FFmpeg's default
                      // accurate seek still decodes from the preceding
                      // keyframe and drops earlier frames, so cuts stay
                      // frame-exact; output checks below still verify it.
                      '-ss',
                      range.startSeconds.toStringAsFixed(6),
                      '-i',
                      request.inputFile.path,
                      '-t',
                      range.durationSeconds.toStringAsFixed(6),
                      '-map',
                      '0:v:0',
                      '-map',
                      '0:a?',
                      '-vf',
                      [
                        ('fps=$attemptFrameRate,'
                            'scale=${size.width}:${size.height}'),
                        if (attemptToneMap) publishHdrToneMapFilter,
                        if (isHdr) publishSdrColorFilter,
                      ].join(','),
                      '-c:v',
                      isAndroid ? 'h264_mediacodec' : 'h264_videotoolbox',
                      if (isAndroid) ...[
                        '-flags:v',
                        '-global_header',
                        '-bsf:v',
                        'extract_extradata'
                      ],
                      '-b:v',
                      '$attemptBitrate',
                      '-pix_fmt',
                      'yuv420p',
                      if (isHdr) ...publishSdrColorArguments,
                      '-r',
                      '$attemptFrameRate',
                      '-fps_mode',
                      'cfr',
                      '-c:a',
                      'aac',
                      '-b:a',
                      '192k',
                      '-movflags',
                      '+faststart',
                      target.path,
                    ]),
                renderTimeout ??
                    publishVideoRenderTimeout(
                      durationSeconds: range.durationSeconds,
                      width: size.width,
                      height: size.height,
                      frameRate: attemptFrameRate,
                      // Decoding a 4K or 120 FPS source costs more than
                      // encoding its 1080p-class part.
                      inputWidth: source.width,
                      inputHeight: source.height,
                      inputFrameRate: source.fps,
                      toneMap: attemptToneMap,
                    ),
                request,
                discardAttempt,
                watch: watch);
          } on TimeoutException {
            // Running out of time or stalling is a failed render; a cancel
            // still stops.
            succeeded = false;
          } finally {
            await watch.stop();
          }
          try {
            await progressFile.delete();
          } catch (_) {/* The work folder is removed with the batch anyway. */}
          final rendered =
              succeeded && await target.exists() && await target.length() > 0;
          var overLimit = false;
          if (rendered) {
            ClipSegmentProbeResult? probe;
            try {
              probe = await _bounded(() => _probeOutput(target.path),
                  probeTimeout, request, discardAttempt);
            } on TimeoutException {
              // An output that cannot be read in time fails this attempt.
              probe = null;
            }
            if (probe != null &&
                _validOutput(probe, source, size, attemptFrameRate, range,
                    await target.length())) {
              final measured =
                  PublishVideoSource.fromMediaMetadata(probe.metadata)
                      ?.estimatedVideoBitsPerSecond;
              if (measured == null ||
                  measured <= instagramReelsMaxVideoBitsPerSecond) {
                await target.rename(output.path);
                verified = probe;
                if (isHdr && !attemptToneMap) hdrToneMapSkipped = true;
                break;
              }
              overLimit = true;
            }
          }
          await discardAttempt();
          if (overLimit) {
            // The encoder overshot Instagram's hard limit.
            if (triedLowerBitrate) {
              throw const ClipSegmentException(
                  'ไฟล์ที่แบ่งออกมาไม่สมบูรณ์ กรุณาลองอีกครั้ง');
            }
            triedLowerBitrate = true;
            bitratePercent = publishVideoOverLimitBitratePercent;
            videoBitsPerSecond = partBitrate(frameRate);
            continue;
          }
          final lowerRate = publishLowerFrameRate(attemptFrameRate);
          if (lowerRate != null && !triedLowerRate) {
            // Some encoders that manage 1080p cannot keep 60 or 50 FPS.
            triedLowerRate = true;
            frameRate = lowerRate;
            videoBitsPerSecond = partBitrate(lowerRate);
            continue;
          }
          if (attemptToneMap) {
            // Tone-mapping failed. Finish this part and every later one
            // without it rather than block the split; this happens once.
            toneMap = false;
            continue;
          }
          throw rendered
              ? const ClipSegmentException(
                  'ไฟล์ที่แบ่งออกมาไม่สมบูรณ์ กรุณาลองอีกครั้ง')
              : _failed;
        }
        await _checkSource(request.inputFile, original);
        _checkCancelled(request);
        parts.add(ClipSegmentResult(
          file: output,
          fileName:
              '${baseName.isEmpty ? 'video' : baseName}_part_${position + 1}.mp4',
          index: range.index,
          startSeconds: range.startSeconds,
          endSeconds: range.endSeconds,
          metadata: verified.metadata,
        ));
        request.onProgress?.call(position + 1, ranges.length);
        doneSeconds += range.durationSeconds;
        report(position + 1, 0, 0);
      }
      _checkCancelled(request);
      return ClipSegmentBatchResult(
          parts: List.unmodifiable(parts),
          workingDirectory: directory,
          hdrToneMapSkipped: hdrToneMapSkipped);
    } catch (error) {
      try {
        await discard();
      } catch (_) {/* Preserve the failure and allow late-session cleanup. */}
      if (error is ClipSegmentException) rethrow;
      throw _failed;
    }
  }
}
