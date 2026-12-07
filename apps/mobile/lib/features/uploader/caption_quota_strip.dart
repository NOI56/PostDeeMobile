import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../billing/free_welcome_copy.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_rolling_count.dart';
import '../shared/postdee_spring_motion.dart';
import 'caption_localizations.dart';

class CaptionQuotaStrip extends StatelessWidget {
  const CaptionQuotaStrip({
    super.key = const ValueKey('uploader-ai-caption-quota-strip'),
    required this.plan,
    required this.quota,
    this.freeWelcome,
  });

  final String plan;
  final RealClipCaptionQuota quota;

  /// A Basic member's welcome credits (`GET /captions/quota`, 2026-12-07+).
  /// While they run the strip shows their end date instead of a monthly
  /// share, and no "Starter and up" hint.
  final FreeWelcome? freeWelcome;

  String get _planLabel => switch (plan.toUpperCase()) {
        'STARTER' => 'Starter',
        'PRO' => 'Pro',
        'BUSINESS' => 'Business',
        'BASIC' => 'Basic',
        _ => plan,
      };

  @override
  Widget build(BuildContext context) {
    final secondaryStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: AppTheme.textSecondary,
          fontSize: AppTheme.fontMicro,
        );
    final remainingFraction = quota.limit > 0
        ? (quota.remainingThisMonth / quota.limit).clamp(0.0, 1.0)
        : 0.0;
    final available = CaptionQuotaResult(
            plan: plan.toUpperCase(), quota: quota, freeWelcome: freeWelcome)
        .availableCount;
    final isBasic = plan.toUpperCase() == 'BASIC';
    final welcomeEnds = isBasic && freeWelcome?.isActive == true
        ? quota.expiresAt ?? freeWelcome?.expiresAt
        : null;
    final welcomeLine = welcomeEnds == null
        ? null
        : freeWelcomeCaptionsUntilText(postDeeLanguageCode(context), welcomeEnds);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.glass,
        border: Border.all(color: AppTheme.border),
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  // The balance rolls to its new value after a caption.
                  child: PostDeeRollingCount(
                    value: available,
                    text: (n) => captionText(context, 'เหลือ $n เครดิต AI',
                        '$n AI ${n == 1 ? 'credit' : 'credits'} left'),
                    textKey:
                        const ValueKey('uploader-ai-caption-quota-headline'),
                    style: secondaryStyle?.copyWith(
                        fontSize: AppTheme.fontHeading,
                        color: AppTheme.textPrimary,
                        fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: AppTheme.spaceSm),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppTheme.mint,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: PostDeeBalancedWrap(child: Text(
                      _planLabel,
                      style: secondaryStyle?.copyWith(
                        color: AppTheme.accentCyanInk,
                        fontWeight: FontWeight.w500,
                      ),
                    )),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppTheme.spaceMd,
              runSpacing: 2,
              children: [
                if (welcomeLine != null)
                  PostDeeBalancedWrap(child: Text(welcomeLine,
                      key: const ValueKey(
                          'uploader-ai-caption-quota-free-welcome'),
                      style: secondaryStyle))
                else
                PostDeeBalancedWrap(child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                          text: captionText(context, 'รายเดือน ', 'Monthly ')),
                      TextSpan(
                        text: '${quota.remainingThisMonth}',
                        style: secondaryStyle?.copyWith(
                          color: AppTheme.textPrimary,
                          fontSize: AppTheme.fontCaption,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      TextSpan(
                          text: captionText(context, ' / ${quota.limit} เครดิต',
                              ' / ${quota.limit} ${quota.limit == 1 ? 'credit' : 'credits'}')),
                    ],
                  ),
                  style: secondaryStyle,
                )),
                PostDeeBalancedWrap(child: Text(
                    captionText(context, 'ใช้ไป ${quota.usedThisMonth} เครดิต',
                        '${quota.usedThisMonth} ${quota.usedThisMonth == 1 ? 'credit' : 'credits'} used'),
                    style: secondaryStyle)),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              // The bar moves with the balance; a screen reader hears only
              // the final share.
              child: PostDeeSpringValue(
                target: remainingFraction,
                spring: PostDeeSprings.soft,
                builder: (context, fraction, _) => LinearProgressIndicator(
                  key: const ValueKey('uploader-ai-caption-quota-progress'),
                  value: fraction.clamp(0.0, 1.0),
                  minHeight: 3,
                  backgroundColor: AppTheme.border,
                  color: AppTheme.accentCyanInk,
                  semanticsLabel: welcomeLine != null
                      ? '${captionText(context, 'เหลือ $available เครดิต AI', '$available AI ${available == 1 ? 'credit' : 'credits'} left')} $welcomeLine'
                      : captionText(
                      context,
                      'เหลือ $available เครดิต AI สำหรับแคปชั่น · รายเดือนเหลือ ${quota.remainingThisMonth} จาก ${quota.limit} เครดิต',
                      '$available AI credits left for captions · Monthly credits remaining: ${quota.remainingThisMonth} of ${quota.limit}'),
                  semanticsValue: '${(remainingFraction * 100).round()}%',
                ),
              ),
            ),
            if ((plan.toUpperCase() == 'STARTER' ||
                    plan.toUpperCase() == 'PRO' ||
                    plan.toUpperCase() == 'BUSINESS') &&
                quota.addonRemaining > 0) ...[
              const SizedBox(height: 4),
              PostDeeBalancedWrap(child: Text(
                  captionText(
                      context,
                      '+ เครดิตซื้อเพิ่ม ${quota.addonRemaining}',
                      '+ ${quota.addonRemaining} purchased ${quota.addonRemaining == 1 ? 'credit' : 'credits'}'),
                  style: secondaryStyle)),
            ],
            if (isBasic && welcomeLine == null) ...[
              const SizedBox(height: 4),
              // Without running welcome credits: the offer or why they
              // ended, else (older servers) the paid plans.
              if (freeWelcome case final welcome?)
                PostDeeBalancedWrap(child: Text(
                    freeWelcomeSummaryText(
                        postDeeLanguageCode(context), welcome),
                    key: const ValueKey(
                        'uploader-ai-caption-quota-access-hint'),
                    style: secondaryStyle))
              else
                CaptionText('AI แคปชั่นใช้ได้ตั้งแต่ Starter ขึ้นไป',
                    key: const ValueKey(
                        'uploader-ai-caption-quota-access-hint'),
                    style: secondaryStyle),
            ],
          ],
        ),
      ),
    );
  }
}
