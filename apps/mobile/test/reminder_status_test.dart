import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/reminders/reminder_home_card.dart';
import 'package:postdee_mobile/features/reminders/reminder_post_card.dart';
import 'package:postdee_mobile/features/reminders/reminder_status.dart';
import 'package:postdee_mobile/features/shared/post_status.dart';
import 'package:postdee_mobile/features/shared/post_status_recheck.dart';
import 'package:postdee_mobile/features/shared/postdee_publishing_motion.dart';

// Reminder posts (2026-12-16) never read as sent or published before the
// member says they posted: the status words come from each row's member
// step, Home lists the posts waiting for the member from posts it already
// read, and lists do not poll a post that only waits for the member.

final _created = DateTime.utc(2026, 12, 16, 2);

PostPlatformResult _row(String platform,
        {String status = 'PENDING',
        ReminderState? action,
        bool reminder = true,
        String? error,
        DateTime? notifiedAt}) =>
    PostPlatformResult(
      postId: 'p',
      platform: platform,
      status: status,
      deliveryMode: reminder ? reminderDeliveryMode : null,
      memberAction: action,
      errorMessage: error,
      memberNotifiedAt: notifiedAt,
    );

PostSummaryResult _post(String status, List<PostPlatformResult> rows,
        {String id = 'p', DateTime? scheduledAt, String caption = 'แคปชั่น'}) =>
    PostSummaryResult(
      id: id,
      caption: caption,
      videoS3Key: 'k',
      platforms: [for (final row in rows) row.platform],
      status: status,
      createdAt: _created,
      scheduledAt: scheduledAt,
      platformResults: rows,
    );

Widget _app(Widget child) {
  AppTheme.applyThemeMode(ThemeMode.light);
  return MaterialApp(
    locale: const Locale('th'),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: AppTheme.light,
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

void main() {
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.dark));

  group('names and plans', () {
    test('a name that only repeats the kind is shown once', () {
      expect(reminderNameRepeats('Instagram ส่วนตัว', 'Instagram ส่วนตัว'),
          isTrue);
      // Trimmed, any case, blind to the joiners the app inserts.
      expect(reminderNameRepeats('  facebook⁠  GROUP ', 'Facebook group'),
          isTrue);
      expect(reminderNameRepeats('ร้านของฉัน', 'Instagram ส่วนตัว'), isFalse);
      expect(reminderNameRepeats('Instagram ส่วนตัว 2', 'Instagram ส่วนตัว'),
          isFalse);
      expect(reminderNameRepeats(null, 'Instagram ส่วนตัว'), isFalse);
      expect(reminderNameRepeats('   ', ''), isFalse);
    });

    test('Pro and Business reminder posts use no post credit', () {
      expect(reminderPostsFreeOnPlan('PRO'), isTrue);
      expect(reminderPostsFreeOnPlan('business'), isTrue);
      expect(reminderPostsFreeOnPlan('STARTER'), isFalse);
      expect(reminderPostsFreeOnPlan('BASIC'), isFalse);
      expect(reminderPostsFreeOnPlan(null), isFalse);
    });
  });

  group('post status', () {
    test('a due reminder says it waits for the member, not sending', () {
      final post = _post('PUBLISHING',
          [_row('INSTAGRAM_REELS', action: ReminderState.due)]);
      final info = postStatusInfo(post);
      expect(info.label, 'รอคุณโพสต์');
      expect(info.waitsForMember, isTrue);
      expect(info.tone, PostStatusTone.waiting);
      expect(postStatusInfo(post, languageCode: 'en').label,
          'Waiting for you to post');
      expect(postStatusInfo(post, languageCode: 'ja').label, 'あなたの投稿待ち');
    });

    test('a mixed send group waits for the member while one row is due', () {
      final post = _post('PUBLISHING', [
        _row('TIKTOK', status: 'PUBLISHED', reminder: false),
        _row('INSTAGRAM_REELS', action: ReminderState.due),
      ]);
      expect(postStatusInfo(post).label, 'รอคุณโพสต์');
    });

    test('reminder-only posts never say published or sent', () {
      final scheduled = _post(
          'QUEUED', [_row('INSTAGRAM_REELS', action: ReminderState.waiting)],
          scheduledAt: _created.add(const Duration(hours: 2)));
      expect(postStatusInfo(scheduled).label, 'รอเวลาเตือน');
      expect(postStatusInfo(scheduled, compact: true).label, 'รอเตือน');

      final posted = _post('PUBLISHED', [
        _row('INSTAGRAM_REELS',
            status: 'PUBLISHED', action: ReminderState.posted),
      ]);
      expect(postStatusInfo(posted).label, 'คุณโพสต์แล้ว');
      expect(postStatusInfo(posted).tone, PostStatusTone.done);

      final notPosted = _post('FAILED', [
        _row('INSTAGRAM_REELS',
            status: 'FAILED',
            action: ReminderState.notPosted,
            error: reminderNotPostedError),
      ]);
      expect(postStatusInfo(notPosted).label, 'ไม่ได้โพสต์');
      expect(postStatusInfo(notPosted).tone, PostStatusTone.neutral);

      final expired = _post('FAILED', [
        _row('FACEBOOK_REELS',
            status: 'FAILED',
            action: ReminderState.expired,
            error: reminderExpiredError),
      ]);
      expect(postStatusInfo(expired).label, 'หมดเวลาโพสต์');

      final notSent = _post('FAILED', [
        _row('FACEBOOK_REELS', status: 'FAILED', error: reminderNotSentError),
      ]);
      expect(postStatusInfo(notSent).label, 'ส่งการแจ้งเตือนไม่ได้');
      expect(postStatusInfo(notSent).tone, PostStatusTone.problem);
    });

    test('automatic posts keep their usual words', () {
      final post = _post('PUBLISHED', [
        _row('TIKTOK', status: 'PUBLISHED', reminder: false),
      ]);
      final info = postStatusInfo(post);
      expect(info.waitsForMember, isFalse);
      expect(info.label, isNot('คุณโพสต์แล้ว'));
    });

    test('each row reads its own step', () {
      expect(
          postPlatformDeliveryLabel(
              _row('INSTAGRAM_REELS', action: ReminderState.due)),
          'รอคุณโพสต์');
      expect(
          postPlatformDeliveryLabel(
              _row('INSTAGRAM_REELS',
                  status: 'PUBLISHED', action: ReminderState.posted),
              languageCode: 'en'),
          'You posted');
      expect(
          postPlatformDeliveryLabel(
              _row('FACEBOOK_REELS', status: 'FAILED'),
              languageCode: 'es'),
          'Recordatorio no enviado');
      expect(reminderErrorText(reminderExpiredError, 'en'),
          'No answer within 7 days of the reminder.');
      expect(reminderErrorText('Something else', 'th'), isNull);
      expect(
          reminderKindLabel('th', ReminderAccountKind.personal,
              platform: 'INSTAGRAM_REELS'),
          'Instagram ส่วนตัว');
      expect(
          reminderKindLabel('en', ReminderAccountKind.group,
              platform: 'FACEBOOK_REELS'),
          'Facebook group');
    });
  });

  group('rechecks', () {
    test('a post that only waits for the member is not polled', () {
      final now = _created.add(const Duration(minutes: 5));
      final waiting = _post('PUBLISHING',
          [_row('INSTAGRAM_REELS', action: ReminderState.due)]);
      expect(postOnlyWaitsForMember(waiting), isTrue);
      expect(postStatusRecheckDelay([waiting], now: now), isNull);
      expect(postStatusMayHaveChanged([waiting], now: now), isFalse);

      // A mixed group whose automatic row is still sending is polled.
      final sending = _post('PUBLISHING', [
        _row('TIKTOK', status: 'PUBLISHING', reminder: false),
        _row('INSTAGRAM_REELS', action: ReminderState.due),
      ]);
      expect(postOnlyWaitsForMember(sending), isFalse);
      expect(postStatusRecheckDelay([sending], now: now),
          postStatusRecheckCadence);
    });
  });

  group('Home card', () {
    test('lists only posts that wait for the member, newest reminder first',
        () {
      final older = _post(
          'PUBLISHING',
          [
            _row('INSTAGRAM_REELS',
                action: ReminderState.due,
                notifiedAt: DateTime.utc(2026, 12, 15)),
          ],
          id: 'older');
      final newer = _post(
          'PUBLISHING',
          [
            _row('FACEBOOK_REELS',
                action: ReminderState.due,
                notifiedAt: DateTime.utc(2026, 12, 16)),
          ],
          id: 'newer');
      final done = _post('PUBLISHED', [
        _row('INSTAGRAM_REELS',
            status: 'PUBLISHED', action: ReminderState.posted),
      ], id: 'done');
      final automatic = _post(
          'PUBLISHING', [_row('TIKTOK', status: 'PUBLISHING', reminder: false)],
          id: 'auto');
      expect(
          postsWaitingForMember([older, done, automatic, newer])
              .map((post) => post.id),
          ['newer', 'older']);
    });

    testWidgets('shows the waiting posts and opens the one tapped',
        (tester) async {
      final post = _post(
          'PUBLISHING',
          [
            _row('INSTAGRAM_REELS',
                action: ReminderState.due,
                notifiedAt: DateTime.utc(2026, 12, 16, 3)),
          ],
          id: 'p1',
          caption: 'ลดราคาวันนี้\nบรรทัดสอง');
      PostSummaryResult? opened;
      await tester.pumpWidget(_app(ReminderHomeCard(
          posts: [post], onOpen: (value) => opened = value)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('reminder-home-card')), findsOneWidget);
      expect(find.text('มี 1 โพสต์รอคุณโพสต์เอง'), findsOneWidget);
      expect(find.text('ลดราคาวันนี้'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('reminder-home-row-p1')));
      expect(opened?.id, 'p1');
    });

    testWidgets('shows nothing without waiting posts', (tester) async {
      await tester.pumpWidget(
          _app(ReminderHomeCard(posts: const [], onOpen: (_) {})));
      expect(find.byKey(const ValueKey('reminder-home-card')), findsNothing);
    });
  });

  group('post details card', () {
    testWidgets('a due reminder offers to post now', (tester) async {
      var opened = 0;
      await tester.pumpWidget(_app(ReminderPostCard(
          post: _post('PUBLISHING',
              [_row('INSTAGRAM_REELS', action: ReminderState.due)]),
          onOpen: () => opened++)));
      expect(find.byKey(const ValueKey('reminder-post-card-due')),
          findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('reminder-post-card-open')));
      expect(opened, 1);
    });

    testWidgets('a waiting reminder explains, a finished one hides',
        (tester) async {
      await tester.pumpWidget(_app(ReminderPostCard(
          post: _post('QUEUED',
              [_row('INSTAGRAM_REELS', action: ReminderState.waiting)]),
          onOpen: () {})));
      expect(find.byKey(const ValueKey('reminder-post-card-waiting')),
          findsOneWidget);

      await tester.pumpWidget(_app(ReminderPostCard(
          post: _post('PUBLISHED', [
            _row('INSTAGRAM_REELS',
                status: 'PUBLISHED', action: ReminderState.posted),
          ]),
          onOpen: () {})));
      expect(find.byKey(const ValueKey('reminder-post-card-waiting')),
          findsNothing);
      expect(find.byKey(const ValueKey('reminder-post-card-due')),
          findsNothing);
    });
  });
}
