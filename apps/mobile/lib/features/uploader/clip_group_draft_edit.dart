import 'dart:io';
import 'dart:convert';

import 'cover_image_processor.dart';
import 'publish_draft.dart';
import 'platform_publish_settings.dart';

/// Retains managed media, covers and the submission identity when editing one
/// member. An unresolved upload always keeps the exact original request intent.
PublishDraftSaveRequest clipGroupMemberSaveRequest(
  PublishDraft draft, {
  required DateTime now,
  String? caption,
  bool? captionNeedsReview,
  DateTime? scheduledAt,
  bool replaceSchedule = false,
  PlatformPublishSettings? platformSettings,
  Set<String>? platformApiValues,
  CoverEditorResult? coverResult,
}) {
  final nextCaption = caption ?? draft.caption;
  final nextSchedule = replaceSchedule ? scheduledAt : draft.scheduledAt;
  final nextPlatforms = platformApiValues ?? draft.platformApiValues;
  final samePlatforms =
      nextPlatforms.length == draft.platformApiValues.length &&
          nextPlatforms.containsAll(draft.platformApiValues);
  final sameSchedule = draft.scheduledAt == null
      ? nextSchedule == null
      : nextSchedule != null &&
          draft.scheduledAt!.isAtSameMomentAs(nextSchedule);
  if (draft.uploadedMedia != null &&
      (nextCaption != draft.caption ||
          coverResult != null ||
          !samePlatforms ||
          !sameSchedule ||
          (platformSettings != null &&
              jsonEncode(platformSettings.toDraftJson()) !=
                  jsonEncode(draft.platformSettings.toDraftJson())))) {
    throw const PublishDraftValidationException(
        'ร่างนี้เคยเริ่มส่งแล้ว ดูผลในรายการโพสต์ก่อนแก้ไข');
  }
  final cover = coverResult ?? draft.cover?.toEditorResult();
  final updatedAt = now.toUtc();
  return PublishDraftSaveRequest(
    id: draft.id,
    createdAt: draft.createdAt,
    updatedAt:
        updatedAt.isBefore(draft.createdAt) ? draft.createdAt : updatedAt,
    videoFile: File(draft.videoPath),
    videoName: draft.videoName,
    videoSizeBytes: draft.videoSizeBytes,
    videoWidth: draft.videoWidth,
    videoHeight: draft.videoHeight,
    caption: nextCaption,
    captionNeedsReview: captionNeedsReview ?? draft.captionNeedsReview,
    captionLanguage: draft.captionLanguage,
    aiGuidance: draft.aiGuidance,
    watermarkEnabled: draft.watermarkEnabled,
    platformApiValues: nextPlatforms,
    platformSettings: platformSettings ?? draft.platformSettings,
    scheduledAt: nextSchedule,
    coverImageFile: cover?.imageFile,
    coverDesign: cover?.design,
    coverDurationMs: cover?.durationMs,
    coverSourceKind: cover?.sourceKind ?? CoverSourceKind.videoFrame,
    coverSourceImageFile: cover?.sourceImageFile,
    coverSourceImageName: cover?.sourceImageName,
    uploadedMedia: draft.uploadedMedia,
    clipGroupId: draft.clipGroupId,
    isClipGroupSource: draft.isClipGroupSource,
    // Inert in clip sets; kept so the draft's data survives the edit.
    channelTrimPlan: draft.channelTrimPlan,
    accountSet: draft.accountSet,
    pictureFit: draft.pictureFit,
  );
}

/// Puts the clip editor's new file in place of one part's video (the
/// scissors on "คลิปที่แบ่งไว้", owner request 2026-12-11). The caption,
/// channels, schedule and set stay. What belonged to the old file goes, as
/// for a part the split has just made: the chosen cover frame, TikTok's
/// checked length and account check, and the music and branded-content
/// confirmations. The file is the editor's disposable export, so the store
/// may move it in. A part that may have been sent keeps its clip.
PublishDraftSaveRequest clipGroupMemberVideoSaveRequest(
  PublishDraft draft, {
  required File videoFile,
  required String videoName,
  required int videoSizeBytes,
  required int? videoWidth,
  required int? videoHeight,
  required DateTime now,
}) {
  if (draft.uploadedMedia != null) {
    throw const PublishDraftValidationException(
        'ร่างนี้เคยเริ่มส่งแล้ว ดูผลในรายการโพสต์ก่อนแก้ไข');
  }
  final kept = clipGroupMemberSaveRequest(draft, now: now);
  return PublishDraftSaveRequest(
    id: kept.id,
    createdAt: kept.createdAt,
    updatedAt: kept.updatedAt,
    videoFile: videoFile,
    videoName: videoName,
    videoSizeBytes: videoSizeBytes,
    videoWidth: videoWidth,
    videoHeight: videoHeight,
    moveVideoFile: true,
    caption: kept.caption,
    captionNeedsReview: kept.captionNeedsReview,
    captionLanguage: kept.captionLanguage,
    aiGuidance: kept.aiGuidance,
    watermarkEnabled: kept.watermarkEnabled,
    platformApiValues: kept.platformApiValues,
    platformSettings: clipGroupMemberSettingsForNewVideo(kept.platformSettings),
    scheduledAt: kept.scheduledAt,
    clipGroupId: kept.clipGroupId,
    isClipGroupSource: kept.isClipGroupSource,
    accountSet: kept.accountSet,
    pictureFit: kept.pictureFit,
  );
}

/// [settings] without the checks that were made of a part's old file.
PlatformPublishSettings clipGroupMemberSettingsForNewVideo(
        PlatformPublishSettings settings) =>
    settings.copyWith(
      tiktokMusicUsageConfirmed: false,
      tiktokBrandedContentPolicyConfirmed: false,
      tiktokCreatorInfoRevision: null,
      tiktokVideoDurationSeconds: null,
    );
