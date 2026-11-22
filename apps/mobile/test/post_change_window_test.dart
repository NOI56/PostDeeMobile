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

/// The newer publishing path once a platform is held by the publishing
/// service: caption and time close 6 minutes before, cancel 5 minutes before.
const _heldRules = PostChangeRules(
    captionEditLead: Duration(minutes: 6),
    rescheduleLead: Duration(minutes: 6),
    cancelLead: Duration(minutes: 5));

/// The newer publishing path while every platform is still in the outbox.
const _outboxRules = PostChangeRules(
    captionEditLead: Duration(minutes: 6),
    rescheduleLead: Duration(minutes: 6));

/// The earlier publishing path: only the caption closes, 1 minute before.
const _legacyPathRules = PostChangeRules(captionEditLead: Duration(seconds: 60));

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

ScheduledPostResult _scheduled(Duration left,
        {String caption = 'โพสต์รอส่ง', PostChangeRules? rules}) =>
    ScheduledPostResult(
        id: 'window-post',
        caption: caption,
        videoS3Key: 'uploads/window.mp4',
        platforms: const ['TIKTOK'],
        scheduledAt: _now.add(left),
        status: 'QUEUED',
        createdAt: _now,
        changeRules: rules);

PostSummaryResult _summary(DateTime scheduledAt,
        {String status = 'QUEUED', PostChangeRules? rules}) =>
    PostSummaryResult(
        id: 'window-post',
        caption: 'โพสต์รอส่ง',
        videoS3Key: 'uploads/window.mp4',
        platforms: const ['TIKTOK'],
        status: status,
        createdAt: _now,
        scheduledAt: scheduledAt,
        updatedAt: _now,
        changeRules: rules);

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
    test('a lead closes exactly at the boundary: 5:59 closed, 6:00 closed, 6:01 open',
        () {
      const lead = Duration(minutes: 6);
      expect(postWindowOpen(_now.add(_left(5, 59)), _now, lead), isFalse);
      expect(postWindowOpen(_now.add(_left(6, 0)), _now, lead), isFalse);
      expect(postWindowOpen(_now.add(_left(6, 1)), _now, lead), isTrue);
    });

    test('a null lead never closes, even for an overdue post', () {
      expect(postWindowOpen(_now.add(_left(0, 1)), _now, null), isTrue);
      expect(postWindowOpen(_now, _now, null), isTrue);
      expect(postWindowOpen(_now.subtract(const Duration(hours: 1)), _now, null),
          isTrue);
      expect(postWindowClosesIn(_now.add(_left(9, 0)), _now, null), isNull);
    });

    test('closes-in counts down to the window and stops after it', () {
      const lead = Duration(minutes: 6);
      expect(postWindowClosesIn(_now.add(_left(6, 1)), _now, lead),
          const Duration(seconds: 1));
      expect(postWindowClosesIn(_now.add(_left(5, 59)), _now, lead), isNull);
    });

    test('leads come from the post rules, or the earlier rules without them',
        () {
      expect(postDetailCaptionLead(_heldRules), const Duration(minutes: 6));
      expect(postCaptionEditorLead(_heldRules), const Duration(minutes: 6));
      expect(postRescheduleLead(_heldRules), const Duration(minutes: 6));
      expect(postCancelLead(_heldRules), const Duration(minutes: 5));
      expect(postCancelLead(_outboxRules), isNull);

      expect(postDetailCaptionLead(_legacyPathRules),
          const Duration(seconds: 60));
      expect(postRescheduleLead(_legacyPathRules), isNull);
      expect(postCancelLead(_legacyPathRules), isNull);

      // An older server: detail offers the caption until the time itself,
      // the editor locks 1 minute before, time and cancel never close.
      expect(postDetailCaptionLead(null), Duration.zero);
      expect(postCaptionEditorLead(null), const Duration(seconds: 60));
      expect(postRescheduleLead(null), isNull);
      expect(postCancelLead(null), isNull);
    });

    test('the caption editor intro names the real minutes', () {
      const oneMinute = (
        'แก้แคปชั่นได้ก่อนเวลาโพสต์มากกว่า 1 นาที โดยไม่ใช้เครดิต AI หรือโควต้าโพสต์เพิ่ม',
        'Edit captions more than a minute before posting, without using AI credits or extra post quota.'
      );
      // Without rules and with the 60-second rule the line is the earlier one.
      expect(postCaptionEditorIntro(null), oneMinute);
      expect(postCaptionEditorIntro(_legacyPathRules), oneMinute);
      expect(postCaptionEditorIntro(_heldRules), (
        'แก้แคปชั่นได้ก่อนเวลาโพสต์มากกว่า 6 นาที โดยไม่ใช้เครดิต AI หรือโควต้าโพสต์เพิ่ม',
        'Edit captions more than 6 minutes before posting, without using AI credits or extra post quota.'
      ));
      // Odd leads round up so the line never promises more time than allowed.
      expect(
          postCaptionEditorLeadMinutes(
              const PostChangeRules(captionEditLead: Duration(seconds: 90))),
          2);
      expect(
          postCaptionEditorLeadMinutes(
              const PostChangeRules(captionEditLead: Duration.zero)),
          1);
    });

    test('every new message has Vietnamese and Filipino copy', () {
      for (final english in [
        postCaptionEditorIntro(null).$2,
        postCaptionEditorIntro(_heldRules).$2,
        postRescheduleWindowClosedEnglish,
        postCancelWindowClosedEnglish,
        postChangeWindowClosedEnglish,
        'The post credit for this channel was returned.',
        'Saving as a Facebook Page draft is not available right now, so this post was not sent. Choose Publish to Page and try again.',
        'Saving as a Page draft is not available right now. This video will be published to the Page.',
        'Saving as a Page draft is not available right now.',
        'Choose Publish to Page before saving.',
      ]) {
        for (final language in ['vi', 'tl']) {
          final translated = translatePostDeeEnglish(language, english);
          expect(translated, isNot(english),
              reason: '$language copy for "$english"');
          expect(translated, isNot(contains('PostProxy')));
          expect(translated, isNot(contains('PostPeer')));
        }
      }
      final sixMinutes = postCaptionEditorIntro(_heldRules).$2;
      expect(translatePostDeeEnglish('vi', sixMinutes), contains('6 phút'));
      expect(translatePostDeeEnglish('tl', sixMinutes), contains('6 na minuto'));
      final oneMinute = postCaptionEditorIntro(null).$2;
      expect(translatePostDeeEnglish('vi', oneMinute), contains('một phút'));
      expect(translatePostDeeEnglish('tl', oneMinute), contains('isang minuto'));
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

    CalendarScreen calendar(Duration left, PostChangeRules? rules) =>
        CalendarScreen(
            now: () => _now,
            loadScheduledPosts: () async => [_scheduled(left, rules: rules)]);

    for (final language in ['th', 'en', 'vi', 'tl']) {
      testWidgets('$language: 6:01 before keeps both actions', (tester) async {
        await openActions(tester, calendar(_left(6, 1), _heldRules),
            language: language);
        expect(enabled(tester, 'calendar-action-reschedule'), isTrue);
        expect(enabled(tester, 'calendar-action-cancel'), isTrue);
        expect(find.text(_copy(language, _rescheduleClosed)), findsNothing);
      });

      testWidgets('$language: 5:59 before turns off reschedule and says why',
          (tester) async {
        await openActions(tester, calendar(_left(5, 59), _heldRules),
            language: language);
        expect(enabled(tester, 'calendar-action-reschedule'), isFalse);
        expect(enabled(tester, 'calendar-action-cancel'), isTrue);
        expect(find.text(_copy(language, _rescheduleClosed)), findsOneWidget);
        expect(find.text(_copy(language, _cancelClosed)), findsNothing);
      });

      testWidgets('$language: 4:59 before turns off cancel too',
          (tester) async {
        await openActions(tester, calendar(_left(4, 59), _heldRules),
            language: language);
        expect(enabled(tester, 'calendar-action-reschedule'), isFalse);
        expect(enabled(tester, 'calendar-action-cancel'), isFalse);
        expect(find.text(_copy(language, _cancelClosed)), findsOneWidget);
      });
    }

    testWidgets('a post still only in the outbox keeps cancel at 4:59',
        (tester) async {
      await openActions(tester, calendar(_left(4, 59), _outboxRules));
      expect(enabled(tester, 'calendar-action-reschedule'), isFalse);
      expect(enabled(tester, 'calendar-action-cancel'), isTrue);
      expect(find.text(_copy('th', _cancelClosed)), findsNothing);
    });

    for (final (name, rules) in [
      ('the earlier publishing path', _legacyPathRules),
      ('an older server without rules', null),
    ]) {
      for (final (label, left) in [
        ('30 seconds before', _left(0, 30)),
        ('an hour overdue', -const Duration(hours: 1)),
      ]) {
        testWidgets('$name: $label keeps reschedule and cancel',
            (tester) async {
          await openActions(tester, calendar(left, rules));
          expect(enabled(tester, 'calendar-action-reschedule'), isTrue);
          expect(enabled(tester, 'calendar-action-cancel'), isTrue);
          expect(find.text(_copy('th', _rescheduleClosed)), findsNothing);
          expect(find.text(_copy('th', _cancelClosed)), findsNothing);
        });
      }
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
        PostChangeRules? rules,
        DateTime Function()? now,
        PostDeeApiClient? client,
        PostDetailReader? loadPost}) async {
      await tester.pumpWidget(_app(
          PostDetailScreen(
              key: ValueKey((scheduledAt, rules)),
              post: _summary(scheduledAt, rules: rules),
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
        await open(tester, _now.add(_left(6, 1)),
            language: language, rules: _heldRules);
        expect(find.byKey(edit), findsOneWidget);
        expect(find.byKey(note), findsNothing);
        expect(cancel, findsOneWidget);
        expect(find.byKey(publishNow), findsOneWidget);

        await open(tester, _now.add(_left(5, 59)),
            language: language, rules: _heldRules);
        expect(find.byKey(edit), findsNothing);
        expect(find.text(_copy(language, _captionClosed)), findsOneWidget);
        expect(cancel, findsOneWidget);
        expect(find.byKey(publishNow), findsOneWidget);

        await open(tester, _now.add(_left(4, 59)),
            language: language, rules: _heldRules);
        expect(find.byKey(edit), findsNothing);
        expect(cancel, findsNothing);
        expect(find.text(_copy(language, _changeClosed)), findsOneWidget);
        expect(find.byKey(publishNow), findsOneWidget);
      });
    }

    testWidgets('the edit button goes away when the window closes on screen',
        (tester) async {
      var now = _now;
      await open(tester, _now.add(_left(6, 1)),
          rules: _heldRules, now: () => now);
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

    testWidgets('a post still only in the outbox keeps cancel at 4:59',
        (tester) async {
      await open(tester, _now.add(_left(4, 59)), rules: _outboxRules);
      expect(find.byKey(edit), findsNothing);
      expect(find.text(_copy('th', _captionClosed)), findsOneWidget);
      expect(cancel, findsOneWidget);
    });

    group('the earlier publishing path', () {
      testWidgets('the caption closes at 60 seconds and cancel stays',
          (tester) async {
        await open(tester, _now.add(_left(1, 1)), rules: _legacyPathRules);
        expect(find.byKey(edit), findsOneWidget);
        expect(find.byKey(note), findsNothing);
        expect(cancel, findsOneWidget);

        await open(tester, _now.add(_left(0, 59)), rules: _legacyPathRules);
        expect(find.byKey(edit), findsNothing);
        expect(find.text(_copy('th', _captionClosed)), findsOneWidget);
        expect(cancel, findsOneWidget);
        expect(find.byKey(publishNow), findsOneWidget);
      });

      testWidgets('an overdue queued post can still be canceled',
          (tester) async {
        await open(tester, _now.subtract(const Duration(minutes: 3)),
            rules: _legacyPathRules);
        expect(find.byKey(edit), findsNothing);
        expect(find.text(_copy('th', _captionClosed)), findsOneWidget);
        expect(find.text(_copy('th', _changeClosed)), findsNothing);
        expect(cancel, findsOneWidget);
        expect(find.byKey(publishNow), findsOneWidget);
      });

      testWidgets('only the caption window closes on screen', (tester) async {
        var now = _now;
        await open(tester, _now.add(_left(1, 1)),
            rules: _legacyPathRules, now: () => now);
        expect(find.byKey(edit), findsOneWidget);
        now = now.add(const Duration(seconds: 2));
        await tester.pump(const Duration(seconds: 2));
        expect(find.byKey(edit), findsNothing);
        expect(cancel, findsOneWidget);
        now = now.add(const Duration(minutes: 10));
        await tester.pump(const Duration(minutes: 10));
        expect(cancel, findsOneWidget);
        expect(find.text(_copy('th', _changeClosed)), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    });

    group('an older server without rules keeps the earlier screen', () {
      testWidgets('30 seconds before: caption and cancel, no note',
          (tester) async {
        await open(tester, _now.add(_left(0, 30)));
        expect(find.byKey(edit), findsOneWidget);
        expect(find.byKey(note), findsNothing);
        expect(cancel, findsOneWidget);
        expect(find.byKey(publishNow), findsOneWidget);
      });

      testWidgets('overdue: cancel and post now, no caption and no note',
          (tester) async {
        await open(tester, _now.subtract(const Duration(minutes: 3)));
        expect(find.byKey(edit), findsNothing);
        expect(find.byKey(note), findsNothing);
        expect(find.text(_copy('th', _captionClosed)), findsNothing);
        expect(cancel, findsOneWidget);
        expect(find.byKey(publishNow), findsOneWidget);
      });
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
