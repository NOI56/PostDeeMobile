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
import 'package:postdee_mobile/features/calendar/calendar_screen.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';
import 'package:postdee_mobile/features/posts/post_again_request.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/web/web_shell_scope.dart';

/// What a page did through its [WebShellScope], for assertions.
class WebScopeLog {
  final opened = <WebDestination>[];
  final openedPosts = <String>[];
  var composerOpens = 0;
  var notificationOpens = 0;
}

const webTestOwner = 'web-page-owner';

/// Signs a test account in, the web build on, and the window at [size].
void useWebWindow(WidgetTester tester, Size size) {
  PostDeeLayout.debugIsWebOverride = true;
  addTearDown(() => PostDeeLayout.debugIsWebOverride = null);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  PostDeeAuthSessionStore.instance.signIn(const AuthSession(
    userId: webTestOwner,
    idToken: 'web-page-token',
    displayName: 'Web Seller',
  ));
  addTearDown(PostDeeAuthSessionStore.instance.clear);
  addTearDown(PostDeeNotificationCenter.instance.clear);
}

/// [page] as the shell shows it: beside a 248 px sidebar, under a scope with
/// the given loaders. A rebuild with another [destination] is how a test
/// switches pages.
Widget webScopeApp(
  Widget page, {
  required WebScopeLog log,
  WebDestination destination = WebDestination.home,
  bool wide = true,
  Locale locale = const Locale('en'),
  int calendarRefreshToken = 0,
  HomeRecentPostsLoader? loadRecentPosts,
  CalendarPostsLoader? loadCalendarPosts,
  UploaderConnectionsLoader? loadSocialConnections,
  Future<bool> Function(PostSummaryResult post)? openPostDetail,
  PostDeeLanguageController? languageController,
}) {
  final language =
      languageController ?? PostDeeLanguageController(initialLocale: locale);
  final scoped = WebShellScope(
    destination: destination,
    wide: wide,
    ownerUserId: webTestOwner,
    displayName: 'Web Seller',
    email: null,
    subscription: null,
    calendarRefreshToken: calendarRefreshToken,
    linkSessionGeneration: 0,
    composerOpen: false,
    connectionsOpen: false,
    isDeletingAccount: false,
    languageController: language,
    themeController: PostDeeThemeController(),
    loadSubscription: null,
    loadRecentPosts: loadRecentPosts,
    loadHomeDrafts: () async => const [],
    loadHomeClipGroups: () async => const [],
    loadHomeScheduledPosts: () async => const [],
    loadScheduledPosts: () async => const [],
    loadCalendarPosts: loadCalendarPosts,
    loadSocialConnections: loadSocialConnections,
    phoneScreenKey: (destination) => ValueKey(('phone', destination)),
    open: log.opened.add,
    openComposer: (
        {date, accountSet, caption, platformApiValues = const {},
        platformSettings}) async {
      log.composerOpens++;
    },
    resumeDraft: (_) async {},
    postAgain: (PostAgainRequest _) async {},
    openPostDetail: (post) async {
      log.openedPosts.add(post.id);
      return openPostDetail == null ? false : openPostDetail(post);
    },
    openPostDetailById: (_) async {},
    openNotifications: () => log.notificationOpens++,
    openConnections: () {},
    openSupportChat: () {},
    openTemplates: () {},
    pushPage: <T extends Object?>(Route<T> route) async => null,
    refreshSubscription: () async {},
    deleteAccount: () {},
    signOut: () async {},
    sendEmailVerification: null,
    refreshEmailVerification: null,
    runNativePhoneAuthOperation: (
            {required sessionBinding, required operation}) =>
        operation(),
    child: page,
  );
  return MaterialApp(
    theme: AppTheme.light,
    locale: locale,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: PostDeeLocalizations.supportedLocales,
    // Sending pills and skeletons loop otherwise; reduced motion shows the
    // settled look, so pumpAndSettle can finish.
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: child!,
    ),
    home: Scaffold(
      body: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(width: PostDeeWebMetrics.sidebarWidth),
                Expanded(child: scoped),
              ],
            )
          : scoped,
    ),
  );
}
