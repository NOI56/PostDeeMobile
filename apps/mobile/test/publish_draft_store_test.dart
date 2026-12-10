import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/cover_image_processor.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/platform_schedule_plan.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_draft_store.dart';
import 'package:postdee_mobile/features/uploader/publish_media_identity.dart';

import 'support/test_publish_draft_store.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('postdee-publish-drafts-');
  });

  tearDown(() async {
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  Future<File> fixture(String name, List<int> bytes) async {
    final file = File('${root.path}${Platform.pathSeparator}$name');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  PublishDraftSaveRequest request({
    String id = 'draft-1',
    required File video,
    File? cover,
    File? coverSource,
    DateTime? updatedAt,
    String caption = 'แคปชั่นร่าง',
    String captionLanguage = 'auto',
    bool captionNeedsReview = false,
    bool watermarkEnabled = true,
    Set<String> platformApiValues = const {
      'TIKTOK',
      'YOUTUBE_SHORTS',
    },
    DateTime? scheduledAt,
    PlatformPublishSettings platformSettings = const PlatformPublishSettings(),
    PublishDraftUploadedMedia? uploadedMedia,
    bool moveVideoFile = false,
    PlatformSchedulePlan? platformSchedulePlan,
    PublishPictureFit pictureFit = PublishPictureFit.whole,
  }) {
    return PublishDraftSaveRequest(
      pictureFit: pictureFit,
      moveVideoFile: moveVideoFile,
      platformSchedulePlan: platformSchedulePlan,
      id: id,
      createdAt: DateTime.utc(2026, 8, 11, 1),
      updatedAt: updatedAt ?? DateTime.utc(2026, 8, 11, 2),
      videoFile: video,
      videoName: 'seller-clip.mp4',
      videoSizeBytes: 4,
      videoWidth: 1080,
      videoHeight: 1920,
      caption: caption,
      captionLanguage: captionLanguage,
      captionNeedsReview: captionNeedsReview,
      aiGuidance: 'โทนสนุก เน้นโปรวันนี้',
      watermarkEnabled: watermarkEnabled,
      platformApiValues: platformApiValues,
      platformSettings: platformSettings,
      uploadedMedia: uploadedMedia,
      scheduledAt: scheduledAt ?? DateTime.utc(2026, 8, 12, 11, 30),
      coverImageFile: cover,
      coverDesign: cover == null
          ? null
          : const CoverDesign(
              coverFrameTimeMs: 1400,
              text: 'โปรวันนี้',
              fontFamily: CoverFontFamily.anuphan,
              fontWeight: 700,
              fontSize: 48,
              textColor: Color(0xFFFAFAFA),
              backgroundColor: Color(0xCC111111),
              dx: .45,
              dy: .3,
            ),
      coverDurationMs: cover == null ? null : 8000,
      coverSourceKind: coverSource == null
          ? CoverSourceKind.videoFrame
          : CoverSourceKind.galleryImage,
      coverSourceImageFile: coverSource,
      coverSourceImageName: coverSource == null ? null : 'custom-cover.png',
    );
  }

  FilePublishDraftStore storeFor(
    String ownerUserId, {
    Future<void> Function()? beforePromotion,
  }) =>
      FilePublishDraftStore(
        rootDirectory: Directory('${root.path}/store/$ownerUserId'),
        ownerRootBoundary: Directory('${root.path}/store'),
        ownerUserId: ownerUserId,
        beforePromotion: beforePromotion,
      );

  test('retains all per-platform caption drafts while shared mode is selected',
      () async {
    final video = await fixture('source.mp4', [1, 2, 3, 4]);
    final store = storeFor('firebase-user-a');
    const settings = PlatformPublishSettings(
      aiCaptionPlatforms: {
        SocialPlatform.tiktok,
        SocialPlatform.instagramReels,
      },
      platformCaptions: {
        SocialPlatform.tiktok: 'TikTok ของฉัน',
        SocialPlatform.youtubeShorts: 'Shorts ของฉัน',
        SocialPlatform.instagramReels: 'Instagram ของฉัน',
        SocialPlatform.facebookReels: 'Facebook ของฉัน',
      },
    );
    await store.saveDraft(request(video: video, platformSettings: settings));
    final restored = (await store.loadDraft('draft-1'))!;
    expect(restored.platformSettings, settings);
    expect(restored.platformSettings.aiCaptionPlatforms,
        {SocialPlatform.tiktok, SocialPlatform.instagramReels});
    expect(restored.caption, 'แคปชั่นร่าง');
    final active =
        restored.platformSettings.copyWith(usePlatformCaptions: true);
    await store.saveDraft(request(
      video: File(restored.videoPath),
      platformSettings: active,
    ));
    expect((await store.loadDraft('draft-1'))!.platformSettings, active);
  });

  test('keeps a fill-the-screen choice, which makes the clip another upload',
      () async {
    final video = await fixture('landscape.mp4', [1, 2, 3, 4]);
    final store = storeFor('firebase-user-a');
    final manifestFile =
        File('${root.path}/store/firebase-user-a/draft-1/manifest.json');
    Future<Map<String, dynamic>> manifest() async =>
        jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;

    final whole = await store.saveDraft(request(video: video));
    expect(whole.pictureFit, PublishPictureFit.whole);
    expect((await manifest()).containsKey('pictureFit'), isFalse,
        reason: 'a draft that keeps the whole picture is stored as before');
    expect(whole.mediaContentFingerprint,
        await publishMediaContentFingerprint(
            videoFile: video, watermarkEnabled: true));
    final receipt = PublishDraftUploadedMedia(
        mediaContentFingerprint: whole.mediaContentFingerprint!,
        videoS3Key: 'uploads/firebase-user-a/whole.mp4');
    await store.saveDraft(request(video: video, uploadedMedia: receipt));

    final fill = await store.saveDraft(request(
        video: video,
        pictureFit: PublishPictureFit.fill,
        uploadedMedia: receipt));
    expect(fill.pictureFit, PublishPictureFit.fill);
    expect(fill.mediaContentFingerprint, isNot(whole.mediaContentFingerprint));
    expect(
        fill.mediaContentFingerprint,
        await publishMediaContentFingerprint(
            videoFile: video, watermarkEnabled: true, fillsScreen: true));
    expect(fill.uploadedMedia, isNull,
        reason: 'the letterboxed upload is not the filled clip');
    expect((await store.loadDraft('draft-1'))!.pictureFit,
        PublishPictureFit.fill);
    final stored = await manifest();
    expect(stored['pictureFit'], 'fill');

    // A value from a later build reads as the whole picture.
    stored['pictureFit'] = 'future-fit';
    await manifestFile.writeAsString(jsonEncode(stored), flush: true);
    expect((await store.loadDraft('draft-1'))!.pictureFit,
        PublishPictureFit.whole);
  });

  test('retains chosen caption output language and defaults old drafts to auto',
      () async {
    final video = await fixture('language-source.mp4', [1, 2, 3, 4]);
    final store = storeFor('firebase-user-a');
    await store.saveDraft(request(video: video, captionLanguage: 'en'));
    expect((await store.loadDraft('draft-1'))!.captionLanguage, 'en');

    final manifestFile =
        File('${root.path}/store/firebase-user-a/draft-1/manifest.json');
    final manifest =
        jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
    manifest.remove('captionLanguage');
    await manifestFile.writeAsString(jsonEncode(manifest), flush: true);
    expect((await store.loadDraft('draft-1'))!.captionLanguage, 'auto');

    // A removed or future language must not make an otherwise valid draft vanish.
    manifest['captionLanguage'] = 'future-language';
    await manifestFile.writeAsString(jsonEncode(manifest), flush: true);
    expect((await store.loadDraft('draft-1'))!.captionLanguage, 'auto');
  });

  test(
      'restores expanded caption languages and aliases without changing content',
      () async {
    final video = await fixture('expanded-language-source.mp4', [1, 2, 3, 4]);
    final store = storeFor('firebase-user-a');
    await store.saveDraft(request(video: video, captionLanguage: 'ru'));
    expect((await store.loadDraft('draft-1'))!.captionLanguage, 'ru');

    final manifestFile =
        File('${root.path}/store/firebase-user-a/draft-1/manifest.json');
    final manifest =
        jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
    for (final language in [
      ('iw', 'he'),
      ('tl', 'fil'),
      ('mni', 'mni-Mtei'),
      ('MNI-MTEI', 'mni-Mtei'),
    ]) {
      manifest['captionLanguage'] = language.$1;
      await manifestFile.writeAsString(jsonEncode(manifest), flush: true);
      final restored = (await store.loadDraft('draft-1'))!;
      expect(restored.captionLanguage, language.$2);
      expect(restored.caption, 'แคปชั่นร่าง');
      expect(restored.aiGuidance, 'โทนสนุก เน้นโปรวันนี้');
    }
  });

  test(
      'persists caption review until explicitly acknowledged without a version bump',
      () async {
    final video = await fixture('source.mp4', [1, 2, 3, 4]);
    final store = storeFor('firebase-user-a');
    await store.saveDraft(request(video: video, captionNeedsReview: true));
    final restored = (await store.loadDraft('draft-1'))!;
    expect(restored.version, 3);
    expect(restored.captionNeedsReview, isTrue);
    await store.saveDraft(request(
      video: File(restored.videoPath),
      caption: restored.caption,
      captionNeedsReview: false,
    ));
    expect((await store.loadDraft('draft-1'))!.captionNeedsReview, isFalse);
  });

  test(
      'legacy v2 and v3 drafts without caption review metadata remain readable',
      () async {
    final video = await fixture('source.mp4', [1, 2, 3, 4]);
    final store = storeFor('firebase-user-a');
    await store.saveDraft(request(video: video));
    final manifestFile =
        File('${root.path}/store/firebase-user-a/draft-1/manifest.json');
    final manifest =
        jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
    manifest.remove('captionNeedsReview');
    for (final version in [2, 3]) {
      manifest['version'] = version;
      await manifestFile.writeAsString(jsonEncode(manifest), flush: true);
      final restored = await store.loadDraft('draft-1');
      expect(restored, isNotNull);
      expect(restored!.captionNeedsReview, isFalse);
      expect(restored.caption, 'แคปชั่นร่าง');
    }
  });

  test('rejects malformed caption review metadata', () async {
    final video = await fixture('source.mp4', [1, 2, 3, 4]);
    final store = storeFor('firebase-user-a');
    await store.saveDraft(request(video: video));
    final manifestFile =
        File('${root.path}/store/firebase-user-a/draft-1/manifest.json');
    final manifest =
        jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
    for (final invalid in ['true', 1, null]) {
      manifest['captionNeedsReview'] = invalid;
      await manifestFile.writeAsString(jsonEncode(manifest), flush: true);
      expect(await store.loadDraft('draft-1'), isNull);
    }
  });

  test('preserves optional Meta declarations through saving and legacy restore',
      () async {
    final video = await fixture('meta.mp4', [1, 2, 3, 4]);
    final store = storeFor('firebase-user-a');
    const settings = PlatformPublishSettings(
      instagramIsAiGenerated: true,
      facebookIsAiGenerated: false,
      facebookPublishMode: FacebookPublishMode.publish,
    );
    await store.saveDraft(request(video: video, platformSettings: settings));
    final restored = (await store.loadDraft('draft-1'))!;
    expect(restored.platformSettings, settings);
    final manifestFile =
        File('${root.path}/store/firebase-user-a/draft-1/manifest.json');
    final manifest = jsonDecode(await manifestFile.readAsString()) as Map;
    final platformSettings = manifest['platformSettings'] as Map;
    platformSettings.remove('instagramIsAiGenerated');
    platformSettings.remove('facebookIsAiGenerated');
    await manifestFile.writeAsString(jsonEncode(manifest));
    final legacy = (await store.loadDraft('draft-1'))!;
    expect(legacy.platformSettings.instagramIsAiGenerated, isNull);
    expect(legacy.platformSettings.facebookIsAiGenerated, isNull);
    expect(legacy.submissionRequestId, restored.submissionRequestId);
    for (final key in ['instagramIsAiGenerated', 'facebookIsAiGenerated']) {
      for (final invalid in <Object?>['false', 1, null, []]) {
        platformSettings[key] = invalid;
        await manifestFile.writeAsString(jsonEncode(manifest));
        expect(await store.loadDraft('draft-1'), isNull,
            reason: 'Corrupt $key must not become a publishing answer');
      }
      platformSettings.remove(key);
    }
  });

  test('copies video and cover into app-owned storage and restores every field',
      () async {
    final video = await fixture('source.mp4', [1, 2, 3, 4]);
    final cover = await fixture('source-cover.jpg', [5, 6, 7]);
    final coverSource = await fixture('source-art.png', [8, 9]);
    final store = storeFor('firebase-user-a');

    final saved = await store.saveDraft(
      request(
        video: video,
        cover: cover,
        coverSource: coverSource,
        platformSettings: const PlatformPublishSettings(
          youtubeTitle: 'Summer collection',
          youtubeVisibility: YouTubeVisibility.public,
          youtubeMadeForKids: false,
          youtubeContainsSyntheticMedia: true,
          instagramShareToFeed: false,
          facebookPublishMode: FacebookPublishMode.publish,
        ),
      ),
    );
    await video.delete();
    await cover.delete();
    await coverSource.delete();

    final restored = await store.loadDraft('draft-1');

    expect(restored, isNotNull);
    expect(restored!.id, 'draft-1');
    expect(restored.ownerUserId, 'firebase-user-a');
    expect(restored.caption, 'แคปชั่นร่าง');
    expect(restored.aiGuidance, 'โทนสนุก เน้นโปรวันนี้');
    expect(restored.watermarkEnabled, isTrue);
    expect(restored.videoName, 'seller-clip.mp4');
    expect(restored.videoSizeBytes, 4);
    expect(restored.videoWidth, 1080);
    expect(restored.videoHeight, 1920);
    expect(restored.platformApiValues, {'TIKTOK', 'YOUTUBE_SHORTS'});
    expect(
        restored.platformSettings.youtubeVisibility, YouTubeVisibility.public);
    expect(restored.platformSettings.youtubeTitle, 'Summer collection');
    expect(restored.platformSettings.youtubeMadeForKids, isFalse);
    expect(restored.platformSettings.youtubeContainsSyntheticMedia, isTrue);
    expect(restored.platformSettings.instagramShareToFeed, isFalse);
    expect(
      restored.platformSettings.facebookPublishMode,
      FacebookPublishMode.publish,
    );
    expect(restored.scheduledAt, DateTime.utc(2026, 8, 12, 11, 30));
    expect(await File(restored.videoPath).readAsBytes(), [1, 2, 3, 4]);
    expect(await File(restored.cover!.imagePath).readAsBytes(), [5, 6, 7]);
    expect(await File(restored.cover!.sourceImagePath!).readAsBytes(), [8, 9]);
    expect(restored.cover!.design.text, 'โปรวันนี้');
    expect(restored.cover!.design.fontFamily, CoverFontFamily.anuphan);
    expect(restored.cover!.sourceKind, CoverSourceKind.galleryImage);
    expect(restored.cover!.sourceImageName, 'custom-cover.png');
    expect(saved.videoPath, restored.videoPath);
    expect(
      saved.submissionRequestId,
      matches(RegExp(r'^submit_[0-9a-f]{64}$')),
    );
    expect(
      saved.videoPath.replaceAll('\\', '/'),
      startsWith('${root.path.replaceAll('\\', '/')}/store'),
    );
  });

  test('keeps one submission id for the full lifetime of a draft', () async {
    final video = await fixture('source.mp4', [1, 2, 3, 4]);
    final changedVideo = await fixture('changed.mp4', [4, 3, 2, 1]);
    final store = storeFor('firebase-user-a');

    final first = await store.saveDraft(request(video: video));
    final sameIntent = await store.saveDraft(
      request(
        video: video,
        updatedAt: DateTime.utc(2026, 8, 11, 3),
      ),
    );
    final changedCaption = await store.saveDraft(
      request(
        video: video,
        caption: 'แคปชั่นใหม่',
        updatedAt: DateTime.utc(2026, 8, 11, 4),
      ),
    );
    final changedMedia = await store.saveDraft(
      request(
        video: changedVideo,
        caption: 'แคปชั่นใหม่',
        updatedAt: DateTime.utc(2026, 8, 11, 5),
      ),
    );

    expect(sameIntent.submissionRequestId, first.submissionRequestId);
    expect(changedCaption.submissionRequestId, first.submissionRequestId);
    expect(changedMedia.submissionRequestId, first.submissionRequestId);
  });

  for (final platform in const ['TIKTOK', 'YOUTUBE_SHORTS']) {
    test('$platform binds new uploaded covers to the source fingerprint',
        () async {
      final video = await fixture('source.mp4', [1, 2, 3, 4]);
      final cover = await fixture('cover.jpg', [5, 6, 7]);
      final editedCover = await fixture('edited-cover.jpg', [8, 9, 10]);
      final store = storeFor('firebase-user-a');
      final fingerprint = await publishMediaContentFingerprint(
          videoFile: video, watermarkEnabled: true, coverImageFile: cover);
      final first = await store.saveDraft(
          request(video: video, cover: cover, platformApiValues: {platform}));
      expect(first.mediaContentFingerprint, fingerprint);
      final receipt = PublishDraftUploadedMedia(
          mediaContentFingerprint: fingerprint,
          videoS3Key: 'uploads/firebase-user-a/video.mp4',
          coverImageS3Key: 'uploads/firebase-user-a/selected-cover.jpg');
      await store.saveDraft(request(
          video: video,
          cover: cover,
          platformApiValues: {platform},
          uploadedMedia: receipt));
      final restored = (await store.loadDraft('draft-1'))!;
      expect(restored.uploadedMedia!.coverImageS3Key, receipt.coverImageS3Key);
      expect(restored.submissionRequestId, first.submissionRequestId);
      final changed = await store.saveDraft(request(
          video: video,
          cover: editedCover,
          platformApiValues: {platform},
          uploadedMedia: restored.uploadedMedia));
      expect(changed.mediaContentFingerprint, isNot(fingerprint));
      expect(changed.uploadedMedia, isNull);
      expect(changed.submissionRequestId, first.submissionRequestId);
    });

    test('$platform keeps a legacy no-cover receipt until a new request',
        () async {
      final video = await fixture('source.mp4', [1, 2, 3, 4]);
      final cover = await fixture('cover.jpg', [5, 6, 7]);
      final store = storeFor('firebase-user-a');
      final legacyFingerprint = await publishMediaContentFingerprint(
          videoFile: video, watermarkEnabled: true);
      final receipt = PublishDraftUploadedMedia(
          mediaContentFingerprint: legacyFingerprint,
          videoS3Key: 'uploads/firebase-user-a/legacy.mp4');
      final saved = await store.saveDraft(request(
          video: video,
          cover: cover,
          platformApiValues: {platform},
          uploadedMedia: receipt));
      final restored = (await store.loadDraft(saved.id))!;
      expect(restored.mediaContentFingerprint, legacyFingerprint);
      expect(restored.uploadedMedia!.videoS3Key, receipt.videoS3Key);
      expect(restored.uploadedMedia!.coverImageS3Key, isNull);
      expect(restored.submissionRequestId, saved.submissionRequestId);
      final newRequest = await store.saveDraft(request(
          id: 'explicit-new-request',
          video: video,
          cover: cover,
          platformApiValues: {platform}));
      expect(
          newRequest.mediaContentFingerprint,
          await publishMediaContentFingerprint(
              videoFile: video, watermarkEnabled: true, coverImageFile: cover));
      expect(newRequest.uploadedMedia, isNull);
      expect(
          newRequest.submissionRequestId, isNot(restored.submissionRequestId));
    });
  }

  test(
      'keeps uploaded keys across retry and restart but discards them when source media changes',
      () async {
    final video = await fixture('source.mp4', [1, 2, 3, 4]);
    final changed = await fixture('changed.mp4', [4, 3, 2, 1]);
    final store = storeFor('firebase-user-a');
    final fingerprint = await publishMediaContentFingerprint(
        videoFile: video, watermarkEnabled: true);
    final receipt = PublishDraftUploadedMedia(
        mediaContentFingerprint: fingerprint,
        videoPreparationPolicy: 'tiktok-cfr30-h264-aac-v1',
        videoS3Key: 'uploads/firebase-user-a/video/clip.mp4');
    final saved =
        await store.saveDraft(request(video: video, uploadedMedia: receipt));
    final restored = await store.loadDraft(saved.id);
    expect(restored!.uploadedMedia!.videoS3Key, receipt.videoS3Key);
    expect(restored.uploadedMedia!.videoPreparationPolicy,
        receipt.videoPreparationPolicy);
    expect(restored.mediaContentFingerprint, fingerprint);
    final manifestFile =
        File('${root.path}/store/firebase-user-a/draft-1/manifest.json');
    final legacyManifest =
        jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
    (legacyManifest['uploadedMedia'] as Map<String, dynamic>)
        .remove('videoPreparationPolicy');
    await manifestFile.writeAsString(jsonEncode(legacyManifest));
    final legacy = await store.loadDraft(saved.id);
    expect(legacy!.uploadedMedia!.videoS3Key, receipt.videoS3Key);
    expect(legacy.uploadedMedia!.videoPreparationPolicy, isNull);
    expect(legacy.submissionRequestId, saved.submissionRequestId);
    final replacement =
        await store.saveDraft(request(video: changed, uploadedMedia: receipt));
    expect(replacement.submissionRequestId, saved.submissionRequestId);
    expect(replacement.uploadedMedia, isNull);
    expect(replacement.mediaContentFingerprint, isNot(fingerprint));
  });

  test('keeps verified upload duration without requiring it in old receipts',
      () async {
    final video = await fixture('duration.mp4', [1, 2, 3, 4]);
    final store = storeFor('firebase-user-a');
    final fingerprint = await publishMediaContentFingerprint(
        videoFile: video, watermarkEnabled: true);
    await store.saveDraft(request(
      video: video,
      uploadedMedia: PublishDraftUploadedMedia(
        mediaContentFingerprint: fingerprint,
        videoS3Key: 'uploads/verified.mp4',
        videoPreparationPolicy: 'tiktok-cfr30-h264-aac-v2',
        videoDurationSeconds: 1.2,
      ),
    ));
    final restored = (await store.loadDraft('draft-1'))!;
    expect(restored.version, 3);
    expect(restored.uploadedMedia!.videoDurationSeconds, 1.2);
    final manifestFile =
        File('${root.path}/store/firebase-user-a/draft-1/manifest.json');
    final manifest = jsonDecode(await manifestFile.readAsString()) as Map;
    (manifest['uploadedMedia'] as Map).remove('videoDurationSeconds');
    await manifestFile.writeAsString(jsonEncode(manifest));
    final legacy = (await store.loadDraft('draft-1'))!;
    expect(legacy.uploadedMedia!.videoDurationSeconds, isNull);
    expect(legacy.uploadedMedia!.videoS3Key, 'uploads/verified.mp4');
    expect(legacy.submissionRequestId, restored.submissionRequestId);
  });

  test(
      'retains final upload metadata and legacy receipt without changing request identity',
      () async {
    final video = await fixture('metadata.mp4', [1, 2, 3, 4]);
    final store = storeFor('firebase-user-a');
    final fingerprint = await publishMediaContentFingerprint(
        videoFile: video, watermarkEnabled: true);
    const metadata = PublishMediaMetadata(
        durationSeconds: 10.5,
        width: 1080,
        height: 1920,
        sizeBytes: 98765,
        hasAudio: true,
        videoCodec: 'h264',
        audioCodec: 'aac',
        fps: 30,
        sampleRate: 48000,
        channels: 2,
        container: 'mov,mp4');
    await store.saveDraft(request(
      video: video,
      uploadedMedia: PublishDraftUploadedMedia(
        mediaContentFingerprint: fingerprint,
        videoS3Key: 'uploads/final-render.mp4',
        videoMetadata: metadata,
      ),
    ));
    final restored = (await store.loadDraft('draft-1'))!;
    expect(restored.version, publishDraftManifestVersion);
    expect(restored.uploadedMedia!.videoMetadata!.toJson(), metadata.toJson());
    final manifestFile =
        File('${root.path}/store/firebase-user-a/draft-1/manifest.json');
    final manifest = jsonDecode(await manifestFile.readAsString()) as Map;
    (manifest['uploadedMedia'] as Map).remove('videoMetadata');
    await manifestFile.writeAsString(jsonEncode(manifest));
    final legacy = (await store.loadDraft('draft-1'))!;
    expect(legacy.uploadedMedia!.videoMetadata, isNull);
    expect(legacy.uploadedMedia!.videoS3Key, 'uploads/final-render.mp4');
    expect(legacy.submissionRequestId, restored.submissionRequestId);
    expect(legacy.mediaContentFingerprint, fingerprint);

    for (final malformed in <Object>[
      'unverified',
      {...metadata.toJson(), 'durationSeconds': 0},
      {...metadata.toJson(), 'width': -1},
      {...metadata.toJson(), 'hasVideo': 'true'},
      {...metadata.toJson(), 'fps': '30'},
      {...metadata.toJson(), 'sampleRate': 48000.5},
    ]) {
      (manifest['uploadedMedia'] as Map)['videoMetadata'] = malformed;
      await manifestFile.writeAsString(jsonEncode(manifest));
      expect(await store.loadDraft('draft-1'), isNull);
    }
  });

  test(
      'keeps per-destination copies and their metadata; older receipts read as none',
      () async {
    final video = await fixture('landscape.mp4', [1, 2, 3, 4]);
    final store = storeFor('firebase-user-a');
    final fingerprint = await publishMediaContentFingerprint(
        videoFile: video, watermarkEnabled: true);
    const portrait = PublishMediaMetadata(
        durationSeconds: 10,
        width: 1080,
        height: 1920,
        sizeBytes: 4321,
        hasAudio: true,
        videoCodec: 'h264',
        audioCodec: 'aac',
        fps: 30,
        realFps: 30,
        sampleRate: 48000,
        channels: 2,
        container: 'mov,mp4,m4a,3gp,3g2,mj2',
        videoBitRate: 8000000);
    await store.saveDraft(request(
      video: video,
      platformApiValues: const {'TIKTOK', 'FACEBOOK_REELS', 'YOUTUBE_SHORTS'},
      uploadedMedia: PublishDraftUploadedMedia(
        mediaContentFingerprint: fingerprint,
        videoS3Key: 'uploads/main.mp4',
        videoPreparationPolicy: 'publish-video-v3',
        videoDurationSeconds: 10,
        platformVideoS3Keys: const {
          'FACEBOOK_REELS': 'uploads/portrait.mp4',
          'YOUTUBE_SHORTS': 'uploads/portrait.mp4',
        },
        platformVideoMetadata: const {'uploads/portrait.mp4': portrait},
      ),
    ));
    final restored = (await store.loadDraft('draft-1'))!;
    expect(restored.uploadedMedia!.platformVideoS3Keys, {
      'FACEBOOK_REELS': 'uploads/portrait.mp4',
      'YOUTUBE_SHORTS': 'uploads/portrait.mp4',
    });
    expect(
        restored.uploadedMedia!.platformVideoMetadata['uploads/portrait.mp4']!
            .toJson(),
        portrait.toJson());

    final manifestFile =
        File('${root.path}/store/firebase-user-a/draft-1/manifest.json');
    final manifest = jsonDecode(await manifestFile.readAsString()) as Map;
    final uploaded = manifest['uploadedMedia'] as Map;
    final keys = Map<String, Object?>.from(uploaded['platformVideoS3Keys']);
    final metadata =
        Map<String, Object?>.from(uploaded['platformVideoMetadata']);

    // A receipt written before copies existed has neither field.
    uploaded
      ..remove('platformVideoS3Keys')
      ..remove('platformVideoMetadata');
    await manifestFile.writeAsString(jsonEncode(manifest));
    final legacy = (await store.loadDraft('draft-1'))!;
    expect(legacy.uploadedMedia!.platformVideoS3Keys, isEmpty);
    expect(legacy.uploadedMedia!.platformVideoMetadata, isEmpty);
    expect(legacy.uploadedMedia!.videoS3Key, 'uploads/main.mp4');
    expect(legacy.submissionRequestId, restored.submissionRequestId);

    for (final malformed in <(Object?, Object?)>[
      ({'MYSPACE': 'uploads/portrait.mp4'}, null),
      ({'FACEBOOK_REELS': ''}, null),
      ({'FACEBOOK_REELS': 'uploads/main.mp4'}, null),
      ({'FACEBOOK_REELS': 7}, null),
      ('uploads/portrait.mp4', null),
      (<String, Object?>{}, null),
      (keys, {'uploads/other.mp4': portrait.toJson()}),
      (keys, {'uploads/portrait.mp4': 'unverified'}),
      (null, metadata),
    ]) {
      uploaded
        ..remove('platformVideoS3Keys')
        ..remove('platformVideoMetadata');
      if (malformed.$1 != null) uploaded['platformVideoS3Keys'] = malformed.$1;
      if (malformed.$2 != null) {
        uploaded['platformVideoMetadata'] = malformed.$2;
      }
      await manifestFile.writeAsString(jsonEncode(manifest));
      expect(await store.loadDraft('draft-1'), isNull, reason: '$malformed');
    }
  });

  test('reads v2 drafts without settings but rejects incomplete v3 drafts',
      () async {
    final video = await fixture('source.mp4', [1, 2, 3, 4]);
    final store = storeFor('firebase-user-a');
    await store.saveDraft(request(video: video));
    final manifestFile = File(
      '${root.path}/store/firebase-user-a/draft-1/manifest.json',
    );
    final manifest = Map<String, Object?>.from(
      jsonDecode(await manifestFile.readAsString()) as Map,
    )
      ..['version'] = 2
      ..remove('platformSettings');
    await manifestFile.writeAsString(jsonEncode(manifest), flush: true);

    final legacy = await store.loadDraft('draft-1');
    expect(legacy, isNotNull);
    expect(legacy!.version, 2);
    expect(
      legacy.platformSettings,
      const PlatformPublishSettings(),
    );

    manifest['version'] = publishDraftManifestVersion;
    await manifestFile.writeAsString(jsonEncode(manifest), flush: true);
    expect(await store.loadDraft('draft-1'), isNull);
  });

  test('lists valid drafts newest first and skips corrupt manifests', () async {
    final video = await fixture('source.mp4', [1, 2, 3, 4]);
    final store = storeFor('firebase-user-a');

    await store.saveDraft(
      request(
        id: 'older',
        video: video,
        updatedAt: DateTime.utc(2026, 8, 11, 2),
      ),
    );
    await store.saveDraft(
      request(
        id: 'newer',
        video: video,
        updatedAt: DateTime.utc(2026, 8, 11, 3),
      ),
    );
    final corrupt = Directory('${root.path}/store/firebase-user-a/corrupt');
    await corrupt.create(recursive: true);
    await File('${corrupt.path}/manifest.json').writeAsString('{bad json');

    final drafts = await store.listDrafts();

    expect(drafts.map((draft) => draft.id), ['newer', 'older']);
  });

  test('failed update keeps the last complete draft readable', () async {
    final video = await fixture('source.mp4', [1, 2, 3, 4]);
    final firstStore = storeFor('firebase-user-a');
    await firstStore.saveDraft(request(video: video));

    final failingStore = FilePublishDraftStore(
      rootDirectory: Directory('${root.path}/store/firebase-user-a'),
      ownerRootBoundary: Directory('${root.path}/store'),
      ownerUserId: 'firebase-user-a',
      beforePromotion: () async => throw StateError('disk interrupted'),
    );

    await expectLater(
      failingStore.saveDraft(
        PublishDraftSaveRequest(
          id: 'draft-1',
          createdAt: DateTime.utc(2026, 8, 11, 1),
          updatedAt: DateTime.utc(2026, 8, 11, 4),
          videoFile: video,
          videoName: 'seller-clip.mp4',
          videoSizeBytes: 4,
          caption: 'ค่าที่ยังบันทึกไม่สำเร็จ',
          aiGuidance: '',
          watermarkEnabled: false,
          platformApiValues: const {},
        ),
      ),
      throwsA(isA<StateError>()),
    );

    final restored = await firstStore.loadDraft('draft-1');
    expect(restored, isNotNull);
    expect(restored!.caption, 'แคปชั่นร่าง');
  });

  test('recovers a fully written next directory after an interrupted promotion',
      () async {
    final video = await fixture('source.mp4', [1, 2, 3, 4]);
    final storeRoot = Directory('${root.path}/store/firebase-user-a');
    final failingStore = FilePublishDraftStore(
      rootDirectory: storeRoot,
      ownerRootBoundary: Directory('${root.path}/store'),
      ownerUserId: 'firebase-user-a',
      beforePromotion: () async => throw StateError('before rotate'),
    );

    await expectLater(
      failingStore.saveDraft(request(video: video)),
      throwsA(isA<StateError>()),
    );

    final recovered = await FilePublishDraftStore(
      rootDirectory: storeRoot,
      ownerRootBoundary: Directory('${root.path}/store'),
      ownerUserId: 'firebase-user-a',
    ).loadDraft('draft-1');
    expect(recovered, isNotNull);
    expect(recovered!.caption, 'แคปชั่นร่าง');
  });

  test('listing finishes interrupted saves while reading every draft',
      () async {
    final video = await fixture('source.mp4', [1, 2, 3, 4]);
    final storeRoot = Directory('${root.path}/store/firebase-user-a');
    final complete = storeFor('firebase-user-a');
    for (var index = 0; index < 12; index++) {
      await complete.saveDraft(request(
        id: 'complete-$index',
        video: video,
        caption: 'ร่าง $index',
        updatedAt: DateTime.utc(2026, 8, 11, 2, index),
      ));
    }
    await expectLater(
      FilePublishDraftStore(
        rootDirectory: storeRoot,
        ownerRootBoundary: Directory('${root.path}/store'),
        ownerUserId: 'firebase-user-a',
        beforePromotion: () async => throw StateError('before rotate'),
      ).saveDraft(request(
        id: 'interrupted',
        video: video,
        caption: 'ร่างที่ยังย้ายไม่เสร็จ',
        updatedAt: DateTime.utc(2026, 8, 12),
      )),
      throwsA(isA<StateError>()),
    );
    expect(Directory('${storeRoot.path}/interrupted.next').existsSync(), isTrue);

    final drafts = await storeFor('firebase-user-a').listDrafts();

    expect(drafts, hasLength(13));
    expect(drafts.first.id, 'interrupted');
    expect(drafts.first.caption, 'ร่างที่ยังย้ายไม่เสร็จ');
    expect(drafts.first.videoPath.replaceAll(r'\', '/'),
        contains('/firebase-user-a/interrupted/'));
    expect(drafts.skip(1).map((draft) => draft.id),
        [for (var index = 11; index >= 0; index--) 'complete-$index']);
    expect(Directory('${storeRoot.path}/interrupted.next').existsSync(), isFalse);
    for (final draft in drafts) {
      expect(File(draft.videoPath).existsSync(), isTrue, reason: draft.id);
    }
  });

  // Review 2026-12-10 (finding 4): a first save cut off while the clip was
  // copied in left `<id>.next` with the partial clip. No list showed it and
  // nothing ever deleted it.
  group('a first save that never finished', () {
    Directory storeRoot() => Directory('${root.path}/store/firebase-user-a');

    Future<Directory> leftover(String id, {String? manifest}) async {
      final next = Directory('${storeRoot().path}/$id.next/media');
      await next.create(recursive: true);
      await File('${next.path}/video.mp4')
          .writeAsBytes(List.filled(1024 * 1024, 7), flush: true);
      if (manifest != null) {
        await File('${next.parent.path}/manifest.json').writeAsString(manifest);
      }
      return next.parent;
    }

    test('is deleted when the drafts are listed; complete drafts stay',
        () async {
      final video = await fixture('source.mp4', [1, 2, 3, 4]);
      final store = storeFor('firebase-user-a');
      await store.saveDraft(request(id: 'kept', video: video));
      final unfinished = await leftover('unfinished');

      final drafts = await store.listDrafts();

      expect(drafts.map((draft) => draft.id), ['kept']);
      expect(unfinished.existsSync(), isFalse);
      expect(File(drafts.single.videoPath).existsSync(), isTrue);
    });

    test('with a manifest cut off mid-write is deleted too', () async {
      final unfinished = await leftover('cut-off', manifest: '{"version": 3, "id"');

      expect(await storeFor('firebase-user-a').listDrafts(), isEmpty);
      expect(unfinished.existsSync(), isFalse);
    });

    test('a folder with a whole manifest this build cannot read stays',
        () async {
      // A newer app may own it, so it is never deleted on a guess.
      final unknown = await leftover('newer-app',
          manifest: jsonEncode({'version': 999, 'id': 'newer-app'}));

      expect(await storeFor('firebase-user-a').listDrafts(), isEmpty);
      expect(unknown.existsSync(), isTrue);
    });

    test('is deleted when the same draft is opened', () async {
      final unfinished = await leftover('opened');

      expect(await storeFor('firebase-user-a').loadDraft('opened'), isNull);
      expect(unfinished.existsSync(), isFalse);
    });

    test('that fails while copying in leaves no partial clip behind',
        () async {
      final video = await fixture('source.mp4', [1, 2, 3, 4]);
      final cover = _FullDiskFile(await fixture('cover.png', [9, 9, 9]));
      final store = storeFor('firebase-user-a');

      await expectLater(
          store.saveDraft(request(id: 'disk-full', video: video, cover: cover)),
          throwsA(isA<FileSystemException>()));

      expect(Directory('${storeRoot().path}/disk-full.next').existsSync(),
          isFalse);
      expect(Directory('${storeRoot().path}/disk-full').existsSync(), isFalse);
      expect(video.existsSync(), isTrue, reason: 'a copied clip stays put');
    });

    test('that fails while copying in returns a moved clip to the caller',
        () async {
      final part = await fixture('rendered-part.mp4', [1, 2, 3, 4]);
      final cover = _FullDiskFile(await fixture('cover.png', [9, 9, 9]));

      await expectLater(
          storeFor('firebase-user-a').saveDraft(request(
              id: 'moved-part',
              video: part,
              cover: cover,
              moveVideoFile: true)),
          throwsA(isA<FileSystemException>()));

      expect(part.existsSync(), isTrue);
      expect(await part.readAsBytes(), [1, 2, 3, 4]);
      expect(Directory('${storeRoot().path}/moved-part.next').existsSync(),
          isFalse);
    });
  });

  test('rejects unsafe ids and missing or empty video files', () async {
    final video = await fixture('source.mp4', [1]);
    final empty = await fixture('empty.mp4', []);
    final store = storeFor('firebase-user-a');

    await expectLater(
      store.saveDraft(request(id: '../outside', video: video)),
      throwsA(isA<PublishDraftValidationException>()),
    );
    await expectLater(
      store.saveDraft(request(id: 'empty', video: empty)),
      throwsA(isA<PublishDraftValidationException>()),
    );
    await video.delete();
    await expectLater(
      store.saveDraft(request(id: 'missing', video: video)),
      throwsA(isA<PublishDraftValidationException>()),
    );
  });

  test('delete removes only the requested draft directory', () async {
    final video = await fixture('source.mp4', [1, 2, 3, 4]);
    final store = storeFor('firebase-user-a');
    await store.saveDraft(request(id: 'keep', video: video));
    await store.saveDraft(request(id: 'remove', video: video));

    await store.deleteDraft('remove');

    expect(await store.loadDraft('remove'), isNull);
    expect(await store.loadDraft('keep'), isNotNull);
  });

  test('partial raw-media deletion is reported as a failure', () async {
    final video = await fixture('source.mp4', [1, 2, 3, 4]);
    final ownerRoot = Directory('${root.path}/store/firebase-user-a');
    final store = storeFor('firebase-user-a');
    final saved = await store.saveDraft(request(video: video));
    final partiallyFailingStore = FilePublishDraftStore(
      rootDirectory: ownerRoot,
      ownerRootBoundary: Directory('${root.path}/store'),
      ownerUserId: 'firebase-user-a',
      deleteDraftDirectory: (directory) async {
        if (directory.path.endsWith('draft-1')) {
          final manifest = File('${directory.path}/manifest.json');
          if (await manifest.exists()) await manifest.delete();
          throw const FileSystemException('media file is locked');
        }
        if (await directory.exists()) await directory.delete(recursive: true);
      },
    );

    await expectLater(
      partiallyFailingStore.deleteDraft(saved.id),
      throwsA(isA<FileSystemException>()),
    );
    expect(await File(saved.videoPath).exists(), isTrue);
    expect(await ownerRoot.exists(), isTrue);

    await store.deleteDraft(saved.id);
    expect(await ownerRoot.exists(), isTrue);
    expect(await Directory('${ownerRoot.path}/draft-1').exists(), isFalse);
  });

  test('rejects malformed manifest values instead of escaping the draft folder',
      () async {
    final storeRoot = Directory('${root.path}/store/firebase-user-a');
    final draftDirectory = Directory('${storeRoot.path}/bad');
    await draftDirectory.create(recursive: true);
    await File('${draftDirectory.path}/manifest.json').writeAsString('''
      {
        "version": 1,
        "id": "bad",
        "ownerUserId": "firebase-user-a",
        "createdAt": "2026-08-11T01:00:00.000Z",
        "updatedAt": "2026-08-11T02:00:00.000Z",
        "videoName": "clip.mp4",
        "videoRelativePath": "../outside.mp4",
        "videoSizeBytes": 4,
        "caption": "bad",
        "aiGuidance": "",
        "watermarkEnabled": false,
        "platformApiValues": []
      }
    ''');

    final draft = await FilePublishDraftStore(
      rootDirectory: storeRoot,
      ownerRootBoundary: Directory('${root.path}/store'),
      ownerUserId: 'firebase-user-a',
    ).loadDraft('bad');
    expect(draft, isNull);
    expect(await draftDirectory.exists(), isTrue);
    expect(await File('${draftDirectory.path}/manifest.json').exists(), isTrue);
  });

  test('rejects a manifest owned by a different signed-in account', () async {
    final video = await fixture('source.mp4', [1, 2, 3, 4]);
    final ownerA = storeFor('firebase-user-a');
    await ownerA.saveDraft(request(video: video));

    final manifest = File(
      '${root.path}/store/firebase-user-a/draft-1/manifest.json',
    );
    final text = await manifest.readAsString();
    await manifest.writeAsString(
      text.replaceFirst('firebase-user-a', 'firebase-user-b'),
      flush: true,
    );

    expect(await ownerA.loadDraft('draft-1'), isNull);
  });

  test('serializes saves across separate store instances for the same owner',
      () async {
    final video = await fixture('source.mp4', [1, 2, 3, 4]);
    final ownerRoot = Directory('${root.path}/store/firebase-user-a');
    final firstAtPromotion = Completer<void>();
    final secondAtPromotion = Completer<void>();
    final releaseFirst = Completer<void>();
    final firstStore = FilePublishDraftStore(
      rootDirectory: ownerRoot,
      ownerRootBoundary: Directory('${root.path}/store'),
      ownerUserId: 'firebase-user-a',
      beforePromotion: () async {
        firstAtPromotion.complete();
        await releaseFirst.future;
      },
    );
    final secondStore = FilePublishDraftStore(
      rootDirectory: ownerRoot,
      ownerRootBoundary: Directory('${root.path}/store'),
      ownerUserId: 'firebase-user-a',
      beforePromotion: () async => secondAtPromotion.complete(),
    );

    final firstSave = firstStore.saveDraft(request(video: video));
    await firstAtPromotion.future;
    final secondSave = secondStore.saveDraft(
      PublishDraftSaveRequest(
        id: 'draft-1',
        createdAt: DateTime.utc(2026, 8, 11, 1),
        updatedAt: DateTime.utc(2026, 8, 11, 4),
        videoFile: video,
        videoName: 'seller-clip.mp4',
        videoSizeBytes: 4,
        caption: 'ค่าล่าสุด',
        aiGuidance: '',
        watermarkEnabled: false,
        platformApiValues: const {},
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(secondAtPromotion.isCompleted, isFalse);
    releaseFirst.complete();
    await Future.wait([firstSave, secondSave]);

    final restored = await firstStore.loadDraft('draft-1');
    expect(restored?.caption, 'ค่าล่าสุด');
  });

  test('deletes all drafts for only this owner directory', () async {
    final video = await fixture('source.mp4', [1, 2, 3, 4]);
    final ownerRoot = Directory('${root.path}/store/firebase-user-a');
    final otherOwnerFile = File(
      '${root.path}/store/firebase-user-b/keep.txt',
    );
    await otherOwnerFile.create(recursive: true);
    await otherOwnerFile.writeAsString('keep');
    final store = FilePublishDraftStore(
      rootDirectory: ownerRoot,
      ownerRootBoundary: Directory('${root.path}/store'),
      ownerUserId: 'firebase-user-a',
    );
    await store.saveDraft(request(id: 'first', video: video));
    await store.saveDraft(request(id: 'second', video: video));
    await File('${ownerRoot.path}/unknown.tmp').writeAsString('stale');
    await Directory('${ownerRoot.path}/not a draft').create();

    await store.deleteAllDrafts();

    expect(await ownerRoot.exists(), isFalse);
    expect(await store.listDrafts(), isEmpty);
    expect(await otherOwnerFile.exists(), isTrue);
  });

  test('delete-all waits for an active save and leaves the owner root empty',
      () async {
    final video = await fixture('source.mp4', [1, 2, 3, 4]);
    final ownerRoot = Directory('${root.path}/store/firebase-user-a');
    final otherOwnerFile = File(
      '${root.path}/store/firebase-user-b/keep.txt',
    );
    await otherOwnerFile.create(recursive: true);
    await otherOwnerFile.writeAsString('keep');
    final saveReachedPromotion = Completer<void>();
    final releaseSave = Completer<void>();
    final saveStore = FilePublishDraftStore(
      rootDirectory: ownerRoot,
      ownerRootBoundary: Directory('${root.path}/store'),
      ownerUserId: 'firebase-user-a',
      beforePromotion: () async {
        saveReachedPromotion.complete();
        await releaseSave.future;
      },
    );
    final deleteStore = FilePublishDraftStore(
      rootDirectory: ownerRoot,
      ownerRootBoundary: Directory('${root.path}/store'),
      ownerUserId: 'firebase-user-a',
    );

    final save = saveStore.saveDraft(request(video: video));
    await saveReachedPromotion.future;
    final deleteAll = deleteStore.deleteAllDrafts();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(await ownerRoot.exists(), isTrue);

    releaseSave.complete();
    await save;
    await deleteAll;

    expect(await ownerRoot.exists(), isFalse);
    expect(await deleteStore.listDrafts(), isEmpty);
    expect(await otherOwnerFile.exists(), isTrue);
  });

  test('delete-all rejects a root that is not a direct owner child', () async {
    final boundary = Directory('${root.path}/store');
    final unrelated = File('${boundary.path}/keep.txt');
    await unrelated.create(recursive: true);
    await unrelated.writeAsString('keep');
    final unsafeStore = FilePublishDraftStore(
      rootDirectory: boundary,
      ownerRootBoundary: boundary,
      ownerUserId: 'firebase-user-a',
    );

    await expectLater(
      unsafeStore.deleteAllDrafts(),
      throwsA(isA<PublishDraftValidationException>()),
    );

    expect(await unrelated.readAsString(), 'keep');
  });

  test('rejects draft media that was truncated after a completed save',
      () async {
    final video = await fixture('source.mp4', [1, 2, 3, 4]);
    final cover = await fixture('cover.jpg', [5, 6, 7]);
    final coverSource = await fixture('cover-source.png', [8, 9]);
    final store = storeFor('firebase-user-a');
    final saved = await store.saveDraft(
      request(video: video, cover: cover, coverSource: coverSource),
    );

    await File(saved.videoPath).writeAsBytes([1], flush: true);
    expect(await store.loadDraft(saved.id), isNull);

    await store.saveDraft(
      request(video: video, cover: cover, coverSource: coverSource),
    );
    final restored = await store.loadDraft(saved.id);
    expect(restored, isNotNull);
    await File(restored!.cover!.imagePath).writeAsBytes([5], flush: true);
    expect(await store.loadDraft(saved.id), isNull);

    await store.saveDraft(
      request(video: video, cover: cover, coverSource: coverSource),
    );
    final restoredAgain = await store.loadDraft(saved.id);
    expect(restoredAgain, isNotNull);
    await File(restoredAgain!.cover!.sourceImagePath!)
        .writeAsBytes([8], flush: true);
    expect(await store.loadDraft(saved.id), isNull);
  });

  test('a moved video lands in the draft without leaving a second copy',
      () async {
    final video = await fixture('rendered-part.mp4', [1, 2, 3, 4]);
    final store = storeFor('firebase-user-a');
    final saved =
        await store.saveDraft(request(video: video, moveVideoFile: true));
    expect(await video.exists(), isFalse);
    expect(await File(saved.videoPath).readAsBytes(), [1, 2, 3, 4]);
    expect(
        saved.mediaContentFingerprint,
        await publishMediaContentFingerprint(
            videoFile: File(saved.videoPath), watermarkEnabled: true));
    expect((await store.loadDraft(saved.id))!.videoSizeBytes, 4);
  });

  test('saving copies the caller video unless a move is requested', () async {
    final video = await fixture('picked.mp4', [1, 2, 3, 4]);
    final store = storeFor('firebase-user-a');
    final saved = await store.saveDraft(request(video: video));
    expect(await video.readAsBytes(), [1, 2, 3, 4]);
    expect(await File(saved.videoPath).readAsBytes(), [1, 2, 3, 4]);
  });

  // Android's clip picker deletes its cache copies from earlier runs when the
  // app starts (PickedClipCache.kt). That is safe only while a saved draft
  // keeps its own video and never points back at the picked copy.
  test('a draft outlives the removal of the picked copy it was saved from',
      () async {
    final pickedFolder = await Directory(
      '${root.path}/cache/picked_clips/0f4c2b1e-7d3a-4f8e-9c11-2a6b5d7e8f90',
    ).create(recursive: true);
    final picked = File('${pickedFolder.path}/My Holiday.mp4');
    await picked.writeAsBytes([1, 2, 3, 4], flush: true);
    final store = storeFor('firebase-user-a');

    final saved = await store.saveDraft(request(video: picked));
    await Directory('${root.path}/cache/picked_clips').delete(recursive: true);
    final restored = await store.loadDraft(saved.id);

    expect(restored, isNotNull);
    expect(restored!.videoPath.replaceAll('\\', '/'),
        isNot(contains('picked_clips')));
    expect(await File(restored.videoPath).readAsBytes(), [1, 2, 3, 4]);
    expect(await store.listDrafts(), hasLength(1));
  });

  group('clip group membership update', () {
    String draftPath(String name) =>
        '${root.path}/store/firebase-user-a/draft-1$name';

    test('tags a draft in place without copying or re-hashing its media',
        () async {
      final video = await fixture('source.mp4', [1, 2, 3, 4]);
      final cover = await fixture('cover.jpg', [5, 6, 7]);
      var promotions = 0;
      final store = storeFor('firebase-user-a',
          beforePromotion: () async => promotions++);
      final fingerprint = await publishMediaContentFingerprint(
          videoFile: video, watermarkEnabled: true, coverImageFile: cover);
      await store.saveDraft(request(
          video: video,
          cover: cover,
          uploadedMedia: PublishDraftUploadedMedia(
              mediaContentFingerprint: fingerprint,
              videoS3Key: 'uploads/firebase-user-a/video.mp4',
              coverImageS3Key: 'uploads/firebase-user-a/cover.jpg')));
      final before = (await store.loadDraft('draft-1'))!;
      expect(before.uploadedMedia, isNotNull);
      expect(promotions, 1);

      final tagged = await store.updateClipGroupMembership('draft-1',
          clipGroupId: 'group_1',
          isClipGroupSource: true,
          updatedAt: DateTime.utc(2026, 8, 11, 3));

      // No staged draft directory was built, so nothing was copied or hashed.
      expect(promotions, 1);
      expect(Directory(draftPath('.next')).existsSync(), isFalse);
      expect(Directory(draftPath('.backup')).existsSync(), isFalse);
      expect(File(draftPath('/manifest.json.update')).existsSync(), isFalse);
      expect(tagged, isNotNull);
      expect(tagged!.clipGroupId, 'group_1');
      expect(tagged.isClipGroupSource, isTrue);
      expect(tagged.updatedAt, DateTime.utc(2026, 8, 11, 3));
      expect(tagged.createdAt, before.createdAt);
      expect(tagged.videoPath, before.videoPath);
      expect(tagged.videoSizeBytes, before.videoSizeBytes);
      expect(tagged.mediaContentFingerprint, before.mediaContentFingerprint);
      expect(tagged.submissionRequestId, before.submissionRequestId);
      expect(
          tagged.uploadedMedia!.videoS3Key, before.uploadedMedia!.videoS3Key);
      expect(tagged.cover!.imagePath, before.cover!.imagePath);
      expect(tagged.caption, before.caption);
      expect(tagged.scheduledAt, before.scheduledAt);
      expect(tagged.platformSettings, before.platformSettings);
      final reloaded = (await store.loadDraft('draft-1'))!;
      expect(reloaded.clipGroupId, 'group_1');
      expect(reloaded.isClipGroupSource, isTrue);

      final cleared = await store.updateClipGroupMembership('draft-1',
          clipGroupId: null,
          isClipGroupSource: false,
          updatedAt: DateTime.utc(2026, 8, 11, 4));
      expect(promotions, 1);
      expect(cleared!.clipGroupId, isNull);
      expect(cleared.isClipGroupSource, isFalse);
      final manifest =
          jsonDecode(File(draftPath('/manifest.json')).readAsStringSync())
              as Map;
      expect(manifest.containsKey('clipGroupId'), isFalse);
      expect(manifest.containsKey('isClipGroupSource'), isFalse);
    });

    test('leaves missing and legacy drafts to a full save', () async {
      final video = await fixture('source.mp4', [1, 2, 3, 4]);
      final store = storeFor('firebase-user-a');
      Future<PublishDraft?> tag() => store.updateClipGroupMembership('draft-1',
          clipGroupId: 'group_1',
          isClipGroupSource: true,
          updatedAt: DateTime.utc(2026, 8, 11, 3));

      expect(await tag(), isNull);

      await store.saveDraft(request(video: video));
      final manifestFile = File(draftPath('/manifest.json'));
      final legacy = jsonEncode(Map<String, Object?>.from(
          jsonDecode(await manifestFile.readAsString()) as Map)
        ..['version'] = legacyPublishDraftManifestVersion);
      await manifestFile.writeAsString(legacy, flush: true);

      expect(await tag(), isNull);
      expect(await manifestFile.readAsString(), legacy);
    });

    test('rejects an invalid clip group id without touching the draft',
        () async {
      final video = await fixture('source.mp4', [1, 2, 3, 4]);
      final store = storeFor('firebase-user-a');
      await store.saveDraft(request(video: video));
      final manifest = await File(draftPath('/manifest.json')).readAsString();

      await expectLater(
          store.updateClipGroupMembership('draft-1',
              clipGroupId: '../escape',
              isClipGroupSource: true,
              updatedAt: DateTime.utc(2026, 8, 11, 3)),
          throwsA(isA<PublishDraftValidationException>()));
      expect(await File(draftPath('/manifest.json')).readAsString(), manifest);
    });
  });

  group('per-channel schedule plan', () {
    String draftPath(String name) =>
        '${root.path}/store/firebase-user-a/draft-1$name';
    File manifestFile() => File(draftPath('/manifest.json'));
    Future<Map<String, Object?>> readManifest() async =>
        Map<String, Object?>.from(
            jsonDecode(await manifestFile().readAsString()) as Map);

    final plan = PlatformSchedulePlan(
      times: {
        SocialPlatform.tiktok: null,
        SocialPlatform.youtubeShorts: DateTime.utc(2026, 11, 15, 5),
        SocialPlatform.facebookReels: DateTime(2026, 11, 16, 18, 30),
      },
      acceptedPostIds: const {SocialPlatform.tiktok: 'post_tiktok'},
      submissionStarted: true,
    );
    const channels = {'TIKTOK', 'YOUTUBE_SHORTS', 'FACEBOOK_REELS'};

    test('save and reload keep times, accepted channels and the started flag',
        () async {
      final video = await fixture('source.mp4', [1, 2, 3, 4]);
      final store = storeFor('firebase-user-a');

      final saved = await store.saveDraft(request(
          video: video,
          platformApiValues: channels,
          platformSchedulePlan: plan));
      final reloaded = (await store.loadDraft('draft-1'))!;

      expect(saved.platformSchedulePlan, plan);
      expect(reloaded.platformSchedulePlan, plan);
      expect(reloaded.platformSchedulePlan!.timeFor(SocialPlatform.facebookReels),
          DateTime(2026, 11, 16, 18, 30).toUtc());
      expect(reloaded.platformSchedulePlan!.acceptedPostIds,
          {SocialPlatform.tiktok: 'post_tiktok'});
      expect(reloaded.platformSchedulePlan!.submissionStarted, isTrue);
      expect((await readManifest())['platformSchedulePlan'], plan.toJson());
      expect((await store.listDrafts()).single.platformSchedulePlan, plan);
    });

    test('a draft without a plan writes no plan key and reads back null',
        () async {
      final video = await fixture('source.mp4', [1, 2, 3, 4]);
      final store = storeFor('firebase-user-a');

      final saved = await store.saveDraft(request(video: video));

      expect(saved.platformSchedulePlan, isNull);
      expect((await readManifest()).containsKey('platformSchedulePlan'),
          isFalse);
      expect((await store.loadDraft('draft-1'))!.platformSchedulePlan, isNull);
    });

    test('an older manifest without the plan key still loads', () async {
      final video = await fixture('source.mp4', [1, 2, 3, 4]);
      final store = storeFor('firebase-user-a');
      await store.saveDraft(
          request(video: video, platformSchedulePlan: plan));
      final manifest = await readManifest()..remove('platformSchedulePlan');
      await manifestFile().writeAsString(jsonEncode(manifest), flush: true);

      final loaded = await store.loadDraft('draft-1');

      expect(loaded, isNotNull);
      expect(loaded!.version, publishDraftManifestVersion);
      expect(loaded.platformSchedulePlan, isNull);
      expect(loaded.caption, 'แคปชั่นร่าง');
    });

    test('a malformed plan value never hides the draft', () async {
      final video = await fixture('source.mp4', [1, 2, 3, 4]);
      final store = storeFor('firebase-user-a');
      await store.saveDraft(
          request(video: video, platformSchedulePlan: plan));
      final manifest = await readManifest();

      for (final malformed in <Object?>[
        'garbage',
        42,
        true,
        const ['TIKTOK'],
        null,
      ]) {
        manifest['platformSchedulePlan'] = malformed;
        await manifestFile().writeAsString(jsonEncode(manifest), flush: true);
        final loaded = await store.loadDraft('draft-1');
        expect(loaded, isNotNull, reason: '$malformed');
        expect(loaded!.platformSchedulePlan, isNull, reason: '$malformed');
        expect(loaded.caption, 'แคปชั่นร่าง');
      }

      // Damaged entries inside an otherwise valid plan are skipped one by one.
      manifest['platformSchedulePlan'] = {
        'times': {
          'TIKTOK': 'not a time',
          'YOUTUBE_SHORTS': '2026-11-15T05:00:00.000Z',
          'MYSPACE': null,
        },
        'accepted': {'TIKTOK': 9},
        'started': 'true',
      };
      await manifestFile().writeAsString(jsonEncode(manifest), flush: true);
      expect((await store.loadDraft('draft-1'))!.platformSchedulePlan,
          PlatformSchedulePlan(
              times: {SocialPlatform.youtubeShorts: DateTime.utc(2026, 11, 15, 5)}));
    });

    test('re-saving the same draft replaces or clears the plan', () async {
      final video = await fixture('source.mp4', [1, 2, 3, 4]);
      final store = storeFor('firebase-user-a');
      final first = await store.saveDraft(request(
          video: video, platformApiValues: channels, platformSchedulePlan: plan));
      final changed = plan
          .withTime(SocialPlatform.youtubeShorts, null)
          .withAccepted(SocialPlatform.facebookReels, 'post_facebook');

      final second = await store.saveDraft(request(
          video: File(first.videoPath),
          updatedAt: DateTime.utc(2026, 8, 11, 3),
          platformApiValues: channels,
          platformSchedulePlan: changed));

      expect(second.platformSchedulePlan, changed);
      expect((await store.loadDraft('draft-1'))!.platformSchedulePlan, changed);
      expect(second.submissionRequestId, first.submissionRequestId);

      final cleared = await store.saveDraft(request(
          video: File(second.videoPath),
          updatedAt: DateTime.utc(2026, 8, 11, 4),
          platformApiValues: channels));
      expect(cleared.platformSchedulePlan, isNull);
      expect((await readManifest()).containsKey('platformSchedulePlan'),
          isFalse);
    });

    test('a clip group membership update keeps the plan', () async {
      final video = await fixture('source.mp4', [1, 2, 3, 4]);
      final store = storeFor('firebase-user-a');
      await store.saveDraft(request(
          video: video, platformApiValues: channels, platformSchedulePlan: plan));

      final tagged = await store.updateClipGroupMembership('draft-1',
          clipGroupId: 'group_1',
          isClipGroupSource: true,
          updatedAt: DateTime.utc(2026, 8, 11, 3));
      expect(tagged!.platformSchedulePlan, plan);

      final cleared = await store.updateClipGroupMembership('draft-1',
          clipGroupId: null,
          isClipGroupSource: false,
          updatedAt: DateTime.utc(2026, 8, 11, 4));
      expect(cleared!.platformSchedulePlan, plan);
      expect((await store.loadDraft('draft-1'))!.platformSchedulePlan, plan);
    });

    test('recovery from an interrupted save keeps the plan', () async {
      final video = await fixture('source.mp4', [1, 2, 3, 4]);
      final storeRoot = Directory('${root.path}/store/firebase-user-a');
      final failingStore = FilePublishDraftStore(
        rootDirectory: storeRoot,
        ownerRootBoundary: Directory('${root.path}/store'),
        ownerUserId: 'firebase-user-a',
        beforePromotion: () async => throw StateError('before rotate'),
      );

      // A first save that dies before promotion leaves only draft-1.next.
      await expectLater(
        failingStore.saveDraft(
            request(video: video, platformSchedulePlan: plan)),
        throwsA(isA<StateError>()),
      );
      expect(Directory(draftPath('.next')).existsSync(), isTrue);

      final store = storeFor('firebase-user-a');
      expect((await store.loadDraft('draft-1'))!.platformSchedulePlan, plan);

      // A promotion that died after rotating the target leaves draft-1.backup.
      await Directory(draftPath('')).rename(draftPath('.backup'));
      expect((await store.loadDraft('draft-1'))!.platformSchedulePlan, plan);
      expect(Directory(draftPath('.backup')).existsSync(), isFalse);
    });

    test('the in-memory test store carries the plan to the saved draft',
        () async {
      final video = await fixture('source.mp4', [1, 2, 3, 4]);
      final store = TestPublishDraftStore();

      final saved =
          await store.saveDraft(request(video: video, platformSchedulePlan: plan));

      expect(saved.platformSchedulePlan, plan);
      expect((await store.loadDraft('draft-1'))!.platformSchedulePlan, plan);
      expect((await store.saveDraft(request(video: video))).platformSchedulePlan,
          isNull);
    });

    test('an in-place plan update never copies or re-hashes the video',
        () async {
      final video = await fixture('source.mp4', [1, 2, 3, 4]);
      final cover = await fixture('cover.jpg', [5, 6, 7]);
      var promotions = 0;
      final store = storeFor('firebase-user-a',
          beforePromotion: () async => promotions++);
      final fingerprint = await publishMediaContentFingerprint(
          videoFile: video, watermarkEnabled: true, coverImageFile: cover);
      final started = PlatformSchedulePlan(
          times: plan.times, submissionStarted: true);
      await store.saveDraft(request(
          video: video,
          cover: cover,
          platformApiValues: channels,
          platformSchedulePlan: started,
          uploadedMedia: PublishDraftUploadedMedia(
              mediaContentFingerprint: fingerprint,
              videoS3Key: 'uploads/firebase-user-a/video.mp4',
              coverImageS3Key: 'uploads/firebase-user-a/cover.jpg')));
      final before = (await store.loadDraft('draft-1'))!;
      final storedVideo = File(before.videoPath);
      final videoStat = storedVideo.statSync();
      final manifestBefore = await readManifest();
      expect(promotions, 1);

      final changed = started.withAccepted(SocialPlatform.tiktok, 'post_tiktok');
      final updated = await store.updatePlatformSchedulePlan('draft-1',
          plan: changed, updatedAt: DateTime.utc(2026, 8, 11, 3));

      // No staged draft directory was built, so nothing was copied or hashed.
      expect(promotions, 1);
      expect(Directory(draftPath('.next')).existsSync(), isFalse);
      expect(Directory(draftPath('.backup')).existsSync(), isFalse);
      expect(File(draftPath('/manifest.json.update')).existsSync(), isFalse);
      final videoAfter = storedVideo.statSync();
      expect(videoAfter.size, videoStat.size);
      expect(videoAfter.modified, videoStat.modified);
      expect(updated!.videoPath, before.videoPath);
      expect(updated.platformSchedulePlan, changed);
      expect(updated.updatedAt, DateTime.utc(2026, 8, 11, 3));
      expect(updated.createdAt, before.createdAt);
      expect(updated.submissionRequestId, before.submissionRequestId);
      expect(updated.mediaContentFingerprint, before.mediaContentFingerprint);
      expect(updated.uploadedMedia!.videoS3Key, before.uploadedMedia!.videoS3Key);
      expect(updated.uploadedMedia!.coverImageS3Key,
          before.uploadedMedia!.coverImageS3Key);
      expect(updated.cover!.imagePath, before.cover!.imagePath);
      expect(updated.scheduledAt, before.scheduledAt);
      expect(updated.platformSettings, before.platformSettings);

      // Every other manifest key is exactly as it was.
      final manifestAfter = await readManifest();
      expect(manifestAfter['platformSchedulePlan'], changed.toJson());
      expect(manifestAfter['updatedAt'], '2026-08-11T03:00:00.000Z');
      expect(
          jsonEncode(Map.of(manifestAfter)
            ..remove('platformSchedulePlan')
            ..remove('updatedAt')),
          jsonEncode(Map.of(manifestBefore)
            ..remove('platformSchedulePlan')
            ..remove('updatedAt')));
      expect((await storeFor('firebase-user-a').loadDraft('draft-1'))!
          .platformSchedulePlan, changed);
      expect((await store.listDrafts()).single.platformSchedulePlan, changed);
    });

    test('an in-place plan update leaves missing and legacy drafts alone',
        () async {
      final video = await fixture('source.mp4', [1, 2, 3, 4]);
      final store = storeFor('firebase-user-a');
      Future<PublishDraft?> update({DateTime? at}) =>
          store.updatePlatformSchedulePlan('draft-1',
              plan: plan, updatedAt: at ?? DateTime.utc(2026, 8, 11, 3));

      expect(await update(), isNull);

      await store.saveDraft(request(video: video));
      final current = await manifestFile().readAsString();
      // Earlier than the draft itself: a full save decides, not this update.
      expect(await update(at: DateTime.utc(2026, 8, 10)), isNull);
      expect(await manifestFile().readAsString(), current);

      final legacy = jsonEncode(Map<String, Object?>.from(
          jsonDecode(current) as Map)
        ..['version'] = legacyPublishDraftManifestVersion);
      await manifestFile().writeAsString(legacy, flush: true);
      expect(await update(), isNull);
      expect(await manifestFile().readAsString(), legacy);
    });

    test('the in-memory test store updates only the plan in place', () async {
      final video = await fixture('source.mp4', [1, 2, 3, 4]);
      final store = TestPublishDraftStore();
      expect(
          await store.updatePlatformSchedulePlan('draft-1',
              plan: plan, updatedAt: DateTime.utc(2026, 8, 11, 3)),
          isNull);
      final saved = await store.saveDraft(request(video: video));
      final updated = await store.updatePlatformSchedulePlan('draft-1',
          plan: plan, updatedAt: DateTime.utc(2026, 8, 11, 3));
      expect(updated!.platformSchedulePlan, plan);
      expect(updated.updatedAt, DateTime.utc(2026, 8, 11, 3));
      expect(updated.submissionRequestId, saved.submissionRequestId);
      expect(updated.mediaContentFingerprint, saved.mediaContentFingerprint);
      expect(store.savedRequests, hasLength(1));
      expect(store.planUpdates, [plan]);
    });

    test('a failed update keeps the last saved plan', () async {
      final video = await fixture('source.mp4', [1, 2, 3, 4]);
      await storeFor('firebase-user-a')
          .saveDraft(request(video: video, platformSchedulePlan: plan));
      final failingStore = storeFor('firebase-user-a',
          beforePromotion: () async => throw StateError('disk interrupted'));

      await expectLater(
        failingStore.saveDraft(request(
            video: video,
            updatedAt: DateTime.utc(2026, 8, 11, 3),
            platformSchedulePlan: plan.withAccepted(
                SocialPlatform.youtubeShorts, 'post_youtube'))),
        throwsA(isA<StateError>()),
      );

      expect(
          (await storeFor('firebase-user-a').loadDraft('draft-1'))!
              .platformSchedulePlan,
          plan);
    });
  });
}

/// A cover image whose copy fails like a phone that ran out of space, after
/// the clip itself was already copied into the draft's `.next` folder.
class _FullDiskFile implements File {
  _FullDiskFile(this._file);

  final File _file;

  @override
  String get path => _file.path;

  @override
  Future<bool> exists() => _file.exists();

  @override
  Future<int> length() => _file.length();

  @override
  Future<File> copy(String newPath) async {
    await File(newPath).writeAsBytes(const [9]);
    throw FileSystemException('No space left on device', newPath);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
