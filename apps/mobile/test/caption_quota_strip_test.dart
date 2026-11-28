import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/caption_quota_strip.dart';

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

  testWidgets('shows the current Starter quota in a compact strip',
      (tester) async {
    await tester.pumpWidget(_host(
      plan: 'STARTER',
      quota: const RealClipCaptionQuota(
        limit: 50,
        usedThisMonth: 12,
        remainingThisMonth: 38,
      ),
    ));

    expect(find.text('Starter'), findsOneWidget);
    expect(find.text('เหลือ 38 เครดิต AI'), findsOneWidget);
    expect(find.text('รายเดือน 38 / 50 เครดิต', findRichText: true),
        findsOneWidget);
    expect(find.text('ใช้ไป 12 เครดิต'), findsOneWidget);
    final progress = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(progress.value, closeTo(0.76, 0.0001));
    expect(progress.semanticsLabel,
        'เหลือ 38 เครดิต AI สำหรับแคปชั่น · รายเดือนเหลือ 38 จาก 50 เครดิต');
    expect(
      tester
          .getSize(find.byKey(
            const ValueKey('uploader-ai-caption-quota-strip'),
          ))
          .height,
      lessThanOrEqualTo(96),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('headline names AI credits in Thai and English', (tester) async {
    const quota = RealClipCaptionQuota(
        limit: 50, usedThisMonth: 12, remainingThisMonth: 38, addonRemaining: 8);
    final locale = ValueNotifier(const Locale('th'));
    addTearDown(locale.dispose);
    await tester.pumpWidget(ValueListenableBuilder<Locale>(
        valueListenable: locale,
        builder: (context, value, _) => MaterialApp(
              locale: value,
              supportedLocales: PostDeeLocalizations.supportedLocales,
              localizationsDelegates: const [
                PostDeeLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate
              ],
              theme: AppTheme.light,
              home: const Scaffold(
                  body: CaptionQuotaStrip(plan: 'STARTER', quota: quota)),
            )));
    await tester.pumpAndSettle();
    expect(find.text('เหลือ 46 เครดิต AI'), findsOneWidget);
    expect(find.text('รายเดือน 38 / 50 เครดิต', findRichText: true),
        findsOneWidget);
    expect(find.text('ใช้ไป 12 เครดิต'), findsOneWidget);
    expect(find.text('+ เครดิตซื้อเพิ่ม 8 เครดิต'), findsOneWidget);

    locale.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(find.text('46 AI credits left'), findsOneWidget);
    expect(find.textContaining('available'), findsNothing);
    expect(
        tester
            .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator))
            .semanticsLabel,
        '46 AI credits left for captions · Monthly credits remaining: 38 of 50');
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders the supplied Pro quota rather than a fixed plan limit',
      (tester) async {
    await tester.pumpWidget(_host(
      plan: 'PRO',
      quota: const RealClipCaptionQuota(
        limit: 120,
        usedThisMonth: 3,
        remainingThisMonth: 117,
      ),
    ));

    expect(find.text('Pro'), findsOneWidget);
    expect(find.text('รายเดือน 117 / 120 เครดิต', findRichText: true),
        findsOneWidget);
    expect(find.text('ใช้ไป 3 เครดิต'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator),
          )
          .value,
      closeTo(0.975, 0.0001),
    );
  });

  testWidgets('shows exhausted quota and keeps actual use after a downgrade',
      (tester) async {
    await tester.pumpWidget(_host(
      plan: 'STARTER',
      quota: const RealClipCaptionQuota(
        limit: 50,
        usedThisMonth: 63,
        remainingThisMonth: 0,
      ),
    ));

    expect(find.text('รายเดือน 0 / 50 เครดิต', findRichText: true),
        findsOneWidget);
    expect(find.text('ใช้ไป 63 เครดิต'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator),
          )
          .value,
      0,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps purchased credits visible when monthly quota is exhausted',
      (tester) async {
    await tester.pumpWidget(_host(
      plan: 'STARTER',
      quota: const RealClipCaptionQuota(
        limit: 50,
        usedThisMonth: 50,
        remainingThisMonth: 0,
        addonRemaining: 8,
        availableGenerations: 8,
      ),
    ));
    expect(find.text('รายเดือน 0 / 50 เครดิต', findRichText: true),
        findsOneWidget);
    expect(find.text('+ เครดิตซื้อเพิ่ม 8 เครดิต'), findsOneWidget);
    expect(find.text('เหลือ 8 เครดิต AI'), findsOneWidget);
    expect(
        tester
            .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator))
            .semanticsLabel,
        'เหลือ 8 เครดิต AI สำหรับแคปชั่น · รายเดือนเหลือ 0 จาก 50 เครดิต');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Business keeps 220 monthly caption credits distinct from its purchased bank',
      (tester) async {
    await tester.pumpWidget(_host(
        plan: 'BUSINESS',
        quota: const RealClipCaptionQuota(
            limit: 220,
            usedThisMonth: 220,
            remainingThisMonth: 0,
            addonRemaining: 8,
            availableGenerations: 8)));
    expect(find.text('Business'), findsOneWidget);
    expect(find.text('รายเดือน 0 / 220 เครดิต', findRichText: true),
        findsOneWidget);
    expect(find.text('+ เครดิตซื้อเพิ่ม 8 เครดิต'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('does not divide by zero when a limit is unavailable',
      (tester) async {
    await tester.pumpWidget(_host(
      plan: 'BASIC',
      quota: const RealClipCaptionQuota(
        limit: 0,
        usedThisMonth: 12,
        remainingThisMonth: 0,
      ),
    ));

    expect(
      tester
          .widget<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator),
          )
          .value,
      0,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Basic shows its actual quota and hides inaccessible add-on bank',
      (tester) async {
    await tester.pumpWidget(_host(
      plan: 'BASIC',
      quota: const RealClipCaptionQuota(
          limit: 0,
          usedThisMonth: 7,
          remainingThisMonth: 0,
          addonRemaining: 8,
          availableGenerations: 0),
    ));
    expect(find.text('Basic'), findsOneWidget);
    expect(
        find.text('รายเดือน 0 / 0 เครดิต', findRichText: true), findsOneWidget);
    expect(find.text('เหลือ 0 เครดิต AI'), findsOneWidget);
    expect(find.text('ใช้ไป 7 เครดิต'), findsOneWidget);
    expect(find.text('AI แคปชั่นใช้ได้ตั้งแต่ Starter ขึ้นไป'), findsOneWidget);
    expect(find.textContaining('เครดิตซื้อเพิ่ม'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('fits narrow width and enlarged text in ${themeMode.name} mode',
        (tester) async {
      await tester.pumpWidget(_host(
        plan: 'STARTER',
        quota: const RealClipCaptionQuota(
          limit: 50,
          usedThisMonth: 12,
          remainingThisMonth: 38,
        ),
        width: 280,
        textScaler: const TextScaler.linear(2),
        themeMode: themeMode,
      ));

      expect(find.text('Starter'), findsOneWidget);
      expect(find.text('รายเดือน 38 / 50 เครดิต', findRichText: true),
          findsOneWidget);
      expect(find.text('ใช้ไป 12 เครดิต'), findsOneWidget);
      expect(
        tester
            .getSize(find.byKey(
              const ValueKey('uploader-ai-caption-quota-strip'),
            ))
            .width,
        280,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Basic access hint fits narrow large text in ${themeMode.name}',
        (tester) async {
      await tester.pumpWidget(_host(
        plan: 'BASIC',
        quota: const RealClipCaptionQuota(
            limit: 0, usedThisMonth: 0, remainingThisMonth: 0),
        width: 280,
        textScaler: const TextScaler.linear(2),
        themeMode: themeMode,
      ));
      expect(find.text('Basic'), findsOneWidget);
      expect(find.text('AI แคปชั่นใช้ได้ตั้งแต่ Starter ขึ้นไป'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

Widget _host({
  required String plan,
  required RealClipCaptionQuota quota,
  double width = 340,
  TextScaler textScaler = TextScaler.noScaling,
  ThemeMode themeMode = ThemeMode.light,
}) {
  AppTheme.applyThemeMode(themeMode);
  return MaterialApp(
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
          child: CaptionQuotaStrip(plan: plan, quota: quota),
        ),
      ),
    ),
  );
}
