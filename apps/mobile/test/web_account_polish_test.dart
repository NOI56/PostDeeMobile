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
import 'package:postdee_mobile/features/profile/profile_draft_store.dart';
import 'package:postdee_mobile/features/profile/profile_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/shared/postdee_time_zone_note.dart';

// The website's Account page after the competitor study (2026-12-22): the
// language and display section names the time zone once, and the delete
// section says an app store plan is cancelled in the store.
const _owner = 'web-account-polish-owner';

SubscriptionStatusResult _plan(String plan) => SubscriptionStatusResult(
      userId: _owner,
      plan: plan,
      status: plan == 'BASIC' ? 'INACTIVE' : 'ACTIVE',
      monthlyPostLimit: plan == 'BASIC' ? 3 : 250,
      remainingPostsThisMonth: plan == 'BASIC' ? 3 : 200,
      canSchedule: plan != 'BASIC',
      canUseAiCaptions: plan != 'BASIC',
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

Future<void> _show(WidgetTester tester,
    {String plan = 'PRO',
    Size size = const Size(1440, 900),
    Locale locale = const Locale('th')}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  AppTheme.applyThemeMode(ThemeMode.light);
  final language = PostDeeLanguageController(initialLocale: locale);
  final theme = PostDeeThemeController(
      initialMode: ThemeMode.light, preferenceStore: _Themes());
  addTearDown(language.dispose);
  addTearDown(theme.dispose);
  await tester.pumpWidget(MaterialApp(
    theme: PostDeeLayout.withWebPageFrames(AppTheme.light,
        background: () => AppTheme.screenBackground),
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
    home: Scaffold(
      body: Row(children: [
        const SizedBox(width: PostDeeWebMetrics.sidebarWidth),
        Expanded(
          child: PostDeeWebFrame(
            maxWidth: double.infinity,
            alignment: AlignmentDirectional.topStart,
            child: ProfileScreen(
              languageController: language,
              themeController: theme,
              onOpenTemplates: () {},
              onDeleteAccount: () {},
              onSignOut: () {},
              apiClient: _Api(),
              loadSubscription: () async => _plan(plan),
              loadAiCaptionQuota: () async => throw const ApiException('off'),
              profileDraftStore: _Drafts(),
              onSendEmailVerification: () async => true,
              onRefreshEmailVerification: () async => true,
              webLayout: true,
            ),
          ),
        ),
      ]),
    ),
  ));
  await tester.pumpAndSettle();
}

Finder _key(String value) => find.byKey(ValueKey(value));

String _plain(String text) =>
    text
        .replaceAll(postDeeWordJoiner, '')
        .replaceAll('\u00A0', ' ')
        .replaceAll('\u202F', ' ');

Finder _textContaining(String part) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        _plain(widget.data ?? widget.textSpan?.toPlainText() ?? '')
            .contains(part),
    description: 'text containing "$part"');

void main() {
  setUp(() {
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: _owner, idToken: 'token'));
    PostDeeLayout.debugIsWebOverride = true;
  });
  tearDown(() {
    PostDeeLayout.debugIsWebOverride = null;
    PostDeeAuthSessionStore.instance.clear();
  });

  testWidgets('the display section names the time zone once', (tester) async {
    await _show(tester);
    final zone = postDeeGmtOffsetLabel(DateTime.now().timeZoneOffset);
    final row = _key('web-account-time-zone');
    expect(
        find.descendant(of: _key('web-account-section-display'), matching: row),
        findsOneWidget);
    expect(_plain(tester.widget<Text>(row).data!), 'เวลาตามเครื่องคุณ ($zone)');
    expect(find.descendant(
            of: _key('web-account-section-display'),
            matching: _textContaining('เขตเวลา')),
        findsOneWidget);
    expect(_textContaining('เวลาตามเครื่องคุณ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the delete section says to cancel a store plan first',
      (tester) async {
    await _show(tester);
    final note = _key('web-account-delete-store-note');
    expect(
        find.descendant(of: _key('web-account-section-danger'), matching: note),
        findsOneWidget);
    expect(
        _plain(tester.widget<Text>(note).data!),
        'การลบบัญชี PostDee ไม่ได้ยกเลิกแพ็กเกจที่สมัครใน App Store หรือ '
        'Google Play ถ้าไม่ต้องการให้ต่ออายุ ให้ยกเลิกที่นั่นก่อน');
  });

  testWidgets('a free plan has nothing to cancel, so no store note',
      (tester) async {
    await _show(tester, plan: 'BASIC');
    expect(_key('web-account-section-danger'), findsOneWidget);
    expect(_key('web-account-delete-store-note'), findsNothing);
  });

  testWidgets('English shows its own words', (tester) async {
    await _show(tester, locale: const Locale('en'));
    final zone = postDeeGmtOffsetLabel(DateTime.now().timeZoneOffset);
    expect(_plain(tester.widget<Text>(_key('web-account-time-zone')).data!),
        'Times in your time zone ($zone)');
    expect(find.descendant(
            of: _key('web-account-section-display'),
            matching: find.text('Time zone')),
        findsOneWidget);
    expect(
        _plain(tester
            .widget<Text>(_key('web-account-delete-store-note'))
            .data!),
        'Deleting your PostDee account does not cancel a plan you subscribed '
        'to in the App Store or Google Play. To stop renewal, cancel it there '
        'first.');
  });

  for (final size in const [Size(1280, 800), Size(1024, 768)]) {
    testWidgets('fits a ${size.width.toInt()} px window', (tester) async {
      await _show(tester, size: size);
      expect(_key('web-account-time-zone'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
