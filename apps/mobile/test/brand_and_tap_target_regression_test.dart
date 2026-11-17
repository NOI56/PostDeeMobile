import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/posts/posts_screen.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'onboarding_english_test.dart' show loadOnboardingEnglishFonts;

// Findings 2 and 3 of the 2026-11-17 design review: the Google sign-in button
// follows Google's branding rules, and Home and All posts have no touch target
// under 48 dp.

Widget _app(Widget home, {bool dark = false}) {
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  return MaterialApp(
      locale: const Locale('th'),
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
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!),
      home: home);
}

Future<void> _useView(WidgetTester tester) async {
  await tester.runAsync(loadOnboardingEnglishFonts);
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const _pro = SubscriptionStatusResult(
    userId: 'seller',
    plan: 'PRO',
    status: 'ACTIVE',
    canSchedule: true,
    canUseAiCaptions: true,
    canUseAnalytics: false,
    monthlyPostLimit: 250,
    usedPostsThisMonth: 38,
    remainingPostsThisMonth: 212);

final _posts = [
  PostSummaryResult(
      id: 'p1',
      caption: 'รีวิวกระเป๋าผ้ารุ่นใหม่',
      videoS3Key: 'uploads/p1.mp4',
      platforms: const ['TIKTOK', 'INSTAGRAM_REELS'],
      status: 'PUBLISHED',
      createdAt: DateTime(2026, 11, 16, 8)),
  PostSummaryResult(
      id: 'p2',
      caption: 'แกะกล่องแก้วเก็บความเย็น',
      videoS3Key: 'uploads/p2.mp4',
      platforms: const ['TIKTOK'],
      status: 'QUEUED',
      createdAt: DateTime(2026, 11, 17, 7),
      scheduledAt: DateTime(2026, 11, 18, 19)),
];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(
      {'postdee_onboarding_seen': true}));
  tearDown(() {
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.light);
  });

  for (final dark in [false, true]) {
    testWidgets(
        'Google sign-in uses Google\'s light button in ${dark ? 'dark' : 'light'} mode',
        (tester) async {
      await _useView(tester);
      final language =
          PostDeeLanguageController(initialLocale: const Locale('th'));
      addTearDown(language.dispose);
      await tester
          .pumpWidget(_app(PostDeeShell(languageController: language), dark: dark));
      await _settle(tester);

      final logo = find.byKey(const ValueKey('google-sign-in-logo'));
      final button = find.ancestor(of: logo, matching: find.byType(FilledButton));
      final style = tester.widget<FilledButton>(button).style!;
      // Google's rules: fill #FFFFFF, a 1 px #747775 stroke and #1F1F1F text,
      // never the app's green behind the standard colour "G".
      expect(style.backgroundColor!.resolve({}), const Color(0xFFFFFFFF));
      expect(style.side!.resolve({})!.color, const Color(0xFF747775));
      expect(style.side!.resolve({})!.width, 1);
      expect(style.foregroundColor!.resolve({}), const Color(0xFF1F1F1F));
      expect(
          (tester.widget<Image>(logo).image as AssetImage).assetName,
          'assets/images/brand/google_g_logo.png');
      // As prominent as the other sign-in option.
      expect(tester.getSize(button).height,
          tester.getSize(find.byKey(const ValueKey('login-email-sign-in'))).height);
    });
  }

  testWidgets('Home has no touch target under 48 dp', (tester) async {
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'seller', idToken: 'token'));
    await _useView(tester);
    await tester.pumpWidget(_app(Scaffold(
        body: SafeArea(
            child: HomeScreen(
                loadSubscription: () async => _pro,
                loadRecentPosts: () async => _posts,
                loadAllPosts: () async => _posts,
                loadDrafts: () async => const [],
                loadConnections: () async => const [],
                loadScheduledPosts: () async => [_posts[1]],
                loadLinkProfile: () async => null,
                loadServiceStatus: () async => const [],
                onCreatePost: () async {},
                onViewAllPosts: () {},
                onOpenNotifications: () {},
                onOpenProfile: () {},
                onOpenLinkInBio: () {},
                onOpenConnections: () {},
                onOpenCalendar: () {},
                now: () => DateTime(2026, 11, 17, 10))))));
    await _settle(tester);
    final handle = tester.ensureSemantics();
    expect(tester.getSize(find.byKey(const ValueKey('home-plan-summary'))).height,
        greaterThanOrEqualTo(48));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('All posts filters are at least 48 dp tall', (tester) async {
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'seller', idToken: 'token'));
    await _useView(tester);
    await tester.pumpWidget(_app(PostsScreen(loadPosts: () async => _posts)));
    await _settle(tester);
    for (final key in [
      'posts-status-filter',
      'posts-platform-filter',
      'posts-date-filter'
    ]) {
      expect(tester.getSize(find.byKey(ValueKey(key))).height,
          greaterThanOrEqualTo(48),
          reason: key);
    }
    final handle = tester.ensureSemantics();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    handle.dispose();
  });
}
