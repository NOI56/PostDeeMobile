import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/billing/paywall_screen.dart';
import 'package:postdee_mobile/features/billing/store_addon_service.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';

// The website cannot sell plans: store billing exists only in the phone app.
// It shows the plans and what each includes, and points to the app to buy.

const _owner = 'web-paywall-owner';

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
  bool pricesFail = false;
  @override
  Future<List<StoreProductInfo>> loadPaidProducts() async {
    if (pricesFail) return const [];
    return [
      StoreProductInfo(
          id: starterProductId, title: '', description: '', price: '฿99'),
      StoreProductInfo(id: productId, title: '', description: '', price: '฿199'),
    ];
  }
}

class _Addons extends StoreAddonService {
  _Addons(PostDeeAuthSessionStore sessions) : super(sessionStore: sessions);
  @override
  bool get supportsPlatform => false;
  @override
  Future<AddonCatalogResult> loadCatalog() async =>
      throw StateError('No credit packs in this test');
}

Widget _app(PostDeeAuthSessionStore sessions, _Subscriptions billing,
    {String language = 'th'}) {
  AppTheme.applyThemeMode(ThemeMode.light);
  return MaterialApp(
    locale: Locale(language),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: AppTheme.light,
    home: PaywallScreen(
      sessionStore: sessions,
      service: billing,
      addonService: _Addons(sessions),
      loadSubscription: () async => SubscriptionStatusResult(
          userId: _owner,
          plan: 'BASIC',
          status: 'ACTIVE',
          canSchedule: false,
          canUseAiCaptions: false,
          canUseAnalytics: false),
    ),
  );
}

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  late PostDeeAuthSessionStore sessions;
  late _Subscriptions billing;

  setUp(() {
    sessions = PostDeeAuthSessionStore(
        initialSession:
            const AuthSession(userId: _owner, idToken: 'fixture-token'));
    billing = _Subscriptions(sessions);
  });

  tearDown(() {
    PostDeeLayout.debugIsWebOverride = null;
    sessions.dispose();
  });

  testWidgets('the website shows plans but sends buying to the app',
      (tester) async {
    PostDeeLayout.debugIsWebOverride = true;
    billing.pricesFail = true;
    await tester.pumpWidget(_app(sessions, billing));
    await tester.pumpAndSettle();

    expect(_key('paywall-web-buy-in-app'), findsOneWidget);
    expect(
        find.text(
            'สมัครหรือเปลี่ยนแพ็กเกจได้ในแอปมือถือ แพ็กเกจที่สมัครไว้ใช้บนเว็บนี้ได้เลย'),
        findsOneWidget);
    expect(_key('paywall-subscribe-starter'), findsNothing);
    expect(_key('paywall-subscribe-pro'), findsNothing);
    expect(find.text('กู้คืนการซื้อ'), findsNothing);
    // A store that never answers on the web is not a failure to retry.
    expect(_key('paywall-price-error'), findsNothing);
    expect(find.text('ยังโหลดราคาไม่ได้'), findsNothing);
    expect(find.text('ดูราคาในแอปมือถือ'), findsWidgets);
  });

  // A browser on an iPhone says nothing about where a plan is paid: the
  // plans are bought in the mobile app, today on Android only.
  testWidgets('the website on an iPhone names both stores, not Apple alone',
      (tester) async {
    PostDeeLayout.debugIsWebOverride = true;
    billing.pricesFail = true;
    await tester.pumpWidget(_app(sessions, billing, language: 'en'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(_key('paywall-legal-links'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(
        find.text(
            'You pay the price your app store shows. Cancel renewal at any time in the App Store or Google Play.'),
        findsOneWidget);
    expect(find.textContaining('App Store settings'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('the app keeps its subscribe buttons and store prices',
      (tester) async {
    PostDeeLayout.debugIsWebOverride = false;
    await tester.pumpWidget(_app(sessions, billing));
    await tester.pumpAndSettle();

    expect(_key('paywall-web-buy-in-app'), findsNothing);
    expect(_key('paywall-subscribe-starter'), findsOneWidget);
    expect(find.text('ดูราคาในแอปมือถือ'), findsNothing);
  });

  for (final (language, notice, price) in [
    (
      'en',
      'Subscribe or change your plan in the mobile app. Your plan works on this website too.',
      'See prices in the mobile app'
    ),
    (
      'vi',
      'Hãy đăng ký hoặc đổi gói trong ứng dụng di động. Gói của bạn cũng dùng được trên trang web này.',
      'Xem giá trong ứng dụng di động'
    ),
    (
      'tl',
      'Mag-subscribe o magpalit ng plan sa mobile app. Gumagana rin ang plan mo sa website na ito.',
      'Tingnan ang presyo sa mobile app'
    ),
  ]) {
    testWidgets('the website copy is translated ($language)', (tester) async {
      PostDeeLayout.debugIsWebOverride = true;
      billing.pricesFail = true;
      await tester.pumpWidget(_app(sessions, billing, language: language));
      await tester.pumpAndSettle();

      expect(find.text(notice), findsOneWidget);
      expect(find.text(price), findsWidgets);
    });
  }
}
