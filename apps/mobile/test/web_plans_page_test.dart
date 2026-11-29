import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/billing/paywall_screen.dart';
import 'package:postdee_mobile/features/billing/store_addon_service.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:postdee_mobile/features/web/web_shell_scope.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_publish_draft_store.dart';

// The website's plans page: the phone paywall's plans, rules and notes laid
// out side by side beside the sidebar. The website still sells nothing.

const _owner = 'web-plans-user';

SubscriptionStatusResult _plan(String plan, {bool businessOnSale = true}) =>
    SubscriptionStatusResult(
      userId: _owner,
      plan: plan,
      status: plan == 'BASIC' ? 'INACTIVE' : 'ACTIVE',
      remainingPostsThisMonth: 3,
      monthlyPostLimit: 3,
      canSchedule: plan != 'BASIC',
      canUseAiCaptions: plan != 'BASIC',
      canUseAnalytics: false,
      businessPlanAvailable: businessOnSale,
    );

class _NoCheckoutGateway implements StoreBillingGateway {
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> ids) async => [];
  @override
  Future<StorePurchasePayload> buySubscription(String id) async =>
      throw StateError('Unexpected store purchase');
  @override
  Future<StorePurchasePayload> restoreSubscription(String id) async =>
      throw StateError('Unexpected store restore');
}

class _Subscriptions extends StoreSubscriptionService {
  _Subscriptions(PostDeeAuthSessionStore sessions)
      : super(
            sessionStore: sessions,
            gateway: _NoCheckoutGateway(),
            useRevenueCat: false);
  // The live app offers Business; the website lists it beside the others.
  @override
  bool get supportsBusinessSubscriptions => true;
  @override
  Future<List<StoreProductInfo>> loadPaidProducts() async => const [];
}

class _Addons extends StoreAddonService {
  _Addons(PostDeeAuthSessionStore sessions) : super(sessionStore: sessions);
  @override
  bool get supportsPlatform => false;
  @override
  Future<AddonCatalogResult> loadCatalog() async =>
      throw StateError('No credit packs in this test');
}

/// The website's real service: no store gateway, so no Business purchase.
class _WebSubscriptions extends _Subscriptions {
  _WebSubscriptions(super.sessions);
  @override
  bool get supportsBusinessSubscriptions => false;
}

PaywallScreen _paywall(
    {String? parent,
    String plan = 'PRO',
    bool storeSellsBusiness = true,
    bool businessOnSale = true}) {
  final sessions = PostDeeAuthSessionStore.instance;
  return PaywallScreen(
    webParentTitle: parent,
    sessionStore: sessions,
    service: storeSellsBusiness
        ? _Subscriptions(sessions)
        : _WebSubscriptions(sessions),
    addonService: _Addons(sessions),
    loadSubscription: () async => _plan(plan, businessOnSale: businessOnSale),
  );
}

Widget _app(Widget home) {
  AppTheme.applyThemeMode(ThemeMode.light);
  return MaterialApp(
    theme: PostDeeLayout.withWebPageFrames(AppTheme.light,
        background: () => AppTheme.screenBackground),
    locale: const Locale('th'),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: home,
  );
}

void _setScreen(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpShell(WidgetTester tester, Size size) async {
  _setScreen(tester, size);
  SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
  final language = PostDeeLanguageController(initialLocale: const Locale('th'));
  addTearDown(language.dispose);
  await tester.pumpWidget(_app(PostDeeShell(
    languageController: language,
    uploaderDraftStore: TestPublishDraftStore(ownerUserId: _owner),
    loadSubscription: () async => _plan('PRO'),
    pickVideo: () async => null,
    loadRecentPosts: () async => const [],
    loadScheduledPosts: () async => const [],
    loadSocialConnections: () async => const [],
  )));
  await tester.pumpAndSettle();
}

WebShellScope _scope(WidgetTester tester) => tester
    .element(
        find.byKey(const ValueKey('web-destinations'), skipOffstage: false))
    .getInheritedWidgetOfExactType<WebShellScope>()!;

Future<void> _openPlans(WidgetTester tester,
    {String? parent,
    bool storeSellsBusiness = true,
    bool businessOnSale = true}) async {
  unawaited(_scope(tester).pushPage<void>(PostDeeWebPageRoute<void>(
      builder: (_) => _paywall(
          parent: parent,
          storeSellsBusiness: storeSellsBusiness,
          businessOnSale: businessOnSale))));
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  setUp(() {
    PostDeeLayout.debugIsWebOverride = true;
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(
      userId: _owner,
      idToken: 'web-plans-token',
      email: 'seller@example.com',
      displayName: 'Web Seller',
    ));
  });
  tearDown(() {
    PostDeeLayout.debugIsWebOverride = null;
    PostDeeAuthSessionStore.instance.clear();
  });

  testWidgets('wide web shows four plans in a row with the current one marked',
      (tester) async {
    await _pumpShell(tester, const Size(1440, 900));
    await _openPlans(tester, parent: 'บัญชี');

    expect(_key('paywall-web-plans-4'), findsOneWidget);
    final top = {
      for (final id in ['basic', 'starter', 'pro', 'business'])
        id: tester.getRect(_key('paywall-web-plan-$id')),
    };
    // One row, left to right, equal heights.
    expect(top.values.map((rect) => rect.top).toSet(), hasLength(1));
    expect(top.values.map((rect) => rect.height).toSet(), hasLength(1));
    expect(top['basic']!.left, lessThan(top['starter']!.left));
    expect(top['pro']!.left, lessThan(top['business']!.left));

    // The member's plan: accent border and "ใช้งานอยู่"; no recommendation.
    final pro = tester.widget<Container>(_key('paywall-web-plan-pro'));
    final border = (pro.decoration! as BoxDecoration).border! as Border;
    expect(border.top.color, AppTheme.accent);
    expect(border.top.width, 2);
    final starter = tester.widget<Container>(_key('paywall-web-plan-starter'));
    expect(((starter.decoration! as BoxDecoration).border! as Border).top.width,
        1);
    expect(
        find.descendant(
            of: _key('paywall-web-plan-pro'), matching: find.text('ใช้งานอยู่')),
        findsOneWidget);
    expect(find.text('ใช้งานอยู่'), findsOneWidget);
    expect(find.text('แนะนำ'), findsNothing);

    // Nothing to buy on the website; the app is named instead.
    for (final id in ['starter', 'pro', 'business']) {
      expect(_key('paywall-subscribe-$id'), findsNothing);
    }
    expect(find.text('กู้คืนการซื้อ'), findsNothing);
    expect(
        find.descendant(
            of: _key('paywall-web-buy-in-app'),
            matching: find.text(
                'สมัครหรือเปลี่ยนแพ็กเกจได้ในแอปมือถือ แพ็กเกจที่สมัครไว้ใช้บนเว็บนี้ได้เลย')),
        findsOneWidget);
    expect(
        find.descendant(
            of: _key('paywall-web-buy-in-app'),
            matching: _key('paywall-monthly-renewal-note')),
        findsOneWidget);
    expect(find.text('ดูราคาในแอปมือถือ'), findsWidgets);
    // Benefits keep the phone's check and the grey dash for what is missing.
    expect(
        find.descendant(
            of: _key('paywall-web-plan-basic'),
            matching: find.byIcon(Icons.remove)),
        findsWidgets);

    final legal = tester.getRect(_key('paywall-legal-links'));
    final body = tester.getRect(_key('paywall-web-plans-4'));
    expect(legal.center.dx, closeTo(body.center.dx, 2));
    expect(legal.top, greaterThan(body.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('without a store gateway the website still lists Business',
      (tester) async {
    await _pumpShell(tester, const Size(1440, 900));
    await _openPlans(tester, storeSellsBusiness: false);

    // The real website has no Business purchase gateway; the server's sale
    // gate alone decides, as nothing is sold on the website.
    expect(_key('paywall-web-plan-business'), findsOneWidget);
    expect(
        find.descendant(
            of: _key('paywall-web-plan-business'),
            matching: find.text('ดูราคาในแอปมือถือ')),
        findsOneWidget);
  });

  testWidgets('a closed Business sale hides it on the website too',
      (tester) async {
    await _pumpShell(tester, const Size(1440, 900));
    await _openPlans(tester, storeSellsBusiness: false, businessOnSale: false);

    expect(_key('paywall-web-plan-business'), findsNothing);
    expect(_key('paywall-web-plan-pro'), findsOneWidget);
  });

  testWidgets('pushed with a parent it shows the web breadcrumb header',
      (tester) async {
    await _pumpShell(tester, const Size(1440, 900));
    await _openPlans(tester, parent: 'บัญชี');

    expect(find.byType(AppBar), findsNothing);
    expect(_key('web-page-header'), findsWidgets);
    expect(_key('paywall-web-breadcrumb'), findsOneWidget);
    expect(find.text('แพ็กเกจ'), findsOneWidget);
    expect(find.text('บัญชี'), findsWidgets);

    await tester.tap(_key('paywall-web-breadcrumb'));
    await tester.pumpAndSettle();
    expect(find.byType(PaywallScreen), findsNothing);
  });

  testWidgets('without a parent it keeps the app bar', (tester) async {
    await _pumpShell(tester, const Size(1440, 900));
    await _openPlans(tester);

    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text('เลือกแพ็กเกจ'), findsOneWidget);
    expect(_key('paywall-web-breadcrumb'), findsNothing);
    expect(_key('paywall-web-plans-4'), findsOneWidget);
  });

  testWidgets('a 1024 px window lays the plans out two by two',
      (tester) async {
    await _pumpShell(tester, const Size(1024, 768));
    await _openPlans(tester, parent: 'บัญชี');

    expect(_key('paywall-web-plans-2'), findsOneWidget);
    final basic = tester.getRect(_key('paywall-web-plan-basic'));
    final starter = tester.getRect(_key('paywall-web-plan-starter'));
    final pro = tester.getRect(_key('paywall-web-plan-pro'));
    expect(basic.top, starter.top);
    expect(pro.top, greaterThan(basic.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the phone keeps its list and app bar', (tester) async {
    PostDeeLayout.debugIsWebOverride = false;
    _setScreen(tester, const Size(400, 800));
    await tester.pumpWidget(_app(_paywall(parent: 'บัญชี', plan: 'BASIC')));
    await tester.pumpAndSettle();

    expect(find.byType(AppBar), findsOneWidget);
    expect(_key('paywall-web-plans-4'), findsNothing);
    expect(_key('paywall-web-plans-2'), findsNothing);
    expect(_key('paywall-web-breadcrumb'), findsNothing);
    expect(_key('paywall-subscribe-starter'), findsOneWidget);
    expect(find.text('แพ็กเกจปัจจุบัน'), findsOneWidget);
    expect(find.text('ใช้งานอยู่'), findsNothing);
  });

  testWidgets('a narrow browser window keeps the phone list', (tester) async {
    await _pumpShell(tester, const Size(800, 900));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    unawaited(navigator.push(MaterialPageRoute<void>(
        builder: (_) => _paywall(parent: 'บัญชี'))));
    await tester.pumpAndSettle();
    expect(find.byType(AppBar), findsOneWidget);
    expect(_key('paywall-web-plans-4'), findsNothing);
    expect(_key('paywall-web-plans-2'), findsNothing);
  });
}
