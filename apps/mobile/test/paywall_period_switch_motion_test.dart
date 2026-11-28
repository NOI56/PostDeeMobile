import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/billing/paywall_screen.dart';
import 'package:postdee_mobile/features/billing/store_addon_service.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:postdee_mobile/features/shared/postdee_motion.dart';

const _owner = 'period-motion-owner';
const _directory = String.fromEnvironment('POSTDEE_UI_CAPTURE_DIR');
const _captureKey = ValueKey('paywall-period-capture');

Future<void> _fonts(WidgetTester tester) => tester.runAsync(() async {
      final anuphan = FontLoader('Anuphan');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        anuphan.addFont(
            rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
      }
      await anuphan.load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });

Future<void> _capture(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  if (_directory.isEmpty) return;
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(_captureKey));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final output = Directory(_directory);
      await output.create(recursive: true);
      await File('${output.path}/$name.png')
          .writeAsBytes(data!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

StoreProductInfo _quote(String id, String price, double amount,
        {String period = 'P1M', String? perMonth}) =>
    StoreProductInfo(
        id: id,
        title: 'Store $id',
        description: '',
        price: price,
        amount: amount,
        currencyCode: 'THB',
        subscriptionPeriod: period,
        pricePerMonth: perMonth);

SubscriptionStatusResult _status() => const SubscriptionStatusResult(
    userId: _owner,
    plan: 'BASIC',
    status: 'ACTIVE',
    monthlyPostLimit: 3,
    maxProfileLinks: 2,
    canSchedule: false,
    canUseAiCaptions: false,
    canUseAnalytics: false);

class _Gateway implements StoreBillingGateway {
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> ids) async => [];
  @override
  Future<StorePurchasePayload> buySubscription(String id) async =>
      throw StateError('No checkout in motion tests');
  @override
  Future<StorePurchasePayload> restoreSubscription(String id) async =>
      throw StateError('No restore in motion tests');
}

class _Billing extends StoreSubscriptionService {
  _Billing(PostDeeAuthSessionStore sessions)
      : super(
            sessionStore: sessions, gateway: _Gateway(), useRevenueCat: false);

  /// Completes the monthly store prices; null answers at once.
  Completer<void>? monthlyGate;

  @override
  bool get supportsYearlySubscriptions => true;
  @override
  bool get supportsInAppDowngrade => true;
  @override
  bool get supportsBusinessSubscriptions => false;

  @override
  Future<List<StoreProductInfo>> loadPaidProducts() async {
    await monthlyGate?.future;
    return [
      _quote('postdee_starter_monthly', '฿199', 199),
      _quote('postdee_pro_monthly', '฿299', 299),
    ];
  }

  @override
  Future<List<StoreProductInfo>> loadYearlyProducts(
          {bool includeBusiness = false}) async =>
      [
        _quote('postdee_starter_yearly', '฿1,990', 1990,
            period: 'P1Y', perMonth: '฿165.83'),
        _quote('postdee_pro_yearly', '฿2,990', 2990,
            period: 'P1Y', perMonth: '฿249.17'),
      ];

  @override
  Future<String?> loadCurrentSubscriptionProductId() async => null;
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

Finder _key(String value) => find.byKey(ValueKey(value));

Future<_Billing> _open(WidgetTester tester,
    {bool reducedMotion = false,
    bool dark = false,
    Completer<void>? monthlyGate}) async {
  tester.view.physicalSize = const Size(360, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final previousMode = AppTheme.isLightMode ? ThemeMode.light : ThemeMode.dark;
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  addTearDown(() => AppTheme.applyThemeMode(previousMode));
  final sessions = PostDeeAuthSessionStore(
      initialSession:
          const AuthSession(userId: _owner, idToken: 'fixture-token'));
  addTearDown(sessions.dispose);
  final billing = _Billing(sessions)..monthlyGate = monthlyGate;
  await tester.pumpWidget(RepaintBoundary(
    key: _captureKey,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('th'),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reducedMotion),
          child: child!),
      home: PaywallScreen(
          sessionStore: sessions,
          service: billing,
          addonService: _Addons(sessions),
          loadSubscription: () async => _status()),
    ),
  ));
  await tester.pumpAndSettle();
  return billing;
}

Future<void> _choose(WidgetTester tester, String period) async {
  final chip = _key('paywall-period-$period');
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
}

/// The fade that paints the new price lines of [plan].
double _arriving(WidgetTester tester, String plan) {
  final fade = find.ancestor(
      of: _key('paywall-price-$plan'), matching: find.byType(PostDeeFade));
  return tester.widget<PostDeeFade>(fade.first).opacity;
}

int _copies(String plan) => _key('paywall-price-$plan').evaluate().length;

void main() {
  testWidgets('switching the period cross-fades every price in place',
      (tester) async {
    await _open(tester);
    expect(tester.binding.hasScheduledFrame, isFalse,
        reason: 'nothing plays on first build');
    expect(find.text('฿299/เดือน'), findsOneWidget);

    await _choose(tester, 'yearly');
    await tester.pump();
    // The switch takes effect at once: the new price is the current one.
    expect(find.text('฿2,990/ปี'), findsOneWidget);
    await tester.pump(PostDeeMotion.stateExit ~/ 2);
    expect(_copies('pro'), 2, reason: 'the monthly price is still leaving');
    expect(_copies('starter'), 2);
    expect(_arriving(tester, 'pro'), inExclusiveRange(0, 1));
    expect(_key('paywall-price-detail-pro'), findsOneWidget,
        reason: 'the saving line arrives with the price');
    // Cards below a taller price move once, by the real size difference,
    // and not again while the price settles.
    final midTop = tester.getTopLeft(find.text('Pro')).dy;
    final midFeature = tester.getTopLeft(find.descendant(
            of: find.ancestor(
                of: find.text('Pro'),
                matching: find.byWidgetPredicate(
                    (w) => w is Container && w.decoration != null)).first,
            matching: find.byIcon(Icons.check_circle)).first).dy;

    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Pro')).dy, midTop);
    expect(
        tester.getTopLeft(find.descendant(
                of: find.ancestor(
                    of: find.text('Pro'),
                    matching: find.byWidgetPredicate(
                        (w) => w is Container && w.decoration != null)).first,
                matching: find.byIcon(Icons.check_circle)).first).dy,
        midFeature,
        reason: 'the features under the price never slide');
    expect(_copies('pro'), 1);
    expect(find.text('฿299/เดือน'), findsNothing);
    expect(_arriving(tester, 'pro'), 1);
    expect(_copies('basic'), 1, reason: 'an unchanged price never fades');
    expect(tester.binding.hasScheduledFrame, isFalse);

    await _choose(tester, 'monthly');
    await tester.pump();
    await tester.pump(PostDeeMotion.stateExit ~/ 2);
    expect(_copies('pro'), 2);
    await tester.pumpAndSettle();
    expect(find.text('฿299/เดือน'), findsOneWidget);
    expect(_key('paywall-price-detail-pro'), findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('store prices arriving only show, they never fade',
      (tester) async {
    final gate = Completer<void>();
    await _open(tester, monthlyGate: gate);
    gate.complete();
    await tester.pump();
    await tester.pump();
    expect(_copies('pro'), 1);
    for (final fade in tester.widgetList<PostDeeFade>(find.ancestor(
        of: _key('paywall-price-pro'), matching: find.byType(PostDeeFade)))) {
      expect(fade.opacity, 1);
    }
    await tester.pumpAndSettle();
    expect(find.text('฿299/เดือน'), findsOneWidget);
  });

  testWidgets('reduced motion switches the prices at once', (tester) async {
    await _open(tester, reducedMotion: true);
    await _choose(tester, 'yearly');
    await tester.pump();
    expect(_copies('pro'), 1);
    expect(find.text('฿2,990/ปี'), findsOneWidget);
    expect(_arriving(tester, 'pro'), 1);
  });

  testWidgets('captures: monthly to yearly, light and dark', (tester) async {
    for (final dark in [false, true]) {
      await _fonts(tester);
      await _open(tester, dark: dark);
      final theme = dark ? 'dark' : 'light';
      await tester.ensureVisible(_key('paywall-period-switch'));
      await tester.pumpAndSettle();
      // Bring the switch to the top so the plan prices below it show.
      final scroll = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      scroll.jumpTo((scroll.pixels +
              tester.getTopLeft(_key('paywall-period-switch')).dy -
              16)
          .clamp(0, scroll.maxScrollExtent));
      await tester.pumpAndSettle();
      await _capture(tester, 'c-period-$theme-0-before');
      await tester.tap(_key('paywall-period-yearly'));
      await tester.pump();
      await tester.pump(PostDeeMotion.stateExit ~/ 2);
      await _capture(tester, 'c-period-$theme-1-half');
      await tester.pumpAndSettle();
      await _capture(tester, 'c-period-$theme-2-settled');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }
  });
}
