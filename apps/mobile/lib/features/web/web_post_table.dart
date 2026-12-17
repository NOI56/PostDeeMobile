import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/post_delivery_outcome.dart';
import '../shared/post_status.dart';
import '../shared/post_status_pill.dart';
import '../shared/post_thumbnail_store.dart';
import '../shared/post_video_thumbnail.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_skeleton.dart';

/// Column sizes of the website's post tables (Home's latest posts and All
/// posts). The post column takes what is left, so a 1024 px window still
/// fits every column without scrolling sideways.
class WebPostTableColumns {
  const WebPostTableColumns._(this.channels, this.time, this.status);

  /// Narrower time and status columns below [_roomyWidth] of table.
  factory WebPostTableColumns.forWidth(double width) => width < _roomyWidth
      ? const WebPostTableColumns._(104, 128, 136)
      : const WebPostTableColumns._(120, 152, 168);

  static const _roomyWidth = 820.0;

  final double channels;
  final double time;
  final double status;
}

/// A card's corner less its 1 px hairline, for rows painted inside it.
const _innerCorner = Radius.circular(AppTheme.radiusMd - 1);

/// The shared cell padding and gap of one table row.
const _cellGap = AppTheme.spaceLg;
const _rowPadding = EdgeInsets.symmetric(
    horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceSm + 2);

/// A clip thumbnail in its 9:16 frame, as small as a table row allows.
const _thumbWidth = 28.0;
const _thumbHeight = 50.0;

/// The faint header row: Post, Channels, Time, Status.
class WebPostTableHeader extends StatelessWidget {
  const WebPostTableHeader({
    super.key,
    required this.columns,
    this.trailingWidth = 0,
    this.roundTop = false,
  });

  final WebPostTableColumns columns;

  /// Rounds the top corners to the card's, for a card that does not clip.
  final bool roundTop;

  /// Room kept at the end for a row's trailing control, if any.
  final double trailingWidth;

  @override
  Widget build(BuildContext context) {
    final style = AppTheme.uiFont(
      fontSize: AppTheme.fontCaption,
      fontWeight: FontWeight.w600,
      color: AppTheme.textSecondary,
    );
    Text cell(String thai, String english) => Text(
          postDeeText(context, thai, english),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        );
    return Container(
      key: const ValueKey('web-post-table-header'),
      padding: _rowPadding,
      decoration: BoxDecoration(
        color: AppTheme.glassDeep,
        borderRadius: roundTop
            ? const BorderRadius.vertical(top: _innerCorner)
            : null,
      ),
      foregroundDecoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppTheme.border)),
      ),
      child: Row(children: [
        Expanded(child: cell('โพสต์', 'Post')),
        const SizedBox(width: _cellGap),
        SizedBox(width: columns.channels, child: cell('ช่องทาง', 'Channels')),
        const SizedBox(width: _cellGap),
        SizedBox(width: columns.time, child: cell('เวลา', 'Time')),
        const SizedBox(width: _cellGap),
        SizedBox(width: columns.status, child: cell('สถานะ', 'Status')),
        if (trailingWidth > 0) SizedBox(width: trailingWidth),
      ]),
    );
  }
}

/// The time a table row shows: when it was delivered, else when it is
/// scheduled, else when it was created. The current year is left out.
String webPostTimeLabel(PostSummaryResult post,
    {required String languageCode, required DateTime now}) {
  final reference = post.publishedAt ?? post.scheduledAt ?? post.createdAt;
  return postDeeDateTime(reference, languageCode: languageCode, now: now);
}

/// A post's caption on one line, or "Post (no caption)" without one.
String webPostTitle(BuildContext context, PostSummaryResult post) {
  final caption =
      post.captionPreview.trim().replaceAll(RegExp(r'\s*\n\s*'), ' ');
  return caption.isEmpty
      ? postDeeText(context, 'โพสต์ (ไม่มีแคปชั่น)', 'Post (no caption)')
      : caption;
}

/// The end of a post id, which is its random part (the start is a time
/// stamp shared by posts made close together). All posts' search matches
/// any part of the id, so this is enough to find the post again.
String webShortPostId(String id) =>
    id.length > 8 ? id.substring(id.length - 8) : id;

SocialPlatform? _platformFor(String apiValue) {
  for (final platform in SocialPlatform.values) {
    if (platform.apiValue == apiValue) return platform;
  }
  return null;
}

/// One post in a website table: thumbnail and caption, channel logos, time
/// and status. The whole row is one button that opens the post.
class WebPostTableRow extends StatelessWidget {
  const WebPostTableRow({
    super.key,
    required this.post,
    required this.columns,
    required this.onTap,
    required this.now,
    required this.isActive,
    this.selected = false,
    this.showId = false,
    this.loadVideoFrame = false,
    this.showDivider = true,
    this.roundBottom = false,
  });

  final PostSummaryResult post;
  final WebPostTableColumns columns;
  final VoidCallback onTap;
  final DateTime now;

  /// Whether the page is on screen (thumbnails pause their work otherwise).
  final bool isActive;

  /// The row whose details are open beside the table.
  final bool selected;

  /// Shows the short post id under the caption (All posts).
  final bool showId;

  /// Lets a post without a cover or still read a frame of its clip. Only
  /// Home's few rows do this; a long list would start a player per row.
  final bool loadVideoFrame;
  final bool showDivider;

  /// Rounds the bottom corners to the card's (the last row of a card that
  /// does not clip), so a hover or selection tint stays inside it.
  final bool roundBottom;

  @override
  Widget build(BuildContext context) {
    final languageCode = postDeeLanguageCode(context);
    final title = webPostTitle(context, post);
    final platforms =
        post.platforms.map(_platformFor).whereType<SocialPlatform>().toList();
    final status =
        postStatusInfo(post, languageCode: languageCode, compact: true);
    final sending = post.status.toUpperCase() == 'PUBLISHING' &&
        !hasUnconfirmedDeliveryOutcome(post.platformResults);
    final time = webPostTimeLabel(post, languageCode: languageCode, now: now);
    final rowLabel = [
      title,
      if (platforms.isNotEmpty)
        platforms.map((p) => p.localizedLabel(languageCode)).join(', '),
      time,
      status.label,
    ].join(', ');

    final content = Padding(
      padding: _rowPadding,
      child: Row(children: [
        Expanded(
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              child: SizedBox(
                width: _thumbWidth,
                height: _thumbHeight,
                child: PostVideoThumbnail(
                  postId: post.id,
                  thumbnailUrl: post.thumbnailUrl,
                  coverUrl: post.coverImageUrl,
                  videoUrl: loadVideoFrame ? post.videoUrl : null,
                  frameTimeMs: post.coverFrameTimeMs,
                  isActive: isActive,
                  createController: null,
                  keyPrefix: 'web-post-row',
                  showPlaceholderIcon: false,
                  stillKey: PostThumbnailKeys.forPost(
                    videoS3Key: post.videoS3Key,
                    coverImageS3Key: post.coverImageS3Key,
                    frameTimeMs: post.coverFrameTimeMs,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppTheme.spaceMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.uiFont(
                      fontSize: AppTheme.fontButton,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  if (showId)
                    Text(
                      webShortPostId(post.id),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.captionText,
                    ),
                ],
              ),
            ),
          ]),
        ),
        const SizedBox(width: _cellGap),
        SizedBox(
          width: columns.channels,
          child: Wrap(
            spacing: AppTheme.spaceXs,
            runSpacing: AppTheme.spaceXs,
            children: [
              for (final platform in platforms)
                SocialPlatformLogo(platform: platform, size: 20, flat: true),
            ],
          ),
        ),
        const SizedBox(width: _cellGap),
        SizedBox(
          width: columns.time,
          child: PostDeeBalancedWrap(child: Text(
            time,
            maxLines: 2,
            style: AppTheme.uiFont(
              fontSize: AppTheme.fontLabel,
              color: AppTheme.textSecondary,
            ),
          )),
        ),
        const SizedBox(width: _cellGap),
        SizedBox(
          width: columns.status,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: PostStatusPill(info: status, compact: true, sending: sending),
          ),
        ),
      ]),
    );

    final corners =
        roundBottom ? const BorderRadius.vertical(bottom: _innerCorner) : null;
    return Semantics(
      button: true,
      selected: selected,
      label: rowLabel,
      excludeSemantics: true,
      child: PostDeePressFeedback(
        child: Material(
          color: selected ? AppTheme.sel : Colors.transparent,
          borderRadius: corners,
          clipBehavior: roundBottom ? Clip.antiAlias : Clip.none,
          child: InkWell(
            key: ValueKey('web-post-row-${post.id}'),
            onTap: onTap,
            hoverColor: AppTheme.glassDeep,
            borderRadius: corners,
            child: Container(
              constraints: const BoxConstraints(minHeight: 40),
              decoration: BoxDecoration(
                border: Border(
                  // The open row carries an accent edge, as the mockup's
                  // selected row does.
                  left: BorderSide(
                    color: selected ? AppTheme.accent : Colors.transparent,
                    width: 3,
                  ),
                  bottom: showDivider
                      ? BorderSide(color: AppTheme.borderSoft)
                      : BorderSide.none,
                ),
              ),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

/// Rows shaped like [WebPostTableRow] while the first read is on its way.
class WebPostTableSkeleton extends StatelessWidget {
  const WebPostTableSkeleton({
    super.key,
    required this.columns,
    this.rows = 5,
    this.animate = true,
  });

  final WebPostTableColumns columns;
  final int rows;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      for (var index = 0; index < rows; index++)
        Container(
          padding: _rowPadding,
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: AppTheme.borderSoft)),
          ),
          child: Row(children: [
            PostDeeSkeleton(
                width: _thumbWidth,
                height: _thumbHeight,
                radius: AppTheme.radiusSm,
                animate: animate),
            const SizedBox(width: AppTheme.spaceMd),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: FractionallySizedBox(
                  widthFactor: index.isEven ? 0.7 : 0.5,
                  child: PostDeeSkeleton(height: 14, animate: animate),
                ),
              ),
            ),
            const SizedBox(width: _cellGap),
            SizedBox(
                width: columns.channels,
                child: Row(children: [
                  PostDeeSkeleton(width: 20, height: 20, animate: animate),
                ])),
            const SizedBox(width: _cellGap),
            SizedBox(
                width: columns.time,
                child: PostDeeSkeleton(height: 12, animate: animate)),
            const SizedBox(width: _cellGap),
            SizedBox(
              width: columns.status,
              child: Row(children: [
                PostDeeSkeleton(
                    width: 72,
                    height: 22,
                    radius: AppTheme.pillRadius,
                    animate: animate),
              ]),
            ),
          ]),
        ),
    ]);
  }
}
