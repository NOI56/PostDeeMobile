import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit_config.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffprobe_session.dart';
import 'package:ffmpeg_kit_flutter_new_video/log_redirection_strategy.dart';
import 'package:flutter/foundation.dart';
import 'package:ffmpeg_kit_flutter_new_video/return_code.dart';

import 'caption_audio_copy.dart';
import 'caption_media_limits.dart';
import 'caption_source_windows.dart';

typedef CaptionVisualProxyFfmpegRunner = Future<bool> Function(
  List<String> arguments,
);

/// Starts one FFmpeg job that can be stopped before it finishes.
typedef CaptionVisualProxyFfmpegStarter = Future<CaptionVisualProxyFfmpegJob>
    Function(List<String> arguments);

/// Reads the largest gap between keyframes near the start of the clip and the
/// clip's duration without decoding it, or null when it cannot tell the gap.
typedef CaptionVisualProxyKeyframeProbe = Future<CaptionPreviewKeyframes?>
    Function(File source);

/// What the keyframe probe read from a clip.
class CaptionPreviewKeyframes {
  const CaptionPreviewKeyframes(
      {required this.largestGapSeconds, this.durationSeconds});

  final double largestGapSeconds;
  final double? durationSeconds;
}

/// One running FFmpeg job: its result and a way to stop it early.
class CaptionVisualProxyFfmpegJob {
  const CaptionVisualProxyFfmpegJob({required this.result, required this.cancel});

  final Future<bool> result;
  final Future<void> Function() cancel;
}

/// Stops a preview that is no longer wanted. Once cancelled, [extract] stops
/// its FFmpeg job, deletes what it made and throws
/// [CaptionVisualProxyFailure.cancelled].
class CaptionVisualProxyCancellation {
  final Completer<void> _cancelled = Completer<void>();

  bool get isCancelled => _cancelled.isCompleted;

  Future<void> get whenCancelled => _cancelled.future;

  void cancel() {
    if (!_cancelled.isCompleted) _cancelled.complete();
  }
}

/// The caption preview decodes only keyframes when they are at most this far
/// apart. Phone cameras write one about every second; decoding only those
/// still gives the 1 frame per second the AI watches, without decoding every
/// frame in software (about 25 frames per second on a POCO M6 Pro).
const captionPreviewMaxKeyframeGapSeconds = 1.2;

/// A long clip also decodes only keyframes when they are at most this far
/// apart and still give the AI [captionPreviewLongClipMinKeyframes] pictures.
/// A 4:00 clip with a keyframe every 2 s took about 68 s to decode in full on
/// a POCO M6 Pro (2026-12-04), most of the 90 s caption limit.
const captionPreviewLongClipMaxKeyframeGapSeconds = 10.0;

/// The fewest keyframes a long clip needs for the keyframes-only decode.
const captionPreviewLongClipMinKeyframes = 20;

/// Whether the caption preview can decode only keyframes: always when they
/// are close together, and on a long clip when its keyframes alone still give
/// enough pictures. Anything unknown keeps the full decode.
bool captionPreviewDecodesKeyframesOnly(CaptionPreviewKeyframes? keyframes) {
  if (keyframes == null) return false;
  final gap = keyframes.largestGapSeconds;
  if (!gap.isFinite || gap < 0) return false;
  if (gap <= captionPreviewMaxKeyframeGapSeconds) return true;
  final duration = keyframes.durationSeconds;
  return gap <= captionPreviewLongClipMaxKeyframeGapSeconds &&
      duration != null &&
      duration.isFinite &&
      duration > 0 &&
      duration / gap >= captionPreviewLongClipMinKeyframes;
}

/// How much of the clip the keyframe probe reads (packets only, no decoding).
const captionPreviewKeyframeProbeSeconds = 20;

enum CaptionVisualProxyFailure {
  sourceMissing,
  ffmpegFailed,
  emptyOutput,
  cancelled,
}

class CaptionVisualProxyException implements Exception {
  const CaptionVisualProxyException(this.failure);

  final CaptionVisualProxyFailure failure;

  @override
  String toString() => switch (failure) {
        CaptionVisualProxyFailure.sourceMissing =>
          'ไม่พบวิดีโอต้นฉบับสำหรับวิเคราะห์ภาพ',
        CaptionVisualProxyFailure.ffmpegFailed =>
          'สร้างวิดีโอตัวอย่างสำหรับวิเคราะห์ภาพไม่สำเร็จ',
        CaptionVisualProxyFailure.emptyOutput =>
          'วิดีโอตัวอย่างสำหรับวิเคราะห์ภาพใช้งานไม่ได้',
        CaptionVisualProxyFailure.cancelled =>
          'ยกเลิกการสร้างวิดีโอตัวอย่างแล้ว',
      };
}

class CaptionVisualProxyArtifact {
  CaptionVisualProxyArtifact({
    required this.file,
    required this.workingDirectory,
  });

  final File file;
  final Directory workingDirectory;
  Future<void>? _cleanupFuture;

  Future<void> cleanup() => _cleanupFuture ??= _cleanupOnce();

  Future<void> _cleanupOnce() async {
    if (workingDirectory.existsSync()) {
      workingDirectory.deleteSync(recursive: true);
    }
  }
}

class CaptionVisualProxyExtractor {
  CaptionVisualProxyExtractor({
    CaptionVisualProxyFfmpegRunner? runFfmpeg,
    CaptionVisualProxyFfmpegStarter? startFfmpeg,
    Future<Directory> Function()? createWorkingDirectory,
  })  : _startFfmpeg = _resolveStarter(startFfmpeg, runFfmpeg),
        _createWorkingDirectory = createWorkingDirectory ??
            (() => Directory.systemTemp.createTemp('postdee-visual-proxy-')),
        _probeKeyframeGap = null,
        _inspectAudio = null,
        _maxSeconds = null,
        _maxBytes = null,
        _videoFilter = 'fps=1,scale=360:-2',
        _audioBitrate = '32k';

  /// The preview the Smart AI caption mode watches: 1 frame per second with
  /// the short side at 480 px, and mono audio at the caption M4A quality
  /// (16 kHz, 64 kbps) so Smart never hears worse than Standard.
  ///
  /// It decodes only keyframes when they are close together (see
  /// [captionPreviewMaxKeyframeGapSeconds]), or when the clip is long enough
  /// that its keyframes alone still give the AI enough pictures (see
  /// [captionPreviewLongClipMinKeyframes]); otherwise every frame. With
  /// sparse keyframes `fps=1` repeats the last picture until the next one.
  ///
  /// A clip whose own sound is small AAC keeps it as it is instead (see
  /// [captionAudioCanCopy] and [captionPreviewAudioCopyBudget]): encoding
  /// the sound took most of the preview's time on slow phones (2026-12-12).
  ///
  /// The preview stops after [aiCaptionMaxSourceSeconds], or sooner once the
  /// file reaches [aiCaptionPreviewMaxBytes] (FFmpeg's `-fs`), so a very busy
  /// clip shows the AI a little less than 10 minutes instead of failing
  /// (2026-12-15).
  CaptionVisualProxyExtractor.captionPreview({
    CaptionVisualProxyFfmpegRunner? runFfmpeg,
    CaptionVisualProxyFfmpegStarter? startFfmpeg,
    CaptionVisualProxyKeyframeProbe? probeKeyframeGap,
    CaptionAudioInspector? inspectAudio,
    Future<Directory> Function()? createWorkingDirectory,
  })  : _startFfmpeg = _resolveStarter(startFfmpeg, runFfmpeg),
        _createWorkingDirectory = createWorkingDirectory ??
            (() => Directory.systemTemp.createTemp('postdee-caption-preview-')),
        // A test that fakes FFmpeg never reaches the native probe either.
        _probeKeyframeGap = probeKeyframeGap ??
            (runFfmpeg == null && startFfmpeg == null
                ? _nativeKeyframeProbe
                : null),
        _inspectAudio = inspectAudio ??
            (runFfmpeg == null && startFfmpeg == null
                ? inspectCaptionAudio
                : null),
        _maxSeconds = aiCaptionMaxSourceSeconds,
        _maxBytes = aiCaptionPreviewMaxBytes,
        _videoFilter =
            'fps=1,scale=480:480:force_original_aspect_ratio=increase:force_divisible_by=2',
        _audioBitrate = '64k';

  final CaptionVisualProxyFfmpegStarter _startFfmpeg;
  final Future<Directory> Function() _createWorkingDirectory;
  final CaptionVisualProxyKeyframeProbe? _probeKeyframeGap;
  final CaptionAudioInspector? _inspectAudio;
  final int? _maxSeconds;

  /// Where FFmpeg stops writing the preview (`-fs`), on the whole-clip
  /// caption preview only.
  final int? _maxBytes;
  final String _videoFilter;
  final String _audioBitrate;

  static CaptionVisualProxyFfmpegStarter _resolveStarter(
    CaptionVisualProxyFfmpegStarter? startFfmpeg,
    CaptionVisualProxyFfmpegRunner? runFfmpeg,
  ) {
    if (startFfmpeg != null) return startFfmpeg;
    if (runFfmpeg != null) {
      return (arguments) async => CaptionVisualProxyFfmpegJob(
          result: runFfmpeg(arguments), cancel: () async {});
    }
    return _startNativeFfmpeg;
  }

  /// The preview of [source]; with [windows], of those stretches of it one
  /// after the other (a split set, see `caption_source_windows.dart`), with
  /// [windowsSound] (already cut to the same windows) as its sound, or none.
  Future<CaptionVisualProxyArtifact> extract(
    File source, {
    CaptionVisualProxyCancellation? cancellation,
    CaptionSourceWindows? windows,
    File? windowsSound,
  }) async {
    if (!await source.exists()) {
      throw const CaptionVisualProxyException(
        CaptionVisualProxyFailure.sourceMissing,
      );
    }

    Directory? workingDirectory;
    try {
      _throwIfCancelled(cancellation);
      workingDirectory = await _createWorkingDirectory();
      final output = File(
        '${workingDirectory.path}${Platform.pathSeparator}'
        'postdee-ai-edit-visual-proxy.mp4',
      );
      if (windows != null) {
        await _extractWindows(source, windows, windowsSound, output,
            workingDirectory, cancellation);
        return CaptionVisualProxyArtifact(
          file: output,
          workingDirectory: workingDirectory,
        );
      }
      final watch = Stopwatch()..start();
      // One read after the other, as a precaution: FFmpegKit's FFprobe
      // keeps some settings in shared memory between reads.
      final keyframesOnly = await _canDecodeKeyframesOnly(source);
      final copyAudio = await _canCopyAudio(source);
      final probeMs = watch.elapsedMilliseconds;
      _throwIfCancelled(cancellation);
      var failure = await _encode(
          _arguments(source, output,
              keyframesOnly: keyframesOnly, copyAudio: copyAudio),
          output,
          cancellation);
      if (failure != null && (keyframesOnly || copyAudio)) {
        // An unusual clip that fails with keyframes only or its own sound
        // still gets the full decode and encoded sound it always had.
        if (await output.exists()) await output.delete();
        failure = await _encode(
            _arguments(source, output, keyframesOnly: false, copyAudio: false),
            output,
            cancellation);
      }
      _logPreview(failure == null, keyframesOnly, copyAudio, probeMs, watch);
      if (failure != null) throw CaptionVisualProxyException(failure);

      return CaptionVisualProxyArtifact(
        file: output,
        workingDirectory: workingDirectory,
      );
    } on CaptionVisualProxyException {
      await _cleanupBestEffort(workingDirectory);
      rethrow;
    } catch (_) {
      await _cleanupBestEffort(workingDirectory);
      _throwIfCancelled(cancellation);
      throw const CaptionVisualProxyException(
        CaptionVisualProxyFailure.ffmpegFailed,
      );
    }
  }

  Future<void> _extractWindows(
      File source,
      CaptionSourceWindows windows,
      File? sound,
      File output,
      Directory workingDirectory,
      CaptionVisualProxyCancellation? cancellation) async {
    final watch = Stopwatch()..start();
    // A window starts decoding at the keyframe before it, so only keyframes
    // close together keep each window's pictures inside it.
    final keyframesOnly = await _canDecodeKeyframesOnly(source, windows: true);
    // The sound was made under the Standard budget (up to 12 MiB); beside the
    // pictures of a long set it would pass the AI media limit, so a sound
    // file over the preview's copy budget is encoded here instead
    // (2026-12-15). Unlike the whole-clip preview this one has no `-fs`
    // stop: each part is described by its place on the joined media, so a
    // cut-off file would leave the later parts unseen.
    final copySound = sound != null &&
        await sound.length() <=
            captionPreviewAudioCopyBudget(windows.totalSeconds);
    final probeMs = watch.elapsedMilliseconds;
    final list = File('${workingDirectory.path}${Platform.pathSeparator}'
        'postdee-ai-edit-visual-proxy.ffconcat');
    await list.writeAsString(captionWindowsConcatList(source.path, windows),
        flush: true);
    _throwIfCancelled(cancellation);
    List<String> arguments(bool keyframesOnly) => [
          '-y',
          if (keyframesOnly) ...['-skip_frame:v', 'nokey'],
          '-f',
          'concat',
          '-safe',
          '0',
          '-i',
          list.path,
          if (sound != null) ...['-i', sound.path],
          '-map',
          '0:v:0',
          if (sound != null) ...['-map', '1:a:0'],
          '-vf',
          _videoFilter,
          '-c:v',
          'mpeg4',
          '-q:v',
          '5',
          '-pix_fmt',
          'yuv420p',
          if (sound == null)
            '-an'
          else if (copySound) ...[
            '-c:a',
            'copy',
          ] else
            ..._encodedSoundArguments,
          '-t',
          captionWindowTime(windows.totalSeconds),
          '-movflags',
          '+faststart',
          output.path,
        ];
    var failure = await _encode(arguments(keyframesOnly), output, cancellation);
    if (failure != null && keyframesOnly) {
      if (await output.exists()) await output.delete();
      failure = await _encode(arguments(false), output, cancellation);
    }
    _logPreview(failure == null, keyframesOnly, copySound, probeMs, watch,
        windows: windows.windows.length);
    if (failure != null) throw CaptionVisualProxyException(failure);
  }

  /// Test builds log how each preview was made, for the device benchmark.
  void _logPreview(bool ok, bool keyframesOnly, bool copyAudio, int probeMs,
      Stopwatch watch,
      {int windows = 0}) {
    if (kReleaseMode) return;
    debugPrint('PostDee caption preview: ok=$ok '
        'keyframesOnly=$keyframesOnly copyAudio=$copyAudio windows=$windows '
        'probeMs=$probeMs totalMs=${watch.elapsedMilliseconds}');
  }

  /// With [windows] only the close-keyframe rule counts: the long-clip rule
  /// relies on many seconds of clip, and a window may be a few seconds.
  Future<bool> _canDecodeKeyframesOnly(File source,
      {bool windows = false}) async {
    final probe = _probeKeyframeGap;
    if (probe == null) return false;
    try {
      final keyframes = await probe(source);
      if (windows) {
        return keyframes != null &&
            captionPreviewDecodesKeyframesOnly(CaptionPreviewKeyframes(
                largestGapSeconds: keyframes.largestGapSeconds));
      }
      final maxSeconds = _maxSeconds;
      // A preview that stops early only needs pictures up to there.
      return captionPreviewDecodesKeyframesOnly(
          keyframes == null || maxSeconds == null
              ? keyframes
              : CaptionPreviewKeyframes(
                  largestGapSeconds: keyframes.largestGapSeconds,
                  durationSeconds: keyframes.durationSeconds == null
                      ? null
                      : math.min(
                          keyframes.durationSeconds!, maxSeconds.toDouble())));
    } catch (_) {
      return false;
    }
  }

  /// Whether the clip's own sound fits beside the pictures of its look (see
  /// [captionPreviewAudioCopyBudget]); an unknown length is never copied.
  Future<bool> _canCopyAudio(File source) async {
    final inspect = _inspectAudio;
    if (inspect == null) return false;
    try {
      final inspection = await inspect(source);
      if (inspection == null || !inspection.hasAudio) return false;
      final look = aiCaptionSourceSeconds(inspection.source?.durationSeconds);
      return look != null &&
          captionAudioCanCopy(inspection.source,
              maxBytes: captionPreviewAudioCopyBudget(look));
    } catch (_) {
      return false;
    }
  }

  /// The sound encoded inside the preview: mono, 16 kHz AAC.
  List<String> get _encodedSoundArguments => [
        '-ac',
        '1',
        '-ar',
        '16000',
        '-c:a',
        'aac',
        '-b:a',
        _audioBitrate,
      ];

  List<String> _arguments(File source, File output,
          {required bool keyframesOnly, required bool copyAudio}) =>
      [
        '-y',
        // A decoder option, so it must come before the input it applies to.
        // The `:v` keeps it off the audio decoder.
        if (keyframesOnly) ...['-skip_frame:v', 'nokey'],
        '-i',
        source.path,
        // The copied track is the one the copy check read.
        if (copyAudio) ...['-map', '0:v:0', '-map', '0:a:0'],
        '-vf',
        _videoFilter,
        '-c:v',
        'mpeg4',
        '-q:v',
        '5',
        '-pix_fmt',
        'yuv420p',
        if (copyAudio) ...[
          '-c:a',
          'copy',
        ] else
          ..._encodedSoundArguments,
        if (_maxSeconds case final seconds?) ...['-t', '$seconds'],
        // An output option: FFmpeg stops writing at this size and still
        // finishes a playable file (with `+faststart`), a little over it.
        if (_maxBytes case final bytes?) ...['-fs', '$bytes'],
        '-movflags',
        '+faststart',
        output.path,
      ];

  /// Null when FFmpeg succeeded and left a non-empty file.
  Future<CaptionVisualProxyFailure?> _encode(List<String> arguments,
      File output, CaptionVisualProxyCancellation? cancellation) async {
    final job = await _startFfmpeg(arguments);
    if (cancellation != null) {
      unawaited(cancellation.whenCancelled
          .then((_) => job.cancel())
          .catchError((Object _) {}));
    }
    final succeeded = await job.result;
    _throwIfCancelled(cancellation);
    if (!succeeded) return CaptionVisualProxyFailure.ffmpegFailed;
    if (!await output.exists() || await output.length() <= 0) {
      return CaptionVisualProxyFailure.emptyOutput;
    }
    return null;
  }
}

void _throwIfCancelled(CaptionVisualProxyCancellation? cancellation) {
  if (cancellation?.isCancelled == true) {
    throw const CaptionVisualProxyException(CaptionVisualProxyFailure.cancelled);
  }
}

/// The largest keyframe gap in an ffprobe packet listing
/// (`-show_entries packet=pts_time,flags -of json=c=1`), counting the stretch
/// before the first keyframe and after the last one. Null when the listing
/// has no keyframe. A `format` object has no `pts_time`, so it is skipped.
@visibleForTesting
@visibleForTesting
double? largestKeyframeGapSeconds(String probeOutput) {
  final packetPattern = RegExp(r'\{[^{}]*\}');
  final timePattern = RegExp(r'"pts_time"\s*:\s*"([^"]*)"');
  final flagsPattern = RegExp(r'"flags"\s*:\s*"([^"]*)"');
  final times = <double>[];
  final keyframes = <double>[];
  for (final packet in packetPattern.allMatches(probeOutput)) {
    final text = packet.group(0)!;
    final time = double.tryParse(timePattern.firstMatch(text)?.group(1) ?? '');
    if (time == null || !time.isFinite) continue;
    times.add(time);
    if ((flagsPattern.firstMatch(text)?.group(1) ?? '').contains('K')) {
      keyframes.add(time);
    }
  }
  return _largestGap(times, keyframes);
}

/// The largest gap between [keyframes], counting the stretch from the first
/// of [times] to the first keyframe and from the last keyframe to the last
/// of [times]. Null with no keyframe.
double? _largestGap(List<double> times, List<double> keyframes) {
  if (keyframes.isEmpty || times.isEmpty) return null;
  final first = times.reduce(math.min);
  final last = times.reduce(math.max);
  final sorted = [...keyframes]..sort();
  var gap = math.max(sorted.first - first, last - sorted.last);
  for (var index = 1; index < sorted.length; index++) {
    gap = math.max(gap, sorted[index] - sorted[index - 1]);
  }
  return gap;
}

/// The clip duration in the probe's `format` object
/// (`-show_entries packet=pts_time,flags:format=duration -of json=c=1`).
/// Null when it is missing, not a number or not positive.
@visibleForTesting
@visibleForTesting
double? captionProbeDurationSeconds(String probeOutput) {
  final match =
      RegExp(r'"duration"\s*:\s*"([^"]*)"').firstMatch(probeOutput);
  final duration = double.tryParse(match?.group(1) ?? '');
  if (duration == null || !duration.isFinite || duration <= 0) return null;
  return duration;
}

/// How long the keyframe probe may take before the preview decodes every
/// frame instead. Raised from 5 s (2026-12-12): Test Lab saw slow phones
/// (Galaxy A06, Galaxy A10) reach 5 s and then decode in full for 10 to 17 s
/// longer than keyframes only would have taken.
const _keyframeProbeTimeLimit = Duration(seconds: 8);
const _keyframeProbeMaxOutputLength = 1048576;

/// FFprobe arguments for the keyframe probe: one short CSV line per packet
/// (`time,flags`, then the clip duration). FFmpegKit passes every piece of
/// printed output to the app one at a time, which made the earlier JSON
/// listing take 2 to 5 s on phones (Test Lab, 2026-12-12); CSV prints far
/// fewer pieces. (Writing the listing to a file with `-o` was faster still,
/// but FFmpegKit's FFprobe kept that file setting for later reads, and clip
/// split and post-file checks failed on every phone tested.)
@visibleForTesting
List<String> captionKeyframeProbeArguments(String sourcePath) => [
      '-v',
      'error',
      '-select_streams',
      'v:0',
      '-show_entries',
      'packet=pts_time,flags:format=duration',
      '-read_intervals',
      '%+$captionPreviewKeyframeProbeSeconds',
      '-of',
      'csv=p=0',
      '-i',
      sourcePath,
    ];

/// The keyframe probe the Smart preview runs by default (for the device
/// benchmark, which times it on its own).
Future<CaptionPreviewKeyframes?> probeCaptionPreviewKeyframes(File source) =>
    _nativeKeyframeProbe(source);

Future<CaptionPreviewKeyframes?> _nativeKeyframeProbe(File source) async {
  // The listing is read from the session, so printing it to the device log
  // as well is only extra work.
  final session = await FFprobeSession.create(
      captionKeyframeProbeArguments(source.path),
      null,
      null,
      LogRedirectionStrategy.neverPrintLogs);
  final id = session.getSessionId();
  Future<CaptionPreviewKeyframes?> read() async {
    await FFmpegKitConfig.ffprobeExecute(session);
    if (!ReturnCode.isSuccess(await session.getReturnCode())) return null;
    final output = await session.getOutput();
    if (output == null || output.length > _keyframeProbeMaxOutputLength) {
      return null;
    }
    return parseCaptionKeyframeListing(output);
  }

  return read().timeout(_keyframeProbeTimeLimit, onTimeout: () {
    if (id != null) unawaited(FFmpegKit.cancel(id).catchError((Object _) {}));
    return null;
  });
}

/// Reads the CSV keyframe listing of [captionKeyframeProbeArguments]: lines
/// of `time,flags` (a `K` in the flags marks a keyframe) and one line with
/// the clip duration. Null when it holds no keyframe.
@visibleForTesting
CaptionPreviewKeyframes? parseCaptionKeyframeListing(String listing) {
  final times = <double>[];
  final keyframes = <double>[];
  double? duration;
  for (final raw in listing.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final fields = line.split(',');
    if (fields.length == 1) {
      final value = double.tryParse(fields.single);
      if (value != null && value.isFinite && value > 0) duration = value;
      continue;
    }
    final time = double.tryParse(fields[0]);
    if (time == null || !time.isFinite) continue;
    times.add(time);
    if (fields[1].contains('K')) keyframes.add(time);
  }
  final gap = _largestGap(times, keyframes);
  if (gap == null) return null;
  return CaptionPreviewKeyframes(
      largestGapSeconds: gap, durationSeconds: duration);
}

Future<CaptionVisualProxyFfmpegJob> _startNativeFfmpeg(
    List<String> arguments) async {
  final session = await FFmpegSession.create(arguments);
  final id = session.getSessionId();
  if (id == null) throw StateError('Missing visual proxy FFmpeg session');
  // Await this session's own completion, as clip split does, so it can be
  // cancelled by id while it runs.
  final result = () async {
    await FFmpegKitConfig.ffmpegExecute(session);
    return _readNativeResult(session);
  }();
  return CaptionVisualProxyFfmpegJob(
      result: result, cancel: () => FFmpegKit.cancel(id));
}

Future<bool> _readNativeResult(FFmpegSession session) async {
  final ReturnCode? returnCode;
  try {
    returnCode = await session.getReturnCode();
  } catch (error) {
    // FFmpegKit had already dropped this job from its history (see
    // keepRunningFfmpegJobsFindable), so its result cannot be read.
    debugPrint('PostDee visual proxy FFmpeg result unreadable: $error');
    return false;
  }
  if (ReturnCode.isSuccess(returnCode)) return true;
  if (ReturnCode.isCancel(returnCode)) return false;
  // FFmpegKit writes nothing to the device log by itself, which left a
  // real-phone failure of the Smart preview (2026-11-27) without a cause.
  // The tail of its own log names the failing step; it holds no clip content.
  try {
    final logs = await session.getAllLogsAsString() ?? '';
    final tail = logs.length > 1500 ? logs.substring(logs.length - 1500) : logs;
    debugPrint('PostDee visual proxy FFmpeg failed '
        '(code ${returnCode?.getValue()}): $tail');
  } catch (_) {}
  return false;
}

Future<void> _cleanupBestEffort(Directory? directory) async {
  if (directory != null && await directory.exists()) {
    await directory.delete(recursive: true);
  }
}
