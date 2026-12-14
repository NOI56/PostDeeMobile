/// The width and height a JPEG's frame header (an SOFn segment) gives, or
/// null when [bytes] is not a JPEG or ends before its frame header.
///
/// Reads the header only, so the app learns the shape of a still FFmpeg wrote
/// without decoding the picture. Stills FFmpeg writes carry no EXIF turn, so
/// the header size is the size the still is shown at.
({int width, int height})? readJpegImageSize(List<int> bytes) {
  if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) return null;
  var offset = 2;
  while (offset + 1 < bytes.length) {
    if (bytes[offset] != 0xFF) return null;
    final marker = bytes[offset + 1];
    // A marker may be preceded by any number of 0xFF fill bytes.
    if (marker == 0xFF) {
      offset += 1;
      continue;
    }
    // Markers without a length: TEM and the restart markers.
    if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
      offset += 2;
      continue;
    }
    // The picture data or the end came before any frame header.
    if (marker == 0xDA || marker == 0xD9) return null;
    if (offset + 3 >= bytes.length) return null;
    final length = (bytes[offset + 2] << 8) | bytes[offset + 3];
    if (length < 2) return null;
    // SOF0-SOF15 hold the size; C4 (DHT), C8 (JPG) and CC (DAC) do not.
    final isFrameHeader = marker >= 0xC0 &&
        marker <= 0xCF &&
        marker != 0xC4 &&
        marker != 0xC8 &&
        marker != 0xCC;
    if (isFrameHeader) {
      if (length < 7 || offset + 8 >= bytes.length) return null;
      final height = (bytes[offset + 5] << 8) | bytes[offset + 6];
      final width = (bytes[offset + 7] << 8) | bytes[offset + 8];
      return width > 0 && height > 0 ? (width: width, height: height) : null;
    }
    offset += 2 + length;
  }
  return null;
}
