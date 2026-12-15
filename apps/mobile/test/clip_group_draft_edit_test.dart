import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft_edit.dart';
import 'package:postdee_mobile/features/uploader/cover_image_processor.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';

PublishDraft _draft(
        {bool uploaded = false, PublishDraftCover? cover, DateTime? scheduledAt}) =>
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
      scheduledAt: scheduledAt,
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

  // 2026-12-15: a part whose upload was kept but whose time passed was stuck
  // for good. Once the server said it has no post for the part's request,
  // only a new future time may replace the passed one.
  group('a kept upload whose posting time passed', () {
    final now = DateTime.utc(2026, 12, 15, 10);
    final passed = now.subtract(const Duration(hours: 1));
    final future = now.add(const Duration(days: 1));
    PublishDraft stuck() => _draft(uploaded: true, scheduledAt: passed);

    test('still refuses a new time unless the caller allows a re-time', () {
      expect(
          () => clipGroupMemberSaveRequest(stuck(),
              replaceSchedule: true, scheduledAt: future, now: now),
          throwsA(isA<PublishDraftValidationException>()));
    });

    test('takes a new future time and keeps its upload and request', () {
      final draft = stuck();
      final request = clipGroupMemberSaveRequest(draft,
          replaceSchedule: true,
          scheduledAt: future,
          allowRetimeAfterUpload: true,
          now: now);
      expect(request.scheduledAt, future);
      expect(request.uploadedMedia, same(draft.uploadedMedia));
      // The store builds the request id from the draft id, so the same id
      // keeps the same request.
      expect(request.id, draft.id);
      expect(request.clipGroupId, draft.clipGroupId);
      expect(request.caption, draft.caption);
      expect(request.platformApiValues, draft.platformApiValues);
      expect(request.videoFile.path, draft.videoPath);
      expect(draft.scheduledAt, passed);
    });

    test('still refuses every other change when a re-time is allowed', () {
      const settings = PlatformPublishSettings(
          usePlatformCaptions: true,
          platformCaptions: {SocialPlatform.youtubeShorts: 'other'});
      final refused = <String, PublishDraftSaveRequest Function()>{
        'caption': () => clipGroupMemberSaveRequest(stuck(),
            caption: 'changed',
            replaceSchedule: true,
            scheduledAt: future,
            allowRetimeAfterUpload: true,
            now: now),
        'cover': () => clipGroupMemberSaveRequest(stuck(),
            coverResult: newCover,
            replaceSchedule: true,
            scheduledAt: future,
            allowRetimeAfterUpload: true,
            now: now),
        'platforms': () => clipGroupMemberSaveRequest(stuck(),
            platformApiValues: {'TIKTOK'},
            replaceSchedule: true,
            scheduledAt: future,
            allowRetimeAfterUpload: true,
            now: now),
        'platform settings': () => clipGroupMemberSaveRequest(stuck(),
            platformSettings: settings,
            replaceSchedule: true,
            scheduledAt: future,
            allowRetimeAfterUpload: true,
            now: now),
        'removing the time': () => clipGroupMemberSaveRequest(stuck(),
            replaceSchedule: true,
            scheduledAt: null,
            allowRetimeAfterUpload: true,
            now: now),
        'a new time in the past': () => clipGroupMemberSaveRequest(stuck(),
            replaceSchedule: true,
            scheduledAt: now.subtract(const Duration(minutes: 1)),
            allowRetimeAfterUpload: true,
            now: now),
        'a new time of right now': () => clipGroupMemberSaveRequest(stuck(),
            replaceSchedule: true,
            scheduledAt: now,
            allowRetimeAfterUpload: true,
            now: now),
        'an old time that has not passed': () => clipGroupMemberSaveRequest(
            _draft(uploaded: true, scheduledAt: now.add(const Duration(hours: 1))),
            replaceSchedule: true,
            scheduledAt: future,
            allowRetimeAfterUpload: true,
            now: now),
        'a kept upload without an old time': () => clipGroupMemberSaveRequest(
            _draft(uploaded: true),
            replaceSchedule: true,
            scheduledAt: future,
            allowRetimeAfterUpload: true,
            now: now),
      };
      for (final entry in refused.entries) {
        expect(entry.value, throwsA(isA<PublishDraftValidationException>()),
            reason: entry.key);
      }
    });
  });
}
