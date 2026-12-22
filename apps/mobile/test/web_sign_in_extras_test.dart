import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/layout/postdee_web_tab_title.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/platforms/social_platform_logo.dart';
import 'package:postdee_mobile/features/profile/postdee_store_listing.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:postdee_mobile/features/shell/sign_in_web_extras.dart';
import 'package:postdee_mobile/features/shell/sign_in_web_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/line_break_expectations.dart';
import 'support/test_publish_draft_store.dart';

// The website sign-in's group 3 (2026-12-04, review items 12-16): the help
// line, "Get the app" for Android phones, Threads among the logos, and the
// tab title. The front page's head and loading line are checked in
// test/web_front_page_test.dart.

void _useWeb(bool? web) {
  PostDeeLayout.debugIsWebOverride = web;
  addTearDown(() => PostDeeLayout.debugIsWebOverride = null);
}

void _offerListing(bool? offered) {
  PostDeeGetTheApp.debugListingOfferedOverride = offered;
  addTearDown(() => PostDeeGetTheApp.debugListingOfferedOverride = null);
}

void _setScreen(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

const _basic = SubscriptionStatusResult(
  userId: 'web-extras-user',
  plan: 'BASIC',
  status: 'INACTIVE',
  remainingPostsThisMonth: 3,
  monthlyPostLimit: 3,
  canSchedule: false,
  canUseAiCaptions: false,
  canUseAnalytics: false,
);

/// The signed-out shell under a MaterialApp titled "PostDee", as the real
/// app. Japanese is put on the app directly, as in the comfort tests.
Future<PostDeeLanguageController> _pumpSignIn(
  WidgetTester tester, {
  String code = 'en',
  double scale = 1,
  TargetPlatform platform = TargetPlatform.android,
}) async {
  SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
  final sessions = PostDeeAuthSessionStore.instance..clear();
  final language = PostDeeLanguageController(
      initialLocale: Locale(code == 'ja' ? 'en' : code));
  addTearDown(sessions.clear);
  addTearDown(language.dispose);
  final theme = PostDeeLayout.withWebPageFrames(AppTheme.light,
      background: () => AppTheme.screenBackground).copyWith(platform: platform);
  await tester.pumpWidget(AnimatedBuilder(
    animation: language,
    builder: (_, __) => MaterialApp(
      title: 'PostDee',
      theme: theme,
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
            TestPublishDraftStore(ownerUserId: 'web-extras-user'),
        loadSubscription: () async => _basic,
        pickVideo: () async => null,
        loadRecentPosts: () async => const [],
        loadScheduledPosts: () async => const [],
        loadSocialConnections: () async => const [],
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return language;
}

Finder _key(String key) => find.byKey(ValueKey(key));

Finder get _helpLine => find
    .ancestor(of: _key('login-help-email'), matching: find.byType(Text))
    .first;

const _webSentence =
    'Post one video to TikTok, Shorts, Reels, Facebook and Threads at once.';
const _phoneSubtitle =
    'Post one video to TikTok, Shorts,\nReels and Facebook at once.';

/// Records the tab labels the app sends through the platform channel.
List<String> _recordTabLabels(WidgetTester tester) {
  final labels = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'SystemChrome.setApplicationSwitcherDescription') {
      labels.add((call.arguments as Map)['label'] as String);
    }
    return null;
  });
  addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
  return labels;
}

void main() {
  setUpAll(() async {
    final anuphan = FontLoader('Anuphan');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      anuphan
          .addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
    }
    await anuphan.load();
  });

  group('item 12: help line', () {
    for (final (name, size) in const [
      ('wide', Size(1440, 900)),
      ('narrow', Size(375, 812)),
    ]) {
      testWidgets('the $name website shows it under the Terms line',
          (tester) async {
        _useWeb(true);
        _setScreen(tester, size);
        // A computer: an Android phone has the app offer in between.
        await _pumpSignIn(tester, platform: TargetPlatform.windows);

        await tester.ensureVisible(_key('login-help-email'));
        await tester.pumpAndSettle();
        final line = tester.widget<Text>(_helpLine);
        expect(line.textSpan!.toPlainText(),
            startsWith('Trouble signing in? Write to us at '));
        expect(line.textAlign, TextAlign.center);
        expect(line.style!.fontSize, PostDeeWebMetrics.signInNoteSize);
        expect(line.style!.color, AppTheme.textSecondary);
        expect(line.style!.height, 1.6);
        expect(find.text(postDeeSupportEmail), findsOneWidget);
        final link = tester.widget<TextButton>(_key('login-help-email'));
        expect(link.style!.foregroundColor!.resolve(<WidgetState>{}),
            AppTheme.accentCyanInk);
        final linkText = link.style!.textStyle!.resolve(<WidgetState>{})!;
        expect(linkText.fontSize, PostDeeWebMetrics.signInNoteSize);
        expect(linkText.fontWeight, FontWeight.w600);
        // Under the Terms line: the website line 24 dp below it (batch 2,
        // 2026-12-22: on every device, not only with the Android offer),
        // then the help line 16 dp below that, still last on the page.
        final terms = tester.getRect(find
            .ancestor(of: _key('login-terms'), matching: find.byType(Text))
            .first);
        final help = tester.getRect(_helpLine);
        final appOnly = tester.getRect(_key('sign-in-web-app-only'));
        expect(appOnly.top - terms.bottom, closeTo(AppTheme.spaceXl, 0.5));
        expect(help.top - appOnly.bottom, closeTo(AppTheme.spaceLg, 0.5));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the phone app has no help line', (tester) async {
      _useWeb(false);
      _setScreen(tester, const Size(375, 812));
      await _pumpSignIn(tester);
      expect(_key('login-help-email'), findsNothing);
      expect(find.byType(SignInWebHelpLine), findsNothing);
    });

    testWidgets('tapping the address opens a mail to it', (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1440, 900));
      final opened = <Uri>[];
      SignInWebHelpLine.debugLaunchOverride = (uri) async {
        opened.add(uri);
        return true;
      };
      addTearDown(() => SignInWebHelpLine.debugLaunchOverride = null);
      await _pumpSignIn(tester);

      await tester.tap(_key('login-help-email'));
      await tester.pumpAndSettle();
      expect(
          opened, [Uri(scheme: 'mailto', path: 'postdee.support@gmail.com')]);
      expect(opened.single.toString(), 'mailto:postdee.support@gmail.com');
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a mail app that does not open shows the address',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1440, 900));
      SignInWebHelpLine.debugLaunchOverride = (_) async => false;
      addTearDown(() => SignInWebHelpLine.debugLaunchOverride = null);
      await _pumpSignIn(tester, code: 'th');

      await tester.tap(_key('login-help-email'));
      await tester.pump();
      expect(
          find.text(
              'เปิดแอปอีเมลไม่ได้ เขียนถึงเราที่ postdee.support@gmail.com'),
          findsOneWidget);
      expect(_key('postdee-toast-icon-error'), findsOneWidget);
    });
  });

  group('item 13: get the app', () {
    testWidgets('an Android browser sees it when the page can be offered',
        (tester) async {
      _useWeb(true);
      _offerListing(true);
      _setScreen(tester, const Size(375, 812));
      final opened = <Uri>[];
      SignInWebGetTheApp.debugLaunchOverride = (uri) async {
        opened.add(uri);
        return true;
      };
      addTearDown(() => SignInWebGetTheApp.debugLaunchOverride = null);
      await _pumpSignIn(tester);

      final button = _key('sign-in-get-the-app');
      expect(button, findsOneWidget);
      expect(tester.widget(button), isA<OutlinedButton>());
      expect(find.text('Get the app on Google Play'), findsOneWidget);
      // Its note is the website line every device shows (batch 2,
      // 2026-12-22), once.
      expect(
          findDisplayText('Post and schedule on the web.\nVerify your phone, '
              'trim clips and buy plans in the mobile app.'),
          findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(SignInWebGetTheApp),
              matching: _key('sign-in-web-app-only')),
          findsOneWidget);
      expect(find.descendant(of: button, matching: find.byType(Icon)),
          findsNothing);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      // After the Terms line and before the help line.
      final terms = tester.getRect(find
          .ancestor(of: _key('login-terms'), matching: find.byType(Text))
          .first);
      final help = tester.getRect(_helpLine);
      final offer = tester.getRect(find.byType(SignInWebGetTheApp));
      expect(offer.top - terms.bottom, closeTo(AppTheme.spaceXl, 0.5));
      expect(help.top - offer.bottom, closeTo(AppTheme.spaceLg, 0.5));
      // The Google button stays the page's one filled button.
      expect(find.byType(FilledButton), findsOneWidget);

      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(opened, [postDeePlayStoreListing]);
    });

    testWidgets('hidden while the Google Play page is not public',
        (tester) async {
      _useWeb(true);
      _offerListing(false);
      _setScreen(tester, const Size(375, 812));
      await _pumpSignIn(tester);
      expect(_key('sign-in-get-the-app'), findsNothing);
      expect(_key('login-help-email'), findsOneWidget);
    });

    test('Production builds offer the page: it is public', () {
      // Tests build like Production.
      expect(postDeePlayListingIsPublic, isTrue);
      expect(PostDeeGetTheApp.listingOffered, isTrue);
    });

    for (final (name, platform) in const [
      ('a desktop browser', TargetPlatform.windows),
      ('an iPhone browser', TargetPlatform.iOS),
    ]) {
      testWidgets('$name does not see it', (tester) async {
        _useWeb(true);
        _offerListing(true);
        _setScreen(tester, const Size(1440, 900));
        await _pumpSignIn(tester, platform: platform);
        expect(_key('sign-in-get-the-app'), findsNothing);
        expect(_key('login-help-email'), findsOneWidget);
      });
    }

    testWidgets('the phone app does not offer itself', (tester) async {
      _useWeb(false);
      _offerListing(true);
      _setScreen(tester, const Size(375, 812));
      await _pumpSignIn(tester);
      expect(_key('sign-in-get-the-app'), findsNothing);
    });
  });

  group('item 14: Threads among the logos', () {
    test('Threads is the fifth channel', () {
      expect(signInWebChannels, [
        SocialPlatform.tiktok,
        SocialPlatform.youtubeShorts,
        SocialPlatform.instagramReels,
        SocialPlatform.facebookReels,
        SocialPlatform.threads,
      ]);
    });

    testWidgets('the wide panel shows five logos and the five-channel line',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1440, 900));
      await _pumpSignIn(tester);
      final shown = tester
          .widgetList<SocialPlatformLogo>(find.descendant(
              of: _key('web-sign-in-panel'),
              matching: find.byType(SocialPlatformLogo)))
          .map((logo) => logo.platform)
          .toList();
      expect(shown, signInWebChannels);
      expect(findDisplayText(_webSentence), findsOneWidget);
      expect(find.text(_phoneSubtitle), findsNothing);
    });

    testWidgets('the narrow website shows five logos and the same line',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(375, 812));
      await _pumpSignIn(tester, code: 'th');
      final row = _key('sign-in-web-channels');
      expect(
          find.descendant(of: row, matching: find.byType(SocialPlatformLogo)),
          findsNWidgets(5));
      expect(
          findDisplayText('โพสต์วิดีโอเดียวไป TikTok, Shorts, Reels, '
              'Facebook และ Threads พร้อมกัน'),
          findsOneWidget);
    });

    testWidgets('the phone app keeps its four-channel subtitle',
        (tester) async {
      _useWeb(false);
      _setScreen(tester, const Size(375, 812));
      await _pumpSignIn(tester);
      expect(find.text(_phoneSubtitle), findsOneWidget);
      expect(findDisplayText(_webSentence), findsNothing);
      expect(find.byType(SocialPlatformLogo), findsNothing);
    });

    test('the line exists in every interface language', () {
      const thai =
          'โพสต์วิดีโอเดียวไป TikTok, Shorts, Reels, Facebook และ Threads พร้อมกัน';
      for (final code in ['vi', 'tl', 'fil', 'ja']) {
        final translated = postDeeTextForLocale(code, thai, _webSentence);
        expect(translated, isNot(_webSentence), reason: code);
        expect(translated, contains('Threads'), reason: code);
      }
    });
  });

  group('item 15: tab title', () {
    testWidgets('the website names the sign-in page in the tab',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1440, 900));
      final labels = _recordTabLabels(tester);
      await _pumpSignIn(tester);
      expect(find.byType(PostDeeWebTabTitle), findsOneWidget);
      expect(labels.last, 'Sign in | PostDee');

      // The language menu changes the tab too.
      await tester.tap(_key('sign-in-language'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ไทย').last);
      await tester.pumpAndSettle();
      expect(labels.last, 'เข้าสู่ระบบ | PostDee');

      // Leaving the page puts the app title back.
      await tester
          .pumpWidget(const MaterialApp(title: 'PostDee', home: SizedBox()));
      await tester.pumpAndSettle();
      expect(labels.last, 'PostDee');
    });

    testWidgets('moving between the wide and narrow page keeps the title',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1440, 900));
      final labels = _recordTabLabels(tester);
      await _pumpSignIn(tester);
      _setScreen(tester, const Size(600, 900));
      await tester.pumpAndSettle();
      expect(labels.last, 'Sign in | PostDee');
    });

    testWidgets('the phone app sends nothing extra', (tester) async {
      _useWeb(false);
      _setScreen(tester, const Size(375, 812));
      final labels = _recordTabLabels(tester);
      await _pumpSignIn(tester);
      expect(labels, everyElement('PostDee'));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(labels, everyElement('PostDee'));
    });
  });

  group('copy', () {
    test('the new lines exist in every interface language', () {
      const lines = [
        (
          'เข้าสู่ระบบไม่ได้? เขียนถึงเราที่ ',
          'Trouble signing in? Write to us at '
        ),
        (
          'เปิดแอปอีเมลไม่ได้ เขียนถึงเราที่ {email}',
          'Could not open your mail app. Write to us at {email}.'
        ),
        (
          'ตัดคลิปและสมัครแพ็กเกจทำได้ในแอปมือถือ',
          'Trimming clips and buying plans happen in the mobile app.'
        ),
        ('ดาวน์โหลดแอปจาก Google Play', 'Get the app on Google Play'),
      ];
      for (final (thai, english) in lines) {
        expect(postDeeTextForLocale('th', thai, english), thai);
        expect(postDeeTextForLocale('en', thai, english), english);
        for (final code in ['vi', 'tl', 'fil', 'ja']) {
          final translated = postDeeTextForLocale(code, thai, english);
          expect(translated, isNot(english), reason: '$code: $english');
          expect(translated, isNotEmpty);
          if (english.contains('{email}')) {
            expect(translated, contains('{email}'), reason: code);
          }
        }
      }
    });
  });

  group('no overflow', () {
    for (final size in const [
      Size(1440, 900),
      Size(1024, 768),
      Size(900, 420),
      Size(600, 800),
      Size(375, 812),
      Size(360, 640),
    ]) {
      testWidgets(
          'sign-in with the app offer fits ${size.width.toInt()}x'
          '${size.height.toInt()} in every language at 1.0x and 1.3x',
          (tester) async {
        _useWeb(true);
        _offerListing(true);
        _setScreen(tester, size);
        for (final scale in const [1.0, 1.3]) {
          for (final code in const ['th', 'en', 'vi', 'tl', 'ja']) {
            await tester.pumpWidget(const SizedBox());
            await _pumpSignIn(tester, code: code, scale: scale);
            expect(tester.takeException(), isNull, reason: '$code $scale');
            expect(_key('sign-in-get-the-app'), findsOneWidget,
                reason: '$code $scale');
            await tester.ensureVisible(_key('login-help-email'));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: '$code $scale');
          }
        }
      });
    }
  });
}
