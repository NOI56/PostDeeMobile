import 'package:flutter/material.dart';

import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_account_choice_sheet.dart';
import '../platforms/social_platform.dart';
import '../shared/postdee_press_feedback.dart';
import 'uploader_localizations.dart';

/// A compact "post to which account" control for a channel with several
/// usable accounts. One post goes to one account per channel, so choosing an
/// account replaces the previous one. Locked accounts are never offered.
class PlatformAccountPicker extends StatelessWidget {
  const PlatformAccountPicker({
    super.key,
    required this.platform,
    required this.accounts,
    required this.selectedId,
    required this.onChanged,
  });

  final SocialPlatform platform;
  final List<SocialConnectionAccount> accounts;
  final String? selectedId;

  /// Null disables the control.
  final ValueChanged<String>? onChanged;

  Future<void> _open(BuildContext context) async {
    final onChanged = this.onChanged;
    if (onChanged == null) return;
    final chosen = await showSocialAccountChoiceSheet(
      context: context,
      platform: platform,
      accounts: accounts,
      selectedId: selectedId,
      title: uploaderText(context, 'โพสต์ลงบัญชีไหน', 'Post to which account'),
      subtitle: uploaderText(context, 'โพสต์หนึ่งลงได้ช่องทางละ 1 บัญชี',
          'Each post goes to one account per channel.'),
      keyPrefix: 'uploader-account-choice-${platform.apiValue}',
    );
    if (chosen != null) onChanged(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final selected = accounts
        .where((account) => account.connectionId == selectedId)
        .firstOrNull;
    final name = selected == null ? '' : socialAccountLabel(context, selected);
    final label =
        uploaderText(context, 'โพสต์ลงบัญชีไหน', 'Post to which account');
    return SizedBox(
      width: double.infinity,
      child: PostDeePressFeedback(
        child: OutlinedButton(
          key: ValueKey('uploader-platform-account-picker-${platform.apiValue}'),
          onPressed: onChanged == null ? null : () => _open(context),
          style: OutlinedButton.styleFrom(
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spaceMd, vertical: AppTheme.spaceSm),
          ),
          child: Semantics(
            label: '$label $name',
            excludeSemantics: true,
            child: Row(children: [
              const Icon(Icons.account_circle_outlined, size: 18),
              const SizedBox(width: AppTheme.spaceSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: TextStyle(
                            fontSize: AppTheme.fontMicro,
                            color: AppTheme.textSecondary)),
                    Text(name,
                        key: ValueKey(
                            'uploader-platform-account-picker-name-${platform.apiValue}'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: AppTheme.fontCaption,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary)),
                  ],
                ),
              ),
              const Icon(Icons.expand_more_rounded, size: 20),
            ]),
          ),
        ),
      ),
    );
  }
}
