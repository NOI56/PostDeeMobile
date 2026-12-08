part of 'profile_screen.dart';

/// The plan card's line about the plan's next date (launch audit
/// 2026-12-08, B7): when it renews, when it ends after renewal was turned
/// off, when a store trial ends, or a failed payment with the date the plan
/// stays until and a way to the store to fix it. The date is the member's
/// local date.
class _ProfilePlanRenewalLine extends StatelessWidget {
  const _ProfilePlanRenewalLine({required this.renewal, this.onFixPayment});

  final StorePlanRenewal renewal;

  /// Opens the store's subscription page; without it the line only says
  /// where to fix the payment.
  final Future<void> Function()? onFixPayment;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final thaiDate = postDeeDate(renewal.date, languageCode: 'th', now: now);
    final date = postDeeDate(renewal.date,
        languageCode: postDeeLanguageCode(context), now: now);
    final store = renewal.appStore ? 'App Store' : 'Google Play';
    final problem = renewal.kind == StorePlanRenewalKind.paymentProblem;
    final line = switch (renewal.kind) {
      StorePlanRenewalKind.renews =>
        _profileText(context, 'ต่ออายุอัตโนมัติ $thaiDate', 'Renews on $date'),
      StorePlanRenewalKind.ends => _profileText(
          context,
          'ยกเลิกการต่ออายุแล้ว ใช้ได้ถึง $thaiDate',
          'Renewal is off. Your plan ends on $date'),
      StorePlanRenewalKind.trialEnds =>
        _profileText(context, 'ทดลองใช้ถึง $thaiDate', 'Trial ends on $date'),
      StorePlanRenewalKind.paymentProblem => _profileText(
          context,
          'ชำระเงินไม่สำเร็จ แพ็กเกจใช้ได้ถึง $thaiDate',
          'Payment failed. Your plan stays until $date'),
    };
    final text = PostDeeBalancedWrap(
      child: Text(
        keepWordsTogether(line),
        key: const ValueKey('profile-plan-renewal'),
        style: TextStyle(
          fontSize: AppTheme.fontCaption,
          fontWeight: problem ? FontWeight.w600 : FontWeight.w400,
          color: problem ? AppTheme.warning : AppTheme.textSecondary,
        ),
      ),
    );
    final fix = onFixPayment;
    if (!problem) return text;
    final fixLabel = _profileText(context, 'แก้ไขการชำระเงินใน $store',
        'Update your payment in $store');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        text,
        if (fix == null)
          PostDeeBalancedWrap(
            child: Text(fixLabel,
                style: TextStyle(
                    fontSize: AppTheme.fontCaption,
                    color: AppTheme.textSecondary)),
          )
        else
          PostDeePressFeedback(
            child: TextButton(
              key: const ValueKey('profile-plan-fix-payment'),
              onPressed: () => fix(),
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.accentCyanInk,
                padding: EdgeInsets.zero,
                textStyle: AppTheme.uiFont(
                    fontSize: AppTheme.fontCaption,
                    fontWeight: FontWeight.w600),
              ),
              child: PostDeeBalancedWrap(child: Text(fixLabel)),
            ),
          ),
      ],
    );
  }
}
