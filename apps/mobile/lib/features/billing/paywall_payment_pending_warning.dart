import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../shared/postdee_line_breaks.dart';

/// Asks before a plan purchase while an earlier pay-later purchase of this
/// account may still be paid (outside review 2026-12-10, owner: warn, never
/// block). Play sells each plan as its own subscription, so paying both
/// would run two plans at once. Returns whether the member chose to buy.
Future<bool> confirmPurchaseWhilePaymentPending(
  BuildContext context, {
  required String pendingPlanName,
}) async {
  final answer = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    builder: (dialogContext) => AlertDialog(
      key: const ValueKey('paywall-payment-pending-warning'),
      title: PostDeeBalancedWrap(
          child: Text(postDeeText(dialogContext, 'มีแพ็กเกจที่รอชำระเงินอยู่',
              'A plan is waiting for payment'))),
      content: PostDeeBalancedWrap(
          child: Text(postDeeText(
              dialogContext,
              'แพ็กเกจ $pendingPlanName ที่เลือกจ่ายทีหลังยังรอชำระเงินอยู่ ถ้าซื้อตอนนี้แล้วไปจ่ายรายการแรกภายหลังด้วย อาจถูกเก็บเงินซ้ำ',
              'Your $pendingPlanName plan is still waiting for a pay-later payment. If you buy now and also pay the first one later, you may be charged twice.'))),
      actions: [
        TextButton(
          key: const ValueKey('paywall-payment-pending-cancel'),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(postDeeText(dialogContext, 'ยกเลิก', 'Cancel')),
        ),
        TextButton(
          key: const ValueKey('paywall-payment-pending-buy'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(postDeeText(dialogContext, 'ซื้อเลย', 'Buy anyway')),
        ),
      ],
    ),
  );
  return answer == true;
}
