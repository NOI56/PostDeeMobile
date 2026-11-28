import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/core/theme/theme_controller.dart';
import 'package:postdee_mobile/features/captions/ai_caption_consent.dart';
import 'package:postdee_mobile/features/profile/profile_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _row = ValueKey('profile-ai-consent-row');

class _MemoryConsentStore implements AiCaptionConsentStore {
  _MemoryConsentStore([Iterable<String> agreed = const []])
      : agreed = {...agreed};

  final Set<String> agreed;

  @override
  Future<bool> hasConsent(String ownerUserId) async =>
      agreed.contains(ownerUserId);

  @override
  Future<void> saveConsent(String ownerUserId) async => agreed.add(ownerUserId);

  @override
  Future<void> withdrawConsent(String ownerUserId) async =>
      agreed.remove(ownerUserId);
}

class _FailingWithdrawStore extends _MemoryConsentStore {
  _FailingWithdrawStore() : super(const ['owner-a']);

  @override
  Future<void> withdrawConsent(String ownerUserId) async =>
      throw StateError('disk full');
}

class _QuietApiClient extends PostDeeApiClient {
  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async =>
      const [];

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      const SubscriptionStatusResult(
        userId: 'owner-a',
        plan: 'BASIC',
        status: 'INACTIVE',
        canSchedule: false,
        canUseAiCaptions: true,
        canUseAnalytics: false,
      );
}

// App Store guideline 5.1.2(i): the seller can withdraw the AI caption
// data-sharing consent, and give it again, from the Account page.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppTheme.applyThemeMode(ThemeMode.light);
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(
        AuthSession.authenticated(userId: 'owner-a', idToken: 'token-a'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  });

  Future<void> pumpProfile(
      WidgetTester tester, AiCaptionConsentStore store) async {
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final language =
        PostDeeLanguageController(initialLocale: const Locale('en'));
    addTearDown(language.dispose);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: Scaffold(
        body: ProfileScreen(
          languageController: language,
          themeController: PostDeeThemeController(),
          onOpenTemplates: () {},
          onDeleteAccount: () {},
          apiClient: _QuietApiClient(),
          aiCaptionConsentStore: store,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(_row), 300);
    await tester.pumpAndSettle();
  }

  Finder rowText(String text) =>
      find.descendant(of: find.byKey(_row), matching: find.text(text));

  testWidgets('withdrawing forgets the answer for this account only',
      (tester) async {
    final store = _MemoryConsentStore(const ['owner-a', 'owner-b']);
    await pumpProfile(tester, store);
    expect(rowText('AI caption consent'), findsOneWidget);
    expect(rowText('Consent given'), findsOneWidget);

    await tester.tap(find.byKey(_row));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai-caption-consent-withdraw')),
        findsOneWidget);
    await tester.tap(
        find.byKey(const ValueKey('ai-caption-consent-withdraw-confirm')));
    await tester.pumpAndSettle();

    expect(store.agreed, {'owner-b'});
    expect(rowText('Not given yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancelling keeps the consent', (tester) async {
    final store = _MemoryConsentStore(const ['owner-a']);
    await pumpProfile(tester, store);
    await tester.tap(find.byKey(_row));
    await tester.pumpAndSettle();
    await tester.tap(
        find.byKey(const ValueKey('ai-caption-consent-withdraw-cancel')));
    await tester.pumpAndSettle();
    expect(store.agreed, {'owner-a'});
    expect(rowText('Consent given'), findsOneWidget);
  });

  testWidgets('agreeing from the Account page saves without a caption',
      (tester) async {
    final store = _MemoryConsentStore();
    await pumpProfile(tester, store);
    expect(rowText('Not given yet'), findsOneWidget);

    await tester.tap(find.byKey(_row));
    await tester.pumpAndSettle();
    final agree = find.byKey(const ValueKey('ai-caption-consent-agree'));
    expect(find.descendant(of: agree, matching: find.text('Agree')),
        findsOneWidget);
    await tester.tap(agree);
    await tester.pumpAndSettle();

    expect(store.agreed, {'owner-a'});
    expect(rowText('Consent given'), findsOneWidget);
  });

  testWidgets('a failed withdrawal says so and keeps showing Allowed',
      (tester) async {
    final store = _FailingWithdrawStore();
    await pumpProfile(tester, store);
    await tester.tap(find.byKey(_row));
    await tester.pumpAndSettle();
    await tester.tap(
        find.byKey(const ValueKey('ai-caption-consent-withdraw-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Could not withdraw consent. Please try again.'),
        findsOneWidget);
    expect(rowText('Consent given'), findsOneWidget);
  });
}
