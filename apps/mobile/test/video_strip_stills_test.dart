import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/cover_frame_stills.dart';
import 'package:postdee_mobile/features/uploader/video_strip_stills.dart';

void main() {
  late NativeVideoStillReader? originalReader;
  late Duration originalTimeout;
  final asked = <NativeVideoStillRequest>[];
  final native = Uint8List.fromList([1, 2, 3]);
  final ffmpeg = Uint8List.fromList([9, 9]);

  setUp(() {
    originalReader = nativeVideoStillReader;
    originalTimeout = nativeVideoStillTimeout;
    asked.clear();
    resetNativeVideoStillMemory();
  });

  tearDown(() {
    nativeVideoStillReader = originalReader;
    nativeVideoStillTimeout = originalTimeout;
    resetNativeVideoStillMemory();
  });

  File clip(String name) =>
      File('${Directory.systemTemp.path}${Platform.pathSeparator}$name');

  test('is off on the test machine, so FFmpeg alone reads there', () {
    expect(originalReader, isNull);
  });

  test('takes the phone reader\'s still and skips FFmpeg', () async {
    nativeVideoStillReader = (request) async {
      asked.add(request);
      return native;
    };
    var fallbacks = 0;

    final bytes = await readVideoStill(clip('a.mp4'),
        frameTimeMs: 4500,
        width: 72,
        height: 128,
        toleranceMs: 1500, fallback: () async {
      fallbacks++;
      return ffmpeg;
    });

    expect(bytes, native);
    expect(fallbacks, 0);
    expect(asked.single.path, clip('a.mp4').absolute.path);
    expect(asked.single.toArguments(), {
      'path': clip('a.mp4').absolute.path,
      'timeMs': 4500,
      'width': 72,
      'height': 128,
      'toleranceMs': 1500,
      'hardware': false,
    });
  });

  test('a clip the phone reader fails on goes to FFmpeg from then on',
      () async {
    nativeVideoStillReader = (request) async {
      asked.add(request);
      return request.path.endsWith('bad.mp4') ? null : native;
    };
    Future<Uint8List?> read(String name) => readVideoStill(clip(name),
        frameTimeMs: 0, width: 72, height: 128, fallback: () async => ffmpeg);

    expect(await read('bad.mp4'), ffmpeg);
    expect(await read('bad.mp4'), ffmpeg);
    expect(await read('good.mp4'), native);
    expect(asked.map((request) => request.path.split(RegExp(r'[\\/]')).last),
        ['bad.mp4', 'good.mp4']);
  });

  test('an empty answer or an error also falls back', () async {
    nativeVideoStillReader = (request) async {
      if (request.path.endsWith('empty.mp4')) return Uint8List(0);
      throw StateError('decoder');
    };
    Future<Uint8List?> read(String name) => readVideoStill(clip(name),
        frameTimeMs: 0, width: 72, height: 128, fallback: () async => ffmpeg);

    expect(await read('empty.mp4'), ffmpeg);
    expect(await read('throws.mp4'), ffmpeg);
  });

  test('a slow clip goes to FFmpeg; two slow stills stop the reader',
      () async {
    nativeVideoStillTimeout = const Duration(milliseconds: 20);
    nativeVideoStillReader = (request) {
      asked.add(request);
      return Completer<Uint8List?>().future;
    };
    Future<Uint8List?> read(String name) => readVideoStill(clip(name),
        frameTimeMs: 0, width: 72, height: 128, fallback: () async => ffmpeg);

    expect(await read('slow.mp4'), ffmpeg);
    expect(await read('slow.mp4'), ffmpeg);
    expect(await read('other.mp4'), ffmpeg);
    expect(await read('third.mp4'), ffmpeg);
    expect(asked.map((request) => request.path.split(RegExp(r'[\\/]')).last),
        ['slow.mp4', 'other.mp4']);
  });

  test('stills are sent one at a time, so waiting does not count', () async {
    nativeVideoStillTimeout = const Duration(milliseconds: 150);
    var running = 0;
    var most = 0;
    nativeVideoStillReader = (request) async {
      running++;
      most = running > most ? running : most;
      await Future<void>.delayed(const Duration(milliseconds: 60));
      running--;
      return native;
    };

    final stills = await Future.wait([
      for (var index = 0; index < 5; index++)
        readVideoStill(clip('lanes.mp4'),
            frameTimeMs: index * 1000,
            width: 72,
            height: 128,
            fallback: () async => ffmpeg),
    ]);

    // Five stills take 300 ms in all, longer than the timeout, yet none
    // timed out: each waited its turn before its clock started.
    expect(stills, everyElement(native));
    expect(most, 1);
  });

  test('strip stills are 72 x 128 with FFmpeg as the fallback', () async {
    nativeVideoStillReader = (request) async {
      asked.add(request);
      return native;
    };

    expect(await readStripStill(clip('s.mp4'), 3000, toleranceMs: 700),
        native);
    expect(asked.single.width, stripStillWidth);
    expect(asked.single.height, stripStillHeight);
    expect(asked.single.toleranceMs, 700);
    expect(asked.single.frameTimeMs, 3000);
  });

  test('cover stills keep the cover strip size', () async {
    nativeVideoStillReader = (request) async {
      asked.add(request);
      return native;
    };

    final read = coverFrameStillReader(toleranceMs: 1000);
    expect(await read(clip('c.mp4'), 5000), native);
    expect(asked.single.width, coverFrameStillWidth);
    expect(asked.single.height, coverFrameStillHeight);
    expect(asked.single.toleranceMs, 1000);
  });

  test('a key frame within half the gap between stills may stand in', () {
    // Ten stills across 20 s are 2 s apart: up to 1 s either side.
    expect(stripStillToleranceMs(20000, 10), 1000);
    expect(stripStillToleranceMs(76000, 24), 1583);
    expect(stripStillToleranceMs(0, 10), 0);
    expect(stripStillToleranceMs(20000, 0), 0);
  });
}
