import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/media3_crash_guard.dart';
import 'package:postdee_mobile/features/uploader/native_clip_cutter.dart';
import 'package:postdee_mobile/features/uploader/native_media_render.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory folder;
  late List<int> blockedReports;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('media3-guard-test');
    blockedReports = [];
  });

  tearDown(() async {
    if (await folder.exists()) await folder.delete(recursive: true);
  });

  /// A new run of the app: a fresh guard over the same folder.
  Media3CrashGuard appRun({String build = '1.0.0+2022'}) => Media3CrashGuard(
        folder: () async => folder,
        build: () async => build,
        onBlocked: blockedReports.add,
      );

  List<String> names() => folder
      .listSync()
      .map((entry) => entry.uri.pathSegments.last)
      .toList()
    ..sort();

  test('a job that answers leaves nothing behind and Media3 stays on',
      () async {
    final guard = appRun();
    expect(await guard.allowsMedia3(), isTrue);

    final job = await guard.begin();
    expect(names().single, startsWith('running-'));
    await job.end();

    expect(names(), isEmpty);
    expect(await appRun().allowsMedia3(), isTrue);
    expect(blockedReports, isEmpty);
  });

  Future<void> dieDuringJob({String build = '1.0.0+2022'}) async {
    final crashed = appRun(build: build);
    await crashed.allowsMedia3();
    await crashed.begin(); // The app ends here: end() never runs.
  }

  test('one run that ended during a job is forgiven, the second blocks',
      () async {
    await dieDuringJob();
    final second = appRun();
    expect(await second.allowsMedia3(), isTrue);
    expect(blockedReports, isEmpty);
    await second.begin(); // Ends during a job again.

    expect(await appRun().allowsMedia3(), isFalse);
    expect(blockedReports, [1]);
    expect(names(), ['strikes']);

    // Every later run of the same build stays on FFmpeg, reported once.
    expect(await appRun().allowsMedia3(), isFalse);
    expect(blockedReports, [1]);
  });

  test('a job still running in this run of the app never blocks it',
      () async {
    final guard = appRun();
    await guard.allowsMedia3();
    final job = await guard.begin();

    expect(await guard.allowsMedia3(), isTrue);
    await job.end();
    expect(blockedReports, isEmpty);
  });

  test('a new app build tries Media3 again', () async {
    await dieDuringJob(build: '1.0.0+2021');
    await dieDuringJob(build: '1.0.0+2021');
    expect(await appRun(build: '1.0.0+2021').allowsMedia3(), isFalse);

    expect(await appRun(build: '1.0.0+2022').allowsMedia3(), isTrue);
    expect(names(), isEmpty);
  });

  test('a job left by another build (an update ends the app) never blocks',
      () async {
    final old = appRun(build: '1.0.0+2021');
    await old.allowsMedia3();
    await old.begin();

    expect(await appRun(build: '1.0.0+2022').allowsMedia3(), isTrue);
    expect(blockedReports, isEmpty);
    expect(names(), isEmpty);
  });

  test('without a usable folder Media3 runs as before', () async {
    final guard = Media3CrashGuard(
      folder: () async => throw const FileSystemException('no folder'),
      build: () async => '1.0.0+2022',
      onBlocked: blockedReports.add,
    );

    expect(await guard.allowsMedia3(), isTrue);
    await (await guard.begin()).end();
    expect(blockedReports, isEmpty);
  });

  group('entry points', () {
    const renderChannel = MethodChannel('test/media3_guard_render');
    const cutChannel = MethodChannel('test/media3_guard_cut');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() {
      messenger.setMockMethodCallHandler(renderChannel, null);
      messenger.setMockMethodCallHandler(cutChannel, null);
    });

    Future<Media3CrashGuard> blockedGuard() async {
      await dieDuringJob();
      await dieDuringJob();
      return appRun();
    }

    const renderRequest = MediaRenderRequest(
      id: 'render-1',
      outputPath: '/data/work/render-1.mp4',
      items: [
        MediaRenderItem(
          inputPath: '/data/clips/a.mp4',
          startMicroseconds: 0,
          endMicroseconds: 5000000,
        ),
      ],
      fit: MediaRenderFit.stretch,
      width: 1080,
      height: 1920,
      frameRate: 30,
      videoBitsPerSecond: 8000000,
      audio: MediaRenderAudio(mode: MediaRenderAudioMode.copy),
    );

    const cutRequest = NativeClipCutRequest(
      id: 'cut-1',
      inputPath: '/data/clips/a.mp4',
      outputPath: '/data/work/cut-1.mp4',
      startMicroseconds: 0,
      endMicroseconds: 20000000,
      mode: NativeClipCutMode.copy,
      videoBitsPerSecond: 8000000,
    );

    test('a render keeps its running file until the native side answers',
        () async {
      final reply = Completer<Map<String, Object?>>();
      final called = Completer<void>();
      messenger.setMockMethodCallHandler(renderChannel, (call) async {
        if (call.method != 'render') return null;
        called.complete();
        return reply.future;
      });

      final task = await startNativeMediaRender(renderRequest,
          channel: renderChannel, guard: appRun());
      await called.future;
      expect(names().single, startsWith('running-'));

      reply.complete({'ok': true, 'frames': 150, 'elapsedMs': 900});
      expect((await task.task.result).ok, isTrue);
      expect(names(), isEmpty);
    });

    test('a blocked phone never calls the native renderer', () async {
      var calls = 0;
      messenger.setMockMethodCallHandler(renderChannel, (call) async {
        calls += 1;
        return {'ok': true, 'version': 1, 'cfr': true, 'overlay': true};
      });
      final guard = await blockedGuard();

      final task = await startNativeMediaRender(renderRequest,
          channel: renderChannel, guard: guard);
      expect((await task.task.result).error, 'unavailable');
      expect(
          await readNativeMediaRenderCapabilities(
              channel: renderChannel, guard: guard),
          isNull);
      expect(calls, 0);
    });

    test('a clip cut keeps its running file until it answers, and a blocked '
        'phone never cuts natively', () async {
      final reply = Completer<Map<String, Object?>>();
      final called = Completer<void>();
      var calls = 0;
      messenger.setMockMethodCallHandler(cutChannel, (call) async {
        if (call.method != 'cut') return null;
        calls += 1;
        called.complete();
        return reply.future;
      });

      final task = await startNativeClipCut(cutRequest,
          channel: cutChannel, guard: appRun());
      await called.future;
      expect(names().single, startsWith('running-'));
      reply.complete({'ok': true});
      expect((await task.task.result).ok, isTrue);
      expect(names(), isEmpty);

      final blocked = await startNativeClipCut(cutRequest,
          channel: cutChannel, guard: await blockedGuard());
      expect((await blocked.task.result).error, 'unavailable');
      expect(calls, 1);
    });
  });
}
