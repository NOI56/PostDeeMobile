import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/notifications/notifications_screen.dart';
import 'package:postdee_mobile/features/notifications/push_messaging_gateway.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:postdee_mobile/features/support/support_chat_screen.dart';
import 'package:postdee_mobile/features/web/web_page_header.dart';
import 'package:postdee_mobile/features/web/web_shell_scope.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/line_break_expectations.dart';
import 'support/test_publish_draft_store.dart';

// The notifications bell sits in the same place on every website
// destination page (competitor study 2026-12-22): last in the header's
// actions, with the unread dot Home shows. Pages opened from a page keep
// their breadcrumb header without it.
const _owner = 'web-header-bell-owner';

const _destinations = [
  'web-nav-home',
  'web-nav-calendar',
  'web-nav-posts',
  'web-nav-channels',
  'web-nav-store-link',
  'web-nav-account',
];

Finder _key(String value) => find.byKey(ValueKey(value));

void _setScreen(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

MaterialApp _app(Widget home) => MaterialApp(
      theme: PostDeeLayout.withWebPageFrames(AppTheme.light,
          background: () => AppTheme.screenBackground),
      locale: const Locale('en'),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    );

Future<void> _pumpShell(WidgetTester tester, Size size,
    {PushMessagingGateway? gateway}) async {
  SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
  final language = PostDeeLanguageController(initialLocale: const Locale('en'));
  addTearDown(language.dispose);
  addTearDown(PostDeeNotificationCenter.instance.clear);
  _setScreen(tester, size);
  AppTheme.applyThemeMode(ThemeMode.light);
  await tester.pumpWidget(_app(PostDeeShell(
    languageController: language,
    uploaderDraftStore: TestPublishDraftStore(ownerUserId: _owner),
    loadSubscription: () async => const SubscriptionStatusResult(
      userId: _owner,
      plan: 'BASIC',
      status: 'INACTIVE',
      monthlyPostLimit: 3,
      remainingPostsThisMonth: 3,
      canSchedule: false,
      canUseAiCaptions: false,
      canUseAnalytics: false,
    ),
    pickVideo: () async => null,
    loadRecentPosts: () async => const [],
    loadScheduledPosts: () async => const [],
    loadSocialConnections: () async => const [],
    pushMessagingGateway: gateway,
  )));
  await tester.pumpAndSettle();
}

/// The bell on screen (destinations kept alive offstage are skipped).
Finder get _bell => find.byKey(const ValueKey('web-header-notifications'));

class _CountingGateway implements PushMessagingGateway {
  var asks = 0;

  @override
  Future<void> initialize() async => asks++;

  @override
  Future<void> dispose() async {}
}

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

  for (final size in const [Size(1440, 900), Size(1280, 800), Size(1024, 768)]) {
    testWidgets(
        'every destination has one bell at the right end of its header at '
        '${size.width.toInt()} px', (tester) async {
      await _pumpShell(tester, size);
      for (final destination in _destinations) {
        await tester.tap(_key(destination));
        await tester.pumpAndSettle();
        expect(_bell, findsOneWidget, reason: destination);
        // Last in the header: nothing tappable to its right, and it ends
        // where the header's side padding starts.
        final bell = tester.getRect(_bell);
        expect(bell.right,
            closeTo(size.width - PostDeeWebMetrics.pageSidePadding, 1),
            reason: destination);
        expect(bell.top, lessThan(PostDeeWebMetrics.headerHeight),
            reason: destination);
        expect(tester.takeException(), isNull, reason: destination);
      }
    });
  }

  testWidgets('the bell shows the unread dot and opens the notifications',
      (tester) async {
    await _pumpShell(tester, const Size(1440, 900));
    await tester.tap(_key('web-nav-channels'));
    await tester.pumpAndSettle();
    expect(_key('web-header-notifications-badge'), findsNothing);

    PostDeeNotificationCenter.instance.add(PostDeeNotification(
      title: 'Posted',
      body: 'Your post is live',
      receivedAt: DateTime(2026, 12, 22, 9),
    ));
    await tester.pumpAndSettle();
    expect(_key('web-header-notifications-badge'), findsOneWidget);

    await tester.tap(_bell);
    await tester.pumpAndSettle();
    expect(find.text('Your post is live'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  // Whole-code check 2026-12-23, item 13: the website cannot deliver a push
  // notification, so it never asks for the browser's permission.
  testWidgets('the website bell opens the list without asking to notify',
      (tester) async {
    final gateway = _CountingGateway();
    await _pumpShell(tester, const Size(1440, 900), gateway: gateway);
    await tester.tap(_bell.first);
    await tester.pumpAndSettle();

    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(gateway.asks, 0);
    expect(find.textContaining('this phone received'), findsNothing);
    expect(find.textContaining('will appear here'), findsNothing);
    expect(
        findDisplayText('The website does not send notifications. '
            'See post results in All posts.'),
        findsOneWidget);
    expect(_key('notifications-open-posts'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a support message on the website does not ask either',
      (tester) async {
    final gateway = _CountingGateway();
    await _pumpShell(tester, const Size(1440, 900), gateway: gateway);
    WebShellScope.of(tester.element(_bell.first)).openSupportChat();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester
        .widget<SupportChatScreen>(find.byType(SupportChatScreen))
        .requestReplyNotifications!();
    expect(gateway.asks, 0);
    expect(find.textContaining('notifies you'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a page with breadcrumbs or outside the shell has no bell',
      (tester) async {
    _setScreen(tester, const Size(1440, 900));
    await tester.pumpWidget(_app(Scaffold(
      body: Column(children: [
        PostDeeWebPageHeader(
          title: 'Plans',
          breadcrumbs: [WebBreadcrumb('Account', onPressed: () {})],
        ),
        const PostDeeWebPageHeader(title: 'Channels'),
      ]),
    )));
    await tester.pumpAndSettle();
    expect(_bell, findsNothing);
    expect(find.byType(PostDeeWebPageHeader), findsNWidgets(2));
  });
}
