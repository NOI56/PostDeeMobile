import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_video/return_code.dart';

import 'clip_edit_export.dart'
    show
        clipEditExportDirectoryPrefix,
        clipEditExportFolder,
        clipEditExportStaleAfter;
import 'kept_work_directory.dart';

// A picked clip whose file holds more than one video: a short picture or a
// one-frame track before the clip itself, as some phones and apps write.
//
// The steps that make files take the file's first video stream (`0:v:0`),
// and so did every size read, while FFmpeg's own pick (the clip card's
// still) and players take the clip. The composer then showed one picture
// and posting worked on another: a portrait picture first made a landscape
// clip count as portrait for YouTube and the "fill the screen" choice, and
// a destination given the file untouched could take the picture
// (2026-12-14 clip-shape check). So such a file is copied, without
// re-encoding, to one holding only the clip and its sound, right after it is
// picked, and every later step sees that one video.

/// The video stream a clip plays from [videoStreams] (video streams with a
/// picture size, cover art left out), or null when there is none: the
/// longest, then the one the file marks as its default, then the largest,
/// then the first. A picture or a one-frame track stored beside the clip is
/// far shorter than the clip.
Map<dynamic, dynamic>? playedVideoStream(
    List<Map<dynamic, dynamic>> videoStreams) {
  if (videoStreams.isEmpty) return null;
  var best = videoStreams.first;
  for (final stream in videoStreams.skip(1)) {
    if (_plays(stream, over: best)) best = stream;
  }
  return best;
}

bool _plays(Map<dynamic, dynamic> stream, {required Map<dynamic, dynamic> over}) {
  final length = videoStreamDurationSeconds(stream) ?? 0;
  final otherLength = videoStreamDurationSeconds(over) ?? 0;
  // Lengths a frame or so apart count as the same.
  if ((length - otherLength).abs() > 0.1) return length > otherLength;
  final isDefault = _isDefault(stream);
  if (isDefault != _isDefault(over)) return isDefault;
  return _area(stream) > _area(over);
}

bool _isDefault(Map<dynamic, dynamic> stream) {
  final disposition = stream['disposition'];
  return disposition is Map && '${disposition['default']}' == '1';
}

int _area(Map<dynamic, dynamic> stream) {
  final width = int.tryParse('${stream['width']}') ?? 0;
  final height = int.tryParse('${stream['height']}') ?? 0;
  return width * height;
}

/// A video stream's length in seconds from FFprobe: its `duration`, else the
/// `DURATION` tag a Matroska file gives (`00:01:23.450000000`), else null.
double? videoStreamDurationSeconds(Map<dynamic, dynamic> stream) {
  final direct = double.tryParse('${stream['duration']}');
  if (direct != null && direct.isFinite && direct > 0) return direct;
  final tags = stream['tags'];
  if (tags is! Map) return null;
  final raw = tags['DURATION'] ?? tags['duration'];
  if (raw is! String) return null;
  final parts = raw.trim().split(':');
  if (parts.length != 3) return null;
  final hours = int.tryParse(parts[0]);
  final minutes = int.tryParse(parts[1]);
  final seconds = double.tryParse(parts[2]);
  if (hours == null || minutes == null || seconds == null) return null;
  final total = hours * 3600 + minutes * 60 + seconds;
  return total.isFinite && total > 0 ? total : null;
}

/// FFmpeg arguments that copy the video stream at [streamIndex] (FFprobe's
/// `index`) and every sound track of [inputPath] into an MP4 at
/// [outputPath], without re-encoding. The turn and pixel shape the stream
/// carries are kept. With [encodeSound] the sound is made AAC instead of
/// copied, for a file whose sound an MP4 cannot hold (a Matroska file with
/// WMA or A-law sound, 2026-12-15); the video is still copied.
List<String> playedVideoCopyArguments({
  required String inputPath,
  required String outputPath,
  required int streamIndex,
  bool encodeSound = false,
}) =>
    [
      '-y',
      '-i',
      inputPath,
      '-map',
      '0:$streamIndex',
      '-map',
      '0:a?',
      '-c',
      'copy',
      if (encodeSound) ...['-c:a', 'aac', '-b:a', '192k'],
      '-map_metadata',
      '0',
      '-movflags',
      '+faststart',
      outputPath,
    ];

/// Runs FFmpeg with these arguments; true when it succeeded.
typedef PlayedVideoCopyRunner = Future<bool> Function(List<String> arguments);

/// Makes the folder the copy is written in.
typedef PlayedVideoCopyDirectory = Future<Directory> Function();

/// The file name a copy keeps: the picked name, ending in `.mp4`.
String playedVideoCopyName(String name) {
  final dot = name.lastIndexOf('.');
  final base = dot > 0 ? name.substring(0, dot) : name;
  return '${base.isEmpty ? 'video' : base}.mp4';
}

/// When [videoStreamCount] says the file at [path] holds more than one
/// video, copies the played one ([streamIndex]) and its sound into a new MP4
/// in Create post's kept work folder and returns that copy's path and size.
/// A copy whose sound an MP4 cannot hold is tried once more with the sound
/// made AAC. Returns null when there is nothing to do or the copy fails: the
/// clip is then used as it was picked.
Future<({String path, String name, int sizeBytes})?> copyPlayedVideoOnly({
  required String path,
  required String name,
  required int? videoStreamCount,
  required int? streamIndex,
  PlayedVideoCopyRunner? runCopy,
  PlayedVideoCopyDirectory? createDirectory,
}) async {
  if (videoStreamCount == null || videoStreamCount < 2 || streamIndex == null) {
    return null;
  }
  Directory? directory;
  try {
    directory = await (createDirectory ?? _createCopyDirectory)();
    final copyName = playedVideoCopyName(name);
    final output = File('${directory.path}${Platform.pathSeparator}$copyName');
    for (final encodeSound in const [false, true]) {
      final succeeded = await (runCopy ?? _runFfmpeg)(playedVideoCopyArguments(
        inputPath: path,
        outputPath: output.path,
        streamIndex: streamIndex,
        encodeSound: encodeSound,
      ));
      final size =
          succeeded && await output.exists() ? await output.length() : 0;
      if (size > 0) return (path: output.path, name: copyName, sizeBytes: size);
    }
  } catch (_) {
    // The clip stays as picked.
  }
  if (directory != null) {
    try {
      await directory.delete(recursive: true);
    } catch (_) {/* Removed with the other leftovers later. */}
  }
  return null;
}

// Beside the clip editor's exports: kept while Create post holds it and
// removed with them once an earlier run left it (drafts keep their own copy).
Future<Directory> _createCopyDirectory() => createKeptWorkDirectory(
      folder: clipEditExportFolder,
      prefix: clipEditExportDirectoryPrefix,
      staleAfter: clipEditExportStaleAfter,
    );

Future<bool> _runFfmpeg(List<String> arguments) async {
  final session = await FFmpegKit.executeWithArguments(arguments);
  return ReturnCode.isSuccess(await session.getReturnCode());
}
