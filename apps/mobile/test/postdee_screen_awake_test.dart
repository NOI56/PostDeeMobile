import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/platform/postdee_screen_awake.dart';

void main() {
  late List<bool> calls;
  late ScreenAwakeSetter previous;

  setUp(() {
    calls = <bool>[];
    previous = PostDeeScreenAwake.setter;
    PostDeeScreenAwake.resetHoldsForTest();
    PostDeeScreenAwake.setter = (keepOn) async => calls.add(keepOn);
  });

  tearDown(() {
    PostDeeScreenAwake.setter = previous;
    PostDeeScreenAwake.resetHoldsForTest();
  });

  test('one hold turns the screen on and its release turns it off', () async {
    final hold = PostDeeScreenAwake.hold();
    await Future<void>.delayed(Duration.zero);
    expect(calls, [true]);

    hold.release();
    await Future<void>.delayed(Duration.zero);
    expect(calls, [true, false]);
    expect(PostDeeScreenAwake.activeHolds, 0);
  });

  test('overlapping work keeps the screen on until the last release',
      () async {
    final split = PostDeeScreenAwake.hold();
    final caption = PostDeeScreenAwake.hold();
    split.release();
    await Future<void>.delayed(Duration.zero);
    expect(calls, [true], reason: 'the caption still needs the screen');

    caption.release();
    await Future<void>.delayed(Duration.zero);
    expect(calls, [true, false]);
  });

  test('releasing the same hold twice counts once', () async {
    final first = PostDeeScreenAwake.hold();
    final second = PostDeeScreenAwake.hold();
    first.release();
    first.release();
    await Future<void>.delayed(Duration.zero);
    expect(PostDeeScreenAwake.activeHolds, 1);
    expect(calls, [true]);

    second.release();
    await Future<void>.delayed(Duration.zero);
    expect(calls, [true, false]);
  });

  test('a failing platform call never throws to the work', () async {
    PostDeeScreenAwake.setter = (_) async => throw StateError('no channel');
    final hold = PostDeeScreenAwake.hold();
    hold.release();
    await Future<void>.delayed(Duration.zero);
    expect(PostDeeScreenAwake.activeHolds, 0);
  });

  test('Android and iOS both answer the screen channel', () async {
    final android = await File(
            'android/app/src/main/kotlin/com/postdee/postdee_mobile/MainActivity.kt')
        .readAsString();
    final ios = await File('ios/Runner/AppDelegate.swift').readAsString();
    for (final source in [android, ios]) {
      expect(source, contains('"com.postdee.postdee_mobile/screen_awake"'));
      expect(source, contains('"setKeepScreenOn"'));
    }
    expect(ios, contains('ScreenAwake.register(with: registrar)'));
    expect(ios, contains('UIApplication.shared.isIdleTimerDisabled'));
  });
}
