import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/posts/posts_screen.dart';
import 'package:postdee_mobile/features/shared/post_status_pill.dart';

PostSummaryResult _post(String id, String status) => PostSummaryResult(
    id: id,
    caption: 'Caption $id',
    videoS3Key: 'uploads/$id.mp4',
    platforms: const ['TIKTOK'],
    status: status,
    createdAt: DateTime(2026, 10, 9));

CalendarPostResult _page(String id, DateTime createdAt,
        {String caption = '', String status = 'PUBLISHED'}) =>
    CalendarPostResult(
        id: id,
        caption: caption.isEmpty ? 'Caption $id' : caption,
        videoS3Key: 'uploads/$id.mp4',
        platforms: const ['TIKTOK'],
        status: status,
        createdAt: createdAt);

/// Pages of [total] posts, [size] per page, newest first, cursor = index.
CalendarPostPage _pageOf(int total, int size, String? cursor,
    {String Function(int index)? caption}) {
  final start = cursor == null ? 0 : int.parse(cursor);
  final end = start + size < total ? start + size : total;
  return CalendarPostPage(posts: [
    for (var i = start; i < end; i++)
      _page('p$i', DateTime(2026, 10, 9).subtract(Duration(hours: i)),
          caption: caption?.call(i) ?? '')
  ], nextCursor: end < total ? '$end' : null);
}

/// Sends the app to the background and back in the order Flutter allows.
Future<void> _leaveAndReturn(WidgetTester tester) async {
  for (final state in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pump();
}

Future<void> _scrollPostsToTop(WidgetTester tester) async {
  tester
      .state<ScrollableState>(find
          .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable))
          .first)
      .position
      .jumpTo(0);
  await tester.pumpAndSettle();
}

class _SinglePostClient extends PostDeeApiClient {
  int reads = 0;
  int historyLoads = 0;
  String status = 'FAILED';
  final List<bool> mediaRequests = [];
  @override
  Future<PostSummaryResult?> getPostById(String id,
      {bool includeMedia = false}) async {
    reads++;
    mediaRequests.add(includeMedia);
    return _post(id, status);
  }

  @override
  Future<List<PostSummaryResult>> listRecentPosts(
      {int limit = 3, bool waitingReminders = false}) async {
    historyLoads++;
    throw StateError('Notification must not scan the full history');
  }
}

void main() {
  testWidgets(
      'notification detail signs media on open but status polling reads no media',
      (tester) async {
    final api = _SinglePostClient()..status = 'PUBLISHING';
    await tester.pumpWidget(MaterialApp(
        home: PostDetailLoaderScreen(postId: 'target', apiClient: api)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(api.mediaRequests, [true]);
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(api.mediaRequests, [true, false]);
    expect(api.historyLoads, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'default notification loader reads its exact id once without loading history',
      (tester) async {
    final api = _SinglePostClient();
    await tester.pumpWidget(MaterialApp(
        home: PostDetailLoaderScreen(postId: 'target', apiClient: api)));
    await tester.pumpAndSettle();
    expect(find.text('Caption target'), findsOneWidget);
    expect(api.reads, 1);
    expect(api.historyLoads, 0);
  });

  testWidgets(
      'status, supported platform and created-date filters select the matching rows',
      (tester) async {
    final now = DateTime.now();
    PostSummaryResult item(
            String id, String status, String platform, DateTime createdAt) =>
        PostSummaryResult(
            id: id,
            caption: 'Filter $id',
            videoS3Key: 'uploads/owner/$id.mp4',
            platforms: [platform],
            status: status,
            createdAt: createdAt);
    await tester.pumpWidget(MaterialApp(
        home: PostsScreen(
            loadPosts: () async => [
                  item('youtube-today', 'FAILED', 'YOUTUBE_SHORTS', now),
                  item('tiktok-today', 'FAILED', 'TIKTOK', now),
                  item('youtube-old', 'FAILED', 'YOUTUBE_SHORTS',
                      DateTime(2020)),
                  item('youtube-done', 'PUBLISHED', 'YOUTUBE_SHORTS', now),
                ])));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('posts-status-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ส่งไม่สำเร็จ').last);
    await tester.pumpAndSettle();
    expect(find.text('Filter youtube-done'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('posts-platform-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('YouTube Shorts').last);
    await tester.pumpAndSettle();
    expect(find.text('Filter tiktok-today'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('posts-date-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('วันนี้').last);
    await tester.pumpAndSettle();
    expect(find.text('Filter youtube-today'), findsOneWidget);
    expect(find.text('Filter youtube-old'), findsNothing);
    expect(find.text('Shopee Video'), findsNothing);
    expect(find.text('Lazada Video'), findsNothing);
  });

  testWidgets(
      'all posts exposes search and platform/status/date context and reloads after ordinary back',
      (tester) async {
    var loads = 0;
    await tester.pumpWidget(MaterialApp(home: PostsScreen(loadPosts: () async {
      loads++;
      return [_post('published', 'PUBLISHED'), _post('failed', 'FAILED')];
    })));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('posts-search')), findsOneWidget);
    expect(find.byKey(const ValueKey('posts-status-filter')), findsOneWidget);
    expect(find.byKey(const ValueKey('posts-platform-filter')), findsOneWidget);
    expect(find.textContaining('9 ต.ค. 2026'), findsWidgets);
    await tester.enterText(
        find.byKey(const ValueKey('posts-search')), 'failed');
    await tester.pump();
    expect(find.text('Caption published'), findsNothing);
    await tester.tap(find.text('Caption failed'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(loads, 2);
  });

  testWidgets(
      'lists immediate and scheduled posts and opens the existing detail',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: PostsScreen(
            loadPosts: () async => [
                  _post('published', 'PUBLISHED'),
                  _post('failed', 'FAILED'),
                  _post('queued', 'QUEUED')
                ])));
    await tester.pumpAndSettle();
    expect(find.text('Caption published'), findsOneWidget);
    expect(find.text('Caption failed'), findsOneWidget);
    expect(find.text('Caption queued'), findsOneWidget);
    await tester.tap(find.text('Caption failed'));
    await tester.pumpAndSettle();
    expect(find.byType(PostDetailScreen), findsOneWidget);
  });

  testWidgets(
      'a notification loader shows unavailable for an absent owned post',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: PostDetailLoaderScreen(
            postId: 'missing', loadPosts: () async => [])));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('post-detail-unavailable')), findsOneWidget);
    expect(find.byType(PostDetailScreen), findsNothing);
  });

  testWidgets(
      'never applies a prior owners pending post detail after account switch',
      (tester) async {
    final sessions = PostDeeAuthSessionStore.instance;
    final original = sessions.session;
    addTearDown(() => sessions.signIn(original));
    sessions.signIn(AuthSession.authenticated(userId: 'owner-a', idToken: 'a'));
    final result = Completer<List<PostSummaryResult>>();
    await tester.pumpWidget(MaterialApp(
        home: PostDetailLoaderScreen(
            postId: 'private', loadPosts: () => result.future)));
    await tester.pump();
    sessions.signIn(AuthSession.authenticated(userId: 'owner-b', idToken: 'b'));
    result.complete([_post('private', 'PUBLISHED')]);
    await tester.pumpAndSettle();
    expect(find.byType(PostDetailScreen), findsNothing);
    expect(find.text('Caption private'), findsNothing);
  });

  testWidgets('all posts rows show the shared status pill with its icon',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: PostsScreen(
            loadPosts: () async =>
                [_post('done', 'PUBLISHED'), _post('broken', 'FAILED')])));
    await tester.pumpAndSettle();
    final doneRow = find.byKey(const ValueKey('all-post-done'));
    final brokenRow = find.byKey(const ValueKey('all-post-broken'));
    expect(
        find.descendant(of: doneRow, matching: find.byType(PostStatusPill)),
        findsOneWidget);
    expect(
        find.descendant(
            of: doneRow, matching: find.byIcon(Icons.check_circle_outline)),
        findsOneWidget);
    expect(
        find.descendant(
            of: brokenRow, matching: find.byIcon(Icons.error_outline)),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // Launch audit 2026-12-08, B14: a week of posts scheduled at once showed
  // the one time they were made on every row.
  testWidgets('rows show the scheduled or delivered time, else the made time',
      (tester) async {
    final made = DateTime(2026, 10, 9, 10, 5);
    await tester.pumpWidget(MaterialApp(
        home: PostsScreen(
            loadPosts: () async => [
                  PostSummaryResult(
                      id: 'later',
                      caption: 'Scheduled clip',
                      videoS3Key: 'uploads/later.mp4',
                      platforms: const ['TIKTOK'],
                      status: 'QUEUED',
                      createdAt: made,
                      scheduledAt: DateTime(2026, 10, 15, 18, 30)),
                  PostSummaryResult(
                      id: 'sent',
                      caption: 'Delivered clip',
                      videoS3Key: 'uploads/sent.mp4',
                      platforms: const ['TIKTOK'],
                      status: 'PUBLISHED',
                      createdAt: made,
                      scheduledAt: DateTime(2026, 10, 12, 8),
                      publishedAt: DateTime(2026, 10, 12, 8, 2)),
                  PostSummaryResult(
                      id: 'now',
                      caption: 'Failed clip',
                      videoS3Key: 'uploads/now.mp4',
                      platforms: const ['TIKTOK'],
                      status: 'FAILED',
                      createdAt: made),
                ])));
    await tester.pumpAndSettle();
    Finder timeIn(String id, String time) => find.descendant(
        of: find.byKey(ValueKey('all-post-$id')),
        matching: find.textContaining(time));
    expect(timeIn('later', '18:30'), findsOneWidget);
    expect(timeIn('later', '10:05'), findsNothing);
    expect(timeIn('sent', '08:02'), findsOneWidget);
    expect(timeIn('now', '10:05'), findsOneWidget);
  });

  testWidgets('all posts row with a status icon fits 320dp at 2x text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!),
        home: PostsScreen(
            loadPosts: () async => [_post('broken', 'FAILED')])));
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('all-post-broken')),
            matching: find.byIcon(Icons.error_outline)),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('All posts refresh and paging', () {
    testWidgets(
        'resume within 60 s does not fetch; after 60 s it fetches and keeps the old list',
        (tester) async {
      var now = DateTime(2026, 10, 9, 12);
      var loads = 0;
      Completer<List<PostSummaryResult>>? pending;
      await tester.pumpWidget(MaterialApp(
          home: PostsScreen(
              now: () => now,
              loadPosts: () {
                loads++;
                if (loads == 1) return Future.value([_post('old', 'QUEUED')]);
                pending = Completer<List<PostSummaryResult>>();
                return pending!.future;
              })));
      await tester.pumpAndSettle();
      expect(loads, 1);

      now = now.add(const Duration(seconds: 59));
      await _leaveAndReturn(tester);
      expect(loads, 1, reason: 'A list read under 60 s ago is kept.');

      now = now.add(const Duration(seconds: 2));
      await _leaveAndReturn(tester);
      expect(loads, 2);
      // While the refresh runs the old row stays and no skeleton replaces it.
      expect(find.text('Caption old'), findsOneWidget);
      expect(find.byKey(const ValueKey('posts-loading')), findsNothing);

      pending!.complete([_post('new', 'PUBLISHED')]);
      await tester.pumpAndSettle();
      expect(find.text('Caption new'), findsOneWidget);
      expect(find.text('Caption old'), findsNothing);
    });

    testWidgets('a failed load is retried on resume even within 60 s',
        (tester) async {
      final now = DateTime(2026, 10, 9, 12);
      var loads = 0;
      await tester.pumpWidget(MaterialApp(
          home: PostsScreen(
              now: () => now,
              loadPosts: () async {
                loads++;
                if (loads == 1) throw StateError('offline');
                return [_post('back', 'PUBLISHED')];
              })));
      await tester.pumpAndSettle();
      expect(loads, 1);
      await _leaveAndReturn(tester);
      await tester.pumpAndSettle();
      expect(loads, 2);
      expect(find.text('Caption back'), findsOneWidget);
    });

    testWidgets('reads only the first page, then the next one near the end',
        (tester) async {
      final cursors = <String?>[];
      await tester.pumpWidget(MaterialApp(
          home: PostsScreen(loadPostsPage: (cursor) async {
        cursors.add(cursor);
        return _pageOf(45, 20, cursor);
      })));
      await tester.pumpAndSettle();
      expect(cursors, [null]);
      expect(find.text('20+ โพสต์'), findsOneWidget);

      await tester.dragUntilVisible(find.text('Caption p44'),
          find.byType(CustomScrollView), const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(cursors, [null, '20', '40'],
          reason: 'Each older page is read once, only when scrolled near.');
      await _scrollPostsToTop(tester);
      expect(find.text('45 โพสต์'), findsOneWidget);
    });

    testWidgets('a refresh re-reads only the pages already on screen',
        (tester) async {
      final cursors = <String?>[];
      await tester.pumpWidget(MaterialApp(
          home: PostsScreen(
              apiClient: _SinglePostClient()..status = 'PUBLISHED',
              loadPostsPage: (cursor) async {
                cursors.add(cursor);
                return _pageOf(200, 20, cursor);
              })));
      await tester.pumpAndSettle();
      expect(cursors, [null]);
      await tester.dragUntilVisible(find.text('Caption p19'),
          find.byType(CustomScrollView), const Offset(0, -200));
      await tester.pumpAndSettle();
      final shown = [...cursors];
      expect(shown.length, inInclusiveRange(2, 4),
          reason: 'Scrolling reads a page or two, never the whole history.');
      cursors.clear();

      await tester.tap(find.text('Caption p19'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(cursors, shown);
    });

    testWidgets('a search reads older pages and finds an old post',
        (tester) async {
      final cursors = <String?>[];
      await tester.pumpWidget(MaterialApp(
          home: PostsScreen(loadPostsPage: (cursor) async {
        cursors.add(cursor);
        return _pageOf(60, 20, cursor,
            caption: (i) => i == 55 ? 'Very old sale clip' : 'Clip $i');
      })));
      await tester.pumpAndSettle();
      expect(cursors, [null]);

      await tester.enterText(
          find.byKey(const ValueKey('posts-search')), 'old sale');
      await tester.pumpAndSettle();
      expect(cursors, [null, '20', '40']);
      expect(find.text('Very old sale clip'), findsOneWidget);
      expect(find.text('1 โพสต์'), findsOneWidget);
    });

    testWidgets('a search shows a loading row, not "no match", while reading',
        (tester) async {
      final second = Completer<CalendarPostPage>();
      await tester.pumpWidget(MaterialApp(
          home: PostsScreen(loadPostsPage: (cursor) async {
        if (cursor == null) return _pageOf(40, 20, null);
        return second.future;
      })));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('posts-search')), 'nothing like this');
      await tester.pump();
      expect(find.text('ไม่พบโพสต์ที่ตรงกับตัวกรอง'), findsNothing);
      expect(find.byKey(const ValueKey('posts-loading-more')), findsOneWidget);
      second.complete(_pageOf(40, 20, '20'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('posts-loading-more')), findsNothing);
      expect(find.text('ไม่พบโพสต์ที่ตรงกับตัวกรอง'), findsOneWidget);
    });

    testWidgets('a failed older page keeps the rows and offers a retry',
        (tester) async {
      var fail = true;
      await tester.pumpWidget(MaterialApp(
          home: PostsScreen(loadPostsPage: (cursor) async {
        if (cursor != null && fail) throw StateError('offline');
        return _pageOf(30, 20, cursor);
      })));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(find.text('Caption p19'),
          find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('posts-load-more-error')), findsOneWidget);
      expect(find.text('Caption p19'), findsOneWidget);
      fail = false;
      final retry = find.descendant(
          of: find.byKey(const ValueKey('posts-load-more-error')),
          matching: find.text('ลองใหม่'));
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey('posts-load-more-error')),
          matching: find.text('ลองใหม่')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('posts-load-more-error')), findsNothing);
      await _scrollPostsToTop(tester);
      expect(find.text('30 โพสต์'), findsOneWidget);
    });

    testWidgets('an account change clears the list and drops a pending page',
        (tester) async {
      final sessions = PostDeeAuthSessionStore.instance;
      final original = sessions.session;
      addTearDown(() => sessions.signIn(original));
      sessions.signIn(AuthSession.authenticated(userId: 'owner-a', idToken: 'a'));
      final second = Completer<CalendarPostPage>();
      var reads = 0;
      await tester.pumpWidget(MaterialApp(
          home: PostsScreen(loadPostsPage: (cursor) async {
        reads++;
        if (cursor == null) return _pageOf(40, 20, null);
        return second.future;
      })));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(find.text('Caption p19'),
          find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pump();
      expect(reads, 2);

      sessions.signIn(AuthSession.authenticated(userId: 'owner-b', idToken: 'b'));
      await tester.pump();
      expect(find.text('Caption p0'), findsNothing);
      second.complete(_pageOf(40, 20, '20'));
      await tester.pumpAndSettle();
      expect(find.text('Caption p20'), findsNothing);
      expect(find.byKey(const ValueKey('posts-loading-more')), findsNothing);
      expect(find.text('คุณเข้าสู่ระบบด้วยบัญชีอื่นแล้ว กรุณาเปิดหน้านี้อีกครั้ง'),
          findsOneWidget);
      expect(reads, 2);
    });
  });

  testWidgets('a new filter fades the rows in within 150 ms and keeps them',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: PostsScreen(
            loadPosts: () async =>
                [_post('kept', 'FAILED'), _post('done', 'PUBLISHED')])));
    await tester.pumpAndSettle();
    SliverFadeTransition fade() =>
        tester.widget<SliverFadeTransition>(find.byType(SliverFadeTransition));
    expect(fade().opacity.value, 1);
    final row = tester.element(find.byKey(const ValueKey('all-post-kept')));

    await tester.tap(find.byKey(const ValueKey('posts-status-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ส่งไม่สำเร็จ').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(fade().opacity.value, inExclusiveRange(0, 1));
    expect(find.text('Caption done'), findsNothing);
    await tester.pump(const Duration(milliseconds: 150));
    expect(fade().opacity.value, 1);
    expect(tester.element(find.byKey(const ValueKey('all-post-kept'))),
        same(row),
        reason: 'The row is not rebuilt from scratch by the fade.');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
