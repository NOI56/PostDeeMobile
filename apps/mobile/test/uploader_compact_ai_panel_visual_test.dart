import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/caption_test_navigation.dart';
import 'uploader_caption_english_test.dart';

const _captureDirectory =
    String.fromEnvironment('POSTDEE_UI_CAPTURE_DIR', defaultValue: '');
const _captureKey = ValueKey('caption-toolbar-visual-capture');
const _platforms = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS'
];

class _VisualFixture extends CaptionEnglishFixture {
  _VisualFixture(
      {required super.locale, required super.dark, required super.scale});
  @override
  Widget app() {
    AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
    return RepaintBoundary(
      key: _captureKey,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: language.value,
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
        home: Scaffold(body: SafeArea(child: screen())),
      ),
    );
  }
}

Future<void> _capture(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  if (_captureDirectory.isEmpty) return;
  await tester.pump();
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(_captureKey));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final directory = Directory(_captureDirectory);
      await directory.create(recursive: true);
      await File('${directory.path}/$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(
        userId: captionEnglishOwner, idToken: 'caption-visual-test'));
  });
  tearDown(() => PostDeeAuthSessionStore.instance.clear());

  for (final locale in ['th', 'en']) {
    for (final dark in [false, true]) {
      testWidgets('real-font caption toolbar $locale dark=$dark',
          (tester) async {
        final size = dark ? const Size(320, 900) : const Size(430, 930);
        tester.view.physicalSize = size;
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
        final fixture = _VisualFixture(
            locale: Locale(locale), dark: dark, scale: dark ? 1.7 : 1);
        addTearDown(fixture.dispose);
        fixture.aiQuota = const CaptionQuotaResult(
            plan: 'PRO',
            smartTierEnabled: true,
            quota: RealClipCaptionQuota(
                limit: 120, usedThisMonth: 12, remainingThisMonth: 108));
        await fixture.mount(tester, expandAi: false);
        final suffix = '$locale-${dark ? 'dark-320-large' : 'light-430'}';
        final action = captionControl('uploader-ai-generate-button');
        final gear = captionControl('uploader-ai-settings-button');
        expect(action.hitTestable(), findsOneWidget);
        expect(gear.hitTestable(), findsOneWidget);
        expect(tester.getRect(gear).right, lessThanOrEqualTo(size.width));
        expect(
            tester.getTopLeft(action).dy,
            lessThan(tester
                .getTopLeft(captionControl('uploader-caption-field'))
                .dy));
        await _capture(tester, 'caption-main-$suffix');

        await openCaptionSettings(tester);
        final language = captionControl('uploader-caption-language');
        await revealCaptionControl(tester, language);
        expect(language.hitTestable(), findsOneWidget);
        for (final label in locale == 'th'
            ? ['มาตรฐาน · 1 เครดิต/ครั้ง', 'ฉลาดพิเศษ · 2 เครดิต/ครั้ง']
            : [
                'Standard · 1 credit/generation',
                'Smart · 2 credits/generation'
              ]) {
          final text = find.text(label);
          await tester.ensureVisible(text);
          await tester.pumpAndSettle();
          expect(tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
              isFalse,
              reason: 'The complete generation price must be readable');
        }
        await revealCaptionControl(tester, language);
        await _capture(tester, 'caption-settings-$suffix');
        await closeCaptionSheet(tester);

        await tapCaptionEnglishControl(
            tester, 'uploader-platform-captions-toggle');
        expect(captionControl('uploader-caption-field'), findsNothing);
        await revealCaptionControl(tester, action);
        await tester.tap(action);
        await tester.pumpAndSettle();
        final sheet = captionControl('uploader-ai-target-sheet');
        expect(sheet, findsOneWidget);
        for (final platform in _platforms.take(2)) {
          await tester.tap(captionControl('ai-caption-target-$platform'));
          await tester.pumpAndSettle();
        }
        for (final label in [
          'TikTok',
          'YouTube Shorts',
          'Instagram Reels',
          'Facebook Reels'
        ]) {
          final text = find.descendant(of: sheet, matching: find.text(label));
          await tester.ensureVisible(text);
          await tester.pumpAndSettle();
          final bounds = tester.getRect(text);
          expect(bounds.left, greaterThanOrEqualTo(0));
          expect(bounds.right, lessThanOrEqualTo(size.width));
          expect(tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
              isFalse);
        }
        final confirm = captionControl('uploader-ai-target-confirm');
        expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
        expect(
            find.descendant(
                of: confirm,
                matching: find.text(locale == 'th'
                    ? 'สร้างแคปชั่น · 1 เครดิต'
                    : 'Generate captions · 1 credit')),
            findsOneWidget);
        await _capture(tester, 'caption-targets-$suffix');
        await closeCaptionSheet(tester);
        expect(fixture.requests, isEmpty);
        expect(fixture.uploadRequests, isEmpty);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      });
    }
  }
}
