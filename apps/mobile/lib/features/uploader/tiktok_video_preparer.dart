import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit_config.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffprobe_session.dart';
import 'package:ffmpeg_kit_flutter_new_video/return_code.dart';

import 'device_storage_full.dart';
import 'media3_render_check.dart';
import 'native_media_render.dart' show nativeMediaRenderEnabled;
import 'picture_content_box.dart' show pictureContentCropFilter;
import 'platform_publish_preflight.dart';
import 'publish_media3_render.dart';
import 'publish_picture_shape.dart';
import 'publish_video_plan.dart';

/// Receipt policy for files prepared under the publish-video rules: the
/// source's rate kept up to 60 FPS, quality-preserving bitrates, and an
/// untouched original when it already complies.
const publishVideoPreparationPolicy = 'publish-video-v3';

/// The policy a newly prepared TikTok (main) file carries.
const tikTokVideoPreparationPolicy = publishVideoPreparationPolicy;

/// Earlier policies whose uploaded files still meet TikTok's rules (H.264,
/// AAC, CFR 30, checked dimensions), so a draft that already uploaded one can
/// be posted without uploading again. v1 lacked the dimension check and stays
/// refused.
const legacyTikTokVideoPreparationPolicies = {'tiktok-cfr30-h264-aac-v2'};

/// Whether an uploaded main file's receipt policy is safe to send to TikTok.
bool isAcceptedTikTokVideoPreparationPolicy(String? policy) =>
    policy == tikTokVideoPreparationPolicy ||
    legacyTikTokVideoPreparationPolicies.contains(policy);

class TikTokVideoPreparationException implements Exception {
  const TikTokVideoPreparationException(this.message,
      {this.isCancelled = false, this.isOverPlatformLimit = false});
  final String message;

  /// Stopped by a cancel or an ownership change, not by a failure.
  final bool isCancelled;

  /// Every allowed render was made, but the last one was still above a
  /// destination's hard limit: its
  /// [PublishVideoEncodeSpec.maxVideoBitsPerSecond] (Instagram's 25 Mbps) or
  /// its [PublishVideoEncodeSpec.maxFileBytes] (the upload limit, or
  /// Instagram's 300 MB for its copies).
  final bool isOverPlatformLimit;
  @override
  String toString() => message;
}

class TikTokVideoPreparationRequest {
  const TikTokVideoPreparationRequest({
    required this.inputFile,
    required this.fileName,
    this.isCancelled,
    this.maxDurationSeconds,
    this.spec,
    this.allowPassthrough = true,
    this.uploadMaxBytes = publishUploadMaxBytes,
    this.remuxOnly = false,
    this.onProgress,
    this.onAttempt,
  });
  final File inputFile;
  final String fileName;
  final bool Function()? isCancelled;
  final int? maxDurationSeconds;

  /// The file to render, from [planPublishVideos]. Null renders TikTok's main
  /// file planned from the probed source.
  final PublishVideoEncodeSpec? spec;

  /// Main only: return a source that already meets TikTok's rules as is,
  /// without copying or re-encoding it.
  final bool allowPassthrough;
  final int uploadMaxBytes;

  /// Send the source untouched, only rewritten as an MP4 with its index at
  /// the front (a stream copy, no re-encode). When the copy fails or does
  /// not match, an MP4 source is sent as it is and any other container is
  /// encoded as MP4: TikTok's main rules, kept within [spec]'s file size,
  /// video bitrate limit and audio format when [spec] is given (see
  /// [publishMainSpecWithinCaps]); [spec] itself is never rendered. Only if
  /// that encode fails too is the input sent with its real content type.
  ///
  /// An HDR source (probed on Android or iOS) is never sent untouched: it is
  /// encoded first with those same rules, which tone-map it to SDR. Only
  /// when that encode cannot be made does the copy above go out, marked
  /// [TikTokPreparedVideoResult.hdrToneMapSkipped].
  final bool remuxOnly;

  /// How far this preparation is, from 0 to 1, from FFmpeg's progress
  /// against the clip's duration (or the Media3 engine's own progress for
  /// its first try). Called on the main isolate. Without
  /// [onAttempt] it never goes back: a retry in the ladder holds the reached
  /// value until the new render passes it. With [onAttempt], each new
  /// render of the ladder starts again from 0 right after it is announced.
  /// It reaches 1 when an encoded file is ready (an HDR source in
  /// [remuxOnly] mode included); a stream copy or an untouched original
  /// reports nothing. Errors it throws are ignored.
  final void Function(double fraction)? onProgress;

  /// Called when the quality ladder renders the file again another way:
  /// [attempt] (2 or later) of at most [maxAttempts] renders this file can
  /// take. A first try on Android's Media3 engine counts as render 1, so
  /// FFmpeg's first render after it is announced as 2. Called on the main
  /// isolate; errors it throws are ignored.
  final void Function(int attempt, int maxAttempts)? onAttempt;
}

class TikTokPreparedVideoResult {
  const TikTokPreparedVideoResult({
    required this.file,
    required this.fileName,
    required this.sizeBytes,
    required this.width,
    required this.height,
    this.videoPreparationPolicy = tikTokVideoPreparationPolicy,
    this.workingDirectory,
    this.cleanup,
    this.durationSeconds,
    this.frameRate,
    this.variant = PublishVideoVariant.main,
    this.isPassthrough = false,
    this.contentType = 'video/mp4',
    this.measuredMedia,
    this.hdrToneMapSkipped = false,
  });
  final File file;

  /// The input was HDR, but [file] did not get the HDR-to-SDR colour
  /// conversion: the render without tone-mapping was the only one that
  /// worked, or the HDR original was sent as it is. Destinations may show
  /// it paler than the original, so the seller is told.
  final bool hdrToneMapSkipped;
  final String fileName;
  final int sizeBytes;
  final int width;
  final int height;
  final String videoPreparationPolicy;
  final Directory? workingDirectory;
  final Future<void> Function()? cleanup;

  /// Verified from the rendered stream; absent on historical/injected receipts.
  final double? durationSeconds;

  /// Verified average frame rate of [file].
  final double? frameRate;
  final PublishVideoVariant variant;

  /// [file] holds the request's input untouched: the input itself, or a
  /// stream copy of it with the MP4 index at the front. Cleanup removes only
  /// that copy and never the input, so it is always safe to call.
  final bool isPassthrough;

  /// The upload content type of [file]: `video/mp4` for every encode and
  /// stream copy. Only an input sent as it is can be anything else, such as
  /// `video/quicktime` for a MOV (see [publishVideoContentType]).
  final String contentType;

  /// What FFprobe measured in [file] itself: the verified output of an
  /// encode, the checked stream copy, or the probed original. Check each
  /// destination against this rather than the source, because a MOV that
  /// could not be copied is re-encoded. Null when [file] could not be probed
  /// (an unreadable original, or a platform without FFmpeg).
  final PublishMediaMetadata? measuredMedia;

  Future<void> cleanupTemporaryFiles() async {
    if (cleanup != null) {
      await cleanup!();
    } else if (workingDirectory != null) {
      await _deleteTemporaryDirectory(workingDirectory!);
    }
  }
}

typedef UploaderTikTokVideoPreparer = Future<TikTokPreparedVideoResult>
    Function(TikTokVideoPreparationRequest request);
typedef TikTokTemporaryDirectoryCreator = Future<Directory> Function(
    String prefix);
typedef TikTokVideoRunner = Future<TikTokVideoTask<bool>> Function(
    List<String> arguments);
typedef TikTokVideoProbe = Future<TikTokVideoTask<TikTokVideoMetadata?>>
    Function(String path);

/// A single native session. Cancellation never affects another editor or probe.
class TikTokVideoTask<T> {
  const TikTokVideoTask({required this.result, required this.cancel});
  final Future<T> result;
  final Future<void> Function() cancel;
}

class TikTokVideoMetadata {
  const TikTokVideoMetadata({
    required this.videoCodec,
    required this.averageFrameRate,
    required this.realFrameRate,
    required this.width,
    required this.height,
    required this.durationSeconds,
    this.hasAudio = false,
    this.audioCodec,
    this.decodedPrefixFrameCount,
    this.videoBitRate,
    this.formatBitRate,
    this.audioBitRate,
    this.audioSampleRate,
    this.audioChannels,
    this.container,
    this.colorTransfer,
    this.majorBrand,
    this.pixelAspectRatio,
  });
  final String videoCodec;
  final double? averageFrameRate;
  final double? realFrameRate;
  final int width;
  final int height;
  final double durationSeconds;
  final bool hasAudio;
  final String? audioCodec;

  /// Actual decoded frames in at most the first two seconds, not nb_frames
  /// declared by an MP4 header. Only the prepared output requires this count.
  final int? decodedPrefixFrameCount;
  final int? videoBitRate;
  final int? formatBitRate;
  final int? audioBitRate;
  final int? audioSampleRate;
  final int? audioChannels;
  final String? container;
  final String? colorTransfer;

  /// The MP4 `major_brand` tag: `qt` for a QuickTime MOV, `isom`, `mp42`
  /// and the like for MP4. FFprobe reports one format name for both.
  final String? majorBrand;

  /// The width-to-height ratio of one stored pixel when the pixels are not
  /// square; null for square pixels. [width] and [height] are already the
  /// square-pixel picture's size.
  final double? pixelAspectRatio;

  /// The same measurement in the shape the publish preflight checks.
  PublishMediaMetadata toPublishMediaMetadata({required int sizeBytes}) =>
      PublishMediaMetadata(
        durationSeconds: durationSeconds,
        width: width,
        height: height,
        sizeBytes: sizeBytes,
        hasAudio: hasAudio,
        videoCodec: videoCodec,
        audioCodec: audioCodec,
        fps: averageFrameRate ?? realFrameRate,
        realFps: realFrameRate,
        sampleRate: audioSampleRate,
        channels: audioChannels,
        container: container,
        videoBitRate: videoBitRate,
        formatBitRate: formatBitRate,
        audioBitRate: audioBitRate,
        colorTransfer: colorTransfer,
        pixelAspectRatio: pixelAspectRatio,
      );

  PublishVideoSource toPublishVideoSource({required int sizeBytes}) =>
      PublishVideoSource(
        width: width,
        height: height,
        durationSeconds: durationSeconds,
        sizeBytes: sizeBytes,
        averageFrameRate: averageFrameRate,
        realFrameRate: realFrameRate,
        videoCodec: videoCodec,
        videoBitRate: videoBitRate,
        formatBitRate: formatBitRate,
        hasAudio: hasAudio,
        audioCodec: audioCodec,
        audioBitRate: audioBitRate,
        audioSampleRate: audioSampleRate,
        audioChannels: audioChannels,
        container: container,
        colorTransfer: colorTransfer,
        pixelAspectRatio: pixelAspectRatio,
      );
}

double? readVideoFrameRate(Object? value) {
  final parts = value?.toString().split('/');
  if (parts == null || parts.isEmpty || parts.length > 2) return null;
  final numerator = double.tryParse(parts.first);
  final denominator = parts.length == 2 ? double.tryParse(parts.last) : 1.0;
  if (numerator == null || denominator == null || denominator <= 0) return null;
  final rate = numerator / denominator;
  return rate.isFinite && rate > 0 ? rate : null;
}

/// Whether [output] is the verified render of [spec] from [source]. With no
/// spec, it must be TikTok's main file for that source. The rate, size and
/// decoded frames come from the actual stream, not the requested encoder.
bool isCompatibleTikTokPreparedVideo(
  TikTokVideoMetadata output, {
  required TikTokVideoMetadata source,
  PublishVideoEncodeSpec? spec,
}) {
  final int width;
  final int height;
  final int frameRate;
  if (spec != null) {
    width = spec.outputWidth;
    height = spec.outputHeight;
    frameRate = spec.frameRate;
  } else {
    final size = publishMainSize(source.width, source.height);
    if (size == null) return false;
    width = size.width;
    height = size.height;
    frameRate = targetFrameRate(
        averageFrameRate: source.averageFrameRate,
        realFrameRate: source.realFrameRate);
  }
  if (!output.durationSeconds.isFinite || output.durationSeconds <= 0) {
    return false;
  }
  final expectedFrames =
      (output.durationSeconds.clamp(0.0, 2.0) * frameRate).round();
  final decodedFrames = output.decodedPrefixFrameCount;
  final minimumFrames = math.max(1, expectedFrames - 2);
  bool isTarget(double? rate) =>
      rate != null && (rate - frameRate).abs() < publishFrameRateTolerance;
  final sampleRate = spec?.audioSampleRate;
  final channels = spec?.audioChannels;
  return output.videoCodec == 'h264' &&
      isTarget(output.averageFrameRate) &&
      isTarget(output.realFrameRate) &&
      output.width == width &&
      output.height == height &&
      decodedFrames != null &&
      decodedFrames >= minimumFrames &&
      decodedFrames <= expectedFrames + 2 &&
      (output.durationSeconds - source.durationSeconds).abs() <= .25 &&
      (!source.hasAudio || output.hasAudio) &&
      (!output.hasAudio || output.audioCodec == 'aac') &&
      (!output.hasAudio ||
          sampleRate == null ||
          output.audioSampleRate == sampleRate) &&
      (!output.hasAudio ||
          channels == null ||
          output.audioChannels == channels);
}

/// Reads the actual stream, including phone rotation and non-square pixels
/// (the size is the picture viewers see), rather than trusting the requested
/// encoder or the container's successful return code.
TikTokVideoMetadata? readTikTokVideoMetadata(Map<dynamic, dynamic> properties) {
  final streams = properties['streams'];
  if (streams is! List) return null;
  final videos =
      streams.whereType<Map>().where((s) => s['codec_type'] == 'video');
  if (videos.isEmpty) return null;
  final video = videos.first;
  final audios =
      streams.whereType<Map>().where((s) => s['codec_type'] == 'audio');
  final audio = audios.isEmpty ? null : audios.first;
  final format = properties['format'];
  final duration = double.tryParse(
      '${video['duration'] ?? (format is Map ? format['duration'] : null)}');
  var width = int.tryParse('${video['width']}');
  var height = int.tryParse('${video['height']}');
  if (width == null ||
      height == null ||
      width < 2 ||
      height < 2 ||
      duration == null ||
      !duration.isFinite ||
      duration <= 0) {
    return null;
  }
  final pixelAspectRatio = readVideoPixelAspectRatio(video);
  final square = squarePixelVideoSize(width, height, pixelAspectRatio);
  width = square.width;
  height = square.height;
  final tags = video['tags'];
  var rotation = double.tryParse('${tags is Map ? tags['rotate'] : null}') ?? 0;
  final sideData = video['side_data_list'];
  if (sideData is List) {
    for (final item in sideData.whereType<Map>()) {
      rotation = double.tryParse('${item['rotation']}') ?? rotation;
    }
  }
  if (rotation.isFinite && (rotation.abs() % 180 - 90).abs() < .01) {
    final originalWidth = width;
    width = height;
    height = originalWidth;
  }
  int? positive(Object? value) {
    final parsed = int.tryParse('$value');
    return parsed != null && parsed > 0 ? parsed : null;
  }

  String? text(Object? value) =>
      value is String && value.isNotEmpty && value.length <= 128 ? value : null;
  final formatTags = format is Map ? format['tags'] : null;

  return TikTokVideoMetadata(
    videoCodec: '${video['codec_name']}',
    averageFrameRate: readVideoFrameRate(video['avg_frame_rate']),
    realFrameRate: readVideoFrameRate(video['r_frame_rate']),
    width: width,
    height: height,
    durationSeconds: duration,
    hasAudio: audio != null,
    audioCodec: audio == null ? null : '${audio['codec_name']}',
    decodedPrefixFrameCount: int.tryParse('${video['nb_read_frames']}'),
    videoBitRate: positive(video['bit_rate']),
    formatBitRate: positive(format is Map ? format['bit_rate'] : null),
    audioBitRate: positive(audio?['bit_rate']),
    audioSampleRate: positive(audio?['sample_rate']),
    audioChannels: positive(audio?['channels']),
    container: text(format is Map ? format['format_name'] : null),
    colorTransfer: text(video['color_transfer']),
    majorBrand: text(formatTags is Map ? formatTags['major_brand'] : null),
    pixelAspectRatio: pixelAspectRatio,
  );
}

/// Reads FFmpeg's `-progress` file from where the last read stopped, so a
/// long render is never read whole twice a second. A file that shrank was
/// rewritten and is read again from its start.
class FfmpegProgressFileReader {
  FfmpegProgressFileReader(this.file);

  final File file;

  /// The most read from the file in one call; the rest waits for the next.
  static const maxReadBytes = 1 << 20;

  int _offset = 0;
  final _pending = <int>[];
  double? _seconds;
  bool _ended = false;

  /// Bytes consumed so far.
  int get offset => _offset;

  /// The latest media time FFmpeg reported, in seconds.
  double? get seconds => _seconds;

  /// FFmpeg wrote `progress=end`: the render has finished writing.
  bool get ended => _ended;

  /// Reads what FFmpeg appended since the last call and returns [seconds].
  /// Throws while the file does not exist yet.
  Future<double?> read() async {
    final handle = await file.open();
    try {
      final length = await handle.length();
      if (length < _offset) {
        _offset = 0;
        _pending.clear();
        _ended = false;
      }
      if (length > _offset) {
        await handle.setPosition(_offset);
        final bytes =
            await handle.read(math.min(length - _offset, maxReadBytes));
        _offset += bytes.length;
        _consume(bytes);
      }
    } finally {
      await handle.close();
    }
    return _seconds;
  }

  void _consume(List<int> bytes) {
    _pending.addAll(bytes);
    final end = _pending.lastIndexOf(0x0a);
    if (end < 0) return;
    final text = latin1.decode(_pending.sublist(0, end), allowInvalid: true);
    _pending.removeRange(0, end + 1);
    for (final line in text.split('\n')) {
      final seconds = readFfmpegProgressSeconds(line);
      if (seconds != null) _seconds = seconds;
      if (line.trim() == 'progress=end') _ended = true;
    }
  }
}

/// Follows one FFmpeg render through its progress file: reports each new
/// media time to [onSeconds], and completes [stalled] when that time has not
/// moved for [stallTimeout]. Until the first media time arrives the limit is
/// [publishRenderFirstProgressGrace] times longer (seeking and encoder or
/// tone-map setup can delay the first frame), so a render that never reports
/// still stalls. A render that wrote `progress=end` never stalls.
class FfmpegRenderWatch {
  FfmpegRenderWatch({
    required File progressFile,
    required Duration pollInterval,
    required this.stallTimeout,
    this.onSeconds,
  }) : _reader = FfmpegProgressFileReader(progressFile) {
    _sinceAdvance.start();
    _timer = Timer.periodic(pollInterval, (_) => _poll());
  }

  final Duration stallTimeout;
  final void Function(double seconds)? onSeconds;
  final FfmpegProgressFileReader _reader;
  final _sinceAdvance = Stopwatch();
  final _stalled = Completer<void>();
  late final Timer _timer;
  Future<void>? _reading;
  var _active = true;
  var _best = 0.0;

  /// Completes once, when the render has stalled. Never fails.
  Future<void> get stalled => _stalled.future;

  /// Fails with a [TimeoutException] once the render has stalled, so a
  /// stalled render takes the same path as one that ran out of time.
  Future<T> failOnStall<T>() => stalled.then<T>(
      (_) => throw TimeoutException('FFmpeg progress stopped', stallTimeout));

  void _poll() {
    if (!_active) return;
    final limit = _best > 0
        ? stallTimeout
        : stallTimeout * publishRenderFirstProgressGrace;
    if (!_reader.ended &&
        !_stalled.isCompleted &&
        _sinceAdvance.elapsed >= limit) {
      _stalled.complete();
    }
    if (_reading != null) return;
    _reading = _read().whenComplete(() => _reading = null);
  }

  Future<void> _read() async {
    try {
      final seconds = await _reader.read();
      if (_active && seconds != null && seconds > _best) {
        _best = seconds;
        _sinceAdvance.reset();
        try {
          onSeconds?.call(seconds);
        } catch (_) {/* A progress display must never stop a render. */}
      }
    } catch (_) {
      // Not written yet; the next poll retries.
    }
  }

  /// Stops watching and waits for a read in flight, so the file can then be
  /// deleted.
  Future<void> stop() async {
    _active = false;
    _timer.cancel();
    await _reading;
  }
}

/// Runs one FFmpeg session and exposes its own cancel handle.
Future<TikTokVideoTask<bool>> runTikTokVideo(List<String> arguments) async {
  final session = await FFmpegSession.create(arguments);
  final sessionId = session.getSessionId();
  if (sessionId == null) throw StateError('Missing native preparation session');
  // These execute methods run on Android/iOS native workers and resolve the
  // caller's MethodChannel result. Global completion events can instead belong
  // to another Flutter engine without a listener. Expose this session's cancel
  // handle immediately, while its native execution is still pending.
  final result = () async {
    await FFmpegKitConfig.ffmpegExecute(session);
    return ReturnCode.isSuccess(await session.getReturnCode());
  }();
  return TikTokVideoTask(
    result: result,
    cancel: () => _cancelNativeSession(sessionId),
  );
}

Future<TikTokVideoTask<TikTokVideoMetadata?>> probeTikTokVideo(String path,
    {bool countDecodedFrames = false}) async {
  final session = await FFprobeSession.create([
    '-v',
    'error',
    '-print_format',
    'json',
    '-show_format',
    '-show_streams',
    if (countDecodedFrames) ...[
      '-count_frames',
      '-read_intervals',
      '0%+2',
    ],
    '-i',
    path,
  ]);
  final sessionId = session.getSessionId();
  if (sessionId == null) throw StateError('Missing native preparation session');
  final result = () async {
    await FFmpegKitConfig.ffprobeExecute(session);
    if (!ReturnCode.isSuccess(await session.getReturnCode())) {
      return null;
    }
    final decoded = jsonDecode(await session.getOutput() ?? '{}');
    return decoded is Map ? readTikTokVideoMetadata(decoded) : null;
  }();
  return TikTokVideoTask(
    result: result,
    cancel: () => _cancelNativeSession(sessionId),
  );
}

Future<void> _cancelNativeSession(int? sessionId) async {
  // The plugin's session.cancel() falls back to global cancellation for a
  // missing ID. Never let this uploader cancel a separate editor or probe.
  if (sessionId == null) throw StateError('Missing native preparation session');
  await FFmpegKit.cancel(sessionId);
}

Future<void> _deleteTemporaryDirectory(Directory directory) async {
  if (await directory.exists()) await directory.delete(recursive: true);
}

/// The `-vf` filter chain [publishVideoEncodeArguments] renders [spec] with:
/// constant frame rate, the middle cut to the spec's shape only when it
/// fills ([PublishVideoEncodeSpec.cropToFill]), scale, optional tone-map and
/// SDR tag, square pixels and black padding. A picture whose shape is not the
/// spec's (a source read with the wrong shape) is fitted inside
/// `spec.width` x `spec.height` on black, never stretched
/// ([publishFitScaleFilter]). A Media3 render of [spec] is compared with a
/// frame made with this same filter.
String publishVideoEncodeFilter(PublishVideoEncodeSpec spec,
    {bool sourceIsHdr = false}) {
  final canvas = spec.canvas;
  final marksSdr = spec.toneMapHdr || sourceIsHdr;
  return [
    'fps=${spec.frameRate}',
    if (spec.cropToFill) ...[
      publishSquarePixelsFilter,
      if (spec.fillContent case final content?)
        pictureContentCropFilter(content),
      publishFillCropFilter(spec.width, spec.height),
    ],
    publishFitScaleFilter(spec.width, spec.height),
    if (spec.toneMapHdr) publishHdrToneMapFilter,
    if (marksSdr) publishSdrColorFilter,
    publishFitPadFilter(spec.width, spec.height),
    if (canvas != null)
      'pad=${canvas.width}:${canvas.height}:${canvas.x}:${canvas.y}:black',
  ].join(',');
}

/// FFmpeg arguments that render [spec] from [inputPath]: scale without
/// cropping, optional tone-map and black padding, constant frame rate, the
/// platform's hardware H.264 encoder and AAC audio. [progressPath] receives
/// FFmpeg's progress about twice a second.
///
/// An HDR source ([sourceIsHdr]) is tagged SDR BT.709 whether or not this
/// attempt tone-maps, so a later probe never sees HDR in an 8-bit file.
List<String> publishVideoEncodeArguments({
  required String inputPath,
  required String outputPath,
  required PublishVideoEncodeSpec spec,
  required bool isAndroid,
  bool sourceIsHdr = false,
  String? progressPath,
}) {
  final marksSdr = spec.toneMapHdr || sourceIsHdr;
  final reencodesAudioForChannels =
      spec.audioSampleRate != null || spec.audioChannels != null;
  return [
    '-y',
    if (progressPath != null) ...[
      '-stats_period',
      '0.5',
      '-progress',
      progressPath,
    ],
    '-i',
    inputPath,
    '-map',
    '0:v:0',
    '-map',
    // Instagram and Facebook copies carry one stereo track only.
    reencodesAudioForChannels ? '0:a:0?' : '0:a?',
    '-vf',
    publishVideoEncodeFilter(spec, sourceIsHdr: sourceIsHdr),
    '-c:v',
    isAndroid ? 'h264_mediacodec' : 'h264_videotoolbox',
    if (isAndroid) ...[
      // MediaCodec encoder flush is undefined. FFmpeg's MP4
      // global-header setup sends a dummy frame/EOS then flushes,
      // which can return success with no video frames. Keep SPS/PPS
      // in packet extradata without that initialization flush.
      '-flags:v', '-global_header',
      '-bsf:v', 'extract_extradata',
    ],
    '-b:v',
    '${spec.videoBitsPerSecond}',
    '-pix_fmt',
    'yuv420p',
    if (marksSdr) ...publishSdrColorArguments,
    '-r',
    '${spec.frameRate}',
    '-fps_mode',
    'cfr',
    '-c:a',
    'aac',
    if (spec.audioSampleRate != null) ...['-ar', '${spec.audioSampleRate}'],
    if (spec.audioChannels != null) ...['-ac', '${spec.audioChannels}'],
    '-b:a',
    '${spec.audioBitsPerSecond ~/ 1000}k',
    '-movflags',
    '+faststart',
    outputPath,
  ];
}

/// Customer copy for one file kind. Main is TikTok's file; the other copies
/// serve the selected Instagram, Facebook or YouTube destinations.
class _PreparationMessages {
  const _PreparationMessages({
    required this.unsupportedDevice,
    required this.renderFailed,
    required this.failed,
  });
  final String unsupportedDevice;
  final String renderFailed;
  final String failed;
}

const _mainMessages = _PreparationMessages(
  unsupportedDevice:
      'เครื่องนี้ยังเตรียมวิดีโอสำหรับ TikTok ไม่ได้ ลองใช้โทรศัพท์เครื่องอื่น',
  renderFailed:
      'เตรียมวิดีโอสำหรับ TikTok ไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่หรือใช้โทรศัพท์เครื่องอื่น',
  failed: 'เตรียมวิดีโอสำหรับ TikTok ไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่',
);

const _channelMessages = _PreparationMessages(
  unsupportedDevice:
      'เครื่องนี้ยังเตรียมวิดีโอสำหรับช่องทางที่เลือกไม่ได้ ลองใช้โทรศัพท์เครื่องอื่น',
  renderFailed:
      'เตรียมวิดีโอสำหรับช่องทางที่เลือกไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่หรือใช้โทรศัพท์เครื่องอื่น',
  failed:
      'เตรียมวิดีโอสำหรับช่องทางที่เลือกไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่หรือใช้โทรศัพท์เครื่องอื่น',
);

const _outputInvalidMessage =
    'แปลงวิดีโอแล้วภาพหรือเสียงไม่สมบูรณ์ จึงยังไม่อัปโหลด ลองเลือกวิดีโออื่นหรือใช้โทรศัพท์เครื่องอื่น';
const _ownerChangedMessage = 'หยุดเตรียมวิดีโอ เพราะบัญชีหรือร่างเปลี่ยนแล้ว';

/// FFmpeg arguments that copy the video and audio streams into an MP4 with
/// its index at the front, keeping the display rotation. Nothing is
/// re-encoded.
List<String> publishVideoRemuxArguments({
  required String inputPath,
  required String outputPath,
}) =>
    [
      '-y',
      '-i',
      inputPath,
      '-map',
      '0:v:0',
      '-map',
      '0:a?',
      '-c',
      'copy',
      '-movflags',
      '+faststart',
      outputPath,
    ];

/// The copy holds the same streams as the source.
bool _sameStreams(TikTokVideoMetadata copy, TikTokVideoMetadata source) =>
    copy.videoCodec == source.videoCodec &&
    copy.width == source.width &&
    copy.height == source.height &&
    (copy.durationSeconds - source.durationSeconds).abs() <= .25 &&
    copy.hasAudio == source.hasAudio &&
    copy.audioCodec == source.audioCodec;

/// [result] marked as an HDR file sent without the SDR colour conversion.
TikTokPreparedVideoResult _withHdrToneMapSkipped(
        TikTokPreparedVideoResult result) =>
    TikTokPreparedVideoResult(
      file: result.file,
      fileName: result.fileName,
      sizeBytes: result.sizeBytes,
      width: result.width,
      height: result.height,
      videoPreparationPolicy: result.videoPreparationPolicy,
      workingDirectory: result.workingDirectory,
      cleanup: result.cleanup,
      durationSeconds: result.durationSeconds,
      frameRate: result.frameRate,
      variant: result.variant,
      isPassthrough: result.isPassthrough,
      contentType: result.contentType,
      measuredMedia: result.measuredMedia,
      hdrToneMapSkipped: true,
    );

Future<void> _deleteQuietly(FileSystemEntity? entity) async {
  try {
    if (entity != null && await entity.exists()) {
      await entity.delete(recursive: true);
    }
  } catch (_) {/* The temporary folder is removed with its result. */}
}

String _baseName(String fileName) => fileName
    .split(RegExp(r'[/\\]'))
    .last
    .trim()
    .replaceFirst(RegExp(r'\.[^.]+$'), '');

/// Prepares one publish file on the phone: TikTok's main file by default, or
/// any [PublishVideoEncodeSpec] from [planPublishVideos]. It never uploads.
///
/// On Android an SDR render is tried once on Media3 first (see
/// [publishMedia3Request]); a Media3 file is used only when it also passes
/// every check an FFmpeg render must pass. Otherwise the FFmpeg ladder runs
/// from its first step exactly as it would without Media3. A stream copy or
/// an untouched original never involves Media3.
class FfmpegTikTokVideoPreparer {
  FfmpegTikTokVideoPreparer({
    bool? isAndroid,
    bool? isIOS,
    TikTokTemporaryDirectoryCreator? createTemporaryDirectory,
    TikTokVideoRunner? run,
    TikTokVideoProbe? probe,
    this.renderTimeout,
    this.probeTimeout = const Duration(seconds: 30),
    this.cancelTimeout = const Duration(seconds: 5),
    this.cancellationPollInterval = const Duration(milliseconds: 100),
    this.progressPollInterval = const Duration(milliseconds: 500),
    this.stallTimeout = publishRenderStallTimeout,
    Media3CheckedRender? media3Render,
  })  : isAndroid = isAndroid ?? Platform.isAndroid,
        isIOS = isIOS ?? Platform.isIOS,
        _createTemporaryDirectory =
            createTemporaryDirectory ?? Directory.systemTemp.createTemp,
        _run = run ?? runTikTokVideo,
        _probe = probe ?? probeTikTokVideo,
        _probeOutput = probe ??
            ((path) => probeTikTokVideo(path, countDecodedFrames: true)),
        _resolveMedia3 = media3Render == null
            ? defaultMedia3CheckedRender
            : (() async => media3Render);

  final bool isAndroid;
  final bool isIOS;
  final TikTokTemporaryDirectoryCreator _createTemporaryDirectory;
  final TikTokVideoRunner _run;
  final TikTokVideoProbe _probe;
  final TikTokVideoProbe _probeOutput;

  /// The given Media3 renderer, or this phone's (none off Android, when
  /// switched off or when the phone lacks constant-rate support).
  final Future<Media3CheckedRender?> Function() _resolveMedia3;
  Future<Media3CheckedRender?>? _media3;

  /// A fixed time for every render. Null (the default) scales each render
  /// with the clip, see [publishVideoRenderTimeout].
  final Duration? renderTimeout;
  final Duration probeTimeout;
  final Duration cancelTimeout;
  final Duration cancellationPollInterval;
  final Duration progressPollInterval;

  /// A render whose FFmpeg progress has not moved for this long is stopped
  /// and treated like one that ran out of time.
  final Duration stallTimeout;

  Future<void> _cancel<T>(TikTokVideoTask<T> task) async {
    try {
      await task.cancel().timeout(cancelTimeout);
    } catch (_) {/* Fail closed. */}
    try {
      await task.result.timeout(cancelTimeout);
    } catch (_) {/* Already stopped or unresponsive. */}
  }

  /// Runs one native session within [timeout]. A cancel or ownership change
  /// throws [TikTokVideoPreparationException]; running out of time, or
  /// [watch] seeing the render stall, throws [TimeoutException]. Either way
  /// only this session is cancelled.
  Future<T> _bounded<T>(Future<TikTokVideoTask<T>> Function() start,
      Duration timeout, TikTokVideoPreparationRequest request,
      {FfmpegRenderWatch? watch}) async {
    if (request.isCancelled?.call() ?? false) {
      throw const TikTokVideoPreparationException(_ownerChangedMessage,
          isCancelled: true);
    }
    TikTokVideoTask<T>? task;
    var stopped = false;
    final cancelled = Completer<T>();
    final timer = Timer.periodic(cancellationPollInterval, (_) {
      if ((request.isCancelled?.call() ?? false) && !cancelled.isCompleted) {
        cancelled.completeError(const TikTokVideoPreparationException(
            _ownerChangedMessage,
            isCancelled: true));
      }
    });
    final operation = () async {
      final started = await start();
      task = started;
      if (stopped) {
        await _cancel(started);
        throw const TikTokVideoPreparationException('หยุดเตรียมวิดีโอแล้ว',
            isCancelled: true);
      }
      return started.result;
    }();
    try {
      final result = await Future.any([
        operation,
        cancelled.future,
        if (watch != null) watch.failOnStall<T>(),
      ]).timeout(timeout);
      if (request.isCancelled?.call() ?? false) {
        throw const TikTokVideoPreparationException(_ownerChangedMessage,
            isCancelled: true);
      }
      return result;
    } catch (_) {
      stopped = true;
      if (task != null) await _cancel(task!);
      rethrow;
    } finally {
      timer.cancel();
    }
  }

  void _report(TikTokVideoPreparationRequest request, double fraction) {
    try {
      request.onProgress?.call(fraction);
    } catch (_) {/* A progress display must never stop preparation. */}
  }

  void _announceAttempt(
      TikTokVideoPreparationRequest request, int attempt, int maxAttempts) {
    try {
      request.onAttempt?.call(attempt, maxAttempts);
    } catch (_) {/* A progress display must never stop preparation. */}
  }

  void _throwIfCancelled(TikTokVideoPreparationRequest request) {
    if (request.isCancelled?.call() ?? false) {
      throw const TikTokVideoPreparationException(_ownerChangedMessage,
          isCancelled: true);
    }
  }

  /// The Media3 renderer to try before FFmpeg, or null: only on Android,
  /// with the kill switch on, for an SDR [source] and a [spec] Media3 can
  /// take, and only when this phone has a renderer. HDR, iOS and a missing
  /// renderer go straight to FFmpeg.
  Future<Media3CheckedRender?> _media3For(
      PublishVideoSource source, PublishVideoEncodeSpec spec) async {
    if (!nativeMediaRenderEnabled ||
        !isAndroid ||
        source.isHdr ||
        !publishSpecFitsMedia3(spec)) {
      return null;
    }
    return _media3 ??= () async {
      try {
        return await _resolveMedia3();
      } catch (_) {
        return null;
      }
    }();
  }

  /// Renders [spec] once on Media3 into its own file. When that file passes
  /// the Media3 checks and then today's own ([isCompatibleTikTokPreparedVideo],
  /// the duration limit, the measured video bitrate against
  /// [PublishVideoEncodeSpec.maxVideoBitsPerSecond] and the size against
  /// [PublishVideoEncodeSpec.maxFileBytes]), it becomes [output] and its
  /// measurement is returned. Any other end deletes what it wrote and
  /// returns null, so the FFmpeg ladder runs from its first step. A cancel
  /// or ownership change throws and never falls back.
  Future<TikTokVideoMetadata?> _tryMedia3(
    Media3CheckedRender render,
    TikTokVideoPreparationRequest request,
    TikTokVideoMetadata probed,
    PublishVideoSource source,
    PublishVideoEncodeSpec spec,
    File output,
    Duration timeout,
    void Function(double fraction) onProgress,
  ) async {
    _throwIfCancelled(request);
    // Its own file, so a native render that outlives its stop never writes
    // into the FFmpeg ladder's output.
    final target = File('${output.parent.path}${Platform.pathSeparator}'
        'media3_${output.uri.pathSegments.last}');
    File? rendered;
    try {
      await _deleteQuietly(target);
      Media3RenderOutcome? outcome;
      // Media3's progress counts only until its render answers: a report
      // that arrives later, while its file is checked or deleted, is late
      // and never moves the shown progress.
      var rendering = true;
      try {
        outcome = await render(
          publishMedia3Request(
            id: 'publish-${spec.variant.name}-'
                '${DateTime.now().microsecondsSinceEpoch}',
            inputPath: request.inputFile.path,
            outputPath: target.path,
            spec: spec,
            sourceDurationSeconds: probed.durationSeconds,
            sourceHasAudio: probed.hasAudio,
            sourceWidth: source.width,
            sourceHeight: source.height,
          ),
          publishMedia3Expectation(
            spec: spec,
            inputPath: request.inputFile.path,
            sourceDurationSeconds: probed.durationSeconds,
            sourceHasAudio: probed.hasAudio,
            ffmpegVideoFilter:
                publishVideoEncodeFilter(spec, sourceIsHdr: source.isHdr),
          ),
          isCancelled: request.isCancelled,
          onProgress: (fraction) {
            if (rendering) onProgress(fraction);
          },
          timeout: timeout,
        );
      } catch (_) {
        // A broken native path is a failed attempt, never a failed post.
        outcome = null;
      } finally {
        rendering = false;
      }
      rendered = outcome?.file;
      if (outcome?.cancelled ?? false) {
        throw const TikTokVideoPreparationException(_ownerChangedMessage,
            isCancelled: true);
      }
      _throwIfCancelled(request);
      final file = rendered;
      if (file == null || !await file.exists() || await file.length() <= 0) {
        return null;
      }
      final metadata =
          await _bounded(() => _probeOutput(file.path), probeTimeout, request);
      if (metadata == null) return null;
      final sizeBytes = await file.length();
      final durationLimit = request.maxDurationSeconds;
      final bitrateLimit = spec.maxVideoBitsPerSecond;
      final measured = metadata
          .toPublishVideoSource(sizeBytes: sizeBytes)
          .estimatedVideoBitsPerSecond;
      if (!isCompatibleTikTokPreparedVideo(metadata,
              source: probed, spec: spec) ||
          (durationLimit != null && metadata.durationSeconds > durationLimit) ||
          (bitrateLimit != null &&
              measured != null &&
              measured > bitrateLimit) ||
          sizeBytes > spec.maxFileBytes) {
        return null;
      }
      await _deleteQuietly(output);
      try {
        await file.rename(output.path);
      } on FileSystemException {
        await file.copy(output.path);
      }
      if (!await file.exists()) rendered = null;
      return metadata;
    } on TikTokVideoPreparationException {
      rethrow;
    } catch (_) {
      // Unreadable or unmovable: the FFmpeg ladder makes the file instead.
      await _deleteQuietly(output);
      return null;
    } finally {
      await _deleteQuietly(rendered);
      await _deleteQuietly(target);
    }
  }

  /// The most renders the ladder in [_renderVerified] can make from [spec]:
  /// the first one, then one per step that applies to it.
  static int _ladderRenders(
          PublishVideoEncodeSpec spec, PublishVideoSource source) =>
      1 +
      (spec.maxVideoBitsPerSecond != null ? 1 : 0) +
      (publishVideoSpecAt1080Class(spec, source) != null ? 1 : 0) +
      (publishVideoSpecAtLowerFrameRate(spec, source) != null ? 1 : 0) +
      (spec.toneMapHdr ? 1 : 0);

  Future<TikTokPreparedVideoResult> call(
      TikTokVideoPreparationRequest request) async {
    final requestedVariant = request.spec?.variant ?? PublishVideoVariant.main;
    final messages = requestedVariant == PublishVideoVariant.main
        ? _mainMessages
        : _channelMessages;
    try {
      if ((!request.remuxOnly && !isAndroid && !isIOS) ||
          !await request.inputFile.exists() ||
          await request.inputFile.length() <= 0) {
        throw TikTokVideoPreparationException(messages.unsupportedDevice);
      }
      final sourceSizeBytes = await request.inputFile.length();
      if (request.remuxOnly) {
        return await _remuxOnly(request, sourceSizeBytes);
      }
      final probed = await _bounded(
          () => _probe(request.inputFile.path), probeTimeout, request);
      if (probed == null) {
        throw const TikTokVideoPreparationException(
            'ตรวจวิดีโอต้นฉบับไม่ได้ กรุณาเลือกไฟล์วิดีโอใหม่');
      }
      final durationLimit = request.maxDurationSeconds;
      if (durationLimit != null &&
          (durationLimit <= 0 || probed.durationSeconds > durationLimit)) {
        throw const TikTokVideoPreparationException(
            'วิดีโอยาวเกินระยะเวลาที่บัญชี TikTok นี้อนุญาต กรุณาเลือกคลิปที่สั้นลง');
      }
      final source = probed.toPublishVideoSource(sizeBytes: sourceSizeBytes);
      final spec = request.spec ??
          publishMainSpecWithinCaps(source,
              uploadMaxBytes: request.uploadMaxBytes);
      if (spec == null) {
        throw const TikTokVideoPreparationException(
            'วิดีโอนี้กว้างหรือสูงเกินกว่าจะปรับให้ TikTok รับได้ กรุณาเลือกวิดีโออื่น');
      }
      if (spec.variant == PublishVideoVariant.main &&
          request.allowPassthrough &&
          isPublishVideoPassthroughEligible(source,
              uploadMaxBytes: request.uploadMaxBytes)) {
        return await _passThrough(
            request, probed, source, sourceSizeBytes, spec);
      }
      return await _encode(request, probed, source, spec, messages);
    } catch (error) {
      if (error is TikTokVideoPreparationException) rethrow;
      throw TikTokVideoPreparationException(isDeviceStorageFull(error)
          ? deviceStorageFullMessage
          : messages.failed);
    }
  }

  /// Renders [spec] into its own temporary folder, removed on failure.
  Future<TikTokPreparedVideoResult> _encode(
    TikTokVideoPreparationRequest request,
    TikTokVideoMetadata probed,
    PublishVideoSource source,
    PublishVideoEncodeSpec spec,
    _PreparationMessages messages,
  ) async {
    final suffix = switch (spec.variant) {
      PublishVideoVariant.main => 'tiktok',
      PublishVideoVariant.compact => 'compact',
      PublishVideoVariant.portrait => 'portrait',
    };
    final workingDirectory =
        await _createTemporaryDirectory('postdee-$suffix-');
    try {
      final baseName = _baseName(request.fileName);
      final fileName = '${baseName.isEmpty ? 'video' : baseName}_$suffix.mp4';
      final output =
          File('${workingDirectory.path}${Platform.pathSeparator}$fileName');
      final (metadata: verified, :hdrToneMapSkipped) = await _renderVerified(
          request, probed, source, spec, output, messages);
      _report(request, 1);
      final sizeBytes = await output.length();
      return TikTokPreparedVideoResult(
        file: output,
        fileName: fileName,
        sizeBytes: sizeBytes,
        width: verified.width,
        height: verified.height,
        durationSeconds: verified.durationSeconds,
        frameRate: verified.averageFrameRate,
        variant: spec.variant,
        workingDirectory: workingDirectory,
        measuredMedia: verified.toPublishMediaMetadata(sizeBytes: sizeBytes),
        hdrToneMapSkipped: hdrToneMapSkipped,
      );
    } catch (_) {
      try {
        await _deleteTemporaryDirectory(workingDirectory);
      } catch (_) {/* Preserve the preparation failure. */}
      rethrow;
    }
  }

  /// The input itself, untouched, labelled with its real container. Its
  /// cleanup never deletes anything.
  TikTokPreparedVideoResult _original(TikTokVideoPreparationRequest request,
      int sizeBytes, TikTokVideoMetadata? probed) {
    final baseName = _baseName(request.fileName);
    final extension =
        RegExp(r'\.[^./\\]+$').firstMatch(request.fileName.trim());
    return TikTokPreparedVideoResult(
      file: request.inputFile,
      fileName:
          '${baseName.isEmpty ? 'video' : baseName}${extension?.group(0) ?? '.mp4'}',
      sizeBytes: sizeBytes,
      // Zero when the source could not be probed; measure the file instead.
      width: probed?.width ?? 0,
      height: probed?.height ?? 0,
      durationSeconds: probed?.durationSeconds,
      frameRate: probed?.averageFrameRate,
      isPassthrough: true,
      contentType: publishVideoContentType(
          container: probed?.container,
          majorBrand: probed?.majorBrand,
          fileName: request.fileName),
      measuredMedia: probed?.toPublishMediaMetadata(sizeBytes: sizeBytes),
      // The original belongs to the seller's draft; never delete it.
      cleanup: () async {},
    );
  }

  /// [TikTokVideoPreparationRequest.remuxOnly]: the untouched main file when
  /// TikTok is not selected. Nothing here blocks the post except a cancel,
  /// an ownership change, or a clip longer than a given duration limit.
  ///
  /// A probed HDR source, one above 1080p class, or one stored in non-square
  /// pixels is first encoded as main within the request's caps
  /// ([publishMainSpecWithinCaps]), so it becomes an SDR file of 1080p class
  /// at most, in square pixels. When no main fits its shape, or
  /// that encode fails, the source goes out as [_passThrough] sends it
  /// (without its own encode, which was just tried); an HDR source is then
  /// marked [TikTokPreparedVideoResult.hdrToneMapSkipped].
  Future<TikTokPreparedVideoResult> _remuxOnly(
      TikTokVideoPreparationRequest request, int sizeBytes) async {
    TikTokVideoMetadata? probed;
    if (isAndroid || isIOS) {
      try {
        probed = await _bounded(
            () => _probe(request.inputFile.path), probeTimeout, request);
      } on TikTokVideoPreparationException {
        rethrow;
      } catch (_) {
        probed = null;
      }
    }
    final durationLimit = request.maxDurationSeconds;
    if (probed != null &&
        durationLimit != null &&
        (durationLimit <= 0 || probed.durationSeconds > durationLimit)) {
      throw const TikTokVideoPreparationException(
          'วิดีโอยาวเกินระยะเวลาที่บัญชี TikTok นี้อนุญาต กรุณาเลือกคลิปที่สั้นลง');
    }
    if (probed == null) return _original(request, sizeBytes, null);
    final source = probed.toPublishVideoSource(sizeBytes: sizeBytes);
    if (!source.isHdr &&
        !source.isAbove1080Class &&
        source.hasSquarePixels) {
      return _passThrough(request, probed, source, sizeBytes, null);
    }
    final spec = publishMainSpecWithinCaps(source,
        caps: request.spec, uploadMaxBytes: request.uploadMaxBytes);
    if (spec != null) {
      try {
        return await _encode(request, probed, source, spec, _mainMessages);
      } on TikTokVideoPreparationException catch (error) {
        if (error.isCancelled) rethrow;
      } catch (_) {
        // Send the source as it is rather than block the post.
      }
    }
    final fallback = await _passThrough(
        request, probed, source, sizeBytes, null,
        allowEncode: false);
    return source.isHdr ? _withHdrToneMapSkipped(fallback) : fallback;
  }

  /// Sends the untouched source as an MP4: a stream copy with the index at
  /// the front, which Meta asks for and phone recordings often lack. When the
  /// copy fails or differs from the source, an MP4 source is sent as it is.
  /// Any other container (MOV and the like) is encoded as MP4 with
  /// [mainSpec], or else TikTok's main file within the request's spec caps
  /// ([publishMainSpecWithinCaps]), so nothing is ever labelled MP4 that is
  /// not. Only when that encode fails too is the original sent, with its
  /// real [TikTokPreparedVideoResult.contentType]. With [allowEncode] false
  /// (the encode was already tried) the original is sent at once instead.
  Future<TikTokPreparedVideoResult> _passThrough(
    TikTokVideoPreparationRequest request,
    TikTokVideoMetadata probed,
    PublishVideoSource source,
    int sizeBytes,
    PublishVideoEncodeSpec? mainSpec, {
    bool allowEncode = true,
  }) async {
    final copy = await _remux(request, probed);
    if (copy != null) return copy;
    final original = _original(request, sizeBytes, probed);
    if (original.contentType == 'video/mp4' || !allowEncode) return original;
    final spec = mainSpec ??
        publishMainSpecWithinCaps(source,
            caps: request.spec, uploadMaxBytes: request.uploadMaxBytes);
    if (spec != null && (isAndroid || isIOS)) {
      try {
        return await _encode(request, probed, source, spec, _mainMessages);
      } on TikTokVideoPreparationException catch (error) {
        if (error.isCancelled) rethrow;
      } catch (_) {
        // Send the original with its real container rather than block.
      }
    }
    return original;
  }

  /// The stream copy, or null when it fails, times out or differs from the
  /// source. A cancel or ownership change still throws.
  Future<TikTokPreparedVideoResult?> _remux(
      TikTokVideoPreparationRequest request, TikTokVideoMetadata probed) async {
    if (!isAndroid && !isIOS) return null;
    Directory? directory;
    try {
      directory = await _createTemporaryDirectory('postdee-remux-');
      final baseName = _baseName(request.fileName);
      final fileName = '${baseName.isEmpty ? 'video' : baseName}.mp4';
      final copy = File('${directory.path}${Platform.pathSeparator}$fileName');
      var copied = false;
      try {
        copied = await _bounded(
            () => _run(publishVideoRemuxArguments(
                inputPath: request.inputFile.path, outputPath: copy.path)),
            renderTimeout ??
                publishVideoRenderTimeout(
                    durationSeconds: probed.durationSeconds,
                    width: probed.width,
                    height: probed.height,
                    frameRate: 30,
                    // A stream copy only reads and writes the file.
                    costFactor: .1),
            request);
      } on TimeoutException {
        copied = false;
      }
      if (copied && await copy.exists() && await copy.length() > 0) {
        final measured =
            await _bounded(() => _probe(copy.path), probeTimeout, request);
        if (measured != null && _sameStreams(measured, probed)) {
          final owned = directory;
          final copySize = await copy.length();
          return TikTokPreparedVideoResult(
            file: copy,
            fileName: fileName,
            sizeBytes: copySize,
            width: measured.width,
            height: measured.height,
            durationSeconds: measured.durationSeconds,
            frameRate: measured.averageFrameRate ?? probed.averageFrameRate,
            isPassthrough: true,
            workingDirectory: owned,
            measuredMedia: measured.toPublishMediaMetadata(sizeBytes: copySize),
            // Only the copy's own folder; the input is never touched.
            cleanup: () => _deleteTemporaryDirectory(owned),
          );
        }
      }
    } on TikTokVideoPreparationException {
      await _deleteQuietly(directory);
      rethrow;
    } catch (_) {
      // Fall back below.
    }
    await _deleteQuietly(directory);
    return null;
  }

  /// Renders [spec], then on a failed, unverified, stalled or timed-out
  /// render (or output probe) steps down once each: 1080p class (if larger),
  /// the lower frame rate (60 to 30, 50 to 25), and no tone-mapping (if
  /// HDR), in that order and keeping earlier steps. A render measured above
  /// [PublishVideoEncodeSpec.maxVideoBitsPerSecond] is made once more at a
  /// lower bitrate instead; if that is still above it, a larger-than-1080p
  /// frame gets its 1080p-class step before preparation fails with
  /// [TikTokVideoPreparationException.isOverPlatformLimit]. At most five
  /// FFmpeg renders; each may take [renderTimeout] or the clip's
  /// [publishVideoRenderTimeout], sized by the larger of the source and the
  /// output, and stops early after [stallTimeout] without progress. A cancel
  /// or ownership change stops immediately.
  ///
  /// Before that ladder, an SDR [source] on Android is rendered once on
  /// Media3 ([_tryMedia3]) at [spec] itself, with the same time allowance as
  /// the ladder's first step. That try counts as the first render (the
  /// ladder's first step is then announced as the second); when it fails in
  /// any way the ladder runs from its first step, unchanged.
  ///
  /// Returns the verified output, and whether it is an HDR [source] rendered
  /// without tone-mapping (the ladder's last step, or a [spec] without it).
  Future<({TikTokVideoMetadata metadata, bool hdrToneMapSkipped})>
      _renderVerified(
    TikTokVideoPreparationRequest request,
    TikTokVideoMetadata probed,
    PublishVideoSource source,
    PublishVideoEncodeSpec spec,
    File output,
    _PreparationMessages messages,
  ) async {
    final durationLimit = request.maxDurationSeconds;
    final outputName = output.uri.pathSegments.last;
    final duration = probed.durationSeconds;
    var attempt = spec;
    var attemptNumber = 0;
    var triedLowerBitrate = false;
    var triedSmallerFrame = false;
    var triedLowerRate = false;
    var triedWithoutToneMap = false;
    var rendered = false;
    // The last rendered attempt was refused only for a hard limit.
    var lastOverLimit = false;
    // Without onAttempt, progress never goes back across the ladder; with
    // it, each new render is announced and counts again from 0.
    var reported = 0.0;
    _report(request, 0);
    final media3 = await _media3For(source, spec);
    // The Media3 try, when there is one, is the first render.
    final media3Renders = media3 == null ? 0 : 1;
    final announcesAttempts = request.onAttempt != null;
    final maxRenders =
        announcesAttempts ? _ladderRenders(spec, source) + media3Renders : 0;
    Duration renderBudget(PublishVideoEncodeSpec current) =>
        renderTimeout ??
        publishVideoRenderTimeout(
          durationSeconds: duration,
          width: current.outputWidth,
          height: current.outputHeight,
          frameRate: current.frameRate,
          inputWidth: probed.width,
          inputHeight: probed.height,
          inputFrameRate: source.frameRate,
          toneMap: current.toneMapHdr,
        );
    if (media3 != null) {
      // _tryMedia3 passes on only reports made while Media3 renders, so a
      // late one never moves the ladder's progress.
      final verified = await _tryMedia3(
          media3, request, probed, source, spec, output, renderBudget(spec),
          (fraction) {
        if (!fraction.isFinite) return;
        final value = math.min(.99, fraction);
        if (value > reported) {
          reported = value;
          _report(request, value);
        }
      });
      if (verified != null) {
        return (
          metadata: verified,
          hdrToneMapSkipped: source.isHdr && !spec.toneMapHdr,
        );
      }
    }
    while (true) {
      attemptNumber += 1;
      final shownAttempt = attemptNumber + media3Renders;
      if (shownAttempt > 1 && announcesAttempts) {
        _announceAttempt(
            request, shownAttempt, math.max(maxRenders, shownAttempt));
        reported = 0;
        _report(request, 0);
      }
      // A retry writes its own file, so a timed-out session that outlives
      // its cancel never writes into the retry's output.
      final target = attemptNumber == 1
          ? output
          : File('${output.parent.path}${Platform.pathSeparator}'
              'attempt${attemptNumber}_$outputName');
      await _deleteQuietly(output);
      // Always asked for: the stall watchdog reads it even without a
      // progress listener.
      final progressFile = File('${target.path}.progress');
      final watch = FfmpegRenderWatch(
        progressFile: progressFile,
        pollInterval: progressPollInterval,
        stallTimeout: stallTimeout,
        onSeconds:
            request.onProgress == null || !duration.isFinite || duration <= 0
                ? null
                : (seconds) {
                    final fraction = math.min(.99, seconds / duration);
                    if (fraction > reported) {
                      reported = fraction;
                      _report(request, fraction);
                    }
                  },
      );
      final current = attempt;
      bool succeeded;
      try {
        succeeded = await _bounded(
            () => _run(publishVideoEncodeArguments(
                  inputPath: request.inputFile.path,
                  outputPath: target.path,
                  spec: current,
                  isAndroid: isAndroid,
                  sourceIsHdr: source.isHdr,
                  progressPath: progressFile.path,
                )),
            renderBudget(current),
            request,
            watch: watch);
      } on TimeoutException {
        // Running out of time or stalling is a failed render. A cancel or
        // ownership change throws TikTokVideoPreparationException and stops
        // here.
        succeeded = false;
      } finally {
        await watch.stop();
        await _deleteQuietly(progressFile);
      }
      var overLimit = false;
      var bitrateOverLimit = false;
      if (succeeded && await target.exists() && await target.length() > 0) {
        rendered = true;
        TikTokVideoMetadata? metadata;
        try {
          metadata = await _bounded(
              () => _probeOutput(target.path), probeTimeout, request);
        } on TimeoutException {
          // An output that cannot be read in time fails this attempt.
          metadata = null;
        }
        final sizeBytes = await target.length();
        if (metadata != null &&
            isCompatibleTikTokPreparedVideo(metadata,
                source: probed, spec: current) &&
            (durationLimit == null ||
                metadata.durationSeconds <= durationLimit)) {
          final limit = current.maxVideoBitsPerSecond;
          final measured = metadata
              .toPublishVideoSource(sizeBytes: sizeBytes)
              .estimatedVideoBitsPerSecond;
          bitrateOverLimit =
              limit != null && measured != null && measured > limit;
          overLimit = bitrateOverLimit || sizeBytes > current.maxFileBytes;
          if (!overLimit) {
            if (target.path != output.path) await target.rename(output.path);
            return (
              metadata: metadata,
              hdrToneMapSkipped: source.isHdr && !current.toneMapHdr,
            );
          }
        }
      }
      lastOverLimit = overLimit;
      if (!succeeded && await isStorageFullAt(output.parent)) {
        // Another render would run out of space too.
        throw const TikTokVideoPreparationException(deviceStorageFullMessage);
      }
      if (target.path != output.path) await _deleteQuietly(target);
      final smaller = triedSmallerFrame
          ? null
          : publishVideoSpecAt1080Class(current, source);
      if (bitrateOverLimit) {
        // The encoder overshot a hard limit (Instagram's 25 Mbps): first a
        // lower bitrate, then the 1080p-class frame when larger.
        if (!triedLowerBitrate) {
          triedLowerBitrate = true;
          attempt = publishVideoSpecAtLowerBitrate(current);
          continue;
        }
        if (smaller != null) {
          triedSmallerFrame = true;
          attempt = smaller;
          continue;
        }
        throw const TikTokVideoPreparationException(_outputInvalidMessage,
            isOverPlatformLimit: true);
      }
      final slower = triedLowerRate
          ? null
          : publishVideoSpecAtLowerFrameRate(current, source);
      if (smaller != null) {
        // Mid-range phones may lack a 4K H.264 encoder.
        triedSmallerFrame = true;
        attempt = smaller;
      } else if (slower != null) {
        // Some encoders that manage 1080p cannot keep 60 or 50 FPS.
        triedLowerRate = true;
        attempt = slower;
      } else if (current.toneMapHdr && !triedWithoutToneMap) {
        // Post a washed-out picture rather than block the post.
        triedWithoutToneMap = true;
        attempt = current.copyWith(toneMapHdr: false);
      } else {
        throw TikTokVideoPreparationException(
            rendered ? _outputInvalidMessage : messages.renderFailed,
            isOverPlatformLimit: lastOverLimit);
      }
    }
  }
}
