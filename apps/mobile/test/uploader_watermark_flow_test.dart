import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/shared/growth_tool_settings_store.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_draft_store.dart';
import 'package:postdee_mobile/features/uploader/publish_review_screen.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';

import 'support/publish_preflight_fixtures.dart';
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

class _EnabledWatermarkSettingsStore implements PostDeeGrowthToolSettingsStore {
  _EnabledWatermarkSettingsStore({required this.onLoad});

  final ValueChanged<String> onLoad;

  @override
  Future<GrowthToolSettings?> loadSettings(String toolId) async {
    onLoad(toolId);

    return const GrowthToolSettings(
      isEnabled: true,
      enabledOptionIds: {
        'shop_logo',
        'watermark_position_size',
        'preview_before_post',
      },
    );
  }

  @override
  Future<void> saveSettings(String toolId, GrowthToolSettings settings) async {}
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

// The automatic PostDee watermark was retired by the owner on 2026-12-02.
// An old device can still hold the growth-tool `auto_watermark` setting, and
// an old draft can still carry `watermarkEnabled: true`; neither may put a
// watermark on a post any more.
void main() {
  testWidgets(
      'the old auto_watermark setting no longer watermarks a send or shows a '
      'watermark note in the review', (tester) async {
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
    var watermarkCalls = 0;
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
            growthToolSettingsStore: _EnabledWatermarkSettingsStore(
              onLoad: (_) {},
            ),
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
            watermarkVideo: (_) async {
              watermarkCalls += 1;
              throw StateError('The retired watermark must not render');
            },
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
    expect(
        tester.widget<PublishReviewSummary>(summary).watermarkEnabled, isFalse);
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
    expect(watermarkCalls, 0);
    expect(uploadedFile?.path, inputFile.path);
    expect(createdUploadRequest?.fileName, 'seller-demo.mp4');
    expect(postRequest, isNotNull);
    expect(find.textContaining('ลายน้ำ'), findsNothing);
    expect(inputFile.existsSync(), isTrue);
    expect(tester.takeException(), isNull);
  });
}
