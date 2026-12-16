import 'package:flutter/material.dart';

import '../../core/network/postdee_api_client.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../reminders/reminder_status.dart';
import 'post_delivery_outcome.dart';

/// How a post status should read: done (green), waiting (amber),
/// problem (red) or neutral (grey).
enum PostStatusTone { done, waiting, problem, neutral }

/// One status word, icon and tone per post, shared by Home, All posts,
/// Post details and Calendar so the same post never reads differently on two
/// screens. "เผยแพร่" is only used when a provider confirmed the post is live;
/// otherwise an accepted post reads "ส่งสำเร็จ".
class PostStatusInfo {
  const PostStatusInfo({
    required this.label,
    required this.icon,
    required this.tone,
    this.waitsForMember = false,
  });

  final String label;
  final IconData icon;
  final PostStatusTone tone;

  /// The post waits for the member to post a reminder by hand (reminder
  /// channels): it is not sending, so its pill does not spin.
  final bool waitsForMember;

  Color get background => switch (tone) {
        PostStatusTone.done => AppTheme.statusDoneBackground,
        PostStatusTone.waiting => AppTheme.statusWaitingBackground,
        PostStatusTone.problem => AppTheme.statusProblemBackground,
        PostStatusTone.neutral => AppTheme.statusNeutralBackground,
      };

  Color get foreground => switch (tone) {
        PostStatusTone.done => AppTheme.statusDoneInk,
        PostStatusTone.waiting => AppTheme.statusWaitingInk,
        PostStatusTone.problem => AppTheme.statusProblemInk,
        PostStatusTone.neutral => AppTheme.statusNeutralInk,
      };
}

/// [compact] picks the short words used inside list rows.
PostStatusInfo postStatusInfo(
  PostSummaryResult post, {
  String languageCode = 'th',
  bool compact = false,
}) {
  String text(String thai, String english) =>
      postDeeTextForLocale(languageCode, thai, english);
  final status = post.status.trim().toUpperCase();

  // Reminder rows read from the member's own step (reminder_status.dart).
  final reminder = reminderPostStatusInfo(post,
      languageCode: languageCode, compact: compact);
  if (reminder != null) return reminder;

  if (hasUnconfirmedDeliveryOutcome(post.platformResults)) {
    return PostStatusInfo(
      label: text('ไม่ทราบผล', 'Result unknown'),
      icon: Icons.help_outline,
      tone: PostStatusTone.neutral,
    );
  }

  // Some providers finish before others and the API may omit pending rows.
  // The post is still sending until its own status changes.
  if (status == 'PUBLISHING') {
    return PostStatusInfo(
      label: text('กำลังส่ง', 'Sending'),
      icon: Icons.sync,
      tone: PostStatusTone.done,
    );
  }

  final results = post.platformResults;
  final mixed = results.any((r) => r.status.trim().toUpperCase() == 'PUBLISHED') &&
      results.any((r) => r.status.trim().toUpperCase() == 'FAILED');
  final deliveryLabel = aggregatePostDeliveryOutcomeLabel(
    results,
    compact: compact,
    languageCode: languageCode,
  );
  // Provider outcomes (live, private, sent as draft) refine a delivered
  // post; a partial or failed post keeps its own status words.
  if (status == 'PUBLISHED' && deliveryLabel != null) {
    return PostStatusInfo(
      label: deliveryLabel,
      icon: mixed ? Icons.info_outline : Icons.check_circle_outline,
      tone: mixed ? PostStatusTone.waiting : PostStatusTone.done,
    );
  }

  return switch (status) {
    'PUBLISHED' => PostStatusInfo(
        label: text('ส่งสำเร็จ', 'Delivered'),
        icon: Icons.check_circle_outline,
        tone: PostStatusTone.done,
      ),
    'PARTIAL_PUBLISHED' => PostStatusInfo(
        label: compact
            ? text('ส่งบางส่วน', 'Partly delivered')
            : text('ส่งสำเร็จบางช่องทาง', 'Partly delivered'),
        icon: Icons.info_outline,
        tone: PostStatusTone.waiting,
      ),
    'FAILED' => PostStatusInfo(
        label: text('ส่งไม่สำเร็จ', 'Failed'),
        icon: Icons.error_outline,
        tone: PostStatusTone.problem,
      ),
    'QUEUED' when post.scheduledAt != null => PostStatusInfo(
        label: compact
            ? text('รอส่ง', 'Scheduled')
            : text('รอส่งตามเวลา', 'Scheduled'),
        icon: Icons.schedule,
        tone: PostStatusTone.waiting,
      ),
    _ => PostStatusInfo(
        label: text('รอส่ง', 'Waiting to send'),
        icon: Icons.hourglass_top,
        tone: PostStatusTone.neutral,
      ),
  };
}
