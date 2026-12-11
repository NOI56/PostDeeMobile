import 'dart:io';
import 'dart:math' as math;

import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_video/return_code.dart';
import 'package:flutter/foundation.dart';

import '../../../core/media/video_duration_probe.dart';
import 'caption_audio_copy.dart';
import 'caption_media_limits.dart';
import 'caption_source_windows.dart';

typedef CaptionAudioFfmpegRunner = Future<bool> Function(List<String> arguments);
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
  /// [inspectAudio] reads the clip's sound once, both to check there is any
  /// and to decide whether [extract] can copy it as it is (see
  /// [captionAudioCanCopy]). A test that passes only [hasAudioStream] always
  /// gets the encoded file.
  CaptionAudioExtractor({
    CaptionAudioFfmpegRunner? runFfmpeg,
    CaptionAudioStreamProbe? hasAudioStream,
    CaptionAudioInspector? inspectAudio,
    VideoDurationProbe? probeDuration,
    CaptionAudioWorkingDirectoryFactory? createWorkingDirectory,
    Duration probeRetryDelay = _defaultCaptionAudioProbeRetryDelay,
  })  : _runFfmpeg = runFfmpeg ?? _runNativeFfmpeg,
        _inspectAudio = inspectAudio ??
            (hasAudioStream == null
                ? inspectCaptionAudio
                : _inspectionFromStreamProbe(hasAudioStream)),
        _probeDuration =
            probeDuration ?? const FfprobeVideoDurationProbe().call,
        _createWorkingDirectory =
            createWorkingDirectory ?? _createSystemWorkingDirectory,
        _probeRetryDelay = probeRetryDelay;

  final CaptionAudioFfmpegRunner _runFfmpeg;
  final CaptionAudioInspector _inspectAudio;
  final VideoDurationProbe _probeDuration;
  final CaptionAudioWorkingDirectoryFactory _createWorkingDirectory;
  final Duration _probeRetryDelay;

  /// The clip's sound for an AI caption: its first
  /// [aiCaptionMaxSourceSeconds], or with [windows] those stretches of it
  /// one after the other (a split set, see `caption_source_windows.dart`).
  Future<CaptionAudioArtifact> extract(File source,
      {CaptionSourceWindows? windows}) async {
    if (!await source.exists()) {
      throw const CaptionAudioExtractionException(
        CaptionAudioExtractionFailure.sourceMissing,
      );
    }

    final watch = Stopwatch()..start();
    final inspection = await _inspectSafely(source);
    if (!inspection.hasAudio) {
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
      final sent = inspection.source;
      final copied = captionAudioCanCopy(
              windows == null ? sent : sent?.lasting(windows.totalSeconds)) &&
          await _copyAudio(source, output, windows);
      final succeeded = copied || await _runFfmpeg([
        '-y',
        if (windows == null) ...[
          '-i',
          source.path,
          '-vn',
        ] else
          ...captionWindowsSoundInputs(source.path, windows),
        '-ac',
        '1',
        '-ar',
        '16000',
        '-c:a',
        'aac',
        '-b:a',
        '64k',
        '-t',
        windows == null
            ? '$aiCaptionMaxSourceSeconds'
            : captionWindowTime(windows.totalSeconds),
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
      if (!copied && !(await _inspectSafely(output)).hasAudio) {
        throw const CaptionAudioExtractionException(
          CaptionAudioExtractionFailure.emptyOutput,
        );
      }
      if (!kReleaseMode) {
        // Test builds log where the time went, for the device benchmark.
        debugPrint('PostDee caption sound: copied=$copied '
            'windows=${windows?.windows.length ?? 0} '
            'inspectMs=$inspectMs '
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

    if (!(await _inspectSafely(source)).hasAudio) {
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
        if (await file.length() <= 0 ||
            !(await _inspectSafely(file)).hasAudio) {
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

  /// Copies the first sound track as it is; false (and no file left) when
  /// the copy fails or holds no sound, so the caller encodes instead.
  ///
  /// With [windows] the track is copied whole (up to the last window) and
  /// then cut into the windows: cutting the clip itself would start each
  /// window's sound at the picture's keyframe before it, adding sound the
  /// AI should not hear.
  Future<bool> _copyAudio(File source, File output,
      [CaptionSourceWindows? windows]) async {
    final folder = output.parent.path;
    final separator = Platform.pathSeparator;
    final whole = File('$folder${separator}postdee-ai-edit-audio-whole.m4a');
    final list = File('$folder${separator}postdee-ai-edit-audio.ffconcat');
    try {
      final copied = windows == null
          ? await _runFfmpeg([
              '-y',
              '-i',
              source.path,
              '-map',
              '0:a:0',
              '-c:a',
              'copy',
              '-t',
              '$aiCaptionMaxSourceSeconds',
              output.path,
            ])
          : await _runFfmpeg([
                '-y',
                '-t',
                captionWindowTime(windows.lastSourceSecond),
                '-i',
                source.path,
                '-map',
                '0:a:0',
                '-c:a',
                'copy',
                whole.path,
              ]) &&
              await _writeConcatList(list, whole, windows) &&
              await _runFfmpeg([
                '-y',
                '-f',
                'concat',
                '-safe',
                '0',
                '-i',
                list.path,
                '-map',
                '0:a:0',
                '-c:a',
                'copy',
                '-t',
                captionWindowTime(windows.totalSeconds),
                output.path,
              ]);
      if (copied &&
          await output.exists() &&
          await output.length() > 0 &&
          (await _inspectAudio(output))?.hasAudio == true) {
        return true;
      }
    } catch (_) {
      // Encoding below still makes the file.
    } finally {
      for (final file in [whole, list]) {
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {}
      }
    }
    try {
      if (await output.exists()) await output.delete();
    } catch (_) {}
    return false;
  }

  Future<bool> _writeConcatList(
      File list, File media, CaptionSourceWindows windows) async {
    await list.writeAsString(captionWindowsConcatList(media.path, windows),
        flush: true);
    return true;
  }

  Future<CaptionAudioInspection> _inspectSafely(File source) async {
    for (var attempt = 1; attempt <= _captionAudioProbeAttempts; attempt += 1) {
      try {
        final inspection = await _inspectAudio(source);
        if (inspection != null) {
          return inspection;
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

CaptionAudioInspector _inspectionFromStreamProbe(
        CaptionAudioStreamProbe hasAudioStream) =>
    (source) async {
      final hasAudio = await hasAudioStream(source);
      return hasAudio == null
          ? null
          : CaptionAudioInspection(hasAudio: hasAudio);
    };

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
