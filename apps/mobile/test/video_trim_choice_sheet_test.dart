import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/video_trim_choice_sheet.dart';

import 'support/line_break_expectations.dart';

PlatformVideoDurationRule _rule(SocialPlatform platform) =>
    platformVideoDurationRule(platform)!;

void main() {
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.light));

  Future<List<VideoTrimChoice?>> open(
    WidgetTester tester, {
    String locale = 'th',
    bool dark = false,
    double scale = 1,
    Size size = const Size(390, 844),
    Map<SocialPlatform, PlatformVideoDurationRule>? overLength,
    Set<SocialPlatform> fitting = const {SocialPlatform.instagramReels},
    bool showSplitOption = true,
  }) async {
    final results = <VideoTrimChoice?>[];
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
    await tester.pumpWidget(MaterialApp(
      locale: Locale(locale),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                results.add(await showVideoTrimChoiceSheet(
                  context,
                  sourceDurationSeconds: 252,
                  overLength: overLength ??
                      {
                        SocialPlatform.facebookReels:
                            _rule(SocialPlatform.facebookReels),
                        SocialPlatform.youtubeShorts:
                            _rule(SocialPlatform.youtubeShorts),
                      },
                  fitting: fitting,
                  showSplitOption: showSplitOption,
                ));
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return results;
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    final finder = find.byKey(ValueKey(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('shows one row per over-length channel and the fitting line',
      (tester) async {
    await open(tester);
    expect(
        find.byKey(const ValueKey('video-trim-choice-sheet')), findsOneWidget);
    expect(findDisplayText('คลิปยาวเกินบางช่องทาง'), findsOneWidget);
    expect(findDisplayText('คลิปนี้ยาว 4:12 นาที'), findsOneWidget);
    // Rows follow SocialPlatform.values order: Shorts before Facebook.
    final shorts =
        find.byKey(const ValueKey('video-trim-choice-row-YOUTUBE_SHORTS'));
    final facebook =
        find.byKey(const ValueKey('video-trim-choice-row-FACEBOOK_REELS'));
    expect(shorts, findsOneWidget);
    expect(facebook, findsOneWidget);
    expect(
        tester.getTopLeft(shorts).dy, lessThan(tester.getTopLeft(facebook).dy));
    expect(find.byKey(const ValueKey('video-trim-choice-row-TIKTOK')),
        findsNothing);
    expect(findDisplayText('YouTube Shorts รับได้ไม่เกิน 3:00 นาที'),
        findsOneWidget);
    expect(findDisplayText('Facebook Reels รับได้ไม่เกิน 1:30 นาที'),
        findsOneWidget);
    expect(findDisplayText('Instagram Reels ใช้คลิปเต็มได้'), findsOneWidget);
    expect(findDisplayText('ตัดให้อัตโนมัติ'), findsOneWidget);
    expect(
        findDisplayText(
            'เก็บช่วงต้นคลิปให้พอดีเกณฑ์ ส่วนท้ายที่เกินจะถูกตัดออก'),
        findsOneWidget);
    expect(findDisplayText('เลือกช่วงเอง'), findsOneWidget);
    expect(findDisplayText('แบ่งเป็นหลายตอนแทน'), findsOneWidget);
    expect(findDisplayText('ยังไม่ตัด'), findsOneWidget);
    expect(
        findDisplayText('ต้นฉบับยังอยู่ ตัดเฉพาะคลิปที่ส่งไปช่องทางเหล่านี้'),
        findsOneWidget);
    // One filled call to action; the manual choice is outlined.
    expect(find.byType(FilledButton), findsOneWidget);
    expect(
        tester.widget(find.byKey(const ValueKey('video-trim-choice-choose'))),
        isA<OutlinedButton>());
  });

  testWidgets('no fitting line when every channel needs a trim',
      (tester) async {
    await open(tester, fitting: const {});
    expect(
        find.byKey(const ValueKey('video-trim-choice-fitting')), findsNothing);
  });

  for (final (key, choice) in [
    ('video-trim-choice-automatic', VideoTrimChoice.automatic),
    ('video-trim-choice-choose', VideoTrimChoice.choose),
    ('video-trim-choice-split', VideoTrimChoice.split),
    ('video-trim-choice-later', VideoTrimChoice.later),
  ]) {
    testWidgets('$key returns $choice', (tester) async {
      final results = await open(tester);
      await tapKey(tester, key);
      expect(results, [choice]);
      expect(
          find.byKey(const ValueKey('video-trim-choice-sheet')), findsNothing);
    });
  }

  testWidgets('dismissing the sheet returns null', (tester) async {
    final results = await open(tester);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(results, [null]);
  });

  testWidgets('the close button returns null', (tester) async {
    final results = await open(tester);
    await tapKey(tester, 'video-trim-choice-close');
    expect(results, [null]);
  });

  testWidgets('the split button is hidden when splitting is not offered',
      (tester) async {
    await open(tester, showSplitOption: false);
    expect(find.byKey(const ValueKey('video-trim-choice-split')), findsNothing);
    expect(
        find.byKey(const ValueKey('video-trim-choice-later')), findsOneWidget);
  });

  testWidgets('English copy', (tester) async {
    await open(tester, locale: 'en');
    expect(findDisplayText('Video too long for some channels'), findsOneWidget);
    expect(findDisplayText('This video is 4:12 min long'), findsOneWidget);
    expect(findDisplayText('Facebook Reels accepts up to 1:30 min'),
        findsOneWidget);
    expect(findDisplayText('Instagram Reels can use the full video'),
        findsOneWidget);
    expect(findDisplayText('Trim automatically'), findsOneWidget);
    expect(findDisplayText('Choose the part yourself'), findsOneWidget);
    expect(findDisplayText('Split into parts instead'), findsOneWidget);
    expect(findDisplayText('Not now'), findsOneWidget);
  });

  for (final dark in [false, true]) {
    for (final scale in [1.3, 2.0]) {
      testWidgets('fits 360 dp at ${scale}x text (dark: $dark)',
          (tester) async {
        await open(tester,
            dark: dark,
            scale: scale,
            size: const Size(360, 720),
            overLength: {
              for (final platform in [
                SocialPlatform.tiktok,
                SocialPlatform.youtubeShorts,
                SocialPlatform.facebookReels,
              ])
                platform: platformVideoDurationRule(platform,
                    tikTokMaxDurationSeconds: 60)!,
            });
        expect(tester.takeException(), isNull);
        expectWordOnOneLine(
            tester, findDisplayText('คลิปยาวเกินบางช่องทาง'), 'ช่องทาง');
        await tapKey(tester, 'video-trim-choice-later');
        expect(tester.takeException(), isNull);
      });
    }
  }
}
