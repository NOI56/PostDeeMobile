import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/core/theme/theme_controller.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/web/web_calendar_page.dart';
import 'package:postdee_mobile/features/web/web_calendar_view_memory.dart';
import 'package:postdee_mobile/features/web/web_home_page.dart';
import 'package:postdee_mobile/features/web/web_posts_failure_reason.dart';
import 'package:postdee_mobile/features/web/web_posts_page.dart';
import 'package:postdee_mobile/features/web/web_shell_scope.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/line_break_expectations.dart';
import 'support/web_home_posts_harness.dart';

// The website's Calendar and All posts, batch 2 of the competitor study
// (2026-12-22): a failed row says why under its caption (All posts and
// Home's latest posts), and the week view offers a dashed "+ Add post" slot
// in an empty day from today on.

Finder _key(String key) => find.byKey(ValueKey(key));

// ------------------------------------------------------------ failed rows

final _postsNow = DateTime(2026, 11, 29, 9);

const _youTubeRefused =
    'YouTube did not accept this post. Check the YouTube channel and the video before trying again.';
const _instagramRefused =
    'Instagram did not accept this post. Check the Instagram account and the video before trying again.';
const _generic = 'Publishing to this platform failed. Please try again later.';
const _lost = 'This post was not sent. Post it again.';

CalendarPostResult _post(
  String id, {
  String status = 'PUBLISHED',
  List<String> platforms = const ['TIKTOK'],
  Duration age = const Duration(hours: 1),
  String? sendGroupId,
  String? caption,
  String? error,
}) =>
    CalendarPostResult(
      id: id,
      caption: caption ?? 'Caption $id',
      videoS3Key: 'uploads/$id.mp4',
      platforms: platforms,
      status: status,
      createdAt: _postsNow.subtract(age),
      publishedAt: status == 'PUBLISHED' ? _postsNow.subtract(age) : null,
      sendGroupId: sendGroupId,
      platformResults: [
        for (final platform in platforms)
          PostPlatformResult(
            postId: id,
            platform: platform,
            status: status,
            errorMessage: status == 'FAILED' ? error : null,
          ),
      ],
      userId: webTestOwner,
    );

/// A send to two channels (TikTok delivered, Instagram refused), a refused
/// single post, one with only the generic text, one with a text the app does
/// not know, and a delivered one.
List<CalendarPostResult> _posts() => [
      _post('group-tiktok', caption: 'Mango drop', sendGroupId: 'send-1'),
      _post('group-ig',
          caption: 'Mango drop',
          status: 'FAILED',
          platforms: const ['INSTAGRAM_REELS'],
          age: const Duration(hours: 1, minutes: 1),
          sendGroupId: 'send-1',
          error: _instagramRefused),
      _post('single-failed',
          caption: 'Size guide',
          status: 'FAILED',
          platforms: const ['YOUTUBE_SHORTS'],
          age: const Duration(hours: 2),
          error: _youTubeRefused),
      _post('generic-failed',
          status: 'FAILED',
          age: const Duration(hours: 3),
          error: _generic),
      _post('unknown-failed',
          status: 'FAILED',
          age: const Duration(hours: 4),
          error: 'Something the app does not know yet.'),
      _post('delivered', age: const Duration(hours: 5)),
    ];

class _FakePostsApi extends PostDeeApiClient {
  _FakePostsApi(List<CalendarPostResult> posts)
      : posts = {for (final post in posts) post.id: post};

  final Map<String, CalendarPostResult> posts;

  @override
  Future<CalendarPostPage> listCalendarPostsPage(
      {String? cursor, DateTime? activeSince}) async {
    final list = posts.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return CalendarPostPage(posts: list);
  }

  @override
  Future<PostSummaryResult?> getPostById(String postId,
          {bool includeMedia = false}) async =>
      posts[postId];
}

Future<void> _pumpPosts(
  WidgetTester tester, {
  Size window = const Size(1440, 900),
  Locale locale = const Locale('en'),
}) async {
  useWebWindow(tester, window);
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(webScopeApp(
    WebPostsPage(apiClient: _FakePostsApi(_posts()), now: () => _postsNow),
    log: WebScopeLog(),
    destination: WebDestination.posts,
    locale: locale,
  ));
  await tester.pumpAndSettle();
}

Finder _row(String id) => _key('web-post-row-$id');
Finder _reason(String id) => _key('web-post-row-reason-$id');
Finder _channelReason(String id) => _key('web-post-channel-row-reason-$id');

String _reasonText(WidgetTester tester, Finder finder) =>
    tester.widget<Text>(finder).data!;

/// Fixed reasons the API stores on a failed channel result, each of which
/// Post details words as a real cause.
const _knownReasons = [
  'PAID_PLAN_REQUIRED',
  'SOCIAL_ACCOUNT_LOCKED',
  'SOCIAL_ACCOUNT_RECONNECT_REQUIRED',
  'TikTok did not accept this post. Check the TikTok account and the video before trying again.',
  _youTubeRefused,
  _instagramRefused,
  'Facebook did not accept this post. Check the Facebook Page and the video before trying again.',
  'Threads did not accept this post. Check the Threads account, the topic and the video before trying again.',
  'Threads is not available yet',
  'This post could not be prepared for publishing. Check the video and the post settings before trying again.',
  'The video could not be processed for publishing. Export the video again before trying again.',
  'The YouTube upload limit was reached, so this video was not posted. This is not a problem with your video. Try again later.',
  'TikTok rejected this video because its frame rate validation failed. Export the video again before retrying.',
  "TikTok's daily posting limit for this account was reached, so this video was not posted. This is not a problem with your video. Try again tomorrow.",
  'TikTok publishing options changed. Review the account and publishing settings before trying again.',
  'TikTok publishing options could not be checked. No video was sent to TikTok. Review the settings before trying again.',
  'TikTok Direct Post is not available right now. No video was sent to TikTok. Send it to TikTok as a draft instead.',
  'Publishing result could not be confirmed. Check the platform before trying again.',
  'Video cleanup failed. Please try again later.',
  'YouTube descriptions cannot contain < or >. Edit the caption before posting.',
  'YouTube descriptions must not exceed 5000 UTF-8 bytes. Shorten the caption before posting.',
  'Instagram captions must not exceed 2200 characters. Shorten the caption before posting.',
  'Facebook captions must not exceed 63206 characters. Shorten the caption before posting.',
  'Threads posts must not exceed 500 characters. Shorten the Threads caption before posting.',
  'Captions must not exceed 150 characters. Shorten the caption before posting.',
];

const _detailPlatforms = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS',
  'THREADS',
];

Future<void> _pumpDetail(
    WidgetTester tester, List<String> errors, String language) async {
  tester.view.physicalSize = const Size(430, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final post = PostSummaryResult(
    id: 'detail-post',
    caption: 'Detail caption',
    videoS3Key: 'uploads/detail.mp4',
    platforms: [for (var i = 0; i < errors.length; i++) _detailPlatforms[i]],
    status: 'FAILED',
    createdAt: DateTime(2030, 11, 3, 10),
    platformResults: [
      for (var i = 0; i < errors.length; i++)
        PostPlatformResult(
            postId: 'detail-post',
            platform: _detailPlatforms[i],
            status: 'FAILED',
            errorMessage: errors[i]),
    ],
  );
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(MaterialApp(
    locale: Locale(language),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: PostDetailScreen(post: post, refreshOnOpen: false),
  ));
  await tester.pumpAndSettle();
}

// --------------------------------------------------------------- calendar

// Tuesday 10 Nov 2026; its week runs 9-15 Nov.
final _calendarNow = DateTime(2026, 11, 10, 9);

CalendarPostResult _calendarPost(String id, DateTime at,
        {String status = 'QUEUED'}) =>
    CalendarPostResult(
      id: id,
      caption: 'Caption $id',
      videoS3Key: 'uploads/$id.mp4',
      platforms: const ['TIKTOK'],
      status: status,
      createdAt: at.subtract(const Duration(days: 2)),
      scheduledAt: at,
      publishedAt: status == 'PUBLISHED' ? at : null,
    );

/// Posts on the 9th (past), 10th (today), 11th and 12th, and the 20th; the
/// 13th to 15th are empty.
List<CalendarPostResult> _calendarPosts() => [
      _calendarPost('sent', DateTime(2026, 11, 9, 14), status: 'PUBLISHED'),
      _calendarPost('today', DateTime(2026, 11, 10, 18)),
      _calendarPost('eleventh', DateTime(2026, 11, 11, 10)),
      _calendarPost('twelfth', DateTime(2026, 11, 12, 10)),
      _calendarPost('later', DateTime(2026, 11, 20, 9)),
    ];

class _Calls {
  final composer = <({DateTime? date, int? accountSet})>[];
}

Future<_Calls> _pumpCalendar(
  WidgetTester tester, {
  Size window = const Size(1440, 900),
  Locale locale = const Locale('en'),
  Future<List<CalendarPostResult>> Function()? load,
  bool settle = true,
}) async {
  PostDeeLayout.debugIsWebOverride = true;
  WebCalendarPage.debugNow = () => _calendarNow;
  addTearDown(() {
    PostDeeLayout.debugIsWebOverride = null;
    WebCalendarPage.debugNow = null;
  });
  tester.view.physicalSize = window;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  AppTheme.applyThemeMode(ThemeMode.light);
  final calls = _Calls();
  final language = PostDeeLanguageController(initialLocale: locale);
  addTearDown(language.dispose);
  final screenKey = GlobalKey(debugLabel: 'web-calendar-batch2');
  const sidebar = PostDeeWebMetrics.sidebarWidth;
  final scope = WebShellScope(
    destination: WebDestination.calendar,
    wide: true,
    ownerUserId: null,
    displayName: null,
    email: null,
    subscription: null,
    calendarRefreshToken: 0,
    linkSessionGeneration: 0,
    composerOpen: false,
    connectionsOpen: false,
    isDeletingAccount: false,
    languageController: language,
    themeController: PostDeeThemeController.instance,
    loadSubscription: null,
    loadRecentPosts: null,
    loadHomeDrafts: () async => const [],
    loadHomeClipGroups: () async => const [],
    loadHomeScheduledPosts: null,
    loadScheduledPosts: null,
    loadCalendarPosts: load ?? () async => _calendarPosts(),
    loadSocialConnections: () async => const [],
    phoneScreenKey: (_) => screenKey,
    open: (_) {},
    openComposer: ({
      DateTime? date,
      int? accountSet,
      String? caption,
      Set<String> platformApiValues = const {},
      platformSettings,
    }) async =>
        calls.composer.add((date: date, accountSet: accountSet)),
    resumeDraft: (_) async {},
    postAgain: (_) async {},
    openPostDetail: (_) async => false,
    openPostDetailById: (_) async {},
    openNotifications: () {},
    openConnections: () {},
    openSupportChat: () {},
    openTemplates: () {},
    pushPage: <T extends Object?>(Route<T> route) async => null,
    refreshSubscription: () async {},
    deleteAccount: () {},
    signOut: () async {},
    sendEmailVerification: null,
    refreshEmailVerification: null,
    runNativePhoneAuthOperation:
        ({required sessionBinding, required operation}) => operation(),
    child: const WebCalendarPage(),
  );
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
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
      child: child!,
    ),
    home: Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(width: sidebar),
          Expanded(
            child: Builder(builder: (context) {
              final width = MediaQuery.sizeOf(context).width - sidebar;
              return MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    size: Size(width, MediaQuery.sizeOf(context).height)),
                child: scope,
              );
            }),
          ),
        ],
      ),
    ),
  ));
  if (settle) await tester.pumpAndSettle();
  return calls;
}

Future<void> _showWeek(WidgetTester tester) async {
  await tester.tap(_key('web-calendar-view-week'));
  await tester.pumpAndSettle();
}

Finder _slot(String day) => _key('web-calendar-add-slot-$day');

final _anySlot = find.byWidgetPredicate((widget) =>
    widget.key is ValueKey<String> &&
    RegExp(r'^web-calendar-add-slot-\d{4}-')
        .hasMatch((widget.key! as ValueKey<String>).value));

bool? _selected(WidgetTester tester, String key) => tester
    .widget<Semantics>(find
        .descendant(
            of: _key(key), matching: find.byType(Semantics), matchRoot: true)
        .first)
    .properties
    .selected;

void main() {
  tearDown(debugResetWebPostsStatusRequest);

  group('a failed row says why', () {
    testWidgets('under the caption, in red, on one line', (tester) async {
      await _pumpPosts(tester);

      final reason = _reason('single-failed');
      expect(find.descendant(of: _row('single-failed'), matching: reason),
          findsOneWidget);
      expect(_reasonText(tester, reason), _youTubeRefused);
      final text = tester.widget<Text>(reason);
      expect(text.maxLines, 1);
      expect(text.overflow, TextOverflow.ellipsis);
      expect(text.style!.color, AppTheme.danger);
      final caption = find.descendant(
          of: _row('single-failed'), matching: find.text('Size guide'));
      expect(tester.getRect(reason).top,
          greaterThanOrEqualTo(tester.getRect(caption).bottom));
      // Screen readers hear it with the row.
      expect(tester.getSemantics(_row('single-failed')).label,
          contains(_youTubeRefused));
      expect(tester.takeException(), isNull);
    });

    testWidgets('says nothing extra without a real cause', (tester) async {
      await _pumpPosts(tester);
      for (final id in ['generic-failed', 'unknown-failed', 'delivered']) {
        expect(_row(id), findsOneWidget, reason: id);
        expect(_reason(id), findsNothing, reason: id);
      }
      // No raw text the app does not know.
      expect(find.text('Something the app does not know yet.'), findsNothing);
      expect(find.text(_generic), findsNothing);
    });

    testWidgets('Thai shows the Thai reason Post details shows',
        (tester) async {
      await _pumpPosts(tester, locale: const Locale('th'));
      expect(_reasonText(tester, _reason('single-failed')),
          'YouTube ไม่รับโพสต์นี้ กรุณาตรวจช่อง YouTube และคลิปก่อนลองอีกครั้ง');
    });

    testWidgets(
        'a row sent together names the failed channel\'s reason until it '
        'opens, then only that channel\'s line does', (tester) async {
      await _pumpPosts(tester);
      expect(_reasonText(tester, _reason('group-tiktok')), _instagramRefused);

      await tester.tap(_row('group-tiktok'));
      await tester.pumpAndSettle();
      expect(_reason('group-tiktok'), findsNothing);
      expect(
          find.descendant(
              of: _key('web-posts-channel-group-ig'),
              matching: _channelReason('group-ig')),
          findsOneWidget);
      expect(_reasonText(tester, _channelReason('group-ig')), _instagramRefused);
      expect(_channelReason('group-tiktok'), findsNothing);
      expect(find.text(_instagramRefused), findsOneWidget);
      expect(tester.getSemantics(_key('web-post-channel-row-group-ig')).label,
          contains(_instagramRefused));
      expect(tester.takeException(), isNull);
    });

    for (final window in const [
      Size(1024, 768),
      Size(1280, 800),
      Size(1366, 768),
    ]) {
      testWidgets(
          'fits a ${window.width.toInt()} px window, with the details open',
          (tester) async {
        await _pumpPosts(tester, window: window);
        expect(tester.takeException(), isNull);
        final row = tester.getRect(_row('single-failed'));
        final reason = tester.getRect(_reason('single-failed'));
        expect(reason.right, lessThanOrEqualTo(row.right));

        await tester.tap(_row('single-failed'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(_row('group-tiktok'), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('Home\'s latest posts say it too', (tester) async {
      useWebWindow(tester, const Size(1440, 900));
      await tester.pumpWidget(webScopeApp(
        WebHomePage(
          loadLinkProfile: () async => null,
          loadServiceStatus: () async => const [],
          now: () => _postsNow,
        ),
        log: WebScopeLog(),
        loadRecentPosts: () async => _posts(),
        loadCalendarPosts: () async => _posts(),
        loadSocialConnections: () async => const [],
      ));
      await tester.pumpAndSettle();

      expect(
          find.descendant(
              of: _key('web-home-post-single-failed'),
              matching: _reason('single-failed')),
          findsOneWidget);
      expect(_reasonText(tester, _reason('single-failed')), _youTubeRefused);
      expect(_reason('generic-failed'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    test('generic and unknown texts give no line in any language', () {
      for (final language in ['th', 'en', 'vi', 'tl', 'ja', 'es', 'pt']) {
        for (final message in [
          _generic,
          _lost,
          'Something the app does not know yet.',
          '',
        ]) {
          expect(webPostChannelFailureText(message, language), isNull,
              reason: '$language: $message');
        }
      }
    });

    test('other languages get their own words, never Thai', () {
      for (final language in ['vi', 'tl', 'ja', 'es', 'pt']) {
        final text = webPostChannelFailureText(_youTubeRefused, language)!;
        expect(text, translatePostDeeEnglish(language, _youTubeRefused));
        expect(text, isNot(_youTubeRefused), reason: language);
        expect(RegExp('[฀-๿]').hasMatch(text), isFalse, reason: language);
      }
    });

    test('a reminder the member did not post names its own reason', () {
      expect(webPostChannelFailureText('REMINDER_NOT_POSTED', 'en'),
          'You said you did not post it.');
    });

    for (final language in ['th', 'en']) {
      testWidgets(
          '$language: every reason matches the one Post details shows',
          (tester) async {
        final label = postDeeTextForLocale(language, 'สาเหตุ', 'Reason');
        for (var start = 0;
            start < _knownReasons.length;
            start += _detailPlatforms.length) {
          final batch = _knownReasons
              .skip(start)
              .take(_detailPlatforms.length)
              .toList();
          await _pumpDetail(tester, batch, language);
          for (final message in batch) {
            final row = webPostChannelFailureText(message, language);
            expect(row, isNotNull, reason: message);
            expect(find.text('$label: $row'), findsWidgets, reason: message);
          }
        }
      });
    }
  });

  group('empty days in the week view offer a slot', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      WebCalendarViewMemory.debugReset();
    });
    tearDown(WebCalendarViewMemory.debugReset);

    testWidgets('only on empty days from today on', (tester) async {
      await _pumpCalendar(tester);
      await _showWeek(tester);

      for (final day in ['2026-11-13', '2026-11-14', '2026-11-15']) {
        expect(_slot(day), findsOneWidget, reason: day);
        expect(
            find.descendant(
                of: _key('web-calendar-day-$day'), matching: _slot(day)),
            findsOneWidget,
            reason: day);
      }
      // Days with posts (today included) and the day that has passed.
      for (final day in [
        '2026-11-09',
        '2026-11-10',
        '2026-11-11',
        '2026-11-12'
      ]) {
        expect(_slot(day), findsNothing, reason: day);
      }

      // A week that has passed has none.
      await tester.tap(_key('web-calendar-previous'));
      await tester.pumpAndSettle();
      expect(_anySlot, findsNothing);

      // The next week: every day but the 20th, which has a post.
      await tester.tap(_key('web-calendar-next'));
      await tester.pumpAndSettle();
      await tester.tap(_key('web-calendar-next'));
      await tester.pumpAndSettle();
      expect(_slot('2026-11-20'), findsNothing);
      expect(_anySlot, findsNWidgets(6));
      expect(tester.takeException(), isNull);
    });

    testWidgets('reads "+ Add post" with no time', (tester) async {
      await _pumpCalendar(tester);
      await _showWeek(tester);

      final slot = _slot('2026-11-13');
      expect(find.descendant(of: slot, matching: find.text('Add post')),
          findsOneWidget);
      expect(find.descendant(of: slot, matching: find.byIcon(Icons.add_rounded)),
          findsOneWidget);
      // The create page picks no time until the member schedules.
      expect(
          find.descendant(of: slot, matching: find.textContaining(':')),
          findsNothing);
      expect(tester.getSize(slot).height, greaterThanOrEqualTo(48));
    });

    testWidgets('Thai reads "เพิ่มโพสต์"', (tester) async {
      await _pumpCalendar(tester, locale: const Locale('th'));
      await _showWeek(tester);
      expect(
          find.descendant(
              of: _slot('2026-11-13'), matching: find.text('เพิ่มโพสต์')),
          findsOneWidget);
    });

    testWidgets('opens the create page for that day and selects it',
        (tester) async {
      final calls = await _pumpCalendar(tester);
      await _showWeek(tester);

      await tester.tap(_slot('2026-11-14'));
      await tester.pumpAndSettle();
      expect(calls.composer.single,
          (date: DateTime(2026, 11, 14), accountSet: null));
      expect(_selected(tester, 'web-calendar-day-2026-11-14'), isTrue);
    });

    testWidgets('an empty day has one create control, not the "+" as well',
        (tester) async {
      await _pumpCalendar(tester);
      await _showWeek(tester);

      expect(_key('web-calendar-create-2026-11-13'), findsNothing);
      // A day with posts keeps its hover "+".
      expect(_key('web-calendar-create-2026-11-12'), findsOneWidget);
    });

    testWidgets('the month view stays as it was', (tester) async {
      await _pumpCalendar(tester);
      expect(_key('web-calendar-month-grid'), findsOneWidget);
      expect(_anySlot, findsNothing);
      expect(_key('web-calendar-create-2026-11-13'), findsOneWidget);
    });

    testWidgets(
        'the keyboard reaches it and a screen reader has it as the '
        'day\'s action', (tester) async {
      final calls = await _pumpCalendar(tester);
      await _showWeek(tester);

      final label = _key('web-calendar-add-slot-label-2026-11-15');
      Focus.of(tester.element(label)).requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(calls.composer.single.date, DateTime(2026, 11, 15));

      final actions = tester
          .getSemantics(_key('web-calendar-day-2026-11-13'))
          .getSemanticsData()
          .customSemanticsActionIds;
      expect(actions, hasLength(1));
      expect(CustomSemanticsAction.getAction(actions!.single)!.label,
          'Create post for 13 Nov');
      // The slot is not a second, separate control for screen readers.
      expect(find.bySemanticsLabel('Add post'), findsNothing);
    });

    testWidgets('waits for the week\'s posts before calling a day empty',
        (tester) async {
      final posts = Completer<List<CalendarPostResult>>();
      await _pumpCalendar(tester, load: () => posts.future, settle: false);
      await tester.pump();
      await tester.tap(_key('web-calendar-view-week'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_key('web-calendar-week-grid'), findsOneWidget);
      expect(_anySlot, findsNothing);

      posts.complete(_calendarPosts());
      await tester.pumpAndSettle();
      expect(_slot('2026-11-13'), findsOneWidget);
    });

    for (final (window, locale) in const [
      (Size(1024, 768), Locale('en')),
      (Size(1024, 768), Locale('es')),
      (Size(1024, 768), Locale('vi')),
      (Size(1280, 800), Locale('th')),
      (Size(1366, 768), Locale('en')),
      (Size(1440, 900), Locale('pt')),
    ]) {
      testWidgets(
          'fits its column at ${window.width.toInt()} px '
          '(${locale.languageCode})', (tester) async {
        await _pumpCalendar(tester, window: window, locale: locale);
        await _showWeek(tester);
        expect(tester.takeException(), isNull);
        final column = tester.getRect(_key('web-calendar-day-2026-11-13'));
        final slot = tester.getRect(_slot('2026-11-13'));
        expect(slot.left, greaterThanOrEqualTo(column.left));
        expect(slot.right, lessThanOrEqualTo(column.right));
        final label =
            tester.getRect(_key('web-calendar-add-slot-label-2026-11-13'));
        expect(label.right, lessThanOrEqualTo(slot.right));
      });
    }

    // Last in the file: the app font stays loaded for whatever runs after.
    group('with the app font', () {
      setUpAll(() async {
        for (final (family, folder) in const [
          ('Anuphan', 'anuphan'),
          ('Prompt', 'prompt'),
        ]) {
          final loader = FontLoader(family);
          for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
            loader.addFont(
                rootBundle.load('assets/fonts/$folder/$family-$weight.ttf'));
          }
          await loader.load();
        }
      });

      for (final width in const [1024.0, 1280.0]) {
        for (final (language, words) in const [
          ('th', ['เพิ่มโพสต์']),
          ('en', ['Add', 'post']),
          ('vi', ['Thêm', 'bài', 'đăng']),
          ('tl', ['Magdagdag', 'post']),
          ('ja', ['投稿を追加']),
          ('es', ['Agregar', 'publicación']),
          ('pt', ['Adicionar', 'post']),
        ]) {
          testWidgets(
              '$language at ${width.toInt()} px wraps between words '
              'instead of shrinking', (tester) async {
            await _pumpCalendar(tester,
                window: Size(width, 800), locale: Locale(language));
            await _showWeek(tester);
            expect(tester.takeException(), isNull);
            final label = _key('web-calendar-add-slot-label-2026-11-13');
            for (final word in words) {
              expectWordOnOneLine(tester, label, word);
            }
            // Drawn at its own size, never scaled down.
            expect(tester.getRect(label).width,
                closeTo(tester.getSize(label).width, 0.5));
            final slot = tester.getRect(_slot('2026-11-13'));
            expect(tester.getRect(label).right, lessThanOrEqualTo(slot.right));
            expect(tester.getRect(label).bottom,
                lessThanOrEqualTo(slot.bottom));
          });
        }
      }
    });
  });
}
