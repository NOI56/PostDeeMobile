import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart' show CupertinoPicker;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_window_media.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_visual_proxy_extractor.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_source_windows.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_audio_extractor.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/captions/caption_episode_memory_store.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/shared/postdee_notice.dart';
import 'package:postdee_mobile/features/uploader/ai_caption_wait_art.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft_edit.dart';
import 'package:postdee_mobile/features/uploader/clip_part_openings.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_schedule_panel.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'uploader_video_english_test.dart';

final _now = DateTime(2026, 11, 5, 10);
const _groupId = 'reviewed-group';
const _partIds = ['reviewed-part-0', 'reviewed-part-1'];
const _platform = 'INSTAGRAM_REELS';

class _TrackingStore extends VideoEnglishDrafts {
  final events = <String>[];
  final deletionCheckpoints = <String, String?>{};

  /// Holds the next read of [heldLoadId] until [loadHold] completes.
  String? heldLoadId;
  Completer<void>? loadHold;

  @override
  Future<PublishDraft?> loadDraft(String id) async {
    final hold = loadHold;
    if (hold != null && id == heldLoadId) {
      heldLoadId = null;
      await hold.future;
    }
    return super.loadDraft(id);
  }

  @override
  Future<ClipGroupDraft> saveClipGroup(ClipGroupDraft group,
      {required int? expectedRevision}) async {
    final before = groups[group.id];
    final saved =
        await super.saveClipGroup(group, expectedRevision: expectedRevision);
    for (final item in saved.items) {
      if (item.isAccepted &&
          before?.items
                  .where((old) => old.draftId == item.draftId)
                  .firstOrNull
                  ?.isAccepted !=
              true) {
        events.add('checkpoint:${item.draftId}');
      }
    }
    return saved;
  }

  @override
  Future<void> deleteDraft(String id) async {
    deletionCheckpoints[id] = groups[_groupId]
        ?.items
        .where((item) => item.draftId == id)
        .firstOrNull
        ?.acceptedPostId;
    events.add('delete:$id');
    return super.deleteDraft(id);
  }
}

class _Fixture extends VideoEnglishFixture {
  _Fixture() {
    initialDraftId = 'reviewed-source';
    quota = _quota(10);
  }

  final _trackedStore = _TrackingStore();

  /// The set's original clip and each part, in seconds.
  double sourceSeconds = 10;
  double partSeconds = 10;
  final windowMedia = _FakeWindowMedia();
  @override
  _TrackingStore get store => _trackedStore;
  final uploadRequests = <CreateUploadRequest>[];
  final uploadedKeys = <String>[];
  final postRequests = <CreatePostRequest>[];
  final recoveryRequests = <CreatePostRequest>[];
  final aiRequests = <GenerateRealClipCaptionRequest>[];
  final uploadedPaths = <String>[];
  Completer<RealClipCaptionResult>? aiGate;
  final acceptedOnServer = <String, QueuedPostResult>{};
  final acceptedNotifications = <String>[];
  bool loseSecondResponse = false;

  /// Like [loseSecondResponse], for the first part.
  bool loseFirstResponse = false;
  bool recoverFound = true;
  bool corruptCreateResponse = false;
  bool corruptRecoveryResponse = false;
  bool refuseSecondByDailyLimit = false;
  final dailyChecks = <List<PlatformDailyLimitCheckPost>>[];
  Future<bool> Function(List<PlatformDailyLimitCheckPost> posts)? onDailyCheck;

  /// Answers a lookup instead of [recoverFound] when set.
  Future<QueuedPostResult?> Function(CreatePostRequest request)? onRecover;

  /// Runs on every plan read, before the plan is returned.
  void Function()? onLoadSubscription;
  DateTime currentTime = _now;
  // Destinations saved in the drafts and the set. Only Instagram is connected.
  Set<String> platforms = const {_platform};

  /// A stand-in video engine; null keeps the screen's own (which makes
  /// nothing in a widget test).
  Future<TikTokPreparedVideoResult> Function(
      TikTokVideoPreparationRequest request)? prepare;

  /// Lets a test hold one file's upload open.
  Future<void> Function(File file)? onUpload;

  /// How often the composer asked its host to close after a send.
  int publishFinished = 0;

  /// Whether the Instagram connection says PostDee posts its first comment.
  bool instagramFirstComment = false;

  /// The first comment saved on every part.
  String firstComment = '';

  /// Whether a Threads account is connected too, saying PostDee posts its
  /// first comment (round 3, 2026-12-17). Add 'THREADS' to [platforms] to
  /// send the set there.
  bool threadsConnected = false;

  /// Whether a Facebook group is added as a reminder channel too.
  bool groupReminderConnected = false;

  static SubscriptionStatusResult _quota(int remaining) =>
      SubscriptionStatusResult(
        userId: videoEnglishOwner,
        plan: 'PRO',
        status: 'ACTIVE',
        monthlyPostLimit: 250,
        usedPostsThisMonth: 250 - remaining,
        remainingPostsThisMonth: remaining,
        availablePostUnits: remaining,
        canSchedule: true,
        canUseAiCaptions: true,
        canUseAnalytics: false,
        phoneVerified: true,
        requiresPhoneVerification: false,
      );

  Future<void> seed({bool scheduled = true}) async {
    for (final id in ['reviewed-source', ..._partIds]) {
      final partIndex = _partIds.indexOf(id);
      final video = makeVideo('$id.mp4',
          duration: partIndex < 0 ? sourceSeconds : partSeconds);
      await store.saveDraft(PublishDraftSaveRequest(
        id: id,
        createdAt: _now,
        updatedAt: _now,
        videoFile: File(video.path),
        videoName: video.name,
        videoSizeBytes: video.sizeBytes,
        videoWidth: video.width,
        videoHeight: video.height,
        caption: 'Caption for the reviewed set',
        captionNeedsReview: true,
        aiGuidance: '',
        watermarkEnabled: false,
        platformApiValues: platforms,
        // As the composer saves a set since 2026-12-15: every post public.
        // An older set's parts are saved again when the caption step's Next
        // makes them public, which needs each part's file.
        platformSettings: PlatformPublishSettings(
            facebookPublishMode: FacebookPublishMode.publish,
            firstComment: firstComment),
        scheduledAt: scheduled && partIndex >= 0
            ? _now.add(Duration(days: 1 + partIndex, hours: partIndex)).toUtc()
            : null,
        clipGroupId: _groupId,
        isClipGroupSource: partIndex < 0,
      ));
    }
    await store.saveClipGroup(
        ClipGroupDraft(
          id: _groupId,
          ownerUserId: videoEnglishOwner,
          sourceDraftId: 'reviewed-source',
          title: 'Reviewed set',
          sharedCaption: 'Caption for the reviewed set',
          deliveryMode: scheduled
              ? ClipGroupDeliveryMode.scheduled
              : ClipGroupDeliveryMode.immediate,
          items: [
            for (var i = 0; i < _partIds.length; i++)
              ClipGroupItem(
                draftId: _partIds[i],
                index: i,
                sourceStartSeconds: i * partSeconds,
                sourceEndSeconds: (i + 1) * partSeconds,
                platformApiValues: platforms,
                scheduledAt: scheduled
                    ? _now.add(Duration(days: 1 + i, hours: i)).toUtc()
                    : null,
              ),
          ],
          createdAt: _now,
          updatedAt: _now,
        ),
        expectedRevision: null);
    store.events.clear();
  }

  Future<String> seedUnknownReceipt(String id) async {
    final draft = store.drafts[id]!;
    final key = 'uploads/unknown-$id.mp4';
    await store.saveDraft(PublishDraftSaveRequest(
      id: draft.id,
      createdAt: draft.createdAt,
      updatedAt: draft.updatedAt,
      videoFile: File(draft.videoPath),
      videoName: draft.videoName,
      videoSizeBytes: draft.videoSizeBytes,
      videoWidth: draft.videoWidth,
      videoHeight: draft.videoHeight,
      caption: draft.caption,
      aiGuidance: draft.aiGuidance,
      watermarkEnabled: draft.watermarkEnabled,
      platformApiValues: draft.platformApiValues,
      scheduledAt: draft.scheduledAt,
      clipGroupId: draft.clipGroupId,
      uploadedMedia: PublishDraftUploadedMedia(
          mediaContentFingerprint: draft.mediaContentFingerprint!,
          videoS3Key: key),
    ));
    return key;
  }

  @override
  UploaderScreen screen() => UploaderScreen(
        fullScreen: true,
        onPostAccepted: (post) => acceptedNotifications.add(post.id),
        initialDraftId: initialDraftId,
        draftStore: store,
        enableRevenueCatBilling: false,
        now: () => currentTime,
        readVideoMetadata: (_) async => VideoDimensions(
            width: 1080, height: 1920, durationSeconds: sourceSeconds),
        probePublishMedia: probeValidPublishMedia,
        prepareTikTokVideo: prepare,
        captionWindowMedia: windowMedia,
        onPublishFinished: () => publishFinished++,
        loadSubscription: () async {
          onLoadSubscription?.call();
          return quota;
        },
        loadPostQuota: () async => quota,
        loadCaptionQuota: () async => const CaptionQuotaResult(
            plan: 'PRO',
            quota: RealClipCaptionQuota(
                limit: 120, usedThisMonth: 0, remainingThisMonth: 120)),
        generateRealClipCaption: (request) async {
          aiRequests.add(request);
          return aiGate?.future ??
              RealClipCaptionResult(
                caption: 'Shared caption from the entire original',
                captionOptions: const [
                  'Shared caption from the entire original'
                ],
                hooks: const [],
                hashtags: const [],
                seoKeywords: const [],
                searchTitle: 'Entire original',
                source: RealClipCaptionSource(
                    videoS3Key: request.videoS3Key!,
                    mode: 'AUDIO_ONLY',
                    selectedFrameCount: 0),
                quota: const RealClipCaptionQuota(
                    limit: 120,
                    usedThisMonth: 1,
                    remainingThisMonth: 119,
                    charged: true),
              );
        },
        loadSocialConnections: () async => [
          SocialConnectionResult(
              platform: _platform,
              connected: true,
              displayName: 'Owned Instagram',
              externalAccountId: 'owned-instagram',
              connectionId: 'owned-instagram-connection',
              connectionRevision: 'instagram-revision',
              firstCommentEnabled: instagramFirstComment),
          if (threadsConnected)
            const SocialConnectionResult(
                platform: 'THREADS',
                connected: true,
                displayName: 'Owned Threads',
                externalAccountId: 'owned-threads',
                connectionId: 'owned-threads-connection',
                connectionRevision: 'threads-revision',
                firstCommentEnabled: true),
          if (groupReminderConnected)
            const SocialConnectionResult(
                platform: 'FACEBOOK_GROUP',
                connected: true,
                displayName: 'My group',
                connectionId: 'owned-group-connection',
                deliveryMode: reminderDeliveryMode,
                accountKind: ReminderAccountKind.group),
        ],
        loadSocialPublishingReadiness: () async => [
          const SocialPublishingConnectionReadiness(
              platform: _platform,
              state: SocialPublishingState.ready,
              connectionId: 'owned-instagram-connection',
              connectionRevision: 'instagram-revision'),
          if (threadsConnected)
            const SocialPublishingConnectionReadiness(
                platform: 'THREADS',
                state: SocialPublishingState.ready,
                connectionId: 'owned-threads-connection',
                connectionRevision: 'threads-revision'),
        ],
        checkPublishingReadiness: () async {},
        checkPlatformDailyLimits: (posts) async {
          dailyChecks.add(posts);
          store.events.add('daily-check:${posts.length}');
          return onDailyCheck?.call(posts) ?? true;
        },
        createUpload: (request) async {
          uploadRequests.add(request);
          store.events.add('upload:${request.fileName}');
          return UploadResult(
              id: 'upload-${uploadRequests.length}',
              videoS3Key: 'uploads/reviewed-${uploadRequests.length}.mp4',
              storageProvider: 'mock');
        },
        uploadVideoFile: (upload, file) async {
          expect(file.existsSync(), isTrue);
          uploadedPaths.add(file.path);
          uploadedKeys.add(upload.videoS3Key);
          await onUpload?.call(file);
        },
        createPost: (request) async {
          postRequests.add(request);
          final draft = store.drafts.values.singleWhere(
              (draft) => draft.submissionRequestId == request.clientRequestId);
          expect(draft.uploadedMedia?.videoS3Key, request.videoS3Key);
          store.events.add('post:${draft.id}');
          if (refuseSecondByDailyLimit && draft.id == _partIds[1]) {
            throw _instagramDailyLimit;
          }
          final post = QueuedPostResult(
              id: 'accepted-${draft.id}',
              videoS3Key: corruptCreateResponse
                  ? 'uploads/unrelated-video.mp4'
                  : request.videoS3Key,
              platforms: request.platforms,
              status: 'QUEUED');
          acceptedOnServer[request.clientRequestId] = post;
          if ((loseSecondResponse && draft.id == _partIds[1]) ||
              (loseFirstResponse && draft.id == _partIds[0])) {
            throw const ApiException('Response lost',
                statusCode: 503, code: 'POST_RESPONSE_LOST');
          }
          return post;
        },
        recoverPostSubmission: (request) async {
          recoveryRequests.add(request);
          if (onRecover case final recover?) return recover(request);
          if (corruptRecoveryResponse) {
            return QueuedPostResult(
                id: 'corrupt-recovered-post',
                videoS3Key: 'uploads/unrelated-video.mp4',
                platforms: request.platforms,
                status: 'QUEUED');
          }
          return recoverFound
              ? acceptedOnServer[request.clientRequestId]
              : null;
        },
      );

  @override
  Future<void> mount(WidgetTester tester, {bool settle = true}) async {
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
    await tester.binding.setSurfaceSize(const Size(430, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await super.mount(tester, settle: settle);
    await _settle(tester);
    expect(_key('uploader-step-caption'), findsOneWidget);
    expect(_key('clip-group-caption-scopes'), findsNothing);
  }
}

Finder _key(String value) => find.byKey(ValueKey(value));

const _instagramDailyLimit = ApiException('Instagram daily limit',
    statusCode: 409,
    code: platformDailyLimitReachedCode,
    platformDailyLimit: PlatformDailyLimitDetails(
        platform: 'INSTAGRAM_REELS', limit: 50, accountSet: 1));
const _instagramDailyLimitText =
    'Instagram Reels allows up to 50 posts per account each day. '
    'Choose another time.';
const _someNotSentText = 'Some did not go through.';

Future<void> _settle(WidgetTester tester) async {
  // Media fingerprinting uses real temporary files; let those OS futures run.
  for (var i = 0; i < 20; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  if (key == 'uploader-ai-open-panel') key = 'uploader-ai-settings-button';
  if (key == 'clip-group-confirm') key = 'publish-review-confirm';
  if (key == 'clip-group-result-next' && _key(key).evaluate().isEmpty) {
    key = 'publish-review-confirm';
  }
  if (_key('uploader-ai-settings-sheet').evaluate().isNotEmpty &&
      !key.startsWith('uploader-ai-settings')) {
    await tester.tap(_key('uploader-ai-settings-close'));
    await _settle(tester);
  }
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  final widget = tester.widget(_key(key));
  if (widget is FilledButton) {
    expect(widget.onPressed, isNotNull,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data)
            .join(' | '));
  }
  await tester.tap(_key(key));
  await _settle(tester);
}

/// A set opens on its caption step, the last one before review, so its
/// Next enters review after the caption and channel checks.
Future<void> _reviewToFinalConfirmation(WidgetTester tester) async {
  await _tap(tester, 'uploader-wizard-next');
  expect(_key('uploader-step-review'), findsOneWidget);
  expect(_key('clip-group-embedded-review'), findsOneWidget);
  expect(_key('clip-group-review'), findsNothing);
  expect(_key('publish-review-confirm'), findsOneWidget);
}

void _expectSharedAiLocked(WidgetTester tester) {
  final locks = find.ancestor(
      of: _key('uploader-ai-generate-button'),
      matching: find.byType(AbsorbPointer));
  expect(tester.widgetList<AbsorbPointer>(locks).any((lock) => lock.absorbing),
      isTrue);
  expect(_key('uploader-ai-generate-button'), findsOneWidget);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(AuthSession.authenticated(
        userId: videoEnglishOwner, idToken: 'group-submission-test'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  });

  testWidgets(
      'shared AI reads the original and retains custom captions and schedules '
      'without modifying the backup or sending posts', (tester) async {
    final fixture = _Fixture()
      ..quota = const SubscriptionStatusResult(
          userId: videoEnglishOwner,
          plan: 'STARTER',
          status: 'ACTIVE',
          monthlyPostLimit: 250,
          usedPostsThisMonth: 240,
          remainingPostsThisMonth: 10,
          availablePostUnits: 10,
          canSchedule: true,
          canUseAiCaptions: true,
          canUseAnalytics: false);
    addTearDown(fixture.dispose);
    await fixture.seed();
    final group = fixture.store.groups[_groupId]!;
    fixture.store.groups[_groupId] = group.copyWith(items: [
      group.items.first,
      group.items.last.copyWith(usesSharedCaption: false),
    ]);
    final custom = await fixture.store.saveDraft(clipGroupMemberSaveRequest(
        fixture.store.drafts[_partIds.last]!,
        caption: 'My custom ending',
        now: _now));
    final original = fixture.store.drafts['reviewed-source']!;
    final first = fixture.store.drafts[_partIds.first]!;
    await fixture.mount(tester);
    expect(_key('uploader-ai-generate-button'), findsOneWidget);
    expect(_key('uploader-caption-field'), findsOneWidget);
    expect(fixture.aiRequests, isEmpty);
    expect(fixture.uploadRequests, isEmpty);
    await _tap(tester, 'uploader-ai-open-panel');
    await tester.ensureVisible(_key('uploader-ai-guidance-input'));
    await tester.enterText(
        _key('uploader-ai-guidance-input'), 'Shared guidance for this set');
    await tester.pumpAndSettle();
    await _tap(tester, 'uploader-ai-generate-button');
    expect(fixture.aiRequests, hasLength(1));
    expect(fixture.aiRequests.single.guidance, 'Shared guidance for this set');
    expect(fixture.uploadedPaths, [original.videoPath]);
    expect(fixture.uploadRequests.single.fileName, original.videoName);
    expect(fixture.postRequests, isEmpty);
    await _tap(tester, 'uploader-shared-ai-apply');
    expect(
        tester
            .widget<TextField>(_key('uploader-caption-field'))
            .controller!
            .text,
        'Shared caption from the entire original');
    await _tap(tester, 'uploader-save-draft-button');
    final saved = fixture.store.groups[_groupId]!;
    expect(saved.sharedCaption, 'Shared caption from the entire original');
    expect(saved.captionContext, isNotNull);
    expect(saved.captionContext!.aiGuidance, 'Shared guidance for this set');
    expect(saved.items.last.usesSharedCaption, isFalse);
    expect(fixture.store.drafts[_partIds.first]!.caption, saved.sharedCaption);
    expect(fixture.store.drafts[_partIds.first]!.submissionRequestId,
        first.submissionRequestId);
    expect(
        fixture.store.drafts[_partIds.first]!.scheduledAt, first.scheduledAt);
    expect(fixture.store.drafts[_partIds.last]!.caption, custom.caption);
    expect(fixture.store.drafts[_partIds.last]!.submissionRequestId,
        custom.submissionRequestId);
    expect(
        fixture.store.drafts[_partIds.last]!.scheduledAt, custom.scheduledAt);
    expect(fixture.store.drafts['reviewed-source'], same(original));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await fixture.mount(tester);
    expect(
        tester
            .widget<TextField>(_key('uploader-caption-field'))
            .controller!
            .text,
        saved.sharedCaption);
    expect(fixture.aiRequests, hasLength(1));
    expect(fixture.postRequests, isEmpty);
    await _tap(tester, 'uploader-ai-open-panel');
    expect(
        tester
            .widget<TextField>(_key('uploader-ai-guidance-field'))
            .controller!
            .text,
        'Shared guidance for this set');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'legacy per-part captions with an empty shared caption can reach receipt recovery',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await fixture.seed();
    final original = fixture.store.groups[_groupId]!;
    await fixture.store.saveClipGroup(
        original.copyWith(sharedCaption: '', items: [
          for (final item in original.items)
            item.copyWith(usesSharedCaption: false)
        ]),
        expectedRevision: original.revision);
    await fixture.seedUnknownReceipt(_partIds.first);
    final before = fixture.store.drafts[_partIds.first]!;
    await fixture.mount(tester);
    _expectSharedAiLocked(tester);
    await _reviewToFinalConfirmation(tester);
    expect(_key('clip-group-embedded-review'), findsOneWidget);
    expect(fixture.store.drafts[_partIds.first]!.caption, before.caption);
    expect(fixture.store.drafts[_partIds.first]!.uploadedMedia,
        same(before.uploadedMedia));
    expect(fixture.store.groups[_groupId]!.sharedCaption, '');
    expect(fixture.uploadRequests, isEmpty);
    expect(fixture.postRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unknown member receipts keep shared AI unavailable on reopening',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await fixture.seed();
    await fixture.seedUnknownReceipt(_partIds.first);
    final original = fixture.store.drafts['reviewed-source']!;
    await fixture.mount(tester);
    _expectSharedAiLocked(tester);
    expect(fixture.aiRequests, isEmpty);
    expect(fixture.uploadRequests, isEmpty);
    expect(fixture.store.drafts['reviewed-source'], same(original));
    await _reviewToFinalConfirmation(tester);
    expect(fixture.postRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final changeDate in [true, false]) {
    testWidgets(
        '${changeDate ? 'date' : 'delivery'}-only review edit prompts Save and exit',
        (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await fixture.seed();
      await fixture.mount(tester);
      await _reviewToFinalConfirmation(tester);
      if (changeDate) {
        // A part's date lives in its sheet, opened from its row.
        await _tap(tester, 'clip-group-part-row-${_partIds.first}');
        await _tap(tester, 'clip-group-date-${_partIds.first}');
        await tester.tap(find.text('9'));
        await tester.tap(find.text('OK'));
        await _settle(tester);
        await _tap(tester, 'clip-group-part-sheet-done');
      } else {
        await _tap(tester, 'clip-group-mode-immediate');
      }
      await _tap(tester, 'uploader-close');
      expect(_key('uploader-exit-dialog'), findsOneWidget);
      await tester.tap(find.text('Save and exit'));
      await _settle(tester);
      final saved = fixture.store.groups[_groupId]!;
      if (changeDate) {
        expect(saved.items.first.scheduledAt!.toLocal().day, 9);
        expect(fixture.store.drafts[_partIds.first]!.scheduledAt,
            saved.items.first.scheduledAt);
      } else {
        expect(saved.deliveryMode, ClipGroupDeliveryMode.immediate);
        expect(_partIds.map((id) => fixture.store.drafts[id]!.scheduledAt),
            everyElement(isNull));
      }
      expect(fixture.postRequests, isEmpty);
      expect(fixture.uploadRequests, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await fixture.mount(tester);
      await _reviewToFinalConfirmation(tester);
      expect(fixture.store.groups[_groupId]!.deliveryMode, saved.deliveryMode);
      expect(fixture.store.groups[_groupId]!.items.first.scheduledAt,
          saved.items.first.scheduledAt);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('guidance-only edits save on Back without rewriting the original',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await fixture.seed();
    final original = fixture.store.drafts['reviewed-source']!;
    await fixture.mount(tester);
    await _tap(tester, 'uploader-ai-open-panel');
    await tester.ensureVisible(_key('uploader-ai-guidance-input'));
    await tester.enterText(
        _key('uploader-ai-guidance-input'), 'Keep guidance when going back');
    await tester.pumpAndSettle();
    await _tap(tester, 'uploader-wizard-back');
    expect(_key('uploader-step-video'), findsOneWidget);
    expect(_key('uploader-exit-dialog'), findsNothing);
    await _tap(tester, 'uploader-close');
    await _settle(tester);
    expect(fixture.store.groups[_groupId]!.captionContext!.aiGuidance,
        'Keep guidance when going back');
    expect(fixture.store.drafts['reviewed-source'], same(original));
    expect(fixture.aiRequests, isEmpty);
    expect(fixture.uploadRequests, isEmpty);
    expect(fixture.postRequests, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await fixture.mount(tester);
    await _tap(tester, 'uploader-ai-open-panel');
    expect(
        tester
            .widget<TextField>(_key('uploader-ai-guidance-field'))
            .controller!
            .text,
        'Keep guidance when going back');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a receipt appearing while open preserves context and allows recovery '
      'review after a failed local save', (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await fixture.seed();
    final original = fixture.store.drafts['reviewed-source']!;
    await fixture.mount(tester);
    expect(_key('uploader-ai-generate-button'), findsOneWidget);
    final key = await fixture.seedUnknownReceipt(_partIds.first);
    await _tap(tester, 'uploader-save-draft-button');
    _expectSharedAiLocked(tester);
    expect(fixture.store.groups[_groupId]!.captionContext, isNull);
    await _reviewToFinalConfirmation(tester);
    expect(_key('publish-review-confirm'), findsOneWidget);
    // A part that may already have been sent is checked, not sent again.
    expect(
        find.descendant(
            of: _key('publish-review-confirm'),
            matching: find.text('Send the rest')),
        findsOneWidget);
    expect(fixture.store.groups[_groupId]!.captionContext, isNull);
    expect(
        fixture.store.drafts[_partIds.first]!.uploadedMedia!.videoS3Key, key);
    expect(fixture.store.drafts['reviewed-source'], same(original));
    expect(fixture.aiRequests, isEmpty);
    expect(fixture.uploadRequests, isEmpty);
    expect(fixture.postRequests, isEmpty);
    expect(fixture.recoveryRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'batch writes wait for explicit confirmation and checkpoint each '
      'independent scheduled intent before deleting its draft', (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await fixture.seed();
    final expectedIds = [
      for (final id in _partIds) fixture.store.drafts[id]!.submissionRequestId,
    ];
    final expectedTimes = [
      for (final item in fixture.store.groups[_groupId]!.items)
        item.scheduledAt,
    ];
    await fixture.mount(tester);
    expect(fixture.uploadRequests, isEmpty);
    expect(fixture.postRequests, isEmpty);
    await _reviewToFinalConfirmation(tester);
    expect(fixture.uploadRequests, isEmpty);
    expect(fixture.postRequests, isEmpty);
    expect(fixture.recoveryRequests, isEmpty);
    await _tap(tester, 'clip-group-confirm');
    expect(fixture.postRequests, hasLength(2),
        reason: fixture.store.events.join(' | '));
    expect(fixture.postRequests.map((request) => request.clientRequestId),
        expectedIds);
    expect(expectedIds.toSet(), hasLength(2));
    expect(fixture.postRequests.map((request) => request.scheduledAt),
        expectedTimes);
    expect(fixture.uploadRequests, hasLength(2));
    expect(fixture.uploadedKeys, hasLength(2));
    expect(
        fixture.store.events.where((event) => !event.startsWith('upload:')), [
      // Both parts' daily limits are checked before the first one is sent.
      'daily-check:2',
      'post:${_partIds[0]}',
      'checkpoint:${_partIds[0]}',
      'delete:${_partIds[0]}',
      'post:${_partIds[1]}',
      'checkpoint:${_partIds[1]}',
      'delete:${_partIds[1]}',
    ]);
    expect(fixture.store.deletionCheckpoints, {
      for (final id in _partIds) id: 'accepted-$id',
    });
    expect(fixture.store.groups[_groupId]!.isComplete, isTrue);
    expect(fixture.store.drafts.keys, ['reviewed-source']);
    expect(_key('publish-flow-set-title'), findsOneWidget);
    expect(_key('clip-group-result'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a second lost response retains its receipt and reopens with '
      'read-only recovery at zero quota without resubmitting accepted members',
      (tester) async {
    final fixture = _Fixture()..loseSecondResponse = true;
    addTearDown(fixture.dispose);
    await fixture.seed();
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');
    expect(fixture.postRequests, hasLength(2));
    final failedRequest = fixture.postRequests.last;
    final before = fixture.store.groups[_groupId]!;
    expect(before.items.first.isAccepted, isTrue);
    expect(before.items.last.isAccepted, isFalse);
    expect(fixture.acceptedNotifications, ['accepted-${_partIds.first}']);
    expect(fixture.store.drafts.containsKey(_partIds.first), isFalse);
    final unknown = fixture.store.drafts[_partIds.last]!;
    expect(unknown.uploadedMedia?.videoS3Key, failedRequest.videoS3Key);
    expect(unknown.submissionRequestId, failedRequest.clientRequestId);
    expect(fixture.store.deletionCheckpoints.keys, [_partIds.first]);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    fixture.quota = _Fixture._quota(0);
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');
    expect(fixture.recoveryRequests, hasLength(1));
    expect(fixture.recoveryRequests.single.toJson(), failedRequest.toJson());
    expect(fixture.postRequests, hasLength(2));
    expect(fixture.uploadRequests, hasLength(2));
    expect(fixture.uploadedKeys, hasLength(2));
    expect(fixture.quota.availablePostUnits, 0);
    expect(fixture.store.groups[_groupId]!.isComplete, isTrue);
    expect(fixture.store.drafts.keys, ['reviewed-source']);
    expect(fixture.store.deletionCheckpoints[_partIds.last],
        'accepted-${_partIds.last}');
    expect(fixture.acceptedNotifications,
        ['accepted-${_partIds.first}', 'accepted-${_partIds.last}']);
    expect(tester.takeException(), isNull);
  });

  // Package rules 2026-11-24: the parts of a set are separate posts, so
  // their platforms' daily limits are checked together before any upload.
  // Full check 2026-12-23: reminder posts use no credit on Pro, but a set
  // counted one per part and stopped when none was left.
  testWidgets('a set to a reminder channel goes out on Pro without credits',
      (tester) async {
    final fixture = _Fixture()
      ..groupReminderConnected = true
      ..platforms = const {'FACEBOOK_GROUP'}
      ..quota = _Fixture._quota(0);
    addTearDown(fixture.dispose);
    await fixture.seed();
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    expect(find.text('This send uses 0 post credits'), findsOneWidget);
    await _tap(tester, 'clip-group-confirm');
    expect([for (final post in fixture.postRequests) post.platforms], [
      ['FACEBOOK_GROUP'],
      ['FACEBOOK_GROUP'],
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every part of the set is checked together before the upload',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await fixture.seed();
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');
    expect(fixture.dailyChecks, hasLength(1));
    final checked = fixture.dailyChecks.single;
    expect(checked, hasLength(_partIds.length));
    for (var i = 0; i < _partIds.length; i++) {
      expect(checked[i].platforms, [_platform]);
      expect(checked[i].scheduledAt,
          _now.add(Duration(days: 1 + i, hours: i)).toUtc());
      expect(checked[i].tikTokInboxDraft, isFalse);
    }
    final events = fixture.store.events;
    expect(events.indexOf('daily-check:${_partIds.length}'),
        lessThan(events.indexWhere((event) => event.startsWith('upload:'))));
    expect(fixture.postRequests, hasLength(_partIds.length));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'the next clip is prepared while the one before it uploads, and its '
      'own send uses those files', (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await fixture.seed(scheduled: false);
    final work = Directory.systemTemp.createTempSync('clip-prefetch-');
    addTearDown(() => work.deleteSync(recursive: true));
    final prepared = <String>[];
    final made = <File>[];
    // Like the engine for Instagram alone: a stream copy of the clip.
    fixture.prepare = (request) async {
      expect(request.remuxOnly, isTrue);
      final id = _partIds.firstWhere(
          (id) => fixture.store.drafts[id]?.videoPath == request.inputFile.path,
          orElse: () => 'unknown:${request.inputFile.path}');
      prepared.add(id);
      fixture.store.events.add('prepare:$id');
      final copy = File('${work.path}/$id-copy.mp4')
        ..writeAsBytesSync(request.inputFile.readAsBytesSync());
      made.add(copy);
      return TikTokPreparedVideoResult(
        file: copy,
        fileName: '$id-copy.mp4',
        sizeBytes: copy.lengthSync(),
        width: 1080,
        height: 1920,
        durationSeconds: 10,
        isPassthrough: true,
        cleanup: () async {
          if (copy.existsSync()) copy.deleteSync();
        },
      );
    };
    // The first part's upload waits until the test lets it finish.
    final firstUpload = Completer<void>();
    fixture.onUpload = (file) async {
      if (file.path.contains(_partIds[0])) {
        fixture.store.events.add('upload-held:${_partIds[0]}');
        await firstUpload.future;
      }
    };
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');

    expect(prepared, [_partIds[0], _partIds[1]],
        reason: 'the second part is made while the first uploads: '
            '${fixture.store.events.join(' | ')}');
    expect(fixture.postRequests, isEmpty,
        reason: 'the first upload is still on its way');
    firstUpload.complete();
    await _settle(tester);

    expect(prepared, [_partIds[0], _partIds[1]],
        reason: "the second part's send uses the files made ahead");
    expect(fixture.postRequests, hasLength(_partIds.length));
    expect(fixture.uploadedPaths.last, endsWith('${_partIds[1]}-copy.mp4'));
    for (final file in made) {
      expect(file.existsSync(), isFalse, reason: 'sent files are cleaned up');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a set is sent on the same send page as one post, names the part being '
      'sent, leaves the review as it was and closes on Done', (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await fixture.seed(scheduled: false);
    final firstUpload = Completer<void>();
    fixture.onUpload = (file) async {
      if (file.path.contains(_partIds[0])) await firstUpload.future;
    };
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');

    // The app's send page, as for a single post, naming the part.
    expect(_key('publish-flow-posting'), findsOneWidget);
    expect(
        tester.widget<Text>(_key('publish-flow-part')).data, 'Part 1/2');
    // The review never turns into a progress view, not even beneath.
    expect(_key('clip-group-progress-label', ), findsNothing);
    expect(find.byKey(const ValueKey('clip-group-progress-label'),
            skipOffstage: false),
        findsNothing);

    firstUpload.complete();
    await _settle(tester);
    expect(fixture.postRequests, hasLength(_partIds.length));
    expect(_key('publish-flow-set-title'), findsOneWidget);
    expect(_key('publish-flow-view-post'), findsNothing,
        reason: 'each part row opens its own post');
    for (final id in _partIds) {
      expect(_key('publish-flow-set-row-$id'), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('clip-group-result'), skipOffstage: false),
        findsNothing);

    await tester.tap(_key('publish-flow-finish'));
    await _settle(tester);
    expect(fixture.publishFinished, 1,
        reason: 'Done closes the composer, as after a single post');
    expect(tester.takeException(), isNull);
  });

  group('Cancel while a set is sent', () {
    const cancelledText = 'Sending cancelled. Parts not yet sent stay in '
        'this set, so you can edit them and send again.';
    final sheet = find.byKey(const ValueKey('postdee-system-status-sheet'));
    Finder inSheet(String text) =>
        find.descendant(of: sheet, matching: find.text(text));

    Future<void> confirmCancel(WidgetTester tester) async {
      expect(_key('publish-flow-cancel'), findsOneWidget);
      await tester.tap(_key('publish-flow-cancel'));
      await _settle(tester);
      expect(inSheet('Cancel sending this set?'), findsOneWidget);
      expect(
          inSheet('Parts PostDee already received still go out. The rest '
              'stop and stay in this set, so you can edit them and send '
              'again.'),
          findsOneWidget);
      await tester.tap(inSheet('Cancel sending'));
      // The page shows a spinner while it waits for a safe stop, so wait by
      // time, not until nothing moves.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.text('Cancelling…'), findsOneWidget);
    }

    testWidgets(
        'Cancel during the first upload sends nothing and returns to the '
        'set with every part', (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await fixture.seed(scheduled: false);
      final firstUpload = Completer<void>();
      // A failed check must not leave the set running for later tests.
      addTearDown(() => firstUpload.isCompleted ? null : firstUpload.complete());
      fixture.onUpload = (file) async {
        if (file.path.contains(_partIds[0])) await firstUpload.future;
      };
      await fixture.mount(tester);
      await _reviewToFinalConfirmation(tester);
      await _tap(tester, 'clip-group-confirm');
      expect(tester.widget<Text>(_key('publish-flow-part')).data, 'Part 1/2');

      await confirmCancel(tester);
      firstUpload.complete();
      await _settle(tester);

      expect(fixture.postRequests, isEmpty);
      expect(_key('publish-flow-posting'), findsNothing);
      expect(_key('publish-flow-error'), findsNothing);
      final group = fixture.store.groups[_groupId]!;
      expect(group.items.any((item) => item.isAccepted), isFalse);
      expect(fixture.store.drafts.keys.toSet(), {'reviewed-source', ..._partIds});
      // Back on the set's review, which says so, not that a part failed.
      expect(_key('uploader-step-review'), findsOneWidget);
      expect(find.text(cancelledText, skipOffstage: false), findsOneWidget);
      expect(find.textContaining(_someNotSentText, skipOffstage: false),
          findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'after a part is received Cancel comes back for the next part, '
        'which stays in the set', (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await fixture.seed(scheduled: false);
      final secondUpload = Completer<void>();
      addTearDown(
          () => secondUpload.isCompleted ? null : secondUpload.complete());
      fixture.onUpload = (file) async {
        if (file.path.contains(_partIds[1])) await secondUpload.future;
      };
      await fixture.mount(tester);
      await _reviewToFinalConfirmation(tester);
      await _tap(tester, 'clip-group-confirm');
      // Part 1 goes through real temporary files; give a busy machine time.
      for (var i = 0; i < 20 && fixture.postRequests.isEmpty; i++) {
        await _settle(tester);
      }
      expect(fixture.postRequests, hasLength(1), reason: 'part 1 was received');
      expect(tester.widget<Text>(_key('publish-flow-part')).data, 'Part 2/2');

      await confirmCancel(tester);
      secondUpload.complete();
      await _settle(tester);

      expect(fixture.postRequests, hasLength(1));
      final group = fixture.store.groups[_groupId]!;
      expect(group.items.first.isAccepted, isTrue);
      expect(group.items.last.isAccepted, isFalse);
      expect(fixture.store.drafts.keys.toSet(),
          {'reviewed-source', _partIds.last});
      expect(_key('publish-flow-posting'), findsNothing);
      expect(_key('uploader-step-review'), findsOneWidget);
      expect(find.text(cancelledText, skipOffstage: false), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets(
      'waiting for a part made ahead reads as preparing on the send page',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await fixture.seed(scheduled: false);
    final work = Directory.systemTemp.createTempSync('clip-prefetch-wait-');
    addTearDown(() => work.deleteSync(recursive: true));
    final secondPrepare = Completer<void>();
    fixture.prepare = (request) async {
      final id = _partIds.firstWhere(
          (id) => fixture.store.drafts[id]?.videoPath == request.inputFile.path,
          orElse: () => 'unknown');
      // The second part's file is still being made when its turn comes.
      if (id == _partIds[1]) await secondPrepare.future;
      final copy = File('${work.path}/$id-copy.mp4')
        ..writeAsBytesSync(request.inputFile.readAsBytesSync());
      return TikTokPreparedVideoResult(
        file: copy,
        fileName: '$id-copy.mp4',
        sizeBytes: copy.lengthSync(),
        width: 1080,
        height: 1920,
        durationSeconds: 10,
        isPassthrough: true,
        cleanup: () async {
          if (copy.existsSync()) copy.deleteSync();
        },
      );
    };
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');

    expect(fixture.postRequests, hasLength(1), reason: 'part 1 was received');
    expect(
        tester.widget<Text>(_key('publish-flow-part')).data, 'Part 2/2');
    expect(find.text('Preparing post'), findsOneWidget);
    expect(find.text('Checking readiness'), findsNothing);

    secondPrepare.complete();
    await _settle(tester);
    expect(fixture.postRequests, hasLength(_partIds.length));
    expect(_key('publish-flow-set-title'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'while every part is checked before the first upload, the send page '
      'names the part that goes first', (tester) async {
    // The daily check runs after each part's own check; it waits here.
    final daily = Completer<bool>();
    final fixture = _Fixture()..onDailyCheck = (_) => daily.future;
    addTearDown(fixture.dispose);
    await fixture.seed(scheduled: false);
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');

    expect(fixture.dailyChecks, hasLength(1));
    expect(fixture.uploadRequests, isEmpty);
    expect(find.text('Checking readiness'), findsOneWidget);
    expect(tester.widget<Text>(_key('publish-flow-part')).data, 'Part 1/2',
        reason: 'the last part checked is not the one being sent');

    daily.complete(true);
    await _settle(tester);
    expect(fixture.postRequests, hasLength(_partIds.length));
    expect(_key('publish-flow-set-title'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('files made ahead for a part the set never sends are deleted',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await fixture.seed(scheduled: false);
    final work = Directory.systemTemp.createTempSync('clip-prefetch-');
    addTearDown(() => work.deleteSync(recursive: true));
    final made = <String, File>{};
    fixture.prepare = (request) async {
      final id = _partIds.firstWhere(
          (id) => fixture.store.drafts[id]?.videoPath == request.inputFile.path,
          orElse: () => 'unknown');
      final copy = File('${work.path}/$id-copy.mp4')
        ..writeAsBytesSync(request.inputFile.readAsBytesSync());
      made[id] = copy;
      return TikTokPreparedVideoResult(
        file: copy,
        fileName: '$id-copy.mp4',
        sizeBytes: copy.lengthSync(),
        width: 1080,
        height: 1920,
        durationSeconds: 10,
        isPassthrough: true,
        cleanup: () async {
          if (copy.existsSync()) copy.deleteSync();
        },
      );
    };
    // The first part's upload is refused for good, so the set stops there.
    final firstUpload = Completer<void>();
    fixture.onUpload = (file) async {
      if (file.path.contains(_partIds[0])) await firstUpload.future;
    };
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');
    expect(made.keys, [_partIds[0], _partIds[1]],
        reason: fixture.store.events.join(' | '));
    firstUpload.completeError(
        const ApiException('Refused', statusCode: 400, code: 'REFUSED'));
    await _settle(tester);

    expect(fixture.postRequests, isEmpty);
    expect(made[_partIds[1]]!.existsSync(), isFalse,
        reason: 'the second part was never sent, so its files are deleted');
    expect(tester.takeException(), isNull);
  });

  // Audit 2026-12-03 (ต11): the next part's draft is read before its files
  // are made ahead. When the set stopped during that read, the files were
  // still made afterwards, and nothing deleted them.
  testWidgets('a set that stops while the next part is read makes nothing '
      'ahead for it', (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await fixture.seed(scheduled: false);
    final work = Directory.systemTemp.createTempSync('clip-prefetch-stop-');
    addTearDown(() => work.deleteSync(recursive: true));
    final made = <String>[];
    final nextRead = Completer<void>();
    fixture.prepare = (request) async {
      final id = _partIds.firstWhere(
          (id) => fixture.store.drafts[id]?.videoPath == request.inputFile.path,
          orElse: () => 'unknown');
      made.add(id);
      if (id == _partIds[0]) {
        // The read that starts making the next part's files waits.
        fixture.store
          ..heldLoadId = _partIds[1]
          ..loadHold = nextRead;
      }
      final copy = File('${work.path}/$id-copy.mp4')
        ..writeAsBytesSync(request.inputFile.readAsBytesSync());
      return TikTokPreparedVideoResult(
        file: copy,
        fileName: '$id-copy.mp4',
        sizeBytes: copy.lengthSync(),
        width: 1080,
        height: 1920,
        durationSeconds: 10,
        isPassthrough: true,
        cleanup: () async {
          if (copy.existsSync()) copy.deleteSync();
        },
      );
    };
    final firstUpload = Completer<void>();
    fixture.onUpload = (file) async {
      if (file.path.contains(_partIds[0])) await firstUpload.future;
    };
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');
    expect(made, [_partIds[0]], reason: fixture.store.events.join(' | '));
    expect(fixture.store.heldLoadId, isNull,
        reason: 'the next part is being read');

    // The first part is refused for good, so the set stops there.
    firstUpload.completeError(
        const ApiException('Refused', statusCode: 400, code: 'REFUSED'));
    await _settle(tester);
    expect(fixture.postRequests, isEmpty);
    nextRead.complete();
    await _settle(tester);

    expect(made, [_partIds[0]],
        reason: 'the set had stopped, so nothing is made ahead');
    expect(work.listSync().whereType<File>().map((f) => f.path),
        everyElement(isNot(contains(_partIds[1]))));
    expect(tester.takeException(), isNull);
  });

  // Audit 2026-12-03 (ต12): the next part's files, made ahead, wrote their
  // "preparing" line into Create post's status line, the one the part being
  // sent uses, rebuilding the screen on every percent.
  testWidgets('files made ahead for the next part leave Create post\'s '
      'status line alone', (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await fixture.seed(scheduled: false);
    final work = Directory.systemTemp.createTempSync('clip-prefetch-status-');
    addTearDown(() => work.deleteSync(recursive: true));
    final made = <String>[];
    final reportPercent = Completer<void>();
    final nextPrepared = Completer<void>();
    fixture.prepare = (request) async {
      final id = _partIds.firstWhere(
          (id) => fixture.store.drafts[id]?.videoPath == request.inputFile.path,
          orElse: () => 'unknown');
      made.add(id);
      // The part made ahead reports a percent when told to, then waits.
      if (id == _partIds[1]) {
        await reportPercent.future;
        request.onProgress?.call(0.37);
        await nextPrepared.future;
      }
      final copy = File('${work.path}/$id-copy.mp4')
        ..writeAsBytesSync(request.inputFile.readAsBytesSync());
      return TikTokPreparedVideoResult(
        file: copy,
        fileName: '$id-copy.mp4',
        sizeBytes: copy.lengthSync(),
        width: 1080,
        height: 1920,
        durationSeconds: 10,
        isPassthrough: true,
        cleanup: () async {
          if (copy.existsSync()) copy.deleteSync();
        },
      );
    };
    final firstUpload = Completer<void>();
    fixture.onUpload = (file) async {
      if (file.path.contains(_partIds[0])) await firstUpload.future;
    };
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');
    expect(made, [_partIds[0], _partIds[1]],
        reason: fixture.store.events.join(' | '));
    expect(tester.binding.hasScheduledFrame, isFalse);

    // The first part is still uploading; only the part made ahead moves.
    reportPercent.complete();
    await tester.idle();
    expect(tester.binding.hasScheduledFrame, isFalse,
        reason: 'the part made ahead does not touch the screen');

    nextPrepared.complete();
    firstUpload.complete();
    await _settle(tester);
    expect(fixture.postRequests, hasLength(_partIds.length));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a daily-limit refusal before the set creates no part',
      (tester) async {
    final fixture = _Fixture()
      ..onDailyCheck = (_) async => throw _instagramDailyLimit;
    addTearDown(fixture.dispose);
    await fixture.seed();
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');
    expect(fixture.uploadRequests, isEmpty);
    expect(fixture.postRequests, isEmpty);
    expect(fixture.store.groups[_groupId]!.items.any((item) => item.isAccepted),
        isFalse);
    expect(fixture.store.drafts.keys.toSet(), {'reviewed-source', ..._partIds});
    // PostDee has no part of the set, so the send page gives the reason
    // alone, and so does the review after Back.
    expect(_key('publish-flow-error'), findsOneWidget);
    expect(find.textContaining(_instagramDailyLimitText), findsOneWidget);
    expect(find.textContaining(_someNotSentText, skipOffstage: false),
        findsNothing);
    await tester.tap(_key('publish-flow-back-after-error'));
    await _settle(tester);
    expect(_key('publish-flow-error'), findsNothing);
    expect(find.textContaining(_instagramDailyLimitText), findsWidgets);
    expect(find.textContaining(_someNotSentText, skipOffstage: false),
        findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a server without the daily-limit check still sends the set',
      (tester) async {
    final fixture = _Fixture()..onDailyCheck = (_) async => false;
    addTearDown(fixture.dispose);
    await fixture.seed();
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');
    expect(fixture.dailyChecks, hasLength(1));
    expect(fixture.postRequests, hasLength(_partIds.length));
    expect(fixture.store.groups[_groupId]!.isComplete, isTrue);
    expect(tester.takeException(), isNull);
  });

  // Automatic first comment (round 2, 2026-12-17): each part of a set
  // records, as it is sent, whether its Instagram post takes the comment.
  for (final takesIt in [true, false]) {
    testWidgets(
        'each part sends the first comment only while Instagram takes it '
        '($takesIt)', (tester) async {
      final fixture = _Fixture()
        ..instagramFirstComment = takesIt
        ..firstComment = '  Price 199  ';
      addTearDown(fixture.dispose);
      await fixture.seed();
      await fixture.mount(tester);
      await _reviewToFinalConfirmation(tester);
      await _tap(tester, 'clip-group-confirm');
      expect(fixture.postRequests, hasLength(_partIds.length));
      for (final request in fixture.postRequests) {
        final settings = request.platformSettings[_platform] as Map;
        if (takesIt) {
          expect(settings['firstComment'], 'Price 199');
        } else {
          expect(settings.containsKey('firstComment'), isFalse);
        }
      }
      expect(tester.takeException(), isNull);
    });
  }

  // Round 3 (2026-12-17): Threads takes at most 500 characters, so a set
  // whose comment is longer stays on its caption step until it fits, and
  // then every part sends it to Instagram and Threads.
  testWidgets(
      'a set whose first comment is longer than Threads takes waits until '
      'it is shortened', (tester) async {
    final fixture = _Fixture()
      ..instagramFirstComment = true
      ..threadsConnected = true
      ..platforms = const {_platform, 'THREADS'}
      ..firstComment = 'x' * 600;
    addTearDown(fixture.dispose);
    await fixture.seed();
    await fixture.mount(tester);
    final comment = _key('uploader-reminder-first-comment');
    await tester.ensureVisible(comment);
    await _settle(tester);
    expect(tester.widget<TextField>(comment).controller!.text, 'x' * 600);
    expect(find.text('600/500'), findsOneWidget);
    expect(_key('uploader-reminder-first-comment-limit'), findsOneWidget);

    await _tap(tester, 'uploader-wizard-next');
    expect(_key('uploader-step-review'), findsNothing);
    expect(
        find.textContaining('A first comment for Threads can be at most 500'),
        findsWidgets);
    expect(fixture.postRequests, isEmpty);

    await tester.ensureVisible(comment);
    await _settle(tester);
    await tester.enterText(comment, 'x' * 450);
    await _settle(tester);
    expect(_key('uploader-reminder-first-comment-limit'), findsNothing);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');
    expect(fixture.postRequests, hasLength(_partIds.length));
    for (final request in fixture.postRequests) {
      for (final platform in [_platform, 'THREADS']) {
        expect((request.platformSettings[platform] as Map)['firstComment'],
            'x' * 450,
            reason: platform);
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a part whose answer was lost is looked up with the comment it sent, '
      'after Instagram stopped taking it', (tester) async {
    final fixture = _Fixture()
      ..instagramFirstComment = true
      ..firstComment = 'Price 199'
      ..loseSecondResponse = true;
    addTearDown(fixture.dispose);
    await fixture.seed();
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');
    final lost = fixture.postRequests.last;
    expect((lost.platformSettings[_platform] as Map)['firstComment'],
        'Price 199');
    expect(
        fixture.store.drafts[_partIds[1]]!.platformSettings
            .firstCommentAutomaticPlatforms,
        {SocialPlatform.instagramReels});
    expect(tester.takeException(), isNull);
  });

  testWidgets('a part refused later by its daily limit keeps the accepted part',
      (tester) async {
    final fixture = _Fixture()..refuseSecondByDailyLimit = true;
    addTearDown(fixture.dispose);
    await fixture.seed();
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');
    expect(fixture.postRequests, hasLength(2));
    final group = fixture.store.groups[_groupId]!;
    expect(group.items.first.isAccepted, isTrue);
    expect(group.items.last.isAccepted, isFalse);
    expect(fixture.store.deletionCheckpoints.keys, [_partIds.first]);
    expect(fixture.store.drafts.keys.toSet(),
        {'reviewed-source', _partIds.last});
    expect(find.textContaining(_instagramDailyLimitText, skipOffstage: false),
        findsWidgets);
    // Part 1 was received, so the page still says some did not go through.
    expect(_key('publish-flow-error'), findsOneWidget);
    expect(find.textContaining(_someNotSentText), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a later missing member file blocks every upload in the set',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await fixture.seed();
    File(fixture.store.drafts[_partIds.last]!.videoPath).deleteSync();
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');
    expect(fixture.uploadRequests, isEmpty);
    expect(fixture.postRequests, isEmpty);
    expect(fixture.uploadedKeys, isEmpty);
    expect(fixture.store.groups[_groupId]!.items.any((item) => item.isAccepted),
        isFalse);
    expect(fixture.store.drafts.keys.toSet(), {'reviewed-source', ..._partIds});
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'an accepted create response with the wrong video key never '
      'checkpoints, deletes its child, or submits the next member',
      (tester) async {
    final fixture = _Fixture()..corruptCreateResponse = true;
    addTearDown(fixture.dispose);
    await fixture.seed();
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');
    expect(fixture.postRequests, hasLength(1));
    expect(fixture.uploadRequests, hasLength(1));
    expect(fixture.uploadedKeys, hasLength(1));
    expect(fixture.store.groups[_groupId]!.items.any((item) => item.isAccepted),
        isFalse);
    expect(fixture.store.deletionCheckpoints, isEmpty);
    expect(fixture.store.drafts.keys.toSet(), {'reviewed-source', ..._partIds});
    expect(fixture.store.drafts[_partIds.first]!.uploadedMedia?.videoS3Key,
        fixture.postRequests.single.videoS3Key);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'an accepted recovery response with the wrong video key never '
      'checkpoints, deletes its child, or submits the next member',
      (tester) async {
    final fixture = _Fixture()..corruptRecoveryResponse = true;
    addTearDown(fixture.dispose);
    await fixture.seed();
    final expectedKey = await fixture.seedUnknownReceipt(_partIds.first);
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');
    expect(fixture.recoveryRequests, hasLength(1));
    expect(fixture.recoveryRequests.single.videoS3Key, expectedKey);
    expect(fixture.postRequests, isEmpty);
    expect(fixture.uploadRequests, isEmpty);
    expect(fixture.uploadedKeys, isEmpty);
    expect(fixture.store.groups[_groupId]!.items.any((item) => item.isAccepted),
        isFalse);
    expect(fixture.store.deletionCheckpoints, isEmpty);
    expect(fixture.store.drafts.keys.toSet(), {'reviewed-source', ..._partIds});
    expect(fixture.store.drafts[_partIds.first]!.uploadedMedia?.videoS3Key,
        expectedKey);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'an explicit not-found lookup retries a future unknown request '
      'with the original identity and upload', (tester) async {
    final fixture = _Fixture()..loseSecondResponse = true;
    addTearDown(fixture.dispose);
    await fixture.seed();
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');
    expect(fixture.postRequests, hasLength(2));
    final originalUnknown = fixture.postRequests.last;
    expect(fixture.store.drafts[_partIds.last]!.uploadedMedia, isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    fixture
      ..recoverFound = false
      ..loseSecondResponse = false;
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');
    expect(fixture.recoveryRequests, hasLength(1));
    expect(fixture.recoveryRequests.single.toJson(), originalUnknown.toJson());
    expect(fixture.postRequests, hasLength(3));
    expect(fixture.postRequests.last.toJson(), originalUnknown.toJson());
    expect(
        fixture.postRequests.where((request) =>
            request.clientRequestId == originalUnknown.clientRequestId),
        hasLength(2));
    expect(fixture.uploadRequests, hasLength(2));
    expect(fixture.uploadedKeys, hasLength(2));
    expect(fixture.store.groups[_groupId]!.isComplete, isTrue);
    expect(fixture.store.drafts.keys, ['reviewed-source']);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'an expired unknown request may be looked up but a not-found '
      'answer preserves its receipt without submitting again', (tester) async {
    final fixture = _Fixture()..loseSecondResponse = true;
    addTearDown(fixture.dispose);
    await fixture.seed();
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');
    expect(fixture.postRequests, hasLength(2));
    final originalUnknown = fixture.postRequests.last;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    fixture
      ..currentTime = _now.add(const Duration(days: 4))
      ..quota = _Fixture._quota(0)
      ..recoverFound = false;
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');
    expect(fixture.recoveryRequests, hasLength(1));
    expect(fixture.recoveryRequests.single.toJson(), originalUnknown.toJson());
    expect(fixture.postRequests, hasLength(2));
    expect(fixture.uploadRequests, hasLength(2));
    expect(fixture.uploadedKeys, hasLength(2));
    final group = fixture.store.groups[_groupId]!;
    expect(group.items.first.isAccepted, isTrue);
    expect(group.items.last.isAccepted, isFalse);
    expect(fixture.store.drafts[_partIds.last]!.uploadedMedia?.videoS3Key,
        originalUnknown.videoS3Key);
    expect(fixture.store.drafts[_partIds.last]!.submissionRequestId,
        originalUnknown.clientRequestId);
    expect(fixture.store.deletionCheckpoints.keys, [_partIds.first]);
    expect(tester.takeException(), isNull);
  });

  // 2026-12-15: a scheduled part whose upload was kept but whose time passed
  // (its time passed while it uploaded, or the seller came back late) could
  // never be sent or given a new time, and every later part waited with it.
  group('a part whose upload was kept and whose time passed', () {
    const passedText = 'This clip’s posting time has passed. Choose a new '
        'time and send again. It will not be uploaded again.';
    const notSentText = 'This clip was not sent. Choose a new date and time.';
    const receivedText =
        'PostDee already has this clip. Tap “Send the rest” to continue.';
    const unconfirmedText =
        'We could not confirm what happened to the earlier send.';
    final stuckId = _partIds.first;
    final laterId = _partIds.last;

    /// Part 1 was uploaded and sent but its answer was lost, so it kept its
    /// upload; its time (a day after [_now]) passed half an hour ago and the
    /// server no longer finds it. Part 2 was never sent and posts the day
    /// after. Returns the kept upload's key; the request lists start empty.
    Future<(_Fixture, String)> stuckSet(WidgetTester tester) async {
      final fixture = _Fixture()..loseFirstResponse = true;
      addTearDown(fixture.dispose);
      await fixture.seed();
      await fixture.mount(tester);
      await _reviewToFinalConfirmation(tester);
      await _tap(tester, 'clip-group-confirm');
      expect(fixture.postRequests, hasLength(1));
      final key = fixture.postRequests.single.videoS3Key;
      expect(fixture.store.drafts[stuckId]!.uploadedMedia?.videoS3Key, key);
      expect(fixture.store.drafts[laterId]!.uploadedMedia, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      fixture
        ..loseFirstResponse = false
        ..recoverFound = false
        ..currentTime = _now.add(const Duration(days: 1, minutes: 30));
      fixture.postRequests.clear();
      fixture.uploadRequests.clear();
      fixture.uploadedPaths.clear();
      fixture.recoveryRequests.clear();
      await fixture.mount(tester);
      await _reviewToFinalConfirmation(tester);
      return (fixture, key);
    }

    PublishSchedulePanel panel(WidgetTester tester) =>
        tester.widget<PublishSchedulePanel>(
            _key('clip-group-schedule-panel-$stuckId'));

    String? note(WidgetTester tester) =>
        tester.widget<Text>(_key('clip-group-retime-note-$stuckId')).data;

    testWidgets(
        'sending stops with the passed time, sends no later part, and a new '
        'time sends the same request with the kept upload', (tester) async {
      final (fixture, key) = await stuckSet(tester);
      final requestId = fixture.store.drafts[stuckId]!.submissionRequestId;
      await _tap(tester, 'clip-group-confirm');
      expect(fixture.recoveryRequests, hasLength(1));
      expect(fixture.recoveryRequests.single.clientRequestId, requestId);
      expect(fixture.postRequests, isEmpty);
      expect(fixture.uploadRequests, isEmpty);
      expect(_key('publish-flow-error'), findsOneWidget);
      expect(find.textContaining(passedText), findsOneWidget);
      expect(find.textContaining(unconfirmedText), findsNothing);
      expect(fixture.store.groups[_groupId]!.items.any((item) => item.isAccepted),
          isFalse);
      expect(fixture.store.drafts.keys.toSet(), {'reviewed-source', ..._partIds});

      await tester.tap(_key('publish-flow-back-after-error'));
      await _settle(tester);
      await _tap(tester, 'clip-group-part-row-$stuckId');
      expect(note(tester), passedText);
      expect(panel(tester).enabled, isFalse);
      await _tap(tester, 'clip-group-retime-$stuckId');
      // The check asked about exactly what was sent before.
      expect(fixture.recoveryRequests, hasLength(2));
      expect(fixture.recoveryRequests.last.toJson(),
          fixture.recoveryRequests.first.toJson());
      expect(note(tester), notSentText);
      expect(panel(tester).enabled, isTrue);

      await _tap(tester, 'clip-group-date-$stuckId');
      await tester.tap(find.text('9'));
      await tester.tap(find.text('OK'));
      await _settle(tester);
      await _tap(tester, 'clip-group-part-sheet-done');
      final newTime = DateTime(2026, 11, 9, 10).toUtc();
      await _tap(tester, 'clip-group-confirm');

      expect(fixture.recoveryRequests, hasLength(3));
      expect(fixture.recoveryRequests.last.scheduledAt, newTime);
      expect(fixture.postRequests, hasLength(2),
          reason: fixture.store.events.join(' | '));
      final retimed = fixture.postRequests.first;
      expect(retimed.clientRequestId, requestId);
      expect(retimed.videoS3Key, key);
      expect(retimed.scheduledAt, newTime);
      expect(
          fixture.postRequests
              .where((request) => request.clientRequestId == requestId),
          hasLength(1));
      // Only part 2 was uploaded; part 1 went with its kept upload.
      expect(fixture.uploadRequests, hasLength(1));
      expect(fixture.uploadedPaths, [isNot(contains(stuckId))]);
      expect(fixture.postRequests.last.clientRequestId,
          isNot(requestId));
      final group = fixture.store.groups[_groupId]!;
      expect(group.isComplete, isTrue);
      expect(group.items.first.acceptedScheduledAt, newTime);
      expect(fixture.store.drafts.keys, ['reviewed-source']);
      expect(tester.takeException(), isNull);
    });

    // Review round 2026-12-15: a save never carries a new time the send
    // would refuse, so it cannot fail or lock the part in a new stuck state.
    testWidgets(
        'saving an unlocked part whose new time already passed keeps its old '
        'time and the part stays open', (tester) async {
      final (fixture, key) = await stuckSet(tester);
      final before = fixture.store.drafts[stuckId]!;
      await _tap(tester, 'clip-group-part-row-$stuckId');
      await _tap(tester, 'clip-group-retime-$stuckId');
      expect(panel(tester).enabled, isTrue);
      await _tap(tester, 'clip-group-time-$stuckId');
      // 09:00 today, while the clock reads 10:30.
      tester
          .widget<CupertinoPicker>(_key('postdee-time-hour-picker'))
          .scrollController!
          .jumpToItem(9);
      tester
          .widget<CupertinoPicker>(_key('postdee-time-minute-picker'))
          .scrollController!
          .jumpToItem(0);
      await _settle(tester);
      await tester.tap(_key('postdee-time-confirm'));
      await _settle(tester);
      expect(panel(tester).selectedTime, const TimeOfDay(hour: 9, minute: 0));
      await _tap(tester, 'clip-group-part-sheet-done');
      await _tap(tester, 'uploader-save-draft-button');
      expect(find.textContaining('Could not save', skipOffstage: false),
          findsNothing);
      expect(find.textContaining('already being sent', skipOffstage: false),
          findsNothing);
      final group = fixture.store.groups[_groupId]!;
      expect(group.items.first.scheduledAt, before.scheduledAt);
      final draft = fixture.store.drafts[stuckId]!;
      expect(draft.scheduledAt, before.scheduledAt);
      expect(draft.uploadedMedia?.videoS3Key, key);
      expect(draft.submissionRequestId, before.submissionRequestId);
      // Still open for a new time, without asking PostDee again.
      await _tap(tester, 'clip-group-part-row-$stuckId');
      expect(note(tester), notSentText);
      expect(panel(tester).enabled, isTrue);
      expect(panel(tester).selectedTime, const TimeOfDay(hour: 10, minute: 0));
      expect(fixture.recoveryRequests, hasLength(1));
      expect(fixture.postRequests, isEmpty);
      expect(fixture.uploadRequests, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a check that cannot reach PostDee opens nothing',
        (tester) async {
      final (fixture, _) = await stuckSet(tester);
      fixture.onRecover = (_) async =>
          throw const ApiException('offline', statusCode: 503);
      final before = fixture.store.drafts[stuckId]!;
      await _tap(tester, 'clip-group-part-row-$stuckId');
      await _tap(tester, 'clip-group-retime-$stuckId');
      expect(fixture.recoveryRequests, hasLength(1));
      expect(note(tester), passedText);
      expect(_key('clip-group-retime-$stuckId'), findsOneWidget);
      expect(panel(tester).enabled, isFalse);
      await _tap(tester, 'clip-group-part-sheet-done');
      expect(fixture.store.drafts[stuckId]!.scheduledAt, before.scheduledAt);
      expect(fixture.postRequests, isEmpty);
      expect(fixture.uploadRequests, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'an earlier post PostDee has opens nothing and Send the rest keeps it',
        (tester) async {
      final (fixture, _) = await stuckSet(tester);
      final laterRequestId = fixture.store.drafts[laterId]!.submissionRequestId;
      fixture.onRecover = (request) async => QueuedPostResult(
          id: 'accepted-earlier',
          videoS3Key: request.videoS3Key,
          platforms: request.platforms,
          status: 'QUEUED');
      await _tap(tester, 'clip-group-part-row-$stuckId');
      await _tap(tester, 'clip-group-retime-$stuckId');
      expect(note(tester), receivedText);
      expect(_key('clip-group-retime-$stuckId'), findsNothing);
      expect(panel(tester).enabled, isFalse);
      await _tap(tester, 'clip-group-part-sheet-done');
      await _tap(tester, 'clip-group-confirm');
      // The earlier post is kept; only part 2 is created.
      expect(fixture.postRequests, hasLength(1));
      expect(fixture.postRequests.single.clientRequestId, laterRequestId);
      expect(fixture.uploadRequests, hasLength(1));
      final group = fixture.store.groups[_groupId]!;
      expect(group.isComplete, isTrue);
      expect(group.items.first.acceptedPostId, 'accepted-earlier');
      expect(group.items.last.acceptedPostId, 'accepted-$laterId');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'a time that passes between the review and the send is named, not '
        'the plan limit', (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await fixture.seed();
      await fixture.mount(tester);
      await _reviewToFinalConfirmation(tester);
      // The send reads the plan again; part 1's time passes meanwhile.
      fixture.onLoadSubscription = () => fixture.currentTime =
          _now.add(const Duration(days: 1, minutes: 1));
      await _tap(tester, 'clip-group-confirm');
      expect(_key('publish-flow-error'), findsOneWidget);
      expect(
          find.textContaining('The posting time of some clips has passed. '
              'Choose a new time, then send again.'),
          findsOneWidget);
      expect(find.textContaining('days ahead'), findsNothing);
      expect(fixture.uploadRequests, isEmpty);
      expect(fixture.postRequests, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a saved set never moves a kept upload\'s time unchecked',
        (tester) async {
      final fixture = _Fixture()
        ..currentTime = _now.add(const Duration(days: 1, minutes: 30));
      addTearDown(fixture.dispose);
      await fixture.seed();
      await fixture.seedUnknownReceipt(stuckId);
      final before = fixture.store.drafts[stuckId]!;
      // A set record whose part carries another time than its draft, which
      // no screen writes without the check.
      final group = fixture.store.groups[_groupId]!;
      fixture.store.groups[_groupId] = group.copyWith(items: [
        group.items.first
            .copyWith(scheduledAt: DateTime(2026, 11, 9, 10).toUtc()),
        group.items.last,
      ]);
      await fixture.mount(tester);
      await _tap(tester, 'uploader-save-draft-button');
      expect(
          find.textContaining('This draft was already being sent. Check your '
              'post list before editing.'),
          findsOneWidget);
      expect(fixture.store.drafts[stuckId]!.scheduledAt, before.scheduledAt);
      expect(fixture.store.drafts[stuckId]!.uploadedMedia?.videoS3Key,
          before.uploadedMedia?.videoS3Key);
      expect(fixture.recoveryRequests, isEmpty);
      expect(fixture.postRequests, isEmpty);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets(
      'a set with an unconnected channel names it and can drop it before review',
      (tester) async {
    final fixture = _Fixture()..platforms = const {'TIKTOK', _platform};
    addTearDown(fixture.dispose);
    await fixture.seed();
    await fixture.mount(tester);
    // The set's channels step comes first in the order; the header reaches
    // it from the caption, where the set opens.
    await _tap(tester, 'uploader-progress-2');
    expect(_key('uploader-step-platforms'), findsOneWidget);
    expect(find.text('Selected in this draft but not connected: TikTok'),
        findsOneWidget);
    const blocked = 'This draft includes channels that are not connected: '
        'TikTok. Connect them or remove them from this post.';
    final errorBoxes = find.byWidgetPredicate((widget) =>
        widget is PostDeeNotice &&
        !widget.subtle &&
        widget.icon == Icons.error_outline);
    PostDeeNotice notice() => tester.widget<PostDeeNotice>(
        _key('uploader-draft-unavailable-notice'));
    expect(notice().icon, Icons.link_off_rounded);
    expect(errorBoxes, findsNothing);
    // The caption's Next runs the review check; the unconnected channel
    // belongs to the channels step, so the seller is taken back there.
    await _tap(tester, 'uploader-progress-1');
    await _tap(tester, 'uploader-wizard-next');
    expect(_key('uploader-step-platforms'), findsOneWidget);
    // One notice: the channels-step warning turns into the error in place
    // of the form's top error box.
    expect(find.text(blocked), findsOneWidget);
    expect(notice().message, blocked);
    expect(notice().icon, Icons.error_outline);
    expect(errorBoxes, findsOneWidget);
    expect(find.text('Selected in this draft but not connected: TikTok'),
        findsNothing);
    expect(find.text('Connect and select at least 1 channel first.'),
        findsNothing);
    expect(_key('uploader-step-review'), findsNothing);

    // Leaving the step and coming back shows the warning until Next again.
    await _tap(tester, 'uploader-progress-1');
    expect(errorBoxes, findsNothing);
    await _tap(tester, 'uploader-progress-2');
    expect(_key('uploader-step-platforms'), findsOneWidget);
    expect(notice().icon, Icons.link_off_rounded);
    expect(errorBoxes, findsNothing);
    await _tap(tester, 'uploader-progress-1');
    await _tap(tester, 'uploader-wizard-next');
    expect(_key('uploader-step-platforms'), findsOneWidget);
    expect(notice().message, blocked);

    await _tap(tester, 'uploader-remove-unavailable-channels');
    expect(find.textContaining('Selected in this draft but not connected'),
        findsNothing);
    expect(find.textContaining('This draft includes channels'), findsNothing);
    expect(_key('uploader-remove-unavailable-channels'), findsNothing);
    // Next walks the prepared clips and the caption to review.
    await _tap(tester, 'uploader-wizard-next');
    expect(_key('uploader-step-video'), findsOneWidget);
    await _tap(tester, 'uploader-wizard-next');
    expect(_key('uploader-step-caption'), findsOneWidget);
    await _tap(tester, 'uploader-wizard-next');
    expect(_key('uploader-step-review'), findsOneWidget);
    expect(fixture.store.groups[_groupId]!.selectedPlatforms, {_platform});
    expect(fixture.postRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  // Audit 2026-12-03 (ต10): a phone clock set back before the set was made
  // stamped saves before its creation, which the store refuses, so edits
  // were lost and an accepted part was reported as not confirmed.
  testWidgets('a phone clock set back still saves the edits to a set',
      (tester) async {
    final fixture = _Fixture()
      ..currentTime = _now.subtract(const Duration(days: 2));
    addTearDown(fixture.dispose);
    await fixture.seed();
    await fixture.mount(tester);
    await _tap(tester, 'uploader-ai-open-panel');
    await tester.ensureVisible(_key('uploader-ai-guidance-input'));
    await tester.enterText(
        _key('uploader-ai-guidance-input'), 'Saved with the clock set back');
    await tester.pumpAndSettle();
    await _tap(tester, 'uploader-wizard-back');
    await _tap(tester, 'uploader-close');
    await _settle(tester);
    final group = fixture.store.groups[_groupId]!;
    expect(group.captionContext!.aiGuidance, 'Saved with the clock set back');
    // Never earlier than its last save, so it keeps its place in Drafts.
    expect(group.updatedAt.isAtSameMomentAs(_now), isTrue);
    expect(group.createdAt.isAtSameMomentAs(_now), isTrue);
    expect(fixture.postRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a phone clock set back still sends the set and records each '
      'part', (tester) async {
    final fixture = _Fixture()
      ..currentTime = _now.subtract(const Duration(days: 2));
    addTearDown(fixture.dispose);
    await fixture.seed(scheduled: false);
    await fixture.mount(tester);
    await _reviewToFinalConfirmation(tester);
    await _tap(tester, 'clip-group-confirm');
    expect(fixture.postRequests, hasLength(2),
        reason: fixture.store.events.join(' | '));
    expect(fixture.store.deletionCheckpoints, {
      for (final id in _partIds) id: 'accepted-$id',
    });
    final group = fixture.store.groups[_groupId]!;
    expect(group.isComplete, isTrue);
    expect(group.updatedAt.isAtSameMomentAs(_now), isTrue);
    expect(tester.takeException(), isNull);
  });

  // Owner decision 2026-12-11: the app no longer adds "(ตอน 1/3)" to what a
  // part posts; nothing is added that the seller cannot see or delete. When
  // AI writes a split set's caption, each part gets its own text that starts
  // with "EP 1" and the part's opening line, so the parts do not read alike,
  // and the seller can change or delete any of it. Deleting EP from every
  // part is remembered, so the next AI caption leaves it out.
  group('part captions', () {
    const shared = 'Caption for the reviewed set';
    const aiShared = 'Shared caption from the entire original';
    const aiInstagram = 'Instagram caption from the entire original';
    const openings = {
      'p1': 'The boss fight starts',
      'p2': 'The boss raises its guard',
    };
    late _EpisodeMemory memory;
    setUp(() {
      memory = _EpisodeMemory();
      final previous = debugCaptionEpisodeMemoryStoreOverride;
      debugCaptionEpisodeMemoryStoreOverride = memory;
      addTearDown(() => debugCaptionEpisodeMemoryStoreOverride = previous);
    });
    Finder field(int part) =>
        _key('clip-group-platform-caption-${_partIds[part]}-$_platform');
    String fieldText(WidgetTester tester, int part) =>
        tester.widget<TextField>(field(part)).controller!.text;
    Future<String> shownText(WidgetTester tester, int part) async {
      await revealVideoEnglishControl(tester, field(part));
      return fieldText(tester, part);
    }

    String sentCaption(CreatePostRequest request) =>
        (request.platformSettings[_platform]! as Map<String, Object?>)[
            'caption']! as String;
    bool separateOn(WidgetTester tester) => tester
        .widget<SwitchListTile>(_key('uploader-platform-captions-toggle'))
        .value;

    RealClipCaptionResult answer(Map<String, String> openings) =>
        RealClipCaptionResult(
          caption: aiShared,
          captionOptions: const [aiShared],
          hooks: const [],
          hashtags: const [],
          seoKeywords: const [],
          searchTitle: 'Entire original',
          source: const RealClipCaptionSource(
              videoS3Key: 'uploads/reviewed-1.mp4',
              mode: 'AUDIO_ONLY',
              selectedFrameCount: 0),
          quota: const RealClipCaptionQuota(
              limit: 120,
              usedThisMonth: 1,
              remainingThisMonth: 119,
              charged: true),
          platformCaptions: const {
            _platform: CaptionResult(caption: aiInstagram, hashtags: []),
          },
          partOpenings: openings,
        );

    Future<void> generateShared(WidgetTester tester, _Fixture fixture) async {
      fixture.aiGate = Completer<RealClipCaptionResult>()
        ..complete(answer(openings));
      await _tap(tester, 'uploader-ai-generate-button');
      await _tap(tester, 'uploader-shared-ai-apply');
    }

    Future<void> generateSeparate(WidgetTester tester, _Fixture fixture) async {
      fixture.aiGate = Completer<RealClipCaptionResult>()
        ..complete(answer(openings));
      await _tap(tester, 'uploader-ai-generate-button');
      final chip = _key('ai-caption-target-$_platform');
      if (!tester.widget<FilterChip>(chip).selected) {
        await tester.tap(chip);
        await tester.pumpAndSettle();
      }
      await _tap(tester, 'uploader-ai-target-confirm');
      await _tap(tester, 'uploader-platform-ai-apply');
    }

    testWidgets(
        'without AI every part goes out with the set caption as it is, and '
        'the caption page has no part-number switch', (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await fixture.seed();
      await fixture.mount(tester);
      expect(_key('clip-group-part-numbers-toggle'), findsNothing);
      expect(_key('clip-group-part-openings'), findsNothing);
      await _reviewToFinalConfirmation(tester);
      await _tap(tester, 'clip-group-confirm');
      expect(fixture.postRequests.map((request) => request.caption),
          [shared, shared]);
      for (final request in fixture.postRequests) {
        expect(
            (request.platformSettings[_platform]! as Map<String, Object?>)
                .containsKey('caption'),
            isFalse);
      }
      expect(fixture.store.groups[_groupId]!.sharedCaption, shared);
      expect(memory.remembered, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'a part an earlier build sent with its number is still found and '
        'not sent again', (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await fixture.seed();
      final key = await fixture.seedUnknownReceipt(_partIds.first);
      // The server holds the earlier request, which carried "(1/2)".
      fixture.onRecover = (request) async {
        if (request.caption != '(1/2) $shared') {
          throw const ApiException('Request changed',
              statusCode: 409, code: 'IDEMPOTENCY_KEY_REUSED');
        }
        return QueuedPostResult(
            id: 'earlier-${_partIds.first}',
            videoS3Key: request.videoS3Key,
            platforms: request.platforms,
            status: 'QUEUED');
      };
      await fixture.mount(tester);
      await _reviewToFinalConfirmation(tester);
      await _tap(tester, 'clip-group-confirm');
      expect(fixture.recoveryRequests.map((request) => request.caption),
          [shared, '(1/2) $shared']);
      expect(fixture.recoveryRequests.map((request) => request.videoS3Key),
          [key, key]);
      expect(fixture.postRequests.map((request) => request.caption), [shared]);
      final group = fixture.store.groups[_groupId]!;
      expect(group.items.first.acceptedPostId, 'earlier-${_partIds.first}');
      expect(group.isComplete, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'AI writes a line per part, then each part gets its own text that '
        'starts with its EP and line', (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await fixture.seed();
      await fixture.mount(tester);
      await generateShared(tester, fixture);
      final request = fixture.aiRequests.single;
      expect([for (final part in request.parts) part.id], ['p1', 'p2']);
      expect([for (final part in request.parts) part.startSeconds], [0, 10]);
      expect([for (final part in request.parts) part.endSeconds], [10, 20]);
      // Each part's own field shows instead of the one main caption.
      expect(separateOn(tester), isTrue);
      expect(_key('uploader-caption-field'), findsNothing);
      expect(await shownText(tester, 0),
          'EP 1 The boss fight starts\n$aiShared');
      expect(tester.widget<TextField>(field(0)).decoration!.prefixText,
          isNull);
      expect(await shownText(tester, 1),
          'EP 2 The boss raises its guard\n$aiShared');
      await _reviewToFinalConfirmation(tester);
      expect(
          find.descendant(
              of: find.byKey(ValueKey(
                  'clip-group-part-caption-${_partIds[1]}-$_platform')),
              matching: find.textContaining('EP 2 The boss raises its guard')),
          findsOneWidget);
      await _tap(tester, 'clip-group-confirm');
      expect(fixture.postRequests.map(sentCaption), [
        'EP 1 The boss fight starts\n$aiShared',
        'EP 2 The boss raises its guard\n$aiShared',
      ]);
      final group = fixture.store.groups[_groupId]!;
      // The main caption keeps the AI's text for when the seller goes back
      // to one caption.
      expect(group.sharedCaption, aiShared);
      expect(group.partOpenings[_partIds.first]!.text, 'The boss fight starts');
      expect(group.partOpenings[_partIds.first]!.sourceEndSeconds, 10);
      expect(memory.remembered, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'a set from a clip over 10 minutes shows the AI the start of every '
        'part, each part described on that media', (tester) async {
      final fixture = _Fixture()
        ..sourceSeconds = 800
        ..partSeconds = 400;
      addTearDown(fixture.dispose);
      await fixture.seed();
      await fixture.mount(tester);
      await generateShared(tester, fixture);
      final request = fixture.aiRequests.single;
      expect([for (final part in request.parts) part.startSeconds], [0, 30]);
      expect([for (final part in request.parts) part.endSeconds], [30, 60]);
      // Standard sends the parts' sound.
      expect(request.audioS3Key, isNotNull);
      final windows = fixture.windowMedia.soundWindows.single;
      expect([for (final window in windows.windows) window.start], [0, 400]);
      expect([for (final window in windows.windows) window.seconds], [30, 30]);
      expect(fixture.windowMedia.frameWindows.single.key, windows.key);
      expect(await shownText(tester, 1),
          'EP 2 The boss raises its guard\n$aiShared');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'undoing that AI caption goes back to one caption and the earlier '
        'text', (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await fixture.seed();
      await fixture.mount(tester);
      await generateShared(tester, fixture);
      expect(separateOn(tester), isTrue);
      await _tap(tester, 'uploader-platform-ai-undo');
      expect(separateOn(tester), isFalse);
      await revealVideoEnglishControl(tester, _key('uploader-caption-field'));
      expect(
          tester
              .widget<TextField>(_key('uploader-caption-field'))
              .controller!
              .text,
          shared);
      await _reviewToFinalConfirmation(tester);
      await _tap(tester, 'clip-group-confirm');
      expect(fixture.postRequests.map((request) => request.caption),
          [shared, shared]);
      expect(fixture.store.groups[_groupId]!.partOpenings, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'with separate captions on, an edited part keeps exactly what the '
        'seller wrote', (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await fixture.seed();
      await fixture.mount(tester);
      await _tap(tester, 'uploader-platform-captions-toggle');
      await generateSeparate(tester, fixture);
      expect(fixture.aiRequests.single.parts, hasLength(2));
      expect(await shownText(tester, 0),
          'EP 1 The boss fight starts\n$aiInstagram');
      // AI's text is not the seller's own, so no "use shared caption" button.
      expect(_key('clip-group-platform-custom-${_partIds[0]}-$_platform'),
          findsNothing);
      await revealVideoEnglishControl(tester, field(1));
      await tester.enterText(field(1), 'My own start\n$aiInstagram');
      await tester.pumpAndSettle();
      await _reviewToFinalConfirmation(tester);
      await _tap(tester, 'clip-group-confirm');
      expect(fixture.postRequests.map(sentCaption), [
        'EP 1 The boss fight starts\n$aiInstagram',
        'My own start\n$aiInstagram',
      ]);
      // One part still has its EP, so nothing is remembered.
      expect(memory.remembered, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'deleting EP from every part is remembered, and the parts then start '
        'with their line only', (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await fixture.seed();
      await fixture.mount(tester);
      await generateShared(tester, fixture);
      for (final (part, line) in [
        (0, 'The boss fight starts'),
        (1, 'The boss raises its guard'),
      ]) {
        await revealVideoEnglishControl(tester, field(part));
        await tester.enterText(field(part), '$line\n$aiShared');
        await tester.pumpAndSettle();
      }
      await _reviewToFinalConfirmation(tester);
      expect(memory.remembered, [false]);
      await _tap(tester, 'clip-group-confirm');
      expect(fixture.postRequests.map(sentCaption), [
        'The boss fight starts\n$aiShared',
        'The boss raises its guard\n$aiShared',
      ]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('separate caption boxes cannot be typed in while AI writes',
        (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await fixture.seed();
      final gate = Completer<RealClipCaptionResult>();
      fixture.aiGate = gate;
      await fixture.mount(tester);
      await _tap(tester, 'uploader-platform-captions-toggle');
      await revealVideoEnglishControl(tester, field(0));
      expect(tester.widget<TextField>(field(0)).readOnly, isFalse);
      await _tap(tester, 'uploader-ai-generate-button');
      final chip = _key('ai-caption-target-$_platform');
      if (!tester.widget<FilterChip>(chip).selected) {
        await tester.tap(chip);
        await tester.pumpAndSettle();
      }
      await tester.tap(_key('uploader-ai-target-confirm'));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(fixture.aiRequests, hasLength(1));
      // Typing while AI writes would throw its result away.
      for (var part = 0; part < _partIds.length; part++) {
        await revealVideoEnglishControl(tester, field(part));
        expect(tester.widget<TextField>(field(part)).readOnly, isTrue,
            reason: 'part ${part + 1} waits for AI');
      }
      gate.complete(answer(openings));
      await _settle(tester);
      await _tap(tester, 'uploader-platform-ai-apply');
      await revealVideoEnglishControl(tester, field(0));
      expect(tester.widget<TextField>(field(0)).readOnly, isFalse);
      expect(fieldText(tester, 0), 'EP 1 The boss fight starts\n$aiInstagram');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'while AI writes, each part\'s box shows the wait art in turn, then '
        'the text comes back (owner pick 2026-12-14)', (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await fixture.seed();
      final gate = Completer<RealClipCaptionResult>();
      fixture.aiGate = gate;
      await fixture.mount(tester);
      await _tap(tester, 'uploader-platform-captions-toggle');
      await _tap(tester, 'uploader-ai-generate-button');
      final chip = _key('ai-caption-target-$_platform');
      if (!tester.widget<FilterChip>(chip).selected) {
        await tester.tap(chip);
        await tester.pumpAndSettle();
      }
      await tester.tap(_key('uploader-ai-target-confirm'));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(fixture.aiRequests, hasLength(1));

      Finder artOf(int part) => find.descendant(
          of: find.ancestor(
              of: field(part), matching: find.byType(AiCaptionWaitOverlay)),
          matching: find.byType(AiCaptionWaitArt));
      double textAlpha(int part) => tester
          .widget<EditableText>(find.descendant(
              of: field(part), matching: find.byType(EditableText)))
          .style
          .color!
          .a;
      for (var part = 0; part < _partIds.length; part++) {
        await revealVideoEnglishControl(tester, field(part));
        await tester.pump(const Duration(milliseconds: 300));
        expect(artOf(part), findsOneWidget, reason: 'part ${part + 1}');
        expect(tester.widget<AiCaptionWaitArt>(artOf(part)).delay,
            Duration(milliseconds: 250 * part),
            reason: 'The parts start one after another');
        expect(textAlpha(part), 0);
        expect(fieldText(tester, part), isNotEmpty,
            reason: 'The text is only hidden while AI writes');
      }

      gate.complete(answer(openings));
      await _settle(tester);
      expect(find.byType(AiCaptionWaitArt), findsNothing,
          reason: 'The art is gone before the result sheet');
      await _tap(tester, 'uploader-platform-ai-apply');
      await revealVideoEnglishControl(tester, field(0));
      expect(textAlpha(0), greaterThan(0.5));
      expect(fieldText(tester, 0), 'EP 1 The boss fight starts\n$aiInstagram');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'with EP remembered off AI leaves it out, and typing it back into '
        'every part turns it on again', (tester) async {
      memory.addEpisodes = false;
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await fixture.seed();
      await fixture.mount(tester);
      await generateShared(tester, fixture);
      expect(await shownText(tester, 0), 'The boss fight starts\n$aiShared');
      expect(
          await shownText(tester, 1), 'The boss raises its guard\n$aiShared');
      for (final part in [0, 1]) {
        await revealVideoEnglishControl(tester, field(part));
        await tester.enterText(
            field(part), 'EP ${part + 1} ${fieldText(tester, part)}');
        await tester.pumpAndSettle();
      }
      await _reviewToFinalConfirmation(tester);
      expect(memory.remembered, [true]);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'with separate captions and no lines each part shows the channel '
        'caption as it is, and the main caption comes back when they are '
        'turned off', (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await fixture.seed();
      await fixture.mount(tester);
      await _tap(tester, 'uploader-platform-captions-toggle');
      expect(_key('uploader-caption-field'), findsNothing);
      for (final part in [0, 1]) {
        expect(await shownText(tester, part), shared);
        expect(tester.widget<TextField>(field(part)).decoration!.prefixText,
            isNull);
      }
      await _tap(tester, 'uploader-platform-captions-toggle');
      await revealVideoEnglishControl(tester, _key('uploader-caption-field'));
      expect(
          tester
              .widget<TextField>(_key('uploader-caption-field'))
              .controller!
              .text,
          shared);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a line written for a part\'s earlier times is not used',
        (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await fixture.seed();
      final group = fixture.store.groups[_groupId]!;
      fixture.store.groups[_groupId] = group.copyWith(partOpenings: {
        _partIds.first: const ClipPartOpening(
            text: 'Written for 0:00-0:05',
            sourceStartSeconds: 0,
            sourceEndSeconds: 5),
        _partIds.last: const ClipPartOpening(
            text: 'Still the second part',
            sourceStartSeconds: 10,
            sourceEndSeconds: 20),
      });
      await fixture.mount(tester);
      await _tap(tester, 'uploader-platform-captions-toggle');
      expect(await shownText(tester, 0), 'EP 1\n$shared');
      expect(await shownText(tester, 1), 'EP 2 Still the second part\n$shared');
      await _reviewToFinalConfirmation(tester);
      await _tap(tester, 'clip-group-confirm');
      expect(fixture.postRequests.map(sentCaption),
          ['EP 1\n$shared', 'EP 2 Still the second part\n$shared']);
      expect(tester.takeException(), isNull);
    });
  });
}

/// The EP memory for these tests: on unless a test turns it off, and every
/// answer it is asked to remember.
class _EpisodeMemory implements CaptionEpisodeMemoryStore {
  bool addEpisodes = true;
  final remembered = <bool>[];

  @override
  Future<bool> load(String ownerUserId) async => addEpisodes;

  @override
  Future<void> remember(String ownerUserId, bool addEpisodes) async {
    remembered.add(addEpisodes);
    this.addEpisodes = addEpisodes;
  }
}

/// Stand-in media for a split set's AI caption: no FFmpeg in widget tests.
class _FakeWindowMedia implements CaptionWindowMedia {
  final soundWindows = <CaptionSourceWindows>[];
  final previewWindows = <CaptionSourceWindows>[];
  final frameWindows = <CaptionSourceWindows>[];

  Future<(File, Directory)> _file(String name) async {
    final folder = await Directory.systemTemp.createTemp('postdee-test-windows-');
    return (File('${folder.path}/$name')..writeAsBytesSync([1]), folder);
  }

  @override
  Future<CaptionAudioArtifact> sound(
      File source, CaptionSourceWindows windows) async {
    soundWindows.add(windows);
    final (file, folder) = await _file('sound.m4a');
    return CaptionAudioArtifact(file: file, workingDirectory: folder);
  }

  @override
  Future<CaptionVisualProxyArtifact> preview(
      File source, CaptionSourceWindows windows,
      {File? sound, required CaptionVisualProxyCancellation cancellation}) async {
    previewWindows.add(windows);
    final (file, folder) = await _file('preview.mp4');
    return CaptionVisualProxyArtifact(file: file, workingDirectory: folder);
  }

  @override
  Future<List<File>> frames(File source, CaptionSourceWindows windows,
      {int maxFrames = 10}) async {
    frameWindows.add(windows);
    return const [];
  }
}
