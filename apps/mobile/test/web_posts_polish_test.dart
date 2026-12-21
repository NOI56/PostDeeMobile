import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/shared/post_video_thumbnail.dart';
import 'package:postdee_mobile/features/web/web_posts_page.dart';
import 'package:postdee_mobile/features/web/web_shell_scope.dart';

import 'support/web_home_posts_harness.dart';

/// The website's All posts polish (competitor study 2026-12-22): status
/// tabs, "clear filters" with a count, rows of posts sent together that open
/// in place, the details panel beside the table on laptops and bigger
/// thumbnails.
final _now = DateTime(2026, 11, 29, 9);

CalendarPostResult _post(
  String id, {
  String status = 'PUBLISHED',
  List<String> platforms = const ['TIKTOK'],
  Duration age = const Duration(hours: 1),
  String? sendGroupId,
  String caption = '',
  Map<String, String> accounts = const {},
}) =>
    CalendarPostResult(
      id: id,
      caption: caption.isEmpty ? 'Caption $id' : caption,
      videoS3Key: 'uploads/$id.mp4',
      platforms: platforms,
      status: status,
      createdAt: _now.subtract(age),
      publishedAt: status == 'PUBLISHED' ? _now.subtract(age) : null,
      sendGroupId: sendGroupId,
      platformAccountNames: accounts,
      userId: webTestOwner,
    );

/// One send to two channels (one delivered, one failed), and two single
/// posts.
List<CalendarPostResult> _posts() => [
      _post('group-tiktok',
          caption: 'Mango drop',
          sendGroupId: 'send-1',
          accounts: const {'TIKTOK': '@mina.shop'}),
      _post('group-ig',
          caption: 'Mango drop',
          status: 'FAILED',
          platforms: const ['INSTAGRAM_REELS'],
          age: const Duration(hours: 1, minutes: 1),
          sendGroupId: 'send-1'),
      _post('single-delivered',
          caption: 'Sunscreen review', age: const Duration(hours: 2)),
      _post('single-failed',
          caption: 'Size guide',
          status: 'FAILED',
          platforms: const ['YOUTUBE_SHORTS'],
          age: const Duration(hours: 3)),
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

Future<void> _pump(
  WidgetTester tester, {
  Size window = const Size(1440, 900),
  Locale locale = const Locale('en'),
}) async {
  useWebWindow(tester, window);
  await tester.pumpWidget(webScopeApp(
    WebPostsPage(apiClient: _FakePostsApi(_posts()), now: () => _now),
    log: WebScopeLog(),
    destination: WebDestination.posts,
    locale: locale,
  ));
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey(key));
Finder _row(String id) => _key('web-post-row-$id');
Finder _tab(String value) => _key('web-posts-status-tab-$value');

void _expectSelected(WidgetTester tester, String value, bool selected) {
  expect(tester.getSemantics(_tab(value)),
      isSemantics(isSelected: selected),
      reason: value);
}

void main() {
  tearDown(debugResetWebPostsStatusRequest);

  group('status tabs', () {
    testWidgets('four tabs in order, the rest under "Other statuses"',
        (tester) async {
      await _pump(tester);
      expect(_key('web-posts-status-filter'), findsNothing);
      final labels = {
        'ALL': 'All',
        'PENDING': 'Waiting to send',
        'PUBLISHED': 'Delivered',
        'FAILED': 'Failed',
        'more': 'Other statuses',
      };
      double? left;
      for (final MapEntry(key: value, value: label) in labels.entries) {
        expect(find.descendant(of: _tab(value), matching: find.text(label)),
            findsOneWidget,
            reason: value);
        final rect = tester.getRect(_tab(value));
        if (left != null) expect(rect.left, greaterThan(left), reason: value);
        left = rect.left;
        expect(rect.height, greaterThanOrEqualTo(48), reason: value);
      }
      _expectSelected(tester, 'ALL', true);
      // The tabs sit above the table.
      expect(tester.getRect(_tab('ALL')).bottom,
          lessThan(tester.getRect(_key('web-post-table-header')).top));
    });

    testWidgets('a tab filters the table', (tester) async {
      await _pump(tester);
      await tester.tap(_tab('FAILED'));
      await tester.pumpAndSettle();
      _expectSelected(tester, 'FAILED', true);
      _expectSelected(tester, 'ALL', false);
      expect(_row('single-failed'), findsOneWidget);
      expect(_row('single-delivered'), findsNothing);

      await tester.tap(_tab('ALL'));
      await tester.pumpAndSettle();
      expect(_row('single-delivered'), findsOneWidget);
    });

    testWidgets('"Other statuses" keeps every other filter reachable',
        (tester) async {
      await _pump(tester);
      await tester.tap(_tab('more'));
      await tester.pumpAndSettle();
      expect(_key('web-posts-status-menu-PARTIAL_PUBLISHED'), findsOneWidget);
      expect(_key('web-posts-status-menu-UNCONFIRMED'), findsOneWidget);
      await tester.tap(_key('web-posts-status-menu-PARTIAL_PUBLISHED'));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: _tab('more'), matching: find.text('Partly delivered')),
          findsOneWidget);
      _expectSelected(tester, 'ALL', false);
      // The list filters each post by its own status, as the menu did.
      expect(_row('single-delivered'), findsNothing);
      expect(find.text('No posts match your filters'), findsOneWidget);
      expect(find.text('Clear filters (1)'), findsOneWidget);
    });

    testWidgets('Thai shows the short tab names', (tester) async {
      await _pump(tester, locale: const Locale('th'));
      for (final label in [
        'ทั้งหมด',
        'รอส่ง',
        'ส่งสำเร็จ',
        'ไม่สำเร็จ',
        'สถานะอื่น',
      ]) {
        expect(
            find.descendant(
                of: _key('web-posts-status-tabs'), matching: find.text(label)),
            findsOneWidget,
            reason: label);
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('clear filters', () {
    testWidgets('shows how many filters are on and clears them all',
        (tester) async {
      await _pump(tester);
      expect(_key('web-posts-clear-filters'), findsNothing);

      await tester.tap(_tab('PUBLISHED'));
      await tester.pumpAndSettle();
      expect(find.text('Clear filters (1)'), findsOneWidget);

      await tester.enterText(_key('web-posts-search'), 'sunscreen');
      await tester.pumpAndSettle();
      expect(find.text('Clear filters (2)'), findsOneWidget);

      await tester.tap(_key('web-posts-platform-filter'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('TikTok').last);
      await tester.pumpAndSettle();
      expect(find.text('Clear filters (3)'), findsOneWidget);
      expect(_row('single-failed'), findsNothing);

      await tester.tap(_key('web-posts-clear-filters'));
      await tester.pumpAndSettle();
      expect(_key('web-posts-clear-filters'), findsNothing);
      _expectSelected(tester, 'ALL', true);
      expect(find.text('Channel: All channels'), findsOneWidget);
      expect(
          tester
              .widget<TextField>(_key('web-posts-search'))
              .controller!
              .text,
          isEmpty);
      for (final id in ['group-tiktok', 'single-delivered', 'single-failed']) {
        expect(_row(id), findsOneWidget, reason: id);
      }
    });

    testWidgets('Thai names the count and the row toggle', (tester) async {
      await _pump(tester, locale: const Locale('th'));
      expect(find.text('ดู 2 ช่อง'), findsOneWidget);
      await tester.tap(_row('group-tiktok'));
      await tester.pumpAndSettle();
      expect(find.text('ซ่อน'), findsOneWidget);
      await tester.tap(_tab('FAILED'));
      await tester.pumpAndSettle();
      expect(find.text('ล้างตัวกรอง (1)'), findsOneWidget);
    });
  });

  group('rows of posts sent together', () {
    testWidgets('open in place with each channel\'s status in words',
        (tester) async {
      await _pump(tester);
      expect(_key('web-posts-channel-group-tiktok'), findsNothing);
      expect(
          find.descendant(
              of: _row('group-tiktok'), matching: find.text('Show 2 channels')),
          findsOneWidget);
      // A single post has nothing to open.
      expect(_key('web-post-row-expand-single-delivered'), findsNothing);

      await tester.tap(_row('group-tiktok'));
      await tester.pumpAndSettle();
      // No "choose a channel" sheet first.
      expect(_key('post-send-group-sheet'), findsNothing);
      final tiktok = _key('web-posts-channel-group-tiktok');
      final ig = _key('web-posts-channel-group-ig');
      expect(tiktok, findsOneWidget);
      expect(ig, findsOneWidget);
      expect(find.descendant(of: tiktok, matching: find.text('Delivered')),
          findsOneWidget);
      expect(find.descendant(of: tiktok, matching: find.text('@mina.shop')),
          findsOneWidget);
      expect(find.descendant(of: ig, matching: find.text('Failed')),
          findsOneWidget);
      // In the app's channel order, under their row.
      final row = tester.getRect(_row('group-tiktok'));
      expect(tester.getRect(tiktok).top, greaterThanOrEqualTo(row.bottom));
      expect(tester.getRect(ig).top, greaterThan(tester.getRect(tiktok).top));
      expect(find.descendant(of: _row('group-tiktok'), matching: find.text('Hide')),
          findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(_row('group-tiktok'));
      await tester.pumpAndSettle();
      expect(tiktok, findsNothing);
    });

    testWidgets('a channel opens its own details and stays open',
        (tester) async {
      await _pump(tester);
      await tester.tap(_row('group-tiktok'));
      await tester.pumpAndSettle();
      await tester.tap(_key('web-posts-channel-group-ig'));
      await tester.pumpAndSettle();
      expect(_key('web-posts-panel'), findsOneWidget);
      expect(find.byKey(const ValueKey(('web-post-detail', 'group-ig'))),
          findsOneWidget);
      expect(_key('web-posts-channel-group-ig'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a single post still opens its details straight away',
        (tester) async {
      await _pump(tester);
      await tester.tap(_row('single-delivered'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey(('web-post-detail', 'single-delivered'))),
          findsOneWidget);
    });

    testWidgets('screen readers hear that a row opens', (tester) async {
      await _pump(tester);
      expect(tester.getSemantics(_row('group-tiktok')),
          isSemantics(hasExpandedState: true, isExpanded: false));
      await tester.tap(_row('group-tiktok'));
      await tester.pumpAndSettle();
      expect(tester.getSemantics(_row('group-tiktok')),
          isSemantics(hasExpandedState: true, isExpanded: true));
    });
  });

  group('details panel on laptops', () {
    for (final (width, panel) in [(1280.0, 360.0), (1366.0, 400.0)]) {
      testWidgets('at ${width.toInt()} px it sits beside the table',
          (tester) async {
        await _pump(tester, window: Size(width, 800));
        await tester.tap(_row('single-delivered'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(_key('web-posts-panel-scrim'), findsNothing);
        final rect = tester.getRect(_key('web-posts-panel'));
        expect(rect.width, panel);
        expect(tester.getRect(_row('single-delivered')).right,
            lessThanOrEqualTo(rect.left));
      });
    }

    testWidgets('at 1280 px an opened row and its channels fit',
        (tester) async {
      await _pump(tester, window: const Size(1280, 800));
      await tester.tap(_row('group-tiktok'));
      await tester.pumpAndSettle();
      await tester.tap(_key('web-posts-channel-group-ig'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('rows show a bigger clip picture', (tester) async {
    await _pump(tester);
    final thumb = find.descendant(
        of: _row('single-delivered'), matching: find.byType(PostVideoThumbnail));
    final size = tester.getSize(thumb);
    expect(size.width, 34);
    expect(size.height, 60);
  });
}
