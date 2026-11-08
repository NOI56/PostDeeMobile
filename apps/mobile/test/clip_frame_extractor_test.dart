import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/clip_frame_extractor.dart';

void main() {
  test(
      'cleanup deletes extraction outputs and always preserves the source clip',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('postdee-frame-cleanup-test-');
    addTearDown(() => directory.delete(recursive: true));
    final source = File('${directory.path}/clip.mp4')
      ..writeAsBytesSync([1, 2, 3]);
    final frame = File('${directory.path}/frame.jpg')..writeAsBytesSync([4, 5]);
    await cleanupExtractedCaptionFrames([frame, source], source);
    expect(await frame.exists(), isFalse);
    expect(await source.readAsBytes(), [1, 2, 3]);
    expect(await directory.exists(), isTrue);
  });

  // FFmpegKit.execute re-splits a command string, so a quote in a file path
  // could break out of its argument. Each path must stay one argument.
  test('frame extraction passes each path as a single FFmpeg argument', () {
    expect(
      buildClipFrameArguments(
        seconds: 1.5,
        inputPath: "/tmp/seller's clip -vf x.mp4",
        outputPath: '/tmp/out dir/frame_1.jpg',
      ),
      [
        '-y',
        '-ss',
        '1.50',
        '-i',
        "/tmp/seller's clip -vf x.mp4",
        '-frames:v',
        '1',
        '-vf',
        'scale=480:480:force_original_aspect_ratio=increase:force_divisible_by=2',
        '-q:v',
        '3',
        '/tmp/out dir/frame_1.jpg',
      ],
    );
  });

  group('caption frame timestamps', () {
    test('a 3-minute clip gets one frame near the start and nine spread over the rest', () {
      final timestamps = captionFrameTimestamps(180, aiCaptionMaxFrames);
      expect(timestamps, hasLength(10));
      expect(timestamps.first, 1);
      final gaps = [
        for (var index = 1; index < timestamps.length; index += 1)
          timestamps[index] - timestamps[index - 1],
      ];
      for (final gap in gaps) {
        expect(gap, closeTo(17.9, 0.01));
      }
      expect(timestamps.last, lessThan(180));
    });

    test('short clips get at most one frame per second without duplicates', () {
      final five = captionFrameTimestamps(5, aiCaptionMaxFrames);
      expect(five, [1, 2, 3, 4]);
      expect(captionFrameTimestamps(10, aiCaptionMaxFrames), hasLength(9));
      expect(captionFrameTimestamps(1.5, aiCaptionMaxFrames), [0]);
      for (final duration in [2.0, 3.3, 7.9, 12.0, 61.0]) {
        final timestamps = captionFrameTimestamps(duration, aiCaptionMaxFrames);
        expect(timestamps.toSet(), hasLength(timestamps.length));
        expect(timestamps.every((seconds) => seconds < duration), isTrue);
      }
    });

    test('an unknown duration keeps the single frame at the start', () {
      expect(captionFrameTimestamps(null, aiCaptionMaxFrames), [0]);
      expect(captionFrameTimestamps(0, aiCaptionMaxFrames), [0]);
    });
  });
}
