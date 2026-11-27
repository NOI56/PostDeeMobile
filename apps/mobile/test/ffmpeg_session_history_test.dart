import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/platform/ffmpeg_session_history.dart';

void main() {
  test('keeps far more FFmpeg jobs than run at once, inside the library limit',
      () {
    // A Smart AI caption alone starts a preview, a probe and ten frame jobs;
    // FFmpegKit's default of 10 dropped the running preview on a real phone.
    expect(ffmpegSessionHistorySize, greaterThanOrEqualTo(100));
    expect(ffmpegSessionHistorySize, lessThan(1000));
  });

  test('the app raises the FFmpeg job history when it starts', () {
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('keepRunningFfmpegJobsFindable()'));
  });

  test('desktop runs skip the native call', () async {
    await expectLater(keepRunningFfmpegJobsFindable(), completes);
  });
}
