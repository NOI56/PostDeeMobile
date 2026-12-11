import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_audio_copy.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_media_limits.dart';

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
      // 12 MiB is the first 300 s at 335.5 kbps.
      const atLimit = CaptionAudioSource(
          codec: 'aac', bitsPerSecond: 335000, durationSeconds: 600);
      const overLimit = CaptionAudioSource(
          codec: 'aac', bitsPerSecond: 336000, durationSeconds: 600);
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

    test('only the first 5 minutes of a longer clip count', () {
      // 10 minutes at 256 kbps would be 19.2 MB; its first 300 s are 9.6 MB.
      expect(
          captionAudioCanCopy(const CaptionAudioSource(
              codec: 'aac', bitsPerSecond: 256000, durationSeconds: 600)),
          isTrue);
      expect(aiCaptionSourceSeconds(600), 300);
      expect(aiCaptionSourceSeconds(42.5), 42.5);
      expect(aiCaptionSourceSeconds(null), isNull);
      expect(aiCaptionClipIsLonger(300), isFalse);
      expect(aiCaptionClipIsLonger(300.5), isTrue);
      expect(aiCaptionClipIsLonger(null), isFalse);
    });
  });

  group('split parts the AI can see', () {
    test('a part inside the first 5 minutes keeps its times', () {
      expect(aiCaptionPartRange(30, 90), (start: 30.0, end: 90.0));
    });

    test('a part that runs past 5 minutes ends there', () {
      expect(aiCaptionPartRange(290, 350), (start: 290.0, end: 300.0));
    });

    test('a part that starts at or after 5 minutes gets no range', () {
      expect(aiCaptionPartRange(300, 360), isNull);
      expect(aiCaptionPartRange(320, 380), isNull);
    });
  });
}
