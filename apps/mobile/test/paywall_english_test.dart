import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/billing/paywall_screen.dart';
import 'package:postdee_mobile/features/billing/store_addon_service.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';

const _owner = 'paywall-english-owner';

SubscriptionStatusResult _subscription([String plan = 'BASIC']) =>
    SubscriptionStatusResult(
      userId: _owner,
      plan: plan,
      status: plan == 'BASIC' ? 'INACTIVE' : 'ACTIVE',
      canSchedule: plan != 'BASIC',
      canUseAiCaptions: plan != 'BASIC',
      canUseAnalytics: plan == 'PRO',
    );

class _Gateway implements StoreBillingGateway {
  final queries = <Set<String>>[];
  int purchaseCalls = 0;
  String starterPrice = '€5,49';
  String proPrice = '¥1,280';
  Object? error;
  bool empty = false;
  Future<List<StoreProductInfo>>? gate;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> productIds) async {
    queries.add(Set.of(productIds));
    if (error != null) {
      throw error!;
    }
    if (gate != null) {
      return await gate!;
    }
    if (empty) {
      return [];
    }
    return productIds
        .map((id) => StoreProductInfo(
              id: id,
              title: 'Store title',
              description: 'Store description',
              price: id.contains('starter') ? starterPrice : proPrice,
            ))
        .toList();
  }

  @override
  Future<StorePurchasePayload> buySubscription(String productId) async {
    purchaseCalls++;
    throw StateError('Unexpected subscription purchase');
  }

  @override
  Future<StorePurchasePayload> restoreSubscription(String productId) async =>
      throw StateError('Unexpected subscription restore');
}

class _Billing extends StoreSubscriptionService {
  _Billing(_Gateway gateway, PostDeeAuthSessionStore sessions)
      : super(gateway: gateway, useRevenueCat: false, sessionStore: sessions);

  @override
  bool get supportsUnifiedRestore => true;
}

class _Addons extends StoreAddonService {
  _Addons(PostDeeAuthSessionStore sessions) : super(sessionStore: sessions);

  int catalogReads = 0;
  int productReads = 0;
  int purchaseCalls = 0;
  String price = 'CHF 1.25';
  bool supported = true;
  bool enabled = true;
  bool eligible = true;
  bool missingProduct = false;
  int postCredits = 0;
  int aiCredits = 0;
  Object? error;
  Future<AddonCatalogResult>? gate;
  @override
  bool get supportsPlatform => supported;
  @override
  bool get hasPendingPurchase => false;
  @override
  Future<AddonCatalogResult> loadCatalog() async {
    catalogReads++;
    if (error != null) {
      throw error!;
    }
    if (gate != null) {
      return await gate!;
    }
    return AddonCatalogResult(
      enabled: enabled,
      eligible: eligible,
      productId: 'postdee_post100_caption50',
      postUnits: 100,
      aiCaptions: 50,
      priceThb: 49,
      policyVersion: 2,
      creditsExpire: false,
      purchasedPacks: 0,
      addonPostUnits: postCredits,
      addonAiCaptions: aiCredits,
    );
  }

  @override
  Future<StoreProductInfo?> loadProduct(AddonCatalogResult catalog) async {
    productReads++;
    if (missingProduct) {
      return null;
    }
    return StoreProductInfo(
        id: catalog.productId,
        title: 'Store pack',
        description: '',
        price: price);
  }

  @override
  Future<AddonConfirmationResult> purchase() async {
    purchaseCalls++;
    throw StateError('Unexpected add-on purchase');
  }
}

class _Fixture {
  _Fixture(
      {Locale locale = const Locale('en'), this.dark = false, this.scale = 1})
      : language = ValueNotifier(locale) {
    billing = _Billing(gateway, sessions);
    addons = _Addons(sessions);
  }

  final ValueNotifier<Locale> language;
  final bool dark;
  final double scale;
  final sessions = PostDeeAuthSessionStore(
      initialSession: const AuthSession(userId: _owner, idToken: 'fake-token'));
  final gateway = _Gateway();
  late final _Billing billing;
  late final _Addons addons;
  SubscriptionStatusResult subscription = _subscription();
  int subscriptionReads = 0;
  Object? subscriptionError;
  Future<SubscriptionStatusResult>? subscriptionGate;

  Future<SubscriptionStatusResult> loadSubscription() async {
    subscriptionReads++;
    if (subscriptionError != null) {
      throw subscriptionError!;
    }
    return subscriptionGate == null ? subscription : await subscriptionGate!;
  }

  Widget app() => ValueListenableBuilder<Locale>(
        valueListenable: language,
        builder: (_, locale, __) {
          AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
          return MaterialApp(
            locale: locale,
            supportedLocales: PostDeeLocalizations.supportedLocales,
            localizationsDelegates: const [
              PostDeeLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: dark ? ThemeMode.dark : ThemeMode.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                  disableAnimations: true,
                  textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const Scaffold(),
            initialRoute: '/paywall',
            routes: {
              '/paywall': (_) => PaywallScreen(
                    key: const ValueKey('english-paywall'),
                    sessionStore: sessions,
                    service: billing,
                    addonService: addons,
                    loadSubscription: loadSubscription,
                  ),
            },
          );
        },
      );

  void dispose() {
    language.dispose();
    sessions.dispose();
  }
}

Finder _key(String value) => find.byKey(ValueKey(value));

Future<void> _reveal(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(0);
    await tester.pump();
  }
  await tester.scrollUntilVisible(target, 250,
      scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

Finder _planContent(String name) =>
    find.ancestor(of: find.text(name), matching: find.byType(Column)).first;

void _readable(WidgetTester tester, Finder text) {
  expect(text, findsOneWidget);
  final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)).first);
  expect(paragraph.didExceedMaxLines, isFalse,
      reason: tester.widget<Text>(text).data);
  expect(
      paragraph.size.height,
      greaterThanOrEqualTo(
          paragraph.getMinIntrinsicHeight(paragraph.size.width) - 0.5),
      reason: tester.widget<Text>(text).data);
}

const _features = {
  'Basic': [
    'Free: 5 posts + 5 AI captions for 30 days after phone verification',
    'Store link: 2 links',
    'No scheduling',
  ],
  'Starter': [
    '120 post credits a month',
    '50 AI caption credits a month',
    'Schedule up to 10 days ahead',
    'Store link: 7 links',
    'Store link themes: 3D, Cartoon and Premium',
  ],
  'Pro': [
    '250 post credits a month',
    '120 AI caption credits a month',
    'Schedule up to 15 days ahead',
    'Store link: 20 links',
    'Everything in Starter',
  ],
};

void main() {
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.light));


  for (final language in ['th', 'en']) {
    testWidgets('only the plans remain, with the unit explanation ($language)',
        (tester) async {
      final fixture = _Fixture(locale: Locale(language));
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      final message = language == 'th'
          ? '1 เครดิตโพสต์ = 1 คลิปลง 1 ช่องทาง เช่น คลิปเดียวลง 3 ช่องทางใช้ 3 เครดิต'
          : '1 post credit = 1 clip to 1 channel. One clip to 3 channels uses 3 credits.';
      expect(_key('paywall-unit-explainer'), findsOneWidget);
      expect(find.text(message), findsOneWidget);
      // Credit packs are retired from sale: no category switch, no pack.
      expect(_key('paywall-main-plans-category'), findsNothing);
      expect(_key('paywall-addons-category'), findsNothing);
      expect(find.byType(ChoiceChip), findsNothing);
      for (final name in _features.keys) {
        await _reveal(tester, find.text(name));
        expect(find.text(name), findsOneWidget);
      }
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -4000));
      await tester.pumpAndSettle();
      expect(_key('paywall-addon-card'), findsNothing);
      expect(_key('paywall-buy-addon'), findsNothing);
      expect(find.text(language == 'th' ? 'ซื้อแพ็กเติม' : 'Buy credit pack'),
          findsNothing);
      expect(fixture.subscriptionReads, 1);
      expect(fixture.gateway.queries, hasLength(1));
      // The catalog is still read so a charged purchase can be confirmed,
      // but no pack is quoted from the store.
      expect(fixture.addons.catalogReads, 1);
      expect(fixture.addons.productReads, 0);
      expect(fixture.gateway.purchaseCalls, 0);
      expect(fixture.addons.purchaseCalls, 0);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('back returns to the previous route', (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(PaywallScreen), findsNothing);
    expect(find.byType(Scaffold), findsOneWidget);
    expect(fixture.subscriptionReads, 1);
    expect(fixture.addons.catalogReads, 1);
    expect(tester.takeException(), isNull);
  });
  testWidgets('English paywall explains the paid plan benefits',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    expect(find.text('Choose a plan'), findsOneWidget);
    expect(
        find.text(
            'Upgrade to unlock scheduling and AI captions'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('English paywall names both subscriptions and unified restore',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await _reveal(tester, find.text('Starter'));
    expect(find.text('Subscribe Starter'), findsOneWidget);
    await _reveal(tester, find.text('Pro'));
    expect(find.text('Subscribe Pro'), findsOneWidget);
    await _reveal(tester, find.widgetWithText(OutlinedButton, 'Restore purchases'));
    expect(find.text('Restore purchases'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('English monthly prices retain each raw store currency string',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await _reveal(tester, find.text('Starter'));
    expect(find.text('€5,49/month'), findsOneWidget);
    await _reveal(tester, find.text('Pro'));
    expect(find.text('¥1,280/month'), findsOneWidget);
    expect(fixture.gateway.queries.single,
        {'postdee_starter_monthly', 'postdee_pro_monthly'});
    expect(tester.takeException(), isNull);
  });

  for (final entry in _features.entries) {
    testWidgets('${entry.key} English benefits retain exact allowances',
        (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      await _reveal(tester, find.text(entry.key));
      final plan = _planContent(entry.key);
      for (final feature in entry.value) {
        expect(find.descendant(of: plan, matching: find.text(feature)),
            findsOneWidget);
      }
      expect(find.textContaining('AI editing'), findsNothing);
      expect(find.textContaining('editing minutes'), findsNothing);
      // Caption templates were retired from Create post.
      expect(find.textContaining('Templates', skipOffstage: false),
          findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'Basic limitations keep warning marks rather than included checks',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    for (final label in [
      'No scheduling',
    ]) {
      final row =
          find.ancestor(of: find.text(label), matching: find.byType(Row)).first;
      expect(find.descendant(of: row, matching: find.byIcon(Icons.remove)),
          findsOneWidget);
      expect(
          find.descendant(of: row, matching: find.byIcon(Icons.check_circle)),
          findsNothing);
    }
    expect(tester.takeException(), isNull);
  });

  for (final entry in {
    'BASIC': 'Basic',
    'FREE': 'Basic',
    'STARTER': 'Starter',
    'PRO': 'Pro',
  }.entries) {
    testWidgets('${entry.key} remains marked on the matching current plan card',
        (tester) async {
      final fixture = _Fixture()..subscription = _subscription(entry.key);
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      await _reveal(tester, find.text(entry.value));
      final plan = _planContent(entry.value);
      expect(find.descendant(of: plan, matching: find.text('Current plan')),
          findsOneWidget);
      expect(find.descendant(of: plan, matching: find.byType(FilledButton)),
          findsNothing);
      expect(fixture.subscriptionReads, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('an unknown backend plan never claims a current card',
      (tester) async {
    final fixture = _Fixture()..subscription = _subscription('FUTURE_PLAN');
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    for (final name in _features.keys) {
      await _reveal(tester, find.text(name));
      expect(
          find.descendant(
              of: _planContent(name), matching: find.text('Current plan')),
          findsNothing);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('live locale changes preserve current plan and loaded raw prices',
      (tester) async {
    final fixture = _Fixture(locale: const Locale('th'))
      ..subscription = _subscription('STARTER');
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    final state = tester.state(find.byType(PaywallScreen));
    await _reveal(tester, find.text('Starter'));
    expect(find.text('€5,49/เดือน'), findsOneWidget);
    expect(
        find.descendant(
            of: _planContent('Starter'),
            matching: find.text('แพ็กเกจปัจจุบัน')),
        findsOneWidget);
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(PaywallScreen)), same(state));
    expect(find.text('€5,49/month'), findsOneWidget);
    expect(
        find.descendant(
            of: _planContent('Starter'), matching: find.text('Current plan')),
        findsOneWidget);
    fixture.language.value = const Locale('th');
    await tester.pumpAndSettle();
    expect(find.text('€5,49/เดือน'), findsOneWidget);
    expect(fixture.subscriptionReads, 1);
    expect(fixture.gateway.queries, hasLength(1));
    expect(fixture.addons.catalogReads, 1);
    expect(fixture.addons.productReads, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('actual monthly store price is preserved apart from outer spaces',
      (tester) async {
    final fixture = _Fixture();
    fixture.gateway.starterPrice = '  R\$ 12,90  ';
    fixture.gateway.proPrice = '  2\u202f990,00\u00a0Ft  ';
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await _reveal(tester, find.text('Starter'));
    expect(find.text('R\$ 12,90/month'), findsOneWidget);
    await _reveal(tester, find.text('Pro'));
    expect(find.text('2\u202f990,00\u00a0Ft/month'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renewal cancellation and country pricing notice is English',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    final notice = find.text(
        'You pay the price your app store shows. Cancel renewal at any time in the App Store or Google Play.');
    await _reveal(tester, notice);
    expect(notice, findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  for (final credits in [(138, 0), (0, 47)]) {
    testWidgets(
        'leftover purchased credits keep post and caption units distinct ($credits)',
        (tester) async {
      final fixture = _Fixture()..subscription = _subscription('PRO');
      fixture.addons.enabled = false;
      fixture.addons.postCredits = credits.$1;
      fixture.addons.aiCredits = credits.$2;
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      await _reveal(tester, _key('paywall-addon-balance'));
      expect(
          find.text(
              'Purchased credits left: ${credits.$1} post · ${credits.$2} AI'),
          findsOneWidget);
      expect(_key('paywall-buy-addon'), findsNothing);
      expect(fixture.addons.purchaseCalls, 0);
      expect(tester.takeException(), isNull);
    });
  }

  // Business has a monthly limit again (2026-12-09), so it shows leftover
  // credits like Pro; only a plan without a monthly limit (an older
  // server's unlimited Business) has no use for them.
  testWidgets('Business with a monthly limit shows leftover credits',
      (tester) async {
    final fixture = _Fixture()..subscription = _subscription('BUSINESS');
    fixture.addons.postCredits = 30;
    fixture.addons.aiCredits = 0;
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await _reveal(tester, _key('paywall-addon-balance'));
    expect(find.text('Purchased credits left: 30 post · 0 AI'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final plan in ['PRO', 'BUSINESS']) {
    testWidgets(
        'no leftover credits line without a balance or without a monthly limit ($plan)',
        (tester) async {
      final fixture = _Fixture()
        ..subscription = plan == 'BUSINESS'
            ? const SubscriptionStatusResult(
                userId: _owner,
                plan: 'BUSINESS',
                status: 'ACTIVE',
                unlimitedPosts: true,
                canSchedule: true,
                canUseAiCaptions: true,
                canUseAnalytics: false)
            : _subscription(plan);
      fixture.addons.postCredits = plan == 'BUSINESS' ? 30 : 0;
      fixture.addons.aiCredits = 0;
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -4000));
      await tester.pumpAndSettle();
      expect(_key('paywall-addon-balance'), findsNothing);
      expect(find.textContaining('Purchased credits left'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
      'credit-bank counts translate without another catalog or product read',
      (tester) async {
    final fixture = _Fixture(locale: const Locale('th'));
    fixture.addons.postCredits = 138;
    fixture.addons.aiCredits = 47;
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await _reveal(tester, _key('paywall-addon-balance'));
    expect(find.text('เครดิตซื้อเพิ่มคงเหลือ: โพสต์ 138 · AI 47'),
        findsOneWidget);
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(
        find.text('Purchased credits left: 138 post · 47 AI'),
        findsOneWidget);
    expect(fixture.addons.catalogReads, 1);
    expect(fixture.addons.productReads, 0);
    expect(fixture.gateway.queries, hasLength(1));
    expect(fixture.subscriptionReads, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'subscription loading cannot invent a current plan or enable buying',
      (tester) async {
    final fixture = _Fixture();
    final status = Completer<SubscriptionStatusResult>();
    fixture.subscriptionGate = status.future;
    addTearDown(fixture.dispose);
    addTearDown(() {
      if (!status.isCompleted) {
        status.complete(_subscription());
      }
    });
    await tester.pumpWidget(fixture.app());
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Checking current plan...'), findsOneWidget);
    expect(find.text('Current plan'), findsNothing);
    expect(_key('paywall-subscription-loading'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Subscribe Starter'), 250,
        scrollable: find.byType(Scrollable).first);
    await tester.pump();
    expect(
        tester
            .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'Subscribe Starter'))
            .onPressed,
        isNull);
    status.complete(_subscription());
    await tester.pumpAndSettle();
    await _reveal(tester, find.text('Subscribe Starter'));
    expect(
        tester
            .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'Subscribe Starter'))
            .onPressed,
        isNotNull);
    expect(fixture.subscriptionReads, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'stored subscription errors follow locale and retry only that read',
      (tester) async {
    final fixture = _Fixture(locale: const Locale('th'))
      ..subscriptionError = StateError('Account request unavailable');
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    expect(find.textContaining('โหลดแพ็กเกจปัจจุบันไม่สำเร็จ'), findsOneWidget);
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(
        find.text(
            'Could not load your current plan. Try again before subscribing, or restore your previous purchase.'),
        findsOneWidget);
    expect(fixture.subscriptionReads, 1);
    expect(fixture.gateway.queries, hasLength(1));
    expect(fixture.addons.catalogReads, 1);
    expect(fixture.addons.productReads, 0);
    expect(_key('paywall-subscription-error'), findsOneWidget);
    await _reveal(tester, _key('paywall-retry-subscription'));
    expect(_key('paywall-retry-subscription').hitTestable(), findsOneWidget);
    await _reveal(tester, find.text('Subscribe Starter'));
    expect(
        tester
            .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'Subscribe Starter'))
            .onPressed,
        isNull);
    fixture.subscriptionError = null;
    await _reveal(tester, _key('paywall-retry-subscription'));
    expect(find.text('Try again'), findsOneWidget);
    await tester.tap(_key('paywall-retry-subscription'));
    await tester.pumpAndSettle();
    expect(fixture.subscriptionReads, 2);
    expect(fixture.gateway.queries, hasLength(1));
    expect(fixture.addons.catalogReads, 1);
    expect(
        find.textContaining('Could not load your current plan'), findsNothing);
    await _reveal(tester, find.text('Subscribe Starter'));
    expect(
        tester
            .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'Subscribe Starter'))
            .onPressed,
        isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'price loading translates without inventing amounts or re-querying',
      (tester) async {
    final fixture = _Fixture(locale: const Locale('th'));
    final products = Completer<List<StoreProductInfo>>();
    fixture.gateway.gate = products.future;
    addTearDown(fixture.dispose);
    addTearDown(() {
      if (!products.isCompleted) {
        products.complete([]);
      }
    });
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await _reveal(tester, find.text('Starter'));
    expect(
        find.descendant(
            of: _planContent('Starter'),
            matching: find.text('กำลังโหลดราคา...')),
        findsOneWidget);
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: _planContent('Starter'),
            matching: find.text('Loading prices...')),
        findsOneWidget);
    expect(find.text('€5,49/month'), findsNothing);
    expect(find.text('199 ฿/month'), findsNothing);
    expect(fixture.gateway.queries, hasLength(1));
    products.complete(const [
      StoreProductInfo(
          id: 'postdee_starter_monthly',
          title: '',
          description: '',
          price: '€5,49'),
      StoreProductInfo(
          id: 'postdee_pro_monthly',
          title: '',
          description: '',
          price: '¥1,280'),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('€5,49/month'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'unavailable store prices follow locale and reload without plan reads',
      (tester) async {
    final fixture = _Fixture(locale: const Locale('th'));
    fixture.gateway.empty = true;
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await _reveal(tester, find.text('Starter'));
    expect(
        find.descendant(
            of: _planContent('Starter'),
            matching: find.text('ยังโหลดราคาไม่ได้')),
        findsOneWidget);
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: _planContent('Starter'),
            matching: find.text('Price not loaded')),
        findsOneWidget);
    await _reveal(tester, _key('paywall-price-error'));
    expect(find.text('Reload prices'), findsOneWidget);
    expect(fixture.gateway.queries, hasLength(1));
    fixture.gateway.empty = false;
    await tester.tap(_key('paywall-price-error'));
    await tester.pumpAndSettle();
    expect(fixture.gateway.queries, hasLength(2));
    expect(fixture.subscriptionReads, 1);
    expect(fixture.addons.catalogReads, 1);
    await _reveal(tester, find.text('Starter'));
    expect(find.text('€5,49/month'), findsOneWidget);
    expect(find.text('Price not loaded'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final language in ['th', 'en']) {
    for (final dark in [false, true]) {
      testWidgets(
          'main plans fit 320dp 2x ($language dark=$dark)',
          (tester) async {
        tester.view.physicalSize = const Size(320, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final fixture = _Fixture(locale: Locale(language), dark: dark, scale: 2);
        fixture.addons.enabled = false;
        addTearDown(fixture.dispose);
        await tester.pumpWidget(fixture.app());
        await tester.pumpAndSettle();
        final explanation = language == 'th'
            ? '1 เครดิตโพสต์ = 1 คลิปลง 1 ช่องทาง เช่น คลิปเดียวลง 3 ช่องทางใช้ 3 เครดิต'
            : '1 post credit = 1 clip to 1 channel. One clip to 3 channels uses 3 credits.';
        await _reveal(tester, _key('paywall-unit-explainer'));
        _readable(tester, find.text(explanation));
        for (final name in _features.keys) {
          await _reveal(tester, find.text(name));
          _readable(tester, find.text(name));
          expect(tester.takeException(), isNull);
        }
        expect(fixture.subscriptionReads, 1);
        expect(fixture.gateway.queries, hasLength(1));
        expect(fixture.addons.catalogReads, 1);
        expect(fixture.addons.productReads, 0);
        expect(find.byType(ChoiceChip), findsNothing);
        expect(fixture.addons.purchaseCalls, 0);
        expect(fixture.gateway.purchaseCalls, 0);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final dark in [false, true]) {
    testWidgets('English plan cards and credit rules fit 320dp 2x (dark=$dark)',
        (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fixture = _Fixture(dark: dark, scale: 2);
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();

      expect(find.byType(BackButton), findsOneWidget);
      _readable(tester, find.text('Choose a plan'));
      _readable(
          tester,
          find.text(
              'Upgrade to unlock scheduling and AI captions'));
      for (final entry in _features.entries) {
        await _reveal(tester, find.text(entry.key));
        _readable(tester, find.text(entry.key));
        for (final feature in entry.value) {
          await _reveal(tester, find.text(feature));
          _readable(tester, find.text(feature));
        }
        if (entry.key != 'Basic') {
          final cta = find.text('Subscribe ${entry.key}');
          await _reveal(tester, cta);
          _readable(tester, cta);
          // Basic member: Pro is the one filled action, Starter is outlined.
          final type = entry.key == 'Pro' ? FilledButton : OutlinedButton;
          expect(
              tester
                  .widget<ButtonStyleButton>(
                      find.widgetWithText(type, 'Subscribe ${entry.key}'))
                  .onPressed,
              isNotNull);
        }
        expect(tester.takeException(), isNull);
      }
      for (final label in [
        'Restore purchases',
        'You pay the price your app store shows. Cancel renewal at any time in the App Store or Google Play.',
      ]) {
        await _reveal(tester, find.text(label));
        _readable(tester, find.text(label));
      }
      expect(tester.takeException(), isNull);
    });
  }

}
