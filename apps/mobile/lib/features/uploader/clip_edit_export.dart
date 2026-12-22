import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'clip_edit_media3.dart';
import 'clip_edit_project.dart';
import 'clip_segmenter.dart';
import 'device_storage_full.dart';
import 'fast_clip_segmenter.dart';
import 'kept_work_directory.dart';
import 'media3_render_check.dart';
import 'publish_picture_shape.dart';
import 'publish_video_plan.dart';
import 'tiktok_video_preparer.dart';

/// Every export's working folder starts with this.
const clipEditExportDirectoryPrefix = 'postdee-clip-edit-';

/// The app support folder's folder that holds every export's working
/// folder. Create post keeps an export as its clip until a save copies it
/// into the draft, so it must not be in the OS cache folder, which Android
/// empties whenever storage runs low (see `kept_work_directory.dart`).
const clipEditExportFolder = 'clip-edit-work';

/// An export folder an earlier app run left, untouched for this long, is a
/// leftover. It is removed before the next export unless it holds a clip
/// being edited again. A folder this run made is never removed this way.
const clipEditExportStaleAfter = Duration(hours: 24);

/// Removes export folders an earlier app run left, once per run, when
/// Create post opens. A folder an earlier run made is held by nothing now
/// (Create post's state ended with that run, and drafts keep their own
/// copy), so only the age rule applies.
Future<void> removeStaleClipEditExportsOncePerRun(
        {Future<Directory> Function()? supportDirectory,
        DateTime Function()? now}) =>
    removeStaleKeptWorkOncePerRun(
      folder: clipEditExportFolder,
      prefix: clipEditExportDirectoryPrefix,
      staleAfter: clipEditExportStaleAfter,
      supportDirectory: supportDirectory,
      now: now,
    );

/// The finished edit's long side is at most this many pixels; its short side
/// at most [publish1080ClassShortSide].
const clipEditExportMaxLongSide = 2560;

/// How far a rendered edit's duration may differ from the edit's own.
const clipEditExportDurationToleranceSeconds = 1.0;

const _audioSampleRate = 48000;
const _minimumVideoBitsPerSecond = 250000;
const _ticksPerSecond = 1000000;

class ClipEditExportRequest {
  const ClipEditExportRequest({
    required this.project,
    this.isCancelled,
    this.onProgress,
  });

  final ClipEditProject project;

  /// Polled while exporting. When it returns true the running native session
  /// (only that one) is cancelled and the call throws a
  /// [ClipEditExportException] with [ClipEditExportException.isCancelled].
  final bool Function()? isCancelled;

  /// How far the export is, from 0 to 1. It never goes back: a retry holds
  /// the reached value until its own render passes it. It reaches 1 when the
  /// file is ready. Errors it throws are ignored.
  final void Function(double fraction)? onProgress;
}

class ClipEditExportResult {
  const ClipEditExportResult({
    required this.file,
    required this.fileName,
    required this.sizeBytes,
    this.width,
    this.height,
    this.durationSeconds,
    this.cleanup,
  });

  final File file;
  final String fileName;
  final int sizeBytes;

  /// The finished file's upright size and length, as its check measured
  /// them; null when unknown.
  final int? width;
  final int? height;
  final double? durationSeconds;

  /// Deletes the export's working files; safe to call twice. Null when
  /// [file] is the seller's own clip, which must never be deleted.
  final Future<void> Function()? cleanup;

  Future<void> cleanupTemporaryFiles() async {
    try {
      await cleanup?.call();
    } on FileSystemException {
      // Cleanup must not turn a finished export into a failure.
    }
  }
}

class ClipEditExportException implements Exception {
  const ClipEditExportException(this.message,
      {this.isCancelled = false, this.isStorageFull = false});

  final String message;

  /// Stopped by [ClipEditExportRequest.isCancelled], not by a failure.
  final bool isCancelled;

  /// The phone ran out of space while making the file (launch audit B11).
  final bool isStorageFull;

  @override
  String toString() => message;
}

typedef ClipEditExporter = Future<ClipEditExportResult> Function(
    ClipEditExportRequest request);

const _failed =
    ClipEditExportException('เตรียมคลิปที่ตัดต่อไม่สำเร็จ กรุณาลองใหม่');
const _storageFull =
    ClipEditExportException(deviceStorageFullMessage, isStorageFull: true);
const _cancelled =
    ClipEditExportException('หยุดเตรียมคลิปแล้ว', isCancelled: true);

/// The encoder one export render uses.
enum ClipEditVideoEncoder {
  /// Android hardware H.264.
  mediaCodec,

  /// iOS hardware H.264.
  videoToolbox,

  /// Software MPEG-4, the last resort.
  mpeg4,
}

/// One piece as the export render reads it: [durationSeconds] of [path]
/// from [startSeconds], cut to [crop] (fractions of the upright frame).
class ClipEditExportInput {
  const ClipEditExportInput({
    required this.path,
    required this.startSeconds,
    required this.durationSeconds,
    required this.hasAudio,
    this.isHdr = false,
    this.crop,
  });

  final String path;
  final double startSeconds;
  final double durationSeconds;

  /// False for a silent source, which gets a silent track of its length.
  final bool hasAudio;

  /// PQ or HLG video.
  final bool isHdr;
  final ClipEditCrop? crop;
}

/// The finished edit's frame for an upright canvas of [width] x [height]:
/// scaled down (never up) so the short side is at most
/// [publish1080ClassShortSide] and the long side at most
/// [clipEditExportMaxLongSide], with even sides of at least 2 pixels. Null
/// for an unknown or empty canvas.
({int width, int height})? clipEditOutputSize(double width, double height) {
  if (!width.isFinite || !height.isFinite || width <= 0 || height <= 0) {
    return null;
  }
  final scale = math.min(
      1.0,
      math.min(publish1080ClassShortSide / math.min(width, height),
          clipEditExportMaxLongSide / math.max(width, height)));
  // Rounds down, so the frame never grows past the canvas; the small margin
  // absorbs floating-point error in a fraction of the frame.
  int even(double value) => math.max(2, ((value + .01) / 2).floor() * 2);
  return (width: even(width * scale), height: even(height * scale));
}

/// The export's file name: the clip's name without its extension, kept to
/// letters, digits, dots, dashes and underscores, then `-edit.mp4`.
String clipEditExportFileName(String sourceName) {
  final base = sourceName.trim().split(RegExp(r'[\\/]')).last;
  final dot = base.lastIndexOf('.');
  var stem = (dot > 0 ? base.substring(0, dot) : base)
      .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_')
      .replaceAll(RegExp(r'^[._-]+|[._-]+$'), '');
  if (stem.length > 80) stem = stem.substring(0, 80);
  return '${stem.isEmpty ? 'clip' : stem}-edit.mp4';
}

String _seconds(double value) =>
    (value.isFinite ? math.max(0.0, value) : 0.0).toStringAsFixed(6);

String _fraction(double value) => value.toStringAsFixed(6);

/// The part of the upright frame an export keeps for [crop], as fractions
/// moved inside the frame, so no render gets an impossible size. Null when
/// it keeps the whole frame (no crop, a full one, or an invalid one).
({double left, double top, double width, double height})? clipEditExportCrop(
    ClipEditCrop? crop) {
  if (crop == null || crop.isFull || !crop.isValid) return null;
  final width = crop.width.clamp(0.0, 1.0).toDouble();
  final height = crop.height.clamp(0.0, 1.0).toDouble();
  final left = crop.left.clamp(0.0, 1.0 - width).toDouble();
  final top = crop.top.clamp(0.0, 1.0 - height).toDouble();
  return (left: left, top: top, width: width, height: height);
}

/// FFmpeg's crop for [crop], in even pixels of the upright frame.
String? _cropFilter(ClipEditCrop? crop) {
  final kept = clipEditExportCrop(crop);
  if (kept == null) return null;
  // No commas inside: they would split the filter chain.
  return 'crop=trunc(iw*${_fraction(kept.width)}/2)*2'
      ':trunc(ih*${_fraction(kept.height)}/2)*2'
      ':trunc(iw*${_fraction(kept.left)}):trunc(ih*${_fraction(kept.top)})';
}

/// One piece's picture filters in the export graph: its crop, the fit into
/// [width] x [height] with black bars, and the SDR handling.
List<String> _pictureFilters(
  ClipEditExportInput input, {
  required int width,
  required int height,
  required bool toneMapHdr,
  required bool marksSdr,
}) {
  final crop = _cropFilter(input.crop);
  return [
    // Non-square pixels first become the shape viewers see, as Media3 does,
    // so the crop and the fit below work on that picture.
    publishSquarePixelsFilter,
    if (crop != null) crop,
    ('scale=$width:$height:force_original_aspect_ratio=decrease'
        ':force_divisible_by=2'),
    // After the scale, so a 4K source is tone-mapped at the output size.
    if (toneMapHdr && input.isHdr) publishHdrToneMapFilter,
    'pad=$width:$height:(ow-iw)/2:(oh-ih)/2:black',
    'setsar=1',
    'format=yuv420p',
    if (marksSdr) publishSdrColorFilter,
  ];
}

/// The `-vf` filter that turns one frame of an SDR [input]'s source into
/// the export's [width] x [height] frame exactly as [clipEditExportArguments]
/// does (crop, fit, black bars), for comparing another engine's output.
String clipEditExportPictureFilter(ClipEditExportInput input,
        {required int width, required int height}) =>
    _pictureFilters(input,
            width: width, height: height, toneMapHdr: false, marksSdr: false)
        .join(',');

/// FFmpeg arguments that render [inputs] one after another into one MP4 of
/// [width] x [height] at a constant [frameRate]. Each piece is read with its
/// own input seek, cropped, fitted inside the frame (black bars when its
/// shape differs), and given a 48 kHz stereo track (silence for a silent
/// source) of exactly its length. With [toneMapHdr], HDR pieces are
/// tone-mapped to SDR; when any piece is HDR, every piece and the file are
/// tagged SDR BT.709.
List<String> clipEditExportArguments({
  required List<ClipEditExportInput> inputs,
  required String outputPath,
  required int width,
  required int height,
  required int frameRate,
  required int videoBitsPerSecond,
  required ClipEditVideoEncoder encoder,
  bool toneMapHdr = true,
  String? progressPath,
}) {
  final marksSdr = inputs.any((input) => input.isHdr);
  final graph = <String>[];
  final labels = StringBuffer();
  for (var index = 0; index < inputs.length; index++) {
    final input = inputs[index];
    final duration = _seconds(input.durationSeconds);
    final video = [
      'setpts=PTS-STARTPTS',
      'fps=$frameRate',
      ..._pictureFilters(input,
          width: width,
          height: height,
          toneMapHdr: toneMapHdr,
          marksSdr: marksSdr),
    ];
    graph.add('[$index:v:0]${video.join(',')}[v$index]');
    graph.add(input.hasAudio
        ? '[$index:a:0]asetpts=PTS-STARTPTS,aresample=$_audioSampleRate,'
            'aformat=sample_fmts=fltp:channel_layouts=stereo,'
            'apad,atrim=0:$duration[a$index]'
        : 'anullsrc=r=$_audioSampleRate:cl=stereo,'
            'atrim=0:$duration[a$index]');
    labels.write('[v$index][a$index]');
  }
  graph.add('${labels}concat=n=${inputs.length}:v=1:a=1[v][a]');
  return [
    '-y',
    if (progressPath != null) ...[
      '-stats_period',
      '0.5',
      '-progress',
      progressPath,
    ],
    for (final input in inputs) ...[
      '-ss',
      _seconds(input.startSeconds),
      '-t',
      _seconds(input.durationSeconds),
      '-i',
      input.path,
    ],
    '-filter_complex',
    graph.join(';'),
    '-map',
    '[v]',
    '-map',
    '[a]',
    '-c:v',
    switch (encoder) {
      ClipEditVideoEncoder.mediaCodec => 'h264_mediacodec',
      ClipEditVideoEncoder.videoToolbox => 'h264_videotoolbox',
      ClipEditVideoEncoder.mpeg4 => 'mpeg4',
    },
    if (encoder == ClipEditVideoEncoder.mediaCodec) ...[
      // Keep SPS/PPS in packet extradata; MediaCodec cannot resume after
      // the MP4 global-header flush.
      '-flags:v', '-global_header',
      '-bsf:v', 'extract_extradata',
    ],
    if (encoder == ClipEditVideoEncoder.mpeg4) ...[
      '-q:v',
      '2',
    ] else ...[
      '-b:v',
      '$videoBitsPerSecond',
    ],
    '-pix_fmt',
    'yuv420p',
    if (marksSdr) ...publishSdrColorArguments,
    '-r',
    '$frameRate',
    '-fps_mode',
    'cfr',
    '-c:a',
    'aac',
    '-b:a',
    '${publishAudioBitsPerSecond ~/ 1000}k',
    '-movflags',
    '+faststart',
    outputPath,
  ];
}

/// A piece's length in FFmpeg's six-decimal seconds, so the sum matches the
/// `-t` values the render reads.
double _pieceSeconds(ClipEditPiece piece) =>
    math.max(
        0,
        (piece.endSeconds * _ticksPerSecond).round() -
            (piece.startSeconds * _ticksPerSecond).round()) /
    _ticksPerSecond;

/// 60 becomes 30 and 50 becomes 25; 30 and below stay.
int _reducedFrameRate(int frameRate) =>
    frameRate <= 30 ? frameRate : (frameRate == 50 ? 25 : 30);

typedef _RenderPlan = ({
  ClipEditVideoEncoder encoder,
  int frameRate,
  bool toneMapHdr,
});

Future<void> _deleteDirectory(Directory directory) async {
  try {
    if (await directory.exists()) await directory.delete(recursive: true);
  } on FileSystemException {
    // Cleanup is best effort.
  }
}

Future<void> _deleteQuietly(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } catch (_) {/* The working folder is removed with the result. */}
}

/// Paths compared for the purge: one separator, no trailing slash, and
/// case-insensitive on Windows.
String _comparablePath(String path) {
  var normalized = path.replaceAll('\\', '/');
  while (normalized.length > 1 && normalized.endsWith('/')) {
    normalized = normalized.substring(0, normalized.length - 1);
  }
  return Platform.isWindows ? normalized.toLowerCase() : normalized;
}

/// The fraction shown for one export. It never goes back.
class _ExportProgress {
  _ExportProgress(this.onProgress);

  final void Function(double fraction)? onProgress;
  var _reported = -1.0;

  void report(double fraction) {
    if (!fraction.isFinite) return;
    final value = fraction.clamp(0.0, 1.0).toDouble();
    if (value <= _reported) return;
    _reported = value;
    try {
      onProgress?.call(value);
    } catch (_) {/* A progress display must never stop the export. */}
  }

  /// Reports a render's media time against [durationSeconds], below 1.
  void Function(double seconds)? forDuration(double durationSeconds) {
    if (onProgress == null ||
        !durationSeconds.isFinite ||
        durationSeconds <= 0) {
      return null;
    }
    return (seconds) => report(math.min(.99, seconds / durationSeconds));
  }
}

/// Turns a clip editor project into one new MP4 on the phone. A single
/// trimmed piece is cut by the clip segmenter, which copies most of the
/// stream. Anything else (several pieces or clips, a crop) is rendered once:
/// on Android an SDR edit first tries the phone's own media engine (one
/// checked render, see [clipEditNativePlan]); then, or for HDR and on other
/// platforms, one FFmpeg pass: hardware H.264 first (tone-mapping HDR), then
/// hardware H.264 at up to 30 FPS without tone-mapping, then MPEG-4. Every
/// render is checked before it is used.
class FfmpegClipEditExporter {
  FfmpegClipEditExporter({
    TikTokVideoRunner? run,
    TikTokVideoProbe? probe,
    TikTokVideoProbe? probeOutput,
    UploaderClipSegmenter? segmentClip,
    Future<Media3CheckedRender?> Function()? findNativeRender,
    bool? isAndroid,
    bool? isIOS,
    Future<Directory> Function(String prefix)? createTemporaryDirectory,
    Directory? exportRoot,
    Future<Directory> Function()? supportDirectory,
    DateTime Function()? now,
    this.uploadMaxBytes = publishUploadMaxBytes,
    this.renderTimeout,
    this.probeTimeout = const Duration(seconds: 30),
    this.cancelTimeout = const Duration(seconds: 5),
    this.cancellationPollInterval = const Duration(milliseconds: 100),
    this.progressPollInterval = const Duration(milliseconds: 500),
    this.stallTimeout = publishRenderStallTimeout,
  })  : isAndroid = isAndroid ?? Platform.isAndroid,
        isIOS = isIOS ?? Platform.isIOS,
        _exportRootOverride = exportRoot,
        _supportDirectory = supportDirectory,
        _run = run ?? runTikTokVideo,
        _probe = probe ?? probeTikTokVideo,
        _probeOutput = probeOutput ??
            probe ??
            ((path) => probeTikTokVideo(path, countDecodedFrames: true)),
        _segmentClip = segmentClip ?? FastClipSegmenter().call,
        _findNativeRender = findNativeRender ?? defaultMedia3CheckedRender,
        _createTemporaryDirectory = createTemporaryDirectory,
        _now = now ?? DateTime.now;

  final bool isAndroid;
  final bool isIOS;

  /// Where working folders are made (by default) and old ones removed:
  /// [clipEditExportFolder] in the app support folder unless given.
  final Directory? _exportRootOverride;
  final Future<Directory> Function()? _supportDirectory;
  final int uploadMaxBytes;

  /// A fixed time for every render. Null (the default) scales each render
  /// with the edit, see [publishVideoRenderTimeout].
  final Duration? renderTimeout;
  final Duration probeTimeout;
  final Duration cancelTimeout;
  final Duration cancellationPollInterval;
  final Duration progressPollInterval;

  /// A render whose FFmpeg progress has not moved for this long is stopped
  /// and treated like one that ran out of time.
  final Duration stallTimeout;

  final TikTokVideoRunner _run;
  final TikTokVideoProbe _probe;
  final TikTokVideoProbe _probeOutput;
  final UploaderClipSegmenter _segmentClip;

  /// The phone's own checked render, asked for only for an SDR edit on
  /// Android; null (or a failure) means FFmpeg only. Defaults to
  /// [defaultMedia3CheckedRender].
  final Future<Media3CheckedRender?> Function() _findNativeRender;
  final Future<Directory> Function(String prefix)? _createTemporaryDirectory;
  final DateTime Function() _now;

  Future<ClipEditExportResult> call(ClipEditExportRequest request) async {
    _checkCancelled(request);
    final project = request.project;
    final progress = _ExportProgress(request.onProgress)..report(0);
    try {
      if (project.isOriginal) return await _original(project, progress);
      await _purgeStaleExports(project);
      _checkCancelled(request);
      if (project.pieces.length == 1 &&
          project.pieces.single.effectiveCrop == null) {
        final trimmed = await _trimOnly(request, progress);
        if (trimmed != null) return trimmed;
        _checkCancelled(request);
      }
      return await _render(request, progress);
    } on ClipEditExportException {
      rethrow;
    } catch (error) {
      // Callers only ever see this exporter's own error.
      throw isDeviceStorageFull(error) ? _storageFull : _failed;
    }
  }

  void _checkCancelled(ClipEditExportRequest request) {
    if (request.isCancelled?.call() ?? false) throw _cancelled;
  }

  /// Nothing to change: the seller's clip itself.
  Future<ClipEditExportResult> _original(
      ClipEditProject project, _ExportProgress progress) async {
    final source = project.sourceOf(project.pieces.single);
    final file = File(source.path);
    if (!await file.exists()) throw _failed;
    final result = ClipEditExportResult(
      file: file,
      fileName: source.name,
      sizeBytes: await file.length(),
      width: source.width,
      height: source.height,
      durationSeconds: source.durationSeconds,
    );
    progress.report(1);
    return result;
  }

  /// Cuts a single uncropped piece with the clip segmenter. Null when it
  /// could not, so the full render runs instead; a cancel throws.
  Future<ClipEditExportResult?> _trimOnly(
      ClipEditExportRequest request, _ExportProgress progress) async {
    final project = request.project;
    final piece = project.pieces.single;
    final source = project.sourceOf(piece);
    ClipSegmentBatchResult? batch;
    try {
      batch = await _segmentClip(ClipSegmentRequest(
        inputFile: File(source.path),
        fileName: source.name,
        ranges: [
          ClipSegmentRange(
            index: 0,
            startSeconds: piece.startSeconds,
            endSeconds: piece.endSeconds,
            minimumDurationSeconds: 0,
            maximumDurationSeconds: piece.durationSeconds + 1,
          ),
        ],
        isCancelled: request.isCancelled,
        onProgress: (completed, total) {
          if (total > 0) progress.report(math.min(.99, completed / total));
        },
        onPartProgress: (update) =>
            progress.report(math.min(.99, update.overallFraction)),
        displayWidth: source.width,
        displayHeight: source.height,
      ));
      _checkCancelled(request);
      final part = batch.parts.length == 1 ? batch.parts.single : null;
      if (part != null && await part.file.exists()) {
        final result = ClipEditExportResult(
          file: part.file,
          fileName: part.fileName,
          sizeBytes: await part.file.length(),
          width: part.metadata.width,
          height: part.metadata.height,
          durationSeconds: part.metadata.durationSeconds,
          cleanup: batch.cleanupTemporaryFiles,
        );
        progress.report(1);
        return result;
      }
    } on ClipSegmentException catch (error) {
      if (error.isCancelled) throw _cancelled;
      if (error.isStorageFull) throw _storageFull;
    } on ClipEditExportException {
      await _cleanupBatch(batch);
      rethrow;
    } catch (_) {
      // Any other failure falls back to the full render.
    }
    await _cleanupBatch(batch);
    _checkCancelled(request);
    return null;
  }

  Future<void> _cleanupBatch(ClipSegmentBatchResult? batch) async {
    try {
      await batch?.cleanupTemporaryFiles();
    } catch (_) {/* Leftovers are removed with stale folders. */}
  }

  Future<ClipEditExportResult> _render(
      ClipEditExportRequest request, _ExportProgress progress) async {
    final project = request.project;
    final directory = await (_createTemporaryDirectory ??
        _createExportDirectory)(clipEditExportDirectoryPrefix);
    // Create post may keep this export as its clip for as long as it stays
    // open; no later export of this run removes it as a leftover.
    keepWorkForThisRun(directory);
    try {
      final probes = <String, TikTokVideoMetadata>{};
      for (final piece in project.pieces) {
        final path = project.sourceOf(piece).path;
        if (!probes.containsKey(path)) {
          probes[path] = await _probeSource(path, request);
        }
      }
      final firstPiece = project.pieces.first;
      final firstSource = project.sourceOf(firstPiece);
      final firstProbe = probes[firstSource.path]!;
      final firstCrop = firstPiece.effectiveCrop;
      // The model's size is upright; a probe may miss a rotate flag.
      final canvas = project.canvasSize ??
          (
            width: firstProbe.width * (firstCrop?.width ?? 1),
            height: firstProbe.height * (firstCrop?.height ?? 1),
          );
      final size = clipEditOutputSize(canvas.width, canvas.height);
      final durationSeconds =
          project.pieces.fold(0.0, (sum, piece) => sum + _pieceSeconds(piece));
      if (size == null || durationSeconds <= 0) throw _failed;

      final inputs = <ClipEditExportInput>[];
      for (final piece in project.pieces) {
        final path = project.sourceOf(piece).path;
        final probe = probes[path]!;
        inputs.add(ClipEditExportInput(
          path: path,
          startSeconds: piece.startSeconds,
          durationSeconds: _pieceSeconds(piece),
          hasAudio: probe.hasAudio,
          isHdr: isHdrColorTransfer(probe.colorTransfer),
          crop: piece.effectiveCrop,
        ));
      }
      final anyHdr = inputs.any((input) => input.isHdr);
      final frameRate = targetFrameRate(
          averageFrameRate: firstProbe.averageFrameRate,
          realFrameRate: firstProbe.realFrameRate);
      final reducedRate = _reducedFrameRate(frameRate);
      final hardware = isAndroid
          ? ClipEditVideoEncoder.mediaCodec
          : ClipEditVideoEncoder.videoToolbox;
      final plans = <_RenderPlan>[
        if (isAndroid || isIOS) ...[
          (encoder: hardware, frameRate: frameRate, toneMapHdr: anyHdr),
          // Only when it differs from the first try.
          if (reducedRate != frameRate || anyHdr)
            (encoder: hardware, frameRate: reducedRate, toneMapHdr: false),
        ],
        (
          encoder: ClipEditVideoEncoder.mpeg4,
          frameRate: reducedRate,
          toneMapHdr: false,
        ),
      ];

      // Phones spend most of a render decoding: size the budget by the
      // largest and fastest source.
      final largest = probes.values
          .reduce((a, b) => a.width * a.height >= b.width * b.height ? a : b);
      final fastestRate = probes.values
          .map((probe) => probe.toPublishVideoSource(sizeBytes: 0).frameRate)
          .whereType<double>()
          .fold<double?>(null, (best, rate) => math.max(best ?? 0, rate));

      final fileName = clipEditExportFileName(firstSource.name);
      final separator = Platform.pathSeparator;
      final outputFile = File('${directory.path}$separator$fileName');
      if (isAndroid && !anyHdr) {
        final native = await _renderNative(
          request,
          progress,
          directory: directory,
          inputs: inputs,
          size: size,
          frameRate: frameRate,
          durationSeconds: durationSeconds,
          timeout: renderTimeout ??
              publishVideoRenderTimeout(
                durationSeconds: durationSeconds,
                width: size.width,
                height: size.height,
                frameRate: frameRate,
                inputWidth: largest.width,
                inputHeight: largest.height,
                inputFrameRate: fastestRate,
              ),
          outputFile: outputFile,
          fileName: fileName,
        );
        if (native != null) return native;
      }
      for (var index = 0; index < plans.length; index++) {
        final plan = plans[index];
        // Each render writes its own file, so a session that outlives its
        // cancel never overwrites a later one.
        final attemptFile =
            File('${directory.path}${separator}attempt-${index + 1}-$fileName');
        final progressFile = File('${attemptFile.path}.progress');
        try {
          final watch = FfmpegRenderWatch(
            progressFile: progressFile,
            pollInterval: progressPollInterval,
            stallTimeout: stallTimeout,
            onSeconds: progress.forDuration(durationSeconds),
          );
          bool succeeded;
          try {
            succeeded = await _bounded(
                () => _run(clipEditExportArguments(
                      inputs: inputs,
                      outputPath: attemptFile.path,
                      width: size.width,
                      height: size.height,
                      frameRate: plan.frameRate,
                      videoBitsPerSecond: _videoBitsPerSecond(size.width,
                          size.height, plan.frameRate, durationSeconds),
                      encoder: plan.encoder,
                      toneMapHdr: plan.toneMapHdr,
                      progressPath: progressFile.path,
                    )),
                renderTimeout ??
                    publishVideoRenderTimeout(
                      durationSeconds: durationSeconds,
                      width: size.width,
                      height: size.height,
                      frameRate: plan.frameRate,
                      inputWidth: largest.width,
                      inputHeight: largest.height,
                      inputFrameRate: fastestRate,
                      toneMap: plan.toneMapHdr && anyHdr,
                      // MPEG-4 is a software encode, slower than hardware.
                      costFactor:
                          plan.encoder == ClipEditVideoEncoder.mpeg4 ? 3 : 1,
                    ),
                request,
                watch: watch);
          } finally {
            await watch.stop();
            await _deleteQuietly(progressFile);
          }
          // Another render would run out of space too.
          if (!succeeded && await isStorageFullAt(directory)) {
            throw _storageFull;
          }
          if (succeeded &&
              await attemptFile.exists() &&
              await attemptFile.length() > 0) {
            final output = await _bounded(
                () => _probeOutput(attemptFile.path), probeTimeout, request);
            if (output != null && _isVerified(output, size, durationSeconds)) {
              final file = await attemptFile.rename(outputFile.path);
              final result = ClipEditExportResult(
                file: file,
                fileName: fileName,
                sizeBytes: await file.length(),
                width: output.width,
                height: output.height,
                durationSeconds: output.durationSeconds,
                cleanup: () => _deleteDirectory(directory),
              );
              _checkCancelled(request);
              progress.report(1);
              return result;
            }
          }
        } on ClipEditExportException {
          rethrow;
        } catch (_) {
          // A failed, unchecked, stalled or timed-out render moves on.
        }
        await _deleteQuietly(attemptFile);
      }
      throw _failed;
    } catch (_) {
      await _deleteDirectory(directory);
      rethrow;
    }
  }

  /// One render on the phone's own media engine, checked by it and then by
  /// [_isVerified]. Null when there is none or it failed, so the FFmpeg
  /// renders run as before (its file removed); a cancel throws and never
  /// falls back.
  Future<ClipEditExportResult?> _renderNative(
    ClipEditExportRequest request,
    _ExportProgress progress, {
    required Directory directory,
    required List<ClipEditExportInput> inputs,
    required ({int width, int height}) size,
    required int frameRate,
    required double durationSeconds,
    required Duration timeout,
    required File outputFile,
    required String fileName,
  }) async {
    Media3CheckedRender? render;
    try {
      render = await _findNativeRender();
    } catch (_) {
      render = null;
    }
    if (render == null) return null;
    _checkCancelled(request);
    final attemptFile = File(
        '${directory.absolute.path}${Platform.pathSeparator}native-$fileName');
    File? rendered;
    try {
      final plan = clipEditNativePlan(
        id: 'clip-edit-${_now().microsecondsSinceEpoch}',
        outputPath: attemptFile.path,
        inputs: inputs,
        width: size.width,
        height: size.height,
        frameRate: frameRate,
        videoBitsPerSecond: _videoBitsPerSecond(
            size.width, size.height, frameRate, durationSeconds),
        maxSizeBytes: uploadMaxBytes,
      );
      final outcome = await render(
        plan.request,
        plan.expect,
        isCancelled: request.isCancelled,
        onProgress: (fraction) => progress.report(math.min(.99, fraction)),
        timeout: timeout,
      );
      rendered = outcome.file;
      if (outcome.cancelled) throw _cancelled;
      _checkCancelled(request);
      // A file reported with a failure is never used.
      final file = outcome.failure == null ? rendered : null;
      if (file != null && await file.exists() && await file.length() > 0) {
        final output = await _bounded(
            () => _probeOutput(file.path), probeTimeout, request);
        if (output != null && _isVerified(output, size, durationSeconds)) {
          final finished = await file.rename(outputFile.path);
          final result = ClipEditExportResult(
            file: finished,
            fileName: fileName,
            sizeBytes: await finished.length(),
            width: output.width,
            height: output.height,
            durationSeconds: output.durationSeconds,
            cleanup: () => _deleteDirectory(directory),
          );
          _checkCancelled(request);
          progress.report(1);
          return result;
        }
      }
    } on ClipEditExportException {
      rethrow;
    } catch (_) {
      // A failed or rejected native render: FFmpeg renders instead.
    }
    if (rendered != null) await _deleteQuietly(rendered);
    await _deleteQuietly(attemptFile);
    _checkCancelled(request);
    return null;
  }

  /// A source must be measured: the render needs to know about its audio.
  Future<TikTokVideoMetadata> _probeSource(
      String path, ClipEditExportRequest request) async {
    if (!await File(path).exists()) throw _failed;
    TikTokVideoMetadata? metadata;
    try {
      metadata = await _bounded(() => _probe(path), probeTimeout, request);
    } on ClipEditExportException {
      rethrow;
    } catch (_) {
      metadata = null;
    }
    if (metadata == null) throw _failed;
    return metadata;
  }

  /// The publish cap for this frame and rate, lowered so the whole edit fits
  /// the upload limit. Rounded down to whole kilobits.
  int _videoBitsPerSecond(
      int width, int height, int frameRate, double durationSeconds) {
    var rate = publishVideoBitrateCap(
        width: width, height: height, frameRate: frameRate);
    final fit = publishVideoBitsPerSecondForFile(
      maxFileBytes: uploadMaxBytes,
      durationSeconds: durationSeconds,
      audioBitsPerSecond: publishAudioBitsPerSecond,
    );
    if (fit != null && fit < rate) rate = fit;
    return math.max(_minimumVideoBitsPerSecond, rate ~/ 1000 * 1000);
  }

  /// The render has video of the planned size, a sound track, and the
  /// edit's length.
  bool _isVerified(TikTokVideoMetadata output, ({int width, int height}) size,
      double durationSeconds) {
    final frames = output.decodedPrefixFrameCount;
    return output.width == size.width &&
        output.height == size.height &&
        output.durationSeconds.isFinite &&
        (output.durationSeconds - durationSeconds).abs() <=
            clipEditExportDurationToleranceSeconds &&
        output.hasAudio &&
        (frames == null || frames > 0);
  }

  /// The folder that holds every export's working folder.
  Future<Directory> _exportRoot() async =>
      _exportRootOverride ??
      await keptWorkRoot(clipEditExportFolder,
          supportDirectory: _supportDirectory);

  Future<Directory> _createExportDirectory(String prefix) async {
    final root = await _exportRoot();
    await root.create(recursive: true);
    return root.createTemp(prefix);
  }

  /// Removes export folders an earlier app run left untouched for
  /// [clipEditExportStaleAfter], judged by their newest file (or the folder
  /// itself while empty). A folder this run made is kept (Create post may
  /// still hold it as its clip), and so is a folder holding one of
  /// [project]'s clips: the seller may be editing an earlier export again.
  /// Never throws.
  Future<void> _purgeStaleExports(ClipEditProject project) async {
    try {
      final root = await _exportRoot();
      final sources = <String>{};
      for (final source in project.sources) {
        sources.add(_comparablePath(source.path));
        try {
          sources.add(
              _comparablePath(await File(source.path).resolveSymbolicLinks()));
        } catch (_) {/* A missing clip still matches by its path. */}
      }
      await removeStaleKeptWork(
        root,
        prefix: clipEditExportDirectoryPrefix,
        staleAfter: clipEditExportStaleAfter,
        now: _now(),
        keep: (folder) async {
          final folders = {_comparablePath(folder.path)};
          try {
            folders.add(_comparablePath(await folder.resolveSymbolicLinks()));
          } catch (_) {/* Compared by its listed path only. */}
          return sources.any(
              (path) => folders.any((folder) => path.startsWith('$folder/')));
        },
      );
    } catch (_) {
      // Removing leftovers is best effort; it never blocks an export.
    }
  }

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
  /// [ClipEditExportException] with [ClipEditExportException.isCancelled];
  /// running out of time, or [watch] seeing the render stall, throws
  /// [TimeoutException].
  Future<T> _bounded<T>(Future<TikTokVideoTask<T>> Function() start,
      Duration timeout, ClipEditExportRequest request,
      {FfmpegRenderWatch? watch}) async {
    _checkCancelled(request);
    TikTokVideoTask<T>? task;
    var stopped = false;
    final cancelled = Completer<T>();
    final timer = Timer.periodic(cancellationPollInterval, (_) {
      if ((request.isCancelled?.call() ?? false) && !cancelled.isCompleted) {
        cancelled.completeError(_cancelled);
      }
    });
    final operation = () async {
      final started = await start();
      task = started;
      if (stopped) {
        await _cancel(started);
        throw _cancelled;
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
}
