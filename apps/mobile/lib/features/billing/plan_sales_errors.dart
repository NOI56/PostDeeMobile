import '../../core/network/postdee_api_client.dart';
import 'store_subscription_service.dart' show StoreSubscriptionException;

/// What the paywall says when a plan stopped taking new members between
/// opening the page and tapping its button. The paywall translates it.
const planSalesClosedMessage =
    'แพ็กเกจนี้เต็มชั่วคราว ยังไม่ได้ตัดเงิน ลองแพ็กเกจอื่นหรือกลับมาใหม่ภายหลัง';

/// The plan the member chose is paused or full for new members, so no
/// payment was started. The paywall shows [planSalesClosedMessage] and reads
/// the plans again.
class StorePlanSalesClosedException extends StoreSubscriptionException {
  const StorePlanSalesClosedException({this.plan, this.reason})
      : super(planSalesClosedMessage);

  /// The plan code that was refused (for example `PRO`), when known.
  final String? plan;
  final PlanSaleClosedReason? reason;
}

/// Throws [StorePlanSalesClosedException] when purchase readiness refused
/// [plan] because its sales are paused or full; returns otherwise.
void throwIfPlanSalesRefused(ApiException error, String? plan) {
  final closed = PlanSalesClosedException.from(error, plan: plan);
  if (closed != null) {
    throw StorePlanSalesClosedException(
        plan: closed.plan ?? plan, reason: closed.reason);
  }
}

/// Throws [StorePlanSalesClosedException] when the server still sells
/// Business but not to this member now (paused or full); returns otherwise,
/// leaving the other "Business is unavailable" answers to the caller.
void throwIfBusinessSalesPaused(SubscriptionStatusResult subscription) {
  final reason =
      subscription.planSales.closedReason(PlanSalesProduct.business);
  if (subscription.businessPlanOffered && reason != null) {
    throw StorePlanSalesClosedException(
        plan: PlanSalesProduct.business, reason: reason);
  }
}
