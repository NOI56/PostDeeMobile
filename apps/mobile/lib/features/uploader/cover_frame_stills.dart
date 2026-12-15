import 'dart:io';
import 'dart:typed_data';

import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_video/return_code.dart';

import 'publish_picture_shape.dart';
import 'video_strip_stills.dart';

// Small stills for the cover picker's frame strip (owner request 2026-12-11,
// modelled on TikTok's cover picker). Each still is the middle of the frame
// in the cover's 9:16 shape, like the cover itself, read in square pixels so
// a clip stored in non-square pixels is not squeezed.

/// How many stills the strip shows across its width.
const coverFrameStillCount = 10;

/// Size of one still: 9:16, sharp enough for a ~36 dp tile on a 3x screen.
const coverFrameStillWidth = 108;
const coverFrameStillHeight = 192;

/// Reads one still at [frameTimeMs] of [video], or null when it cannot.
typedef CoverFrameStillReader = Future<Uint8List?> Function(
  File video,
  int frameTimeMs,
);

/// The cover strip's reader: the phone's own video pipeline first, which may
/// use a key frame up to [toleranceMs] away, else [FfmpegCoverFrameStills].
CoverFrameStillReader coverFrameStillReader({int toleranceMs = 0}) =>
    (video, frameTimeMs) => readVideoStill(
          video,
          frameTimeMs: frameTimeMs,
          width: coverFrameStillWidth,
          height: coverFrameStillHeight,
          toleranceMs: toleranceMs,
          fallback: () =>
              const FfmpegCoverFrameStills().call(video, frameTimeMs),
        );

/// The time of each of [count] stills: the middle of each equal part of a
/// [durationMs] clip, so the first and last stills are inside the clip.
List<int> coverFrameStillTimesMs(int durationMs,
    {int count = coverFrameStillCount}) {
  if (durationMs <= 0 || count < 1) return const [];
  return [
    for (var index = 0; index < count; index++)
      ((index + 0.5) / count * durationMs).floor(),
  ];
}

/// FFmpeg arguments for one strip still. The seek goes to the keyframe at or
/// before [frameTimeMs] without decoding up to the exact time
/// (`-noaccurate_seek`), so a still of a long clip with rare keyframes costs
/// one decoded frame; the picture above the strip shows the exact frame.
/// Each path stays a single argument.
List<String> buildCoverFrameStillArguments({
  required String inputPath,
  required String outputPath,
  required int frameTimeMs,
}) =>
    [
      '-y',
      '-nostdin',
      '-loglevel',
      'error',
      '-noaccurate_seek',
      '-ss',
      (frameTimeMs.clamp(0, 86400000) / 1000).toStringAsFixed(3),
      '-threads',
      '1',
      '-i',
      inputPath,
      '-map',
      '0:v:0',
      '-frames:v',
      '1',
      '-vf',
      '$_stillScale,crop=$coverFrameStillWidth:$coverFrameStillHeight',
      '-an',
      '-sn',
      '-dn',
      '-q:v',
      '5',
      outputPath,
    ];

/// One scale by the shape viewers see, so a clip stored in non-square
/// pixels is neither squeezed nor first widened to its full size.
final _stillScale = publishSquarePixelsFillScaleFilter(
    coverFrameStillWidth, coverFrameStillHeight);

typedef CoverFrameStillCommandRunner = Future<bool> Function(
    List<String> arguments);

/// Reads strip stills with FFmpeg into a temporary folder that is removed
/// after each still. A failure gives null, never an error.
class FfmpegCoverFrameStills {
  const FfmpegCoverFrameStills({this.runCommand, this.createWorkingDirectory});

  final CoverFrameStillCommandRunner? runCommand;
  final Future<Directory> Function()? createWorkingDirectory;

  static const maxStillBytes = 256 * 1024;

  Future<Uint8List?> call(File video, int frameTimeMs) async {
    Directory? directory;
    try {
      directory = await (createWorkingDirectory?.call() ??
          Directory.systemTemp.createTemp('postdee-cover-strip-'));
      final output =
          File('${directory.path}${Platform.pathSeparator}still.jpg');
      final succeeded = await (runCommand ?? _runFfmpeg)(
        buildCoverFrameStillArguments(
          inputPath: video.path,
          outputPath: output.path,
          frameTimeMs: frameTimeMs,
        ),
      );
      if (!succeeded || !await output.exists()) return null;
      final length = await output.length();
      if (length < 1 || length > maxStillBytes) return null;
      return await output.readAsBytes();
    } catch (_) {
      return null;
    } finally {
      if (directory != null) {
        try {
          await directory.delete(recursive: true);
        } catch (_) {
          // A leftover temporary folder must not hide the still.
        }
      }
    }
  }

  static Future<bool> _runFfmpeg(List<String> arguments) async {
    final session = await FFmpegKit.executeWithArguments(arguments);
    return ReturnCode.isSuccess(await session.getReturnCode());
  }
}
