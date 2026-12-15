import 'dart:io';
import 'dart:typed_data';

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

/// A chosen 9:16 cover image ([bytes], else [file]) the way the post sends
/// it. With [content] (the picture between black bars, as fractions of the
/// cover: [pictureContentInCover]) the middle of that picture covers this
/// widget, as the uploaded cover is cut from it; otherwise the image is
/// drawn as it is, with [fit].
class ChosenCoverPicture extends StatelessWidget {
  const ChosenCoverPicture({
    super.key,
    this.bytes,
    this.file,
    this.content,
    this.fit = BoxFit.cover,
    this.imageKey,
    this.errorBuilder,
  }) : assert(bytes != null || file != null);

  final Uint8List? bytes;
  final File? file;
  final PictureContentBox? content;
  final BoxFit fit;

  /// The key of the [Image] itself.
  final Key? imageKey;
  final ImageErrorWidgetBuilder? errorBuilder;

  @override
  Widget build(BuildContext context) {
    final content = this.content;
    final imageFit = content == null ? fit : BoxFit.fill;
    final bytes = this.bytes;
    final image = bytes != null && bytes.isNotEmpty
        ? Image.memory(bytes,
            key: imageKey, fit: imageFit, errorBuilder: errorBuilder)
        : Image.file(file!,
            key: imageKey, fit: imageFit, errorBuilder: errorBuilder);
    if (content == null) return image;
    return PictureContentCover(
        content: content, frameAspectRatio: pictureCoverShape, child: image);
  }
}
