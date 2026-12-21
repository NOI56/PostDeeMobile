import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/core/theme/theme_controller.dart';
import 'package:postdee_mobile/features/platforms/social_platform_logo.dart';
import 'package:postdee_mobile/features/shared/postdee_time_zone_note.dart';
import 'package:postdee_mobile/features/web/web_calendar_page.dart';
import 'package:postdee_mobile/features/web/web_calendar_view_memory.dart';
import 'package:postdee_mobile/features/web/web_shell_scope.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The website Calendar's polish from the competitor study (2026-12-22): the
// day panel beside the grid on laptop windows, a hover "+" on days that can
// take a post, channel logos and status styles in the day chips, the time
// zone line in the header, and the remembered month or week view.

// Tuesday 10 Nov 2026.
final _now = DateTime(2026, 11, 10, 9);

CalendarPostResult _post(
  String id,
  DateTime at, {
  String status = 'QUEUED',
  List<String> platforms = const ['TIKTOK'],
  String? caption,
}) {
  final finished = status == 'PUBLISHED' || status == 'FAILED';
  return CalendarPostResult(
    id: id,
    caption: caption ?? 'Caption $id',
    videoS3Key: 'uploads/$id.mp4',
    platforms: platforms,
    status: status,
    createdAt: at.subtract(const Duration(days: 2)),
    scheduledAt: at,
    publishedAt: finished ? at : null,
  );
}

/// One post per state, each on its own day.
List<CalendarPostResult> _posts() => [
      _post('waiting', DateTime(2026, 11, 12, 10),
          platforms: const ['TIKTOK', 'YOUTUBE_SHORTS']),
      _post('sending', DateTime(2026, 11, 10, 8), status: 'PUBLISHING'),
      _post('sent', DateTime(2026, 11, 9, 14),
          status: 'PUBLISHED', platforms: const ['YOUTUBE_SHORTS']),
      _post('failed', DateTime(2026, 11, 11, 18),
          status: 'FAILED', platforms: const ['INSTAGRAM_REELS']),
      _post('many', DateTime(2026, 11, 20, 9),
          platforms: const ['FACEBOOK_REELS', 'TIKTOK', 'INSTAGRAM_REELS'],
          caption: 'Weekend sale on every dress in the shop, '
              'with free delivery for orders over the minimum'),
    ];

class _Calls {
  final composer = <({DateTime? date, int? accountSet})>[];
}

Future<_Calls> _pump(
  WidgetTester tester, {
  Size window = const Size(1440, 900),
  Locale locale = const Locale('en'),
}) async {
  PostDeeLayout.debugIsWebOverride = true;
  WebCalendarPage.debugNow = () => _now;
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
  final screenKey = GlobalKey(debugLabel: 'web-calendar-polish');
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
    loadCalendarPosts: () async => _posts(),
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
  await tester.pumpAndSettle();
  return calls;
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<TestGesture> _hover(WidgetTester tester, Finder target) async {
  final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await gesture.addPointer(location: Offset.zero);
  addTearDown(gesture.removePointer);
  await gesture.moveTo(tester.getCenter(target));
  await tester.pumpAndSettle();
  return gesture;
}

double _createOpacity(WidgetTester tester, String day) =>
    tester.widget<Opacity>(_key('web-calendar-create-$day')).opacity;

ShapeBorder _chipShape(WidgetTester tester, String id) => tester
    .widget<Material>(find
        .descendant(
            of: _key('web-calendar-chip-$id'), matching: find.byType(Material))
        .first)
    .shape!;

Color _chipColor(WidgetTester tester, String id) => tester
    .widget<Material>(find
        .descendant(
            of: _key('web-calendar-chip-$id'), matching: find.byType(Material))
        .first)
    .color!;

bool? _selected(WidgetTester tester, String key) => tester
    .widget<Semantics>(find
        .descendant(
            of: _key(key), matching: find.byType(Semantics), matchRoot: true)
        .first)
    .properties
    .selected;

BorderSide _chipOutline(WidgetTester tester, String id) =>
    (_chipShape(tester, id) as RoundedRectangleBorder).side;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    WebCalendarViewMemory.debugReset();
  });
  tearDown(WebCalendarViewMemory.debugReset);

  group('laptop windows', () {
    for (final window in const [Size(1280, 800), Size(1366, 768)]) {
      testWidgets(
          'a ${window.width.toInt()} px window keeps the day panel '
          'beside the grid', (tester) async {
        await _pump(tester, window: window);

        expect(tester.takeException(), isNull);
        expect(_key('web-calendar-split'), findsOneWidget);
        final grid = tester.getRect(_key('web-calendar-month-grid'));
        final panel = tester.getRect(_key('web-calendar-day-panel'));
        expect(panel.left, greaterThan(grid.right));
        expect(panel.right, lessThanOrEqualTo(window.width));
        // Seven columns still have room for a chip.
        expect(grid.width / 7, greaterThan(90));

        await tester.tap(_key('web-calendar-view-week'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(_key('web-calendar-split'), findsOneWidget);
      });
    }

    testWidgets('a 1280 px window narrows the panel, a 1440 px one does not',
        (tester) async {
      await _pump(tester, window: const Size(1280, 800));
      expect(tester.getSize(_key('web-calendar-day-panel')).width, 280);

      await _pump(tester);
      expect(tester.getSize(_key('web-calendar-day-panel')).width, 320);
    });

    testWidgets('a 1024 px window still puts the panel under the grid',
        (tester) async {
      await _pump(tester, window: const Size(1024, 768));

      expect(tester.takeException(), isNull);
      expect(_key('web-calendar-split'), findsNothing);
      expect(tester.getRect(_key('web-calendar-day-panel')).top,
          greaterThan(tester.getRect(_key('web-calendar-month-grid')).bottom));
    });
  });

  group('create from the grid', () {
    testWidgets('hovering a day from today on shows "+" for that day',
        (tester) async {
      final calls = await _pump(tester);

      // Hidden until the pointer is over the day.
      expect(_createOpacity(tester, '2026-11-20'), 0);
      expect(
          tester
              .widget<IgnorePointer>(find
                  .ancestor(
                      of: _key('web-calendar-create-2026-11-20'),
                      matching: find.byType(IgnorePointer))
                  .first)
              .ignoring,
          isTrue);
      // Today has one; a day that has passed has none.
      expect(_key('web-calendar-create-2026-11-10'), findsOneWidget);
      expect(_key('web-calendar-create-2026-11-09'), findsNothing);
      expect(_key('web-calendar-create-2026-11-03'), findsNothing);

      await _hover(tester, _key('web-calendar-day-2026-11-20'));
      expect(_createOpacity(tester, '2026-11-20'), 1);
      expect(_createOpacity(tester, '2026-11-19'), 0);
      expect(find.byTooltip('Create post for 20 Nov'), findsOneWidget);

      await tester.tap(_key('web-calendar-create-2026-11-20'));
      await tester.pumpAndSettle();
      expect(calls.composer.single,
          (date: DateTime(2026, 11, 20), accountSet: null));
      expect(_selected(tester, 'web-calendar-day-2026-11-20'), isTrue);
    });

    testWidgets('the Thai "+" names the day', (tester) async {
      await _pump(tester, locale: const Locale('th'));

      await _hover(tester, _key('web-calendar-day-2026-11-20'));
      expect(find.byTooltip('สร้างโพสต์สำหรับ 20 พ.ย.'), findsOneWidget);
    });

    testWidgets('a click anywhere in the cell selects the day', (tester) async {
      final calls = await _pump(tester);

      final cell = tester.getRect(_key('web-calendar-day-2026-11-18'));
      await tester.tapAt(cell.bottomLeft + const Offset(6, -6));
      await tester.pumpAndSettle();
      expect(_selected(tester, 'web-calendar-day-2026-11-18'), isTrue);
      expect(calls.composer, isEmpty);
    });

    testWidgets(
        'the keyboard reaches the "+" and a screen reader has it as '
        'an action of the day', (tester) async {
      final calls = await _pump(tester);

      final icon = find.descendant(
          of: _key('web-calendar-create-2026-11-21'),
          matching: find.byIcon(Icons.add_rounded));
      Focus.of(tester.element(icon)).requestFocus();
      await tester.pumpAndSettle();
      expect(_createOpacity(tester, '2026-11-21'), 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(calls.composer.single.date, DateTime(2026, 11, 21));

      final actions = tester
          .getSemantics(_key('web-calendar-day-2026-11-22'))
          .getSemanticsData()
          .customSemanticsActionIds;
      expect(actions, isNotNull);
      expect(actions, hasLength(1));
      expect(CustomSemanticsAction.getAction(actions!.single)!.label,
          'Create post for 22 Nov');
      expect(
          tester
              .getSemantics(_key('web-calendar-day-2026-11-03'))
              .getSemanticsData()
              .customSemanticsActionIds,
          anyOf(isNull, isEmpty));
    });
  });

  group('day chips', () {
    testWidgets('show the channel logos, with +N past the slots',
        (tester) async {
      await _pump(tester);

      for (final platform in ['TIKTOK', 'YOUTUBE_SHORTS']) {
        expect(
            find.descendant(
                of: _key('web-calendar-chip-waiting'),
                matching: _key('web-calendar-chip-waiting-$platform')),
            findsOneWidget);
      }
      // Three channels in a month chip: one logo and "+2".
      expect(
          find.descendant(
              of: _key('web-calendar-chip-many'),
              matching: find.byType(SocialPlatformLogo)),
          findsOneWidget);
      expect(
          tester
              .widget<Text>(_key('web-calendar-chip-many-more-channels'))
              .data,
          '+2');
      // The time and caption stay.
      expect(
          tester.getSemantics(_key('web-calendar-chip-many')).label,
          allOf(contains('09:00'), contains('Weekend sale'),
              contains('Facebook')));
    });

    testWidgets('a hover shows the time, status word and caption start',
        (tester) async {
      await _pump(tester);

      final tooltip =
          tester.widget<Tooltip>(_key('web-calendar-chip-many-tooltip'));
      expect(tooltip.message, startsWith('09:00'));
      expect(tooltip.message, contains('Scheduled'));
      expect(tooltip.message, contains('Weekend sale on every dress'));
      expect(
          tester
              .widget<Tooltip>(_key('web-calendar-chip-failed-tooltip'))
              .message,
          contains('Failed'));
    });

    testWidgets(
        'the four states differ by more than colour and failed '
        'stands out', (tester) async {
      await _pump(tester);

      final styles = {
        for (final id in ['waiting', 'sending', 'sent', 'failed'])
          id: (_chipColor(tester, id), _chipOutline(tester, id)),
      };
      expect(styles.values.toSet(), hasLength(4));
      expect(styles['waiting']!.$1, AppTheme.statusWaitingBackground);
      expect(styles['sent']!.$1, AppTheme.statusDoneBackground);
      expect(styles['sent']!.$2, BorderSide.none);
      // Sending is an outlined chip, sent a filled one.
      expect(styles['sending']!.$1, AppTheme.glass);
      expect(styles['sending']!.$2.color, AppTheme.statusDoneInk);
      // Failed: red fill and the only red outline.
      expect(styles['failed']!.$1, AppTheme.statusProblemBackground);
      expect(styles['failed']!.$2.color, AppTheme.statusProblemInk);
      expect(
          styles['failed']!.$2.width, greaterThan(styles['sending']!.$2.width));
    });

    testWidgets('week chips name the status in words', (tester) async {
      await _pump(tester);

      await tester.tap(_key('web-calendar-view-week'));
      await tester.pumpAndSettle();
      final words = {
        for (final id in ['waiting', 'sending', 'failed'])
          id: tester.widget<Text>(_key('web-calendar-chip-$id-status')).data,
      };
      expect(words, {
        'waiting': 'Scheduled',
        'sending': 'Sending',
        'failed': 'Failed',
      });
    });
  });

  group('header', () {
    for (final locale in const [Locale('th'), Locale('en')]) {
      testWidgets('names the time zone once (${locale.languageCode})',
          (tester) async {
        for (final window in const [Size(1440, 900), Size(1024, 768)]) {
          await _pump(tester, window: window, locale: locale);
          final context = tester.element(_key('web-calendar-page'));
          final note = postDeeLocalTimeZoneNote(context, now: _now);
          expect(find.text(note), findsOneWidget);
          expect(
              find.descendant(
                  of: find.byKey(const ValueKey('web-page-header')),
                  matching: _key('web-calendar-time-zone')),
              findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      });
    }
  });

  group('remembered view', () {
    testWidgets('opens on the month by default', (tester) async {
      await _pump(tester);
      expect(_key('web-calendar-month-grid'), findsOneWidget);
    });

    testWidgets('remembers the week and opens on it next time', (tester) async {
      await _pump(tester);
      await tester.tap(_key('web-calendar-view-week'));
      await tester.pumpAndSettle();
      final preferences = await SharedPreferences.getInstance();
      expect(
          preferences.getString(WebCalendarViewMemory.preferenceKey), 'week');

      // A new visit to the page, from the stored value.
      WebCalendarViewMemory.debugReset();
      await tester.pumpWidget(const SizedBox());
      await _pump(tester);
      expect(_key('web-calendar-week-grid'), findsOneWidget);

      await tester.tap(_key('web-calendar-view-month'));
      await tester.pumpAndSettle();
      expect(
          preferences.getString(WebCalendarViewMemory.preferenceKey), 'month');
    });

    testWidgets('a stored week opens the week', (tester) async {
      SharedPreferences.setMockInitialValues(
          {WebCalendarViewMemory.preferenceKey: 'week'});
      await _pump(tester);
      expect(_key('web-calendar-week-grid'), findsOneWidget);
    });
  });
}
