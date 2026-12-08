import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/core/theme/theme_controller.dart';
import 'package:postdee_mobile/features/profile/app_version_line.dart';
import 'package:postdee_mobile/features/profile/profile_draft_store.dart';
import 'package:postdee_mobile/features/profile/profile_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The Account screen ends with the installed version (launch audit C8), so a
// member can tell the team which build they run, and lists the Japan seller
// notice only for Japanese or a +81 phone (C14).
const _owner = 'app-version-owner';

final _basic = SubscriptionStatusResult(
  userId: _owner,
  plan: 'BASIC',
  status: 'ACTIVE',
  monthlyPostLimit: 5,
  remainingPostsThisMonth: 5,
  availablePostUnits: 5,
  monthlyQuotaResetsAt: DateTime(2026, 12, 1, 9),
  phoneVerified: true,
  canSchedule: false,
  canUseAiCaptions: true,
  canUseAnalytics: false,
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

const _installed = (version: '1.0.0', buildNumber: '2018');

Future<void> _show(
  WidgetTester tester, {
  bool web = false,
  Locale locale = const Locale('th'),
  InstalledAppVersion? installed = _installed,
  String? phone,
}) async {
  // Tall enough that the bottom of the phone list is built.
  tester.view.physicalSize = web ? const Size(1440, 3000) : const Size(420, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  PostDeeLayout.debugIsWebOverride = web;
  final language = PostDeeLanguageController(initialLocale: locale);
  final theme = PostDeeThemeController(
      initialMode: ThemeMode.light, preferenceStore: _Themes());
  addTearDown(language.dispose);
  addTearDown(theme.dispose);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Scaffold(
      body: ProfileScreen(
        languageController: language,
        themeController: theme,
        onOpenTemplates: () {},
        onDeleteAccount: () {},
        onSignOut: () {},
        apiClient: _Api(),
        loadSubscription: () async => _basic,
        loadAiCaptionQuota: () async => const CaptionQuotaResult(
          plan: 'BASIC',
          quota: RealClipCaptionQuota(
              limit: 5, usedThisMonth: 0, remainingThisMonth: 5),
        ),
        profileDraftStore: _Drafts(),
        webLayout: web,
        readVerifiedPhoneNumber: () => phone,
        readAppVersion: () async => installed,
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

Finder _key(String value) => find.byKey(ValueKey(value));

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
  });

  tearDown(() {
    PostDeeLayout.debugIsWebOverride = null;
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.light);
  });

  test('the line carries the build number only on phones', () {
    expect(appVersionLineText(_installed, web: false), 'PostDee 1.0.0 (2018)');
    expect(appVersionLineText(_installed, web: true), 'PostDee 1.0.0');
    expect(
        appVersionLineText((version: '1.0.0', buildNumber: ''), web: false),
        'PostDee 1.0.0');
    expect(appVersionLineText((version: ' ', buildNumber: '2018'), web: false),
        isNull);
    expect(appVersionLineText(null, web: false), isNull);
  });

  test('the device record cannot be read in tests, so nothing shows',
      () async {
    expect(await readInstalledAppVersion(), isNull);
  });

  testWidgets('the phone screen ends with the version and build',
      (tester) async {
    await _show(tester);
    expect(find.text('PostDee 1.0.0 (2018)'), findsOneWidget);
    final version = tester.getRect(_key('profile-app-version'));
    final delete = tester.getRect(find.text('ลบบัญชี').last);
    expect(version.top, greaterThan(delete.bottom));
  });

  testWidgets('no version line when the version cannot be read',
      (tester) async {
    await _show(tester, installed: null);
    expect(_key('profile-app-version'), findsNothing);
  });

  testWidgets('the website shows the version without a build number',
      (tester) async {
    await _show(tester, web: true);
    expect(find.text('PostDee 1.0.0'), findsOneWidget);
    expect(find.textContaining('2018'), findsNothing);
  });

  for (final web in [false, true]) {
    final row = web ? 'web-account-japan-seller' : 'profile-japan-seller-row';
    final layout = web ? 'website' : 'phone';

    testWidgets('$layout: no Japan seller notice in Thai with a Thai phone',
        (tester) async {
      await _show(tester, web: web, phone: '+66812345678');
      expect(_key(row), findsNothing);
    });

    testWidgets('$layout: the Japan seller notice shows for a +81 phone',
        (tester) async {
      await _show(tester, web: web, phone: '+819012345678');
      expect(_key(row), findsOneWidget);
    });

    testWidgets('$layout: the Japan seller notice shows in Japanese',
        (tester) async {
      await _show(tester, web: web, locale: const Locale('ja'));
      expect(_key(row), findsOneWidget);
    });
  }
}
