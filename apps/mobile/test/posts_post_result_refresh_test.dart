import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/calendar/calendar_screen.dart';
import 'package:postdee_mobile/features/notifications/post_result_signal.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/posts/posts_screen.dart';
import 'package:postdee_mobile/features/shared/post_status.dart';
import 'package:postdee_mobile/features/shared/post_status_pill.dart';

// All posts, Post details and Calendar read a post's status again when its
// result arrives; All posts also checks on its own shortly after a listed
// scheduled post's time (bug B1, 2026-12-08).

const _owner = 'posts-result-owner';
const _postId = 'scheduled-post';

class _Clock {
  _Clock(this.now);
  DateTime now;
  DateTime call() => now;
}

PostSummaryResult _post(DateTime scheduledAt,
        {String status = 'QUEUED', String caption = 'Scheduled clip'}) =>
    PostSummaryResult(
      id: _postId,
      caption: caption,
      videoS3Key: 'uploads/$_postId.mp4',
      platforms: const ['TIKTOK'],
      status: status,
      createdAt: scheduledAt.subtract(const Duration(hours: 1)),
      scheduledAt: scheduledAt,
    );

Future<void> _advance(WidgetTester tester, _Clock clock, Duration by) async {
  clock.now = clock.now.add(by);
  await tester.pump(by);
}

Future<void> _settle(WidgetTester tester, _Clock clock) async {
  for (var i = 0; i < 5; i++) {
    await _advance(tester, clock, const Duration(milliseconds: 100));
  }
}

/// Moves the app between the front and the background in the order Flutter
/// allows.
void _lifecycle(WidgetTester tester, List<AppLifecycleState> states) {
  for (final state in states) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

const _toBackground = [
  AppLifecycleState.inactive,
  AppLifecycleState.hidden,
  AppLifecycleState.paused,
];
const _toFront = [
  AppLifecycleState.hidden,
  AppLifecycleState.inactive,
  AppLifecycleState.resumed,
];

PostStatusTone _rowTone(WidgetTester tester) =>
    tester.widget<PostStatusPill>(find.byType(PostStatusPill)).info.tone;

/// The list's loader: counts reads, can hold one read open, can fail.
class _Reads {
  _Reads(this.answer);
  List<PostSummaryResult> answer;
  int count = 0;
  Completer<void>? gate;
  Object? failure;

  Future<List<PostSummaryResult>> call() async {
    count++;
    final held = gate;
    if (held != null) await held.future;
    if (failure != null) throw failure!;
    return answer;
  }
}

Widget _posts(_Reads reads, PostResultSignal signal, _Clock clock) =>
    MaterialApp(
      home: PostsScreen(
          loadPosts: reads.call, now: clock.call, postResultSignal: signal),
    );

void main() {
  final sessions = PostDeeAuthSessionStore.instance;

  setUp(() {
    sessions.signIn(
        AuthSession.authenticated(userId: _owner, idToken: 'owner-token'));
  });
  tearDown(sessions.clear);

  group('All posts', () {
    testWidgets(
        'a post result re-reads quietly: rows stay, a failed read shows nothing',
        (tester) async {
      final clock = _Clock(DateTime(2026, 12, 8, 9));
      final signal = PostResultSignal();
      addTearDown(signal.close);
      final scheduledAt = clock.now.subtract(const Duration(seconds: 5));
      final reads = _Reads([_post(scheduledAt)]);

      await tester.pumpWidget(_posts(reads, signal, clock));
      await _settle(tester, clock);
      expect(reads.count, 1);
      expect(_rowTone(tester), PostStatusTone.waiting);

      reads
        ..gate = Completer<void>()
        ..answer = [_post(scheduledAt, status: 'PUBLISHED')];
      signal.notify(_postId, ownerUserId: _owner);
      await tester.pump();
      expect(reads.count, 2);
      expect(find.byKey(const ValueKey('posts-loading')), findsNothing);
      expect(find.text('Scheduled clip'), findsOneWidget);
      reads.gate!.complete();
      reads.gate = null;
      await _settle(tester, clock);
      expect(_rowTone(tester), PostStatusTone.done);

      reads.failure = StateError('offline');
      signal.notify(_postId, ownerUserId: _owner);
      await _settle(tester, clock);
      expect(reads.count, 3);
      expect(find.byIcon(Icons.cloud_off), findsNothing,
          reason: 'A background read that failed shows no error.');
      expect(find.text('Scheduled clip'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a scheduled post is read again 20 s after its time',
        (tester) async {
      final clock = _Clock(DateTime(2026, 12, 8, 9));
      final signal = PostResultSignal();
      addTearDown(signal.close);
      final scheduledAt = clock.now.add(const Duration(minutes: 3));
      final reads = _Reads([_post(scheduledAt)]);

      await tester.pumpWidget(_posts(reads, signal, clock));
      await _settle(tester, clock);
      expect(reads.count, 1);

      reads.answer = [_post(scheduledAt, status: 'PUBLISHED')];
      await _advance(tester, clock, const Duration(minutes: 3, seconds: 15));
      expect(reads.count, 1);
      await _advance(tester, clock, const Duration(seconds: 10));
      await _settle(tester, clock);
      expect(reads.count, 2);
      expect(_rowTone(tester), PostStatusTone.done);

      await _advance(tester, clock, const Duration(hours: 2));
      await _settle(tester, clock);
      expect(reads.count, 2, reason: 'A finished post keeps no timer.');
      expect(tester.takeException(), isNull);
    });

    testWidgets('nothing scheduled or sending keeps no timer', (tester) async {
      final clock = _Clock(DateTime(2026, 12, 8, 9));
      final signal = PostResultSignal();
      addTearDown(signal.close);
      final reads = _Reads([
        _post(clock.now.subtract(const Duration(minutes: 3)),
            status: 'PUBLISHED'),
      ]);

      await tester.pumpWidget(_posts(reads, signal, clock));
      await _settle(tester, clock);
      for (var i = 0; i < 6; i++) {
        await _advance(tester, clock, const Duration(minutes: 20));
      }
      expect(reads.count, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('in the background nothing is read; coming back reads once',
        (tester) async {
      final clock = _Clock(DateTime(2026, 12, 8, 9));
      final signal = PostResultSignal();
      addTearDown(signal.close);
      final scheduledAt = clock.now.add(const Duration(minutes: 1));
      final reads = _Reads([_post(scheduledAt)]);

      await tester.pumpWidget(_posts(reads, signal, clock));
      await _settle(tester, clock);
      expect(reads.count, 1);

      _lifecycle(tester, _toBackground);
      await tester.pump();
      signal.notify(_postId, ownerUserId: _owner);
      await tester.pump();
      await _advance(tester, clock, const Duration(minutes: 5));
      expect(reads.count, 1);

      reads.answer = [_post(scheduledAt, status: 'PUBLISHED')];
      _lifecycle(tester, _toFront);
      await _settle(tester, clock);
      expect(reads.count, 2);
      expect(_rowTone(tester), PostStatusTone.done);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'another account ignores the result and a late read never lands',
        (tester) async {
      final clock = _Clock(DateTime(2026, 12, 8, 9));
      final signal = PostResultSignal();
      addTearDown(signal.close);
      final scheduledAt = clock.now.subtract(const Duration(minutes: 1));
      final reads = _Reads([_post(scheduledAt)]);

      await tester.pumpWidget(_posts(reads, signal, clock));
      await _settle(tester, clock);

      signal.notify(_postId, ownerUserId: 'someone-else');
      await tester.pump();
      expect(reads.count, 1);

      reads
        ..gate = Completer<void>()
        ..answer = [
          _post(scheduledAt, status: 'PUBLISHED', caption: 'Earlier account')
        ];
      signal.notify(_postId, ownerUserId: _owner);
      await tester.pump();
      expect(reads.count, 2);

      sessions.signIn(
          AuthSession.authenticated(userId: 'next-owner', idToken: 'next'));
      await tester.pump();
      reads.gate!.complete();
      await _settle(tester, clock);
      expect(find.text('Earlier account'), findsNothing);
      expect(find.text('Scheduled clip'), findsNothing);

      signal.notify(_postId, ownerUserId: 'next-owner');
      await _advance(tester, clock, const Duration(minutes: 5));
      expect(reads.count, 2,
          reason: 'A list closed for the earlier account never reads again.');
      expect(tester.takeException(), isNull);
    });

    // Whole-code check 2026-12-23, item 6.
    testWidgets('back two hours after the post time, under a page: reads once',
        (tester) async {
      final clock = _Clock(DateTime(2026, 12, 8, 9));
      final signal = PostResultSignal();
      addTearDown(signal.close);
      final scheduledAt = clock.now.add(const Duration(minutes: 1));
      final reads = _Reads([_post(scheduledAt)]);
      await tester.pumpWidget(_posts(reads, signal, clock));
      await _settle(tester, clock);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(navigator.push(MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Covering page')))));
      await _settle(tester, clock);

      _lifecycle(tester, _toBackground);
      await tester.pump();
      clock.now = clock.now.add(const Duration(hours: 2));
      reads.answer = [_post(scheduledAt, status: 'PUBLISHED')];
      _lifecycle(tester, _toFront);
      await _settle(tester, clock);
      expect(reads.count, 1);

      navigator.pop();
      await _settle(tester, clock);
      await _settle(tester, clock);
      expect(reads.count, 2);
      expect(_rowTone(tester), PostStatusTone.done);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a page covering the list waits; closing it reads the result',
        (tester) async {
      final clock = _Clock(DateTime(2026, 12, 8, 9));
      final signal = PostResultSignal();
      addTearDown(signal.close);
      final scheduledAt = clock.now.add(const Duration(hours: 2));
      final reads = _Reads([_post(scheduledAt)]);

      await tester.pumpWidget(_posts(reads, signal, clock));
      await _settle(tester, clock);
      expect(reads.count, 1);

      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(navigator.push(MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Covering page')))));
      await _settle(tester, clock);
      reads.answer = [_post(scheduledAt, status: 'PUBLISHED')];
      signal.notify(_postId, ownerUserId: _owner);
      await tester.pump();
      expect(reads.count, 1);

      navigator.pop();
      await _settle(tester, clock);
      await _settle(tester, clock);
      expect(reads.count, 2);
      expect(_rowTone(tester), PostStatusTone.done);
      expect(tester.takeException(), isNull);
    });
  });

  group('Post details', () {
    testWidgets('reads again only for its own post', (tester) async {
      final signal = PostResultSignal();
      addTearDown(signal.close);
      final scheduledAt = DateTime(2026, 12, 8, 9);
      var reads = 0;
      await tester.pumpWidget(MaterialApp(
          home: PostDetailScreen(
        post: _post(scheduledAt),
        refreshOnOpen: false,
        postResultSignal: signal,
        loadPost: (id) async {
          reads++;
          return _post(scheduledAt, status: 'PUBLISHED');
        },
      )));
      await tester.pump();
      expect(reads, 0);

      signal.notify('another-post', ownerUserId: _owner);
      await tester.pump();
      expect(reads, 0);
      signal.notify(_postId, ownerUserId: 'someone-else');
      await tester.pump();
      expect(reads, 0);

      signal.notify(_postId, ownerUserId: _owner);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(reads, 1);
      expect(find.text('ส่งสำเร็จ'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('Calendar', () {
    CalendarPostResult calendarPost(DateTime at) => CalendarPostResult(
        id: _postId,
        caption: 'Calendar clip',
        videoS3Key: 'uploads/$_postId.mp4',
        platforms: const ['TIKTOK'],
        status: 'QUEUED',
        createdAt: at.subtract(const Duration(hours: 1)),
        scheduledAt: at);

    testWidgets('an open calendar reads again; a hidden tab waits for its turn',
        (tester) async {
      final now = DateTime(2026, 12, 8, 9);
      final signal = PostResultSignal();
      addTearDown(signal.close);
      var reads = 0;
      Widget calendar({required bool active}) => MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: CalendarScreen(
                now: () => now,
                isActive: active,
                postResultSignal: signal,
                loadCalendarPosts: () async {
                  reads++;
                  return [calendarPost(now.add(const Duration(days: 1)))];
                },
              ),
            ),
          );

      await tester.pumpWidget(calendar(active: true));
      await tester.pumpAndSettle();
      expect(reads, 1);

      signal.notify(_postId, ownerUserId: 'someone-else');
      await tester.pump();
      expect(reads, 1);

      signal.notify(_postId, ownerUserId: _owner);
      await tester.pumpAndSettle();
      expect(reads, 2);

      await tester.pumpWidget(calendar(active: false));
      await tester.pumpAndSettle();
      signal.notify(_postId, ownerUserId: _owner);
      await tester.pumpAndSettle();
      expect(reads, 2);

      await tester.pumpWidget(calendar(active: true));
      await tester.pumpAndSettle();
      expect(reads, 3, reason: 'Opening the tab reads it, as before.');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
