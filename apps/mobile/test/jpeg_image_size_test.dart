import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/jpeg_image_size.dart';

/// A 54 x 24 still written by FFmpeg (`-f lavfi -i color=s=54x24
/// -frames:v 1 -q:v 3 still.jpg`): JFIF, a comment, the quantisation and
/// Huffman tables, then the frame header.
final _ffmpegStill = base64Decode(
    '/9j/4AAQSkZJRgABAgAAAQABAAD//gAQTGF2YzYyLjE2LjEwMAD/2wBDAAgGBgcGBwgICAgICAkJ'
    'CQoKCgkJCQkKCgoKCgoMDAwKCgoKCgoKDAwMDA0ODQ0NDA0ODg8PDxISEREVFRUZGR//xABMAAEB'
    'AAAAAAAAAAAAAAAAAAAABgEBAQAAAAAAAAAAAAAAAAAAAAYQAQAAAAAAAAAAAAAAAAAAAAARAQAA'
    'AAAAAAAAAAAAAAAAAAD/wAARCAAYADYDASIAAhEAAxEA/9oADAMBAAIRAxEAPwCLASiJAAAAAAAA'
    'AAAAAAf/2Q==');

List<int> _jpeg({
  required int width,
  required int height,
  int frameMarker = 0xC0,
  List<int> before = const [],
}) =>
    [
      0xFF, 0xD8, //
      ...before,
      0xFF, frameMarker, 0x00, 0x11, 0x08, //
      height >> 8, height & 0xFF, width >> 8, width & 0xFF,
      0x03, 0x01, 0x22, 0x00, 0x02, 0x11, 0x01, 0x03, 0x11, 0x01,
      0xFF, 0xD9,
    ];

void main() {
  test('reads the size of a still FFmpeg wrote', () {
    expect(readJpegImageSize(_ffmpegStill), (width: 54, height: 24));
  });

  test('reads a baseline or progressive frame header after other segments',
      () {
    const app0 = [
      0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00, //
      0x01, 0x01, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00,
    ];
    // A Huffman table segment uses C4, which holds no size.
    const huffman = [0xFF, 0xC4, 0x00, 0x03, 0x00];
    expect(readJpegImageSize(_jpeg(width: 1080, height: 486, before: app0)),
        (width: 1080, height: 486));
    expect(
        readJpegImageSize(_jpeg(
            width: 864, height: 1920, frameMarker: 0xC2, before: huffman)),
        (width: 864, height: 1920));
    // Fill bytes before a marker are allowed.
    expect(
        readJpegImageSize(
            _jpeg(width: 2, height: 4, before: const [0xFF, 0xFF])),
        (width: 2, height: 4));
  });

  test('gives null for anything else', () {
    expect(readJpegImageSize(const []), isNull);
    // A PNG.
    expect(
        readJpegImageSize(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A]),
        isNull);
    // The picture data before any frame header.
    expect(
        readJpegImageSize(const [0xFF, 0xD8, 0xFF, 0xDA, 0x00, 0x02, 0xFF, 0xD9]),
        isNull);
    // Cut off inside the frame header.
    expect(readJpegImageSize(_jpeg(width: 10, height: 10).sublist(0, 8)),
        isNull);
    // A zero side.
    expect(readJpegImageSize(_jpeg(width: 0, height: 10)), isNull);
  });
}
