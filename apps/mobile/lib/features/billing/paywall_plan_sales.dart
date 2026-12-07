import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';

/// Whether the paywall card [planId] (lowercase: `starter`, `pro`,
/// `business`) takes new members for this member now. Unknown plans, an
/// unloaded subscription and older servers mean open; the server checks
/// again before any payment.
bool paywallPlanSaleOpen(SubscriptionStatusResult? subscription, String planId) =>
    subscription?.planSales.isOpen(planId) ?? true;

/// The server sells Business but not to this member now (paused or full):
/// the paywall still lists Business, with [PlanSalesClosedLabel].
bool paywallShowsPausedBusiness(SubscriptionStatusResult? subscription) =>
    subscription != null &&
    subscription.businessPlanOffered &&
    !subscription.planSales.isOpen(PlanSalesProduct.business);

/// "เต็มชั่วคราว", in place of a plan's subscribe button.
String planSalesFullLabel(BuildContext context) =>
    postDeeText(context, 'เต็มชั่วคราว', 'Full for now');

/// The line under [planSalesFullLabel].
String planSalesFullNote(BuildContext context) => postDeeText(context,
    'ยังไม่รับสมาชิกใหม่ในแพ็กเกจนี้', 'Not taking new members on this plan yet');

/// In place of the extra accounts buy button while their sales are paused.
String extraAccountSetsPausedLabel(BuildContext context) => postDeeText(
    context, 'ปิดรับซื้อบัญชีเพิ่มชั่วคราว', 'Extra accounts paused for now');

/// Said when extra accounts were paused between opening the sheet and
/// tapping buy.
String extraAccountSetsPausedMessage(BuildContext context) => postDeeText(
    context,
    'ตอนนี้ปิดรับซื้อบัญชีเพิ่มชั่วคราว ยังไม่ได้ตัดเงิน',
    'Extra accounts are paused for now. You have not been charged.');

/// A product that is not taking new members: a disabled button that names
/// the state where the buy button would be, and an optional quiet [note]
/// under it. Paused and full look the same.
class PlanSalesClosedLabel extends StatelessWidget {
  const PlanSalesClosedLabel({
    super.key,
    required this.label,
    this.note,
    this.buttonKey,
    this.noteKey,
    this.textStyle,
  });

  final String label;
  final String? note;
  final Key? buttonKey;
  final Key? noteKey;

  /// The label style of the buttons it stands beside, when they set one.
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final note = this.note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: PostDeePressFeedback(
            child: FilledButton(
              key: buttonKey,
              onPressed: null,
              style: textStyle == null
                  ? null
                  : FilledButton.styleFrom(textStyle: textStyle),
              child: PostDeeOneLine(child: Text(label)),
            ),
          ),
        ),
        if (note != null) ...[
          const SizedBox(height: AppTheme.spaceXs),
          PostDeeBalancedWrap(child: Text(
            keepWordsTogether(note),
            key: noteKey,
            textAlign: TextAlign.center,
            style: AppTheme.captionText.copyWith(color: AppTheme.textSecondary),
          )),
        ],
      ],
    );
  }
}
