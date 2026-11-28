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

  test('a phone raises the history to the app size', () async {
    final sizes = <int>[];
    await keepRunningFfmpegJobsFindable(
      isWeb: false,
      isPhone: () => true,
      setHistorySize: (size) async => sizes.add(size),
    );
    expect(sizes, [ffmpegSessionHistorySize]);
  });

  test('the website never asks dart:io for the platform', () async {
    // In a browser Platform.isAndroid throws, which showed up as an uncaught
    // start-up error on the first web run (2026-11-28).
    var askedForPlatform = false;
    var calledNative = false;
    await keepRunningFfmpegJobsFindable(
      isWeb: true,
      isPhone: () {
        askedForPlatform = true;
        return true;
      },
      setHistorySize: (_) async => calledNative = true,
    );
    expect(askedForPlatform, isFalse);
    expect(calledNative, isFalse);
  });
}
