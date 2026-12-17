import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import 'social_platform.dart';
import 'social_platform_logo.dart';

/// [keepWordsTogether] plus "ส่วนตัว" (personal), which the line breaker
/// split as "ส่วน|ตัว" in "โปรไฟล์ส่วนตัวหรือกลุ่ม" at 320 dp with 2.0x text
/// (2026-12-16). Kept to these sheets: adding it to [postDeeThaiCompounds]
/// would change the drawn text of every screen that says it.
String keepAccountTypeWords(String text) => keepWordsTogether(text)
    .replaceAll('ส่วนตัว', 'ส่วน$postDeeWordJoinerตัว')
    .replaceAll(
        'เข้าสู่ระบบ', 'เข้า$postDeeWordJoinerสู่$postDeeWordJoinerระบบ');

/// One kind of account in the account type sheet
/// (`connect_account_type_sheet.dart`): a row with its name, who it is for,
/// what stops it from posting ([problem], in the warning colour) and, while
/// the sheet shows details, what it does. A kind the account set already
/// has ([added], 2026-12-18) says so with its account and cannot be chosen.
class ConnectAccountTypeKind {
  const ConnectAccountTypeKind({
    this.key,
    required this.title,
    required this.subtitle,
    this.problem,
    this.details = const [],
    this.logo,
    this.locked = false,
    this.added = false,
    this.addedLabel,
    required this.onTap,
  });

  /// The row's key, for tests.
  final Key? key;
  final String title;
  final String subtitle;
  final String? problem;
  final List<String> details;

  /// A platform logo before the row's text, for a way in through another
  /// platform.
  final SocialPlatform? logo;

  /// The member's plan does not include this kind: a lock replaces the
  /// chevron, and [onTap] opens the plans.
  final bool locked;

  /// The account set already has this kind (one of each kind per set): a
  /// check replaces the chevron, [addedLabel] replaces [problem], and the
  /// row does nothing when tapped.
  final bool added;

  /// What an [added] row says, for example "เพิ่มแล้ว · @shop".
  final String? addedLabel;
  final VoidCallback onTap;
}

/// A group of [kinds] in one flat card, with a hairline between rows.
class ConnectAccountTypeCard extends StatelessWidget {
  const ConnectAccountTypeCard({
    super.key,
    required this.kinds,
    required this.expanded,
  });

  final List<ConnectAccountTypeKind> kinds;

  /// Whether each row shows its details.
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppTheme.radiusLg);
    return ClipRRect(
      borderRadius: radius,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.glass,
          border: Border.all(color: AppTheme.border),
          borderRadius: radius,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < kinds.length; index++) ...[
              if (index > 0) Divider(height: 1, color: AppTheme.border),
              _KindRow(
                  key: kinds[index].key,
                  kind: kinds[index],
                  expanded: expanded),
            ],
          ],
        ),
      ),
    );
  }
}

class _KindRow extends StatelessWidget {
  const _KindRow({super.key, required this.kind, required this.expanded});

  final ConnectAccountTypeKind kind;
  final bool expanded;

  Widget _wrapped(String text, TextStyle style) => PostDeeBalancedWrap(
        child: Text(keepAccountTypeWords(text), style: style),
      );

  @override
  Widget build(BuildContext context) {
    final logo = kind.logo;
    final added = kind.added;
    final problem = added ? null : kind.problem;
    final addedLabel = added ? kind.addedLabel : null;
    return PostDeePressFeedback(
      enabled: !added,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: added ? null : kind.onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (logo != null) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: ExcludeSemantics(
                          child: SocialPlatformLogo(platform: logo, size: 28)),
                    ),
                    const SizedBox(width: AppTheme.spaceMd),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _wrapped(kind.title, AppTheme.bodyStrong),
                        const SizedBox(height: 2),
                        _wrapped(kind.subtitle, AppTheme.labelText),
                        if (problem != null) ...[
                          const SizedBox(height: 2),
                          _wrapped(problem,
                              AppTheme.labelText.copyWith(color: AppTheme.warning)),
                        ],
                        if (addedLabel != null) ...[
                          const SizedBox(height: 2),
                          _wrapped(
                              addedLabel,
                              AppTheme.labelText.copyWith(
                                  color: AppTheme.accentCyanInk,
                                  fontWeight: FontWeight.w600)),
                        ],
                        if (expanded && kind.details.isNotEmpty) ...[
                          const SizedBox(height: AppTheme.spaceSm),
                          for (final detail in kind.details)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: _wrapped(
                                  detail,
                                  AppTheme.labelText
                                      .copyWith(color: AppTheme.textPrimary)),
                            ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: AppTheme.spaceSm),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: added
                        ? Icon(Icons.check_circle_rounded,
                            color: AppTheme.accentCyanInk)
                        : Icon(
                            kind.locked
                                ? Icons.lock_outline_rounded
                                : Icons.chevron_right,
                            color: AppTheme.textSecondary),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
