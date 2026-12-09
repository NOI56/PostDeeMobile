import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/billing/paywall_screen.dart';
import 'package:postdee_mobile/features/billing/store_addon_service.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';

// Credit packs were retired from sale on 2026-11-24: the paywall shows only
// the plans, keeps leftover purchased credits visible and still confirms a
// purchase that was already charged.
void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: 'owner-a', idToken: 'dummy')));
  tearDown(PostDeeAuthSessionStore.instance.clear);

  Future<void> show(WidgetTester tester, _Addon addon,
      {VoidCallback? onPurchased,
      String plan = 'PRO',
      bool unlimitedPosts = false}) async {
    await tester.pumpWidget(MaterialApp(
        home: PaywallScreen(
            service: StoreSubscriptionService(
                gateway: _Store(), useRevenueCat: false),
            addonService: addon,
            onAddonPurchased: onPurchased,
            loadSubscription: () async => SubscriptionStatusResult(
                userId: 'owner-a',
                plan: plan,
                status: 'ACTIVE',
                unlimitedPosts: unlimitedPosts,
                canSchedule: true,
                canUseAiCaptions: true,
                canUseAnalytics: true))));
    await tester.pumpAndSettle();
  }

  testWidgets('a pack on sale in an older catalog is still not offered',
      (tester) async {
    final addon = _Addon();
    await show(tester, addon);
    expect(find.byKey(const ValueKey('paywall-main-plans-category')),
        findsNothing);
    expect(find.byKey(const ValueKey('paywall-addons-category')), findsNothing);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -4000));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('paywall-addon-card')), findsNothing);
    expect(find.byKey(const ValueKey('paywall-buy-addon')), findsNothing);
    expect(find.text('โพสต์เพิ่ม 100 เครดิต + AI แคปชั่น 50 เครดิต'),
        findsNothing);
    expect(find.textContaining('ซื้อครั้งเดียว'), findsNothing);
    expect(addon.productReads, 0);
    expect(addon.purchaseCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the purchased balance stays visible while credits remain',
      (tester) async {
    final addon =
        _Addon(enabled: false, addonPostUnits: 70, addonAiCaptions: 25);
    await show(tester, addon);
    final balance = find.byKey(const ValueKey('paywall-addon-balance'));
    await tester.scrollUntilVisible(balance, 400);
    expect(find.text('เครดิตซื้อเพิ่มคงเหลือ: โพสต์ 70 · AI 25'),
        findsOneWidget);
    expect(addon.purchaseCalls, 0);
  });

  // Business has 700 post credits a month since 2026-12-09, so leftover
  // credits are usable on Business like on Starter and Pro.
  testWidgets('Business with a monthly limit shows its purchased balance',
      (tester) async {
    final addon =
        _Addon(enabled: false, addonPostUnits: 70, addonAiCaptions: 25);
    await show(tester, addon, plan: 'BUSINESS');
    final balance = find.byKey(const ValueKey('paywall-addon-balance'));
    await tester.scrollUntilVisible(balance, 400);
    expect(find.text('เครดิตซื้อเพิ่มคงเหลือ: โพสต์ 70 · AI 25'),
        findsOneWidget);
  });

  testWidgets('unlimited Business from an older server shows no balance',
      (tester) async {
    final addon =
        _Addon(enabled: false, addonPostUnits: 70, addonAiCaptions: 25);
    await show(tester, addon, plan: 'BUSINESS', unlimitedPosts: true);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -4000));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('paywall-addon-balance')), findsNothing);
  });

  testWidgets('a charged purchase is confirmed without buying again',
      (tester) async {
    final addon = _Addon(enabled: false, waiting: true);
    var callbacks = 0;
    await show(tester, addon, onPurchased: () => callbacks++);
    expect(find.byKey(const ValueKey('paywall-addon-pending-main')),
        findsOneWidget);
    final help = find.byKey(const ValueKey('paywall-addon-help'));
    await tester.ensureVisible(help);
    await tester.pumpAndSettle();
    await tester.tap(help);
    await tester.pumpAndSettle();
    expect(find.text('ช่วยตรวจสอบการซื้อ'), findsOneWidget);
    expect(find.textContaining('postdee.support@gmail.com'), findsOneWidget);
    expect(find.textContaining('อย่าซื้อซ้ำ'), findsOneWidget);
    await tester.tap(find.text('รับทราบ'));
    await tester.pumpAndSettle();
    final retry = find.byKey(const ValueKey('paywall-retry-addon'));
    await tester.ensureVisible(retry);
    await tester.pumpAndSettle();
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(find.text('เติมเครดิตสำเร็จ'), findsOneWidget);
    expect(callbacks, 1);
    expect(addon.retryCalls, 1);
    expect(addon.purchaseCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a confirmation still pending keeps the recovery on screen',
      (tester) async {
    final addon = _Addon(enabled: false, waiting: true, retryPending: true);
    await show(tester, addon);
    final retry = find.byKey(const ValueKey('paywall-retry-addon'));
    await tester.ensureVisible(retry);
    await tester.pumpAndSettle();
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(find.text('เติมเครดิตสำเร็จ'), findsNothing);
    expect(find.byKey(const ValueKey('paywall-retry-addon')), findsOneWidget);
    expect(addon.retryCalls, 1);
    expect(addon.purchaseCalls, 0);
  });
}

class _Addon extends StoreAddonService {
  _Addon(
      {this.enabled = true,
      this.waiting = false,
      this.retryPending = false,
      this.addonPostUnits = 0,
      this.addonAiCaptions = 0});
  final int addonPostUnits, addonAiCaptions;
  final bool enabled, retryPending;
  final bool eligible = true;
  var purchaseCalls = 0;
  var productReads = 0;
  var retryCalls = 0;
  bool waiting;
  @override
  bool get hasPendingPurchase => waiting;
  @override
  Future<AddonCatalogResult> loadCatalog() async => AddonCatalogResult(
      enabled: enabled,
      eligible: eligible,
      productId: 'postdee_post100_caption50',
      postUnits: 100,
      aiCaptions: 50,
      priceThb: 49,
      policyVersion: 2,
      creditsExpire: false,
      expiresAt: null,
      purchasedPacks: 0,
      addonPostUnits: addonPostUnits,
      addonAiCaptions: addonAiCaptions);
  @override
  Future<StoreProductInfo?> loadProduct(AddonCatalogResult catalog) async =>
      ++productReads > 0
          ? const StoreProductInfo(
              id: 'postdee_post100_caption50',
              title: 'Pack',
              description: '',
              price: '€1.49')
          : null;
  @override
  bool get supportsPlatform => true;
  @override
  Future<AddonConfirmationResult> retryPendingPurchase() async {
    retryCalls++;
    if (retryPending) throw const StoreAddonPendingException();
    waiting = false;
    return const AddonConfirmationResult(
        confirmed: true,
        transactionId: 'txn-1',
        postUnits: 100,
        aiCaptions: 50,
        policyVersion: 2,
        creditsExpire: false,
        expiresAt: null);
  }

  @override
  Future<AddonConfirmationResult> purchase() async {
    purchaseCalls++;
    return const AddonConfirmationResult(
        confirmed: true,
        transactionId: 'txn-1',
        postUnits: 100,
        aiCaptions: 50,
        policyVersion: 2,
        creditsExpire: false,
        expiresAt: null);
  }
}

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
      throw UnimplementedError();
}
