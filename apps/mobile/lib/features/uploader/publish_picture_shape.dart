import 'dart:math' as math;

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

/// How far a clip's read size may differ in shape from a still decoded from
/// it before the still wins: 3%. The still is fitted at even sides, which
/// moves the shape of a narrow still by up to about 2%; a misread clip, such
/// as a landscape game recording read as its stored portrait, is off by far
/// more.
const videoPictureShapeMismatchTolerance = 0.03;

/// The clip's read [width] x [height] made to agree with the shape of a
/// still decoded from it ([pictureWidth] x [pictureHeight]: the picture as
/// FFmpeg shows it, turned and in square pixels), or null when they already
/// agree.
///
/// Some phone screen recordings of landscape games are stored as a portrait
/// frame and turned or widened only when they are played, in a way the
/// clip's header read did not show: the app then took a landscape clip for a
/// portrait one (owner, 2026-12-14: no landscape switch beside the clip and
/// a squeezed picture in the cover picker, while the clip card's still was
/// landscape). The turned size is used when it has the still's shape;
/// otherwise the side that is too short is lengthened to it.
({int width, int height})? videoSizeMatchingPicture({
  required int width,
  required int height,
  required int pictureWidth,
  required int pictureHeight,
}) {
  if (width <= 0 || height <= 0 || pictureWidth <= 0 || pictureHeight <= 0) {
    return null;
  }
  bool sameShape(double a, double b) =>
      (a / b - 1).abs() <= videoPictureShapeMismatchTolerance;
  final picture = pictureWidth / pictureHeight;
  if (sameShape(picture, width / height)) return null;
  if (sameShape(picture, height / width)) {
    return (width: height, height: width);
  }
  return picture > width / height
      ? (width: (height * picture).round(), height: height)
      : (width: width, height: (width / picture).round());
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

/// One FFmpeg `scale` that makes a picture just cover [width] x [height] by
/// the shape viewers see (`sar` counts non-square pixels and is 1 when the
/// file gives none), at even sides, in square pixels; a `crop` of
/// [width] x [height] then cuts the middle. For small stills: unlike
/// [publishSquarePixelsFilter] followed by a fill scale, it never widens a
/// squeezed picture to its full size first, which made each strip still of
/// a 1080x2400 game recording at 400:81 about three times slower
/// (2026-12-12).
String publishSquarePixelsFillScaleFilter(int width, int height) =>
    "scale=w='max($width,ceil($height*iw*sar/ih/2)*2)'"
    ":h='max($height,ceil($width*ih/(iw*sar)/2)*2)',setsar=1";

/// FFmpeg's cut of the middle of a square-pixel picture to the shape of
/// [width] x [height], for the seller's "fill the screen" choice: the full
/// height of a wider picture, or the full width of a taller one, at even
/// sides. FFmpeg's `crop` centres the cut by default. Put
/// [publishSquarePixelsFilter] before it so a picture stored in non-square
/// pixels is cut by the shape viewers see.
String publishFillCropFilter(int width, int height) =>
    "crop=w='min(iw,max(2,trunc(ih*$width/$height/2)*2))'"
    ":h='min(ih,max(2,trunc(iw*$height/$width/2)*2))'";

/// The same cut as [publishFillCropFilter] as fractions of a
/// [sourceWidth] x [sourceHeight] upright picture in square pixels:
/// `(left, top, width, height)`, centred.
({double left, double top, double width, double height}) publishFillCropFractions({
  required int sourceWidth,
  required int sourceHeight,
  required int width,
  required int height,
}) {
  final shape = width / height;
  if (sourceWidth / sourceHeight > shape) {
    final part = math.min(1.0, sourceHeight * shape / sourceWidth);
    return (left: (1 - part) / 2, top: 0.0, width: part, height: 1.0);
  }
  final part = math.min(1.0, sourceWidth / shape / sourceHeight);
  return (left: 0.0, top: (1 - part) / 2, width: 1.0, height: part);
}
