import 'dart:async';

import 'package:flutter/material.dart';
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
import 'package:postdee_mobile/features/calendar/calendar_screen.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_publish_draft_store.dart';

final _bottomNav = find.byKey(const ValueKey('postdee-reference-bottom-nav'));
final _sidebar = find.byKey(const ValueKey('web-sidebar'));
const _noticeTitle = 'Creating posts on the web is not available yet';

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

PostDeeLanguageController _languageController({bool signedIn = true}) {
  SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
  final sessions = PostDeeAuthSessionStore.instance;
  final language = PostDeeLanguageController(initialLocale: const Locale('en'));
  if (signedIn) {
    sessions.signIn(const AuthSession(
      userId: 'web-layout-user',
      idToken: 'web-layout-token',
      email: 'seller@example.com',
      displayName: 'PostDee Seller',
    ));
  }
  addTearDown(sessions.clear);
  addTearDown(language.dispose);
  return language;
}

Widget _app(Widget home, {ThemeData? theme}) => MaterialApp(
      theme: theme ?? AppTheme.light,
      locale: const Locale('en'),
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: home,
    );

Future<void> _pumpShell(WidgetTester tester, {bool signedIn = true}) async {
  await tester.pumpWidget(_app(PostDeeShell(
    languageController: _languageController(signedIn: signedIn),
    uploaderDraftStore: TestPublishDraftStore(ownerUserId: 'web-layout-user'),
    loadSubscription: () async => const SubscriptionStatusResult(
      userId: 'web-layout-user',
      plan: 'BASIC',
      status: 'INACTIVE',
      remainingPostsThisMonth: 3,
      monthlyPostLimit: 3,
      canSchedule: false,
      canUseAiCaptions: false,
      canUseAnalytics: false,
    ),
    pickVideo: () async => null,
    loadRecentPosts: () async => const [],
    loadScheduledPosts: () async => const [],
    loadSocialConnections: () async => const [],
  )));
  await tester.pumpAndSettle();
}

int _tabIndex(WidgetTester tester) =>
    tester.widget<IndexedStack>(find.byType(IndexedStack)).index!;

void main() {
  group('web predicate', () {
    test('follows the test override and needs 900 px for the wide layout', () {
      _useWeb(true);
      expect(PostDeeLayout.isWeb, isTrue);
      expect(PostDeeLayout.isWideWeb(899), isFalse);
      expect(PostDeeLayout.isWideWeb(900), isTrue);
      expect(PostDeeLayout.canCreatePosts, PostDeeLayout.webCanCreatePosts);

      PostDeeLayout.debugIsWebOverride = false;
      expect(PostDeeLayout.isWideWeb(1280), isFalse);
      expect(PostDeeLayout.canCreatePosts, isTrue);
    });

    test('is the mobile build on the test VM without an override', () {
      expect(PostDeeLayout.isWeb, isFalse);
      expect(PostDeeLayout.isWideWeb(2000), isFalse);
    });
  });

  testWidgets('the frame centres its child and narrows its MediaQuery',
      (tester) async {
    _setScreen(tester, const Size(1280, 800));
    late Size seen;
    await tester.pumpWidget(MaterialApp(
      home: PostDeeWebFrame(
        maxWidth: 760,
        child: Builder(builder: (context) {
          seen = MediaQuery.sizeOf(context);
          return const SizedBox.expand(key: ValueKey('framed'));
        }),
      ),
    ));
    final rect = tester.getRect(find.byKey(const ValueKey('framed')));
    expect(rect.width, 760);
    expect(rect.left, (1280 - 760) / 2);
    expect(rect.height, 800);
    expect(seen, const Size(760, 800));
  });

  group('shell', () {
    testWidgets('wide web shows the sidebar instead of the bottom nav',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);

      expect(_sidebar, findsOneWidget);
      expect(_bottomNav, findsNothing);
      for (final key in [
        'web-nav-create',
        'web-nav-home',
        'web-nav-calendar',
        'web-nav-store-link',
        'web-nav-account',
      ]) {
        expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
      }
      // The approved desktop sidebar (2026-11-29): 248 px, a 44 px create
      // button and 40 px rows, sized for a pointer.
      expect(tester.getSize(_sidebar).width, 248);
      expect(
          tester.getSize(find.byKey(const ValueKey('web-nav-create'))).height,
          44);
      expect(tester.getSize(find.byKey(const ValueKey('web-nav-home'))).height,
          40);
      // Home is its own browser page now, filling the content area beside
      // the sidebar instead of a phone column.
      expect(find.byType(HomeScreen), findsNothing);
      final home = tester.getRect(find.byType(WebHomePage));
      expect(home.left, 248);
      expect(home.width, 1280 - 248);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a sidebar row switches the tab and reports its selection',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      final semantics = tester.ensureSemantics();

      expect(_tabIndex(tester), 0);
      expect(
          tester.getSemantics(find.byKey(const ValueKey('web-nav-home'))),
          isSemantics(
              label: 'Home',
              isButton: true,
              hasSelectedState: true,
              isSelected: true,
              hasTapAction: true));

      await tester.tap(find.byKey(const ValueKey('web-nav-calendar')));
      await tester.pumpAndSettle();
      expect(_tabIndex(tester), 3);
      expect(find.byType(CalendarScreen), findsOneWidget);
      expect(
          tester.getSemantics(find.byKey(const ValueKey('web-nav-calendar'))),
          isSemantics(
              label: 'Calendar',
              isButton: true,
              hasSelectedState: true,
              isSelected: true,
              hasTapAction: true));

      await tester.tap(find.byKey(const ValueKey('web-nav-account')));
      await tester.pumpAndSettle();
      expect(_tabIndex(tester), 5);
      await tester.tap(find.byKey(const ValueKey('web-nav-store-link')));
      await tester.pumpAndSettle();
      expect(_tabIndex(tester), 1);
      semantics.dispose();
    });

    testWidgets('narrow web keeps the bottom nav', (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(390, 844));
      await _pumpShell(tester);
      expect(_bottomNav, findsOneWidget);
      expect(_sidebar, findsNothing);
    });

    testWidgets('a wide non-web screen (tablet) keeps the bottom nav',
        (tester) async {
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      expect(_bottomNav, findsOneWidget);
      expect(_sidebar, findsNothing);
      expect(tester.getSize(find.byType(HomeScreen)).width, 1280);
    });

    testWidgets('resizing the web window keeps the open tab', (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      await tester.tap(find.byKey(const ValueKey('web-nav-calendar')));
      await tester.pumpAndSettle();
      final calendar = tester.state(find.byType(CalendarScreen));

      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(_bottomNav, findsOneWidget);
      expect(_tabIndex(tester), 3);
      expect(tester.state(find.byType(CalendarScreen)), same(calendar));
    });

    testWidgets('navClearance collapses only inside the wide web shell',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      expect(AppTheme.navClearance(tester.element(find.byType(WebHomePage))),
          AppTheme.spaceXl);

      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(AppTheme.navClearance(tester.element(find.byType(HomeScreen))),
          AppTheme.navOverlap);
    });

    testWidgets('navClearance keeps the mobile value off the web',
        (tester) async {
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      expect(AppTheme.navClearance(tester.element(find.byType(HomeScreen))),
          AppTheme.navOverlap);
    });
  });

  group('creating posts on the web', () {
    final composer = find.byType(WebComposerScreen);

    Future<void> closeComposer(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('web-composer-close')));
      await tester.pumpAndSettle();
      expect(composer, findsNothing);
    }

    testWidgets('the sidebar create button opens the web composer',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      await tester.tap(find.byKey(const ValueKey('web-nav-create')));
      await tester.pumpAndSettle();

      expect(composer, findsOneWidget);
      expect(find.byType(UploaderScreen), findsNothing);
      expect(find.text(_noticeTitle), findsNothing);
      // The shell's own loaders feed the page's channel list.
      expect(find.byKey(const ValueKey('web-composer-connect-TIKTOK')),
          findsOneWidget);
      await closeComposer(tester);
      expect(_tabIndex(tester), 0);
    });

    testWidgets('Home create and the bottom nav create open the web composer',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(390, 844));
      await _pumpShell(tester);

      final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
      final done = home.onCreatePost!();
      await tester.pumpAndSettle();
      expect(composer, findsOneWidget);
      await closeComposer(tester);
      await done;

      await tester.tap(find.descendant(
          of: _bottomNav, matching: find.bySemanticsLabel('Create post')));
      await tester.pumpAndSettle();
      expect(composer, findsOneWidget);
      expect(find.byType(UploaderScreen), findsNothing);
      await closeComposer(tester);
    });

    testWidgets('a Calendar day opens the web composer on that day',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      await tester.tap(find.byKey(const ValueKey('web-nav-calendar')));
      await tester.pumpAndSettle();

      final calendar = tester.widget<CalendarScreen>(find.byType(CalendarScreen));
      calendar.onAddPostForDate!(DateTime.now().add(const Duration(days: 2)));
      await tester.pumpAndSettle();

      expect(composer, findsOneWidget);
      expect(
          find.byKey(const ValueKey('web-composer-calendar-date-hint')),
          findsOneWidget);
      await closeComposer(tester);
    });

    testWidgets('a post accepted on the web reloads Calendar and opens Home',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester);
      await tester.tap(find.byKey(const ValueKey('web-nav-calendar')));
      await tester.pumpAndSettle();
      final before = tester
          .widget<CalendarScreen>(find.byType(CalendarScreen))
          .refreshToken;
      await tester.tap(find.byKey(const ValueKey('web-nav-create')));
      await tester.pumpAndSettle();

      // What the page does once the server accepted a post.
      Navigator.of(tester.element(composer)).pop(true);
      await tester.pumpAndSettle();

      expect(_tabIndex(tester), 0);
      expect(
          tester
              .widget<CalendarScreen>(
                  find.byType(CalendarScreen, skipOffstage: false))
              .refreshToken,
          before + 1);
    });

    testWidgets('the mobile build still opens the composer', (tester) async {
      _setScreen(tester, const Size(390, 844));
      await _pumpShell(tester);
      final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
      // Opening the composer finishes only when it closes.
      unawaited(home.onCreatePost!());
      await tester.pumpAndSettle();
      expect(find.byType(UploaderScreen), findsOneWidget);
      expect(find.byType(WebComposerScreen), findsNothing);
      expect(find.text(_noticeTitle), findsNothing);
    });

    // The notice is the way back while PostDeeLayout.webCanCreatePosts is
    // false, so its copy stays in every language.
    test('the notice copy exists in every interface language', () {
      const thai = (
        'สร้างโพสต์บนเว็บยังไม่เปิดใช้',
        'ตอนนี้สร้างและตั้งเวลาโพสต์ได้ในแอปมือถือ ส่วนโพสต์และช่องทางของคุณดูได้จากเว็บนี้',
        'ตกลง',
      );
      const english = (
        _noticeTitle,
        'For now, create and schedule posts in the mobile app. You can view your posts and channels on this website.',
        'OK',
      );
      for (final (th, en) in [
        (thai.$1, english.$1),
        (thai.$2, english.$2),
      ]) {
        expect(postDeeTextForLocale('th', th, en), th);
        expect(postDeeTextForLocale('en', th, en), en);
        for (final code in ['vi', 'tl']) {
          final translated = postDeeTextForLocale(code, th, en);
          expect(translated, isNot(en), reason: '$code: $en');
          expect(translated, isNotEmpty);
        }
      }
      expect(postDeeTextForLocale('vi', thai.$3, english.$3), isNotEmpty);
    });
  });

  group('screens before the shell', () {
    // A wide window has the split sign-in page instead
    // (web_shell_frame_test.dart); a narrow one keeps the column.
    testWidgets('the narrow web sign-in screen sits in a 480 px column',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(800, 800));
      await _pumpShell(tester, signedIn: false);
      final frame = find.byKey(const ValueKey('web-pre-shell-frame'));
      expect(frame, findsOneWidget);
      final signIn = tester.getRect(find.byType(Scaffold).first);
      expect(signIn.width, 480);
      expect(signIn.center.dx, 400);
    });

    testWidgets('the mobile sign-in screen still fills the width',
        (tester) async {
      _setScreen(tester, const Size(1280, 800));
      await _pumpShell(tester, signedIn: false);
      expect(find.byKey(const ValueKey('web-pre-shell-frame')), findsNothing);
      expect(tester.getRect(find.byType(Scaffold).first).width, 1280);
    });
  });

  group('pushed pages', () {
    Future<Size> pushAndMeasure(WidgetTester tester, ThemeData theme) async {
      late Size pageSize;
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(MaterialApp(
        navigatorKey: navigator,
        theme: theme,
        home: const SizedBox.expand(key: ValueKey('first-page')),
      ));
      unawaited(navigator.currentState!.push(MaterialPageRoute<void>(
        builder: (context) {
          pageSize = MediaQuery.sizeOf(context);
          return const Scaffold(key: ValueKey('pushed-page'));
        },
      )));
      await tester.pumpAndSettle();
      expect(
          tester.getSize(find.byKey(const ValueKey('pushed-page'))), pageSize);
      return pageSize;
    }

    testWidgets('on the web every pushed page is framed at 760 px',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      final theme = PostDeeLayout.withWebPageFrames(AppTheme.light,
          background: () => AppTheme.screenBackground);
      for (final platform in TargetPlatform.values) {
        expect(theme.pageTransitionsTheme.builders[platform],
            isA<PostDeeWebPageTransitionsBuilder>(),
            reason: '$platform');
      }
      expect(await pushAndMeasure(tester, theme), const Size(760, 800));
      expect(
          tester.getCenter(find.byKey(const ValueKey('pushed-page'))).dx, 640);
    });

    testWidgets('the web composer route is framed at 1080 px',
        (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      late Size pageSize;
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(MaterialApp(
        navigatorKey: navigator,
        theme: PostDeeLayout.withWebPageFrames(AppTheme.light,
            background: () => AppTheme.screenBackground),
        home: const SizedBox.expand(key: ValueKey('first-page')),
      ));
      unawaited(navigator.currentState!.push(MaterialPageRoute<void>(
        settings: const RouteSettings(name: PostDeeLayout.webComposerRouteName),
        builder: (context) {
          pageSize = MediaQuery.sizeOf(context);
          return const Scaffold(key: ValueKey('composer-page'));
        },
      )));
      await tester.pumpAndSettle();
      expect(pageSize, const Size(1080, 800));
      expect(tester.getSize(find.byKey(const ValueKey('composer-page'))),
          const Size(1080, 800));
      expect(
          tester.getCenter(find.byKey(const ValueKey('composer-page'))).dx, 640);
    });

    testWidgets('the first route is not framed', (tester) async {
      _useWeb(true);
      _setScreen(tester, const Size(1280, 800));
      await tester.pumpWidget(MaterialApp(
        theme: PostDeeLayout.withWebPageFrames(AppTheme.light,
            background: () => AppTheme.screenBackground),
        home: const SizedBox.expand(key: ValueKey('first-page')),
      ));
      expect(
          tester.getSize(find.byKey(const ValueKey('first-page'))).width, 1280);
    });

    testWidgets('mobile themes are left untouched', (tester) async {
      _setScreen(tester, const Size(1280, 800));
      final light = AppTheme.light;
      final theme = PostDeeLayout.withWebPageFrames(light,
          background: () => AppTheme.screenBackground);
      expect(identical(theme, light), isTrue);
      expect(await pushAndMeasure(tester, theme), const Size(1280, 800));
    });
  });
}
