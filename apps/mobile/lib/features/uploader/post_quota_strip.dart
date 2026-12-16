import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../billing/free_welcome_copy.dart';
import '../reminders/reminder_status.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_rolling_count.dart';
import 'uploader_localizations.dart';

class PostQuotaStrip extends StatelessWidget {
  const PostQuotaStrip({
    super.key = const ValueKey('uploader-post-quota-strip'),
    required this.subscription,
    this.reminderChannelsOnly = false,
  });

  final SubscriptionStatusResult subscription;

  /// Every chosen channel is a reminder channel. On Pro and Business such a
  /// post uses no post credit (reminder channels, 2026-12-16), so the
  /// per-channel cost line says so instead.
  final bool reminderChannelsOnly;

  String get _planLabel => switch (subscription.plan.toUpperCase()) {
        'STARTER' => 'Starter',
        'PRO' => 'Pro',
        'BUSINESS' => 'Business',
        'BASIC' => 'Basic',
        _ => subscription.plan,
      };

  Widget _planBadge(TextStyle? secondaryStyle) => DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.mint,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: PostDeeBalancedWrap(child: Text(
            _planLabel,
            style: secondaryStyle?.copyWith(
              color: AppTheme.accentCyanInk,
              fontWeight: FontWeight.w500,
            ),
          )),
        ),
      );

  Widget _card(Widget child) => DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.glass,
          border: Border.all(color: AppTheme.border),
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: child,
        ),
      );

  /// Basic's one-time welcome credits (2026-12-07): the offer before the
  /// phone is verified, the posts left with their end date, or why posting
  /// stopped. Never a monthly allowance.
  Widget _welcomeCard(
      BuildContext context, FreeWelcome welcome, TextStyle? secondaryStyle) {
    final languageCode = postDeeLanguageCode(context);
    final primaryStyle = secondaryStyle?.copyWith(
      color: AppTheme.textPrimary,
      fontSize: AppTheme.fontLabel,
      fontWeight: FontWeight.w600,
    );
    final hasLeft = welcome.isActive && welcome.remainingPostUnits > 0;
    final main = hasLeft
        ? PostDeeRollingCount(
            value: welcome.remainingPostUnits,
            text: (n) =>
                freeWelcomePostsLeftText(languageCode, n, welcome.expiresAt),
            textKey: const ValueKey('uploader-post-quota-total'),
            style: primaryStyle)
        : PostDeeBalancedWrap(
            child: Text(freeWelcomeSummaryText(languageCode, welcome),
                key: welcome.status == FreeWelcomeStatus.phoneRequired
                    ? const ValueKey('uploader-post-quota-phone-gate')
                    : const ValueKey('uploader-post-quota-free-welcome-ended'),
                style: primaryStyle));
    return _card(Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppTheme.spaceXs,
            runSpacing: 2,
            children: [
              main,
              if (hasLeft)
                Text(
                    uploaderText(context, '· ช่องทางละ 1 เครดิต',
                        '· 1 credit per channel'),
                    key: const ValueKey('uploader-post-quota-unit-hint'),
                    style: secondaryStyle),
            ],
          ),
        ),
        const SizedBox(width: AppTheme.spaceSm),
        _planBadge(secondaryStyle),
      ],
    ));
  }

  @override
  Widget build(BuildContext context) {
    final secondaryStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: AppTheme.textSecondary,
          fontSize: AppTheme.fontMicro,
          fontWeight: FontWeight.w500,
        );
    if (subscription.unlimitedPosts) {
      // Business has no monthly post limit: no count, no per-channel cost.
      return _card(Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: PostDeeBalancedWrap(child: Text(
              uploaderText(context, 'โพสต์ไม่จำกัด', 'Unlimited posts'),
              key: const ValueKey('uploader-post-quota-total'),
              style: secondaryStyle?.copyWith(
                color: AppTheme.textPrimary,
                fontSize: AppTheme.fontLabel,
                fontWeight: FontWeight.w600,
              ),
            )),
          ),
          const SizedBox(width: AppTheme.spaceSm),
          _planBadge(secondaryStyle),
        ],
      ));
    }
    final welcome = subscription.basicFreeWelcome;
    if (welcome != null) {
      return _welcomeCard(context, welcome, secondaryStyle);
    }
    final limit = subscription.monthlyPostLimit;
    final used = subscription.usedPostsThisMonth;
    final remaining = subscription.remainingPostsThisMonth;
    if (limit == null ||
        used == null ||
        remaining == null ||
        limit < 0 ||
        used < 0 ||
        remaining < 0 ||
        remaining > limit) {
      return const SizedBox.shrink();
    }
    // One number the seller can act on, computed exactly like the pre-post
    // credit check: the server total, else this month's quota plus purchased
    // credits a paid plan can spend. Account shows the split.
    final available = subscription.availablePostUnits ??
        remaining + (subscription.isPaid ? subscription.addonPostUnits : 0);
    // Until the phone is verified the API reports "0 left, 0 used", which
    // reads as a broken quota. Explain the free allowance instead, and hide
    // the numbers while they say nothing.
    final phoneGate = subscription.requiresPhoneVerification;
    final hideNumbers = phoneGate && remaining == 0 && used == 0;
    final phoneGateText = Text(
        uploaderText(
            context,
            'ยืนยันเบอร์โทรเพื่อรับโพสต์ฟรี $limit เครดิตต่อเดือน',
            'Verify your phone to get $limit free post ${limit == 1 ? 'credit' : 'credits'} per month'),
        key: const ValueKey('uploader-post-quota-phone-gate'),
        style: hideNumbers
            ? secondaryStyle?.copyWith(
                color: AppTheme.textPrimary,
                fontSize: AppTheme.fontLabel,
                fontWeight: FontWeight.w600,
              )
            : secondaryStyle);
    final unitHint = reminderChannelsOnly &&
            reminderPostsFreeOnPlan(subscription.plan)
        ? Text(
            uploaderText(context, '· ช่องทางแจ้งเตือนไม่ใช้เครดิต',
                '· Reminder channels use no post credits'),
            key: const ValueKey('uploader-post-quota-reminder-free'),
            style: secondaryStyle)
        : Text(
            uploaderText(
                context, '· ช่องทางละ 1 เครดิต', '· 1 credit per channel'),
            key: const ValueKey('uploader-post-quota-unit-hint'),
            style: secondaryStyle);
    // The total rolls to a new balance while the strip stays on screen.
    final total = PostDeeRollingCount(
        value: available,
        text: (n) => uploaderText(context, 'เหลือ $n เครดิตโพสต์',
            '$n post ${n == 1 ? 'credit' : 'credits'} left'),
        textKey: const ValueKey('uploader-post-quota-total'),
        style: secondaryStyle?.copyWith(
          color: AppTheme.textPrimary,
          fontSize: AppTheme.fontLabel,
          fontWeight: FontWeight.w600,
        ));
    final planBadge = _planBadge(secondaryStyle);

    return _card(Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // One line like Home's plan line; it wraps only on narrow,
        // large-text screens.
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppTheme.spaceXs,
                runSpacing: 2,
                children: [
                  // Until the phone is verified the numbers say nothing,
                  // so the free-allowance prompt takes their place.
                  hideNumbers ? phoneGateText : total,
                  unitHint,
                ],
              ),
            ),
            const SizedBox(width: AppTheme.spaceSm),
            planBadge,
          ],
        ),
        if (phoneGate && !hideNumbers) ...[
          const SizedBox(height: 4),
          phoneGateText,
        ],
      ],
    ));
  }
}
