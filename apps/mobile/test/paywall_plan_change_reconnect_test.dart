import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/billing/paywall_screen.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

// After a purchase moves a member from the free plan's posting service to
// the paid plans' one (2026-12-01), their channels read
// `reconnectReason: plan_changed`. Once the success dialog closes, the plans
// screen opens Connect channels with its explanation card, then closes so
// whatever opened it reads the channels again. With the switch off (no
// `freePlanPlatforms` in the billing status) nothing after a purchase
// changes and the channels are not even read.

const _changed = [
  SocialConnectionResult(
      platform: 'TIKTOK',
      connected: true,
      reconnectRequired: true,
      reconnectReason: 'plan_changed'),
];
const _unchanged = [
  SocialConnectionResult(platform: 'TIKTOK', connected: true),
];

void _tallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(393, 1500);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

class _Harness {
  var connectionReads = 0;
  var reconnectOpens = 0;
  var opener = 0;
  final paywallClosed = Completer<void>();
}

/// Opens the plans from a home screen, buys Pro (or restores) and closes the
/// success dialog.
Future<_Harness> _buy(
  WidgetTester tester, {
  required bool switchOn,
  List<SocialConnectionResult> connections = _changed,
  bool reconnectAfterPurchase = true,
  bool restore = false,
}) async {
  _tallView(tester);
  final harness = _Harness();
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            key: const ValueKey('open-plans'),
            onPressed: () async {
              harness.opener += 1;
              await Navigator.of(context).push<void>(MaterialPageRoute<void>(
                  builder: (_) => PaywallScreen(
                        service: _Service(switchOn: switchOn),
                        loadSubscription: () async =>
                            _subscription('BASIC', switchOn: switchOn),
                        reconnectAfterPurchase: reconnectAfterPurchase,
                        loadConnections: () async {
                          harness.connectionReads += 1;
                          return connections;
                        },
                        openReconnect: (context) async {
                          harness.reconnectOpens += 1;
                        },
                      )));
              harness.paywallClosed.complete();
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.byKey(const ValueKey('open-plans')));
  await tester.pumpAndSettle();
  final action = restore ? find.text('กู้คืนการซื้อ') : find.text('สมัคร Pro');
  await tester.scrollUntilVisible(action, 250);
  await tester.pumpAndSettle();
  await tester.tap(action);
  await tester.pumpAndSettle();
  final mark = find.byKey(ValueKey(restore
      ? 'paywall-restore-success-mark'
      : 'paywall-subscribe-success-mark'));
  expect(mark, findsOneWidget);
  // Connect channels waits for the member to close the success dialog.
  expect(harness.reconnectOpens, 0);
  await tester.tap(find.descendant(
      of: find.ancestor(of: mark, matching: find.byType(AlertDialog)),
      matching: find.text('ตกลง')));
  await tester.pumpAndSettle();
  return harness;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance.signIn(
        const AuthSession(userId: 'paywall-user', idToken: 'dummy-token'));
  });
  tearDown(PostDeeAuthSessionStore.instance.clear);

  testWidgets(
      'a purchase that changed the posting service opens Connect channels, '
      'then the plans close', (tester) async {
    final harness = await _buy(tester, switchOn: true);
    expect(harness.connectionReads, 1);
    expect(harness.reconnectOpens, 1);
    // Back where the plans were opened from.
    expect(harness.paywallClosed.isCompleted, isTrue);
    expect(find.byType(PaywallScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a restore that changed the posting service does the same',
      (tester) async {
    final harness = await _buy(tester, switchOn: true, restore: true);
    expect(harness.reconnectOpens, 1);
    expect(find.byType(PaywallScreen), findsNothing);
  });

  testWidgets('no plan-changed channel keeps the plans open as before',
      (tester) async {
    final harness =
        await _buy(tester, switchOn: true, connections: _unchanged);
    expect(harness.connectionReads, 1);
    expect(harness.reconnectOpens, 0);
    expect(find.byType(PaywallScreen), findsOneWidget);
  });

  testWidgets('with the switch off the channels are not even read',
      (tester) async {
    final harness = await _buy(tester, switchOn: false);
    expect(harness.connectionReads, 0);
    expect(harness.reconnectOpens, 0);
    expect(find.byType(PaywallScreen), findsOneWidget);
  });

  testWidgets('Connect channels opening the plans explains on its own',
      (tester) async {
    final harness =
        await _buy(tester, switchOn: true, reconnectAfterPurchase: false);
    expect(harness.connectionReads, 0);
    expect(harness.reconnectOpens, 0);
    expect(find.byType(PaywallScreen), findsOneWidget);
  });

  testWidgets('the Basic card names the free plan platforms only when sent',
      (tester) async {
    _tallView(tester);
    await tester.pumpWidget(MaterialApp(
        home: PaywallScreen(
            service: _Service(switchOn: true),
            loadSubscription: () async =>
                _subscription('BASIC', switchOn: true))));
    await tester.pumpAndSettle();
    expect(find.text('โพสต์ได้เฉพาะ TikTok, YouTube Shorts'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(
        home: PaywallScreen(
            key: const ValueKey('off'),
            service: _Service(switchOn: false),
            loadSubscription: () async =>
                _subscription('BASIC', switchOn: false))));
    await tester.pumpAndSettle();
    expect(find.textContaining('โพสต์ได้เฉพาะ'), findsNothing);
  });
}

SubscriptionStatusResult _subscription(String plan, {required bool switchOn}) =>
    SubscriptionStatusResult(
      userId: 'paywall-user',
      plan: plan,
      status: plan == 'BASIC' ? 'INACTIVE' : 'ACTIVE',
      canSchedule: plan != 'BASIC',
      canUseAiCaptions: plan != 'BASIC',
      canUseAnalytics: false,
      freePlanPlatforms: switchOn ? const ['TIKTOK', 'YOUTUBE_SHORTS'] : null,
    );

class _Store implements StoreBillingGateway {
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> ids) async => [];
  @override
  Future<StorePurchasePayload> buySubscription(String id) async =>
      StorePurchasePayload.android(
          productId: id, purchaseToken: 'dummy-receipt');
  @override
  Future<StorePurchasePayload> restoreSubscription(String id) async =>
      StorePurchasePayload.android(
          productId: id, purchaseToken: 'dummy-restore');
}

class _Service extends StoreSubscriptionService {
  _Service({required this.switchOn})
      : super(gateway: _Store(), useRevenueCat: false);
  final bool switchOn;

  StoreSubscriptionVerificationResult get _verified =>
      StoreSubscriptionVerificationResult(
        purchase: StorePurchaseResult(
          provider: 'store',
          platform: 'android',
          productId: 'postdee_pro_monthly',
          verifiedAt: DateTime.parse('2026-12-01T00:00:00.000Z'),
          purchaseToken: 'receipt',
        ),
        subscription: _subscription('PRO', switchOn: switchOn),
      );

  @override
  bool get supportsUnifiedRestore => true;
  @override
  Future<StoreSubscriptionVerificationResult> startProSubscription() async =>
      _verified;
  @override
  Future<StoreSubscriptionVerificationResult> restoreSubscription() async =>
      _verified;
}
