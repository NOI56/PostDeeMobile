import 'dart:io';

import 'cover_image_processor.dart';
import 'platform_publish_settings.dart';
import 'platform_publish_preflight.dart';
import 'platform_schedule_plan.dart';

const publishDraftManifestVersion = 3;
const legacyPublishDraftManifestVersion = 2;

class PublishDraftValidationException implements Exception {
  const PublishDraftValidationException(this.message);

  final String message;

  @override
  String toString() => 'PublishDraftValidationException: $message';
}

class PublishDraftCover {
  const PublishDraftCover({
    required this.imagePath,
    required this.sizeBytes,
    required this.design,
    required this.sourceKind,
    this.durationMs,
    this.sourceImagePath,
    this.sourceImageName,
  });

  final String imagePath;
  final int sizeBytes;
  final CoverDesign design;
  final int? durationMs;
  final CoverSourceKind sourceKind;
  final String? sourceImagePath;
  final String? sourceImageName;

  CoverEditorResult toEditorResult() => CoverEditorResult(
        localImagePath: imagePath,
        sizeBytes: sizeBytes,
        design: design,
        durationMs: durationMs,
        sourceKind: sourceKind,
        sourceImagePath: sourceImagePath,
        sourceImageName: sourceImageName,
      );
}

class PublishDraft {
  const PublishDraft({
    required this.version,
    required this.id,
    required this.ownerUserId,
    required this.submissionRequestId,
    required this.createdAt,
    required this.updatedAt,
    required this.videoPath,
    required this.videoName,
    required this.videoSizeBytes,
    required this.caption,
    required this.aiGuidance,
    required this.watermarkEnabled,
    required this.platformApiValues,
    this.captionNeedsReview = false,
    this.captionLanguage = 'auto',
    this.platformSettings = const PlatformPublishSettings(),
    this.videoWidth,
    this.videoHeight,
    this.scheduledAt,
    this.cover,
    this.mediaContentFingerprint,
    this.uploadedMedia,
    this.clipGroupId,
    this.isClipGroupSource = false,
    this.platformSchedulePlan,
  });

  final int version;
  final String id;
  final String ownerUserId;
  final String submissionRequestId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String videoPath;
  final String videoName;
  final int videoSizeBytes;
  final int? videoWidth;
  final int? videoHeight;
  final String caption;
  final bool captionNeedsReview;
  final String captionLanguage;
  final String aiGuidance;
  final bool watermarkEnabled;
  final Set<String> platformApiValues;
  final PlatformPublishSettings platformSettings;
  final DateTime? scheduledAt;
  final PublishDraftCover? cover;
  final String? mediaContentFingerprint;
  final PublishDraftUploadedMedia? uploadedMedia;
  final String? clipGroupId;
  final bool isClipGroupSource;

  /// Per-channel publish times; null when the draft uses one shared time.
  final PlatformSchedulePlan? platformSchedulePlan;
}

/// Persisted before sending the post request, including when its response is lost.
class PublishDraftUploadedMedia {
  const PublishDraftUploadedMedia(
      {required this.mediaContentFingerprint,
      required this.videoS3Key,
      this.coverImageS3Key,
      this.videoPreparationPolicy,
      this.videoDurationSeconds,
      this.videoMetadata,
      this.platformVideoS3Keys = const {},
      this.platformVideoMetadata = const {}});

  final String mediaContentFingerprint;
  final String videoS3Key;
  final String? coverImageS3Key;

  /// Null for historical receipts that have not passed native preparation.
  final String? videoPreparationPolicy;

  /// Duration of the prepared upload, retained for an idempotent Direct retry.
  final double? videoDurationSeconds;

  /// Actual uploaded-stream metadata, bound to this receipt's media fingerprint.
  /// Absent on legacy receipts; never infer it from the original source file.
  final PublishMediaMetadata? videoMetadata;

  /// Destinations (platform API values) that get their own uploaded copy
  /// instead of [videoS3Key], such as one padded 9:16 copy shared by Facebook
  /// and YouTube. Empty on legacy receipts and when every destination uses
  /// the main file.
  final Map<String, String> platformVideoS3Keys;

  /// Actual metadata of each extra copy, keyed by its upload key.
  final Map<String, PublishMediaMetadata> platformVideoMetadata;
}

class PublishDraftSaveRequest {
  const PublishDraftSaveRequest({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    required this.videoFile,
    required this.videoName,
    required this.videoSizeBytes,
    required this.caption,
    required this.aiGuidance,
    required this.watermarkEnabled,
    required this.platformApiValues,
    this.captionNeedsReview = false,
    this.captionLanguage = 'auto',
    this.platformSettings = const PlatformPublishSettings(),
    this.videoWidth,
    this.videoHeight,
    this.scheduledAt,
    this.coverImageFile,
    this.coverDesign,
    this.coverDurationMs,
    this.coverSourceKind = CoverSourceKind.videoFrame,
    this.coverSourceImageFile,
    this.coverSourceImageName,
    this.uploadedMedia,
    this.clipGroupId,
    this.isClipGroupSource = false,
    this.moveVideoFile = false,
    this.platformSchedulePlan,
  });

  final String id;
  final DateTime createdAt;
  final DateTime updatedAt;
  final File videoFile;

  /// Lets a file store take [videoFile] by renaming it into the draft instead
  /// of copying it. Only for disposable files the caller owns, such as freshly
  /// rendered clip parts; stores may still copy when a rename is impossible.
  final bool moveVideoFile;
  final String videoName;
  final int videoSizeBytes;
  final int? videoWidth;
  final int? videoHeight;
  final String caption;
  final bool captionNeedsReview;
  final String captionLanguage;
  final String aiGuidance;
  final bool watermarkEnabled;
  final Set<String> platformApiValues;
  final PlatformPublishSettings platformSettings;
  final DateTime? scheduledAt;
  final File? coverImageFile;
  final CoverDesign? coverDesign;
  final int? coverDurationMs;
  final CoverSourceKind coverSourceKind;
  final File? coverSourceImageFile;
  final String? coverSourceImageName;
  final PublishDraftUploadedMedia? uploadedMedia;
  final String? clipGroupId;
  final bool isClipGroupSource;

  /// Per-channel publish times; null when the draft uses one shared time.
  final PlatformSchedulePlan? platformSchedulePlan;
}
