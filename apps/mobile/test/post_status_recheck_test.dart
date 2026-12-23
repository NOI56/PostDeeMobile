import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/notifications/post_result_signal.dart';
import 'package:postdee_mobile/features/shared/post_status_recheck.dart';

final _now = DateTime.utc(2026, 12, 8, 10);

PostSummaryResult _post(String status,
        {DateTime? scheduledAt, DateTime? createdAt}) =>
    PostSummaryResult(
      id: 'post-$status',
      caption: '',
      videoS3Key: '',
      platforms: const ['TIKTOK'],
      status: status,
      createdAt: createdAt ?? _now.subtract(const Duration(days: 1)),
      scheduledAt: scheduledAt,
    );

void main() {
  group('postStatusRecheckDelay', () {
    test('no timer when nothing waits for a result', () {
      expect(postStatusRecheckDelay(const [], now: _now), isNull);
      expect(
          postStatusRecheckDelay([
            _post('PUBLISHED'),
            _post('FAILED'),
            _post('PARTIAL_PUBLISHED'),
            // Waiting to send now, without a time: nothing to wait for.
            _post('QUEUED'),
          ], now: _now),
          isNull);
    });

    test('a scheduled post is checked 20 s after its time', () {
      final post =
          _post('QUEUED', scheduledAt: _now.add(const Duration(minutes: 5)));
      expect(postStatusRecheckDelay([post], now: _now),
          const Duration(minutes: 5, seconds: 20));
    });

    test('a post due later than three hours gets no timer yet', () {
      final post =
          _post('QUEUED', scheduledAt: _now.add(const Duration(hours: 4)));
      expect(postStatusRecheckDelay([post], now: _now), isNull);
    });

    test('a passed post still waiting is checked every 30 s for an hour', () {
      final late =
          _post('QUEUED', scheduledAt: _now.subtract(const Duration(minutes: 5)));
      expect(postStatusRecheckDelay([late], now: _now),
          const Duration(seconds: 30));
      final stale =
          _post('QUEUED', scheduledAt: _now.subtract(const Duration(hours: 2)));
      expect(postStatusRecheckDelay([stale], now: _now), isNull);
    });

    test('a sending post keeps the 30 s cadence; the soonest wait wins', () {
      final sending = _post('PUBLISHING');
      final dueSoon =
          _post('QUEUED', scheduledAt: _now.add(const Duration(seconds: 2)));
      expect(postStatusRecheckDelay([sending], now: _now),
          const Duration(seconds: 30));
      expect(postStatusRecheckDelay([sending, dueSoon], now: _now),
          const Duration(seconds: 22));
    });

    test('long lists leave an old sending post alone', () {
      final old = _post('PUBLISHING',
          createdAt: _now.subtract(const Duration(hours: 3)));
      expect(postStatusRecheckDelay([old], now: _now),
          const Duration(seconds: 30),
          reason: 'Home keeps checking every sending post, as before.');
      expect(
          postStatusRecheckDelay([old], now: _now, limitSendingAge: true),
          isNull);
    });

    test('never shorter than one second', () {
      final post = _post('QUEUED',
          scheduledAt: _now.subtract(const Duration(seconds: 19, milliseconds: 999)));
      expect(postStatusRecheckDelay([post], now: _now),
          const Duration(seconds: 1));
    });
  });

  group('postStatusMayHaveChanged', () {
    test('true for a sending post or a scheduled post whose time passed', () {
      expect(postStatusMayHaveChanged([_post('PUBLISHING')], now: _now), isTrue);
      expect(
          postStatusMayHaveChanged([
            _post('QUEUED', scheduledAt: _now.subtract(const Duration(minutes: 1)))
          ], now: _now),
          isTrue);
    });

    test('false for a future, stale or finished post', () {
      expect(
          postStatusMayHaveChanged([
            _post('QUEUED', scheduledAt: _now.add(const Duration(minutes: 1))),
            _post('QUEUED', scheduledAt: _now.subtract(const Duration(hours: 2))),
            _post('PUBLISHED'),
          ], now: _now),
          isFalse);
    });
  });

  group('postStatusMayHaveChanged with the last read', () {
    final late = _post('QUEUED',
        scheduledAt: _now.subtract(const Duration(hours: 5)));
    bool changed(Duration sinceRead) => postStatusMayHaveChanged([late],
        now: _now, lastReadAt: _now.subtract(sinceRead));

    test('an old waiting post counts until it was read after its time', () {
      expect(changed(const Duration(hours: 6)), isTrue);
      // Read at the very minute, before the server had moved it on.
      expect(changed(const Duration(hours: 5)), isTrue);
      expect(changed(const Duration(hours: 4)), isFalse);
    });
  });

  group('PostResultSignal', () {
    test('delivers the post and its account, and ignores a blank id', () async {
      final signal = PostResultSignal();
      addTearDown(signal.close);
      final events = <PostResultEvent>[];
      final subscription = signal.events.listen(events.add);
      addTearDown(subscription.cancel);
      signal.notify('  ');
      signal.notify(' post-1 ', ownerUserId: 'owner');
      await Future<void>.delayed(Duration.zero);
      expect(events, hasLength(1));
      expect(events.single.postId, 'post-1');
      expect(events.single.ownerUserId, 'owner');
    });
  });
}
