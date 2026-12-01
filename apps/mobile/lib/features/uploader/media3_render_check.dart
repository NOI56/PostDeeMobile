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
import 'clip_segmenter.dart' show ClipSegmentTask;
import 'native_media_render.dart';
import 'platform_publish_preflight.dart';
import 'publish_media_probe.dart' show readPublishMediaMetadata;
import 'publish_video_plan.dart';

/// A frame of the FFmpeg path, made from the same source with today's exact
/// filter, that the Media3 output must look like (SSIM), so a wrong crop,
/// rotation, order, padding or a missing logo is caught.
class Media3ReferenceFrame {
  const Media3ReferenceFrame({
    required this.sourcePath,
    required this.sourceSeconds,
    required this.ffmpegVideoFilter,
    required this.outputSeconds,
    this.minimumSimilarity = 0.5,
    this.region,
  });

  /// The source file and moment the reference frame is taken from.
  final String sourcePath;
  final double sourceSeconds;

  /// The `-vf` filter today's FFmpeg render applies (scale, pad, crop,
  /// overlay inputs excluded), producing the output's frame size. It may
  /// start with `fps=R`. The source is seeked to [sourceSeconds] first and
  /// the first frame out of this filter is the reference. When the request
  /// has an overlay, the runner draws the same logo on the reference itself
  /// (as today's watermark filter does), so leave it out of this filter.
  final String ffmpegVideoFilter;

  /// The same moment in the Media3 output.
  final double outputSeconds;
  final double minimumSimilarity;

  /// Optional output-pixel rectangle (x, y, width, height) compared on its
  /// own as well, e.g. the watermark logo's area.
  final (int, int, int, int)? region;
}

/// What a usable Media3 output must be. Every check here comes on top of
/// the caller's own existing output check, which stays unchanged.
class Media3RenderExpectation {
  const Media3RenderExpectation({
    required this.width,
    required this.height,
    required this.frameRate,
    required this.durationSeconds,
    required this.hasAudio,
    this.durationToleranceSeconds = 0.25,
    this.audioSampleRate,
    this.audioChannels,
    this.maxVideoBitsPerSecond,
    this.maxSizeBytes,
    this.references = const [],
  });

  /// The output frame (the canvas when the request pads).
  final int width;
  final int height;

  /// Average and stream frame rate must both equal this within 0.001.
  final int frameRate;
  final double durationSeconds;
  final double durationToleranceSeconds;

  /// Sound present exactly when true; AAC.
  final bool hasAudio;
  final int? audioSampleRate;
  final int? audioChannels;
  final int? maxVideoBitsPerSecond;
  final int? maxSizeBytes;
  final List<Media3ReferenceFrame> references;
}

/// How a checked Media3 render ended.
class Media3RenderOutcome {
  const Media3RenderOutcome({
    this.file,
    this.failure,
    this.cancelled = false,
    this.native,
    this.elapsed = Duration.zero,
  });

  /// The checked output, ready to use; null when the render failed, was
  /// cancelled or was not tried.
  final File? file;

  /// Why it was not used: a short code (`unavailable`, `native_error`,
  /// `timeout`, `stalled`, `conform_failed`, `check_size`, `check_rate`,
  /// `check_frames`, `check_duration`, `check_audio`, `check_sync`,
  /// `check_bitrate`, `check_decode`, `check_similarity`, ...). Null on
  /// success and on cancel.
  final String? failure;

  /// The seller stopped it: the caller stops too and never falls back.
  final bool cancelled;
  final MediaRenderResult? native;
  final Duration elapsed;

  bool get succeeded => file != null;
}

/// Runs [request] on the native renderer, then conforms and checks the
/// output against [expect]. A failed or rejected output is deleted (test
/// builds may keep it for inspection) and reported in
/// [Media3RenderOutcome.failure] so the caller runs its FFmpeg path; a
/// cancel is reported as [Media3RenderOutcome.cancelled].
typedef Media3CheckedRender = Future<Media3RenderOutcome> Function(
  MediaRenderRequest request,
  Media3RenderExpectation expect, {
  bool Function()? isCancelled,
  void Function(double fraction)? onProgress,
  Duration? timeout,
});

/// The default [Media3CheckedRender]: the real native renderer and checks.
///
/// [timeout] limits the native render (null: [publishVideoRenderTimeout]
/// for the expected output); a render whose progress stops for
/// [publishRenderStallTimeout] is stopped too. Progress (0 to 1) never goes
/// back. The output is written at [MediaRenderRequest.outputPath]; a
/// fallback must use another path.
Future<Media3RenderOutcome> runCheckedMedia3Render(
  MediaRenderRequest request,
  Media3RenderExpectation expect, {
  bool Function()? isCancelled,
  void Function(double fraction)? onProgress,
  Duration? timeout,
}) =>
    _defaultChecker.call(request, expect,
        isCancelled: isCancelled, onProgress: onProgress, timeout: timeout);

final _defaultChecker = Media3RenderChecker();

/// The renderer to try first on this phone, or null when Media3 is not
/// available (iOS, web, tests, switched off, missing constant-rate support).
/// Callers that receive an injected [Media3CheckedRender] use it as given.
/// [isAndroid] and [enabled] (the kill switch) are for tests.
Future<Media3CheckedRender?> defaultMedia3CheckedRender({
  NativeMediaRenderCapabilitiesReader? readCapabilities,
  bool? isAndroid,
  bool enabled = nativeMediaRenderEnabled,
}) async {
  if (!enabled || !(isAndroid ?? Platform.isAndroid)) return null;
  final capabilities =
      await (readCapabilities ?? readNativeMediaRenderCapabilities)();
  if (capabilities == null || !capabilities.constantFrameRate) return null;
  return runCheckedMedia3Render;
}

/// An FFmpeg or FFprobe run: whether it succeeded and its log or output.
class Media3ToolRun {
  const Media3ToolRun({required this.succeeded, this.output = ''});
  final bool succeeded;
  final String output;
}

/// Starts one FFmpeg (or FFprobe) session with [arguments]; its cancel stops
/// only that session.
typedef Media3ToolRunner = Future<ClipSegmentTask<Media3ToolRun>> Function(
    List<String> arguments);

/// What one checked render did, for analytics and test builds' local log.
/// Codes, counts, sizes and rates only: never file names or paths.
class Media3RenderReport {
  const Media3RenderReport({
    required this.renderKind,
    required this.outcome,
    this.failure,
    this.nativeError,
    this.videoEncoder,
    this.elapsed = Duration.zero,
    this.videoSeconds = 0,
    this.diagnostics = const [],
  });

  /// `watermark`, `portrait`, `clip_edit` or `publish` ([media3RenderKind]).
  final String renderKind;

  /// `ok`, `failed` or `cancelled`.
  final String outcome;
  final String? failure;
  final String? nativeError;

  /// The phone's encoder name, for the local log only (not analytics).
  final String? videoEncoder;
  final Duration elapsed;
  final double videoSeconds;
  final List<String> diagnostics;
}

/// Which app render [request] is, from its shape: a logo is the watermark,
/// a canvas the portrait publish copy, several pieces or a crop the clip
/// editor export, anything else a publish copy.
String media3RenderKind(MediaRenderRequest request) {
  if (request.overlay != null) return 'watermark';
  if (request.canvasWidth != null || request.canvasHeight != null) {
    return 'portrait';
  }
  if (request.items.length > 1 ||
      request.items.any((item) => item.crop != null)) {
    return 'clip_edit';
  }
  return 'publish';
}

/// The picture's offset on a canvas: FFmpeg's `pad` `(canvas - picture) / 2`
/// rounded down to an even number (4:2:0 video), as `MediaRenderer.kt` does.
int media3CanvasOffset(int picture, int canvas) {
  final offset = math.max(0, (canvas - picture) ~/ 2);
  return offset - offset % 2;
}

/// FFmpeg arguments that compare [reference] with the Media3 output at
/// [outputPath] by SSIM (both scaled to 256x256), or only their [region]
/// when given. The reference is the source seeked to its moment, through
/// its filter, with the request's logo drawn as today's watermark filter
/// draws it.
List<String> media3SimilarityArguments({
  required MediaRenderRequest request,
  required Media3ReferenceFrame reference,
  required String outputPath,
  (int, int, int, int)? region,
}) {
  const scale = 'scale=256:256:flags=bilinear,format=yuv420p,setsar=1';
  final overlay = request.overlay;
  final crop = region == null
      ? ''
      : ',crop=${region.$3}:${region.$4}:${region.$1}:${region.$2}';
  final filter = reference.ffmpegVideoFilter.trim();
  final source = filter.isEmpty
      ? '[0:v:0]setpts=PTS-STARTPTS'
      : '[0:v:0]$filter,setpts=PTS-STARTPTS';
  final String referenceChain;
  if (overlay == null) {
    referenceChain = '$source$crop,$scale[ref]';
  } else {
    // The logo sits at the picture's bottom-right corner, inside the canvas
    // when there is one.
    final left = request.canvasWidth == null
        ? 0
        : media3CanvasOffset(request.width, request.canvasWidth!);
    final top = request.canvasHeight == null
        ? 0
        : media3CanvasOffset(request.height, request.canvasHeight!);
    final right = left + request.width - overlay.marginRightPx;
    final bottom = top + request.height - overlay.marginBottomPx;
    referenceChain = '[2:v]scale=${overlay.widthPx}:-1,format=rgba,'
        'colorchannelmixer=aa=${overlay.alpha}[wm];'
        '$source[base];'
        '[base][wm]overlay=x=$right-w:y=$bottom-h:format=auto,'
        'format=yuv420p$crop,$scale[ref]';
  }
  final graph = '$referenceChain;[1:v:0]setpts=PTS-STARTPTS$crop,$scale[out];'
      '[ref][out]ssim';
  return [
    '-hide_banner',
    '-nostats',
    '-v',
    'info',
    '-ss',
    reference.sourceSeconds.toStringAsFixed(6),
    '-i',
    reference.sourcePath,
    '-ss',
    reference.outputSeconds.toStringAsFixed(6),
    '-i',
    outputPath,
    if (overlay != null) ...['-i', overlay.pngPath],
    '-filter_complex',
    graph,
    '-frames:v',
    '1',
    '-an',
    '-f',
    'null',
    '-',
  ];
}

/// The stream-copy pass every Media3 output goes through: FFmpeg rewrites
/// the MP4 (index first) with every stream unchanged.
List<String> media3ConformArguments(String inputPath, String outputPath) => [
      '-y',
      '-hide_banner',
      '-nostats',
      '-v',
      'error',
      '-i',
      inputPath,
      '-map',
      '0',
      '-c',
      'copy',
      '-movflags',
      '+faststart',
      outputPath,
    ];

/// What a probe of an output shows.
class _OutputProbe {
  const _OutputProbe({
    required this.media,
    required this.videoStreams,
    required this.audioStreams,
    required this.videoStart,
    required this.audioStart,
  });

  final PublishMediaMetadata media;
  final int videoStreams;
  final int audioStreams;
  final double? videoStart;
  final double? audioStart;
}

class _Cancelled implements Exception {
  const _Cancelled();
}

/// How the native part of a render ended.
class _NativeRun {
  const _NativeRun.result(MediaRenderResult this.result) : stopped = null;
  const _NativeRun.stopped(String this.stopped) : result = null;

  final MediaRenderResult? result;

  /// `cancelled`, `timeout`, `stalled` or `native_error` (could not start).
  final String? stopped;
}

/// Runs a Media3 render and every check of the shared spec on its output.
/// Each FFmpeg and FFprobe call goes through [ffmpeg] and [ffprobe], so
/// tests run without a phone.
class Media3RenderChecker {
  Media3RenderChecker({
    NativeMediaRenderer? render,
    Media3ToolRunner? ffmpeg,
    Media3ToolRunner? ffprobe,
    Future<void> Function(File file, String label)? keepRejected,
    void Function(Media3RenderReport report)? onReport,
    this.progressPollInterval = const Duration(milliseconds: 500),
    this.cancellationPollInterval = const Duration(milliseconds: 100),
    this.stallTimeout = publishRenderStallTimeout,
    this.cancelTimeout = const Duration(seconds: 2),
    this.probeTimeout = const Duration(seconds: 30),
    this.checkTimeout = const Duration(seconds: 90),
    this.conformTimeout = const Duration(minutes: 5),
  })  : _render = render ?? startNativeMediaRender,
        _ffmpeg = ffmpeg ?? _nativeFfmpeg,
        _ffprobe = ffprobe ?? _nativeFfprobe,
        _keepRejected = keepRejected ??
            (!kReleaseMode && Platform.isAndroid ? _keepRejectedFile : null),
        _onReport = onReport ?? _logReport;

  final NativeMediaRenderer _render;
  final Media3ToolRunner _ffmpeg;
  final Media3ToolRunner _ffprobe;

  /// Test builds keep a Media3 output that failed its checks, so it can be
  /// inspected on a computer. Release builds delete it like any other.
  final Future<void> Function(File file, String label)? _keepRejected;
  final void Function(Media3RenderReport report) _onReport;

  final Duration progressPollInterval;
  final Duration cancellationPollInterval;

  /// A render whose progress has not moved for this long is stopped (before
  /// its first progress, [publishRenderFirstProgressGrace] times longer).
  final Duration stallTimeout;
  final Duration cancelTimeout;
  final Duration probeTimeout;
  final Duration checkTimeout;
  final Duration conformTimeout;

  /// The share of the progress the native render takes; the checks after it
  /// fill the rest.
  static const _renderShare = .9;

  Future<Media3RenderOutcome> call(
    MediaRenderRequest request,
    Media3RenderExpectation expect, {
    bool Function()? isCancelled,
    void Function(double fraction)? onProgress,
    Duration? timeout,
  }) async {
    final clock = Stopwatch()..start();
    final diagnostics = <String>[];
    final output = File(request.outputPath);
    final conformed = File('${request.outputPath}.conform.mp4');
    var reported = 0.0;
    void progress(double fraction) {
      final value = fraction.clamp(0.0, 1.0).toDouble();
      if (value <= reported) return;
      reported = value;
      try {
        onProgress?.call(value);
      } catch (_) {/* A progress display must never stop a render. */}
    }

    bool cancelled() {
      try {
        return isCancelled?.call() ?? false;
      } catch (_) {
        return false;
      }
    }

    MediaRenderResult? native;
    Media3RenderOutcome finish({
      File? file,
      String? failure,
      bool wasCancelled = false,
    }) {
      final outcome = Media3RenderOutcome(
        file: file,
        failure: failure,
        cancelled: wasCancelled,
        native: native,
        elapsed: clock.elapsed,
      );
      try {
        _onReport(Media3RenderReport(
          renderKind: media3RenderKind(request),
          outcome:
              wasCancelled ? 'cancelled' : (file != null ? 'ok' : 'failed'),
          failure: failure,
          nativeError: native?.ok == false ? native?.error : null,
          videoEncoder: native?.videoEncoder,
          elapsed: clock.elapsed,
          videoSeconds: expect.durationSeconds,
          diagnostics: List.unmodifiable(diagnostics),
        ));
      } catch (_) {/* Reporting must never change the outcome. */}
      return outcome;
    }

    Future<void> discard() async {
      await _delete(conformed);
      await _delete(output);
    }

    if (cancelled()) return finish(wasCancelled: true);
    final limit = timeout ??
        publishVideoRenderTimeout(
          durationSeconds: expect.durationSeconds,
          width: expect.width,
          height: expect.height,
          frameRate: expect.frameRate,
        );
    final run = await _runNative(request, output, limit, cancelled,
        (fraction) => progress(_renderShare * fraction));
    final stopped = run.stopped;
    if (stopped != null) {
      await discard();
      if (stopped == 'cancelled') return finish(wasCancelled: true);
      diagnostics.add('native $stopped after '
          '${(clock.elapsedMilliseconds / 1000).toStringAsFixed(1)} s');
      return finish(failure: stopped);
    }
    final result = run.result!;
    native = result;
    diagnostics.add('native ${result.ok ? 'ok' : result.error} in '
        '${(clock.elapsedMilliseconds / 1000).toStringAsFixed(1)} s, '
        'encoder ${result.videoEncoder}, frames ${result.frames}');
    if (!result.ok) {
      await discard();
      if (result.cancelled && cancelled()) return finish(wasCancelled: true);
      return finish(
          failure: switch (result.error) {
        'unavailable' => 'unavailable',
        'unsupported_hdr' => 'unsupported_hdr',
        'unsupported_format' => 'unsupported_format',
        _ => 'native_error',
      });
    }
    progress(_renderShare);
    try {
      final failure = await _check(
          request, expect, output, conformed, cancelled, progress, diagnostics);
      if (failure == null) {
        await _delete(conformed);
        progress(1);
        return finish(file: output);
      }
      final keep = _keepRejected;
      if (keep != null && await output.exists()) {
        try {
          await keep(output, '${media3RenderKind(request)}-$failure');
          diagnostics.add('kept for inspection');
        } catch (_) {/* Diagnostics only. */}
      }
      await discard();
      return finish(failure: failure);
    } on _Cancelled {
      await discard();
      return finish(wasCancelled: true);
    } catch (error) {
      // A file that cannot be moved or read is not used.
      diagnostics.add('check error ${error.runtimeType}');
      await discard();
      return finish(failure: 'check_error');
    }
  }

  /// Starts the native render and waits for its answer, a cancel, the time
  /// limit or a stall, whichever comes first. A render that is stopped is
  /// told to cancel; if it still reports a finished file later, that file
  /// is deleted.
  Future<_NativeRun> _runNative(
    MediaRenderRequest request,
    File output,
    Duration limit,
    bool Function() cancelled,
    void Function(double fraction) onFraction,
  ) async {
    final MediaRenderTask task;
    try {
      task = await _render(request);
    } catch (_) {
      return const _NativeRun.stopped('native_error');
    }
    final done = Completer<_NativeRun>();
    void complete(_NativeRun run) {
      if (!done.isCompleted) done.complete(run);
    }

    unawaited(task.task.result.then(
      (result) => complete(_NativeRun.result(result)),
      onError: (Object _, StackTrace __) =>
          complete(const _NativeRun.stopped('native_error')),
    ));
    var best = -1.0;
    final sinceMove = Stopwatch()..start();
    var polling = false;
    final progressTimer = Timer.periodic(progressPollInterval, (_) async {
      if (done.isCompleted) return;
      final stallLimit = best < 0
          ? stallTimeout * publishRenderFirstProgressGrace
          : stallTimeout;
      if (sinceMove.elapsed > stallLimit) {
        complete(const _NativeRun.stopped('stalled'));
        return;
      }
      if (polling) return;
      polling = true;
      try {
        final fraction = await task.progress();
        if (fraction != null && fraction > best) {
          best = fraction;
          sinceMove.reset();
          onFraction(math.min(.99, fraction));
        }
      } catch (_) {
        /* Progress is display and stall detection only. */
      } finally {
        polling = false;
      }
    });
    final cancelTimer = Timer.periodic(cancellationPollInterval, (_) {
      if (cancelled()) complete(const _NativeRun.stopped('cancelled'));
    });
    final deadline =
        Timer(limit, () => complete(const _NativeRun.stopped('timeout')));
    final run = await done.future;
    progressTimer.cancel();
    cancelTimer.cancel();
    deadline.cancel();
    if (run.stopped != null && run.stopped != 'native_error') {
      // A render that still finishes after being given up leaves no file.
      unawaited(task.task.result.then<void>(
        (late) async {
          if (late.ok) await _delete(output);
        },
        onError: (Object _, StackTrace __) {},
      ).catchError((_) {}));
      try {
        await task.task.cancel().timeout(cancelTimeout);
      } catch (_) {/* Best effort. */}
      try {
        await task.task.result.timeout(cancelTimeout);
      } catch (_) {/* An unresponsive render cannot become a result. */}
    }
    return run;
  }

  /// Conforms [output] and runs every check; returns the first failing
  /// check's code, or null when the output is usable.
  Future<String?> _check(
    MediaRenderRequest request,
    Media3RenderExpectation expect,
    File output,
    File conformed,
    bool Function() cancelled,
    void Function(double fraction) progress,
    List<String> diagnostics,
  ) async {
    String fail(String code, String detail) {
      diagnostics.add('check failed: $code, $detail');
      return code;
    }

    if (!await output.exists() || await output.length() <= 0) {
      return fail('native_error', 'no file');
    }
    if (cancelled()) throw const _Cancelled();
    final raw = await _probe(output.path, cancelled);
    if (raw == null) return fail('conform_failed', 'probe before conform');
    await _delete(conformed);
    final conform = await _tool(
        _ffmpeg,
        media3ConformArguments(output.path, conformed.path),
        conformTimeout,
        cancelled);
    if (conform == null ||
        !conform.succeeded ||
        !await conformed.exists() ||
        await conformed.length() <= 0) {
      return fail('conform_failed', 'stream copy');
    }
    await output.delete();
    await conformed.rename(output.path);
    progress(.93);
    final probe = await _probe(output.path, cancelled);
    if (probe == null) return fail('conform_failed', 'probe after conform');
    if (probe.videoStreams != raw.videoStreams ||
        probe.audioStreams != raw.audioStreams) {
      return fail(
          'conform_failed',
          'streams ${raw.videoStreams}+${raw.audioStreams} became '
              '${probe.videoStreams}+${probe.audioStreams}');
    }
    final media = probe.media;
    final duration = media.durationSeconds;
    final fps = media.fps;
    final realFps = media.realFps;
    final sizeBytes = await output.length();
    final measured = PublishVideoSource.fromMediaMetadata(media)
            ?.estimatedVideoBitsPerSecond ??
        media.videoBitRate;
    final decoded = await _decodedPrefix(output.path, cancelled);
    final summary = '${media.videoCodec} ${media.width}x${media.height} '
        'avg ${fps?.toStringAsFixed(4)} r ${realFps?.toStringAsFixed(4)} fps '
        '${duration?.toStringAsFixed(3)} s '
        '(want ${expect.width}x${expect.height} ${expect.frameRate} fps '
        '${expect.durationSeconds.toStringAsFixed(3)} s) '
        '$measured bps $sizeBytes bytes '
        'audio ${media.hasAudio ? '${media.audioCodec} ${media.sampleRate} '
            '${media.channels}ch' : 'none'} decoded $decoded';
    diagnostics.add('output $summary');
    if (!media.hasVideo || duration == null || duration <= 0) {
      return fail('check_probe', summary);
    }
    final container = media.container?.split(',');
    if (container == null ||
        !container.contains('mp4') ||
        media.videoCodec != 'h264') {
      return fail('check_codec', summary);
    }
    if (isHdrColorTransfer(media.colorTransfer)) {
      return fail('check_hdr', summary);
    }
    if (media.width != expect.width || media.height != expect.height) {
      return fail('check_size', summary);
    }
    bool isTarget(double? rate) =>
        rate != null &&
        (rate - expect.frameRate).abs() < publishFrameRateTolerance;
    if (!isTarget(fps) || !isTarget(realFps)) {
      return fail('check_rate', summary);
    }
    final expectedFrames = (math.min(duration, 2.0) * expect.frameRate).round();
    if (decoded == null ||
        decoded < math.max(1, expectedFrames - 2) ||
        decoded > expectedFrames + 2) {
      return fail('check_frames', 'want $expectedFrames, $summary');
    }
    if ((duration - expect.durationSeconds).abs() >
        expect.durationToleranceSeconds) {
      return fail('check_duration', summary);
    }
    if (media.hasAudio != expect.hasAudio ||
        probe.audioStreams > 1 ||
        (media.hasAudio &&
            (media.audioCodec != 'aac' ||
                (expect.audioSampleRate != null &&
                    media.sampleRate != expect.audioSampleRate) ||
                (expect.audioChannels != null &&
                    media.channels != expect.audioChannels)))) {
      return fail('check_audio', summary);
    }
    final videoStart = probe.videoStart;
    final audioStart = probe.audioStart;
    if (media.hasAudio &&
        videoStart != null &&
        audioStart != null &&
        (videoStart - audioStart).abs() > 1 / expect.frameRate + .0005) {
      return fail(
          'check_sync',
          'video starts ${videoStart.toStringAsFixed(4)} s, sound '
              '${audioStart.toStringAsFixed(4)} s');
    }
    final maxBits = expect.maxVideoBitsPerSecond;
    if (maxBits != null && (measured == null || measured > maxBits)) {
      return fail('check_bitrate', 'limit $maxBits, $summary');
    }
    final maxBytes = expect.maxSizeBytes;
    if (maxBytes != null && sizeBytes > maxBytes) {
      return fail('check_bytes', 'limit $maxBytes, $summary');
    }
    progress(.95);
    final tail = await _tool(
        _ffmpeg,
        [
          '-hide_banner',
          '-nostats',
          '-v',
          'error',
          '-xerror',
          '-err_detect',
          'explode',
          '-ss',
          math.max(0.0, duration - 2).toStringAsFixed(6),
          '-i',
          output.path,
          '-map',
          '0:v:0',
          '-f',
          'null',
          '-',
        ],
        checkTimeout,
        cancelled);
    if (tail == null || !tail.succeeded) {
      return fail('check_decode', 'tail, $summary');
    }
    progress(.97);
    final references = expect.references;
    for (var index = 0; index < references.length; index++) {
      final reference = references[index];
      // The whole frame, then its region (the logo's area) on its own.
      for (final region in [
        null,
        if (reference.region != null) reference.region
      ]) {
        final similarity = await _similarity(
            request, reference, output.path, region, cancelled);
        final where = region == null
            ? 'frame ${reference.outputSeconds.toStringAsFixed(2)} s'
            : 'region ${region.$1},${region.$2} ${region.$3}x${region.$4}';
        if (similarity == null || similarity < reference.minimumSimilarity) {
          return fail('check_similarity',
              '$where ssim ${similarity?.toStringAsFixed(3)}');
        }
        diagnostics.add('$where ssim ${similarity.toStringAsFixed(3)}');
      }
      progress(.97 + .02 * (index + 1) / references.length);
    }
    return null;
  }

  Future<double?> _similarity(
    MediaRenderRequest request,
    Media3ReferenceFrame reference,
    String outputPath,
    (int, int, int, int)? region,
    bool Function() cancelled,
  ) async {
    final run = await _tool(
        _ffmpeg,
        media3SimilarityArguments(
            request: request,
            reference: reference,
            outputPath: outputPath,
            region: region),
        checkTimeout,
        cancelled);
    if (run == null || !run.succeeded) return null;
    final matches = RegExp(r'All:\s*([0-9.]+)').allMatches(run.output);
    if (matches.isEmpty) return null;
    final similarity = double.tryParse(matches.last.group(1)!);
    return similarity != null && similarity.isFinite ? similarity : null;
  }

  Future<_OutputProbe?> _probe(String path, bool Function() cancelled) async {
    final run = await _tool(
        _ffprobe,
        [
          '-v',
          'error',
          '-print_format',
          'json',
          '-show_format',
          '-show_streams',
          '-i',
          path,
        ],
        probeTimeout,
        cancelled);
    if (run == null || !run.succeeded || run.output.length > 262144) {
      return null;
    }
    try {
      final properties = jsonDecode(run.output);
      if (properties is! Map) return null;
      final streams = properties['streams'];
      final entries =
          streams is List ? streams.whereType<Map>().toList() : <Map>[];
      final videos = entries.where((stream) {
        final disposition = stream['disposition'];
        return stream['codec_type'] == 'video' &&
            !(disposition is Map && '${disposition['attached_pic']}' == '1');
      }).toList();
      final audios =
          entries.where((stream) => stream['codec_type'] == 'audio').toList();
      double? start(List<Map> list) =>
          list.isEmpty ? null : double.tryParse('${list.first['start_time']}');
      return _OutputProbe(
        media: readPublishMediaMetadata(properties,
            sizeBytes: await File(path).length()),
        videoStreams: videos.length,
        audioStreams: audios.length,
        videoStart: start(videos),
        audioStart: start(audios),
      );
    } on FormatException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  /// Pictures decoded in the first two seconds, from the video stream alone:
  /// Media3's muxer writes sound ahead of the picture, and a read over all
  /// streams stops early (see `fast_clip_segmenter.dart`).
  Future<int?> _decodedPrefix(String path, bool Function() cancelled) async {
    final run = await _tool(
        _ffprobe,
        [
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
        ],
        probeTimeout,
        cancelled);
    if (run == null || !run.succeeded) return null;
    return int.tryParse(RegExp(r'\d+').firstMatch(run.output)?[0] ?? '');
  }

  /// Runs one tool session within [limit]; null when it could not start or
  /// did not finish in time. Throws [_Cancelled] when the seller cancels.
  Future<Media3ToolRun?> _tool(Media3ToolRunner runner, List<String> arguments,
      Duration limit, bool Function() cancelled) async {
    if (cancelled()) throw const _Cancelled();
    final ClipSegmentTask<Media3ToolRun> task;
    try {
      task = await runner(arguments);
    } catch (_) {
      return null;
    }
    final done = Completer<Media3ToolRun?>();
    var wasCancelled = false;
    unawaited(task.result.then(
      (run) {
        if (!done.isCompleted) done.complete(run);
      },
      onError: (Object _, StackTrace __) {
        if (!done.isCompleted) done.complete(null);
      },
    ));
    final poll = Timer.periodic(cancellationPollInterval, (_) {
      if (!done.isCompleted && cancelled()) {
        wasCancelled = true;
        done.complete(null);
      }
    });
    final deadline = Timer(limit, () {
      if (!done.isCompleted) done.complete(null);
    });
    final run = await done.future;
    poll.cancel();
    deadline.cancel();
    if (run == null) {
      try {
        await task.cancel().timeout(cancelTimeout);
      } catch (_) {/* Best effort. */}
    }
    if (wasCancelled) throw const _Cancelled();
    return run;
  }

  static Future<void> _delete(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {/* The caller's work folder is removed with its job. */}
  }

  static Future<ClipSegmentTask<Media3ToolRun>> _nativeFfmpeg(
      List<String> arguments) async {
    final session = await FFmpegSession.create(arguments);
    final id = session.getSessionId();
    if (id == null) throw StateError('Missing Media3 check session');
    final result = () async {
      // Await this session's MethodChannel completion, not global events.
      await FFmpegKitConfig.ffmpegExecute(session);
      final succeeded = ReturnCode.isSuccess(await session.getReturnCode());
      final output = await session.getOutput() ?? '';
      return Media3ToolRun(
        succeeded: succeeded,
        output: output.length > 65536
            ? output.substring(output.length - 65536)
            : output,
      );
    }();
    return ClipSegmentTask(result: result, cancel: () => FFmpegKit.cancel(id));
  }

  static Future<ClipSegmentTask<Media3ToolRun>> _nativeFfprobe(
      List<String> arguments) async {
    final session = await FFprobeSession.create(arguments);
    final id = session.getSessionId();
    if (id == null) throw StateError('Missing Media3 probe session');
    final result = () async {
      await FFmpegKitConfig.ffprobeExecute(session);
      final succeeded = ReturnCode.isSuccess(await session.getReturnCode());
      return Media3ToolRun(
          succeeded: succeeded, output: await session.getOutput() ?? '');
    }();
    return ClipSegmentTask(result: result, cancel: () => FFmpegKit.cancel(id));
  }

  static Future<void> _keepRejectedFile(File file, String label) async {
    try {
      final support = await getApplicationSupportDirectory();
      final folder = Directory(
          '${support.path}${Platform.pathSeparator}media3-render-rejected');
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
      final safeLabel = label.replaceAll(RegExp(r'[^a-z0-9_-]'), '_');
      await file.rename(
          '${folder.path}${Platform.pathSeparator}$stamp-$safeLabel.mp4');
    } catch (_) {/* Diagnostics only. */}
  }

  static void _logReport(Media3RenderReport report) {
    if (!kReleaseMode) {
      debugPrint('PostDee Media3 render: kind=${report.renderKind} '
          'outcome=${report.outcome} failure=${report.failure} '
          'native=${report.nativeError} encoder=${report.videoEncoder} '
          'elapsedMs=${report.elapsed.inMilliseconds} '
          'videoSeconds=${report.videoSeconds.toStringAsFixed(1)}');
      unawaited(_appendDebugLog(report));
    }
    unawaited(PostDeeAnalytics.instance.logMedia3Render(
      renderKind: report.renderKind,
      engine: 'media3',
      outcome: report.outcome,
      failure: report.failure,
      nativeError: report.nativeError,
      elapsed: report.elapsed,
      videoSeconds: report.videoSeconds,
    ));
  }

  /// Test builds keep the last renders' details in `media3-render-debug.log`
  /// in the app support folder, because some phones hide app logs. Release
  /// builds never write it.
  static Future<void> _appendDebugLog(Media3RenderReport report) async {
    try {
      final support = await getApplicationSupportDirectory();
      final file = File(
          '${support.path}${Platform.pathSeparator}media3-render-debug.log');
      final lines = [
        ('${DateTime.now().toIso8601String()} kind=${report.renderKind}'
            ' outcome=${report.outcome} failure=${report.failure}'
            ' native=${report.nativeError} encoder=${report.videoEncoder}'
            ' elapsed=${(report.elapsed.inMilliseconds / 1000).toStringAsFixed(1)} s'
            ' video=${report.videoSeconds.toStringAsFixed(1)} s'),
        for (final line in report.diagnostics) '  $line',
      ];
      var previous = await file.exists() ? await file.readAsString() : '';
      if (previous.length > 48000) {
        previous = previous.substring(previous.length - 48000);
      }
      await file.writeAsString('$previous${lines.join('\n')}\n', flush: true);
    } catch (_) {/* Diagnostics only. */}
  }
}
