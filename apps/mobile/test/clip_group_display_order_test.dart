import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/clip_group_display_order.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/clip_group_review_screen.dart';
import 'package:postdee_mobile/features/uploader/clip_group_submission.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';

/// Wednesday 11 Nov 2026, 10:00 device time.
final _now = DateTime(2026, 11, 11, 10);

/// One part: its id, source range and channels, in the order a split plan
/// saves them (by start, then end).
typedef _Part = (String id, double start, double end, Set<String> platforms);

ClipGroupDraft _group(List<_Part> parts,
        {Set<String>? selected,
        ClipGroupDeliveryMode mode = ClipGroupDeliveryMode.immediate}) =>
    ClipGroupDraft(
      id: 'group',
      ownerUserId: 'owner',
      sourceDraftId: 'source',
      title: 'clip.mp4',
      sharedCaption: 'Caption',
      deliveryMode: mode,
      createdAt: _now,
      updatedAt: _now,
      selectedPlatformApiValues: selected,
      items: [
        for (final (index, part) in parts.indexed)
          ClipGroupItem(
            draftId: part.$1,
            index: index,
            sourceStartSeconds: part.$2,
            sourceEndSeconds: part.$3,
            platformApiValues: part.$4,
          ),
      ],
    );

List<String> _ids(Iterable<ClipGroupItem> items) =>
    [for (final item in items) item.draftId];

/// The 25-minute clip from the owner's screenshot (2026-12-11): TikTok
/// splits into 3 parts, Instagram into 2.
final _tikTokAndInstagram = <_Part>[
  ('tt-1', 0, 500, {'TIKTOK'}),
  ('ig-1', 0, 750, {'INSTAGRAM_REELS'}),
  ('tt-2', 500, 1000, {'TIKTOK'}),
  ('ig-2', 750, 1500, {'INSTAGRAM_REELS'}),
  ('tt-3', 1000, 1500, {'TIKTOK'}),
];

/// The owner's example: a 200-second clip that TikTok and Instagram take
/// whole, while YouTube splits into 2 parts and Facebook into 3.
final _wholeAndSplit = <_Part>[
  ('fb-1', 0, 200 / 3, {'FACEBOOK_REELS'}),
  ('yt-1', 0, 100, {'YOUTUBE_SHORTS'}),
  ('whole', 0, 200, {'TIKTOK', 'INSTAGRAM_REELS'}),
  ('fb-2', 200 / 3, 400 / 3, {'FACEBOOK_REELS'}),
  ('yt-2', 100, 200, {'YOUTUBE_SHORTS'}),
  ('fb-3', 400 / 3, 200, {'FACEBOOK_REELS'}),
];

void main() {
  group('clipGroupDisplayOrder', () {
    test('lists each channel\'s parts together, part 1 first', () {
      final group = _group(_tikTokAndInstagram);
      expect(_ids(clipGroupDisplayOrder(group, group.activeItems)),
          ['tt-1', 'tt-2', 'tt-3', 'ig-1', 'ig-2']);
    });

    test('puts the whole clip first, then channels in the app\'s order', () {
      final group = _group(_wholeAndSplit);
      expect(_ids(clipGroupDisplayOrder(group, group.activeItems)),
          ['whole', 'yt-1', 'yt-2', 'fb-1', 'fb-2', 'fb-3']);
    });

    test('keeps parts that every channel shares in source order', () {
      final shared = {'TIKTOK', 'FACEBOOK_REELS'};
      final group = _group([
        ('p-1', 0, 90, shared),
        ('p-2', 90, 180, shared),
        ('p-3', 180, 250, shared),
      ]);
      expect(_ids(clipGroupDisplayOrder(group, group.items)),
          ['p-1', 'p-2', 'p-3']);
    });

    test('orders several whole clips by channel', () {
      // Instagram kept only one shortened part, so it gets that part whole.
      final group = _group([
        ('ig-only', 0, 800, {'INSTAGRAM_REELS'}),
        ('tt-whole', 0, 1500, {'TIKTOK'}),
        ('fb-1', 0, 90, {'FACEBOOK_REELS'}),
        ('fb-2', 90, 180, {'FACEBOOK_REELS'}),
      ]);
      expect(_ids(clipGroupDisplayOrder(group, group.items)),
          ['tt-whole', 'ig-only', 'fb-1', 'fb-2']);
    });

    test('uses the channels still chosen, and lists only the given parts', () {
      final group = _group(_wholeAndSplit,
          selected: {'TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'});
      expect(_ids(group.activeItems), ['yt-1', 'whole', 'yt-2']);
      expect(_ids(clipGroupDisplayOrder(group, group.activeItems)),
          ['whole', 'yt-1', 'yt-2']);
      // Parts of channels turned off still sort among all parts.
      expect(_ids(clipGroupDisplayOrder(group, group.items)),
          ['whole', 'yt-1', 'yt-2', 'fb-1', 'fb-2', 'fb-3']);
    });

    test('does not change the saved order', () {
      final group = _group(_tikTokAndInstagram);
      clipGroupDisplayOrder(group, group.items);
      expect(_ids(group.items), ['tt-1', 'ig-1', 'tt-2', 'ig-2', 'tt-3']);
    });
  });

  testWidgets(
      'the review lists the whole clip first, then each channel\'s parts, '
      'and the whole-set helper fills times in that order', (tester) async {
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions
        .signIn(AuthSession.authenticated(userId: 'owner', idToken: 'token'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var group = _group(_wholeAndSplit, mode: ClipGroupDeliveryMode.scheduled);
    final drafts = {
      for (final item in group.items)
        item.draftId: PublishDraft(
            version: publishDraftManifestVersion,
            id: item.draftId,
            ownerUserId: 'owner',
            submissionRequestId: 'submit-${item.draftId}',
            createdAt: _now,
            updatedAt: _now,
            videoPath: '/${item.draftId}.mp4',
            videoName: 'clip.mp4',
            videoSizeBytes: 1,
            caption: 'Caption',
            captionNeedsReview: false,
            aiGuidance: '',
            watermarkEnabled: false,
            platformApiValues: item.platformApiValues,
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
    await tester.pumpWidget(MaterialApp(
        locale: const Locale('th'),
        home: Scaffold(
            body: SingleChildScrollView(
          child: ClipGroupReviewScreen(
            embeddedInWizard: true,
            controller: controller,
            initialGroup: group,
            draftsById: drafts,
            ownerSession: sessions.captureSession(),
            now: () => _now,
            loadSubscription: () async => quota,
            loadPostQuota: () async => quota,
            onSaveGroup: (value) async =>
                group = value.copyWith(revision: group.revision + 1),
            onSaveCaption: (draft, _) async => draft,
            previewClip: (_) async {},
            onEditClip: (draft, _) async => draft,
            onReloadGroup: () async => group,
            onSubmit: (value, _) async => ClipGroupSubmissionResult(
                group: value, completed: 0, remaining: value.items.length),
          ),
        ))));
    await tester.pumpAndSettle();

    const shown = ['whole', 'yt-1', 'yt-2', 'fb-1', 'fb-2', 'fb-3'];
    final tops = [
      for (final id in shown)
        tester.getTopLeft(find.byKey(ValueKey('clip-group-part-row-$id'))).dy,
    ];
    for (var index = 1; index < tops.length; index++) {
      expect(tops[index], greaterThan(tops[index - 1]),
          reason: '${shown[index]} is listed after ${shown[index - 1]}');
    }

    Future<void> tap(String key) async {
      final control = find.byKey(ValueKey(key));
      await tester.ensureVisible(control);
      await tester.pumpAndSettle();
      await tester.tap(control);
      await tester.pumpAndSettle();
    }

    await tap('clip-group-set-time');
    await tap('clip-group-set-time-schedule-day-tomorrow');
    await tap('clip-group-set-time-schedule-time-1200');
    await tap('clip-group-set-time-spacing-everyHour');
    await tap('clip-group-set-time-confirm');
    expect(await controller.save(), isTrue);
    await tester.pumpAndSettle();

    final times = {
      for (final item in group.items) item.draftId: item.scheduledAt?.toLocal()
    };
    for (final (index, id) in shown.indexed) {
      expect(times[id], DateTime(2026, 11, 12, 12 + index),
          reason: '$id gets the ${index + 1}. time');
    }
    // The saved set keeps its source order for sending.
    expect(
        _ids(group.items), ['fb-1', 'yt-1', 'whole', 'fb-2', 'yt-2', 'fb-3']);
    expect(tester.takeException(), isNull);
  });
}
