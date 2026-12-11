import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_audio_copy.dart';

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
      // 8 MiB at 256 kbps is 262 s.
      const atLimit = CaptionAudioSource(
          codec: 'aac', bitsPerSecond: 256000, durationSeconds: 262);
      const overLimit = CaptionAudioSource(
          codec: 'aac', bitsPerSecond: 256000, durationSeconds: 263);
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
  });
}
