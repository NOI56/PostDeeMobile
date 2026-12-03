import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform_logo.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:postdee_mobile/features/shell/sign_in_web_bar.dart';
import 'package:postdee_mobile/features/shell/sign_in_web_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/line_break_expectations.dart';
import 'support/test_publish_draft_store.dart';

// The sign-in comfort fixes of 2026-12-03 (review items 7-11): note size,
// the email dialog, the narrow page's channel logos and the wide panel in
// short windows. The app's own font is loaded so text wraps as in a browser.

void _useWeb(bool? web) {
  PostDeeLayout.debugIsWebOverride = web;
  addTearDown(() => PostDeeLayout.debugIsWebOverride = null);
}

void _setScreen(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

ThemeData get _theme => PostDeeLayout.withWebPageFrames(AppTheme.light,
    background: () => AppTheme.screenBackground);

const _basic = SubscriptionStatusResult(
  userId: 'web-comfort-user',
  plan: 'BASIC',
  status: 'INACTIVE',
  remainingPostsThisMonth: 3,
  monthlyPostLimit: 3,
  canSchedule: false,
  canUseAiCaptions: false,
  canUseAnalytics: false,
);

/// The signed-out shell. Japanese is not selectable in this build, so it is
/// set on the app directly.
Future<void> _pumpSignIn(
  WidgetTester tester, {
  String code = 'en',
  double scale = 1,
}) async {
  SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
  final sessions = PostDeeAuthSessionStore.instance..clear();
  final language = PostDeeLanguageController(
      initialLocale: Locale(code == 'ja' ? 'en' : code));
  addTearDown(sessions.clear);
  addTearDown(language.dispose);
  await tester.pumpWidget(AnimatedBuilder(
    animation: language,
    builder: (_, __) => MaterialApp(
      theme: _theme,
      locale: code == 'ja' ? const Locale('ja') : language.locale,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: PostDeeShell(
        languageController: language,
        uploaderDraftStore:
            TestPublishDraftStore(ownerUserId: 'web-comfort-user'),
        loadSubscription: () async => _basic,
        pickVideo: () async => null,
        loadRecentPosts: () async => const [],
        loadScheduledPosts: () async => const [],
        loadSocialConnections: () async => const [],
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// The line under the sign-in buttons (the setup line in tests, as they run
/// without Firebase; the default helper in a real build).
Finder get _helper => find.byWidgetPredicate((widget) =>
    widget is Text &&
    widget.data != null &&
    widget.textAlign == TextAlign.center &&
    widget.style?.height == 1.5);

/// The "By continuing you accept..." line around the two links.
Finder get _terms =>
    find.ancestor(of: _key('login-terms'), matching: find.byType(Text)).first;

double? _linkSize(WidgetTester tester, String key) => tester
    .widget<TextButton>(_key(key))
    .style!
    .textStyle!
    .resolve(<WidgetState>{})!.fontSize;

/// The website's subtitle names five channels (2026-12-04, Threads added);
/// the phone app keeps its two-line, four-channel one.
const _subtitle =
    'Post one video to TikTok, Shorts, Reels, Facebook and Threads at once.';
const _oneAccountLine = 'One account works on the web and in the mobile app.';

void main() {
  setUpAll(() async {
    final anuphan = FontLoader('Anuphan');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      anuphan
          .addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
    }
    await anuphan.load();
  });

  group('item 7: note size', () {
    for (final (name, size) in const [
      ('wide', Size(1440, 900)),
      ('narrow', Size(390, 844)),
    ]) {
      testWidgets('the $name website draws the notes at 14 px', (tester) async {
        _useWeb(true);
        _setScreen(tester, size);
        await _pumpSignIn(tester);

        final helper = tester.widget<Text>(_helper);
        expect(helper.style!.fontSize, PostDeeWebMetrics.signInNoteSize);
        expect(helper.style!.color, AppTheme.textSecondary);
        final terms = tester.widget<Text>(_terms);
        expect(terms.style!.fontSize, PostDeeWebMetrics.signInNoteSize);
        expect(terms.style!.color, AppTheme.textSecondary);
        expect(
            _linkSize(tester, 'login-terms'), PostDeeWebMetrics.signInNoteSize);
        expect(_linkSize(tester, 'login-privacy'),
            PostDeeWebMetrics.signInNoteSize);
        expect(
            tester
                .widget<TextButton>(_key('login-terms'))
                .style!
                .foregroundColor!
                .resolve(<WidgetState>{}),
            AppTheme.accentCyanInk);
        if (name == 'narrow') {
          final requirement = tester.widget<Text>(find.text(_oneAccountLine));
          expect(requirement.style!.fontSize, PostDeeWebMetrics.signInNoteSize);
          expect(requirement.style!.color, AppTheme.textSecondary);
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the phone app keeps its 12 px notes', (tester) async {
      _useWeb(false);
      _setScreen(tester, const Size(390, 844));
      await _pumpSignIn(tester);

      final helper = tester.widget<Text>(_helper);
      expect(helper.style!.fontSize, AppTheme.fontCaption);
      expect(helper.style!.color, AppTheme.textMuted);
      final terms = tester.widget<Text>(_terms);
      expect(terms.style!.fontSize, AppTheme.fontCaption);
      expect(terms.style!.color, AppTheme.textMuted);
      expect(_linkSize(tester, 'login-terms'), AppTheme.fontCaption);
      expect(_linkSize(tester, 'login-privacy'), AppTheme.fontCaption);
      expect(tester.widget<Text>(find.text(_oneAccountLine)).style!.fontSize,
          AppTheme.fontCaption);
    });
  });

  group('item 9: narrow channel logos', () {
    for (final size in const [Size(375, 812), Size(600, 1100)]) {
      testWidgets(
          'the narrow website shows the logos at '
          '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        _useWeb(true);
        _setScreen(tester, size);
        await _pumpSignIn(tester);

        final row = _key('sign-in-web-channels');
        expect(row, findsOneWidget);
        final logos =
            find.descendant(of: row, matching: find.byType(SocialPlatformLogo));
        expect(logos, findsNWidgets(5));
        final rects = [
          for (final e in logos.evaluate())
            tester.getRect(find.byWidget(e.widget))
        ];
        final union = rects.reduce((a, b) => a.expandToInclude(b));
        expect(union.center.dx, closeTo(size.width / 2, 1));
        expect(rects.first.height, PostDeeWebMetrics.signInNarrowLogoSize);
        final subtitle = tester.getRect(findDisplayText(_subtitle));
        final requirement = tester.getRect(find.text(_oneAccountLine));
        expect(union.top, greaterThan(subtitle.bottom));
        expect(union.bottom, lessThan(requirement.top));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the phone app has no logo row', (tester) async {
      _useWeb(false);
      _setScreen(tester, const Size(375, 812));
      await _pumpSignIn(tester);
      expect(_key('sign-in-web-channels'), findsNothing);
      expect(find.byType(SocialPlatformLogo), findsNothing);
    });

    testWidgets('the wide panel uses the same five channels', (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1440, 900));
      await _pumpSignIn(tester);
      expect(_key('sign-in-web-channels'), findsNothing);
      final shown = tester
          .widgetList<SocialPlatformLogo>(find.byType(SocialPlatformLogo))
          .map((logo) => logo.platform)
          .toList();
      expect(shown, signInWebChannels);
      expect(shown, hasLength(5));
    });
  });

  group('item 11: wide panel in short windows', () {
    for (final code in const ['en', 'th']) {
      testWidgets('at 900x420 the headline and benefits fit in $code',
          (tester) async {
        _useWeb(true);
        _setScreen(tester, const Size(900, 420));
        await _pumpSignIn(tester, code: code);

        final wordmark = tester.getRect(_key('web-sign-in-wordmark'));
        final headline = tester.getRect(_key('web-sign-in-headline'));
        expect(wordmark.overlaps(headline), isFalse);
        expect(headline.top, greaterThanOrEqualTo(wordmark.bottom));
        for (final key in [
          'web-sign-in-headline',
          'web-sign-in-benefit-0',
          'web-sign-in-benefit-1',
          'web-sign-in-benefit-2',
        ]) {
          final rect = tester.getRect(_key(key));
          expect(rect.top, greaterThanOrEqualTo(0), reason: key);
          expect(rect.bottom, lessThanOrEqualTo(420), reason: key);
        }
        // The logos go first when room runs out.
        expect(
            find.descendant(
                of: _key('web-sign-in-panel'),
                matching: find.byType(SocialPlatformLogo)),
            findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('at 1440x900 the panel shows everything, as before',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1440, 900));
      await _pumpSignIn(tester);
      expect(
          find.descendant(
              of: _key('web-sign-in-panel'),
              matching: find.byType(SocialPlatformLogo)),
          findsNWidgets(5));
      expect(_key('web-sign-in-paragraph'), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        expect(_key('web-sign-in-benefit-$i'), findsOneWidget);
      }
      // Still centred in the space under the wordmark: the gap above the
      // logos equals the gap under the last benefit row.
      final wordmark = tester.getRect(find.byType(SignInWebWordmark));
      expect(wordmark.height, AppTheme.buttonMinHeight);
      final logos = tester.getRect(find
          .descendant(
              of: _key('web-sign-in-panel'),
              matching: find.byType(SocialPlatformLogo))
          .first);
      final last = tester.getRect(_key('web-sign-in-benefit-2'));
      expect(logos.top - wordmark.bottom,
          closeTo(900 - PostDeeWebMetrics.signInPanelPadding - last.bottom, 1));
    });

    testWidgets('a very short window scrolls the panel as one piece',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(900, 300));
      await _pumpSignIn(tester, scale: 1.3);
      expect(tester.takeException(), isNull);
      expect(_key('web-sign-in-paragraph'), findsNothing);
      final scroll = find.descendant(
          of: _key('web-sign-in-panel'), matching: find.byType(Scrollable));
      expect(scroll, findsOneWidget);
      final wordmark = tester.getRect(_key('web-sign-in-wordmark'));
      final headline = tester.getRect(_key('web-sign-in-headline'));
      expect(wordmark.overlaps(headline), isFalse);
      // The last benefit can be scrolled into view, and the wordmark moves
      // with the content.
      await tester.ensureVisible(_key('web-sign-in-benefit-2'));
      await tester.pumpAndSettle();
      expect(tester.getRect(_key('web-sign-in-benefit-2')).bottom,
          lessThanOrEqualTo(300));
      expect(tester.getRect(_key('web-sign-in-wordmark')).top,
          lessThan(wordmark.top));
    });
  });

  group('no overflow', () {
    for (final size in const [
      Size(900, 420),
      Size(1024, 500),
      Size(1024, 768),
      Size(1440, 900),
      Size(360, 640),
      Size(375, 812),
      Size(600, 1100),
    ]) {
      testWidgets(
          'sign-in fits ${size.width.toInt()}x${size.height.toInt()} in every '
          'language at 1.0x and 1.3x', (tester) async {
        _useWeb(true);
        _setScreen(tester, size);
        for (final scale in const [1.0, 1.3]) {
          for (final code in const ['th', 'en', 'vi', 'tl', 'ja']) {
            await tester.pumpWidget(const SizedBox());
            await _pumpSignIn(tester, code: code, scale: scale);
            expect(tester.takeException(), isNull, reason: '$code $scale');
            expect(_key('login-email-sign-in'), findsOneWidget);
            if (size.width >= 900) {
              final headline = tester.getRect(_key('web-sign-in-headline'));
              final wordmark = tester.getRect(_key('web-sign-in-wordmark'));
              expect(wordmark.overlaps(headline), isFalse,
                  reason: '$code $scale');
            }
          }
        }
      });
    }
  });

  group('item 8: email dialog', () {
    testWidgets('opens about 400 px wide on a big screen', (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1440, 900));
      await _pumpSignIn(tester);
      await tester.tap(_key('login-email-sign-in'));
      await tester.pumpAndSettle();

      final form = _key('email-sign-in-form');
      final field = find.descendant(of: form, matching: find.byType(TextField));
      expect(tester.getSize(field.first).width,
          closeTo(PostDeeWebMetrics.signInFormMaxWidth, 1));
      final dialog = tester.widget<AlertDialog>(form);
      expect(dialog.backgroundColor, AppTheme.glass);
      final title = tester.widget<Text>(find.text('Sign in with email').last);
      expect(title.style!.fontSize, AppTheme.fontHeading);
      expect(title.style!.fontWeight, FontWeight.w700);
      expect(tester.takeException(), isNull);
    });

    for (final web in [true, false]) {
      testWidgets('fits a 360x640 ${web ? 'browser' : 'phone'}',
          (tester) async {
        _useWeb(web);
        _setScreen(tester, const Size(360, 640));
        for (final code in const ['th', 'en', 'vi', 'tl', 'ja']) {
          for (final scale in const [1.0, 1.3]) {
            await tester.pumpWidget(const SizedBox());
            await _pumpSignIn(tester, code: code, scale: scale);
            await tester.ensureVisible(_key('login-email-sign-in'));
            await tester.pumpAndSettle();
            await tester.tap(_key('login-email-sign-in'));
            await tester.pumpAndSettle();
            final form = _key('email-sign-in-form');
            final field =
                find.descendant(of: form, matching: find.byType(TextField));
            expect(tester.getSize(field.first).width, lessThan(300));
            // Switch to account creation so the hint shows too.
            final toggle = find
                .descendant(of: form, matching: find.byType(TextButton))
                .last;
            await tester.ensureVisible(toggle);
            await tester.pumpAndSettle();
            await tester.tap(toggle);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: '$code $scale');
          }
        }
      });
    }

    testWidgets('the password hint shows only when creating an account',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1440, 900));
      await _pumpSignIn(tester, code: 'th');
      await tester.tap(_key('login-email-sign-in'));
      await tester.pumpAndSettle();
      expect(find.text('อย่างน้อย 6 ตัวอักษร'), findsNothing);

      await tester.tap(find.text('ยังไม่มีบัญชี? สร้างบัญชีใหม่'));
      await tester.pumpAndSettle();
      expect(find.text('อย่างน้อย 6 ตัวอักษร'), findsOneWidget);

      await tester.tap(find.text('มีบัญชีอยู่แล้ว? เข้าสู่ระบบ'));
      await tester.pumpAndSettle();
      expect(find.text('อย่างน้อย 6 ตัวอักษร'), findsNothing);
    });

    testWidgets('the English hint and 13 px messages', (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1440, 900));
      await _pumpSignIn(tester);
      await tester.tap(_key('login-email-sign-in'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New to PostDee? Create an account'));
      await tester.pumpAndSettle();
      expect(find.text('At least 6 characters'), findsOneWidget);

      final form = _key('email-sign-in-form');
      await tester.enterText(
          find.descendant(of: form, matching: find.byType(TextField)).first,
          'not-an-email');
      await tester
          .tap(find.descendant(of: form, matching: find.byType(FilledButton)));
      await tester.pumpAndSettle();
      final message = tester.widget<Text>(find.descendant(
          of: form,
          matching: find.byWidgetPredicate((widget) =>
              widget is Text &&
              widget.style?.color ==
                  Theme.of(tester.element(form)).colorScheme.error)));
      expect(message.style!.fontSize, AppTheme.fontLabel);
    });

    test('the hint exists in every interface language', () {
      expect(
          postDeeTextForLocale(
              'th', 'อย่างน้อย 6 ตัวอักษร', 'At least 6 characters'),
          'อย่างน้อย 6 ตัวอักษร');
      for (final (code, expected) in const [
        ('en', 'At least 6 characters'),
        ('vi', 'Ít nhất 6 ký tự'),
        ('tl', 'Hindi bababa sa 6 na character'),
        ('fil', 'Hindi bababa sa 6 na character'),
        ('ja', '6文字以上'),
      ]) {
        expect(
            postDeeTextForLocale(
                code, 'อย่างน้อย 6 ตัวอักษร', 'At least 6 characters'),
            expected,
            reason: code);
      }
    });
  });
}
