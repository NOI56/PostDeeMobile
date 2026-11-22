import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit_config.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffprobe_session.dart';
import 'package:ffmpeg_kit_flutter_new_video/return_code.dart';

import '../platforms/social_platform.dart';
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
  const TikTokVideoPreparationException(this.message);
  final String message;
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
  /// the front (a stream copy, no re-encode). [spec] is ignored. When the copy
  /// fails or does not match, the result is the input file itself.
  final bool remuxOnly;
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
  });
  final File file;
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
    final size = tikTokPreparedSize(source.width, source.height);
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

/// Reads the actual stream, including phone rotation, rather than trusting the
/// requested encoder or the container's successful return code.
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
  );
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

/// FFmpeg arguments that render [spec] from [inputPath]: scale without
/// cropping, optional tone-map and black padding, constant frame rate, the
/// platform's hardware H.264 encoder and AAC audio.
///
/// An HDR source ([sourceIsHdr]) is tagged SDR BT.709 whether or not this
/// attempt tone-maps, so a later probe never sees HDR in an 8-bit file.
List<String> publishVideoEncodeArguments({
  required String inputPath,
  required String outputPath,
  required PublishVideoEncodeSpec spec,
  required bool isAndroid,
  bool sourceIsHdr = false,
}) {
  final canvas = spec.canvas;
  final marksSdr = spec.toneMapHdr || sourceIsHdr;
  final filters = [
    'fps=${spec.frameRate}',
    'scale=${spec.width}:${spec.height}',
    if (spec.toneMapHdr) publishHdrToneMapFilter,
    if (marksSdr) publishSdrColorFilter,
    if (canvas != null) ...[
      'setsar=1',
      'pad=${canvas.width}:${canvas.height}:${canvas.x}:${canvas.y}:black',
    ],
  ];
  final reencodesAudioForChannels =
      spec.audioSampleRate != null || spec.audioChannels != null;
  return [
    '-y',
    '-i',
    inputPath,
    '-map',
    '0:v:0',
    '-map',
    // Instagram and Facebook copies carry one stereo track only.
    reencodesAudioForChannels ? '0:a:0?' : '0:a?',
    '-vf',
    filters.join(','),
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
      'อุปกรณ์นี้ยังเตรียมวิดีโอสำหรับ TikTok ไม่ได้ กรุณาลองบนอุปกรณ์ที่รองรับ',
  renderFailed:
      'เตรียมวิดีโอสำหรับ TikTok ไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่บนอุปกรณ์ที่รองรับ',
  failed: 'เตรียมวิดีโอสำหรับ TikTok ไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่',
);

const _channelMessages = _PreparationMessages(
  unsupportedDevice:
      'อุปกรณ์นี้ยังเตรียมวิดีโอสำหรับช่องทางที่เลือกไม่ได้ กรุณาลองบนอุปกรณ์ที่รองรับ',
  renderFailed:
      'เตรียมวิดีโอสำหรับช่องทางที่เลือกไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่บนอุปกรณ์ที่รองรับ',
  failed:
      'เตรียมวิดีโอสำหรับช่องทางที่เลือกไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่บนอุปกรณ์ที่รองรับ',
);

const _outputInvalidMessage =
    'วิดีโอที่แปลงยังไม่ผ่านการตรวจภาพ เสียง หรือเฟรมเรต จึงหยุดก่อนอัปโหลด กรุณาเลือกวิดีโอใหม่หรือลองบนอุปกรณ์ที่รองรับ';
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
class FfmpegTikTokVideoPreparer {
  FfmpegTikTokVideoPreparer({
    bool? isAndroid,
    bool? isIOS,
    TikTokTemporaryDirectoryCreator? createTemporaryDirectory,
    TikTokVideoRunner? run,
    TikTokVideoProbe? probe,
    this.renderTimeout = const Duration(minutes: 10),
    this.probeTimeout = const Duration(seconds: 30),
    this.cancelTimeout = const Duration(seconds: 5),
    this.cancellationPollInterval = const Duration(milliseconds: 100),
  })  : isAndroid = isAndroid ?? Platform.isAndroid,
        isIOS = isIOS ?? Platform.isIOS,
        _createTemporaryDirectory =
            createTemporaryDirectory ?? Directory.systemTemp.createTemp,
        _run = run ?? runTikTokVideo,
        _probe = probe ?? probeTikTokVideo,
        _probeOutput = probe ??
            ((path) => probeTikTokVideo(path, countDecodedFrames: true));

  final bool isAndroid;
  final bool isIOS;
  final TikTokTemporaryDirectoryCreator _createTemporaryDirectory;
  final TikTokVideoRunner _run;
  final TikTokVideoProbe _probe;
  final TikTokVideoProbe _probeOutput;
  final Duration renderTimeout;
  final Duration probeTimeout;
  final Duration cancelTimeout;
  final Duration cancellationPollInterval;

  Future<void> _cancel<T>(TikTokVideoTask<T> task) async {
    try {
      await task.cancel().timeout(cancelTimeout);
    } catch (_) {/* Fail closed. */}
    try {
      await task.result.timeout(cancelTimeout);
    } catch (_) {/* Already stopped or unresponsive. */}
  }

  Future<T> _bounded<T>(Future<TikTokVideoTask<T>> Function() start,
      Duration timeout, TikTokVideoPreparationRequest request) async {
    if (request.isCancelled?.call() ?? false) {
      throw const TikTokVideoPreparationException(_ownerChangedMessage);
    }
    TikTokVideoTask<T>? task;
    var stopped = false;
    final cancelled = Completer<T>();
    final timer = Timer.periodic(cancellationPollInterval, (_) {
      if ((request.isCancelled?.call() ?? false) && !cancelled.isCompleted) {
        cancelled.completeError(
            const TikTokVideoPreparationException(_ownerChangedMessage));
      }
    });
    final operation = () async {
      final started = await start();
      task = started;
      if (stopped) {
        await _cancel(started);
        throw const TikTokVideoPreparationException('หยุดเตรียมวิดีโอแล้ว');
      }
      return started.result;
    }();
    try {
      final result =
          await Future.any([operation, cancelled.future]).timeout(timeout);
      if (request.isCancelled?.call() ?? false) {
        throw const TikTokVideoPreparationException(_ownerChangedMessage);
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

  Future<TikTokPreparedVideoResult> call(
      TikTokVideoPreparationRequest request) async {
    final requestedVariant = request.spec?.variant ?? PublishVideoVariant.main;
    final messages = requestedVariant == PublishVideoVariant.main
        ? _mainMessages
        : _channelMessages;
    Directory? workingDirectory;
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
          planPublishVideos(
            source: source,
            platforms: const {SocialPlatform.tiktok},
            mainMustBePrepared: true,
            uploadMaxBytes: request.uploadMaxBytes,
          ).main;
      if (spec == null) {
        throw const TikTokVideoPreparationException(
            'วิดีโอมีสัดส่วนกว้างหรือสูงเกินไป จึงปรับขนาดให้ TikTok รับไม่ได้ กรุณาเลือกวิดีโอใหม่');
      }
      final baseName = _baseName(request.fileName);
      if (spec.variant == PublishVideoVariant.main &&
          request.allowPassthrough &&
          isPublishVideoPassthroughEligible(source,
              uploadMaxBytes: request.uploadMaxBytes)) {
        return await _passThrough(request, probed, sourceSizeBytes);
      }
      final suffix = switch (spec.variant) {
        PublishVideoVariant.main => 'tiktok',
        PublishVideoVariant.compact => 'compact',
        PublishVideoVariant.portrait => 'portrait',
      };
      workingDirectory = await _createTemporaryDirectory('postdee-$suffix-');
      final fileName = '${baseName.isEmpty ? 'video' : baseName}_$suffix.mp4';
      final output =
          File('${workingDirectory.path}${Platform.pathSeparator}$fileName');
      final verified = await _renderVerified(
          request, probed, source, spec, output, messages);
      return TikTokPreparedVideoResult(
        file: output,
        fileName: fileName,
        sizeBytes: await output.length(),
        width: verified.width,
        height: verified.height,
        durationSeconds: verified.durationSeconds,
        frameRate: verified.averageFrameRate,
        variant: spec.variant,
        workingDirectory: workingDirectory,
      );
    } catch (error) {
      if (workingDirectory != null) {
        try {
          await _deleteTemporaryDirectory(workingDirectory);
        } catch (_) {/* Preserve the preparation failure. */}
      }
      if (error is TikTokVideoPreparationException) rethrow;
      throw TikTokVideoPreparationException(messages.failed);
    }
  }

  /// The input itself, untouched. Its cleanup never deletes anything.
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
      // The original belongs to the seller's draft; never delete it.
      cleanup: () async {},
    );
  }

  /// [TikTokVideoPreparationRequest.remuxOnly]: the untouched main file when
  /// TikTok is not selected. Nothing here blocks the post except a cancel,
  /// an ownership change, or a clip longer than a given duration limit.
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
    return _passThrough(request, probed, sizeBytes);
  }

  /// Copies the untouched source into an MP4 with its index at the front,
  /// which Meta asks for and phone recordings often lack. If the copy fails
  /// or differs from the source, the source itself is returned instead.
  Future<TikTokPreparedVideoResult> _passThrough(
      TikTokVideoPreparationRequest request,
      TikTokVideoMetadata probed,
      int sizeBytes) async {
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
            renderTimeout,
            request);
      } on TimeoutException {
        copied = false;
      }
      if (copied && await copy.exists() && await copy.length() > 0) {
        final measured =
            await _bounded(() => _probe(copy.path), probeTimeout, request);
        if (measured != null && _sameStreams(measured, probed)) {
          final owned = directory;
          return TikTokPreparedVideoResult(
            file: copy,
            fileName: fileName,
            sizeBytes: await copy.length(),
            width: measured.width,
            height: measured.height,
            durationSeconds: measured.durationSeconds,
            frameRate: measured.averageFrameRate ?? probed.averageFrameRate,
            isPassthrough: true,
            workingDirectory: owned,
            // Only the copy's own folder; the input is never touched.
            cleanup: () => _deleteTemporaryDirectory(owned),
          );
        }
      }
    } on TikTokVideoPreparationException {
      await _deleteQuietly(directory);
      rethrow;
    } catch (_) {
      // Send the original rather than block the post.
    }
    await _deleteQuietly(directory);
    return _original(request, sizeBytes, probed);
  }

  /// Renders [spec], then on a failed, unverified or timed-out render steps
  /// down once each: 1080p class (if larger), 30 FPS (if higher), and no
  /// tone-mapping (if HDR), in that order and keeping earlier steps. At most
  /// four renders. A cancel or ownership change stops immediately.
  Future<TikTokVideoMetadata> _renderVerified(
    TikTokVideoPreparationRequest request,
    TikTokVideoMetadata probed,
    PublishVideoSource source,
    PublishVideoEncodeSpec spec,
    File output,
    _PreparationMessages messages,
  ) async {
    final durationLimit = request.maxDurationSeconds;
    final outputName = output.uri.pathSegments.last;
    var attempt = spec;
    var attemptNumber = 0;
    var triedSmallerFrame = false;
    var triedLowerRate = false;
    var triedWithoutToneMap = false;
    var rendered = false;
    while (true) {
      attemptNumber += 1;
      // A retry writes its own file, so a timed-out session that outlives
      // its cancel never writes into the retry's output.
      final target = attemptNumber == 1
          ? output
          : File('${output.parent.path}${Platform.pathSeparator}'
              'attempt${attemptNumber}_$outputName');
      await _deleteQuietly(output);
      bool succeeded;
      try {
        succeeded = await _bounded(
            () => _run(publishVideoEncodeArguments(
                  inputPath: request.inputFile.path,
                  outputPath: target.path,
                  spec: attempt,
                  isAndroid: isAndroid,
                  sourceIsHdr: source.isHdr,
                )),
            renderTimeout,
            request);
      } on TimeoutException {
        // Running out of time is a failed render. A cancel or ownership
        // change throws TikTokVideoPreparationException and stops here.
        succeeded = false;
      }
      if (succeeded && await target.exists() && await target.length() > 0) {
        rendered = true;
        final metadata = await _bounded(
            () => _probeOutput(target.path), probeTimeout, request);
        if (metadata != null &&
            isCompatibleTikTokPreparedVideo(metadata,
                source: probed, spec: attempt) &&
            await target.length() <= attempt.maxFileBytes &&
            (durationLimit == null ||
                metadata.durationSeconds <= durationLimit)) {
          if (target.path != output.path) await target.rename(output.path);
          return metadata;
        }
      }
      if (target.path != output.path) await _deleteQuietly(target);
      final smaller = triedSmallerFrame
          ? null
          : publishVideoSpecAt1080Class(attempt, source);
      final slower =
          triedLowerRate ? null : publishVideoSpecAt30Fps(attempt, source);
      if (smaller != null) {
        // Mid-range phones may lack a 4K H.264 encoder.
        triedSmallerFrame = true;
        attempt = smaller;
      } else if (slower != null) {
        // Some encoders that manage 1080p cannot keep 60 FPS.
        triedLowerRate = true;
        attempt = slower;
      } else if (attempt.toneMapHdr && !triedWithoutToneMap) {
        // Post a washed-out picture rather than block the post.
        triedWithoutToneMap = true;
        attempt = attempt.copyWith(toneMapHdr: false);
      } else {
        throw TikTokVideoPreparationException(
            rendered ? _outputInvalidMessage : messages.renderFailed);
      }
    }
  }
}
