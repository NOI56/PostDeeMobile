import 'dart:async';
import 'dart:io';

import 'kept_work_directory.dart';
import 'publish_video_plan.dart';
import 'tiktok_video_preparer.dart';

/// The preview's own small copy of a clip this phone cannot play, such as a
/// 4K or 10-bit clip on an older phone (owner report 2026-12-18, OPPO A15).
/// It is only watched: the clip that gets posted is never touched.
const previewLightCopyDirectoryPrefix = 'postdee-preview-copy-';

/// The copy's short side: enough for a phone screen, and a size every phone's
/// video chip plays.
const previewLightCopyShortSide = 720;

/// Makes [source]'s small copy. Answers null when it could not be made and
/// never throws. [onProgress] gets the share made so far, 0 to 1. Completing
/// [cancelled] stops the work.
typedef PreviewLightCopyMaker = Future<File?> Function(
  File source, {
  required void Function(double share) onProgress,
  required Future<void> cancelled,
});

/// FFmpeg's arguments for the small copy. FFmpeg decodes the clip itself, so
/// the phone's video chip only has to write the small H.264 result.
List<String> previewLightCopyArguments({
  required String inputPath,
  required String outputPath,
  required String progressPath,
  required bool toneMapHdr,
}) {
  // The clip's upright shape in square pixels, never enlarged, even sides.
  const width = r'iw*max(sar\,0.01)';
  const shrink = 'min(1\\,$previewLightCopyShortSide/min($width\\,ih))';
  const scale = "scale=w='trunc($width*$shrink/2)*2':"
      "h='trunc(ih*$shrink/2)*2':flags=fast_bilinear";
  return [
    '-y',
    '-v',
    'error',
    '-progress',
    progressPath,
    // Skips the smoothing between blocks: much quicker for the phone, and
    // not visible once the picture is made smaller.
    '-skip_loop_filter:v',
    'all',
    '-i',
    inputPath,
    '-map',
    '0:v:0',
    '-map',
    '0:a:0?',
    '-vf',
    [
      scale,
      'setsar=1',
      if (toneMapHdr) publishHdrToneMapFilter else 'format=yuv420p',
    ].join(','),
    '-fpsmax',
    '30',
    '-c:v',
    'h264_mediacodec',
    // As the clip editor's export: MediaCodec cannot resume after the MP4
    // global-header flush.
    '-flags:v',
    '-global_header',
    '-bsf:v',
    'extract_extradata',
    '-b:v',
    '2500000',
    '-g',
    '30',
    '-pix_fmt',
    'yuv420p',
    '-c:a',
    'aac',
    '-ac',
    '2',
    '-b:a',
    '96k',
    '-movflags',
    '+faststart',
    outputPath,
  ];
}

typedef _MadeCopy = ({
  String path,
  int size,
  DateTime modified,
  File copy,
  Directory directory,
});

/// Makes small copies and keeps the latest one, so opening the same clip
/// again does not make it again.
class PreviewLightCopies {
  PreviewLightCopies({
    this.run = runTikTokVideo,
    this.probe = probeTikTokVideo,
    Future<Directory> Function()? createDirectory,
    this.stallTimeout = const Duration(seconds: 30),
    this.pollInterval = const Duration(milliseconds: 500),
  }) : _createDirectory = createDirectory ?? _newDirectory;

  static final instance = PreviewLightCopies();

  final TikTokVideoRunner run;
  final TikTokVideoProbe probe;
  final Duration stallTimeout;
  final Duration pollInterval;
  final Future<Directory> Function() _createDirectory;
  _MadeCopy? _latest;

  static Future<Directory> _newDirectory() async {
    final root = Directory.systemTemp;
    await removeStaleKeptWork(root,
        prefix: previewLightCopyDirectoryPrefix,
        staleAfter: const Duration(hours: 1),
        now: DateTime.now());
    final directory = await root.createTemp(previewLightCopyDirectoryPrefix);
    keepWorkForThisRun(directory);
    return directory;
  }

  /// A [PreviewLightCopyMaker].
  Future<File?> make(
    File source, {
    required void Function(double share) onProgress,
    required Future<void> cancelled,
  }) async {
    Directory? directory;
    var stopped = false;
    unawaited(cancelled.then((_) => stopped = true));
    try {
      final stat = await source.stat();
      final latest = _latest;
      if (latest != null &&
          latest.path == source.path &&
          latest.size == stat.size &&
          latest.modified == stat.modified &&
          await latest.copy.exists()) {
        return latest.copy;
      }
      await _forgetLatest();
      final metadata = await _finish(await probe(source.path), cancelled)
          .timeout(stallTimeout);
      if (stopped) return null;
      final folder = directory = await _createDirectory();
      final copy = File('${folder.path}${Platform.pathSeparator}preview.mp4');
      final isHdr = isHdrColorTransfer(metadata?.colorTransfer);
      var made = false;
      // HDR colours are worth one try; without them the clip still plays.
      for (final toneMapHdr in [if (isHdr) true, false]) {
        made = await _render(source, copy, folder,
            toneMapHdr: toneMapHdr,
            durationSeconds: metadata?.durationSeconds,
            onProgress: onProgress,
            cancelled: cancelled);
        if (made || stopped) break;
      }
      if (!made || stopped) {
        await _deleteFolder(folder);
        return null;
      }
      _latest = (
        path: source.path,
        size: stat.size,
        modified: stat.modified,
        copy: copy,
        directory: folder,
      );
      return copy;
    } catch (_) {
      if (directory != null) await _deleteFolder(directory);
      return null;
    }
  }

  Future<bool> _render(
    File source,
    File copy,
    Directory folder, {
    required bool toneMapHdr,
    required double? durationSeconds,
    required void Function(double share) onProgress,
    required Future<void> cancelled,
  }) async {
    final progress =
        File('${folder.path}${Platform.pathSeparator}progress.txt');
    if (await progress.exists()) await progress.delete();
    final task = await run(previewLightCopyArguments(
      inputPath: source.path,
      outputPath: copy.path,
      progressPath: progress.path,
      toneMapHdr: toneMapHdr,
    ));
    final watch = FfmpegRenderWatch(
      progressFile: progress,
      pollInterval: pollInterval,
      stallTimeout: stallTimeout,
      onSeconds: (seconds) {
        if (durationSeconds != null && durationSeconds > 0) {
          onProgress((seconds / durationSeconds).clamp(0.0, 1.0));
        }
      },
    );
    try {
      final finished = await Future.any<bool?>([
        _finish(task, cancelled),
        watch.stalled.then((_) => null),
      ]);
      if (finished == null) await _stop(task);
      return finished == true &&
          await copy.exists() &&
          await copy.length() > 0;
    } finally {
      await watch.stop();
    }
  }

  /// [task]'s result, or null once [cancelled] completes and it has stopped.
  Future<T?> _finish<T>(
      TikTokVideoTask<T> task, Future<void> cancelled) async {
    var done = false;
    final result = task.result.whenComplete(() => done = true);
    return Future.any<T?>([
      result,
      cancelled.then((_) async {
        if (!done) await _stop(task);
        return null;
      }),
    ]);
  }

  Future<void> _stop<T>(TikTokVideoTask<T> task) async {
    try {
      await task.cancel().timeout(const Duration(seconds: 5));
      await task.result.timeout(const Duration(seconds: 5));
    } catch (_) {
      // Stopping is best effort.
    }
  }

  Future<void> _forgetLatest() async {
    final latest = _latest;
    _latest = null;
    if (latest != null) await _deleteFolder(latest.directory);
  }

  static Future<void> _deleteFolder(Directory folder) async {
    try {
      if (await folder.exists()) await folder.delete(recursive: true);
    } catch (_) {
      // Android may already have emptied its cache folder.
    }
  }
}
