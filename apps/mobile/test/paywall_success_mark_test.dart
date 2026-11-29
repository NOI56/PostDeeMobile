import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/billing/paywall_screen.dart';
import 'package:postdee_mobile/features/billing/store_addon_service.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:postdee_mobile/features/shared/postdee_success_mark.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _subscribeMark = ValueKey('paywall-subscribe-success-mark');
const _restoreMark = ValueKey('paywall-restore-success-mark');
const _topUpMark = ValueKey('paywall-topup-success-mark');

double _scale(WidgetTester tester, Key key) => tester
    .widget<Transform>(find
        .descendant(of: find.byKey(key), matching: find.byType(Transform))
        .first)
    .transform
    .entry(0, 0);

Widget _app(Widget home, {bool reduceMotion = false}) => MaterialApp(
      builder: (context, child) => MediaQuery(
        data:
            MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
      home: home,
    );

void _tallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(393, 1500);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// Opens the paywall with a store service whose purchase, restore or recheck
/// waits for [completion], taps [operation] and returns once the progress
/// dialog is up.
Future<void> _startBilling(
  WidgetTester tester,
  String operation,
  Completer<StoreSubscriptionVerificationResult> completion, {
  bool reduceMotion = false,
}) async {
  _tallView(tester);
  await tester.pumpWidget(_app(
    PaywallScreen(
      service: _DeferredBillingService(operation, completion),
      loadSubscription: () async => _subscription(plan: 'BASIC'),
    ),
    reduceMotion: reduceMotion,
  ));
  await tester.pumpAndSettle();
  final action = operation == 'buy'
      ? find.text('สมัคร Pro')
      : operation == 'restore'
          ? find.text('กู้คืนการซื้อ')
          : find.byKey(const ValueKey('paywall-retry-purchase'));
  await tester.scrollUntilVisible(action, 250);
  await tester.pumpAndSettle();
  await tester.tap(action);
  await tester.pump();
}

/// Lets the result reach the screen and the success dialog mount, without
/// letting the mark settle.
Future<void> _showResult(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 16));
}

Future<void> _expectLandsAndCloses(
  WidgetTester tester,
  Key mark, {
  required String title,
  required String body,
}) async {
  expect(find.byKey(mark), findsOneWidget);
  expect(_scale(tester, mark), lessThan(1));
  final dialog = find.ancestor(
      of: find.byKey(mark), matching: find.byType(AlertDialog));
  expect(dialog, findsOneWidget);
  expect(find.descendant(of: dialog, matching: find.text(title)),
      findsOneWidget);
  final bodyText =
      find.descendant(of: dialog, matching: find.text(body));
  expect(bodyText, findsOneWidget);
  expect(tester.widget<Text>(bodyText).textAlign, TextAlign.center);
  final circle = find
      .descendant(of: find.byKey(mark), matching: find.byType(Container))
      .first;
  // Layout size, which the landing scale does not change.
  expect(tester.getSize(circle), const Size.square(64));
  final circleCenter = tester.getCenter(circle);
  // The mark is centred over the centred title.
  expect(circleCenter.dx, closeTo(tester.getCenter(dialog).dx, 1));

  await tester.pumpAndSettle();
  expect(_scale(tester, mark), 1);
  expect(tester.getSize(circle), const Size.square(64));
  expect(tester.getCenter(circle), circleCenter);

  await tester.tap(find.descendant(of: dialog, matching: find.text('ตกลง')));
  await tester.pumpAndSettle();
  expect(find.byKey(mark), findsNothing);
  expect(find.text(title), findsNothing);
  expect(tester.takeException(), isNull);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(
      userId: 'paywall-user',
      idToken: 'dummy-paywall-token',
    ));
  });
  tearDown(PostDeeAuthSessionStore.instance.clear);

  testWidgets('a confirmed subscription lands the success mark',
      (tester) async {
    final completion = Completer<StoreSubscriptionVerificationResult>();
    await _startBilling(tester, 'buy', completion);
    completion.complete(_verified(plan: 'PRO'));
    await _showResult(tester);
    await _expectLandsAndCloses(tester, _subscribeMark,
        title: 'สมัคร Pro สำเร็จ',
        body: 'ปลดล็อกฟีเจอร์ของแพ็กเกจเรียบร้อยแล้ว');
  });

  testWidgets('a restored purchase lands the success mark', (tester) async {
    final completion = Completer<StoreSubscriptionVerificationResult>();
    await _startBilling(tester, 'restore', completion);
    completion.complete(_verified(plan: 'PRO'));
    await _showResult(tester);
    await _expectLandsAndCloses(tester, _restoreMark,
        title: 'กู้คืนการซื้อสำเร็จ',
        body: 'คืนสิทธิ์แพ็กเกจ PRO เรียบร้อยแล้ว');
  });

  testWidgets('a confirmed pending purchase lands the restore mark',
      (tester) async {
    final completion = Completer<StoreSubscriptionVerificationResult>();
    await _startBilling(tester, 'retry', completion);
    completion.complete(_verified(plan: 'PRO'));
    await _showResult(tester);
    await _expectLandsAndCloses(tester, _restoreMark,
        title: 'ยืนยันการซื้อสำเร็จ',
        body: 'คืนสิทธิ์แพ็กเกจ PRO เรียบร้อยแล้ว');
  });

  testWidgets('a confirmed pending top-up lands the success mark',
      (tester) async {
    await tester.pumpWidget(_app(PaywallScreen(
        service:
            StoreSubscriptionService(gateway: _Store(), useRevenueCat: false),
        addonService: _Addon(),
        loadSubscription: () async => _subscription(plan: 'PRO'))));
    await tester.pumpAndSettle();
    // Packs are no longer sold; a purchase already charged is confirmed.
    final buy = find.byKey(const ValueKey('paywall-retry-addon'));
    await tester.scrollUntilVisible(buy, 400);
    await tester.ensureVisible(buy);
    await tester.pumpAndSettle();
    await tester.tap(buy);
    for (var i = 0; i < 20 && find.byKey(_topUpMark).evaluate().isEmpty; i++) {
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 16));
    await _expectLandsAndCloses(tester, _topUpMark,
        title: 'เติมเครดิตสำเร็จ',
        body: 'เพิ่มเครดิตโพสต์ 100 เครดิต และเครดิต AI 50 เครดิตแล้ว '
            'เครดิตซื้อเพิ่มไม่หมดอายุ และจะใช้เครดิตรายเดือนก่อน');
  });

  testWidgets('a plan change that waits for renewal shows no success mark',
      (tester) async {
    final completion = Completer<StoreSubscriptionVerificationResult>();
    await _startBilling(tester, 'buy', completion);
    completion.complete(_verified(
        plan: 'BASIC', timing: SubscriptionChangeTiming.nextRenewal));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('paywall-change-scheduled-dialog')),
        findsOneWidget);
    expect(find.text('ตั้งเปลี่ยนแพ็กเกจแล้ว'), findsOneWidget);
    expect(find.byType(PostDeeSuccessMark), findsNothing);
  });

  testWidgets('reduced motion shows the settled mark at once',
      (tester) async {
    final completion = Completer<StoreSubscriptionVerificationResult>();
    await _startBilling(tester, 'buy', completion, reduceMotion: true);
    completion.complete(_verified(plan: 'PRO'));
    await _showResult(tester);
    expect(find.byKey(_subscribeMark), findsOneWidget);
    expect(_scale(tester, _subscribeMark), 1);
    expect(
        tester
            .widget<Align>(find.descendant(
                of: find.byKey(_subscribeMark),
                matching: find.byWidgetPredicate(
                    (widget) =>
                    widget is Align &&
                    widget.alignment == Alignment.centerLeft &&
                    widget.widthFactor != null)))
            .widthFactor,
        1);
  });
}

StoreSubscriptionVerificationResult _verified({
  required String plan,
  SubscriptionChangeTiming timing = SubscriptionChangeTiming.immediate,
}) =>
    StoreSubscriptionVerificationResult(
      purchase: StorePurchaseResult(
        provider: 'store',
        platform: 'android',
        productId: 'postdee_pro_monthly',
        verifiedAt: DateTime.parse('2026-07-15T00:00:00.000Z'),
        purchaseToken: 'receipt',
      ),
      subscription: _subscription(plan: plan),
      changeTiming: timing,
    );

SubscriptionStatusResult _subscription({required String plan}) =>
    SubscriptionStatusResult(
      userId: 'paywall-user',
      plan: plan,
      status: plan == 'BASIC' ? 'INACTIVE' : 'ACTIVE',
      canSchedule: plan != 'BASIC',
      canUseAiCaptions: plan != 'BASIC',
      canUseAnalytics: plan == 'PRO',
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

class _DeferredBillingService extends StoreSubscriptionService {
  _DeferredBillingService(this.operation, this.completion)
      : super(gateway: _Store(), useRevenueCat: false);
  final String operation;
  final Completer<StoreSubscriptionVerificationResult> completion;

  @override
  bool get supportsUnifiedRestore => true;
  @override
  bool get hasPendingConfirmation => operation == 'retry';
  @override
  Future<StoreSubscriptionVerificationResult> startProSubscription() =>
      completion.future;
  @override
  Future<StoreSubscriptionVerificationResult> restoreSubscription() =>
      completion.future;
  @override
  Future<StoreSubscriptionVerificationResult> retryPendingConfirmation() =>
      completion.future;
}

class _Addon extends StoreAddonService {
  var _pending = true;
  @override
  bool get supportsPlatform => true;
  @override
  bool get hasPendingPurchase => _pending;
  @override
  Future<AddonConfirmationResult> retryPendingPurchase() async {
    _pending = false;
    return purchase();
  }
  @override
  Future<AddonCatalogResult> loadCatalog() async => const AddonCatalogResult(
      enabled: true,
      eligible: true,
      productId: 'postdee_post100_caption50',
      postUnits: 100,
      aiCaptions: 50,
      priceThb: 49,
      policyVersion: 2,
      creditsExpire: false,
      expiresAt: null,
      purchasedPacks: 0,
      addonPostUnits: 0,
      addonAiCaptions: 0);
  @override
  Future<StoreProductInfo?> loadProduct(AddonCatalogResult catalog) async =>
      const StoreProductInfo(
          id: 'postdee_post100_caption50',
          title: 'Pack',
          description: '',
          price: '€1.49');
  @override
  Future<AddonConfirmationResult> purchase() async =>
      const AddonConfirmationResult(
          confirmed: true,
          transactionId: 'txn-1',
          postUnits: 100,
          aiCaptions: 50,
          policyVersion: 2,
          creditsExpire: false,
          expiresAt: null);
}
