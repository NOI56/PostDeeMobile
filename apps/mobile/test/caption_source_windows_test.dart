import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_source_windows.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_media_limits.dart';

void main() {
  group('how long each part is shown', () {
    test('up to 30 s a part while 5 minutes go round', () {
      expect(captionPartWindowSeconds([90, 90]), [30, 30]);
      expect(
          captionPartWindowSeconds(List.filled(10, 60)), List.filled(10, 30));
    });

    test('twenty parts share 5 minutes, 15 s each', () {
      expect(
          captionPartWindowSeconds(List.filled(20, 60)), List.filled(20, 15));
    });

    test('thirty parts get 10 s each', () {
      expect(
          captionPartWindowSeconds(List.filled(30, 60)), List.filled(30, 10));
    });

    test('a short part is shown whole and its time goes to the others', () {
      // 12 parts: 25 s each, but two 5 s parts leave 29 s for the rest.
      final shares = captionPartWindowSeconds([5, 5, ...List.filled(10, 60)]);
      expect(shares.take(2), [5, 5]);
      expect(shares.skip(2), List.filled(10, 29));
      expect(shares.reduce((a, b) => a + b), 300);
    });

    test('a set keeps 5 minutes while a whole clip is looked at for 10', () {
      expect(aiCaptionWindowsMaxSeconds, 300);
      expect(aiCaptionMaxSourceSeconds, 600);
      final shares = captionPartWindowSeconds(List.filled(20, 60));
      expect(shares.reduce((a, b) => a + b), 300);
    });

    test('never more than 5 minutes together', () {
      final shares = captionPartWindowSeconds(List.filled(13, 100));
      expect(shares.reduce((a, b) => a + b), lessThanOrEqualTo(300));
      expect(shares.first, closeTo(300 / 13, 0.001));
    });
  });

  group('part windows', () {
    test('each part starts its window, in the order given', () {
      final windows = captionPartWindows([
        (start: 0, end: 120),
        (start: 120, end: 240),
        (start: 240, end: 360),
      ])!;
      expect([for (final w in windows.windows) w.start], [0, 120, 240]);
      expect([for (final w in windows.windows) w.seconds], [30, 30, 30]);
      expect(windows.totalSeconds, 90);
      expect(windows.offsetOf(2), 60);
      expect(windows.lastSourceSecond, 270);
    });

    test('maps a second of the joined media back to the clip', () {
      final windows = captionPartWindows([
        (start: 0, end: 120),
        (start: 120, end: 240),
      ])!;
      expect(windows.sourceSecondAt(1), 1);
      expect(windows.sourceSecondAt(30), 120);
      expect(windows.sourceSecondAt(45), 135);
      expect(windows.sourceSecondAt(99), 150);
    });

    test('parts that overlap (channels split differently) keep each window',
        () {
      final windows = captionPartWindows([
        (start: 0, end: 200),
        (start: 0, end: 100),
        (start: 100, end: 200),
      ])!;
      expect([for (final w in windows.windows) w.start], [0, 0, 100]);
    });

    test('needs two parts with length', () {
      expect(captionPartWindows([(start: 0, end: 60)]), isNull);
      expect(captionPartWindows([(start: 0, end: 60), (start: 60, end: 60)]),
          isNull);
      expect(captionPartWindows([(start: -1, end: 60), (start: 60, end: 90)]),
          isNull);
    });

    test('the key changes with the windows', () {
      final a =
          captionPartWindows([(start: 0, end: 60), (start: 60, end: 120)])!;
      final b =
          captionPartWindows([(start: 0, end: 60), (start: 60, end: 130)])!;
      final c =
          captionPartWindows([(start: 0, end: 70), (start: 70, end: 130)])!;
      expect(a.key, b.key);
      expect(a.key, isNot(c.key));
    });
  });

  group('FFmpeg input', () {
    final windows = captionPartWindows([
      (start: 0, end: 120),
      (start: 125.5, end: 240),
    ])!;

    test('a concat list with each window and a quoted path', () {
      expect(
          captionWindowsConcatList("/data/it's clip.mp4", windows),
          "ffconcat version 1.0\n"
          "file '/data/it'\\''s clip.mp4'\n"
          'inpoint 0.000\n'
          'outpoint 30.000\n'
          "file '/data/it'\\''s clip.mp4'\n"
          'inpoint 125.500\n'
          'outpoint 155.500\n');
    });

    test('sound to encode reads each window from its start', () {
      expect(captionWindowsSoundInputs('/clip.mp4', windows), [
        '-ss', '0.000', '-t', '30.000', '-i', '/clip.mp4', //
        '-ss', '125.500', '-t', '30.000', '-i', '/clip.mp4', //
        '-filter_complex', '[0:a:0][1:a:0]concat=n=2:v=0:a=1[sound]', //
        '-map', '[sound]',
      ]);
    });
  });
}
