import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/calendar/calendar_screen.dart';
import 'package:postdee_mobile/features/posts/post_change_window.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';

final _now = DateTime(2030, 11, 3, 10);

const _rescheduleClosed = (
  postRescheduleWindowClosedThai,
  postRescheduleWindowClosedEnglish
);
const _cancelClosed = (postCancelWindowClosedThai, postCancelWindowClosedEnglish);
const _changeClosed = (postChangeWindowClosedThai, postChangeWindowClosedEnglish);
const _captionClosed = (
  'ใกล้เวลาโพสต์แล้ว แก้แคปชั่นไม่ได้',
  'It is too close to the scheduled time to edit the caption.'
);

String _copy(String language, (String, String) copy) =>
    postDeeTextForLocale(language, copy.$1, copy.$2);

Duration _left(int minutes, int seconds) =>
    Duration(minutes: minutes, seconds: seconds);

SubscriptionStatusResult _pro() => const SubscriptionStatusResult(
    userId: 'calendar-user',
    plan: 'PRO',
    status: 'ACTIVE',
    canSchedule: true,
    canUseAiCaptions: false,
    canUseAnalytics: false);

ScheduledPostResult _scheduled(Duration left, {String caption = 'โพสต์รอส่ง'}) =>
    ScheduledPostResult(
        id: 'window-post',
        caption: caption,
        videoS3Key: 'uploads/window.mp4',
        platforms: const ['TIKTOK'],
        scheduledAt: _now.add(left),
        status: 'QUEUED',
        createdAt: _now);

PostSummaryResult _summary(DateTime scheduledAt, {String status = 'QUEUED'}) =>
    PostSummaryResult(
        id: 'window-post',
        caption: 'โพสต์รอส่ง',
        videoS3Key: 'uploads/window.mp4',
        platforms: const ['TIKTOK'],
        status: status,
        createdAt: _now,
        scheduledAt: scheduledAt,
        updatedAt: _now);

Widget _app(Widget home, {String language = 'th'}) => MaterialApp(
      theme: AppTheme.light,
      locale: Locale(language),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(body: home),
    );

class _CancelClient extends PostDeeApiClient {
  _CancelClient(this.error);
  final Object error;
  int cancels = 0;

  @override
  Future<void> cancelPost(String postId) async {
    cancels++;
    throw error;
  }
}

void main() {
  group('window rules', () {
    test('edit closes at 6 minutes: 5:59 closed, 6:00 closed, 6:01 open', () {
      expect(postEditWindowOpen(_now.add(_left(5, 59)), _now), isFalse);
      expect(postEditWindowOpen(_now.add(_left(6, 0)), _now), isFalse);
      expect(postEditWindowOpen(_now.add(_left(6, 1)), _now), isTrue);
    });

    test('cancel closes at 5 minutes: 4:59 closed, 5:00 closed, 5:01 open',
        () {
      expect(postCancelWindowOpen(_now.add(_left(4, 59)), _now), isFalse);
      expect(postCancelWindowOpen(_now.add(_left(5, 0)), _now), isFalse);
      expect(postCancelWindowOpen(_now.add(_left(5, 1)), _now), isTrue);
      // Between the two windows only cancel is still open.
      expect(postCancelWindowOpen(_now.add(_left(5, 59)), _now), isTrue);
    });

    test('closes-in counts down to the window and stops after it', () {
      expect(postWindowClosesIn(_now.add(_left(6, 1)), _now, postEditWindowLead),
          const Duration(seconds: 1));
      expect(
          postWindowClosesIn(_now.add(_left(5, 59)), _now, postEditWindowLead),
          isNull);
    });

    test('every new message has Vietnamese and Filipino copy', () {
      for (final english in [
        postEditWindowIntroEnglish,
        postRescheduleWindowClosedEnglish,
        postCancelWindowClosedEnglish,
        postChangeWindowClosedEnglish,
        'Saving as a Facebook Page draft is not available right now, so this post was not sent. Choose Publish to Page and try again.',
        'Saving as a Page draft is not available right now. This video will be published to the Page.',
        'Saving as a Page draft is not available right now.',
        'Choose Publish to Page before saving.',
      ]) {
        for (final language in ['vi', 'tl']) {
          expect(translatePostDeeEnglish(language, english), isNot(english),
              reason: '$language copy for "$english"');
        }
      }
      expect(translatePostDeeEnglish('vi', postEditWindowIntroEnglish),
          contains('6 phút'));
      expect(translatePostDeeEnglish('tl', postEditWindowIntroEnglish),
          contains('6 na minuto'));
    });
  });

  group('calendar actions', () {
    Future<void> openActions(WidgetTester tester, CalendarScreen calendar,
        {String language = 'th'}) async {
      await tester.pumpWidget(_app(calendar, language: language));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('โพสต์รอส่ง'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('โพสต์รอส่ง'));
      await tester.pumpAndSettle();
    }

    bool enabled(WidgetTester tester, String key) =>
        tester.widget<ListTile>(find.byKey(ValueKey(key))).enabled;

    for (final language in ['th', 'en', 'vi', 'tl']) {
      testWidgets('$language: 6:01 before keeps both actions', (tester) async {
        await openActions(
            tester,
            CalendarScreen(
                now: () => _now,
                loadScheduledPosts: () async => [_scheduled(_left(6, 1))]),
            language: language);
        expect(enabled(tester, 'calendar-action-reschedule'), isTrue);
        expect(enabled(tester, 'calendar-action-cancel'), isTrue);
        expect(find.text(_copy(language, _rescheduleClosed)), findsNothing);
      });

      testWidgets('$language: 5:59 before turns off reschedule and says why',
          (tester) async {
        await openActions(
            tester,
            CalendarScreen(
                now: () => _now,
                loadScheduledPosts: () async => [_scheduled(_left(5, 59))]),
            language: language);
        expect(enabled(tester, 'calendar-action-reschedule'), isFalse);
        expect(enabled(tester, 'calendar-action-cancel'), isTrue);
        expect(find.text(_copy(language, _rescheduleClosed)), findsOneWidget);
        expect(find.text(_copy(language, _cancelClosed)), findsNothing);
      });

      testWidgets('$language: 4:59 before turns off cancel too',
          (tester) async {
        await openActions(
            tester,
            CalendarScreen(
                now: () => _now,
                loadScheduledPosts: () async => [_scheduled(_left(4, 59))]),
            language: language);
        expect(enabled(tester, 'calendar-action-reschedule'), isFalse);
        expect(enabled(tester, 'calendar-action-cancel'), isFalse);
        expect(find.text(_copy(language, _cancelClosed)), findsOneWidget);
      });
    }

    for (final language in ['th', 'en']) {
      testWidgets('$language: POST_EDIT_WINDOW_CLOSED on reschedule is explained',
          (tester) async {
        var calls = 0;
        await openActions(
            tester,
            CalendarScreen(
              now: () => _now,
              loadScheduledPosts: () async => [_scheduled(const Duration(hours: 2))],
              loadSubscription: () async => _pro(),
              reschedulePost: (_, __) async {
                calls++;
                throw const ApiException('raw provider text',
                    statusCode: 409, code: 'POST_EDIT_WINDOW_CLOSED');
              },
            ),
            language: language);
        await tester.tap(find.byKey(const ValueKey('calendar-action-reschedule')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(language == 'th' ? 'ตกลง' : 'OK'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('postdee-time-confirm')));
        await tester.pumpAndSettle();
        expect(calls, 1);
        expect(find.text(_copy(language, _rescheduleClosed)), findsOneWidget);
        expect(find.textContaining('raw provider text'), findsNothing);
      });

      testWidgets('$language: POST_CANCEL_WINDOW_CLOSED on cancel is explained',
          (tester) async {
        var cancels = 0;
        await openActions(
            tester,
            CalendarScreen(
              now: () => _now,
              loadScheduledPosts: () async => [_scheduled(const Duration(hours: 2))],
              cancelPost: (_) async {
                cancels++;
                throw const ApiException('raw provider text',
                    statusCode: 409, code: 'POST_CANCEL_WINDOW_CLOSED');
              },
              loadPost: (_) async => _summary(_now.add(const Duration(hours: 2))),
            ),
            language: language);
        await tester.tap(find.byKey(const ValueKey('calendar-action-cancel')));
        await tester.pumpAndSettle();
        // The confirm button of the dialog.
        await tester.tap(find
            .text(language == 'th' ? 'ยกเลิกโพสต์' : 'Cancel post')
            .last);
        await tester.pumpAndSettle();
        expect(cancels, 1);
        expect(find.text(_copy(language, _cancelClosed)), findsOneWidget);
        expect(find.textContaining('raw provider text'), findsNothing);
        expect(find.text('โพสต์รอส่ง'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  });

  group('post detail actions', () {
    Future<void> open(WidgetTester tester, DateTime scheduledAt,
        {String language = 'th',
        DateTime Function()? now,
        PostDeeApiClient? client,
        PostDetailReader? loadPost}) async {
      await tester.pumpWidget(_app(
          PostDetailScreen(
              key: ValueKey(scheduledAt),
              post: _summary(scheduledAt),
              apiClient: client,
              loadPost: loadPost,
              refreshOnOpen: false,
              now: now ?? () => _now),
          language: language));
      await tester.pump();
    }

    const edit = ValueKey('post-detail-edit-caption');
    const note = ValueKey('post-detail-change-window-closed');
    const publishNow = ValueKey('post-detail-publish-now');
    final cancel = find.byIcon(Icons.delete_outline);

    for (final language in ['th', 'en', 'vi', 'tl']) {
      testWidgets('$language: windows close at 6 and 5 minutes', (tester) async {
        await open(tester, _now.add(_left(6, 1)), language: language);
        expect(find.byKey(edit), findsOneWidget);
        expect(find.byKey(note), findsNothing);
        expect(cancel, findsOneWidget);
        expect(find.byKey(publishNow), findsOneWidget);

        await open(tester, _now.add(_left(5, 59)), language: language);
        expect(find.byKey(edit), findsNothing);
        expect(find.text(_copy(language, _captionClosed)), findsOneWidget);
        expect(cancel, findsOneWidget);
        expect(find.byKey(publishNow), findsOneWidget);

        await open(tester, _now.add(_left(4, 59)), language: language);
        expect(find.byKey(edit), findsNothing);
        expect(cancel, findsNothing);
        expect(find.text(_copy(language, _changeClosed)), findsOneWidget);
        expect(find.byKey(publishNow), findsOneWidget);
      });
    }

    testWidgets('the edit button goes away when the window closes on screen',
        (tester) async {
      var now = _now;
      await open(tester, _now.add(_left(6, 1)), now: () => now);
      expect(find.byKey(edit), findsOneWidget);
      now = now.add(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      expect(find.byKey(edit), findsNothing);
      expect(cancel, findsOneWidget);
      now = now.add(const Duration(minutes: 1));
      await tester.pump(const Duration(minutes: 1));
      expect(cancel, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    for (final language in ['th', 'en']) {
      testWidgets('$language: POST_CANCEL_WINDOW_CLOSED is explained',
          (tester) async {
        final client = _CancelClient(const ApiException('raw provider text',
            statusCode: 409, code: 'POST_CANCEL_WINDOW_CLOSED'));
        final scheduledAt = _now.add(const Duration(hours: 1));
        await open(tester, scheduledAt,
            language: language,
            client: client,
            loadPost: (_) async => _summary(scheduledAt));
        await tester.tap(cancel);
        await tester.pumpAndSettle();
        await tester.tap(find
            .text(language == 'th' ? 'ยกเลิกโพสต์' : 'Cancel post')
            .last);
        await tester.pumpAndSettle();
        expect(client.cancels, 1);
        expect(find.text(_copy(language, _cancelClosed)), findsOneWidget);
        expect(find.textContaining('raw provider text'), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  });
}
