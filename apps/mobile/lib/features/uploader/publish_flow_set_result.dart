import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_press_feedback.dart';
import 'publish_flow_localizations.dart';

/// One part of a clip set on the send screen's done view.
@immutable
class PublishFlowSetPart {
  const PublishFlowSetPart({
    required this.id,
    required this.label,
    required this.platforms,
    this.scheduledAt,
    this.postId,
  });

  /// Stable per part (the part's draft id), for keys.
  final String id;

  /// The part's name, already in the interface language ("ตอน 1/2").
  final String label;
  final List<SocialPlatform> platforms;

  /// The part's own time; null posts now.
  final DateTime? scheduledAt;

  /// The post PostDee accepted for this part; null when it has none yet.
  final String? postId;
}

/// What the send screen's done view shows for a clip set (owner decision
/// 2026-12-02: a set is sent on the same screen as a single post). The texts
/// are already in the interface language.
@immutable
class PublishFlowSetResult {
  const PublishFlowSetResult({
    required this.title,
    required this.body,
    required this.parts,
    this.posts = const [],
  });

  final String title;
  final String body;
  final List<PublishFlowSetPart> parts;

  /// Every post PostDee accepted for the set, for the results of each
  /// channel (a TikTok draft's next step).
  final List<QueuedPostResult> posts;
}

/// One row per part with its channels and time. A row opens the part's post
/// once PostDee accepted it.
class PublishFlowSetDoneRows extends StatelessWidget {
  const PublishFlowSetDoneRows({
    super.key,
    required this.parts,
    required this.onOpenPost,
  });

  final List<PublishFlowSetPart> parts;
  final ValueChanged<String> onOpenPost;

  @override
  Widget build(BuildContext context) {
    final languageCode = postDeeLanguageCode(context);
    return PostDeeCard(
      key: const ValueKey('publish-flow-set-rows'),
      padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceMd, vertical: AppTheme.spaceXs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < parts.length; index++) ...[
            if (index > 0) Divider(height: 1, color: AppTheme.borderSoft),
            _row(context, parts[index], languageCode),
          ],
        ],
      ),
    );
  }

  Widget _row(
      BuildContext context, PublishFlowSetPart part, String languageCode) {
    final scheduledAt = part.scheduledAt;
    final time = scheduledAt == null
        ? localizePublishFlowMessage(context, 'โพสต์เลย')
        : postDeeDateTime(scheduledAt.toLocal(), languageCode: languageCode);
    final postId = part.postId;
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceSm),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    part.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.labelText.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      for (final platform in part.platforms) ...[
                        ExcludeSemantics(
                            child: SocialPlatformLogo(
                                platform: platform, size: 18)),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          time,
                          key: ValueKey('publish-flow-set-row-${part.id}-time'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.captionText
                              .copyWith(color: AppTheme.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (postId != null) ...[
              const SizedBox(width: AppTheme.spaceSm),
              Icon(Icons.chevron_right, size: 20, color: AppTheme.textMuted),
            ],
          ],
        ),
      ),
    );
    final key = ValueKey('publish-flow-set-row-${part.id}');
    final channels = part.platforms.map((platform) => platform.localizedLabel(postDeeLanguageCode(context))).join(', ');
    if (postId == null) {
      return KeyedSubtree(
        key: key,
        child: Semantics(
          label: '${part.label}, $channels, $time',
          excludeSemantics: true,
          child: content,
        ),
      );
    }
    return Semantics(
      key: key,
      button: true,
      label: '${part.label}, $channels, $time',
      hint: localizePublishFlowMessage(context, 'ดูโพสต์นี้'),
      excludeSemantics: true,
      child: PostDeePressFeedback(
        child: InkWell(
          onTap: () => onOpenPost(postId),
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          child: content,
        ),
      ),
    );
  }
}
