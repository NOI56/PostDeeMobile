import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/posts/posts_screen.dart';
import 'package:postdee_mobile/features/web/web_posts_page.dart';
import 'package:postdee_mobile/features/web/web_shell_scope.dart';

import 'support/web_home_posts_harness.dart';

final _now = DateTime(2026, 11, 29, 9);

CalendarPostResult _post(
  String id, {
  String caption = '',
  String status = 'PUBLISHED',
  List<String> platforms = const ['TIKTOK'],
  DateTime? createdAt,
  DateTime? scheduledAt,
  DateTime? publishedAt,
}) =>
    CalendarPostResult(
      id: id,
      caption: caption.isEmpty ? 'Caption $id' : caption,
      videoS3Key: 'uploads/$id.mp4',
      platforms: platforms,
      status: status,
      createdAt: createdAt ?? _now.subtract(const Duration(hours: 1)),
      scheduledAt: scheduledAt,
      publishedAt: publishedAt,
      userId: webTestOwner,
    );

/// The posts API as the list and the panel read it, with publish-now and
/// cancel changing the stored post the way the server does.
class _FakePostsApi extends PostDeeApiClient {
  _FakePostsApi(List<CalendarPostResult> posts)
      : posts = {for (final post in posts) post.id: post};

  final Map<String, CalendarPostResult> posts;
  var pageReads = 0;
  final publishedNow = <String>[];
  final canceled = <String>[];

  CalendarPostResult _withStatus(CalendarPostResult post, String status) =>
      CalendarPostResult(
        id: post.id,
        caption: post.caption,
        videoS3Key: post.videoS3Key,
        platforms: post.platforms,
        status: status,
        createdAt: post.createdAt,
        scheduledAt: post.scheduledAt,
        userId: post.userId,
      );

  @override
  Future<CalendarPostPage> listCalendarPostsPage(
      {String? cursor, DateTime? activeSince}) async {
    pageReads++;
    final list = posts.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return CalendarPostPage(posts: list);
  }

  @override
  Future<PostSummaryResult?> getPostById(String postId,
          {bool includeMedia = false}) async =>
      posts[postId];

  @override
  Future<void> publishPostNow(String postId) async {
    publishedNow.add(postId);
    posts[postId] = _withStatus(posts[postId]!, 'PUBLISHING');
  }

  @override
  Future<void> cancelPost(String postId) async {
    canceled.add(postId);
    posts.remove(postId);
  }
}

List<CalendarPostResult> _samplePosts() => [
      _post('scheduled-1',
          caption: 'Mango sticky rice drop',
          status: 'QUEUED',
          platforms: const ['TIKTOK', 'YOUTUBE_SHORTS'],
          // The detail panel reads the device clock, not the page's `now`,
          // so a time fixed from `_now` stops being in the future once that
          // day passes and the panel hides its schedule actions.
          scheduledAt: DateTime.now().add(const Duration(days: 2))),
      _post('delivered-1',
          caption: 'Sunscreen review',
          createdAt: _now.subtract(const Duration(hours: 2)),
          publishedAt: _now.subtract(const Duration(hours: 2))),
      _post('failed-1',
          caption: 'Size guide',
          status: 'FAILED',
          platforms: const ['INSTAGRAM_REELS'],
          createdAt: _now.subtract(const Duration(hours: 3))),
      _post('delivered-2',
          caption: 'Packing orders',
          platforms: const ['INSTAGRAM_REELS'],
          createdAt: _now.subtract(const Duration(hours: 4)),
          publishedAt: _now.subtract(const Duration(hours: 4))),
    ];

Finder _row(String id) => find.byKey(ValueKey('web-post-row-$id'));

/// The status tab for [value] is the selected one (status moved from a menu
/// to tabs above the table on 2026-12-22).
void _expectStatusTab(WidgetTester tester, String value) {
  expect(
      tester.getSemantics(find.byKey(ValueKey('web-posts-status-tab-$value'))),
      isSemantics(isSelected: true),
      reason: value);
}

Future<_FakePostsApi> _pump(
  WidgetTester tester, {
  Size window = const Size(1440, 900),
  List<CalendarPostResult>? posts,
  WebScopeLog? log,
  bool wide = true,
}) async {
  useWebWindow(tester, window);
  final api = _FakePostsApi(posts ?? _samplePosts());
  await tester.pumpWidget(webScopeApp(
    WebPostsPage(apiClient: api, now: () => _now),
    log: log ?? WebScopeLog(),
    destination: WebDestination.posts,
    wide: wide,
  ));
  await tester.pumpAndSettle();
  return api;
}

Future<void> _choose(WidgetTester tester, String filterKey, String label) async {
  await tester.tap(find.byKey(ValueKey(filterKey)));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  tearDown(debugResetWebPostsStatusRequest);

  testWidgets('shows the table with header, count and every post',
      (tester) async {
    await _pump(tester);

    expect(find.byKey(const ValueKey('web-page-title')), findsOneWidget);
    expect(find.text('All posts'), findsOneWidget);
    expect(find.byKey(const ValueKey('web-posts-create')), findsOneWidget);
    expect(find.byKey(const ValueKey('web-post-table-header')), findsOneWidget);
    for (final id in ['scheduled-1', 'delivered-1', 'failed-1', 'delivered-2']) {
      expect(_row(id), findsOneWidget, reason: id);
    }
    expect(find.text('4 posts'), findsOneWidget);
    // The phone list's own layout is not drawn.
    expect(find.byKey(const ValueKey('posts-filter-row')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('search, the status tabs and the filter menus narrow the table',
      (tester) async {
    await _pump(tester);

    await tester.enterText(
        find.byKey(const ValueKey('web-posts-search')), 'sunscreen');
    await tester.pumpAndSettle();
    expect(_row('delivered-1'), findsOneWidget);
    expect(_row('scheduled-1'), findsNothing);
    expect(find.text('1 post'), findsOneWidget);

    // A post id matches too, as on the phone.
    await tester.enterText(
        find.byKey(const ValueKey('web-posts-search')), 'failed-');
    await tester.pumpAndSettle();
    expect(_row('failed-1'), findsOneWidget);
    expect(_row('delivered-1'), findsNothing);

    await tester.enterText(find.byKey(const ValueKey('web-posts-search')), '');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('web-posts-status-tab-PUBLISHED')));
    await tester.pumpAndSettle();
    _expectStatusTab(tester, 'PUBLISHED');
    expect(_row('delivered-1'), findsOneWidget);
    expect(_row('delivered-2'), findsOneWidget);
    expect(_row('failed-1'), findsNothing);

    await _choose(tester, 'web-posts-platform-filter', 'Instagram Reels');
    expect(_row('delivered-2'), findsOneWidget);
    expect(_row('delivered-1'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('web-posts-status-tab-FAILED')));
    await tester.pumpAndSettle();
    _expectStatusTab(tester, 'FAILED');
    expect(_row('failed-1'), findsOneWidget);
    expect(_row('delivered-2'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a scheduled row opens the panel with its actions',
      (tester) async {
    await _pump(tester);

    await tester.tap(_row('scheduled-1'));
    await tester.pumpAndSettle();
    final panel = find.byKey(const ValueKey('web-posts-panel'));
    expect(panel, findsOneWidget);
    // Beside the table at 1440 px, not over it.
    expect(find.byKey(const ValueKey('web-posts-panel-scrim')), findsNothing);
    expect(tester.getSize(panel).width, 400);
    expect(find.descendant(of: panel, matching: find.text('Post details')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('post-detail-publish-now')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('post-detail-edit-caption')), findsOneWidget);
    expect(find.byKey(const ValueKey('post-detail-cancel')), findsOneWidget);
    // No app bar: the panel has its own header.
    expect(find.descendant(of: panel, matching: find.byType(AppBar)),
        findsNothing);

    await tester.tap(find.byKey(const ValueKey('post-detail-panel-close')));
    await tester.pumpAndSettle();
    expect(panel, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a delivered row opens the panel without schedule actions',
      (tester) async {
    await _pump(tester);

    await tester.tap(_row('delivered-1'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('web-posts-panel')), findsOneWidget);
    expect(find.byKey(const ValueKey('post-detail-publish-now')), findsNothing);
    expect(find.byKey(const ValueKey('post-detail-edit-caption')), findsNothing);
    expect(find.byKey(const ValueKey('post-detail-cancel')), findsNothing);
    expect(find.byKey(const ValueKey('post-detail-panel-actions')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('post now in the panel refreshes the row instead of closing',
      (tester) async {
    final api = await _pump(tester);
    final readsBefore = api.pageReads;

    await tester.tap(_row('scheduled-1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('post-detail-publish-now')));
    await tester.pumpAndSettle();
    // The phone's confirmation.
    await tester.tap(find.widgetWithText(TextButton, 'Post now'));
    await tester.pumpAndSettle();

    expect(api.publishedNow, ['scheduled-1']);
    expect(api.pageReads, greaterThan(readsBefore));
    expect(find.byKey(const ValueKey('web-posts-panel')), findsOneWidget);
    expect(find.descendant(of: _row('scheduled-1'), matching: find.text('Sending')),
        findsOneWidget);
    // A sending post has no schedule actions any more.
    expect(find.byKey(const ValueKey('post-detail-publish-now')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('canceling in the panel removes the row and closes the panel',
      (tester) async {
    final api = await _pump(tester);

    await tester.tap(_row('scheduled-1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('post-detail-cancel')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Cancel post'));
    await tester.pumpAndSettle();

    expect(api.canceled, ['scheduled-1']);
    expect(_row('scheduled-1'), findsNothing);
    expect(find.byKey(const ValueKey('web-posts-panel')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('at 1024 px the panel overlays the table as a drawer',
      (tester) async {
    await _pump(tester, window: const Size(1024, 768));
    expect(tester.takeException(), isNull);

    await tester.tap(_row('scheduled-1'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('web-posts-panel-scrim')), findsOneWidget);
    final panel = tester.getRect(find.byKey(const ValueKey('web-posts-panel')));
    expect(panel.width, 400);
    expect(panel.right, 1024);
    // The table keeps its full width under the drawer.
    expect(tester.getRect(_row('delivered-1')).right, greaterThan(900));
    expect(tester.takeException(), isNull);

    await tester.tapAt(const Offset(400, 600));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('web-posts-panel')), findsNothing);
  });

  testWidgets('a status request from Home sets the filter', (tester) async {
    final log = WebScopeLog();
    useWebWindow(tester, const Size(1440, 900));
    final api = _FakePostsApi(_samplePosts());
    await tester.pumpWidget(webScopeApp(
      WebPostsPage(apiClient: api, now: () => _now),
      log: log,
      destination: WebDestination.home,
    ));
    await tester.pumpAndSettle();
    final scope = tester
        .element(find.byType(WebPostsPage))
        .getInheritedWidgetOfExactType<WebShellScope>()!;

    openWebPostsWithStatus(scope, 'FAILED');
    expect(log.opened, [WebDestination.posts]);
    await tester.pumpWidget(webScopeApp(
      WebPostsPage(apiClient: api, now: () => _now),
      log: log,
      destination: WebDestination.posts,
    ));
    await tester.pumpAndSettle();
    _expectStatusTab(tester, 'FAILED');
    expect(_row('failed-1'), findsOneWidget);
    expect(_row('delivered-1'), findsNothing);
  });

  testWidgets('empty and error states keep the phone wording', (tester) async {
    await _pump(tester, posts: const []);
    expect(find.byKey(const ValueKey('web-posts-empty')), findsOneWidget);
    expect(find.text('No posts yet'), findsOneWidget);
  });

  testWidgets('a failed read offers a retry', (tester) async {
    useWebWindow(tester, const Size(1440, 900));
    var calls = 0;
    await tester.pumpWidget(webScopeApp(
      WebPostsPage(
        loadPostsPage: (cursor) async {
          calls++;
          if (calls == 1) throw const ApiException('offline');
          return CalendarPostPage(posts: _samplePosts());
        },
        apiClient: _FakePostsApi(_samplePosts()),
        now: () => _now,
      ),
      log: WebScopeLog(),
      destination: WebDestination.posts,
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('web-posts-error')), findsOneWidget);
    expect(find.text('Could not load your posts. Please try again.'),
        findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('web-posts-error')), findsNothing);
    expect(_row('scheduled-1'), findsOneWidget);
  });

  testWidgets('a narrow window keeps the phone list', (tester) async {
    await _pump(tester, window: const Size(600, 900), wide: false);
    expect(find.byType(PostsScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('posts-filter-row')), findsOneWidget);
    expect(find.byKey(const ValueKey('web-post-table-header')), findsNothing);
  });
}
