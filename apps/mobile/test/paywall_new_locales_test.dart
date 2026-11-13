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

class _Store extends StoreBillingGateway {
  int queries = 0;
  int purchaseCalls = 0;
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> productIds) async {
    queries++;
    return [
      for (final id in productIds)
        StoreProductInfo(
            id: id,
            title: 'Unmodified store title',
            description: 'Unmodified store description',
            price: id.contains('starter') ? '€5,49' : '₱129.00')
    ];
  }

  @override
  Future<StorePurchasePayload> buySubscription(String productId) async {
    purchaseCalls++;
    throw StateError('This layout test must not start a purchase');
  }

  @override
  Future<StorePurchasePayload> restoreSubscription(String productId) async =>
      throw StateError('This layout test must not restore purchases');
}

class _Addons extends StoreAddonService {
  _Addons(PostDeeAuthSessionStore sessions) : super(sessionStore: sessions);
  int catalogReads = 0;
  int productReads = 0;
  int purchaseCalls = 0;
  static const prices = ['CHF 1.25', '₫ 79.000', '₱249.50'];
  @override
  bool get supportsPlatform => true;
  @override
  bool get hasPendingPurchase => false;
  @override
  Future<AddonCatalogResult> loadCatalog() async {
    catalogReads++;
    return AddonCatalogResult(
        enabled: true,
        eligible: true,
        productId: 'postdee_post100_caption50',
        postUnits: 100,
        aiCaptions: 50,
        priceThb: 49,
        policyVersion: 2,
        creditsExpire: false,
        purchasedPacks: 0,
        addonPostUnits: 70,
        addonAiCaptions: 25,
        products: [
          for (final definition in AddonCatalogProduct.approvedDefinitions)
            AddonCatalogProduct(
                id: definition.id,
                productId: definition.productId,
                postUnits: definition.postUnits,
                aiCaptions: definition.aiCaptions,
                priceThb: definition.priceThb,
                enabled: true,
                eligible: true)
        ]);
  }

  @override
  Future<StoreProductInfo?> loadProductFor(
      AddonCatalogResult catalog, AddonCatalogProduct product) async {
    productReads++;
    final index = AddonCatalogProduct.approvedDefinitions
        .indexWhere((definition) => definition.productId == product.productId);
    return StoreProductInfo(
        id: product.productId,
        title: 'Store pack ${product.id}',
        description: 'Unmodified store pack description',
        price: prices[index]);
  }

  @override
  Future<AddonConfirmationResult> purchaseProduct(String productId) async {
    purchaseCalls++;
    throw StateError('This layout test must not start an add-on purchase');
  }
}

Future<void> _reveal(WidgetTester tester, Finder target) async {
  final scrollable = find.byType(Scrollable).first;
  if (target.evaluate().isEmpty) {
    tester.state<ScrollableState>(scrollable).position.jumpTo(0);
    await tester.pump();
  }
  await tester.scrollUntilVisible(target, 300,
      scrollable: scrollable, maxScrolls: 50);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.light));
  for (final code in ['vi', 'tl']) {
    for (final dark in [false, true]) {
      testWidgets('$code real plans and top-up tabs fit 320px 2x (dark=$dark)',
          (tester) async {
        tester.view.physicalSize = const Size(320, 760);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final sessions = PostDeeAuthSessionStore(
            initialSession: const AuthSession(
                userId: 'locale-paywall-owner', idToken: 'controlled-token'));
        addTearDown(sessions.dispose);
        final gateway = _Store();
        final billing = StoreSubscriptionService(
            gateway: gateway, sessionStore: sessions, useRevenueCat: false);
        final addons = _Addons(sessions);
        AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
        await tester.pumpWidget(MaterialApp(
          locale: Locale(code),
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate
          ],
          theme: dark ? AppTheme.dark : AppTheme.light,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                  disableAnimations: true,
                  textScaler: const TextScaler.linear(2)),
              child: child!),
          home: PaywallScreen(
              sessionStore: sessions,
              service: billing,
              addonService: addons,
              loadSubscription: () async => const SubscriptionStatusResult(
                  userId: 'locale-paywall-owner',
                  plan: 'PRO',
                  status: 'ACTIVE',
                  canSchedule: true,
                  canUseAiCaptions: true,
                  canUseAnalytics: false)),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull,
            reason: 'main plans initial layout');
        for (final price in ['€5,49', '₱129.00']) {
          final target = find.textContaining(price);
          await _reveal(tester, target);
          expect(target, findsOneWidget);
          expect(tester.takeException(), isNull,
              reason: 'monthly store price $price');
        }
        await tester.tap(find.byKey(const ValueKey('paywall-addons-category')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'top-up initial layout');
        for (var i = 0;
            i < AddonCatalogProduct.approvedDefinitions.length;
            i++) {
          final definition = AddonCatalogProduct.approvedDefinitions[i];
          final button =
              find.byKey(ValueKey('paywall-buy-addon-${definition.productId}'));
          await _reveal(tester, button);
          expect(
              find.descendant(
                  of: button, matching: find.textContaining(_Addons.prices[i])),
              findsOneWidget);
          expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
          expect(tester.takeException(), isNull,
              reason: 'top-up ${definition.id} layout');
        }
        final policy = find.textContaining(code == 'vi'
            ? 'Ưu tiên dùng hạn mức hằng tháng'
            : 'Unang ginagamit ang buwanang quota');
        await _reveal(tester, policy);
        final paragraph = tester.renderObject<RenderParagraph>(policy);
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(
            paragraph.size.height,
            greaterThanOrEqualTo(
                paragraph.getMinIntrinsicHeight(paragraph.size.width) - .5));
        final policyText = tester.widget<Text>(policy).data!;
        expect(policyText,
            contains(code == 'vi' ? 'không hết hạn' : 'Hindi nag-e-expire'));
        expect(
            policyText,
            contains(code == 'vi'
                ? 'Không tự động gia hạn'
                : 'Walang awtomatikong renewal'));
        expect(gateway.queries, 1);
        expect(addons.catalogReads, 1);
        expect(addons.productReads, 3);
        expect(gateway.purchaseCalls, 0);
        expect(addons.purchaseCalls, 0);
        expect(tester.takeException(), isNull,
            reason: 'nonexpiry and monthly-first policy');
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
