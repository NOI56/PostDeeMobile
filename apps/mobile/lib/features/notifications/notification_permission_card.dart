import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';

/// Shown on the Notifications screen while the phone blocks PostDee's
/// notifications: post results will not arrive, and the button opens the
/// phone's notification settings for PostDee (launch audit 2026-12-08, B6).
class NotificationsBlockedCard extends StatelessWidget {
  const NotificationsBlockedCard({super.key, required this.onOpenSettings});

  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    return DecoratedBox(
      key: const ValueKey('notifications-blocked-card'),
      decoration: BoxDecoration(
        color: AppTheme.statusWaitingBackground,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.warning.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppTheme.spaceMd, AppTheme.spaceMd,
            AppTheme.spaceMd, AppTheme.spaceSm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(Icons.notifications_off_outlined,
                      color: AppTheme.warning, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PostDeeBalancedWrap(
                        child: Text(
                          keepWordsTogether(text('การแจ้งเตือนของ PostDee ปิดอยู่',
                              'PostDee notifications are off')),
                          style: AppTheme.bodyStrong,
                        ),
                      ),
                      const SizedBox(height: 4),
                      PostDeeBalancedWrap(
                        child: Text(
                          keepWordsTogether(text(
                              'ผลการโพสต์จะไม่แจ้งมาที่เครื่องนี้ จนกว่าจะเปิดการแจ้งเตือน',
                              'Post results will not reach this phone until you turn them on.')),
                          style: AppTheme.labelText
                              .copyWith(color: AppTheme.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 30),
              child: PostDeePressFeedback(
                child: TextButton(
                  key: const ValueKey('notifications-open-settings'),
                  onPressed: onOpenSettings,
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.accentCyanInk,
                    textStyle: AppTheme.uiFont(
                        fontSize: AppTheme.fontLabel,
                        fontWeight: FontWeight.w600),
                  ),
                  child: PostDeeBalancedWrap(
                    child: Text(text('เปิดการแจ้งเตือนในตั้งค่า',
                        'Turn on in Settings')),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
