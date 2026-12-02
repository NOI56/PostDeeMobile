import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_image_picker.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_image_size.dart';

// 6x4 pictures in each format the photo picker commonly returns.
final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAYAAAAECAIAAAAiZtkUAAAAFElEQVR4nGM8IWfDgAqY0PhECwEAVdwBKmIESzcAAAAASUVORK5CYII=');
final _jpeg = base64Decode(
    '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAAEAAYDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDk6KKK4z9KP//Z');
final _webp = base64Decode(
    'UklGRjgAAABXRUJQVlA4ICwAAACQAQCdASoGAAQAAUAmJaACdLoAA5gA/vD6K67xaUa/+8Z//cZ//cZ/7uAAAA==');

/// Behaves like the web engine's encoded descriptor: it can make a codec
/// but has no size until the picture is decoded.
class _WebLikeDescriptor implements ui.ImageDescriptor {
  _WebLikeDescriptor(this._delegate);

  final ui.ImageDescriptor _delegate;

  @override
  int get width =>
      throw UnsupportedError('ImageDescriptor.width is not supported on web.');

  @override
  int get height =>
      throw UnsupportedError('ImageDescriptor.height is not supported on web.');

  @override
  int get bytesPerPixel => throw UnsupportedError('bytesPerPixel');

  @override
  Future<ui.Codec> instantiateCodec(
          {int? targetWidth,
          int? targetHeight,
          ui.TargetPixelFormat targetFormat = ui.TargetPixelFormat.dontCare}) =>
      _delegate.instantiateCodec(
          targetWidth: targetWidth,
          targetHeight: targetHeight,
          targetFormat: targetFormat);

  @override
  void dispose() => _delegate.dispose();
}

Future<Uint8List> _detailedPng(int width, int height) async {
  final rgba = Uint8List(width * height * 4);
  var random = 12345;
  for (var pixel = 0; pixel < width * height; pixel++) {
    for (var channel = 0; channel < 3; channel++) {
      random = (random * 1664525 + 1013904223) & 0xffffffff;
      rgba[pixel * 4 + channel] = random >> 24;
    }
    rgba[pixel * 4 + 3] = 255;
  }
  final pending = Completer<ui.Image>();
  ui.decodeImageFromPixels(
      rgba, width, height, ui.PixelFormat.rgba8888, pending.complete);
  final image = await pending.future;
  final source = (await image.toByteData(format: ui.ImageByteFormat.png))!
      .buffer
      .asUint8List();
  image.dispose();
  return source;
}

Future<(int, int)> _pngSize(Uint8List png) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(png);
  final descriptor = await ui.ImageDescriptor.encoded(buffer);
  final size = (descriptor.width, descriptor.height);
  descriptor.dispose();
  buffer.dispose();
  return size;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
      'normalizer resizes detailed source to a bounded PNG without full-size upload',
      () async {
    const width = 1800, height = 900;
    final rgba = Uint8List(width * height * 4);
    var random = 12345;
    for (var pixel = 0; pixel < width * height; pixel++) {
      for (var channel = 0; channel < 3; channel++) {
        random = (random * 1664525 + 1013904223) & 0xffffffff;
        rgba[pixel * 4 + channel] = random >> 24;
      }
      rgba[pixel * 4 + 3] = 255;
    }
    final pending = Completer<ui.Image>();
    ui.decodeImageFromPixels(
        rgba, width, height, ui.PixelFormat.rgba8888, pending.complete);
    final image = await pending.future;
    final source = (await image.toByteData(format: ui.ImageByteFormat.png))!
        .buffer
        .asUint8List();
    image.dispose();
    final png = await normalizeLinkInBioImage(source);
    expect(png.length, lessThanOrEqualTo(512 * 1024));
    expect(png.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
    final buffer = await ui.ImmutableBuffer.fromUint8List(png);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    expect(descriptor.width, lessThanOrEqualTo(1280));
    expect(descriptor.height, lessThanOrEqualTo(1280));
    expect(descriptor.width / descriptor.height, closeTo(2, .01));
    descriptor.dispose();
    buffer.dispose();
  });
  test('source cap is enforced before image decoding', () async {
    expect(normalizeLinkInBioImage(Uint8List(20 * 1024 * 1024 + 1)),
        throwsFormatException);
  });

  group('image size without a descriptor size (website)', () {
    for (final (name, bytes) in [
      ('PNG', _png),
      ('JPEG', _jpeg),
      ('WebP', _webp),
    ]) {
      test('decodes the size of a $name picture', () async {
        final size = await decodeLinkInBioImageSize(bytes);
        expect((size.width, size.height), (6, 4));
      });

      test('falls back to decoding when the descriptor has no size ($name)',
          () async {
        final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
        final descriptor =
            _WebLikeDescriptor(await ui.ImageDescriptor.encoded(buffer));
        try {
          final size = await readLinkInBioImageSize(descriptor, bytes);
          expect((size.width, size.height), (6, 4));
        } finally {
          descriptor.dispose();
          buffer.dispose();
        }
      });
    }

    test('a broken file fails instead of returning a size', () async {
      final broken = Uint8List.fromList(
          [..._png.take(24), ...List<int>.filled(40, 0)]);
      await expectLater(
          decodeLinkInBioImageSize(Uint8List.fromList([1, 2, 3, 4, 5])),
          throwsA(anything));
      await expectLater(decodeLinkInBioImageSize(broken), throwsA(anything));
    });

    test('normalizer resizes like on phones when the size must be decoded',
        () async {
      final source = await _detailedPng(1800, 900);
      final png = await normalizeLinkInBioImage(source,
          describeImage: (buffer) async =>
              _WebLikeDescriptor(await ui.ImageDescriptor.encoded(buffer)));
      expect(png.length, lessThanOrEqualTo(512 * 1024));
      final (width, height) = await _pngSize(png);
      expect(width, lessThanOrEqualTo(1280));
      expect(width / height, closeTo(2, .01));
    });

    test('normalizer keeps a small picture at its own size', () async {
      final png = await normalizeLinkInBioImage(_jpeg,
          describeImage: (buffer) async =>
              _WebLikeDescriptor(await ui.ImageDescriptor.encoded(buffer)));
      expect(await _pngSize(png), (6, 4));
    });
  });
}
