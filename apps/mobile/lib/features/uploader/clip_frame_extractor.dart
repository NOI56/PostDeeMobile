import 'dart:io';
import 'dart:math' as math;

import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new_video/return_code.dart';

import '../../core/media/video_duration_probe.dart';
import 'caption_media/caption_media_limits.dart';
import 'caption_media/caption_source_windows.dart';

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

/// The second in the clip each extracted frame was taken at, set by
/// [FfmpegClipFrameExtractor]. A split set's AI caption sends it with the
/// frames so the AI can tell which part a frame shows; a frame made another
/// way has none.
final captionFrameSeconds = Expando<double>('captionFrameSeconds');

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
  int? decoderThreads,
}) =>
    [
      '-y',
      // Fast-seek before input, grab a single frame as a JPEG.
      '-ss',
      seconds.toStringAsFixed(2),
      if (decoderThreads != null) ...['-threads', '$decoderThreads'],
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

/// Frames extracted at the same time. Each one seeks to the keyframe before
/// its time and decodes forward from there, so one at a time took about 10 s
/// on a real phone (POCO M6 Pro, 2026-11-27) for a clip with keyframes 8 s
/// apart. FFmpegKit runs up to 10 jobs at once; four keeps room for the clip
/// audio or Smart preview that is prepared alongside.
const captionFrameExtractionLanes = 4;

/// A clip bigger than 1080p (a 4K recording) takes its frames one at a time,
/// each decoded on [captionFrameLargeClipDecoderThreads] threads. Four 4K
/// decodes at once ran a 2 GB Galaxy A10 out of memory and Android closed the
/// app (Test Lab, 2026-12-12).
const captionFrameLargeClipShortSide = 1080;
const captionFrameLargeClipDecoderThreads = 2;

/// Whether a clip of [width] x [height] needs the one-at-a-time frames.
/// Unknown sizes keep the usual lanes, as before.
bool captionFramesNeedLargeClipCare(int? width, int? height) {
  if (width == null || height == null || width <= 0 || height <= 0) {
    return false;
  }
  return math.min(width, height) > captionFrameLargeClipShortSide;
}

/// Reads a clip's duration and picture size in one look; any part may be
/// null when it cannot be read.
typedef ClipFrameSourceProbe = Future<({double? duration, int? width, int? height})>
    Function(File videoFile);

/// Runs one FFmpeg command and says whether it succeeded. Injectable so the
/// extractor can be tested without the native plugin.
typedef ClipFrameFfmpegRunner = Future<bool> Function(List<String> arguments);

class FfmpegClipFrameExtractor {
  /// [probeSource] reads the duration and the picture size together. Without
  /// it, an injected [probeDuration] gives the duration and the size stays
  /// unknown; with neither, one native read gives both.
  FfmpegClipFrameExtractor({
    VideoDurationProbe? probeDuration,
    ClipFrameSourceProbe? probeSource,
    bool? nativeFfmpegAvailable,
    ClipFrameFfmpegRunner? runFfmpeg,
  })  : probeDuration = probeDuration ?? const FfprobeVideoDurationProbe().call,
        probeSource = probeSource ??
            (probeDuration == null
                ? _probeNativeSource
                : (videoFile) async => (
                      duration: await probeDuration(videoFile),
                      width: null,
                      height: null,
                    )),
        nativeFfmpegAvailable =
            nativeFfmpegAvailable ?? (Platform.isAndroid || Platform.isIOS),
        runFfmpeg = runFfmpeg ?? _runNativeFfmpeg;

  final VideoDurationProbe probeDuration;
  final ClipFrameSourceProbe probeSource;
  final bool nativeFfmpegAvailable;
  final ClipFrameFfmpegRunner runFfmpeg;

  /// Frames over the clip's first [aiCaptionMaxSourceSeconds], or with
  /// [windows] over those stretches joined (a split set); each frame's
  /// [captionFrameSeconds] is its time on the media the AI is shown.
  Future<List<File>> call(File videoFile,
      {int maxFrames = aiCaptionMaxFrames,
      CaptionSourceWindows? windows}) async {
    // FFmpegKit runs only on the phone. Elsewhere (desktop tests and tools)
    // frames are skipped instead of waiting on a plugin that never answers.
    if (!nativeFfmpegAvailable || maxFrames < 1 || !await videoFile.exists()) {
      return const [];
    }

    final directory = await Directory.systemTemp.createTemp('postdee-frames-');
    var succeeded = false;
    try {
      final probe = await probeSource(videoFile);
      final largeClip = captionFramesNeedLargeClipCare(probe.width, probe.height);
      // Only the part of the clip AI captions look at.
      final timestamps = captionFrameTimestamps(
          windows?.totalSeconds ?? aiCaptionSourceSeconds(probe.duration),
          maxFrames);
      // Filled by index, so the frames keep the clip's order however the
      // lanes finish.
      final extracted = List<File?>.filled(timestamps.length, null);
      var next = 0;

      Future<void> lane() async {
        while (next < timestamps.length) {
          final index = next++;
          final output = File(
            '${directory.path}${Platform.pathSeparator}frame_${index + 1}.jpg',
          );
          final succeededFrame = await runFfmpeg(buildClipFrameArguments(
            seconds: windows?.sourceSecondAt(timestamps[index]) ??
                timestamps[index],
            inputPath: videoFile.path,
            outputPath: output.path,
            decoderThreads:
                largeClip ? captionFrameLargeClipDecoderThreads : null,
          ));
          if (succeededFrame && await output.exists()) {
            extracted[index] = output;
            captionFrameSeconds[output] = timestamps[index];
          } else if (await output.exists()) {
            await output.delete();
          }
        }
      }

      await Future.wait([
        for (var count = 0;
            count < (largeClip ? 1 : captionFrameExtractionLanes);
            count++)
          lane(),
      ]);
      final frames = extracted.whereType<File>().toList();

      succeeded = frames.isNotEmpty;
      return frames;
    } finally {
      if (!succeeded) await directory.delete(recursive: true);
    }
  }
}

Future<({double? duration, int? width, int? height})> _probeNativeSource(
    File videoFile) async {
  try {
    final session = await FFprobeKit.getMediaInformation(videoFile.path);
    final information = session.getMediaInformation();
    if (information == null) return (duration: null, width: null, height: null);
    final seconds = double.tryParse(information.getDuration() ?? '');
    int? width;
    int? height;
    for (final stream in information.getStreams()) {
      if (stream.getType() != 'video') continue;
      width = stream.getWidth();
      height = stream.getHeight();
      break;
    }
    return (
      duration: seconds != null && seconds > 0 ? seconds : null,
      width: width,
      height: height,
    );
  } catch (_) {
    return (duration: null, width: null, height: null);
  }
}

Future<bool> _runNativeFfmpeg(List<String> arguments) async {
  final session = await FFmpegKit.executeWithArguments(arguments);
  try {
    return ReturnCode.isSuccess(await session.getReturnCode());
  } catch (_) {
    // FFmpegKit had already dropped this job from its history; treat the
    // frame as missing rather than failing the whole caption.
    return false;
  }
}
