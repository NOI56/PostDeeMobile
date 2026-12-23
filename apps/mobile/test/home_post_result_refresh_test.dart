import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/notifications/post_result_signal.dart';
import 'package:postdee_mobile/features/shared/post_status.dart';
import 'package:postdee_mobile/features/shared/post_status_pill.dart';

// Home reads its latest posts again when a post result arrives, and on its
// own shortly after a listed scheduled post's time (bug B1, 2026-12-08).

const _owner = 'home-result-owner';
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
      videoS3Key: '',
      platforms: const ['TIKTOK'],
      status: status,
      createdAt: scheduledAt.subtract(const Duration(hours: 1)),
      scheduledAt: scheduledAt,
    );

PostSummaryResult _upcoming(String id, String caption, DateTime at) =>
    PostSummaryResult(
      id: id,
      caption: caption,
      videoS3Key: '',
      platforms: const ['TIKTOK'],
      status: 'QUEUED',
      createdAt: at.subtract(const Duration(days: 1)),
      scheduledAt: at,
    );

Widget _home({
  required Future<List<PostSummaryResult>> Function() loadPosts,
  required PostResultSignal signal,
  required _Clock clock,
  Future<List<PostSummaryResult>> Function()? loadScheduled,
}) =>
    MaterialApp(
      locale: const Locale('th'),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        body: HomeScreen(
          now: clock.call,
          postResultSignal: signal,
          loadRecentPosts: loadPosts,
          loadSubscription: () async => const SubscriptionStatusResult(
            userId: _owner,
            plan: 'PRO',
            status: 'ACTIVE',
            canSchedule: true,
            canUseAiCaptions: true,
            canUseAnalytics: true,
          ),
          loadDrafts: () async => [],
          loadClipGroups: () async => [],
          loadConnections: () async => [],
          loadScheduledPosts: loadScheduled ?? () async => [],
          loadLinkProfile: () async => null,
          loadServiceStatus: () async => const [],
          onCreatePost: () async {},
        ),
      ),
    );

/// Moves the screen's clock and the test's timers together.
Future<void> _advance(WidgetTester tester, _Clock clock, Duration by) async {
  clock.now = clock.now.add(by);
  await tester.pump(by);
}

Future<void> _settle(WidgetTester tester, _Clock clock) async {
  for (var i = 0; i < 5; i++) {
    await _advance(tester, clock, const Duration(milliseconds: 100));
  }
}

PostStatusTone _rowTone(WidgetTester tester) => tester
    .widget<PostStatusPill>(find.descendant(
        of: find.byKey(const ValueKey('home-publishing-$_postId')),
        matching: find.byType(PostStatusPill)))
    .info
    .tone;

void _resume(TestWidgetsFlutterBinding binding) {
  if (binding.lifecycleState == AppLifecycleState.paused) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  }
  if (binding.lifecycleState == AppLifecycleState.hidden) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  }
  if (binding.lifecycleState != AppLifecycleState.resumed) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }
}

void main() {
  final sessions = PostDeeAuthSessionStore.instance;

  setUp(() {
    _resume(TestWidgetsFlutterBinding.ensureInitialized());
    sessions.signIn(
        AuthSession.authenticated(userId: _owner, idToken: 'owner-token'));
  });
  tearDown(() {
    sessions.clear();
    _resume(TestWidgetsFlutterBinding.ensureInitialized());
  });

  testWidgets('a post result re-reads the latest posts and keeps the rows',
      (tester) async {
    final clock = _Clock(DateTime(2026, 12, 8, 9));
    final signal = PostResultSignal();
    addTearDown(signal.close);
    final scheduledAt = clock.now.subtract(const Duration(seconds: 5));
    var answer = [_post(scheduledAt)];
    Completer<void>? gate;
    var reads = 0;
    Future<List<PostSummaryResult>> load() async {
      reads++;
      if (gate != null) await gate.future;
      return answer;
    }

    await tester.pumpWidget(
        _home(loadPosts: load, signal: signal, clock: clock));
    await _settle(tester, clock);
    expect(reads, 1);
    expect(_rowTone(tester), PostStatusTone.waiting);

    gate = Completer<void>();
    answer = [_post(scheduledAt, status: 'PUBLISHED')];
    signal.notify(_postId, ownerUserId: _owner);
    await tester.pump();
    expect(reads, 2);
    // The row stays on screen while the quiet read runs.
    expect(find.text('Scheduled clip'), findsOneWidget);
    gate.complete();
    gate = null;
    await _settle(tester, clock);
    expect(_rowTone(tester), PostStatusTone.done);
    expect(find.text('โหลดโพสต์ล่าสุดไม่สำเร็จ'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a scheduled post is read again 20 s after its time, then every 30 s while sending',
      (tester) async {
    final clock = _Clock(DateTime(2026, 12, 8, 9));
    final signal = PostResultSignal();
    addTearDown(signal.close);
    final scheduledAt = clock.now.add(const Duration(minutes: 2));
    var answer = [_post(scheduledAt)];
    var reads = 0;
    Future<List<PostSummaryResult>> load() async {
      reads++;
      return answer;
    }

    await tester.pumpWidget(
        _home(loadPosts: load, signal: signal, clock: clock));
    await _settle(tester, clock);
    expect(reads, 1);

    answer = [_post(scheduledAt, status: 'PUBLISHING')];
    await _advance(tester, clock, const Duration(minutes: 2, seconds: 15));
    expect(reads, 1, reason: 'Nothing is read before the post is due.');
    await _advance(tester, clock, const Duration(seconds: 10));
    await _settle(tester, clock);
    expect(reads, 2);

    // The next check is 30 s after the due read (at 2:20).
    answer = [_post(scheduledAt, status: 'PUBLISHED')];
    await _advance(tester, clock, const Duration(seconds: 20));
    expect(reads, 2);
    await _advance(tester, clock, const Duration(seconds: 10));
    await _settle(tester, clock);
    expect(reads, 3);
    expect(_rowTone(tester), PostStatusTone.done);

    await _advance(tester, clock, const Duration(hours: 2));
    await _settle(tester, clock);
    expect(reads, 3, reason: 'A finished post keeps no timer.');
    expect(tester.takeException(), isNull);
  });

  testWidgets('nothing scheduled or sending keeps no timer', (tester) async {
    final clock = _Clock(DateTime(2026, 12, 8, 9));
    final signal = PostResultSignal();
    addTearDown(signal.close);
    var reads = 0;
    Future<List<PostSummaryResult>> load() async {
      reads++;
      return [
        _post(clock.now.subtract(const Duration(minutes: 3)),
            status: 'PUBLISHED'),
        // Scheduled for tomorrow: beyond the window a timer looks at.
        PostSummaryResult(
          id: 'tomorrow',
          caption: 'Tomorrow clip',
          videoS3Key: '',
          platforms: const ['TIKTOK'],
          status: 'QUEUED',
          createdAt: clock.now,
          scheduledAt: clock.now.add(const Duration(days: 1)),
        ),
      ];
    }

    await tester.pumpWidget(
        _home(loadPosts: load, signal: signal, clock: clock));
    await _settle(tester, clock);
    for (var i = 0; i < 6; i++) {
      await _advance(tester, clock, const Duration(minutes: 20));
    }
    expect(reads, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'in the background nothing is read; coming back reads once',
      (tester) async {
    final clock = _Clock(DateTime(2026, 12, 8, 9));
    final signal = PostResultSignal();
    addTearDown(signal.close);
    final scheduledAt = clock.now.add(const Duration(minutes: 1));
    var answer = [_post(scheduledAt)];
    var reads = 0;
    Future<List<PostSummaryResult>> load() async {
      reads++;
      return answer;
    }

    await tester.pumpWidget(
        _home(loadPosts: load, signal: signal, clock: clock));
    await _settle(tester, clock);
    expect(reads, 1);

    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    signal.notify(_postId, ownerUserId: _owner);
    await tester.pump();
    await _advance(tester, clock, const Duration(minutes: 5));
    expect(reads, 1);

    answer = [_post(scheduledAt, status: 'PUBLISHED')];
    for (final state in const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await _settle(tester, clock);
    expect(reads, 2);
    expect(_rowTone(tester), PostStatusTone.done);
    expect(tester.takeException(), isNull);
  });

  // Whole-code check 2026-12-23, item 6: the one-hour limit is for the
  // repeating timer; back after longer, Home kept saying "waiting".
  for (final covered in [false, true]) {
    testWidgets(
        'back two hours after the post time reads once'
        '${covered ? ', when the page over Home closes' : ''}',
        (tester) async {
      final clock = _Clock(DateTime(2026, 12, 8, 9));
      final signal = PostResultSignal();
      addTearDown(signal.close);
      final scheduledAt = clock.now.add(const Duration(minutes: 1));
      var answer = [_post(scheduledAt)];
      var reads = 0;
      await tester.pumpWidget(_home(
          loadPosts: () async {
            reads++;
            return answer;
          },
          signal: signal,
          clock: clock));
      await _settle(tester, clock);
      if (covered) {
        unawaited(Navigator.of(tester.element(find.byType(HomeScreen))).push(
            MaterialPageRoute<void>(builder: (_) => const Text('Cover'))));
        await _settle(tester, clock);
      }
      expect(reads, 1);

      Future<void> leaveFor(Duration away) async {
        for (final state in const [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pump();
        clock.now = clock.now.add(away);
        _resume(tester.binding);
        await _settle(tester, clock);
      }

      await leaveFor(const Duration(hours: 2));
      if (covered) {
        expect(reads, 1);
        Navigator.of(tester.element(find.text('Cover'))).pop();
        await _settle(tester, clock);
      }
      expect(reads, 2);
      // Still waiting in that answer: the late post is not read again on
      // its own, nor each time the app comes back.
      await _advance(tester, clock, const Duration(minutes: 5));
      await leaveFor(const Duration(minutes: 5));
      expect(reads, 2);

      answer = [_post(scheduledAt, status: 'PUBLISHED')];
      signal.notify(_postId, ownerUserId: _owner);
      await _settle(tester, clock);
      expect(_rowTone(tester), PostStatusTone.done);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('back after two hours without internet, the read is retried',
      (tester) async {
    final clock = _Clock(DateTime(2026, 12, 8, 9));
    final signal = PostResultSignal();
    addTearDown(signal.close);
    final scheduledAt = clock.now.add(const Duration(minutes: 1));
    var answer = [_post(scheduledAt)];
    var offline = false;
    var reads = 0;
    await tester.pumpWidget(_home(
        loadPosts: () async {
          reads++;
          if (offline) throw StateError('offline');
          return answer;
        },
        signal: signal,
        clock: clock));
    await _settle(tester, clock);
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    clock.now = clock.now.add(const Duration(hours: 2));
    offline = true;
    _resume(tester.binding);
    await _settle(tester, clock);
    expect(reads, 2);
    expect(_rowTone(tester), PostStatusTone.waiting);

    offline = false;
    answer = [_post(scheduledAt, status: 'PUBLISHED')];
    await _advance(tester, clock, const Duration(seconds: 31));
    await _settle(tester, clock);
    expect(reads, 3);
    expect(_rowTone(tester), PostStatusTone.done);
  });

  testWidgets(
      'another account ignores the result and a late read never lands',
      (tester) async {
    final clock = _Clock(DateTime(2026, 12, 8, 9));
    final signal = PostResultSignal();
    addTearDown(signal.close);
    final scheduledAt = clock.now.subtract(const Duration(minutes: 1));
    final reads = <Completer<List<PostSummaryResult>>>[];
    Future<List<PostSummaryResult>> load() {
      final read = Completer<List<PostSummaryResult>>();
      reads.add(read);
      return read.future;
    }

    await tester.pumpWidget(
        _home(loadPosts: load, signal: signal, clock: clock));
    reads.single.complete([_post(scheduledAt)]);
    await _settle(tester, clock);
    expect(find.text('Scheduled clip'), findsOneWidget);

    signal.notify(_postId, ownerUserId: 'someone-else');
    await tester.pump();
    expect(reads, hasLength(1));

    signal.notify(_postId, ownerUserId: _owner);
    await tester.pump();
    expect(reads, hasLength(2));

    sessions.signIn(
        AuthSession.authenticated(userId: 'next-owner', idToken: 'next'));
    await tester.pump();
    expect(reads, hasLength(3));
    reads[2].complete(const []);
    await _settle(tester, clock);
    reads[1].complete(
        [_post(scheduledAt, status: 'PUBLISHED', caption: 'Earlier account')]);
    await _settle(tester, clock);
    expect(find.text('Earlier account'), findsNothing);
    expect(find.text('Scheduled clip'), findsNothing);

    signal.notify(_postId, ownerUserId: _owner);
    await tester.pump();
    expect(reads, hasLength(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a page covering Home waits; closing it reads the result',
      (tester) async {
    final clock = _Clock(DateTime(2026, 12, 8, 9));
    final signal = PostResultSignal();
    addTearDown(signal.close);
    final scheduledAt = clock.now.subtract(const Duration(seconds: 5));
    var answer = [_post(scheduledAt)];
    var reads = 0;
    Future<List<PostSummaryResult>> load() async {
      reads++;
      return answer;
    }

    await tester.pumpWidget(
        _home(loadPosts: load, signal: signal, clock: clock));
    await _settle(tester, clock);
    expect(reads, 1);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(navigator.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Covering page')))));
    await _settle(tester, clock);
    expect(find.text('Covering page'), findsOneWidget);

    answer = [_post(scheduledAt, status: 'PUBLISHED')];
    signal.notify(_postId, ownerUserId: _owner);
    await tester.pump();
    expect(reads, 1);

    navigator.pop();
    await _settle(tester, clock);
    await _settle(tester, clock);
    expect(reads, 2);
    expect(_rowTone(tester), PostStatusTone.done);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the next scheduled post card moves on when its time comes',
      (tester) async {
    final clock = _Clock(DateTime(2026, 12, 8, 9));
    final signal = PostResultSignal();
    addTearDown(signal.close);
    final scheduled = [
      _upcoming('first', 'First upcoming',
          clock.now.add(const Duration(minutes: 1))),
      _upcoming('second', 'Second upcoming',
          clock.now.add(const Duration(hours: 2))),
    ];
    var scheduledReads = 0;

    await tester.pumpWidget(_home(
        loadPosts: () async => const [],
        signal: signal,
        clock: clock,
        loadScheduled: () async {
          scheduledReads++;
          return scheduled;
        }));
    await _settle(tester, clock);
    expect(find.text('First upcoming'), findsOneWidget);
    expect(find.text('Second upcoming'), findsNothing);

    await _advance(tester, clock, const Duration(seconds: 62));
    await _settle(tester, clock);
    expect(find.text('First upcoming'), findsNothing);
    expect(find.text('Second upcoming'), findsOneWidget);
    expect(scheduledReads, 1, reason: 'Moving on needs no read.');
    expect(tester.takeException(), isNull);
  });
}
