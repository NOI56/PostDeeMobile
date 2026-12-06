import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';

/// The channels step's rows for platforms the member's plan does not
/// include (`planLocked`, 2026-12-01+): each shows a lock and "ใช้ได้เมื่อ
/// สมัครแพ็กเกจ" instead of a checkbox, and a tap opens the plans. Nothing
/// shows while the server marks no platform.
class UploaderPlanLockedChannels extends StatelessWidget {
  const UploaderPlanLockedChannels({
    super.key,
    required this.platforms,
    required this.onOpenPlans,
  });

  /// The locked platforms, in the app's channel order.
  final List<SocialPlatform> platforms;

  /// Opens the plans; null while the form is busy.
  final VoidCallback? onOpenPlans;

  @override
  Widget build(BuildContext context) {
    if (platforms.isEmpty) return const SizedBox.shrink();
    return Container(
      key: const ValueKey('uploader-plan-locked-channels'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          for (final (index, platform) in platforms.indexed) ...[
            if (index > 0) Divider(height: 1, color: AppTheme.borderSoft),
            _LockedRow(platform: platform, onTap: onOpenPlans),
          ],
        ],
      ),
    );
  }
}

class _LockedRow extends StatelessWidget {
  const _LockedRow({required this.platform, required this.onTap});

  final SocialPlatform platform;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final note = postDeeText(
        context, 'ใช้ได้เมื่อสมัครแพ็กเกจ', 'Available with a paid plan');
    final plans = postDeeText(context, 'ดูแพ็กเกจ', 'See plans');
    return Semantics(
      button: true,
      label: '${platform.label} $note',
      excludeSemantics: true,
      child: PostDeePressFeedback(
        child: InkWell(
          key: ValueKey('uploader-platform-locked-row-${platform.apiValue}'),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
              child: Row(
                children: [
                  Opacity(
                    opacity: 0.55,
                    child: SocialPlatformLogo(platform: platform, size: 30),
                  ),
                  const SizedBox(width: AppTheme.spaceMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PostDeeBalancedWrap(child: Text(platform.label,
                            style: AppTheme.bodyStrong
                                .copyWith(color: AppTheme.textSecondary))),
                        const SizedBox(height: 2),
                        PostDeeBalancedWrap(child: Text(
                          keepWordsTogether(note),
                          key: ValueKey(
                              'uploader-platform-locked-note-${platform.apiValue}'),
                          style: AppTheme.captionText,
                        )),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppTheme.spaceSm),
                  Icon(Icons.lock_outline_rounded,
                      size: 18, color: AppTheme.textSecondary),
                  const SizedBox(width: AppTheme.spaceXs),
                  PostDeeBalancedWrap(child: Text(plans,
                      style: AppTheme.labelText.copyWith(
                          color: AppTheme.accentCyanInk,
                          fontWeight: FontWeight.w600))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
