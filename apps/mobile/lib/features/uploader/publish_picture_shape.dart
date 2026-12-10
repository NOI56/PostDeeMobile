// The shape of a clip's picture as viewers (and Android's Media3 engine)
// see it, and FFmpeg filters that keep that shape when a render resizes it.
//
// A file may store its picture in pixels that are not square: FFprobe's
// `sample_aspect_ratio` (from the MP4 `pasp` box, the H.264 header or the
// track matrix) says how wide one stored pixel is. Players and Media3 widen
// (ratio above 1) or heighten (below 1) such a picture before showing or
// editing it. A landscape game recording stored as 1080x2400 with a pixel
// ratio of 400:81 is a 2400x1080 picture; read as 1080x2400 it was planned
// as a portrait clip and posted squeezed (2026-12-10). So every size the
// app plans from is the square-pixel size, and a render never stretches a
// picture into a box of another shape: it fits it on black instead.

/// How far apart two shapes (width divided by height) may be and still count
/// as the same: 1%. The planned sizes round to even pixels, which moves a
/// shape by well under this; a misread picture is off by far more.
const publishPictureShapeTolerance = 0.01;

/// The width-to-height ratio of one stored pixel from FFprobe stream
/// properties (`sample_aspect_ratio`, such as `400:81`), or null when the
/// pixels are square (within [publishPictureShapeTolerance]) or the ratio is
/// unknown (`0:1`, `N/A`, missing).
double? readVideoPixelAspectRatio(Map<dynamic, dynamic>? streamProperties) {
  final raw = streamProperties?['sample_aspect_ratio'];
  if (raw is! String) return null;
  final parts = raw.split(':');
  if (parts.length != 2) return null;
  final numerator = int.tryParse(parts[0].trim());
  final denominator = int.tryParse(parts[1].trim());
  if (numerator == null ||
      denominator == null ||
      numerator <= 0 ||
      denominator <= 0) {
    return null;
  }
  final ratio = numerator / denominator;
  if (!ratio.isFinite || (ratio - 1).abs() <= publishPictureShapeTolerance) {
    return null;
  }
  return ratio;
}

/// The stored [width] x [height] in square pixels, as Media3 makes it before
/// any effect: a [pixelAspectRatio] above 1 widens the picture, one below 1
/// makes it taller. Null keeps the size.
({int width, int height}) squarePixelVideoSize(
    int width, int height, double? pixelAspectRatio) {
  if (pixelAspectRatio == null ||
      !pixelAspectRatio.isFinite ||
      pixelAspectRatio <= 0) {
    return (width: width, height: height);
  }
  return pixelAspectRatio > 1
      ? (width: (width * pixelAspectRatio).round(), height: height)
      : (width: width, height: (height / pixelAspectRatio).round());
}

/// FFmpeg `scale` that makes the picture [width] x [height] when its shape
/// as seen (`dar`, which counts non-square pixels) is within
/// [publishPictureShapeTolerance] of that box, exactly as `scale=W:H` did.
/// A picture of another shape is fitted inside the box at even sides
/// instead, never stretched; [publishFitPadFilter] then centres it on
/// black. The quotes keep the expressions' commas inside this one filter.
String publishFitScaleFilter(int width, int height) {
  final sameShape = 'lte(abs(dar*$height/$width-1),$publishPictureShapeTolerance)';
  final wider = 'gt(dar*$height,$width)';
  return "scale=w='if($sameShape,$width,"
      "if($wider,$width,max(2,trunc($height*dar/2)*2)))'"
      ":h='if($sameShape,$height,"
      "if($wider,max(2,trunc($width/dar/2)*2),$height))'";
}

/// Square pixels, then black around a picture smaller than [width] x
/// [height] so the frame is exactly that size, centred as FFmpeg's `pad`
/// places it (offsets rounded down to even for 4:2:0 video). A picture that
/// already fills the box passes through unchanged.
String publishFitPadFilter(int width, int height) =>
    'setsar=1,pad=$width:$height:(ow-iw)/2:(oh-ih)/2:black';

/// FFmpeg filters that redraw a picture stored in non-square pixels in
/// square ones, as Media3 does (wider for a ratio above 1, taller below), so
/// later `force_original_aspect_ratio` fits and crops see the shape viewers
/// see. A square-pixel picture keeps its size and passes through.
const publishSquarePixelsFilter =
    "scale=w='iw*max(1,sar)':h='ih*max(1,1/sar)',setsar=1";
