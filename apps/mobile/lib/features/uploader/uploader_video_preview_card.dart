part of 'uploader_screen.dart';

// The clip card on the clip step and its dashed outline, moved out of
// uploader_screen.dart (2026-12-15) when the card learned to fill from the
// picture between black bars.

class _VideoPreviewCard extends StatelessWidget {
  const _VideoPreviewCard({
    required this.videoName,
    required this.coverImagePath,
    required this.coverImageBytes,
    this.videoWidth,
    this.videoHeight,
    this.showsChosenCover = false,
    this.fillsScreen = false,
    this.fillContent,
    required this.isSubmitting,
    required this.onPickVideo,
    required this.onPreview,
    this.preparing,
    this.preparingImagePath,
    this.source,
  });

  final String? videoName;

  /// A clip still copying into the app: shown at once with its progress.
  final PendingPickedClip? preparing;
  final String? preparingImagePath;

  /// Where the selected clip was kept online, marked under its name.
  final PickedClipSource? source;
  final String? coverImagePath;
  final Uint8List? coverImageBytes;

  /// Upright size of the selected clip, when known.
  final int? videoWidth;
  final int? videoHeight;

  /// The image is the seller's chosen 9:16 cover rather than the clip's
  /// full-frame still, so it fills the card as it is.
  final bool showsChosenCover;

  /// The seller chose to fill the screen with a landscape clip, so its
  /// still fills the card the way the post will.
  final bool fillsScreen;

  /// With [fillsScreen], the picture between black bars baked into a
  /// portrait clip's frame, as fractions of the image shown: the frame's
  /// still, or with [showsChosenCover] the 9:16 cover
  /// ([pictureContentInCover]). Its middle fills the card, as the post and
  /// its uploaded cover will.
  final PictureContentBox? fillContent;
  final bool isSubmitting;
  final VoidCallback onPickVideo;
  final VoidCallback onPreview;

  @override
  Widget build(BuildContext context) {
    final preparing = this.preparing;
    if (preparing != null) {
      return Center(
        child: SizedBox(
          width: 174,
          height: 260,
          child: UploaderPreparingClipCard(
              clip: preparing, imagePath: preparingImagePath),
        ),
      );
    }
    final hasVideo = videoName != null;

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: 174,
          maxWidth: 174,
          minHeight: 260,
          maxHeight: hasVideo ? 260 : double.infinity,
        ),
        child: PostDeePressFeedback(child: InkWell(
          key: ValueKey(hasVideo
              ? 'uploader-video-preview-open'
              : 'uploader-video-preview-picker'),
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          onTap: isSubmitting
              ? null
              : hasVideo
                  ? onPreview
                  : onPickVideo,
          child: hasVideo ? _buildSelected(context) : _buildEmpty(context),
        )),
      ),
    );
  }

  // Dashed placeholder inviting a pick, per the prototype.
  Widget _buildEmpty(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _DashedRRectBorderPainter(
        color: AppTheme.border,
        radius: 18,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.glass,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.add_rounded,
              size: 28,
              color: AppTheme.accentCyanInk,
            ),
            const SizedBox(height: 10),
            UploaderText(
              'เลือกวิดีโอ',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppTheme.fontLabel,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Selected clip: green gradient stand-in with a "watch" badge. Every shape
  // can be posted, so the badge never warns about the ratio.
  Widget _buildSelected(BuildContext context) {
    final hasCoverBytes = coverImageBytes?.isNotEmpty == true;
    final hasCoverFile =
        coverImagePath != null && File(coverImagePath!).existsSync();
    final hasCoverImage = hasCoverBytes || hasCoverFile;
    final width = videoWidth;
    final height = videoHeight;
    // A clip that is not 9:16 shows its whole frame on black, the way
    // Facebook and YouTube receive it, instead of a centre crop.
    final letterbox = hasCoverImage &&
        !showsChosenCover &&
        !fillsScreen &&
        width != null &&
        height != null &&
        !isVerticalNineBySixteen(width: width, height: height);
    final imageFit = letterbox ? BoxFit.contain : BoxFit.cover;
    // A portrait frame with a wide picture between black bars fills the
    // card from that picture's middle, as the post will; a chosen cover is
    // cut the same way, as the send uploads it.
    final contentFrameShape = showsChosenCover
        ? pictureCoverShape
        : width != null && height != null
            ? width / height
            : null;
    final content =
        hasCoverImage && fillsScreen && contentFrameShape != null
            ? fillContent
            : null;
    final Widget? picture = !hasCoverImage
        ? null
        : hasCoverBytes
            ? Image.memory(
                coverImageBytes!,
                key: const ValueKey('uploader-cover-preview-image'),
                fit: content != null ? BoxFit.fill : imageFit,
              )
            : Image.file(
                File(coverImagePath!),
                key: const ValueKey('uploader-cover-preview-image'),
                fit: content != null ? BoxFit.fill : imageFit,
              );

    return Container(
      key: letterbox
          ? const ValueKey('uploader-cover-preview-letterboxed')
          : null,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        color: letterbox ? Colors.black : null,
        gradient: letterbox
            ? null
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF1F3A2C), Color(0xFF0E9F6E)],
              ),
      ),
      child: Stack(
        children: [
          if (picture != null)
            Positioned.fill(
              child: content == null
                  ? picture
                  : PictureContentCover(
                      content: content,
                      frameAspectRatio: contentFrameShape!,
                      child: picture),
            ),
          Center(
            child: Icon(
              Icons.play_circle_rounded,
              size: 46,
              color: Colors.white.withValues(alpha: 0.92),
            ),
          ),
          // A picker media id ("1000001709.mp4") means nothing to the
          // seller, so only a real name is shown, shadowed to stay readable.
          // A clip kept online keeps its source mark under the name.
          if (isMeaningfulClipName(videoName) || source != null)
            Positioned(
              top: AppTheme.spaceSm,
              left: AppTheme.spaceSm,
              right: AppTheme.spaceSm,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                spacing: AppTheme.spaceXs,
                children: [
                  if (isMeaningfulClipName(videoName))
                    Text(
                      videoName!.trim(),
                      key: const ValueKey('uploader-video-preview-name'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: AppTheme.fontMicro,
                        fontWeight: FontWeight.w700,
                        color: Colors.white.withValues(alpha: 0.95),
                        shadows: const [
                          Shadow(color: Color(0xB3000000), blurRadius: 4),
                        ],
                      ),
                    ),
                  if (source case final source?)
                    Center(
                      child: UploaderClipSourceMark(
                        key: const ValueKey('uploader-video-preview-source'),
                        source: source,
                      ),
                    ),
                ],
              ),
            ),
          Positioned(
            bottom: 10,
            left: 10,
            // The key predates this label; it marks the badge, not a check.
            child: DecoratedBox(
              key: const ValueKey('uploader-video-ratio-ok'),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              ),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                child: UploaderText(
                  'ดูคลิป',
                  style: TextStyle(
                    fontSize: AppTheme.fontMicro,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DashedRRectBorderPainter extends CustomPainter {
  const _DashedRRectBorderPainter({
    required this.color,
    required this.radius,
  })  : dash = 7,
        gap = 6,
        strokeWidth = 1.5;

  final Color color;
  final double radius;
  final double dash;
  final double gap;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      strokeWidth / 2,
      strokeWidth / 2,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = distance + dash;
        canvas.drawPath(
          metric.extractPath(
            distance,
            next > metric.length ? metric.length : next,
          ),
          paint,
        );
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectBorderPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.radius != radius;
  }
}
