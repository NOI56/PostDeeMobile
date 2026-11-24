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

const _owner = 'tier-paywall-owner';
const _tiers = [
  AddonCatalogProduct(
      id: 'small', productId: 'postdee_post40_caption25', postUnits: 40,
      aiCaptions: 25, priceThb: 49, enabled: true, eligible: true),
  AddonCatalogProduct(
      id: 'medium', productId: 'postdee_post90_caption50', postUnits: 90,
      aiCaptions: 50, priceThb: 99, enabled: true, eligible: true),
  AddonCatalogProduct(
      id: 'large', productId: 'postdee_post190_caption100', postUnits: 190,
      aiCaptions: 100, priceThb: 199, enabled: true, eligible: true),
];

List<AddonCatalogProduct> _disabledTiers() => _tiers.map((tier) =>
    AddonCatalogProduct(id: tier.id, productId: tier.productId,
        postUnits: tier.postUnits, aiCaptions: tier.aiCaptions,
        priceThb: tier.priceThb, enabled: false, eligible: false)).toList();

AddonCatalogResult _catalog({List<AddonCatalogProduct>? products = _tiers,
    int posts = 0, int captions = 0, bool enabled = true, bool eligible = true}) => AddonCatalogResult(
      enabled: enabled, eligible: eligible, productId: 'postdee_post100_caption50',
      postUnits: 100, aiCaptions: 50, priceThb: 49, policyVersion: 2,
      creditsExpire: false, expiresAt: null, purchasedPacks: 0,
      addonPostUnits: posts, addonAiCaptions: captions,
      catalogVersion: products == null ? null : 3, products: products);

AddonConfirmationResult _confirmed(int posts, int captions, {String? productId}) =>
    AddonConfirmationResult(confirmed: true, transactionId: 'fixture-receipt',
        postUnits: posts, aiCaptions: captions, policyVersion: 2,
        creditsExpire: false, expiresAt: null, productId: productId);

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
      : super(sessionStore: sessions, gateway: _NoCheckoutGateway(),
          useRevenueCat: false);
  bool pending = false;
  int productReads = 0;
  final purchases = <String>[];
  @override
  bool get hasPendingConfirmation => pending;
  @override
  Future<List<StoreProductInfo>> loadPaidProducts() async {
    productReads++;
    return [
      StoreProductInfo(id: starterProductId, title: '', description: '',
          price: '€5.49'),
      StoreProductInfo(id: productId, title: '', description: '', price: '€8.49'),
    ];
  }
  @override
  Future<StoreSubscriptionVerificationResult> startStarterSubscription() {
    purchases.add('starter');
    return Future.error(StateError('Unexpected subscription'));
  }
  @override
  Future<StoreSubscriptionVerificationResult> startProSubscription() {
    purchases.add('pro');
    return Future.error(StateError('Unexpected subscription'));
  }
}

class _TierAddon extends StoreAddonService {
  _TierAddon(PostDeeAuthSessionStore sessions) : super(sessionStore: sessions);
  AddonCatalogResult catalog = _catalog();
  int catalogReads = 0;
  int legacyReads = 0;
  int legacyPurchases = 0;
  int retries = 0;
  bool pending = false;
  bool supported = true;
  Object? catalogError;
  Future<AddonCatalogResult>? catalogGate;
  final queries = <String>[];
  final purchases = <String>[];
  final missing = <String>{};
  final errors = <String, Object>{};
  final gates = <String, Future<StoreProductInfo?>>{};
  final prices = <String, String>{
    'postdee_post40_caption25': '€1,49',
    'postdee_post90_caption50': '¥290',
    'postdee_post190_caption100': 'CHF 5.75',
  };
  Future<AddonConfirmationResult>? purchaseGate;
  @override
  bool get supportsPlatform => supported;
  @override
  bool get hasPendingPurchase => pending;
  @override
  Future<AddonCatalogResult> loadCatalog() async {
    catalogReads++;
    if (catalogError != null) throw catalogError!;
    return catalogGate == null ? catalog : await catalogGate!;
  }
  StoreProductInfo storeProduct(String id) => StoreProductInfo(
      id: id, title: 'Store item', description: '', price: prices[id]!);
  @override
  Future<StoreProductInfo?> loadProductFor(
      AddonCatalogResult catalog, AddonCatalogProduct product) async {
    queries.add(product.productId);
    if (errors.containsKey(product.productId)) throw errors[product.productId]!;
    if (gates.containsKey(product.productId)) return await gates[product.productId]!;
    return missing.contains(product.productId) ? null : storeProduct(product.productId);
  }
  @override
  Future<StoreProductInfo?> loadProduct(AddonCatalogResult catalog) async {
    legacyReads++;
    return const StoreProductInfo(id: 'postdee_post100_caption50', title: '',
        description: '', price: '€1.99');
  }
  @override
  Future<AddonConfirmationResult> purchaseProduct(String productId) async {
    purchases.add(productId);
    if (pending) throw const StoreAddonPendingException();
    if (purchaseGate != null) return await purchaseGate!;
    final product = catalog.products!.firstWhere((item) => item.productId == productId);
    return _confirmed(product.postUnits, product.aiCaptions, productId: productId);
  }
  @override
  Future<AddonConfirmationResult> purchase() async {
    legacyPurchases++;
    return _confirmed(100, 50);
  }
  @override
  Future<AddonConfirmationResult> retryPendingPurchase() async {
    retries++;
    pending = false;
    return _confirmed(100, 50);
  }
}

class _Fixture {
  _Fixture({this.language = 'en', this.dark = false, this.scale = 1});
  final String language;
  final bool dark;
  final double scale;
  final sessions = PostDeeAuthSessionStore(initialSession:
      const AuthSession(userId: _owner, idToken: 'fixture-token'));
  late final billing = _Subscriptions(sessions);
  late final addons = _TierAddon(sessions);
  int subscriptionReads = 0;
  int callbacks = 0;
  String plan = 'PRO';
  Widget app({bool withPreviousRoute = false}) {
    AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
    final paywall = PaywallScreen(sessionStore: sessions, service: billing,
      addonService: addons, onAddonPurchased: () => callbacks++,
      loadSubscription: () async {
        subscriptionReads++;
        return SubscriptionStatusResult(userId: _owner, plan: plan,
            status: 'ACTIVE', canSchedule: plan != 'BASIC',
            canUseAiCaptions: plan != 'BASIC', canUseAnalytics: false);
      });
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: Locale(language),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate],
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true,
            textScaler: TextScaler.linear(scale)), child: child!),
      home: withPreviousRoute ? Builder(builder: (context) => Scaffold(
        body: Column(children: [
          const Text('Previous page'),
          TextButton(onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => paywall)),
            child: const Text('Open packages')),
        ]),
      )) : paywall,
    );
  }
  void dispose() => sessions.dispose();
}

Finder _key(String key) => find.byKey(ValueKey(key));
Future<void> _reveal(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    tester.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);
    await tester.pump();
  }
  await tester.scrollUntilVisible(target, 250,
      scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

void _readable(WidgetTester tester, Finder label) {
  expect(label, findsOneWidget);
  final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: label, matching: find.byType(RichText)).first);
  expect(paragraph.didExceedMaxLines, isFalse);
  expect(paragraph.size.height,
      greaterThanOrEqualTo(paragraph.getMinIntrinsicHeight(paragraph.size.width) - .5));
}

// Credit packs were retired from sale on 2026-11-24. A catalog that still
// lists sale tiers must not bring back a pack to buy; leftover credits and the
// recovery of a purchase that was already charged stay.
void main() {
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.light));

  for (final language in ['th', 'en']) {
    testWidgets('enabled sale tiers in the catalog show no pack to buy ($language)',
        (tester) async {
      final fixture = _Fixture(language: language);
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      expect(find.byType(ChoiceChip), findsNothing);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -4000));
      await tester.pumpAndSettle();
      expect(_key('paywall-addon-tiers'), findsNothing);
      expect(_key('paywall-addon-card'), findsNothing);
      for (final tier in _tiers) {
        expect(_key('paywall-addon-card-${tier.productId}'), findsNothing);
        expect(_key('paywall-buy-addon-${tier.productId}'), findsNothing);
      }
      expect(find.textContaining(language == 'th' ? 'แพ็กเติม' : 'credit pack'),
          findsNothing);
      expect(fixture.addons.catalogReads, 1);
      expect(fixture.addons.queries, isEmpty);
      expect(fixture.addons.legacyReads, 0);
      expect(fixture.addons.purchases, isEmpty);
      expect(fixture.addons.legacyPurchases, 0);
      expect(fixture.subscriptionReads, 1);
      expect(tester.takeException(), isNull);
    });
  }

  for (final credits in [(17, 0), (0, 9)]) {
    testWidgets('the owned credit bank stays visible ($credits)', (tester) async {
      final fixture = _Fixture();
      fixture.addons.catalog = _catalog(products: _disabledTiers(),
          posts: credits.$1, captions: credits.$2);
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      final balance = _key('paywall-addon-balance');
      await _reveal(tester, balance);
      expect(
          find.text(
              'Credits remaining: ${credits.$1} post units · ${credits.$2} AI caption credits'),
          findsOneWidget);
      expect(fixture.addons.queries, isEmpty);
      expect(fixture.addons.catalogReads, 1);
      expect(fixture.addons.purchases, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a historical pending receipt is still confirmed and credited',
      (tester) async {
    final fixture = _Fixture();
    fixture.addons.pending = true;
    fixture.addons.catalog = _catalog(products: const [], posts: 12, captions: 8);
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    expect(_key('paywall-addon-pending-main'), findsOneWidget);
    final help = _key('paywall-addon-help');
    await _reveal(tester, help);
    await tester.tap(help);
    await tester.pumpAndSettle();
    expect(find.text('Purchase help'), findsOneWidget);
    expect(find.textContaining('postdee.support@gmail.com'), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    final retry = _key('paywall-retry-addon');
    await _reveal(tester, retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(fixture.addons.retries, 1);
    expect(fixture.addons.purchases, isEmpty);
    expect(fixture.addons.legacyPurchases, 0);
    expect(fixture.callbacks, 1);
    expect(find.text('Added 100 post units and 50 AI caption credits. Purchased credits do not expire. Your monthly quota is used first.'),
        findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(_key('paywall-addon-pending-main'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final lock in ['addon', 'subscription']) {
    testWidgets('an account-wide $lock pending purchase locks plan changes',
        (tester) async {
      final fixture = _Fixture();
      fixture.addons.pending = lock == 'addon';
      fixture.billing.pending = lock == 'subscription';
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      // A Pro member's Starter button is a downgrade, so it is outlined.
      final subscribe =
          find.widgetWithText(OutlinedButton, 'Subscribe Starter');
      await _reveal(tester, subscribe);
      expect(tester.widget<OutlinedButton>(subscribe).onPressed, isNull);
      if (lock == 'subscription') {
        expect(_key('paywall-addon-pending-main'), findsNothing);
      }
      expect(fixture.addons.purchases, isEmpty);
      expect(fixture.addons.legacyPurchases, 0);
      expect(fixture.billing.purchases, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  for (final language in ['th', 'en']) {
    for (final dark in [false, true]) {
      testWidgets('pending recovery and credit bank fit 320dp 2x ($language dark=$dark)',
          (tester) async {
        tester.view.physicalSize = const Size(320, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final fixture = _Fixture(language: language, dark: dark, scale: 2);
        fixture.addons.pending = true;
        fixture.addons.catalog = _catalog(products: _disabledTiers(),
            posts: 40, captions: 25);
        addTearDown(fixture.dispose);
        await tester.pumpWidget(fixture.app());
        await tester.pumpAndSettle();
        for (final label in language == 'th'
            ? ['ตรวจสอบการซื้อแพ็กเติมอีกครั้ง', 'ขอความช่วยเหลือเรื่องการซื้อ',
                'เครดิตคงเหลือ: โพสต์ 40 เครดิต · AI 25 เครดิต']
            : ['Check credit pack purchase again', 'Get purchase help',
                'Credits remaining: 40 post units · 25 AI caption credits']) {
          final target = find.text(label);
          await _reveal(tester, target);
          _readable(tester, target);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
