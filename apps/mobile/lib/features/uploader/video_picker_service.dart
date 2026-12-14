import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_video/ffprobe_kit.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import 'publish_picture_shape.dart';

typedef UploaderVideoPicker = Future<PickedVideoFile?> Function();
typedef VideoMetadataReader =
    Future<VideoDimensions?> Function(String videoPath);

const _videoMetadataReadAttempts = 2;
const _defaultVideoMetadataRetryDelay = Duration(milliseconds: 200);

class VideoDimensions {
  const VideoDimensions({
    required this.width,
    required this.height,
    this.durationSeconds,
  });

  final int width;
  final int height;
  final double? durationSeconds;
}

bool isVerticalNineBySixteen({required int width, required int height}) {
  if (width < 1 || height < 1 || height <= width) return false;

  final expectedHeight = width * 16 / 9;
  final tolerance = expectedHeight * 0.02;
  return (height - expectedHeight).abs() <= tolerance;
}

/// A common clip shape for [width] x [height] within 2 percent, such as
/// "9:16", "16:9" or "1:1", else null.
String? namedVideoAspectRatio({required int width, required int height}) {
  if (width < 1 || height < 1) return null;
  const ratios = [(9, 16), (16, 9), (1, 1), (4, 5), (5, 4), (3, 4), (4, 3)];
  for (final (ratioWidth, ratioHeight) in ratios) {
    final expectedHeight = width * ratioHeight / ratioWidth;
    if ((height - expectedHeight).abs() <= expectedHeight * 0.02) {
      return '$ratioWidth:$ratioHeight';
    }
  }
  return null;
}

/// The clip's real shape for a ratio badge: a common ratio, else its size
/// such as "1080×2400".
String videoAspectLabel({required int width, required int height}) =>
    namedVideoAspectRatio(width: width, height: height) ?? '$width×$height';

/// The clip length the app works with: the video track's own duration, or the
/// file's when the track has none. Phone recordings often keep audio a few
/// frames past the last video frame, so the file can be longer than the
/// video. Clip splitting and publish checks read the video track
/// (`readPublishMediaMetadata`), and a split planned on the longer file length
/// asked for a last part past the end of the video, which always failed.
double? preferredVideoDurationSeconds({
  required Object? formatDuration,
  required Map<dynamic, dynamic>? videoStreamProperties,
}) {
  double? positive(Object? value) {
    final parsed = value is num
        ? value.toDouble()
        : double.tryParse('${value ?? ''}'.trim());
    return parsed != null && parsed.isFinite && parsed > 0 ? parsed : null;
  }

  return positive(videoStreamProperties?['duration']) ??
      positive(formatDuration);
}

/// The picture's size as viewers see it: the stored [width] x [height] in
/// square pixels ([squarePixelVideoSize] with the stream's
/// `sample_aspect_ratio`), then turned by the stream's rotation.
VideoDimensions displayOrientedVideoDimensions({
  required int width,
  required int height,
  Map<dynamic, dynamic>? streamProperties,
  double? durationSeconds,
}) {
  final square = squarePixelVideoSize(
      width, height, readVideoPixelAspectRatio(streamProperties));
  final rotation = _readVideoRotationDegrees(streamProperties);
  final normalizedRotation = ((rotation.round() % 360) + 360) % 360;
  final swapsDimensions = normalizedRotation == 90 || normalizedRotation == 270;

  return VideoDimensions(
    width: swapsDimensions ? square.height : square.width,
    height: swapsDimensions ? square.width : square.height,
    durationSeconds: durationSeconds,
  );
}

/// Resolves the dimensions viewers see when FFprobe omits an MP4 display
/// matrix. Android's video player reports a display-oriented size, while the
/// encoded stream may still look landscape for a portrait phone recording.
Future<VideoDimensions> resolveVideoDimensionsForDisplay({
  required String videoPath,
  required int width,
  required int height,
  required Map<dynamic, dynamic>? streamProperties,
  required VideoMetadataReader readDisplayDimensions,
  double? durationSeconds,
}) async {
  final ffprobeDimensions = displayOrientedVideoDimensions(
    width: width,
    height: height,
    streamProperties: streamProperties,
    durationSeconds: durationSeconds,
  );

  // A picture in non-square pixels has its shape from FFprobe's pixel ratio,
  // which the player's size leaves out, so the player is not asked.
  if (_readVideoRotationDegreesOrNull(streamProperties) != null ||
      readVideoPixelAspectRatio(streamProperties) != null ||
      width <= height) {
    return ffprobeDimensions;
  }

  try {
    final displayDimensions = await readDisplayDimensions(videoPath);
    if (displayDimensions != null &&
        displayDimensions.width > 0 &&
        displayDimensions.height > 0) {
      return VideoDimensions(
        width: displayDimensions.width,
        height: displayDimensions.height,
        durationSeconds: durationSeconds,
      );
    }
  } catch (_) {
    // FFprobe dimensions remain useful when the player cannot initialize.
  }

  return ffprobeDimensions;
}

double _readVideoRotationDegrees(Map<dynamic, dynamic>? streamProperties) {
  return _readVideoRotationDegreesOrNull(streamProperties) ?? 0;
}

double? _readVideoRotationDegreesOrNull(
  Map<dynamic, dynamic>? streamProperties,
) {
  if (streamProperties == null) return null;

  final directRotation = _readRotationNumber(
    streamProperties['rotation'] ?? streamProperties['rotation_angle'],
  );
  if (directRotation != null) return directRotation;

  final sideData = streamProperties['side_data_list'];
  if (sideData is List) {
    for (final entry in sideData) {
      if (entry is Map) {
        final rotation = _readRotationNumber(
          entry['rotation'] ?? entry['rotation_angle'],
        );
        if (rotation != null) {
          return rotation;
        }
      }
    }
  }

  final tags = streamProperties['tags'];
  if (tags is Map) {
    return _readRotationNumber(tags['rotate'] ?? tags['rotation']);
  }
  return null;
}

double? _readRotationNumber(dynamic value) {
  if (value is num) {
    return value.toDouble();
  }
  return value is String ? double.tryParse(value.trim()) : null;
}

/// Whether FFprobe stream properties describe a picture stored in the file
/// (cover art, `disposition.attached_pic`) rather than its video. FFprobe
/// lists such a picture as a video stream, and it can come before the video;
/// its size is not the clip's. The posting check skips it the same way
/// (`readPublishMediaMetadata`).
bool isAttachedPictureStream(Map<dynamic, dynamic>? streamProperties) {
  final disposition = streamProperties?['disposition'];
  return disposition is Map && '${disposition['attached_pic']}' == '1';
}

class VideoMetadataException implements Exception {
  const VideoMetadataException([this.message = 'อ่านขนาดวิดีโอไม่ได้']);

  final String message;

  @override
  String toString() => message;
}

class VideoPlayerDisplayDimensionsReader {
  const VideoPlayerDisplayDimensionsReader();

  Future<VideoDimensions?> call(String videoPath) async {
    final controller = VideoPlayerController.file(File(videoPath));
    try {
      await controller.initialize();
      final size = controller.value.size;
      final width = size.width.round();
      final height = size.height.round();
      if (width < 1 || height < 1) return null;

      return VideoDimensions(width: width, height: height);
    } finally {
      await controller.dispose();
    }
  }
}

class FfmpegVideoMetadataReader {
  const FfmpegVideoMetadataReader({this.readDisplayDimensions});

  final VideoMetadataReader? readDisplayDimensions;

  Future<VideoDimensions?> call(String videoPath) async {
    try {
      final session = await FFprobeKit.getMediaInformation(videoPath);
      final mediaInformation = session.getMediaInformation();

      if (mediaInformation == null) {
        return null;
      }

      final rawDuration = mediaInformation.getDuration();

      for (final stream in mediaInformation.getStreams()) {
        if (stream.getType() != 'video') {
          continue;
        }

        final width = stream.getWidth();
        final height = stream.getHeight();

        if (width == null || height == null || width < 1 || height < 1) {
          continue;
        }

        final streamProperties = stream.getAllProperties();
        if (isAttachedPictureStream(streamProperties)) continue;
        return await resolveVideoDimensionsForDisplay(
          videoPath: videoPath,
          width: width,
          height: height,
          streamProperties: streamProperties,
          durationSeconds: preferredVideoDurationSeconds(
            formatDuration: rawDuration,
            videoStreamProperties: streamProperties,
          ),
          readDisplayDimensions:
              readDisplayDimensions ??
              const VideoPlayerDisplayDimensionsReader().call,
        );
      }

      return null;
    } catch (_) {
      throw const VideoMetadataException();
    }
  }
}

class PickedVideoFile {
  const PickedVideoFile({
    required this.name,
    required this.path,
    required this.sizeBytes,
    this.width,
    this.height,
    this.durationSeconds,
  });

  final String name;
  final String path;
  final int sizeBytes;
  final int? width;
  final int? height;
  final double? durationSeconds;
}

class GalleryVideoPicker {
  GalleryVideoPicker({
    ImagePicker? imagePicker,
    VideoMetadataReader? readVideoDimensions,
    Duration metadataRetryDelay = _defaultVideoMetadataRetryDelay,
  }) : _imagePicker = imagePicker ?? ImagePicker(),
       _readVideoDimensions =
           readVideoDimensions ?? const FfmpegVideoMetadataReader().call,
       _metadataRetryDelay = metadataRetryDelay;

  final ImagePicker _imagePicker;
  final VideoMetadataReader _readVideoDimensions;
  final Duration _metadataRetryDelay;

  Future<PickedVideoFile?> pickVideo() async {
    final video = await _imagePicker.pickVideo(source: ImageSource.gallery);

    if (video == null) {
      return null;
    }

    final dimensions = await readVideoMetadataWithRetry(
      video.path,
      readVideoDimensions: _readVideoDimensions,
      retryDelay: _metadataRetryDelay,
    );

    return PickedVideoFile(
      name: video.name,
      path: video.path,
      sizeBytes: await video.length(),
      width: dimensions?.width,
      height: dimensions?.height,
      durationSeconds: dimensions?.durationSeconds,
    );
  }
}

/// Reads a picked clip's size and length, trying once more when the length is
/// missing or the read fails. Returns what it could read, or null.
Future<VideoDimensions?> readVideoMetadataWithRetry(
  String videoPath, {
  required VideoMetadataReader readVideoDimensions,
  Duration retryDelay = _defaultVideoMetadataRetryDelay,
}) async {
  VideoDimensions? partialDimensions;
  for (var attempt = 1; attempt <= _videoMetadataReadAttempts; attempt += 1) {
    try {
      final dimensions = await readVideoDimensions(videoPath);
      if (dimensions != null &&
          _hasUsableDuration(dimensions.durationSeconds)) {
        return dimensions;
      }
      partialDimensions ??= dimensions;
    } on VideoMetadataException {
      // A native FFprobe session can fail briefly after gallery selection.
    }
    if (attempt < _videoMetadataReadAttempts && retryDelay != Duration.zero) {
      await Future<void>.delayed(retryDelay);
    }
  }
  return partialDimensions;
}

bool _hasUsableDuration(double? durationSeconds) =>
    durationSeconds != null && durationSeconds.isFinite && durationSeconds > 0;
