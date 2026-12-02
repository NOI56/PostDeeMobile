import 'dart:typed_data';
import 'dart:ui' as ui;

/// The pixel size of an encoded picture, as the decoder will produce it.
typedef LinkInBioImageSize = ({int width, int height});

/// Reads the size from [descriptor] where the engine knows it without
/// decoding (phones), and otherwise decodes [bytes] once.
///
/// The web engine leaves an encoded descriptor without a size and throws
/// [UnsupportedError] from `width`/`height`. It also decodes every picture at
/// full size before resizing, so the one extra decode costs the browser no
/// more than the resize that follows. Reading the size from the decoder, not
/// from the file header, keeps EXIF-rotated photos the right way round.
Future<LinkInBioImageSize> readLinkInBioImageSize(
    ui.ImageDescriptor descriptor, Uint8List bytes) async {
  try {
    return (width: descriptor.width, height: descriptor.height);
  } on UnsupportedError {
    return decodeLinkInBioImageSize(bytes);
  }
}

/// Decodes the first frame of [bytes] and returns its size. Throws when the
/// bytes are not a picture the platform can decode.
Future<LinkInBioImageSize> decodeLinkInBioImageSize(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      return (width: image.width, height: image.height);
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}
