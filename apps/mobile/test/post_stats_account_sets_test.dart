import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/stats/post_stats_screen.dart';

// Post stats per account set (2026-12-02): with two or more account sets the
// stats screen starts on every account together (the number Home shows) and
// can show one account ("บัญชี 2") at a time.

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

Widget _app(Widget home, {Locale locale = const Locale('th')}) => MaterialApp(
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: MediaQuery(
          data: const MediaQueryData(
              size: Size(430, 2400), disableAnimations: true),
          child: home),
    );

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tall(WidgetTester tester) async {
  tester.view.physicalSize = const Size(430, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets(
      'two accounts: starts on every account, then shows one account at a time',
      (tester) async {
    await _tall(tester);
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

    // Every account together first: the number Home shows.
    expect(_key('post-stats-account-set-selector-all'), findsOneWidget);
    expect(find.text('ทุกบัญชี'), findsOneWidget);
    expect(find.text(keepWordsTogether('รวมยอดของทั้ง 2 บัญชี')), findsOneWidget);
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

    await tester.tap(_key('post-stats-account-set-selector-all'));
    await tester.pumpAndSettle();
    expect(_key('post-stats-account-set-sheet'), findsOneWidget);
    expect(_key('post-stats-account-set-all'), findsOneWidget);
    expect(_key('post-stats-account-set-1'), findsOneWidget);
    await tester.tap(_key('post-stats-account-set-2'));
    await tester.pumpAndSettle();

    expect(_key('post-stats-account-set-sheet'), findsNothing);
    expect(_key('post-stats-account-set-selector-2'), findsOneWidget);
    expect(find.text('700'), findsWidgets);
    expect(_key('post-stats-post-post-old'), findsNothing);
    // One account on screen: the posts need no account name.
    expect(
        find.descendant(
            of: _key('post-stats-post-post-top'),
            matching: find.text('Shop B')),
        findsNothing);

    // The range switch keeps the account.
    await tester.tap(_key('post-stats-range-30d'));
    await tester.pumpAndSettle();
    expect(asked.last, ('posts', PostStatsRange.thirtyDays, 2));

    await tester.tap(_key('post-stats-account-set-selector-2'));
    await tester.pumpAndSettle();
    await tester.tap(_key('post-stats-account-set-all'));
    await tester.pumpAndSettle();
    expect(_key('post-stats-account-set-selector-all'), findsOneWidget);
    expect(asked.last, ('posts', PostStatsRange.thirtyDays, null));
    expect(find.text('1,500'), findsOneWidget);
  });

  testWidgets('one account: no account choice and no account names',
      (tester) async {
    await _tall(tester);
    await tester.pumpWidget(_app(PostStatsScreen(
      loadSummary: (range, [accountSet]) async => _summary(range, accountSet),
      loadPosts: (range, [accountSet]) async => _posts(range, accountSet),
      loadSocialConnections: () async => _oneSet,
    )));
    await tester.pumpAndSettle();
    expect(_key('post-stats-account-set-card'), findsNothing);
    expect(find.text('บัญชี 1'), findsNothing);
    expect(find.text('1,500'), findsOneWidget);
  });

  testWidgets('a failed account read still shows every account together',
      (tester) async {
    await _tall(tester);
    await tester.pumpWidget(_app(PostStatsScreen(
      loadSummary: (range, [accountSet]) async => _summary(range, accountSet),
      loadPosts: (range, [accountSet]) async => _posts(range, accountSet),
      loadSocialConnections: () async =>
          throw const ApiException('offline'),
    )));
    await tester.pumpAndSettle();
    expect(_key('post-stats-account-set-card'), findsNothing);
    expect(_key('post-stats-totals'), findsOneWidget);
    expect(_key('post-stats-error'), findsNothing);
  });

  testWidgets(
      'a server that ignores the account goes back to every account and '
      'hides the choice', (tester) async {
    await _tall(tester);
    await tester.pumpWidget(_app(PostStatsScreen(
      loadSummary: (range, [accountSet]) async =>
          _summary(range, null, echo: false),
      loadPosts: (range, [accountSet]) async =>
          _posts(range, null, echo: false),
      loadSocialConnections: () async => _twoSets,
    )));
    await tester.pumpAndSettle();
    await tester.tap(_key('post-stats-account-set-selector-all'));
    await tester.pumpAndSettle();
    await tester.tap(_key('post-stats-account-set-2'));
    await tester.pumpAndSettle();
    // Its numbers are every account's, so the screen must not call them
    // "Shop B".
    expect(_key('post-stats-account-set-card'), findsNothing);
    expect(find.text('1,500'), findsOneWidget);
  });

  testWidgets('English copy', (tester) async {
    await _tall(tester);
    await tester.pumpWidget(_app(
        PostStatsScreen(
          loadSummary: (range, [accountSet]) async =>
              _summary(range, accountSet),
          loadPosts: (range, [accountSet]) async => _posts(range, accountSet),
          loadSocialConnections: () async => _twoSets,
        ),
        locale: const Locale('en')));
    await tester.pumpAndSettle();
    expect(find.text('All accounts'), findsOneWidget);
    expect(find.text(keepWordsTogether('All 2 accounts combined')),
        findsOneWidget);
  });
}
