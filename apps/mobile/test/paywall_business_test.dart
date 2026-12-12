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

const _owner = 'business-paywall-owner';
const _businessSku = 'postdee_business_monthly';

// Business has 700 post credits a month since 2026-12-09 (unlimited
// before), so the server no longer sends unlimitedPosts for it.
SubscriptionStatusResult _status(String plan,
        {bool available = true,
        String? purchasedPlan,
        Map<String, int>? extraSetsByPlan,
        PostStatsAccess postStats = PostStatsAccess.off}) =>
    SubscriptionStatusResult(
        userId: _owner,
        plan: plan,
        status: 'ACTIVE',
        purchasedPlan: purchasedPlan,
        businessPlanAvailable: available,
        monthlyPostLimit: plan == 'BUSINESS' ? 700 : 3,
        extraAccountSetsByPlan: extraSetsByPlan,
        maxProfileLinks: plan == 'BUSINESS' ? 50 : 2,
        canSchedule: plan != 'BASIC',
        canUseAiCaptions: plan != 'BASIC',
        canUseAnalytics: false,
        postStats: postStats);

StoreSubscriptionVerificationResult _verified({bool available = true}) =>
    StoreSubscriptionVerificationResult(
        purchase: StorePurchaseResult(
            provider: 'store',
            platform: 'ANDROID',
            productId: _businessSku,
            verifiedAt: DateTime.utc(2026, 11, 3)),
        subscription: _status('BUSINESS', available: available));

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
      : super(
            sessionStore: sessions, gateway: _Gateway(), useRevenueCat: false);
  int paidReads = 0;
  int businessReads = 0;
  String starterPrice = '€5.49';
  String proPrice = '€8.49';
  bool pending = false;
  bool businessSupported = true;
  Object? quoteError;
  StoreProductInfo? quote = const StoreProductInfo(
      id: _businessSku,
      title: 'Store business',
      description: '',
      price: '€10,99');
  Future<StoreProductInfo?>? quoteGate;
  final operations = <String>[];
  Future<StoreSubscriptionVerificationResult>? purchaseGate;
  Object? purchaseError;
  @override
  bool get supportsUnifiedRestore => true;
  @override
  bool get supportsBusinessSubscriptions => businessSupported;
  @override
  bool get hasPendingConfirmation => pending;
  @override
  Future<List<StoreProductInfo>> loadPaidProducts() async {
    paidReads++;
    return [
      StoreProductInfo(
          id: starterProductId, title: '', description: '', price: starterPrice),
      StoreProductInfo(
          id: productId, title: '', description: '', price: proPrice)
    ];
  }

  @override
  Future<StoreProductInfo?> loadBusinessProduct() async {
    businessReads++;
    if (quoteError != null) throw quoteError!;
    return quoteGate == null ? quote : await quoteGate!;
  }

  @override
  Future<StoreSubscriptionVerificationResult> purchaseBusiness() async {
    operations.add('business');
    if (purchaseError != null) throw purchaseError!;
    return purchaseGate == null ? _verified() : await purchaseGate!;
  }

  @override
  Future<StoreSubscriptionVerificationResult> startStarterSubscription() async {
    operations.add('starter');
    throw StateError('Wrong plan action');
  }

  @override
  Future<StoreSubscriptionVerificationResult> startProSubscription() async {
    operations.add('pro');
    throw StateError('Wrong plan action');
  }

  @override
  Future<StoreSubscriptionVerificationResult> retryPendingConfirmation() async {
    operations.add('retry');
    pending = false;
    return _verified(available: false);
  }

  @override
  Future<StoreSubscriptionVerificationResult> restoreSubscription() async {
    operations.add('restore');
    return _verified(available: false);
  }
}

class _Addons extends StoreAddonService {
  _Addons(PostDeeAuthSessionStore sessions) : super(sessionStore: sessions);
  bool pending = false;
  @override
  bool get hasPendingPurchase => pending;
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
  final sessions = PostDeeAuthSessionStore(
      initialSession:
          const AuthSession(userId: _owner, idToken: 'fixture-token'));
  late final billing = _Billing(sessions);
  late final addons = _Addons(sessions);
  String plan = 'BASIC';
  String? purchasedPlan;
  bool available = true;
  Map<String, int>? extraSetsByPlan;
  PostStatsAccess postStats = PostStatsAccess.off;
  int reads = 0;
  final callbacks = <String>[];
  Widget app({String language = 'en', bool dark = false, double scale = 1}) {
    AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
    return MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: Locale(language),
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
                textScaler: TextScaler.linear(scale), disableAnimations: true),
            child: child!),
        home: PaywallScreen(
            sessionStore: sessions,
            service: billing,
            addonService: addons,
            onSubscribed: callbacks.add,
            loadSubscription: () async {
              reads++;
              return _status(plan,
                  available: available,
                  purchasedPlan: purchasedPlan,
                  extraSetsByPlan: extraSetsByPlan,
                  postStats: postStats);
            }));
  }

  void dispose() => sessions.dispose();
}

Finder _key(String value) => find.byKey(ValueKey(value));
Future<void> _reveal(WidgetTester tester, Finder target,
    {bool settle = true}) async {
  if (target.evaluate().isEmpty) {
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(0);
    await tester.pump();
  }
  await tester.scrollUntilVisible(target, 300,
      scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(target);
  if (settle) await tester.pumpAndSettle();
}

void main() {
  final previewDirectory = Platform.environment['POSTDEE_BUSINESS_PREVIEW_DIR'];
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.light));

  // Plans page clarity (owner, 2026-12-09): every paid card lists the same
  // rows in the same order, each card says who it is for, and the daily
  // limit shows once under the cards instead of as a Business footnote.
  for (final (language, rows, subtitles, dailyNote, explainer) in [
    (
      'th',
      {
        'Starter': [
          'เครดิตโพสต์ 120 ต่อเดือน',
          'เครดิตแคปชั่น AI 50 ต่อเดือน',
          'ตั้งเวลาล่วงหน้าได้ 10 วัน',
          'ลิงก์ร้าน 7 ลิงก์',
          'ธีมลิงก์ร้าน 3D การ์ตูน และพรีเมียม',
          'ซื้อบัญชีเพิ่มไม่ได้',
        ],
        'Pro': [
          'เครดิตโพสต์ 250 ต่อเดือน',
          'เครดิตแคปชั่น AI 120 ต่อเดือน',
          'ตั้งเวลาล่วงหน้าได้ 15 วัน',
          'ลิงก์ร้าน 20 ลิงก์',
          'ทุกอย่างใน Starter',
          'ซื้อบัญชีเพิ่มได้ 1 บัญชี',
        ],
        'Business': [
          'เครดิตโพสต์ 700 ต่อเดือน',
          'เครดิตแคปชั่น AI 220 ต่อเดือน',
          'ตั้งเวลาล่วงหน้าได้ 30 วัน',
          'ลิงก์ร้าน 50 ลิงก์',
          'ทุกอย่างใน Pro',
          'ซื้อบัญชีเพิ่มได้ 5 บัญชี',
        ],
        'Basic': ['ลิงก์ร้าน 2 ลิงก์', 'ตั้งเวลาไม่ได้'],
      },
      {
        'basic': 'ลองใช้ก่อน',
        'starter': 'ร้านที่เริ่มลงคลิปทุกวัน',
        'pro': 'ร้านที่ลงหลายคลิปต่อวัน',
        'business': 'ร้านที่ลงคลิปเยอะทุกวัน',
      },
      'ทุกแพ็กเกจ แต่ละบัญชีโซเชียลโพสต์ได้วันละไม่เกิน 15 โพสต์ต่อช่องทาง',
      '1 เครดิตโพสต์ = 1 คลิปลง 1 ช่องทาง เช่น คลิปเดียวลง 3 ช่องทางใช้ 3 เครดิต',
    ),
    (
      'en',
      {
        'Starter': [
          '120 post credits a month',
          '50 AI caption credits a month',
          'Schedule up to 10 days ahead',
          'Store link: 7 links',
          'Store link themes: 3D, Cartoon and Premium',
          'Cannot buy more accounts',
        ],
        'Pro': [
          '250 post credits a month',
          '120 AI caption credits a month',
          'Schedule up to 15 days ahead',
          'Store link: 20 links',
          'Everything in Starter',
          'Buy up to 1 more account',
        ],
        'Business': [
          '700 post credits a month',
          '220 AI caption credits a month',
          'Schedule up to 30 days ahead',
          'Store link: 50 links',
          'Everything in Pro',
          'Buy up to 5 more accounts',
        ],
        'Basic': ['Store link: 2 links', 'No scheduling'],
      },
      {
        'basic': 'Try it out',
        'starter': 'Shops posting every day',
        'pro': 'Shops posting several clips a day',
        'business': 'Shops posting a lot every day',
      },
      'On every plan, each social account can post up to 15 times a day per channel.',
      '1 post credit = 1 clip to 1 channel. One clip to 3 channels uses 3 credits.',
    ),
  ]) {
    testWidgets('paid cards share one row order, with subtitles ($language)',
        (tester) async {
      tester.view.physicalSize = const Size(393, 5000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fixture = _Fixture()
        ..extraSetsByPlan = const {
          'BASIC': 0,
          'STARTER': 0,
          'PRO': 1,
          'BUSINESS': 5,
        };
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app(language: language));
      await tester.pumpAndSettle();

      List<String> cardRows(String name) {
        final card = find
            .ancestor(
                of: find.text(name),
                matching: find.byWidgetPredicate((widget) =>
                    widget.runtimeType.toString() == '_PlanCard'))
            .first;
        final marks = find.descendant(
            of: card,
            matching: find.byWidgetPredicate((widget) =>
                widget is Icon &&
                (widget.icon == Icons.check_circle ||
                    widget.icon == Icons.remove)));
        return [
          for (final mark in marks.evaluate())
            tester
                .widget<Text>(find.descendant(
                    of: find
                        .ancestor(
                            of: find.byElementPredicate(
                                (element) => element == mark),
                            matching: find.byType(Row))
                        .first,
                    matching: find.byType(Text)))
                .data!,
        ];
      }

      for (final entry in rows.entries) {
        final actual = cardRows(entry.key);
        if (entry.key == 'Basic') {
          // The welcome-credit line (server driven) leads the Basic card.
          expect(actual.length, 3, reason: '$actual');
          expect(actual.sublist(1), entry.value);
        } else {
          expect(actual, entry.value, reason: entry.key);
        }
      }
      for (final entry in subtitles.entries) {
        final subtitle = _key('paywall-plan-subtitle-${entry.key}');
        expect(subtitle, findsOneWidget);
        expect(find.descendant(of: subtitle, matching: find.text(entry.value)),
            findsOneWidget);
      }
      // One daily-limit note for every plan; no Business footnote.
      expect(find.text(dailyNote), findsOneWidget);
      expect(_key('paywall-daily-post-limit-note'), findsOneWidget);
      for (final id in ['basic', 'starter', 'pro', 'business']) {
        expect(_key('paywall-plan-footnote-$id'), findsNothing);
      }
      expect(find.textContaining('วันละไม่เกิน 15 โพสต์', skipOffstage: false),
          language == 'th' ? findsOneWidget : findsNothing);
      // The note sits under the last card, above the renewal note.
      expect(
          tester.getTopLeft(find.text(dailyNote)).dy,
          greaterThan(tester
              .getBottomLeft(_key('paywall-subscribe-business'))
              .dy));
      expect(
          tester.getTopLeft(find.text(dailyNote)).dy,
          lessThan(tester
              .getTopLeft(_key('paywall-monthly-renewal-note'))
              .dy));
      expect(
          find.descendant(
              of: _key('paywall-unit-explainer'),
              matching: find.text(explainer)),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (language, subtitle, row, note) in [
    ('vi', 'Shop đăng nhiều video mỗi ngày', '250 lượt đăng mỗi tháng',
        'Ở mọi gói, mỗi tài khoản mạng xã hội đăng tối đa 15 bài mỗi ngày trên mỗi kênh.'),
    ('tl', 'Mga shop na nagpo-post ng ilang clip bawat araw',
        '250 post credit bawat buwan',
        'Sa bawat plan, ang bawat social account ay makakapag-post ng hanggang 15 beses kada araw sa bawat channel.'),
    ('ja', '1日に何本も投稿するショップに', '毎月250投稿クレジット',
        'すべてのプランで、各SNSアカウントはチャンネルごとに1日最大15回まで投稿できます。'),
    ('es', 'Tiendas que publican varios clips al día',
        '250 créditos de publicación al mes',
        'En todos los planes, cada cuenta de red social puede publicar hasta 15 veces al día por canal.'),
    ('pt', 'Lojas que postam vários clipes por dia',
        '250 créditos de post por mês',
        'Em todos os planos, cada conta de rede social pode postar até 15 vezes por dia em cada canal.'),
  ]) {
    testWidgets('the new plan card lines are translated ($language)',
        (tester) async {
      tester.view.physicalSize = const Size(393, 5000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app(language: language));
      await tester.pumpAndSettle();
      expect(find.text(subtitle), findsOneWidget);
      expect(find.text(row), findsOneWidget);
      expect(find.text(note), findsOneWidget);
      expect(find.textContaining('post credits a month'), findsNothing);
      expect(find.textContaining('AI caption credits a month'), findsNothing);
      expect(find.textContaining('Schedule up to'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  // What an extra account holds (owner, 2026-12-13): under "buy up to N",
  // Pro and Business say each account has its own channels and post
  // calendar, and post stats too while the server has them on. Starter's
  // "cannot buy" line says nothing more.
  for (final (language, stats, one, detail) in [
    ('th', false, 'ซื้อบัญชีเพิ่มได้ 1 บัญชี',
        'แต่ละบัญชีมีช่องทางและปฏิทินโพสต์ของตัวเอง'),
    ('th', true, 'ซื้อบัญชีเพิ่มได้ 1 บัญชี',
        'แต่ละบัญชีมีช่องทาง ปฏิทินโพสต์ และสถิติโพสต์ของตัวเอง'),
    ('en', false, 'Buy up to 1 more account',
        'Each account has its own channels and post calendar'),
    ('en', true, 'Buy up to 1 more account',
        'Each account has its own channels, post calendar and post stats'),
  ]) {
    testWidgets(
        'Pro and Business say what an extra account holds '
        '($language, stats ${stats ? 'on' : 'off'})', (tester) async {
      final fixture = _Fixture()
        ..extraSetsByPlan = const {
          'BASIC': 0,
          'STARTER': 0,
          'PRO': 1,
          'BUSINESS': 5,
        }
        ..postStats = stats
            ? const PostStatsAccess(enabled: true, included: false)
            : PostStatsAccess.off;
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app(language: language));
      await tester.pumpAndSettle();
      for (final plan in ['pro', 'business']) {
        final line = _key('paywall-plan-feature-detail-$plan');
        await _reveal(tester, line);
        // keepWordsTogether joins Thai compounds with an invisible joiner.
        expect(tester.widget<Text>(line).data!.replaceAll('\u2060', ''),
            detail);
      }
      expect(_key('paywall-plan-feature-detail-starter'), findsNothing);
      expect(_key('paywall-plan-feature-detail-basic'), findsNothing);
      // The line sits under Pro's "buy up to 1" row.
      await _reveal(tester, find.text(one));
      expect(
          tester.getTopLeft(_key('paywall-plan-feature-detail-pro')).dy,
          greaterThan(tester.getTopLeft(find.text(one)).dy));
      expect(tester.takeException(), isNull);
    });
  }

  // Without the server's numbers there is no extra-account row, so no line.
  testWidgets('no extra-account row, no line about what an account holds',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app(language: 'th'));
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate((widget) {
      final key = widget.key;
      return key is ValueKey<String> &&
          key.value.startsWith('paywall-plan-feature-detail-');
    }), findsNothing);
  });

  // Extra accounts per plan (owner, 2026-12-09): Starter cannot buy, Pro
  // can buy 1 and Business 5. The cards name them only when the server
  // sends `extraAccountSetsByPlan`, with the server's numbers.
  for (final (language, cannot, one, five) in [
    ('th', 'ซื้อบัญชีเพิ่มไม่ได้', 'ซื้อบัญชีเพิ่มได้ 1 บัญชี',
        'ซื้อบัญชีเพิ่มได้ 5 บัญชี'),
    ('en', 'Cannot buy more accounts', 'Buy up to 1 more account',
        'Buy up to 5 more accounts'),
  ]) {
    testWidgets('plan cards name the extra accounts each plan can buy ($language)',
        (tester) async {
      final fixture = _Fixture()
        ..extraSetsByPlan = const {
          'BASIC': 0,
          'STARTER': 0,
          'PRO': 1,
          'BUSINESS': 5,
        };
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app(language: language));
      await tester.pumpAndSettle();
      // Starter: one greyed "cannot buy" line; Basic gets none.
      await _reveal(tester, find.text(cannot));
      expect(find.text(cannot), findsOneWidget);
      final starterRow =
          find.ancestor(of: find.text(cannot), matching: find.byType(Row)).first;
      expect(find.descendant(of: starterRow, matching: find.byIcon(Icons.remove)),
          findsOneWidget);
      expect(
          find.descendant(
              of: starterRow, matching: find.byIcon(Icons.check_circle)),
          findsNothing);
      await _reveal(tester, find.text(one));
      expect(find.text(one), findsOneWidget);
      await _reveal(tester, find.text(five));
      expect(find.text(five), findsOneWidget);
      final businessRow =
          find.ancestor(of: find.text(five), matching: find.byType(Row)).first;
      expect(
          find.descendant(
              of: businessRow, matching: find.byIcon(Icons.check_circle)),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('plan cards use the server numbers for extra accounts',
      (tester) async {
    final fixture = _Fixture()
      ..extraSetsByPlan = const {'STARTER': 2, 'PRO': 3, 'BUSINESS': 7};
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    for (final line in [
      'Buy up to 2 more accounts',
      'Buy up to 3 more accounts',
      'Buy up to 7 more accounts',
    ]) {
      await _reveal(tester, find.text(line));
      expect(find.text(line), findsOneWidget);
    }
    expect(find.text('Cannot buy more accounts'), findsNothing);
    expect(find.text('Buy up to 1 more account'), findsNothing);
  });

  testWidgets('without the server field the cards name no extra accounts',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await _reveal(tester, find.text('Business'));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -4000));
    await tester.pumpAndSettle();
    expect(find.textContaining('more account'), findsNothing);
    expect(find.text('Cannot buy more accounts'), findsNothing);
  });
  for (final language in ['th', 'en']) {
    testWidgets('Business cancellation is quiet ($language)', (tester) async {
      final fixture = _Fixture();
      fixture.billing.purchaseError = const StoreSubscriptionPurchaseCancelledException();
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app(language: language));
      await tester.pumpAndSettle();
      final buy = _key('paywall-subscribe-business');
      await _reveal(tester, buy);
      await tester.tap(buy);
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
      expect(fixture.billing.operations, ['business']);
      expect(fixture.callbacks, isEmpty);
      expect(tester.widget<OutlinedButton>(buy).onPressed, isNotNull);
    });

    testWidgets('Business ownership reconciliation explains recovery without success ($language)',
        (tester) async {
      final fixture = _Fixture();
      fixture.billing.purchaseError =
          const StoreBusinessPurchaseReconciliationException();
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app(language: language));
      await tester.pumpAndSettle();
      final buy = _key('paywall-subscribe-business');
      await _reveal(tester, buy);
      await tester.tap(buy);
      await tester.pumpAndSettle();
      expect(find.text(language == 'th'
          ? 'กรุณากู้คืนการซื้อ หรือตรวจสอบแพ็กเกจที่สมัครไว้ในร้านค้าแอปที่ใช้ซื้อ ก่อนสมัคร Business'
          : 'Restore purchases or check your current subscription in the app store you used before subscribing to Business.'),
          findsOneWidget);
      expect(fixture.billing.operations, ['business']);
      expect(fixture.callbacks, isEmpty);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Subscribed to Business'), findsNothing);
      expect(find.text('สมัคร Business สำเร็จ'), findsNothing);
      expect(find.textContaining(_businessSku), findsNothing);
      expect(tester.widget<OutlinedButton>(buy).onPressed, isNotNull);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
      'Business new sale stays unavailable without the supported billing provider',
      (tester) async {
    final fixture = _Fixture();
    fixture.billing.businessSupported = false;
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await _reveal(tester, find.text('Pro'));
    expect(find.text('Business'), findsNothing);
    expect(fixture.billing.businessReads, 0);
    expect(fixture.billing.operations, isEmpty);
    fixture.plan = 'BUSINESS';
    fixture.purchasedPlan = 'BUSINESS';
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await _reveal(tester, find.text('Business'));
    expect(find.text('Current plan'), findsOneWidget);
    expect(_key('paywall-subscribe-business'), findsNothing);
    expect(fixture.billing.businessReads, 0);
    expect(fixture.billing.operations, isEmpty);
  });
  testWidgets(
      'Business sale requires explicit backend availability and its own store quote',
      (tester) async {
    final fixture = _Fixture()..available = false;
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await _reveal(tester, find.text('Pro'));
    expect(find.text('Business'), findsNothing);
    expect(fixture.billing.businessReads, 0);
    expect(fixture.billing.operations, isEmpty);
    fixture.available = true;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await _reveal(tester, find.text('Business'));
    expect(find.text('700 post credits a month'), findsOneWidget);
    expect(find.text('Unlimited posts'), findsNothing);
    // The daily limit is one note under the cards, not a Business footnote.
    expect(_key('paywall-plan-footnote-business'), findsNothing);
    expect(
        find.text('On every plan, each social account can post up to 15 '
            'times a day per channel.'),
        findsOneWidget);
    expect(find.text('400 multi-channel post units/month'), findsNothing);
    expect(find.text('Store link: 50 links'), findsOneWidget);
    expect(find.text('220 AI caption credits a month'), findsOneWidget);
    expect(find.text('Schedule up to 30 days ahead'), findsOneWidget);
    expect(find.text('Everything in Pro'), findsOneWidget);
    expect(find.text('€10,99/month'), findsOneWidget);
    expect(
        tester
            .widget<OutlinedButton>(_key('paywall-subscribe-business'))
            .onPressed,
        isNotNull);
    expect(fixture.billing.businessReads, 1);
    expect(fixture.billing.operations, isEmpty);
  });

  testWidgets(
      'Business checkout keeps the selected plan action',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    final buy = _key('paywall-subscribe-business');
    await _reveal(tester, buy);
    await tester.tap(buy);
    await tester.pumpAndSettle();
    expect(fixture.billing.operations, ['business']);
    expect(fixture.callbacks, ['business']);
    expect(find.text('Subscribed to Business'), findsOneWidget);
    expect(fixture.billing.businessReads, 1);
  });

  for (final missing in ['null', 'wrong-id', 'blank', 'error']) {
    testWidgets('Business $missing quote cannot enable checkout and can retry',
        (tester) async {
      final fixture = _Fixture();
      if (missing == 'error') {
        fixture.billing.quoteError = StateError('Store offline');
      }
      fixture.billing.quote = missing == 'null'
          ? null
          : StoreProductInfo(
              id: missing == 'wrong-id' ? 'postdee_pro_monthly' : _businessSku,
              title: '',
              description: '',
              price: missing == 'blank' ? '  ' : '€10,99');
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      await _reveal(tester, _key('paywall-subscribe-business'));
      expect(
          tester
              .widget<OutlinedButton>(_key('paywall-subscribe-business'))
              .onPressed,
          isNull);
      final retry = _key('paywall-business-price-error');
      await _reveal(tester, retry);
      fixture.billing.quoteError = null;
      fixture.billing.quote = const StoreProductInfo(
          id: _businessSku, title: '', description: '', price: 'CHF 11.00');
      await tester.tap(retry);
      await tester.pumpAndSettle();
      await _reveal(tester, _key('paywall-subscribe-business'));
      expect(
          tester
              .widget<OutlinedButton>(_key('paywall-subscribe-business'))
              .onPressed,
          isNotNull);
      expect(find.text('CHF 11.00/month'), findsOneWidget);
      expect(fixture.reads, 1);
      expect(fixture.billing.paidReads, 1);
      expect(fixture.billing.businessReads, 2);
      expect(fixture.billing.operations, isEmpty);
    });
  }

  testWidgets('Business loading quote stays disabled without an invented price',
      (tester) async {
    final fixture = _Fixture();
    final quote = Completer<StoreProductInfo?>();
    fixture.billing.quoteGate = quote.future;
    addTearDown(fixture.dispose);
    addTearDown(() {
      if (!quote.isCompleted) quote.complete(null);
    });
    await tester.pumpWidget(fixture.app());
    await tester.pump(const Duration(milliseconds: 200));
    await _reveal(tester, _key('paywall-subscribe-business'), settle: false);
    expect(
        tester
            .widget<OutlinedButton>(_key('paywall-subscribe-business'))
            .onPressed,
        isNull);
    expect(find.text('€10,99/month'), findsNothing);
    quote.complete(fixture.billing.quote);
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<OutlinedButton>(_key('paywall-subscribe-business'))
            .onPressed,
        isNotNull);
  });

  testWidgets(
      'Business delayed quote cannot populate a paywall after account change',
      (tester) async {
    final fixture = _Fixture();
    final quote = Completer<StoreProductInfo?>();
    fixture.billing.quoteGate = quote.future;
    addTearDown(fixture.dispose);
    addTearDown(() {
      if (!quote.isCompleted) quote.complete(null);
    });
    await tester.pumpWidget(fixture.app());
    await tester.pump(const Duration(milliseconds: 200));
    fixture.sessions
        .signIn(const AuthSession(userId: 'different-owner', idToken: 'other'));
    quote.complete(fixture.billing.quote);
    await tester.pumpAndSettle();
    expect(find.text('€10,99/month'), findsNothing);
    expect(_key('paywall-subscribe-business'), findsNothing);
    expect(fixture.billing.operations, isEmpty);
    expect(fixture.callbacks, isEmpty);
  });

  testWidgets(
      'Business delayed verification cannot apply to a different account',
      (tester) async {
    final fixture = _Fixture();
    final purchase = Completer<StoreSubscriptionVerificationResult>();
    fixture.billing.purchaseGate = purchase.future;
    addTearDown(fixture.dispose);
    addTearDown(() {
      if (!purchase.isCompleted) purchase.complete(_verified());
    });
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    final buy = _key('paywall-subscribe-business');
    await _reveal(tester, buy);
    await tester.tap(buy);
    await tester.pump(const Duration(milliseconds: 200));
    fixture.sessions
        .signIn(const AuthSession(userId: 'different-owner', idToken: 'other'));
    purchase.complete(_verified());
    await tester.pumpAndSettle();
    expect(fixture.billing.operations, ['business']);
    expect(fixture.callbacks, isEmpty);
    expect(find.text('Subscribed to Business'), findsNothing);
  });

  for (final operation in ['restore', 'retry']) {
    testWidgets('paid Business $operation survives a disabled new-sale offer',
        (tester) async {
      final fixture = _Fixture()..available = false;
      fixture.billing.pending = operation == 'retry';
      addTearDown(fixture.dispose);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      final action = operation == 'retry'
          ? _key('paywall-retry-purchase')
          : find.widgetWithText(OutlinedButton, 'Restore purchases');
      await _reveal(tester, action);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(fixture.billing.operations, [operation]);
      expect(fixture.callbacks, ['business']);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await _reveal(tester, find.text('Business'));
      expect(find.text('Current plan'), findsOneWidget);
      expect(_key('paywall-subscribe-business'), findsNothing);
    });
  }

  testWidgets(
      'active purchased Business directs lower-plan changes to store management',
      (tester) async {
    final fixture = _Fixture()
      ..plan = 'BUSINESS'
      ..purchasedPlan = 'BUSINESS';
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    expect(_key('paywall-business-manage-subscription'), findsOneWidget);
    for (final plan in ['starter', 'pro']) {
      final button = _key('paywall-subscribe-$plan');
      await _reveal(tester, button);
      expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
    }
    expect(fixture.billing.operations, isEmpty);
  });

  testWidgets(
      'effective Business trial with purchased Basic still allows paid Starter and Pro',
      (tester) async {
    final fixture = _Fixture()
      ..plan = 'BUSINESS'
      ..purchasedPlan = 'BASIC';
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    expect(_key('paywall-business-manage-subscription'), findsNothing);
    for (final plan in ['starter', 'pro']) {
      final button = _key('paywall-subscribe-$plan');
      await _reveal(tester, button);
      expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
    }
    expect(fixture.billing.operations, isEmpty);
  });

  for (final language in ['th', 'en']) {
    for (final dark in [false, true]) {
      testWidgets(
          'Business quotas and purchase fit 320dp 2x ($language dark=$dark)',
          (tester) async {
        tester.view.physicalSize = const Size(320, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final fixture = _Fixture();
        addTearDown(fixture.dispose);
        await tester
            .pumpWidget(fixture.app(language: language, dark: dark, scale: 2));
        await tester.pumpAndSettle();
        for (final label in language == 'th'
            ? [
                'Business',
                'ร้านที่ลงคลิปเยอะทุกวัน',
                'เครดิตโพสต์ 700 ต่อเดือน',
                'เครดิตแคปชั่น AI 220 ต่อเดือน',
                'ลิงก์ร้าน 50 ลิงก์',
                'ทุกแพ็กเกจ แต่ละบัญชีโซเชียลโพสต์ได้วันละไม่เกิน 15 โพสต์ต่อช่องทาง',
              ]
            : [
                'Business',
                'Shops posting a lot every day',
                '700 post credits a month',
                '220 AI caption credits a month',
                'Store link: 50 links',
                'On every plan, each social account can post up to 15 times a day per channel.',
              ]) {
          await _reveal(tester, find.text(label));
          expect(find.text(label), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
        await _reveal(tester, _key('paywall-subscribe-business'));
        expect(
            _key('paywall-subscribe-business').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('offline Thai Business screenshot uses a mock store quote',
      (tester) async {
    tester.view.physicalSize = const Size(376, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      final fonts = FontLoader('Anuphan');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        fonts.addFont(
            rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
      }
      await fonts.load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    // This is an offline widget fixture, not Store Sandbox or live store metadata.
    fixture.billing.starterPrice = '฿199.00';
    fixture.billing.proPrice = '฿299.00';
    fixture.billing.quote = const StoreProductInfo(
        id: _businessSku,
        title: 'Mock Business quote',
        description: '',
        price: '฿399.00');
    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
        RepaintBoundary(key: boundaryKey, child: fixture.app(language: 'th')));
    await tester.pumpAndSettle();
    final buy = _key('paywall-subscribe-business');
    await _reveal(tester, buy);
    await Scrollable.ensureVisible(tester.element(find.text('Business')),
        alignment: 0.1);
    await tester.pumpAndSettle();
    expect(buy.hitTestable(), findsOneWidget);
    expect(fixture.billing.operations, isEmpty);
    expect(tester.takeException(), isNull);
    final boundary = boundaryKey.currentContext!.findRenderObject()!
        as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      try {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        final directory = Directory(previewDirectory!);
        await directory.create(recursive: true);
        await File('${directory.path}/business-th-light.png')
            .writeAsBytes(png!.buffer.asUint8List());
      } finally {
        image.dispose();
      }
    });
  }, skip: previewDirectory == null);
}
