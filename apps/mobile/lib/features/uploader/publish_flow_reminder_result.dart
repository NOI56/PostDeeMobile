import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../reminders/reminder_status.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import 'publish_flow_localizations.dart';

// The send result of a post to reminder channels (reminder channels,
// 2026-12-16; wording from the owner's emulator walk, 2026-12-17). PostDee
// does not post these itself: it reminds the member, who posts by hand. So
// the result says a reminder is set, or that the post is ready for them,
// never "PostDee has your post" or "will post on".

/// A post status after which a send no longer waits for its reminder.
const _settledStatuses = {'PUBLISHED', 'PARTIAL_PUBLISHED', 'FAILED'};

/// Whether every post of a send goes only to reminder channels and still
/// waits for its reminder.
bool publishResultIsReminderOnly(Iterable<QueuedPostResult> posts) =>
    posts.isNotEmpty &&
    posts.every((post) =>
        post.isReminder &&
        !_settledStatuses.contains(post.status.trim().toUpperCase()));

/// The apps of the reminder posts of a send that also has automatic posts
/// (a mixed choice goes as separate posts), such as `['Instagram']`; empty
/// when every post is of one kind.
List<String> publishResultMixedReminderApps(
    Iterable<QueuedPostResult> posts) {
  final reminders = posts.where((post) => post.isReminder).toList();
  if (reminders.isEmpty || reminders.length == posts.length) return const [];
  return {
    for (final post in reminders)
      for (final platform in post.platforms) reminderAppName(platform),
  }.toList();
}

/// The result's title: a reminder set for later, or a post to make now.
String publishReminderTitle(BuildContext context, {required bool scheduled}) =>
    scheduled
        ? postDeeText(context, 'ตั้งเวลาแจ้งเตือนแล้ว', 'Reminder scheduled')
        : postDeeText(context, 'พร้อมให้คุณโพสต์', 'Ready for you to post');

/// The line under the title.
String publishReminderBody(BuildContext context,
        {required bool scheduled, required int channels}) =>
    scheduled
        ? postDeeText(
            context,
            'PostDee จะเตือนให้คุณโพสต์ $channels ช่องทาง',
            'PostDee will remind you to post to $channels '
                '${channels == 1 ? 'channel' : 'channels'}.')
        : postDeeText(context, 'ส่งคลิปกับแคปชั่นไปที่แอป แล้วโพสต์เอง',
            'Send the clip and caption to the app, then post it yourself.');

/// "จะเตือน 16 ธ.ค. 2026 · 21:58" in the member's local time.
String publishReminderTimeLine(BuildContext context, DateTime at) {
  final when = postDeeDateTime(at.toLocal(),
      languageCode: postDeeLanguageCode(context));
  return postDeeText(context, 'จะเตือน $when', 'Will remind you on $when');
}

/// The line a mixed send adds: its reminder channels are reminded, not
/// posted.
String publishReminderMixedNote(BuildContext context, List<String> apps) {
  final names = apps.join(', ');
  return postDeeText(
      context,
      'PostDee จะเตือนให้คุณโพสต์ $names เองเมื่อถึงเวลา',
      'PostDee will remind you to post to $names yourself when it is time.');
}

/// The result's title, line and, for one scheduled post, its reminder time.
class PublishReminderHeadline extends StatelessWidget {
  const PublishReminderHeadline({
    super.key,
    required this.scheduled,
    required this.channels,
    required this.titleStyle,
    this.scheduledAt,
  });

  final bool scheduled;
  final int channels;
  final TextStyle titleStyle;

  /// When the reminder goes out; null shows no time line (a post sent now,
  /// or separate per-channel times, whose rows show each time).
  final DateTime? scheduledAt;

  @override
  Widget build(BuildContext context) {
    final at = scheduled ? scheduledAt : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        PostDeeBalancedWrap(
            child: Text(
          keepWordsTogether(publishReminderTitle(context, scheduled: scheduled)),
          key: const ValueKey('publish-flow-reminder-title'),
          textAlign: TextAlign.center,
          style: titleStyle,
        )),
        const SizedBox(height: 8),
        PostDeeBalancedWrap(
            child: Text(
          keepWordsTogether(publishReminderBody(context,
              scheduled: scheduled, channels: channels)),
          key: const ValueKey('publish-flow-reminder-body'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: AppTheme.fontLabel,
            height: 1.5,
            color: AppTheme.textMuted,
          ),
        )),
        if (at != null) ...[
          const SizedBox(height: 4),
          PostDeeBalancedWrap(
              child: Text(
            publishReminderTimeLine(context, at),
            key: const ValueKey('publish-flow-scheduled-at'),
            textAlign: TextAlign.center,
            style: AppTheme.bodyStrong,
          )),
        ],
      ],
    );
  }
}

/// [publishReminderMixedNote] under the usual result when a mixed choice
/// went as separate posts; nothing otherwise.
class PublishReminderMixedNote extends StatelessWidget {
  const PublishReminderMixedNote({super.key, required this.posts});

  final List<QueuedPostResult> posts;

  @override
  Widget build(BuildContext context) {
    final apps = publishResultMixedReminderApps(posts);
    if (apps.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: PostDeeBalancedWrap(
          child: Text(
        keepWordsTogether(publishReminderMixedNote(context, apps)),
        key: const ValueKey('publish-flow-reminder-note'),
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: AppTheme.fontLabel,
          height: 1.5,
          color: AppTheme.textMuted,
        ),
      )),
    );
  }
}

/// The result's buttons for a reminder post sent now: "โพสต์ตอนนี้" opens
/// where the member posts it (the screen the Home card and the post page
/// open), and "เสร็จสิ้น" closes as usual.
class PublishReminderNowActions extends StatelessWidget {
  const PublishReminderNowActions({
    super.key,
    required this.onPostNow,
    required this.onFinish,
  });

  final VoidCallback onPostNow;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            height: 54,
            child: PostDeePressFeedback(
              child: FilledButton(
                key: const ValueKey('publish-flow-reminder-post-now'),
                onPressed: onPostNow,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.actionBackground,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                  ),
                  textStyle: AppTheme.uiFont(
                    fontSize: AppTheme.fontHeading,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: PostDeeBalancedWrap(
                    child: Text(
                        postDeeText(context, 'โพสต์ตอนนี้', 'Post now'))),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: PostDeePressFeedback(
              child: OutlinedButton(
                key: const ValueKey('publish-flow-finish'),
                onPressed: onFinish,
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48)),
                child: const PublishFlowText('เสร็จสิ้น'),
              ),
            ),
          ),
        ],
      );
}
