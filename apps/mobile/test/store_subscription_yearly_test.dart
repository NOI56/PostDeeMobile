import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/config/app_config.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/billing/plan_sales_errors.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:purchases_flutter/purchases_flutter.dart' as purchases;

const _starterMonthly = 'postdee_starter_monthly';
const _proMonthly = 'postdee_pro_monthly';
const _businessMonthly = 'postdee_business_monthly';
const _starterYearly = 'postdee_starter_yearly';
const _proYearly = 'postdee_pro_yearly';
const _businessYearly = 'postdee_business_yearly';
const _allProducts = [
  _starterMonthly,
  _proMonthly,
  _businessMonthly,
  _starterYearly,
  _proYearly,
  _businessYearly,
];
const _owner = 'yearly-owner';

const _changeReconciliationMessage =
    'กรุณากู้คืนการซื้อ หรือตรวจสอบแพ็กเกจที่สมัครไว้ในร้านค้าแอปที่ใช้ซื้อ ก่อนเปลี่ยนแพ็กเกจ';

purchases.StoreProduct _storeProduct(String id, {bool basePlanIds = false}) {
  final yearly = id.endsWith('_yearly');
  final monthly = id.contains('starter')
      ? 199.0
      : id.contains('pro')
          ? 299.0
          : 399.0;
  final price = yearly ? monthly * 10 : monthly;
  final perMonth = yearly ? price / 12 : price;
  return purchases.StoreProduct(
    basePlanIds ? '$id:${yearly ? 'yearly' : 'monthly'}' : id,
    'PostDee plan',
    'PostDee',
    price,
    '฿${price.toStringAsFixed(0)}',
    'THB',
    subscriptionPeriod: yearly ? 'P1Y' : 'P1M',
    pricePerMonth: perMonth,
    pricePerMonthString: '฿${perMonth.toStringAsFixed(2)}',
  );
}

purchases.CustomerInfo _customer({
  List<String> active = const [],
  purchases.Store store = purchases.Store.playStore,
  purchases.OwnershipType ownership = purchases.OwnershipType.purchased,
  String? basePlan,
}) {
  final entitlements = {
    for (var i = 0; i < active.length; i++)
      'plan-$i': purchases.EntitlementInfo('plan-$i', true, true,
          '2026-11-01T00:00:00Z', '2026-11-01T00:00:00Z', active[i], true,
          store: store,
          ownershipType: ownership,
          productPlanIdentifier: basePlan,
          expirationDate: '2099-01-01T00:00:00Z'),
  };
  return purchases.CustomerInfo(
      purchases.EntitlementInfos(entitlements, entitlements),
      const {},
      active,
      active,
      const [],
      '2026-11-01T00:00:00Z',
      _owner,
      const {},
      '2026-11-02T00:00:00Z');
}

/// Active purchased entitlements, each from its own store.
purchases.CustomerInfo _mixedStoreCustomer(
    List<(String productId, purchases.Store store)> active) {
  final entitlements = {
    for (var i = 0; i < active.length; i++)
      'plan-$i': purchases.EntitlementInfo('plan-$i', true, true,
          '2026-11-01T00:00:00Z', '2026-11-01T00:00:00Z', active[i].$1, true,
          store: active[i].$2,
          ownershipType: purchases.OwnershipType.purchased,
          expirationDate: '2099-01-01T00:00:00Z'),
  };
  final productIds = {for (final entry in active) entry.$1}.toList();
  return purchases.CustomerInfo(
      purchases.EntitlementInfos(entitlements, entitlements),
      const {},
      productIds,
      productIds,
      const [],
      '2026-11-01T00:00:00Z',
      _owner,
      const {},
      '2026-11-02T00:00:00Z');
}

SubscriptionStatusResult _status({
  String plan = 'BASIC',
  String? purchasedPlan,
  bool available = true,
  String owner = _owner,
}) =>
    SubscriptionStatusResult.fromJson({
      'userId': owner,
      'plan': plan,
      'purchasedPlan': purchasedPlan,
      'status': plan == 'BASIC' ? 'INACTIVE' : 'ACTIVE',
      'businessPlanAvailable': available,
      'canSchedule': plan != 'BASIC',
      'canUseAiCaptions': plan != 'BASIC',
      'canUseAnalytics': false,
    });

SubscriptionStatusResult _paid(String plan, {bool available = true}) =>
    _status(plan: plan, purchasedPlan: plan, available: available);

void main() {
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  group('product catalog', () {
    test('build defines default to the six store products', () {
      expect(AppConfig.storeStarterYearlyProductId, _starterYearly);
      expect(AppConfig.storeProYearlyProductId, _proYearly);
      expect(AppConfig.storeBusinessYearlyProductId, _businessYearly);
      final service = _Fixture().service();
      expect(service.starterYearlyProductId, _starterYearly);
      expect(service.proYearlyProductId, _proYearly);
      expect(service.businessYearlyProductId, _businessYearly);
    });

    test('maps plans and periods to products and back, tolerating base plans',
        () {
      final service = _Fixture().service();
      expect(service.productIdFor('starter', SubscriptionBillingPeriod.monthly),
          _starterMonthly);
      expect(service.productIdFor('PRO', SubscriptionBillingPeriod.yearly),
          _proYearly);
      expect(service.productIdFor('Business', SubscriptionBillingPeriod.yearly),
          _businessYearly);
      expect(() => service.productIdFor('basic', SubscriptionBillingPeriod.monthly),
          throwsArgumentError);
      expect(service.readSubscriptionProduct(_starterMonthly),
          (plan: 'STARTER', period: SubscriptionBillingPeriod.monthly));
      expect(service.readSubscriptionProduct('$_proYearly:yearly'),
          (plan: 'PRO', period: SubscriptionBillingPeriod.yearly));
      expect(service.readSubscriptionProduct(_businessYearly),
          (plan: 'BUSINESS', period: SubscriptionBillingPeriod.yearly));
      expect(service.readSubscriptionProduct('postdee_post100_caption50'), isNull);
      expect(service.readSubscriptionProduct(''), isNull);
    });

    test('yearly and in-app downgrade need the change-capable gateway', () {
      final f = _Fixture();
      expect(f.service().supportsYearlySubscriptions, isTrue);
      expect(f.service().supportsInAppDowngrade, isTrue);
      final legacy = f.legacyService(_LegacyGateway());
      expect(legacy.supportsYearlySubscriptions, isFalse);
      expect(legacy.supportsInAppDowngrade, isFalse);
    });

    for (final ids in <String, List<String>>{
      'blank': ['', _proYearly, _businessYearly],
      'untrimmed': [_starterYearly, ' $_proYearly', _businessYearly],
      'a monthly product': [_starterYearly, _proMonthly, _businessYearly],
      'another yearly product': [_proYearly, _proYearly, _businessYearly],
      'an add-on product': [_starterYearly, _proYearly, 'postdee_post100_caption50'],
    }.entries) {
      test('yearly stays hidden when an id is ${ids.key}', () async {
        final f = _Fixture();
        final service = f.service(yearlyIds: ids.value);
        expect(service.supportsYearlySubscriptions, isFalse);
        expect(await service.loadYearlyProducts(includeBusiness: true), isEmpty);
        expect(f.sdk.productRequests, isEmpty);
        await expectLater(service.startSubscription(_businessYearly),
            throwsA(isA<StoreSubscriptionException>()));
        expect(f.sdk.changePurchases, isEmpty);
      });
    }

    test('yearly quotes carry store amount, currency, period and monthly average',
        () async {
      final f = _Fixture();
      f.sdk.products = [
        for (final id in _allProducts) _storeProduct(id, basePlanIds: true),
      ];
      final service = f.service();
      final products = await service.loadYearlyProducts(includeBusiness: true);
      expect(products.map((product) => product.id),
          [_starterYearly, _proYearly, _businessYearly]);
      final pro = products[1];
      expect(pro.price, '฿2990');
      expect(pro.amount, 2990);
      expect(pro.currencyCode, 'THB');
      expect(pro.subscriptionPeriod, 'P1Y');
      expect(pro.pricePerMonth, '฿249.17');
      expect(f.sdk.productRequests.single.toSet(),
          {_starterYearly, _proYearly, _businessYearly});
      expect((await service.loadYearlyProducts()).map((product) => product.id),
          [_starterYearly, _proYearly]);
    });

    test('a gateway without the capability loads no yearly quotes', () async {
      final legacy = _LegacyGateway();
      final service = _Fixture().legacyService(legacy);
      expect(await service.loadYearlyProducts(includeBusiness: true), isEmpty);
      expect(legacy.queries, isEmpty);
      expect(await service.loadCurrentSubscriptionProductId(), isNull);
    });
  });

  group('fresh purchase', () {
    test('Basic member buys Pro yearly with a plain purchase', () async {
      final f = _Fixture();
      f.sdk.onPurchase = () async {
        f.subscription = _paid('PRO');
      };
      final result = await f.service().startSubscription(_proYearly);
      expect(result.purchase.productId, _proYearly);
      expect(result.changeTiming, SubscriptionChangeTiming.immediate);
      expect(result.subscription.purchasedPlan, 'PRO');
      expect(f.sdk.changePurchases, [_proYearly]);
      expect(f.sdk.changes.single, isNull);
      expect(f.sdk.genericPurchases, isEmpty);
      expect(f.prepares, 1);
      expect(f.preparedPlans, ['PRO']);
      expect(f.businessPrepares, 0);
      expect(f.sdk.snapshotReads, 1);
    });

    test('confirmation waits for the server to report PRO', () async {
      final f = _Fixture();
      final service = f.service();
      await expectLater(service.startSubscription(_proYearly),
          throwsA(isA<StoreSubscriptionConfirmationPendingException>()));
      expect(service.hasPendingConfirmation, isTrue);
      await expectLater(service.startSubscription(_proYearly),
          throwsA(isA<StoreSubscriptionConfirmationPendingException>()));
      f.subscription = _paid('PRO');
      final result = await service.retryPendingConfirmation();
      expect(result.purchase.productId, _proYearly);
      expect(service.hasPendingConfirmation, isFalse);
      expect(f.sdk.changePurchases, [_proYearly]);
    });

    test('a same-plan restore clears a pending yearly confirmation', () async {
      final f = _Fixture();
      final service = f.service();
      await expectLater(service.startSubscription(_proYearly),
          throwsA(isA<StoreSubscriptionConfirmationPendingException>()));
      f.subscription = _paid('PRO');
      final restored = await service.restoreSubscription();
      expect(restored.subscription.purchasedPlan, 'PRO');
      expect(service.hasPendingConfirmation, isFalse);
      expect(f.sdk.changePurchases, [_proYearly]);
    });

    test('stale Basic server cannot start a parallel subscription', () async {
      final f = _Fixture();
      f.sdk.customer = _customer(active: [_proMonthly], basePlan: 'monthly');
      await expectLater(f.service().startSubscription(_starterYearly),
          throwsA(isA<StoreBusinessPurchaseReconciliationException>()
              .having((error) => error.message, 'message',
                  _changeReconciliationMessage)));
      expect(f.sdk.changePurchases, isEmpty);
      expect(f.sdk.genericPurchases, isEmpty);
    });
  });

  group('Android changes', () {
    for (final reported in [_proMonthly, '$_proMonthly:monthly']) {
      test('Pro monthly to Pro yearly is deferred and replaces $reported',
          () async {
        final f = _Fixture(subscription: _paid('PRO'));
        f.sdk.customer = _customer(active: [reported], basePlan: 'monthly');
        final result = await f.service().startSubscription(_proYearly);
        expect(f.sdk.changePurchases, [_proYearly]);
        expect(f.sdk.changes.single?.oldProductIdentifier, '$_proMonthly:monthly');
        expect(f.sdk.changes.single?.replacementMode,
            purchases.StoreReplacementMode.deferred);
        expect(result.changeTiming, SubscriptionChangeTiming.nextRenewal);
        expect(result.purchase.productId, _proYearly);
        expect(result.subscription.purchasedPlan, 'PRO');
        expect(f.sdk.genericPurchases, isEmpty);
        expect(f.sdk.snapshotReads, 1);
      });
    }

    test('Starter monthly to Pro yearly is an immediate prorated upgrade',
        () async {
      final f = _Fixture(subscription: _paid('STARTER'));
      f.sdk.customer = _customer(active: [_starterMonthly], basePlan: 'monthly');
      f.sdk.onPurchase = () async {
        f.subscription = _paid('PRO');
      };
      final result = await f.service().startSubscription(_proYearly);
      expect(f.sdk.changes.single?.oldProductIdentifier,
          '$_starterMonthly:monthly');
      expect(f.sdk.changes.single?.replacementMode,
          purchases.StoreReplacementMode.chargeProratedPrice);
      expect(result.changeTiming, SubscriptionChangeTiming.immediate);
      expect(result.subscription.purchasedPlan, 'PRO');
      expect(f.preparedPlans, ['PRO']);
    });

    test('an immediate upgrade still waits for the higher plan', () async {
      final f = _Fixture(subscription: _paid('STARTER'));
      f.sdk.customer = _customer(active: [_starterMonthly], basePlan: 'monthly');
      final service = f.service();
      await expectLater(service.startSubscription(_proYearly),
          throwsA(isA<StoreSubscriptionConfirmationPendingException>()));
      expect(service.hasPendingConfirmation, isTrue);
    });

    test('Pro yearly to Starter monthly is deferred to the next renewal',
        () async {
      final f = _Fixture(subscription: _paid('PRO'));
      f.sdk.customer = _customer(active: [_proYearly], basePlan: 'yearly');
      final result = await f.service().startSubscription(_starterMonthly);
      expect(f.sdk.changes.single?.oldProductIdentifier, '$_proYearly:yearly');
      expect(f.sdk.changes.single?.replacementMode,
          purchases.StoreReplacementMode.deferred);
      expect(result.changeTiming, SubscriptionChangeTiming.nextRenewal);
      expect(result.purchase.productId, _starterMonthly);
      expect(result.subscription.purchasedPlan, 'PRO');
    });

    test('a deferred change the server already applied reports immediate',
        () async {
      final f = _Fixture(subscription: _paid('PRO'));
      f.sdk.customer = _customer(active: [_proYearly], basePlan: 'yearly');
      f.sdk.onPurchase = () async {
        f.subscription = _paid('STARTER');
      };
      final result = await f.service().startSubscription(_starterMonthly);
      expect(result.changeTiming, SubscriptionChangeTiming.immediate);
      expect(result.subscription.purchasedPlan, 'STARTER');
    });

    test('the monthly Starter entry point uses the change path', () async {
      final f = _Fixture(subscription: _paid('PRO'));
      f.sdk.customer = _customer(active: [_proMonthly], basePlan: 'monthly');
      final result = await f.service().startStarterSubscription();
      expect(f.sdk.changes.single?.replacementMode,
          purchases.StoreReplacementMode.deferred);
      expect(result.purchase.productId, _starterMonthly);
      expect(f.sdk.genericPurchases, isEmpty);
      expect(f.preparedPlans, ['STARTER']);
    });

    test('a Business member can schedule a downgrade to Pro in-app', () async {
      final f = _Fixture(subscription: _paid('BUSINESS'));
      f.sdk.customer =
          _customer(active: [_businessMonthly], basePlan: 'monthly');
      final service = f.service();
      expect(service.supportsInAppDowngrade, isTrue);
      final result = await service.startProSubscription();
      expect(f.sdk.changes.single?.oldProductIdentifier,
          '$_businessMonthly:monthly');
      expect(f.sdk.changes.single?.replacementMode,
          purchases.StoreReplacementMode.deferred);
      expect(result.changeTiming, SubscriptionChangeTiming.nextRenewal);
      expect(result.subscription.purchasedPlan, 'BUSINESS');
    });

    test('Pro to Business through purchaseBusiness is a prorated upgrade',
        () async {
      final f = _Fixture(subscription: _paid('PRO'));
      f.sdk.customer = _customer(active: [_proMonthly], basePlan: 'monthly');
      f.sdk.onPurchase = () async {
        f.subscription = _paid('BUSINESS');
      };
      final result = await f.service().purchaseBusiness();
      expect(f.sdk.changePurchases, [_businessMonthly]);
      expect(f.sdk.changes.single?.oldProductIdentifier, '$_proMonthly:monthly');
      expect(f.sdk.changes.single?.replacementMode,
          purchases.StoreReplacementMode.chargeProratedPrice);
      expect(result.changeTiming, SubscriptionChangeTiming.immediate);
      expect(f.businessPrepares, 1);
      expect(f.prepares, 0);
    });

    test('Business yearly to monthly stays possible while sales are closed',
        () async {
      final f = _Fixture(subscription: _paid('BUSINESS', available: false));
      f.sdk.customer = _customer(active: [_businessYearly], basePlan: 'yearly');
      final result = await f.service().startSubscription(_businessMonthly);
      expect(f.sdk.changes.single?.oldProductIdentifier,
          '$_businessYearly:yearly');
      expect(f.sdk.changes.single?.replacementMode,
          purchases.StoreReplacementMode.deferred);
      expect(result.changeTiming, SubscriptionChangeTiming.nextRenewal);
      expect(result.subscription.purchasedPlan, 'BUSINESS');
      expect(f.prepares, 1);
      // Business readiness would be refused with Business switched off; the
      // plain check stays without a plan, as before.
      expect(f.preparedPlans, [null]);
      expect(f.businessPrepares, 0);
    });

    test('closed Business sales still block a new Business subscription',
        () async {
      final f = _Fixture(subscription: _paid('PRO', available: false));
      f.sdk.customer = _customer(active: [_proMonthly], basePlan: 'monthly');
      await expectLater(f.service().startSubscription(_businessYearly),
          throwsA(isA<StoreSubscriptionException>().having(
              (error) => error.message,
              'message',
              'แพ็กเกจ Business ยังไม่พร้อมให้ซื้อ กรุณาลองใหม่ภายหลัง')));
      expect(f.sdk.changePurchases, isEmpty);
      expect(f.prepares + f.businessPrepares, 0);
    });

    test('a full Business is refused as full before any readiness call',
        () async {
      final f = _Fixture(
          subscription: SubscriptionStatusResult.fromJson({
        'userId': _owner,
        'plan': 'PRO',
        'purchasedPlan': 'PRO',
        'status': 'ACTIVE',
        'businessPlanAvailable': false,
        'businessPlanOffered': true,
        'planSales': {
          'BUSINESS': {'open': false, 'reason': 'FULL'}
        },
        'canSchedule': true,
        'canUseAiCaptions': true,
        'canUseAnalytics': false,
      }));
      f.sdk.customer = _customer(active: [_proMonthly], basePlan: 'monthly');
      await expectLater(f.service().startSubscription(_businessYearly),
          throwsA(isA<StorePlanSalesClosedException>()));
      expect(f.sdk.changePurchases, isEmpty);
      expect(f.prepares + f.businessPrepares, 0);
    });

    test('a plan that filled up at tap time never reaches the store',
        () async {
      final f = _Fixture(subscription: _paid('STARTER'))
        ..prepareError = const ApiException('This plan is full for now.',
            statusCode: 409, code: 'PLAN_SALES_FULL');
      f.sdk.customer = _customer(active: [_starterMonthly], basePlan: 'monthly');
      await expectLater(
          f.service().startSubscription(_proMonthly),
          throwsA(isA<StorePlanSalesClosedException>()
              .having((error) => error.plan, 'plan', 'PRO')));
      expect(f.preparedPlans, ['PRO']);
      expect(f.sdk.changePurchases, isEmpty);
      expect(f.sdk.genericPurchases, isEmpty);
    });
  });

  group('refused changes', () {
    for (final reported in [_proYearly, '$_proYearly:yearly']) {
      test('buying the current product $reported is refused', () async {
        final f = _Fixture(subscription: _paid('PRO'));
        f.sdk.customer = _customer(active: [reported], basePlan: 'yearly');
        await expectLater(f.service().startSubscription(_proYearly),
            throwsA(isA<StoreSubscriptionAlreadyCurrentException>()));
        expect(f.sdk.changePurchases, isEmpty);
        expect(f.sdk.genericPurchases, isEmpty);
      });
    }

    for (final mismatch in <String, purchases.CustomerInfo>{
      'SDK has Starter': _customer(active: [_starterMonthly]),
      'two subscriptions': _customer(active: [_starterMonthly, _proMonthly]),
      'other store': _customer(
          active: [_proMonthly], store: purchases.Store.appStore),
      'family sharing': _customer(
          active: [_proMonthly],
          ownership: purchases.OwnershipType.familyShared),
      'no store subscription': _customer(),
      'unknown product': _customer(active: ['postdee_pro_weekly']),
    }.entries) {
      test('server PRO but ${mismatch.key} requires reconciliation', () async {
        final f = _Fixture(subscription: _paid('PRO'));
        f.sdk.customer = mismatch.value;
        await expectLater(f.service().startSubscription(_proYearly),
            throwsA(isA<StoreBusinessPurchaseReconciliationException>()));
        expect(f.sdk.changePurchases, isEmpty);
        expect(f.sdk.genericPurchases, isEmpty);
      });
    }

    test('an unknown purchased plan requires reconciliation', () async {
      final f = _Fixture(
          subscription: _status(plan: 'ENTERPRISE', purchasedPlan: 'ENTERPRISE'));
      await expectLater(f.service().startSubscription(_proYearly),
          throwsA(isA<StoreBusinessPurchaseReconciliationException>()));
      expect(f.sdk.snapshotReads, 0);
      expect(f.sdk.changePurchases, isEmpty);
    });

    test('a store error during a change is never retried as a new purchase',
        () async {
      final f = _Fixture(subscription: _paid('PRO'));
      f.sdk.customer = _customer(active: [_proMonthly], basePlan: 'monthly');
      f.sdk.onPurchase = () async => throw PlatformException(
          code: purchases.PurchasesErrorCode.storeProblemError.index.toString(),
          message: 'Private provider detail');
      final service = f.service();
      await expectLater(service.startSubscription(_proYearly),
          throwsA(isA<StoreSubscriptionException>().having(
              (error) => error.message,
              'message',
              'ร้านค้าแอปมีปัญหาชั่วคราว กรุณาลองใหม่ภายหลัง')));
      expect(f.sdk.changePurchases, [_proYearly]);
      expect(f.sdk.changes.single?.replacementMode,
          purchases.StoreReplacementMode.deferred);
      expect(f.sdk.genericPurchases, isEmpty);
      expect(service.hasPendingConfirmation, isFalse);
    });

    test('a cancelled change stays a quiet cancellation', () async {
      final f = _Fixture(subscription: _paid('STARTER'));
      f.sdk.customer = _customer(active: [_starterMonthly], basePlan: 'monthly');
      f.sdk.onPurchase = () async => throw PlatformException(
          code: purchases.PurchasesErrorCode.purchaseCancelledError.index
              .toString());
      await expectLater(f.service().startSubscription(_proYearly),
          throwsA(isA<StoreSubscriptionPurchaseCancelledException>()));
      expect(f.sdk.changePurchases, [_proYearly]);
      expect(f.sdk.genericPurchases, isEmpty);
    });

    test('a native owner change after the snapshot prevents dispatch',
        () async {
      final f = _Fixture(subscription: _paid('PRO'));
      f.sdk.customer = _customer(active: [_proMonthly], basePlan: 'monthly');
      f.sdk.onSnapshot = () async {
        f.sdk.owner = 'foreign-native-owner';
      };
      await expectLater(f.service().startSubscription(_proYearly),
          throwsA(isA<StoreBusinessPurchaseReconciliationException>()));
      expect(f.sdk.changePurchases, isEmpty);
    });

    test('desktop refuses a change before any SDK call', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final f = _Fixture();
      await expectLater(
          f.gateway.purchaseSubscriptionChange(_proYearly,
              expectedCurrentProductIds: null,
              timingFor: (_) => SubscriptionChangeTiming.immediate),
          throwsA(isA<StoreBusinessPurchaseReconciliationException>()));
      expect(f.sdk.snapshotReads, 0);
      expect(f.sdk.changePurchases, isEmpty);
    });
  });

  group('iOS', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.iOS);

    test('period change buys the product with no change info', () async {
      final f = _Fixture(subscription: _paid('PRO'));
      f.sdk.customer =
          _customer(active: [_proMonthly], store: purchases.Store.appStore);
      final result = await f.service().startSubscription(_proYearly);
      expect(f.sdk.changePurchases, [_proYearly]);
      expect(f.sdk.changes.single, isNull);
      expect(f.sdk.genericPurchases, isEmpty);
      expect(result.changeTiming, SubscriptionChangeTiming.nextRenewal);
    });

    test('upgrade buys the product with no change info', () async {
      final f = _Fixture(subscription: _paid('STARTER'));
      f.sdk.customer =
          _customer(active: [_starterYearly], store: purchases.Store.appStore);
      f.sdk.onPurchase = () async {
        f.subscription = _paid('PRO');
      };
      final result = await f.service().startSubscription(_proMonthly);
      expect(f.sdk.changes.single, isNull);
      expect(result.changeTiming, SubscriptionChangeTiming.immediate);
    });

    test('a Play Store subscription cannot be changed from iOS', () async {
      final f = _Fixture(subscription: _paid('PRO'));
      f.sdk.customer = _customer(active: [_proMonthly], basePlan: 'monthly');
      await expectLater(f.service().startSubscription(_proYearly),
          throwsA(isA<StoreBusinessPurchaseReconciliationException>()));
      expect(f.sdk.changePurchases, isEmpty);
    });
  });

  group('current product for display', () {
    test('returns the base id of the single active subscription', () async {
      final f = _Fixture(subscription: _paid('PRO'));
      f.sdk.customer = _customer(active: [_proYearly], basePlan: 'yearly');
      expect(await f.service().loadCurrentSubscriptionProductId(), _proYearly);
    });

    test('returns null without a subscription or when ambiguous', () async {
      final f = _Fixture();
      final service = f.service();
      expect(await service.loadCurrentSubscriptionProductId(), isNull);
      f.sdk.customer = _customer(active: [_starterMonthly, _proYearly]);
      expect(await service.loadCurrentSubscriptionProductId(), isNull);
      f.sdk.customer = _customer(active: ['postdee_pro_weekly']);
      expect(await service.loadCurrentSubscriptionProductId(), isNull);
      expect(f.sdk.changePurchases, isEmpty);
    });

    test('an account replacement during the read propagates', () async {
      final f = _Fixture(subscription: _paid('PRO'));
      f.sdk.customer = _customer(active: [_proYearly], basePlan: 'yearly');
      final started = Completer<void>();
      final release = Completer<void>();
      f.sdk.onSnapshot = () {
        started.complete();
        return release.future;
      };
      final checked = expectLater(f.service().loadCurrentSubscriptionProductId(),
          throwsA(isA<AuthSessionChangedException>()));
      await started.future;
      f.sessions.signIn(
          const AuthSession(userId: 'replacement-owner', idToken: 'other'));
      release.complete();
      await checked;
    });
  });

  group('RevenueCat Test Store in Staging builds', () {
    test('only a Staging build with a Test Store key accepts the Test Store',
        () {
      for (final (staging, key, accepted) in [
        (true, 'test_fixtureKey', true),
        (true, '  test_fixtureKey  ', true),
        (true, 'goog_fixtureKey', false),
        (true, 'appl_fixtureKey', false),
        (false, 'test_fixtureKey', false),
        (false, 'goog_fixtureKey', false),
        (true, '', false),
        (true, '   ', false),
        (false, '', false),
      ]) {
        expect(revenueCatAcceptsTestStore(stagingBuild: staging, apiKey: key),
            accepted,
            reason: 'staging=$staging key="$key"');
      }
    });

    test('the decision uses the key the platform configures the SDK with', () {
      String key(TargetPlatform platform,
              {String shared = '', String android = '', String ios = ''}) =>
          PurchasesRevenueCatBillingGateway.apiKeyForPlatform(platform,
              apiKey: shared, androidApiKey: android, iosApiKey: ios);
      expect(key(TargetPlatform.android, shared: 'test_a', android: ' goog_b '),
          'goog_b');
      expect(key(TargetPlatform.android, shared: ' test_a ', android: '  '),
          'test_a');
      expect(key(TargetPlatform.iOS, shared: 'test_a', ios: 'appl_c'), 'appl_c');
      expect(key(TargetPlatform.iOS, shared: 'test_a', android: 'goog_b'),
          'test_a');
      expect(key(TargetPlatform.windows, shared: 'test_a', android: 'goog_b'),
          'test_a');
      // A real platform key wins over a shared Test Store key.
      expect(
          revenueCatAcceptsTestStore(
              stagingBuild: true,
              apiKey: key(TargetPlatform.android,
                  shared: 'test_a', android: 'goog_b')),
          isFalse);
      expect(PurchasesRevenueCatBillingGateway(
              apiKey: 'test_a', androidApiKey: '', iosApiKey: '')
          .acceptTestStoreSubscriptions, isFalse);
    });

    test('accepted: a Test Store Starter yearly is current and upgradable',
        () async {
      // A Test Store Starter yearly purchase under an admin-trial Pro.
      final f = _Fixture(
          subscription: _status(plan: 'PRO', purchasedPlan: 'STARTER'),
          acceptTestStore: true);
      f.sdk.customer =
          _customer(active: [_starterYearly], store: purchases.Store.testStore);
      final service = f.service();
      expect(await service.loadCurrentSubscriptionProductId(), _starterYearly);
      f.sdk.onPurchase = () async {
        f.subscription = _paid('BUSINESS');
      };
      final result = await service.startSubscription(_businessYearly);
      expect(f.sdk.changePurchases, [_businessYearly]);
      // Android passes the same change info the real store gets.
      expect(f.sdk.changes.single?.oldProductIdentifier, _starterYearly);
      expect(f.sdk.changes.single?.replacementMode,
          purchases.StoreReplacementMode.chargeProratedPrice);
      expect(result.changeTiming, SubscriptionChangeTiming.immediate);
      expect(result.subscription.purchasedPlan, 'BUSINESS');
      expect(f.sdk.genericPurchases, isEmpty);
    });

    test('accepted: a Test Store period switch is deferred like the store',
        () async {
      final f = _Fixture(subscription: _paid('STARTER'), acceptTestStore: true);
      f.sdk.customer =
          _customer(active: [_starterYearly], store: purchases.Store.testStore);
      final result = await f.service().startSubscription(_starterMonthly);
      expect(f.sdk.changes.single?.oldProductIdentifier, _starterYearly);
      expect(f.sdk.changes.single?.replacementMode,
          purchases.StoreReplacementMode.deferred);
      expect(result.changeTiming, SubscriptionChangeTiming.nextRenewal);
    });

    test('accepted: the Test Store reports no ownership type', () async {
      // Seen on Pixel_8 (Staging, APK 12171): Test Store subscriptions come
      // back with an empty ownership_type, which the SDK maps to unknown.
      final f = _Fixture(
          subscription: _status(plan: 'PRO', purchasedPlan: 'STARTER'),
          acceptTestStore: true);
      f.sdk.customer = _customer(
          active: [_starterYearly],
          store: purchases.Store.testStore,
          ownership: purchases.OwnershipType.unknown);
      final service = f.service();
      expect(await service.loadCurrentSubscriptionProductId(), _starterYearly);
      f.sdk.onPurchase = () async {
        f.subscription = _paid('BUSINESS');
      };
      final result = await service.startSubscription(_businessYearly);
      expect(f.sdk.changes.single?.oldProductIdentifier, _starterYearly);
      expect(result.changeTiming, SubscriptionChangeTiming.immediate);
    });

    test('rejected: an unknown ownership outside the Test Store', () async {
      final f = _Fixture(subscription: _paid('STARTER'), acceptTestStore: true);
      f.sdk.customer = _customer(
          active: [_starterYearly],
          ownership: purchases.OwnershipType.unknown);
      final service = f.service();
      expect(await service.loadCurrentSubscriptionProductId(), isNull);
      await expectLater(service.startSubscription(_businessYearly),
          throwsA(isA<StoreBusinessPurchaseReconciliationException>()));
      expect(f.sdk.changePurchases, isEmpty);
    });

    test('rejected: an unknown-ownership Test Store entitlement without the flag',
        () async {
      final f = _Fixture(subscription: _paid('STARTER'));
      f.sdk.customer = _customer(
          active: [_starterYearly],
          store: purchases.Store.testStore,
          ownership: purchases.OwnershipType.unknown);
      expect(await f.service().loadCurrentSubscriptionProductId(), isNull);
    });

    test('accepted: Play Store subscriptions still work with the flag on',
        () async {
      final f = _Fixture(subscription: _paid('PRO'), acceptTestStore: true);
      f.sdk.customer = _customer(active: [_proYearly], basePlan: 'yearly');
      expect(await f.service().loadCurrentSubscriptionProductId(), _proYearly);
    });

    test('rejected: the Test Store is not the device store without the flag',
        () async {
      final f = _Fixture(
          subscription: _status(plan: 'PRO', purchasedPlan: 'STARTER'));
      f.sdk.customer =
          _customer(active: [_starterYearly], store: purchases.Store.testStore);
      final service = f.service();
      expect(await service.loadCurrentSubscriptionProductId(), isNull);
      await expectLater(service.startSubscription(_businessYearly),
          throwsA(isA<StoreBusinessPurchaseReconciliationException>().having(
              (error) => error.message, 'message', _changeReconciliationMessage)));
      expect(f.sdk.changePurchases, isEmpty);
      expect(f.sdk.genericPurchases, isEmpty);
    });

    for (final (name, customer) in [
      ('Play and Test Store subscriptions', _mixedStoreCustomer(
          [(_starterMonthly, purchases.Store.playStore),
           (_starterYearly, purchases.Store.testStore)])),
      ('one product from Play and the Test Store', _mixedStoreCustomer(
          [(_starterYearly, purchases.Store.playStore),
           (_starterYearly, purchases.Store.testStore)])),
      ('an App Store entitlement', _customer(
          active: [_starterYearly], store: purchases.Store.appStore)),
      ('a family-shared Test Store entitlement', _customer(
          active: [_starterYearly],
          store: purchases.Store.testStore,
          ownership: purchases.OwnershipType.familyShared)),
    ]) {
      test('flag on, $name still requires reconciliation', () async {
        final f = _Fixture(subscription: _paid('STARTER'), acceptTestStore: true);
        f.sdk.customer = customer;
        final service = f.service();
        expect(await service.loadCurrentSubscriptionProductId(), isNull);
        await expectLater(service.startSubscription(_businessYearly),
            throwsA(isA<StoreBusinessPurchaseReconciliationException>()));
        expect(f.sdk.changePurchases, isEmpty);
        expect(f.sdk.genericPurchases, isEmpty);
      });
    }

    test('flag on, a fresh purchase over a Test Store subscription is refused',
        () async {
      // A stale Basic server must not start a parallel subscription.
      final f = _Fixture(acceptTestStore: true);
      f.sdk.customer =
          _customer(active: [_starterYearly], store: purchases.Store.testStore);
      await expectLater(f.service().startSubscription(_proYearly),
          throwsA(isA<StoreBusinessPurchaseReconciliationException>()));
      expect(f.sdk.changePurchases, isEmpty);
      expect(f.sdk.genericPurchases, isEmpty);
    });
  });

  group('legacy gateways', () {
    test('monthly purchases keep the plain purchase path', () async {
      final f = _Fixture();
      final legacy = _LegacyGateway()
        ..onBuy = (productId) async {
        f.subscription = _paid('PRO');
      };
      final service = f.legacyService(legacy);
      final result = await service.startSubscription(_proMonthly);
      expect(result.purchase.productId, _proMonthly);
      expect(legacy.buys, [_proMonthly]);
      f.subscription = _status();
      legacy.onBuy = (productId) async {
        f.subscription = _paid('STARTER');
      };
      final starter = await f.legacyService(legacy).startStarterSubscription();
      expect(starter.purchase.productId, _starterMonthly);
      expect(legacy.buys, [_proMonthly, _starterMonthly]);
    });

    test('yearly products are a configuration error', () async {
      final f = _Fixture();
      final legacy = _LegacyGateway();
      await expectLater(f.legacyService(legacy).startSubscription(_proYearly),
          throwsA(isA<StoreSubscriptionException>().having(
              (error) => error.message,
              'message',
              'ระบบซื้อแพ็กเกจยังไม่พร้อม กรุณาลองใหม่ภายหลัง')));
      expect(legacy.buys, isEmpty);
    });

    test('unknown products are a configuration error', () async {
      final f = _Fixture();
      await expectLater(f.service().startSubscription('postdee_post100_caption50'),
          throwsA(isA<StoreSubscriptionException>()));
      expect(f.sdk.changePurchases, isEmpty);
      expect(f.sdk.genericPurchases, isEmpty);
    });
  });

  group('Google Play base-plan identifiers', () {
    for (final basePlanIds in [false, true]) {
      final form = basePlanIds ? 'with :monthly/:yearly' : 'plain';
      test('quotes and purchases match products reported $form', () async {
        final f = _Fixture();
        f.sdk.products = [
          for (final id in _allProducts)
            _storeProduct(id, basePlanIds: basePlanIds),
        ];
        final service = f.service();
        expect((await service.loadPaidProducts()).map((product) => product.id),
            [_starterMonthly, _proMonthly]);
        expect((await service.loadProProduct())?.id, _proMonthly);
        expect((await service.loadStarterProduct())?.id, _starterMonthly);
        expect((await service.loadBusinessProduct())?.price, '฿399');
        f.sdk.onPurchase = () async {
          f.subscription = _paid('PRO');
        };
        await service.startSubscription(_proYearly);
        expect(f.sdk.purchasedIdentifiers,
            [basePlanIds ? '$_proYearly:yearly' : _proYearly]);
      });

      test('Business upgrade matches the product reported $form', () async {
        final f = _Fixture();
        f.sdk.products = [
          for (final id in _allProducts)
            _storeProduct(id, basePlanIds: basePlanIds),
        ];
        f.sdk.customer = _customer(active: [_proMonthly], basePlan: 'monthly');
        await f.gateway.buyBusinessSubscription(_businessMonthly,
            expectedOldProductId: _proMonthly);
        expect(f.sdk.purchasedIdentifiers,
            [basePlanIds ? '$_businessMonthly:monthly' : _businessMonthly]);
        expect(f.sdk.changes.single?.replacementMode,
            purchases.StoreReplacementMode.chargeProratedPrice);
      });
    }

    test('several base plans for one product never start a purchase',
        () async {
      final f = _Fixture();
      f.sdk.products = [
        ..._allProducts.map(_storeProduct),
        purchases.StoreProduct(
            '$_proYearly:promo', '', '', 1990, '฿1990', 'THB',
            subscriptionPeriod: 'P1Y'),
      ];
      expect(await f.service().loadYearlyProducts(),
          isNot(contains(predicate<StoreProductInfo>(
              (product) => product.id == _proYearly))));
      await expectLater(f.service().startSubscription(_proYearly),
          throwsA(isA<StoreSubscriptionException>()));
      await expectLater(
          f.gateway.purchaseSubscriptionChange(_proYearly,
              expectedCurrentProductIds: null,
              timingFor: (_) => SubscriptionChangeTiming.immediate),
          throwsA(isA<StoreBusinessPurchaseReconciliationException>()));
      expect(f.sdk.changePurchases, isEmpty);
      expect(f.sdk.genericPurchases, isEmpty);
    });
  });

  test('verification results default to an immediate change', () {
    final result = StoreSubscriptionVerificationResult.fromJson({
      'purchase': {
        'provider': 'revenuecat',
        'platform': 'REVENUECAT',
        'productId': _proMonthly,
        'verifiedAt': '2026-11-14T00:00:00.000Z',
      },
      'subscription': {
        'userId': _owner,
        'plan': 'PRO',
        'status': 'ACTIVE',
        'canSchedule': true,
        'canUseAiCaptions': true,
        'canUseAnalytics': false,
      },
    });
    expect(result.changeTiming, SubscriptionChangeTiming.immediate);
  });
}

class _Fixture {
  _Fixture({SubscriptionStatusResult? subscription, this.acceptTestStore = false})
      : subscription = subscription ?? _status();

  final sessions = PostDeeAuthSessionStore(
      initialSession: const AuthSession(userId: _owner, idToken: 'fixture'));
  final sdk = _ChangeSdk();
  final bool acceptTestStore;
  SubscriptionStatusResult subscription;
  var prepares = 0;
  var businessPrepares = 0;
  // The plan each ordinary readiness call named (null: none).
  final preparedPlans = <String?>[];
  Object? prepareError;

  late final gateway = PurchasesRevenueCatBillingGateway(
      apiKey: 'fixture-public-key',
      androidApiKey: '',
      iosApiKey: '',
      sessionStore: sessions,
      sdk: sdk,
      acceptTestStoreSubscriptions: acceptTestStore);

  StoreSubscriptionService service({List<String>? yearlyIds}) =>
      _service(gateway, yearlyIds: yearlyIds);

  StoreSubscriptionService legacyService(RevenueCatBillingGateway legacy) =>
      _service(legacy);

  StoreSubscriptionService _service(RevenueCatBillingGateway revenueCat,
          {List<String>? yearlyIds}) =>
      StoreSubscriptionService(
        sessionStore: sessions,
        useRevenueCat: true,
        revenueCatGateway: revenueCat,
        starterYearlyProductId: yearlyIds?[0] ?? _starterYearly,
        proYearlyProductId: yearlyIds?[1] ?? _proYearly,
        businessYearlyProductId: yearlyIds?[2] ?? _businessYearly,
        preparePlanPurchase: (plan) async {
          prepares++;
          preparedPlans.add(plan);
          if (prepareError != null) throw prepareError!;
        },
        prepareBusinessSubscriptionPurchase: () async {
          businessPrepares++;
        },
        loadSubscription: () async => subscription,
        resyncRevenueCatSubscription: () async =>
            subscription.purchasedPlan ?? subscription.plan,
        revenueCatEntitlementPollAttempts: 1,
      );
}

class _ChangeSdk
    implements RevenueCatPurchasesSdk, RevenueCatBusinessPurchasesSdk {
  String owner = _owner;
  purchases.CustomerInfo customer = _customer();
  List<purchases.StoreProduct> products = [
    for (final id in _allProducts) _storeProduct(id),
  ];
  final productRequests = <List<String>>[];
  final changePurchases = <String>[];
  final purchasedIdentifiers = <String>[];
  final changes = <purchases.StoreProductChangeInfo?>[];
  final genericPurchases = <String>[];
  var snapshotReads = 0;
  Future<void> Function()? onSnapshot;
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
  Future<List<purchases.StoreProduct>> getProducts(List<String> ids) async {
    productRequests.add(List.of(ids));
    return products
        .where((product) =>
            ids.contains(product.identifier) ||
            ids.contains(product.identifier.split(':').first))
        .toList();
  }

  @override
  Future<void> purchase(purchases.StoreProduct product) async {
    genericPurchases.add(product.identifier);
  }

  @override
  Future<void> restorePurchases() async {}

  @override
  Future<purchases.CustomerInfo> loadCustomerInfoForBusinessPurchase() async {
    snapshotReads++;
    await onSnapshot?.call();
    return customer;
  }

  @override
  Future<void> purchaseBusiness(purchases.StoreProduct product,
      {purchases.StoreProductChangeInfo? productChangeInfo}) async {
    changePurchases.add(product.identifier.split(':').first);
    purchasedIdentifiers.add(product.identifier);
    changes.add(productChangeInfo);
    await onPurchase?.call();
  }
}

/// A RevenueCat adapter from before plan-change support.
class _LegacyGateway implements RevenueCatBillingGateway {
  final buys = <String>[];
  final queries = <Set<String>>[];
  Future<void> Function(String productId)? onBuy;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> ids) async {
    queries.add(Set.of(ids));
    return [
      for (final id in ids)
        StoreProductInfo(id: id, title: '', description: '', price: '฿299'),
    ];
  }

  @override
  Future<void> buySubscription(String productId) async {
    buys.add(productId);
    await onBuy?.call(productId);
  }

  @override
  Future<void> restorePurchases() async {}
}
