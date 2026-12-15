import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit_config.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffprobe_session.dart';
import 'package:ffmpeg_kit_flutter_new_video/return_code.dart';
import 'package:flutter/services.dart';

import 'jpeg_image_size.dart';
import 'kept_work_directory.dart';
import 'picture_content_box.dart';
import 'publish_picture_shape.dart';
import 'publish_video_plan.dart';
import 'video_hdr_probe.dart';

/// Legacy: covers no longer carry text, so no font is ever drawn. Kept only
/// so drafts saved by earlier builds still load.
enum CoverFontFamily { prompt, anuphan }

/// `galleryImage` is legacy: the app no longer offers a gallery picker, but
/// drafts saved by earlier builds may still hold an imported cover image.
enum CoverSourceKind { videoFrame, galleryImage }

/// A cover is a single frame chosen from the video (owner decision
/// 2026-11-14): most destinations cannot take a custom cover image, so the
/// cover text and styling options were removed.
///
/// Only [coverFrameTimeMs] is used. The text and style fields are legacy
/// values from earlier builds. They stay so saved drafts keep loading (the
/// draft store requires them) and so an older build can still read a draft
/// saved by this one. New covers always use their defaults and the
/// processor never draws them.
class CoverDesign {
  const CoverDesign({
    this.coverFrameTimeMs = 0,
    this.text = '',
    this.fontFamily = CoverFontFamily.prompt,
    this.fontWeight = 800,
    this.fontSize = 52,
    this.textColor = const Color(0xFFFFFFFF),
    this.backgroundColor = const Color(0xB3000000),
    this.dx = 0.5,
    this.dy = 0.22,
  });

  final int coverFrameTimeMs;
  final String text;
  final CoverFontFamily fontFamily;
  final int fontWeight;
  final double fontSize;
  final Color textColor;
  final Color backgroundColor;
  final double dx;
  final double dy;

  CoverDesign copyWith({
    int? coverFrameTimeMs,
    String? text,
    CoverFontFamily? fontFamily,
    int? fontWeight,
    double? fontSize,
    Color? textColor,
    Color? backgroundColor,
    double? dx,
    double? dy,
  }) {
    return CoverDesign(
      coverFrameTimeMs: coverFrameTimeMs ?? this.coverFrameTimeMs,
      text: text ?? this.text,
      fontFamily: fontFamily ?? this.fontFamily,
      fontWeight: fontWeight ?? this.fontWeight,
      fontSize: fontSize ?? this.fontSize,
      textColor: textColor ?? this.textColor,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      dx: dx ?? this.dx,
      dy: dy ?? this.dy,
    );
  }
}

class CoverImageRequest {
  const CoverImageRequest({
    required this.videoFile,
    required this.fileName,
    required this.design,
    this.durationMs,
    this.sourceKind = CoverSourceKind.videoFrame,
    this.sourceImageFile,
    this.sourceImageName,
    this.fullFrame = false,
    this.pictureContent,
  });

  final File videoFile;
  final String fileName;
  final CoverDesign design;
  final int? durationMs;
  final CoverSourceKind sourceKind;
  final File? sourceImageFile;
  final String? sourceImageName;

  /// Keep the whole frame, scaled to fit within 1080x1920, instead of the
  /// 9:16 cover crop. Used for the clip preview, never for an uploaded cover.
  final bool fullFrame;

  /// The wide picture between black bars baked into the frame, when the
  /// post fills the screen from it: the frame is cut to that picture before
  /// the 9:16 cover crop, as the posted video is, so the cover has no bars
  /// either. Not used with [fullFrame] or an imported image.
  final PictureContentBox? pictureContent;
}

class CoverEditorResult {
  const CoverEditorResult({
    required this.localImagePath,
    required this.sizeBytes,
    required this.design,
    this.durationMs,
    this.imageBytes,
    this.sourceKind = CoverSourceKind.videoFrame,
    this.sourceImagePath,
    this.sourceImageName,
    this.pictureWidth,
    this.pictureHeight,
  }) : _temporaryFiles = null;

  CoverEditorResult._temporary({
    required this.localImagePath,
    required this.sizeBytes,
    required this.design,
    required Directory temporaryDirectory,
    required CoverWorkingDirectoryDeleter deleteWorkingDirectory,
    this.durationMs,
    required this.imageBytes,
    this.sourceKind = CoverSourceKind.videoFrame,
    this.sourceImagePath,
    this.sourceImageName,
    this.pictureWidth,
    this.pictureHeight,
  }) : _temporaryFiles = _CoverTemporaryFiles(
          temporaryDirectory,
          deleteWorkingDirectory,
        );

  final String localImagePath;
  final int sizeBytes;
  final CoverDesign design;
  final int? durationMs;
  final Uint8List? imageBytes;
  final CoverSourceKind sourceKind;
  final String? sourceImagePath;
  final String? sourceImageName;

  /// The size of a full-frame still ([CoverImageRequest.fullFrame]) as
  /// FFmpeg wrote it: the clip's picture turned and in square pixels, fitted
  /// within 1080x1920. Null for a cover crop or when the processor did not
  /// say.
  final int? pictureWidth;
  final int? pictureHeight;
  final _CoverTemporaryFiles? _temporaryFiles;

  int get coverFrameTimeMs => design.coverFrameTimeMs;
  File get imageFile => File(localImagePath);
  File? get sourceImageFile =>
      sourceImagePath == null ? null : File(sourceImagePath!);

  CoverFileLease? retainTemporaryFiles() => _temporaryFiles?.retain();

  Future<void> cleanupTemporaryFiles() =>
      _temporaryFiles?.requestCleanup() ?? Future<void>.value();
}

class CoverFileLease {
  CoverFileLease._(this._owner);

  _CoverTemporaryFiles? _owner;

  Future<void> release() {
    final owner = _owner;
    _owner = null;
    return owner?.release() ?? Future<void>.value();
  }
}

class _CoverTemporaryFiles {
  _CoverTemporaryFiles(this.directory, this.deleteDirectory);

  final Directory directory;
  final CoverWorkingDirectoryDeleter deleteDirectory;
  int _activeLeases = 0;
  bool _cleanupRequested = false;
  Future<void>? _cleanupFuture;

  CoverFileLease retain() {
    _activeLeases += 1;
    return CoverFileLease._(this);
  }

  Future<void> requestCleanup() {
    _cleanupRequested = true;
    return _deleteIfReady();
  }

  Future<void> release() {
    if (_activeLeases > 0) _activeLeases -= 1;
    return _deleteIfReady();
  }

  Future<void> _deleteIfReady() {
    if (!_cleanupRequested || _activeLeases > 0) {
      return Future<void>.value();
    }
    return _cleanupFuture ??= deleteDirectory(directory);
  }
}

typedef CoverImageProcessor = Future<CoverEditorResult> Function(
  CoverImageRequest request,
);
typedef CoverCommandRunner = Future<bool> Function(List<String> arguments);

/// Finds when the last video frame at or before [beforeMs] starts, in
/// milliseconds on the timeline `-ss` uses. Null when it cannot tell.
typedef CoverLastFrameProbe = Future<int?> Function(
  File videoFile,
  int beforeMs,
);
typedef CoverWorkingDirectoryCreator = Future<Directory> Function();
typedef CoverWorkingDirectoryDeleter = Future<void> Function(
  Directory directory,
);

/// The app support folder's folder that holds cover working folders. Create
/// post keeps the chosen cover until a save or a send copies it into the
/// draft, and both fail when its file is gone, so it must not be in the OS
/// cache folder, which Android empties whenever storage runs low (see
/// `kept_work_directory.dart`).
const coverWorkFolder = 'cover-work';

/// Every cover working folder starts with this.
const coverWorkDirectoryPrefix = 'postdee-cover-';

/// A cover working folder an earlier app run left, untouched for this long,
/// is a leftover, removed before the next cover is made. A folder this run
/// made is never removed this way.
const coverWorkStaleAfter = Duration(hours: 24);

/// A new cover working folder in [coverWorkFolder].
Future<Directory> createCoverWorkDirectory(
        {Future<Directory> Function()? supportDirectory,
        DateTime Function()? now}) =>
    createKeptWorkDirectory(
      folder: coverWorkFolder,
      prefix: coverWorkDirectoryPrefix,
      staleAfter: coverWorkStaleAfter,
      supportDirectory: supportDirectory,
      now: now,
    );

/// Removes cover folders an earlier app run left, once per run, when Create
/// post opens.
Future<void> removeStaleCoverWorkOncePerRun(
        {Future<Directory> Function()? supportDirectory,
        DateTime Function()? now}) =>
    removeStaleKeptWorkOncePerRun(
      folder: coverWorkFolder,
      prefix: coverWorkDirectoryPrefix,
      staleAfter: coverWorkStaleAfter,
      supportDirectory: supportDirectory,
      now: now,
    );

class CoverImageException implements Exception {
  const CoverImageException(this.message);

  final String message;

  @override
  String toString() => message;
}

const coverFrameEndMarginMs = 100;

int maxSelectableCoverFrameTimeMs(int durationMs) {
  if (durationMs <= 1) return 0;
  if (durationMs <= coverFrameEndMarginMs) return durationMs - 1;
  return durationMs - coverFrameEndMarginMs;
}

int clampCoverFrameTimeMs(int requestedMs, {required int durationMs}) =>
    requestedMs.clamp(0, maxSelectableCoverFrameTimeMs(durationMs));

/// How far before the chosen time [probeCoverLastFrameMs] reads packets.
/// The gap between a clip's player duration and its last frame is normally
/// well under a second; reading only packet headers keeps this cheap.
const coverLastFrameSearchWindowMs = 5000;

/// Reads the FFprobe JSON written by [probeCoverLastFrameMs]: the latest video
/// packet at or before [beforeMs], measured from the file start time because
/// an input `-ss` counts from there. Null when no usable packet was read.
int? lastCoverFrameMsFromProbe(Object? decoded, {required int beforeMs}) {
  if (decoded is! Map) return null;
  final format = decoded['format'];
  final startSeconds =
      format is Map ? double.tryParse('${format['start_time']}') ?? 0.0 : 0.0;
  final packets = decoded['packets'];
  if (packets is! List) return null;
  int? latestMs;
  for (final packet in packets) {
    if (packet is! Map) continue;
    final ptsSeconds = double.tryParse('${packet['pts_time']}');
    if (ptsSeconds == null || !ptsSeconds.isFinite) continue;
    final frameMs = ((ptsSeconds - startSeconds) * 1000).floor();
    if (frameMs < 0 || frameMs > beforeMs) continue;
    if (latestMs == null || frameMs > latestMs) latestMs = frameMs;
  }
  return latestMs;
}

/// Default [CoverLastFrameProbe]: reads only the video packet timestamps of
/// the last few seconds before [beforeMs] (no decoding).
Future<int?> probeCoverLastFrameMs(File videoFile, int beforeMs) async {
  int? sessionId;
  try {
    final windowStartMs = beforeMs - coverLastFrameSearchWindowMs;
    final session = await FFprobeSession.create([
      '-v',
      'error',
      '-select_streams',
      'v:0',
      '-read_intervals',
      '${((windowStartMs < 0 ? 0 : windowStartMs) / 1000).toStringAsFixed(3)}%',
      '-show_entries',
      'packet=pts_time:format=start_time',
      '-print_format',
      'json',
      '-i',
      videoFile.path,
    ]);
    sessionId = session.getSessionId();
    await FFmpegKitConfig.ffprobeExecute(session)
        .timeout(const Duration(seconds: 10));
    if (!ReturnCode.isSuccess(await session.getReturnCode())) return null;
    final output = await session.getOutput();
    if (output == null || output.length > 1048576) return null;
    return lastCoverFrameMsFromProbe(jsonDecode(output), beforeMs: beforeMs);
  } catch (_) {
    final id = sessionId;
    if (id != null) {
      // Best effort: stop a probe that outlived its timeout.
      unawaited(FFmpegKit.cancel(id).catchError((Object _) {}));
    }
    return null;
  }
}

/// Renders one 1080x1920 JPEG: the chosen video frame, or a legacy imported
/// image, cropped to 9:16. Nothing is drawn on top of it. With [fullFrame]
/// the whole frame is kept instead, scaled to fit within 1080x1920.
///
/// With [pictureContent] a video frame is first cut to that picture between
/// black bars, as the posted video is when it fills the screen from it.
///
/// With [toneMapHdr] a video frame of an HDR (PQ or HLG) clip is first
/// tone-mapped to SDR BT.709 exactly like the posted video, so the cover a
/// destination shows matches the clip instead of looking pale. An imported
/// image is never tone-mapped.
List<String> buildCoverImageArguments({
  required String inputPath,
  required String outputPath,
  required CoverDesign design,
  int? durationMs,
  int jpegQuality = 3,
  CoverSourceKind sourceKind = CoverSourceKind.videoFrame,
  bool fullFrame = false,
  bool toneMapHdr = false,
  PictureContentBox? pictureContent,
}) {
  final filters = [
    if (toneMapHdr && sourceKind == CoverSourceKind.videoFrame)
      publishHdrToneMapFilter,
    // A frame stored in non-square pixels is drawn the shape viewers see
    // before it is fitted or cropped; an image's pixels are square.
    if (sourceKind == CoverSourceKind.videoFrame) publishSquarePixelsFilter,
    if (pictureContent != null &&
        !fullFrame &&
        sourceKind == CoverSourceKind.videoFrame)
      pictureContentCropFilter(pictureContent),
    if (fullFrame)
      'scale=1080:1920:force_original_aspect_ratio=decrease'
          ':force_divisible_by=2'
    else ...const [
      'scale=1080:1920:force_original_aspect_ratio=increase',
      'crop=1080:1920',
    ],
  ];

  return [
    '-y',
    if (sourceKind == CoverSourceKind.videoFrame) ...[
      // Seek on the input. As an output option, -ss decoded and dropped every
      // frame before the chosen time, so a frame near the end of a long
      // 1080p60 phone clip took tens of seconds. As an input option FFmpeg
      // jumps to the nearest earlier keyframe, and its default accurate seek
      // (we decode, so it stays on) drops only the frames up to the chosen
      // time: the picture is the same frame, found in well under a second.
      '-ss',
      ((durationMs == null
                  ? design.coverFrameTimeMs.clamp(0, 86400000)
                  : clampCoverFrameTimeMs(
                      design.coverFrameTimeMs,
                      durationMs: durationMs,
                    )) /
              1000)
          .toStringAsFixed(3),
    ],
    '-i',
    inputPath,
    '-frames:v',
    '1',
    '-vf',
    filters.join(','),
    '-an',
    '-q:v',
    jpegQuality.clamp(2, 10).toString(),
    outputPath,
  ];
}

class FfmpegCoverImageProcessor {
  FfmpegCoverImageProcessor({
    CoverCommandRunner? runCommand,
    CoverLastFrameProbe? probeLastFrame,
    VideoHdrProbe? probeHdr,
    CoverWorkingDirectoryCreator? createWorkingDirectory,
    CoverWorkingDirectoryDeleter? deleteWorkingDirectory,
    Future<Directory> Function()? supportDirectory,
  })  : _runCommand = runCommand ?? _runFfmpegCommand,
        _probeLastFrame = probeLastFrame ?? probeCoverLastFrameMs,
        _probeHdr = probeHdr ?? probeVideoIsHdr,
        _createWorkingDirectory = createWorkingDirectory ??
            (() =>
                createCoverWorkDirectory(supportDirectory: supportDirectory)),
        _deleteWorkingDirectory =
            deleteWorkingDirectory ?? _deleteDirectoryBestEffort;

  final CoverCommandRunner _runCommand;
  final CoverLastFrameProbe _probeLastFrame;
  final VideoHdrProbe _probeHdr;
  final CoverWorkingDirectoryCreator _createWorkingDirectory;
  final CoverWorkingDirectoryDeleter _deleteWorkingDirectory;

  static const maxCoverImageBytes = 2 * 1024 * 1024;

  Future<CoverEditorResult> call(CoverImageRequest request) async {
    if (!await request.videoFile.exists()) {
      throw const CoverImageException('ไม่พบไฟล์วิดีโอสำหรับสร้างหน้าปก กรุณาเลือกวิดีโออีกครั้ง');
    }

    final sourceImageFile = request.sourceImageFile;
    if (request.sourceKind == CoverSourceKind.galleryImage &&
        (sourceImageFile == null ||
            !await sourceImageFile.exists() ||
            await sourceImageFile.length() < 1)) {
      throw const CoverImageException('ไม่พบหน้าปก กรุณาเลือกรูปใหม่');
    }

    // Only a video frame can be HDR; an imported image is used as it is.
    var toneMapHdr = request.sourceKind == CoverSourceKind.videoFrame &&
        await _probeHdrSafely(request.videoFile);

    final workingDirectory = await _createWorkingDirectory();
    try {
      if (!await workingDirectory.exists()) {
        await workingDirectory.create(recursive: true);
      }
      final durationMs = request.durationMs;
      // Keep only the frame time. A design saved by an earlier build may
      // still carry cover text; it is neither drawn nor carried forward.
      final design = CoverDesign(
        coverFrameTimeMs: durationMs == null
            ? request.design.coverFrameTimeMs
            : clampCoverFrameTimeMs(
                request.design.coverFrameTimeMs,
                durationMs: durationMs,
              ),
      );
      final separator = Platform.pathSeparator;
      var renderInputFile = request.videoFile;
      String? ownedSourceImagePath;
      String? sourceImageName;
      if (request.sourceKind == CoverSourceKind.galleryImage) {
        final sourceFileName = _fileName(sourceImageFile!.path);
        final requestedSourceName = request.sourceImageName?.trim() ?? '';
        sourceImageName = requestedSourceName.isEmpty
            ? sourceFileName
            : _fileName(requestedSourceName);
        if (sourceImageName.isEmpty) {
          sourceImageName = sourceFileName;
        }
        final ownedSourceImage = File(
          '${workingDirectory.path}${separator}postdee_cover_source'
          '${_fileExtension(sourceFileName)}',
        );
        await sourceImageFile.copy(ownedSourceImage.path);
        renderInputFile = ownedSourceImage;
        ownedSourceImagePath = ownedSourceImage.path;
      }
      final outputFile = File(
        '${workingDirectory.path}${separator}postdee_cover.jpg',
      );
      var renderedDesign = design;
      Future<bool> render({int jpegQuality = 3}) => _runCommand(
            buildCoverImageArguments(
              inputPath: renderInputFile.path,
              outputPath: outputFile.path,
              design: renderedDesign,
              durationMs: durationMs,
              jpegQuality: jpegQuality,
              sourceKind: request.sourceKind,
              fullFrame: request.fullFrame,
              toneMapHdr: toneMapHdr,
              pictureContent: request.pictureContent,
            ),
          );
      Future<bool> wroteImage(bool succeeded) async =>
          succeeded &&
          await outputFile.exists() &&
          await outputFile.length() > 0;
      // A cover is never lost to the tone-map: when the tone-mapped render
      // writes nothing but today's plain render works, keep the plain one
      // (and use it for every later retry).
      Future<bool> renderFrame() async {
        final succeeded = await render();
        if (!toneMapHdr || await wroteImage(succeeded)) return succeeded;
        toneMapHdr = false;
        final plainSucceeded = await render();
        if (await wroteImage(plainSucceeded)) return plainSucceeded;
        // Both failed, so the frame time is the likely cause: let the
        // last-frame retry try the tone-map again.
        toneMapHdr = true;
        return plainSucceeded;
      }

      var succeeded = await renderFrame();

      final requestedMs = design.coverFrameTimeMs;
      if (request.sourceKind == CoverSourceKind.videoFrame &&
          requestedMs > 0 &&
          !await wroteImage(succeeded)) {
        // The player's duration can run past the last video frame (a slower
        // final frame in variable-frame-rate video, or audio longer than the
        // picture), so the end of the slider may have no frame at or after
        // it and FFmpeg writes nothing. The picture shown there is the last
        // frame: render that one.
        final lastFrameMs = await _probeLastFrame(renderInputFile, requestedMs);
        if (lastFrameMs != null &&
            lastFrameMs >= 0 &&
            lastFrameMs < requestedMs) {
          renderedDesign = CoverDesign(coverFrameTimeMs: lastFrameMs);
          succeeded = await renderFrame();
        }
      }

      if (succeeded &&
          await outputFile.exists() &&
          await outputFile.length() > maxCoverImageBytes) {
        succeeded = await render(jpegQuality: 6);
      }

      if (!succeeded ||
          !await outputFile.exists() ||
          await outputFile.length() < 1 ||
          await outputFile.length() > maxCoverImageBytes) {
        throw const CoverImageException(
          'สร้างหน้าปกไม่สำเร็จ กรุณาเลือกเฟรมหรือรูปอื่น',
        );
      }

      final imageBytes = await outputFile.readAsBytes();
      // A full-frame still keeps the clip's real shape, which the composer
      // checks its read size against.
      final pictureSize = request.fullFrame &&
              request.sourceKind == CoverSourceKind.videoFrame
          ? readJpegImageSize(imageBytes)
          : null;
      return CoverEditorResult._temporary(
        pictureWidth: pictureSize?.width,
        pictureHeight: pictureSize?.height,
        localImagePath: outputFile.path,
        sizeBytes: imageBytes.length,
        design: renderedDesign,
        durationMs: durationMs,
        imageBytes: imageBytes,
        temporaryDirectory: workingDirectory,
        deleteWorkingDirectory: _deleteWorkingDirectory,
        sourceKind: request.sourceKind,
        sourceImagePath: ownedSourceImagePath,
        sourceImageName: sourceImageName,
      );
    } catch (_) {
      await _deleteWorkingDirectory(workingDirectory);
      rethrow;
    }
  }

  Future<bool> _probeHdrSafely(File videoFile) async {
    try {
      return await _probeHdr(videoFile);
    } catch (_) {
      return false;
    }
  }

  String _fileName(String assetPath) => assetPath.split(RegExp(r'[\\/]')).last;

  String _fileExtension(String fileName) {
    final dotIndex = fileName.lastIndexOf('.');
    if (dotIndex < 0 || dotIndex == fileName.length - 1) return '';
    final extension = fileName.substring(dotIndex).toLowerCase();
    return RegExp(r'^\.[a-z0-9]{1,10}$').hasMatch(extension) ? extension : '';
  }

  static Future<bool> _runFfmpegCommand(List<String> arguments) async {
    final session = await FFmpegKit.executeWithArguments(arguments);
    return ReturnCode.isSuccess(await session.getReturnCode());
  }
}

Future<void> _deleteDirectoryBestEffort(Directory directory) async {
  const attempts = 8;
  for (var attempt = 0; attempt < attempts; attempt += 1) {
    try {
      if (!await directory.exists()) return;
      await directory.delete(recursive: true);
      return;
    } on FileSystemException {
      if (attempt == attempts - 1) return;
      // Windows image decoders can retain a just-evicted file handle briefly.
      // Keep retries bounded so cleanup never delays publishing indefinitely.
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }
}
