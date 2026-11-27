import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit_config.dart';

/// How many FFmpegKit jobs stay findable by id.
///
/// FFmpegKit keeps only the newest 10 jobs by default and drops the oldest
/// even while it is still running; reading that job's result afterwards
/// fails with "session not found". On a real phone (2026-11-27) the Smart AI
/// caption preview ran next to a duration probe and ten frame jobs, was
/// dropped, and every finished preview was deleted as a failure. The app runs
/// at most a few dozen jobs at a time, and each kept job holds only its own
/// log lines. The library refuses 1000 or more.
const ffmpegSessionHistorySize = 200;

/// Raises the FFmpegKit job history once at start-up. Phones only, since the
/// native library does not run in desktop tests; a failure keeps the
/// library's default and never blocks the app.
Future<void> keepRunningFfmpegJobsFindable() async {
  if (!(Platform.isAndroid || Platform.isIOS)) return;
  try {
    await FFmpegKitConfig.setSessionHistorySize(ffmpegSessionHistorySize);
  } catch (_) {}
}
