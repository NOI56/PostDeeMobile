import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft_edit.dart';
import 'package:postdee_mobile/features/uploader/cover_image_processor.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';

PublishDraft _draft(
        {bool uploaded = false,
        PublishDraftCover? cover,
        PlatformPublishSettings settings = const PlatformPublishSettings()}) =>
    PublishDraft(
      version: publishDraftManifestVersion,
      id: 'part',
      ownerUserId: 'owner',
      submissionRequestId: 'same-request',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
      videoPath: '/part.mp4',
      videoName: 'part.mp4',
      videoSizeBytes: 12,
      caption: 'original',
      aiGuidance: 'style',
      watermarkEnabled: false,
      platformApiValues: {'YOUTUBE_SHORTS'},
      clipGroupId: 'group',
      cover: cover,
      platformSettings: settings,
      uploadedMedia: uploaded
          ? const PublishDraftUploadedMedia(
              mediaContentFingerprint: 'fingerprint',
              videoS3Key: 'uploaded/video',
            )
          : null,
    );

void main() {
  const oldCover = PublishDraftCover(
      imagePath: '/saved-cover.jpg',
      sizeBytes: 8,
      design: CoverDesign(coverFrameTimeMs: 100),
      durationMs: 10000,
      sourceKind: CoverSourceKind.galleryImage,
      sourceImagePath: '/saved-source.jpg',
      sourceImageName: 'saved-source.jpg');
  const newCover = CoverEditorResult(
      localImagePath: '/edited-cover.jpg',
      sizeBytes: 12,
      design: CoverDesign(coverFrameTimeMs: 400),
      sourceKind: CoverSourceKind.videoFrame);

  test('member cover edits replace all cover fields without changing intent',
      () {
    final draft = _draft(cover: oldCover);
    final request = clipGroupMemberSaveRequest(draft,
        coverResult: newCover, now: DateTime.utc(2026, 2));
    expect(request.coverImageFile!.path, newCover.localImagePath);
    expect(request.coverDesign, same(newCover.design));
    expect(request.coverDurationMs, isNull);
    expect(request.coverSourceKind, CoverSourceKind.videoFrame);
    expect(request.coverSourceImageFile, isNull);
    expect(request.coverSourceImageName, isNull);
    expect(request.videoFile.path, draft.videoPath);
    expect(request.id, draft.id);
    expect(request.clipGroupId, draft.clipGroupId);
    expect(request.caption, draft.caption);
    expect(request.platformApiValues, draft.platformApiValues);
    expect(draft.cover, same(oldCover));
  });

  test('omitting a cover edit preserves every saved cover field', () {
    final request = clipGroupMemberSaveRequest(_draft(cover: oldCover),
        now: DateTime.utc(2026, 2));
    expect(request.coverImageFile!.path, oldCover.imagePath);
    expect(request.coverDesign, same(oldCover.design));
    expect(request.coverDurationMs, oldCover.durationMs);
    expect(request.coverSourceKind, oldCover.sourceKind);
    expect(request.coverSourceImageFile!.path, oldCover.sourceImagePath);
    expect(request.coverSourceImageName, oldCover.sourceImageName);
  });

  test('an ambiguous upload cannot replace its cover', () {
    expect(
        () => clipGroupMemberSaveRequest(
            _draft(uploaded: true, cover: oldCover),
            coverResult: newCover,
            now: DateTime.utc(2026, 2)),
        throwsA(isA<PublishDraftValidationException>()));
  });

  test('effective target edits retain the original and refuse uploaded changes',
      () {
    final draft = _draft();
    final request = clipGroupMemberSaveRequest(draft,
        platformApiValues: {'YOUTUBE_SHORTS', 'TIKTOK'},
        now: DateTime.utc(2026, 2));
    expect(request.platformApiValues, {'YOUTUBE_SHORTS', 'TIKTOK'});
    expect(draft.platformApiValues, {'YOUTUBE_SHORTS'});
    expect(request.id, draft.id);
    expect(
        () => clipGroupMemberSaveRequest(_draft(uploaded: true),
            platformApiValues: {'TIKTOK'}, now: DateTime.utc(2026, 2)),
        throwsA(isA<PublishDraftValidationException>()));
    expect(
        clipGroupMemberSaveRequest(_draft(uploaded: true),
                platformApiValues: {'YOUTUBE_SHORTS'},
                now: DateTime.utc(2026, 2))
            .uploadedMedia,
        isNotNull);
  });

  test('member platform captions retain target set and refuse uploaded edits',
      () {
    const settings = PlatformPublishSettings(
        usePlatformCaptions: true,
        platformCaptions: {SocialPlatform.youtubeShorts: ''});
    final request = clipGroupMemberSaveRequest(_draft(),
        platformSettings: settings, now: DateTime.utc(2026, 2));
    expect(request.platformSettings, same(settings));
    expect(request.platformApiValues, {'YOUTUBE_SHORTS'});
    expect(request.caption, 'original');
    expect(
        () => clipGroupMemberSaveRequest(_draft(uploaded: true),
            platformSettings: settings, now: DateTime.utc(2026, 2)),
        throwsA(isA<PublishDraftValidationException>()));
  });
  test('an edited clip replaces the part video and what belonged to the old one',
      () {
    // The scissors on "คลิปที่แบ่งไว้" (owner request 2026-12-11).
    const settings = PlatformPublishSettings(
        usePlatformCaptions: true,
        platformCaptions: {SocialPlatform.youtubeShorts: 'part caption'},
        tiktokMusicUsageConfirmed: true,
        tiktokBrandedContentPolicyConfirmed: true,
        tiktokCreatorInfoRevision: 'revision',
        tiktokVideoDurationSeconds: 120);
    final draft = _draft(cover: oldCover, settings: settings);
    final request = clipGroupMemberVideoSaveRequest(draft,
        videoFile: File('/edited.mp4'),
        videoName: 'edited.mp4',
        videoSizeBytes: 34,
        videoWidth: 720,
        videoHeight: 1280,
        now: DateTime.utc(2026, 2));
    expect(request.id, draft.id);
    expect(request.createdAt, draft.createdAt);
    expect(request.updatedAt, DateTime.utc(2026, 2));
    expect(request.videoFile.path, '/edited.mp4');
    expect(request.videoName, 'edited.mp4');
    expect(request.videoSizeBytes, 34);
    expect(request.videoWidth, 720);
    expect(request.videoHeight, 1280);
    // The editor's file is disposable, so the store may move it in.
    expect(request.moveVideoFile, isTrue);
    // The caption, channels and set stay.
    expect(request.caption, draft.caption);
    expect(request.aiGuidance, draft.aiGuidance);
    expect(request.platformApiValues, draft.platformApiValues);
    expect(request.clipGroupId, draft.clipGroupId);
    expect(request.platformSettings.platformCaptions,
        {SocialPlatform.youtubeShorts: 'part caption'});
    // A frame of the old file and TikTok's checks of it do not carry over.
    expect(request.coverImageFile, isNull);
    expect(request.coverDesign, isNull);
    expect(request.platformSettings.tiktokMusicUsageConfirmed, isFalse);
    expect(request.platformSettings.tiktokBrandedContentPolicyConfirmed,
        isFalse);
    expect(request.platformSettings.tiktokCreatorInfoRevision, isNull);
    expect(request.platformSettings.tiktokVideoDurationSeconds, isNull);
    expect(request.uploadedMedia, isNull);
  });

  test('a part that may have been sent keeps its clip', () {
    expect(
        () => clipGroupMemberVideoSaveRequest(_draft(uploaded: true),
            videoFile: File('/edited.mp4'),
            videoName: 'edited.mp4',
            videoSizeBytes: 34,
            videoWidth: null,
            videoHeight: null,
            now: DateTime.utc(2026, 2)),
        throwsA(isA<PublishDraftValidationException>()));
  });

  test('an ambiguous upload cannot be rewritten by a group caption edit', () {
    expect(
      () => clipGroupMemberSaveRequest(_draft(uploaded: true),
          caption: 'changed', now: DateTime.utc(2026, 2)),
      throwsA(isA<PublishDraftValidationException>()),
    );
  });

  test('an ambiguous upload cannot be assigned a different schedule', () {
    expect(
      () => clipGroupMemberSaveRequest(_draft(uploaded: true),
          replaceSchedule: true,
          scheduledAt: DateTime.utc(2026, 2),
          now: DateTime.utc(2026, 2)),
      throwsA(isA<PublishDraftValidationException>()),
    );
  });

  test('saving the unchanged intent retains its identity and upload receipt',
      () {
    final draft = _draft(uploaded: true);
    final request =
        clipGroupMemberSaveRequest(draft, now: DateTime.utc(2026, 2));
    expect(request.id, draft.id);
    expect(request.clipGroupId, 'group');
    expect(request.uploadedMedia, same(draft.uploadedMedia));
    expect(request.videoFile, isA<File>());
  });

  test('setting one member schedule leaves the original immutable', () {
    final draft = _draft();
    final request = clipGroupMemberSaveRequest(draft,
        replaceSchedule: true,
        scheduledAt: DateTime.utc(2026, 2),
        now: DateTime.utc(2026, 2));
    expect(request.scheduledAt, DateTime.utc(2026, 2));
    expect(draft.scheduledAt, isNull);
    expect(request.caption, 'original');
  });
}
