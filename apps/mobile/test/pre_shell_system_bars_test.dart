import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/core/theme/theme_controller.dart';
import 'package:postdee_mobile/features/age_confirmation/age_confirmation_gate.dart';
import 'package:postdee_mobile/features/age_confirmation/age_confirmation_store.dart';
import 'package:postdee_mobile/features/onboarding/onboarding_flow.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:postdee_mobile/features/splash/postdee_splash_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Pages shown before the main shell have no AppBar and no bottom navigation,
// so they must give the system bars their own colours. Otherwise Android keeps
// its defaults on a cold start: a grey status bar scrim and a black navigation
// bar.

const _owner = AuthSession(userId: 'bars-owner', idToken: 'token-bars');

// A style no page uses, pumped first so a value left over from an earlier
// test can never make an assertion pass.
const _sentinel = SystemUiOverlayStyle(
  statusBarColor: Color(0xFF123456),
  systemNavigationBarColor: Color(0xFF654321),
);

final _nav = find.byKey(const ValueKey('postdee-reference-bottom-nav'));
final _ageScreen = find.byKey(const ValueKey('age-confirmation-screen'));
final _login = find.byKey(const ValueKey('login-email-sign-in'));
final _confirm = find.byKey(const ValueKey('age-confirmation-confirm'));
final _underAge = find.byKey(const ValueKey('age-confirmation-under-age'));

class _MemoryStore implements AgeConfirmationStore {
  final records = <String, AgeConfirmationRecord>{};

  @override
  Future<AgeConfirmationRecord?> load(String ownerUserId) async =>
      records[ownerUserId];

  @override
  Future<void> save(String ownerUserId, AgeConfirmationRecord record) async {
    records[ownerUserId] = record;
  }

  @override
  Future<void> clearForDeletedAccount(String ownerUserId) async {
    records.remove(ownerUserId);
  }
}

AgeConfirmationGate _gate() => AgeConfirmationGate(
      store: _MemoryStore(),
      loadStatus: (_) async =>
          const AgeConfirmationStatusResult(confirmed: false),
      sendConfirmation: (_) async => AgeConfirmationStatusResult(
          confirmed: true, confirmedAt: DateTime.utc(2026, 11, 13)),
      serverCheckTimeout: const Duration(seconds: 6),
      clock: () => DateTime.utc(2026, 11, 13, 9),
    );

ThemeData _themeFor(bool light) => light ? AppTheme.light : AppTheme.dark;

void _applyMode(bool light) =>
    AppTheme.applyThemeMode(light ? ThemeMode.light : ThemeMode.dark);

Future<void> _resetLatestStyle(WidgetTester tester) async {
  await tester.pumpWidget(const AnnotatedRegion<SystemUiOverlayStyle>(
    value: _sentinel,
    child: SizedBox.expand(),
  ));
  await tester.pump();
  expect(SystemChrome.latestStyle?.systemNavigationBarColor,
      _sentinel.systemNavigationBarColor);
}

// The main shell keeps loading skeletons animating, so pumpAndSettle would
// never return once it is on screen; pump a bounded second instead.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<PostDeeLanguageController> _openShell(
  WidgetTester tester, {
  required bool light,
  AuthSession? session,
}) async {
  SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
  PostDeeAuthSessionStore.instance.clear();
  if (session != null) PostDeeAuthSessionStore.instance.signIn(session);
  final language = PostDeeLanguageController(initialLocale: const Locale('en'));
  final themeController = PostDeeThemeController(
      initialMode: light ? ThemeMode.light : ThemeMode.dark);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    PostDeeAuthSessionStore.instance.clear();
    language.dispose();
    themeController.dispose();
  });
  _applyMode(light);
  await tester.pumpWidget(MaterialApp(
    locale: const Locale('en'),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: _themeFor(light),
    home: PostDeeShell(
      languageController: language,
      themeController: themeController,
      ageConfirmationGate: _gate(),
      checkAccountDeletionReady: () async => true,
      deleteLocalPublishDrafts: () async {},
      loadScheduledPosts: () async => const [],
      loadRecentPosts: () async => const [],
      loadSocialConnections: () async => const [],
      loadSubscription: () async => const SubscriptionStatusResult(
        userId: 'bars-owner',
        plan: 'BASIC',
        status: 'INACTIVE',
        remainingPostsThisMonth: 3,
        monthlyPostLimit: 3,
        canSchedule: false,
        canUseAiCaptions: false,
        canUseAnalytics: false,
      ),
    ),
  ));
  await _settle(tester);
  return language;
}

void _expectPageStyle({
  required bool light,
  required Color navigationBarColor,
  bool? lightNavigationIcons,
}) {
  final style = SystemChrome.latestStyle;
  expect(style, isNotNull);
  final iconBrightness = light ? Brightness.dark : Brightness.light;
  final navIconBrightness = (lightNavigationIcons ?? light)
      ? Brightness.dark
      : Brightness.light;
  expect(style!.statusBarColor, Colors.transparent);
  expect(style.statusBarIconBrightness, iconBrightness);
  expect(style.statusBarBrightness, light ? Brightness.light : Brightness.dark);
  expect(style.systemNavigationBarColor, navigationBarColor);
  expect(style.systemNavigationBarDividerColor, navigationBarColor);
  expect(style.systemNavigationBarIconBrightness, navIconBrightness);
  expect(style.systemNavigationBarContrastEnforced, isFalse);
}

void main() {
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.light));

  for (final light in [true, false]) {
    final mode = light ? 'light' : 'dark';

    group('pre-shell system bars in $mode mode', () {
      testWidgets('splash is white with dark icons in both modes',
          (tester) async {
        await _resetLatestStyle(tester);
        _applyMode(light);
        await tester.pumpWidget(MaterialApp(
          theme: _themeFor(light),
          home: const PostDeeSplashScreen(),
        ));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump();
        final style = SystemChrome.latestStyle!;
        expect(style.statusBarColor, Colors.transparent);
        expect(style.statusBarIconBrightness, Brightness.dark);
        expect(style.statusBarBrightness, Brightness.light);
        expect(style.systemNavigationBarColor, Colors.white);
        expect(style.systemNavigationBarDividerColor, Colors.white);
        expect(style.systemNavigationBarIconBrightness, Brightness.dark);
        expect(style.systemNavigationBarContrastEnforced, isFalse);
        await tester.pumpWidget(const SizedBox());
      });

      testWidgets('sign-in page continues the page gradient', (tester) async {
        await _resetLatestStyle(tester);
        await _openShell(tester, light: light);
        expect(_login, findsOneWidget);
        _expectPageStyle(
            light: light,
            navigationBarColor: AppTheme.screenGradient.colors.last);
      });

      testWidgets('age confirmation page continues the page gradient',
          (tester) async {
        await _resetLatestStyle(tester);
        await _openShell(tester, light: light, session: _owner);
        expect(_ageScreen, findsOneWidget);
        _expectPageStyle(
            light: light,
            navigationBarColor: AppTheme.screenGradient.colors.last);
      });

      testWidgets('the age page style stays while the under-age sheet is open',
          (tester) async {
        await _resetLatestStyle(tester);
        await _openShell(tester, light: light, session: _owner);
        await tester.tap(_underAge);
        await _settle(tester);
        expect(find.text("Sorry, you can't use PostDee yet. You will be signed "
            'out. To have your account deleted, contact '
            'postdee.support@gmail.com.'), findsOneWidget);
        _expectPageStyle(
            light: light,
            navigationBarColor: AppTheme.screenGradient.colors.last);
      });

      testWidgets('after confirming, the bottom navigation style applies again',
          (tester) async {
        await _resetLatestStyle(tester);
        await _openShell(tester, light: light, session: _owner);
        await tester.tap(_confirm);
        await _settle(tester);
        expect(_ageScreen, findsNothing);
        expect(_nav, findsOneWidget);
        final style = SystemChrome.latestStyle!;
        expect(style.systemNavigationBarColor, AppTheme.navSurface);
        expect(style.systemNavigationBarIconBrightness,
            light ? Brightness.dark : Brightness.light);
        // Home has no AppBar, so the bottom navigation's region also styles
        // the status bar. It must say "transparent" itself; otherwise the
        // status bar keeps whatever was applied last (Android's grey scrim
        // on a cold start).
        expect(style.statusBarColor, Colors.transparent);
        expect(style.statusBarIconBrightness,
            light ? Brightness.dark : Brightness.light);
      });

      testWidgets('first-run intro continues the page gradient',
          (tester) async {
        await _resetLatestStyle(tester);
        SharedPreferences.setMockInitialValues({});
        _applyMode(light);
        await tester.pumpWidget(MaterialApp(
          locale: const Locale('en'),
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          theme: _themeFor(light),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: OnboardingFlow(onFinished: () {}),
        ));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('onboarding-next')), findsOneWidget);
        _expectPageStyle(
            light: light,
            navigationBarColor: AppTheme.screenGradient.colors.last);
        await tester.pumpWidget(const SizedBox());
      });
    });
  }
}
