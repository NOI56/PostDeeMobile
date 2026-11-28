import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit_config.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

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
///
/// The website has no FFmpegKit, and in a browser even asking `dart:io` which
/// platform this is throws, so the web check comes before the platform check.
Future<void> keepRunningFfmpegJobsFindable({
  bool isWeb = kIsWeb,
  bool Function()? isPhone,
  Future<void> Function(int size)? setHistorySize,
}) async {
  if (isWeb) return;
  if (!(isPhone ?? _isPhone)()) return;
  try {
    await (setHistorySize ?? FFmpegKitConfig.setSessionHistorySize)(
      ffmpegSessionHistorySize,
    );
  } catch (_) {}
}

bool _isPhone() => Platform.isAndroid || Platform.isIOS;
