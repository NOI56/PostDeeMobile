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
import 'web_posts_failure_reason.dart';

/// Column sizes of the website's post tables (Home's latest posts and All
/// posts). The post column takes what is left, so a 1024 px window still
/// fits every column without scrolling sideways.
class WebPostTableColumns {
  const WebPostTableColumns._(this.channels, this.time, this.status);

  /// Narrower time and status columns below [_roomyWidth] of table, and
  /// narrower still below [_tightWidth] (All posts with its details panel
  /// beside it on a 1280 px laptop), so the caption keeps some room.
  factory WebPostTableColumns.forWidth(double width) => width < _tightWidth
      ? const WebPostTableColumns._(88, 112, 120)
      : width < _roomyWidth
          ? const WebPostTableColumns._(104, 128, 136)
          : const WebPostTableColumns._(120, 152, 168);

  static const _roomyWidth = 820.0;
  static const _tightWidth = 640.0;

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

/// A clip thumbnail in about its 9:16 frame. 34x60 (competitor study and
/// owner-approved mockup 2026-12-22, up from 28x50) is large enough to tell
/// clips apart and keeps a row at about 80 px.
const _thumbWidth = 34.0;
const _thumbHeight = 60.0;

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

/// Why a channel failed, on one red line under a row's caption (competitor
/// study 2026-12-22): readable without hovering, so touch screens see it
/// too. A pointer that rests on it shows the whole sentence.
class _WebPostFailureLine extends StatelessWidget {
  const _WebPostFailureLine({required this.textKey, required this.reason});

  /// The key of the line's [Text].
  final Key textKey;
  final String reason;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: reason,
        excludeFromSemantics: true,
        child: Text(
          reason,
          key: textKey,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.uiFont(
            fontSize: AppTheme.fontLabel,
            color: AppTheme.danger,
          ),
        ),
      );
}

/// One post in a website table: thumbnail and caption, channel logos, time
/// and status, and under the caption why a failed channel failed. The whole
/// row is one button that opens the post.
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
    this.expanded,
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

  /// For a row of posts sent together that opens in place: whether its
  /// channels show under it, said under the caption as "ดู N ช่อง" or
  /// "ซ่อน" (owner-approved mockup 2026-12-22). Null for a row that does
  /// not expand.
  final bool? expanded;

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
    final expanded = this.expanded;
    // An opened row of posts sent together leaves the reason to the failed
    // channel's own line under it.
    final reason =
        expanded == true ? null : webPostFailureReason(post, languageCode);
    final rowLabel = [
      title,
      if (platforms.isNotEmpty)
        platforms.map((p) => p.localizedLabel(languageCode)).join(', '),
      time,
      status.label,
      if (reason != null) reason,
    ].join(', ');
    final channelCount = platforms.length;
    final String? toggleLabel = expanded == null
        ? null
        : expanded
            ? postDeeText(context, 'ซ่อน', 'Hide')
            : postDeeText(context, 'ดู $channelCount ช่อง',
                'Show $channelCount channels');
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
                  if (reason != null)
                    _WebPostFailureLine(
                      textKey: ValueKey('web-post-row-reason-${post.id}'),
                      reason: reason,
                    ),
                  if (showId)
                    Text(
                      webShortPostId(post.id),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.captionText,
                    ),
                  if (toggleLabel != null)
                    Row(
                      key: ValueKey('web-post-row-expand-${post.id}'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            toggleLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.uiFont(
                              fontSize: AppTheme.fontLabel,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.accentCyanInk,
                            ),
                          ),
                        ),
                        // The arrow belongs to the "show" / "hide" words.
                        Icon(
                          expanded == true
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          size: 18,
                          color: AppTheme.accentCyanInk,
                        ),
                      ],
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
      expanded: expanded,
      label: rowLabel,
      hint: toggleLabel,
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

/// One channel of a row of posts sent together, opened in place under it
/// (All posts, competitor study 2026-12-22, after Publer's "show each
/// post"): the channel's logo and name (and the account it went to), why it
/// failed when it did, its own time and its status in words. A tap opens
/// that channel's post, as the "choose a channel" sheet did.
class WebPostTableChannelRow extends StatelessWidget {
  const WebPostTableChannelRow({
    super.key,
    required this.post,
    required this.columns,
    required this.onTap,
    required this.now,
    this.selected = false,
    this.showDivider = true,
    this.roundBottom = false,
  });

  final PostSummaryResult post;
  final WebPostTableColumns columns;
  final VoidCallback onTap;
  final DateTime now;
  final bool selected;
  final bool showDivider;
  final bool roundBottom;

  @override
  Widget build(BuildContext context) {
    final languageCode = postDeeLanguageCode(context);
    final platforms =
        post.platforms.map(_platformFor).whereType<SocialPlatform>().toList();
    final names = platforms.isEmpty
        ? post.platforms.join(', ')
        : platforms.map((p) => p.localizedLabel(languageCode)).join(', ');
    final accounts = [
      for (final value in post.platforms)
        if (post.platformAccountNames[value] case final name?
            when name.trim().isNotEmpty)
          name.trim(),
    ];
    final status =
        postStatusInfo(post, languageCode: languageCode, compact: true);
    final sending = post.status.toUpperCase() == 'PUBLISHING' &&
        !hasUnconfirmedDeliveryOutcome(post.platformResults);
    final time = webPostTimeLabel(post, languageCode: languageCode, now: now);
    final reason = webPostFailureReason(post, languageCode);
    final corners =
        roundBottom ? const BorderRadius.vertical(bottom: _innerCorner) : null;
    // The channel lines up with the caption above it.
    const indent = _thumbWidth + AppTheme.spaceMd;
    final content = Padding(
      padding: _rowPadding.add(const EdgeInsetsDirectional.only(start: indent)),
      child: Row(children: [
        Expanded(
          child: Row(children: [
            for (final platform in platforms) ...[
              SocialPlatformLogo(platform: platform, size: 20, flat: true),
              const SizedBox(width: AppTheme.spaceSm),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    names,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.uiFont(
                      fontSize: AppTheme.fontLabel,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  if (accounts.isNotEmpty)
                    Text(
                      accounts.join(', '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.captionText,
                    ),
                  if (reason != null)
                    _WebPostFailureLine(
                      textKey:
                          ValueKey('web-post-channel-row-reason-${post.id}'),
                      reason: reason,
                    ),
                ],
              ),
            ),
          ]),
        ),
        const SizedBox(width: _cellGap),
        SizedBox(
          width: columns.time,
          child: PostDeeBalancedWrap(
            child: Text(
              time,
              maxLines: 2,
              style: AppTheme.uiFont(
                fontSize: AppTheme.fontLabel,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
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
    return Semantics(
      button: true,
      selected: selected,
      label: [
        names,
        ...accounts,
        time,
        status.label,
        if (reason != null) reason,
      ].join(', '),
      excludeSemantics: true,
      child: PostDeePressFeedback(
        child: Material(
          color: selected ? AppTheme.sel : AppTheme.glassDeep,
          borderRadius: corners,
          clipBehavior: roundBottom ? Clip.antiAlias : Clip.none,
          child: InkWell(
            key: ValueKey('web-post-channel-row-${post.id}'),
            onTap: onTap,
            hoverColor: AppTheme.borderSoft,
            borderRadius: corners,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              decoration: BoxDecoration(
                border: Border(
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
