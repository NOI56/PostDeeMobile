import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/localization/postdee_ui_languages.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/billing/paywall_screen.dart';
import 'package:postdee_mobile/features/billing/paywall_web_price_note.dart';
import 'package:postdee_mobile/features/billing/store_addon_service.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';
import 'package:postdee_mobile/features/onboarding/onboarding_flow.dart';
import 'package:postdee_mobile/features/profile/postdee_store_listing.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:postdee_mobile/features/shell/postdee_web_sidebar.dart';
import 'package:postdee_mobile/features/shell/sign_in_web_extras.dart';
import 'package:postdee_mobile/features/shell/sign_in_web_panel.dart';
import 'package:postdee_mobile/features/web/web_account_page.dart';
import 'package:postdee_mobile/features/web/web_shell_scope.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/line_break_expectations.dart';
import 'support/test_publish_draft_store.dart';

// Website batch 2 for the sign-in, onboarding, Account and Plans pages
// (competitor study 2026-12-22): the sign-in says what the website does on
// every device, the website's first slide names the sign-in page's five
// channels, the sidebar has a language menu, and the plans page says where
// prices are shown.

const _owner = 'web-batch2-s-user';

const _appOnlyEnglish = 'Post and schedule on the web.\nVerify your phone, '
    'trim clips and buy plans in the mobile app.';
const _iphoneSoonEnglish = 'The app for iPhone is coming soon.';
const _iphoneSoonThai = 'แอปสำหรับ iPhone จะมาเร็วๆ นี้';
const _appOnlyThai = 'บนเว็บโพสต์และตั้งเวลาได้\nส่วนยืนยันเบอร์โทร ตัดคลิป '
    'และสมัครแพ็กเกจทำในแอปมือถือ';

const _fiveEnglish = 'Connect TikTok, YouTube Shorts, Instagram Reels, '
    'Facebook Page Reels, and Threads without switching between apps.';
const _fiveThai = 'เชื่อม TikTok, YouTube Shorts, Instagram Reels, '
    'Facebook Reels บนเพจ และ Threads ไม่ต้องสลับหลายแอป';
const _fourEnglish = 'Connect TikTok, YouTube Shorts, Instagram Reels, and '
    'Facebook Page Reels without switching between apps.';
const _fourThai = 'เชื่อม TikTok, YouTube Shorts, Instagram Reels และ '
    'Facebook Reels บนเพจ ไม่ต้องสลับหลายแอป';

const _priceEnglish = "Prices appear in your country's currency on Google "
    'Play or the App Store when you subscribe.';
const _priceThai =
    'ราคาจะแสดงเป็นเงินของประเทศคุณใน Google Play หรือ App Store ตอนสมัคร';

const _otherLanguages = ['vi', 'tl', 'fil', 'ja', 'es', 'pt'];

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

Finder _key(String key) => find.byKey(ValueKey(key));

final _sidebar = _key('web-sidebar');

const _basic = SubscriptionStatusResult(
  userId: _owner,
  plan: 'BASIC',
  status: 'INACTIVE',
  remainingPostsThisMonth: 3,
  monthlyPostLimit: 3,
  canSchedule: false,
  canUseAiCaptions: false,
  canUseAnalytics: false,
);

/// Records what the language controller saves, as the phone's storage.
class _SavedLanguage implements PostDeeLanguagePreferenceStore {
  final saved = <Locale>[];

  @override
  Future<Locale?> loadLocale() async => null;

  @override
  Future<void> saveLocale(Locale locale) async => saved.add(locale);
}

const _delegates = <LocalizationsDelegate<dynamic>>[
  PostDeeLocalizations.delegate,
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];

/// The shell under an app whose locale follows [language], as the real app.
Future<void> _pumpShell(
  WidgetTester tester, {
  required PostDeeLanguageController language,
  bool signedIn = true,
  double scale = 1,
  TargetPlatform platform = TargetPlatform.windows,
}) async {
  SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
  final sessions = PostDeeAuthSessionStore.instance..clear();
  if (signedIn) {
    sessions.signIn(const AuthSession(
      userId: _owner,
      idToken: 'web-batch2-s-token',
      email: 'seller@example.com',
      displayName: 'Web Seller',
    ));
  }
  addTearDown(sessions.clear);
  addTearDown(PostDeeNotificationCenter.instance.clear);
  final theme = PostDeeLayout.withWebPageFrames(AppTheme.light,
      background: () => AppTheme.screenBackground).copyWith(platform: platform);
  await tester.pumpWidget(AnimatedBuilder(
    animation: language,
    builder: (_, __) => MaterialApp(
      title: 'PostDee',
      theme: theme,
      locale: language.locale,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale), disableAnimations: true),
        child: child!,
      ),
      localizationsDelegates: _delegates,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: PostDeeShell(
        languageController: language,
        uploaderDraftStore: TestPublishDraftStore(ownerUserId: _owner),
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

PostDeeLanguageController _language(String code,
    {PostDeeLanguagePreferenceStore? store}) {
  final language = PostDeeLanguageController(
      initialLocale: Locale(code), preferenceStore: store);
  addTearDown(language.dispose);
  return language;
}

Rect _termsRect(WidgetTester tester) => tester.getRect(find
    .ancestor(of: _key('login-terms'), matching: find.byType(Text))
    .first);

Rect _helpRect(WidgetTester tester) => tester.getRect(find
    .ancestor(of: _key('login-help-email'), matching: find.byType(Text))
    .first);

// ------------------------------------------------------------- plans page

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
      : super(
            sessionStore: sessions,
            gateway: _NoCheckoutGateway(),
            useRevenueCat: false);
  @override
  bool get supportsBusinessSubscriptions => true;
  @override
  Future<List<StoreProductInfo>> loadPaidProducts() async => [
        StoreProductInfo(
            id: starterProductId, title: '', description: '', price: '฿99'),
        StoreProductInfo(
            id: productId, title: '', description: '', price: '฿199'),
      ];
}

class _Addons extends StoreAddonService {
  _Addons(PostDeeAuthSessionStore sessions) : super(sessionStore: sessions);
  @override
  bool get supportsPlatform => false;
  @override
  Future<AddonCatalogResult> loadCatalog() async =>
      throw StateError('No credit packs in this test');
}

PaywallScreen _paywall({String? parent}) {
  final sessions = PostDeeAuthSessionStore.instance;
  return PaywallScreen(
    webParentTitle: parent,
    sessionStore: sessions,
    service: _Subscriptions(sessions),
    addonService: _Addons(sessions),
    loadSubscription: () async => _basic,
  );
}

/// The plans page beside the sidebar, opened from Account as the shell does.
Future<void> _openWidePlans(WidgetTester tester, String code) async {
  await _pumpShell(tester, language: _language(code));
  final scope = tester
      .element(
          find.byKey(const ValueKey('web-destinations'), skipOffstage: false))
      .getInheritedWidgetOfExactType<WebShellScope>()!;
  unawaited(scope.pushPage<void>(PostDeeWebPageRoute<void>(
      builder: (_) => _paywall(parent: 'Account'))));
  await tester.pumpAndSettle();
}

/// The plans page alone, as the phone list (a narrow window or the app).
Future<void> _pumpPlainPlans(WidgetTester tester, String code) async {
  PostDeeAuthSessionStore.instance.signIn(const AuthSession(
      userId: _owner, idToken: 'web-batch2-s-token'));
  addTearDown(PostDeeAuthSessionStore.instance.clear);
  AppTheme.applyThemeMode(ThemeMode.light);
  await tester.pumpWidget(MaterialApp(
    locale: Locale(code),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: _delegates,
    theme: AppTheme.light,
    home: _paywall(),
  ));
  await tester.pumpAndSettle();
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

  group('item 1: the sign-in says what the website does', () {
    for (final (name, size) in const [
      ('wide', Size(1440, 900)),
      ('narrow', Size(375, 812)),
    ]) {
      for (final platform in const [
        TargetPlatform.windows,
        TargetPlatform.macOS,
        TargetPlatform.iOS,
        TargetPlatform.android,
      ]) {
        testWidgets('the $name website shows it once on ${platform.name}',
            (tester) async {
          _useWeb(true);
          _offerListing(false);
          _setScreen(tester, size);
          await _pumpShell(tester,
              language: _language('en'), signedIn: false, platform: platform);

          // An iPhone also reads that its app is still to come.
          final line = findDisplayText(platform == TargetPlatform.iOS
              ? '$_appOnlyEnglish\n$_iphoneSoonEnglish'
              : _appOnlyEnglish);
          expect(line, findsOneWidget);
          expect(_key('sign-in-web-app-only'), findsOneWidget);
          expect(find.byType(SignInWebGetTheApp), findsNothing);
          await tester.ensureVisible(_key('login-help-email'));
          await tester.pumpAndSettle();
          // A quiet note like the page's others: 14 px secondary ink,
          // centred, between the Terms line and the help line.
          final text = tester.widget<Text>(line);
          expect(text.textAlign, TextAlign.center);
          expect(text.style!.fontSize, PostDeeWebMetrics.signInNoteSize);
          expect(text.style!.color, AppTheme.textSecondary);
          final rect = tester.getRect(line);
          expect(rect.top - _termsRect(tester).bottom,
              closeTo(AppTheme.spaceXl, 0.5));
          expect(_helpRect(tester).top - rect.bottom,
              closeTo(AppTheme.spaceLg, 0.5));
          // The line adds no button: Google's stays the one filled button
          // (an iPhone also shows Apple's own black one).
          expect(find.byType(FilledButton),
              findsNWidgets(platform == TargetPlatform.iOS ? 2 : 1));
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('Thai puts one sentence on each line', (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1440, 900));
      await _pumpShell(tester, language: _language('th'), signedIn: false);
      final line = findDisplayText(_appOnlyThai);
      expect(line, findsOneWidget);
      await tester.ensureVisible(line);
      await tester.pumpAndSettle();
      expectNoShortLastLine(tester, line,
          width: tester.getSize(find.byType(SignInWebExtras)).width);
    });

    testWidgets('an iPhone reads in Thai that its app is coming soon',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(375, 812));
      await _pumpShell(tester,
          language: _language('th'),
          signedIn: false,
          platform: TargetPlatform.iOS);
      expect(
          findDisplayText('$_appOnlyThai\n$_iphoneSoonThai'), findsOneWidget);
      expect(find.byType(SignInWebGetTheApp), findsNothing);
    });

    testWidgets('with the Android offer it is the offer\'s note, once',
        (tester) async {
      _useWeb(true);
      _offerListing(true);
      _setScreen(tester, const Size(375, 812));
      await _pumpShell(tester,
          language: _language('en'),
          signedIn: false,
          platform: TargetPlatform.android);
      expect(findDisplayText(_appOnlyEnglish), findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(SignInWebGetTheApp),
              matching: _key('sign-in-web-app-only')),
          findsOneWidget);
      // The old two-item note is gone, so nothing says it twice.
      expect(
          findDisplayText(
              'Trimming clips and buying plans happen in the mobile app.'),
          findsNothing);
      await tester.ensureVisible(_key('sign-in-get-the-app'));
      await tester.pumpAndSettle();
      expect(
          tester.getRect(_key('sign-in-get-the-app')).top,
          greaterThan(tester.getRect(_key('sign-in-web-app-only')).bottom));
    });

    testWidgets('the phone app has no such line', (tester) async {
      _useWeb(false);
      _offerListing(true);
      _setScreen(tester, const Size(375, 812));
      await _pumpShell(tester,
          language: _language('en'),
          signedIn: false,
          platform: TargetPlatform.android);
      expect(_key('sign-in-web-app-only'), findsNothing);
      expect(findDisplayText(_appOnlyEnglish), findsNothing);
    });

    test('it stays true to what the website can do', () {
      PostDeeLayout.debugIsWebOverride = true;
      addTearDown(() => PostDeeLayout.debugIsWebOverride = null);
      // Posting (and so scheduling) works on the website; buying does not.
      expect(PostDeeLayout.canCreatePosts, isTrue);
      expect(PostDeeLayout.canBuyPlans, isFalse);
    });

    test('it never says "open the app", in any language', () {
      expect(_appOnlyThai, isNot(contains('เปิดแอป')));
      expect(_appOnlyEnglish.toLowerCase(), isNot(contains('open the app')));
      // One catalog entry per sentence (line).
      final thaiLines = _appOnlyThai.split('\n');
      final englishLines = _appOnlyEnglish.split('\n');
      expect(englishLines, hasLength(2));
      for (final code in _otherLanguages) {
        for (var line = 0; line < englishLines.length; line++) {
          final translated = postDeeTextForLocale(
              code, thaiLines[line], englishLines[line]);
          expect(translated, isNot(englishLines[line]), reason: code);
          expect(translated, isNotEmpty, reason: code);
          expect(translated, isNot(contains('\n')), reason: code);
        }
      }
    });

    for (final size in const [
      Size(1024, 768),
      Size(900, 420),
      Size(360, 640),
    ]) {
      testWidgets(
          'fits ${size.width.toInt()}x${size.height.toInt()} in every '
          'language at 1.3x', (tester) async {
        _useWeb(true);
        _offerListing(true);
        _setScreen(tester, size);
        for (final code in postDeeUiLocales.map((l) => l.languageCode)) {
          await tester.pumpWidget(const SizedBox());
          await _pumpShell(tester,
              language: _language(code),
              signedIn: false,
              scale: 1.3,
              platform: TargetPlatform.android);
          expect(tester.takeException(), isNull, reason: code);
          expect(_key('sign-in-web-app-only'), findsOneWidget, reason: code);
          await tester.ensureVisible(_key('login-help-email'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: code);
        }
      });
    }
  });

  group('item 2: the website\'s first slide names the same five channels',
      () {
    Future<void> pumpOnboarding(WidgetTester tester, String code) async {
      _setScreen(tester, const Size(480, 820));
      AppTheme.applyThemeMode(ThemeMode.light);
      await tester.pumpWidget(MaterialApp(
        locale: Locale(code),
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: _delegates,
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: OnboardingFlow(onFinished: () {}),
      ));
      await tester.pumpAndSettle();
    }

    for (final (code, five, four) in const [
      ('en', _fiveEnglish, _fourEnglish),
      ('th', _fiveThai, _fourThai),
    ]) {
      testWidgets('the website names Threads too ($code)', (tester) async {
        _useWeb(true);
        await pumpOnboarding(tester, code);
        expect(findDisplayText(five), findsOneWidget);
        expect(findDisplayText(four), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the phone app keeps its four channels ($code)',
          (tester) async {
        _useWeb(false);
        await pumpOnboarding(tester, code);
        expect(findDisplayText(four), findsOneWidget);
        expect(findDisplayText(five), findsNothing);
      });
    }

    test('the five are the sign-in page\'s five', () {
      for (final platform in signInWebChannels) {
        expect(_fiveThai, contains(platform.label), reason: platform.label);
      }
      for (final code in _otherLanguages) {
        final translated = translatePostDeeEnglish(code, _fiveEnglish);
        expect(translated, isNot(_fiveEnglish), reason: code);
        expect(translated, contains('Threads'), reason: code);
        expect(translated, contains('TikTok'), reason: code);
      }
    });

    testWidgets('the website\'s slides fit a short window at 1.3x',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(480, 560));
      for (final code in postDeeUiLocales.map((l) => l.languageCode)) {
        await tester.pumpWidget(MaterialApp(
          locale: Locale(code),
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: _delegates,
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.3),
                disableAnimations: true),
            child: child!,
          ),
          home: OnboardingFlow(onFinished: () {}),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: code);
      }
    });
  });

  group('item 3: the sidebar changes the language', () {
    final menu = _key('web-sidebar-language');

    testWidgets('it lists every language, checks the current one and saves '
        'the choice like Account', (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      final store = _SavedLanguage();
      final language = _language('en', store: store);
      await _pumpShell(tester, language: language);

      expect(
          find.descendant(
              of: _sidebar, matching: find.byType(WebSidebarLanguageMenu)),
          findsOneWidget);
      expect(find.descendant(of: _sidebar, matching: menu), findsOneWidget);
      expect(find.descendant(of: menu, matching: find.text('English')),
          findsOneWidget);
      // The harness asks for reduced motion, so the menu opens at once.
      expect(tester.widget<PopupMenuButton<Locale>>(menu).popUpAnimationStyle,
          AnimationStyle.noAnimation);
      await tester.tap(menu);
      await tester.pumpAndSettle();
      final items = tester
          .widgetList<CheckedPopupMenuItem<Locale>>(
              find.byType(CheckedPopupMenuItem<Locale>))
          .toList();
      expect(items.map((item) => item.value), postDeeUiLocales);
      expect(items.where((item) => item.checked).map((item) => item.value),
          [const Locale('en')]);
      for (final locale in postDeeUiLocales) {
        expect(find.text(postDeeLanguageName(locale)), findsWidgets);
      }

      await tester.tap(_key('web-sidebar-language-th'));
      await tester.pumpAndSettle();
      expect(language.locale, const Locale('th'));
      expect(store.saved, [const Locale('th')]);
      expect(find.descendant(of: menu, matching: find.text('ไทย')),
          findsOneWidget);
      // The page follows at once.
      expect(find.descendant(of: _sidebar, matching: find.text('หน้าหลัก')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('it sits on its own row above the account, which still opens '
        'Account at full width', (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester, language: _language('en'));

      final account = _key('web-nav-account');
      final row = tester.getRect(menu);
      final accountRect = tester.getRect(account);
      expect(row.bottom, lessThanOrEqualTo(accountRect.top));
      expect(row.height, greaterThanOrEqualTo(AppTheme.buttonMinHeight));
      expect(row.width, accountRect.width);
      expect(accountRect.width,
          PostDeeWebMetrics.sidebarWidth - 2 * AppTheme.spaceMd);
      // The globe lines up with the account's avatar.
      final globe = tester.getRect(
          find.descendant(of: menu, matching: find.byIcon(Icons.language)));
      final initial = tester.getRect(
          find.descendant(of: account, matching: find.text('W')));
      expect(globe.center.dx, closeTo(initial.center.dx, 1));

      await tester.tap(account);
      await tester.pumpAndSettle();
      expect(find.byType(WebAccountPage), findsOneWidget);
    });

    testWidgets('Account\'s own picker shows the language chosen here',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1440, 900));
      final language = _language('en');
      await _pumpShell(tester, language: language);
      await tester.tap(_key('web-nav-account'));
      await tester.pumpAndSettle();

      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(_key('web-sidebar-language-ja'));
      await tester.pumpAndSettle();
      expect(language.locale, const Locale('ja'));
      expect(
          tester
              .widget<Text>(_key('web-account-language-current'))
              .data,
          '日本語');
    });

    testWidgets('it fits a 1024x768 window in every language',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1024, 768));
      for (final locale in postDeeUiLocales) {
        await tester.pumpWidget(const SizedBox());
        await _pumpShell(tester,
            language: _language(locale.languageCode), scale: 1.3);
        expect(find.descendant(of: _sidebar, matching: menu), findsOneWidget);
        expect(tester.takeException(), isNull, reason: locale.languageCode);
      }
    });

    testWidgets('a narrow window keeps the phone screens without it',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(390, 844));
      await _pumpShell(tester, language: _language('en'));
      expect(_sidebar, findsNothing);
      expect(menu, findsNothing);
    });
  });

  group('item 4: the plans page says where prices are shown', () {
    for (final (code, line) in const [
      ('th', _priceThai),
      ('en', _priceEnglish),
    ]) {
      testWidgets('the wide website says it in the buy-in-app bar ($code)',
          (tester) async {
        _useWeb(true);
        _setScreen(tester, const Size(1440, 900));
        await _openWidePlans(tester, code);
        final note = findDisplayText(line);
        expect(note, findsOneWidget);
        expect(
            find.descendant(of: _key('paywall-web-buy-in-app'), matching: note),
            findsOneWidget);
        expect(line, isNot(contains('฿')));
        // Under the bar's first line, which says to subscribe in the app.
        final first = tester.getRect(find
            .descendant(
                of: _key('paywall-web-buy-in-app'),
                matching: find.byType(Text))
            .first);
        expect(tester.getRect(note).top, greaterThanOrEqualTo(first.bottom));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the narrow website says it under the notice',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(390, 844));
      await _pumpPlainPlans(tester, 'th');
      final note = findDisplayText(_priceThai);
      expect(note, findsOneWidget);
      expect(tester.getRect(note).top,
          greaterThanOrEqualTo(tester.getRect(_key('paywall-web-buy-in-app')).bottom));
      expect(find.text('ดูราคาในแอปมือถือ'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the phone app shows store prices and no such line',
        (tester) async {
      _useWeb(false);
      _setScreen(tester, const Size(390, 844));
      await _pumpPlainPlans(tester, 'th');
      expect(find.byType(PaywallWebPriceNote), findsNothing);
      expect(_key('paywall-web-price-note'), findsNothing);
      expect(find.text('ดูราคาในแอปมือถือ'), findsNothing);
      expect(findDisplayText(_priceThai), findsNothing);
    });

    test('it exists in every interface language, with no amount', () {
      for (final code in _otherLanguages) {
        final translated =
            postDeeTextForLocale(code, _priceThai, _priceEnglish);
        expect(translated, isNot(_priceEnglish), reason: code);
        expect(translated, contains('Google Play'), reason: code);
        expect(translated, contains('App Store'), reason: code);
        expect(RegExp(r'[0-9฿$]').hasMatch(translated), isFalse,
            reason: code);
      }
    });

    for (final size in const [Size(1024, 768), Size(1280, 800)]) {
      testWidgets(
          'the wide plans page fits ${size.width.toInt()} px in every '
          'language', (tester) async {
        _useWeb(true);
        _setScreen(tester, size);
        for (final locale in postDeeUiLocales) {
          await tester.pumpWidget(const SizedBox());
          await _openWidePlans(tester, locale.languageCode);
          expect(_key('paywall-web-price-note'), findsOneWidget,
              reason: locale.languageCode);
          expect(tester.takeException(), isNull, reason: locale.languageCode);
        }
      });
    }
  });
}
