import 'package:postdee_mobile/core/config/app_config.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:purchases_flutter/purchases_flutter.dart' as purchases;

/// One active entitlement in a fake RevenueCat customer.
class FakeEntitlement {
  const FakeEntitlement(
    this.entitlementId,
    this.productId, {
    this.store = purchases.Store.playStore,
    this.ownership = purchases.OwnershipType.purchased,
    this.basePlan,
    this.willRenew = true,
  });

  final String entitlementId;
  final String productId;
  final purchases.Store store;
  final purchases.OwnershipType ownership;
  final String? basePlan;
  final bool willRenew;
}

/// A plan entitlement as the plans use it.
FakeEntitlement planEntitlement(String productId,
        {purchases.Store store = purchases.Store.playStore,
        purchases.OwnershipType ownership = purchases.OwnershipType.purchased,
        String? basePlan}) =>
    FakeEntitlement('plan', productId,
        store: store, ownership: ownership, basePlan: basePlan);

/// The extra account sets entitlement on [productId].
FakeEntitlement extraSetsEntitlement(String productId,
        {purchases.Store store = purchases.Store.playStore,
        purchases.OwnershipType ownership = purchases.OwnershipType.purchased,
        String? basePlan}) =>
    FakeEntitlement(AppConfig.extraAccountSetsEntitlementId, productId,
        store: store, ownership: ownership, basePlan: basePlan);

/// A RevenueCat customer with [entitlements] active and [subscriptions] as
/// its active subscription ids (defaults to each entitlement's product, with
/// its base plan when given).
purchases.CustomerInfo fakeCustomer(
  String owner, {
  List<FakeEntitlement> entitlements = const [],
  List<String>? subscriptions,
}) {
  final infos = {
    for (final entitlement in entitlements)
      entitlement.entitlementId: purchases.EntitlementInfo(
          entitlement.entitlementId,
          true,
          entitlement.willRenew,
          '2026-11-01T00:00:00Z',
          '2026-11-01T00:00:00Z',
          entitlement.productId,
          true,
          store: entitlement.store,
          ownershipType: entitlement.ownership,
          productPlanIdentifier: entitlement.basePlan,
          expirationDate: '2099-01-01T00:00:00Z'),
  };
  final active = subscriptions ??
      [
        for (final entitlement in entitlements)
          entitlement.basePlan == null
              ? entitlement.productId
              : '${entitlement.productId}:${entitlement.basePlan}',
      ];
  return purchases.CustomerInfo(
      purchases.EntitlementInfos(infos, infos),
      const {},
      active,
      active,
      const [],
      '2026-11-01T00:00:00Z',
      owner,
      const {},
      '2026-11-02T00:00:00Z');
}

/// A store product with a store-formatted [price].
purchases.StoreProduct fakeStoreProduct(String id,
        {String price = '฿99', double amount = 99, String? basePlan}) =>
    purchases.StoreProduct(
      basePlan == null ? id : '$id:$basePlan',
      'PostDee',
      'PostDee',
      amount,
      price,
      'THB',
      subscriptionPeriod: 'P1M',
    );

/// The RevenueCat SDK surface the change-capable gateway uses, recorded.
class FakeRevenueCatChangeSdk
    implements RevenueCatPurchasesSdk, RevenueCatBusinessPurchasesSdk {
  FakeRevenueCatChangeSdk(this.owner)
      : customer = fakeCustomer(owner);

  String owner;
  purchases.CustomerInfo customer;
  List<purchases.StoreProduct> products = [];
  final purchasedIdentifiers = <String>[];
  final changes = <purchases.StoreProductChangeInfo?>[];
  final genericPurchases = <String>[];
  var snapshotReads = 0;
  Future<void> Function()? onPurchase;

  @override
  Future<bool> get isConfigured async => true;
  @override
  Future<String> get appUserId async => owner;
  @override
  Future<void> setDebugLogLevel() async {}
  @override
  Future<void> configure(String key, String userId) async {
    owner = userId;
  }

  @override
  Future<void> logIn(String userId) async {
    owner = userId;
  }

  @override
  Future<bool> canMakePayments() async => true;

  @override
  Future<List<purchases.StoreProduct>> getProducts(List<String> ids) async =>
      products
          .where((product) =>
              ids.contains(product.identifier) ||
              ids.contains(product.identifier.split(':').first))
          .toList();

  @override
  Future<void> purchase(purchases.StoreProduct product) async {
    genericPurchases.add(product.identifier);
  }

  @override
  Future<void> restorePurchases() async {}

  @override
  Future<purchases.CustomerInfo> loadCustomerInfoForBusinessPurchase() async {
    snapshotReads++;
    return customer;
  }

  @override
  Future<void> purchaseBusiness(purchases.StoreProduct product,
      {purchases.StoreProductChangeInfo? productChangeInfo}) async {
    purchasedIdentifiers.add(product.identifier);
    changes.add(productChangeInfo);
    await onPurchase?.call();
  }
}
