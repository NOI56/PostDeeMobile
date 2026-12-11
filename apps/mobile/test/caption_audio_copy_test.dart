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
      // 8 MiB is the first 180 s at 372.8 kbps.
      const atLimit = CaptionAudioSource(
          codec: 'aac', bitsPerSecond: 372000, durationSeconds: 600);
      const overLimit = CaptionAudioSource(
          codec: 'aac', bitsPerSecond: 373000, durationSeconds: 600);
      expect(captionAudioCanCopy(atLimit), isTrue);
      expect(captionAudioCanCopy(overLimit), isFalse);
      // The Smart preview keeps half of that for its own sound.
      expect(
          captionAudioCanCopy(atLimit,
              maxBytes: captionPreviewAudioCopyMaxBytes),
          isFalse);
      expect(
          captionPreviewAudioCopyMaxBytes, lessThan(captionAudioCopyMaxBytes));
    });

    test('only the first 3 minutes of a longer clip count', () {
      // 10 minutes at 128 kbps would be 9.6 MB; its first 180 s are 2.9 MB.
      expect(
          captionAudioCanCopy(const CaptionAudioSource(
              codec: 'aac', bitsPerSecond: 128000, durationSeconds: 600)),
          isTrue);
      expect(aiCaptionSourceSeconds(600), 180);
      expect(aiCaptionSourceSeconds(42.5), 42.5);
      expect(aiCaptionSourceSeconds(null), isNull);
      expect(aiCaptionClipIsLonger(180), isFalse);
      expect(aiCaptionClipIsLonger(180.5), isTrue);
      expect(aiCaptionClipIsLonger(null), isFalse);
    });
  });

  group('split parts the AI can see', () {
    test('a part inside the first 3 minutes keeps its times', () {
      expect(aiCaptionPartRange(30, 90), (start: 30.0, end: 90.0));
    });

    test('a part that runs past 3 minutes ends there', () {
      expect(aiCaptionPartRange(170, 230), (start: 170.0, end: 180.0));
    });

    test('a part that starts at or after 3 minutes gets no range', () {
      expect(aiCaptionPartRange(180, 240), isNull);
      expect(aiCaptionPartRange(200, 260), isNull);
    });
  });
}
