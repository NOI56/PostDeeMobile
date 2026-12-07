import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';

// The account selector and its "เลือกบัญชี" sheet, shared by Connect channels
// and Create post; exported here so the composer's existing import has it.
export 'account_set_picker.dart';

/// The name a seller sees for an account set: the member's own name, else
/// the localized default "Account N". The member's name is never translated.
String socialAccountSetLabel(BuildContext context, SocialAccountSet set) =>
    set.name ?? socialAccountSetDefaultLabel(context, set.setNumber);

/// The default label of account set [setNumber] ("บัญชี 2" / "Account 2").
String socialAccountSetDefaultLabel(BuildContext context, int setNumber) =>
    postDeeText(context, 'บัญชี $setNumber', 'Account $setNumber');

/// Lists [sets] in the app's sheet style and returns the chosen set number,
/// or null when the sheet is closed.
Future<int?> showSocialAccountSetChoiceSheet({
  required BuildContext context,
  required List<SocialAccountSet> sets,
  required String title,
  String? subtitle,
  int? selectedSetNumber,
  String keyPrefix = 'social-account-set-choice',
}) =>
    showPostDeeSheet<int>(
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
                closeKey: ValueKey('$keyPrefix-close'),
              ),
              for (var index = 0; index < sets.length; index++) ...[
                if (index > 0)
                  Divider(
                      height: 1,
                      indent: AppTheme.spaceLg,
                      endIndent: AppTheme.spaceLg,
                      color: AppTheme.borderSoft),
                _AccountSetChoiceRow(
                  key: ValueKey(
                      '$keyPrefix-option-${sets[index].setNumber}'),
                  label: socialAccountSetLabel(sheetContext, sets[index]),
                  selected: sets[index].setNumber == selectedSetNumber,
                  onTap: () =>
                      Navigator.of(sheetContext).pop(sets[index].setNumber),
                ),
              ],
            ],
          ),
        ),
      ),
    );

class _AccountSetChoiceRow extends StatelessWidget {
  const _AccountSetChoiceRow({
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
                Expanded(child: PostDeeBalancedWrap(child: Text(label, style: AppTheme.bodyStrong))),
                const SizedBox(width: AppTheme.spaceMd),
                Icon(
                  selected
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked_rounded,
                  color: selected ? AppTheme.accentCyanInk : AppTheme.textMuted,
                ),
              ]),
            ),
          ),
        ),
      );
}
