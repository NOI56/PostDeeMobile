import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import 'support_page_parts.dart';

class SecurityPoint {
  const SecurityPoint({required this.text});

  final SupportText text;
}

/// The Security page copy. This is the single source for the text the page
/// shows. It names no outside provider; Google stays named because the seller
/// signs in with it.
class SecurityContent {
  const SecurityContent._();

  static const title = SupportText('ความปลอดภัย', 'Security');
  static const lead = SupportText('PostDee ดูแลความปลอดภัยของบัญชีและข้อมูลของคุณ',
      'PostDee protects your account and data.');
  static const points = [
    SecurityPoint(
      text: SupportText(
        'แอปไม่เก็บรหัสผ่านของคุณ การเข้าสู่ระบบด้วยอีเมลหรือ Google '
            'ดูแลโดยบริการเข้าสู่ระบบโดยเฉพาะ',
        'The app does not store your password. Email and Google sign-in run '
            'through a dedicated sign-in service.',
      ),
    ),
    SecurityPoint(
      text: SupportText(
        'การเชื่อมต่อบัญชีโซเชียลถูกเก็บอย่างปลอดภัย',
        'Social account connections are stored securely.',
      ),
    ),
  ];
  static const closing = SupportText(
      'หากพบกิจกรรมที่น่าสงสัย ติดต่อ $postDeeSupportEmail',
      'If you notice suspicious activity, contact $postDeeSupportEmail.');
}

class SecurityInfoScreen extends StatelessWidget {
  const SecurityInfoScreen({this.onContactTeam, super.key});

  /// Opens the support chat. Without it the contact button is left out.
  final VoidCallback? onContactTeam;

  @override
  Widget build(BuildContext context) {
    return SupportPageScaffold(
      title: SecurityContent.title.of(context),
      children: [
        Padding(
          padding: const EdgeInsets.only(
              left: 2, top: AppTheme.spaceSm, bottom: AppTheme.spaceLg),
          child: PostDeeBalancedWrap(child: Text(
            SecurityContent.lead.of(context),
            style: AppTheme.bodyText,
          )),
        ),
        // Rows of plain sentences in one card; the dividers separate them
        // (no decorative icons, owner decision 2026-12-01).
        SupportGroupCard(
          rows: [
            for (final point in SecurityContent.points)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
                child: PostDeeBalancedWrap(child: Text(
                  point.text.of(context),
                  style: AppTheme.bodyText,
                )),
              ),
          ],
        ),
        const SizedBox(height: AppTheme.spaceXl),
        SupportQuietLine(
          SecurityContent.closing.of(context),
          key: const ValueKey('security-support-email'),
        ),
        if (onContactTeam != null) ...[
          const SizedBox(height: AppTheme.spaceMd),
          SupportContactTeamButton(
            key: const ValueKey('security-contact-team'),
            onPressed: onContactTeam!,
          ),
        ],
      ],
    );
  }
}
