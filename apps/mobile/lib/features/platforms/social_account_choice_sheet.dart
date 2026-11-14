import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import 'social_platform.dart';
import 'social_platform_logo.dart';

/// The name a seller sees for one connected account: its display name, else
/// its account ID, else a neutral fallback.
String socialAccountLabel(BuildContext context, SocialConnectionAccount account) =>
    account.label ?? postDeeText(context, 'บัญชีที่ไม่มีชื่อ', 'Unnamed account');

/// Lists [accounts] of one platform in the app's sheet style and returns the
/// chosen `connectionId`, or null when the sheet is closed.
Future<String?> showSocialAccountChoiceSheet({
  required BuildContext context,
  required SocialPlatform platform,
  required List<SocialConnectionAccount> accounts,
  required String title,
  String? subtitle,
  String? selectedId,
  String keyPrefix = 'social-account-choice',
}) =>
    showPostDeeSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          key: ValueKey('$keyPrefix-sheet'),
          padding: const EdgeInsets.only(bottom: AppTheme.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PostDeeSheetHeader(
                title: title,
                subtitle: subtitle,
                titleMaxLines: null,
                subtitleMaxLines: null,
                leading: SocialPlatformLogo(platform: platform, size: 28),
                closeKey: ValueKey('$keyPrefix-close'),
              ),
              for (var index = 0; index < accounts.length; index++) ...[
                if (index > 0)
                  Divider(
                      height: 1,
                      indent: AppTheme.spaceLg,
                      endIndent: AppTheme.spaceLg,
                      color: AppTheme.borderSoft),
                _AccountChoiceRow(
                  key: ValueKey(
                      '$keyPrefix-option-${accounts[index].connectionId}'),
                  label: socialAccountLabel(sheetContext, accounts[index]),
                  selected: accounts[index].connectionId == selectedId,
                  onTap: () => Navigator.of(sheetContext)
                      .pop(accounts[index].connectionId),
                ),
              ],
            ],
          ),
        ),
      ),
    );

class _AccountChoiceRow extends StatelessWidget {
  const _AccountChoiceRow({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: true,
        child: PostDeePressFeedback(
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
              child: Row(children: [
                Expanded(child: Text(label, style: AppTheme.bodyStrong)),
                const SizedBox(width: AppTheme.spaceMd),
                Icon(
                  selected
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked_rounded,
                  color: selected ? AppTheme.accent : AppTheme.textMuted,
                ),
              ]),
            ),
          ),
        ),
      );
}
