import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/clip_group_review_screen.dart';
import 'package:postdee_mobile/features/uploader/clip_group_submission.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';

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
            const TimeOfDay(hour: 12, minute: 15),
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
    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.byKey(const ValueKey('clip-group-embedded-review')),
        findsOneWidget);
    expect(
        find.byKey(const ValueKey('clip-group-caption-part-0')), findsNothing);
    expect(find.byKey(const ValueKey('clip-group-ai-part-0')), findsNothing);
    expect(find.byKey(const ValueKey('clip-group-review-next')), findsNothing);
    for (final action in ['preview', 'cover']) {
      final button = find.byKey(ValueKey('clip-group-$action-part-0'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
    }
    expect(previews, ['part-0']);
    expect(edits, ['part-0']);
    final beforeSchedule = saved;
    await tester
        .ensureVisible(find.byKey(const ValueKey('clip-group-mode-scheduled')));
    await tester.tap(find.byKey(const ValueKey('clip-group-mode-scheduled')));
    await tester.pumpAndSettle();
    for (final id in ['part-0', 'part-1']) {
      final date = find.byKey(ValueKey('clip-group-date-$id'));
      await tester.ensureVisible(date);
      await tester.tap(date);
      await tester.pumpAndSettle();
      final time = find.byKey(ValueKey('clip-group-time-$id'));
      await tester.ensureVisible(time);
      await tester.tap(time);
      await tester.pumpAndSettle();
    }
    expect(await controller.save(), isTrue);
    await tester.pumpAndSettle();
    expect(saved, beforeSchedule + 1);
    expect(group.items.every((item) => item.scheduledAt?.toLocal().hour == 12),
        isTrue);
    expect(controller.canSubmit, isTrue);
    expect(tester.takeException(), isNull);
  });
}
