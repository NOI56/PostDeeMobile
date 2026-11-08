import 'dart:io';
import 'dart:math' as math;

import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_video/return_code.dart';

import '../ai_editing/video_duration_probe.dart';

/// Extracts still frames from a local clip for AI captions on every paid plan,
/// so Gemini also "looks at" the clip. Injectable so the uploader can be tested
/// without the native FFmpeg plugin.
typedef UploaderClipFrameExtractor = Future<List<File>> Function(
  File videoFile, {
  int maxFrames,
});

/// Frames sent with an AI caption request (the API accepts at most 10).
const aiCaptionMaxFrames = 10;

/// Scales so the short side is 480 px, keeping the aspect ratio. Small Thai
/// on-screen text stays readable while each JPEG stays around 100 KB.
const captionFrameScaleFilter =
    'scale=480:480:force_original_aspect_ratio=increase:force_divisible_by=2';

/// One frame near the start (opening hook or title text), then frames spread
/// evenly over the rest of the clip, at most one per second and never the
/// very last frame. An unknown duration keeps the single frame at the start.
List<double> captionFrameTimestamps(double? duration, int maxFrames) {
  if (duration == null || duration <= 0 || maxFrames < 1) {
    return const [0];
  }
  final first = duration < 2 ? 0.0 : 1.0;
  final span = duration - first;
  // Keeps the remaining frames at least one second apart.
  final rest = math.max(0, math.min(maxFrames - 1, span.floor() - 1));
  return [
    first,
    for (var index = 1; index <= rest; index += 1)
      first + span * index / (rest + 1),
  ];
}

/// Returned frames are disposable outputs; the selected source clip is retained.
Future<void> cleanupExtractedCaptionFrames(
    List<File> frames, File source) async {
  final parents = <String>{};
  for (final frame in frames) {
    try {
      if (!frame.existsSync() ||
          FileSystemEntity.identicalSync(frame.path, source.path)) {
        continue;
      }
      parents.add(frame.parent.path);
      frame.deleteSync();
    } catch (_) {
      // A cleanup failure must not replace a caption or upload result.
    }
  }
  for (final path in parents) {
    final directory = Directory(path);
    final name = path.replaceAll('\\', '/').split('/').last;
    if (!name.startsWith('postdee-frames-') ||
        directory.parent.absolute.path != Directory.systemTemp.absolute.path) {
      continue;
    }
    try {
      directory.deleteSync();
    } catch (_) {/* Keep non-empty directories. */}
  }
}

/// FFmpeg arguments for one JPEG still. Each path stays a single argument, so
/// quotes or spaces in a file name cannot add options.
List<String> buildClipFrameArguments({
  required double seconds,
  required String inputPath,
  required String outputPath,
}) =>
    [
      '-y',
      // Fast-seek before input, grab a single frame as a JPEG.
      '-ss',
      seconds.toStringAsFixed(2),
      '-i',
      inputPath,
      '-frames:v',
      '1',
      '-vf',
      captionFrameScaleFilter,
      '-q:v',
      '3',
      outputPath,
    ];

class FfmpegClipFrameExtractor {
  FfmpegClipFrameExtractor({
    VideoDurationProbe? probeDuration,
    bool? nativeFfmpegAvailable,
  })  : probeDuration = probeDuration ?? const FfprobeVideoDurationProbe().call,
        nativeFfmpegAvailable =
            nativeFfmpegAvailable ?? (Platform.isAndroid || Platform.isIOS);

  final VideoDurationProbe probeDuration;
  final bool nativeFfmpegAvailable;

  Future<List<File>> call(File videoFile,
      {int maxFrames = aiCaptionMaxFrames}) async {
    // FFmpegKit runs only on the phone. Elsewhere (desktop tests and tools)
    // frames are skipped instead of waiting on a plugin that never answers.
    if (!nativeFfmpegAvailable || maxFrames < 1 || !await videoFile.exists()) {
      return const [];
    }

    final directory = await Directory.systemTemp.createTemp('postdee-frames-');
    var succeeded = false;
    try {
      final duration = await probeDuration(videoFile);
      final timestamps = captionFrameTimestamps(duration, maxFrames);
      final frames = <File>[];

      for (var index = 0; index < timestamps.length; index += 1) {
        final output = File(
          '${directory.path}${Platform.pathSeparator}frame_${index + 1}.jpg',
        );
        final session = await FFmpegKit.executeWithArguments(
          buildClipFrameArguments(
            seconds: timestamps[index],
            inputPath: videoFile.path,
            outputPath: output.path,
          ),
        );
        final returnCode = await session.getReturnCode();

        if (ReturnCode.isSuccess(returnCode) && await output.exists()) {
          frames.add(output);
        } else if (await output.exists()) {
          await output.delete();
        }
      }

      succeeded = frames.isNotEmpty;
      return frames;
    } finally {
      if (!succeeded) await directory.delete(recursive: true);
    }
  }
}
