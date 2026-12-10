import 'dart:io';

import 'channel_trim.dart';
import 'cover_image_processor.dart';
import 'platform_publish_settings.dart';
import 'platform_publish_preflight.dart';
import 'platform_schedule_plan.dart';
import 'publish_draft_ai_caption.dart';
import 'publish_video_plan.dart';

export 'publish_draft_ai_caption.dart';
export 'publish_video_plan.dart' show PublishPictureFit;

const publishDraftManifestVersion = 3;
const legacyPublishDraftManifestVersion = 2;

class PublishDraftValidationException implements Exception {
  const PublishDraftValidationException(this.message);

  final String message;

  @override
  String toString() => 'PublishDraftValidationException: $message';
}

/// A store abandoned a save because its request's
/// [PublishDraftSaveRequest.isCancelled] answered true. Nothing new is kept
/// and a draft saved earlier under the same ID is unchanged.
class PublishDraftSaveCancelledException implements Exception {
  const PublishDraftSaveCancelledException();

  @override
  String toString() => 'PublishDraftSaveCancelledException';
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
    this.channelTrimPlan,
    this.accountSet,
    this.aiCaptionResult,
    this.pictureFit = PublishPictureFit.whole,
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

  /// Per-channel trimmed parts of the clip; null when every channel gets the
  /// whole clip.
  final ChannelTrimPlan? channelTrimPlan;

  /// The account set ("บัญชี N") the post goes to; null on drafts saved
  /// before sets were remembered, which post through the current choice.
  /// Not media, so it never enters the upload receipt's fingerprint.
  final int? accountSet;

  /// The post's latest AI caption answer, to offer again without another
  /// charge; null when it has none, including drafts saved before it was
  /// kept. Not media either.
  final PublishDraftAiCaptionResult? aiCaptionResult;

  /// How a landscape clip fills a vertical screen. Drafts store only
  /// [PublishPictureFit.fill], so older drafts and builds read
  /// [PublishPictureFit.whole]. It changes the files, so [fill] enters the
  /// fingerprint.
  final PublishPictureFit pictureFit;
}

/// One uploaded video file of a [PublishDraftUploadedMedia] receipt.
class PublishDraftUploadedVideo {
  const PublishDraftUploadedVideo({
    required this.videoS3Key,
    this.range,
    this.videoPreparationPolicy,
    this.videoDurationSeconds,
    this.videoMetadata,
    this.platformVideoS3Keys = const {},
    this.platformVideoMetadata = const {},
  });

  /// The part of the source clip this file holds; null for the whole clip.
  final ChannelTrimRange? range;
  final String videoS3Key;
  final String? videoPreparationPolicy;
  final double? videoDurationSeconds;
  final PublishMediaMetadata? videoMetadata;

  /// Destinations (platform API values) that get their own copy of this
  /// file's part instead of [videoS3Key], such as a padded 9:16 copy for
  /// Facebook and YouTube. Empty when every destination takes this file.
  final Map<String, String> platformVideoS3Keys;

  /// Actual metadata of each copy in [platformVideoS3Keys], by upload key.
  final Map<String, PublishMediaMetadata> platformVideoMetadata;
}

/// Persisted before sending the post request, including when its response is lost.
///
/// A receipt records every video file uploaded for the draft. The top-level
/// fields describe the first ("primary") upload, exactly as receipts did
/// before trimming, so a historical receipt reads and behaves as before.
/// [videoRange] says which part of the clip that primary file holds (null =
/// the whole clip) and [additionalVideos] lists further files, one per other
/// range or preparation. When every sent channel is trimmed, the primary is
/// a trimmed part and the whole clip is never uploaded.
/// [mediaContentFingerprint] is always the source clip's fingerprint, which
/// binds the receipt to its draft.
class PublishDraftUploadedMedia {
  const PublishDraftUploadedMedia(
      {required this.mediaContentFingerprint,
      required this.videoS3Key,
      this.coverImageS3Key,
      this.videoPreparationPolicy,
      this.videoDurationSeconds,
      this.videoMetadata,
      this.platformVideoS3Keys = const {},
      this.platformVideoMetadata = const {},
      this.videoRange,
      this.additionalVideos = const []});

  /// A receipt for [videos] in upload order; the first is the primary.
  factory PublishDraftUploadedMedia.fromVideos({
    required String mediaContentFingerprint,
    required List<PublishDraftUploadedVideo> videos,
    String? coverImageS3Key,
  }) {
    if (videos.isEmpty) {
      throw ArgumentError.value(videos, 'videos', 'must not be empty');
    }
    final primary = videos.first;
    return PublishDraftUploadedMedia(
      mediaContentFingerprint: mediaContentFingerprint,
      videoS3Key: primary.videoS3Key,
      coverImageS3Key: coverImageS3Key,
      videoPreparationPolicy: primary.videoPreparationPolicy,
      videoDurationSeconds: primary.videoDurationSeconds,
      videoMetadata: primary.videoMetadata,
      platformVideoS3Keys: primary.platformVideoS3Keys,
      platformVideoMetadata: primary.platformVideoMetadata,
      videoRange: primary.range,
      additionalVideos: List.unmodifiable(videos.skip(1)),
    );
  }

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
  /// of the primary file instead of [videoS3Key], such as one padded 9:16
  /// copy shared by Facebook and YouTube. Empty on legacy receipts and when
  /// every destination uses the primary file. Copies of the other files sit
  /// on each [additionalVideos] entry.
  final Map<String, String> platformVideoS3Keys;

  /// Actual metadata of each extra copy, keyed by its upload key.
  final Map<String, PublishMediaMetadata> platformVideoMetadata;

  /// The part of the clip the primary upload holds; null for the whole clip.
  final ChannelTrimRange? videoRange;

  /// Uploads after the primary one, in upload order. Empty on receipts
  /// without trimmed parts.
  final List<PublishDraftUploadedVideo> additionalVideos;

  PublishDraftUploadedVideo get primaryVideo => PublishDraftUploadedVideo(
        videoS3Key: videoS3Key,
        range: videoRange,
        videoPreparationPolicy: videoPreparationPolicy,
        videoDurationSeconds: videoDurationSeconds,
        videoMetadata: videoMetadata,
        platformVideoS3Keys: platformVideoS3Keys,
        platformVideoMetadata: platformVideoMetadata,
      );

  /// Every uploaded file, primary first.
  List<PublishDraftUploadedVideo> get videos =>
      List.unmodifiable([primaryVideo, ...additionalVideos]);

  /// True when any uploaded file is a trimmed part of the clip.
  bool get hasTrimmedVideos =>
      videoRange != null || additionalVideos.any((video) => video.range != null);

  /// The same receipt with [extra] uploads appended after the existing ones.
  PublishDraftUploadedMedia withVideos(
    List<PublishDraftUploadedVideo> extra, {
    String? coverImageS3Key,
  }) =>
      PublishDraftUploadedMedia.fromVideos(
        mediaContentFingerprint: mediaContentFingerprint,
        coverImageS3Key: coverImageS3Key ?? this.coverImageS3Key,
        videos: [...videos, ...extra],
      );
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
    this.channelTrimPlan,
    this.accountSet,
    this.aiCaptionResult,
    this.pictureFit = PublishPictureFit.whole,
    this.isCancelled,
  });

  final String id;
  final DateTime createdAt;
  final DateTime updatedAt;
  final File videoFile;

  /// Lets the caller stop a save that copies or hashes a large clip, such as
  /// the clip split's Stop. When it answers true a store may abandon the
  /// save: it leaves the stored draft as it was, keeps nothing new and
  /// throws [PublishDraftSaveCancelledException]. Null for a save that
  /// always runs to the end; stores that copy nothing may ignore it.
  final bool Function()? isCancelled;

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

  /// Per-channel trimmed parts; null or empty when nothing is trimmed.
  final ChannelTrimPlan? channelTrimPlan;

  /// The account set the post goes to; null when none was chosen.
  final int? accountSet;

  /// The post's latest AI caption answer; null when it has none.
  final PublishDraftAiCaptionResult? aiCaptionResult;

  /// How a landscape clip fills a vertical screen; see
  /// [PublishDraft.pictureFit].
  final PublishPictureFit pictureFit;
}
