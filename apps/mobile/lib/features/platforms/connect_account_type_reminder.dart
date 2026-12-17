import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import 'connect_account_type_rows.dart';

/// The account type sheet's page for a kind that cannot post automatically
/// while reminder channels are offered (reminder channels, 2026-12-16): an
/// Instagram personal account, a Facebook profile or a Facebook group. It
/// says why PostDee cannot post there, what a reminder does instead, and
/// keeps the automatic way out (switch to professional, or connect a Page).
class ConnectReminderOptionPage extends StatelessWidget {
  const ConnectReminderOptionPage({
    super.key,
    required this.kind,
    required this.onUseReminder,
    required this.onSwitchToProfessional,
    required this.onConnectPage,
    required this.onCreatePage,
    required this.onBack,
    this.onSeePlans,
    this.automaticAdded = false,
  });

  final ReminderAccountKind kind;
  final VoidCallback onUseReminder;

  /// Instagram: the professional-account steps.
  final VoidCallback onSwitchToProfessional;

  /// Facebook: connect a Page instead.
  final VoidCallback onConnectPage;

  /// Facebook: open Facebook's page for creating a Page.
  final VoidCallback onCreatePage;
  final VoidCallback onBack;

  /// The free plan (owner rule 2026-12-16): automatic posting needs a paid
  /// plan, so the automatic ways out become one link to the plans.
  final VoidCallback? onSeePlans;

  /// The account set already has the automatic kind (2026-12-18), so the
  /// page offers no automatic way out.
  final bool automaticAdded;

  bool get _instagram => kind == ReminderAccountKind.personal;

  Widget _wrapped(String text, TextStyle style) => PostDeeBalancedWrap(
        child: Text(keepAccountTypeWords(text), style: style),
      );

  Widget _padded(Widget child) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    final app = _instagram ? 'Instagram' : 'Facebook';
    final title = switch (kind) {
      ReminderAccountKind.personal => text(
          'Instagram ส่วนตัวโพสต์อัตโนมัติไม่ได้',
          "Instagram personal accounts can't post automatically"),
      ReminderAccountKind.profile => text(
          'โปรไฟล์ส่วนตัวโพสต์อัตโนมัติไม่ได้',
          "Personal profiles can't post automatically"),
      ReminderAccountKind.group => text('กลุ่ม Facebook โพสต์อัตโนมัติไม่ได้',
          "Facebook groups can't post automatically"),
    };
    return Column(
      key: ValueKey('connect-account-type-reminder-${kind.apiValue}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _padded(DecoratedBox(
          decoration: BoxDecoration(
            color: AppTheme.mint,
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppTheme.spaceMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _wrapped(title, AppTheme.bodyStrong),
                const SizedBox(height: AppTheme.spaceXs),
                _wrapped(
                    text(
                        'PostDee เตือนคุณได้เมื่อถึงเวลาโพสต์ แล้วส่งคลิปกับแคปชั่นไปที่แอป $app จากนั้นคุณกดโพสต์ในแอปเอง',
                        'PostDee can remind you when it is time to post and hand the clip and caption to the $app app. You post it there yourself.'),
                    AppTheme.labelText),
              ],
            ),
          ),
        )),
        const SizedBox(height: AppTheme.spaceMd),
        _padded(_wrapped(
            text('ใช้ได้ทุกแพ็กเกจ ตอนโพสต์ให้เปิดแอป PostDee บนมือถือ Android',
                'Works on every plan. When it is time, open the PostDee app on an Android phone.'),
            AppTheme.captionText)),
        const SizedBox(height: AppTheme.spaceLg),
        _padded(PostDeePressFeedback(
          child: FilledButton(
            key: const ValueKey('connect-account-type-reminder-use'),
            onPressed: onUseReminder,
            child: PostDeeBalancedWrap(
              child: Text(keepAccountTypeWords(
                  text('ใช้การแจ้งเตือนให้โพสต์', 'Use reminders to post'))),
            ),
          ),
        )),
        const SizedBox(height: AppTheme.spaceSm),
        if (automaticAdded)
          const SizedBox.shrink()
        else if (onSeePlans case final seePlans?)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceSm),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: PostDeePressFeedback(
                child: TextButton.icon(
                  key: const ValueKey('connect-account-type-reminder-plans'),
                  onPressed: seePlans,
                  icon: const Icon(Icons.lock_outline_rounded, size: 18),
                  label: PostDeeBalancedWrap(
                      child: Text(keepAccountTypeWords(text(
                          'โพสต์อัตโนมัติต้องสมัครแพ็กเกจ ดูแพ็กเกจ',
                          'Automatic posting needs a paid plan. See plans')))),
                ),
              ),
            ),
          )
        else if (_instagram)
          _padded(PostDeePressFeedback(
            child: OutlinedButton(
              key: const ValueKey('connect-account-type-reminder-switch'),
              onPressed: onSwitchToProfessional,
              child: PostDeeBalancedWrap(
                child: Text(keepAccountTypeWords(text(
                    'เปลี่ยนเป็นบัญชีมืออาชีพแทน',
                    'Switch to a professional account instead'))),
              ),
            ),
          ))
        else ...[
          _padded(PostDeePressFeedback(
            child: OutlinedButton(
              key: const ValueKey('connect-account-type-reminder-page'),
              onPressed: onConnectPage,
              child: PostDeeBalancedWrap(
                child: Text(keepAccountTypeWords(text(
                    'มีเพจแล้ว เชื่อมต่อเพจ', 'I have a Page. Connect it'))),
              ),
            ),
          )),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppTheme.spaceSm, AppTheme.spaceXs, AppTheme.spaceSm, 0),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: PostDeePressFeedback(
                child: TextButton(
                  key: const ValueKey('connect-account-type-reminder-create-page'),
                  onPressed: onCreatePage,
                  child: PostDeeBalancedWrap(
                    child: Text(keepAccountTypeWords(
                        text('สร้างเพจ Facebook', 'Create a Facebook Page'))),
                  ),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: AppTheme.spaceXs),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceSm),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: PostDeePressFeedback(
              child: TextButton.icon(
                key: const ValueKey('connect-account-type-reminder-back'),
                onPressed: onBack,
                icon: const Icon(Icons.chevron_left),
                label: PostDeeBalancedWrap(
                    child: Text(text('ย้อนกลับ', 'Back'))),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
