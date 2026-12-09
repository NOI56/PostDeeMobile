import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/config/app_config.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

// Paid extra account sets: GET /billing/extra-account-sets, its refresh, and
// the optional fields on GET /social-connections and GET /billing/subscription.
// A plain test: a widget-test binding would answer every request with 400.

/// Serves [bodies] by "METHOD /path" and records each request line.
Future<(PostDeeApiClient, List<String>, Future<void> Function())> _serve(
    Map<String, Object?> bodies) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final requests = <String>[];
  server.listen((request) async {
    await request.drain<void>();
    final key = '${request.method} ${request.uri.path}';
    requests.add(key);
    final body = bodies[key];
    request.response
      ..statusCode = body == null ? HttpStatus.notFound : HttpStatus.ok
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body ?? {'status': 'error', 'message': 'missing'}));
    await request.response.close();
  });
  final client = PostDeeApiClient(
      baseUrl: 'http://${server.address.address}:${server.port}');
  return (client, requests, () => server.close(force: true));
}

Map<String, Object?> _product(int bought, int total, {bool current = false}) => {
      'productId': 'postdee_extra_sets_${bought}_monthly',
      'boughtSets': bought,
      'totalSets': total,
      'current': current,
    };

final _eligibleBody = <String, Object?>{
  'status': 'ok',
  'enabled': true,
  'eligible': true,
  'ineligibleReason': null,
  'entitlementId': 'extra_account_sets',
  'productIds': AppConfig.extraAccountSetsProductIds,
  'includedSets': 2,
  'boughtSets': 2,
  'paidSets': 2,
  'accountSetLimit': 4,
  'maxSets': 10,
  'maxBoughtSets': 8,
  'subscription': {
    'productId': 'postdee_extra_sets_2_monthly',
    'boughtSets': 2,
    'status': 'ACTIVE',
    'periodEnd': '2026-12-23T00:00:00.000Z',
    'willRenew': true,
    'store': 'TEST_STORE',
  },
  'products': [
    _product(3, 5),
    _product(1, 3),
    _product(2, 4, current: true),
    // Ignored: unknown product, wrong quantity, missing total, duplicate.
    {'productId': 'postdee_pro_monthly', 'boughtSets': 1, 'totalSets': 3},
    {'productId': 'postdee_extra_sets_4_monthly', 'boughtSets': 5, 'totalSets': 7},
    {'productId': 'postdee_extra_sets_5_monthly', 'boughtSets': 5},
    _product(1, 3),
  ],
};

void main() {
  test('the product catalog has nine monthly quantities and its entitlement',
      () {
    expect(AppConfig.extraAccountSetsEntitlementId, 'extra_account_sets');
    expect(AppConfig.extraAccountSetsProductIds, [
      for (var n = 1; n <= 9; n++) 'postdee_extra_sets_${n}_monthly',
    ]);
  });

  test('reads the extra sets answer and refreshes with a POST', () async {
    final (client, requests, close) = await _serve({
      'GET /billing/extra-account-sets': _eligibleBody,
      'POST /billing/extra-account-sets/refresh': {
        ..._eligibleBody,
        'boughtSets': 3,
        'paidSets': 3,
        'accountSetLimit': 5,
      },
    });
    try {
      final status = await client.loadExtraAccountSets();
      expect(status.enabled, isTrue);
      expect(status.eligible, isTrue);
      expect(status.canBuy, isTrue);
      expect(status.ineligibleReason, isNull);
      expect(status.includedSets, 2);
      expect(status.boughtSets, 2);
      expect(status.paidSets, 2);
      expect(status.accountSetLimit, 4);
      expect(status.maxSets, 10);
      expect(status.maxBoughtSets, 8);
      expect(status.unusedPaidSets, 0);
      expect(status.products.map((p) => (p.boughtSets, p.totalSets, p.current)),
          [(1, 3, false), (2, 4, true), (3, 5, false)]);
      expect(status.currentProduct?.productId, 'postdee_extra_sets_2_monthly');
      final subscription = status.subscription!;
      expect(subscription.boughtSets, 2);
      expect(subscription.status, ExtraAccountSetsSubscriptionStatus.active);
      expect(subscription.periodEnd, DateTime.utc(2026, 12, 23));
      expect(subscription.willRenew, isTrue);

      final refreshed = await client.refreshExtraAccountSets();
      expect(refreshed.paidSets, 3);
      expect(refreshed.accountSetLimit, 5);
      expect(requests, [
        'GET /billing/extra-account-sets',
        'POST /billing/extra-account-sets/refresh',
      ]);
    } finally {
      await close();
    }
  });

  test('an ineligible member gets no products and the reason', () async {
    for (final (raw, reason) in [
      ('BASIC_PLAN', ExtraAccountSetsIneligibleReason.basicPlan),
      ('TRIAL_ONLY', ExtraAccountSetsIneligibleReason.trialOnly),
      // Starter cannot buy extra sets since 2026-12-09.
      ('PLAN_LIMIT', ExtraAccountSetsIneligibleReason.planLimit),
      ('AT_MAXIMUM', ExtraAccountSetsIneligibleReason.atMaximum),
      ('DISABLED', ExtraAccountSetsIneligibleReason.disabled),
      ('SOMETHING_NEW', ExtraAccountSetsIneligibleReason.other),
    ]) {
      final status = ExtraAccountSetsStatus.fromJson({
        ..._eligibleBody,
        'eligible': false,
        'ineligibleReason': raw,
        'boughtSets': 0,
        'paidSets': 2,
        'subscription': {
          'productId': 'postdee_extra_sets_2_monthly',
          'boughtSets': 2,
          'status': 'BILLING_ISSUE',
          'periodEnd': '2026-12-23T00:00:00.000Z',
          'willRenew': false,
        },
      });
      expect(status.ineligibleReason, reason, reason: raw);
      expect(status.products, isEmpty);
      expect(status.canBuy, isFalse);
      expect(status.unusedPaidSets, 2);
      expect(status.subscription?.status,
          ExtraAccountSetsSubscriptionStatus.billingIssue);
      expect(status.subscription?.willRenew, isFalse);
    }
  });

  // Release review 2026-12-10: at the maximum the server lists the
  // quantities up to the one paid for now, so the member can lower it.
  test('at the maximum the listed lower quantities can be chosen', () {
    Map<String, Object?> body(List<Object?> products,
            {String status = 'ACTIVE', int paid = 5}) =>
        {
          ..._eligibleBody,
          'eligible': false,
          'ineligibleReason': 'AT_MAXIMUM',
          'includedSets': 1,
          'boughtSets': paid,
          'paidSets': paid,
          'maxSets': 6,
          'subscription': {
            'productId': 'postdee_extra_sets_${paid}_monthly',
            'boughtSets': paid,
            'status': status,
            'periodEnd': '2099-01-01T00:00:00.000Z',
            'willRenew': true,
          },
          'products': products,
        };
    final listed = [
      for (var n = 1; n <= 5; n++) _product(n, n + 1, current: n == 5),
    ];

    final lower = ExtraAccountSetsStatus.fromJson(body(listed));
    expect(lower.eligible, isFalse);
    expect(lower.ineligibleReason, ExtraAccountSetsIneligibleReason.atMaximum);
    expect(lower.products.map((p) => p.boughtSets), [1, 2, 3, 4, 5]);
    expect(lower.lowerOnly, isTrue);
    expect(lower.canBuy, isTrue);
    expect(lower.currentProduct?.boughtSets, 5);

    // Never more than is paid for, even if the answer lists it.
    final above = ExtraAccountSetsStatus.fromJson(
        body([...listed.take(3), _product(4, 5), _product(5, 6)], paid: 3));
    expect(above.products.map((p) => p.boughtSets), [1, 2, 3]);

    // An older server lists nothing, and only the current one leaves
    // nothing to lower.
    for (final products in [<Object?>[], [listed.last]]) {
      final status = ExtraAccountSetsStatus.fromJson(body(products));
      expect(status.lowerOnly, isFalse);
      expect(status.canBuy, isFalse);
    }
    // Only an active subscription is lowered.
    final issue =
        ExtraAccountSetsStatus.fromJson(body(listed, status: 'BILLING_ISSUE'));
    expect(issue.products, isEmpty);
    expect(issue.canBuy, isFalse);
    // Other reasons still carry no products.
    final plan = ExtraAccountSetsStatus.fromJson(
        {...body(listed), 'ineligibleReason': 'PLAN_LIMIT'});
    expect(plan.products, isEmpty);
    expect(plan.lowerOnly, isFalse);
  });

  test('switched off, malformed and mismatched answers never widen anything',
      () {
    final off = ExtraAccountSetsStatus.fromJson(
        {'status': 'ok', 'enabled': false, 'products': [_product(1, 3)]});
    expect(off.enabled, isFalse);
    expect(off.canBuy, isFalse);
    expect(off.ineligibleReason, ExtraAccountSetsIneligibleReason.disabled);
    expect(off.products, isEmpty);

    final wild = ExtraAccountSetsStatus.fromJson({
      ..._eligibleBody,
      'includedSets': 0,
      'boughtSets': 12,
      'paidSets': -1,
      'accountSetLimit': 11,
      'subscription': {
        'productId': 'postdee_extra_sets_2_monthly',
        'boughtSets': 3,
        'status': 'ACTIVE',
      },
    });
    expect(wild.includedSets, 1);
    expect(wild.boughtSets, 0);
    expect(wild.paidSets, 0);
    expect(wild.accountSetLimit, 1);
    expect(wild.subscription, isNull);

    // Another entitlement than the app filters: the app must not sell.
    final otherEntitlement = ExtraAccountSetsStatus.fromJson(
        {..._eligibleBody, 'entitlementId': 'something_else'});
    expect(otherEntitlement.canBuy, isFalse);

    expect(() => ExtraAccountSetsStatus.fromJson({'status': 'ok'}),
        throwsA(isA<ApiException>()));
    expect(
        () => ExtraAccountSetsStatus.fromJson(
            {'status': 'error', 'enabled': true}),
        throwsA(isA<ApiException>()
            .having((e) => e.code, 'code', extraAccountSetsInvalidCode)));
  });

  test('connections carry the extra set fields only while they are on',
      () async {
    Map<String, Object?> set(int number, {bool locked = false}) => {
          'setNumber': number,
          'locked': locked,
          'primary': number == 1,
          'connections': [
            {'platform': 'TIKTOK', 'connected': false}
          ],
        };
    final (client, _, close) = await _serve({
      'GET /social-connections': {
        'status': 'ok',
        'connections': [
          {'platform': 'TIKTOK', 'connected': false}
        ],
        'multiAccountEnabled': true,
        'accountSetLimit': 10,
        'accountSetMax': 10,
        'accountSetIncluded': 3,
        'accountSetBought': 7,
        'extraSetsPurchasable': false,
        'accountSets': [for (var n = 1; n <= 10; n++) set(n)],
        'cleanupWarnings': [
          {
            'setNumber': 9,
            'reason': 'extra_set_ended',
            'deleteAfter': '2026-11-26T12:00:00.000Z'
          }
        ],
      },
      'POST /social-connections/refresh': {
        'status': 'ok',
        'connections': [
          {'platform': 'TIKTOK', 'connected': false}
        ],
        'multiAccountEnabled': true,
        'accountSetLimit': 2,
        'accountSetMax': 3,
        'accountSets': [set(1), set(2), set(3, locked: true)],
      },
    });
    try {
      final on = await client.listSocialConnections() as SocialConnectionList;
      expect(on.extraSetsEnabled, isTrue);
      expect(on.accountSetLimit, 10);
      expect(on.accountSetMax, 10);
      expect(on.accountSetIncluded, 3);
      expect(on.accountSetBought, 7);
      expect(on.extraSetsPurchasable, isFalse);
      expect(on.accountSets.map((s) => s.setNumber),
          [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
      expect(on.cleanupWarnings.single.reason,
          SocialAccountSetCleanupReason.extraSetEnded);

      final off =
          await client.refreshSocialConnections() as SocialConnectionList;
      expect(off.extraSetsEnabled, isFalse);
      expect(off.accountSetIncluded, isNull);
      expect(off.accountSetBought, isNull);
      expect(off.extraSetsPurchasable, isFalse);
      expect(off.accountSetMax, 3);
    } finally {
      await close();
    }
  });

  test('the billing subscription reads the optional extra set counts', () {
    final base = <String, Object?>{
      'userId': 'owner',
      'plan': 'PRO',
      'status': 'ACTIVE',
      'canSchedule': true,
      'canUseAiCaptions': true,
      'canUseAnalytics': false,
      'socialAccountSets': 4,
      'socialAccountSetsByPlan': {'BASIC': 1, 'STARTER': 1, 'PRO': 2, 'BUSINESS': 3},
    };
    final on = SubscriptionStatusResult.fromJson({
      ...base,
      'socialAccountSetsIncluded': 2,
      'socialAccountSetsBought': 2,
      'socialAccountSetsMax': 10,
      'extraAccountSetsAvailable': true,
    });
    expect(on.socialAccountSets, 4);
    expect(on.socialAccountSetsIncluded, 2);
    expect(on.socialAccountSetsBought, 2);
    expect(on.socialAccountSetsMax, 10);
    expect(on.extraAccountSetsAvailable, isTrue);
    expect(on.socialAccountSetsByPlan?['PRO'], 2);

    final off = SubscriptionStatusResult.fromJson(base);
    expect(off.socialAccountSetsIncluded, isNull);
    expect(off.socialAccountSetsBought, isNull);
    expect(off.socialAccountSetsMax, isNull);
    expect(off.extraAccountSetsAvailable, isFalse);
    expect(off.extraAccountSetsByPlan, isNull);
  });

  test('the billing subscription reads the extra sets each plan may buy', () {
    final base = <String, Object?>{
      'userId': 'owner',
      'plan': 'STARTER',
      'status': 'ACTIVE',
      'canSchedule': true,
      'canUseAiCaptions': true,
      'canUseAnalytics': false,
    };
    final caps = SubscriptionStatusResult.fromJson({
      ...base,
      'extraAccountSetsByPlan': {
        'BASIC': 0,
        'STARTER': 0,
        'PRO': 1,
        'BUSINESS': 5,
      },
    });
    // 0 is a real answer: that plan cannot buy.
    expect(caps.extraAccountSetsByPlan,
        {'BASIC': 0, 'STARTER': 0, 'PRO': 1, 'BUSINESS': 5});

    // Malformed entries and unknown plans are dropped, never widened.
    final odd = SubscriptionStatusResult.fromJson({
      ...base,
      'extraAccountSetsByPlan': {
        'BASIC': -1,
        'STARTER': '0',
        'PRO': 1,
        'BUSINESS': 12,
        'ENTERPRISE': 3,
      },
    });
    expect(odd.extraAccountSetsByPlan, {'PRO': 1});

    for (final raw in [null, 'all', <String, Object?>{}, {'PRO': 1.5}]) {
      final result = SubscriptionStatusResult.fromJson(
          {...base, 'extraAccountSetsByPlan': raw});
      expect(result.extraAccountSetsByPlan, isNull, reason: '$raw');
    }
  });
}
