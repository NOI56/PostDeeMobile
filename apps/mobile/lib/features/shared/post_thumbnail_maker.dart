import 'dart:io';
import 'dart:typed_data';

import '../calendar/calendar_legacy_cover_frame.dart';

/// Makes the small still a post's tile shows, from the post's cover image or
/// one frame of its clip. Widget tests inject a fake so no native FFmpeg runs.
abstract interface class PostThumbnailMaker {
  /// A still from a signed cover image or video link. A cover image is read
  /// with [frameTimeMs] 0.
  Future<Uint8List?> fromRemote(
    Uri source, {
    int? frameTimeMs,
    bool Function()? isCurrent,
  });

  /// A still from a video file on this phone. Nothing is downloaded.
  Future<Uint8List?> fromLocalVideo(File video, {int? frameTimeMs});
}

/// Writes a 288x512 JPEG (about 20-40 KB) with FFmpeg: sharp enough for
/// Post details' preview and far smaller than the 1080x1920 cover.
class FfmpegPostThumbnailMaker implements PostThumbnailMaker {
  const FfmpegPostThumbnailMaker({
    this.frames = const FfmpegCalendarLegacyCoverFrame(
      outputWidth: stillWidth,
      outputHeight: stillHeight,
    ),
  });

  static const stillWidth = 288;
  static const stillHeight = 512;

  /// Without a chosen cover time, frame 0 is often black or a fade-in, so
  /// the still is taken 1 s in, like the paused frame Home showed before.
  static const autoFrameTimeMs = 1000;

  final FfmpegCalendarLegacyCoverFrame frames;

  @override
  Future<Uint8List?> fromRemote(
    Uri source, {
    int? frameTimeMs,
    bool Function()? isCurrent,
  }) =>
      _readFrame(
        frameTimeMs,
        (time) => frames.call(source, frameTimeMs: time, isCurrent: isCurrent),
      );

  @override
  Future<Uint8List?> fromLocalVideo(File video, {int? frameTimeMs}) =>
      _readFrame(
        frameTimeMs,
        (time) => frames.fromFile(video, frameTimeMs: time),
      );

  static Future<Uint8List?> _readFrame(
    int? chosen,
    Future<Uint8List?> Function(int frameTimeMs) read,
  ) async {
    if (chosen != null) return read(chosen);
    // A clip shorter than the automatic time has no frame there.
    return await read(autoFrameTimeMs) ?? await read(0);
  }
}
