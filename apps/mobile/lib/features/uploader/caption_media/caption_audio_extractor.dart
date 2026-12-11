import 'dart:io';
import 'dart:math' as math;

import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new_video/return_code.dart';
import 'package:flutter/foundation.dart';

import '../../../core/media/video_duration_probe.dart';

typedef CaptionAudioFfmpegRunner = Future<bool> Function(
    List<String> arguments);
typedef CaptionAudioStreamProbe = Future<bool?> Function(File source);
typedef CaptionAudioWorkingDirectoryFactory = Future<Directory> Function();

const captionAudioChunkSeconds = 30.0;
const _captionAudioProbeAttempts = 2;
const _defaultCaptionAudioProbeRetryDelay = Duration(milliseconds: 200);

double balancedCaptionAudioChunkSeconds(double durationSeconds) {
  if (!durationSeconds.isFinite || durationSeconds <= 0) {
    throw ArgumentError.value(
      durationSeconds,
      'durationSeconds',
      'must be a positive finite number',
    );
  }

  final chunkCount = math.max(
    1,
    (durationSeconds / captionAudioChunkSeconds).ceil(),
  );
  return durationSeconds / chunkCount;
}

List<double> balancedCaptionAudioSegmentTimes(double durationSeconds) {
  final chunkSeconds = balancedCaptionAudioChunkSeconds(durationSeconds);
  final chunkCount = math.max(
    1,
    (durationSeconds / captionAudioChunkSeconds).ceil(),
  );
  return [
    for (var index = 1; index < chunkCount; index += 1) index * chunkSeconds,
  ];
}

enum CaptionAudioExtractionFailure {
  sourceMissing,
  noAudioStream,
  inspectionFailed,
  ffmpegFailed,
  emptyOutput,
}

class CaptionAudioExtractionException implements Exception {
  const CaptionAudioExtractionException(this.failure);

  final CaptionAudioExtractionFailure failure;

  String get message => switch (failure) {
        CaptionAudioExtractionFailure.sourceMissing => 'ไม่พบไฟล์วิดีโอต้นฉบับ',
        CaptionAudioExtractionFailure.noAudioStream =>
          'วิดีโอนี้ไม่มีเสียงให้ AI วิเคราะห์',
        CaptionAudioExtractionFailure.inspectionFailed =>
          'ตรวจสอบเสียงในวิดีโอไม่สำเร็จ',
        CaptionAudioExtractionFailure.ffmpegFailed =>
          'เตรียมเสียงสำหรับ AI ไม่สำเร็จ',
        CaptionAudioExtractionFailure.emptyOutput =>
          'ไฟล์เสียงที่เตรียมไว้ใช้งานไม่ได้',
      };

  @override
  String toString() => message;
}

class CaptionAudioArtifact {
  CaptionAudioArtifact({
    required this.file,
    required Directory workingDirectory,
  }) : _workingDirectory = workingDirectory;

  final File file;
  final Directory _workingDirectory;
  Future<void>? _cleanupFuture;

  Future<void> cleanup() => _cleanupFuture ??= _cleanupOnce();

  Future<void> _cleanupOnce() async {
    if (_workingDirectory.existsSync()) {
      _workingDirectory.deleteSync(recursive: true);
    }
  }
}

class CaptionAudioChunk {
  const CaptionAudioChunk({
    required this.file,
    required this.startSeconds,
  });

  final File file;
  final double startSeconds;
}

class CaptionAudioChunksArtifact {
  CaptionAudioChunksArtifact({
    required List<CaptionAudioChunk> chunks,
    required Directory workingDirectory,
  })  : chunks = List.unmodifiable(chunks),
        _workingDirectory = workingDirectory;

  final List<CaptionAudioChunk> chunks;
  final Directory _workingDirectory;
  Future<void>? _cleanupFuture;

  Future<void> cleanup() => _cleanupFuture ??= _cleanupOnce();

  Future<void> _cleanupOnce() async {
    if (_workingDirectory.existsSync()) {
      _workingDirectory.deleteSync(recursive: true);
    }
  }
}

class CaptionAudioExtractor {
  CaptionAudioExtractor({
    CaptionAudioFfmpegRunner? runFfmpeg,
    CaptionAudioStreamProbe? hasAudioStream,
    VideoDurationProbe? probeDuration,
    CaptionAudioWorkingDirectoryFactory? createWorkingDirectory,
    Duration probeRetryDelay = _defaultCaptionAudioProbeRetryDelay,
  })  : _runFfmpeg = runFfmpeg ?? _runNativeFfmpeg,
        _hasAudioStream = hasAudioStream ?? _probeNativeAudioStream,
        _probeDuration =
            probeDuration ?? const FfprobeVideoDurationProbe().call,
        _createWorkingDirectory =
            createWorkingDirectory ?? _createSystemWorkingDirectory,
        _probeRetryDelay = probeRetryDelay;

  final CaptionAudioFfmpegRunner _runFfmpeg;
  final CaptionAudioStreamProbe _hasAudioStream;
  final VideoDurationProbe _probeDuration;
  final CaptionAudioWorkingDirectoryFactory _createWorkingDirectory;
  final Duration _probeRetryDelay;

  Future<CaptionAudioArtifact> extract(File source) async {
    if (!await source.exists()) {
      throw const CaptionAudioExtractionException(
        CaptionAudioExtractionFailure.sourceMissing,
      );
    }

    final watch = Stopwatch()..start();
    if (!await _readAudioStreamSafely(source)) {
      throw const CaptionAudioExtractionException(
        CaptionAudioExtractionFailure.noAudioStream,
      );
    }
    final inspectMs = watch.elapsedMilliseconds;

    Directory? workingDirectory;
    try {
      workingDirectory = await _createWorkingDirectory();
      final output = File(
        '${workingDirectory.path}${Platform.pathSeparator}'
        'postdee-ai-edit-audio.m4a',
      );
      final encodeStartMs = watch.elapsedMilliseconds;
      final succeeded = await _runFfmpeg([
        '-y',
        '-i',
        source.path,
        '-vn',
        '-ac',
        '1',
        '-ar',
        '16000',
        '-c:a',
        'aac',
        '-b:a',
        '64k',
        output.path,
      ]);

      if (!succeeded) {
        throw const CaptionAudioExtractionException(
          CaptionAudioExtractionFailure.ffmpegFailed,
        );
      }

      if (!await output.exists() || await output.length() <= 0) {
        throw const CaptionAudioExtractionException(
          CaptionAudioExtractionFailure.emptyOutput,
        );
      }

      final checkStartMs = watch.elapsedMilliseconds;
      if (!await _readAudioStreamSafely(output)) {
        throw const CaptionAudioExtractionException(
          CaptionAudioExtractionFailure.emptyOutput,
        );
      }
      if (!kReleaseMode) {
        // Test builds log where the time went, for the device benchmark.
        debugPrint('PostDee caption sound: inspectMs=$inspectMs '
            'encodeMs=${checkStartMs - encodeStartMs} '
            'checkMs=${watch.elapsedMilliseconds - checkStartMs}');
      }

      return CaptionAudioArtifact(
        file: output,
        workingDirectory: workingDirectory,
      );
    } on CaptionAudioExtractionException {
      await _deleteWorkingDirectoryBestEffort(workingDirectory);
      rethrow;
    } catch (_) {
      await _deleteWorkingDirectoryBestEffort(workingDirectory);
      throw const CaptionAudioExtractionException(
        CaptionAudioExtractionFailure.ffmpegFailed,
      );
    }
  }

  Future<CaptionAudioChunksArtifact> extractChunks(
    File source, {
    double? knownDurationSeconds,
  }) async {
    if (!await source.exists()) {
      throw const CaptionAudioExtractionException(
        CaptionAudioExtractionFailure.sourceMissing,
      );
    }

    if (!await _readAudioStreamSafely(source)) {
      throw const CaptionAudioExtractionException(
        CaptionAudioExtractionFailure.noAudioStream,
      );
    }

    final durationSeconds = _isUsableDuration(knownDurationSeconds)
        ? knownDurationSeconds!
        : await _readDurationSafely(source);
    final chunkSeconds = balancedCaptionAudioChunkSeconds(durationSeconds);
    final segmentTimes = balancedCaptionAudioSegmentTimes(durationSeconds);
    final expectedChunkCount = segmentTimes.length + 1;

    Directory? workingDirectory;
    try {
      workingDirectory = await _createWorkingDirectory();
      final outputPattern = File(
        '${workingDirectory.path}${Platform.pathSeparator}'
        'postdee-ai-edit-audio-%03d.m4a',
      );
      final succeeded = await _runFfmpeg([
        '-y',
        '-i',
        source.path,
        '-map',
        '0:a:0',
        '-vn',
        '-ac',
        '1',
        '-ar',
        '16000',
        '-c:a',
        'aac',
        '-b:a',
        '64k',
        '-f',
        'segment',
        if (segmentTimes.isEmpty) ...[
          '-segment_time',
          (durationSeconds + 1).toStringAsFixed(3),
        ] else ...[
          '-segment_times',
          segmentTimes.map((seconds) => seconds.toStringAsFixed(3)).join(','),
        ],
        '-reset_timestamps',
        '1',
        outputPattern.path,
      ]);

      if (!succeeded) {
        throw const CaptionAudioExtractionException(
          CaptionAudioExtractionFailure.ffmpegFailed,
        );
      }

      final files = await workingDirectory
          .list()
          .where((entry) =>
              entry is File && entry.path.toLowerCase().endsWith('.m4a'))
          .cast<File>()
          .toList()
        ..sort((left, right) => left.path.compareTo(right.path));
      if (files.length != expectedChunkCount) {
        throw const CaptionAudioExtractionException(
          CaptionAudioExtractionFailure.emptyOutput,
        );
      }

      for (final file in files) {
        if (await file.length() <= 0 || !await _readAudioStreamSafely(file)) {
          throw const CaptionAudioExtractionException(
            CaptionAudioExtractionFailure.emptyOutput,
          );
        }
      }

      return CaptionAudioChunksArtifact(
        chunks: [
          for (var index = 0; index < files.length; index += 1)
            CaptionAudioChunk(
              file: files[index],
              startSeconds: index * chunkSeconds,
            ),
        ],
        workingDirectory: workingDirectory,
      );
    } on CaptionAudioExtractionException {
      await _deleteWorkingDirectoryBestEffort(workingDirectory);
      rethrow;
    } catch (_) {
      await _deleteWorkingDirectoryBestEffort(workingDirectory);
      throw const CaptionAudioExtractionException(
        CaptionAudioExtractionFailure.ffmpegFailed,
      );
    }
  }

  Future<bool> _readAudioStreamSafely(File source) async {
    for (var attempt = 1; attempt <= _captionAudioProbeAttempts; attempt += 1) {
      try {
        final hasAudioStream = await _hasAudioStream(source);
        if (hasAudioStream != null) {
          return hasAudioStream;
        }
      } catch (_) {
        // A native FFprobe session can fail briefly after file selection.
      }
      if (attempt < _captionAudioProbeAttempts) {
        await _waitBeforeProbeRetry();
      }
    }
    throw const CaptionAudioExtractionException(
      CaptionAudioExtractionFailure.inspectionFailed,
    );
  }

  Future<double> _readDurationSafely(File source) async {
    for (var attempt = 1; attempt <= _captionAudioProbeAttempts; attempt += 1) {
      try {
        final durationSeconds = await _probeDuration(source);
        if (_isUsableDuration(durationSeconds)) {
          return durationSeconds!;
        }
      } catch (_) {
        // A native FFprobe session can fail briefly after file selection.
      }
      if (attempt < _captionAudioProbeAttempts) {
        await _waitBeforeProbeRetry();
      }
    }
    throw const CaptionAudioExtractionException(
      CaptionAudioExtractionFailure.inspectionFailed,
    );
  }

  Future<void> _waitBeforeProbeRetry() async {
    if (_probeRetryDelay != Duration.zero) {
      await Future<void>.delayed(_probeRetryDelay);
    }
  }
}

Future<bool> _runNativeFfmpeg(List<String> arguments) async {
  final session = await FFmpegKit.executeWithArguments(arguments);
  return ReturnCode.isSuccess(await session.getReturnCode());
}

Future<bool?> _probeNativeAudioStream(File source) async {
  final session = await FFprobeKit.getMediaInformation(source.path);
  final mediaInformation = session.getMediaInformation();
  if (mediaInformation == null) {
    return null;
  }

  return mediaInformation.getStreams().any(
        (stream) => stream.getType() == 'audio',
      );
}

Future<Directory> _createSystemWorkingDirectory() =>
    Directory.systemTemp.createTemp('postdee-ai-edit-audio-');

bool _isUsableDuration(double? durationSeconds) =>
    durationSeconds != null && durationSeconds.isFinite && durationSeconds > 0;

Future<void> _deleteWorkingDirectoryBestEffort(Directory? directory) async {
  if (directory == null) {
    return;
  }

  try {
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  } catch (_) {
    // The caller still receives the original safe extraction error.
  }
}
