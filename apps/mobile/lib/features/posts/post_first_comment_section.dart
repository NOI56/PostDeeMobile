import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../shared/postdee_copy_feedback.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../uploader/first_comment_targets.dart';

// The first comment on post details (first comment checks, 2026-12-18).
// PostDee posts it under the post on the automatic channels that took it
// (rounds 2 and 3), then checks the comments under the post and pins it on
// TikTok. Post details show the comment with a copy button and, for each
// channel the server has checked, what it found. Reminder channels keep
// their own card and screen, where the member pastes the comment by hand.

/// The automatic channels of [post] whose saved settings carry a first
/// comment, in the post's channel order.
List<SocialPlatform> automaticFirstCommentChannels(PostSummaryResult post) =>
    <SocialPlatform>{
      for (final apiValue in post.platforms)
        for (final platform in automaticFirstCommentBrands)
          if (platform.apiValue == apiValue &&
              _savedFirstComment(post, platform) != null)
            platform,
    }.toList();

/// The first comment [post] carries for its automatic channels; null when
/// none carries one. The channels of one post share the same comment.
String? automaticFirstComment(PostSummaryResult post) {
  for (final platform in automaticFirstCommentChannels(post)) {
    return _savedFirstComment(post, platform);
  }
  return null;
}

String? _savedFirstComment(PostSummaryResult post, SocialPlatform platform) {
  final settings = post.platformSettings[platform.apiValue];
  if (settings is! Map) return null;
  final comment = settings['firstComment'];
  if (comment is! String) return null;
  final trimmed = comment.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// What the server found about [platform]'s first comment on [post]; null
/// before it has checked, when it could not, and from older servers.
PostFirstCommentStatus? postFirstCommentStatusFor(
    PostSummaryResult post, SocialPlatform platform) {
  for (final result in post.platformResults) {
    if (result.platform == platform.apiValue && !result.isReminder) {
      return result.firstCommentStatus;
    }
  }
  return null;
}

/// The line that tells the member what [status] means, in the interface
/// language.
/// [keepWordsTogether] plus "ถ้าไม่มี" (if it is missing), which the line
/// breaker split as "ถ้า|ไม่มี" in the not-found line at 393 dp (2026-12-18).
/// Kept to this section: adding it to [postDeeThaiCompounds] would change
/// the drawn text of every screen that says it.
String _keepStatusWords(String text) =>
    keepWordsTogether(text).replaceAll('ถ้าไม่มี', 'ถ้า$postDeeWordJoinerไม่มี');

String postFirstCommentStatusText(
    BuildContext context, PostFirstCommentStatus status) {
  String text(String thai, String english) =>
      postDeeText(context, thai, english);
  return switch (status) {
    PostFirstCommentStatus.waiting =>
      text('กำลังรอคอมเมนต์แรกขึ้น', 'Waiting for the first comment to go up'),
    PostFirstCommentStatus.posted =>
      text('คอมเมนต์แรกขึ้นแล้ว', 'First comment is up'),
    PostFirstCommentStatus.pinned =>
      text('คอมเมนต์แรกขึ้นและปักหมุดแล้ว', 'First comment is up and pinned'),
    PostFirstCommentStatus.pinFailed => text(
        'คอมเมนต์แรกขึ้นแล้ว แต่ปักหมุดไม่สำเร็จ',
        'The first comment is up, but it could not be pinned.'),
    PostFirstCommentStatus.notPosted => text(
        'คอมเมนต์แรกไม่ขึ้น คัดลอกไปวางใต้โพสต์เองได้',
        'The first comment did not go up. You can copy it and paste it under the post yourself.'),
    PostFirstCommentStatus.unconfirmed => text(
        'ไม่พบคอมเมนต์แรกใต้โพสต์ ถ้าไม่มี คัดลอกไปวางเองได้',
        'We could not find the first comment under the post. If it is missing, you can copy it and paste it yourself.'),
  };
}

/// The ink of a status line: the error colour when the comment did not go
/// up, the warning colour when it was not found, plain text otherwise.
Color postFirstCommentStatusColor(PostFirstCommentStatus status) =>
    switch (status) {
      PostFirstCommentStatus.notPosted => AppTheme.danger,
      PostFirstCommentStatus.unconfirmed => AppTheme.warning,
      _ => AppTheme.textSecondary,
    };

/// The "First comment" part of post details: the comment, a copy button and
/// one line per automatic channel the server has checked. Nothing shows when
/// no automatic channel of the post carries a first comment.
class PostFirstCommentSection extends StatefulWidget {
  const PostFirstCommentSection({super.key, required this.post});

  final PostSummaryResult post;

  @override
  State<PostFirstCommentSection> createState() =>
      _PostFirstCommentSectionState();
}

class _PostFirstCommentSectionState extends State<PostFirstCommentSection> {
  bool _copied = false;
  Timer? _copiedTimer;

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _copy(String comment) async {
    try {
      await Clipboard.setData(ClipboardData(text: comment));
    } catch (_) {
      if (mounted) showPostDeeCopyFailed(context);
      return;
    }
    if (!mounted) return;
    _copiedTimer?.cancel();
    setState(() => _copied = true);
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final channels = automaticFirstCommentChannels(post);
    final comment = automaticFirstComment(post);
    if (comment == null) return const SizedBox.shrink();
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    final languageCode = postDeeLanguageCode(context);
    final lines = [
      for (final platform in channels)
        if (postFirstCommentStatusFor(post, platform) case final status?)
          (platform: platform, status: status),
    ];
    return Column(
      key: const ValueKey('post-detail-first-comment'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The same rhythm and heading as the caption above it.
        const SizedBox(height: 18),
        PostDeeBalancedWrap(
            child: Text(text('คอมเมนต์แรก', 'First comment'),
                style: TextStyle(
                  fontSize: AppTheme.fontCaption,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textMuted,
                ))),
        const SizedBox(height: 5),
        // The member's own text: never translated.
        PostDeeBalancedWrap(
            child: Text(comment,
                key: const ValueKey('post-detail-first-comment-text'),
                style: TextStyle(
                  fontSize: AppTheme.fontLabel,
                  height: 1.55,
                  color: AppTheme.textPrimary,
                ))),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: PostDeePressFeedback(
            child: TextButton.icon(
              key: const ValueKey('post-detail-copy-first-comment'),
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                padding:
                    const EdgeInsets.symmetric(horizontal: AppTheme.spaceSm),
              ),
              onPressed: () => unawaited(_copy(comment)),
              icon: PostDeeCopyIcon(copied: _copied),
              label: PostDeeCopyLabel(
                copied: _copied,
                label: Text(text('คัดลอกคอมเมนต์แรก', 'Copy first comment')),
                copiedLabel: Text(text('คัดลอกแล้ว', 'Copied')),
              ),
            ),
          ),
        ),
        for (final line in lines)
          Padding(
            padding: const EdgeInsets.only(top: AppTheme.spaceXs),
            child: PostDeeBalancedWrap(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: line.platform.localizedLabel(languageCode),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  const TextSpan(text: ' · '),
                  TextSpan(
                      text: _keepStatusWords(
                          postFirstCommentStatusText(context, line.status))),
                ]),
                key: ValueKey(
                    'post-detail-first-comment-status-${line.platform.apiValue}'),
                style: TextStyle(
                  fontSize: AppTheme.fontCaption,
                  height: 1.35,
                  color: postFirstCommentStatusColor(line.status),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
