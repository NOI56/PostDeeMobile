import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/core/theme/theme_controller.dart';
import 'package:postdee_mobile/features/billing/paywall_screen.dart';
import 'package:postdee_mobile/features/legal/help_screen.dart';
import 'package:postdee_mobile/features/legal/legal_document_screen.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';
import 'package:postdee_mobile/features/profile/edit_profile_screen.dart';
import 'package:postdee_mobile/features/profile/profile_draft_store.dart';
import 'package:postdee_mobile/features/profile/profile_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/shared/postdee_screen_header.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:postdee_mobile/features/web/web_account_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_publish_draft_store.dart';

// The website's Account page (2026-11-29): the phone Account screen's state
// and flows as a settings page with a section list and one card per
// section.
const _owner = 'web-account-owner';

final _pro = SubscriptionStatusResult(
  userId: _owner,
  plan: 'PRO',
  status: 'ACTIVE',
  monthlyPostLimit: 250,
  remainingPostsThisMonth: 200,
  availablePostUnits: 244,
  addonPostUnits: 44,
  addonAiCaptions: 3,
  monthlyQuotaResetsAt: DateTime(2026, 12, 1, 9),
  phoneVerified: false,
  canSchedule: true,
  canUseAiCaptions: true,
  canUseAnalytics: false,
);

const _aiQuota = CaptionQuotaResult(
  plan: 'PRO',
  quota: RealClipCaptionQuota(
      limit: 120, usedThisMonth: 2, remainingThisMonth: 118),
);

class _Api extends PostDeeApiClient {
  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async =>
      const [];
}

class _Drafts implements ProfileDraftStore {
  @override
  Future<ProfileDraft?> load() async => null;
  @override
  Future<void> save(ProfileDraft draft) async {}
  @override
  Future<void> clear() async {}
}

class _Themes implements PostDeeThemePreferenceStore {
  @override
  Future<ThemeMode?> loadThemeMode() async => null;
  @override
  Future<void> saveThemeMode(ThemeMode mode) async {}
}

class _Calls {
  var signOuts = 0;
  var deletes = 0;
  var aiQuotaLoads = 0;
}

ThemeData get _theme => PostDeeLayout.withWebPageFrames(AppTheme.light,
    background: () => AppTheme.screenBackground);

MaterialApp _app(Widget home, {Locale locale = const Locale('th')}) =>
    MaterialApp(
      theme: _theme,
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!),
      home: home,
    );

void _setScreen(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<
    ({
      PostDeeLanguageController language,
      PostDeeThemeController theme,
      _Calls calls,
    })> _show(
  WidgetTester tester, {
  SubscriptionStatusResult? subscription,
  Size size = const Size(1440, 900),
  bool webLayout = true,
  Locale locale = const Locale('th'),
}) async {
  _setScreen(tester, size);
  final language = PostDeeLanguageController(initialLocale: locale);
  final theme = PostDeeThemeController(
      initialMode: ThemeMode.light, preferenceStore: _Themes());
  addTearDown(language.dispose);
  addTearDown(theme.dispose);
  final calls = _Calls();
  final screen = ProfileScreen(
    languageController: language,
    themeController: theme,
    onOpenTemplates: () {},
    onDeleteAccount: () => calls.deletes++,
    onSignOut: () => calls.signOuts++,
    apiClient: _Api(),
    loadSubscription: () async => subscription ?? _pro,
    loadAiCaptionQuota: () async {
      calls.aiQuotaLoads++;
      return _aiQuota;
    },
    profileDraftStore: _Drafts(),
    onSendEmailVerification: () async => true,
    onRefreshEmailVerification: () async => true,
    webLayout: webLayout,
  );
  await tester.pumpWidget(_app(
    webLayout
        // The page as it sits beside the 248 px sidebar.
        ? Scaffold(
            body: Row(children: [
              const SizedBox(width: PostDeeWebMetrics.sidebarWidth),
              Expanded(
                child: PostDeeWebFrame(
                  maxWidth: double.infinity,
                  alignment: AlignmentDirectional.topStart,
                  child: screen,
                ),
              ),
            ]),
          )
        : Scaffold(body: screen),
    locale: locale,
  ));
  await tester.pumpAndSettle();
  return (language: language, theme: theme, calls: calls);
}

Finder _key(String value) => find.byKey(ValueKey(value));

String _plain(String text) =>
    text.replaceAll(postDeeWordJoiner, '').replaceAll(' ', ' ');

String _shown(WidgetTester tester, Finder finder) => _plain(tester
    .widgetList<Text>(find.descendant(
        of: finder, matching: find.byType(Text), matchRoot: true))
    .map((text) => text.data ?? text.textSpan?.toPlainText() ?? '')
    .join(' | '));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Closes the page on top, as the browser's back button does.
Future<void> _back(WidgetTester tester) async {
  tester.state<NavigatorState>(find.byType(Navigator).last).pop();
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(
      userId: _owner,
      idToken: 'token',
      email: 'mina.shop@example.com',
      displayName: 'Mina Shop',
      emailVerified: true,
    ));
    PostDeeLayout.debugIsWebOverride = true;
  });

  tearDown(() {
    PostDeeLayout.debugIsWebOverride = null;
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.light);
  });

  testWidgets('the sections show the real account, plan and credits',
      (tester) async {
    final shown = await _show(tester);
    expect(shown.calls.aiQuotaLoads, 1);

    expect(_plain(tester.widget<Text>(_key('web-page-title')).data!),
        'บัญชีและการตั้งค่า');
    for (final section in [
      'profile',
      'plan',
      'display',
      'help',
      'privacy',
      'danger'
    ]) {
      expect(_key('web-account-nav-$section'), findsOneWidget);
    }

    // Profile.
    final profile = _key('web-account-section-profile');
    expect(_shown(tester, profile), contains('Mina Shop'));
    expect(_shown(tester, profile), contains('mina.shop@example.com'));
    expect(_shown(tester, _key('web-account-email-status')), 'ยืนยันแล้ว');
    expect(_shown(tester, _key('web-account-phone-status')), 'ยังไม่ยืนยัน');
    expect(_shown(tester, _key('web-account-phone-in-app')),
        'ยืนยันเบอร์โทรได้ในแอปมือถือ');
    expect(_key('profile-send-email-verification'), findsNothing);

    // Plan and credits, side by side.
    expect(_shown(tester, _key('web-account-plan-name')), 'Pro');
    expect(_shown(tester, _key('profile-plan-status')), contains('ใช้งานอยู่'));
    expect(_shown(tester, _key('profile-plan-credits-headline')),
        'เหลือ 244 เครดิตโพสต์');
    expect(_shown(tester, _key('profile-plan-monthly-line')),
        'รายเดือน เหลือ 200 จาก 250 · เริ่มรอบใหม่ 1 ธ.ค.');
    expect(_shown(tester, _key('profile-plan-addon-balance')),
        'ซื้อเพิ่ม: โพสต์ 44 · AI 3');
    expect(_shown(tester, _key('web-account-ai-headline')),
        'เหลือ 118 เครดิต AI');
    expect(_shown(tester, _key('web-account-ai-monthly-line')),
        'รายเดือน เหลือ 118 จาก 120');
    final posts = tester.getRect(_key('profile-plan-credits-headline'));
    final ai = tester.getRect(_key('web-account-ai-headline'));
    expect(ai.top, posts.top);
    expect(ai.left, greaterThan(posts.right));
    final bar = tester.widget<LinearProgressIndicator>(
        _key('profile-plan-monthly-progress'));
    expect(bar.value, closeTo(0.8, 0.001));

    // The section list sits beside the cards.
    final nav = tester.getRect(_key('web-account-nav'));
    final card = tester.getRect(profile);
    expect(nav.right, lessThan(card.left));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Basic shows the AI plan rule and reads no AI credits',
      (tester) async {
    final shown = await _show(tester,
        subscription: const SubscriptionStatusResult(
          userId: _owner,
          plan: 'BASIC',
          status: 'INACTIVE',
          monthlyPostLimit: 3,
          remainingPostsThisMonth: 3,
          phoneVerified: true,
          canSchedule: false,
          canUseAiCaptions: false,
          canUseAnalytics: false,
        ));
    expect(shown.calls.aiQuotaLoads, 0);
    expect(_shown(tester, _key('web-account-ai-unavailable')),
        'AI แคปชั่นใช้ได้ตั้งแต่ Starter ขึ้นไป');
    expect(_shown(tester, _key('web-account-phone-status')), 'ยืนยันแล้ว');
    expect(_key('web-account-phone-in-app'), findsNothing);
    expect(_shown(tester, _key('profile-plan-credits-headline')),
        'เหลือ 3 เครดิตโพสต์');
  });

  testWidgets('the section list scrolls to its section', (tester) async {
    await _show(tester, size: const Size(1440, 700));
    final scroll = tester
        .widget<SingleChildScrollView>(_key('web-account-scroll'))
        .controller!;
    expect(scroll.offset, 0);
    await tester.tap(_key('web-account-nav-danger'));
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(0));
    final view = tester.getRect(_key('web-account-scroll'));
    final danger = tester.getRect(_key('web-account-section-danger'));
    expect(danger.top, greaterThanOrEqualTo(view.top));
    expect(danger.bottom, lessThanOrEqualTo(view.bottom + 1));
    final semantics = tester.ensureSemantics();
    expect(
        tester.getSemantics(find.descendant(
            of: _key('web-account-nav-danger'),
            matching: find.byType(InkWell))),
        isSemantics(isSelected: true, isButton: true));
    semantics.dispose();

    await tester.tap(_key('web-account-nav-profile'));
    await tester.pumpAndSettle();
    expect(scroll.offset, 0);
  });

  testWidgets('language and display mode change through the controllers',
      (tester) async {
    final shown = await _show(tester);
    await _tap(tester, _key('web-account-language'));
    await tester.tap(find.text('English').last);
    await tester.pumpAndSettle();
    expect(shown.language.locale?.languageCode, 'en');

    expect(shown.theme.themeMode, ThemeMode.light);
    await _tap(tester, _key('web-account-theme-dark'));
    expect(shown.theme.themeMode, ThemeMode.dark);
    await _tap(tester, _key('web-account-theme-light'));
    expect(shown.theme.themeMode, ThemeMode.light);
  });

  testWidgets('edit profile, plans and legal pages open as pushed pages',
      (tester) async {
    await _show(tester);
    await _tap(tester, _key('profile-edit-button'));
    expect(find.byType(EditProfileScreen), findsOneWidget);
    await _back(tester);

    await _tap(tester, _key('profile-view-plans'));
    expect(find.byType(PaywallScreen), findsOneWidget);
    // Plans is a full-width website page with this page in its breadcrumb.
    expect(tester.widget<PaywallScreen>(find.byType(PaywallScreen)).webParentTitle,
        'บัญชีและการตั้งค่า');
    expect(ModalRoute.of(tester.element(find.byType(PaywallScreen))),
        isA<PostDeeWebPageRoute<void>>());
    await _back(tester);

    await _tap(tester, _key('web-account-help'));
    expect(find.byType(HelpScreen), findsOneWidget);
    await _back(tester);

    await _tap(tester, _key('web-account-privacy-policy'));
    expect(find.byType(LegalDocumentScreen), findsOneWidget);
    await _back(tester);
    expect(_key('web-account-section-profile'), findsOneWidget);
  });

  testWidgets('sign out and delete account ask first, then call the shell',
      (tester) async {
    final shown = await _show(tester);
    await _tap(tester, _key('web-account-sign-out'));
    expect(_key('sign-out-confirm-dialog'), findsOneWidget);
    // The website signs out of this browser, not "this phone".
    expect(find.textContaining('ในเบราว์เซอร์นี้'), findsOneWidget);
    expect(find.textContaining('บนเครื่องนี้'), findsNothing);
    await _tap(tester, _key('sign-out-confirm'));
    expect(shown.calls.signOuts, 1);

    await _tap(tester, _key('web-account-delete'));
    expect(_key('delete-account-confirm-sheet'), findsOneWidget);
    expect(shown.calls.deletes, 0);
    await _tap(tester, find.text('ลบบัญชีถาวร'));
    expect(shown.calls.deletes, 1);
  });

  testWidgets('a 1024 px window puts the section list above the cards',
      (tester) async {
    await _show(tester, size: const Size(1024, 768));
    final nav = tester.getRect(_key('web-account-nav'));
    final card = tester.getRect(_key('web-account-section-profile'));
    expect(nav.bottom, lessThan(card.top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('English shows its own words', (tester) async {
    await _show(tester, locale: const Locale('en'));
    expect(_plain(tester.widget<Text>(_key('web-page-title')).data!),
        'Account and settings');
    expect(_shown(tester, _key('web-account-ai-headline')),
        '118 AI credits left');
  });

  testWidgets('the phone screen keeps its own layout', (tester) async {
    PostDeeLayout.debugIsWebOverride = false;
    final shown = await _show(tester,
        size: const Size(393, 1600), webLayout: false);
    expect(find.byType(PostDeeScreenHeader), findsOneWidget);
    expect(find.byKey(const ValueKey('web-page-header')), findsNothing);
    expect(_key('web-account-nav'), findsNothing);
    expect(_key('profile-plan-pro'), findsOneWidget);
    // The phone plan card has no AI column, so nothing reads it.
    expect(shown.calls.aiQuotaLoads, 0);
  });

  test('every new Account line has Vietnamese and Filipino', () {
    final source = File('lib/features/profile/profile_web_layout.dart')
        .readAsStringSync();
    final call = RegExp(
        r"""(?:_profileText\(\s*context\s*,|_text\()\s*'((?:[^'\\]|\\.)*)'\s*,\s*'((?:[^'\\]|\\.)*)'\s*\)""");
    final interpolation = RegExp(r'\$\{[^}]*\}|\$[A-Za-z_][A-Za-z0-9_]*');
    final missing = <String>{};
    var found = 0;
    for (final match in call.allMatches(source)) {
      found++;
      final english =
          match[2]!.replaceAll(r"\'", "'").replaceAll(interpolation, '7');
      for (final code in ['vi', 'tl']) {
        if (!postDeeUiTranslations.containsKey(english) &&
            translatePostDeeEnglish(code, english) == english) {
          missing.add('$code: $english');
        }
      }
    }
    expect(found, greaterThan(20), reason: 'the scan found the copy');
    expect(missing, isEmpty);
  });

  testWidgets('the website shell shows Account as the web page',
      (tester) async {
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
    final language =
        PostDeeLanguageController(initialLocale: const Locale('en'));
    addTearDown(language.dispose);
    addTearDown(PostDeeNotificationCenter.instance.clear);
    _setScreen(tester, const Size(1280, 800));
    await tester.pumpWidget(_app(
      PostDeeShell(
        languageController: language,
        uploaderDraftStore: TestPublishDraftStore(ownerUserId: _owner),
        loadSubscription: () async => const SubscriptionStatusResult(
          userId: _owner,
          plan: 'BASIC',
          status: 'INACTIVE',
          monthlyPostLimit: 3,
          remainingPostsThisMonth: 3,
          canSchedule: false,
          canUseAiCaptions: false,
          canUseAnalytics: false,
        ),
        pickVideo: () async => null,
        loadRecentPosts: () async => const [],
        loadScheduledPosts: () async => const [],
        loadSocialConnections: () async => const [],
      ),
      locale: const Locale('en'),
    ));
    await tester.pumpAndSettle();
    await _tap(tester, _key('web-nav-account'));
    expect(find.byType(WebAccountPage), findsOneWidget);
    expect(tester.widget<ProfileScreen>(find.byType(ProfileScreen)).webLayout,
        isTrue);
    expect(_shown(tester, _key('profile-plan-credits-headline')),
        '3 post credits left');

    // Edit profile opens beside the sidebar.
    await _tap(tester, _key('profile-edit-button'));
    expect(find.byType(EditProfileScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('web-sidebar')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
