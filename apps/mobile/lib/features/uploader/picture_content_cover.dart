import 'package:flutter/widgets.dart';

import 'picture_content_box.dart';

/// Shows the part of a frame that [content] marks (the picture between
/// black bars baked into it), covering this widget's space the way
/// [BoxFit.cover] does, so the middle of that picture fills a 9:16 card or
/// screen as the posted file will. [child] draws the whole frame and is
/// stretched to the frame's shape, [frameAspectRatio] (width / height in
/// square pixels): an image with [BoxFit.fill], or a video player.
class PictureContentCover extends StatelessWidget {
  const PictureContentCover({
    super.key,
    required this.content,
    required this.frameAspectRatio,
    required this.child,
  });

  final PictureContentBox content;
  final double frameAspectRatio;
  final Widget child;

  static const _height = 1000.0;

  @override
  Widget build(BuildContext context) {
    final pictureWidth = _height * content.shapeIn(frameAspectRatio);
    final frameWidth = pictureWidth / content.width;
    final frameHeight = _height / content.height;
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: pictureWidth,
          height: _height,
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned(
                left: -content.left * frameWidth,
                top: -content.top * frameHeight,
                width: frameWidth,
                height: frameHeight,
                child: child,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
