import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/calendar/calendar_screen.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';
import 'package:postdee_mobile/features/posts/post_change_window.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/posts/posts_screen.dart';
import 'package:postdee_mobile/features/shared/post_schedule_policy.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:postdee_mobile/features/web/web_calendar_page.dart';
import 'package:postdee_mobile/features/web/web_home_page.dart';
import 'package:postdee_mobile/features/web/web_post_panel_route.dart';
import 'package:postdee_mobile/features/web/web_shell_scope.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/line_break_expectations.dart';
import 'support/test_publish_draft_store.dart';

// Tuesday 10 Nov 2026; the post waits for Thursday the 12th.
final _now = DateTime(2026, 11, 10, 9);
const _owner = 'web-panel-user';
const _sidebar = 248.0;

final _panel = find.byKey(const ValueKey('web-post-panel'));
final _panelClose = find.byKey(const ValueKey('post-detail-panel-close'));

CalendarPostResult _post(
        {String id = 'p1',
        String status = 'QUEUED',
        DateTime? scheduledAt,
        PostChangeRules? changeRules}) =>
    CalendarPostResult(
      id: id,
      caption: 'Caption $id',
      userId: _owner,
      videoS3Key: 'uploads/$id.mp4',
      platforms: const ['TIKTOK'],
      status: status,
      createdAt: DateTime(2026, 11, 9, 9),
      scheduledAt: scheduledAt ?? DateTime(2026, 11, 12, 10),
      changeRules: changeRules,
    );

/// The panel's details read and post through this.
class _Api extends PostDeeApiClient {
  PostSummaryResult post = _post();
  final publishedNow = <String>[];
  final rescheduled = <(String, DateTime)>[];
  String plan = 'STARTER';
  Object? rescheduleError;

  /// Holds the save open, as a slow connection does.
  Completer<void>? rescheduleGate;

  /// The change is saved, but its answer never arrives.
  bool loseAnswer = false;

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      SubscriptionStatusResult(
        userId: _owner,
        plan: plan,
        status: 'ACTIVE',
        canSchedule: plan != 'BASIC',
        canUseAiCaptions: true,
        canUseAnalytics: false,
      );

  @override
  Future<ScheduledPostResult> reschedulePost(
      String postId, DateTime scheduledAt) async {
    final error = rescheduleError;
    if (error != null) throw error;
    await rescheduleGate?.future;
    rescheduled.add((postId, scheduledAt));
    post = _post(id: postId, scheduledAt: scheduledAt);
    if (loseAnswer) throw TimeoutException('lost');
    return ScheduledPostResult(
      id: postId,
      caption: post.caption,
      videoS3Key: post.videoS3Key,
      platforms: post.platforms,
      scheduledAt: scheduledAt,
      status: post.status,
      createdAt: post.createdAt,
      userId: _owner,
    );
  }

  @override
  Future<PostSummaryResult?> getPostById(String postId,
          {bool includeMedia = false}) async =>
      postId == post.id ? post : null;

  @override
  Future<void> publishPostNow(String postId) async {
    publishedNow.add(postId);
    post = _post(id: postId, status: 'PUBLISHING');
  }
}

class _Shell {
  _Shell(this.api);

  final _Api api;
  var recentReads = 0;
  var calendarReads = 0;
}

const _subscription = SubscriptionStatusResult(
  userId: _owner,
  plan: 'STARTER',
  status: 'ACTIVE',
  remainingPostsThisMonth: 30,
  monthlyPostLimit: 30,
  canSchedule: true,
  canUseAiCaptions: true,
  canUseAnalytics: false,
);

Future<_Shell> _pumpShell(
  WidgetTester tester, {
  Size window = const Size(1440, 900),
  bool web = true,
  bool reduceMotion = false,
  Locale locale = const Locale('en'),
}) async {
  PostDeeLayout.debugIsWebOverride = web;
  WebCalendarPage.debugNow = () => _now;
  final shell = _Shell(_Api());
  WebPostPanel.debugApiClient = shell.api;
  WebPostPanel.debugNow = () => _now;
  addTearDown(() {
    PostDeeLayout.debugIsWebOverride = null;
    WebCalendarPage.debugNow = null;
    WebPostPanel.debugApiClient = null;
    WebPostPanel.debugNow = null;
  });
  tester.view.physicalSize = window;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
  final sessions = PostDeeAuthSessionStore.instance;
  final language = PostDeeLanguageController(initialLocale: locale);
  sessions.signIn(const AuthSession(
    userId: _owner,
    idToken: 'web-panel-token',
    email: 'seller@example.com',
    displayName: 'Web Seller',
  ));
  addTearDown(sessions.clear);
  addTearDown(language.dispose);
  addTearDown(PostDeeNotificationCenter.instance.clear);
  await tester.pumpWidget(MaterialApp(
    theme: PostDeeLayout.withWebPageFrames(AppTheme.light,
        background: () => AppTheme.screenBackground),
    locale: locale,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: PostDeeLocalizations.supportedLocales,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: child!,
    ),
    home: PostDeeShell(
      languageController: language,
      uploaderDraftStore: TestPublishDraftStore(ownerUserId: _owner),
      loadSubscription: () async => _subscription,
      pickVideo: () async => null,
      loadRecentPosts: () async {
        shell.recentReads++;
        return [_post()];
      },
      loadScheduledPosts: () async => const [],
      loadCalendarPosts: () async {
        shell.calendarReads++;
        return [_post()];
      },
      loadSocialConnections: () async => const [],
    ),
  ));
  await tester.pumpAndSettle();
  return shell;
}

WebShellScope _scope(WidgetTester tester, Finder below) =>
    WebShellScope.of(tester.element(below.first));

Future<void> _tapKey(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _openFromHome(WidgetTester tester) =>
    _tapKey(tester, 'web-post-row-p1');

Future<void> _openFromCalendar(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('web-nav-calendar')));
  await tester.pumpAndSettle();
  await _tapKey(tester, 'web-calendar-chip-p1');
}

/// The panel is on screen at the content area's end edge, [width] wide, and
/// the page it was opened from is still drawn behind it.
void _expectPanel(WidgetTester tester,
    {required Size window, required double width, required Finder page}) {
  expect(_panel, findsOneWidget);
  final rect = tester.getRect(_panel);
  expect(rect.width, width);
  expect(rect.right, window.width);
  expect(rect.top, 0);
  expect(rect.height, window.height);
  final detail = tester.widget<PostDetailScreen>(find.byType(PostDetailScreen));
  expect(detail.embedded, isTrue);
  expect(detail.post.id, 'p1');
  // The page behind stays where it was, beside the sidebar.
  expect(page, findsOneWidget);
  expect(tester.getRect(page).left, _sidebar);
  expect(tester.takeException(), isNull);
}

Future<void> _postNowInPanel(WidgetTester tester, _Shell shell) async {
  await tester.tap(find.byKey(const ValueKey('post-detail-publish-now')));
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(
      of: find.byType(AlertDialog), matching: find.text('Post now')));
  // The sending post's motion keeps playing, so time is pumped by hand.
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  expect(shell.api.publishedNow, ['p1']);
  expect(find.byType(AlertDialog), findsNothing);
}

void main() {
  tearDown(() => PostDeeLayout.debugIsWebOverride = null);

  test('the panel is 400 px, 360 below 1100 px of content, never wider', () {
    expect(WebPostPanel.widthFor(1440 - _sidebar), 400);
    expect(WebPostPanel.widthFor(1100), 400);
    expect(WebPostPanel.widthFor(1099), 360);
    expect(WebPostPanel.widthFor(1280 - _sidebar), 360);
    expect(WebPostPanel.widthFor(1024 - _sidebar), 360);
    expect(WebPostPanel.widthFor(300), 300);
  });

  group('wide website', () {
    testWidgets('Home opens the side panel at 1440; Escape closes it',
        (tester) async {
      const window = Size(1440, 900);
      await _pumpShell(tester, window: window);

      await _openFromHome(tester);
      _expectPanel(tester,
          window: window, width: 400, page: find.byType(WebHomePage));
      expect(find.byKey(const ValueKey('post-detail-panel')), findsOneWidget);
      expect(
          ModalRoute.of(tester.element(find.byType(PostDetailScreen)))
              ?.settings
              .name,
          WebPostPanelRoute.routeName);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_panel, findsNothing);
      expect(find.byType(PostDetailScreen), findsNothing);
      expect(find.byType(WebHomePage), findsOneWidget);
    });

    testWidgets('a click beside the panel and its close button close it',
        (tester) async {
      await _pumpShell(tester);

      await _openFromHome(tester);
      expect(_panel, findsOneWidget);
      // On the scrim, over the page behind.
      await tester.tapAt(const Offset(_sidebar + 200, 450));
      await tester.pumpAndSettle();
      expect(_panel, findsNothing);

      await _openFromHome(tester);
      expect(_panel, findsOneWidget);
      await tester.tap(_panelClose);
      await tester.pumpAndSettle();
      expect(_panel, findsNothing);
    });

    testWidgets('browser back closes the panel before anything else',
        (tester) async {
      await _pumpShell(tester);

      await _openFromHome(tester);
      expect(_panel, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_panel, findsNothing);
      expect(find.byType(WebHomePage), findsOneWidget);
    });

    testWidgets('the sidebar stays usable and closes the panel',
        (tester) async {
      await _pumpShell(tester);

      await _openFromHome(tester);
      expect(_panel, findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('web-nav-calendar')));
      await tester.pumpAndSettle();
      expect(_panel, findsNothing);
      expect(find.byType(WebCalendarPage), findsOneWidget);
    });

    testWidgets('a change in the panel reloads Home once it closes',
        (tester) async {
      final shell = await _pumpShell(tester);

      // Closing without a change does not read Home again.
      await _openFromHome(tester);
      var reads = shell.recentReads;
      await tester.tap(_panelClose);
      await tester.pumpAndSettle();
      expect(shell.recentReads, reads);

      await _openFromHome(tester);
      reads = shell.recentReads;
      final token = _scope(tester, find.byType(WebHomePage))
          .calendarRefreshToken;
      await _postNowInPanel(tester, shell);
      // The panel stays open and shows the post's new state.
      expect(_panel, findsOneWidget);
      expect(find.text('Sending'), findsWidgets);

      await tester.tap(_panelClose);
      await tester.pumpAndSettle();
      expect(_panel, findsNothing);
      expect(shell.recentReads, greaterThan(reads));
      expect(
          _scope(tester, find.byType(WebHomePage)).calendarRefreshToken,
          token + 1);
    });

    testWidgets('Calendar opens the side panel at 1440 and 1280',
        (tester) async {
      for (final (window, width) in [
        (const Size(1440, 900), 400.0),
        (const Size(1280, 800), 360.0),
      ]) {
        await _pumpShell(tester, window: window);
        await _openFromCalendar(tester);
        _expectPanel(tester,
            window: window, width: width, page: find.byType(WebCalendarPage));
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(_panel, findsNothing);
        expect(find.byType(WebCalendarPage), findsOneWidget);
      }
    });

    testWidgets('Home opens the 360 px panel at 1280', (tester) async {
      const window = Size(1280, 800);
      await _pumpShell(tester, window: window);
      await _openFromHome(tester);
      _expectPanel(tester,
          window: window, width: 360, page: find.byType(WebHomePage));
    });

    testWidgets('a change in the panel reloads Calendar once it closes',
        (tester) async {
      const window = Size(1280, 800);
      final shell = await _pumpShell(tester, window: window);
      await _openFromCalendar(tester);
      final token = _scope(tester, find.byType(WebCalendarPage))
          .calendarRefreshToken;
      final reads = shell.calendarReads;

      await _postNowInPanel(tester, shell);
      expect(_panel, findsOneWidget);
      await tester.tap(_panelClose);
      await tester.pumpAndSettle();

      expect(_panel, findsNothing);
      expect(
          _scope(tester, find.byType(WebCalendarPage)).calendarRefreshToken,
          token + 1);
      expect(shell.calendarReads, greaterThan(reads));
    });

    // Whole-code check 2026-12-23, item 14: only the phone's Calendar could
    // move a scheduled post.
    group('another time', () {
      final button = find.byKey(const ValueKey('post-detail-reschedule'));
      final dialog = find.byKey(const ValueKey('postdee-web-sheet-dialog'));

      Future<void> pickDay(WidgetTester tester, String day) async {
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.byType(DatePickerDialog), findsOneWidget);
        await tester.tap(find.descendant(
            of: find.byType(DatePickerDialog), matching: find.text(day)));
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
      }

      testWidgets('moves the post and reloads Calendar', (tester) async {
        const window = Size(1440, 900);
        final shell = await _pumpShell(tester, window: window);
        await _openFromCalendar(tester);
        await pickDay(tester, '14');

        // Centred over the window, not a sheet at its bottom edge.
        expect(dialog, findsOneWidget);
        expect(find.byType(BottomSheet), findsNothing);
        final picker =
            tester.getRect(find.byKey(const ValueKey('postdee-time-picker')));
        expect(picker.center.dx, closeTo(window.width / 2, 1));
        await tester.tap(find.byKey(const ValueKey('postdee-time-confirm')));
        await tester.pumpAndSettle();

        expect(shell.api.rescheduled, [('p1', DateTime(2026, 11, 14, 10))]);
        expect(find.textContaining('Rescheduled to'), findsOneWidget);
        // The panel stays open and shows the new time.
        expect(_panel, findsOneWidget);
        expect(
            tester
                .widget<PostDetailScreen>(find.byType(PostDetailScreen))
                .post
                .id,
            'p1');
        expect(
            find.descendant(
                of: _panel, matching: find.textContaining('14 Nov')),
            findsWidgets);
        final reads = shell.calendarReads;
        await tester.tap(_panelClose);
        await tester.pumpAndSettle();
        expect(shell.calendarReads, greaterThan(reads));
        expect(tester.takeException(), isNull);
      });

      testWidgets('closing the panel while saving still reloads the page',
          (tester) async {
        for (final open in [_openFromHome, _openFromCalendar]) {
          final shell = await _pumpShell(tester);
          final gate = shell.api.rescheduleGate = Completer<void>();
          await open(tester);
          await pickDay(tester, '14');
          await tester.tap(find.byKey(const ValueKey('postdee-time-confirm')));
          await tester.pumpAndSettle();
          expect(find.text('Rescheduling...'), findsOneWidget);
          expect(find.text('Sending...'), findsNothing);
          await tester.tap(_panelClose);
          await tester.pumpAndSettle();
          expect(_panel, findsNothing);
          final reads = shell.recentReads + shell.calendarReads;

          gate.complete();
          await tester.pumpAndSettle();
          expect(shell.recentReads + shell.calendarReads, greaterThan(reads));
          expect(find.textContaining('Rescheduled to'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        }
      });

      testWidgets('a lost answer is checked before it is told as failed',
          (tester) async {
        final shell = await _pumpShell(tester);
        shell.api.loseAnswer = true;
        await _openFromCalendar(tester);
        await pickDay(tester, '14');
        await tester.tap(find.byKey(const ValueKey('postdee-time-confirm')));
        await tester.pumpAndSettle();
        expect(find.textContaining('Rescheduled to'), findsOneWidget);
        expect(find.textContaining('Could not reschedule'), findsNothing);
        final reads = shell.calendarReads;
        await tester.tap(_panelClose);
        await tester.pumpAndSettle();
        expect(shell.calendarReads, greaterThan(reads));
      });

      testWidgets('closing the time picker changes nothing', (tester) async {
        final shell = await _pumpShell(tester);
        await _openFromHome(tester);
        await pickDay(tester, '14');
        await tester.tap(find.byKey(const ValueKey('postdee-time-cancel')));
        await tester.pumpAndSettle();
        expect(shell.api.rescheduled, isEmpty);
        expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
      });

      testWidgets('the free plan is told it needs a paid plan',
          (tester) async {
        final shell = await _pumpShell(tester);
        shell.api.plan = 'BASIC';
        await _openFromHome(tester);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.byType(DatePickerDialog), findsNothing);
        expect(find.text(getSchedulePaidPlanMessage(languageCode: 'en')),
            findsOneWidget);
      });

      testWidgets('a refusal by the server says why', (tester) async {
        final shell = await _pumpShell(tester);
        shell.api.rescheduleError = const ApiException('Too late',
            statusCode: 409, code: postEditWindowClosedCode);
        await _openFromHome(tester);
        await pickDay(tester, '14');
        await tester.tap(find.byKey(const ValueKey('postdee-time-confirm')));
        await tester.pumpAndSettle();
        expect(find.text(postRescheduleWindowClosedEnglish), findsOneWidget);
        expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
      });

      testWidgets('is not offered once its window closed', (tester) async {
        final shell = await _pumpShell(tester);
        shell.api.post = _post(
            scheduledAt: _now.add(const Duration(minutes: 5)),
            changeRules: const PostChangeRules(
                captionEditLead: Duration(minutes: 1),
                rescheduleLead: Duration(minutes: 10)));
        await _openFromHome(tester);
        expect(button, findsNothing);
        expect(findDisplayText(postRescheduleWindowClosedEnglish),
            findsOneWidget);
      });
    });

    testWidgets('a 1024 px window still gets the panel, 360 px wide',
        (tester) async {
      const window = Size(1024, 768);
      await _pumpShell(tester, window: window);

      await _openFromHome(tester);
      _expectPanel(tester,
          window: window, width: 360, page: find.byType(WebHomePage));
      await tester.tap(_panelClose);
      await tester.pumpAndSettle();

      await _openFromCalendar(tester);
      _expectPanel(tester,
          window: window, width: 360, page: find.byType(WebCalendarPage));
    });

    testWidgets('a notification opens its post in the same panel',
        (tester) async {
      const window = Size(1440, 900);
      await _pumpShell(tester, window: window);

      unawaited(_scope(tester, find.byType(WebHomePage))
          .openPostDetailById('p1'));
      await tester.pumpAndSettle();
      _expectPanel(tester,
          window: window, width: 400, page: find.byType(WebHomePage));
      await tester.tap(_panelClose);
      await tester.pumpAndSettle();
      expect(_panel, findsNothing);

      // A post that is gone says so inside the panel, which still closes.
      unawaited(_scope(tester, find.byType(WebHomePage))
          .openPostDetailById('missing'));
      await tester.pumpAndSettle();
      expect(_panel, findsOneWidget);
      expect(
          find.text('This post was not found in your account. '
              'It may have been canceled or removed.'),
          findsOneWidget);
      expect(find.byType(PostDetailScreen), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_panel, findsNothing);
    });

    testWidgets('the panel speaks Thai', (tester) async {
      await _pumpShell(tester, locale: const Locale('th'));

      await _openFromHome(tester);
      expect(
          find.descendant(of: _panel, matching: find.text('รายละเอียดโพสต์')),
          findsOneWidget);
      expect(tester.widget<IconButton>(_panelClose).tooltip, 'ปิด');

      await tester.tap(_panelClose);
      await tester.pumpAndSettle();
      unawaited(_scope(tester, find.byType(WebHomePage))
          .openPostDetailById('missing'));
      await tester.pumpAndSettle();
      expect(find.text('ไม่พบโพสต์นี้ในบัญชีที่ใช้งาน อาจถูกยกเลิกหรือถูกนำออก'),
          findsOneWidget);
      expect(
          tester
              .widget<IconButton>(
                  find.byKey(const ValueKey('web-post-panel-close')))
              .tooltip,
          'ปิด');
    });

    testWidgets('reduced motion shows the panel at once, without a slide',
        (tester) async {
      await _pumpShell(tester, reduceMotion: true);

      await tester.tap(find.byKey(const ValueKey('web-post-row-p1')));
      await tester.pump();
      await tester.pump();
      expect(_panel, findsOneWidget);
      expect(tester.getRect(_panel).right, 1440);
      expect(
          find.ancestor(of: _panel, matching: find.byType(SlideTransition)),
          findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('the panel slides in from the end edge', (tester) async {
      await _pumpShell(tester);

      await tester.tap(find.byKey(const ValueKey('web-post-row-p1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.getRect(_panel).left, greaterThan(1440 - 400));
      await tester.pumpAndSettle();
      expect(tester.getRect(_panel).left, 1440 - 400);
    });
  });

  group('narrow windows and phones keep the pushed page', () {
    testWidgets('a narrow website window', (tester) async {
      await _pumpShell(tester, window: const Size(800, 900));
      final scope = _scope(tester, find.byType(HomeScreen));
      expect(scope.wide, isFalse);

      unawaited(scope.openPostDetail(_post()));
      await tester.pumpAndSettle();
      expect(_panel, findsNothing);
      final detail =
          tester.widget<PostDetailScreen>(find.byType(PostDetailScreen));
      expect(detail.embedded, isFalse);
      expect(ModalRoute.of(tester.element(find.byType(PostDetailScreen))),
          isA<MaterialPageRoute<bool>>());
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      unawaited(_scope(tester, find.byType(HomeScreen))
          .openPostDetailById('p1'));
      await tester.pumpAndSettle();
      expect(_panel, findsNothing);
      expect(find.byType(PostDetailLoaderScreen), findsOneWidget);
    });

    testWidgets('the phone app', (tester) async {
      await _pumpShell(tester, web: false, window: const Size(412, 915));

      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey('postdee-reference-bottom-nav')),
          matching: find.bySemanticsLabel('Calendar')));
      await tester.pumpAndSettle();
      final calendar =
          tester.widget<CalendarScreen>(find.byType(CalendarScreen));
      calendar.onOpenCalendarPostDetail!(_post());
      await tester.pumpAndSettle();

      expect(_panel, findsNothing);
      final detail =
          tester.widget<PostDetailScreen>(find.byType(PostDetailScreen));
      expect(detail.embedded, isFalse);
      expect(ModalRoute.of(tester.element(find.byType(PostDetailScreen))),
          isA<MaterialPageRoute<bool>>());
    });
  });
}
