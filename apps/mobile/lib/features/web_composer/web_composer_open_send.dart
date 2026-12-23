import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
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
    required this.clipBytes,
    required this.posts,
    this.accountSet,
    this.acceptedParts = 0,
    this.scheduledAt,
    this.earlierVisit = false,
  });

  /// The name its posts share ([webComposerPostGroups]).
  final String requestId;

  /// The caption as it was sent.
  final String caption;

  /// The size of its video file, which tells that clip from another one once
  /// it is chosen again: a browser keeps no file, a seller may use the same
  /// words for every clip, and a copy has another name.
  final int clipBytes;

  /// The account set it went to; null while account sets are off.
  final int? accountSet;

  /// The posts of this send without an answer, with the channels they were
  /// last sent to. Under a name tried before with other channels PostDee may
  /// hold that earlier post instead, if it got there late. The page still
  /// counts every channel as reached and points to Calendar, which lists them:
  /// one to send again is better than one sent twice.
  final List<WebComposerPostGroup> posts;

  /// How many automatic posts of this send were accepted while its reminder
  /// post was not. Their channels are unticked, and what is left keeps the
  /// send's own request ids, so nothing goes out twice.
  final int acceptedParts;

  /// When its posts go out; null right away. What is left of it keeps this
  /// time.
  final DateTime? scheduledAt;

  /// Read back from this device, and PostDee has not told about it since.
  final bool earlierVisit;

  /// Its automatic posts were accepted, and only the reminder one is left.
  bool get isReminderHalf =>
      acceptedParts > 0 && posts.isNotEmpty && posts.every(_isReminder);

  static bool _isReminder(WebComposerPostGroup post) =>
      post.platforms.any((platform) => platform.isReminder);

  /// What is left once PostDee has [reached] and is known not to have the
  /// rest.
  WebComposerOpenSend without(Iterable<WebComposerPostGroup> reached) {
    final names = {for (final post in reached) post.requestId};
    return WebComposerOpenSend(
      requestId: requestId,
      caption: caption,
      clipBytes: clipBytes,
      accountSet: accountSet,
      posts: [
        for (final post in posts)
          if (!names.contains(post.requestId)) post,
      ],
      acceptedParts: acceptedParts +
          posts
              .where((post) =>
                  names.contains(post.requestId) && !_isReminder(post))
              .length,
      scheduledAt: scheduledAt,
    );
  }

  Map<String, Object?> toJson() => {
        'requestId': requestId,
        'caption': caption,
        'clipBytes': clipBytes,
        if (accountSet != null) 'accountSet': accountSet,
        'acceptedParts': acceptedParts,
        if (scheduledAt case final at?)
          'scheduledAt': at.toUtc().toIso8601String(),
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
    final clipBytes = raw['clipBytes'];
    final accountSet = raw['accountSet'];
    final acceptedParts = raw['acceptedParts'];
    final rawTime = raw['scheduledAt'];
    final scheduledAt = rawTime is String ? DateTime.tryParse(rawTime) : null;
    final rawPosts = raw['posts'];
    if (requestId is! String ||
        requestId.isEmpty ||
        caption is! String ||
        clipBytes is! int ||
        accountSet is! int? ||
        acceptedParts is! int ||
        acceptedParts < 0 ||
        (rawTime != null && scheduledAt == null) ||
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
        clipBytes: clipBytes,
        accountSet: accountSet,
        posts: List.unmodifiable(posts),
        acceptedParts: acceptedParts,
        scheduledAt: scheduledAt?.toLocal(),
        earlierVisit: true);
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
  const WebComposerReachedLine({
    super.key,
    required this.onOpenCalendar,
    this.notSentTo = const {},
  });

  /// Null while the page is busy.
  final VoidCallback? onOpenCalendar;

  /// Channels of that post PostDee did not get.
  final Set<SocialPlatform> notSentTo;

  @override
  Widget build(BuildContext context) => Row(
        key: const ValueKey('web-composer-reached'),
        children: [
          Expanded(
            child: PostDeeBalancedWrap(
              child: Text(
                keepWordsTogether(notSentTo.isEmpty
                    ? webComposerText(context, 'โพสต์ครั้งก่อนส่งถึง PostDee แล้ว ดูผลได้ในปฏิทิน', 'Your last post reached PostDee. See its result in Calendar.')
                    : webComposerText(context, 'โพสต์ครั้งก่อนส่งถึง PostDee แล้ว แต่ยังไม่ได้ส่งไปที่ {platforms}', 'Your last post reached PostDee, but it was not sent to: {platforms}').replaceAll(
                        '{platforms}',
                        [
                          for (final platform in notSentTo)
                            platform.localizedLabel(postDeeLanguageCode(context)),
                        ].join(', '))),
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
