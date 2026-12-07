import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_draft_store.dart';
import 'package:postdee_mobile/features/uploader/publish_review_screen.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'support/test_publish_media_identity.dart';

Future<List<SocialConnectionResult>> _loadConnectedSocialConnections() async =>
    const [
      SocialConnectionResult(
        platform: 'TIKTOK',
        connected: true,
        externalAccountId: 'tiktok-seller',
      ),
      SocialConnectionResult(
        platform: 'YOUTUBE_SHORTS',
        connected: true,
        externalAccountId: 'youtube-seller',
      ),
    ];

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxPumps = 20,
}) async {
  for (var attempt = 0; attempt < maxPumps; attempt += 1) {
    await tester.pump(const Duration(milliseconds: 100));

    if (finder.evaluate().isNotEmpty) {
      return;
    }
  }
}

Future<void> _completeYouTubeSettings(WidgetTester tester) async {
  await goToUploaderStep(tester, 2);
  final youtube = find.byKey(
    const ValueKey('uploader-platform-YOUTUBE_SHORTS'),
  );
  await tester.scrollUntilVisible(
    youtube,
    500,
    scrollable: uploaderMainScroll,
  );
  await tester.pumpAndSettle();
  await tester.tap(youtube);
  await tester.pumpAndSettle();
  final settings = find.byKey(
    const ValueKey('uploader-platform-settings-YOUTUBE_SHORTS'),
  );
  await tester.ensureVisible(settings);
  await tester.pumpAndSettle();
  await tester.tap(settings);
  await tester.pumpAndSettle();
  final editTitle = find.byKey(const ValueKey('uploader-youtube-title-edit'));
  if (editTitle.evaluate().isNotEmpty) {
    await tester.tap(editTitle);
    await tester.pumpAndSettle();
  }
  await tester.enterText(
    find.byKey(const ValueKey('uploader-youtube-title')),
    'YouTube watermark test',
  );
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  for (final key in const [
    ValueKey('uploader-youtube-made-for-kids-no'),
    ValueKey('uploader-youtube-synthetic-no'),
  ]) {
    final control = find.byKey(key);
    await tester.ensureVisible(control);
    await tester.pumpAndSettle();
    await tester.tap(control);
    await tester.pumpAndSettle();
  }
  final save = find.byKey(const ValueKey('uploader-platform-settings-save'));
  await tester.ensureVisible(save);
  await tester.pumpAndSettle();
  await tester.tap(save);
  await tester.pumpAndSettle();
}

class _WatermarkDraftStore implements PublishDraftStore {
  final Map<String, PublishDraft> drafts = {};
  var deleteCalls = 0;

  @override
  Future<void> deleteAllDrafts() async => drafts.clear();

  @override
  Future<void> deleteDraft(String draftId) async {
    deleteCalls += 1;
    drafts.remove(draftId);
  }

  @override
  Future<List<PublishDraft>> listDrafts() async => drafts.values.toList();

  @override
  Future<PublishDraft?> loadDraft(String draftId) async => drafts[draftId];

  @override
  Future<PublishDraft> saveDraft(PublishDraftSaveRequest request) async {
    final fingerprint = testPublishMediaFingerprint(request);
    final draft = PublishDraft(
      version: publishDraftManifestVersion,
      id: request.id,
      ownerUserId: 'owner-a',
      submissionRequestId:
          'submit_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      createdAt: request.createdAt,
      updatedAt: request.updatedAt,
      videoPath: request.videoFile.path,
      videoName: request.videoName,
      videoSizeBytes: request.videoFile.lengthSync(),
      videoWidth: request.videoWidth,
      videoHeight: request.videoHeight,
      caption: request.caption,
      aiGuidance: request.aiGuidance,
      watermarkEnabled: request.watermarkEnabled,
      platformApiValues: request.platformApiValues,
      platformSettings: request.platformSettings,
      scheduledAt: request.scheduledAt,
      mediaContentFingerprint: fingerprint,
      uploadedMedia:
          request.uploadedMedia?.mediaContentFingerprint == fingerprint
              ? request.uploadedMedia
              : null,
    );
    drafts[draft.id] = draft;
    return draft;
  }
}

const _legacyOwner = 'legacy-watermark-seller';
const _legacyDraftId = 'legacy-watermark-draft';

/// Opens a draft saved by an earlier build while the watermark was on, with
/// the upload receipt that build kept for it (audit 2026-12-03, finding ต4).
class _LegacyWatermarkHarness {
  _LegacyWatermarkHarness(this.root);

  final Directory root;
  final store = TestPublishDraftStore(ownerUserId: _legacyOwner);
  final uploads = <CreateUploadRequest>[];
  final posts = <CreatePostRequest>[];
  late final File video = File('${root.path}/legacy.mp4')
    ..writeAsBytesSync(List<int>.filled(512, 7));

  PublishDraftSaveRequest _request(
          {required bool watermarkEnabled,
          PublishDraftUploadedMedia? uploadedMedia}) =>
      PublishDraftSaveRequest(
        id: _legacyDraftId,
        createdAt: DateTime.utc(2026, 11, 20),
        updatedAt: DateTime.utc(2026, 11, 20),
        videoFile: video,
        videoName: 'legacy.mp4',
        videoSizeBytes: 512,
        videoWidth: 1080,
        videoHeight: 1920,
        caption: 'Saved before the watermark was retired',
        aiGuidance: '',
        watermarkEnabled: watermarkEnabled,
        platformApiValues: const {'INSTAGRAM_REELS', 'FACEBOOK_REELS'},
        platformSettings: const PlatformPublishSettings(
            facebookPublishMode: FacebookPublishMode.pageDraft),
        uploadedMedia: uploadedMedia,
      );

  /// Seeds the draft; [receipt] adds the uploads that build already made.
  Future<void> seed({required bool watermarkEnabled}) async {
    final plain = _request(watermarkEnabled: watermarkEnabled);
    await store.saveDraft(_request(
      watermarkEnabled: watermarkEnabled,
      uploadedMedia: PublishDraftUploadedMedia(
        mediaContentFingerprint: testPublishMediaFingerprint(plain),
        videoS3Key: 'uploads/legacy-watermark.mp4',
        videoDurationSeconds: 10,
        videoMetadata: await probeValidPublishMedia(video),
      ),
    ));
    store.savedRequests.clear();
  }

  Widget app() => MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            draftStore: store,
            initialDraftId: _legacyDraftId,
            enableRevenueCatBilling: false,
            probePublishMedia: probeValidPublishMedia,
            readVideoMetadata: (_) async => const VideoDimensions(
                width: 1080, height: 1920, durationSeconds: 10),
            loadSubscription: () async => _legacySubscription,
            loadPostQuota: () async => _legacySubscription,
            loadSocialConnections: () async => const [
              SocialConnectionResult(
                  platform: 'INSTAGRAM_REELS',
                  connected: true,
                  displayName: 'IG shop',
                  externalAccountId: 'ig-seller'),
              SocialConnectionResult(
                  platform: 'FACEBOOK_REELS',
                  connected: true,
                  displayName: 'FB page',
                  externalAccountId: 'fb-page'),
            ],
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            checkPublishingReadiness: () async {},
            createUpload: (request) async {
              uploads.add(request);
              return UploadResult(
                  id: 'upload-${uploads.length}',
                  videoS3Key: 'uploads/again-${uploads.length}.mp4',
                  storageProvider: 'mock');
            },
            uploadVideoFile: (_, __) async {},
            createPost: (request) async {
              posts.add(request);
              return QueuedPostResult(
                  id: 'post-legacy',
                  videoS3Key: request.videoS3Key,
                  platforms: request.platforms,
                  status: 'PUBLISHING');
            },
          ),
        ),
      );
}

const _legacySubscription = SubscriptionStatusResult(
  userId: _legacyOwner,
  plan: 'PRO',
  status: 'ACTIVE',
  monthlyPostLimit: 250,
  usedPostsThisMonth: 0,
  remainingPostsThisMonth: 250,
  availablePostUnits: 250,
  canSchedule: true,
  canUseAiCaptions: false,
  canUseAnalytics: false,
  phoneVerified: true,
  requiresPhoneVerification: false,
);

Future<_LegacyWatermarkHarness> _legacyHarness(WidgetTester tester) async {
  PostDeeAuthSessionStore.instance.signIn(
      const AuthSession(userId: _legacyOwner, idToken: 'fake-token'));
  addTearDown(PostDeeAuthSessionStore.instance.clear);
  final root = Directory.systemTemp.createTempSync('legacy-watermark-');
  addTearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  return _LegacyWatermarkHarness(root);
}

// The automatic PostDee watermark was retired by the owner on 2026-12-02 and
// its renderer was deleted. An old device can still hold the growth-tool
// `auto_watermark` setting, which the composer no longer reads, and an old
// draft can still carry `watermarkEnabled: true`; neither may put a watermark
// on a post any more.
void main() {
  // The flag is part of the media fingerprint its upload receipt is bound
  // to. Saving it as false made the fingerprint differ, so the store dropped
  // the receipt and the clip had to upload again.
  testWidgets(
      'an old draft saved with the watermark on keeps its flag and its '
      'upload receipt when saved again', (tester) async {
    final harness = await _legacyHarness(tester);
    await harness.seed(watermarkEnabled: true);
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();

    final save = find.byKey(const ValueKey('uploader-save-draft-button'));
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(harness.store.savedRequests, isNotEmpty);
    expect(harness.store.savedRequests.last.watermarkEnabled, isTrue);
    final saved = harness.store.drafts[_legacyDraftId]!;
    expect(saved.watermarkEnabled, isTrue);
    expect(saved.uploadedMedia?.videoS3Key, 'uploads/legacy-watermark.mp4');
    expect(harness.uploads, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'an old draft saved with the watermark on posts its earlier upload '
      'without uploading again', (tester) async {
    final harness = await _legacyHarness(tester);
    await harness.seed(watermarkEnabled: true);
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();

    await goToUploaderStep(tester, 3);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('publish-review-confirm')));
    await tester.pumpAndSettle();

    expect(harness.uploads, isEmpty);
    expect(harness.posts, hasLength(1));
    expect(harness.posts.single.videoS3Key, 'uploads/legacy-watermark.mp4');
    expect(harness.store.savedRequests.map((r) => r.watermarkEnabled),
        everyElement(isTrue));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a draft without the watermark still saves the flag off',
      (tester) async {
    final harness = await _legacyHarness(tester);
    await harness.seed(watermarkEnabled: false);
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('uploader-save-draft-button')));
    await tester.pumpAndSettle();

    expect(harness.store.savedRequests.last.watermarkEnabled, isFalse);
    expect(harness.store.drafts[_legacyDraftId]!.uploadedMedia, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a send uploads the original clip and the review shows no watermark '
      'note', (tester) async {
    final tempDirectory = Directory.systemTemp.createTempSync(
      'postdee-watermark-retired-test-',
    );
    addTearDown(() {
      if (tempDirectory.existsSync()) {
        tempDirectory.deleteSync(recursive: true);
      }
    });

    final inputFile = File(
      '${tempDirectory.path}${Platform.pathSeparator}postdee-input.mp4',
    )..writeAsBytesSync([1, 2, 3]);
    CreateUploadRequest? createdUploadRequest;
    File? uploadedFile;
    CreatePostRequest? postRequest;
    final draftStore = _WatermarkDraftStore();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            draftStore: draftStore,
            loadSocialConnections: _loadConnectedSocialConnections,
            checkPublishingReadiness: () async {},
            pickVideo: () async => PickedVideoFile(
              name: 'seller-demo.mp4',
              path: inputFile.path,
              sizeBytes: inputFile.lengthSync(),
              width: 1080,
              height: 1920,
            ),
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'seller-pro',
              plan: 'PRO',
              status: 'ACTIVE',
              phoneVerified: true,
              requiresPhoneVerification: false,
              canUseFreePostQuota: false,
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: true,
            ),
            createUpload: (request) async {
              createdUploadRequest = request;
              return const UploadResult(
                id: 'upload-original',
                videoS3Key: 'uploads/original.mp4',
                storageProvider: 'mock',
              );
            },
            uploadVideoFile: (_, file) async => uploadedFile = file,
            createPost: (request) async {
              postRequest = request;
              return QueuedPostResult(
                id: 'post-original',
                videoS3Key: request.videoS3Key,
                platforms: request.platforms,
                status: 'QUEUED',
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // A new post opens on the channels step; the picker is on the clip step.
    await goToUploaderStep(tester, 0);
    await tester.tap(
      find.byKey(const ValueKey('uploader-video-preview-picker')),
    );
    await _pumpUntilFound(tester, find.text('seller-demo.mp4'));
    await _completeYouTubeSettings(tester);
    await goToUploaderStep(tester, 1);
    final captionField = find.byKey(const ValueKey('uploader-caption-field'));
    await tester.scrollUntilVisible(
      captionField,
      500,
      scrollable: uploaderMainScroll,
    );
    await tester.enterText(captionField, 'No watermark any more');
    await goToUploaderStep(tester, 3);

    final summary = find.byType(PublishReviewSummary);
    expect(summary, findsOneWidget);
    expect(find.textContaining('ลายน้ำ'), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey('publish-review-confirm')),
    );
    await tester.pump();
    await _pumpUntilFound(
      tester,
      find.byKey(const ValueKey('publish-flow-done')),
      maxPumps: 200,
    );

    expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
    expect(uploadedFile?.path, inputFile.path);
    expect(createdUploadRequest?.fileName, 'seller-demo.mp4');
    expect(postRequest, isNotNull);
    expect(find.textContaining('ลายน้ำ'), findsNothing);
    expect(inputFile.existsSync(), isTrue);
    expect(tester.takeException(), isNull);
  });
}
