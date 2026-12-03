import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:image_picker/image_picker.dart';

import '../../core/network/postdee_api_client.dart';
import '../link_in_bio/link_in_bio_image_size.dart';

/// The longest side of a picture the app sends to support chat. The server
/// takes up to 4096 pixels and 1 MB; 1600 keeps a screenshot readable.
const supportPictureMaxSide = 1600;

/// A picture ready to send: at most [supportImageMaxBytes], and JPEG, PNG or
/// WebP.
class SupportPicture {
  const SupportPicture(this.bytes, this.contentType);

  final Uint8List bytes;
  final String contentType;
}

enum SupportPictureProblem {
  /// Not a picture the phone can read (for example a video).
  unsupported,

  /// Still over 1 MB after shrinking it several times.
  tooDetailed,
}

class SupportPictureException implements Exception {
  const SupportPictureException(this.problem);

  final SupportPictureProblem problem;

  @override
  String toString() => 'SupportPictureException($problem)';
}

/// The server's accepted type of [bytes], read from the first bytes the way
/// the server reads it, or null for anything else.
String? supportPictureContentType(Uint8List bytes) {
  if (bytes.length >= 3 && bytes[0] == 0xff && bytes[1] == 0xd8 && bytes[2] == 0xff) {
    return 'image/jpeg';
  }
  const png = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
  if (bytes.length >= png.length &&
      Iterable<int>.generate(png.length).every((i) => bytes[i] == png[i])) {
    return 'image/png';
  }
  if (bytes.length >= 12 &&
      String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
    return 'image/webp';
  }
  return null;
}

/// Lets the member choose one picture from the phone's photos (the system
/// photo picker, so no photo permission). The picker already shrinks it to
/// [supportPictureMaxSide] and drops its location details. Null when the
/// member cancels.
Future<SupportPicture?> pickSupportPicture({ImagePicker? picker}) async {
  final file = await (picker ?? ImagePicker()).pickImage(
    source: ImageSource.gallery,
    maxWidth: supportPictureMaxSide.toDouble(),
    maxHeight: supportPictureMaxSide.toDouble(),
    imageQuality: 82,
    requestFullMetadata: false,
  );
  if (file == null) return null;
  // Larger files are not worth decoding on the phone.
  if (await file.length() > 40 * 1024 * 1024) {
    throw const SupportPictureException(SupportPictureProblem.tooDetailed);
  }
  return prepareSupportPicture(await file.readAsBytes());
}

/// Keeps an accepted picture of at most 1 MB as it is. Anything else (a
/// large PNG screenshot, an iPhone HEIC photo) is redrawn as PNG, smaller on
/// each try, until it fits. The server still checks the type and size and
/// removes any location details itself.
Future<SupportPicture> prepareSupportPicture(
  Uint8List bytes, {
  @visibleForTesting
  Future<ui.ImageDescriptor> Function(ui.ImmutableBuffer buffer)
      describeImage = ui.ImageDescriptor.encoded,
}) async {
  final type = supportPictureContentType(bytes);
  if (type != null && bytes.length <= supportImageMaxBytes) {
    return SupportPicture(bytes, type);
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  ui.ImageDescriptor? descriptor;
  try {
    final LinkInBioImageSize size;
    try {
      descriptor = await describeImage(buffer);
      size = await readLinkInBioImageSize(descriptor, bytes);
    } catch (_) {
      throw const SupportPictureException(SupportPictureProblem.unsupported);
    }
    var scale = math.min(1.0, supportPictureMaxSide / math.max(size.width, size.height));
    for (var attempt = 0; attempt < 8; attempt++) {
      final codec = await descriptor.instantiateCodec(
          targetWidth: math.max(1, (size.width * scale).round()),
          targetHeight: math.max(1, (size.height * scale).round()));
      ui.Image? image;
      try {
        image = (await codec.getNextFrame()).image;
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data != null && data.lengthInBytes <= supportImageMaxBytes) {
          return SupportPicture(
              data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
              'image/png');
        }
      } finally {
        image?.dispose();
        codec.dispose();
      }
      scale *= 0.75;
    }
    throw const SupportPictureException(SupportPictureProblem.tooDetailed);
  } finally {
    descriptor?.dispose();
    buffer.dispose();
  }
}
