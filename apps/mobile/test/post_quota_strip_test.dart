import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/post_quota_strip.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final fonts = FontLoader('Anuphan')
      ..addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-Medium.ttf'))
      ..addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-SemiBold.ttf'));
    await fonts.load();
  });
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.dark));

  for (final (code, cost) in const [
    ('th', '· ช่องทางละ 1 เครดิต'),
    ('en', '· 1 credit per channel'),
    ('vi', '· Mỗi kênh 1 lượt đăng'),
    ('tl', '· 1 post credit bawat channel'),
  ]) {
    testWidgets('$code explains the per-channel post credit cost completely',
        (tester) async {
      await tester.pumpWidget(_host(
        _subscription(plan: 'PRO', available: 800),
        locale: Locale(code),
        width: 280,
        textScaler: const TextScaler.linear(2),
      ));
      await tester.pumpAndSettle();
      expect(find.text(cost), findsOneWidget);
      expect(find.text('· 1 unit per kênh'), findsNothing);
      expect(find.text('Pro'), findsOneWidget);
      expect(find.textContaining('800'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final sample in [
    (plan: 'BASIC', label: 'Basic', limit: 3, used: 1, remaining: 2),
    (plan: 'STARTER', label: 'Starter', limit: 120, used: 13, remaining: 107),
    (plan: 'PRO', label: 'Pro', limit: 250, used: 8, remaining: 242),
  ]) {
    testWidgets('${sample.label} shows supplied monthly posting units',
        (tester) async {
      await tester.pumpWidget(_host(_subscription(
        plan: sample.plan,
        limit: sample.limit,
        used: sample.used,
        remaining: sample.remaining,
      )));

      // One line like Home: the spendable total, the per-channel cost and
      // the plan badge. No heading, used count or progress bar.
      expect(
          find.text('เหลือ ${sample.remaining} เครดิตโพสต์'), findsOneWidget);
      expect(find.text('· ช่องทางละ 1 เครดิต'), findsOneWidget);
      expect(find.text(sample.label), findsOneWidget);
      expect(find.text('เครดิตโพสต์คงเหลือ'), findsNothing);
      expect(find.textContaining('ใช้ไป'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(
          tester
              .getSize(find.byKey(const ValueKey('uploader-post-quota-strip')))
              .height,
          lessThanOrEqualTo(56));
      expect(tester.takeException(), isNull);
    });
  }

  // Business has no monthly post limit (2026-11-24): its counts are null.
  for (final (code, text) in const [
    ('th', 'โพสต์ไม่จำกัด'),
    ('en', 'Unlimited posts'),
    ('vi', 'Đăng bài không giới hạn'),
    ('tl', 'Walang limitasyong post'),
  ]) {
    testWidgets('$code Business shows unlimited posts without a count',
        (tester) async {
      await tester.pumpWidget(_host(
        _subscription(
            plan: 'BUSINESS',
            limit: null,
            used: 42,
            remaining: null,
            unlimited: true),
        locale: Locale(code),
        width: 280,
        textScaler: const TextScaler.linear(2),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('uploader-post-quota-strip')),
          findsOneWidget);
      expect(find.text(text), findsOneWidget);
      expect(find.text('Business'), findsOneWidget);
      expect(find.byKey(const ValueKey('uploader-post-quota-unit-hint')),
          findsNothing);
      expect(find.textContaining('42'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('spendable purchased credits count in the one total',
      (tester) async {
    await tester.pumpWidget(_host(_subscription(
        plan: 'STARTER', limit: 120, used: 120, remaining: 0, addon: 18)));

    // Same formula as the pre-post credit check: monthly left plus
    // purchased credits a paid plan can spend.
    expect(find.text('เหลือ 18 เครดิตโพสต์'), findsOneWidget);
    expect(find.textContaining('เครดิตซื้อเพิ่ม'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the server total wins when it is supplied', (tester) async {
    await tester.pumpWidget(_host(_subscription(
        plan: 'PRO',
        limit: 250,
        used: 2,
        remaining: 248,
        addon: 100,
        available: 348)));
    expect(find.text('เหลือ 348 เครดิตโพสต์'), findsOneWidget);
  });

  testWidgets(
      'Business retains spendable post credits after monthly quota exhaustion',
      (tester) async {
    await tester.pumpWidget(_host(_subscription(
        plan: 'BUSINESS', limit: 400, used: 400, remaining: 0, addon: 18)));
    expect(find.text('Business'), findsOneWidget);
    expect(find.text('เหลือ 18 เครดิตโพสต์'), findsOneWidget);
    expect(find.text('· ช่องทางละ 1 เครดิต'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Basic phone gate explains zero remaining without showing bank',
      (tester) async {
    await tester.pumpWidget(_host(_subscription(
        plan: 'BASIC',
        limit: 3,
        used: 0,
        remaining: 0,
        addon: 100,
        requiresPhoneVerification: true)));

    // "0 left, 0 used" read as a broken quota. The phone gate explains the
    // free allowance instead of showing numbers the seller cannot use yet.
    expect(find.textContaining('เครดิตโพสต์'), findsNothing);
    expect(find.text('ยืนยันเบอร์โทรเพื่อรับโพสต์ฟรี 3 เครดิตต่อเดือน'),
        findsOneWidget);
    expect(find.textContaining('เครดิตซื้อเพิ่ม'), findsNothing);
    expect(find.textContaining('100'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('says what one posting credit buys', (tester) async {
    await tester.pumpWidget(_host(_subscription()));
    expect(find.text('· ช่องทางละ 1 เครดิต'), findsOneWidget);
  });

  testWidgets('English reads as one line too', (tester) async {
    await tester.pumpWidget(_host(
        _subscription(
            plan: 'PRO', limit: 250, used: 10, remaining: 240, addon: 40),
        locale: const Locale('en')));
    expect(find.text('280 post credits left'), findsOneWidget);
    expect(find.text('· 1 credit per channel'), findsOneWidget);
    expect(find.text('Pro'), findsOneWidget);
    expect(find.textContaining('เครดิต'), findsNothing);
  });

  testWidgets('Basic never presents retained paid units as spendable',
      (tester) async {
    await tester.pumpWidget(_host(_subscription(
        plan: 'BASIC', limit: 3, used: 1, remaining: 2, addon: 100)));

    expect(find.text('เหลือ 2 เครดิตโพสต์'), findsOneWidget);
    expect(find.textContaining('102'), findsNothing);
    expect(find.textContaining('เครดิตซื้อเพิ่ม'), findsNothing);
    expect(find.text('ยืนยันเบอร์เพื่อรับเครดิตโพสต์ฟรี'), findsNothing);
  });

  testWidgets('preserves actual used units after a plan downgrade',
      (tester) async {
    await tester.pumpWidget(_host(
        _subscription(plan: 'STARTER', limit: 120, used: 180, remaining: 0)));

    expect(find.text('เหลือ 0 เครดิตโพสต์'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing monthly data never becomes fabricated zero quota',
      (tester) async {
    for (final subscription in [
      _subscription(limit: null),
      _subscription(used: null),
      _subscription(remaining: null),
    ]) {
      await tester.pumpWidget(_host(subscription));
      expect(find.textContaining('เครดิตโพสต์'), findsNothing);
      expect(find.byKey(const ValueKey('uploader-post-quota-total')),
          findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('zero limit stays finite', (tester) async {
    await tester.pumpWidget(
        _host(_subscription(plan: 'BASIC', limit: 0, used: 0, remaining: 0)));
    expect(find.text('เหลือ 0 เครดิตโพสต์'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('narrow large text fits in ${themeMode.name} mode',
        (tester) async {
      for (final subscription in [
        _subscription(
            plan: 'PRO', limit: 250, used: 25, remaining: 225, addon: 100),
        _subscription(
            plan: 'BUSINESS', limit: 400, used: 40, remaining: 360, addon: 100),
        _subscription(
            plan: 'BASIC',
            limit: 3,
            used: 0,
            remaining: 0,
            requiresPhoneVerification: true),
      ]) {
        await tester.pumpWidget(_host(subscription,
            width: 280,
            textScaler: const TextScaler.linear(2),
            themeMode: themeMode));
        expect(
            tester
                .getSize(
                    find.byKey(const ValueKey('uploader-post-quota-strip')))
                .width,
            280);
        expect(tester.takeException(), isNull);
      }
    });
  }

  // Reminder channels (2026-12-16): on Pro and Business a post to reminder
  // channels only uses no post credit, so the cost line says so.
  group('reminder channels only', () {
    for (final (code, free, cost) in const [
      ('th', '· ช่องทางแจ้งเตือนไม่ใช้เครดิต', '· ช่องทางละ 1 เครดิต'),
      ('en', '· Reminder channels use no post credits', '· 1 credit per channel'),
      ('vi', '· Kênh nhắc đăng không dùng lượt đăng', '· Mỗi kênh 1 lượt đăng'),
    ]) {
      for (final plan in const ['PRO', 'BUSINESS']) {
        testWidgets('$plan says they use no credit ($code)', (tester) async {
          await tester.pumpWidget(_host(
              _subscription(plan: plan, limit: 250, used: 8, remaining: 242),
              locale: Locale(code),
              reminderChannelsOnly: true));
          await tester.pumpAndSettle();
          expect(find.text(free), findsOneWidget);
          expect(find.text(cost), findsNothing);
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('Starter still pays per channel ($code)', (tester) async {
        await tester.pumpWidget(_host(_subscription(plan: 'STARTER'),
            locale: Locale(code), reminderChannelsOnly: true));
        await tester.pumpAndSettle();
        expect(find.text(cost), findsOneWidget);
        expect(find.text(free), findsNothing);
      });
    }

    testWidgets('a choice with an automatic channel keeps the cost on Pro',
        (tester) async {
      await tester.pumpWidget(_host(
          _subscription(plan: 'PRO', limit: 250, used: 8, remaining: 242)));
      expect(find.text('· ช่องทางละ 1 เครดิต'), findsOneWidget);
      expect(find.text('· ช่องทางแจ้งเตือนไม่ใช้เครดิต'), findsNothing);
    });
  });
}

SubscriptionStatusResult _subscription({
  String plan = 'STARTER',
  int? limit = 120,
  int? used = 13,
  int? remaining = 107,
  int addon = 0,
  int? available,
  bool requiresPhoneVerification = false,
  bool unlimited = false,
}) =>
    SubscriptionStatusResult(
      userId: 'owner-a',
      plan: plan,
      status: 'ACTIVE',
      monthlyPostLimit: limit,
      usedPostsThisMonth: used,
      remainingPostsThisMonth: remaining,
      addonPostUnits: addon,
      availablePostUnits: available,
      canSchedule: plan != 'BASIC',
      canUseAiCaptions: plan != 'BASIC',
      canUseAnalytics: plan == 'PRO',
      requiresPhoneVerification: requiresPhoneVerification,
      unlimitedPosts: unlimited,
    );

Widget _host(
  SubscriptionStatusResult subscription, {
  double width = 340,
  TextScaler textScaler = TextScaler.noScaling,
  ThemeMode themeMode = ThemeMode.light,
  Locale locale = const Locale('th'),
  bool reminderChannelsOnly = false,
}) {
  AppTheme.applyThemeMode(themeMode);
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
    themeMode: themeMode,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: textScaler),
      child: child!,
    ),
    home: Scaffold(
        body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
                width: width,
                child: PostQuotaStrip(
                    subscription: subscription,
                    reminderChannelsOnly: reminderChannelsOnly)))),
  );
}
