import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../uploader/post_video_seek_bar.dart';
import 'web_composer_text.dart';

/// A titled block of the page: the heading, then its content.
class WebComposerSection extends StatelessWidget {
  const WebComposerSection({
    super.key,
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppTheme.spaceXl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: PostDeeSectionHeader(title: title)),
            const SizedBox(height: AppTheme.spaceSm),
            child,
          ],
        ),
      );
}

/// "1.2 MB": the size a seller recognises from their computer.
String formatWebVideoSize(int bytes) {
  final megabytes = bytes / (1024 * 1024);
  return '${megabytes.toStringAsFixed(megabytes >= 100 ? 0 : 1)} MB';
}

/// "0:45" or "12:03".
String formatWebVideoDuration(Duration duration) {
  final seconds = duration.inSeconds;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

/// The dashed area shown before a video is chosen, with its one button. A
/// video file can also be dragged onto the page; while one is over it, the
/// area turns green and says to drop it.
class WebVideoPickArea extends StatelessWidget {
  const WebVideoPickArea({
    super.key,
    required this.onPick,
    this.dropActive = false,
  });

  /// Null while the page is busy.
  final VoidCallback? onPick;

  /// A file from the computer is being dragged over the page.
  final bool dropActive;

  @override
  Widget build(BuildContext context) => CustomPaint(
        key: const ValueKey('web-composer-drop-area'),
        painter: _DashedOutlinePainter(
          color: dropActive ? AppTheme.actionBackground : AppTheme.border,
          fill: dropActive ? AppTheme.mint : null,
          strokeWidth: dropActive ? 2 : 1.2,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceXl),
          child: Column(
            children: [
              ExcludeSemantics(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppTheme.mint,
                    borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppTheme.spaceMd),
                    child: Icon(Icons.video_file_outlined,
                        size: 28, color: AppTheme.accentCyanInk),
                  ),
                ),
              ),
              const SizedBox(height: AppTheme.spaceMd),
              Semantics(
                liveRegion: true,
                child: PostDeeBalancedWrap(
                    child: Text(
                        dropActive
                            ? webComposerText(context, 'วางวิดีโอที่นี่', 'Drop the video here')
                            : webComposerText(context, 'ลากวิดีโอมาวาง หรือเลือกไฟล์จากคอม', 'Drag a video here or choose a file from your computer'),
                        key: const ValueKey('web-composer-drop-title'),
                        textAlign: TextAlign.center,
                        style: AppTheme.bodyStrong)),
              ),
              const SizedBox(height: AppTheme.spaceXs),
              PostDeeBalancedWrap(child: Text(
                  webComposerText(context, 'MP4 หรือ MOV ไม่เกิน 500 MB',
                      'MP4 or MOV, up to 500 MB'),
                  textAlign: TextAlign.center,
                  style: AppTheme.captionText)),
              const SizedBox(height: AppTheme.spaceLg),
              PostDeePressFeedback(
                child: OutlinedButton.icon(
                  key: const ValueKey('web-composer-pick-video'),
                  onPressed: onPick,
                  icon: const Icon(Icons.folder_open_rounded, size: 18),
                  label: PostDeeBalancedWrap(child: Text(
                      webComposerText(context, 'เลือกวิดีโอ', 'Choose video'))),
                ),
              ),
            ],
          ),
        ),
      );
}

/// The chosen video: its file name, size and length, and a change button.
class WebPickedVideoCard extends StatelessWidget {
  const WebPickedVideoCard({
    super.key,
    required this.name,
    required this.details,
    required this.reading,
    required this.onChange,
    this.dropActive = false,
  });

  final String name;

  /// "12.3 MB · 0:45", or the reading notice.
  final String details;
  final bool reading;
  final VoidCallback? onChange;

  /// A file from the computer is being dragged over the page; dropping it
  /// replaces this video.
  final bool dropActive;

  @override
  Widget build(BuildContext context) => PostDeeCard(
        key: const ValueKey('web-composer-picked-video'),
        padding: const EdgeInsets.all(AppTheme.spaceLg),
        borderColor: dropActive ? AppTheme.actionBackground : null,
        child: Row(
          children: [
            ExcludeSemantics(
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppTheme.mint,
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                ),
                child: Icon(Icons.movie_outlined,
                    color: AppTheme.accentCyanInk, size: 24),
              ),
            ),
            const SizedBox(width: AppTheme.spaceMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // The seller's own file name, shown as it is.
                  PostDeeBalancedWrap(child: Text(name,
                      key: const ValueKey('web-composer-video-name'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.bodyStrong)),
                  const SizedBox(height: 2),
                  Row(children: [
                    if (reading) ...[
                      const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 2)),
                      const SizedBox(width: AppTheme.spaceSm),
                    ],
                    Flexible(
                      child: PostDeeBalancedWrap(
                          child: Text(
                              dropActive
                                  ? webComposerText(context, 'วางเพื่อเปลี่ยนวิดีโอ', 'Drop to replace this video')
                                  : details,
                              key: const ValueKey('web-composer-video-details'),
                              style: dropActive
                                  ? AppTheme.captionText.copyWith(
                                      color: AppTheme.accentCyanInk)
                                  : AppTheme.captionText)),
                    ),
                  ]),
                ],
              ),
            ),
            const SizedBox(width: AppTheme.spaceSm),
            PostDeePressFeedback(
              child: OutlinedButton(
                key: const ValueKey('web-composer-change-video'),
                onPressed: onChange,
                child: PostDeeOneLine(
                    child: Text(webComposerText(context, 'เปลี่ยน', 'Change'))),
              ),
            ),
          ],
        ),
      );
}

/// The 9:16 preview: the chosen video with play and pause and the seek bar
/// every preview has (owner, 2026-12-14), or a quiet placeholder. The video is letterboxed, never cropped, so the seller sees
/// the whole frame they are about to post.
class WebComposerPreview extends StatelessWidget {
  const WebComposerPreview({
    super.key,
    required this.controller,
    required this.hasVideo,
    this.maxHeight = 520,
  });

  final VideoPlayerController? controller;
  final bool hasVideo;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final controller = this.controller;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: AspectRatio(
          key: const ValueKey('web-composer-preview'),
          aspectRatio: 9 / 16,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            child: controller == null ||
                    !controller.value.isInitialized ||
                    controller.value.size.isEmpty
                ? _placeholder(context)
                : _player(context, controller),
          ),
        ),
      ),
    );
  }

  Widget _placeholder(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.mint,
          border: Border.all(color: AppTheme.border),
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppTheme.spaceLg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.smart_display_outlined,
                    size: 36, color: AppTheme.accentCyanInk),
                const SizedBox(height: AppTheme.spaceSm),
                // Large text in a small box shortens the hint instead of
                // spilling out of the 9:16 frame.
                Flexible(
                  child: PostDeeBalancedWrap(child: Text(
                      keepWordsTogether(hasVideo
                          ? webComposerText(
                              context,
                              'ดูตัวอย่างวิดีโอนี้ในเบราว์เซอร์ไม่ได้ แต่ยังโพสต์ได้',
                              'This browser cannot preview the video, but you can still post it.')
                          : webComposerText(
                              context,
                              'ตัวอย่างจะแสดงหลังเลือกวิดีโอ',
                              'The preview appears after you choose a video.')),
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 8,
                      style: AppTheme.captionText)),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _player(BuildContext context, VideoPlayerController controller) =>
      ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(
                width: controller.value.size.width,
                height: controller.value.size.height,
                child: VideoPlayer(controller),
              ),
            ),
            // Keeps the white play button and seek bar readable on a bright
            // clip.
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 120,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black54],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: PostVideoControllerSeekBar(
                controller: controller,
                label: webComposerText(context, 'เลื่อนเวลาคลิป', 'Seek video'),
              ),
            ),
            Positioned(
              left: 0,
              bottom: PostVideoSeekBar.height,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppTheme.spaceSm),
                child: ValueListenableBuilder<VideoPlayerValue>(
                  valueListenable: controller,
                  builder: (context, value, _) => IconButton(
                    key: const ValueKey('web-composer-preview-play'),
                    color: Colors.white,
                    tooltip: value.isPlaying
                        ? webComposerText(context, 'หยุดชั่วคราว', 'Pause')
                        : webComposerText(context, 'เล่น', 'Play'),
                    onPressed: () => value.isPlaying
                        ? controller.pause()
                        : controller.play(),
                    icon: Icon(value.isPlaying
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_fill_rounded),
                    iconSize: 40,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}

/// One "label ... value" line of the summary card.
class WebComposerSummaryRow extends StatelessWidget {
  const WebComposerSummaryRow({
    super.key,
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceXs),
        child: MergeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                  child: PostDeeBalancedWrap(child: Text(label,
                      style: AppTheme.labelText
                          .copyWith(color: AppTheme.textSecondary)))),
              const SizedBox(width: AppTheme.spaceMd),
              Flexible(
                child: PostDeeBalancedWrap(child: Text(value,
                    textAlign: TextAlign.end, style: AppTheme.bodyStrong)),
              ),
            ],
          ),
        ),
      );
}

/// A hairline dashed outline at the card radius.
class _DashedOutlinePainter extends CustomPainter {
  const _DashedOutlinePainter({
    required this.color,
    this.fill,
    this.strokeWidth = 1.2,
  });

  final Color color;
  final Color? fill;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
        Offset.zero & size, const Radius.circular(AppTheme.radiusLg));
    if (fill case final fill?) {
      canvas.drawRRect(shape, Paint()..color = fill);
    }
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    final outline = Path()..addRRect(shape);
    const dash = 6.0;
    const gap = 5.0;
    for (final metric in outline.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + dash), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedOutlinePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.fill != fill ||
      oldDelegate.strokeWidth != strokeWidth;
}
