import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/billing/plan_sales_errors.dart';
import 'package:postdee_mobile/features/billing/store_extra_account_sets_service.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';

// Plan sales limits (2026-12-04): `planSales` on the subscription, the plan
// named on every purchase readiness call, and the PLAN_SALES_* refusals.
// Plain tests only: a widget-test binding would answer every request with 400.

const _owner = 'plan-sales-owner';

Map<String, Object?> _subscriptionJson([Map<String, Object?> extra = const {}]) => {
      'userId': _owner,
      'plan': 'BASIC',
      'status': 'INACTIVE',
      'canSchedule': false,
      'canUseAiCaptions': false,
      'canUseAnalytics': false,
      ...extra,
    };

SubscriptionStatusResult _subscription([Map<String, Object?> extra = const {}]) =>
    SubscriptionStatusResult.fromJson(_subscriptionJson(extra));

/// Answers one readiness request with [status] and [body], and hands back
/// the request body it read.
Future<(PostDeeApiClient, Future<Map<String, Object?>>, Future<void> Function())>
    _readiness(Map<String, Object?> body, {int status = HttpStatus.ok}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final request = server.first.then((request) async {
    expect(request.method, 'POST');
    expect(request.uri.path, '/billing/purchase-readiness');
    final sent = jsonDecode(await utf8.decoder.bind(request).join())
        as Map<String, Object?>;
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    await request.response.close();
    return sent;
  });
  final client = PostDeeApiClient(
      baseUrl: 'http://${server.address.address}:${server.port}');
  return (client, request, () => server.close(force: true));
}

const _ready = {'status': 'ok', 'purchaseReady': true, 'preparationProtocol': 1};

class _RecordingApi extends PostDeeApiClient {
  _RecordingApi(AuthSessionBinding binding, this.plan)
      : super(sessionBinding: binding);

  /// The plan the server reports once the purchase went through.
  final String plan;
  final plans = <String?>[];

  @override
  Future<void> prepareSubscriptionPurchase({String? plan}) async =>
      plans.add(plan);

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      _subscription({
        'plan': plan,
        'purchasedPlan': plan,
        'status': 'ACTIVE',
        'canSchedule': true,
        'canUseAiCaptions': true,
      });
}

class _RevenueCat implements RevenueCatBillingGateway {
  final buys = <String>[];
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> ids) async => [
        for (final id in ids)
          StoreProductInfo(id: id, title: '', description: '', price: 'P'),
      ];
  @override
  Future<void> buySubscription(String productId) async => buys.add(productId);
  @override
  Future<void> restorePurchases() async {}
}

void main() {
  group('planSales parsing', () {
    test('an answer without planSales keeps every product open', () {
      final subscription = _subscription();
      for (final product in PlanSalesProduct.all) {
        expect(subscription.planSales.isOpen(product), isTrue);
        expect(subscription.planSales.closedReason(product), isNull);
      }
    });

    test('missing products and malformed entries stay open', () {
      final sales = _subscription({
        'planSales': {
          'PRO': {'open': false, 'reason': 'FULL'},
          'BUSINESS': {'open': false, 'reason': 'CLOSED'},
          'STARTER': 'closed',
          'EXTRA_ACCOUNT_SETS': {'open': 'false'},
        },
      }).planSales;
      expect(sales.isOpen('STARTER'), isTrue);
      expect(sales.isOpen('EXTRA_ACCOUNT_SETS'), isTrue);
      expect(sales.isOpen('pro'), isFalse);
      expect(sales.closedReason('PRO'), PlanSaleClosedReason.full);
      expect(sales.closedReason('BUSINESS'), PlanSaleClosedReason.closed);
    });

    test('a closed entry with an unknown reason reads as paused', () {
      final sales = _subscription({
        'planSales': {
          'STARTER': {'open': false, 'reason': 'SOMETHING_NEW'},
          'EXTRA_ACCOUNT_SETS': {'open': false},
        },
      }).planSales;
      expect(sales.closedReason('STARTER'), PlanSaleClosedReason.closed);
      expect(sales.closedReason('EXTRA_ACCOUNT_SETS'),
          PlanSaleClosedReason.closed);
    });

    test('a list or text planSales means every product open', () {
      for (final raw in [<Object?>[], 'PRO', 1]) {
        final sales = _subscription({'planSales': raw}).planSales;
        expect(PlanSalesProduct.all.every(sales.isOpen), isTrue);
      }
    });

    test('businessPlanOffered falls back to businessPlanAvailable', () {
      expect(_subscription({'businessPlanAvailable': true}).businessPlanOffered,
          isTrue);
      expect(_subscription().businessPlanOffered, isFalse);
      final paused = _subscription({
        'businessPlanAvailable': false,
        'businessPlanOffered': true,
      });
      expect(paused.businessPlanAvailable, isFalse);
      expect(paused.businessPlanOffered, isTrue);
      expect(
          _subscription({'businessPlanAvailable': true, 'businessPlanOffered': 'x'})
              .businessPlanOffered,
          isTrue);
    });

    test('extra sets read SALES_CLOSED as paused sales', () {
      final status = ExtraAccountSetsStatus.fromJson({
        'status': 'ok',
        'enabled': true,
        'eligible': false,
        'ineligibleReason': 'SALES_CLOSED',
        'includedSets': 1,
        'boughtSets': 0,
        'paidSets': 0,
        'accountSetLimit': 1,
        'maxSets': 10,
        'maxBoughtSets': 9,
        'products': const [],
      });
      expect(status.ineligibleReason,
          ExtraAccountSetsIneligibleReason.salesClosed);
      expect(status.canBuy, isFalse);
    });
  });

  group('purchase readiness body', () {
    for (final plan in PlanSalesProduct.all.where((p) => p != 'BUSINESS')) {
      test('$plan sends the plan and the sales protocol', () async {
        final (client, sent, close) = await _readiness(_ready);
        try {
          await client.prepareSubscriptionPurchase(plan: plan);
          expect(await sent, {
            'purchaseConfirmationProtocol': 2,
            'plan': plan,
            'salesProtocol': 1,
          });
        } finally {
          await close();
        }
      });
    }

    test('Business sends the sales protocol and still needs the plan echo',
        () async {
      final (client, sent, close) = await _readiness(_ready);
      try {
        await expectLater(client.prepareBusinessSubscriptionPurchase(),
            throwsA(isA<ApiException>().having((error) => error.code, 'code',
                'PURCHASE_READINESS_UNSUPPORTED')));
        expect(await sent, {
          'purchaseConfirmationProtocol': 2,
          'plan': 'BUSINESS',
          'salesProtocol': 1,
        });
      } finally {
        await close();
      }
    });

    test('a call without a plan keeps the old body', () {
      expect(purchaseReadinessBody(null), {'purchaseConfirmationProtocol': 2});
    });

    test('extra sets name their product', () async {
      final (client, sent, close) = await _readiness(_ready);
      try {
        await prepareExtraAccountSetsPurchase(client);
        expect(await sent, {
          'purchaseConfirmationProtocol': 2,
          'plan': 'EXTRA_ACCOUNT_SETS',
          'salesProtocol': 1,
        });
      } finally {
        await close();
      }
    });

    for (final (code, reason) in [
      ('PLAN_SALES_FULL', PlanSaleClosedReason.full),
      ('PLAN_SALES_CLOSED', PlanSaleClosedReason.closed),
    ]) {
      test('$code becomes a plan sales refusal', () async {
        final (client, sent, close) = await _readiness({
          'status': 'error',
          'code': code,
          'plan': 'PRO',
          'message': 'This plan is full for now.',
        }, status: HttpStatus.conflict);
        try {
          await expectLater(
              client.prepareSubscriptionPurchase(plan: 'PRO'),
              throwsA(isA<PlanSalesClosedException>()
                  .having((error) => error.reason, 'reason', reason)
                  .having((error) => error.plan, 'plan', 'PRO')
                  .having((error) => error.statusCode, 'statusCode', 409)));
          await sent;
        } finally {
          await close();
        }
      });
    }

    test('another 409 stays an ordinary API error', () {
      const error =
          ApiException('Busy', statusCode: 409, code: 'BUSINESS_PLAN_UNAVAILABLE');
      expect(PlanSalesClosedException.from(error), isNull);
    });
  });

  group('subscription purchases', () {
    setUp(() => PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: _owner, idToken: 'token')));
    tearDown(PostDeeAuthSessionStore.instance.clear);

    for (final (name, start, plan) in [
      ('Starter', (StoreSubscriptionService s) => s.startStarterSubscription(),
          'STARTER'),
      ('Pro', (StoreSubscriptionService s) => s.startProSubscription(), 'PRO'),
    ]) {
      test('$name readiness names $plan through the default API', () async {
        late _RecordingApi api;
        final service = StoreSubscriptionService(
          revenueCatGateway: _RevenueCat(),
          useRevenueCat: true,
          apiClientFactory: (binding) => api = _RecordingApi(binding, plan),
          revenueCatEntitlementPollAttempts: 1,
        );
        expect((await start(service)).subscription.plan, plan);
        expect(api.plans, [plan]);
      });
    }

    test('a full plan at tap time is refused before the store opens',
        () async {
      final gateway = _RevenueCat();
      final asked = <String?>[];
      final service = StoreSubscriptionService(
        revenueCatGateway: gateway,
        useRevenueCat: true,
        preparePlanPurchase: (plan) async {
          asked.add(plan);
          throw const ApiException('This plan is full for now.',
              statusCode: 409, code: 'PLAN_SALES_FULL');
        },
        loadSubscription: () async => _subscription(),
        loadPurchaseSubscription: () async => _subscription(),
      );
      await expectLater(
          service.startProSubscription(),
          throwsA(isA<StorePlanSalesClosedException>()
              .having((error) => error.plan, 'plan', 'PRO')
              .having((error) => error.reason, 'reason',
                  PlanSaleClosedReason.full)
              .having((error) => error.message, 'message',
                  planSalesClosedMessage)));
      expect(asked, ['PRO']);
      expect(gateway.buys, isEmpty);
      expect(service.hasPendingConfirmation, isFalse);
    });
  });
}
