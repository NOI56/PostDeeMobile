import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/monitoring/postdee_analytics.dart';

void main() {
  test('does not log analytics events while disabled', () async {
    final events = <RecordedAnalyticsEvent>[];
    final analytics = PostDeeAnalytics(
      logEvent: (event) async => events.add(event),
    );

    await analytics.logSignInStarted('google');
    await analytics.logPublishSucceeded(
      platformCount: 2,
      isScheduled: true,
    );

    expect(events, isEmpty);
  });

  test('logs safe auth and publish funnel events when enabled', () async {
    final events = <RecordedAnalyticsEvent>[];
    final analytics = PostDeeAnalytics(
      isEnabled: true,
      logEvent: (event) async => events.add(event),
    );

    await analytics.logSignInStarted('google');
    await analytics.logSignInSucceeded('google');
    await analytics.logPublishStarted(
      platformCount: 2,
      isScheduled: false,
    );
    await analytics.logPublishSucceeded(
      platformCount: 2,
      isScheduled: false,
    );

    expect(
      events.map((event) => event.name),
      [
        'auth_sign_in_started',
        'auth_sign_in_succeeded',
        'post_publish_started',
        'post_publish_succeeded',
      ],
    );
    expect(events.first.parameters, {'provider': 'google'});
    expect(events[2].parameters, {
      'platform_count': 2,
      'is_scheduled': false,
    });
    expect(events[3].parameters, {
      'platform_count': 2,
      'is_scheduled': false,
    });
    for (final event in events) {
      expect(event.parameters.keys, isNot(contains('email')));
      expect(event.parameters.keys, isNot(contains('phone')));
      expect(event.parameters.keys, isNot(contains('token')));
      expect(event.parameters.keys, isNot(contains('caption')));
      expect(event.parameters.keys, isNot(contains('video_s3_key')));
    }
  });

  test('logs failures with a categorical reason only', () async {
    final events = <RecordedAnalyticsEvent>[];
    final analytics = PostDeeAnalytics(
      isEnabled: true,
      logEvent: (event) async => events.add(event),
    );

    await analytics.logPublishFailed(reason: 'network');

    expect(events.single.name, 'post_publish_failed');
    expect(events.single.parameters, {'reason': 'network'});
  });

  test('logs the clip split engine with codes, counts and buckets only',
      () async {
    final events = <RecordedAnalyticsEvent>[];
    final analytics = PostDeeAnalytics(
      isEnabled: true,
      logEvent: (event) async => events.add(event),
    );

    await analytics.logClipSplitEngine(
      firstEngine: 'copy',
      copyParts: 4,
      transcodeParts: 1,
      ffmpegParts: 0,
      joinedParts: 0,
      skipReason: 'none',
      fallbackReason: 'check_failed',
      succeeded: true,
      optimization: 'SUCCEEDED',
      elapsed: const Duration(seconds: 24),
      splitSeconds: 441,
    );
    await analytics.logClipSplitEngine(
      firstEngine: 'ffmpeg',
      copyParts: 0,
      transcodeParts: 0,
      ffmpegParts: 5,
      joinedParts: 3,
      skipReason: 'hdr',
      fallbackReason: 'none',
      succeeded: false,
      optimization: '/data/user/0/app/file.mp4',
    );

    expect(events.first.name, 'clip_split_engine');
    expect(events.first.parameters, {
      'first_engine': 'copy',
      'copy_parts': 4,
      'transcode_parts': 1,
      'ffmpeg_parts': 0,
      'joined_parts': 0,
      'skip_reason': 'none',
      'fallback_reason': 'check_failed',
      'outcome': 'ok',
      'optimization': 'succeeded',
      'elapsed_bucket': '10-30',
      'speed_bucket': '5-20x',
    });
    expect(events.last.parameters['outcome'], 'failed');
    expect(events.last.parameters['speed_bucket'], 'unknown');
    // Unexpected text becomes a plain code and never keeps a path.
    expect(events.last.parameters['optimization'], isNot(contains('/')));
  });

  test('logs the Media3 crash guard with a capped count only', () async {
    final events = <RecordedAnalyticsEvent>[];
    final analytics = PostDeeAnalytics(
      isEnabled: true,
      logEvent: (event) async => events.add(event),
    );

    await analytics.logMedia3CrashGuard(unfinishedJobs: 1);
    await analytics.logMedia3CrashGuard(unfinishedJobs: 40);

    expect(events.map((event) => event.name),
        ['media3_crash_guard', 'media3_crash_guard']);
    expect(events.first.parameters, {'unfinished_jobs': 1});
    expect(events.last.parameters, {'unfinished_jobs': 16});
  });

  test('logs Media3 renders with codes and buckets only', () async {
    final events = <RecordedAnalyticsEvent>[];
    final analytics = PostDeeAnalytics(
      isEnabled: true,
      logEvent: (event) async => events.add(event),
    );

    await analytics.logMedia3Render(
      renderKind: 'watermark',
      engine: 'media3',
      outcome: 'ok',
      elapsed: const Duration(seconds: 12),
      videoSeconds: 59.5,
    );
    await analytics.logMedia3Render(
      renderKind: 'clip_edit',
      engine: 'media3',
      outcome: 'failed',
      failure: 'check_rate',
      nativeError: 'ERROR_CODE_ENCODER_INIT_FAILED /data/user/0/x.mp4',
    );
    await analytics.logMedia3Render(
      renderKind: 'publish',
      engine: 'media3',
      outcome: 'something else',
    );

    expect(events.first.name, 'media3_render');
    expect(events.first.parameters, {
      'render_kind': 'watermark',
      'engine': 'media3',
      'outcome': 'ok',
      'failure': 'none',
      'native_error': 'none',
      'elapsed_bucket': '10-30',
      'video_bucket': '30-60',
      'speed_bucket': '2-5x',
    });
    expect(events[1].parameters['outcome'], 'failed');
    expect(events[1].parameters['failure'], 'check_rate');
    expect(events[1].parameters['native_error'], isNot(contains('/')));
    expect(events[1].parameters['speed_bucket'], 'unknown');
    expect(events.last.parameters['outcome'], 'unknown');
  });
}
