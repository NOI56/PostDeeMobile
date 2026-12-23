import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import 'reminder_status.dart';

/// The most posts the Home card lists; the rest are in All posts.
const reminderHomeCardMaxRows = 3;

/// Reminders sent this close together count as one moment.
const _sameMoment = Duration(minutes: 2);

/// The posts of [posts] that wait for the member to post a reminder by
/// hand, newest reminder first. Those of one moment, such as the parts of a
/// split clip posted now, keep the order they were made in: their rows read
/// the same, and part 1 is posted first. Home passes the waiting posts that
/// came with its latest posts, so the card costs no request of its own.
List<PostSummaryResult> postsWaitingForMember(
    Iterable<PostSummaryResult> posts) {
  final waiting = posts.where(postWaitsForMember).toList();
  DateTime notifiedAt(PostSummaryResult post) =>
      reminderRowsOf(post)
          .map((row) => row.memberNotifiedAt)
          .whereType<DateTime>()
          .fold<DateTime?>(null,
              (latest, at) => latest == null || at.isAfter(latest) ? at : latest) ??
      post.scheduledAt ??
      DateTime.fromMillisecondsSinceEpoch(0);
  waiting.sort((a, b) => notifiedAt(b).compareTo(notifiedAt(a)));
  final moments = <List<PostSummaryResult>>[];
  for (final post in waiting) {
    final last = moments.lastOrNull?.last;
    if (last != null &&
        notifiedAt(last).difference(notifiedAt(post)) <= _sameMoment) {
      moments.last.add(post);
    } else {
      moments.add([post]);
    }
  }
  return [
    for (final moment in moments)
      ...moment..sort((a, b) => a.createdAt.compareTo(b.createdAt)),
  ];
}

/// Home's card of posts waiting for the member to post them by hand
/// (reminder channels, 2026-12-16). Shows nothing when none waits.
class ReminderHomeCard extends StatelessWidget {
  const ReminderHomeCard({super.key, required this.posts, required this.onOpen});

  /// Posts from [postsWaitingForMember].
  final List<PostSummaryResult> posts;
  final ValueChanged<PostSummaryResult> onOpen;

  @override
  Widget build(BuildContext context) {
    if (posts.isEmpty) return const SizedBox.shrink();
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    final count = posts.length;
    return DecoratedBox(
      key: const ValueKey('reminder-home-card'),
      decoration: BoxDecoration(
        color: AppTheme.statusWaitingBackground,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg, AppTheme.spaceMd,
            AppTheme.spaceSm, AppTheme.spaceSm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeeBalancedWrap(
                child: Text(
                    count == 1
                        ? text('มี 1 โพสต์รอคุณโพสต์เอง',
                            '1 post is waiting for you to post')
                        : text('มี $count โพสต์รอคุณโพสต์เอง',
                            '$count posts are waiting for you to post'),
                    style: AppTheme.bodyStrong)),
            const SizedBox(height: AppTheme.spaceXs),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppTheme.spaceSm),
              child: PostDeeBalancedWrap(
                  child: Text(
                      keepWordsTogether(text(
                          'แตะเพื่อส่งคลิปกับแคปชั่นไปที่แอป แล้วโพสต์เอง',
                          'Tap to send the clip and caption to the app, then post it yourself.')),
                      style: AppTheme.labelText)),
            ),
            const SizedBox(height: AppTheme.spaceXs),
            for (final post in posts.take(reminderHomeCardMaxRows))
              _row(context, post),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, PostSummaryResult post) {
    final rows = reminderRowsOf(post)
        .where((row) => row.reminderState == ReminderState.due)
        .toList();
    final names = [
      for (final row in rows)
        post.platformAccountNames[row.platform] ??
            reminderKindLabel(postDeeLanguageCode(context), null,
                platform: row.platform),
    ].join(', ');
    final notifiedAt = rows
        .map((row) => row.memberNotifiedAt)
        .whereType<DateTime>()
        .firstOrNull;
    final caption = post.caption.trim().split('\n').first;
    return PostDeePressFeedback(
      child: InkWell(
        key: ValueKey('reminder-home-row-${post.id}'),
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        onTap: () => onOpen(post),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceSm),
            child: Row(children: [
              for (final row in rows.take(2))
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ExcludeSemantics(
                      child: SocialPlatformLogo(
                          platform: reminderOpensFacebook(row.platform)
                              ? SocialPlatform.facebookReels
                              : SocialPlatform.instagramReels,
                          size: 28)),
                ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(names,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.labelText
                            .copyWith(fontWeight: FontWeight.w700)),
                    if (caption.isNotEmpty)
                      Text(caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.captionText),
                    if (notifiedAt != null)
                      Text(
                          postDeeDateTime(notifiedAt,
                              languageCode: postDeeLanguageCode(context)),
                          style: AppTheme.captionText),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: AppTheme.textMuted),
            ]),
          ),
        ),
      ),
    );
  }
}
