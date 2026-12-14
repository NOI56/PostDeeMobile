import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_source_windows.dart';

void main() {
  group('how long each part is shown', () {
    test('up to 30 s a part while 10 minutes go round', () {
      expect(captionPartWindowSeconds([90, 90]), [30, 30]);
      expect(
          captionPartWindowSeconds(List.filled(10, 60)), List.filled(10, 30));
    });

    test('twenty parts share 10 minutes, 30 s each', () {
      final shares = captionPartWindowSeconds(List.filled(20, 60));
      expect(shares, List.filled(20, 30));
      expect(shares.reduce((a, b) => a + b), 600);
    });

    test('thirty parts get 20 s each', () {
      final shares = captionPartWindowSeconds(List.filled(30, 60));
      expect(shares, List.filled(30, 20));
      expect(shares.reduce((a, b) => a + b), 600);
    });

    test('a short part is shown whole and its time goes to the others', () {
      // 22 parts: 27.3 s each, but two 5 s parts leave 29.5 s for the rest.
      final shares = captionPartWindowSeconds([5, 5, ...List.filled(20, 60)]);
      expect(shares.take(2), [5, 5]);
      expect(shares.skip(2), List.filled(20, 29.5));
      expect(shares.reduce((a, b) => a + b), 600);
    });

    test('never more than 10 minutes together', () {
      final shares = captionPartWindowSeconds(List.filled(26, 100));
      expect(shares.reduce((a, b) => a + b), lessThanOrEqualTo(600));
      expect(shares.first, closeTo(600 / 26, 0.001));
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

    test('twenty or thirty parts of a long clip show 10 minutes together',
        () {
      final twenty = captionPartWindows([
        for (var index = 0; index < 20; index++)
          (start: index * 60.0, end: (index + 1) * 60.0),
      ])!;
      expect([for (final w in twenty.windows) w.seconds], List.filled(20, 30));
      expect(twenty.totalSeconds, 600);
      expect(twenty.offsetOf(19), 570);
      final thirty = captionPartWindows([
        for (var index = 0; index < 30; index++)
          (start: index * 60.0, end: (index + 1) * 60.0),
      ])!;
      expect([for (final w in thirty.windows) w.seconds], List.filled(30, 20));
      expect(thirty.totalSeconds, 600);
      expect(thirty.lastSourceSecond, 29 * 60.0 + 20);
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
