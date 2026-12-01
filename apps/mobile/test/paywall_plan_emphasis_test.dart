import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/billing/paywall_screen.dart';
import 'package:postdee_mobile/features/billing/store_addon_service.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';

const _owner = 'plan-emphasis-owner';
const _businessSku = 'postdee_business_monthly';

SubscriptionStatusResult _status(String plan,
        {required bool businessOffered, String? purchasedPlan}) =>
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

/// Records which purchase each subscribe button starts, then cancels it
/// quietly so every button can be tapped in one pump.
class _Billing extends StoreSubscriptionService {
  _Billing(PostDeeAuthSessionStore sessions)
      : super(
            sessionStore: sessions, gateway: _Gateway(), useRevenueCat: false);
  final operations = <String>[];
  @override
  bool get supportsBusinessSubscriptions => true;
  @override
  Future<List<StoreProductInfo>> loadPaidProducts() async => [
        StoreProductInfo(
            id: starterProductId, title: '', description: '', price: '€5.49'),
        StoreProductInfo(
            id: productId, title: '', description: '', price: '€8.49'),
      ];
  @override
  Future<StoreProductInfo?> loadBusinessProduct() async =>
      const StoreProductInfo(
          id: _businessSku, title: '', description: '', price: '€10,99');
  Future<StoreSubscriptionVerificationResult> _cancel(String plan) {
    operations.add(plan);
    return Future.error(const StoreSubscriptionPurchaseCancelledException());
  }

  @override
  Future<StoreSubscriptionVerificationResult> startStarterSubscription() =>
      _cancel('starter');
  @override
  Future<StoreSubscriptionVerificationResult> startProSubscription() =>
      _cancel('pro');
  @override
  Future<StoreSubscriptionVerificationResult> purchaseBusiness() =>
      _cancel('business');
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
  _Fixture({this.plan, this.businessOffered = true});

  /// Backend plan code; null keeps the subscription loading forever.
  final String? plan;
  final bool businessOffered;
  final sessions = PostDeeAuthSessionStore(
      initialSession:
          const AuthSession(userId: _owner, idToken: 'fixture-token'));
  late final billing = _Billing(sessions);
  late final addons = _Addons(sessions);
  final _pending = Completer<SubscriptionStatusResult>();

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
          loadSubscription: () async {
            final plan = this.plan;
            if (plan == null) return _pending.future;
            // An effective Business trial keeps the lower plans purchasable.
            return _status(plan,
                businessOffered: businessOffered,
                purchasedPlan: plan == 'BUSINESS' ? 'BASIC' : null);
          }));

  void dispose() => sessions.dispose();
}

class _Expectation {
  const _Expectation({
    required this.paidHeading,
    required this.current,
    required this.recommended,
    required this.filled,
    required this.outlined,
  });

  final bool paidHeading;
  final String? current;
  final String? recommended;
  final String? filled;
  final List<String> outlined;
}

const _names = {
  'basic': 'Basic',
  'starter': 'Starter',
  'pro': 'Pro',
  'business': 'Business',
};

Finder _key(String value) => find.byKey(ValueKey(value));

/// The flat card that holds a plan name.
Finder _card(String id) => find
    .ancestor(
        of: find.text(_names[id]!),
        matching: find.byWidgetPredicate(
            (widget) => widget is Container && widget.decoration != null))
    .first;

BoxDecoration _cardDecoration(WidgetTester tester, String id) =>
    tester.widget<Container>(_card(id)).decoration! as BoxDecoration;

void main() {
  group('paywallPlanEmphasis', () {
    const withBusiness = ['basic', 'starter', 'pro', 'business'];
    const withoutBusiness = ['basic', 'starter', 'pro'];
    final cases = <(String?, List<String>, String?, String?)>[
      (null, withoutBusiness, 'pro', 'pro'),
      (null, withBusiness, 'pro', 'pro'),
      ('basic', withoutBusiness, 'pro', 'pro'),
      ('basic', withBusiness, 'pro', 'pro'),
      ('starter', withoutBusiness, 'pro', 'pro'),
      ('starter', withBusiness, 'pro', 'pro'),
      ('pro', withoutBusiness, null, null),
      ('pro', withBusiness, null, 'business'),
      ('business', withBusiness, null, null),
      ('future_plan', withBusiness, 'pro', 'pro'),
    ];
    for (final (current, offered, recommended, primary) in cases) {
      test('current=$current offered=${offered.length} plans', () {
        final result = paywallPlanEmphasis(
            offeredPlanIds: offered,
            currentPlanId: current,
            recommendedPlanId: 'pro');
        expect(result.recommendedPlanId, recommended);
        expect(result.primaryPlanId, primary);
      });
    }

    test('without a recommendation the lowest plan above the current leads',
        () {
      expect(
          paywallPlanEmphasis(
                  offeredPlanIds: const ['basic', 'starter', 'pro'],
                  currentPlanId: 'basic',
                  recommendedPlanId: null)
              .primaryPlanId,
          'starter');
      expect(
          paywallPlanEmphasis(
                  offeredPlanIds: const ['basic', 'starter', 'pro'],
                  currentPlanId: null,
                  recommendedPlanId: null)
              .primaryPlanId,
          'starter');
    });

    test('a recommendation that is not offered is never shown', () {
      final result = paywallPlanEmphasis(
          offeredPlanIds: const ['basic', 'starter', 'pro'],
          currentPlanId: 'starter',
          recommendedPlanId: 'business');
      expect(result.recommendedPlanId, isNull);
      expect(result.primaryPlanId, 'pro');
    });
  });

  final states = <String, (_Fixture Function(), _Expectation)>{
    'loading': (
      () => _Fixture(),
      const _Expectation(
          paidHeading: false,
          current: null,
          recommended: 'pro',
          filled: 'pro',
          outlined: ['starter']),
    ),
    'unknown plan': (
      () => _Fixture(plan: 'FUTURE_PLAN'),
      const _Expectation(
          paidHeading: false,
          current: null,
          recommended: 'pro',
          filled: 'pro',
          outlined: ['starter', 'business']),
    ),
    'basic': (
      () => _Fixture(plan: 'BASIC'),
      const _Expectation(
          paidHeading: false,
          current: 'basic',
          recommended: 'pro',
          filled: 'pro',
          outlined: ['starter', 'business']),
    ),
    'basic without Business': (
      () => _Fixture(plan: 'BASIC', businessOffered: false),
      const _Expectation(
          paidHeading: false,
          current: 'basic',
          recommended: 'pro',
          filled: 'pro',
          outlined: ['starter']),
    ),
    'starter': (
      () => _Fixture(plan: 'STARTER'),
      const _Expectation(
          paidHeading: true,
          current: 'starter',
          recommended: 'pro',
          filled: 'pro',
          outlined: ['business']),
    ),
    'starter without Business': (
      () => _Fixture(plan: 'STARTER', businessOffered: false),
      const _Expectation(
          paidHeading: true,
          current: 'starter',
          recommended: 'pro',
          filled: 'pro',
          outlined: []),
    ),
    'pro': (
      () => _Fixture(plan: 'PRO'),
      const _Expectation(
          paidHeading: true,
          current: 'pro',
          recommended: null,
          filled: 'business',
          outlined: ['starter']),
    ),
    'pro without Business': (
      () => _Fixture(plan: 'PRO', businessOffered: false),
      const _Expectation(
          paidHeading: true,
          current: 'pro',
          recommended: null,
          filled: null,
          outlined: ['starter']),
    ),
    'business': (
      () => _Fixture(plan: 'BUSINESS'),
      const _Expectation(
          paidHeading: true,
          current: 'business',
          recommended: null,
          filled: null,
          outlined: ['starter', 'pro']),
    ),
  };

  for (final language in ['th', 'en']) {
    final th = language == 'th';
    final upgrade = th
        ? 'อัปเกรดเพื่อปลดล็อกการตั้งเวลาและ AI แคปชั่น'
        : 'Upgrade to unlock scheduling and AI captions';
    final choose = th
        ? 'เลือกแพ็กเกจที่เหมาะกับการใช้งานของคุณ'
        : 'Choose the plan that fits how you post';
    final recommendedLabel = th ? 'แนะนำ' : 'Recommended';
    final currentLabel = th ? 'แพ็กเกจปัจจุบัน' : 'Current plan';

    for (final MapEntry(key: name, value: (build, expected))
        in states.entries) {
      testWidgets('$name member sees one primary plan ($language)',
          (tester) async {
        tester.view.physicalSize = const Size(400, 4000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final fixture = build();
        addTearDown(fixture.dispose);
        await tester.pumpWidget(fixture.app(language: language));
        if (fixture.plan == null) {
          await tester.pump(const Duration(milliseconds: 200));
        } else {
          await tester.pumpAndSettle();
        }

        // A paying member sees no prompt under the title.
        expect(find.text(upgrade),
            expected.paidHeading ? findsNothing : findsOneWidget);
        expect(find.text(choose), findsNothing);
        expect(_key('paywall-unit-explainer'), findsOneWidget);

        final offered = [
          'basic',
          'starter',
          'pro',
          if (expected.outlined.contains('business') ||
              expected.filled == 'business' ||
              expected.current == 'business')
            'business',
        ];
        for (final id in offered) {
          final card = _card(id);
          expect(
              find.descendant(of: card, matching: find.text(recommendedLabel)),
              id == expected.recommended ? findsOneWidget : findsNothing,
              reason: '$id recommended badge');
          expect(
              find.descendant(of: card, matching: find.text(currentLabel)),
              id == expected.current ? findsOneWidget : findsNothing,
              reason: '$id current badge');
          final decoration = _cardDecoration(tester, id);
          expect(decoration.boxShadow, isNull, reason: '$id card is flat');
          final border = decoration.border! as Border;
          expect(border.top.width, id == expected.recommended ? 2 : 1,
              reason: '$id border');
        }
        expect(find.text(recommendedLabel),
            expected.recommended == null ? findsNothing : findsOneWidget);
        expect(find.text('Business'), offered.contains('business')
            ? findsOneWidget : findsNothing);

        final filled = find.byWidgetPredicate((widget) =>
            widget is FilledButton &&
            '${widget.key}'.contains('paywall-subscribe-'));
        expect(filled, expected.filled == null ? findsNothing : findsOneWidget);
        if (expected.filled != null) {
          expect(tester.widget(filled).key,
              ValueKey('paywall-subscribe-${expected.filled}'));
        }
        final outlined = find.byWidgetPredicate((widget) =>
            widget is OutlinedButton &&
            '${widget.key}'.contains('paywall-subscribe-'));
        expect(
            tester
                .widgetList(outlined)
                .map((widget) => widget.key)
                .toList(),
            [
              for (final id in expected.outlined)
                ValueKey('paywall-subscribe-$id')
            ]);

        final buttons = [
          if (expected.filled != null) expected.filled!,
          ...expected.outlined,
        ];
        for (final id in buttons) {
          final button = tester.widget<ButtonStyleButton>(
              _key('paywall-subscribe-$id'));
          expect(button.onPressed,
              fixture.plan == null ? isNull : isNotNull,
              reason: '$id enabled');
          // Plain text buttons, no icon (owner decision 2026-12-01).
          expect(find.descendant(
                  of: _key('paywall-subscribe-$id'),
                  matching: find.byType(Icon)),
              findsNothing);
          expect(find.descendant(
                  of: _key('paywall-subscribe-$id'),
                  matching: find.text(th
                      ? 'สมัคร ${_names[id]}'
                      : 'Subscribe ${_names[id]}')),
              findsOneWidget);
          expect(tester.getSize(_key('paywall-subscribe-$id')).height,
              greaterThanOrEqualTo(48));
        }

        if (fixture.plan != null) {
          // Filled or outlined, each button starts its own plan's purchase.
          for (final id in buttons) {
            await tester.tap(_key('paywall-subscribe-$id'));
            await tester.pumpAndSettle();
          }
          expect(fixture.billing.operations, buttons);
          expect(find.byType(AlertDialog), findsNothing);
        }
        expect(tester.takeException(), isNull);
      });
    }

    for (final plan in ['BASIC', 'PRO']) {
      testWidgets('$plan plan cards fit 320dp at 2x text ($language)',
          (tester) async {
        tester.view.physicalSize = const Size(320, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final fixture = _Fixture(plan: plan);
        addTearDown(fixture.dispose);
        await tester.pumpWidget(fixture.app(language: language, scale: 2));
        await tester.pumpAndSettle();
        expect(find.text(upgrade), plan == 'PRO' ? findsNothing : findsOneWidget);
        expect(tester.takeException(), isNull);
        for (final id in ['starter', plan == 'PRO' ? 'business' : 'pro']) {
          final button = _key('paywall-subscribe-$id');
          await tester.scrollUntilVisible(button, 250,
              scrollable: find.byType(Scrollable).first);
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          expect(button.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
        await tester.scrollUntilVisible(
            find.text(th
                ? 'ราคาที่ต้องจ่ายคือราคาที่ร้านค้าแอปแสดง ยกเลิกการต่ออายุได้ทุกเมื่อใน App Store หรือ Google Play'
                : 'You pay the price your app store shows. Cancel renewal at any time in the App Store or Google Play.'),
            250,
            scrollable: find.byType(Scrollable).first);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
