import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../platforms/social_platform_logo.dart';
import 'post_send_groups.dart';
import 'post_status.dart';
import 'post_status_pill.dart';
import 'postdee_line_breaks.dart';
import 'postdee_press_feedback.dart';
import 'postdee_sheet.dart';

/// The post a tap on a list row opens. A row that stands for one post opens
/// it straight away; a row of posts sent together asks which channel first,
/// since each channel is its own post with its own details. Null when the
/// seller closes the sheet without a choice.
Future<T?> pickPostFromSendGroup<T extends PostSummaryResult>(
  BuildContext context,
  PostSendGroup<T> group,
) async {
  if (!group.isGroup) return group.lead;
  final languageCode = Localizations.localeOf(context).languageCode;
  String text(String thai, String english) =>
      postDeeTextForLocale(languageCode, thai, english);
  // The same channel order the row names them in.
  final posts = group.postsInChannelOrder;
  return showPostDeeSheet<T>(
    context: context,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Column(
          key: const ValueKey('post-send-group-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeeSheetHeader(
              title: text('เลือกช่องทาง', 'Choose a channel'),
              subtitle: text(
                'แต่ละช่องทางเป็นโพสต์ของตัวเอง แตะเพื่อดูรายละเอียด',
                'Each channel is its own post. Tap one to see its details.',
              ),
            ),
            for (var index = 0; index < posts.length; index++) ...[
              if (index > 0)
                Divider(
                  height: 1,
                  thickness: 1,
                  indent: AppTheme.spaceLg,
                  endIndent: AppTheme.spaceLg,
                  color: AppTheme.borderSoft,
                ),
              _SendGroupPostRow(
                post: posts[index],
                languageCode: languageCode,
                onTap: () => Navigator.of(sheetContext).pop(posts[index]),
              ),
            ],
            const SizedBox(height: AppTheme.spaceMd),
          ],
        ),
      ),
    ),
  );
}

class _SendGroupPostRow extends StatelessWidget {
  const _SendGroupPostRow({
    required this.post,
    required this.languageCode,
    required this.onTap,
  });

  final PostSummaryResult post;
  final String languageCode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final platforms = [
      for (final value in post.platforms)
        if (SocialPlatform.values.where((p) => p.apiValue == value).firstOrNull
            case final platform?)
          platform,
    ];
    final accounts = [
      for (final value in post.platforms)
        if (post.platformAccountNames[value] case final name?) name,
    ];
    final status = postStatusInfo(post, languageCode: languageCode, compact: true);
    final sending = post.status.trim().toUpperCase() == 'PUBLISHING';
    return PostDeePressFeedback(
      child: InkWell(
        key: ValueKey('post-send-group-row-${post.id}'),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTheme.spaceLg,
              vertical: AppTheme.spaceMd,
            ),
            child: Row(
              children: [
                for (final platform in platforms) ...[
                  SocialPlatformLogo(platform: platform, size: 28),
                  const SizedBox(width: AppTheme.spaceSm),
                ],
                const SizedBox(width: AppTheme.spaceXs),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PostDeeBalancedWrap(
                        child: Text(
                          platforms.isEmpty
                              ? post.platforms.join(' · ')
                              : platforms
                                  .map((p) => p.localizedLabel(languageCode))
                                  .join(' · '),
                          style: AppTheme.bodyStrong,
                        ),
                      ),
                      if (accounts.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          accounts.join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.captionText,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppTheme.spaceSm),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: PostStatusPill(
                    info: status,
                    compact: true,
                    sending: sending,
                  ),
                ),
                const SizedBox(width: AppTheme.spaceXs),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppTheme.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
