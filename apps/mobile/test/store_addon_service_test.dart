import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/billing/store_addon_service.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:postdee_mobile/features/billing/addon_pending_store.dart';

import 'support/in_memory_addon_pending_store.dart';

// Add-on pack sales stopped on 2026-11-24; the service only rechecks a pack
// that was already charged. These tests start from the pending record a
// purchase left behind.

const _sku = 'postdee_post100_caption50';
const _product = StoreProductInfo(
    id: _sku, title: 'เติมเครดิต', description: '', price: '฿49.00');
AddonCatalogResult _catalog() => const AddonCatalogResult(
    enabled: false,
    eligible: false,
    productId: _sku,
    postUnits: 100,
    aiCaptions: 50,
    priceThb: 49,
    policyVersion: 2,
    creditsExpire: false,
    expiresAt: null,
    purchasedPacks: 0);
AddonConfirmationResult _confirmation(String id, {bool confirmed = true}) =>
    AddonConfirmationResult(
        confirmed: confirmed,
        transactionId: id,
        postUnits: 100,
        aiCaptions: 50,
        policyVersion: 2,
        creditsExpire: false,
        expiresAt: null);

/// The record a 100/50 pack purchase saved: the intent, and the store receipt
/// once it arrived.
AddonPendingRecord _pendingRecord(String intentId,
        {String? transactionId = 'txn-1'}) =>
    AddonPendingRecord(
        version: 2,
        expectedPostUnits: 100,
        expectedAiCaptions: 50,
        productId: _sku,
        intentId: intentId,
        transactionId: transactionId);

void main() {
  late PostDeeAuthSessionStore session;
  late _Gateway gateway;
  setUp(() {
    session = PostDeeAuthSessionStore(
        initialSession: const AuthSession(userId: 'owner-a', idToken: 'dummy'));
    gateway = _Gateway();
  });
  StoreAddonService service(
          {required AddonPendingStore pending,
          Future<AddonConfirmationResult> Function(String, String)? confirm}) =>
      StoreAddonService(
          sessionStore: session,
          gateway: gateway,
          loadCatalog: () async => _catalog(),
          confirmPurchase: confirm ?? (_, id) async => _confirmation(id),
          pendingStore: pending,
          operationTimeout: const Duration(seconds: 1));

  test(
      'server pending and API failure retain the receipt and retry without buying twice',
      () async {
    var calls = 0;
    final pending =
        InMemoryAddonPendingStore(initialRecord: _pendingRecord('retry'));
    final billing = service(
        pending: pending,
        confirm: (_, id) async {
          calls++;
          if (calls == 1) return _confirmation(id, confirmed: false);
          if (calls == 2) throw const ApiException('offline');
          return _confirmation(id);
        });
    await expectLater(billing.retryPendingPurchase(),
        throwsA(isA<StoreAddonPendingException>()));
    expect(billing.hasPendingPurchase, isTrue);
    await expectLater(billing.retryPendingPurchase(),
        throwsA(isA<StoreAddonPendingException>()));
    expect((await pending.load())!.transactionId, 'txn-1');
    expect((await billing.retryPendingPurchase()).transactionId, 'txn-1');
    expect(calls, 3);
    expect(gateway.buyCalls, 0);
    expect(billing.hasPendingPurchase, isFalse);
    expect(await pending.load(), isNull);
  });

  test('mismatched confirmation cannot report purchase success', () async {
    final billing = service(
        pending:
            InMemoryAddonPendingStore(initialRecord: _pendingRecord('mismatch')),
        confirm: (_, id) async => _confirmation('different-txn'));
    await expectLater(billing.retryPendingPurchase(),
        throwsA(isA<StoreAddonPendingException>()));
    expect(billing.hasPendingPurchase, isTrue);
  });

  test(
      'a RevenueCat receipt requires an explicit matching confirmation namespace before clearing pending',
      () async {
    final pending = InMemoryAddonPendingStore(
        initialRecord: AddonPendingRecord(
            productId: _sku,
            intentId: 'namespace-boundary',
            transactionId: 'same-id',
            transactionIdKind: 'REVENUECAT'));
    var checks = 0;
    final billing = StoreAddonService(
        sessionStore: session,
        gateway: gateway,
        pendingStore: pending,
        confirmPurchase: (_, id) async {
          checks++;
          if (checks == 1) {
            return AddonConfirmationResult.fromJson({
              'status': 'ok',
              'confirmed': true,
              'transactionId': id,
              'postUnits': 100,
              'aiCaptions': 50,
              'policyVersion': 2,
              'creditsExpire': false,
              'expiresAt': null
            });
          }
          return AddonConfirmationResult(
              confirmed: true,
              transactionId: id,
              transactionIdKind: checks == 2 ? 'STORE' : 'REVENUECAT',
              postUnits: 100,
              aiCaptions: 50,
              policyVersion: 2,
              creditsExpire: false,
              expiresAt: null);
        });
    for (var attempt = 0; attempt < 2; attempt++) {
      await expectLater(billing.retryPendingPurchase(),
          throwsA(isA<StoreAddonPendingException>()));
      expect(billing.hasPendingPurchase, isTrue);
      expect((await pending.load())!.transactionIdKind, 'REVENUECAT');
    }
    final result = await billing.retryPendingPurchase();
    expect(result.transactionId, 'same-id');
    expect(result.transactionIdKind, 'REVENUECAT');
    expect(await pending.load(), isNull);
    expect(billing.hasPendingPurchase, isFalse);
    expect(gateway.buyCalls, 0);
  });

  test(
      'an old expiring confirmation retains its receipt until V2 confirms without repurchasing',
      () async {
    var attempts = 0;
    final billing = service(
        pending: InMemoryAddonPendingStore(
            initialRecord: _pendingRecord('old-policy')),
        confirm: (_, id) async => ++attempts == 1
            ? AddonConfirmationResult(
                confirmed: true,
                transactionId: id,
                postUnits: 100,
                aiCaptions: 50,
                policyVersion: 1,
                creditsExpire: true,
                expiresAt: DateTime.utc(2026, 11))
            : _confirmation(id));
    await expectLater(billing.retryPendingPurchase(),
        throwsA(isA<StoreAddonPendingException>()));
    expect(billing.hasPendingPurchase, isTrue);
    expect((await billing.retryPendingPurchase()).hasNonExpiringPolicy, isTrue);
    expect(gateway.buyCalls, 0);
  });

  test(
      'persisted intent and baseline recover the late transaction after process death',
      () async {
    final pending = InMemoryAddonPendingStore(
        initialRecord: AddonPendingRecord(
            productId: _sku,
            intentId: 'intent-before-process-death',
            baselineTransactionIds: ['older-txn']));
    gateway.reconciledTransaction =
        const StoreAddonTransaction(productId: _sku, transactionId: 'late-txn');
    final restarted = StoreAddonService(
        sessionStore: session,
        gateway: gateway,
        pendingStore: pending,
        loadCatalog: () async => _catalog(),
        confirmPurchase: (_, id) async => _confirmation(id));
    expect((await restarted.retryPendingPurchase()).transactionId, 'late-txn');
    expect(gateway.buyCalls, 0);
    expect(await pending.load(), isNull);
  });

  test(
      'a verified refund clears the pending transaction and reports no granted credits',
      () async {
    final pending = InMemoryAddonPendingStore(
        initialRecord: AddonPendingRecord(
            productId: _sku,
            intentId: 'refunded-intent',
            transactionId: 'refunded-txn'));
    final billing = StoreAddonService(
        sessionStore: session,
        gateway: gateway,
        pendingStore: pending,
        confirmPurchase: (_, id) async => throw const ApiException('refunded',
            code: 'ADDON_PURCHASE_REVOKED', statusCode: 409));
    await expectLater(
        billing.retryPendingPurchase(),
        throwsA(isA<StoreAddonException>().having(
            (error) => error is StoreAddonPendingException,
            'pending',
            isFalse)));
    expect(billing.hasPendingPurchase, isFalse);
    expect(await pending.load(), isNull);
    expect(gateway.buyCalls, 0);
  });

  test(
      'an unknown store result stays pending and reconciles the original late transaction',
      () async {
    final pending = InMemoryAddonPendingStore(
        initialRecord: _pendingRecord('store-pending', transactionId: null));
    final billing = service(pending: pending);
    await expectLater(billing.retryPendingPurchase(),
        throwsA(isA<StoreAddonPendingException>()));
    expect(billing.hasPendingPurchase, isTrue);
    gateway.reconciledTransaction = const StoreAddonTransaction(
        productId: _sku, transactionId: 'pending-then-completed');
    expect((await billing.retryPendingPurchase()).transactionId,
        'pending-then-completed');
    expect(gateway.buyCalls, 0);
    expect(billing.hasPendingPurchase, isFalse);
    expect(await pending.load(), isNull);
  });

  test(
      'the account cache retains pending receipts when reopening and invalidates on account replacement',
      () async {
    var ready = false;
    var created = 0;
    final cache = StoreAddonSessionCache(
        sessionStore: session,
        createService: () => service(
            pending: InMemoryAddonPendingStore(
                initialRecord:
                    created++ == 0 ? _pendingRecord('cached-receipt') : null),
            confirm: (_, id) async => _confirmation(id, confirmed: ready)));
    addTearDown(cache.dispose);
    final first = cache.service;
    await expectLater(first.retryPendingPurchase(),
        throwsA(isA<StoreAddonPendingException>()));
    final reopened = cache.service;
    expect(identical(first, reopened), isTrue);
    expect(reopened.hasPendingPurchase, isTrue);
    ready = true;
    expect((await reopened.retryPendingPurchase()).transactionId, 'txn-1');
    expect(gateway.buyCalls, 0);
    session.signIn(const AuthSession(userId: 'owner-b', idToken: 'other'));
    expect(identical(cache.service, first), isFalse);
    expect(cache.service.hasPendingPurchase, isFalse);
  });
}

class _Gateway
    implements
        StoreAddonGateway,
        PendingAddonPurchaseReconciler,
        DurableAddonPurchaseGateway {
  var buyCalls = 0;
  StoreAddonTransaction? reconciledTransaction;
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<List<StoreProductInfo>> queryAddonProducts(Set<String> ids) async =>
      [_product];

  @override
  Future<StoreAddonTransaction> buyAddon(String id) async {
    buyCalls++;
    return StoreAddonTransaction(productId: id, transactionId: 'txn-$buyCalls');
  }

  @override
  Future<StoreAddonTransaction?> reconcilePendingAddonPurchase() async =>
      reconciledTransaction;

  @override
  Future<StoreAddonTransaction> buyAddonWithSnapshot(String productId,
      Future<void> Function(Set<String>) persistBeforeDispatch) async {
    await persistBeforeDispatch({});
    return buyAddon(productId);
  }

  @override
  Future<StoreAddonTransaction?> recoverAddonPurchase(
          String productId, Set<String> baselineTransactionIds) async =>
      reconciledTransaction;
}
