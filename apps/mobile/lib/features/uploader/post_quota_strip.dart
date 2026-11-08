import 'package:flutter/material.dart';

import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import 'uploader_localizations.dart';

class PostQuotaStrip extends StatelessWidget {
  const PostQuotaStrip({
    super.key = const ValueKey('uploader-post-quota-strip'),
    required this.subscription,
  });

  final SubscriptionStatusResult subscription;

  String get _planLabel => switch (subscription.plan.toUpperCase()) {
        'STARTER' => 'Starter',
        'PRO' => 'Pro',
        'BUSINESS' => 'Business',
        'BASIC' => 'Basic',
        _ => subscription.plan,
      };

  @override
  Widget build(BuildContext context) {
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
    final secondaryStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: AppTheme.textSecondary,
          fontSize: AppTheme.fontMicro,
          fontWeight: FontWeight.w500,
        );
    final remainingFraction =
        limit > 0 ? (remaining / limit).clamp(0.0, 1.0) : 0.0;
    final canSpendAddon = subscription.isPaid;
    // Until the phone is verified the API reports "0 left, 0 used", which
    // reads as a broken quota. Explain the free allowance instead, and hide
    // the numbers while they say nothing.
    final phoneGate = subscription.requiresPhoneVerification;
    final hideNumbers = phoneGate && remaining == 0 && used == 0;
    final phoneGateText = Text(
        uploaderText(
            context,
            'ยืนยันเบอร์โทรเพื่อรับโพสต์ฟรี $limit หน่วยต่อเดือน',
            'Verify your phone to get $limit free post ${limit == 1 ? 'unit' : 'units'} per month'),
        key: const ValueKey('uploader-post-quota-phone-gate'),
        style: hideNumbers
            ? secondaryStyle?.copyWith(
                color: AppTheme.textPrimary,
                fontSize: AppTheme.fontLabel,
                fontWeight: FontWeight.w600,
              )
            : secondaryStyle);
    final unitHint = Text(
        uploaderText(context, '1 หน่วย = โพสต์ 1 ช่องทาง',
            '1 unit = 1 post to 1 channel'),
        key: const ValueKey('uploader-post-quota-unit-hint'),
        style: secondaryStyle);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.glass,
        border: Border.all(
          color: Color.lerp(AppTheme.border, AppTheme.accentCyanInk, 0.3)!,
          width: 1.2,
        ),
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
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
                  child: UploaderText(
                    'โพสต์คงเหลือ',
                    style: secondaryStyle?.copyWith(
                      fontSize: AppTheme.fontCaption,
                      color: AppTheme.accentCyanInk,
                      fontWeight: FontWeight.w600,
                    ),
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
                    child: Text(
                      _planLabel,
                      style: secondaryStyle?.copyWith(
                        color: AppTheme.accentCyanInk,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            if (hideNumbers) ...[
              phoneGateText,
              const SizedBox(height: 2),
              unitHint,
            ] else ...[
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppTheme.spaceMd,
                runSpacing: 2,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '$remaining',
                          style: secondaryStyle?.copyWith(
                            color: AppTheme.textPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        TextSpan(
                            text: uploaderText(context, ' / $limit หน่วย',
                                ' / $limit ${limit == 1 ? 'unit' : 'units'}')),
                      ],
                    ),
                    style: secondaryStyle,
                  ),
                  Text(
                      uploaderText(context, 'ใช้ไป $used หน่วย',
                          '$used ${used == 1 ? 'unit' : 'units'} used'),
                      style: secondaryStyle),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                child: LinearProgressIndicator(
                  key: const ValueKey('uploader-post-quota-progress'),
                  value: remainingFraction,
                  minHeight: 3,
                  backgroundColor:
                      Color.lerp(AppTheme.border, AppTheme.accentCyanInk, 0.18),
                  color: AppTheme.accentCyanInk,
                  semanticsLabel: uploaderText(
                      context,
                      'โพสต์เหลือ $remaining จาก $limit หน่วย',
                      '$remaining of $limit post ${limit == 1 ? 'unit' : 'units'} remaining'),
                ),
              ),
              if (canSpendAddon && subscription.addonPostUnits > 0) ...[
                const SizedBox(height: 4),
                Text(
                    uploaderText(
                        context,
                        '+ เครดิตเติม ${subscription.addonPostUnits} หน่วย',
                        '+ ${subscription.addonPostUnits} add-on ${subscription.addonPostUnits == 1 ? 'unit' : 'units'}'),
                    style: secondaryStyle),
              ],
              if (phoneGate) ...[
                const SizedBox(height: 4),
                phoneGateText,
              ],
              const SizedBox(height: 2),
              unitHint,
            ],
          ],
        ),
      ),
    );
  }
}
