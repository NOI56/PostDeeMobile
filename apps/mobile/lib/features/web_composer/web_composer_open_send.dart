import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../shared/postdee_line_breaks.dart';
import 'web_composer_reminder_split.dart';
import 'web_composer_text.dart';

/// A send PostDee has not confirmed, kept on this device with the form from
/// just before its first request leaves. The answer can get lost although
/// the post was made; a page opened again then sent the same clip under a
/// new name, and it went out twice (full check 2026-12-23). With this the
/// page asks what became of the send first.
@immutable
class WebComposerOpenSend {
  const WebComposerOpenSend({
    required this.requestId,
    required this.caption,
    required this.posts,
    this.acceptedParts = 0,
  });

  /// The name its posts share ([webComposerPostGroups]).
  final String requestId;

  /// The caption as it was sent. A form changed since then is not that post.
  final String caption;

  /// The posts of this send without an answer.
  final List<WebComposerPostGroup> posts;

  /// How many automatic posts of this send were accepted while its reminder
  /// post was not. Their channels are unticked, and what is left keeps the
  /// send's own request ids, so nothing goes out twice.
  final int acceptedParts;

  /// What is left once the automatic post was accepted and the reminder post
  /// was not.
  WebComposerOpenSend withoutAutomatic() => WebComposerOpenSend(
        requestId: requestId,
        caption: caption,
        posts: [
          for (final post in posts)
            if (post.platforms.any((platform) => platform.isReminder)) post,
        ],
        acceptedParts: acceptedParts + 1,
      );

  Map<String, Object?> toJson() => {
        'requestId': requestId,
        'caption': caption,
        'acceptedParts': acceptedParts,
        'posts': [
          for (final post in posts)
            {
              'requestId': post.requestId,
              'platforms': [
                for (final platform in post.platforms) platform.apiValue,
              ],
            },
        ],
      };

  /// Null for anything this page did not write.
  static WebComposerOpenSend? tryParse(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final requestId = raw['requestId'];
    final caption = raw['caption'];
    final acceptedParts = raw['acceptedParts'];
    final rawPosts = raw['posts'];
    if (requestId is! String ||
        requestId.isEmpty ||
        caption is! String ||
        acceptedParts is! int ||
        acceptedParts < 0 ||
        rawPosts is! List) {
      return null;
    }
    final posts = <WebComposerPostGroup>[];
    for (final post in rawPosts) {
      if (post is! Map<String, Object?>) return null;
      final id = post['requestId'];
      final values = post['platforms'];
      if (id is! String || id.isEmpty || values is! List) return null;
      final platforms = <SocialPlatform>[
        for (final value in values)
          if (value is String)
            if (socialPlatformFromApiValue(value) case final platform?) platform,
      ];
      if (platforms.isEmpty) return null;
      posts.add((requestId: id, platforms: platforms));
    }
    if (posts.isEmpty) return null;
    return WebComposerOpenSend(
        requestId: requestId,
        caption: caption,
        posts: List.unmodifiable(posts),
        acceptedParts: acceptedParts);
  }
}

/// A gateway that can tell whether an earlier send reached PostDee.
abstract interface class WebComposerSendLookup {
  /// Whether PostDee has a post made under [requestId], whatever became of
  /// it since.
  Future<bool> hasPost(String requestId);
}

/// The one quiet line above the caption when a post whose answer never came
/// did reach PostDee, with the way to its result.
class WebComposerReachedLine extends StatelessWidget {
  const WebComposerReachedLine({super.key, required this.onOpenCalendar});

  /// Null while the page is busy.
  final VoidCallback? onOpenCalendar;

  @override
  Widget build(BuildContext context) => Row(
        key: const ValueKey('web-composer-reached'),
        children: [
          Expanded(
            child: PostDeeBalancedWrap(
              child: Text(
                keepWordsTogether(webComposerText(context, 'โพสต์ครั้งก่อนส่งถึง PostDee แล้ว ดูผลได้ในปฏิทิน', 'Your last post reached PostDee. See its result in Calendar.')),
                key: const ValueKey('web-composer-reached-text'),
                style: AppTheme.captionText,
              ),
            ),
          ),
          const SizedBox(width: AppTheme.spaceSm),
          TextButton(
            key: const ValueKey('web-composer-reached-calendar'),
            onPressed: onOpenCalendar,
            child: PostDeeOneLine(
                child: Text(webComposerText(
                    context, 'ดูในปฏิทิน', 'View in Calendar'))),
          ),
        ],
      );
}
