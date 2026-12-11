import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/cover_frame_stills.dart';
import 'package:postdee_mobile/features/uploader/publish_picture_shape.dart';

void main() {
  test('strip stills sit in the middle of equal parts of the clip', () {
    expect(coverFrameStillTimesMs(20000), [
      1000, 3000, 5000, 7000, 9000, 11000, 13000, 15000, 17000, 19000, //
    ]);
    expect(coverFrameStillTimesMs(20000, count: 4), [2500, 7500, 12500, 17500]);
    expect(coverFrameStillTimesMs(0), isEmpty);
    expect(coverFrameStillTimesMs(-5), isEmpty);
  });

  test('a strip still is read in square pixels and cut to 9:16 like the cover',
      () {
    final arguments = buildCoverFrameStillArguments(
      inputPath: 'in put.mp4',
      outputPath: 'out.jpg',
      frameTimeMs: 6500,
    );
    // A quick keyframe seek on the input: one decoded frame per still.
    final input = arguments.indexOf('-i');
    expect(arguments.indexOf('-noaccurate_seek'), lessThan(input));
    expect(arguments.indexOf('-ss'), lessThan(input));
    expect(arguments[arguments.indexOf('-ss') + 1], '6.500');
    expect(arguments[input + 1], 'in put.mp4');
    expect(arguments.last, 'out.jpg');
    expect(arguments[arguments.indexOf('-frames:v') + 1], '1');
    final filters = arguments[arguments.indexOf('-vf') + 1].split(',');
    // A clip stored in non-square pixels is widened before the cut, so the
    // strip is not squeezed (owner, 2026-12-11).
    expect(arguments[arguments.indexOf('-vf') + 1],
        startsWith(publishSquarePixelsFilter));
    expect(filters, contains('crop=108:192'));
    expect(filters,
        contains('scale=108:192:force_original_aspect_ratio=increase'));
  });

  group('FfmpegCoverFrameStills', () {
    late Directory root;
    setUp(() => root = Directory.systemTemp.createTempSync('cover-strip-'));
    tearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    Future<Directory> working() async =>
        Directory('${root.path}${Platform.pathSeparator}work')..createSync();

    test('returns the still and removes its folder', () async {
      List<String>? ran;
      final reader = FfmpegCoverFrameStills(
        createWorkingDirectory: working,
        runCommand: (arguments) async {
          ran = arguments;
          File(arguments.last).writeAsBytesSync([1, 2, 3]);
          return true;
        },
      );
      final bytes = await reader(File('clip.mp4'), 3000);
      expect(bytes, Uint8List.fromList([1, 2, 3]));
      expect(ran![ran!.indexOf('-ss') + 1], '3.000');
      expect(
          Directory('${root.path}${Platform.pathSeparator}work').existsSync(),
          isFalse);
    });

    test('gives null when FFmpeg fails, writes nothing or too much', () async {
      Future<Uint8List?> read(Future<bool> Function(List<String>) run) =>
          FfmpegCoverFrameStills(
                  createWorkingDirectory: working, runCommand: run)
              .call(File('clip.mp4'), 0);

      expect(await read((_) async => false), isNull);
      expect(await read((_) async => true), isNull);
      expect(
          await read((arguments) async {
            File(arguments.last).writeAsBytesSync(
                List<int>.filled(FfmpegCoverFrameStills.maxStillBytes + 1, 0));
            return true;
          }),
          isNull);
      expect(await read((_) async => throw StateError('no FFmpeg')), isNull);
    });
  });
}
