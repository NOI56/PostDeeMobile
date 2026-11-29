import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'publish_video_plan.dart';
import 'tiktok_video_preparer.dart';

class WatermarkVideoRequest {
  const WatermarkVideoRequest({
    required this.inputFile,
    required this.fileName,
    this.isCancelled,
    this.onProgress,
    this.onAttempt,
  });

  final File inputFile;
  final String fileName;

  /// Polled while encoding. When it returns true the running FFmpeg session
  /// (only that one) is cancelled and the call throws a
  /// [WatermarkVideoException] with [WatermarkVideoException.isCancelled].
  final bool Function()? isCancelled;

  /// How far the watermark is, from 0 to 1, from FFmpeg's progress against
  /// the clip's duration. Called on the main isolate. Without [onAttempt] it
  /// never goes back: a retry, or the MPEG-4 fallback, holds the reached
  /// value until its render passes it. With [onAttempt], each new render
  /// starts again from 0 right after it is announced. It reaches 1 when the
  /// file is ready. Errors it throws are ignored.
  final void Function(double fraction)? onProgress;

  /// Called when the watermark is rendered again another way (a lower
  /// setting, or the MPEG-4 fallback): [attempt] (2 or later) of at most
  /// [maxAttempts] renders. Errors it throws are ignored.
  final void Function(int attempt, int maxAttempts)? onAttempt;
}

class WatermarkedVideoResult {
  const WatermarkedVideoResult({
    required this.file,
    required this.fileName,
    required this.sizeBytes,
    this.workingDirectory,
    this.temporaryDirectory,
    this.cleanup,
    this.hdrToneMapSkipped = false,
  });

  /// The input was HDR, but the watermarked copy was made without the
  /// HDR-to-SDR colour conversion (only the H.264 render without it worked,
  /// or the MPEG-4 last resort was used), so it may look paler than the
  /// original. The copy is tagged SDR, so a later preparation cannot tell.
  final bool hdrToneMapSkipped;

  final File file;
  final String fileName;
  final int sizeBytes;
  final Directory? workingDirectory;
  final Directory? temporaryDirectory;
  final Future<void> Function()? cleanup;

  Future<void> cleanupTemporaryFiles() async {
    final cleanupOverride = cleanup;
    if (cleanupOverride != null) {
      await cleanupOverride();
      return;
    }
    final directory = workingDirectory ?? temporaryDirectory;
    if (directory != null) await _deleteTemporaryDirectory(directory);
  }
}

typedef UploaderWatermarkVideoProcessor = Future<WatermarkedVideoResult>
    Function(WatermarkVideoRequest request);
typedef WatermarkTemporaryDirectoryCreator = Future<Directory> Function(
    String prefix);

Future<Directory> _createSystemTemporaryDirectory(String prefix) =>
    Directory.systemTemp.createTemp(prefix);

Future<void> _deleteTemporaryDirectory(Directory directory) {
  try {
    if (directory.existsSync()) {
      directory.deleteSync(recursive: true);
    }
  } on FileSystemException {
    // Cleanup must not turn an otherwise successful upload into a failure.
  }

  return Future<void>.value();
}

class WatermarkVideoException implements Exception {
  const WatermarkVideoException(this.message, {this.isCancelled = false});

  final String message;

  /// Stopped by [WatermarkVideoRequest.isCancelled], not by a failure.
  final bool isCancelled;

  @override
  String toString() => message;
}

const _watermarkOverlay =
    '[1:v]scale=240:-1,format=rgba,colorchannelmixer=aa=0.72[wm];';

const _cancelledError =
    WatermarkVideoException('หยุดเตรียมวิดีโอแล้ว', isCancelled: true);

Future<void> _deleteQuietly(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } catch (_) {/* The working folder is removed with the result. */}
}

/// The fraction shown for one watermark call. It never goes back, except
/// that a new render announced through [WatermarkVideoRequest.onAttempt]
/// counts again from 0.
class _WatermarkProgress {
  _WatermarkProgress(this.request);

  final WatermarkVideoRequest request;
  var _reported = -1.0;
  var _renders = 0;

  /// The most renders this call can make; set once they are known.
  var maxRenders = 1;

  /// A render starts; from the second one it is announced.
  void startRender() {
    _renders += 1;
    final onAttempt = request.onAttempt;
    if (_renders < 2 || onAttempt == null) return;
    try {
      onAttempt(_renders, math.max(maxRenders, _renders));
    } catch (_) {/* A progress display must never stop the watermark. */}
    _reported = -1;
    report(0);
  }

  void report(double fraction) {
    if (fraction <= _reported) return;
    _reported = fraction;
    try {
      request.onProgress?.call(fraction);
    } catch (_) {/* A progress display must never stop the watermark. */}
  }

  /// Reports a render's media time against [durationSeconds], below 1.
  void Function(double seconds)? forDuration(double? durationSeconds) {
    if (request.onProgress == null ||
        durationSeconds == null ||
        !durationSeconds.isFinite ||
        durationSeconds <= 0) {
      return null;
    }
    return (seconds) => report(math.min(.99, seconds / durationSeconds));
  }
}

/// Puts the PostDee logo on a clip. On Android and iOS it first encodes
/// hardware H.264 at the clip's own size and constant frame rate with the
/// shared publish bitrate (tone-mapping HDR), and verifies the result. Only
/// when that fails does it use the earlier MPEG-4 encode.
class FfmpegWatermarkVideoProcessor {
  FfmpegWatermarkVideoProcessor({
    AssetBundle? assetBundle,
    this.watermarkAssetPath = 'assets/images/brand/postdee_logo_dark.png',
    WatermarkTemporaryDirectoryCreator? createTemporaryDirectory,
    bool? isAndroid,
    bool? isIOS,
    TikTokVideoRunner? run,
    TikTokVideoProbe? probe,
    TikTokVideoProbe? probeOutput,
    this.uploadMaxBytes = publishUploadMaxBytes,
    this.renderTimeout,
    this.probeTimeout = const Duration(seconds: 30),
    this.cancelTimeout = const Duration(seconds: 5),
    this.cancellationPollInterval = const Duration(milliseconds: 100),
    this.progressPollInterval = const Duration(milliseconds: 500),
    this.stallTimeout = publishRenderStallTimeout,
  })  : assetBundle = assetBundle ?? rootBundle,
        _createTemporaryDirectory =
            createTemporaryDirectory ?? _createSystemTemporaryDirectory,
        isAndroid = isAndroid ?? Platform.isAndroid,
        isIOS = isIOS ?? Platform.isIOS,
        _run = run ?? runTikTokVideo,
        _probe = probe ?? probeTikTokVideo,
        _probeOutput = probeOutput ??
            probe ??
            ((path) => probeTikTokVideo(path, countDecodedFrames: true));

  final AssetBundle assetBundle;
  final String watermarkAssetPath;
  final WatermarkTemporaryDirectoryCreator _createTemporaryDirectory;
  final bool isAndroid;
  final bool isIOS;
  final TikTokVideoRunner _run;
  final TikTokVideoProbe _probe;
  final TikTokVideoProbe _probeOutput;
  final int uploadMaxBytes;

  /// A fixed time for every encode. Null (the default) scales each encode
  /// with the clip, see [publishVideoRenderTimeout].
  final Duration? renderTimeout;
  final Duration probeTimeout;
  final Duration cancelTimeout;
  final Duration cancellationPollInterval;
  final Duration progressPollInterval;

  /// An encode whose FFmpeg progress has not moved for this long is stopped
  /// and treated like one that ran out of time.
  final Duration stallTimeout;

  Future<WatermarkedVideoResult> call(WatermarkVideoRequest request) async {
    if (!await request.inputFile.exists()) {
      throw const WatermarkVideoException(
          'ใส่ลายน้ำวิดีโอไม่สำเร็จ กรุณาลองใหม่');
    }
    _checkCancelled(request);

    final workingDirectory = await _createTemporaryDirectory(
      'postdee-watermark-',
    );
    try {
      final watermarkFile = await _copyWatermarkAsset(workingDirectory);
      final outputFile = File(
        '${workingDirectory.path}${Platform.pathSeparator}${_watermarkedFileName(request.fileName)}',
      );
      final progress = _WatermarkProgress(request)..report(0);

      final hardware = isAndroid || isIOS
          ? await _encodeHardwareH264(
              request: request,
              watermarkPath: watermarkFile.path,
              outputFile: outputFile,
              progress: progress,
            )
          : (encoded: false, source: null, hdrToneMapSkipped: false);
      var hdrToneMapSkipped = hardware.hdrToneMapSkipped;
      if (!hardware.encoded) {
        final source = hardware.source;
        final sourceIsHdr =
            source?.toPublishVideoSource(sizeBytes: 1).isHdr ?? false;
        // The MPEG-4 last resort never tone-maps.
        hdrToneMapSkipped = sourceIsHdr;
        progress.startRender();
        final progressFile = File('${outputFile.path}.progress');
        final watch = _watch(progressFile, progress, source?.durationSeconds);
        bool succeeded;
        try {
          succeeded = await _bounded(
              () => _run(_buildWatermarkArguments(
                    inputPath: request.inputFile.path,
                    watermarkPath: watermarkFile.path,
                    outputPath: outputFile.path,
                    progressPath: progressFile.path,
                    sourceIsHdr: sourceIsHdr,
                    copiesAudio: source != null && source.audioCodec == 'aac',
                  )),
              renderTimeout ??
                  publishVideoRenderTimeout(
                    durationSeconds: source?.durationSeconds,
                    width: source?.width ?? 1920,
                    height: source?.height ?? 1080,
                    frameRate: 30,
                    // MPEG-4 keeps the source's rate, which is decoded and
                    // encoded in full.
                    inputFrameRate:
                        source?.averageFrameRate ?? source?.realFrameRate,
                    // MPEG-4 is a software encode, slower than hardware.
                    costFactor: 3,
                  ),
              request,
              watch: watch);
        } on TimeoutException {
          succeeded = false;
        } finally {
          await watch.stop();
          await _deleteQuietly(progressFile);
        }
        if (!succeeded) {
          throw const WatermarkVideoException(
              'ใส่ลายน้ำวิดีโอไม่สำเร็จ กรุณาลองใหม่');
        }
      }

      if (!await outputFile.exists()) {
        throw const WatermarkVideoException(
            'ใส่ลายน้ำวิดีโอไม่สำเร็จ กรุณาลองใหม่');
      }
      _checkCancelled(request);
      progress.report(1);

      return WatermarkedVideoResult(
        file: outputFile,
        fileName: outputFile.uri.pathSegments.last,
        sizeBytes: await outputFile.length(),
        workingDirectory: workingDirectory,
        hdrToneMapSkipped: hdrToneMapSkipped,
      );
    } catch (_) {
      await _deleteTemporaryDirectory(workingDirectory);
      rethrow;
    }
  }

  void _checkCancelled(WatermarkVideoRequest request) {
    if (request.isCancelled?.call() ?? false) throw _cancelledError;
  }

  FfmpegRenderWatch _watch(File progressFile, _WatermarkProgress progress,
          double? durationSeconds) =>
      FfmpegRenderWatch(
        progressFile: progressFile,
        pollInterval: progressPollInterval,
        stallTimeout: stallTimeout,
        onSeconds: progress.forDuration(durationSeconds),
      );

  Future<void> _cancel<T>(TikTokVideoTask<T> task) async {
    try {
      await task.cancel().timeout(cancelTimeout);
    } catch (_) {/* Session cancellation is best effort. */}
    try {
      await task.result.timeout(cancelTimeout);
    } catch (_) {/* Already stopped or unresponsive. */}
  }

  /// Waits for one native session within [timeout], cancelling only that
  /// session, including one that starts after its deadline. A cancel throws
  /// [WatermarkVideoException] with
  /// [WatermarkVideoException.isCancelled]; running out of time, or [watch]
  /// seeing the encode stall, throws [TimeoutException].
  Future<T> _bounded<T>(Future<TikTokVideoTask<T>> Function() start,
      Duration timeout, WatermarkVideoRequest request,
      {FfmpegRenderWatch? watch}) async {
    _checkCancelled(request);
    TikTokVideoTask<T>? task;
    var stopped = false;
    final cancelled = Completer<T>();
    final timer = Timer.periodic(cancellationPollInterval, (_) {
      if ((request.isCancelled?.call() ?? false) && !cancelled.isCompleted) {
        cancelled.completeError(_cancelledError);
      }
    });
    final operation = () async {
      final started = await start();
      task = started;
      if (stopped) {
        await _cancel(started);
        throw _cancelledError;
      }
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
      stopped = true;
      if (task != null) await _cancel(task!);
      rethrow;
    } finally {
      timer.cancel();
    }
  }

  List<String> _hardwareArguments({
    required String inputPath,
    required String watermarkPath,
    required String outputPath,
    required TikTokVideoMetadata source,
    required PublishVideoEncodeSpec spec,
    required bool sourceIsHdr,
    required bool copiesAudio,
    String? progressPath,
  }) {
    final scale = spec.width == source.width && spec.height == source.height
        ? ''
        : ',scale=${spec.width}:${spec.height}';
    final toneMap = spec.toneMapHdr ? ',$publishHdrToneMapFilter' : '';
    final sdr = sourceIsHdr ? ',$publishSdrColorFilter' : '';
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
      '-i',
      watermarkPath,
      '-filter_complex',
      ('[0:v]fps=${spec.frameRate}$scale$toneMap[base];'
          '$_watermarkOverlay'
          '[base][wm]overlay=W-w-32:H-h-32:format=auto,'
          'format=yuv420p$sdr[v]'),
      '-map',
      '[v]',
      '-map',
      '0:a?',
      '-c:v',
      isAndroid ? 'h264_mediacodec' : 'h264_videotoolbox',
      if (isAndroid) ...[
        // Keep SPS/PPS in packet extradata; MediaCodec cannot resume after
        // the MP4 global-header flush.
        '-flags:v', '-global_header',
        '-bsf:v', 'extract_extradata',
      ],
      '-b:v',
      '${spec.videoBitsPerSecond}',
      '-pix_fmt',
      'yuv420p',
      if (sourceIsHdr) ...publishSdrColorArguments,
      '-r',
      '${spec.frameRate}',
      '-fps_mode',
      'cfr',
      if (copiesAudio) ...[
        '-c:a',
        'copy'
      ] else ...[
        '-c:a',
        'aac',
        '-b:a',
        '192k'
      ],
      '-movflags',
      '+faststart',
      outputPath,
    ];
  }

  /// Encodes hardware H.264 and verifies it. A failed, unverified, stalled
  /// or timed-out attempt (render or output probe) steps down once each:
  /// 1080p class (if larger), the lower frame rate (60 to 30, 50 to 25), and
  /// no tone-mapping (if HDR), keeping earlier steps; at most four attempts.
  /// HDR starts at 1080p class, because tone-mapping cost grows with pixels.
  /// Each attempt's budget is sized by the larger of the source and the
  /// output. Each attempt writes its own file, so a session that outlives
  /// its cancel never overwrites a later attempt or the MPEG-4 encode that
  /// runs when every attempt fails. A cancel stops at once.
  /// [hdrToneMapSkipped] is true when the encode that worked is an HDR
  /// source rendered without tone-mapping.
  Future<({bool encoded, TikTokVideoMetadata? source, bool hdrToneMapSkipped})>
      _encodeHardwareH264({
    required WatermarkVideoRequest request,
    required String watermarkPath,
    required File outputFile,
    required _WatermarkProgress progress,
  }) async {
    final inputFile = request.inputFile;
    final TikTokVideoMetadata? source;
    try {
      source =
          await _bounded(() => _probe(inputFile.path), probeTimeout, request);
    } on WatermarkVideoException {
      rethrow;
    } catch (_) {
      return (encoded: false, source: null, hdrToneMapSkipped: false);
    }
    if (source == null) {
      return (encoded: false, source: null, hdrToneMapSkipped: false);
    }
    final publishSource =
        source.toPublishVideoSource(sizeBytes: await inputFile.length());
    final isHdr = publishSource.isHdr;
    final copiesAudio = source.hasAudio && source.audioCodec == 'aac';
    final audioBitsPerSecond = !source.hasAudio
        ? 0
        : copiesAudio
            ? (source.audioBitRate ?? publishAudioBitsPerSecond)
            : publishAudioBitsPerSecond;
    final evenWidth = source.width ~/ 2 * 2;
    final evenHeight = source.height ~/ 2 * 2;
    final size =
        isHdr && math.min(evenWidth, evenHeight) > publish1080ClassShortSide
            ? publishShortSideClassSize(evenWidth, evenHeight)
            : (width: evenWidth, height: evenHeight);
    final frameRate = targetFrameRate(
        averageFrameRate: source.averageFrameRate,
        realFrameRate: source.realFrameRate);
    var attempt = PublishVideoEncodeSpec(
      variant: PublishVideoVariant.main,
      width: size.width,
      height: size.height,
      frameRate: frameRate,
      videoBitsPerSecond: targetVideoBitsPerSecond(
        source: publishSource,
        width: size.width,
        height: size.height,
        frameRate: frameRate,
        audioBitsPerSecond: audioBitsPerSecond,
        maxFileBytes: uploadMaxBytes,
      ),
      audioBitsPerSecond: audioBitsPerSecond > 0
          ? audioBitsPerSecond
          : publishAudioBitsPerSecond,
      toneMapHdr: isHdr,
      maxFileBytes: uploadMaxBytes,
    );
    var attemptNumber = 0;
    var triedSmallerFrame = false;
    var triedLowerRate = false;
    var triedWithoutToneMap = false;
    // Each H.264 step that applies, then the MPEG-4 last resort.
    progress.maxRenders = 1 +
        (publishVideoSpecAt1080Class(attempt, publishSource) != null ? 1 : 0) +
        (publishVideoSpecAtLowerFrameRate(attempt, publishSource) != null
            ? 1
            : 0) +
        (isHdr ? 1 : 0) +
        1;
    while (true) {
      attemptNumber += 1;
      progress.startRender();
      final attemptFile = File('${outputFile.parent.path}'
          '${Platform.pathSeparator}h264-$attemptNumber-'
          '${outputFile.uri.pathSegments.last}');
      final progressFile = File('${attemptFile.path}.progress');
      try {
        final spec = attempt;
        final watch = _watch(progressFile, progress, source.durationSeconds);
        bool succeeded;
        try {
          succeeded = await _bounded(
              () => _run(_hardwareArguments(
                    inputPath: inputFile.path,
                    watermarkPath: watermarkPath,
                    outputPath: attemptFile.path,
                    source: source!,
                    spec: spec,
                    sourceIsHdr: isHdr,
                    copiesAudio: copiesAudio,
                    progressPath: progressFile.path,
                  )),
              renderTimeout ??
                  publishVideoRenderTimeout(
                    durationSeconds: source.durationSeconds,
                    width: spec.outputWidth,
                    height: spec.outputHeight,
                    frameRate: spec.frameRate,
                    inputWidth: source.width,
                    inputHeight: source.height,
                    inputFrameRate: publishSource.frameRate,
                    toneMap: spec.toneMapHdr,
                  ),
              request,
              watch: watch);
        } finally {
          await watch.stop();
          await _deleteQuietly(progressFile);
        }
        if (succeeded &&
            await attemptFile.exists() &&
            await attemptFile.length() > 0 &&
            await attemptFile.length() <= spec.maxFileBytes) {
          final output = await _bounded(
              () => _probeOutput(attemptFile.path), probeTimeout, request);
          if (output != null &&
              isCompatibleTikTokPreparedVideo(output,
                  source: source, spec: spec)) {
            await attemptFile.rename(outputFile.path);
            return (
              encoded: true,
              source: source,
              hdrToneMapSkipped: isHdr && !spec.toneMapHdr,
            );
          }
        }
      } on WatermarkVideoException {
        await _deleteQuietly(attemptFile);
        rethrow;
      } catch (_) {
        // A failed, stalled or timed-out attempt moves to the next step.
      }
      await _deleteQuietly(attemptFile);
      final smaller = triedSmallerFrame
          ? null
          : publishVideoSpecAt1080Class(attempt, publishSource);
      final slower = triedLowerRate
          ? null
          : publishVideoSpecAtLowerFrameRate(attempt, publishSource);
      if (smaller != null) {
        triedSmallerFrame = true;
        attempt = smaller;
      } else if (slower != null) {
        triedLowerRate = true;
        attempt = slower;
      } else if (attempt.toneMapHdr && !triedWithoutToneMap) {
        triedWithoutToneMap = true;
        attempt = attempt.copyWith(toneMapHdr: false);
      } else {
        return (encoded: false, source: source, hdrToneMapSkipped: false);
      }
    }
  }

  Future<File> _copyWatermarkAsset(Directory workingDirectory) async {
    final assetData = await assetBundle.load(watermarkAssetPath);
    final watermarkFile = File(
      '${workingDirectory.path}${Platform.pathSeparator}postdee-watermark.png',
    );

    await watermarkFile.writeAsBytes(
      assetData.buffer.asUint8List(
        assetData.offsetInBytes,
        assetData.lengthInBytes,
      ),
      flush: true,
    );

    return watermarkFile;
  }

  /// The earlier MPEG-4 encode, always into an MP4. It never tone-maps: an
  /// HDR source keeps its PQ/HLG pixels but is tagged SDR BT.709, so the
  /// preparer cannot tone-map it later either and it looks washed out. That
  /// is accepted for a last resort after every H.264 attempt failed. AAC
  /// audio is copied; other or unknown audio becomes AAC, which every MP4
  /// can hold.
  List<String> _buildWatermarkArguments({
    required String inputPath,
    required String watermarkPath,
    required String outputPath,
    String? progressPath,
    bool sourceIsHdr = false,
    bool copiesAudio = false,
  }) {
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
      '-i',
      watermarkPath,
      '-filter_complex',
      ('$_watermarkOverlay[0:v][wm]overlay=W-w-32:H-h-32:format=auto'
          '${sourceIsHdr ? ',$publishSdrColorFilter' : ''}[v]'),
      '-map',
      '[v]',
      '-map',
      '0:a?',
      '-c:v',
      'mpeg4',
      '-q:v',
      '4',
      if (sourceIsHdr) ...publishSdrColorArguments,
      if (copiesAudio) ...[
        '-c:a',
        'copy'
      ] else ...[
        '-c:a',
        'aac',
        '-b:a',
        '192k'
      ],
      '-movflags',
      '+faststart',
      outputPath,
    ];
  }

  /// Always `.mp4`: FFmpeg picks the container from the extension, and a
  /// MOV must never be uploaded under an MP4 label.
  String _watermarkedFileName(String fileName) {
    final trimmedFileName = fileName.trim();
    final dotIndex = trimmedFileName.lastIndexOf('.');
    final baseName = dotIndex <= 0
        ? trimmedFileName
        : trimmedFileName.substring(0, dotIndex);
    return '${baseName}_watermarked.mp4';
  }
}
