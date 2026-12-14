import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_audio_copy.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_media_limits.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart'
    show aiCaptionWholeClipMaxBytes;

void main() {
  group('captionAudioCanCopy', () {
    test('small mono or stereo AAC with a known size is copied', () {
      expect(
          captionAudioCanCopy(const CaptionAudioSource(
              codec: 'aac',
              channels: 2,
              bitsPerSecond: 128000,
              durationSeconds: 60)),
          isTrue);
      expect(
          captionAudioCanCopy(const CaptionAudioSource(
              codec: 'AAC',
              channels: 1,
              bitsPerSecond: 64000,
              durationSeconds: 30)),
          isTrue);
      // An unknown channel count alone does not stop the copy.
      expect(
          captionAudioCanCopy(const CaptionAudioSource(
              codec: 'aac', bitsPerSecond: 128000, durationSeconds: 60)),
          isTrue);
    });

    test('other codecs, surround sound or unknown sizes are encoded', () {
      expect(captionAudioCanCopy(null), isFalse);
      for (final source in const [
        CaptionAudioSource(
            codec: 'opus', bitsPerSecond: 96000, durationSeconds: 60),
        CaptionAudioSource(
            codec: null, bitsPerSecond: 96000, durationSeconds: 60),
        CaptionAudioSource(
            codec: 'aac',
            channels: 6,
            bitsPerSecond: 384000,
            durationSeconds: 60),
        CaptionAudioSource(codec: 'aac', durationSeconds: 60),
        CaptionAudioSource(codec: 'aac', bitsPerSecond: 0, durationSeconds: 60),
        CaptionAudioSource(codec: 'aac', bitsPerSecond: 128000),
        CaptionAudioSource(
            codec: 'aac', bitsPerSecond: 128000, durationSeconds: 0),
        CaptionAudioSource(
            codec: 'aac',
            bitsPerSecond: 128000,
            durationSeconds: double.infinity),
      ]) {
        expect(captionAudioCanCopy(source), isFalse,
            reason: '${source.codec} ${source.channels} '
                '${source.bitsPerSecond} ${source.durationSeconds}');
      }
    });

    test('sound over the byte budget is encoded', () {
      // 12 MiB is the first 600 s at 167.7 kbps.
      const atLimit = CaptionAudioSource(
          codec: 'aac', bitsPerSecond: 167000, durationSeconds: 1200);
      const overLimit = CaptionAudioSource(
          codec: 'aac', bitsPerSecond: 168000, durationSeconds: 1200);
      expect(captionAudioCanCopy(atLimit), isTrue);
      expect(captionAudioCanCopy(overLimit), isFalse);
      // The Smart preview keeps less room for its own sound.
      expect(
          captionAudioCanCopy(atLimit,
              maxBytes: captionPreviewAudioCopyMaxBytes),
          isFalse);
      expect(
          captionPreviewAudioCopyMaxBytes, lessThan(captionAudioCopyMaxBytes));
    });

    test('a 5-minute clip keeps the budget it had: up to 335 kbps', () {
      // 12 MiB is 300 s at 335.5 kbps.
      expect(
          captionAudioCanCopy(const CaptionAudioSource(
              codec: 'aac', bitsPerSecond: 335000, durationSeconds: 300)),
          isTrue);
      expect(
          captionAudioCanCopy(const CaptionAudioSource(
              codec: 'aac', bitsPerSecond: 336000, durationSeconds: 300)),
          isFalse);
    });

    test('only the first 10 minutes of a longer clip count', () {
      // 20 minutes at 128 kbps would be 19.2 MB; its first 600 s are 9.6 MB.
      expect(
          captionAudioCanCopy(const CaptionAudioSource(
              codec: 'aac', bitsPerSecond: 128000, durationSeconds: 1200)),
          isTrue);
      expect(aiCaptionMaxSourceSeconds, 600);
      expect(aiCaptionSourceSeconds(1200), 600);
      expect(aiCaptionSourceSeconds(420), 420);
      expect(aiCaptionSourceSeconds(42.5), 42.5);
      expect(aiCaptionSourceSeconds(null), isNull);
      expect(aiCaptionClipIsLonger(600), isFalse);
      expect(aiCaptionClipIsLonger(600.5), isTrue);
      expect(aiCaptionClipIsLonger(null), isFalse);
    });

    test('a 7-minute clip is no longer cut', () {
      expect(aiCaptionClipIsLonger(420), isFalse);
      expect(aiCaptionClipIsLonger(301), isFalse);
      expect(aiCaptionClipIsLonger(660), isTrue);
    });
  });

  group('Smart preview sound copy budget', () {
    test('a look of 5 minutes or less keeps the full 8 MiB', () {
      for (final seconds in [0.0, 60.0, 300.0]) {
        expect(captionPreviewAudioCopyBudget(seconds),
            captionPreviewAudioCopyMaxBytes,
            reason: '$seconds s');
      }
    });

    test('the 10-minute look leaves 4,800,000 bytes, 64 kbps', () {
      expect(captionPreviewAudioCopyBudget(600), 4800000);
      expect(
          captionPreviewAudioCopyBudget(600) +
              600 * captionPreviewPictureBytesPerSecond,
          aiCaptionPreviewMaxBytes);
      // A 10-minute look at 128 kbps is encoded, at 64 kbps copied.
      expect(
          captionAudioCanCopy(
              const CaptionAudioSource(
                  codec: 'aac', bitsPerSecond: 128000, durationSeconds: 660),
              maxBytes: captionPreviewAudioCopyBudget(600)),
          isFalse);
      expect(
          captionAudioCanCopy(
              const CaptionAudioSource(
                  codec: 'aac', bitsPerSecond: 64000, durationSeconds: 660),
              maxBytes: captionPreviewAudioCopyBudget(600)),
          isTrue);
    });

    test('never below 0, and an unknown look gets nothing', () {
      expect(captionPreviewAudioCopyBudget(100000), 0);
      expect(captionPreviewAudioCopyBudget(double.infinity), 0);
      expect(captionPreviewAudioCopyBudget(double.nan), 0);
    });

    test('the preview limit leaves room for the stills', () {
      expect(aiCaptionPreviewMaxBytes, lessThan(aiCaptionWholeClipMaxBytes));
      // FFmpeg's -fs overshoots by about 1.5%.
      expect(aiCaptionPreviewMaxBytes * 1.015,
          lessThan(aiCaptionWholeClipMaxBytes));
    });
  });

  group('split parts the AI can see', () {
    test('a part inside the first 10 minutes keeps its times', () {
      expect(aiCaptionPartRange(30, 90), (start: 30.0, end: 90.0));
      expect(aiCaptionPartRange(290, 350), (start: 290.0, end: 350.0));
    });

    test('a part that runs past 10 minutes ends there', () {
      expect(aiCaptionPartRange(590, 650), (start: 590.0, end: 600.0));
    });

    test('a part that starts at or after 10 minutes gets no range', () {
      expect(aiCaptionPartRange(600, 660), isNull);
      expect(aiCaptionPartRange(620, 680), isNull);
    });
  });
}
