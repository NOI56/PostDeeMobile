import 'dart:async';
import 'dart:ui' show Size;

import 'package:file_selector/file_selector.dart';
import 'package:video_player/video_player.dart';

/// The largest video `POST /uploads` accepts (500 MiB).
const webVideoMaxBytes = 500 * 1024 * 1024;

/// Opens the browser's file chooser for one video. Null when closed.
typedef WebVideoFilePicker = Future<XFile?> Function();

/// Reads a picked video's length and frame size.
typedef WebVideoProber = Future<WebVideoProbe> Function(XFile file);

/// What the browser could read from a picked video.
class WebVideoProbe {
  const WebVideoProbe({
    required this.duration,
    this.size,
    this.controller,
  });

  final Duration duration;

  /// Frame size in pixels, when the browser reported one.
  final Size? size;

  /// The initialized player used for reading, kept for the preview. The
  /// composer owns it and disposes it when the video changes or the page
  /// closes. Null in tests and when no preview can be shown.
  final VideoPlayerController? controller;

  double get durationSeconds => duration.inMicroseconds / 1000000;
}

/// Thrown when the browser could not open the video at all.
class WebVideoProbeException implements Exception {
  const WebVideoProbeException();
}

/// The server's two accepted video types, from the browser's MIME type or,
/// when the browser leaves it blank, the file name. Null for anything else
/// (WebM, MKV, AVI ...), which `POST /uploads` refuses.
String? webVideoContentType(XFile file) {
  final mime = file.mimeType?.trim().toLowerCase() ?? '';
  if (mime == 'video/mp4') return 'video/mp4';
  if (mime == 'video/quicktime') return 'video/quicktime';
  if (mime.isNotEmpty && mime != 'application/octet-stream') return null;
  final name = file.name.toLowerCase();
  if (name.endsWith('.mp4') || name.endsWith('.m4v')) return 'video/mp4';
  if (name.endsWith('.mov')) return 'video/quicktime';
  return null;
}

/// Opens the file chooser filtered to MP4 and MOV. On the web the returned
/// [XFile.path] is a `blob:` URL; the bytes stay in the browser until an
/// upload reads them one range at a time.
Future<XFile?> pickWebVideoFile() => openFile(acceptedTypeGroups: const [
      XTypeGroup(
        label: 'video',
        extensions: ['mp4', 'mov', 'm4v'],
        mimeTypes: ['video/mp4', 'video/quicktime'],
        uniformTypeIdentifiers: ['public.mpeg-4', 'com.apple.quicktime-movie'],
      ),
    ]);

/// Opens [file] in a browser video element to read its length and size.
///
/// `VideoPlayerController.file` does not exist on the web, so the player
/// reads the picked file's `blob:` URL. The bytes are never copied into Dart
/// memory. A codec the browser cannot play fails with
/// [WebVideoProbeException]; the frame rate and codec cannot be read here.
Future<WebVideoProbe> probeWebVideo(XFile file) async {
  final controller = VideoPlayerController.networkUrl(Uri.parse(file.path));
  try {
    await controller.initialize().timeout(const Duration(seconds: 20));
    final value = controller.value;
    if (value.hasError || value.duration <= Duration.zero) {
      throw const WebVideoProbeException();
    }
    final size = value.size;
    return WebVideoProbe(
      duration: value.duration,
      size: size.width > 0 && size.height > 0 ? size : null,
      controller: controller,
    );
  } catch (_) {
    unawaited(controller.dispose());
    throw const WebVideoProbeException();
  }
}
