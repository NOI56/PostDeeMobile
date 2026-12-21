import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/web/web_home_page.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/auth/auth_controller.dart';
import 'package:postdee_mobile/features/calendar/calendar_screen.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/notifications/notifications_screen.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/platforms/social_platform_logo.dart';
import 'package:postdee_mobile/features/posts/posts_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_sheet.dart';
import 'package:postdee_mobile/features/shared/postdee_status_sheet.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:postdee_mobile/features/shell/postdee_web_sidebar.dart';
import 'package:postdee_mobile/features/shell/sign_in_web_bar.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/web/web_content_navigator.dart';
import 'package:postdee_mobile/features/web/web_shell_scope.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_publish_draft_store.dart';

final _sidebar = find.byKey(const ValueKey('web-sidebar'));
final _bottomNav = find.byKey(const ValueKey('postdee-reference-bottom-nav'));
final _pushedPage = find.byKey(const ValueKey('pushed-page'));
final _composer = find.byType(WebComposerScreen);

void _useWeb(bool? web) {
  PostDeeLayout.debugIsWebOverride = web;
  addTearDown(() => PostDeeLayout.debugIsWebOverride = null);
}

void _setScreen(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

// The real app's theme, so pushed pages get the website's page frame.
ThemeData get _theme => PostDeeLayout.withWebPageFrames(AppTheme.light,
    background: () => AppTheme.screenBackground);

Widget _app(Widget home, {Locale locale = const Locale('en')}) => MaterialApp(
      theme: _theme,
      locale: locale,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: home,
    );

const _basic = SubscriptionStatusResult(
  userId: 'web-frame-user',
  plan: 'BASIC',
  status: 'INACTIVE',
  remainingPostsThisMonth: 3,
  monthlyPostLimit: 3,
  canSchedule: false,
  canUseAiCaptions: false,
  canUseAnalytics: false,
);

class _EmailGateway implements EmailAuthGateway {
  final signIns = <String>[];

  @override
  Future<AuthSession> signIn(
      {required String email,
      required String password,
      required bool createAccount}) async {
    signIns.add(email);
    return const AuthSession(
      userId: 'web-frame-user',
      idToken: 'web-frame-token',
      email: 'seller@example.com',
      displayName: 'Web Seller',
    );
  }
}

Future<void> _pumpShell(
  WidgetTester tester, {
  bool signedIn = true,
  SubscriptionStatusResult subscription = _basic,
  EmailAuthGateway? emailAuthGateway,
}) async {
  SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
  final sessions = PostDeeAuthSessionStore.instance;
  final language = PostDeeLanguageController(initialLocale: const Locale('en'));
  if (signedIn) {
    sessions.signIn(const AuthSession(
      userId: 'web-frame-user',
      idToken: 'web-frame-token',
      email: 'seller@example.com',
      displayName: 'Web Seller',
    ));
  }
  addTearDown(sessions.clear);
  addTearDown(language.dispose);
  addTearDown(PostDeeNotificationCenter.instance.clear);
  await tester.pumpWidget(_app(PostDeeShell(
    languageController: language,
    uploaderDraftStore: TestPublishDraftStore(ownerUserId: 'web-frame-user'),
    loadSubscription: () async => subscription,
    pickVideo: () async => null,
    loadRecentPosts: () async => const [],
    loadScheduledPosts: () async => const [],
    loadSocialConnections: () async => const [],
    emailAuthGateway: emailAuthGateway,
  )));
  await tester.pumpAndSettle();
}

final _homeLink = find.byKey(const ValueKey('sign-in-home-link'));
final _languageMenu = find.byKey(const ValueKey('sign-in-language'));
const _oneAccountLine = 'One account works on the web and in the mobile app.';

/// The signed-out shell with the app's locale following [PostDeeShell]'s
/// language controller, as in the real app. [appLocale] puts the app in a
/// language the controller does not offer in this build.
Future<PostDeeLanguageController> _pumpSignIn(
  WidgetTester tester, {
  Locale locale = const Locale('en'),
  Locale? appLocale,
  double scale = 1,
}) async {
  SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
  final sessions = PostDeeAuthSessionStore.instance..clear();
  final language = PostDeeLanguageController(initialLocale: locale);
  final drafts = TestPublishDraftStore(ownerUserId: 'web-frame-user');
  addTearDown(sessions.clear);
  addTearDown(language.dispose);
  await tester.pumpWidget(AnimatedBuilder(
    animation: language,
    builder: (_, __) => MaterialApp(
      theme: _theme,
      locale: appLocale ?? language.locale,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: PostDeeShell(
        languageController: language,
        uploaderDraftStore: drafts,
        loadSubscription: () async => _basic,
        pickVideo: () async => null,
        loadRecentPosts: () async => const [],
        loadScheduledPosts: () async => const [],
        loadSocialConnections: () async => const [],
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return language;
}

WebShellScope _scope(WidgetTester tester) => tester
    .element(
        find.byKey(const ValueKey('web-destinations'), skipOffstage: false))
    .getInheritedWidgetOfExactType<WebShellScope>()!;

int _destinationIndex(WidgetTester tester) => tester
    .widget<IndexedStack>(
        find.byKey(const ValueKey('web-destinations'), skipOffstage: false))
    .index!;

Future<void> _pushPage(WidgetTester tester) async {
  unawaited(_scope(tester).pushPage<void>(MaterialPageRoute<void>(
    builder: (_) => const Scaffold(
      key: ValueKey('pushed-page'),
      body: Text('Pushed page'),
    ),
  )));
  await tester.pumpAndSettle();
}

/// What the browser's back button (or Android's) sends.
Future<void> _systemBack(WidgetTester tester) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMethodCodec().encodeMethodCall(const MethodCall('popRoute')),
    (_) {},
  );
  await tester.pumpAndSettle();
}

/// The dialog's own surface (a [Dialog] widget fills the window).
Finder _surfaceOf(Finder dialog) =>
    find.descendant(of: dialog, matching: find.byType(Material)).first;

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

Future<void> _openDirtyComposer(WidgetTester tester) async {
  await _tapKey(tester, 'web-nav-create');
  expect(_composer, findsOneWidget);
  final caption = find.byKey(const ValueKey('web-composer-caption'));
  await tester.ensureVisible(caption);
  await tester.pumpAndSettle();
  await tester.enterText(caption, 'Mango sticky rice');
  await tester.pumpAndSettle();
}

void main() {
  group('sidebar', () {
    testWidgets('shows five destinations and the account row', (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);

      expect(_sidebar, findsOneWidget);
      expect(_bottomNav, findsNothing);
      final rows = [
        'web-nav-home',
        'web-nav-calendar',
        'web-nav-posts',
        'web-nav-channels',
        'web-nav-store-link',
      ];
      var previousTop = 0.0;
      for (final key in rows) {
        final rect = tester.getRect(find.byKey(ValueKey(key)));
        expect(rect.height, 40, reason: key);
        expect(rect.top, greaterThan(previousTop), reason: 'order: $key');
        previousTop = rect.top;
      }
      expect(
          tester.getSize(find.byKey(const ValueKey('web-nav-create'))).height,
          44);
      // Home's own cards may use the same words, so read the sidebar's.
      expect(find.descendant(of: _sidebar, matching: find.text('All posts')),
          findsOneWidget);
      expect(find.descendant(of: _sidebar, matching: find.text('Channels')),
          findsOneWidget);

      final account = find.byKey(const ValueKey('web-nav-account'));
      expect(tester.getRect(account).top, greaterThan(previousTop));
      expect(find.descendant(of: account, matching: find.text('Web Seller')),
          findsOneWidget);
      expect(
          find.descendant(
              of: account, matching: find.text('Basic · 3 post credits left')),
          findsOneWidget);
      expect(find.descendant(of: account, matching: find.text('W')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the account row opens Account and shows it selected',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      final semantics = tester.ensureSemantics();

      await _tapKey(tester, 'web-nav-account');
      expect(_destinationIndex(tester), 5);
      expect(
          tester.getSemantics(find.byKey(const ValueKey('web-nav-account'))),
          isSemantics(
              label: 'Account',
              isButton: true,
              hasSelectedState: true,
              isSelected: true,
              hasTapAction: true));
      expect(find.byKey(const ValueKey('web-page-title')), findsWidgets);
      semantics.dispose();
    });

    testWidgets('posts and channels are destinations of their own',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      // Not read until the seller opens them.
      expect(find.byType(PostsScreen, skipOffstage: false), findsNothing);
      expect(find.byType(ConnectionsScreen, skipOffstage: false), findsNothing);

      await _tapKey(tester, 'web-nav-posts');
      expect(find.byType(PostsScreen), findsOneWidget);
      expect(_sidebar, findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('web-page-header')),
              matching: find.text('All posts')),
          findsOneWidget);

      await _tapKey(tester, 'web-nav-channels');
      expect(find.byType(ConnectionsScreen), findsOneWidget);
      expect(find.byType(PostsScreen), findsNothing);

      // Going back keeps the list's state instead of building it again.
      final posts = tester.state(find.byType(PostsScreen, skipOffstage: false));
      await _tapKey(tester, 'web-nav-posts');
      expect(tester.state(find.byType(PostsScreen)), same(posts));

      await _tapKey(tester, 'web-nav-home');
      expect(find.byType(WebHomePage), findsOneWidget);
      expect(_destinationIndex(tester), 0);
    });

    for (final (code, expected) in [
      ('th', 'Pro · เหลือ 244 เครดิตโพสต์'),
      ('en', 'Pro · 244 post credits left'),
      ('vi', 'Pro · Còn 244 lượt đăng'),
      ('tl', 'Pro · 244 post credit ang natitira'),
    ]) {
      testWidgets('the plan line reads "$expected" in $code', (tester) async {
        late String line;
        late String business;
        await tester.pumpWidget(_app(
          locale: Locale(code),
          Builder(builder: (context) {
            line = webSidebarPlanLine(
                context,
                const SubscriptionStatusResult(
                  userId: 'u',
                  plan: 'PRO',
                  status: 'ACTIVE',
                  remainingPostsThisMonth: 200,
                  availablePostUnits: 244,
                  canSchedule: true,
                  canUseAiCaptions: true,
                  canUseAnalytics: false,
                ));
            business = webSidebarPlanLine(
                context,
                const SubscriptionStatusResult(
                  userId: 'u',
                  plan: 'BUSINESS',
                  status: 'ACTIVE',
                  unlimitedPosts: true,
                  canSchedule: true,
                  canUseAiCaptions: true,
                  canUseAnalytics: false,
                ));
            return const SizedBox();
          }),
        ));
        expect(line, expected);
        expect(business, startsWith('Business · '));
        if (code != 'en') {
          expect(business, isNot(contains('Unlimited posts')));
        }
        expect(line, isNot(contains('tín dụng')));
      });
    }
  });

  group('content area', () {
    testWidgets('a pushed page opens beside the sidebar in its 760 px column',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      await _pushPage(tester);

      expect(_sidebar, findsOneWidget);
      final page = tester.getRect(_pushedPage);
      expect(page.width, 760);
      expect(page.center.dx, closeTo(248 + (1280 - 248) / 2, 1));
      // The destination is still the selected row.
      expect(_destinationIndex(tester), 0);
    });

    testWidgets('notifications open inside the content area', (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      PostDeeNotificationCenter.instance.add(PostDeeNotification(
        title: 'Posted',
        body: 'Your post is live',
        receivedAt: DateTime.now(),
      ));
      await tester.pump();
      expect(find.byKey(const ValueKey('web-header-notifications-badge')),
          findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('web-header-notifications')));
      await tester.pumpAndSettle();
      expect(find.byType(NotificationsScreen), findsOneWidget);
      expect(_sidebar, findsOneWidget);
      expect(tester.getRect(find.byType(NotificationsScreen)).left,
          greaterThanOrEqualTo(248));
    });

    testWidgets('the create-post page fills the content area', (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      await _tapKey(tester, 'web-nav-create');

      expect(_sidebar, findsOneWidget);
      final page = tester.getRect(_composer);
      expect(page.left, 248);
      expect(page.width, 1280 - 248);
    });

    testWidgets('back pops the content area before anything else',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      await _tapKey(tester, 'web-nav-calendar');
      await _pushPage(tester);

      await _systemBack(tester);
      expect(_pushedPage, findsNothing);
      expect(_sidebar, findsOneWidget);
      expect(_destinationIndex(tester), 3);
      expect(find.byType(CalendarScreen), findsOneWidget);

      // Nothing left to pop: the shell stays as it is.
      await _systemBack(tester);
      expect(_sidebar, findsOneWidget);
      expect(_destinationIndex(tester), 3);
    });

    testWidgets('back asks the create-post page before it closes',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      await _openDirtyComposer(tester);

      await _systemBack(tester);
      expect(find.text('Leave this page?'), findsOneWidget);
      // The confirmation is a centred dialog over the whole window.
      expect(find.byKey(const ValueKey('postdee-web-confirm-dialog')),
          findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(_composer, findsOneWidget);

      await _systemBack(tester);
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(_composer, findsNothing);
      expect(_destinationIndex(tester), 0);
    });

    testWidgets('a sidebar row closes pushed pages first', (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      await _pushPage(tester);
      await _pushPage(tester);

      await _tapKey(tester, 'web-nav-calendar');
      expect(_pushedPage, findsNothing);
      expect(find.byType(CalendarScreen), findsOneWidget);
      expect(_destinationIndex(tester), 3);
      expect(_scope(tester).destination, WebDestination.calendar);
    });

    testWidgets('a sidebar row asks the create-post page and then switches',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      await _openDirtyComposer(tester);

      await _tapKey(tester, 'web-nav-calendar');
      expect(find.text('Leave this page?'), findsOneWidget);
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(_composer, findsNothing);
      expect(find.byType(CalendarScreen), findsOneWidget);
      expect(_destinationIndex(tester), 3);
    });

    testWidgets('staying on the create-post page cancels the switch',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      await _openDirtyComposer(tester);

      await _tapKey(tester, 'web-nav-calendar');
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(_composer, findsOneWidget);
      expect(_destinationIndex(tester), 0);

      // Closing later from the page itself lands where the seller was.
      await _tapKey(tester, 'web-composer-close');
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(_composer, findsNothing);
      expect(_destinationIndex(tester), 0);
    });

    testWidgets('the create button brings an open create-post page forward',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      await _openDirtyComposer(tester);
      final composer = tester.state(_composer);

      await _tapKey(tester, 'web-nav-create');
      expect(find.text('Leave this page?'), findsNothing);
      expect(tester.state(_composer), same(composer));
    });

    testWidgets('pushed pages survive a resize across the wide layout',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      await _pushPage(tester);

      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(_sidebar, findsNothing);
      expect(_pushedPage, findsOneWidget);

      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();
      expect(_sidebar, findsOneWidget);
      expect(_pushedPage, findsOneWidget);
      await _systemBack(tester);
      expect(_pushedPage, findsNothing);
      expect(find.byType(WebHomePage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a narrow window keeps the bottom nav and full-width pages',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(390, 844));
      await _pumpShell(tester);
      expect(_bottomNav, findsOneWidget);
      expect(_sidebar, findsNothing);
      expect(find.byType(PostDeeWebContentNavigator), findsOneWidget);

      final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
      home.onOpenConnections!();
      await tester.pumpAndSettle();
      expect(find.byType(ConnectionsScreen), findsOneWidget);
      expect(tester.getSize(find.byType(ConnectionsScreen)).width, 390);
      await _systemBack(tester);
      expect(find.byType(ConnectionsScreen), findsNothing);
      expect(_bottomNav, findsOneWidget);
    });
  });

  group('sheets', () {
    Future<void> openWith(
        WidgetTester tester, Future<void> Function(BuildContext) open) async {
      await tester.pumpWidget(_app(Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              key: const ValueKey('open'),
              onPressed: () => unawaited(open(context)),
              child: const Text('Open'),
            ),
          ),
        ),
      )));
      await tester.tap(find.byKey(const ValueKey('open')));
      await tester.pumpAndSettle();
    }

    Future<void> openSheet(BuildContext context) => showPostDeeSheet<void>(
          context: context,
          builder: (_) => const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PostDeeSheetHeader(
                  title: 'Sheet title', closeKey: ValueKey('sheet-close')),
              SizedBox(height: 120, child: Text('Sheet body')),
            ],
          ),
        );

    Future<void> openStatus(BuildContext context) => showPostDeeStatusSheet(
          context,
          data: PostDeeStatusSheetData(
            icon: Icons.info_outline,
            iconColor: AppTheme.accentCyanInk,
            iconTint: AppTheme.mint,
            title: 'Status title',
            body: 'Status body',
            primaryLabel: 'OK',
          ),
        );

    testWidgets('a sheet is a centred dialog on the wide website',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await openWith(tester, openSheet);

      final dialog = find.byKey(const ValueKey('postdee-web-sheet-dialog'));
      expect(dialog, findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.getSize(_surfaceOf(dialog)).width, 560);
      expect(tester.getCenter(_surfaceOf(dialog)).dx, 640);
      expect(find.text('Sheet title'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('sheet-close')));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
    });

    for (final (name, size, web) in [
      ('a phone-sized narrow web window', const Size(390, 844), true),
      ('a wide tablet', const Size(1280, 800), false),
    ]) {
      testWidgets('a sheet stays a bottom sheet on $name', (tester) async {
        _useWeb(web);
        _setScreen(tester, size);
        await openWith(tester, openSheet);
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(find.byKey(const ValueKey('postdee-web-sheet-dialog')),
            findsNothing);
      });

      testWidgets('a status card stays a bottom sheet on $name',
          (tester) async {
        _useWeb(web);
        _setScreen(tester, size);
        await openWith(tester, openStatus);
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(find.byKey(const ValueKey('postdee-web-confirm-dialog')),
            findsNothing);
      });
    }

    testWidgets('a status card is a centred dialog on the wide website',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await openWith(tester, openStatus);
      final dialog = find.byKey(const ValueKey('postdee-web-confirm-dialog'));
      expect(dialog, findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.getSize(_surfaceOf(dialog)).width, lessThanOrEqualTo(480));
      expect(tester.getCenter(_surfaceOf(dialog)).dx, 640);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
    });

    testWidgets('a sheet from a page beside the sidebar covers the window',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      unawaited(openSheet(
          tester.element(find.byKey(const ValueKey('web-destinations')))));
      await tester.pumpAndSettle();
      final dialog = find.byKey(const ValueKey('postdee-web-sheet-dialog'));
      expect(dialog, findsOneWidget);
      expect(tester.getCenter(_surfaceOf(dialog)).dx, 640);
    });
  });

  group('sign-in', () {
    testWidgets('the wide website splits sign-in and still signs in',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      final gateway = _EmailGateway();
      await _pumpShell(tester, signedIn: false, emailAuthGateway: gateway);

      expect(find.byKey(const ValueKey('web-sign-in-split')), findsOneWidget);
      expect(find.byKey(const ValueKey('web-pre-shell-frame')), findsNothing);
      final panel =
          tester.getRect(find.byKey(const ValueKey('web-sign-in-panel')));
      expect(panel.left, 0);
      expect(panel.width, 640);
      expect(find.text('Post once. Sell everywhere.'), findsOneWidget);
      // Threads joined the website's logos on 2026-12-04.
      expect(find.byType(SocialPlatformLogo), findsNWidgets(5));
      for (final benefit in [
        'Use the same account as the mobile app',
        'Your channels and posts are all here',
        'Upload clips straight from your computer',
      ]) {
        expect(find.text(benefit), findsOneWidget, reason: benefit);
      }
      expect(find.text('Sign in or sign up for free'), findsOneWidget);
      expect(find.text('Sign in to PostDee'), findsNothing);
      final email =
          tester.getRect(find.byKey(const ValueKey('login-email-sign-in')));
      expect(email.left, greaterThanOrEqualTo(640));
      expect(email.width, lessThanOrEqualTo(400));
      expect(email.center.dx, closeTo(960, 1));

      await _tapKey(tester, 'login-email-sign-in');
      final form = find.byKey(const ValueKey('email-sign-in-form'));
      final fields =
          find.descendant(of: form, matching: find.byType(TextField));
      await tester.enterText(fields.first, 'seller@example.com');
      await tester.enterText(fields.last, 'secret123');
      await tester
          .tap(find.descendant(of: form, matching: find.byType(FilledButton)));
      await tester.pumpAndSettle();

      expect(gateway.signIns, ['seller@example.com']);
      expect(_sidebar, findsOneWidget);
      expect(find.byType(WebHomePage), findsOneWidget);
    });

    testWidgets('the wide website has the home link and language menu',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1440, 900));
      await _pumpSignIn(tester);

      expect(find.text('Sign in or sign up for free'), findsOneWidget);
      // The panel already says one account works on both.
      expect(find.text(_oneAccountLine), findsNothing);
      final home = tester.getRect(_homeLink);
      final language = tester.getRect(_languageMenu);
      expect(home.left, greaterThanOrEqualTo(720));
      expect(language.right, closeTo(1440 - 48, 1));
      expect(home.right, lessThanOrEqualTo(language.left));
      expect(home.height, greaterThanOrEqualTo(48));
      expect(language.height, greaterThanOrEqualTo(48));
      // The wordmark stays where it was and shares the bar's centre line.
      final wordmark =
          tester.getRect(find.byKey(const ValueKey('web-sign-in-wordmark')));
      expect(wordmark.top, 48);
      expect(wordmark.left, 48);
      expect(wordmark.center.dy, closeTo(language.center.dy, 1));
      expect(tester.getSize(find.byType(SignInWebWordmark)).height,
          greaterThanOrEqualTo(48));
      // The form is still centred under the bar.
      final email =
          tester.getRect(find.byKey(const ValueKey('login-email-sign-in')));
      expect(email.center.dx, closeTo(1080, 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the language menu switches the page and keeps the shell',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1440, 900));
      final language = await _pumpSignIn(tester, locale: const Locale('th'));
      final shell = tester.state(find.byType(PostDeeShell));
      expect(find.text('เข้าสู่ระบบหรือสมัครใช้ฟรี'), findsOneWidget);
      expect(find.text('กลับหน้าแรก'), findsOneWidget);
      expect(find.byTooltip('เปลี่ยนภาษา'), findsOneWidget);

      await _tapKey(tester, 'sign-in-language');
      await tester.tap(find.text('English').last);
      await tester.pumpAndSettle();

      expect(language.locale, const Locale('en'));
      expect(find.text('Sign in or sign up for free'), findsOneWidget);
      expect(find.text('Back to home page'), findsOneWidget);
      expect(find.text('Post once. Sell everywhere.'), findsOneWidget);
      expect(tester.state(find.byType(PostDeeShell)), same(shell));
      expect(PostDeeAuthSessionStore.instance.session.isSignedIn, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the home link and the wordmark open the front page',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1440, 900));
      final opened = <Uri>[];
      SignInWebFrontPage.debugOpenOverride = (uri) async {
        opened.add(uri);
        return true;
      };
      addTearDown(() => SignInWebFrontPage.debugOpenOverride = null);
      final semantics = tester.ensureSemantics();
      await _pumpSignIn(tester);

      await tester.tap(_homeLink);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('web-sign-in-wordmark')));
      await tester.pumpAndSettle();

      expect(opened, hasLength(2));
      for (final uri in opened) {
        expect(uri.path, '/');
        expect(uri.query, isEmpty);
      }
      expect(
          tester.getSemantics(find.byType(SignInWebWordmark)),
          isSemantics(
              label: 'Back to home page', isLink: true, hasTapAction: true));
      expect(find.byTooltip('Back to home page'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the narrow website shows the bar and the one-account line',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(390, 844));
      await _pumpSignIn(tester);

      expect(find.byKey(const ValueKey('web-pre-shell-frame')), findsOneWidget);
      expect(find.byKey(const ValueKey('web-sign-in-split')), findsNothing);
      expect(_homeLink, findsOneWidget);
      expect(_languageMenu, findsOneWidget);
      expect(find.text(_oneAccountLine), findsOneWidget);
      expect(find.text('Sign in or sign up for free'), findsNothing);
      // The bar is pinned to the top of the page, on the right: its 8 dp
      // inner padding puts the chevron on the form's 28 dp edge.
      final bar = tester.getRect(find.byKey(const ValueKey('sign-in-web-bar')));
      final menu = tester.getRect(_languageMenu);
      expect(bar.top, lessThan(80));
      expect(menu.right, closeTo(390 - 20, 1));
      // The brand column is its own scroll view below the bar: at this
      // height it fills the space, so only its 32 dp top padding separates
      // them (the bar used to sit 8 dp above the mark inside the column).
      final mark =
          tester.getRect(find.byKey(const ValueKey('login-brand-mark-box')));
      expect(mark.top - bar.bottom, greaterThanOrEqualTo(32));
      expect(find.ancestor(of: _homeLink, matching: find.byType(Scrollable)),
          findsNothing);

      // In a taller window the bar stays at the top while the column is
      // centred in the space below, well clear of it. (1200 dp since
      // 2026-12-22: the column gained the line on what the website does.)
      _setScreen(tester, const Size(600, 1200));
      await tester.pumpAndSettle();
      final tallBar =
          tester.getRect(find.byKey(const ValueKey('sign-in-web-bar')));
      final tallMark =
          tester.getRect(find.byKey(const ValueKey('login-brand-mark-box')));
      expect(tallBar.top, lessThan(80));
      expect(tallMark.top - tallBar.bottom, greaterThan(80));
      // Centred: the same free space above the column's 32 dp top padding
      // as below its 40 dp bottom padding, after the help line.
      final tallHelp = tester.getRect(find
          .ancestor(
              of: find.byKey(const ValueKey('login-help-email')),
              matching: find.byType(Text))
          .first);
      expect(tallMark.top - 32 - tallBar.bottom,
          closeTo(1200 - 40 - tallHelp.bottom, 1));
      expect(tester.takeException(), isNull);
    });

    for (final size in const [
      Size(1024, 768),
      Size(900, 420),
      Size(375, 812),
      Size(360, 640),
    ]) {
      testWidgets('sign-in fits ${size.width.toInt()}x${size.height.toInt()} '
          'at 1.3x text in every language', (tester) async {
        _useWeb(true);
        _setScreen(tester, size);
        for (final code in const ['th', 'en', 'vi', 'tl', 'ja']) {
          await tester.pumpWidget(const SizedBox());
          // Japanese is not selectable in this build, so the app is put in
          // it directly rather than through the language controller.
          await _pumpSignIn(tester,
              locale: Locale(code == 'ja' ? 'en' : code),
              appLocale: code == 'ja' ? const Locale('ja') : null,
              scale: 1.3);
          expect(tester.takeException(), isNull, reason: code);
          expect(_homeLink, findsOneWidget, reason: code);
          expect(_languageMenu, findsOneWidget, reason: code);
          expect(tester.getSize(_homeLink).height, greaterThanOrEqualTo(48),
              reason: code);
        }
      });
    }
  });

  group('phones and tablets', () {
    testWidgets('a 1280 px screen without the web keeps the phone shell',
        (tester) async {
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);

      expect(_bottomNav, findsOneWidget);
      expect(_sidebar, findsNothing);
      expect(find.byType(WebShellScope), findsNothing);
      expect(find.byType(PostDeeWebContentNavigator), findsNothing);
      expect(find.byKey(const ValueKey('web-page-header')), findsNothing);
      expect(tester.getSize(find.byType(HomeScreen)).width, 1280);

      final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
      unawaited(home.onCreatePost!());
      await tester.pumpAndSettle();
      expect(find.byType(UploaderScreen), findsOneWidget);
      expect(find.byType(WebComposerScreen), findsNothing);
    });

    testWidgets('the phone sign-in keeps its own layout', (tester) async {
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester, signedIn: false);
      expect(find.byKey(const ValueKey('web-sign-in-split')), findsNothing);
      expect(find.byKey(const ValueKey('login-brand-mark')), findsOneWidget);
    });

    testWidgets('the phone sign-in has no website bar', (tester) async {
      _useWeb(false);
      _setScreen(tester, const Size(390, 844));
      await _pumpSignIn(tester);
      expect(_homeLink, findsNothing);
      expect(_languageMenu, findsNothing);
      expect(find.byType(SignInWebBar), findsNothing);
      expect(find.text(_oneAccountLine), findsOneWidget);
      expect(find.byKey(const ValueKey('web-pre-shell-frame')), findsNothing);
    });
  });

  group('copy', () {
    test('new website lines exist in every interface language', () {
      const lines = [
        ('ใช้บัญชีเดียวกับแอปมือถือ', 'Use the same account as the mobile app'),
        (
          'ช่องทางและโพสต์ที่เคยทำตามมาครบ',
          'Your channels and posts are all here'
        ),
        ('อัปโหลดคลิปจากคอมได้เลย', 'Upload clips straight from your computer'),
      ];
      for (final (thai, english) in lines) {
        expect(postDeeTextForLocale('th', thai, english), thai);
        expect(postDeeTextForLocale('en', thai, english), english);
        for (final code in ['vi', 'tl']) {
          final translated = postDeeTextForLocale(code, thai, english);
          expect(translated, isNot(english), reason: '$code: $english');
          expect(translated, isNotEmpty);
        }
      }
    });

    test('the sign-in lines of 2026-12-03 exist in every language', () {
      const lines = [
        (
          'ยังไม่มีบัญชี? ใช้ปุ่มด้านบนได้เลย เริ่มใช้ฟรี',
          'New to PostDee? Use the buttons above. It is free to start.'
        ),
        (
          'บัญชีเดียวใช้ได้ทั้งบนเว็บและแอปมือถือ',
          'One account works on the web and in the mobile app.'
        ),
        ('เข้าสู่ระบบหรือสมัครใช้ฟรี', 'Sign in or sign up for free'),
        ('กลับหน้าแรก', 'Back to home page'),
      ];
      for (final (thai, english) in lines) {
        expect(postDeeTextForLocale('th', thai, english), thai);
        expect(postDeeTextForLocale('en', thai, english), english);
        for (final code in ['vi', 'tl', 'fil', 'ja']) {
          final translated = postDeeTextForLocale(code, thai, english);
          expect(translated, isNot(english), reason: '$code: $english');
          expect(translated, isNotEmpty);
        }
      }
      // Widget tests run without Firebase sign-in, so the gate shows its
      // setup line; the source pins the one default helper for every
      // platform instead of the old provider lists.
      final shell =
          File('lib/features/shell/postdee_shell.dart').readAsStringSync();
      expect(shell,
          contains("'New to PostDee? Use the buttons above. It is free to start.'"));
      expect(shell, isNot(contains('loginDefaultHelper')));
      expect(shell, isNot(contains('to get started.')));
      // The replaced lines are gone from every catalog.
      for (final retired in const [
        'Sign in with Google or email to get started.',
        'Sign in with Apple, Google or email to get started.',
        'Connect your account once. Sign in securely. PostDee does not store your password.',
      ]) {
        expect(postDeeUiTranslations.containsKey(retired), isFalse,
            reason: retired);
        for (final catalog in postDeeUiTranslationsByLanguage.values) {
          expect(catalog.containsKey(retired), isFalse, reason: retired);
        }
      }
    });

    test('every website frame line has a catalog entry', () {
      final call = RegExp(
          r"""postDeeText\(\s*context\s*,\s*'((?:[^'\\]|\\.)*)'\s*,\s*'((?:[^'\\]|\\.)*)'\s*\)""");
      final interpolation = RegExp(r'\$([A-Za-z][A-Za-z0-9_]*)');
      final files = [
        ...Directory('lib/features/web')
            .listSync()
            .whereType<File>()
            .where((file) => file.path.endsWith('.dart')),
        File('lib/features/shell/postdee_web_sidebar.dart'),
        File('lib/features/shell/sign_in_web_bar.dart'),
        File('lib/features/shell/sign_in_web_panel.dart'),
        File('lib/features/shell/sign_in_web_extras.dart'),
      ];
      final missing = <String>{};
      var found = 0;
      for (final file in files) {
        for (final match in call.allMatches(file.readAsStringSync())) {
          found++;
          // Interpolated values become a sample number, as on screen.
          final english = match[2]!.replaceAll(interpolation, '7');
          for (final code in ['vi', 'tl']) {
            final direct = postDeeUiTranslations.containsKey(english);
            if (!direct && translatePostDeeEnglish(code, english) == english) {
              missing.add('$code: $english');
            }
          }
        }
      }
      expect(found, greaterThan(4), reason: 'the scan found the copy');
      expect(missing, isEmpty);
    });
  });
}
