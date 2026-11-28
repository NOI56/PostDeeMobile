import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/calendar/calendar_screen.dart';

// Wednesday 21 October 2026; the default week view shows 19-25 October.
final _now = DateTime(2026, 10, 21, 10);

CalendarPostResult _post(String id,
        {required DateTime at, String status = 'PUBLISHED', String? owner}) =>
    CalendarPostResult(
      id: id,
      caption: 'Clip $id',
      videoS3Key: 'uploads/owner/$id.mp4',
      platforms: const ['TIKTOK'],
      status: status,
      createdAt: status == 'QUEUED' ? _now.subtract(const Duration(days: 1)) : at,
      scheduledAt: status == 'QUEUED' ? at : null,
      publishedAt: status == 'QUEUED' ? null : at,
      userId: owner,
    );

/// The server's `activeSince` rule.
bool _activeSince(CalendarPostResult post, DateTime since) =>
    [post.createdAt, post.scheduledAt, post.publishedAt]
        .any((time) => time != null && !time.isBefore(since));

Widget _app(CalendarScreen calendar) =>
    MaterialApp(home: Scaffold(body: calendar));

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  group('an older period that has not loaded yet', () {
    testWidgets(
        'shows loading, then the empty day after a good read, and an error with retry after a failed one',
        (tester) async {
      final reads = <DateTime, Completer<List<CalendarPostResult>>>{};
      await tester.pumpWidget(_app(CalendarScreen(
        now: () => _now,
        loadCalendarPostsSince: (since) {
          if (since == DateTime(2026, 10, 1)) {
            return Future.value(
                [_post('october', at: DateTime(2026, 10, 21, 9))]);
          }
          return (reads[since] = Completer()).future;
        },
      )));
      await tester.pumpAndSettle();
      await _tapKey(tester, 'calendar-month-view');

      // September is still loading: no "no posts" text, a loading row.
      await _tapKey(tester, 'calendar-previous-period');
      expect(reads.keys, [DateTime(2026, 9, 1)]);
      expect(find.byKey(const ValueKey('calendar-period-loading')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('calendar-empty')), findsNothing);
      expect(find.text('วันที่เลือกยังไม่มีโพสต์'), findsNothing);
      expect(find.byKey(const ValueKey('calendar-period-summary')),
          findsNothing);

      // A good read with no posts: now the day is really empty.
      reads[DateTime(2026, 9, 1)]!.complete([]);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('calendar-period-loading')),
          findsNothing);
      expect(find.byKey(const ValueKey('calendar-empty')), findsOneWidget);
      expect(find.text('วันที่เลือกยังไม่มีโพสต์'), findsOneWidget);

      // August fails: an error with a retry, still no "no posts" text.
      await _tapKey(tester, 'calendar-previous-period');
      reads[DateTime(2026, 8, 1)]!.completeError(const ApiException('down'));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('calendar-period-error')), findsOneWidget);
      expect(find.byKey(const ValueKey('calendar-empty')), findsNothing);
      expect(find.text('วันที่เลือกยังไม่มีโพสต์'), findsNothing);

      reads.clear();
      final retry = find.descendant(
          of: find.byKey(const ValueKey('calendar-period-error')),
          matching: find.text('ลองใหม่'));
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(retry);
      await tester.pump();
      expect(reads.keys, [DateTime(2026, 8, 1)]);
      expect(find.byKey(const ValueKey('calendar-period-loading')),
          findsOneWidget);
      reads[DateTime(2026, 8, 1)]!
          .complete([_post('august', at: DateTime(2026, 8, 1, 9))]);
      await tester.pumpAndSettle();
      expect(find.text('Clip august'), findsOneWidget);
      expect(find.byKey(const ValueKey('calendar-period-error')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('reopening a period whose read failed reads it again',
        (tester) async {
      var failSeptember = true;
      final requested = <DateTime>[];
      await tester.pumpWidget(_app(CalendarScreen(
        now: () => _now,
        loadCalendarPostsSince: (since) async {
          requested.add(since);
          if (since == DateTime(2026, 9, 1) && failSeptember) {
            throw const ApiException('down');
          }
          return [];
        },
      )));
      await tester.pumpAndSettle();
      await _tapKey(tester, 'calendar-month-view');
      await _tapKey(tester, 'calendar-previous-period');
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('calendar-period-error')), findsOneWidget);
      await _tapKey(tester, 'calendar-next-period');
      await tester.pumpAndSettle();
      failSeptember = false;
      await _tapKey(tester, 'calendar-previous-period');
      await tester.pumpAndSettle();
      expect(requested, [
        DateTime(2026, 10, 1),
        DateTime(2026, 9, 1),
        DateTime(2026, 9, 1),
      ]);
      expect(find.byKey(const ValueKey('calendar-empty')), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('status polling', () {
    testWidgets(
        'reloads only the visible month, keeps older months, and stops when nothing is queued',
        (tester) async {
      var server = [
        _post('august', at: DateTime(2026, 8, 1, 9)),
        _post('september', at: DateTime(2026, 9, 1, 9)),
        _post('queued', at: DateTime(2026, 10, 25, 9), status: 'QUEUED'),
      ];
      final requested = <DateTime>[];
      await tester.pumpWidget(_app(CalendarScreen(
        now: () => _now,
        loadCalendarPostsSince: (since) async {
          requested.add(since);
          return server.where((post) => _activeSince(post, since)).toList();
        },
      )));
      await tester.pumpAndSettle();
      await _tapKey(tester, 'calendar-month-view');
      await _tapKey(tester, 'calendar-previous-period');
      await tester.pumpAndSettle();
      await _tapKey(tester, 'calendar-previous-period');
      await tester.pumpAndSettle();
      expect(requested,
          [DateTime(2026, 10, 1), DateTime(2026, 9, 1), DateTime(2026, 8, 1)]);
      expect(find.text('Clip august'), findsOneWidget);

      // August has nothing queued: no polling while it is on screen.
      requested.clear();
      await tester.pump(const Duration(seconds: 65));
      expect(requested, isEmpty);

      // Back in October the queued post is polled, reading October only.
      await _tapKey(tester, 'calendar-next-period');
      await _tapKey(tester, 'calendar-next-period');
      await tester.pumpAndSettle();
      expect(requested, isEmpty);
      server = [
        server[0],
        server[1],
        _post('queued', at: DateTime(2026, 10, 25, 9), status: 'PUBLISHING'),
      ];
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(requested, [DateTime(2026, 10, 1)]);

      server = [
        server[0],
        server[1],
        _post('queued', at: DateTime(2026, 10, 25, 9)),
      ];
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(requested, [DateTime(2026, 10, 1), DateTime(2026, 10, 1)]);

      // Nothing is queued any more: polling stops.
      await tester.pump(const Duration(seconds: 95));
      expect(requested, hasLength(2));

      // The months read earlier are still there.
      await _tapKey(tester, 'calendar-previous-period');
      await tester.pumpAndSettle();
      expect(find.text('Clip september'), findsOneWidget);
      expect(requested, hasLength(2));
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a visible-month read drops a post removed in that month',
        (tester) async {
      var server = [
        _post('keep', at: DateTime(2026, 10, 21, 8)),
        _post('queued', at: DateTime(2026, 10, 21, 18), status: 'QUEUED'),
      ];
      await tester.pumpWidget(_app(CalendarScreen(
        now: () => _now,
        loadCalendarPostsSince: (since) async =>
            server.where((post) => _activeSince(post, since)).toList(),
      )));
      await tester.pumpAndSettle();
      expect(find.text('Clip queued'), findsOneWidget);
      server = [server[0]];
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(find.text('Clip queued'), findsNothing);
      expect(find.text('Clip keep'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('an account change drops a poll that was still running',
        (tester) async {
      final sessions = PostDeeAuthSessionStore.instance;
      final original = sessions.session;
      addTearDown(() => sessions.signIn(original));
      sessions.signIn(AuthSession.authenticated(userId: 'owner-a', idToken: 'a'));
      Completer<List<CalendarPostResult>>? poll;
      var reads = 0;
      await tester.pumpWidget(_app(CalendarScreen(
        now: () => _now,
        loadCalendarPostsSince: (since) {
          reads++;
          if (reads == 1) {
            return Future.value([
              _post('a-queued',
                  at: DateTime(2026, 10, 21, 18),
                  status: 'QUEUED',
                  owner: 'owner-a')
            ]);
          }
          if (reads == 2) return (poll = Completer()).future;
          return Future.value(<CalendarPostResult>[]);
        },
      )));
      await tester.pumpAndSettle();
      expect(find.text('Clip a-queued'), findsOneWidget);
      await tester.pump(const Duration(seconds: 30));
      await tester.pump();
      expect(poll, isNotNull);

      sessions.signIn(AuthSession.authenticated(userId: 'owner-b', idToken: 'b'));
      await tester.pumpAndSettle();
      expect(find.text('Clip a-queued'), findsNothing);
      poll!.complete([
        _post('a-late',
            at: DateTime(2026, 10, 21, 19), status: 'QUEUED', owner: 'owner-a')
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Clip a-late'), findsNothing);
      expect(find.text('Clip a-queued'), findsNothing);
      // Owner B has nothing queued, so nothing polls for owner A's posts.
      final afterSwitch = reads;
      await tester.pump(const Duration(seconds: 65));
      expect(reads, afterSwitch);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
