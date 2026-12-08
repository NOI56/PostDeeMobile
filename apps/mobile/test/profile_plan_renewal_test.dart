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
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:postdee_mobile/features/profile/profile_draft_store.dart';
import 'package:postdee_mobile/features/profile/profile_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart'
    show postDeeWordJoiner;

import 'support/line_break_expectations.dart';

// Launch audit 2026-12-08, B7: Account showed "Pro · Active" and one day the
// member was on the free plan with no warning. The plan card now says when
// the plan renews or ends, when a store trial ends, or that a payment failed
// with the date the plan stays until and a way to the store.

const _owner = 'plan-renewal-owner';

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

SubscriptionStatusResult _plan(
        {String plan = 'PRO', String? purchasedPlan}) =>
    SubscriptionStatusResult(
        userId: _owner,
        plan: plan,
        purchasedPlan: purchasedPlan,
        status: plan == 'BASIC' ? 'INACTIVE' : 'ACTIVE',
        monthlyPostLimit: 250,
        remainingPostsThisMonth: 250,
        canSchedule: plan != 'BASIC',
        canUseAiCaptions: plan != 'BASIC',
        canUseAnalytics: false);

// Midday UTC stays the same date in nearly every time zone.
final _date = DateTime.utc(2027, 1, 12, 12);

StorePlanRenewal _renewal(StorePlanRenewalKind kind, {bool appStore = false}) =>
    StorePlanRenewal(kind: kind, date: _date, appStore: appStore);

class _Harness {
  var reads = 0;
  var manageOpens = 0;
}

Future<_Harness> _pump(
  WidgetTester tester, {
  SubscriptionStatusResult? subscription,
  StorePlanRenewal? renewal,
  Locale locale = const Locale('th'),
  bool web = false,
}) async {
  final harness = _Harness();
  final language = PostDeeLanguageController(initialLocale: locale);
  final theme = PostDeeThemeController(
      initialMode: ThemeMode.light, preferenceStore: _Themes());
  addTearDown(language.dispose);
  addTearDown(theme.dispose);
  if (web) {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }
  // A fresh screen each time, so the plan and its date are read again.
  await tester.pumpWidget(const SizedBox());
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
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!),
    home: Scaffold(
      body: ProfileScreen(
        languageController: language,
        themeController: theme,
        onOpenTemplates: () {},
        onDeleteAccount: () {},
        onSignOut: () {},
        apiClient: _Api(subscription ?? _plan()),
        profileDraftStore: _Drafts(),
        verifyPhone: (_) async => null,
        webLayout: web,
        loadAiCaptionQuota: () async => throw StateError('not needed'),
        onManageSubscription: () async => harness.manageOpens += 1,
        loadPlanRenewal: () async {
          harness.reads += 1;
          return renewal;
        },
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return harness;
}

Finder _line() => find.byKey(const ValueKey('profile-plan-renewal'));

String _lineText(WidgetTester tester) => tester
    .widget<Text>(_line())
    .data!
    .replaceAll(postDeeWordJoiner, '')
    .replaceAll(String.fromCharCode(0xA0), ' ');

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: _owner, idToken: 'token')));
  tearDown(() {
    PostDeeAuthSessionStore.instance.clear();
    PostDeeLayout.debugIsWebOverride = null;
  });

  for (final (kind, thai, english) in [
    (
      StorePlanRenewalKind.renews,
      'ต่ออายุอัตโนมัติ 12 ม.ค. 2027',
      'Renews on 12 Jan 2027'
    ),
    (
      StorePlanRenewalKind.ends,
      'ยกเลิกการต่ออายุแล้ว ใช้ได้ถึง 12 ม.ค. 2027',
      'Renewal is off. Your plan ends on 12 Jan 2027'
    ),
    (
      StorePlanRenewalKind.trialEnds,
      'ทดลองใช้ถึง 12 ม.ค. 2027',
      'Trial ends on 12 Jan 2027'
    ),
    (
      StorePlanRenewalKind.paymentProblem,
      'ชำระเงินไม่สำเร็จ แพ็กเกจใช้ได้ถึง 12 ม.ค. 2027',
      'Payment failed. Your plan stays until 12 Jan 2027'
    ),
  ]) {
    testWidgets('${kind.name}: Thai and English lines', (tester) async {
      final harness = await _pump(tester, renewal: _renewal(kind));
      expect(harness.reads, 1);
      expect(_lineText(tester), thai);

      await _pump(tester,
          renewal: _renewal(kind), locale: const Locale('en'));
      expect(_lineText(tester), english);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a failed payment points to the store that bills the plan',
      (tester) async {
    final harness = await _pump(tester,
        renewal: _renewal(StorePlanRenewalKind.paymentProblem));
    final fix = find.byKey(const ValueKey('profile-plan-fix-payment'));
    expect(findDisplayText('แก้ไขการชำระเงินใน Google Play'), findsOneWidget);
    await tester.tap(fix);
    await tester.pumpAndSettle();
    expect(harness.manageOpens, 1);

    await _pump(tester,
        renewal: _renewal(StorePlanRenewalKind.paymentProblem, appStore: true),
        locale: const Locale('en'));
    expect(findDisplayText('Update your payment in App Store'), findsOneWidget);
  });

  testWidgets('renewing plans show no fix-payment button', (tester) async {
    await _pump(tester, renewal: _renewal(StorePlanRenewalKind.renews));
    expect(find.byKey(const ValueKey('profile-plan-fix-payment')),
        findsNothing);
  });

  testWidgets('no store date: no line', (tester) async {
    await _pump(tester);
    expect(_line(), findsNothing);
  });

  testWidgets('Basic and an admin trial on top of a plan read no store date',
      (tester) async {
    var harness = await _pump(tester,
        subscription: _plan(plan: 'BASIC'),
        renewal: _renewal(StorePlanRenewalKind.renews));
    expect(harness.reads, 0);
    expect(_line(), findsNothing);

    // A trial Pro over a bought Starter: the store's date is Starter's.
    harness = await _pump(tester,
        subscription: _plan(plan: 'PRO', purchasedPlan: 'STARTER'),
        renewal: _renewal(StorePlanRenewalKind.renews));
    expect(harness.reads, 0);
    expect(_line(), findsNothing);
  });

  testWidgets('the website plan card shows the same line when it has one',
      (tester) async {
    PostDeeLayout.debugIsWebOverride = true;
    await _pump(tester,
        renewal: _renewal(StorePlanRenewalKind.ends),
        locale: const Locale('en'),
        web: true);
    expect(_lineText(tester), 'Renewal is off. Your plan ends on 12 Jan 2027');
  });
}
