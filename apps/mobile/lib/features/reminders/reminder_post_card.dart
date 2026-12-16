import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import 'reminder_status.dart';

/// The post details card of a post with reminder channels that are still
/// open (reminder channels, 2026-12-16): due ones lead to where the member
/// finishes them, waiting ones show the caption and how it will work.
/// Nothing shows once every reminder is finished.
class ReminderPostCard extends StatelessWidget {
  const ReminderPostCard({super.key, required this.post, required this.onOpen});

  final PostSummaryResult post;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    final states = [
      for (final row in reminderRowsOf(post)) row.reminderState,
    ];
    final due = states.contains(ReminderState.due);
    if (!due && !states.contains(ReminderState.waiting)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.spaceMd),
      child: DecoratedBox(
        key: ValueKey(due ? 'reminder-post-card-due' : 'reminder-post-card-waiting'),
        decoration: BoxDecoration(
          color: due ? AppTheme.statusWaitingBackground : AppTheme.glass,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          border: Border.all(color: AppTheme.border),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spaceMd),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PostDeeBalancedWrap(
                  child: Text(
                      due
                          ? text('รอคุณโพสต์เอง', 'Waiting for you to post')
                          : text('รอเวลาเตือน', 'Reminder scheduled'),
                      style: AppTheme.bodyStrong)),
              const SizedBox(height: AppTheme.spaceXs),
              PostDeeBalancedWrap(
                  child: Text(
                      keepWordsTogether(due
                          ? text(
                              'ถึงเวลาโพสต์ลงช่องทางแจ้งเตือนแล้ว เปิดเพื่อส่งคลิปกับแคปชั่นไปที่แอป แล้วโพสต์เอง',
                              'It is time to post to the reminder channels. Open to send the clip and caption to the app, then post it yourself.')
                          : text(
                              'PostDee จะเตือนคุณเมื่อถึงเวลาโพสต์ลงช่องทางแจ้งเตือน',
                              'PostDee will remind you when it is time to post to the reminder channels.')),
                      style: AppTheme.labelText)),
              const SizedBox(height: AppTheme.spaceSm),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: PostDeePressFeedback(
                  child: due
                      ? FilledButton(
                          key: const ValueKey('reminder-post-card-open'),
                          style: FilledButton.styleFrom(
                              minimumSize: const Size(48, 48)),
                          onPressed: onOpen,
                          child: PostDeeBalancedWrap(
                              child: Text(text('โพสต์ตอนนี้', 'Post now'))),
                        )
                      : TextButton(
                          key: const ValueKey('reminder-post-card-open'),
                          style: TextButton.styleFrom(
                              minimumSize: const Size(48, 48)),
                          onPressed: onOpen,
                          child: PostDeeBalancedWrap(
                              child: Text(text('ดูแคปชั่นและวิธีโพสต์',
                                  'See caption and how to post'))),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
