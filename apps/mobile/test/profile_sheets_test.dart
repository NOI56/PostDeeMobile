import 'package:flutter/material.dart';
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
import 'package:postdee_mobile/features/shared/postdee_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _owner = AuthSession(userId: 'sheets-owner', idToken: 'fixture-token');
const _paid = SubscriptionStatusResult(
    userId: 'sheets-owner',
    plan: 'PRO',
    status: 'ACTIVE',
    canSchedule: true,
    canUseAiCaptions: true,
    canUseAnalytics: false);

class _Api extends PostDeeApiClient {
  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async =>
      const [];

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async => _paid;
}

class _Drafts implements ProfileDraftStore {
  @override
  Future<ProfileDraft?> load() async => null;
  @override
  Future<void> save(ProfileDraft draft) async {}
  @override
  Future<void> clear() async {}
}

class _Fixture {
  _Fixture(String languageCode)
      : language =
            PostDeeLanguageController(initialLocale: Locale(languageCode));

  final PostDeeLanguageController language;
  final theme = PostDeeThemeController(initialMode: ThemeMode.light);
  final launched = <Uri>[];
  int deletions = 0;

  Widget app(String languageCode, {double scale = 1}) => MaterialApp(
        locale: Locale(languageCode),
        theme: AppTheme.light.copyWith(platform: TargetPlatform.android),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                disableAnimations: true, textScaler: TextScaler.linear(scale)),
            child: child!),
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
            themeController: theme,
            apiClient: _Api(),
            profileDraftStore: _Drafts(),
            onOpenTemplates: () {},
            onDeleteAccount: () => deletions++,
            onSignOut: () {},
            launchSubscriptionManagement: (uri) async {
              launched.add(uri);
              return true;
            },
          ),
        ),
      );

  void dispose() {
    language.dispose();
    theme.dispose();
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(target, 260,
        scrollable: find.byType(Scrollable).last);
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// The open sheet uses the shared look: app surface and a drag handle.
void _expectStandardSheet(WidgetTester tester) {
  final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
  expect(sheet.showDragHandle, isTrue);
  expect(sheet.backgroundColor, AppTheme.glass);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppTheme.applyThemeMode(ThemeMode.light);
    PostDeeAuthSessionStore.instance.signIn(_owner);
  });
  tearDown(() {
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.light);
  });

  for (final language in const ['th', 'en']) {
    final isThai = language == 'th';
    final manage = isThai ? 'จัดการแพ็กเกจที่สมัคร' : 'Manage subscription';
    final title =
        isThai ? 'เลือกร้านค้าแอปที่สมัคร' : 'Choose your app store';
    final close = isThai ? 'ปิด' : 'Close';

    testWidgets('$language subscription store sheet uses the standard sheet',
        (tester) async {
      final f = _Fixture(language);
      addTearDown(f.dispose);
      await tester.pumpWidget(f.app(language));
      await tester.pumpAndSettle();
      await _tap(tester, find.text(manage).first);

      _expectStandardSheet(tester);
      expect(find.widgetWithText(PostDeeSheetHeader, title), findsOneWidget);
      expect(_key('manage-subscription-google-play'), findsOneWidget);
      expect(_key('manage-subscription-app-store'), findsOneWidget);
      expect(find.text(isThai ? 'กลับไป' : 'Back'), findsNothing);

      await _tap(tester, find.byTooltip(close));
      expect(find.text(title), findsNothing);
      expect(f.launched, isEmpty);

      await _tap(tester, find.text(manage).first);
      await _tap(tester, _key('manage-subscription-google-play'));
      expect(f.launched,
          [Uri.parse('https://play.google.com/store/account/subscriptions')]);
      expect(f.deletions, 0);
    });

    testWidgets(
        '$language subscription store sheet fits 320dp at text scale 2',
        (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final f = _Fixture(language);
      addTearDown(f.dispose);
      await tester.pumpWidget(f.app(language, scale: 2));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text(manage), 260,
          scrollable: find.byType(Scrollable).last);
      await _tap(tester, find.text(manage).first);

      expect(tester.takeException(), isNull);
      expect(find.widgetWithText(PostDeeSheetHeader, title), findsOneWidget);
      expect(find.byTooltip(close).hitTestable(), findsOneWidget);
      await _tap(tester, _key('manage-subscription-app-store'));
      expect(f.launched,
          [Uri.parse('https://apps.apple.com/account/subscriptions')]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('display-mode sheet uses the standard sheet and header',
      (tester) async {
    final f = _Fixture('th');
    addTearDown(f.dispose);
    await tester.pumpWidget(f.app('th'));
    await tester.pumpAndSettle();
    await _tap(tester, _key('profile-theme-row'));

    _expectStandardSheet(tester);
    expect(_key('profile-setting-sheet'), findsOneWidget);
    expect(find.byType(PostDeeSheetHeader), findsOneWidget);
    await _tap(tester, find.byTooltip('ปิด'));
    expect(_key('profile-setting-sheet'), findsNothing);
    expect(f.theme.themeMode, ThemeMode.light);

    await _tap(tester, _key('profile-theme-row'));
    await _tap(
        tester,
        find.descendant(
            of: _key('profile-setting-sheet'),
            matching: find.widgetWithText(ListTile, 'มืด')));
    expect(_key('profile-setting-sheet'), findsNothing);
    expect(f.theme.themeMode, ThemeMode.dark);
  });

  testWidgets('delete confirmation stays a floating card and cancel keeps '
      'the account', (tester) async {
    final f = _Fixture('th');
    addTearDown(f.dispose);
    await tester.pumpWidget(f.app('th'));
    await tester.pumpAndSettle();
    await _tap(tester, find.widgetWithText(OutlinedButton, 'ลบบัญชี'));

    // Destructive confirmations share the status sheet's floating card: a
    // transparent sheet with no drag handle around its own surface.
    final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
    expect(sheet.showDragHandle, isNot(isTrue));
    expect(sheet.backgroundColor, Colors.transparent);
    expect(_key('delete-account-confirm-sheet'), findsOneWidget);
    final cancel = find.widgetWithText(OutlinedButton, 'ยกเลิก');
    await tester.scrollUntilVisible(cancel, 200,
        scrollable: find.descendant(
            of: _key('delete-account-confirm-sheet'),
            matching: find.byType(Scrollable)));
    await _tap(tester, cancel);
    expect(_key('delete-account-confirm-sheet'), findsNothing);
    expect(f.deletions, 0);
  });
}
