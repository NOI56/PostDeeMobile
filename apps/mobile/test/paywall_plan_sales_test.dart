import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/billing/paywall_screen.dart';
import 'package:postdee_mobile/features/billing/plan_sales_errors.dart';
import 'package:postdee_mobile/features/billing/store_addon_service.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';

import 'support/line_break_expectations.dart';

// Plan sales limits on the plans screen (2026-12-04): a paused or full plan
// keeps its card and benefits, shows "full for now" instead of its button,
// is never the recommended or primary plan, and a refusal at tap time is
// explained and the plans read again.

const _owner = 'plan-sales-paywall-owner';
const _businessSku = 'postdee_business_monthly';

SubscriptionStatusResult _status({
  String plan = 'BASIC',
  String? purchasedPlan,
  bool businessAvailable = true,
  bool? businessOffered,
  Map<String, Object?>? planSales,
}) =>
    SubscriptionStatusResult.fromJson({
      'userId': _owner,
      'plan': plan,
      'purchasedPlan': purchasedPlan,
      'status': 'ACTIVE',
      'businessPlanAvailable': businessAvailable,
      if (businessOffered != null) 'businessPlanOffered': businessOffered,
      if (planSales != null) 'planSales': planSales,
      'canSchedule': plan != 'BASIC',
      'canUseAiCaptions': plan != 'BASIC',
      'canUseAnalytics': false,
    });

Map<String, Object?> _closed(String reason) => {'open': false, 'reason': reason};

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

class _Billing extends StoreSubscriptionService {
  _Billing(PostDeeAuthSessionStore sessions)
      : super(sessionStore: sessions, gateway: _Gateway(), useRevenueCat: false);
  final operations = <String>[];
  Object? purchaseError;

  @override
  bool get supportsUnifiedRestore => true;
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
          id: _businessSku, title: '', description: '', price: '€10.99');

  Future<StoreSubscriptionVerificationResult> _buy(String plan) async {
    operations.add(plan);
    throw purchaseError ?? StateError('No purchase in this test');
  }

  @override
  Future<StoreSubscriptionVerificationResult> startStarterSubscription() =>
      _buy('starter');
  @override
  Future<StoreSubscriptionVerificationResult> startProSubscription() =>
      _buy('pro');
  @override
  Future<StoreSubscriptionVerificationResult> purchaseBusiness() =>
      _buy('business');
}

class _Addons extends StoreAddonService {
  _Addons(PostDeeAuthSessionStore sessions) : super(sessionStore: sessions);
  @override
  bool get supportsPlatform => false;
  @override
  Future<AddonCatalogResult> loadCatalog() async =>
      throw StateError('No credit packs in this test');
}

class _Fixture {
  _Fixture(this.answers);

  /// Subscription answers in order; the last one repeats.
  final List<SubscriptionStatusResult> answers;
  final sessions = PostDeeAuthSessionStore(
      initialSession:
          const AuthSession(userId: _owner, idToken: 'fixture-token'));
  late final billing = _Billing(sessions);
  var reads = 0;

  Widget app({String language = 'th'}) {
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
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!),
      home: PaywallScreen(
        sessionStore: sessions,
        service: billing,
        addonService: _Addons(sessions),
        reconnectAfterPurchase: false,
        loadSubscription: () async =>
            answers[reads++ < answers.length ? reads - 1 : answers.length - 1],
      ),
    );
  }

  Future<void> open(WidgetTester tester, {String language = 'th'}) async {
    tester.view.physicalSize = const Size(393, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(sessions.dispose);
    await tester.pumpWidget(app(language: language));
    await tester.pumpAndSettle();
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));

FilledButton _filled(WidgetTester tester, String key) =>
    tester.widget<FilledButton>(_key(key));

void main() {
  tearDown(() {
    PostDeeLayout.debugIsWebOverride = null;
    AppTheme.applyThemeMode(ThemeMode.light);
  });

  for (final (language, label, note, recommended, benefit) in [
    (
      'th',
      'เต็มชั่วคราว',
      'ยังไม่รับสมาชิกใหม่ในแพ็กเกจนี้',
      'แนะนำ',
      'เครดิตโพสต์ 250 ต่อเดือน'
    ),
    (
      'en',
      'Full for now',
      'Not taking new members on this plan yet',
      'Recommended',
      '250 post credits a month'
    ),
    (
      'vi',
      'Tạm thời đã đủ chỗ',
      'Gói này tạm chưa nhận thành viên mới',
      'Đề xuất',
      null
    ),
    (
      'tl',
      'Puno muna sa ngayon',
      'Hindi pa tumatanggap ng bagong miyembro ang plan na ito',
      'Recommended',
      null
    ),
  ]) {
    testWidgets('a full Pro keeps its card and is never recommended ($language)',
        (tester) async {
      final f = _Fixture([
        _status(planSales: {'PRO': _closed('FULL')}),
      ]);
      await f.open(tester, language: language);

      expect(_key('paywall-subscribe-pro'), findsNothing);
      final full = _filled(tester, 'paywall-sales-closed-pro');
      expect(full.onPressed, isNull);
      expect(find.descendant(of: _key('paywall-sales-closed-pro'),
          matching: find.text(label)), findsOneWidget);
      expect(
          find.descendant(
              of: _key('paywall-sales-closed-note-pro'),
              matching: findDisplayText(note),
              matchRoot: true),
          findsOneWidget);
      if (benefit != null) expect(find.text(benefit), findsOneWidget);
      expect(find.text(recommended), findsNothing);
      // Starter, the next open plan, carries the filled button instead.
      final starter = _key('paywall-subscribe-starter');
      expect(tester.widget<FilledButton>(starter).onPressed, isNotNull);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('paused and full look the same; open plans stay buyable',
      (tester) async {
    final f = _Fixture([
      _status(planSales: {
        'STARTER': _closed('CLOSED'),
        'PRO': _closed('FULL'),
      }),
    ]);
    await f.open(tester);
    expect(_filled(tester, 'paywall-sales-closed-starter').onPressed, isNull);
    expect(_filled(tester, 'paywall-sales-closed-pro').onPressed, isNull);
    expect(find.text('เต็มชั่วคราว'), findsNWidgets(2));
    // Business, still open, becomes the primary plan.
    expect(_filled(tester, 'paywall-subscribe-business').onPressed, isNotNull);
  });

  testWidgets('Business closed while offered still shows its card with the label',
      (tester) async {
    final f = _Fixture([
      _status(
          businessAvailable: false,
          businessOffered: true,
          planSales: {'BUSINESS': _closed('CLOSED')}),
    ]);
    await f.open(tester);
    expect(_key('paywall-subscribe-business'), findsNothing);
    expect(_filled(tester, 'paywall-sales-closed-business').onPressed, isNull);
    expect(find.text('เครดิตโพสต์ 700 ต่อเดือน'), findsOneWidget);
    // Pro is still open and keeps its recommended badge.
    expect(find.text('แนะนำ'), findsOneWidget);
    expect(_filled(tester, 'paywall-subscribe-pro').onPressed, isNotNull);
  });

  testWidgets('Business that is not offered at all stays hidden',
      (tester) async {
    final f = _Fixture([
      _status(
          businessAvailable: false,
          businessOffered: false,
          planSales: {'BUSINESS': _closed('CLOSED')}),
    ]);
    await f.open(tester);
    expect(_key('paywall-sales-closed-business'), findsNothing);
    expect(_key('paywall-subscribe-business'), findsNothing);
    expect(find.text('Business'), findsNothing);
  });

  testWidgets('a paying Business member keeps today\'s plan card',
      (tester) async {
    final f = _Fixture([
      _status(
          plan: 'BUSINESS',
          purchasedPlan: 'BUSINESS',
          businessAvailable: false,
          businessOffered: true,
          planSales: {'BUSINESS': _closed('FULL')}),
    ]);
    await f.open(tester);
    expect(_key('paywall-sales-closed-business'), findsNothing);
    expect(find.text('แพ็กเกจปัจจุบัน'), findsOneWidget);
  });

  for (final (language, message) in [
    (
      'th',
      'แพ็กเกจนี้เต็มชั่วคราว ยังไม่ได้ตัดเงิน ลองแพ็กเกจอื่นหรือกลับมาใหม่ภายหลัง'
    ),
    (
      'en',
      'This plan is full for now. You have not been charged. Try another plan or come back later.'
    ),
    (
      'vi',
      'Gói này tạm thời đã đủ chỗ. Bạn chưa bị tính tiền. Hãy thử gói khác hoặc quay lại sau.'
    ),
  ]) {
    testWidgets('a plan that fills up at tap time says so and reloads ($language)',
        (tester) async {
      final f = _Fixture([
        _status(),
        _status(planSales: {'PRO': _closed('FULL')}),
      ]);
      f.billing.purchaseError = const StorePlanSalesClosedException(
          plan: 'PRO', reason: PlanSaleClosedReason.full);
      await f.open(tester, language: language);
      expect(f.reads, 1);

      final buy = _key('paywall-subscribe-pro');
      await tester.ensureVisible(buy);
      await tester.pumpAndSettle();
      await tester.tap(buy);
      await tester.pumpAndSettle();

      expect(f.billing.operations, ['pro']);
      expect(find.text(message), findsOneWidget);
      expect(f.reads, 2);
      expect(_key('paywall-subscribe-pro'), findsNothing);
      expect(_filled(tester, 'paywall-sales-closed-pro').onPressed, isNull);
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the website shows the same label on a full plan',
      (tester) async {
    PostDeeLayout.debugIsWebOverride = true;
    final f = _Fixture([
      _status(planSales: {'PRO': _closed('FULL')}),
    ]);
    await f.open(tester);
    expect(_key('paywall-subscribe-starter'), findsNothing);
    expect(_key('paywall-subscribe-pro'), findsNothing);
    expect(_filled(tester, 'paywall-sales-closed-pro').onPressed, isNull);
    expect(find.text('เต็มชั่วคราว'), findsOneWidget);
    expect(findDisplayText('ยังไม่รับสมาชิกใหม่ในแพ็กเกจนี้'), findsOneWidget);
  });
}
