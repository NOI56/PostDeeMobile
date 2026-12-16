import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/core/theme/theme_controller.dart';
import 'package:postdee_mobile/features/profile/profile_draft_store.dart';
import 'package:postdee_mobile/features/profile/profile_screen.dart';

const _owner = 'plan-card-owner';

class _Api extends PostDeeApiClient {
  _Api(this.subscription);

  final SubscriptionStatusResult subscription;

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async =>
      const [];

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      subscription;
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

SubscriptionStatusResult _plan({
  String plan = 'PRO',
  String status = 'ACTIVE',
  int? remaining = 250,
  int? limit = 250,
  int posts = 0,
  int ai = 0,
  int? total,
  DateTime? reset,
  bool requiresPhone = false,
}) =>
    SubscriptionStatusResult(
        userId: _owner,
        plan: plan,
        status: status,
        monthlyPostLimit: limit,
        remainingPostsThisMonth: remaining,
        addonPostUnits: posts,
        addonAiCaptions: ai,
        availablePostUnits: total,
        monthlyQuotaResetsAt: reset,
        requiresPhoneVerification: requiresPhone,
        canSchedule: plan != 'BASIC',
        canUseAiCaptions: plan != 'BASIC',
        canUseAnalytics: false);

Future<void> _pump(WidgetTester tester, SubscriptionStatusResult subscription,
    {Locale locale = const Locale('th'),
    double scale = 1,
    bool reduceMotion = true}) async {
  final language = PostDeeLanguageController(initialLocale: locale);
  final theme = PostDeeThemeController(
      initialMode: ThemeMode.light, preferenceStore: _Themes());
  addTearDown(language.dispose);
  addTearDown(theme.dispose);
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate
    ],
    theme: AppTheme.light,
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            disableAnimations: reduceMotion,
            textScaler: TextScaler.linear(scale)),
        child: child!),
    home: Scaffold(
      body: ProfileScreen(
        languageController: language,
        themeController: theme,
        onOpenTemplates: () {},
        onDeleteAccount: () {},
        onSignOut: () {},
        apiClient: _Api(subscription),
        profileDraftStore: _Drafts(),
        verifyPhone: (_) async => null,
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _reveal(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 200,
      scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
}

Future<void> _openDetails(WidgetTester tester) async {
  final toggle = _key('profile-plan-details-toggle');
  await _reveal(tester, toggle);
  await tester.tap(toggle);
  await tester.pumpAndSettle();
}

const _unitHint = '1 เครดิตโพสต์ = โพสต์ 1 ช่องทาง';
// Two separate lines, not one "·"-joined line (owner decision 2026-12-01).
const _paidRule = 'เครดิตซื้อเพิ่มไม่หมดอายุ';
const _paidRuleSecond = 'ใช้เครดิตรายเดือนก่อน';
const _basicRetained = 'เครดิตยังอยู่ ใช้ได้เมื่อสมัคร Starter, Pro หรือ Business';

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: _owner, idToken: 'token')));
  tearDown(PostDeeAuthSessionStore.instance.clear);

  testWidgets(
      'collapsed card leads with the balance, bar and purchased credits',
      (tester) async {
    final reset = DateTime(2026, 12, 1);
    await _pump(
        tester,
        _plan(posts: 550, ai: 300, total: 800, reset: reset.toUtc()));
    await _reveal(tester, _key('profile-plan-addon-balance'));

    expect(find.text('ใช้งานอยู่'), findsOneWidget);
    expect(find.text('เหลือ 800 เครดิตโพสต์'), findsOneWidget);
    expect(_key('profile-plan-credits-headline'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(
        _key('profile-plan-monthly-progress'));
    expect(bar.value, 1.0);
    expect(bar.semanticsLabel, isNotEmpty);
    // Owner decision 2026-12-01: the reset date is its own line and the
    // purchased balance reads with a comma, not "·".
    expect(find.text('รายเดือน เหลือ 250 จาก 250'), findsOneWidget);
    expect(find.text('เริ่มรอบใหม่ 1 ธ.ค.'), findsOneWidget);
    expect(find.text('ซื้อเพิ่ม: โพสต์ 550, AI 300'), findsOneWidget);

    expect(find.text(_unitHint), findsNothing);
    expect(find.text(_paidRule), findsNothing);
    expect(find.text(_paidRuleSecond), findsNothing);
    expect(find.textContaining('เครดิตรายเดือนเริ่มรอบใหม่'), findsNothing);
    expect(find.textContaining('โพสต์ได้รวม'), findsNothing);
    expect(
        tester.getSize(_key('profile-plan-details-toggle')).height,
        greaterThanOrEqualTo(48));
    expect(
        tester.getSemantics(_key('profile-plan-details-toggle')),
        isSemantics(
            isButton: true, hasExpandedState: true, isExpanded: false));
  });

  // Business has no monthly post limit since 2026-11-24; its posts never use
  // purchased credits, so the card shows no count, bar or purchased balance.
  for (final (code, text) in const [
    ('th', 'โพสต์ไม่จำกัด'),
    ('en', 'Unlimited posts'),
  ]) {
    testWidgets('Business card shows unlimited posts ($code)', (tester) async {
      await _pump(
          tester,
          const SubscriptionStatusResult(
              userId: _owner,
              plan: 'BUSINESS',
              status: 'ACTIVE',
              unlimitedPosts: true,
              usedPostsThisMonth: 37,
              addonPostUnits: 12,
              addonAiCaptions: 4,
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: false),
          locale: Locale(code));
      await _reveal(tester, _key('profile-plan-credits-headline'));
      expect(
          tester.widget<Text>(_key('profile-plan-credits-headline')).data,
          text);
      expect(_key('profile-plan-monthly-progress'), findsNothing);
      expect(_key('profile-plan-monthly-line'), findsNothing);
      expect(_key('profile-plan-addon-balance'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('expanding the details reveals the explanatory lines',
      (tester) async {
    final reset = DateTime(2026, 12, 1);
    await _pump(
        tester,
        _plan(posts: 550, ai: 300, total: 800, reset: reset.toUtc()));
    await _openDetails(tester);

    expect(_key('profile-plan-unit-hint'), findsOneWidget);
    expect(find.text(_unitHint), findsOneWidget);
    expect(find.text(_paidRule), findsOneWidget);
    expect(find.text(_paidRuleSecond), findsOneWidget);
    expect(
        find.text(
            'เครดิตรายเดือนเริ่มรอบใหม่ 1 ธ.ค. 2026 · 00:00'),
        findsOneWidget);
    expect(
        tester.getSemantics(_key('profile-plan-details-toggle')),
        isSemantics(
            isButton: true, hasExpandedState: true, isExpanded: true));

    await tester.tap(_key('profile-plan-details-toggle'));
    await tester.pumpAndSettle();
    expect(find.text(_paidRule), findsNothing);
    expect(find.text(_paidRuleSecond), findsNothing);
  });

  testWidgets('details animate open when motion is allowed', (tester) async {
    await _pump(tester, _plan(posts: 10, ai: 5, total: 260),
        reduceMotion: false);
    await _reveal(tester, _key('profile-plan-details-toggle'));
    await tester.tap(_key('profile-plan-details-toggle'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(AnimatedSize), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text(_paidRule), findsOneWidget);
    expect(find.text(_paidRuleSecond), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Basic keeps retained purchased credits visible but out of the headline',
      (tester) async {
    await _pump(
        tester,
        _plan(
            plan: 'BASIC',
            status: 'INACTIVE',
            remaining: 3,
            limit: 3,
            posts: 100,
            ai: 50,
            total: 103));
    await _reveal(tester, find.text(_basicRetained));

    expect(find.text('ฟรี'), findsOneWidget);
    expect(find.text('เหลือ 3 เครดิตโพสต์'), findsOneWidget);
    expect(find.text('ซื้อเพิ่ม: โพสต์ 100, AI 50'), findsOneWidget);
    expect(find.text(_basicRetained), findsOneWidget);
    expect(find.text('รายเดือน เหลือ 3 จาก 3'), findsOneWidget);

    await _openDetails(tester);
    expect(find.text(_unitHint), findsOneWidget);
    expect(find.text(_paidRule), findsNothing);
    expect(find.text(_paidRuleSecond), findsNothing);
  });

  testWidgets('phone verification shows the allowance instead of a balance',
      (tester) async {
    await _pump(
        tester,
        _plan(
            plan: 'BASIC',
            status: 'INACTIVE',
            remaining: 0,
            limit: 3,
            requiresPhone: true));
    await _reveal(tester, _key('profile-plan-credits-headline'));

    expect(find.text('ยืนยันเบอร์โทรเพื่อรับโพสต์ฟรี 3 เครดิตต่อเดือน'),
        findsOneWidget);
    expect(_key('profile-plan-monthly-progress'), findsNothing);
    expect(find.textContaining('รายเดือน'), findsNothing);
    expect(find.textContaining('เหลือ 0'), findsNothing);

    await _openDetails(tester);
    expect(find.text(_unitHint), findsOneWidget);
  });

  testWidgets('Basic welcome credits show the end date, never a reset',
      (tester) async {
    await _pump(
        tester,
        SubscriptionStatusResult(
            userId: _owner,
            plan: 'BASIC',
            status: 'INACTIVE',
            monthlyPostLimit: 5,
            remainingPostsThisMonth: 2,
            availablePostUnits: 2,
            monthlyQuotaResetsAt: DateTime.utc(2027, 1, 1),
            canSchedule: false,
            canUseAiCaptions: true,
            canUseAnalytics: false,
            freeWelcome: FreeWelcome(
                status: FreeWelcomeStatus.active,
                expiresAt: DateTime.utc(2027, 1, 6, 5),
                remainingPostUnits: 2,
                remainingAiCaptions: 5)));
    await _reveal(tester, _key('profile-plan-monthly-line'));
    expect(find.text('เหลือ 2 เครดิตโพสต์'), findsOneWidget);
    expect(find.text('เครดิตฟรีเหลือ 2 โพสต์ ใช้ได้ถึง 6 ม.ค. 2027'),
        findsOneWidget);
    expect(_key('profile-plan-monthly-progress'), findsOneWidget);
    expect(_key('profile-plan-monthly-reset'), findsNothing);
    expect(find.textContaining('รายเดือน'), findsNothing);
    expect(find.textContaining('รอบใหม่'), findsNothing);
  });

  testWidgets('an ended Basic grant says why instead of a balance',
      (tester) async {
    await _pump(
        tester,
        SubscriptionStatusResult(
            userId: _owner,
            plan: 'BASIC',
            status: 'INACTIVE',
            monthlyPostLimit: 0,
            remainingPostsThisMonth: 0,
            monthlyQuotaResetsAt: DateTime.utc(2027, 1, 1),
            canSchedule: false,
            canUseAiCaptions: false,
            canUseAnalytics: false,
            freeWelcome: const FreeWelcome(
                status: FreeWelcomeStatus.phoneAlreadyUsed)),
        locale: const Locale('en'));
    await _reveal(tester, _key('profile-plan-credits-headline'));
    expect(
        find.text('This phone number already received free credits. '
            'Subscribe to a plan to keep posting.'),
        findsOneWidget);
    expect(_key('profile-plan-monthly-progress'), findsNothing);
    expect(find.textContaining('Monthly'), findsNothing);
    expect(find.textContaining('0 post credits'), findsNothing);
  });

  testWidgets('unknown monthly numbers show no bar, headline or toggle',
      (tester) async {
    await _pump(tester, _plan(remaining: null, limit: null));
    await _reveal(tester, _key('profile-plan-pro'));

    expect(find.text('Pro'), findsOneWidget);
    expect(_key('profile-plan-credits-headline'), findsNothing);
    expect(_key('profile-plan-monthly-progress'), findsNothing);
    expect(_key('profile-plan-details-toggle'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('English card uses the Home wording and short reset date',
      (tester) async {
    final reset = DateTime(2026, 12, 1);
    await _pump(
        tester,
        _plan(posts: 550, ai: 300, total: 800, reset: reset.toUtc()),
        locale: const Locale('en'));
    await _reveal(tester, _key('profile-plan-addon-balance'));

    expect(find.text('Active'), findsOneWidget);
    expect(find.text('800 post credits left'), findsOneWidget);
    expect(find.text('Monthly: 250 of 250 left'), findsOneWidget);
    expect(find.text('Resets 1 Dec'), findsOneWidget);
    expect(find.text('Purchased: 550 post, 300 AI'), findsOneWidget);
    expect(find.text('Credit details'), findsOneWidget);

    await _openDetails(tester);
    expect(find.text('1 post credit = 1 post to 1 channel'), findsOneWidget);
    expect(find.text('Purchased credits do not expire'), findsOneWidget);
    expect(find.text('Monthly credits are used first'), findsOneWidget);
    expect(
        find.text('Monthly credits reset on 1 Dec 2026 · 00:00'),
        findsOneWidget);
  });

  for (final locale in const [Locale('th'), Locale('en')]) {
    testWidgets(
        'card fits 320dp at 2x text in ${locale.languageCode} without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _pump(
          tester,
          _plan(
              status: 'FUTURE_STATUS',
              posts: 550,
              ai: 300,
              total: 800,
              reset: DateTime(2026, 12, 1).toUtc()),
          locale: locale,
          scale: 2);
      await _reveal(tester, _key('profile-plan-addon-balance'));
      for (final key in [
        'profile-plan-credits-headline',
        'profile-plan-monthly-line',
        'profile-plan-addon-balance',
      ]) {
        final paragraph = tester.renderObject<RenderParagraph>(find
            .descendant(of: _key(key), matching: find.byType(RichText))
            .first);
        expect(paragraph.didExceedMaxLines, isFalse);
      }
      await _openDetails(tester);
      expect(_key('profile-plan-unit-hint'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
