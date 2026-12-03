import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/support/support_picture.dart';

Future<Uint8List> _noisyPng(int width, int height) async {
  final random = Random(7);
  final pixels = Uint8List(width * height * 4);
  for (var i = 0; i < pixels.length; i++) {
    pixels[i] = i % 4 == 3 ? 255 : random.nextInt(256);
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
  final descriptor = ui.ImageDescriptor.raw(buffer,
      width: width, height: height, pixelFormat: ui.PixelFormat.rgba8888);
  final codec = await descriptor.instantiateCodec();
  final image = (await codec.getNextFrame()).image;
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  codec.dispose();
  descriptor.dispose();
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

void main() {
  test('names the picture types the server accepts from their first bytes', () {
    expect(supportPictureContentType(Uint8List.fromList([0xff, 0xd8, 0xff, 0xe1, 0, 0])), 'image/jpeg');
    expect(
        supportPictureContentType(
            Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 0])),
        'image/png');
    expect(supportPictureContentType(Uint8List.fromList('RIFF\x00\x00\x00\x00WEBPVP8 '.codeUnits)), 'image/webp');
    // HEIC from an iPhone and a video are not among them.
    expect(supportPictureContentType(Uint8List.fromList('\x00\x00\x00\x18ftypheic'.codeUnits)), isNull);
    expect(supportPictureContentType(Uint8List.fromList('\x00\x00\x00\x18ftypmp42'.codeUnits)), isNull);
  });

  test('keeps a small accepted picture as it is', () async {
    final jpeg = Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3, 0xff, 0xd9]);
    final prepared = await prepareSupportPicture(jpeg);
    expect(prepared.contentType, 'image/jpeg');
    expect(identical(prepared.bytes, jpeg), isTrue);
  });

  testWidgets('shrinks a picture over 1 MB into a smaller PNG', (tester) async {
    await tester.runAsync(() async {
      final big = await _noisyPng(900, 700);
      expect(big.length, greaterThan(supportImageMaxBytes));
      final prepared = await prepareSupportPicture(big);
      expect(prepared.contentType, 'image/png');
      expect(prepared.bytes.length, lessThanOrEqualTo(supportImageMaxBytes));
      expect(supportPictureContentType(prepared.bytes), 'image/png');
      final codec = await ui.instantiateImageCodec(prepared.bytes);
      final image = (await codec.getNextFrame()).image;
      expect(image.width, lessThan(900));
      expect(image.width / image.height, closeTo(900 / 700, 0.02));
      image.dispose();
      codec.dispose();
    });
  });

  testWidgets('refuses bytes that are not a picture', (tester) async {
    await tester.runAsync(() async {
      await expectLater(
          prepareSupportPicture(Uint8List.fromList('\x00\x00\x00\x18ftypmp42 not a picture'.codeUnits)),
          throwsA(isA<SupportPictureException>()
              .having((e) => e.problem, 'problem', SupportPictureProblem.unsupported)));
    });
  });
}
