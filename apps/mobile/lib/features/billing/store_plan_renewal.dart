part of 'store_subscription_service.dart';

/// What happens to a bought plan next, as Account's plan card says it.
enum StorePlanRenewalKind {
  /// Renews by itself on the date.
  renews,

  /// Renewal is off (the member cancelled): the plan ends on the date.
  ends,

  /// A store free trial that turns into the paid plan on the date.
  trialEnds,

  /// The last renewal payment failed. The store keeps the plan until the
  /// date (its grace period) while the member fixes the payment.
  paymentProblem,
}

/// The store's own next date for the plan bought in this phone's store.
///
/// Account showed "Pro · Active" and one day the member was on the free plan
/// with no warning (launch audit 2026-12-08, B7). The server knows neither
/// whether renewal is on nor about a failed payment, so the phone asks its
/// store.
@immutable
class StorePlanRenewal {
  const StorePlanRenewal({
    required this.kind,
    required this.date,
    this.appStore = false,
  });

  final StorePlanRenewalKind kind;

  /// In UTC; show it in the member's local time.
  final DateTime date;

  /// Bought in Apple's App Store; otherwise Google Play.
  final bool appStore;

  @override
  bool operator ==(Object other) =>
      other is StorePlanRenewal &&
      other.kind == kind &&
      other.date == date &&
      other.appStore == appStore;

  @override
  int get hashCode => Object.hash(kind, date, appStore);

  @override
  String toString() => 'StorePlanRenewal($kind, $date, appStore: $appStore)';
}

/// Reads the member's active plan [entitlements] the way Account shows
/// them, or null when none has a date. With more than one, the latest date
/// wins.
StorePlanRenewal? storePlanRenewalOf(
    Iterable<purchases.EntitlementInfo> entitlements) {
  StorePlanRenewal? latest;
  for (final entitlement in entitlements) {
    final date = DateTime.tryParse(entitlement.expirationDate ?? '');
    if (!entitlement.isActive || date == null) continue;
    final kind = !entitlement.willRenew
        ? StorePlanRenewalKind.ends
        : entitlement.billingIssueDetectedAt != null
            ? StorePlanRenewalKind.paymentProblem
            : entitlement.periodType == purchases.PeriodType.trial
                ? StorePlanRenewalKind.trialEnds
                : StorePlanRenewalKind.renews;
    final renewal = StorePlanRenewal(
        kind: kind,
        date: date.toUtc(),
        appStore: entitlement.store == purchases.Store.appStore);
    if (latest == null || renewal.date.isAfter(latest.date)) latest = renewal;
  }
  return latest;
}

/// Account's plan card reads the store's dates through here.
extension StorePlanRenewalLoading on StoreSubscriptionService {
  /// The next date of the plan this member bought in this phone's store, or
  /// null when the store has none (another store, no store billing, a plan
  /// given by PostDee). Throws only like other store calls do.
  Future<StorePlanRenewal?> loadPlanRenewal() async {
    _ensureSessionActive();
    final gateway = _revenueCatGateway;
    if (gateway is! PurchasesRevenueCatBillingGateway) return null;
    final binding = _sessionStore.captureSession();
    final renewal = await gateway._loadPlanRenewal();
    _ensureSessionActive();
    binding.ensureCurrent();
    return renewal;
  }
}

extension on PurchasesRevenueCatBillingGateway {
  /// The member's own active plan entitlements in this phone's store, read
  /// fresh. Extra account sets and shared (family) purchases are left out.
  Future<StorePlanRenewal?> _loadPlanRenewal() =>
      _runWithSession((binding, userId) async {
        final sdk = _sdk;
        final store = PurchasesRevenueCatBillingGateway._currentSubscriptionStore;
        if (sdk is! RevenueCatBusinessPurchasesSdk || store == null) {
          return null;
        }
        await _ensureConfigured(binding, userId);
        binding.ensureCurrent();
        final customer = await _mapStoreErrors(binding,
            (sdk as RevenueCatBusinessPurchasesSdk).loadCustomerInfoForBusinessPurchase);
        return storePlanRenewalOf([
          for (final entry in customer.entitlements.active.entries)
            if (!_isExtraAccountSetsEntitlement(entry.key, entry.value) &&
                _isInCurrentStore(entry.value.store, store) &&
                _isOwnPurchase(entry.value))
              entry.value,
        ]);
      });
}
