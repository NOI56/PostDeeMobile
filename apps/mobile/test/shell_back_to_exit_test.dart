import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shell/postdee_back_to_exit.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_publish_draft_store.dart';

/// Android Back on the main screen (tester feedback 2026-11-30): one stray
/// press must not close PostDee. Another tab goes to Home first; on Home the
/// first press shows a reminder and only a second press soon after leaves.
void main() {
  late List<String> platformCalls;

  setUp(() {
    platformCalls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      platformCalls.add(call.method);
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  bool exited() => platformCalls.contains('SystemNavigator.pop');
  final hint = find.byKey(const ValueKey('back-to-exit-hint'));

  Widget host({
    bool enabled = true,
    bool onHomeTab = true,
    VoidCallback? onGoHome,
    Locale locale = const Locale('en'),
  }) =>
      MaterialApp(
        theme: AppTheme.light,
        locale: locale,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: PostDeeBackToExitGuard(
          enabled: enabled,
          onHomeTab: onHomeTab,
          onGoHome: onGoHome,
          child: const Scaffold(body: Text('main screen')),
        ),
      );

  testWidgets('on Home the first Back shows a reminder and does not exit',
      (tester) async {
    await tester.pumpWidget(host());
    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(exited(), isFalse);
    expect(hint, findsOneWidget);
    expect(find.text('Press back again to exit'), findsOneWidget);
    expect(find.text('main screen'), findsOneWidget);
  });

  testWidgets('a second Back soon after the reminder leaves the app',
      (tester) async {
    await tester.pumpWidget(host());
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 800));
    expect(exited(), isFalse);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(exited(), isTrue);
  });

  testWidgets('a second Back after the reminder ran out only reminds again',
      (tester) async {
    await tester.pumpWidget(host());
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(PostDeeBackToExitGuard.exitWindow);
    await tester.pump(const Duration(milliseconds: 100));

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(exited(), isFalse);
    expect(hint, findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('Back on another tab goes to Home instead of leaving',
      (tester) async {
    var wentHome = 0;
    await tester.pumpWidget(host(onHomeTab: false, onGoHome: () => wentHome++));
    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(wentHome, 1);
    expect(exited(), isFalse);
    expect(hint, findsNothing);
  });

  testWidgets('a tab that steps back through its own pages is left alone',
      (tester) async {
    await tester.pumpWidget(host(onHomeTab: false));
    await tester.binding.handlePopRoute();
    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(exited(), isFalse);
    expect(hint, findsNothing);
  });

  testWidgets('switched off (iPhone, website) Back behaves as before',
      (tester) async {
    await tester.pumpWidget(host(enabled: false));
    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(exited(), isTrue);
    expect(hint, findsNothing);
  });

  for (final (code, message) in const [
    ('th', 'กดย้อนกลับอีกครั้งเพื่อออกจากแอป'),
    ('vi', 'Nhấn quay lại lần nữa để thoát ứng dụng'),
    ('tl', 'Pindutin ulit ang back para lumabas sa app'),
  ]) {
    testWidgets('the reminder reads naturally in $code', (tester) async {
      await tester.pumpWidget(host(locale: Locale(code)));
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text(message), findsOneWidget);
    });
  }

  testWidgets('the real shell: Calendar Back goes Home, then two Backs leave',
      (tester) async {
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
    final sessionStore = PostDeeAuthSessionStore.instance;
    final language = PostDeeLanguageController(initialLocale: const Locale('en'));
    sessionStore.signIn(const AuthSession(
      userId: 'firebase-user-shell',
      idToken: 'firebase-id-token',
      email: 'seller@example.com',
      displayName: 'PostDee Seller',
    ));
    addTearDown(sessionStore.clear);
    addTearDown(language.dispose);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('en'),
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: PostDeeShell(
        languageController: language,
        uploaderDraftStore:
            TestPublishDraftStore(ownerUserId: 'firebase-user-shell'),
        loadRecentPosts: () async => const [],
        loadScheduledPosts: () async => const [],
        loadSocialConnections: () async => const [],
      ),
    ));
    await tester.pumpAndSettle();
    int tab() => tester.widget<IndexedStack>(find.byType(IndexedStack)).index!;

    Future<void> openTab(String label) async {
      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey('postdee-reference-bottom-nav')),
          matching: find.bySemanticsLabel(label)));
      await tester.pumpAndSettle();
    }

    // The Store link tab handles Back itself and then goes Home; Back there
    // no longer closes the app.
    await openTab('Store link');
    expect(tab(), 1);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tab(), 0);
    expect(exited(), isFalse);
    expect(hint, findsNothing);

    await openTab('Calendar');
    expect(tab(), 3);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tab(), 0);
    expect(exited(), isFalse);
    expect(hint, findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(hint, findsOneWidget);
    expect(exited(), isFalse);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(exited(), isTrue);
    await tester.pumpAndSettle();
  });
}
