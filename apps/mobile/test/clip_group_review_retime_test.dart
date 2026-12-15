import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/clip_group_review_screen.dart';
import 'package:postdee_mobile/features/uploader/clip_group_submission.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_schedule_panel.dart';

/// 2026-12-15: a part of a scheduled clip set whose upload was kept but
/// whose time passed could never be sent or given a new time. The review
/// now offers "เลือกเวลาใหม่": it asks the server whether the part was
/// sent, and only a "not sent" answer opens that part's date and time.

/// Tuesday 15 Dec 2026, 10:00 device time.
final _now = DateTime(2026, 12, 15, 10);
const _owner = 'retime-owner';
const _stuck = 'part-0';
const _fresh = 'part-1';

const _passedTh =
    'เวลาโพสต์ของคลิปนี้ผ่านไปแล้ว เลือกเวลาใหม่แล้วส่งต่อได้เลย ไม่ต้องอัปโหลดซ้ำ';
const _notSentTh = 'คลิปนี้ยังไม่ได้ส่ง เลือกวันและเวลาใหม่ได้เลย';
const _receivedTh = 'PostDee รับคลิปนี้ไว้แล้ว กด “ส่งส่วนที่เหลือ” เพื่อไปต่อ';
const _somePassedTh = 'เวลาโพสต์ของบางคลิปผ่านไปแล้ว เลือกเวลาใหม่แล้วส่งอีกครั้ง';
const _limitTh = 'ตั้งเวลาโพสต์ล่วงหน้าได้สูงสุด 15 วัน กรุณาเลือกเวลาใหม่';

const _quota = SubscriptionStatusResult(
    userId: _owner,
    plan: 'PRO',
    status: 'ACTIVE',
    availablePostUnits: 100,
    canSchedule: true,
    canUseAiCaptions: true,
    canUseAnalytics: false);

Finder _key(String value) => find.byKey(ValueKey(value));

PublishDraft _draft(String id, DateTime scheduledAt, {bool receipt = false}) =>
    PublishDraft(
        version: publishDraftManifestVersion,
        id: id,
        ownerUserId: _owner,
        submissionRequestId: 'submit-$id',
        createdAt: _now.subtract(const Duration(days: 3)),
        updatedAt: _now.subtract(const Duration(days: 3)),
        videoPath: '/$id.mp4',
        videoName: 'clip.mp4',
        videoSizeBytes: 1,
        caption: 'Caption',
        aiGuidance: '',
        watermarkEnabled: false,
        platformApiValues: const {'FACEBOOK_REELS'},
        scheduledAt: scheduledAt.toUtc(),
        clipGroupId: 'group',
        uploadedMedia: receipt
            ? const PublishDraftUploadedMedia(
                mediaContentFingerprint: 'media', videoS3Key: 'uploads/kept.mp4')
            : null);

class _Harness {
  _Harness(this.group, this.drafts);
  ClipGroupDraft group;
  final Map<String, PublishDraft> drafts;
  final controller = ClipGroupReviewController();
  final saved = <ClipGroupDraft>[];
  final checks = <String>[];
  var submitted = 0;

  DateTime? savedTime(String id) => saved.last.items
      .singleWhere((item) => item.draftId == id)
      .scheduledAt
      ?.toLocal();
}

/// Part 1 kept its upload and its time (09:00 today) passed; part 2 has no
/// upload and posts tomorrow.
Future<_Harness> _mount(
  WidgetTester tester, {
  bool embedded = true,
  Locale locale = const Locale('th'),
  bool withCheck = true,
  Future<ClipGroupPartSendCheck> Function()? answer,
  DateTime? freshAt,
  DateTime? pickedDate,
  TimeOfDay? pickedTime,
  bool routed = false,
}) async {
  final sessions = PostDeeAuthSessionStore.instance;
  final previous = sessions.session;
  sessions.signIn(AuthSession.authenticated(userId: _owner, idToken: 'token'));
  addTearDown(
      () => previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final stuckAt = _now.subtract(const Duration(hours: 1));
  final freshTime = freshAt ?? _now.add(const Duration(days: 1));
  final group = ClipGroupDraft(
      id: 'group',
      ownerUserId: _owner,
      sourceDraftId: 'source',
      title: 'clip.mp4',
      sharedCaption: 'Caption',
      deliveryMode: ClipGroupDeliveryMode.scheduled,
      createdAt: _now.subtract(const Duration(days: 3)),
      updatedAt: _now.subtract(const Duration(days: 3)),
      items: [
        ClipGroupItem(
            draftId: _stuck,
            index: 0,
            sourceStartSeconds: 0,
            sourceEndSeconds: 60,
            platformApiValues: const {'FACEBOOK_REELS'},
            scheduledAt: stuckAt.toUtc()),
        ClipGroupItem(
            draftId: _fresh,
            index: 1,
            sourceStartSeconds: 60,
            sourceEndSeconds: 120,
            platformApiValues: const {'FACEBOOK_REELS'},
            scheduledAt: freshTime.toUtc()),
      ]);
  final drafts = {
    _stuck: _draft(_stuck, stuckAt, receipt: true),
    _fresh: _draft(_fresh, freshTime),
  };
  final harness = _Harness(group, drafts);
  addTearDown(harness.controller.dispose);
  final screen = ClipGroupReviewScreen(
    embeddedInWizard: embedded,
    initialStage: embedded ? 0 : 1,
    controller: embedded ? harness.controller : null,
    initialGroup: group,
    draftsById: drafts,
    ownerSession: sessions.captureSession(),
    now: () => _now,
    loadSubscription: () async => _quota,
    loadPostQuota: () async => _quota,
    pickDate: (_, initial, first, last) async =>
        pickedDate ?? DateTime(2026, 12, 17),
    pickTime: (_, initial, date) async =>
        pickedTime ?? const TimeOfDay(hour: 20, minute: 45),
    onCheckPartNotSent: withCheck
        ? (item) async {
            harness.checks.add(item.draftId);
            return answer == null
                ? ClipGroupPartSendCheck.notSent
                : await answer();
          }
        : null,
    onSaveGroup: (value) async {
      harness.saved.add(value);
      harness.group = value.copyWith(revision: harness.group.revision + 1);
      // Like the store: each part's draft takes the time saved for it.
      for (final item in harness.group.items) {
        final draft = drafts[item.draftId];
        if (draft != null && item.scheduledAt != draft.scheduledAt) {
          drafts[item.draftId] = _draft(item.draftId, item.scheduledAt!,
              receipt: draft.uploadedMedia != null);
        }
      }
      return harness.group;
    },
    onSaveCaption: (draft, _) async => draft,
    previewClip: (_) async {},
    onEditClip: (draft, _) async => draft,
    onReloadGroup: () async => harness.group,
    onSubmit: (value, _) async {
      harness.submitted++;
      return ClipGroupSubmissionResult(
          group: value, completed: 0, remaining: value.items.length);
    },
  );
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: AppTheme.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: child!,
    ),
    // [routed]: the review is pushed over a home page, so leaving it shows.
    home: routed
        ? Builder(
            builder: (context) => Scaffold(
                body: Center(
                    child: TextButton(
                        key: const ValueKey('retime-test-home'),
                        onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(builder: (_) => screen)),
                        child: const Text('open')))))
        : embedded
            ? Scaffold(body: SingleChildScrollView(child: screen))
            : screen,
  ));
  await tester.pumpAndSettle();
  if (routed) {
    await tester.tap(_key('retime-test-home'));
    await tester.pumpAndSettle();
  }
  return harness;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

String? _text(WidgetTester tester, String key) =>
    tester.widget<Text>(_key(key)).data;

PublishSchedulePanel _panel(WidgetTester tester, String id) =>
    tester.widget<PublishSchedulePanel>(_key('clip-group-schedule-panel-$id'));

VoidCallback? _pressed(WidgetTester tester, String key) =>
    tester.widget<ButtonStyleButton>(_key(key)).onPressed;

void main() {
  group('embedded review', () {
    testWidgets(
        'a kept upload whose time passed is checked, then only its date and '
        'time open, and saving proposes the new time', (tester) async {
      final harness = await _mount(tester);
      expect(_text(tester, 'clip-group-part-row-$_stuck-problem'),
          'เวลาผ่านไปแล้ว');
      // A part with a kept upload whose time passed does not block sending:
      // sending is how an earlier post is found and kept.
      expect(harness.controller.canSubmit, isTrue);

      await _tap(tester, 'clip-group-part-row-$_stuck');
      expect(_text(tester, 'clip-group-retime-note-$_stuck'), _passedTh);
      expect(find.descendant(
              of: _key('clip-group-retime-$_stuck'),
              matching: find.text('เลือกเวลาใหม่')),
          findsOneWidget);
      expect(_panel(tester, _stuck).enabled, isFalse);
      expect(_pressed(tester, 'clip-group-cover-$_stuck'), isNull);

      await _tap(tester, 'clip-group-retime-$_stuck');
      expect(harness.checks, [_stuck]);
      expect(_text(tester, 'clip-group-retime-note-$_stuck'), _notSentTh);
      expect(_key('clip-group-retime-$_stuck'), findsNothing);
      expect(_panel(tester, _stuck).enabled, isTrue);
      // Only the date and time open: the cover and the set's mode stay as
      // they were.
      expect(_pressed(tester, 'clip-group-cover-$_stuck'), isNull);
      expect(
          tester
              .widget<PublishSchedulePanel>(_key('clip-group-schedule-panel'))
              .modeEnabled,
          isFalse);
      // Its time is still in the past, so the set cannot go yet.
      expect(harness.controller.canSubmit, isFalse);

      await _tap(tester, 'clip-group-date-$_stuck');
      await _tap(tester, 'clip-group-time-$_stuck');
      await _tap(tester, 'clip-group-part-sheet-done');
      expect(harness.controller.canSubmit, isTrue);
      expect(await harness.controller.save(), isTrue);
      await tester.pumpAndSettle();
      expect(harness.savedTime(_stuck), DateTime(2026, 12, 17, 20, 45));
      expect(harness.savedTime(_fresh), _now.add(const Duration(days: 1)));
      expect(harness.checks, [_stuck]);

      // Saved with a future time, it is an ordinary kept upload again: its
      // time is locked and the check is not offered.
      await _tap(tester, 'clip-group-part-row-$_stuck');
      expect(_key('clip-group-retime-$_stuck'), findsNothing);
      expect(_key('clip-group-retime-note-$_stuck'), findsNothing);
      expect(_panel(tester, _stuck).enabled, isFalse);
      expect(harness.submitted, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('without the check callback the part stays as before',
        (tester) async {
      final harness = await _mount(tester, withCheck: false);
      expect(_key('clip-group-part-row-$_stuck-problem'), findsNothing);
      await _tap(tester, 'clip-group-part-row-$_stuck');
      expect(_key('clip-group-retime-$_stuck'), findsNothing);
      expect(_key('clip-group-retime-note-$_stuck'), findsNothing);
      expect(_panel(tester, _stuck).enabled, isFalse);
      expect(harness.controller.canSubmit, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'an earlier post PostDee already has opens nothing and points to '
        'Send the rest', (tester) async {
      final harness = await _mount(tester,
          answer: () async => ClipGroupPartSendCheck.alreadyReceived);
      await _tap(tester, 'clip-group-part-row-$_stuck');
      await _tap(tester, 'clip-group-retime-$_stuck');
      expect(harness.checks, [_stuck]);
      expect(_text(tester, 'clip-group-retime-note-$_stuck'), _receivedTh);
      expect(_key('clip-group-retime-$_stuck'), findsNothing);
      expect(_panel(tester, _stuck).enabled, isFalse);
      expect(harness.controller.canSubmit, isTrue);
      await _tap(tester, 'clip-group-part-sheet-done');
      expect(await harness.controller.save(), isTrue);
      expect(harness.savedTime(_stuck), _now.subtract(const Duration(hours: 1)));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a check that fails opens nothing and says why',
        (tester) async {
      final harness = await _mount(tester,
          locale: const Locale('en'),
          answer: () async =>
              throw const ApiException('offline', statusCode: 503));
      await _tap(tester, 'clip-group-part-row-$_stuck');
      await _tap(tester, 'clip-group-retime-$_stuck');
      expect(harness.checks, [_stuck]);
      expect(_text(tester, 'clip-group-part-sheet-error'),
          'PostDee is temporarily unavailable. Please try again later.');
      expect(
          _text(tester, 'clip-group-retime-note-$_stuck'),
          'This clip’s posting time has passed. Choose a new time and send '
          'again. It will not be uploaded again.');
      expect(find.descendant(
              of: _key('clip-group-retime-$_stuck'),
              matching: find.text('Choose a new time')),
          findsOneWidget);
      expect(_panel(tester, _stuck).enabled, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a part without an upload whose time passed names the passed '
        'time, not the plan limit', (tester) async {
      final harness = await _mount(tester,
          withCheck: false, freshAt: _now.subtract(const Duration(hours: 2)));
      expect(find.text(_somePassedTh), findsOneWidget);
      expect(find.text(_limitTh), findsNothing);
      expect(harness.controller.canSubmit, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a time beyond the plan window names the plan limit',
        (tester) async {
      final harness = await _mount(tester,
          withCheck: false, freshAt: _now.add(const Duration(days: 20)));
      expect(find.text(_limitTh), findsOneWidget);
      expect(find.text(_somePassedTh), findsNothing);
      expect(harness.controller.canSubmit, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a quick time already past today asks for a future time',
        (tester) async {
      await _mount(tester,
          withCheck: false, freshAt: _now.add(const Duration(hours: 1)));
      await _tap(tester, 'clip-group-part-row-$_fresh');
      await _tap(tester, 'clip-group-$_fresh-schedule-time-0900');
      expect(_text(tester, 'clip-group-part-sheet-error'),
          'เวลาตั้งโพสต์ต้องเป็นเวลาในอนาคต');
      expect(tester.takeException(), isNull);
    });

    // Review round 2026-12-15: a save never carries a new time the send
    // would refuse; the part keeps its old time and stays open.
    testWidgets(
        'a part saved with a new time beyond the plan window keeps its old '
        'time on screen and stays open', (tester) async {
      final harness =
          await _mount(tester, pickedDate: DateTime(2026, 12, 31));
      await _tap(tester, 'clip-group-part-row-$_stuck');
      await _tap(tester, 'clip-group-retime-$_stuck');
      await _tap(tester, 'clip-group-date-$_stuck');
      expect(_panel(tester, _stuck).selectedDate, DateTime(2026, 12, 31));
      await _tap(tester, 'clip-group-part-sheet-done');
      expect(await harness.controller.save(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('บันทึกชุดคลิปไม่สำเร็จ กรุณาลองอีกครั้ง'), findsNothing);
      expect(harness.savedTime(_stuck), _now.subtract(const Duration(hours: 1)));
      expect(harness.savedTime(_fresh), _now.add(const Duration(days: 1)));
      expect(harness.controller.hasUnsavedChanges, isFalse);
      await _tap(tester, 'clip-group-part-row-$_stuck');
      expect(_text(tester, 'clip-group-retime-note-$_stuck'), _notSentTh);
      expect(_panel(tester, _stuck).enabled, isTrue);
      expect(_panel(tester, _stuck).selectedDate, DateTime(2026, 12, 15));
      expect(_panel(tester, _stuck).selectedTime,
          const TimeOfDay(hour: 9, minute: 0));
      expect(harness.checks, [_stuck]);
      expect(tester.takeException(), isNull);
    });
  });

  group('step-by-step review', () {
    const passedEn = 'This clip’s posting time has passed. Choose a new time '
        'and send again. It will not be uploaded again.';
    const somePassedEn = 'The posting time of some clips has passed. Choose a '
        'new time, then send again.';

    testWidgets(
        'a kept upload whose time passed offers a new time and does not stop '
        'the next step', (tester) async {
      final harness = await _mount(tester,
          embedded: false, locale: const Locale('en'));
      expect(_text(tester, 'clip-group-retime-note-$_stuck'), passedEn);
      expect(find.descendant(
              of: _key('clip-group-retime-$_stuck'),
              matching: find.text('Choose a new time')),
          findsOneWidget);
      expect(_pressed(tester, 'clip-group-date-$_stuck'), isNull);
      // Sending stays open: the earlier post may still be found.
      await _tap(tester, 'clip-group-next');
      expect(find.text(somePassedEn, skipOffstage: false), findsNothing);
      expect(_key('clip-group-confirm'), findsOneWidget);
      expect(harness.checks, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'the schedule card opens only the date and time after a not-sent '
        'answer and keeps captions and mode locked', (tester) async {
      final harness = await _mount(tester,
          embedded: false, locale: const Locale('en'));
      final saves = harness.saved.length;
      await _tap(tester, 'clip-group-retime-$_stuck');
      expect(harness.checks, [_stuck]);
      expect(_text(tester, 'clip-group-retime-note-$_stuck'),
          'This clip was not sent. Choose a new date and time.');
      expect(_pressed(tester, 'clip-group-date-$_stuck'), isNotNull);
      expect(_pressed(tester, 'clip-group-caption-$_stuck'), isNull);
      expect(_pressed(tester, 'clip-group-ai-$_stuck'), isNull);
      expect(
          tester
              .widget<PopupMenuButton<ClipGroupEditSection>>(
                  _key('clip-group-edit-$_stuck'))
              .enabled,
          isFalse);
      for (final mode in ['scheduled', 'immediate']) {
        expect(
            tester
                .widget<RadioListTile<ClipGroupDeliveryMode>>(
                    _key('clip-group-mode-$mode'))
                .enabled,
            isFalse);
      }
      // The old time has passed: the next step waits for a new one.
      await _tap(tester, 'clip-group-next');
      expect(find.text(somePassedEn, skipOffstage: false), findsOneWidget);
      expect(_key('clip-group-confirm'), findsNothing);
      expect(harness.saved, hasLength(saves));

      await _tap(tester, 'clip-group-date-$_stuck');
      await _tap(tester, 'clip-group-time-$_stuck');
      await _tap(tester, 'clip-group-save');
      expect(harness.saved, hasLength(saves + 1));
      expect(harness.savedTime(_stuck), DateTime(2026, 12, 17, 20, 45));
      expect(_key('clip-group-retime-note-$_stuck'), findsNothing);
      expect(_pressed(tester, 'clip-group-date-$_stuck'), isNull);
      expect(tester.takeException(), isNull);
    });

    // Review round 2026-12-15: "save as draft" with a picked time the send
    // would refuse saves the part's old time, leaves the part open for a new
    // time, and the screen can still be left.
    for (final (name, date, time) in [
      ('still in the past', null, const TimeOfDay(hour: 8, minute: 0)),
      ('beyond the plan window', DateTime(2026, 12, 31), null),
    ]) {
      testWidgets(
          'saving an unlocked part whose new time is $name keeps its old time '
          'and the screen can be left', (tester) async {
        final harness = await _mount(tester,
            embedded: false, routed: true, pickedDate: date, pickedTime: time);
        String label(String key) => tester
            .widget<Text>(find.descendant(
                of: _key(key), matching: find.byType(Text)))
            .data!;
        final savedDate = label('clip-group-date-$_stuck');
        await _tap(tester, 'clip-group-retime-$_stuck');
        await _tap(tester,
            date == null ? 'clip-group-time-$_stuck' : 'clip-group-date-$_stuck');
        if (date == null) {
          expect(label('clip-group-time-$_stuck'), '08:00');
        } else {
          expect(label('clip-group-date-$_stuck'), isNot(savedDate));
        }
        await _tap(tester, 'clip-group-save');
        expect(find.text('บันทึกชุดคลิปไม่สำเร็จ กรุณาลองอีกครั้ง'),
            findsNothing);
        expect(harness.saved, hasLength(1));
        expect(
            harness.savedTime(_stuck), _now.subtract(const Duration(hours: 1)));
        expect(harness.savedTime(_fresh), _now.add(const Duration(days: 1)));
        // The old time shows again, and the part is still open.
        expect(label('clip-group-date-$_stuck'), savedDate);
        expect(label('clip-group-time-$_stuck'), '09:00');
        expect(_text(tester, 'clip-group-retime-note-$_stuck'), _notSentTh);
        expect(_pressed(tester, 'clip-group-date-$_stuck'), isNotNull);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(_key('clip-group-review'), findsNothing);
        expect(_key('retime-test-home'), findsOneWidget);
        expect(harness.saved, hasLength(1));
        expect(harness.checks, [_stuck]);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
        'leaving with an unlocked part whose new time is still in the past '
        'saves its old time and leaves', (tester) async {
      final harness = await _mount(tester,
          embedded: false,
          routed: true,
          pickedTime: const TimeOfDay(hour: 8, minute: 0));
      await _tap(tester, 'clip-group-retime-$_stuck');
      await _tap(tester, 'clip-group-time-$_stuck');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_key('clip-group-review'), findsNothing);
      expect(_key('retime-test-home'), findsOneWidget);
      expect(harness.saved, hasLength(1));
      expect(
          harness.savedTime(_stuck), _now.subtract(const Duration(hours: 1)));
      expect(tester.takeException(), isNull);
    });
  });
}
