part of '../postdee_api_client.dart';

/// The products whose new sales an owner can pause or cap (2026-12-04): the
/// three paid plans and extra account sets. Purchase readiness names one of
/// them in `plan`.
abstract final class PlanSalesProduct {
  static const starter = 'STARTER';
  static const pro = 'PRO';
  static const business = 'BUSINESS';
  static const extraAccountSets = 'EXTRA_ACCOUNT_SETS';
  static const all = [starter, pro, business, extraAccountSets];
}

/// Why a product does not take new sales for this member now.
enum PlanSaleClosedReason {
  /// An owner paused new sales.
  closed,

  /// The plan reached the number of paying members an owner set.
  full,
}

/// `subscription.planSales`: whether each product takes new sales for this
/// member. A missing field, a missing product or an entry that is not
/// exactly `open: false` reads as open, so an older server never closes
/// anything; the server checks again before any payment starts.
class PlanSales {
  const PlanSales._(this._closed);

  /// Every product open, as from a server without plan sales limits.
  static const allOpen = PlanSales._({});

  final Map<String, PlanSaleClosedReason> _closed;

  /// Whether [product] (a [PlanSalesProduct] value, any letter case) takes
  /// new sales for this member.
  bool isOpen(String product) => !_closed.containsKey(product.toUpperCase());

  /// Why [product] is not open, or null while it is.
  PlanSaleClosedReason? closedReason(String product) =>
      _closed[product.toUpperCase()];

  static PlanSales read(Object? raw) {
    if (raw is! Map) return allOpen;
    final closed = <String, PlanSaleClosedReason>{};
    for (final product in PlanSalesProduct.all) {
      final entry = raw[product];
      if (entry is! Map || entry['open'] != false) continue;
      closed[product] = entry['reason'] == 'FULL'
          ? PlanSaleClosedReason.full
          : PlanSaleClosedReason.closed;
    }
    return closed.isEmpty ? allOpen : PlanSales._(Map.unmodifiable(closed));
  }
}

/// Purchase readiness refused a product that is paused or full
/// (`409 PLAN_SALES_CLOSED` / `PLAN_SALES_FULL`). Nothing was charged: the
/// store's payment never started.
class PlanSalesClosedException extends ApiException {
  const PlanSalesClosedException(
    super.message, {
    required this.reason,
    this.plan,
    super.statusCode = HttpStatus.conflict,
    super.code,
  });

  final PlanSaleClosedReason reason;

  /// The product the readiness call asked for, when known.
  final String? plan;

  static const closedCode = 'PLAN_SALES_CLOSED';
  static const fullCode = 'PLAN_SALES_FULL';

  /// [error] as a plan sales refusal, or null for any other error.
  static PlanSalesClosedException? from(ApiException error, {String? plan}) {
    if (error is PlanSalesClosedException) return error;
    final reason = switch (error.code) {
      closedCode => PlanSaleClosedReason.closed,
      fullCode => PlanSaleClosedReason.full,
      _ => null,
    };
    if (reason == null) return null;
    return PlanSalesClosedException(error.message,
        reason: reason,
        plan: plan,
        statusCode: error.statusCode,
        code: error.code);
  }
}

/// The `POST /billing/purchase-readiness` body. Naming [plan] also sends
/// `salesProtocol: 1`, which asks the server to refuse a paused or full
/// product with `PLAN_SALES_CLOSED` / `PLAN_SALES_FULL`. Without a plan the
/// body stays the one older builds send.
Map<String, Object?> purchaseReadinessBody(String? plan) {
  assert(plan == null || PlanSalesProduct.all.contains(plan));
  return {
    'purchaseConfirmationProtocol': 2,
    if (plan != null) ...{'plan': plan, 'salesProtocol': 1},
  };
}

extension _PurchaseReadiness on PostDeeApiClient {
  Future<Map<String, Object?>> _postPurchaseReadiness(String? plan) async {
    try {
      return await _postJson(
          '/billing/purchase-readiness', purchaseReadinessBody(plan));
    } on ApiException catch (error) {
      final closed = PlanSalesClosedException.from(error, plan: plan);
      if (closed != null) throw closed;
      rethrow;
    }
  }
}
