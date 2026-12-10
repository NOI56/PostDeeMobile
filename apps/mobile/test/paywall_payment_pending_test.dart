import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/billing/paywall_screen.dart';
import 'package:postdee_mobile/features/billing/store_addon_service.dart';
import 'package:postdee_mobile/features/billing/store_payment_pending.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/line_break_expectations.dart';

// Launch audit 2026-12-08, B8: a pay-later purchase (a convenience store in
// Japan or Southeast Asia) showed a red "your previous payment is still
// pending, do not buy again" even on a first purchase, with no way to check.
// It is now a calm note that the plan starts once the store has the money,
// with a "check again" button. Outside review 2026-12-10: the note now
// survives reopening the app (kept on the phone for 7 days), and a second
// purchase asks first instead of being blocked (owner: warn, never block).

const _owner = 'pay-later-owner';

SubscriptionStatusResult _plan(String name) => SubscriptionStatusResult(
    userId: _owner,
    plan: name,
    status: name == 'BASIC' ? 'INACTIVE' : 'ACTIVE',
    canSchedule: name != 'BASIC',
    canUseAiCaptions: name != 'BASIC',
    canUseAnalytics: false);

StoreSubscriptionVerificationResult _verified(String plan) =>
    StoreSubscriptionVerificationResult(
      purchase: StorePurchaseResult(
          provider: 'store',
          platform: 'ANDROID',
          productId: 'postdee_${plan.toLowerCase()}_monthly',
          verifiedAt: DateTime.utc(2026, 12, 8),
          purchaseToken: 'fake-receipt'),
      subscription: _plan(plan),
    );

class _NoCheckoutGateway implements StoreBillingGateway {
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> ids) async =>
      const [];
  @override
  Future<StorePurchasePayload> buySubscription(String id) async =>
      throw StateError('A screen test must use its injected fake operation');
  @override
  Future<StorePurchasePayload> restoreSubscription(String id) async =>
      throw StateError('A screen test must use its injected fake operation');
}

class _Subscription extends StoreSubscriptionService {
  _Subscription(PostDeeAuthSessionStore sessions)
      : super(
            gateway: _NoCheckoutGateway(),
            useRevenueCat: false,
            sessionStore: sessions);
  final calls = <String>[];
  Future<StoreSubscriptionVerificationResult> Function()? restore;

  @override
  bool get supportsUnifiedRestore => true;
  @override
  bool get hasPendingConfirmation => false;
  @override
  Future<List<StoreProductInfo>> loadPaidProducts() async => [
        StoreProductInfo(
            id: starterProductId,
            title: 'Starter',
            description: '',
            price: '¥1,200'),
        StoreProductInfo(
            id: productId, title: 'Pro', description: '', price: '¥1,800'),
      ];
  @override
  Future<StoreSubscriptionVerificationResult> startProSubscription() {
    calls.add('pro');
    return Future.error(const StoreSubscriptionPaymentPendingException());
  }

  @override
  Future<StoreSubscriptionVerificationResult> startStarterSubscription() {
    calls.add('starter');
    return Future.error(const StoreSubscriptionPaymentPendingException());
  }

  @override
  Future<StoreSubscriptionVerificationResult> restoreSubscription() {
    calls.add('restore');
    return restore?.call() ?? Future.value(_verified('PRO'));
  }
}

class _Addon extends StoreAddonService {
  _Addon(PostDeeAuthSessionStore sessions) : super(sessionStore: sessions);
  @override
  bool get supportsPlatform => false;
  @override
  bool get hasPendingPurchase => false;
}

class _Fixture {
  final sessions = PostDeeAuthSessionStore(
      initialSession: const AuthSession(userId: _owner, idToken: 'token'));
  late final service = _Subscription(sessions);
  late final addon = _Addon(sessions);
  final subscribed = <String>[];
  String plan = 'BASIC';

  Widget app({String languageCode = 'en', Key? key}) {
    AppTheme.applyThemeMode(ThemeMode.light);
    return MaterialApp(
      locale: Locale(languageCode),
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!),
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: PaywallScreen(
          key: key ?? const ValueKey('pay-later'),
          sessionStore: sessions,
          service: service,
          addonService: addon,
          loadSubscription: () async => _plan(plan),
          onSubscribed: subscribed.add),
    );
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tapVisible(WidgetTester tester, Finder action) async {
  if (action.evaluate().isEmpty) {
    // The action may sit above the current position: search from the top.
    await _top(tester);
  }
  if (action.evaluate().isEmpty) {
    await tester.scrollUntilVisible(action, 300,
        scrollable: find.byType(Scrollable).last);
  }
  await tester.ensureVisible(action);
  await tester.pumpAndSettle();
  await tester.tap(action);
  await tester.pumpAndSettle();
}

/// Back to the top, where the status rows sit above the plans.
Future<void> _top(WidgetTester tester) async {
  await tester.fling(
      find.byType(Scrollable).last, const Offset(0, 3000), 3000);
  await tester.pumpAndSettle();
}

Future<void> _buyProPayLater(WidgetTester tester, _Fixture fixture,
    {String languageCode = 'en'}) async {
  await tester.pumpWidget(fixture.app(languageCode: languageCode));
  await tester.pumpAndSettle();
  await _tapVisible(
      tester, find.text(languageCode == 'th' ? 'สมัคร Pro' : 'Subscribe Pro'));
  await _top(tester);
}

const _pendingEnglish =
    'Waiting for the app store to confirm your payment. Your plan starts once it is paid. No need to buy again.';
const _pendingThai =
    'รอร้านค้าแอปยืนยันการชำระเงิน แพ็กเกจจะเริ่มเมื่อชำระเงินแล้ว ไม่ต้องซื้อซ้ำ';
const _stillPendingEnglish =
    'The app store has not received your payment yet. Your plan starts once it is paid.';

void main() {
  late _Fixture fixture;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    StorePaymentPendingNotes.resetForTest();
    fixture = _Fixture();
  });
  tearDown(StorePaymentPendingNotes.resetForTest);

  testWidgets('a first pay-later purchase is a calm note, not an error',
      (tester) async {
    await _buyProPayLater(tester, fixture);

    expect(fixture.service.calls, ['pro']);
    expect(_key('paywall-payment-pending'), findsOneWidget);
    expect(findDisplayText(_pendingEnglish), findsOneWidget);
    expect(_key('paywall-recheck-payment'), findsOneWidget);
    expect(find.text('Check again'), findsOneWidget);
    // No red "previous payment" toast.
    expect(find.byType(SnackBar), findsNothing);
    expect(find.textContaining('last payment'), findsNothing);
    expect(fixture.subscribed, isEmpty);
  });

  testWidgets('Thai copy', (tester) async {
    await _buyProPayLater(tester, fixture, languageCode: 'th');
    expect(findDisplayText(_pendingThai), findsOneWidget);
    expect(find.text('ตรวจสอบอีกครั้ง'), findsOneWidget);
    expect(find.textContaining('ครั้งก่อน'), findsNothing);
  });

  testWidgets('a second purchase while the payment is pending asks first',
      (tester) async {
    await _buyProPayLater(tester, fixture);
    await _tapVisible(tester, find.text('Subscribe Starter'));
    expect(_key('paywall-payment-pending-warning'), findsOneWidget);
    expect(find.text('A plan is waiting for payment'), findsOneWidget);
    expect(
        findDisplayText(
            'Your Pro plan is still waiting for a pay-later payment. If you buy now and also pay the first one later, you may be charged twice.'),
        findsOneWidget);

    // Cancel: nothing is bought.
    await tester.tap(_key('paywall-payment-pending-cancel'));
    await tester.pumpAndSettle();
    expect(_key('paywall-payment-pending-warning'), findsNothing);
    expect(fixture.service.calls, ['pro']);

    // Buy anyway: the member decides, nothing is blocked.
    await _tapVisible(tester, find.text('Subscribe Starter'));
    await tester.tap(_key('paywall-payment-pending-buy'));
    await tester.pumpAndSettle();
    expect(fixture.service.calls, ['pro', 'starter']);
  });

  testWidgets('Thai warning copy', (tester) async {
    await _buyProPayLater(tester, fixture, languageCode: 'th');
    await _tapVisible(tester, find.text('สมัคร Starter'));
    expect(find.text('มีแพ็กเกจที่รอชำระเงินอยู่'), findsOneWidget);
    expect(
        findDisplayText(
            'แพ็กเกจ Pro ที่เลือกจ่ายทีหลังยังรอชำระเงินอยู่ ถ้าซื้อตอนนี้แล้วไปจ่ายรายการแรกภายหลังด้วย อาจถูกเก็บเงินซ้ำ'),
        findsOneWidget);
    expect(find.text('ซื้อต่อ'), findsOneWidget);
    expect(find.text('ยกเลิก'), findsOneWidget);
  });

  testWidgets('the note survives reopening the app', (tester) async {
    await _buyProPayLater(tester, fixture);
    // A new app session: memory is gone, the phone kept the note.
    await tester.pumpWidget(const SizedBox());
    StorePaymentPendingNotes.resetForTest();
    expect(StorePaymentPendingNotes.planFor(_owner), isNull);
    await tester.pumpWidget(fixture.app(key: const ValueKey('reopened')));
    await tester.pumpAndSettle();
    await _top(tester);
    expect(_key('paywall-payment-pending'), findsOneWidget);
    expect(StorePaymentPendingNotes.planFor(_owner), 'PRO');

    await _tapVisible(tester, find.text('Subscribe Starter'));
    expect(_key('paywall-payment-pending-warning'), findsOneWidget);
    expect(fixture.service.calls, ['pro']);
  });

  testWidgets('a kept note ends after seven days', (tester) async {
    var now = DateTime.utc(2026, 12, 10, 9);
    StorePaymentPendingNotes.resetForTest(now: () => now);
    await _buyProPayLater(tester, fixture);
    await tester.pumpWidget(const SizedBox());

    now = now.add(const Duration(days: 7));
    StorePaymentPendingNotes.resetForTest(now: () => now);
    await tester.pumpWidget(fixture.app(key: const ValueKey('week-later')));
    await tester.pumpAndSettle();
    await _top(tester);
    expect(_key('paywall-payment-pending'), findsNothing);
    await _tapVisible(tester, find.text('Subscribe Starter'));
    expect(_key('paywall-payment-pending-warning'), findsNothing);
    expect(fixture.service.calls, ['pro', 'starter']);
  });

  testWidgets('a kept note clears once the paid plan loads', (tester) async {
    await _buyProPayLater(tester, fixture);
    await tester.pumpWidget(const SizedBox());
    StorePaymentPendingNotes.resetForTest();
    fixture.plan = 'PRO';
    await tester.pumpWidget(fixture.app(key: const ValueKey('paid')));
    await tester.pumpAndSettle();
    expect(_key('paywall-payment-pending'), findsNothing);
    expect(StorePaymentPendingNotes.planFor(_owner), isNull);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('postdee_store_payment_pending_v1'), isNull);
  });

  test('account deletion forgets the kept note', () async {
    StorePaymentPendingNotes.note(_owner, 'pro');
    StorePaymentPendingNotes.note('another-owner', 'starter');
    // The notes are written to the phone in the background.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await StorePaymentPendingNotes.forget(_owner);
    StorePaymentPendingNotes.resetForTest();
    await StorePaymentPendingNotes.restore();
    expect(StorePaymentPendingNotes.planFor(_owner), isNull);
    expect(StorePaymentPendingNotes.planFor('another-owner'), 'STARTER');
  });

  test('a damaged saved value reads as no note', () async {
    SharedPreferences.setMockInitialValues(
        {'postdee_store_payment_pending_v1': '{not json'});
    StorePaymentPendingNotes.resetForTest();
    await StorePaymentPendingNotes.restore();
    expect(StorePaymentPendingNotes.planFor(_owner), isNull);
    StorePaymentPendingNotes.note(_owner, 'pro');
    expect(StorePaymentPendingNotes.planFor(_owner), 'PRO');
  });

  testWidgets('check again confirms the plan once the store has the money',
      (tester) async {
    await _buyProPayLater(tester, fixture);
    await _tapVisible(tester, _key('paywall-recheck-payment'));

    expect(fixture.service.calls, ['pro', 'restore']);
    expect(_key('paywall-payment-pending'), findsNothing);
    expect(find.text('Purchase confirmed'), findsOneWidget);
    expect(fixture.subscribed, ['pro']);
    expect(StorePaymentPendingNotes.planFor(_owner), isNull);
  });

  testWidgets('check again before paying says it is still waiting',
      (tester) async {
    fixture.service.restore = () async =>
        throw const StoreSubscriptionException('ไม่พบการซื้อที่กู้คืนได้');
    await _buyProPayLater(tester, fixture);
    await _tapVisible(tester, _key('paywall-recheck-payment'));

    expect(fixture.service.calls, ['pro', 'restore']);
    expect(_key('paywall-payment-pending'), findsOneWidget);
    expect(findDisplayText(_stillPendingEnglish), findsOneWidget);
    expect(find.text('No purchase to restore was found.'), findsNothing);
    expect(fixture.subscribed, isEmpty);
  });

  testWidgets('an upgrade still waiting is not settled by the older plan',
      (tester) async {
    fixture.plan = 'STARTER';
    fixture.service.restore = () async => _verified('STARTER');
    await _buyProPayLater(tester, fixture);
    expect(_key('paywall-payment-pending'), findsOneWidget);

    await _tapVisible(tester, _key('paywall-recheck-payment'));
    expect(_key('paywall-payment-pending'), findsOneWidget);
    expect(findDisplayText(_stillPendingEnglish), findsOneWidget);
    expect(fixture.subscribed, isEmpty);
  });

  testWidgets('the note clears when the plans load with the paid plan',
      (tester) async {
    StorePaymentPendingNotes.note(_owner, 'pro');
    fixture.plan = 'PRO';
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    expect(_key('paywall-payment-pending'), findsNothing);
    expect(StorePaymentPendingNotes.planFor(_owner), isNull);
  });
}
