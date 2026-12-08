import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/config/app_config.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:purchases_flutter/purchases_flutter.dart' as purchases;

import 'support/revenuecat_change_sdk_fake.dart';

// Launch audit 2026-12-08, B7: Account showed "Pro · Active" and one day the
// member was on the free plan with no warning. The phone now reads its
// store's next date for the bought plan: renews, ends (renewal off), a
// store trial's end, or a failed payment with the grace period's end.

const _owner = 'renewal-owner';
const _expires = '2027-01-12T03:00:00Z';

purchases.EntitlementInfo _entitlement({
  String id = 'plan',
  String product = 'postdee_pro_monthly',
  bool active = true,
  bool willRenew = true,
  String? expires = _expires,
  String? billingIssue,
  purchases.PeriodType period = purchases.PeriodType.normal,
  purchases.Store store = purchases.Store.playStore,
  purchases.OwnershipType ownership = purchases.OwnershipType.purchased,
}) =>
    purchases.EntitlementInfo(id, active, willRenew, '2026-12-12T03:00:00Z',
        '2026-11-12T03:00:00Z', product, false,
        store: store,
        ownershipType: ownership,
        periodType: period,
        expirationDate: expires,
        billingIssueDetectedAt: billingIssue);

purchases.CustomerInfo _customer(List<purchases.EntitlementInfo> active) {
  final infos = {for (final entitlement in active) entitlement.identifier: entitlement};
  final ids = [for (final entitlement in active) entitlement.productIdentifier];
  return purchases.CustomerInfo(purchases.EntitlementInfos(infos, infos),
      const {}, ids, ids, const [], '2026-11-01T00:00:00Z', _owner, const {},
      '2026-11-02T00:00:00Z');
}

final _date = DateTime.utc(2027, 1, 12, 3);

class _NoStoreGateway implements StoreBillingGateway {
  @override
  Future<bool> isAvailable() async => false;
  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> ids) async =>
      const [];
  @override
  Future<StorePurchasePayload> buySubscription(String id) =>
      throw UnimplementedError();
  @override
  Future<StorePurchasePayload> restoreSubscription(String id) =>
      throw UnimplementedError();
}

void main() {
  group('storePlanRenewalOf', () {
    test('renewal on: renews on the period end', () {
      expect(storePlanRenewalOf([_entitlement()]),
          StorePlanRenewal(kind: StorePlanRenewalKind.renews, date: _date));
    });

    test('renewal off: ends on the period end', () {
      expect(storePlanRenewalOf([_entitlement(willRenew: false)])?.kind,
          StorePlanRenewalKind.ends);
    });

    test('a store trial says when it ends', () {
      expect(
          storePlanRenewalOf(
                  [_entitlement(period: purchases.PeriodType.trial)])
              ?.kind,
          StorePlanRenewalKind.trialEnds);
    });

    test('a failed payment keeps the plan until the grace period ends', () {
      final renewal = storePlanRenewalOf([
        _entitlement(billingIssue: '2026-12-12T03:00:00Z'),
      ]);
      expect(renewal?.kind, StorePlanRenewalKind.paymentProblem);
      expect(renewal?.date, _date);
    });

    test('renewal turned off wins over a failed payment', () {
      expect(
          storePlanRenewalOf([
            _entitlement(
                willRenew: false, billingIssue: '2026-12-12T03:00:00Z'),
          ])?.kind,
          StorePlanRenewalKind.ends);
    });

    test('nothing without an active entitlement with a date', () {
      expect(storePlanRenewalOf([]), isNull);
      expect(storePlanRenewalOf([_entitlement(active: false)]), isNull);
      expect(storePlanRenewalOf([_entitlement(expires: null)]), isNull);
      expect(storePlanRenewalOf([_entitlement(expires: 'soon')]), isNull);
    });

    test('the latest date wins and the App Store is named', () {
      final renewal = storePlanRenewalOf([
        _entitlement(id: 'a', expires: '2026-12-30T00:00:00Z'),
        _entitlement(id: 'b', store: purchases.Store.appStore),
      ]);
      expect(renewal?.date, _date);
      expect(renewal?.appStore, isTrue);
    });
  });

  group('loadPlanRenewal', () {
    late PostDeeAuthSessionStore sessions;
    late FakeRevenueCatChangeSdk sdk;

    StoreSubscriptionService service() => StoreSubscriptionService(
          sessionStore: sessions,
          useRevenueCat: true,
          revenueCatGateway: PurchasesRevenueCatBillingGateway(
              apiKey: 'fixture-public-key',
              androidApiKey: '',
              iosApiKey: '',
              sessionStore: sessions,
              sdk: sdk),
        );

    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      sessions = PostDeeAuthSessionStore(
          initialSession: const AuthSession(userId: _owner, idToken: 't'));
      sdk = FakeRevenueCatChangeSdk(_owner);
    });
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    test('reads the plan bought in this store, fresh', () async {
      sdk.customer = _customer([_entitlement(willRenew: false)]);
      final renewal = await service().loadPlanRenewal();
      expect(renewal,
          StorePlanRenewal(kind: StorePlanRenewalKind.ends, date: _date));
      expect(sdk.snapshotReads, 1);
    });

    test('leaves out extra account sets, shared and other-store plans',
        () async {
      sdk.customer = _customer([
        _entitlement(
            id: AppConfig.extraAccountSetsEntitlementId,
            product: AppConfig.extraAccountSetsProductIds.first,
            expires: '2027-06-01T00:00:00Z'),
        _entitlement(
            id: 'family',
            ownership: purchases.OwnershipType.familyShared,
            expires: '2027-05-01T00:00:00Z'),
        _entitlement(
            id: 'apple',
            store: purchases.Store.appStore,
            expires: '2027-04-01T00:00:00Z'),
      ]);
      expect(await service().loadPlanRenewal(), isNull);
    });

    test('no store billing means no date', () async {
      final plain = StoreSubscriptionService(
          sessionStore: sessions,
          useRevenueCat: false,
          gateway: _NoStoreGateway());
      expect(await plain.loadPlanRenewal(), isNull);
    });
  });
}
