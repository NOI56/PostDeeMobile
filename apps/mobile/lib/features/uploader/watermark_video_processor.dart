import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'publish_video_plan.dart';
import 'tiktok_video_preparer.dart';

class WatermarkVideoRequest {
  const WatermarkVideoRequest({
    required this.inputFile,
    required this.fileName,
  });

  final File inputFile;
  final String fileName;
}

class WatermarkedVideoResult {
  const WatermarkedVideoResult({
    required this.file,
    required this.fileName,
    required this.sizeBytes,
    this.workingDirectory,
    this.temporaryDirectory,
    this.cleanup,
  });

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
  const WatermarkVideoException(this.message);

  final String message;

  @override
  String toString() => message;
}

const _watermarkOverlay =
    '[1:v]scale=240:-1,format=rgba,colorchannelmixer=aa=0.72[wm];';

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
    this.renderTimeout = const Duration(minutes: 10),
    this.probeTimeout = const Duration(seconds: 30),
    this.cancelTimeout = const Duration(seconds: 5),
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
  final Duration renderTimeout;
  final Duration probeTimeout;
  final Duration cancelTimeout;

  Future<WatermarkedVideoResult> call(WatermarkVideoRequest request) async {
    if (!await request.inputFile.exists()) {
      throw const WatermarkVideoException('ไม่พบไฟล์วิดีโอสำหรับใส่ลายน้ำ');
    }

    final workingDirectory = await _createTemporaryDirectory(
      'postdee-watermark-',
    );
    try {
      final watermarkFile = await _copyWatermarkAsset(workingDirectory);
      final outputFile = File(
        '${workingDirectory.path}${Platform.pathSeparator}${_watermarkedFileName(request.fileName)}',
      );

      final hardwareEncoded = (isAndroid || isIOS) &&
          await _encodeHardwareH264(
            inputFile: request.inputFile,
            watermarkPath: watermarkFile.path,
            outputFile: outputFile,
          );
      if (!hardwareEncoded) {
        final task = await _run(
          _buildWatermarkArguments(
            inputPath: request.inputFile.path,
            watermarkPath: watermarkFile.path,
            outputPath: outputFile.path,
          ),
        );
        if (!await task.result) {
          throw const WatermarkVideoException(
              'ใส่ลายน้ำวิดีโอไม่สำเร็จ กรุณาลองใหม่');
        }
      }

      if (!await outputFile.exists()) {
        throw const WatermarkVideoException('ใส่ลายน้ำแล้วแต่ไม่พบไฟล์ผลลัพธ์');
      }

      return WatermarkedVideoResult(
        file: outputFile,
        fileName: outputFile.uri.pathSegments.last,
        sizeBytes: await outputFile.length(),
        workingDirectory: workingDirectory,
      );
    } catch (_) {
      await _deleteTemporaryDirectory(workingDirectory);
      rethrow;
    }
  }

  /// Waits for one native session, cancelling only that session on timeout.
  Future<T> _await<T>(
      Future<TikTokVideoTask<T>> Function() start, Duration timeout) async {
    final task = await start().timeout(timeout);
    try {
      return await task.result.timeout(timeout);
    } on TimeoutException {
      try {
        await task.cancel().timeout(cancelTimeout);
      } catch (_) {/* Session cancellation is best effort. */}
      rethrow;
    }
  }

  /// True when [outputFile] holds a verified H.264 watermark render. The
  /// attempt writes its own file, so a session that outlives its cancel can
  /// never overwrite the MPEG-4 encode that runs after a failure.
  Future<bool> _encodeHardwareH264({
    required File inputFile,
    required String watermarkPath,
    required File outputFile,
  }) async {
    final attemptFile = File(
        '${outputFile.parent.path}${Platform.pathSeparator}h264-${outputFile.uri.pathSegments.last}');
    try {
      final source = await _await(() => _probe(inputFile.path), probeTimeout);
      if (source == null) return false;
      final width = source.width ~/ 2 * 2;
      final height = source.height ~/ 2 * 2;
      final frameRate = targetFrameRate(
          averageFrameRate: source.averageFrameRate,
          realFrameRate: source.realFrameRate);
      final publishSource =
          source.toPublishVideoSource(sizeBytes: await inputFile.length());
      final copiesAudio = source.hasAudio && source.audioCodec == 'aac';
      final audioBitsPerSecond = !source.hasAudio
          ? 0
          : copiesAudio
              ? (source.audioBitRate ?? publishAudioBitsPerSecond)
              : publishAudioBitsPerSecond;
      final spec = PublishVideoEncodeSpec(
        variant: PublishVideoVariant.main,
        width: width,
        height: height,
        frameRate: frameRate,
        videoBitsPerSecond: targetVideoBitsPerSecond(
          source: publishSource,
          width: width,
          height: height,
          frameRate: frameRate,
          audioBitsPerSecond: audioBitsPerSecond,
          maxFileBytes: uploadMaxBytes,
        ),
        toneMapHdr: publishSource.isHdr,
        maxFileBytes: uploadMaxBytes,
      );
      final scale = width == source.width && height == source.height
          ? ''
          : ',scale=$width:$height';
      final toneMap = spec.toneMapHdr ? ',$publishHdrToneMapFilter' : '';
      final succeeded = await _await(
          () => _run([
                '-y',
                '-i',
                inputFile.path,
                '-i',
                watermarkPath,
                '-filter_complex',
                '[0:v]fps=$frameRate$scale$toneMap[base];'
                    '$_watermarkOverlay'
                    '[base][wm]overlay=W-w-32:H-h-32:format=auto,'
                    'format=yuv420p[v]',
                '-map',
                '[v]',
                '-map',
                '0:a?',
                '-c:v',
                isAndroid ? 'h264_mediacodec' : 'h264_videotoolbox',
                if (isAndroid) ...[
                  // Keep SPS/PPS in packet extradata; MediaCodec cannot
                  // resume after the MP4 global-header flush.
                  '-flags:v', '-global_header',
                  '-bsf:v', 'extract_extradata',
                ],
                '-b:v',
                '${spec.videoBitsPerSecond}',
                '-pix_fmt',
                'yuv420p',
                if (spec.toneMapHdr) ...publishSdrColorArguments,
                '-r',
                '$frameRate',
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
                attemptFile.path,
              ]),
          renderTimeout);
      if (succeeded &&
          await attemptFile.exists() &&
          await attemptFile.length() > 0 &&
          await attemptFile.length() <= spec.maxFileBytes) {
        final output =
            await _await(() => _probeOutput(attemptFile.path), probeTimeout);
        if (output != null &&
            isCompatibleTikTokPreparedVideo(output,
                source: source, spec: spec)) {
          await attemptFile.rename(outputFile.path);
          return true;
        }
      }
    } catch (_) {
      // Fall back to the MPEG-4 encode below.
    }
    try {
      if (await attemptFile.exists()) await attemptFile.delete();
    } catch (_) {/* The working folder is removed with the result. */}
    return false;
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

  List<String> _buildWatermarkArguments({
    required String inputPath,
    required String watermarkPath,
    required String outputPath,
  }) {
    return [
      '-y',
      '-i',
      inputPath,
      '-i',
      watermarkPath,
      '-filter_complex',
      '$_watermarkOverlay[0:v][wm]overlay=W-w-32:H-h-32:format=auto[v]',
      '-map',
      '[v]',
      '-map',
      '0:a?',
      '-c:v',
      'mpeg4',
      '-q:v',
      '4',
      '-c:a',
      'copy',
      '-movflags',
      '+faststart',
      outputPath,
    ];
  }

  String _watermarkedFileName(String fileName) {
    final trimmedFileName = fileName.trim();
    final dotIndex = trimmedFileName.lastIndexOf('.');

    if (dotIndex <= 0) {
      return '${trimmedFileName}_watermarked.mp4';
    }

    final baseName = trimmedFileName.substring(0, dotIndex);
    final extension = trimmedFileName.substring(dotIndex);

    return '${baseName}_watermarked$extension';
  }
}
