import 'package:flutter/material.dart';

import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import 'post_thumbnail_store.dart';
import 'post_video_thumbnail.dart';
import 'postdee_spring_motion.dart';

/// How a notice's news went, shown as a small round mark on the corner of
/// its picture. A notice that is neither has no mark.
enum PostDeeNoticeMark {
  /// It worked: a white check on green.
  success(Icons.check_rounded),

  /// It worked for some channels only: a white "!" on amber.
  partial(Icons.priority_high_rounded),

  /// It did not work: a white cross on red.
  failure(Icons.close_rounded);

  const PostDeeNoticeMark(this.icon);

  final IconData icon;

  /// Dark enough for the white icon in both themes.
  Color get fill => switch (this) {
        PostDeeNoticeMark.success => AppTheme.actionBackground,
        PostDeeNoticeMark.partial => AppTheme.noticePartialFill,
        PostDeeNoticeMark.failure => AppTheme.dangerFill,
      };
}

/// The card under every notice that floats over a page (owner's pick
/// 2026-12-22, "แบบ 3 การ์ดคลิป"): plain, borderless and lifted by a soft
/// shadow. The bottom toasts (`postDeeToast`) and the post result card at
/// the top (`PostResultBannerPresenter`) draw their content on it. Cards
/// that are part of a page stay flat with a hairline border.
class PostDeeNoticeCard extends StatelessWidget {
  const PostDeeNoticeCard({super.key, required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppTheme.cardRadius);
    return DecoratedBox(
      decoration:
          BoxDecoration(borderRadius: radius, boxShadow: AppTheme.noticeShadow),
      child: Material(
        color: AppTheme.noticeCard,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? child : InkWell(onTap: onTap, child: child),
      ),
    );
  }
}

/// A [PostDeeNoticeMark] as a round badge with a ring in the card's colour.
/// It pops in once after [delay], when the notice has landed.
class PostDeeNoticeBadge extends StatelessWidget {
  const PostDeeNoticeBadge({
    super.key,
    required this.mark,
    this.size = 18,
    this.delay = Duration.zero,
  });

  final PostDeeNoticeMark mark;

  /// Diameter of the coloured part.
  final double size;
  final Duration delay;

  /// Width of the ring around the coloured part.
  static const ring = 2.0;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: PostDeeSpringValue(
          initial: 0,
          target: 1,
          delay: delay,
          builder: (context, scale, child) =>
              Transform.scale(scale: scale, child: child),
          child: Container(
            width: size + ring * 2,
            height: size + ring * 2,
            padding: const EdgeInsets.all(ring),
            decoration: BoxDecoration(
                color: AppTheme.noticeCard, shape: BoxShape.circle),
            child: DecoratedBox(
              decoration:
                  BoxDecoration(color: mark.fill, shape: BoxShape.circle),
              child: Icon(mark.icon, size: size * .72, color: Colors.white),
            ),
          ),
        ),
      );
}

/// [child] with a [PostDeeNoticeBadge] on its bottom-right corner, half
/// outside it. Without a [mark] it is just the child.
class PostDeeNoticeMarked extends StatelessWidget {
  const PostDeeNoticeMarked({
    super.key,
    required this.child,
    required this.mark,
    this.badgeKey,
    this.badgeSize = 18,
    this.delay = Duration.zero,
  });

  final Widget child;
  final PostDeeNoticeMark? mark;
  final Key? badgeKey;
  final double badgeSize;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    final mark = this.mark;
    if (mark == null) return child;
    final outside = -(badgeSize / 3 + PostDeeNoticeBadge.ring);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        PositionedDirectional(
          end: outside,
          bottom: outside,
          child: PostDeeNoticeBadge(
              key: badgeKey, mark: mark, size: badgeSize, delay: delay),
        ),
      ],
    );
  }
}

/// The picture of what a short message is about: [icon] on a mint tile.
class PostDeeNoticeTile extends StatelessWidget {
  const PostDeeNoticeTile({super.key, required this.icon, this.iconKey});

  final IconData icon;
  final Key? iconKey;

  /// Side of the square that holds a short message's picture.
  static const size = 40.0;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppTheme.mint,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        ),
        child: Icon(icon, key: iconKey, size: 22, color: AppTheme.accentCyanInk),
      );
}

/// The picture of the clip a notice is about: the post's still or cover,
/// never the clip itself, so a notice does not start a video player. A post
/// that has neither, or none loaded yet ([post] is null), shows the same
/// quiet placeholder as the post lists.
class PostDeeNoticeClip extends StatelessWidget {
  const PostDeeNoticeClip({
    super.key,
    required this.post,
    this.width = PostDeeNoticeTile.size,
    this.height = PostDeeNoticeTile.size,
  });

  final PostSummaryResult? post;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final post = this.post;
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        child: SizedBox(
          width: width,
          height: height,
          child: post == null
              ? const PostVideoThumbnailPlaceholder()
              : PostVideoThumbnail(
                  postId: post.id,
                  thumbnailUrl: post.thumbnailUrl,
                  coverUrl: post.coverImageUrl,
                  videoUrl: null,
                  frameTimeMs: post.coverFrameTimeMs,
                  isActive: true,
                  createController: null,
                  keyPrefix: 'notice-clip',
                  stillKey: PostThumbnailKeys.forPost(
                    videoS3Key: post.videoS3Key,
                    coverImageS3Key: post.coverImageS3Key,
                    frameTimeMs: post.coverFrameTimeMs,
                  ),
                ),
        ),
      ),
    );
  }
}
