import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/core/theme/theme_controller.dart';
import 'package:postdee_mobile/features/calendar/calendar_screen.dart';
import 'package:postdee_mobile/features/web/web_calendar_page.dart';
import 'package:postdee_mobile/features/web/web_shell_scope.dart';

import 'support/line_break_expectations.dart';

// The website's Calendar page (2026-11-29): a month or week grid with each
// day's posts and a panel for the selected day, drawn from the phone
// Calendar's own state.

// Tuesday 10 Nov 2026. November starts on a Sunday, so its Monday-first
// grid has six weeks; December has five.
final _now = DateTime(2026, 11, 10, 9);

const _platforms = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS'
];

CalendarPostResult _post(
  String id,
  DateTime at, {
  String status = 'QUEUED',
  List<String> platforms = const ['TIKTOK'],
  int? accountSet,
}) {
  final finished = status != 'QUEUED';
  return CalendarPostResult(
    id: id,
    caption: 'Caption $id',
    videoS3Key: 'uploads/$id.mp4',
    platforms: platforms,
    status: status,
    createdAt: at.subtract(const Duration(days: 2)),
    scheduledAt: at,
    publishedAt: finished ? at : null,
    accountSet: accountSet,
  );
}

/// Four posts on the 12th (more than a cell shows), one on the 20th.
List<CalendarPostResult> _posts() => [
      _post('p1', DateTime(2026, 11, 12, 10)),
      _post('p2', DateTime(2026, 11, 12, 14),
          status: 'PUBLISHED', platforms: const ['YOUTUBE_SHORTS']),
      _post('p3', DateTime(2026, 11, 12, 18),
          status: 'FAILED', platforms: const ['INSTAGRAM_REELS']),
      _post('p4', DateTime(2026, 11, 12, 20)),
      _post('p5', DateTime(2026, 11, 20, 9),
          platforms: const ['FACEBOOK_REELS', 'TIKTOK']),
    ];

SocialConnectionResult _account(String platform, String id) =>
    SocialConnectionResult(
      platform: platform,
      connected: true,
      connectionId: id,
      connectionRevision: id * 64,
      displayName: '@$id',
      externalAccountId: 'ext-$id',
      connectedAt: DateTime.utc(2026, 11, 1),
    );

SocialAccountSet _set(int number, String name, {bool primary = false}) {
  final account = _account('TIKTOK', 'c$number');
  return SocialAccountSet(
    setNumber: number,
    name: name,
    primary: primary,
    connections: [
      for (final platform in _platforms)
        platform == 'TIKTOK'
            ? account
            : SocialConnectionResult(platform: platform, connected: false),
    ],
  );
}

SocialConnectionList _twoSets() {
  final sets = [_set(1, 'Shop A', primary: true), _set(2, 'Shop B')];
  return SocialConnectionList(
    sets.first.connections,
    multiAccountEnabled: true,
    accountSetLimit: 2,
    accountSetMax: 3,
    accountSets: sets,
  );
}

class _Calls {
  final composer = <({DateTime? date, int? accountSet})>[];
  final opened = <PostSummaryResult>[];
}

void _useWeb() {
  PostDeeLayout.debugIsWebOverride = true;
  WebCalendarPage.debugNow = () => _now;
  addTearDown(() {
    PostDeeLayout.debugIsWebOverride = null;
    WebCalendarPage.debugNow = null;
  });
}

void _setWindow(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

const _sidebar = 248.0;

/// The page beside a sidebar-wide gap, as the wide shell shows it.
Future<_Calls> _pump(
  WidgetTester tester, {
  Size window = const Size(1440, 900),
  bool wide = true,
  Locale locale = const Locale('en'),
  List<CalendarPostResult> Function() posts = _posts,
  List<SocialConnectionResult> Function()? connections,
  double textScale = 1,
}) async {
  _useWeb();
  _setWindow(tester, window);
  AppTheme.applyThemeMode(ThemeMode.light);
  final calls = _Calls();
  final language = PostDeeLanguageController(initialLocale: locale);
  addTearDown(language.dispose);
  final screenKey = GlobalKey(debugLabel: 'web-calendar-test');
  final scope = WebShellScope(
    destination: WebDestination.calendar,
    wide: wide,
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
    loadCalendarPosts: () async => posts(),
    loadSocialConnections: () async => connections?.call() ?? const [],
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
    openPostDetail: (post) async {
      calls.opened.add(post);
      return false;
    },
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
      data: MediaQuery.of(context).copyWith(
          disableAnimations: true, textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wide) const SizedBox(width: _sidebar),
          Expanded(
            child: Builder(builder: (context) {
              final width =
                  MediaQuery.sizeOf(context).width - (wide ? _sidebar : 0);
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
  await tester.pumpAndSettle();
  return calls;
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, String key) async {
  final target = _key(key);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

int _dayCells(WidgetTester tester) => find
    .byWidgetPredicate((widget) =>
        widget.key is ValueKey<String> &&
        RegExp(r'^web-calendar-day-\d{4}-')
            .hasMatch((widget.key! as ValueKey<String>).value))
    .evaluate()
    .length;

bool? _selected(WidgetTester tester, String key) => tester
    .widget<Semantics>(find
        .descendant(
            of: _key(key), matching: find.byType(Semantics), matchRoot: true)
        .first)
    .properties
    .selected;

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(_key(key)).data!;

void main() {
  group('month grid', () {
    testWidgets('has a cell for every day of the weeks the month touches',
        (tester) async {
      await _pump(tester);

      expect(_key('web-calendar-month-grid'), findsOneWidget);
      expect(_text(tester, 'web-calendar-month-title'), 'November 2026');
      // 26 Oct (Monday) to 6 Dec.
      expect(_dayCells(tester), 42);
      expect(_key('web-calendar-day-2026-10-26'), findsOneWidget);
      expect(_key('web-calendar-day-2026-12-06'), findsOneWidget);
      expect(_key('web-calendar-today-2026-11-10'), findsOneWidget);
    });

    testWidgets('lists posts on their days, with +N when they do not fit',
        (tester) async {
      await _pump(tester);

      // The 12th has four posts: two chips and "+2".
      final day12 = _key('web-calendar-day-2026-11-12');
      expect(find.descendant(of: day12, matching: _key('web-calendar-chip-p1')),
          findsOneWidget);
      expect(find.descendant(of: day12, matching: _key('web-calendar-chip-p2')),
          findsOneWidget);
      expect(_key('web-calendar-chip-p3'), findsNothing);
      expect(_text(tester, 'web-calendar-more-2026-11-12'), '+2');
      expect(
          find.descendant(
              of: _key('web-calendar-day-2026-11-20'),
              matching: _key('web-calendar-chip-p5')),
          findsOneWidget);
      expect(tester.getSemantics(_key('web-calendar-chip-p1')).label,
          contains('10:00'));
      // Every number on screen comes from these posts. The summary is shared
      // with the phone Calendar and reads as a comma list (owner decision
      // 2026-12-01: no "·" chains).
      expect(
          find.descendant(
              of: _key('web-calendar-summary'),
              matching: findDisplayText(
                  'This month 5 posts, Waiting to send 3, Needs review 1'),
              matchRoot: true),
          findsOneWidget);
    });

    testWidgets('the chip tint follows the post status', (tester) async {
      await _pump(tester);

      Color chipColor(String id) => tester
          .widget<Material>(find
              .descendant(
                  of: _key('web-calendar-chip-$id'),
                  matching: find.byType(Material))
              .first)
          .color!;
      expect(chipColor('p1'), AppTheme.statusWaitingBackground);
      await _tap(tester, 'web-calendar-filter-INSTAGRAM_REELS');
      expect(chipColor('p3'), AppTheme.statusProblemBackground);
    });

    testWidgets('previous, next and today move the month', (tester) async {
      await _pump(tester);

      await _tap(tester, 'web-calendar-next');
      expect(_text(tester, 'web-calendar-month-title'), 'December 2026');
      // 30 Nov (Monday) to 3 Jan.
      expect(_dayCells(tester), 35);
      expect(_key('web-calendar-chip-p1'), findsNothing);

      await _tap(tester, 'web-calendar-previous');
      await _tap(tester, 'web-calendar-previous');
      expect(_text(tester, 'web-calendar-month-title'), 'October 2026');

      await _tap(tester, 'web-calendar-today');
      expect(_text(tester, 'web-calendar-month-title'), 'November 2026');
      expect(_text(tester, 'web-calendar-panel-title'), 'Tuesday 10 Nov');
    });
  });

  group('selected day panel', () {
    testWidgets(
        'opens on the first upcoming day with posts and follows a click',
        (tester) async {
      await _pump(tester);

      expect(_text(tester, 'web-calendar-panel-title'), 'Thursday 12 Nov');
      for (final id in ['p1', 'p2', 'p3', 'p4']) {
        expect(_key('web-calendar-row-$id'), findsOneWidget);
      }
      expect(_selected(tester, 'web-calendar-day-2026-11-12'), isTrue);

      await _tap(tester, 'web-calendar-day-2026-11-20');
      expect(_text(tester, 'web-calendar-panel-title'), 'Friday 20 Nov');
      expect(_key('web-calendar-row-p5'), findsOneWidget);
      expect(_key('web-calendar-row-p1'), findsNothing);
      expect(_key('web-calendar-row-p5-FACEBOOK_REELS'), findsOneWidget);
      expect(_key('web-calendar-row-p5-TIKTOK'), findsOneWidget);
    });

    testWidgets('an empty day links to the next day with a post',
        (tester) async {
      await _pump(tester);

      await _tap(tester, 'web-calendar-day-2026-11-14');
      expect(_key('web-calendar-empty'), findsOneWidget);
      expect(findDisplayText('No posts on this day'), findsOneWidget);
      expect(find.text('Next post · 20 Nov 2026'), findsOneWidget);

      await _tap(tester, 'web-calendar-next-post');
      expect(_text(tester, 'web-calendar-panel-title'), 'Friday 20 Nov');
    });

    testWidgets('a past day offers today instead of a new post',
        (tester) async {
      await _pump(tester);

      await _tap(tester, 'web-calendar-day-2026-11-05');
      expect(_key('web-calendar-panel-create'), findsNothing);
      await _tap(tester, 'web-calendar-back-to-today');
      expect(_text(tester, 'web-calendar-panel-title'), 'Tuesday 10 Nov');
    });

    testWidgets('names the day in Thai, Vietnamese and Filipino',
        (tester) async {
      for (final (locale, title) in [
        (const Locale('th'), 'พฤหัสบดี 12 พ.ย.'),
        (const Locale('vi'), 'Thứ Năm 12 Thg 11'),
        (const Locale('tl'), 'Huwebes 12 Nob'),
      ]) {
        await _pump(tester, locale: locale);
        expect(_text(tester, 'web-calendar-panel-title'), title);
      }
    });
  });

  group('opening posts', () {
    testWidgets('a chip and a panel row open Post details', (tester) async {
      final calls = await _pump(tester);

      await _tap(tester, 'web-calendar-chip-p1');
      expect(calls.opened.map((post) => post.id), ['p1']);

      await _tap(tester, 'web-calendar-row-p3');
      expect(calls.opened.map((post) => post.id), ['p1', 'p3']);
    });
  });

  group('filters', () {
    testWidgets('a channel chip shows only that channel', (tester) async {
      await _pump(tester);

      await _tap(tester, 'web-calendar-filter-INSTAGRAM_REELS');
      expect(_selected(tester, 'web-calendar-filter-INSTAGRAM_REELS'), isTrue);
      expect(_key('web-calendar-chip-p3'), findsOneWidget);
      expect(_key('web-calendar-chip-p1'), findsNothing);
      expect(_key('web-calendar-chip-p5'), findsNothing);
      expect(_key('web-calendar-more-2026-11-12'), findsNothing);
      expect(_key('web-calendar-row-p3'), findsOneWidget);
      expect(_key('web-calendar-row-p1'), findsNothing);

      await _tap(tester, 'web-calendar-filter-all');
      expect(_key('web-calendar-chip-p1'), findsOneWidget);
    });

    testWidgets('with two account sets the calendar shows one at a time',
        (tester) async {
      final calls = await _pump(
        tester,
        connections: _twoSets,
        posts: () => [
          _post('set-1', DateTime(2026, 11, 12, 10), accountSet: 1),
          _post('no-set', DateTime(2026, 11, 13, 10)),
          _post('set-2', DateTime(2026, 11, 15, 10), accountSet: 2),
        ],
      );

      expect(_key('web-calendar-account-set-selector-1'), findsOneWidget);
      expect(_key('web-calendar-chip-set-1'), findsOneWidget);
      // A post without a set number belongs to the primary set.
      expect(_key('web-calendar-chip-no-set'), findsOneWidget);
      expect(_key('web-calendar-chip-set-2'), findsNothing);

      await _tap(tester, 'web-calendar-account-set-selector-1');
      await _tap(tester, 'calendar-account-set-2');
      expect(_key('web-calendar-account-set-selector-2'), findsOneWidget);
      expect(_key('web-calendar-chip-set-2'), findsOneWidget);
      expect(_key('web-calendar-chip-set-1'), findsNothing);

      // Create opens the composer on the set on screen.
      await _tap(tester, 'web-calendar-day-2026-11-15');
      await _tap(tester, 'web-calendar-create');
      expect(calls.composer.single.accountSet, 2);
      expect(calls.composer.single.date, DateTime(2026, 11, 15));
    });

    testWidgets('one account set shows no selector', (tester) async {
      await _pump(tester);
      expect(_key('web-calendar-account-set-card'), findsNothing);
    });
  });

  group('create', () {
    testWidgets('the header and panel buttons pass the selected day',
        (tester) async {
      final calls = await _pump(tester);

      await _tap(tester, 'web-calendar-create');
      expect(calls.composer.single,
          (date: DateTime(2026, 11, 12), accountSet: null));

      await _tap(tester, 'web-calendar-day-2026-11-20');
      await _tap(tester, 'web-calendar-panel-create');
      expect(calls.composer.last.date, DateTime(2026, 11, 20));

      // A day that has passed opens the composer without a date.
      await _tap(tester, 'web-calendar-day-2026-11-03');
      await _tap(tester, 'web-calendar-create');
      expect(calls.composer.last.date, isNull);
    });
  });

  group('week view', () {
    testWidgets('lists every post of the selected week by time',
        (tester) async {
      await _pump(tester);

      await _tap(tester, 'web-calendar-view-week');
      expect(_key('web-calendar-week-grid'), findsOneWidget);
      expect(_key('web-calendar-month-grid'), findsNothing);
      expect(_dayCells(tester), 7);
      expect(_text(tester, 'web-calendar-week-range'), '9 Nov – 15 Nov');
      // No "+N": all four posts of the 12th, in time order.
      final tops = [
        for (final id in ['p1', 'p2', 'p3', 'p4'])
          tester.getTopLeft(_key('web-calendar-chip-$id')).dy,
      ];
      expect(tops, orderedEquals([...tops]..sort()));
      expect(_key('web-calendar-chip-p5'), findsNothing);

      await _tap(tester, 'web-calendar-next');
      expect(_text(tester, 'web-calendar-week-range'), '16 Nov – 22 Nov');
      expect(_key('web-calendar-chip-p5'), findsOneWidget);

      await _tap(tester, 'web-calendar-view-month');
      expect(_dayCells(tester), 42);
    });
  });

  group('layout', () {
    testWidgets('the grid card paints only its hairline over the days',
        (tester) async {
      await _pump(tester);

      // A filled decoration in the foreground covered every day cell in a
      // real browser while finders still found them.
      final overlays = tester
          .widgetList<DecoratedBox>(find.descendant(
              of: _key('web-calendar-month-grid'),
              matching: find.byType(DecoratedBox),
              matchRoot: true))
          .where((box) => box.position == DecorationPosition.foreground);
      expect(overlays, isNotEmpty);
      for (final box in overlays) {
        expect((box.decoration as BoxDecoration).color, isNull);
      }
    });

    testWidgets('a wide window puts the panel beside the grid', (tester) async {
      await _pump(tester);

      expect(_key('web-calendar-split'), findsOneWidget);
      final grid = tester.getRect(_key('web-calendar-month-grid'));
      final panel = tester.getRect(_key('web-calendar-day-panel'));
      expect(panel.left, greaterThan(grid.right));
      expect(panel.width, 320);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('web-page-header')),
              matching: _key('web-calendar-period-controls')),
          findsOneWidget);
    });

    testWidgets('a 1024 px window moves the panel under the grid',
        (tester) async {
      await _pump(tester, window: const Size(1024, 768));

      expect(tester.takeException(), isNull);
      expect(_key('web-calendar-split'), findsNothing);
      final grid = tester.getRect(_key('web-calendar-month-grid'));
      final panel = tester.getRect(_key('web-calendar-day-panel'));
      expect(panel.top, greaterThan(grid.bottom));
      expect(panel.width, grid.width);
      // Every control stays inside the content area.
      for (final key in [
        'web-calendar-create',
        'web-calendar-refresh',
        'web-calendar-view-week',
        'web-calendar-today',
        'web-calendar-summary',
      ]) {
        expect(tester.getRect(_key(key)).right, lessThanOrEqualTo(1024),
            reason: key);
      }

      await _tap(tester, 'web-calendar-view-week');
      expect(tester.takeException(), isNull);
    });

    testWidgets('large text grows the cells instead of overflowing',
        (tester) async {
      await _pump(tester, window: const Size(1024, 768), textScale: 1.5);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(_key('web-calendar-day-2026-11-12')).height,
          greaterThan(112));

      await _tap(tester, 'web-calendar-view-week');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a narrow window keeps the phone Calendar', (tester) async {
      await _pump(tester, wide: false, window: const Size(390, 844));

      expect(_key('calendar-screen'), findsOneWidget);
      expect(_key('web-calendar-page'), findsNothing);
      // The phone still opens on its week.
      expect(
          tester
              .widget<CalendarScreen>(find.byType(CalendarScreen))
              .layoutBuilder,
          isNull);
      expect(_selected(tester, 'calendar-week-view'), isTrue);
    });
  });

  group('loading and errors', () {
    testWidgets('a failed first read shows the error with a retry',
        (tester) async {
      var fail = true;
      await _pump(tester, posts: () {
        if (fail) throw const ApiException('Server unavailable');
        return _posts();
      });

      expect(_key('calendar-error'), findsOneWidget);
      expect(_key('web-calendar-chip-p1'), findsNothing);
      fail = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(_key('calendar-error'), findsNothing);
      expect(_key('web-calendar-chip-p1'), findsOneWidget);
    });

    testWidgets('a failed refresh keeps the posts with the stale-data notice',
        (tester) async {
      var fail = false;
      await _pump(tester, posts: () {
        if (fail) throw const ApiException('Server unavailable');
        return _posts();
      });

      fail = true;
      await _tap(tester, 'web-calendar-refresh');
      expect(_key('calendar-error'), findsOneWidget);
      expect(find.textContaining('Showing data from'), findsOneWidget);
      expect(_key('web-calendar-chip-p1'), findsOneWidget);
    });
  });
}
