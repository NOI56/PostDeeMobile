import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/stats/post_stats_screen.dart';

// Post stats per account set (2026-12-02): with two or more account sets the
// stats screen starts on every account together (the number Home shows) and
// can show one account ("บัญชี 2") at a time. Every choice is a button in
// sight ("ดูยอดของบัญชี": "ทุกบัญชี", then each account by name), so a new
// member sees that the accounts can be shown one by one.

const _platforms = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS'
];

SocialConnectionResult _account(String platform, String id, String name) =>
    SocialConnectionResult(
      platform: platform,
      connected: true,
      connectionId: id,
      displayName: name,
      externalAccountId: 'ext-$id',
      connectedAt: DateTime.utc(2026, 11, 1),
    );

SocialAccountSet _set(int number, List<SocialConnectionResult> accounts,
        {String? name, bool primary = false}) =>
    SocialAccountSet(
      setNumber: number,
      name: name,
      primary: primary,
      connections: [
        for (final platform in _platforms)
          accounts.where((a) => a.platform == platform).firstOrNull ??
              SocialConnectionResult(platform: platform, connected: false),
      ],
    );

final _shopA = _account('TIKTOK', 'c1', '@shop_a');
final _shopB = _account('YOUTUBE_SHORTS', 'c2', '@shop_b');

SocialConnectionList _sets(List<SocialAccountSet> sets) => SocialConnectionList(
      (sets.where((s) => s.primary).firstOrNull ?? sets.first).connections,
      multiAccountEnabled: true,
      accountSetLimit: sets.length,
      accountSetMax: 10,
      accountSets: sets,
    );

final _twoSets = _sets([
  _set(1, [_shopA], name: 'Shop A', primary: true),
  _set(2, [_shopB], name: 'Shop B'),
]);

final _oneSet = _sets([_set(1, [_shopA], primary: true)]);

Map<String, Object?> _totals(int views) =>
    {'views': views, 'likes': views ~/ 10, 'comments': 1, 'shares': 0};

PostStatsSummaryResult _summary(PostStatsRange range, int? accountSet,
        {bool echo = true}) =>
    PostStatsSummaryResult.fromJson({
      'status': 'ok',
      'available': true,
      'range': range.apiValue,
      if (accountSet != null && echo) 'accountSet': accountSet,
      'updatedAt': '2026-12-01T09:30:00.000Z',
      'totals': _totals(accountSet == 2 ? 700 : 1500),
      'change': const {},
      'days': const [],
      'platforms': const [],
    });

PostStatsPostsResult _posts(PostStatsRange range, int? accountSet,
        {bool echo = true}) =>
    PostStatsPostsResult.fromJson({
      'status': 'ok',
      'available': true,
      'range': range.apiValue,
      if (accountSet != null && echo) 'accountSet': accountSet,
      'posts': [
        {
          'postId': 'post-top',
          'captionPreview': 'Clip of shop B',
          'accountSet': 2,
          'totals': _totals(700),
          'platforms': const [],
        },
        if (accountSet != 2)
          // Stored without a set: it belongs to the primary set (Shop A).
          {
            'postId': 'post-old',
            'captionPreview': 'Older clip',
            'totals': _totals(800),
            'platforms': const [],
          },
      ],
    });

Widget _app(Widget home,
        {Locale locale = const Locale('th'),
        Size size = const Size(430, 2400),
        double textScale = 1}) =>
    MaterialApp(
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: MediaQuery(
          data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
              disableAnimations: true),
          child: home),
    );

Finder _key(String key) => find.byKey(ValueKey(key));

/// The same refresh a pull-down starts.
Future<void> _pullToRefresh(WidgetTester tester) async {
  unawaited(tester
      .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
      .show());
  await tester.pumpAndSettle();
}

bool _selected(WidgetTester tester, String key) =>
    tester.widget<ChoiceChip>(_key(key)).selected;

Future<void> _view(WidgetTester tester,
    {Size size = const Size(430, 2400)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets(
      'two accounts: every account choice is in sight and a tap shows one '
      'account', (tester) async {
    await _view(tester);
    final asked = <(String, PostStatsRange, int?)>[];
    await tester.pumpWidget(_app(PostStatsScreen(
      loadSummary: (range, [accountSet]) async {
        asked.add(('summary', range, accountSet));
        return _summary(range, accountSet);
      },
      loadPosts: (range, [accountSet]) async {
        asked.add(('posts', range, accountSet));
        return _posts(range, accountSet);
      },
      loadSocialConnections: () async => _twoSets,
    )));
    await tester.pumpAndSettle();

    // Every choice shows without opening anything, "ทุกบัญชี" selected: the
    // number Home shows.
    expect(find.text('ดูยอดของบัญชี'), findsOneWidget);
    expect(
        find.descendant(
            of: _key('post-stats-account-set-all'),
            matching: find.text('ทุกบัญชี')),
        findsOneWidget);
    expect(
        find.descendant(
            of: _key('post-stats-account-set-1'),
            matching: find.text('Shop A')),
        findsOneWidget);
    expect(
        find.descendant(
            of: _key('post-stats-account-set-2'),
            matching: find.text('Shop B')),
        findsOneWidget);
    expect(_selected(tester, 'post-stats-account-set-all'), isTrue);
    expect(_selected(tester, 'post-stats-account-set-2'), isFalse);
    // The choices sit above the range switch.
    expect(tester.getTopLeft(_key('post-stats-account-sets')).dy,
        lessThan(tester.getTopLeft(_key('post-stats-range-switch')).dy));
    for (final key in [
      'post-stats-account-set-all',
      'post-stats-account-set-1',
      'post-stats-account-set-2',
    ]) {
      expect(tester.getSize(_key(key)).height, greaterThanOrEqualTo(48));
    }
    expect(find.text('1,500'), findsOneWidget);
    // Each post names its account; one stored without a set is in the
    // primary account.
    expect(
        find.descendant(
            of: _key('post-stats-post-post-top'),
            matching: find.text('Shop B')),
        findsOneWidget);
    expect(
        find.descendant(
            of: _key('post-stats-post-post-old'),
            matching: find.text('Shop A')),
        findsOneWidget);
    expect(asked, [
      ('summary', PostStatsRange.sevenDays, null),
      ('posts', PostStatsRange.sevenDays, null),
    ]);

    // One tap shows one account; no sheet opens.
    await tester.tap(_key('post-stats-account-set-2'));
    await tester.pumpAndSettle();
    expect(_key('post-stats-account-set-sheet'), findsNothing);
    expect(_selected(tester, 'post-stats-account-set-2'), isTrue);
    expect(_selected(tester, 'post-stats-account-set-all'), isFalse);
    expect(asked.last, ('posts', PostStatsRange.sevenDays, 2));
    expect(find.text('700'), findsWidgets);
    expect(_key('post-stats-post-post-old'), findsNothing);
    // One account on screen: the posts need no account name.
    expect(
        find.descendant(
            of: _key('post-stats-post-post-top'),
            matching: find.text('Shop B')),
        findsNothing);

    // Tapping the account on screen again reads nothing.
    final reads = asked.length;
    await tester.tap(_key('post-stats-account-set-2'));
    await tester.pumpAndSettle();
    expect(asked.length, reads);

    // The range switch keeps the account.
    await tester.tap(_key('post-stats-range-30d'));
    await tester.pumpAndSettle();
    expect(asked.last, ('posts', PostStatsRange.thirtyDays, 2));
    expect(_selected(tester, 'post-stats-account-set-2'), isTrue);

    await tester.tap(_key('post-stats-account-set-all'));
    await tester.pumpAndSettle();
    expect(_selected(tester, 'post-stats-account-set-all'), isTrue);
    expect(asked.last, ('posts', PostStatsRange.thirtyDays, null));
    expect(find.text('1,500'), findsOneWidget);
  });

  testWidgets(
      'many accounts with long names scroll sideways on a narrow phone with '
      'large text', (tester) async {
    const size = Size(360, 2400);
    await _view(tester, size: size);
    final sets = _sets([
      _set(1, [_shopA],
          name: 'ร้านเสื้อผ้าแฟชั่นผู้หญิงสไตล์เกาหลีราคาส่ง', primary: true),
      for (var number = 2; number <= 6; number++)
        _set(number, [_shopB], name: 'ร้านค้าออนไลน์ที่ $number'),
    ]);
    await tester.pumpWidget(_app(
      PostStatsScreen(
        loadSummary: (range, [accountSet]) async => _summary(range, accountSet),
        loadPosts: (range, [accountSet]) async => _posts(range, accountSet),
        loadSocialConnections: () async => sets,
      ),
      size: size,
      textScale: 1.3,
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // A long name stays on one line and ends in "…".
    final longName = tester.widget<Text>(find.descendant(
        of: _key('post-stats-account-set-1'),
        matching: find.text('ร้านเสื้อผ้าแฟชั่นผู้หญิงสไตล์เกาหลีราคาส่ง')));
    expect(longName.maxLines, 1);
    expect(longName.overflow, TextOverflow.ellipsis);

    // The last account is off screen until the row scrolls.
    final last = _key('post-stats-account-set-6');
    expect(tester.getTopLeft(last).dx, greaterThan(size.width));
    await tester.dragUntilVisible(
        last, _key('post-stats-account-set-scroll'), const Offset(-200, 0));
    await tester.pumpAndSettle();
    await tester.tap(last);
    await tester.pumpAndSettle();
    expect(_selected(tester, 'post-stats-account-set-6'), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('one account: no account choice and no account names',
      (tester) async {
    await _view(tester);
    await tester.pumpWidget(_app(PostStatsScreen(
      loadSummary: (range, [accountSet]) async => _summary(range, accountSet),
      loadPosts: (range, [accountSet]) async => _posts(range, accountSet),
      loadSocialConnections: () async => _oneSet,
    )));
    await tester.pumpAndSettle();
    expect(_key('post-stats-account-sets'), findsNothing);
    expect(find.text('ดูยอดของบัญชี'), findsNothing);
    expect(find.text('บัญชี 1'), findsNothing);
    expect(find.text('1,500'), findsOneWidget);
  });

  testWidgets('a failed account read still shows every account together',
      (tester) async {
    await _view(tester);
    await tester.pumpWidget(_app(PostStatsScreen(
      loadSummary: (range, [accountSet]) async => _summary(range, accountSet),
      loadPosts: (range, [accountSet]) async => _posts(range, accountSet),
      loadSocialConnections: () async =>
          throw const ApiException('offline'),
    )));
    await tester.pumpAndSettle();
    expect(_key('post-stats-account-sets'), findsNothing);
    expect(_key('post-stats-totals'), findsOneWidget);
    expect(_key('post-stats-error'), findsNothing);
  });

  // Outside review 2026-12-10: opened offline, the choice of account never
  // came back on refresh; the member had to leave the screen.
  testWidgets('refresh brings the account choice back after a failed read',
      (tester) async {
    await _view(tester);
    var reads = 0;
    await tester.pumpWidget(_app(PostStatsScreen(
      loadSummary: (range, [accountSet]) async => _summary(range, accountSet),
      loadPosts: (range, [accountSet]) async => _posts(range, accountSet),
      loadSocialConnections: () async {
        reads += 1;
        if (reads == 1) throw const ApiException('offline');
        return _twoSets;
      },
    )));
    await tester.pumpAndSettle();
    expect(_key('post-stats-account-sets'), findsNothing);
    expect(reads, 1);

    await _pullToRefresh(tester);
    expect(reads, 2);
    expect(_key('post-stats-account-sets'), findsOneWidget);
    expect(_key('post-stats-totals'), findsOneWidget);
  });

  testWidgets('refresh does not read the accounts again once read',
      (tester) async {
    await _view(tester);
    var reads = 0;
    await tester.pumpWidget(_app(PostStatsScreen(
      loadSummary: (range, [accountSet]) async => _summary(range, accountSet),
      loadPosts: (range, [accountSet]) async => _posts(range, accountSet),
      loadSocialConnections: () async {
        reads += 1;
        return _oneSet;
      },
    )));
    await tester.pumpAndSettle();
    await _pullToRefresh(tester);
    expect(reads, 1);
    expect(_key('post-stats-account-sets'), findsNothing);
  });

  testWidgets(
      'a server that ignores the account goes back to every account and '
      'hides the choice', (tester) async {
    await _view(tester);
    await tester.pumpWidget(_app(PostStatsScreen(
      loadSummary: (range, [accountSet]) async =>
          _summary(range, null, echo: false),
      loadPosts: (range, [accountSet]) async =>
          _posts(range, null, echo: false),
      loadSocialConnections: () async => _twoSets,
    )));
    await tester.pumpAndSettle();
    await tester.tap(_key('post-stats-account-set-2'));
    await tester.pumpAndSettle();
    // Its numbers are every account's, so the screen must not call them
    // "Shop B".
    expect(_key('post-stats-account-sets'), findsNothing);
    expect(find.text('1,500'), findsOneWidget);
  });

  testWidgets('English copy', (tester) async {
    await _view(tester);
    await tester.pumpWidget(_app(
        PostStatsScreen(
          loadSummary: (range, [accountSet]) async =>
              _summary(range, accountSet),
          loadPosts: (range, [accountSet]) async => _posts(range, accountSet),
          loadSocialConnections: () async => _twoSets,
        ),
        locale: const Locale('en')));
    await tester.pumpAndSettle();
    expect(find.text('Show stats for'), findsOneWidget);
    expect(find.text('All accounts'), findsOneWidget);
  });
}
