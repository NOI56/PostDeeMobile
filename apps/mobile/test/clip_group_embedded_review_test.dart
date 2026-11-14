import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/clip_group_review_screen.dart';
import 'package:postdee_mobile/features/uploader/clip_group_submission.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_review_screen.dart';
import 'package:postdee_mobile/features/uploader/publish_schedule_panel.dart';

void main() {
  testWidgets(
      'embedded review keeps schedules and confirmation in one wizard step',
      (tester) async {
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions
        .signIn(AuthSession.authenticated(userId: 'owner', idToken: 'token'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
    final now = DateTime(2026, 11, 11, 10);
    var group = ClipGroupDraft(
        id: 'group',
        ownerUserId: 'owner',
        sourceDraftId: 'source',
        title: 'clip.mp4',
        sharedCaption: 'Caption',
        deliveryMode: ClipGroupDeliveryMode.immediate,
        createdAt: now,
        updatedAt: now,
        items: [
          for (var index = 0; index < 2; index++)
            ClipGroupItem(
                draftId: 'part-$index',
                index: index,
                sourceStartSeconds: index * 60,
                sourceEndSeconds: (index + 1) * 60,
                platformApiValues: {'FACEBOOK_REELS'})
        ]);
    final drafts = {
      for (final item in group.items)
        item.draftId: PublishDraft(
            version: publishDraftManifestVersion,
            id: item.draftId,
            ownerUserId: 'owner',
            submissionRequestId: 'submit-${item.draftId}',
            createdAt: now,
            updatedAt: now,
            videoPath: '/${item.draftId}.mp4',
            videoName: 'clip.mp4',
            videoSizeBytes: 1,
            caption: 'Caption',
            captionNeedsReview: false,
            aiGuidance: '',
            watermarkEnabled: false,
            platformApiValues: {'FACEBOOK_REELS'},
            clipGroupId: 'group')
    };
    const quota = SubscriptionStatusResult(
        userId: 'owner',
        plan: 'PRO',
        status: 'ACTIVE',
        availablePostUnits: 100,
        canSchedule: true,
        canUseAiCaptions: true,
        canUseAnalytics: false);
    final controller = ClipGroupReviewController();
    addTearDown(controller.dispose);
    var saved = 0;
    var pickedHour = 12;
    final previews = <String>[];
    final edits = <String>[];
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
      child: ClipGroupReviewScreen(
        embeddedInWizard: true,
        controller: controller,
        initialGroup: group,
        draftsById: drafts,
        ownerSession: sessions.captureSession(),
        now: () => now,
        loadSubscription: () async => quota,
        loadPostQuota: () async => quota,
        pickDate: (_, initial, first, last) async =>
            now.add(const Duration(days: 1)),
        pickTime: (_, initial, date) async =>
            TimeOfDay(hour: pickedHour, minute: 15),
        onSaveGroup: (value) async {
          saved++;
          return group = value.copyWith(revision: group.revision + 1);
        },
        onSaveCaption: (draft, _) async => draft,
        previewClip: (draft) async => previews.add(draft.id),
        onEditClip: (draft, section) async {
          expect(section, ClipGroupEditSection.cover);
          edits.add(draft.id);
          return draft;
        },
        onReloadGroup: () async => group,
        onSubmit: (value, _) async =>
            ClipGroupSubmissionResult(group: value, completed: 0, remaining: 2),
      ),
    ))));
    await tester.pumpAndSettle();
    Future<void> tap(String key) async {
      final control = find.byKey(ValueKey(key));
      await tester.ensureVisible(control);
      await tester.pumpAndSettle();
      await tester.tap(control);
      await tester.pumpAndSettle();
    }

    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.byKey(const ValueKey('clip-group-embedded-review')),
        findsOneWidget);
    expect(
        find.byKey(const ValueKey('clip-group-caption-part-0')), findsNothing);
    expect(find.byKey(const ValueKey('clip-group-ai-part-0')), findsNothing);
    expect(find.byKey(const ValueKey('clip-group-review-next')), findsNothing);
    // One timing card for the set and one short row per part; each part's
    // schedule and summary open in its own sheet.
    expect(find.byType(PublishSchedulePanel), findsOneWidget);
    expect(find.byType(PublishReviewSummary), findsNothing);
    for (final id in ['part-0', 'part-1']) {
      expect(find.byKey(ValueKey('clip-group-part-row-$id')), findsOneWidget);
    }
    expect(find.byType(RadioListTile<ClipGroupDeliveryMode>), findsNothing);
    await tap('clip-group-part-row-part-0');
    expect(find.byType(PublishReviewSummary), findsOneWidget);
    for (final action in ['preview', 'cover']) {
      await tap('clip-group-$action-part-0');
    }
    await tap('clip-group-part-sheet-done');
    expect(previews, ['part-0']);
    expect(edits, ['part-0']);
    final beforeSchedule = saved;
    await tap('clip-group-mode-scheduled');
    for (final id in ['part-0', 'part-1']) {
      pickedHour = id == 'part-0' ? 12 : 18;
      await tap('clip-group-part-row-$id');
      await tap('clip-group-date-$id');
      await tap('clip-group-time-$id');
      await tap('clip-group-part-sheet-done');
    }
    expect(await controller.save(), isTrue);
    await tester.pumpAndSettle();
    expect(saved, beforeSchedule + 1);
    expect(
        group.items.map((item) => item.scheduledAt?.toLocal().hour), [12, 18]);
    expect(group.items.map((item) => item.scheduledAt?.toLocal().minute),
        [15, 15]);
    expect(
        [
          for (final id in ['part-0', 'part-1'])
            tester
                .widget<Text>(
                    find.byKey(ValueKey('clip-group-part-row-$id-time')))
                .data
        ],
        ['12 พ.ย. · 12:15', '12 พ.ย. · 18:15']);
    expect(
        tester
            .widget<PublishSchedulePanel>(find.byType(PublishSchedulePanel))
            .showModeControls,
        isTrue);
    expect(controller.canSubmit, isTrue);
    await tap('clip-group-part-row-part-0');
    for (final key in [
      'clip-group-part-0-schedule-day-tomorrow',
      'clip-group-part-0-schedule-time-0900'
    ]) {
      await tap(key);
    }
    expect(await controller.save(), isTrue);
    await tester.pumpAndSettle();
    expect(
        group.items.map((item) => item.scheduledAt?.toLocal().hour), [9, 18]);
    final beforeOwnerChange = group.toJson();
    final openPanel = tester.widget<PublishSchedulePanel>(
        find.byKey(const ValueKey('clip-group-schedule-panel-part-0')));
    sessions
        .signIn(AuthSession.authenticated(userId: 'other', idToken: 'other'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('clip-group-schedule-panel-part-0')),
        findsNothing,
        reason: 'the open sheet hides the part once the account changes');
    for (final panel in [
      openPanel,
      ...tester
          .widgetList<PublishSchedulePanel>(find.byType(PublishSchedulePanel))
    ]) {
      panel.onQuickDaySelected(0);
      panel.onTimeSelected(const TimeOfDay(hour: 9, minute: 0));
    }
    for (final panel in tester
        .widgetList<PublishSchedulePanel>(find.byType(PublishSchedulePanel))) {
      expect(panel.enabled, isFalse);
      expect(panel.modeEnabled, isFalse);
    }
    await tester.pumpAndSettle();
    expect(await controller.save(), isFalse);
    expect(controller.canSubmit, isFalse);
    expect(group.toJson(), beforeOwnerChange);
    expect(tester.takeException(), isNull);
  });
}
