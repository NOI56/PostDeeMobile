import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Raster artwork supplies the accepted paper/photo/leaf details. All text,
/// logos, links and page geometry remain native widgets.
Widget bioCompositionArt(String name,
        {double? height, BoxFit fit = BoxFit.cover}) =>
    BioDecorationImage(name,
        height: height,
        width: double.infinity,
        fit: fit,
        errorBuilder: (_, error, stack) => SizedBox(height: height));

/// The narrowest and widest width-to-height ratio of the pictures in
/// `assets/images/profile_decorations` (1024x1536 and 1600x640). A covering
/// picture is decoded large enough for any ratio in this range.
const bioDecorationMinAspectRatio = 2 / 3;
const bioDecorationMaxAspectRatio = 2.5;

/// How much smaller than its layout size a link-in-bio page is drawn, such
/// as a theme picker card that scales a whole page down. Decoration pictures
/// below it decode for the smaller size.
class BioDecorationDecodeScale extends InheritedWidget {
  const BioDecorationDecodeScale(
      {super.key, required this.scale, required super.child});

  final double scale;

  static double of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<BioDecorationDecodeScale>()
          ?.scale ??
      1;

  @override
  bool updateShouldNotify(BioDecorationDecodeScale oldWidget) =>
      oldWidget.scale != scale;
}

/// The image for decoration picture [name], decoded for a box of
/// [boxWidth] x [boxHeight] logical pixels (null when unbounded) drawn with
/// [fit] at [pixelRatio] device pixels per logical pixel. The decoded
/// picture is never smaller than what the box shows, so it stays sharp, and
/// never larger than the asset.
ImageProvider bioDecorationImageProvider(
  String name, {
  double? boxWidth,
  double? boxHeight,
  BoxFit? fit,
  required double pixelRatio,
}) {
  final asset = AssetImage('assets/images/profile_decorations/$name.png');
  double? usable(double? value) =>
      value != null && value.isFinite && value > 0 ? value : null;
  final width = usable(boxWidth);
  final height = usable(boxHeight);
  if (!pixelRatio.isFinite || pixelRatio <= 0) return asset;
  // The default fit of a picture without a centre slice.
  final (double? maxWidth, double? maxHeight) = switch (fit ?? BoxFit.scaleDown) {
    BoxFit.none => (null, null),
    BoxFit.fitWidth => (width, null),
    BoxFit.fitHeight => (null, height),
    BoxFit.contain || BoxFit.scaleDown => (width, height),
    // A covering or stretched picture must fill both sides. Bounds wide and
    // tall enough for every picture ratio guarantee that.
    BoxFit.cover || BoxFit.fill => width != null && height != null
        ? (
            math.max(width, height * bioDecorationMaxAspectRatio),
            math.max(height, width / bioDecorationMinAspectRatio),
          )
        : (width, height),
  };
  if (maxWidth == null && maxHeight == null) return asset;
  return ResizeImage(asset,
      width: maxWidth == null ? null : (maxWidth * pixelRatio).ceil(),
      height: maxHeight == null ? null : (maxHeight * pixelRatio).ceil(),
      policy: ResizeImagePolicy.fit);
}

/// A decoration picture from `assets/images/profile_decorations`, decoded at
/// the size it is shown instead of its full 1000-1600 px, so a screen with
/// many small previews stays within Flutter's image cache.
class BioDecorationImage extends StatelessWidget {
  const BioDecorationImage(this.name,
      {super.key,
      this.imageKey,
      this.width,
      this.height,
      this.fit,
      this.alignment = Alignment.center,
      this.errorBuilder});

  final String name;

  /// The key of the inner [Image].
  final Key? imageKey;
  final double? width;
  final double? height;
  final BoxFit? fit;
  final AlignmentGeometry alignment;
  final ImageErrorWidgetBuilder? errorBuilder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
      builder: (context, constraints) => Image(
          key: imageKey,
          image: bioDecorationImageProvider(name,
              boxWidth: width != null && width!.isFinite
                  ? width
                  : constraints.maxWidth,
              boxHeight: height != null && height!.isFinite
                  ? height
                  : constraints.maxHeight,
              fit: fit,
              // The real screen density: previews may replace MediaQuery.
              pixelRatio: (View.maybeOf(context)?.devicePixelRatio ??
                      MediaQuery.devicePixelRatioOf(context)) *
                  BioDecorationDecodeScale.of(context)),
          width: width,
          height: height,
          fit: fit,
          alignment: alignment,
          // A new size keeps the old picture until the new one is decoded.
          gaplessPlayback: true,
          excludeFromSemantics: true,
          errorBuilder: errorBuilder));
}

class BioCompositionClipper extends CustomClipper<Path> {
  const BioCompositionClipper(this.kind);
  final String kind;
  @override
  Path getClip(Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path();
    if (kind == 'tag') {
      const cut = 24.0;
      return path
        ..moveTo(cut, 0)
        ..lineTo(w - cut, 0)
        ..lineTo(w, cut)
        ..lineTo(w, h - cut)
        ..lineTo(w - cut, h)
        ..lineTo(cut, h)
        ..lineTo(0, h - cut)
        ..lineTo(0, cut)
        ..close();
    }
    if (kind == 'arch') {
      return path
        ..moveTo(0, h)
        ..lineTo(0, w / 2)
        ..quadraticBezierTo(0, 0, w / 2, 0)
        ..quadraticBezierTo(w, 0, w, w / 2)
        ..lineTo(w, h)
        ..close();
    }
    if (kind == 'torn') {
      path
        ..moveTo(0, 0)
        ..lineTo(w, 0)
        ..lineTo(w, h - 7);
      for (var x = w; x > 0; x -= 12) {
        path.lineTo(x - 6, h - ((x ~/ 12).isEven ? 1 : 5));
        path.lineTo(x - 12, h - 8);
      }
      return path
        ..lineTo(0, 0)
        ..close();
    }
    if (kind == 'ticket') {
      const r = 12.0;
      return path
        ..moveTo(r, 0)
        ..lineTo(w - r, 0)
        ..quadraticBezierTo(w - r, r, w, r)
        ..lineTo(w, h / 2 - r)
        ..quadraticBezierTo(w - 24, h / 2, w, h / 2 + r)
        ..lineTo(w, h - r)
        ..quadraticBezierTo(w - r, h - r, w - r, h)
        ..lineTo(r, h)
        ..quadraticBezierTo(r, h - r, 0, h - r)
        ..lineTo(0, h / 2 + r)
        ..quadraticBezierTo(24, h / 2, 0, h / 2 - r)
        ..lineTo(0, r)
        ..quadraticBezierTo(r, r, r, 0)
        ..close();
    }
    if (kind == 'scallop') {
      const edge = 8.0;
      path.moveTo(edge, edge);
      for (var x = edge; x < w - edge; x += 24) {
        path.quadraticBezierTo(
            x + 12, -5, (x + 24).clamp(edge, w - edge), edge);
      }
      for (var y = edge; y < h - edge; y += 24) {
        path.quadraticBezierTo(
            w + 5, y + 12, w - edge, (y + 24).clamp(edge, h - edge));
      }
      for (var x = w - edge; x > edge; x -= 24) {
        path.quadraticBezierTo(
            x - 12, h + 5, (x - 24).clamp(edge, w - edge), h - edge);
      }
      for (var y = h - edge; y > edge; y -= 24) {
        path.quadraticBezierTo(
            -5, y - 12, edge, (y - 24).clamp(edge, h - edge));
      }
      return path..close();
    }
    return path..addRect(Offset.zero & size);
  }

  @override
  bool shouldReclip(covariant BioCompositionClipper oldClipper) =>
      oldClipper.kind != kind;
}

class BioCompositionPattern extends CustomPainter {
  const BioCompositionPattern(this.kind, this.color);
  final String kind;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: .14)
      ..strokeWidth = 1;
    if (kind == 'window') {
      paint.color = color.withValues(alpha: .47);
      const cell = 24.0;
      paint.style = PaintingStyle.fill;
      for (var y = 0.0; y < size.height; y += cell) {
        for (var x = 0.0; x < size.width; x += cell) {
          if (((x / cell + y / cell).round()).isEven) {
            canvas.drawRect(Rect.fromLTWH(x, y, cell, cell), paint);
          }
        }
      }
    } else if (kind == 'notebook') {
      for (var y = 28.0; y < size.height; y += 28) {
        canvas.drawLine(Offset(22, y), Offset(size.width, y), paint);
      }
      paint.color = color.withValues(alpha: .45);
      canvas.drawLine(const Offset(18, 0), Offset(18, size.height), paint);
      for (var y = 20.0; y < size.height; y += 32) {
        canvas.drawCircle(Offset(6, y), 3, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant BioCompositionPattern oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.color != color;
}
