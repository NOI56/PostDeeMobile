import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/billing/store_extra_account_sets_service.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:purchases_flutter/purchases_flutter.dart' as purchases;

import 'support/revenuecat_change_sdk_fake.dart';

const _owner = 'extra-sets-owner';

String _id(int boughtSets) => 'postdee_extra_sets_${boughtSets}_monthly';

/// A server answer: [included] plan sets, [paid] bought sets the member pays
/// for (all counted), and quantities 1..[maxBought] on sale.
ExtraAccountSetsStatus _status({
  int included = 2,
  int paid = 0,
  bool eligible = true,
  String? reason,
  int? maxBought,
  String subscriptionStatus = 'ACTIVE',
}) {
  final max = maxBought ?? 10 - included;
  return ExtraAccountSetsStatus.fromJson({
    'status': 'ok',
    'enabled': true,
    'eligible': eligible,
    'ineligibleReason': eligible ? null : reason ?? 'BASIC_PLAN',
    'entitlementId': 'extra_account_sets',
    'includedSets': included,
    'boughtSets': paid,
    'paidSets': paid,
    'accountSetLimit': included + paid,
    'maxSets': 10,
    'maxBoughtSets': max,
    'subscription': paid == 0
        ? null
        : {
            'productId': _id(paid),
            'boughtSets': paid,
            'status': subscriptionStatus,
            'periodEnd': DateTime.now()
                .toUtc()
                .add(const Duration(days: 20))
                .toIso8601String(),
            'willRenew': true,
            'store': 'PLAY_STORE',
          },
    'products': [
      for (var n = 1; n <= max; n++)
        {
          'productId': _id(n),
          'boughtSets': n,
          'totalSets': included + n,
          'current': n == paid,
        },
    ],
  });
}

class _Server {
  _Server(this.status);

  ExtraAccountSetsStatus status;

  /// When set, each refresh takes the next answer (the last one repeats).
  List<ExtraAccountSetsStatus>? refreshAnswers;
  Object? loadError;
  Object? prepareError;
  var loads = 0;
  var refreshes = 0;
  var prepares = 0;
  var waits = 0;

  Future<ExtraAccountSetsStatus> load() async {
    loads++;
    if (loadError != null) throw loadError!;
    return status;
  }

  Future<ExtraAccountSetsStatus> refresh() async {
    refreshes++;
    final answers = refreshAnswers;
    if (answers != null && answers.isNotEmpty) {
      status = answers.length == 1 ? answers.single : answers.removeAt(0);
    }
    return status;
  }
}

/// The gateway seam of [StoreExtraAccountSetsService], recorded.
class _Gateway
    implements RevenueCatBillingGateway, RevenueCatExtraAccountSetsGateway {
  var available = true;
  List<StoreProductInfo>? quotes;
  final purchases = <(String, String?)>[];
  final queries = <Set<String>>[];
  Future<SubscriptionChangeTiming> Function(String productId)? onPurchase;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> ids) async {
    queries.add(Set.of(ids));
    return quotes ??
        [
          for (final id in ids)
            StoreProductInfo(
                id: id, title: 'PostDee', description: '', price: 'THB 1.00'),
        ];
  }

  @override
  Future<void> buySubscription(String productId) async =>
      throw StateError('Plans are not bought here');

  @override
  Future<void> restorePurchases() async {}

  @override
  Future<String?> loadActiveExtraAccountSetsProductId() async => null;

  @override
  Future<SubscriptionChangeTiming> purchaseExtraAccountSets(String productId,
      {required String? expectedCurrentProductId}) async {
    purchases.add((productId, expectedCurrentProductId));
    return await onPurchase?.call(productId) ??
        SubscriptionChangeTiming.immediate;
  }
}

class _Fixture {
  _Fixture([ExtraAccountSetsStatus? status]) : server = _Server(status ?? _status());

  final sessions = PostDeeAuthSessionStore(
      initialSession: const AuthSession(userId: _owner, idToken: 'token'));
  final _Server server;
  final gateway = _Gateway();

  StoreExtraAccountSetsService service({
    bool billingEnabled = true,
    bool supportsPlatform = true,
    RevenueCatBillingGateway? gatewayOverride,
    Duration storeOperationTimeout = const Duration(seconds: 5),
    int attempts = 3,
  }) =>
      StoreExtraAccountSetsService(
        sessionStore: sessions,
        gateway: gatewayOverride ?? gateway,
        billingEnabled: billingEnabled,
        supportsPlatform: supportsPlatform,
        loadStatus: server.load,
        refreshStatus: server.refresh,
        preparePurchase: () async {
          server.prepares++;
          if (server.prepareError != null) throw server.prepareError!;
        },
        wait: (_) async => server.waits++,
        confirmationAttempts: attempts,
        storeOperationTimeout: storeOperationTimeout,
      );
}

Matcher _fails(ExtraAccountSetsFailure failure) =>
    throwsA(isA<StoreExtraAccountSetsException>()
        .having((error) => error.failure, 'failure', failure));

void main() {
  group('purchase', () {
    test('a first purchase is confirmed once the server counts the sets',
        () async {
      final f = _Fixture();
      f.server.refreshAnswers = [_status(), _status(paid: 2)];
      final result = await f.service().purchase(2);
      expect(f.gateway.purchases, [(_id(2), null)]);
      expect(result.boughtSets, 2);
      expect(result.timing, SubscriptionChangeTiming.immediate);
      expect(result.status.accountSetLimit, 4);
      expect(f.server.prepares, 1);
      // Read before and after the readiness check; polled until counted.
      expect(f.server.loads, 2);
      expect(f.server.refreshes, 2);
      expect(f.server.waits, 1);
      expect(f.gateway.queries.single, {_id(2)});
    });

    test('reports confirming once the store took the payment', () async {
      final f = _Fixture();
      f.server.refreshAnswers = [_status(), _status(paid: 2)];
      final events = <String>[];
      f.gateway.onPurchase = (_) async {
        events.add('store');
        return SubscriptionChangeTiming.immediate;
      };
      final service = f.service();
      final result = await service.purchase(2, onStage: (stage) {
        events.add('${stage.name}@${f.server.refreshes}');
      });
      expect(result.boughtSets, 2);
      // Said once, after the store answered and before the first check.
      expect(events, ['store', 'confirmingPurchase@0']);
    });

    test('a lower quantity reports a scheduled change, not a payment',
        () async {
      final f = _Fixture(_status(paid: 3));
      f.gateway.onPurchase = (_) async => SubscriptionChangeTiming.nextRenewal;
      final stages = <StoreSubscriptionStage>[];
      final result = await f.service().purchase(1, onStage: stages.add);
      expect(result.timing, SubscriptionChangeTiming.nextRenewal);
      expect(stages, [StoreSubscriptionStage.confirmingScheduledChange]);
    });

    test('a cancelled store sheet reports no stage', () async {
      final f = _Fixture();
      f.gateway.onPurchase =
          (_) async => throw const StoreSubscriptionPurchaseCancelledException();
      final stages = <StoreSubscriptionStage>[];
      await expectLater(f.service().purchase(2, onStage: stages.add),
          throwsA(isA<StoreSubscriptionPurchaseCancelledException>()));
      expect(stages, isEmpty);
    });

    test('a failing stage listener never changes the purchase', () async {
      final f = _Fixture();
      f.server.refreshAnswers = [_status(paid: 2)];
      final result = await f
          .service()
          .purchase(2, onStage: (_) => throw StateError('listener'));
      expect(result.boughtSets, 2);
      expect(f.gateway.purchases, [(_id(2), null)]);
    });

    test('more sets replace the billed product', () async {
      final f = _Fixture(_status(paid: 2));
      f.server.refreshAnswers = [_status(paid: 3)];
      final result = await f.service().purchase(3);
      expect(f.gateway.purchases, [(_id(3), _id(2))]);
      expect(result.timing, SubscriptionChangeTiming.immediate);
    });

    test('fewer sets start at renewal after one successful read', () async {
      final f = _Fixture(_status(paid: 3));
      f.gateway.onPurchase = (_) async => SubscriptionChangeTiming.nextRenewal;
      final service = f.service();
      final result = await service.purchase(1);
      expect(f.gateway.purchases, [(_id(1), _id(3))]);
      expect(result.timing, SubscriptionChangeTiming.nextRenewal);
      expect(result.boughtSets, 1);
      expect(f.server.refreshes, 1);
      expect(service.hasPendingPurchase, isFalse);
    });

    test('an unconfirmed purchase is never bought again', () async {
      final f = _Fixture();
      final service = f.service();
      await expectLater(service.purchase(2),
          _fails(ExtraAccountSetsFailure.confirmationPending));
      expect(service.hasPendingPurchase, isTrue);
      expect(service.pendingBoughtSets, 2);
      await expectLater(service.purchase(2),
          _fails(ExtraAccountSetsFailure.confirmationPending));
      await expectLater(service.purchase(3),
          _fails(ExtraAccountSetsFailure.confirmationPending));
      expect(f.gateway.purchases, [(_id(2), null)]);

      await expectLater(service.retryPendingConfirmation(),
          _fails(ExtraAccountSetsFailure.confirmationPending));
      f.server.refreshAnswers = [_status(paid: 2)];
      final result = await service.retryPendingConfirmation();
      expect(result.boughtSets, 2);
      expect(service.hasPendingPurchase, isFalse);
      expect(f.gateway.purchases, hasLength(1));
    });

    test('a slow store keeps the purchase unfinished and settles late',
        () async {
      final f = _Fixture();
      final store = Completer<SubscriptionChangeTiming>();
      f.gateway.onPurchase = (_) => store.future;
      final service =
          f.service(storeOperationTimeout: const Duration(milliseconds: 20));
      await expectLater(service.purchase(2),
          _fails(ExtraAccountSetsFailure.confirmationPending));
      expect(service.hasPendingPurchase, isTrue);
      expect(f.server.refreshes, 0);
      store.complete(SubscriptionChangeTiming.immediate);
      f.server.refreshAnswers = [_status(paid: 2)];
      final result = await service.retryPendingConfirmation();
      expect(result.timing, SubscriptionChangeTiming.immediate);
      expect(service.hasPendingPurchase, isFalse);
      expect(f.gateway.purchases, hasLength(1));
    });

    test('a payment the store is still waiting for stays unfinished',
        () async {
      final f = _Fixture();
      f.gateway.onPurchase =
          (_) async => throw const StoreSubscriptionPaymentPendingException();
      final service = f.service();
      await expectLater(service.purchase(1),
          _fails(ExtraAccountSetsFailure.confirmationPending));
      expect(service.hasPendingPurchase, isTrue);
      await expectLater(service.purchase(1),
          _fails(ExtraAccountSetsFailure.confirmationPending));
      f.server.refreshAnswers = [_status(paid: 1)];
      expect((await service.retryPendingConfirmation()).boughtSets, 1);
      expect(f.gateway.purchases, hasLength(1));
    });

    for (final (name, error, failure) in [
      (
        'a store difference',
        const StoreExtraAccountSetsReconciliationException(),
        ExtraAccountSetsFailure.storeMismatch
      ),
      (
        'two subscriptions in the store',
        const StoreExtraAccountSetsMultipleException(),
        ExtraAccountSetsFailure.multipleInStore
      ),
      (
        'the same product',
        const StoreSubscriptionAlreadyCurrentException(),
        ExtraAccountSetsFailure.alreadyCurrent
      ),
    ]) {
      test('$name ends the attempt without anything unfinished', () async {
        final f = _Fixture();
        f.gateway.onPurchase = (_) async => throw error;
        final service = f.service();
        await expectLater(service.purchase(2), _fails(failure));
        expect(service.hasPendingPurchase, isFalse);
        expect(f.server.refreshes, 0);
      });
    }

    test('a cancelled store sheet stays a quiet cancellation', () async {
      final f = _Fixture();
      f.gateway.onPurchase = (_) async =>
          throw const StoreSubscriptionPurchaseCancelledException();
      final service = f.service();
      await expectLater(service.purchase(2),
          throwsA(isA<StoreSubscriptionPurchaseCancelledException>()));
      expect(service.hasPendingPurchase, isFalse);
      // A later attempt may start again.
      f.gateway.onPurchase = null;
      f.server.refreshAnswers = [_status(paid: 2)];
      expect((await service.purchase(2)).boughtSets, 2);
    });

    test('a second tap while one purchase starts is refused', () async {
      final f = _Fixture();
      f.server.refreshAnswers = [_status(paid: 2)];
      final service = f.service();
      final first = service.purchase(2);
      await expectLater(
          service.purchase(3), _fails(ExtraAccountSetsFailure.busy));
      expect((await first).boughtSets, 2);
      expect(f.gateway.purchases, [(_id(2), null)]);
    });
  });

  group('nothing is bought when', () {
    for (final (name, status, boughtSets, failure) in [
      (
        'the member cannot buy',
        _status(eligible: false),
        1,
        ExtraAccountSetsFailure.notAvailable
      ),
      (
        'the quantity is not on sale',
        _status(maxBought: 2),
        3,
        ExtraAccountSetsFailure.notAvailable
      ),
      ('no product buys it', _status(), 10, ExtraAccountSetsFailure.notAvailable),
      (
        'it is the current quantity',
        _status(paid: 2),
        2,
        ExtraAccountSetsFailure.alreadyCurrent
      ),
    ]) {
      test(name, () async {
        final f = _Fixture(status);
        await expectLater(f.service().purchase(boughtSets), _fails(failure));
        expect(f.gateway.purchases, isEmpty);
        expect(f.server.prepares, 0);
      });
    }

    test('the store has no price', () async {
      final f = _Fixture()
        ..gateway.quotes = const [
          StoreProductInfo(
              id: 'postdee_extra_sets_1_monthly',
              title: '',
              description: '',
              price: '  '),
        ];
      await expectLater(
          f.service().purchase(1), _fails(ExtraAccountSetsFailure.priceMissing));
      expect(f.gateway.purchases, isEmpty);
    });

    test('the device cannot buy', () async {
      final f = _Fixture()..gateway.available = false;
      for (final service in [
        f.service(),
        f.service(billingEnabled: false),
        f.service(supportsPlatform: false),
        f.service(gatewayOverride: _PlansOnlyGateway()),
      ]) {
        await expectLater(service.purchase(1),
            _fails(ExtraAccountSetsFailure.storeUnavailable));
      }
      expect(f.service(billingEnabled: false).supportsPurchases, isFalse);
      expect(f.service(supportsPlatform: false).supportsPurchases, isFalse);
      expect(f.service(gatewayOverride: _PlansOnlyGateway()).supportsPurchases,
          isFalse);
      expect(f.gateway.purchases, isEmpty);
    });

    test('sales paused on the server answer stop before readiness', () async {
      final f = _Fixture(_status(eligible: false, reason: 'SALES_CLOSED'));
      await expectLater(
          f.service().purchase(1), _fails(ExtraAccountSetsFailure.salesClosed));
      expect(f.server.prepares, 0);
      expect(f.gateway.purchases, isEmpty);
    });

    for (final code in ['PLAN_SALES_CLOSED', 'PLAN_SALES_FULL']) {
      test('$code at tap time stops before the store', () async {
        final f = _Fixture()
          ..server.prepareError = ApiException('Paused',
              statusCode: 409, code: code);
        final service = f.service();
        await expectLater(
            service.purchase(1), _fails(ExtraAccountSetsFailure.salesClosed));
        expect(f.server.prepares, 1);
        expect(f.gateway.purchases, isEmpty);
        expect(service.hasPendingPurchase, isFalse);
      });
    }

    test('the server sells no extra sets yet', () async {
      for (final (error, failure) in [
        (
          const ApiException('off',
              statusCode: 501, code: 'EXTRA_ACCOUNT_SETS_NOT_CONFIGURED'),
          ExtraAccountSetsFailure.notConfigured
        ),
        (
          const ApiException('old api', statusCode: 404),
          ExtraAccountSetsFailure.notConfigured
        ),
        (
          const ApiException('deleting',
              statusCode: 409, code: 'ACCOUNT_DELETION_IN_PROGRESS'),
          ExtraAccountSetsFailure.accountDeletion
        ),
      ]) {
        final f = _Fixture()..server.loadError = error;
        await expectLater(f.service().purchase(1), _fails(failure));
        await expectLater(f.service().loadOffer(), _fails(failure));
        expect(f.gateway.purchases, isEmpty);
      }
    });
  });

  group('offer', () {
    test('quotes come only from the store, one per product', () async {
      final f = _Fixture(_status(paid: 1, maxBought: 3))
        ..gateway.quotes = const [
          StoreProductInfo(
              id: 'postdee_extra_sets_1_monthly',
              title: '',
              description: '',
              price: 'US\$1.99'),
          StoreProductInfo(
              id: 'postdee_extra_sets_2_monthly',
              title: '',
              description: '',
              price: ''),
          StoreProductInfo(
              id: 'postdee_extra_sets_3_monthly',
              title: '',
              description: '',
              price: '€3'),
          StoreProductInfo(
              id: 'postdee_extra_sets_3_monthly',
              title: '',
              description: '',
              price: '€4'),
        ];
      final offer = await f.service().loadOffer();
      expect(offer.storeAvailable, isTrue);
      final products = offer.status.products;
      expect(offer.priceFor(products[0]), 'US\$1.99');
      expect(offer.priceFor(products[1]), isNull);
      // Two quotes for one product are ambiguous, so none is shown.
      expect(offer.priceFor(products[2]), isNull);
      expect(f.gateway.queries.single,
          {_id(1), _id(2), _id(3)});
    });

    test('a store that cannot answer leaves every option without a price',
        () async {
      final f = _Fixture()..gateway.available = false;
      final offer = await f.service().loadOffer();
      expect(offer.storeAvailable, isFalse);
      expect(offer.quotes, isEmpty);
      final ineligible = _Fixture(_status(eligible: false));
      final none = await ineligible.service().loadOffer();
      expect(none.quotes, isEmpty);
      expect(ineligible.gateway.queries, isEmpty);
    });

    test('refresh asks the server to read the store again', () async {
      final f = _Fixture();
      await f.service().loadOffer(refresh: true);
      expect(f.server.refreshes, 1);
      expect(f.server.loads, 0);
    });
  });

  test('an account change stops the purchase', () async {
    final f = _Fixture();
    final service = f.service();
    final started = Completer<void>();
    final release = Completer<SubscriptionChangeTiming>();
    f.gateway.onPurchase = (_) {
      started.complete();
      return release.future;
    };
    final checked = expectLater(
        service.purchase(2), throwsA(isA<AuthSessionChangedException>()));
    await started.future;
    f.sessions.signIn(const AuthSession(userId: 'someone-else', idToken: 'x'));
    release.complete(SubscriptionChangeTiming.immediate);
    await checked;
    expect(service.isCurrent, isFalse);
    expect(service.hasPendingPurchase, isFalse);
  });

  test('the session cache keeps one service per signed-in account', () {
    final sessions = PostDeeAuthSessionStore(
        initialSession: const AuthSession(userId: _owner, idToken: 'token'));
    final cache = StoreExtraAccountSetsSessionCache(
        sessionStore: sessions,
        createService: () => StoreExtraAccountSetsService(
            sessionStore: sessions, billingEnabled: false));
    addTearDown(cache.dispose);
    final first = cache.service;
    expect(cache.service, same(first));
    sessions.signIn(const AuthSession(userId: 'next-owner', idToken: 'next'));
    expect(cache.service, isNot(same(first)));
  });

  group('store gateway', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    ({PurchasesRevenueCatBillingGateway gateway, FakeRevenueCatChangeSdk sdk})
        storeGateway({bool acceptTestStore = false}) {
      final sessions = PostDeeAuthSessionStore(
          initialSession: const AuthSession(userId: _owner, idToken: 'token'));
      final sdk = FakeRevenueCatChangeSdk(_owner)
        ..products = [
          for (var n = 1; n <= 9; n++)
            fakeStoreProduct(_id(n), price: 'THB $n', basePlan: 'monthly'),
        ];
      return (
        gateway: PurchasesRevenueCatBillingGateway(
            apiKey: 'fixture-public-key',
            androidApiKey: '',
            iosApiKey: '',
            sessionStore: sessions,
            sdk: sdk,
            acceptTestStoreSubscriptions: acceptTestStore),
        sdk: sdk,
      );
    }

    test('reads the one extra sets product beside a plan', () async {
      final store = storeGateway();
      expect(await store.gateway.loadActiveExtraAccountSetsProductId(), isNull);
      store.sdk.customer = fakeCustomer(_owner, entitlements: [
        planEntitlement('postdee_pro_monthly', basePlan: 'monthly'),
        extraSetsEntitlement(_id(2), basePlan: 'monthly'),
      ]);
      expect(await store.gateway.loadActiveExtraAccountSetsProductId(), _id(2));
    });

    test('two active extra sets products are refused', () async {
      final store = storeGateway();
      store.sdk.customer = fakeCustomer(_owner,
          entitlements: [extraSetsEntitlement(_id(2))],
          subscriptions: [_id(2), _id(3)]);
      await expectLater(store.gateway.loadActiveExtraAccountSetsProductId(),
          throwsA(isA<StoreExtraAccountSetsMultipleException>()));
      await expectLater(
          store.gateway
              .purchaseExtraAccountSets(_id(4), expectedCurrentProductId: _id(2)),
          throwsA(isA<StoreExtraAccountSetsMultipleException>()));
      expect(store.sdk.purchasedIdentifiers, isEmpty);
    });

    test('a first purchase has no change info', () async {
      final store = storeGateway();
      store.sdk.customer = fakeCustomer(_owner, entitlements: [
        planEntitlement('postdee_pro_monthly', basePlan: 'monthly'),
      ]);
      final timing = await store.gateway
          .purchaseExtraAccountSets(_id(1), expectedCurrentProductId: null);
      expect(timing, SubscriptionChangeTiming.immediate);
      expect(store.sdk.purchasedIdentifiers, ['${_id(1)}:monthly']);
      expect(store.sdk.changes.single, isNull);
    });

    test('more sets now with a prorated charge, fewer at renewal', () async {
      final store = storeGateway();
      store.sdk.customer = fakeCustomer(_owner,
          entitlements: [extraSetsEntitlement(_id(2), basePlan: 'monthly')]);
      expect(
          await store.gateway
              .purchaseExtraAccountSets(_id(3), expectedCurrentProductId: _id(2)),
          SubscriptionChangeTiming.immediate);
      expect(store.sdk.changes.last?.oldProductIdentifier, '${_id(2)}:monthly');
      expect(store.sdk.changes.last?.replacementMode,
          purchases.StoreReplacementMode.chargeProratedPrice);
      expect(
          await store.gateway
              .purchaseExtraAccountSets(_id(1), expectedCurrentProductId: _id(2)),
          SubscriptionChangeTiming.nextRenewal);
      expect(store.sdk.changes.last?.replacementMode,
          purchases.StoreReplacementMode.deferred);
    });

    test('a Staging Test Store subscription is changed like the store',
        () async {
      final store = storeGateway(acceptTestStore: true);
      store.sdk.customer = fakeCustomer(_owner, entitlements: [
        extraSetsEntitlement(_id(1),
            store: purchases.Store.testStore,
            ownership: purchases.OwnershipType.unknown),
      ]);
      expect(await store.gateway.loadActiveExtraAccountSetsProductId(), _id(1));
      await store.gateway
          .purchaseExtraAccountSets(_id(2), expectedCurrentProductId: _id(1));
      expect(store.sdk.changes.single?.oldProductIdentifier, _id(1));

      final strict = storeGateway();
      strict.sdk.customer = store.sdk.customer;
      await expectLater(strict.gateway.loadActiveExtraAccountSetsProductId(),
          throwsA(isA<StoreExtraAccountSetsReconciliationException>()));
    });

    for (final (name, current, expected, target) in [
      ('a stale server without the subscription', _id(2), null, _id(3)),
      ('another billed quantity', _id(3), _id(2), _id(4)),
      ('no subscription where one is expected', null, _id(2), _id(4)),
    ]) {
      test('$name requires a check before buying', () async {
        final store = storeGateway();
        store.sdk.customer = fakeCustomer(_owner, entitlements: [
          if (current != null) extraSetsEntitlement(current),
        ]);
        await expectLater(
            store.gateway
                .purchaseExtraAccountSets(target, expectedCurrentProductId: expected),
            throwsA(isA<StoreExtraAccountSetsReconciliationException>()));
        expect(store.sdk.purchasedIdentifiers, isEmpty);
      });
    }

    test('the billed product and other groups are refused', () async {
      final store = storeGateway();
      store.sdk.customer =
          fakeCustomer(_owner, entitlements: [extraSetsEntitlement(_id(2))]);
      await expectLater(
          store.gateway
              .purchaseExtraAccountSets(_id(2), expectedCurrentProductId: _id(2)),
          throwsA(isA<StoreSubscriptionAlreadyCurrentException>()));
      await expectLater(
          store.gateway.purchaseExtraAccountSets('postdee_pro_monthly',
              expectedCurrentProductId: _id(2)),
          throwsA(isA<StoreExtraAccountSetsReconciliationException>()));
      await expectLater(
          store.gateway.purchaseExtraAccountSets(_id(3),
              expectedCurrentProductId: 'postdee_pro_monthly'),
          throwsA(isA<StoreExtraAccountSetsReconciliationException>()));
      expect(store.sdk.purchasedIdentifiers, isEmpty);
    });

    test('iPhone buys inside the subscription group without change info',
        () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final store = storeGateway();
      store.sdk.customer = fakeCustomer(_owner, entitlements: [
        extraSetsEntitlement(_id(1), store: purchases.Store.appStore),
      ]);
      await store.gateway
          .purchaseExtraAccountSets(_id(2), expectedCurrentProductId: _id(1));
      expect(store.sdk.changes.single, isNull);
    });

    test('quantities map to products and back', () {
      expect(extraAccountSetsProductIdFor(1), 'postdee_extra_sets_1_monthly');
      expect(extraAccountSetsProductIdFor(9), 'postdee_extra_sets_9_monthly');
      expect(extraAccountSetsProductIdFor(0), isNull);
      expect(extraAccountSetsProductIdFor(10), isNull);
      expect(extraAccountSetsBoughtSetsOf('postdee_extra_sets_4_monthly:monthly'),
          4);
      expect(extraAccountSetsBoughtSetsOf('postdee_pro_monthly'), isNull);
    });
  });
}

/// A RevenueCat adapter that can sell plans but not extra sets.
class _PlansOnlyGateway implements RevenueCatBillingGateway {
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> ids) async => [];
  @override
  Future<void> buySubscription(String productId) async {}
  @override
  Future<void> restorePurchases() async {}
}
