import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/calendar/calendar_screen.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/line_break_expectations.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart'
    show VideoEnglishFixture, videoEnglishOwner;

// Calendar per account set (2026-11-27): with two or more account sets the
// calendar shows one set at a time, and "create post" opens the composer on
// the set on screen.

const _platforms = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS'
];

final _revA = 'a' * 64;
final _revB = 'b' * 64;

SocialConnectionResult _account(
        String platform, String id, String revision, String name) =>
    SocialConnectionResult(
      platform: platform,
      connected: true,
      connectionId: id,
      connectionRevision: revision,
      displayName: name,
      externalAccountId: 'ext-$id',
      connectedAt: DateTime.utc(2026, 11, 1),
      directPostEnabled: platform == 'TIKTOK',
    );

final _shopA = _account('TIKTOK', 'c1', _revA, '@shop_a');
final _shopB = _account('TIKTOK', 'c2', _revB, '@shop_b');
final _instagramB = _account('INSTAGRAM_REELS', 'ig2', _revB, '@insta_b');

SocialAccountSet _set(int number, List<SocialConnectionResult> accounts,
        {String? name, bool locked = false, bool primary = false}) =>
    SocialAccountSet(
      setNumber: number,
      name: name,
      locked: locked,
      primary: primary,
      connections: [
        for (final platform in _platforms)
          accounts.where((a) => a.platform == platform).firstOrNull ??
              SocialConnectionResult(platform: platform, connected: false),
      ],
    );

SocialConnectionList _sets(List<SocialAccountSet> sets, {int limit = 2}) =>
    SocialConnectionList(
      (sets.where((s) => s.primary).firstOrNull ?? sets.first).connections,
      multiAccountEnabled: true,
      accountSetLimit: limit,
      accountSetMax: 3,
      accountSets: sets,
    );

List<SocialAccountSet> _twoSets() => [
      _set(1, [_shopA], name: 'Shop A', primary: true),
      _set(2, [_shopB, _instagramB], name: 'Shop B'),
    ];

// Tuesday 10 Nov 2026; the week view shows 9-15 Nov.
final _now = DateTime(2026, 11, 10, 9);

CalendarPostResult _post(String id, DateTime at,
        {int? accountSet, List<String> platforms = const ['TIKTOK']}) =>
    CalendarPostResult(
      id: id,
      caption: id,
      videoS3Key: 'uploads/$id.mp4',
      platforms: platforms,
      status: 'QUEUED',
      createdAt: at.subtract(const Duration(days: 1)),
      scheduledAt: at,
      accountSet: accountSet,
    );

/// Set 1 on the 12th, a post with no set number (the primary set) on the
/// 13th, and set 2 on the 15th.
List<CalendarPostResult> _posts() => [
      _post('post-set-1', DateTime(2026, 11, 12, 10), accountSet: 1),
      _post('post-no-set', DateTime(2026, 11, 13, 10)),
      _post('post-set-2', DateTime(2026, 11, 15, 10),
          accountSet: 2, platforms: const ['INSTAGRAM_REELS']),
    ];

Widget _app(Widget calendar,
    {Locale locale = const Locale('th'), double scale = 1}) {
  AppTheme.applyThemeMode(ThemeMode.light);
  return MaterialApp(
    locale: locale,
    theme: AppTheme.light,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
          disableAnimations: true, textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: Scaffold(body: calendar),
  );
}

CalendarScreen _calendar({
  required List<SocialConnectionResult> Function() connections,
  List<CalendarPostResult> Function()? posts,
  int refreshToken = 0,
  String? owner,
  CalendarAddPostForAccountSet? onAdd,
  Object? connectionsError,
  Future<void> Function()? onBuyMoreAccounts,
  ExtraAccountSetsStatus Function()? extras,
  Future<void> Function()? onOpenPlans,
}) =>
    CalendarScreen(
      now: () => _now,
      ownerUserId: owner,
      refreshToken: refreshToken,
      loadCalendarPosts: () async => (posts ?? _posts)(),
      loadSocialConnections: () async {
        if (connectionsError != null) throw connectionsError;
        return connections();
      },
      onAddPostForDateInAccountSet: onAdd ?? (_, __) {},
      onBuyMoreAccounts: onBuyMoreAccounts,
      loadExtraAccountSets: extras == null ? null : () async => extras(),
      onOpenPlans: onOpenPlans,
    );

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _pickSet(WidgetTester tester, int current, int next) async {
  await _tap(tester, _key('calendar-account-set-selector-$current'));
  expect(_key('calendar-account-set-sheet'), findsOneWidget);
  await _tap(tester, _key('calendar-account-set-$next'));
  expect(_key('calendar-account-set-selector-$next'), findsOneWidget);
}

String _dayLabel(WidgetTester tester, int day) => tester
    .widget<Semantics>(_key('calendar-day-2026-11-${day.toString().padLeft(2, '0')}'))
    .properties
    .label!;

String _summary(WidgetTester tester) =>
    tester.widget<Text>(_key('calendar-period-summary')).data!;

void _setView(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

// --- Composer -------------------------------------------------------------

class _ComposerFixture extends VideoEnglishFixture {
  _ComposerFixture(this.connections, this.readiness, {this.initialAccountSet}) {
    initialVideo = makeVideo('calendar-account-set.mp4');
  }

  final List<SocialConnectionResult> connections;
  final List<SocialPublishingConnectionReadiness> readiness;
  final int? initialAccountSet;
  final posts = <CreatePostRequest>[];

  TikTokPublishingOptionsResult _tikTokOptions(String id, String revision) =>
      TikTokPublishingOptionsResult(
          connectionId: id,
          creatorInfoRevision: revision,
          creatorInfo: const TikTokCreatorInfo(
              creatorAvatarUrl: 'https://example.test/a.png',
              creatorUsername: 'shop',
              creatorNickname: 'Shop',
              privacyLevelOptions: [TikTokPrivacyLevel.selfOnly],
              commentDisabled: false,
              duetDisabled: false,
              stitchDisabled: false,
              maxVideoPostDurationSec: 600));

  @override
  UploaderScreen screen() => UploaderScreen(
      fullScreen: true,
      draftStore: store,
      enableRevenueCatBilling: false,
      initialAccountSet: initialAccountSet,
      initialVideoPath: initialVideo!.path,
      initialVideoName: initialVideo!.name,
      initialVideoSizeBytes: initialVideo!.sizeBytes,
      initialVideoWidth: initialVideo!.width,
      initialVideoHeight: initialVideo!.height,
      initialVideoDurationSeconds: initialVideo!.durationSeconds,
      probePublishMedia: probeValidPublishMedia,
      loadSubscription: () async => quota,
      loadPostQuota: () async => quota,
      loadCaptionQuota: () async => const CaptionQuotaResult(
          plan: 'PRO',
          quota: RealClipCaptionQuota(
              limit: 120, usedThisMonth: 0, remainingThisMonth: 120)),
      loadSocialConnections: () async => connections,
      loadSocialPublishingReadiness: () async => readiness,
      loadTikTokDurationOptions: () async => _tikTokOptions('c1', _revA),
      loadTikTokAccountOptions: (id) async => _tikTokOptions(id, _revB),
      checkPublishingReadiness: () async {},
      createUpload: (_) async => const UploadResult(
          id: 'upload',
          videoS3Key: 'uploads/calendar-account-set/video.mp4',
          storageProvider: 'mock'),
      uploadVideoFile: (_, __) async {},
      createPost: (request) async {
        posts.add(request);
        return QueuedPostResult(
            id: 'post',
            videoS3Key: request.videoS3Key,
            platforms: request.platforms,
            status: 'QUEUED');
      });
}

SocialPublishingConnectionReadiness _ready(SocialConnectionResult account) =>
    SocialPublishingConnectionReadiness(
        platform: account.platform,
        state: SocialPublishingState.connected,
        connectionId: account.connectionId,
        connectionRevision: account.connectionRevision);

SocialPublishingReadinessList _readiness(List<SocialAccountSet> sets) =>
    SocialPublishingReadinessList(
      [
        for (final c in sets.firstWhere((s) => s.primary).connections)
          if (c.connected) _ready(c)
      ],
      accountSets: [
        for (final set in sets)
          SocialAccountSetReadiness(
              setNumber: set.setNumber,
              locked: set.locked,
              connections: [
                for (final c in set.connections)
                  if (c.connected) _ready(c)
              ]),
      ],
    );

Future<void> _openChannels(WidgetTester tester, _ComposerFixture fixture) async {
  addTearDown(fixture.dispose);
  _setView(tester, const Size(393, 852));
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  await fixture.mount(tester);
  await goToUploaderStep(tester, 1);
  await tester.enterText(_key('uploader-caption-field'), 'caption');
  await goToUploaderStep(tester, 2);
}

void main() {
  group('post answer accountSet', () {
    Map<String, Object?> json(Object? accountSet, {bool include = true}) => {
          'id': 'post-1',
          'caption': 'hello',
          'videoS3Key': 'uploads/a.mp4',
          'platforms': ['TIKTOK'],
          'status': 'QUEUED',
          'createdAt': '2026-11-27T10:00:00.000Z',
          if (include) 'accountSet': accountSet,
        };

    test('reads a set number from 1 to 10', () {
      for (final number in [1, 2, 10]) {
        expect(CalendarPostResult.fromJson(json(number)).accountSet, number);
        expect(PostSummaryResult.fromJson(json(number)).accountSet, number);
      }
    });

    test('a missing or null set number stays null', () {
      expect(CalendarPostResult.fromJson(json(null, include: false)).accountSet,
          isNull);
      expect(CalendarPostResult.fromJson(json(null)).accountSet, isNull);
      expect(PostSummaryResult.fromJson(json(null, include: false)).accountSet,
          isNull);
    });

    test('junk set numbers are ignored without failing the post', () {
      for (final junk in <Object?>[0, -1, 11, 2.0, '2', true, <int>[2], {}]) {
        final post = CalendarPostResult.fromJson(json(junk));
        expect(post.accountSet, isNull, reason: '$junk');
        expect(post.id, 'post-1');
      }
    });
  });

  group('calendar account selector', () {
    tearDown(() => AppTheme.applyThemeMode(ThemeMode.light));

    testWidgets('sets off or a single entry: no selector, calendar as before',
        (tester) async {
      _setView(tester, const Size(393, 1400));
      for (final connections in <List<SocialConnectionResult>>[
        [_shopA],
        SocialConnectionList([_shopA], accountSets: _twoSets()),
        _sets([_set(1, [_shopA], primary: true)], limit: 1),
      ]) {
        await tester.pumpWidget(_app(_calendar(
            connections: () => connections,
            // Only set 1 (or no set) is named, so there is one entry.
            posts: () => [
                  _post('post-set-1', DateTime(2026, 11, 12, 10),
                      accountSet: 1),
                  _post('post-no-set', DateTime(2026, 11, 13, 10)),
                  _post('post-other', DateTime(2026, 11, 14, 10)),
                ])));
        await tester.pumpAndSettle();
        expect(_key('calendar-account-set-card'), findsNothing);
        expect(_summary(tester), startsWith('สัปดาห์นี้ 3 โพสต์'));
        expect(_dayLabel(tester, 13), contains('มี 1 โพสต์'));
        expect(_dayLabel(tester, 14), contains('มี 1 โพสต์'));
        await tester.pumpWidget(const SizedBox.shrink());
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'two sets: the primary set is shown first and the sheet switches sets',
        (tester) async {
      _setView(tester, const Size(393, 1400));
      await tester.pumpWidget(_app(_calendar(connections: () => _sets(_twoSets()))));
      await tester.pumpAndSettle();

      expect(_key('calendar-account-set-card'), findsOneWidget);
      expect(_key('calendar-account-set-selector-1'), findsOneWidget);
      expect(
          find.descendant(
              of: _key('calendar-account-set-card'),
              matching: find.text('Shop A')),
          findsOneWidget);
      // The selector sits above the week/month row.
      expect(
          tester.getTopLeft(_key('calendar-account-set-card')).dy,
          lessThan(tester.getTopLeft(_key('calendar-week-view')).dy));

      // Set 1 plus the post without a set number; set 2's post is left out.
      expect(_summary(tester), startsWith('สัปดาห์นี้ 2 โพสต์'));
      expect(_dayLabel(tester, 12), contains('มี 1 โพสต์'));
      expect(_dayLabel(tester, 13), contains('มี 1 โพสต์'));
      expect(_dayLabel(tester, 15), contains('มี 0 โพสต์'));
      expect(find.text('post-set-1'), findsOneWidget);
      expect(find.text('post-set-2'), findsNothing);

      // An empty day after the set's last post has no next-post link, even
      // though set 2 posts later.
      await _tap(tester, _key('calendar-day-2026-11-14'));
      expect(_key('calendar-empty'), findsOneWidget);
      expect(find.textContaining('โพสต์ถัดไป'), findsNothing);

      // The sheet lists both sets and has no buying row.
      await _tap(tester, _key('calendar-account-set-selector-1'));
      expect(_key('calendar-account-set-1'), findsOneWidget);
      expect(_key('calendar-account-set-2'), findsOneWidget);
      expect(find.text('เลือกบัญชี'), findsOneWidget);
      await _tap(tester, _key('calendar-account-set-2'));

      expect(_key('calendar-account-set-selector-2'), findsOneWidget);
      expect(_summary(tester), startsWith('สัปดาห์นี้ 1 โพสต์'));
      expect(_dayLabel(tester, 12), contains('มี 0 โพสต์'));
      expect(_dayLabel(tester, 13), contains('มี 0 โพสต์'));
      expect(_dayLabel(tester, 15), contains('มี 1 โพสต์'));
      expect(find.textContaining('โพสต์ถัดไป 15 พ.ย.'), findsOneWidget);
      await _tap(tester, find.textContaining('โพสต์ถัดไป'));
      expect(find.text('post-set-2'), findsOneWidget);

      // Channel filters apply inside the set on screen.
      await _tap(tester, _key('calendar-filter-TIKTOK'));
      expect(_dayLabel(tester, 15), contains('มี 0 โพสต์'));
      await _tap(tester, _key('calendar-filter-INSTAGRAM_REELS'));
      expect(_dayLabel(tester, 15), contains('มี 1 โพสต์'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a set that only posts name gets its own entry',
        (tester) async {
      _setView(tester, const Size(393, 1400));
      await tester.pumpWidget(_app(_calendar(
          connections: () =>
              _sets([_set(1, [_shopA], name: 'Shop A', primary: true)],
                  limit: 1),
          posts: () => [
                _post('post-set-1', DateTime(2026, 11, 12, 10), accountSet: 1),
                _post('post-removed-set', DateTime(2026, 11, 13, 10),
                    accountSet: 4),
              ])));
      await tester.pumpAndSettle();

      expect(_key('calendar-account-set-selector-1'), findsOneWidget);
      expect(_dayLabel(tester, 13), contains('มี 0 โพสต์'));
      await _tap(tester, _key('calendar-account-set-selector-1'));
      expect(
          find.descendant(
              of: _key('calendar-account-set-4'), matching: find.text('บัญชี 4')),
          findsOneWidget);
      await _tap(tester, _key('calendar-account-set-4'));
      expect(_dayLabel(tester, 12), contains('มี 0 โพสต์'));
      expect(_dayLabel(tester, 13), contains('มี 1 โพสต์'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a connections failure keeps the calendar with every post',
        (tester) async {
      _setView(tester, const Size(393, 1400));
      await tester.pumpWidget(_app(_calendar(
          connections: () => _sets(_twoSets()),
          connectionsError: const ApiException('offline'))));
      await tester.pumpAndSettle();
      expect(_key('calendar-account-set-card'), findsNothing);
      expect(_key('calendar-error'), findsNothing);
      expect(_summary(tester), startsWith('สัปดาห์นี้ 3 โพสต์'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a set that is gone falls back to the primary set',
        (tester) async {
      _setView(tester, const Size(393, 1400));
      var sets = _sets(_twoSets());
      var posts = _posts();
      Widget build(int token) => _app(_calendar(
          connections: () => sets, posts: () => posts, refreshToken: token));
      await tester.pumpWidget(build(0));
      await tester.pumpAndSettle();
      await _pickSet(tester, 1, 2);

      sets = _sets([
        _set(1, [_shopA], name: 'Shop A', primary: true),
        _set(3, [], name: 'Shop C'),
      ]);
      posts = [for (final post in _posts()) if (post.accountSet != 2) post];
      await tester.pumpWidget(build(1));
      await tester.pumpAndSettle();
      expect(_key('calendar-account-set-selector-1'), findsOneWidget);
      expect(_summary(tester), startsWith('สัปดาห์นี้ 2 โพสต์'));
    });

    testWidgets('an owner change resets the set to the new primary set',
        (tester) async {
      _setView(tester, const Size(393, 1400));
      await tester.pumpWidget(
          _app(_calendar(connections: () => _sets(_twoSets()), owner: 'a')));
      await tester.pumpAndSettle();
      await _pickSet(tester, 1, 2);

      await tester.pumpWidget(_app(_calendar(
          owner: 'b',
          connections: () => _sets([
                _set(1, [_shopA], name: 'B one'),
                _set(2, [_shopB], name: 'B two', primary: true),
                _set(3, [_shopA], name: 'B three'),
              ], limit: 3))));
      await tester.pumpAndSettle();
      // The new member's primary set, not the set picked before.
      expect(_key('calendar-account-set-selector-2'), findsOneWidget);
      expect(find.text('B two'), findsOneWidget);
      // Posts without a set number count for that primary set.
      expect(_dayLabel(tester, 13), contains('มี 1 โพสต์'));
    });

    testWidgets('create post passes the set on screen', (tester) async {
      _setView(tester, const Size(393, 1400));
      final calls = <(DateTime, int?)>[];
      await tester.pumpWidget(_app(_calendar(
          connections: () => _sets(_twoSets()),
          onAdd: (date, set) => calls.add((date, set)))));
      await tester.pumpAndSettle();

      await _tap(tester, _key('calendar-add-post'));
      expect(calls, [(DateTime(2026, 11, 12), 1)]);

      await _pickSet(tester, 1, 2);
      await _tap(tester, _key('calendar-add-post'));
      // The empty day's own action passes the same set.
      await _tap(tester, _key('calendar-day-2026-11-11'));
      await _tap(tester, find.text('สร้างโพสต์ในวันที่เลือก'));
      expect(calls.skip(1), [
        (DateTime(2026, 11, 12), 2),
        (DateTime(2026, 11, 11), 2),
      ]);
    });

    testWidgets('create post passes no set while sets are off',
        (tester) async {
      _setView(tester, const Size(393, 1400));
      final calls = <(DateTime, int?)>[];
      await tester.pumpWidget(_app(_calendar(
          connections: () => [_shopA],
          onAdd: (date, set) => calls.add((date, set)))));
      await tester.pumpAndSettle();
      await _tap(tester, _key('calendar-add-post'));
      expect(calls, [(DateTime(2026, 11, 12), null)]);
    });

    for (final (locale, size) in [
      (const Locale('th'), const Size(320, 700)),
      (const Locale('en'), const Size(360, 780)),
    ]) {
      testWidgets(
          '${locale.languageCode} selector and sheet fit ${size.width.toInt()}dp at 2x',
          (tester) async {
        _setView(tester, size);
        await tester.pumpWidget(_app(
            _calendar(
                connections: () => _sets([
                      _set(1, [_shopA],
                          name: 'ร้านค้าหลักของฉันที่ขายดีที่สุด',
                          primary: true),
                      _set(2, [_shopB, _instagramB]),
                      _set(3, [], locked: true),
                    ], limit: 2)),
            locale: locale,
            scale: 2));
        await tester.pumpAndSettle();
        expect(_key('calendar-account-set-card'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _pickSet(tester, 1, 3);
        expect(_key('calendar-account-set-selected-locked'), findsOneWidget);
        await _pickSet(tester, 3, 2);
        expect(tester.takeException(), isNull);
      });
    }
  });

  // Buying more accounts from the calendar (owner, 2026-12-13): a member who
  // may buy another account sees the account card even with one account,
  // like Connect channels, and the account sheet ends with a buy row that
  // says what an account holds. The row opens Connect channels' purchase
  // (the shell's [CalendarScreen.onBuyMoreAccounts]); the website, which
  // cannot sell, says to buy in the mobile app instead.
  group('buying more accounts from the calendar', () {
    tearDown(() {
      AppTheme.applyThemeMode(ThemeMode.light);
      PostDeeLayout.debugIsWebOverride = null;
    });

    SocialConnectionList oneSet({bool purchasable = true}) =>
        SocialConnectionList(
          _set(1, [_shopA], primary: true).connections,
          multiAccountEnabled: true,
          accountSetLimit: 1,
          accountSetMax: 10,
          accountSets: [_set(1, [_shopA], name: 'Shop A', primary: true)],
          accountSetIncluded: 1,
          accountSetBought: 0,
          extraSetsPurchasable: purchasable,
        );

    SocialConnectionList twoSets({bool purchasable = true}) =>
        SocialConnectionList(
          _twoSets().first.connections,
          multiAccountEnabled: true,
          accountSetLimit: 2,
          accountSetMax: 10,
          accountSets: _twoSets(),
          accountSetIncluded: 1,
          accountSetBought: 1,
          extraSetsPurchasable: purchasable,
        );

    // Set 1, no set and another post without a set: all of them belong to
    // the one account.
    List<CalendarPostResult> oneSetPosts() => [
          _post('post-set-1', DateTime(2026, 11, 12, 10), accountSet: 1),
          _post('post-no-set', DateTime(2026, 11, 13, 10)),
          _post('post-other', DateTime(2026, 11, 14, 10)),
        ];

    testWidgets(
        'one account that can buy: the card shows, every post stays and '
        'the sheet offers more accounts', (tester) async {
      _setView(tester, const Size(393, 1400));
      var connections = oneSet();
      var reads = 0;
      var buys = 0;
      await tester.pumpWidget(_app(_calendar(
          connections: () {
            reads++;
            return connections;
          },
          posts: oneSetPosts,
          onBuyMoreAccounts: () async {
            buys++;
            connections = twoSets(purchasable: false);
          })));
      await tester.pumpAndSettle();

      expect(_key('calendar-account-set-card'), findsOneWidget);
      expect(_key('calendar-account-set-selector-1'), findsOneWidget);
      expect(
          find.descendant(
              of: _key('calendar-account-set-card'),
              matching: find.text('Shop A')),
          findsOneWidget);
      expect(_key('calendar-account-set-selector-channel-on-TIKTOK'),
          findsOneWidget);
      // One account: the calendar still shows every post.
      expect(_summary(tester), startsWith('สัปดาห์นี้ 3 โพสต์'));
      expect(_dayLabel(tester, 14), contains('มี 1 โพสต์'));

      await _tap(tester, _key('calendar-account-set-selector-1'));
      expect(find.text('เลือกบัญชี'), findsOneWidget);
      expect(_key('calendar-account-set-1'), findsOneWidget);
      expect(_key('calendar-account-set-buy'), findsOneWidget);
      expect(
          find.descendant(
              of: _key('calendar-account-set-buy'),
              matching: findDisplayText('ซื้อบัญชีเพิ่ม')),
          findsOneWidget);
      expect(
          find.descendant(
              of: _key('calendar-account-set-buy'),
              matching:
                  findDisplayText('แต่ละบัญชีมีช่องทางและปฏิทินโพสต์ของตัวเอง')),
          findsOneWidget);
      final semantics = tester.ensureSemantics();
      expect(tester.getSemantics(_key('calendar-account-set-buy')).label,
          contains('แต่ละบัญชีมีช่องทาง'));
      semantics.dispose();

      final readsBefore = reads;
      await _tap(tester, _key('calendar-account-set-buy'));
      expect(buys, 1);
      expect(_key('calendar-account-set-sheet'), findsNothing);
      // The accounts are read again: the bought account is on the calendar.
      expect(reads, greaterThan(readsBefore));
      expect(_key('calendar-account-set-selector-1'), findsOneWidget);
      await _tap(tester, _key('calendar-account-set-selector-1'));
      expect(_key('calendar-account-set-2'), findsOneWidget);
      // At the most accounts there is nothing more to buy.
      expect(_key('calendar-account-set-buy'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'one account that cannot buy, or a screen without the purchase, '
        'shows no card', (tester) async {
      _setView(tester, const Size(393, 1400));
      for (final (connections, canOpen) in [
        (oneSet(purchasable: false), true),
        (oneSet(), false),
      ]) {
        await tester.pumpWidget(_app(_calendar(
            connections: () => connections,
            posts: oneSetPosts,
            onBuyMoreAccounts: canOpen ? () async {} : null)));
        await tester.pumpAndSettle();
        expect(_key('calendar-account-set-card'), findsNothing);
        expect(_summary(tester), startsWith('สัปดาห์นี้ 3 โพสต์'));
        await tester.pumpWidget(const SizedBox.shrink());
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('two accounts that can buy more list the buy row last',
        (tester) async {
      _setView(tester, const Size(393, 1400));
      var buys = 0;
      await tester.pumpWidget(_app(_calendar(
          connections: twoSets, onBuyMoreAccounts: () async => buys++)));
      await tester.pumpAndSettle();
      // Two accounts: one at a time, as before.
      expect(_summary(tester), startsWith('สัปดาห์นี้ 2 โพสต์'));
      await _tap(tester, _key('calendar-account-set-selector-1'));
      expect(_key('calendar-account-set-2'), findsOneWidget);
      expect(_key('calendar-account-set-buy'), findsOneWidget);
      expect(
          tester.getTopLeft(_key('calendar-account-set-buy')).dy,
          greaterThan(
              tester.getTopLeft(_key('calendar-account-set-2')).dy));
      // Picking an account still switches the calendar, without buying.
      await _tap(tester, _key('calendar-account-set-2'));
      expect(_key('calendar-account-set-selector-2'), findsOneWidget);
      expect(buys, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the website says to buy in the mobile app', (tester) async {
      PostDeeLayout.debugIsWebOverride = true;
      _setView(tester, const Size(393, 1400));
      await tester.pumpWidget(
          _app(_calendar(connections: oneSet, posts: oneSetPosts)));
      await tester.pumpAndSettle();
      expect(_key('calendar-account-set-card'), findsOneWidget);
      await _tap(tester, _key('calendar-account-set-selector-1'));
      await _tap(tester, _key('calendar-account-set-buy'));
      expect(
          findDisplayText(
              'ซื้อชุดบัญชีเพิ่มได้ในแอปมือถือ ชุดที่ซื้อไว้ใช้บนเว็บนี้ได้เลย'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final (locale, size, buy, detail) in [
      (
        const Locale('th'),
        const Size(320, 700),
        'ซื้อบัญชีเพิ่ม',
        'แต่ละบัญชีมีช่องทางและปฏิทินโพสต์ของตัวเอง'
      ),
      (
        const Locale('en'),
        const Size(360, 780),
        'Buy more accounts',
        'Each account has its own channels and post calendar'
      ),
    ]) {
      testWidgets(
          '${locale.languageCode} buy row fits ${size.width.toInt()}dp at 2x',
          (tester) async {
        _setView(tester, size);
        await tester.pumpWidget(_app(
            _calendar(
                connections: oneSet,
                posts: oneSetPosts,
                onBuyMoreAccounts: () async {}),
            locale: locale,
            scale: 2));
        await tester.pumpAndSettle();
        await _tap(tester, _key('calendar-account-set-selector-1'));
        await tester.ensureVisible(_key('calendar-account-set-buy'));
        await tester.pumpAndSettle();
        expect(
            find.descendant(
                of: _key('calendar-account-set-buy'),
                matching: findDisplayText(buy)),
            findsOneWidget);
        expect(
            find.descendant(
                of: _key('calendar-account-set-buy'),
                matching: findDisplayText(detail)),
            findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  // Owner 2026-12-13: a Business member whose plan came from the admin
  // console (not bought in the store) saw no account card, because only a
  // member who may buy now saw it. Every Pro and Business member sees it;
  // one who has not paid is sent to buy a plan first.
  group('a plan that may hold more accounts but was not paid for', () {
    tearDown(() {
      AppTheme.applyThemeMode(ThemeMode.light);
      PostDeeLayout.debugIsWebOverride = null;
    });

    SocialConnectionList oneSet() => SocialConnectionList(
          _set(1, [_shopA], primary: true).connections,
          multiAccountEnabled: true,
          accountSetLimit: 1,
          accountSetMax: 10,
          accountSets: [_set(1, [_shopA], name: 'Shop A', primary: true)],
          accountSetIncluded: 1,
          accountSetBought: 0,
        );

    // What GET /billing/extra-account-sets says: maxBoughtSets follows the
    // plan in use (Business 5, Pro 1, Starter and Basic 0).
    ExtraAccountSetsStatus extras(ExtraAccountSetsIneligibleReason reason,
            {int maxBought = 5}) =>
        ExtraAccountSetsStatus(
            enabled: true,
            ineligibleReason: reason,
            maxBoughtSets: maxBought,
            maxSets: 1 + maxBought);

    List<CalendarPostResult> oneSetPosts() => [
          _post('post-set-1', DateTime(2026, 11, 12, 10), accountSet: 1),
          _post('post-no-set', DateTime(2026, 11, 13, 10)),
          _post('post-other', DateTime(2026, 11, 14, 10)),
        ];

    for (final (plan, maxBought) in [('Business', 5), ('Pro', 1)]) {
      testWidgets(
          '$plan without payment: the card shows and the sheet sends to the '
          'plans first', (tester) async {
        _setView(tester, const Size(393, 1400));
        var reads = 0;
        var plans = 0;
        var buys = 0;
        await tester.pumpWidget(_app(_calendar(
            connections: () {
              reads++;
              return oneSet();
            },
            posts: oneSetPosts,
            extras: () => extras(ExtraAccountSetsIneligibleReason.trialOnly,
                maxBought: maxBought),
            onBuyMoreAccounts: () async => buys++,
            onOpenPlans: () async => plans++)));
        await tester.pumpAndSettle();

        expect(_key('calendar-account-set-card'), findsOneWidget);
        expect(_key('calendar-account-set-selector-1'), findsOneWidget);
        // One account: the calendar still shows every post.
        expect(_summary(tester), startsWith('สัปดาห์นี้ 3 โพสต์'));

        await _tap(tester, _key('calendar-account-set-selector-1'));
        expect(_key('calendar-account-set-1'), findsOneWidget);
        expect(_key('calendar-account-set-buy'), findsNothing);
        expect(
            find.descendant(
                of: _key('calendar-account-set-plan-first'),
                matching:
                    findDisplayText('ซื้อแพ็กเกจก่อน แล้วซื้อบัญชีเพิ่มได้')),
            findsOneWidget);
        expect(
            find.descendant(
                of: _key('calendar-account-set-plan-first'),
                matching: findDisplayText(
                    'แพ็กเกจที่ยังไม่ได้ชำระเงินซื้อบัญชีเพิ่มไม่ได้')),
            findsOneWidget);

        final before = reads;
        await _tap(tester, _key('calendar-account-set-plan-first'));
        expect(plans, 1);
        expect(buys, 0);
        expect(_key('calendar-account-set-sheet'), findsNothing);
        // Back from the plans: the accounts are read again.
        expect(reads, greaterThan(before));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
        'a trial of a plan that cannot buy, Basic, Starter, a closed sale '
        'or a failed read shows no card', (tester) async {
      _setView(tester, const Size(393, 1400));
      for (final load in <ExtraAccountSetsStatus Function()>[
        () => extras(ExtraAccountSetsIneligibleReason.trialOnly, maxBought: 0),
        () => extras(ExtraAccountSetsIneligibleReason.basicPlan, maxBought: 0),
        () => extras(ExtraAccountSetsIneligibleReason.planLimit, maxBought: 0),
        () => extras(ExtraAccountSetsIneligibleReason.salesClosed),
        () => throw StateError('offline'),
      ]) {
        await tester.pumpWidget(_app(_calendar(
            connections: oneSet,
            posts: oneSetPosts,
            extras: load,
            onBuyMoreAccounts: () async {},
            onOpenPlans: () async {})));
        await tester.pumpAndSettle();
        expect(_key('calendar-account-set-card'), findsNothing);
        expect(_summary(tester), startsWith('สัปดาห์นี้ 3 โพสต์'));
        await tester.pumpWidget(const SizedBox.shrink());
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'the buy status is read only for one account that cannot buy',
        (tester) async {
      _setView(tester, const Size(393, 1400));
      var statusReads = 0;
      ExtraAccountSetsStatus counted() {
        statusReads++;
        return extras(ExtraAccountSetsIneligibleReason.trialOnly);
      }

      for (final connections in [
        SocialConnectionList(
          _set(1, [_shopA], primary: true).connections,
          multiAccountEnabled: true,
          accountSetLimit: 1,
          accountSetMax: 10,
          accountSets: [_set(1, [_shopA], name: 'Shop A', primary: true)],
          accountSetIncluded: 1,
          accountSetBought: 0,
          extraSetsPurchasable: true,
        ),
        SocialConnectionList(
          _twoSets().first.connections,
          multiAccountEnabled: true,
          accountSetLimit: 2,
          accountSetMax: 10,
          accountSets: _twoSets(),
          accountSetIncluded: 1,
          accountSetBought: 1,
        ),
      ]) {
        await tester.pumpWidget(_app(_calendar(
            connections: () => connections,
            extras: counted,
            onBuyMoreAccounts: () async {},
            onOpenPlans: () async {})));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox.shrink());
      }
      expect(statusReads, 0);

      await tester.pumpWidget(_app(_calendar(
          connections: oneSet,
          extras: counted,
          onOpenPlans: () async {})));
      await tester.pumpAndSettle();
      expect(statusReads, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the website says plans are bought in the mobile app',
        (tester) async {
      PostDeeLayout.debugIsWebOverride = true;
      _setView(tester, const Size(393, 1400));
      await tester.pumpWidget(_app(_calendar(
          connections: oneSet,
          posts: oneSetPosts,
          extras: () => extras(ExtraAccountSetsIneligibleReason.trialOnly))));
      await tester.pumpAndSettle();
      expect(_key('calendar-account-set-card'), findsOneWidget);
      await _tap(tester, _key('calendar-account-set-selector-1'));
      await _tap(tester, _key('calendar-account-set-plan-first'));
      expect(
          findDisplayText(
              'สมัครหรือเปลี่ยนแพ็กเกจได้ในแอปมือถือ แพ็กเกจที่สมัครไว้ใช้บนเว็บนี้ได้เลย'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final (locale, size, label, detail) in [
      (
        const Locale('th'),
        const Size(320, 700),
        'ซื้อแพ็กเกจก่อน แล้วซื้อบัญชีเพิ่มได้',
        'แพ็กเกจที่ยังไม่ได้ชำระเงินซื้อบัญชีเพิ่มไม่ได้'
      ),
      (
        const Locale('en'),
        const Size(360, 780),
        'Buy a plan first to buy more accounts',
        'A plan you have not paid for cannot buy more accounts'
      ),
    ]) {
      testWidgets(
          '${locale.languageCode} plan-first row fits '
          '${size.width.toInt()}dp at 2x', (tester) async {
        _setView(tester, size);
        await tester.pumpWidget(_app(
            _calendar(
                connections: oneSet,
                posts: oneSetPosts,
                extras: () =>
                    extras(ExtraAccountSetsIneligibleReason.trialOnly),
                onOpenPlans: () async {}),
            locale: locale,
            scale: 2));
        await tester.pumpAndSettle();
        await _tap(tester, _key('calendar-account-set-selector-1'));
        await tester.ensureVisible(_key('calendar-account-set-plan-first'));
        await tester.pumpAndSettle();
        for (final text in [label, detail]) {
          expect(
              find.descendant(
                  of: _key('calendar-account-set-plan-first'),
                  matching: findDisplayText(text)),
              findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('composer started from the calendar', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      PostDeeAuthSessionStore.instance.signIn(
          const AuthSession(userId: videoEnglishOwner, idToken: 'fake-token'));
    });
    tearDown(() {
      PostDeeAuthSessionStore.instance.clear();
      AppTheme.applyThemeMode(ThemeMode.light);
    });

    List<SocialAccountSet> sets() => [
          ..._twoSets(),
          _set(3, [_shopA], locked: true),
        ];

    testWidgets('starts on the calendar set and posts to it', (tester) async {
      final fixture = _ComposerFixture(_sets(sets()), _readiness(sets()),
          initialAccountSet: 2);
      await _openChannels(tester, fixture);
      expect(_key('uploader-account-set-selector-2'), findsOneWidget);
      expect(_key('uploader-platform-INSTAGRAM_REELS'), findsOneWidget);
      await _tap(tester, _key('uploader-platform-INSTAGRAM_REELS'));
      await _tap(tester, _key('uploader-platform-settings-INSTAGRAM_REELS'));
      await _tap(tester, _key('uploader-platform-settings-save'));
      await goToUploaderStep(tester, 3);
      await _tap(tester, _key('publish-review-confirm'));
      expect(fixture.posts.single.accountSet, 2);
    });

    for (final (label, initial) in [('locked', 3), ('gone', 7), ('none', null)]) {
      testWidgets('a $label calendar set starts on the primary set',
          (tester) async {
        final fixture = _ComposerFixture(_sets(sets()), _readiness(sets()),
            initialAccountSet: initial);
        await _openChannels(tester, fixture);
        expect(_key('uploader-account-set-selector-1'), findsOneWidget);
        expect(_key('uploader-platform-INSTAGRAM_REELS'), findsNothing);
      });
    }
  });
}
