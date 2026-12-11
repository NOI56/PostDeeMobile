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
