import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_toast.dart';

/// Opens the phone's mail app; false when nothing could open [uri].
typedef SupportEmailOpener = Future<bool> Function(Uri uri);

Future<bool> _openEmailApp(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on Object {
    return false;
  }
}

/// Takes the composer's place when the member's plan has no chat. Owner
/// decision 2026-12-09: the support chat is part of the paid plans, and the
/// free plan reaches the team by email. The chat history above stays
/// readable, including any team reply.
class SupportChatEmailPanel extends StatelessWidget {
  const SupportChatEmailPanel({
    super.key,
    required this.email,
    this.openEmail,
  });

  final String email;

  /// Replaced in tests; defaults to the phone's mail app.
  final SupportEmailOpener? openEmail;

  Future<void> _copy(BuildContext context, String message) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    await Clipboard.setData(ClipboardData(text: email));
    messenger?.showSnackBar(postDeeToast(Text(message),
        key: const ValueKey('support-email-copied'),
        icon: Icons.mail_rounded,
        tone: PostDeeToastTone.success));
  }

  Future<void> _send(BuildContext context) async {
    final opened = await (openEmail ?? _openEmailApp)(
        Uri(scheme: 'mailto', path: email, query: 'subject=PostDee'));
    if (opened || !context.mounted) return;
    await _copy(
        context,
        postDeeText(context, 'เปิดแอปอีเมลไม่ได้ คัดลอกอีเมลไว้ให้แล้ว',
            "Couldn't open an email app, so the address was copied."));
  }

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    return DecoratedBox(
      key: const ValueKey('support-chat-email-panel'),
      decoration: BoxDecoration(
        color: AppTheme.midnight,
        border: Border(top: BorderSide(color: AppTheme.borderSoft)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            PostDeeBalancedWrap(
                child: Text(
              text('แชทกับทีมงานใช้ได้ในแพ็กเกจที่ชำระเงิน',
                  'Chat with the team is part of the paid plans'),
              style: const TextStyle(
                  fontSize: AppTheme.fontBody, fontWeight: FontWeight.w700),
            )),
            const SizedBox(height: 4),
            PostDeeBalancedWrap(
                child: Text(
              text('แพ็กเกจฟรีติดต่อทีมงานทางอีเมลได้ที่',
                  'On the free plan, email the team at'),
              style: TextStyle(
                  fontSize: AppTheme.fontCaption,
                  height: 1.45,
                  color: AppTheme.textSecondary),
            )),
            const SizedBox(height: 2),
            SelectableText(
              email,
              key: const ValueKey('support-chat-email-address'),
              style: const TextStyle(
                  fontSize: AppTheme.fontBody, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                PostDeePressFeedback(
                    child: FilledButton(
                  key: const ValueKey('support-chat-email-send'),
                  onPressed: () => _send(context),
                  child: PostDeeBalancedWrap(
                      child: Text(text('ส่งอีเมล', 'Send an email'))),
                )),
                TextButton(
                  key: const ValueKey('support-chat-email-copy'),
                  onPressed: () => _copy(context,
                      text('คัดลอกอีเมลแล้ว', 'Email address copied')),
                  child: PostDeeBalancedWrap(
                      child: Text(text('คัดลอกอีเมล', 'Copy email'))),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
