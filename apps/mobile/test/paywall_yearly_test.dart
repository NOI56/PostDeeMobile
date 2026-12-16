import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/billing/paywall_screen.dart';
import 'package:postdee_mobile/features/billing/store_addon_service.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:postdee_mobile/features/legal/legal_document_screen.dart';

const _owner = 'yearly-paywall-owner';
const _starterMonthly = 'postdee_starter_monthly';
const _proMonthly = 'postdee_pro_monthly';
const _businessMonthly = 'postdee_business_monthly';
const _starterYearly = 'postdee_starter_yearly';
const _proYearly = 'postdee_pro_yearly';
const _businessYearly = 'postdee_business_yearly';

StoreProductInfo _quote(String id, String price, double amount,
        {String? currency = 'THB', String period = 'P1M', String? perMonth}) =>
    StoreProductInfo(
        id: id,
        title: 'Store $id',
        description: '',
        price: price,
        amount: amount,
        currencyCode: currency,
        subscriptionPeriod: period,
        pricePerMonth: perMonth);

SubscriptionStatusResult _status(String plan,
        {String? purchasedPlan, bool businessOffered = false}) =>
    SubscriptionStatusResult(
        userId: _owner,
        plan: plan,
        status: 'ACTIVE',
        purchasedPlan: purchasedPlan,
        businessPlanAvailable: businessOffered,
        monthlyPostLimit: 3,
        maxProfileLinks: 2,
        canSchedule: plan != 'BASIC',
        canUseAiCaptions: plan != 'BASIC',
        canUseAnalytics: false);

class _Gateway implements StoreBillingGateway {
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> ids) async => [];
  @override
  Future<StorePurchasePayload> buySubscription(String id) async =>
      throw StateError('Unexpected native checkout');
  @override
  Future<StorePurchasePayload> restoreSubscription(String id) async =>
      throw StateError('Unexpected native restore');
}

/// A change-capable billing service with controlled store metadata. Every
/// paid purchase must go through [startSubscription].
class _Billing extends StoreSubscriptionService {
  _Billing(PostDeeAuthSessionStore sessions, this.currentStatus)
      : super(
            sessionStore: sessions, gateway: _Gateway(), useRevenueCat: false);

  final SubscriptionStatusResult Function() currentStatus;
  bool yearlySupported = true;
  bool businessSupported = false;
  String? currentProductId;
  int currentProductReads = 0;
  int yearlyReads = 0;
  String? monthlyCurrency = 'THB';
  late List<StoreProductInfo> yearlyQuotes = [
    _quote(_starterYearly, '฿1,990', 1990, period: 'P1Y', perMonth: '฿165.83'),
    _quote(_proYearly, '฿2,990', 2990, period: 'P1Y', perMonth: '฿249.17'),
    _quote(_businessYearly, '฿3,990', 3990,
        period: 'P1Y', perMonth: '฿332.50'),
  ];
  final operations = <String>[];
  SubscriptionChangeTiming timing = SubscriptionChangeTiming.immediate;
  Object? purchaseError;
  bool pending = false;

  @override
  bool get hasPendingConfirmation => pending;

  @override
  Future<StoreSubscriptionVerificationResult> retryPendingConfirmation() async {
    operations.add('retry');
    pending = false;
    return StoreSubscriptionVerificationResult(
        purchase: StorePurchaseResult(
            provider: 'revenuecat',
            platform: 'ANDROID',
            productId: _proYearly,
            verifiedAt: DateTime.utc(2026, 11, 14)),
        subscription: currentStatus(),
        changeTiming: timing);
  }

  @override
  bool get supportsYearlySubscriptions => yearlySupported;
  /// The store can replace a subscription; follows [yearlySupported] unless
  /// a test sets it.
  bool? changeSupported;

  @override
  bool get supportsInAppDowngrade => changeSupported ?? yearlySupported;
  @override
  bool get supportsBusinessSubscriptions => businessSupported;

  @override
  Future<List<StoreProductInfo>> loadPaidProducts() async => [
        _quote(_starterMonthly, '฿199', 199, currency: monthlyCurrency),
        _quote(_proMonthly, '฿299', 299, currency: monthlyCurrency),
      ];

  @override
  Future<StoreProductInfo?> loadBusinessProduct() async =>
      _quote(_businessMonthly, '฿399', 399, currency: monthlyCurrency);

  @override
  Future<List<StoreProductInfo>> loadYearlyProducts(
      {bool includeBusiness = false}) async {
    yearlyReads++;
    if (!yearlySupported) return const [];
    return [
      for (final quote in yearlyQuotes)
        if (includeBusiness || quote.id != _businessYearly) quote,
    ];
  }

  @override
  Future<String?> loadCurrentSubscriptionProductId() async {
    currentProductReads++;
    return currentProductId;
  }

  @override
  Future<StoreSubscriptionVerificationResult> startSubscription(
      String productId) async {
    operations.add(productId);
    final error = purchaseError;
    if (error != null) throw error;
    final target = readSubscriptionProduct(productId)!;
    final subscription = timing == SubscriptionChangeTiming.nextRenewal
        ? currentStatus()
        : _status(target.plan, purchasedPlan: target.plan);
    return StoreSubscriptionVerificationResult(
        purchase: StorePurchaseResult(
            provider: 'revenuecat',
            platform: 'ANDROID',
            productId: productId,
            verifiedAt: DateTime.utc(2026, 11, 14)),
        subscription: subscription,
        changeTiming: timing);
  }

  Never _legacy(String plan) =>
      throw StateError('Legacy $plan checkout must not run');
  @override
  Future<StoreSubscriptionVerificationResult> startStarterSubscription() =>
      _legacy('starter');
  @override
  Future<StoreSubscriptionVerificationResult> startProSubscription() =>
      _legacy('pro');
  @override
  Future<StoreSubscriptionVerificationResult> purchaseBusiness() =>
      _legacy('business');
}

class _Addons extends StoreAddonService {
  _Addons(PostDeeAuthSessionStore sessions) : super(sessionStore: sessions);
  @override
  bool get hasPendingPurchase => false;
  @override
  Future<AddonCatalogResult> loadCatalog() async => const AddonCatalogResult(
      enabled: false,
      eligible: false,
      productId: 'postdee_post100_caption50',
      postUnits: 100,
      aiCaptions: 50,
      priceThb: 49,
      policyVersion: 2,
      creditsExpire: false,
      purchasedPacks: 0);
}

class _Fixture {
  _Fixture({this.plan = 'BASIC', this.purchasedPlan, this.businessOffered = false});

  String plan;
  String? purchasedPlan;
  bool businessOffered;
  final sessions = PostDeeAuthSessionStore(
      initialSession:
          const AuthSession(userId: _owner, idToken: 'fixture-token'));
  late final billing = _Billing(sessions, () => status);
  late final addons = _Addons(sessions);
  final subscribed = <String>[];

  SubscriptionStatusResult get status => _status(plan,
      purchasedPlan: purchasedPlan, businessOffered: businessOffered);

  Widget app({String language = 'th', double scale = 1}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: Locale(language),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate
      ],
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale), disableAnimations: true),
          child: child!),
      home: PaywallScreen(
          sessionStore: sessions,
          service: billing,
          addonService: addons,
          onSubscribed: subscribed.add,
          loadSubscription: () async => status));

  void dispose() => sessions.dispose();
}

/// A paid member billed through the store for [plan] with [productId].
_Fixture _member(String plan, String productId, {bool business = false}) {
  final fixture = _Fixture(
      plan: plan, purchasedPlan: plan, businessOffered: business);
  fixture.billing
    ..currentProductId = productId
    ..businessSupported = business;
  return fixture;
}

Finder _key(String value) => find.byKey(ValueKey(value));

const _names = {
  'basic': 'Basic',
  'starter': 'Starter',
  'pro': 'Pro',
  'business': 'Business',
};

/// The flat card that holds a plan name.
Finder _card(String id) => find
    .ancestor(
        of: find.text(_names[id]!),
        matching: find.byWidgetPredicate(
            (widget) => widget is Container && widget.decoration != null))
    .first;

Future<void> _reveal(WidgetTester tester, Finder target) async {
  final scrollable = find.byType(Scrollable).first;
  if (target.evaluate().isEmpty) {
    tester.state<ScrollableState>(scrollable).position.jumpTo(0);
    await tester.pump();
  }
  await tester.scrollUntilVisible(target, 200,
      scrollable: scrollable, maxScrolls: 60);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

Future<void> _choose(WidgetTester tester, String period) async {
  final chip = _key('paywall-period-$period');
  await _reveal(tester, chip);
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

bool _selected(WidgetTester tester, String period) =>
    tester.widget<ChoiceChip>(_key('paywall-period-$period')).selected;

Future<void> _expectButton(
    WidgetTester tester, String plan, String label, {bool enabled = true}) async {
  final button = _key('paywall-subscribe-$plan');
  await _reveal(tester, button);
  expect(find.descendant(of: button, matching: find.text(label)),
      findsOneWidget,
      reason: '$plan button label');
  expect(tester.widget<ButtonStyleButton>(button).onPressed != null, enabled,
      reason: '$plan button enabled');
}

Future<void> _expectCurrent(WidgetTester tester, String plan,
    {required bool current, String badge = 'แพ็กเกจปัจจุบัน'}) async {
  await _reveal(tester, find.text(_names[plan]!));
  expect(find.descendant(of: _card(plan), matching: find.text(badge)),
      current ? findsOneWidget : findsNothing,
      reason: '$plan current badge');
  if (current) expect(_key('paywall-subscribe-$plan'), findsNothing);
}

void main() {
  group('yearly switch visibility', () {
    testWidgets('stays hidden and the page stays monthly when unsupported',
        (tester) async {
      final fixture = _Fixture()..billing.yearlySupported = false;
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      expect(_key('paywall-period-yearly'), findsNothing);
      expect(_key('paywall-period-monthly'), findsNothing);
      expect(fixture.billing.yearlyReads, 0);
      expect(fixture.billing.currentProductReads, 0);
      await _reveal(tester, find.text('฿199/เดือน'));
      expect(find.textContaining('/ปี'), findsNothing);
      await _expectButton(tester, 'starter', 'สมัคร Starter');
      await _expectButton(tester, 'pro', 'สมัคร Pro');
      expect(_key('paywall-yearly-renewal-note'), findsNothing);
      expect(_key('paywall-change-timing-note'), findsNothing);
      await _reveal(tester, _key('paywall-monthly-renewal-note'));
      expect(find.text('ต่ออายุอัตโนมัติทุกเดือนจนกว่าจะยกเลิก'), findsOneWidget);
      await _reveal(
          tester,
          find.text(
              'ราคาที่ต้องจ่ายคือราคาที่ร้านค้าแอปแสดง ยกเลิกการต่ออายุได้ทุกเมื่อใน App Store หรือ Google Play'));
      expect(tester.takeException(), isNull);
    });

    for (final quotes in [
      <StoreProductInfo>[],
      [_quote(_starterYearly, '  ', 1990, period: 'P1Y')],
    ]) {
      testWidgets(
          'stays hidden when no yearly price loads (${quotes.length} quotes)',
          (tester) async {
        final fixture = _member('PRO', _proMonthly);
        fixture.billing.yearlyQuotes = quotes;
        addTearDown(fixture.dispose);
        await tester.pumpWidget(fixture.app());
        await tester.pumpAndSettle();
        expect(fixture.billing.yearlyReads, 1);
        expect(_key('paywall-period-yearly'), findsNothing);
        expect(find.textContaining('/ปี'), findsNothing);
        // Labels and notes stay exactly as on the monthly-only page: a paid
        // member changes plan, and the note says when a change applies
        // (launch audit 2026-12-08, C12).
        await _expectButton(tester, 'starter', 'เปลี่ยนเป็น Starter');
        await _expectCurrent(tester, 'pro', current: true);
        await _reveal(tester, _key('paywall-change-timing-note'));
        expect(
            find.text(
                'เปลี่ยนเป็นแพ็กเกจที่เล็กลงจะเริ่มเมื่อรอบที่จ่ายแล้วหมด อัปเกรดมีผลทันที'),
            findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a paid member on the monthly-only page changes plan',
        (tester) async {
      final fixture = _member('STARTER', _starterMonthly, business: true)
        ..billing.yearlySupported = false;
      // The change-capable store stays; only yearly is off.
      fixture.billing.changeSupported = true;
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      expect(_key('paywall-period-yearly'), findsNothing);
      await _expectCurrent(tester, 'starter', current: true);
      await _expectButton(tester, 'pro', 'อัปเกรดเป็น Pro');
      await _expectButton(tester, 'business', 'อัปเกรดเป็น Business');
      await _reveal(tester, _key('paywall-change-timing-note'));
      expect(
          find.text(
              'เปลี่ยนเป็นแพ็กเกจที่เล็กลงจะเริ่มเมื่อรอบที่จ่ายแล้วหมด อัปเกรดมีผลทันที'),
          findsOneWidget);
      expect(find.text('สมัคร Pro'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('yearly prices', () {
    testWidgets('show the billed yearly price, per-month average and saving',
        (tester) async {
      final fixture = _Fixture(businessOffered: true)
        ..billing.businessSupported = true;
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      expect(_selected(tester, 'monthly'), isTrue);
      expect(_selected(tester, 'yearly'), isFalse);
      expect(
          find.descendant(
              of: _key('paywall-period-yearly'),
              matching: find.text('รายปี · ประหยัดสูงสุด 17%')),
          findsOneWidget);
      await _reveal(tester, find.text('฿199/เดือน'));
      expect(find.textContaining('เฉลี่ย'), findsNothing);
      await _choose(tester, 'yearly');
      expect(_selected(tester, 'yearly'), isTrue);
      for (final (price, perMonth) in [
        ('฿1,990/ปี', '฿165.83'),
        ('฿2,990/ปี', '฿249.17'),
        ('฿3,990/ปี', '฿332.50'),
      ]) {
        await _reveal(tester, find.text(price));
        final detail =
            find.text('เฉลี่ย $perMonth/เดือน · ประหยัด 17% เทียบรายเดือน');
        await _reveal(tester, detail);
        expect(detail, findsOneWidget);
      }
      expect(find.text('฿199/เดือน'), findsNothing);
      await _expectButton(tester, 'starter', 'สมัคร Starter รายปี');
      await _expectButton(tester, 'pro', 'สมัคร Pro รายปี');
      await _expectButton(tester, 'business', 'สมัคร Business รายปี');
      await _reveal(tester, _key('paywall-yearly-renewal-note'));
      expect(
          find.text(
              'ต่ออายุอัตโนมัติทุกปีจนกว่าจะยกเลิก เครดิตรายเดือนยังเริ่มรอบใหม่ทุกเดือน'),
          findsOneWidget);
      expect(_key('paywall-monthly-renewal-note'), findsNothing);
      // A Basic member has no paid period to change.
      expect(_key('paywall-change-timing-note'), findsNothing);
      await _choose(tester, 'monthly');
      expect(_key('paywall-yearly-renewal-note'), findsNothing);
      await _reveal(tester, _key('paywall-monthly-renewal-note'));
      expect(find.text('ต่ออายุอัตโนมัติทุกเดือนจนกว่าจะยกเลิก'), findsOneWidget);
      await _expectButton(tester, 'starter', 'สมัคร Starter');
      expect(tester.takeException(), isNull);
    });

    testWidgets('the billed yearly price stays the most prominent price',
        (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      await _choose(tester, 'yearly');
      final price = find.text('฿2,990/ปี');
      final detail = find.textContaining('เฉลี่ย ฿249.17/เดือน');
      await _reveal(tester, detail);
      final priceStyle = tester.widget<Text>(price).style!;
      final detailStyle = tester.widget<Text>(detail).style!;
      expect(priceStyle.fontSize!,
          greaterThanOrEqualTo(detailStyle.fontSize!));
      expect(priceStyle.fontSize!, greaterThan(detailStyle.fontSize!));
      expect((priceStyle.fontWeight ?? FontWeight.w400).value,
          greaterThanOrEqualTo((detailStyle.fontWeight ?? FontWeight.w400).value));
      expect(tester.getTopLeft(price).dy, lessThan(tester.getTopLeft(detail).dy));
    });

    testWidgets('a different currency hides only the saving', (tester) async {
      final fixture = _Fixture();
      fixture.billing.yearlyQuotes = [
        _quote(_starterYearly, r'$24.99', 24.99,
            currency: 'USD', period: 'P1Y', perMonth: r'$2.08'),
        _quote(_proYearly, '฿2,990', 2990, period: 'P1Y', perMonth: '฿249.17'),
      ];
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: _key('paywall-period-yearly'),
              matching: find.text('รายปี · ประหยัดสูงสุด 17%')),
          findsOneWidget);
      await _choose(tester, 'yearly');
      await _reveal(tester, find.text(r'$24.99/ปี'));
      expect(find.text(r'เฉลี่ย $2.08/เดือน'), findsOneWidget);
      expect(
          find.descendant(
              of: _card('starter'), matching: find.textContaining('ประหยัด')),
          findsNothing);
      await _reveal(
          tester, find.text('เฉลี่ย ฿249.17/เดือน · ประหยัด 17% เทียบรายเดือน'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('no computable saving leaves a plain Yearly label',
        (tester) async {
      final fixture = _Fixture()..billing.monthlyCurrency = null;
      fixture.billing.yearlyQuotes = [
        _quote(_starterYearly, '฿1,990', 1990, period: 'P1Y'),
        _quote(_proYearly, '฿2,990', 2990, period: 'P1Y'),
      ];
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: _key('paywall-period-yearly'), matching: find.text('รายปี')),
          findsOneWidget);
      await _choose(tester, 'yearly');
      await _reveal(tester, find.text('฿1,990/ปี'));
      expect(find.textContaining('ประหยัด'), findsNothing);
      expect(find.textContaining('เฉลี่ย'), findsNothing);
      expect(_key('paywall-price-detail-starter'), findsNothing);
    });

    testWidgets('a plan without a yearly quote cannot be bought yearly',
        (tester) async {
      final fixture = _Fixture();
      fixture.billing.yearlyQuotes = [
        _quote(_starterYearly, '฿1,990', 1990, period: 'P1Y'),
      ];
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      await _choose(tester, 'yearly');
      await _expectButton(tester, 'starter', 'สมัคร Starter รายปี');
      await _expectButton(tester, 'pro', 'สมัคร Pro รายปี', enabled: false);
      expect(
          find.descendant(
              of: _card('pro'), matching: find.text('ยังโหลดราคาไม่ได้')),
          findsOneWidget);
      await tester.tap(_key('paywall-subscribe-pro'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(fixture.billing.operations, isEmpty);
      await _choose(tester, 'monthly');
      await _expectButton(tester, 'pro', 'สมัคร Pro');
    });
  });

  group('current plan and period', () {
    testWidgets('a yearly member opens on Yearly with the yearly card current',
        (tester) async {
      final fixture = _member('PRO', _proYearly);
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      expect(fixture.billing.currentProductReads, 1);
      expect(_selected(tester, 'yearly'), isTrue);
      await _expectCurrent(tester, 'pro', current: true);
      await _expectCurrent(tester, 'starter', current: false);
      await _expectButton(tester, 'starter', 'เปลี่ยนเป็น Starter');
      await _reveal(tester, _key('paywall-change-timing-note'));
      expect(
          find.text(
              'สลับรายเดือน/รายปีหรือเปลี่ยนเป็นแพ็กเกจที่เล็กลงจะเริ่มเมื่อรอบที่จ่ายแล้วหมด อัปเกรดมีผลทันที'),
          findsOneWidget);
      await _choose(tester, 'monthly');
      await _expectCurrent(tester, 'pro', current: false);
      await _expectButton(tester, 'pro', 'เปลี่ยนเป็นรายเดือน');
      await _reveal(tester, _key('paywall-change-timing-note'));
      expect(_key('paywall-yearly-renewal-note'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a monthly member opens on Monthly; labels follow the plan',
        (tester) async {
      final fixture = _member('PRO', _proMonthly, business: true);
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      expect(_selected(tester, 'monthly'), isTrue);
      await _expectCurrent(tester, 'pro', current: true);
      await _expectButton(tester, 'starter', 'เปลี่ยนเป็น Starter');
      await _expectButton(tester, 'business', 'อัปเกรดเป็น Business');
      await _choose(tester, 'yearly');
      await _expectCurrent(tester, 'pro', current: false);
      await _expectButton(tester, 'pro', 'เปลี่ยนเป็นรายปี');
      await _expectButton(tester, 'starter', 'เปลี่ยนเป็น Starter');
      await _expectButton(tester, 'business', 'อัปเกรดเป็น Business');
      // The plan the member pays for is never the recommended upsell. The
      // paywall list builds lazily, so bring the card back into view first.
      await _reveal(tester, find.text(_names['pro']!));
      expect(find.descendant(of: _card('pro'), matching: find.text('แนะนำ')),
          findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an unknown store product keeps the plan current on both tabs',
        (tester) async {
      final fixture = _member('PRO', _proMonthly)..billing.currentProductId = null;
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      expect(_selected(tester, 'monthly'), isTrue);
      await _expectCurrent(tester, 'pro', current: true);
      await _choose(tester, 'yearly');
      await _expectCurrent(tester, 'pro', current: true);
      await _expectButton(tester, 'starter', 'เปลี่ยนเป็น Starter');
      expect(fixture.billing.operations, isEmpty);
    });

    testWidgets('a store product for another plan is treated as unknown',
        (tester) async {
      // A trial Business over a purchased Pro whose store product cannot be
      // matched: neither Business nor the purchased Pro can be bought again,
      // and the purchased Pro is current on both tabs.
      final fixture = _Fixture(plan: 'BUSINESS', purchasedPlan: 'PRO');
      fixture.billing.currentProductId = _starterYearly;
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      expect(_selected(tester, 'monthly'), isTrue);
      await _expectCurrent(tester, 'business', current: true);
      await _expectCurrent(tester, 'pro', current: true);
      await _choose(tester, 'yearly');
      await _expectCurrent(tester, 'business', current: true);
      await _expectCurrent(tester, 'pro', current: true);
      await _expectCurrent(tester, 'starter', current: false);
      await _expectButton(tester, 'starter', 'เปลี่ยนเป็น Starter');
      expect(find.text('เปลี่ยนเป็นรายเดือน'), findsNothing);
      expect(find.text('เปลี่ยนเป็นรายปี'), findsNothing);
      expect(fixture.billing.operations, isEmpty);
    });

    for (final language in ['th', 'en']) {
      testWidgets(
          'a billed plan with an unknown period is current on both tabs '
          '($language)', (tester) async {
        // A purchased Starter (for example from the RevenueCat Test Store)
        // under an admin-trial Pro: the store product cannot be read, so the
        // billed period is unknown.
        final fixture = _Fixture(plan: 'PRO', purchasedPlan: 'STARTER');
        addTearDown(fixture.dispose);
        await tester.pumpWidget(fixture.app(language: language));
        await tester.pumpAndSettle();
        final thai = language == 'th';
        final badge = thai ? 'แพ็กเกจปัจจุบัน' : 'Current plan';
        final switchLabels = thai
            ? ['เปลี่ยนเป็นรายปี', 'เปลี่ยนเป็นรายเดือน']
            : ['Switch to yearly', 'Switch to monthly'];
        expect(fixture.billing.currentProductReads, 1);
        expect(_selected(tester, 'monthly'), isTrue);
        for (final period in ['monthly', 'yearly']) {
          if (period == 'yearly') await _choose(tester, 'yearly');
          await _expectCurrent(tester, 'starter', current: true, badge: badge);
          expect(
              find.descendant(
                  of: _card('starter'),
                  matching: find.byWidgetPredicate(
                      (widget) => widget is ButtonStyleButton)),
              findsNothing,
              reason: '$period Starter button');
          // The effective (trial) plan stays current as before.
          await _expectCurrent(tester, 'pro', current: true, badge: badge);
          for (final label in switchLabels) {
            expect(find.text(label), findsNothing, reason: '$period: $label');
          }
        }
        expect(fixture.billing.operations, isEmpty);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a known billed product keeps the other period switchable',
        (tester) async {
      final fixture = _Fixture(plan: 'PRO', purchasedPlan: 'STARTER');
      fixture.billing.currentProductId = _starterYearly;
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      expect(_selected(tester, 'yearly'), isTrue);
      await _expectCurrent(tester, 'starter', current: true);
      await _expectCurrent(tester, 'pro', current: true);
      await _choose(tester, 'monthly');
      await _expectCurrent(tester, 'starter', current: false);
      await _expectButton(tester, 'starter', 'เปลี่ยนเป็นรายเดือน');
      await _expectCurrent(tester, 'pro', current: true);
      expect(fixture.billing.operations, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('in-app downgrades replace the Business store-management notice',
        (tester) async {
      final fixture = _member('BUSINESS', _businessMonthly, business: true);
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      expect(_key('paywall-business-manage-subscription'), findsNothing);
      await _expectCurrent(tester, 'business', current: true);
      await _expectButton(tester, 'starter', 'เปลี่ยนเป็น Starter');
      await _expectButton(tester, 'pro', 'เปลี่ยนเป็น Pro');
      await _choose(tester, 'yearly');
      await _expectButton(tester, 'business', 'เปลี่ยนเป็นรายปี');
    });

    testWidgets('a Business member may switch period while sales are closed',
        (tester) async {
      final fixture = _member('BUSINESS', _businessMonthly, business: true)
        ..businessOffered = false;
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      await _choose(tester, 'yearly');
      await _expectButton(tester, 'business', 'เปลี่ยนเป็นรายปี');
      await tester.tap(_key('paywall-subscribe-business'));
      await tester.pumpAndSettle();
      expect(fixture.billing.operations, [_businessYearly]);
    });
  });

  group('purchases', () {
    testWidgets('each tab starts the product of its own period',
        (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      await _choose(tester, 'yearly');
      final starter = _key('paywall-subscribe-starter');
      await _reveal(tester, starter);
      await tester.tap(starter);
      await tester.pumpAndSettle();
      expect(fixture.billing.operations, [_starterYearly]);
      expect(fixture.subscribed, ['starter']);
      expect(find.text('สมัคร Starter สำเร็จ'), findsOneWidget);
      // The current product is read again after a confirmed purchase.
      expect(fixture.billing.currentProductReads, 2);
      await tester.tap(find.text('ตกลง'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('the monthly tab starts the monthly product', (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      final pro = _key('paywall-subscribe-pro');
      await _reveal(tester, pro);
      await tester.tap(pro);
      await tester.pumpAndSettle();
      expect(fixture.billing.operations, [_proMonthly]);
      expect(fixture.subscribed, ['pro']);
      expect(find.text('สมัคร Pro สำเร็จ'), findsOneWidget);
    });

    testWidgets('a scheduled change shows its own dialog without onSubscribed',
        (tester) async {
      final fixture = _member('PRO', _proMonthly);
      fixture.billing.timing = SubscriptionChangeTiming.nextRenewal;
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      await _choose(tester, 'yearly');
      final pro = _key('paywall-subscribe-pro');
      await _reveal(tester, pro);
      await tester.tap(pro);
      await tester.pumpAndSettle();
      expect(fixture.billing.operations, [_proYearly]);
      expect(fixture.subscribed, isEmpty);
      expect(find.text('ตั้งเวลาเปลี่ยนแพ็กเกจแล้ว'), findsOneWidget);
      expect(
          find.text(
              'แพ็กเกจใหม่จะเริ่มเมื่อรอบที่จ่ายแล้วหมด ระหว่างนี้ใช้แพ็กเกจเดิมได้ตามปกติ'),
          findsOneWidget);
      expect(find.text('สมัคร Pro สำเร็จ'), findsNothing);
      expect(fixture.billing.currentProductReads, 2);
      await tester.tap(find.text('ตกลง'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('a confirmed pending scheduled change keeps onSubscribed quiet',
        (tester) async {
      final fixture = _member('PRO', _proMonthly);
      fixture.billing
        ..timing = SubscriptionChangeTiming.nextRenewal
        ..pending = true;
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      // Plan buttons wait while a purchase awaits confirmation.
      await _expectButton(tester, 'starter', 'เปลี่ยนเป็น Starter',
          enabled: false);
      final retry = _key('paywall-retry-purchase');
      await _reveal(tester, retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(fixture.billing.operations, ['retry']);
      expect(fixture.subscribed, isEmpty);
      expect(find.text('ตั้งเวลาเปลี่ยนแพ็กเกจแล้ว'), findsOneWidget);
      expect(find.text('ยืนยันการซื้อสำเร็จ'), findsNothing);
    });

    for (final (name, error, thai, english) in [
      (
        'already current',
        const StoreSubscriptionAlreadyCurrentException(),
        'คุณใช้แพ็กเกจนี้อยู่แล้ว',
        'You are already on this plan.',
      ),
      (
        'plan-change reconciliation',
        const StoreBusinessPurchaseReconciliationException(
            'กรุณากู้คืนการซื้อ หรือตรวจสอบแพ็กเกจที่สมัครไว้ในร้านค้าแอปที่ใช้ซื้อ ก่อนเปลี่ยนแพ็กเกจ'),
        'กรุณากู้คืนการซื้อ หรือตรวจสอบแพ็กเกจที่สมัครไว้ในร้านค้าแอปที่ใช้ซื้อ ก่อนเปลี่ยนแพ็กเกจ',
        'Restore purchases or check your current subscription in the app store you used before changing plans.',
      ),
      (
        'missing price',
        const StoreSubscriptionException(
            'ยังโหลดราคาแพ็กเกจนี้ไม่ได้ กรุณาลองใหม่'),
        'ยังโหลดราคาแพ็กเกจนี้ไม่ได้ กรุณาลองใหม่',
        'Could not load the price of this plan. Please try again.',
      ),
    ]) {
      for (final language in ['th', 'en']) {
        testWidgets('$name shows its own message ($language)', (tester) async {
          final fixture = _member('PRO', _proMonthly);
          fixture.billing.purchaseError = error;
          addTearDown(fixture.dispose);
          await tester.pumpWidget(fixture.app(language: language));
          await tester.pumpAndSettle();
          await _choose(tester, 'yearly');
          final pro = _key('paywall-subscribe-pro');
          await _reveal(tester, pro);
          await tester.tap(pro);
          await tester.pumpAndSettle();
          expect(find.text(language == 'th' ? thai : english), findsOneWidget);
          expect(fixture.subscribed, isEmpty);
          expect(find.byType(AlertDialog), findsNothing);
        });
      }
    }
  });

  group('translations', () {
    testWidgets('English renders every new yearly text', (tester) async {
      final fixture = _member('PRO', _proMonthly, business: true)
        ..businessOffered = true;
      fixture.billing.timing = SubscriptionChangeTiming.nextRenewal;
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app(language: 'en'));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: _key('paywall-period-monthly'), matching: find.text('Monthly')),
          findsOneWidget);
      expect(
          find.descendant(
              of: _key('paywall-period-yearly'),
              matching: find.text('Yearly · Save up to 17%')),
          findsOneWidget);
      await _expectButton(tester, 'starter', 'Switch to Starter');
      await _expectButton(tester, 'business', 'Upgrade to Business');
      await _choose(tester, 'yearly');
      await _reveal(tester, find.text('฿2,990/year'));
      await _reveal(
          tester, find.text('฿249.17/month on average · Save 17% vs monthly'));
      await _expectButton(tester, 'pro', 'Switch to yearly');
      for (final note in [
        'Renews automatically every year until you cancel. Monthly credits still reset every month.',
        'Switching between monthly and yearly, or to a lower plan, starts when your paid period ends. Upgrades apply at once.',
        'You pay the price your app store shows. Cancel renewal at any time in the App Store or Google Play.',
      ]) {
        await _reveal(tester, find.text(note));
      }
      await _reveal(tester, _key('paywall-subscribe-pro'));
      await tester.tap(_key('paywall-subscribe-pro'));
      await tester.pumpAndSettle();
      expect(find.text('Plan change scheduled'), findsOneWidget);
      expect(
          find.text(
              'Your new plan starts when your current paid period ends. Until then, your current plan stays active.'),
          findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(fixture.subscribed, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('English yearly member sees Switch to monthly', (tester) async {
      final fixture = _member('STARTER', _starterYearly);
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app(language: 'en'));
      await tester.pumpAndSettle();
      expect(_selected(tester, 'yearly'), isTrue);
      await _expectCurrent(tester, 'starter',
          current: true, badge: 'Current plan');
      await _expectButton(tester, 'pro', 'Upgrade to Pro');
      await _choose(tester, 'monthly');
      await _expectButton(tester, 'starter', 'Switch to monthly');
    });

    testWidgets('English Basic member subscribe labels', (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app(language: 'en'));
      await tester.pumpAndSettle();
      await _expectButton(tester, 'starter', 'Subscribe Starter');
      await _choose(tester, 'yearly');
      await _expectButton(tester, 'starter', 'Subscribe Starter yearly');
    });

    for (final language in ['vi', 'tl']) {
      final vi = language == 'vi';
      testWidgets('$language renders the yearly page at 320px and 2x text',
          (tester) async {
        tester.view.physicalSize = const Size(320, 760);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final fixture = _member('PRO', _proMonthly, business: true)
          ..businessOffered = true;
        fixture.billing.timing = SubscriptionChangeTiming.nextRenewal;
        addTearDown(fixture.dispose);
        await tester.pumpWidget(fixture.app(language: language, scale: 2));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await _reveal(tester, _key('paywall-period-switch'));
        expect(
            find.descendant(
                of: _key('paywall-period-yearly'),
                matching: find.text(vi
                    ? 'Theo năm · Tiết kiệm đến 17%'
                    : 'Taunan · Tipid hanggang 17%')),
            findsOneWidget);
        expect(
            find.descendant(
                of: _key('paywall-period-monthly'),
                matching: find.text(vi ? 'Theo tháng' : 'Buwanan')),
            findsOneWidget);
        await _expectButton(tester, 'starter',
            vi ? 'Chuyển sang Starter' : 'Lumipat sa Starter');
        await _expectButton(tester, 'business',
            vi ? 'Nâng cấp lên Business' : 'Mag-upgrade sa Business');
        await _choose(tester, 'yearly');
        await _reveal(tester, find.text(vi ? '฿2,990/năm' : '฿2,990/taon'));
        await _reveal(
            tester,
            find.text(vi
                ? 'Trung bình ฿249.17/tháng · Tiết kiệm 17% so với gói tháng'
                : 'Average na ฿249.17/buwan · Makatipid ng 17% kumpara sa buwanan'));
        await _expectButton(tester, 'pro',
            vi ? 'Chuyển sang gói năm' : 'Lumipat sa taunan');
        for (final note in vi
            ? [
                'Tự động gia hạn mỗi năm cho đến khi bạn hủy. Lượt hằng tháng vẫn được làm mới mỗi tháng.',
                'Chuyển giữa gói tháng và gói năm, hoặc xuống gói thấp hơn, sẽ bắt đầu khi kỳ đã thanh toán kết thúc. Nâng cấp có hiệu lực ngay.',
                'Bạn trả theo giá cửa hàng ứng dụng hiển thị. Có thể hủy gia hạn bất cứ lúc nào trong App Store hoặc Google Play.',
              ]
            : [
                'Awtomatikong nagre-renew bawat taon hanggang kanselahin mo. Nire-reset pa rin ang buwanang credit bawat buwan.',
                'Ang paglipat sa buwanan o taunan, o sa mas mababang plan, ay magsisimula kapag natapos ang nabayaran mong billing period. Agad na epektibo ang pag-upgrade.',
                'Ang presyong ipinapakita ng app store ang babayaran mo. Maaaring kanselahin ang renewal anumang oras sa App Store o Google Play.',
              ]) {
          await _reveal(tester, find.text(note));
          expect(tester.takeException(), isNull, reason: note);
        }
        await _reveal(tester, _key('paywall-subscribe-pro'));
        await tester.tap(_key('paywall-subscribe-pro'));
        await tester.pumpAndSettle();
        expect(
            find.text(vi ? 'Đã lên lịch đổi gói' : 'Naka-iskedyul ang pagpalit ng plan'),
            findsOneWidget);
        expect(
            find.text(vi
                ? 'Gói mới bắt đầu khi kỳ đã thanh toán hiện tại kết thúc. Trong thời gian đó, gói hiện tại vẫn hoạt động.'
                : 'Magsisimula ang bagong plan kapag natapos ang nabayaran mong billing period. Hanggang doon, aktibo pa rin ang kasalukuyang plan.'),
            findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    test('catalog templates keep store values verbatim', () {
      for (final (code, year, average, save, upTo, subscribe) in [
        (
          'vi',
          'CHF 24.90/năm',
          'Trung bình CHF 2.08/tháng',
          'Tiết kiệm 12% so với gói tháng',
          'Theo năm · Tiết kiệm đến 12%',
          'Đăng ký Pro theo năm',
        ),
        (
          'tl',
          'CHF 24.90/taon',
          'Average na CHF 2.08/buwan',
          'Makatipid ng 12% kumpara sa buwanan',
          'Taunan · Tipid hanggang 12%',
          'Mag-subscribe sa Pro nang taunan',
        ),
      ]) {
        expect(translatePostDeeEnglish(code, 'CHF 24.90/year'), year);
        expect(translatePostDeeEnglish(code, 'CHF 2.08/month on average'),
            average);
        expect(translatePostDeeEnglish(code, 'Save 12% vs monthly'), save);
        expect(translatePostDeeEnglish(code, 'Yearly · Save up to 12%'), upTo);
        expect(translatePostDeeEnglish(code, 'Subscribe Pro yearly'), subscribe);
        expect(translatePostDeeEnglish(code, 'Switch to monthly'),
            code == 'vi' ? 'Chuyển sang gói tháng' : 'Lumipat sa buwanan');
        expect(translatePostDeeEnglish(code, 'Subscribe Pro'),
            code == 'vi' ? 'Đăng ký Pro' : 'Mag-subscribe sa Pro');
        // The monthly price template is not swallowed by the average line.
        expect(translatePostDeeEnglish(code, 'CHF 2.49/month'),
            code == 'vi' ? 'CHF 2.49/tháng' : 'CHF 2.49/buwan');
      }
      for (final message in [
        'You are already on this plan.',
        'Could not load the price of this plan. Please try again.',
        'Restore purchases or check your current subscription in the app store you used before changing plans.',
      ]) {
        for (final code in ['vi', 'tl']) {
          expect(translatePostDeeEnglish(code, message), isNot(message),
              reason: '$code: $message');
        }
      }
    });
  });
  group('store disclosures', () {
    testWidgets('the paywall links the terms and the privacy policy',
        (tester) async {
      final fixture = _Fixture()..billing.yearlySupported = false;
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app(language: 'en'));
      await tester.pumpAndSettle();

      await _reveal(tester, _key('paywall-terms'));
      expect(find.text('Renews automatically every month until you cancel'), findsOneWidget);
      await tester.tap(_key('paywall-terms'));
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<LegalDocumentScreen>(find.byType(LegalDocumentScreen))
              .document,
          PostDeeLegalDocuments.termsOfService);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await _reveal(tester, _key('paywall-privacy'));
      await tester.tap(_key('paywall-privacy'));
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<LegalDocumentScreen>(find.byType(LegalDocumentScreen))
              .document,
          PostDeeLegalDocuments.privacyPolicy);
      expect(tester.takeException(), isNull);
    });

    testWidgets('iPhone copy names only the App Store', (tester) async {
      final fixture = _Fixture()..billing.yearlySupported = false;
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();

      await _reveal(
          tester,
          find.text(
              'ราคาที่ต้องจ่ายคือราคาที่ App Store แสดง ยกเลิกการต่ออายุได้ทุกเมื่อในการตั้งค่า App Store'));
      expect(find.textContaining('Google Play'), findsNothing);
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('iPhone English and Vietnamese copy is translated',
        (tester) async {
      for (final (language, text) in const [
        (
          'en',
          'You pay the price the App Store shows. Cancel renewal at any time in your App Store settings.'
        ),
        (
          'vi',
          'Bạn trả theo giá App Store hiển thị. Có thể hủy gia hạn bất cứ lúc nào trong cài đặt App Store.'
        ),
      ]) {
        final fixture = _Fixture()..billing.yearlySupported = false;
        await tester.pumpWidget(fixture.app(language: language));
        await tester.pumpAndSettle();
        await _reveal(tester, find.text(text));
        expect(find.textContaining('Google Play'), findsNothing,
            reason: language);
        await tester.pumpWidget(const SizedBox());
        fixture.dispose();
      }
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });
}
