import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/core/theme/theme_controller.dart';
import 'package:postdee_mobile/features/profile/postdee_store_listing.dart';
import 'package:postdee_mobile/features/profile/profile_draft_store.dart';
import 'package:postdee_mobile/features/profile/profile_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Account offers "Rate PostDee" on Android phones (tester feedback
/// 2026-11-30). It opens PostDee's Google Play page, where the seller rates.
class _Api extends PostDeeApiClient {
  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async =>
      const [];

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      const SubscriptionStatusResult(
          userId: 'rate-owner',
          plan: 'BASIC',
          status: 'INACTIVE',
          canSchedule: false,
          canUseAiCaptions: false,
          canUseAnalytics: false);
}

class _Drafts implements ProfileDraftStore {
  @override
  Future<ProfileDraft?> load() async => null;
  @override
  Future<void> save(ProfileDraft draft) async {}
  @override
  Future<void> clear() async {}
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => PostDeeLayout.debugIsWebOverride = null);

  final row = find.byKey(const ValueKey('profile-rate-app-row'));

  Future<void> pumpAccount(
    WidgetTester tester, {
    String languageCode = 'en',
    TargetPlatform platform = TargetPlatform.android,
    bool dark = false,
    Future<bool> Function(Uri)? launch,
  }) async {
    final language =
        PostDeeLanguageController(initialLocale: Locale(languageCode));
    final theme = PostDeeThemeController();
    addTearDown(language.dispose);
    addTearDown(theme.dispose);
    await tester.pumpWidget(MaterialApp(
      locale: Locale(languageCode),
      theme: (dark ? AppTheme.dark : AppTheme.light).copyWith(platform: platform),
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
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
          onDeleteAccount: () {},
          launchStoreListing: launch,
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  // The row sits low on Account, so the lazy list builds it only once the
  // page scrolls to it.
  Future<void> reveal(WidgetTester tester) async {
    await tester.scrollUntilVisible(row, 300,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
  }

  // Scrolls to the last settings row (Terms of service, right below where
  // Rate would be), so a missing row is really missing, not just unbuilt.
  Future<void> revealSettingsEnd(WidgetTester tester) async {
    final terms = find.text('Terms of service');
    await tester.scrollUntilVisible(terms, 300,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(find.text('Help'), findsOneWidget);
  }

  Future<void> tapRow(WidgetTester tester) async {
    await reveal(tester);
    await tester.tap(row);
    await tester.pumpAndSettle();
  }

  testWidgets('Rate PostDee opens the Google Play page of the store app',
      (tester) async {
    final opened = <Uri>[];
    await pumpAccount(tester, launch: (uri) async {
      opened.add(uri);
      return true;
    });
    await reveal(tester);
    expect(find.descendant(of: row, matching: find.text('Rate PostDee')),
        findsOneWidget);

    await tapRow(tester);
    expect(opened, [postDeePlayStoreListing]);
    expect(postDeePlayStoreListing.toString(),
        'https://play.google.com/store/apps/details?id=com.postdee.postdee_mobile');
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a page that cannot open says so instead of doing nothing',
      (tester) async {
    await pumpAccount(tester, launch: (uri) async => false);
    await tapRow(tester);
    expect(find.text('Could not open Google Play. Please try again.'),
        findsOneWidget);
  });

  testWidgets('a launcher error is caught and explained', (tester) async {
    await pumpAccount(tester, launch: (uri) async => throw StateError('no'));
    await tapRow(tester);
    expect(find.text('Could not open Google Play. Please try again.'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('iPhone has no Rate row until the App Store page exists',
      (tester) async {
    await pumpAccount(tester, platform: TargetPlatform.iOS);
    await revealSettingsEnd(tester);
    expect(row, findsNothing);
  });

  testWidgets('the website has no Rate row', (tester) async {
    PostDeeLayout.debugIsWebOverride = true;
    await pumpAccount(tester);
    await revealSettingsEnd(tester);
    expect(row, findsNothing);
  });

  for (final (code, label, failure) in const [
    ('th', 'ให้คะแนน PostDee', 'เปิด Google Play ไม่ได้ กรุณาลองอีกครั้ง'),
    ('vi', 'Đánh giá PostDee',
        'Không mở được Google Play. Vui lòng thử lại.'),
    ('tl', 'I-rate ang PostDee',
        'Hindi mabuksan ang Google Play. Pakisubukan ulit.'),
  ]) {
    testWidgets('the Rate row and its error read naturally in $code',
        (tester) async {
      await pumpAccount(tester,
          languageCode: code, dark: code == 'vi', launch: (uri) async => false);
      await reveal(tester);
      expect(find.descendant(of: row, matching: find.text(label)),
          findsOneWidget);
      await tapRow(tester);
      expect(find.text(failure), findsOneWidget);
    });
  }
}
