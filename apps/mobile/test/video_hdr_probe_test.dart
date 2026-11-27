import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/video_hdr_probe.dart';

void main() {
  group('videoIsHdrFromProbe', () {
    Map<String, Object?> probe(Object? colorTransfer) => {
          'streams': [
            {'color_transfer': colorTransfer},
          ],
        };

    test('HLG is HDR', () {
      expect(videoIsHdrFromProbe(probe('arib-std-b67')), isTrue);
    });

    test('PQ (HDR10) is HDR', () {
      expect(videoIsHdrFromProbe(probe('smpte2084')), isTrue);
    });

    test('reads the FFprobe JSON text as decoded', () {
      expect(
        videoIsHdrFromProbe(jsonDecode(
          '{"programs":[],"streams":[{"color_transfer":"arib-std-b67"}]}',
        )),
        isTrue,
      );
    });

    test('SDR transfers are not HDR', () {
      for (final transfer in ['bt709', 'smpte170m', 'bt470bg', 'unknown']) {
        expect(videoIsHdrFromProbe(probe(transfer)), isFalse,
            reason: transfer);
      }
    });

    test('a missing transfer is not HDR', () {
      expect(videoIsHdrFromProbe(probe(null)), isFalse);
      expect(
          videoIsHdrFromProbe({
            'streams': [<String, Object?>{}],
          }),
          isFalse);
      expect(videoIsHdrFromProbe({'streams': <Object?>[]}), isFalse);
      expect(videoIsHdrFromProbe(<String, Object?>{}), isFalse);
    });

    test('a malformed answer is not HDR', () {
      expect(videoIsHdrFromProbe(null), isFalse);
      expect(videoIsHdrFromProbe('arib-std-b67'), isFalse);
      expect(videoIsHdrFromProbe(['arib-std-b67']), isFalse);
      expect(videoIsHdrFromProbe({'streams': 'arib-std-b67'}), isFalse);
      expect(
          videoIsHdrFromProbe({
            'streams': ['arib-std-b67'],
          }),
          isFalse);
      expect(videoIsHdrFromProbe(probe(2084)), isFalse);
    });
  });

  test('probeVideoIsHdr answers false off a phone instead of throwing',
      () async {
    expect(await probeVideoIsHdr(File('missing-clip.mp4')), isFalse);
  });
}
