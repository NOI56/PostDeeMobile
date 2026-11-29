import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;
import 'dart:typed_data';
import 'dart:ui' show lerpDouble;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import '../../core/localization/postdee_text.dart';
import 'package:flutter/services.dart'
    show LengthLimitingTextInputFormatter, PlatformException;

import '../../core/auth/auth_session.dart';
import '../../core/config/app_config.dart';
import '../../core/models/caption_language.dart';
import '../../core/models/caption_writing_style.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/platform/postdee_screen_awake.dart';
import '../../core/monitoring/postdee_analytics.dart';
import '../../core/theme/app_theme.dart';
import '../billing/paywall_screen.dart';
import '../captions/ai_caption_consent.dart';
import '../captions/caption_settings_guide_store.dart';
import '../captions/caption_writing_style_store.dart';
import '../captions/caption_tier_store.dart';
import '../platforms/connections_screen.dart';
import '../platforms/social_account_choice_sheet.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_logo.dart';
import '../posts/posts_screen.dart';
import '../shared/growth_tool_settings_store.dart';
import '../shared/post_thumbnail_store.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_motion.dart' show PostDeeMotion;
import '../shared/postdee_spring_motion.dart';
import '../shared/postdee_status_sheet.dart';
import '../shared/postdee_time_picker.dart';
import '../shared/postdee_undo_toast.dart';
import '../shared/post_schedule_policy.dart';
import '../shared/publishing_availability.dart';
import 'ai_caption_wait_art.dart';
import 'caption_media/caption_audio_extractor.dart';
import 'caption_media/caption_visual_proxy_extractor.dart';
import 'clip_editor_screen.dart';
import 'clip_frame_extractor.dart';
import 'uploader_collapsing_header.dart';
import 'uploader_channel_tile_motion.dart';
import 'clip_group_draft.dart';
import 'clip_group_caption_context.dart';
import 'clip_group_draft_store.dart';
import 'clip_group_draft_edit.dart';
import 'clip_group_draft_list.dart';
import 'clip_group_localizations.dart';
import 'clip_group_review_screen.dart';
import 'clip_group_submission.dart';
import 'clip_segmenter.dart';
import 'clip_split_draft_service.dart';
import 'fast_clip_segmenter.dart';
import 'clip_split_plan.dart';
import 'clip_split_progress.dart';
import 'clip_split_prompt.dart';
import 'clip_split_screen.dart';
import 'caption_quota_strip.dart';
import 'caption_settings_guide_layer.dart';
import 'caption_localizations.dart';
import 'instagram_hashtag_limit.dart';
import 'caption_language_picker.dart';
import 'channel_localizations.dart';
import 'channel_trim.dart';
import 'channel_trim_send.dart';
import 'channel_preset_bar.dart';
import 'channel_presets.dart';
import 'review_localizations.dart';
import 'post_quota_strip.dart';
import 'cover_editor_screen.dart';
import 'cover_image_processor.dart';
import 'publish_drafts_screen.dart';
import 'platform_publish_settings.dart';
import 'platform_caption_fields.dart';
import 'platform_publish_defaults_store.dart';
import 'platform_settings_scaffold.dart';
import 'platform_publish_preflight.dart';
import 'platform_schedule_plan.dart';
import 'publish_draft.dart';
import 'publish_draft_store.dart';
import 'publish_draft_store_factory.dart';
import 'publish_media_identity.dart';
import 'publish_media_probe.dart';
import 'publish_flow_localizations.dart';
import 'publish_flow_screen.dart';
import 'publish_progress_meter.dart';
import 'publish_review_screen.dart';
import 'publish_schedule_panel.dart';
import 'publish_separate_schedule.dart';
import 'publish_post_preview.dart';
import 'publish_video_plan.dart';
import 'post_video_preview_screen.dart';
import 'tiktok_video_preparer.dart';
import 'tiktok_publishing_settings_sheet.dart';
import 'uploader_localizations.dart';
import 'android_clip_picker.dart';
import 'video_picker_service.dart';
import 'video_duration_guide.dart';
import 'video_trim_choice_sheet.dart';
import 'video_trim_localizations.dart';
import 'video_trim_screen.dart';
import 'watermark_video_processor.dart';

export '../shared/post_schedule_policy.dart';

part 'uploader_clip_group.dart';
part 'uploader_clip_group_composer.dart';
part 'uploader_caption_controls.dart';
part 'uploader_separate_schedule.dart';
part 'uploader_account_sets.dart';
part 'uploader_channel_presets.dart';
part 'uploader_channel_trim.dart';
part 'uploader_trim_send.dart';
part 'uploader_trim_flow.dart';
part 'uploader_publish_files.dart';
part 'uploader_clip_editor.dart';

typedef UploaderSubscriptionLoader = Future<SubscriptionStatusResult>
    Function();
typedef UploaderCaptionQuotaLoader = Future<CaptionQuotaResult> Function();
typedef UploaderSubscriptionResync = Future<void> Function();
typedef UploaderCaptionGenerator = Future<CaptionResult> Function(
    List<String> keywords);
/// The message for a failed style save: the account's slot limit by name,
/// otherwise [fallback].
String captionStyleSaveErrorMessage(Object error, {required String fallback}) =>
    error is ApiException && error.code == 'CAPTION_STYLE_SLOT_LIMIT'
        ? 'บันทึกไม่ได้ เก็บสไตล์ครบ 30 ชุดแล้ว (นับแยกตามบัญชีและภาษา)'
        : fallback;

/// What AI wrote, kept for learning while the seller edits it: the shared
/// caption, or each channel's caption in per-channel mode.
typedef _CaptionLearningBaseline = ({
  String owner,
  String source,
  String? shared,
  Map<SocialPlatform, String>? channels,
});

/// The example the last remembered edit added, so editing the same caption
/// again replaces it instead of filling the memory from one post.
typedef _LearnedCaptionEdit = ({
  String owner,
  String source,
  CaptionStyleSlot slot,
  String text,
});

typedef UploaderRealClipCaptionGenerator = Future<RealClipCaptionResult>
    Function(GenerateRealClipCaptionRequest request);
typedef UploaderRealClipCaptionCanceller = Future<CaptionGenerationCancelResult>
    Function(String clientRequestId,
        {required bool requestSent,
        required String captionTier,
        required int expectedCredits});
typedef UploaderUploadCreator = Future<UploadResult> Function(
    CreateUploadRequest request);
typedef UploaderVideoUploader = Future<void> Function(
  UploadResult upload,
  File videoFile,
);

/// An [UploaderVideoUploader] that also reports the bytes it sends and the
/// parts it sends again. An injected uploader of this shape gets the same
/// callbacks as [PostDeeApiClient.uploadVideoFile]; a plain one counts as
/// sent once it returns.
typedef UploaderVideoProgressUploader = Future<void> Function(
  UploadResult upload,
  File videoFile, {
  UploadProgressCallback? onProgress,
  UploadRetryCallback? onRetry,
});
typedef UploaderPostCreator = Future<QueuedPostResult> Function(
    CreatePostRequest request);
typedef UploaderPostRecovery = Future<QueuedPostResult?> Function(
    CreatePostRequest request);

/// The read-only daily-limit preflight for several posts made from one
/// action (see [PostDeeApiClient.checkPlatformDailyLimits]).
typedef UploaderDailyLimitCheck = Future<bool> Function(
    List<PlatformDailyLimitCheckPost> posts);
typedef UploaderPublishingReadinessChecker = Future<void> Function();
typedef UploaderAudioExtractor = Future<CaptionAudioArtifact> Function(
    File source);
typedef UploaderCaptionVisualProxyExtractor = Future<CaptionVisualProxyArtifact>
    Function(File source);
/// The Smart caption preview that stops when [cancellation] is cancelled.
typedef UploaderCancellableCaptionVisualProxyExtractor
    = Future<CaptionVisualProxyArtifact> Function(
        File source, CaptionVisualProxyCancellation cancellation);

/// Matches the API's real-clip caption clip limit: Gemini takes media inline
/// (base64) up to 20 MB, so a larger clip can never be captioned whole. Above
/// it the app sends only the clip's audio (64 kbps mono, about 30 minutes), or
/// for Smart a 480p preview video with its audio.
const aiCaptionClipMaxBytes = 15000000;

/// Room kept next to a whole clip for the still frames (10 × about 150 KB), so
/// the clip plus its frames still fit the API's inline media budget.
const aiCaptionFrameBudgetBytes = 1500000;
const aiCaptionWholeClipMaxBytes = aiCaptionClipMaxBytes - aiCaptionFrameBudgetBytes;

/// From the tap to a result: Standard answers within 60 s and Smart, which
/// watches the clip, within 90 s. Otherwise nothing is charged. Owner,
/// 2026-11-28: sellers can wait longer; 30 s / 60 s left little room for
/// uploading on a slow mobile network (a real-phone run on Wi-Fi already took
/// about 23 s). A caption usually arrives well before the limit.
const aiCaptionStandardTimeLimit = Duration(seconds: 60);
const aiCaptionSmartTimeLimit = Duration(seconds: 90);

/// How long a caption usually takes from the tap: the settings text promises
/// Standard usually within 30 s and Smart usually within 1 minute. A request
/// still waiting past it (usually in the busy AI queue) shows
/// [aiCaptionQueueWaitMessage] until the answer or the mode's time limit.
Duration aiCaptionUsualTime(String tier) => tier == captionTierSmart
    ? const Duration(seconds: 60)
    : const Duration(seconds: 30);

/// Shown once the generate request outlasts the mode's usual time.
const aiCaptionQueueWaitMessage =
    'ตอนนี้มีคนใช้ AI เยอะ อาจรอนานกว่าปกติเล็กน้อย';
const aiCaptionBusyMessage =
    'AI ยังไม่ว่างตอนนี้ ครั้งนี้ไม่เสียเครดิต ข้อความเดิมยังอยู่ กรุณาลองใหม่';

/// The API answers `503 AI_MEDIA_BUSY` (with `Retry-After: 1`) when every
/// AI caption slot and its queue are full. Nothing was charged; it shows
/// [aiCaptionBusyMessage], never the generic "PostDee is down" line.
const _aiMediaBusyCode = 'AI_MEDIA_BUSY';
/// The limit ran out while the phone was still preparing the clip, before
/// anything was uploaded or requested, so the AI is not to blame and nothing
/// was charged.
const aiCaptionPhoneSlowSmartMessage =
    'มือถือใช้เวลาเตรียมคลิปนานกว่าปกติ ครั้งนี้ไม่เสียเครดิต ลองใหม่อีกครั้ง หรือใช้โหมดมาตรฐาน';
const aiCaptionPhoneSlowStandardMessage =
    'มือถือใช้เวลาเตรียมคลิปนานกว่าปกติ ครั้งนี้ไม่เสียเครดิต กรุณาลองใหม่';
const aiCaptionCancelledMessage = 'ยกเลิกแล้ว ข้อความเดิมยังอยู่ ไม่เสียเครดิต';

/// The note after a Cancel the server confirmed and charged for.
String aiCaptionCancelledChargedMessage(int credits) =>
    'ยกเลิกแล้ว ข้อความเดิมยังอยู่ ใช้ไป $credits เครดิต';
final _aiCaptionCancelledChargedPattern =
    RegExp(r'^ยกเลิกแล้ว ข้อความเดิมยังอยู่ ใช้ไป [1-8] เครดิต$');

/// The note when the server could not confirm a Cancel, so neither a charge
/// nor a refund can be promised.
const aiCaptionCancelledUnknownMessage = 'ยกเลิกแล้ว ข้อความเดิมยังอยู่';

/// After a Cancel the server could not confirm, any refund follows the
/// closed connection, so the balance is read again only after that settles.
/// A Cancel the server confirmed is already settled.
const aiCaptionCancelQuotaRefreshDelay = Duration(seconds: 2);
const aiCaptionSmartPreviewFailedMessage =
    'เตรียมวิดีโอสำหรับโหมดฉลาดพิเศษไม่สำเร็จ ลองใหม่ หรือใช้โหมดมาตรฐาน (1 เครดิต) แทน';
// Smart keeps its 2-credit price when the backup writes (owner, 2026-11-08);
// the notice only tells the seller which AI answered.
const aiCaptionSmartBackupMessage =
    'AI ฉลาดพิเศษไม่ว่างตอนนี้ จึงใช้ AI สำรองเขียนแคปชั่นนี้แทน';
/// Frames upload this many at a time, next to the clip: one clip plus five
/// frames stays well inside the API's ten open upload sessions per account.
const _captionFrameUploadLanes = 5;

/// The AI caption flow passed its mode's time limit (not a network timeout).
class _CaptionTimeLimitException implements Exception {
  const _CaptionTimeLimitException();
}

/// The running AI caption was closed early; the screen has already moved on.
class _CaptionCancelledException implements Exception {
  const _CaptionCancelledException();
}

/// One running AI caption, from the tap until its answer. Closing it stops
/// the flow and closes the request. [awaitsRefund] is true when a seller's
/// Cancel the server could not confirm relies on the closed connection, so
/// the balance is read again once that has settled; a request discarded
/// because the clip, account or screen changed, or one the server already
/// cancelled, is read at once.
class _CaptionCancellation {
  _CaptionCancellation({required this.tier, required this.credits});

  /// The mode and its price, which a confirmed Cancel keeps.
  final String tier;
  final int credits;

  /// Names this generation to the server, in every phase.
  final String clientRequestId = _newCaptionRequestId();

  /// The paid request was handed to the generator.
  bool paidRequestSent = false;

  /// The seller is looking at the price warning.
  bool confirming = false;

  /// The seller confirmed and the server has not answered yet.
  bool sellerCancelPending = false;

  /// The request ended because the server cancelled it.
  bool serverCancelled = false;

  final _closed = Completer<void>();
  bool _awaitsRefund = false;

  Future<void> get closed => _closed.future;
  bool get isClosed => _closed.isCompleted;
  bool get awaitsRefund => _awaitsRefund;

  void close({required bool awaitsRefund}) {
    if (_closed.isCompleted) return;
    _awaitsRefund = awaitsRefund;
    _closed.complete();
  }
}

/// A fresh id per generation: 32 lowercase hex characters.
String _newCaptionRequestId() {
  final random = Random.secure();
  return List.generate(
      32, (_) => random.nextInt(16).toRadixString(16)).join();
}

Duration aiCaptionTimeLimit(String tier) =>
    tier == captionTierSmart ? aiCaptionSmartTimeLimit : aiCaptionStandardTimeLimit;

Future<void> _cleanupBestEffort(Future<void> Function() cleanup) async {
  try {
    await cleanup();
  } catch (_) {
    // Temporary-file cleanup must not replace the caption result or error.
  }
}

sealed class _PreparedCaptionMedia {
  const _PreparedCaptionMedia();
}

final class _PreparedCaptionMediaReady extends _PreparedCaptionMedia {
  const _PreparedCaptionMediaReady({
    required this.file,
    required this.isAudio,
    required this.request,
    this.cleanup,
  });

  final File file;
  final bool isAudio;
  final CreateUploadRequest request;

  /// Deletes a temporary artifact; null for the seller's own clip file.
  final Future<void> Function()? cleanup;
}

final class _PreparedCaptionMediaFailed extends _PreparedCaptionMedia {
  const _PreparedCaptionMediaFailed(this.message,
      {this.smartPreviewFailed = false});

  final String message;
  final bool smartPreviewFailed;
}

/// Local media for one clip and mode, started before the tap. Its futures
/// never surface errors on their own; results are read when generating.
class _CaptionPreparation {
  _CaptionPreparation({
    required this.sourcePath,
    required this.tier,
    required this.media,
    required Future<List<File>> frames,
    this.previewCancellation,
  }) : _frames = frames {
    media.ignore();
    frames.ignore();
  }

  final String sourcePath;
  final String tier;
  final Future<_PreparedCaptionMedia> media;
  /// Stops this preparation's Smart preview encode when it is discarded.
  final CaptionVisualProxyCancellation? previewCancellation;
  Future<List<File>>? _frames;

  Future<List<File>> get frames => _frames ?? Future.value(const <File>[]);

  /// Moves the frames to another preparation of the same clip.
  Future<List<File>> takeFramesForReuse() {
    final frames = _frames ?? Future.value(const <File>[]);
    _frames = null;
    return frames;
  }

  /// Deletes every temporary file this preparation made; never the clip.
  /// A preview still encoding is stopped instead of finishing for nothing.
  Future<void> discard(File source) async {
    previewCancellation?.cancel();
    try {
      final prepared = await media;
      if (prepared is _PreparedCaptionMediaReady && prepared.cleanup != null) {
        await _cleanupBestEffort(prepared.cleanup!);
      }
    } catch (_) {}
    final frames = _frames;
    _frames = null;
    if (frames != null) {
      try {
        await cleanupExtractedCaptionFrames(await frames, source);
      } catch (_) {}
    }
  }
}
typedef UploaderScheduledPostCreated = void Function(QueuedPostResult post);
typedef UploaderConnectionsLoader = Future<List<SocialConnectionResult>>
    Function();

typedef UploaderSocialReadinessLoader
    = Future<List<SocialPublishingConnectionReadiness>> Function();

String _channelReadinessLabel(SocialPublishingConnectionReadiness? readiness,
        {bool legacy = false}) =>
    switch (readiness?.state) {
      SocialPublishingState.ready => 'พร้อมโพสต์ · ตรวจแล้ว',
      SocialPublishingState.connected =>
        'เชื่อมต่อแล้ว · ยังตรวจไม่ได้ว่าโพสต์ได้',
      SocialPublishingState.reconnectRequired => 'ต้องเชื่อมบัญชีนี้อีกครั้งก่อนโพสต์',
      SocialPublishingState.permissionMissing =>
        'บัญชีนี้ยังไม่อนุญาตให้ PostDee โพสต์ กรุณาเชื่อมบัญชีนี้อีกครั้ง',
      SocialPublishingState.notConnected =>
        'ช่องทางนี้ไม่ได้เชื่อมต่อ กรุณาเชื่อมอีกครั้ง',
      SocialPublishingState.unavailable => 'ยังตรวจไม่ได้ว่าโพสต์ได้ไหม กรุณาลองใหม่',
      null => legacy
          ? 'เชื่อมต่อแล้ว · ยังตรวจไม่ได้ว่าโพสต์ได้'
          : 'ยังตรวจไม่ได้ว่าโพสต์ได้ไหม กด “ตรวจอีกครั้ง”',
    };
typedef UploaderTikTokOptionsLoader = Future<TikTokPublishingOptionsResult>
    Function();

/// Reads TikTok publishing options for one TikTok account, by connection ID.
typedef UploaderTikTokAccountOptionsLoader
    = Future<TikTokPublishingOptionsResult> Function(String connectionId);

/// What a channel's settings remember on this device. TikTok's rules leave
/// everything but the sending method to each clip; the other channels also
/// remember their AI answer, which the member checks for each clip
/// (owner decisions 2026-11-15).
String _platformMemoryMessage(SocialPlatform platform) => switch (platform) {
      SocialPlatform.tiktok =>
        'จำได้เฉพาะวิธีส่ง · ใครดูได้ การโต้ตอบ และการยืนยัน '
            'ต้องเลือกทุกคลิปตามกฎของ TikTok',
      SocialPlatform.youtubeShorts =>
        'บันทึกแล้วเครื่องนี้จะจำใครดูได้ คำตอบเรื่องเนื้อหาสำหรับเด็ก '
            'และคำตอบเรื่อง AI ของช่องนี้ · เช็กคำตอบเรื่อง AI ทุกคลิป',
      SocialPlatform.instagramReels =>
        'บันทึกแล้วเครื่องนี้จะจำการแชร์ไปยังฟีดและคำตอบเรื่อง AI '
            'ของบัญชีนี้ · เช็กคำตอบเรื่อง AI ทุกคลิป',
      SocialPlatform.facebookReels =>
        'บันทึกแล้วเครื่องนี้จะจำวิธีเผยแพร่และคำตอบเรื่อง AI '
            'ของเพจนี้ · เช็กคำตอบเรื่อง AI ทุกคลิป',
      _ => '',
    };

PlatformPublishSettings _resetPlatformSettings(
        SocialPlatform platform, PlatformPublishSettings settings) =>
    switch (platform) {
      SocialPlatform.tiktok => settings.copyWith(
          tiktokPublishMode: TikTokPublishMode.inboxDraft,
          tiktokPrivacyLevel: null,
          tiktokCreatorInfoRevision: null,
          tiktokAllowComment: false,
          tiktokAllowDuet: false,
          tiktokAllowStitch: false,
          tiktokBrandContentToggle: false,
          tiktokBrandOrganicToggle: false,
          tiktokIsAigc: false,
          tiktokMusicUsageConfirmed: false,
          tiktokBrandedContentPolicyConfirmed: false,
          tiktokVideoDurationSeconds: null),
      SocialPlatform.youtubeShorts => settings.copyWith(
          youtubeTitle: '',
          youtubeVisibility: YouTubeVisibility.private,
          youtubeMadeForKids: null,
          youtubeContainsSyntheticMedia: null),
      SocialPlatform.instagramReels => settings.copyWith(
          instagramShareToFeed: true, instagramIsAiGenerated: null),
      SocialPlatform.facebookReels => settings.copyWith(
          facebookPublishMode: null, facebookIsAiGenerated: null),
      _ => settings,
    };

class _PublishOwnerChangedException implements Exception {
  const _PublishOwnerChangedException();
}

/// The member cancelled on the publishing screen before the post request.
class _PublishCancelledException implements Exception {
  const _PublishCancelledException();
}

/// Destinations whose file is checked on the phone before upload.
bool _hasPublishMediaRules(SocialPlatform platform) =>
    platform == SocialPlatform.youtubeShorts ||
    platform == SocialPlatform.instagramReels ||
    platform == SocialPlatform.facebookReels;

/// The one rule for whether [platform] takes a file with [media]. It decides
/// both when a file is made (after measuring it) and when a saved upload is
/// reused, so a file sent once is never refused on a retry: the publish
/// preflight, plus the rules the extra copies exist for (Facebook Reels
/// needs 9:16, YouTube Shorts needs vertical or square, Instagram's 25 Mbps
/// video rate is a hard limit: the engine aims well below it and renders
/// again once if it overshoots).
bool _publishFileServes(SocialPlatform platform, PublishMediaMetadata? media) {
  if (validatePlatformMediaPreflight(platform: platform, media: media) !=
      null) {
    return false;
  }
  // The preflight above refuses missing metadata for these destinations.
  return switch (platform) {
    SocialPlatform.facebookReels => facebookReelsAcceptsVideo(media!),
    SocialPlatform.youtubeShorts => media!.width! <= media.height!,
    SocialPlatform.instagramReels => (media!.videoBitRate ?? 0) <=
        instagramReelsMaxVideoBitsPerSecond,
    _ => true,
  };
}

/// What a submit does with a saved whole-clip upload.
enum _SavedUploadUse {
  /// Sent again as it is, without uploading.
  reuse,

  /// Not this media, or a destination truly cannot take its saved file:
  /// everything is made and uploaded again under the same fingerprint.
  prepareAgain,

  /// A destination's saved file was never measured, so it is unknown
  /// whether it fits. As before per-destination files, the draft keeps the
  /// receipt and nothing is sent.
  unverified,
}

/// A receipt from a build before per-destination copies: no copy map, and
/// its main was measured without the stream rates this build reads. That
/// build sent each destination this one file, so a retry must too: making a
/// copy now would change the request's (empty) copy map, which the server
/// refuses for a request it already has.
bool _isLegacyWholeClipReceipt(PublishDraftUploadedMedia receipt) {
  final media = receipt.videoMetadata;
  return receipt.platformVideoS3Keys.isEmpty &&
      media != null &&
      media.realFps == null &&
      media.videoBitRate == null &&
      media.formatBitRate == null;
}

/// A saved upload is reused when it is the same media, TikTok's file came
/// from an accepted preparation, and every destination being sent takes its
/// file (its own saved copy, else main) under [_publishFileServes]. A legacy
/// receipt ([_isLegacyWholeClipReceipt]) only has to pass each destination's
/// hard preflight, as when it was made.
_SavedUploadUse _savedUploadUse(
  PublishDraftUploadedMedia receipt, {
  required String mediaContentFingerprint,
  required Iterable<SocialPlatform> platforms,
  required bool tikTokSelected,
}) {
  if (receipt.mediaContentFingerprint != mediaContentFingerprint ||
      (tikTokSelected &&
          !isAcceptedTikTokVideoPreparationPolicy(
              receipt.videoPreparationPolicy))) {
    return _SavedUploadUse.prepareAgain;
  }
  final legacy = _isLegacyWholeClipReceipt(receipt);
  var use = _SavedUploadUse.reuse;
  for (final platform in platforms) {
    final key = receipt.platformVideoS3Keys[platform.apiValue];
    final media = key == null
        ? receipt.videoMetadata
        : receipt.platformVideoMetadata[key];
    if (media == null && _hasPublishMediaRules(platform)) {
      return _SavedUploadUse.unverified;
    }
    final takes = legacy
        ? validatePlatformMediaPreflight(platform: platform, media: media) ==
            null
        : _publishFileServes(platform, media);
    if (!takes) use = _SavedUploadUse.prepareAgain;
  }
  return use;
}

/// The line shown while a file is prepared: [base] with the render's
/// [percent] when known, which file of the send it is ([step], shown when
/// the send makes more than one), which try it is when the phone renders
/// it again another way ([attempt], from the second try; its percent starts
/// again at 0), and a note that a long clip can take minutes.
String _preparationProgressMessage(String base,
        {int? percent,
        ({int current, int total})? step,
        ({int current, int total})? attempt,
        bool longClip = false}) =>
    '$base${percent == null ? '' : ' $percent%'}'
    '${step == null || step.total < 2 ? '' : ' · ขั้นที่ ${step.current}/${step.total}'}'
    '${attempt == null || attempt.current < 2 ? '' : ' · ลองอีกแบบ ${attempt.current}/${attempt.total}'}'
    '${longClip ? ' · คลิปยาวอาจใช้เวลาหลายนาที' : ''}';

/// Progress text while a destination's own copy is prepared ('เตรียม') or
/// uploaded ('อัปโหลด'), for example
/// "กำลังเตรียมวิดีโอสำหรับ Facebook และ YouTube...".
String _platformVideoProgressMessage(
    String action, List<SocialPlatform> platforms) {
  final names = [
    for (final platform in platforms)
      switch (platform) {
        SocialPlatform.youtubeShorts => 'YouTube',
        SocialPlatform.instagramReels => 'Instagram',
        SocialPlatform.facebookReels => 'Facebook',
        _ => platform.shortLabel,
      }
  ];
  final joined = names.length < 2
      ? names.join()
      : '${names.sublist(0, names.length - 1).join(', ')} และ ${names.last}';
  return 'กำลัง$actionวิดีโอสำหรับ $joined...';
}

class _ObsoleteCaptionException implements Exception {
  const _ObsoleteCaptionException();
}

class _GeneratedCaptionResult {
  _GeneratedCaptionResult({required this.session, required this.inputContext,
    required this.sourcePath, required this.creditsUsed,
    required List<String> choices, required Map<SocialPlatform, String> captions,
    required List<String> seoKeywords, this.youtubeTitle})
      : choices = List.unmodifiable(choices), captions = Map.unmodifiable(captions),
        seoKeywords = List.unmodifiable(seoKeywords);
  final AuthSessionBinding session;
  /// The separate YouTube title AI wrote, when it wrote a usable one.
  final String? youtubeTitle;
  final String? inputContext;
  final String sourcePath;
  final int creditsUsed;
  final List<String> choices;
  final Map<SocialPlatform, String> captions;
  final List<String> seoKeywords;
}

bool _isRetryablePublishApiError(ApiException error) {
  final statusCode = error.statusCode;
  return statusCode == null ||
      statusCode == HttpStatus.requestTimeout ||
      statusCode == HttpStatus.tooManyRequests ||
      (statusCode >= 500 && statusCode < 600);
}

/// Shown when Next or Post is pressed while the connected channels are still
/// being checked.
const _waitingForConnectionsMessage =
    'กำลังตรวจสอบช่องทางที่เชื่อมต่อ กรุณารอสักครู่';

class UploaderScreen extends StatefulWidget {
  const UploaderScreen({
    super.key,
    this.loadSubscription,
    this.loadCaptionQuota,
    this.loadPostQuota,
    this.resyncRevenueCatSubscription,
    this.enableRevenueCatBilling = AppConfig.enableRevenueCatBilling,
    this.captionWritingStyleStore,
    this.captionTierStore = const SharedPreferencesCaptionTierStore(),
    this.aiCaptionConsentStore,
    this.captionSettingsGuideStore,
    this.platformPublishDefaultsStore =
        const SharedPreferencesPlatformPublishDefaultsStore(),
    this.channelPresetApi,
    this.generateCaption,
    this.generateRealClipCaption,
    this.cancelRealClipCaption,
    this.pickVideo,
    this.pickClip,
    this.createUpload,
    this.uploadVideoFile,
    this.createPost,
    this.recoverPostSubmission,
    this.checkPlatformDailyLimits,
    this.checkPublishingReadiness,
    this.loadSocialConnections,
    this.loadSocialPublishingReadiness,
    this.probePublishMedia,
    this.readVideoMetadata,
    this.loadTikTokPublishingOptions,
    this.loadTikTokDurationOptions,
    this.loadTikTokAccountOptions,
    this.onScheduledPostCreated,
    this.onPostAccepted,
    this.onPublishFinished,
    this.onViewPost,
    this.analytics,
    this.watermarkVideo,
    this.prepareTikTokVideo,
    this.segmentClip,
    this.trimFrameSource,
    this.openCoverEditor,
    this.enableClipEditor = false,
    this.openClipEditor,
    this.coverImageProcessor,
    this.draftStore,
    this.initialDraftId,
    this.clipGroupEditor = false,
    this.clipGroupAccountSet,
    this.clipGroupEditorStep = 1,
    this.clipGroupOwnerSession,
    this.clipGroupSharedCaptionController,
    this.clipGroupCaptionContext,
    this.onClipGroupCaptionBusyChanged,
    this.onClipGroupCaptionContextChanged,
    this.validateClipGroupCaptionContext,
    this.clipGroupCaptionEnabled = true,
    this.beforeClipGroupMemberSave,
    this.initialScheduleDate,
    this.initialAccountSet,
    this.initialCaption,
    this.initialPlatformApiValues = const {},
    this.initialPlatformSettings,
    this.now = DateTime.now,
    this.extractFrames,
    this.extractCaptionAudio,
    this.extractCaptionVisualProxy,
    this.extractCancellableCaptionVisualProxy,
    this.growthToolSettingsStore =
        const SharedPreferencesGrowthToolSettingsStore(),
    this.initialVideoPath,
    this.initialVideoName,
    this.initialVideoSizeBytes,
    this.initialVideoWidth,
    this.initialVideoHeight,
    this.initialVideoDurationSeconds,
    this.fullScreen = false,
    this.verifyPhone,
    this.openPaywall,
  });

  final UploaderSubscriptionLoader? loadSubscription;
  final UploaderCaptionQuotaLoader? loadCaptionQuota;
  final UploaderSubscriptionLoader? loadPostQuota;
  final UploaderSubscriptionResync? resyncRevenueCatSubscription;
  final bool enableRevenueCatBilling;
  /// Where the AI caption writing style is kept; null keeps it with the
  /// account (and offline on this phone).
  final CaptionWritingStyleStore? captionWritingStyleStore;

  /// Remembers the last AI caption mode per account on this device.
  final CaptionTierStore captionTierStore;

  /// Remembers that the seller agreed to send clip data to the external AI
  /// providers. Null uses the device preferences.
  final AiCaptionConsentStore? aiCaptionConsentStore;

  /// Remembers that the account opened the AI caption settings from the
  /// caption step's first-visit guide. Null uses the device preferences.
  final CaptionSettingsGuideStore? captionSettingsGuideStore;
  final PlatformPublishDefaultsStore platformPublishDefaultsStore;

  /// The account's saved channel presets. Null uses the API client.
  final ChannelPresetApi? channelPresetApi;
  final UploaderCaptionGenerator? generateCaption;
  final UploaderRealClipCaptionGenerator? generateRealClipCaption;

  /// Asks the server to stop a running AI caption. Null uses the API client.
  final UploaderRealClipCaptionCanceller? cancelRealClipCaption;
  final UploaderVideoPicker? pickVideo;

  /// Picks a clip that shows at once and copies into the app afterwards.
  /// Null uses the Android clip picker on Android when [pickVideo] is
  /// also null, else [pickVideo].
  final UploaderClipPicker? pickClip;
  final UploaderUploadCreator? createUpload;
  final UploaderVideoUploader? uploadVideoFile;
  final UploaderPostCreator? createPost;
  final UploaderPostRecovery? recoverPostSubmission;

  /// Checks the platforms' daily limits before a clip set or per-channel
  /// posts are created. Null uses the API client, except when [createPost]
  /// is injected (tests), where the check is skipped.
  final UploaderDailyLimitCheck? checkPlatformDailyLimits;
  final UploaderPublishingReadinessChecker? checkPublishingReadiness;
  final UploaderConnectionsLoader? loadSocialConnections;
  final UploaderSocialReadinessLoader? loadSocialPublishingReadiness;
  final PublishMediaProbe? probePublishMedia;
  final VideoMetadataReader? readVideoMetadata;
  final UploaderTikTokOptionsLoader? loadTikTokPublishingOptions;
  // Read-only capability lookup, separate from the Direct Post consent flow.
  final UploaderTikTokOptionsLoader? loadTikTokDurationOptions;

  /// Used instead of the two loaders above while the post goes to an
  /// account set other than the primary one.
  final UploaderTikTokAccountOptionsLoader? loadTikTokAccountOptions;
  final UploaderScheduledPostCreated? onScheduledPostCreated;
  /// Called when the API accepts a post, whether it sends now or later.
  final ValueChanged<QueuedPostResult>? onPostAccepted;
  final VoidCallback? onPublishFinished;
  final ValueChanged<String>? onViewPost;
  final PostDeeAnalytics? analytics;
  final UploaderWatermarkVideoProcessor? watermarkVideo;
  final UploaderTikTokVideoPreparer? prepareTikTokVideo;
  final UploaderClipSegmenter? segmentClip;

  /// Stills for the trimmer's frame strip; null reads them with FFmpeg.
  final VideoTrimFrameSource? trimFrameSource;
  final UploaderCoverEditorLauncher? openCoverEditor;

  /// Shows "ตัดต่อคลิป" on the clip step and opens the clip editor right
  /// after a clip is picked. Off for embedded composers and most tests.
  final bool enableClipEditor;

  /// Opens the clip editor; null uses [showClipEditor].
  final UploaderClipEditorLauncher? openClipEditor;
  final CoverImageProcessor? coverImageProcessor;
  final PublishDraftStore? draftStore;
  // Resume a persisted draft by reloading it from the current owner's store.
  // An explicitly handed-over clip takes precedence over this request.
  final String? initialDraftId;
  final bool clipGroupEditor;

  /// The account set a clip group posts to; a clip-group member editor shows
  /// that set's channels and cannot change it.
  final int? clipGroupAccountSet;
  final int clipGroupEditorStep;
  final AuthSessionBinding? clipGroupOwnerSession;
  final TextEditingController? clipGroupSharedCaptionController;
  final ClipGroupCaptionContext? clipGroupCaptionContext;
  final ValueChanged<bool>? onClipGroupCaptionBusyChanged;
  final ValueChanged<ClipGroupCaptionContext>?
      onClipGroupCaptionContextChanged;
  final Future<bool> Function()? validateClipGroupCaptionContext;
  final bool clipGroupCaptionEnabled;
  final Future<void> Function(String draftId, String caption)?
      beforeClipGroupMemberSave;

  // A local day chosen in Calendar. It remains a suggestion until the seller
  // enables scheduling and the existing entitlement check succeeds.
  final DateTime? initialScheduleDate;

  /// The account set shown in Calendar when it opened this composer. The
  /// post starts on it while it may post (else on the primary set, as
  /// always); the account picker can still change it. A clip-group member
  /// keeps its group's [clipGroupAccountSet].
  final int? initialAccountSet;

  /// New attempt content only. No previous upload, schedule or receipt is reused.
  /// Ignored when opening an existing draft or a clip-group member.
  final String? initialCaption;
  final Set<String> initialPlatformApiValues;
  final PlatformPublishSettings? initialPlatformSettings;

  // Wall clock used to reject schedules in the past. Injectable so tests can
  // pin "now" instead of depending on the real time of day.
  final DateTime Function() now;

  // Extracts still frames from the clip for AI captions on every paid plan (Gemini "sees"
  // them). Injectable so tests don't touch the native FFmpeg plugin.
  final UploaderClipFrameExtractor? extractFrames;

  // Extracts the clip's audio so AI captions upload a small M4A instead of the
  // whole video. Injectable so tests don't touch the native FFmpeg plugin.
  final UploaderAudioExtractor? extractCaptionAudio;
  final UploaderCaptionVisualProxyExtractor? extractCaptionVisualProxy;
  // Wins over [extractCaptionVisualProxy]; tests use it to see the preview
  // encode cancelled.
  final UploaderCancellableCaptionVisualProxyExtractor?
      extractCancellableCaptionVisualProxy;
  final PostDeeGrowthToolSettingsStore growthToolSettingsStore;

  // Pre-fills the screen with an already-on-device clip (e.g. the editor's
  // rendered output) so the user can post it without re-picking from gallery.
  final String? initialVideoPath;
  final String? initialVideoName;
  final int? initialVideoSizeBytes;
  final int? initialVideoWidth;
  final int? initialVideoHeight;
  final double? initialVideoDurationSeconds;
  final bool fullScreen;

  // Opens phone verification from the posting checklist. Without it, the
  // checklist points the seller to the Account tab instead.
  final Future<void> Function(BuildContext context)? verifyPhone;

  // Opens the package screen when a plan without AI captions asks for one.
  // Injectable so tests do not reach the real store.
  final Future<void> Function(BuildContext context)? openPaywall;

  @override
  State<UploaderScreen> createState() => _UploaderScreenState();
}

class _UploaderScreenState extends State<UploaderScreen>
    with WidgetsBindingObserver {
  final _apiClient = PostDeeApiClient();
  PostDeeAnalytics get _analytics =>
      widget.analytics ?? PostDeeAnalytics.instance;
  late TextEditingController _captionController;
  bool _ownsCaptionController = true;
  bool _clipGroupCaptionSourceReady = false;
  bool _clipGroupCaptionContextInvalid = false;
  bool _clipGroupCaptionNotificationPending = false;
  bool _isOpeningClipGroupCaptionStyle = false;
  int _clipGroupCaptionStyleLoads = 0;
  bool? _lastClipGroupCaptionBusy;
  ClipGroupCaptionContext? _lastClipGroupCaptionContext;
  final _captionFocusNode = FocusNode();
  final _captionAnchorKey = GlobalKey();
  final _captionCategoryAnchorKey = GlobalKey();
  SocialPlatform _captionEditingPlatform = SocialPlatform.tiktok;
  BuildContext? _captionControlsSheetContext;
  bool _captionControlsOpen = false;
  // First-visit guide to the AI caption settings button. Null while the
  // account's answer is loading; a failed read counts as seen.
  final _captionGuideLink = LayerLink();
  final _captionGuideTargetKey = GlobalKey();
  String? _captionGuideOwner;
  bool? _captionGuideSeen;
  final _captionSettingsChanges = ValueNotifier<int>(0);
  bool _captionPreparationRequested = false;
  final _platformValidationAnchors = {
    for (final platform in SocialPlatform.values) platform: GlobalKey(),
  };
  SocialPlatform? _platformValidationTarget;
  ({String postId, String draftId, AuthSessionBinding session})? _recoveredPost;
  final _fileNameController = TextEditingController();
  final _localFilePathController = TextEditingController();
  final _sizeBytesController = TextEditingController();
  final _widthController = TextEditingController();
  final _heightController = TextEditingController();
  final _scheduledAtController = TextEditingController();
  final _aiGuidanceController = TextEditingController();
  final _formScrollController = ScrollController();
  DateTime? _selectedScheduleDate;
  TimeOfDay? _selectedScheduleTime;
  // Each channel's own time, sent as separate posts; see
  // uploader_separate_schedule.dart.
  bool _separateSchedule = false;
  PlatformSchedulePlan _schedulePlan = const PlatformSchedulePlan();
  final List<QueuedPostResult> _separatePostsThisFlow = [];

  /// A file of the current publishing screen's send (each separate channel
  /// post included) was made without the HDR-to-SDR colour conversion, so
  /// the done view says the post may look paler.
  bool _hdrToneMapSkippedThisFlow = false;

  /// The files a failed send prepared, kept between attempts so "Try again"
  /// does not prepare them from the start (see [_KeptPublishPreparation]).
  _KeptPublishPreparation? _keptPublishPreparation;
  void _noteHdrToneMapSkipped(bool skipped) {
    if (skipped) _hdrToneMapSkippedThisFlow = true;
  }

  String? _readHdrDoneNote() =>
      _hdrToneMapSkippedThisFlow ? publishHdrToneMapSkippedNote : null;

  void _updateSeparateScheduleState(VoidCallback update) {
    if (mounted) setState(update);
  }

  // Per-channel trimmed parts; see uploader_channel_trim.dart.
  ChannelTrimPlan _channelTrimPlan = ChannelTrimPlan.empty;
  // A trim sheet or the trimmer is open; see uploader_trim_flow.dart.
  bool _channelTrimFlowOpen = false;
  void _updateChannelTrimState(VoidCallback update) {
    if (mounted) setState(update);
  }

  void _updateAccountSetState(VoidCallback update) {
    if (mounted) setState(update);
  }

  final Set<SocialPlatform> _selectedPlatforms = {};
  final Set<SocialPlatform> _draftUnavailablePlatforms = {};
  // The unconnected draft channels Next was refused for on the channels
  // step; cleared whenever the step changes.
  Set<SocialPlatform>? _draftUnavailableBlockedPlatforms;
  final _draftUnavailableNoticeAnchor = GlobalKey();
  final Set<SocialPlatform> _connectedPlatforms = {};
  final Map<SocialPlatform, SocialConnectionResult> _connectionDetails = {};
  final Map<SocialPlatform, SocialPublishingConnectionReadiness>
      _channelReadiness = {};
  bool _channelReadinessSupported = false;
  String? _channelReadinessError;
  // The last connections and readiness answers with every account set, and
  // the set this post goes to (null: the primary set). The maps above always
  // describe that one set; see uploader_account_sets.dart.
  List<SocialConnectionResult> _loadedConnections = const [];
  List<SocialPublishingConnectionReadiness>? _loadedReadiness;
  String? _readinessLoadError;
  late int? _chosenAccountSet =
      widget.clipGroupAccountSet ?? widget.initialAccountSet;
  PlatformPublishSettings _platformSettings = const PlatformPublishSettings();
  bool _platformSettingsFromRestoredDraft = false;
  bool _postAgainNeedsFirstVideo = false;
  final Map<SocialPlatform, String> _savedPlatformSettingsBindings = {};
  bool _platformSettingsSheetOpen = false;
  bool _isLoadingPlatformDefaults = false;
  int _platformDefaultsLoadGeneration = 0;
  TikTokPublishingOptionsResult? _tikTokPublishingOptions;
  // Settings that asked for TikTok Direct Post were switched to the TikTok
  // draft because the server has not opened Direct Post. Shown once, on the
  // TikTok channel row, until the member saves TikTok settings.
  bool _tikTokDirectPostSwitched = false;
  // Settings that asked for a Facebook Page draft were switched to publishing
  // on the Page because the server closed Page drafts. Shown on the Facebook
  // channel row until the member saves Facebook settings.
  bool _facebookPageDraftSwitched = false;
  // The TikTok sheet found Direct Post closed; refresh connections after it.
  bool _refreshConnectionsAfterTikTokSheet = false;
  int? _tikTokDurationLimitSeconds;
  AuthSessionBinding? _tikTokDurationSession;
  String? _tikTokDurationBinding;
  int _tikTokDurationRequest = 0;
  bool _isLoadingTikTokDuration = false;
  bool _tikTokDurationFailed = false;
  // The last account details read for the TikTok connection, so its settings
  // sheet can show choices at once. The sheet still loads the latest itself.
  ({
    TikTokPublishingOptionsResult options,
    AuthSessionBinding session,
    String binding,
    DateTime readAt
  })? _tikTokRecentOptions;
  int _tikTokIntentGeneration = 0;
  String? _tikTokTextSnapshot;
  String? _tikTokConsentedIntent;
  // Saved channel presets; see uploader_channel_presets.dart.
  List<ChannelPresetResult> _channelPresets = const [];
  int _channelPresetLimit = channelPresetDefaultLimit;
  String? _channelPresetsOwner;
  int _channelPresetsGeneration = 0;
  bool _channelPresetsLoading = false;
  bool _channelPresetsFailed = false;
  bool _channelPresetsUnsupported = false;
  bool _channelPresetBusy = false;
  // The last applied preset; its notice shows while the selection it made
  // is unchanged and the preset itself was not renamed, replaced or deleted.
  ({
    String id,
    String name,
    ChannelPresetPlan plan,
    Set<SocialPlatform> selection
  })? _channelPresetApplied;
  void _updateChannelPresetState(VoidCallback update) {
    if (mounted) setState(update);
  }

  void _handleChannelPresetOwnerChanged() {
    if (PostDeeAuthSessionStore.instance.session.stableUserId ==
        _channelPresetsOwner) {
      return;
    }
    unawaited(_loadChannelPresets());
  }

  bool _isSubmitting = false;
  bool _isRecoveringSubmission = false;
  bool _isPreparingReview = false;
  bool _isPreparingSubmission = false;
  bool _isPlanningClipSplit = false;
  int _clipSplitGeneration = 0;
  bool _isGeneratingCaption = false;
  // Set while the running AI caption can still be cancelled: from the tap
  // until its answer arrives. Closing it closes the caption request.
  _CaptionCancellation? _captionCancellation;
  // The open price warning for a Cancel; it closes when that caption ends.
  BuildContext? _captionCancelSheetContext;
  // A confirmed Cancel waiting for the server; the button reads "cancelling".
  _CaptionCancellation? _captionCancelInFlight;
  Timer? _captionQuotaRefreshTimer;
  CaptionQuotaResult? _captionQuota;
  bool _isLoadingCaptionQuota = false;
  bool _captionQuotaLoadFailed = false;
  int _captionQuotaRequestId = 0;
  late AuthSessionBinding _captionQuotaSession;
  SubscriptionStatusResult? _postQuota;
  bool _isLoadingPostQuota = false;
  bool _postQuotaLoadFailed = false;
  int _postQuotaRequestId = 0;
  String _postQuotaClipPath = '';
  bool _isLoadingConnections = true;
  int _connectionLoadGeneration = 0;
  String? _connectionsOwnerUserId;
  bool _appIsResumed = true;
  bool _isLoadingDrafts = true;
  bool _isRestoringInitialDraft = false;
  bool _initialDraftRestoreAttempted = false;
  String? _initialDraftOwnerUserId;
  bool _draftStoreAvailable = false;
  bool _isSavingDraft = false;
  bool _captionRequired = false;
  int _captionValidationGeneration = 0;
  int _captionRevealRevision = 0;
  int _draftFeedbackGeneration = 0;
  Timer? _draftSavedTimer;
  String? _draftSavedSnapshot;
  String? _draftSavedOwner;
  final Set<String> _blockedSubmissionDraftIds = {};
  String? _connectionsErrorMessage;
  // Next was refused because the connected channels could not be checked:
  // the channels step's status card turns into the error instead of the top
  // box repeating it. Cleared when the step changes or a new check starts.
  bool _connectionsErrorBlocked = false;
  String? _successMessage;
  String? _errorMessage;
  String? _aiCaptionErrorMessage;
  String? _aiCaptionFallbackMessage;
  // AI caption mode: the remembered choice, used only while the server
  // advertises an enabled Smart tier (otherwise Standard).
  String _captionTier = captionTierStandard;
  int _captionTierGeneration = 0;
  bool _smartPreviewFailed = false;
  String? _aiCaptionInfoMessage;
  String? _aiCaptionProgressMessage;
  // Set with the progress message; drives the caption field's wait art.
  AiCaptionWaitStage? _aiCaptionWaitStage;
  _CaptionPreparation? _captionPreparation;
  // The latest Smart preview encode. A new one waits for it, so two whole-clip
  // encodes never run side by side (a replaced one is cancelled first).
  Future<void> _captionPreviewEncode = Future<void>.value();

  String get _effectiveCaptionTier =>
      _captionQuota?.smartTierEnabled == true ? _captionTier : captionTierStandard;
  bool _captionNeedsReview = false;
  List<String> _aiCaptionSeoKeywords = const [];
  String? _selectedVideoName;
  double? _videoDurationSeconds;
  int _videoDurationReadGeneration = 0;
  bool _isReadingVideoDuration = false;
  Timer? _videoDurationReadTimer;
  Completer<VideoDimensions?>? _videoDurationReadResult;
  CoverEditorResult? _coverResult;
  List<PublishDraft> _drafts = const [];
  Map<String, ClipGroupDraft> _clipGroupRecords = const {};
  String? _activeDraftId;
  // True once a saved draft is opened (from Home or the Drafts list); a new
  // post that is saved for the first time keeps its "new post" title.
  bool _openedSavedDraft = false;
  DateTime? _activeDraftCreatedAt;
  bool? _activeDraftWatermarkEnabled;
  PublishDraftUploadedMedia? _activeDraftUploadedMedia;
  String? _activeClipGroupId;
  _ClipCaptionComposer? _clipCaptionComposer;
  bool _activeIsClipGroupSource = false;
  bool _isOpeningClipGroup = false;
  int _clipGroupRouteGeneration = 0;
  Future<void> Function(QueuedPostResult)? _clipGroupAcceptedCheckpoint;

  void _updateClipGroupState(VoidCallback update) {
    if (mounted) setState(update);
  }

  /// Every state change passes through the TikTok Direct Post check, so a
  /// Direct Post choice from any source (remembered defaults, a restored
  /// draft, "post again", a clip group) cannot outlive connections that say
  /// Direct Post is closed.
  @override
  void setState(VoidCallback fn) {
    super.setState(() {
      fn();
      _switchClosedTikTokDirectPost();
      _switchClosedFacebookPageDraft();
    });
  }

  /// Fails open, unlike TikTok Direct Post: only an explicit
  /// `pageDraftEnabled: false` on the Facebook connection closes Page drafts.
  bool get _facebookPageDraftAvailable =>
      _connectionDetails[SocialPlatform.facebookReels]?.pageDraftEnabled ??
      true;

  bool get _facebookPageDraftKnownClosed =>
      !_isLoadingConnections &&
      _connectionsErrorMessage == null &&
      _connectionsOwnerUserId ==
          PostDeeAuthSessionStore.instance.session.stableUserId &&
      !_facebookPageDraftAvailable;

  /// A Page-draft choice from any source (remembered defaults, a channel
  /// preset, a restored draft, "post again", a clip group) falls back to
  /// publishing on the Page while Page drafts are closed.
  void _switchClosedFacebookPageDraft() {
    if (!_facebookPageDraftKnownClosed) return;
    var switched = false;
    if (_platformSettings.facebookPublishMode ==
        FacebookPublishMode.pageDraft) {
      _platformSettings = _platformSettings.copyWith(
          facebookPublishMode: FacebookPublishMode.publish);
      switched = true;
    }
    final composer = _clipCaptionComposer;
    if (composer != null) {
      for (final item in composer.group.items.where(composer.editable)) {
        final settings = composer.settings[item.draftId];
        if (settings?.facebookPublishMode != FacebookPublishMode.pageDraft) {
          continue;
        }
        composer.settings[item.draftId] = settings!
            .copyWith(facebookPublishMode: FacebookPublishMode.publish);
        switched = true;
      }
    }
    if (switched) _facebookPageDraftSwitched = true;
  }

  /// Fails closed: a connected TikTok account without the server's explicit
  /// `directPostEnabled: true` cannot use Direct Post.
  bool get _tikTokDirectPostAvailable =>
      _connectionDetails[SocialPlatform.tiktok]?.directPostEnabled ?? false;

  bool get _tikTokDirectPostKnownClosed =>
      !_isLoadingConnections &&
      _connectionsErrorMessage == null &&
      _connectionsOwnerUserId ==
          PostDeeAuthSessionStore.instance.session.stableUserId &&
      _connectionDetails.containsKey(SocialPlatform.tiktok) &&
      !_tikTokDirectPostAvailable;

  void _switchClosedTikTokDirectPost() {
    if (!_tikTokDirectPostKnownClosed) return;
    var switched = false;
    if (_platformSettings.tiktokPublishMode == TikTokPublishMode.directPost) {
      _platformSettings = _platformSettings.copyWith(
          tiktokPublishMode: TikTokPublishMode.inboxDraft);
      _clearTikTokFreshness();
      switched = true;
    }
    final composer = _clipCaptionComposer;
    if (composer != null) {
      for (final item in composer.group.items.where(composer.editable)) {
        final settings = composer.settings[item.draftId];
        if (settings?.tiktokPublishMode != TikTokPublishMode.directPost) {
          continue;
        }
        composer.settings[item.draftId] = settings!.copyWith(
            tiktokPublishMode: TikTokPublishMode.inboxDraft,
            tiktokMusicUsageConfirmed: false,
            tiktokBrandedContentPolicyConfirmed: false,
            tiktokCreatorInfoRevision: null,
            tiktokVideoDurationSeconds: null);
        switched = true;
      }
    }
    if (switched) _tikTokDirectPostSwitched = true;
  }

  Map<SocialPlatform, String> get _tikTokDirectPostNotes => {
        if (_tikTokDirectPostSwitched && !_tikTokDirectPostAvailable)
          SocialPlatform.tiktok: tikTokDirectPostSwitchedMessage,
        if (_facebookPageDraftSwitched && !_facebookPageDraftAvailable)
          SocialPlatform.facebookReels: facebookPageDraftSwitchedMessage,
      };

  void _updateCaptionState(VoidCallback update) {
    if (mounted) setState(update);
  }

  bool get _isClipGroupSharedCaption =>
      widget.clipGroupSharedCaptionController != null;

  bool get _clipGroupCaptionOwned {
    final binding = widget.clipGroupOwnerSession;
    return widget.clipGroupEditor &&
        binding != null &&
        binding.isCurrent &&
        binding.userId != null &&
        binding.userId ==
            PostDeeAuthSessionStore.instance.session.stableUserId &&
        PostDeeAuthSessionStore.instance.session.isSignedIn;
  }

  bool get _clipGroupCaptionBusy =>
      _isLoadingDrafts ||
      _isRestoringInitialDraft ||
      _clipGroupCaptionStyleLoads > 0 ||
      _isOpeningClipGroupCaptionStyle ||
      _isGeneratingCaption ||
      _isChoosingCaption ||
      _isSavingCaptionStyle;

  void _queueClipGroupCaptionNotifications() {
    if (!_isClipGroupSharedCaption || _clipGroupCaptionNotificationPending) {
      return;
    }
    _clipGroupCaptionNotificationPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _clipGroupCaptionNotificationPending = false;
      if (!mounted || !_isClipGroupSharedCaption || !_clipGroupCaptionOwned) {
        return;
      }
      // Publish restored preferences before releasing the parent's controls.
      if (_clipGroupCaptionSourceReady) {
        final context = ClipGroupCaptionContext(
            aiGuidance: _aiGuidanceController.text,
            captionLanguage: _captionLanguage);
        if (context != _lastClipGroupCaptionContext) {
          _lastClipGroupCaptionContext = context;
          widget.onClipGroupCaptionContextChanged?.call(context);
        }
      }
      if (!mounted || !_clipGroupCaptionOwned) return;
      final busy = _clipGroupCaptionBusy;
      if (busy != _lastClipGroupCaptionBusy) {
        _lastClipGroupCaptionBusy = busy;
        widget.onClipGroupCaptionBusyChanged?.call(busy);
      }
    });
  }

  Future<bool> _validateInlineCaptionContext(
      bool Function() stillCurrent) async {
    if (_clipCaptionComposer != null) {
      return _validateComposerCaptionContext(stillCurrent);
    }
    if (!_isClipGroupSharedCaption) return true;
    if (!_clipGroupCaptionOwned || !stillCurrent()) return false;
    final validate = widget.validateClipGroupCaptionContext;
    if (validate == null) return true;
    var valid = false;
    try {
      valid = await validate();
    } catch (_) {/* A failed read cannot authorize a new AI operation. */}
    if (!mounted || !_clipGroupCaptionOwned || !stillCurrent()) return false;
    if (!valid) {
      setState(() {
        _clipGroupCaptionContextInvalid = true;
        _aiCaptionErrorMessage =
            'ข้อมูลชุดคลิปเปลี่ยนแล้ว ข้อความเดิมยังอยู่ กรุณาปิดแล้วเปิดชุดคลิปนี้อีกครั้ง';
      });
    }
    return valid;
  }

  void _closeCaptionSheet(BuildContext sheetContext) {
    if (!sheetContext.mounted) return;
    final route = ModalRoute.of(sheetContext);
    final navigator = route?.navigator;
    if (route == null || !route.isActive || navigator == null) return;
    // Settings can own a nested language/style sheet. Invalidating this
    // account or clip must dismiss that whole stack, not merely the top sheet.
    navigator.popUntil((candidate) => identical(candidate, route) || candidate.isFirst);
    if (route.isActive && !route.isFirst) navigator.removeRoute(route);
  }
  String? _resolvedDraftOwnerUserId;
  Future<PublishDraftStore?>? _draftStoreFuture;
  BuildContext? _draftSheetContext;
  int _draftLoadGeneration = 0;
  PostDeeStatusSheetData? _pendingStatusSheet;
  bool _pickVideoAfterStatus = false;
  // True while a picker is open. image_picker (iOS) also copies the clip into
  // the app before it answers, which can take seconds with nothing on screen,
  // so members tap again; a second picker request fails as "already active".
  // The Android clip picker answers at once and copies afterwards.
  bool _isPickingVideo = false;
  // True while the clip editor is open.
  bool _isOpeningClipEditor = false;
  // Deletes the working folder of the clip the editor made last, once a
  // newer clip replaces it.
  Future<void> Function()? _clipEditCleanup;
  // A clip the member just picked, shown while it copies into the app.
  // The form keeps the previous clip, if any, until the copy is done.
  PendingPickedClip? _preparingClip;
  String? _preparingThumbnailPath;
  // The picker's still of a picked clip, shown until FFmpeg's poster.
  ({String videoPath, String imagePath})? _pickedThumbnail;
  String? _pendingInlineError;
  String? _submissionInlineError;
  int _currentStep = 0;
  bool _allowExit = false;
  bool _isAskingToExit = false;
  String _savedFormSnapshot = '';
  CoverEditorResult? _videoPoster;
  int _posterGeneration = 0;
  int _captionGeneration = 0;
  String _captionLanguage = 'auto';
  bool _isChoosingCaption = false;
  CaptionWritingStyleProfile _captionWritingProfile =
      const CaptionWritingStyleProfile();
  String? _captionStyleOwner;
  int _captionStyleGeneration = 0;
  Future<void>? _captionStyleLoadFuture;
  late final CaptionWritingStyleStore _captionStyleStore =
      widget.captionWritingStyleStore ??
          AccountCaptionWritingStyleStore(
              api: PostDeeCaptionStyleMemoryApi(_apiClient));
  // The account set and caption language _captionWritingProfile belongs to.
  CaptionStyleSlot _captionStyleSlot = CaptionStyleSlot.initial;
  // A style save in progress, so Undo can wait for it instead of doing
  // nothing.
  Future<void>? _captionStyleSaveInFlight;
  bool _captionStyleLoaded = false;
  bool _isSavingCaptionStyle = false;
  String? _captionStyleError;
  BuildContext? _captionStyleSheetContext;
  BuildContext? _platformCaptionPreviewContext;
  _GeneratedCaptionResult? _latestGeneratedCaption;
  Map<SocialPlatform, String>? _platformCaptionsBeforeAi;
  Set<SocialPlatform> _platformCaptionUndoPlatforms = const {};
  bool _platformCaptionReviewBeforeAi = false;
  ({String text, bool needsReview, String? fallbackMessage, List<String> seoKeywords,
      String youtubeAiTitle})?
      _sharedCaptionBeforeAi;
  // The AI YouTube title before per-channel AI captions were applied, for undo.
  String _platformYoutubeAiTitleBeforeAi = '';
  String? _acceptedAiCaption;
  String? _acceptedAiCaptionOwner;
  String? _acceptedAiCaptionSource;
  // What AI wrote, kept for learning while the seller edits it: the shared
  // caption, or each channel's caption in per-channel mode. Unlike
  // _acceptedAiCaption, a per-channel edit does not clear it.
  _CaptionLearningBaseline? _captionLearningBaseline;
  // The example last learned from this clip, so going back and editing again
  // replaces it instead of filling the memory from one post.
  _LearnedCaptionEdit? _lastLearnedCaptionEdit;
  bool _requestedAutoWatermark = false;
  SubscriptionStatusResult? _scheduleSubscription;
  bool _isLoadingScheduleSubscription = false;

  static const _wizardStepTitles = [
    'เลือกคลิป',
    'เขียนแคปชั่น',
    'เลือกช่องทาง',
    'ตรวจทาน',
  ];

  String _wizardStepLabel(int step) =>
      'ขั้นตอนที่ ${step + 1} จาก 4 · ${_wizardStepTitles[step]}';

  PlatformPublishSettings get _resolvedPlatformSettings =>
      _platformSettings.resolvedForCaption(_captionController.text);

  String _effectiveCaption(SocialPlatform platform) => _platformSettings
      .effectiveCaption(platform, _captionController.text).trim();

  /// Warns, never blocks: Instagram's API documents no outcome for a caption
  /// above its five-hashtag cap.
  String? get _instagramHashtagWarning =>
      _selectedPlatforms.contains(SocialPlatform.instagramReels)
          ? instagramHashtagWarningText(
              context, _effectiveCaption(SocialPlatform.instagramReels))
          : null;

  bool get _hasAnyCaption => _platformSettings.usePlatformCaptions
      ? captionPlatforms.any((p) => _effectiveCaption(p).isNotEmpty)
      : _captionController.text.trim().isNotEmpty;

  String? _platformCaptionError(SocialPlatform platform) {
    final text = _effectiveCaption(platform);
    if (_captionRequired && text.isEmpty &&
        !(platform == SocialPlatform.youtubeShorts &&
            _platformSettings.youtubeTitle.trim().isNotEmpty)) {
      return 'เพิ่มแคปชั่นสำหรับช่องทางนี้';
    }
    if (platform == SocialPlatform.tiktok &&
        _platformSettings.tiktokPublishMode == TikTokPublishMode.directPost &&
        text.length > 2200) {
      return 'แคปชั่น TikTok ต้องไม่เกิน 2,200 ตัวอักษร';
    }
    return validatePlatformPublishPreflight(
        selectedPlatforms: {platform}, caption: text)?.message;
  }

  String _requestCaption(String shared, PlatformPublishSettings settings,
      Iterable<SocialPlatform> platforms) {
    if (!settings.usePlatformCaptions) return shared.trim();
    for (final platform in captionPlatforms.where(platforms.contains)) {
      final text = settings.effectiveCaption(platform, shared).trim();
      if (text.isNotEmpty) return text;
    }
    // YouTube can intentionally have only a title and an empty description.
    // Its compatibility summary must not expose the hidden shared draft.
    return '';
  }

  String? get _captionLimitError {
    if (_platformSettings.usePlatformCaptions) {
      for (final platform in _selectedPlatforms) {
        final error = _platformCaptionError(platform);
        if (error != null) return error;
      }
      return null;
    }
    final caption = _captionController.text.trim();
    if (_selectedPlatforms.contains(SocialPlatform.tiktok) &&
        _platformSettings.tiktokPublishMode == TikTokPublishMode.directPost &&
        caption.length > 2200) {
      return 'แคปชั่น TikTok ต้องไม่เกิน 2,200 ตัวอักษร';
    }
    return validatePlatformPublishPreflight(
            selectedPlatforms: _selectedPlatforms, caption: caption)
        ?.message;
  }

  String? _postTextValidationError() {
    if (_platformSettings.usePlatformCaptions) {
      for (final platform in _selectedPlatforms) {
        if (_effectiveCaption(platform).isEmpty &&
            !(platform == SocialPlatform.youtubeShorts &&
                _platformSettings.youtubeTitle.trim().isNotEmpty)) {
          return 'เพิ่มแคปชั่น ${platform.label} ก่อนโพสต์';
        }
      }
      return _captionLimitError;
    }
    if (_captionController.text.trim().isNotEmpty) return _captionLimitError;
    if (_selectedPlatforms.length == 1 &&
        _selectedPlatforms.contains(SocialPlatform.youtubeShorts)) {
      return _platformSettings.youtubeTitle.trim().isNotEmpty
          ? null
          : 'เพิ่มแคปชั่นหรือชื่อคลิป YouTube ก่อนโพสต์';
    }
    return 'เพิ่มแคปชั่นก่อนโพสต์';
  }

  bool get _destinationsReady =>
      publishReviewCanConfirm(
        platforms: _selectedPlatforms.toList(),
        platformSettings: _resolvedPlatformSettings,
        connectionDisplayNames: _reviewIdentities,
        scheduledAt: _readScheduledAt(),
        platformScheduledAt: _separateScheduledAt,
      ) &&
      _separateHasChannelToSend &&
      !_isLoadingConnections &&
      _connectionsErrorMessage == null &&
      _selectedReadinessIssue == null &&
      _selectedDurationProblem == null &&
      _draftUnavailablePlatforms.isEmpty;

  /// [tikTokMode] checks TikTok as if it used that send mode (a preset about
  /// to be applied); null uses the post's current mode.
  PublishPreflightProblem? _durationProblem(SocialPlatform platform,
          {TikTokPublishMode? tikTokMode}) =>
      validatePlatformVideoDuration(
        platform: platform,
        // A channel with a chosen part is sent only that part.
        durationSeconds:
            _channelTrimRangeFor(platform, tikTokMode: tikTokMode)
                    ?.durationSeconds ??
                _videoDurationSeconds,
        tikTokMaxDurationSeconds:
            (tikTokMode ?? _platformSettings.tiktokPublishMode) ==
                    TikTokPublishMode.directPost
                ? _tikTokGuideMaximum
                : null,
      );

  PublishPreflightProblem? get _selectedDurationProblem {
    for (final platform
        in SocialPlatform.values.where(_selectedPlatforms.contains)) {
      final problem = _durationProblem(platform);
      if (problem != null) return problem;
    }
    return null;
  }

  Map<SocialPlatform, String> get _durationWarnings => {
        for (final platform
            in SocialPlatform.values.where(_connectedPlatforms.contains))
          if (_durationProblem(platform) case final problem?)
            platform: '${problem.message} จึงโพสต์ช่องทางนี้ไม่ได้',
      };

  // Source metadata is an early hint. The exact outgoing file is checked again
  // after preparation, before any remote upload.
  void _setVideoDuration(double? seconds) {
    _videoDurationReadGeneration++;
    _cancelVideoDurationRead();
    _videoDurationSeconds = seconds != null && seconds.isFinite && seconds > 0
        ? seconds
        : null;
    _isReadingVideoDuration = false;
  }

  void _cancelVideoDurationRead() {
    _videoDurationReadTimer?.cancel();
    _videoDurationReadTimer = null;
    final result = _videoDurationReadResult;
    _videoDurationReadResult = null;
    if (result != null && !result.isCompleted) result.complete(null);
  }

  Future<void> _readSelectedVideoDuration() async {
    final path = _localFilePathController.text.trim();
    if (path.isEmpty || _videoDurationSeconds != null) return;
    if (widget.readVideoMetadata == null &&
        !Platform.isAndroid && !Platform.isIOS) {
      return;
    }
    final generation = ++_videoDurationReadGeneration;
    _cancelVideoDurationRead();
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    final result = Completer<VideoDimensions?>();
    _videoDurationReadResult = result;
    _videoDurationReadTimer = Timer(const Duration(seconds: 15), () {
      if (!result.isCompleted) result.complete(null);
    });
    setState(() => _isReadingVideoDuration = true);
    final readMetadata =
        widget.readVideoMetadata ?? const FfmpegVideoMetadataReader().call;
    unawaited(Future<VideoDimensions?>.sync(() => readMetadata(path))
        .then<void>((metadata) {
      if (!result.isCompleted) result.complete(metadata);
    }, onError: (Object _, StackTrace __) {
      if (!result.isCompleted) result.complete(null);
    }));
    final metadata = await result.future;
    if (identical(_videoDurationReadResult, result)) {
      _cancelVideoDurationRead();
    }
    if (!mounted ||
        generation != _videoDurationReadGeneration ||
        owner != PostDeeAuthSessionStore.instance.session.stableUserId) {
      return;
    }
    final seconds = metadata?.durationSeconds;
    setState(() {
      _videoDurationSeconds = seconds != null && seconds.isFinite && seconds > 0
          ? seconds
          : null;
      _isReadingVideoDuration = false;
    });
  }

  String _durationClock(double seconds) {
    final total = seconds.ceil();
    return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
  }

  /// "Reading the clip length..." or "could not read it yet", under the
  /// clip details; empty once the length is known.
  Widget _buildDurationStatus() =>
      _videoDurationSeconds == null && _localFilePathController.text.isNotEmpty
          ? Align(
              alignment: Alignment.center,
              child: UploaderText(
                _isReadingVideoDuration
                    ? 'กำลังอ่านความยาวคลิป...'
                    : 'ยังอ่านความยาวคลิปไม่ได้ จะตรวจซ้ำก่อนส่ง',
                key: const ValueKey('uploader-duration-status'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            )
          : const SizedBox.shrink();

  /// The length warnings, and with [includeStatus] the "reading the length"
  /// line before them. The clip step shows that line with the clip details
  /// and the warnings after the clip buttons.
  Widget _buildDurationWarnings({bool includeStatus = true}) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (includeStatus &&
              _videoDurationSeconds == null &&
              _localFilePathController.text.isNotEmpty)
            UploaderText(
              _isReadingVideoDuration
                  ? 'กำลังอ่านความยาวคลิป...'
                  : 'ยังอ่านความยาวคลิปไม่ได้ จะตรวจซ้ำก่อนส่ง',
              key: const ValueKey('uploader-duration-status'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          for (final entry in _durationWarnings.entries)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Semantics(
                liveRegion: true,
                child: PostDeeNotice(
                  key: ValueKey('uploader-duration-warning-${entry.key.apiValue}'),
                  message: localizeUploaderMessage(context, entry.value),
                  icon: Icons.timer_outlined,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          // A channel with a chosen part fits; say so instead of a warning.
          for (final entry in _channelTrimStatusLabels(context).entries)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: PostDeeNotice(
                key: ValueKey('uploader-duration-trimmed-${entry.key.apiValue}'),
                message: entry.value,
                icon: Icons.content_cut_rounded,
                color: AppTheme.successInk,
                subtle: true,
              ),
            ),
        ],
      );

  String? get _selectedReadinessIssue {
    if (_selectedPlatforms.isEmpty) return null;
    if (_channelReadinessError != null) return _channelReadinessError;
    if (!_channelReadinessSupported) return null;
    for (final platform in _selectedPlatforms) {
      final readiness = _channelReadiness[platform];
      if (readiness == null || readiness.blocksPublishing) {
        return '${publishReviewPlatformLabel(platform)}: '
            '${_channelReadinessLabel(readiness)}';
      }
    }
    return null;
  }

  Future<List<SocialPublishingConnectionReadiness>?>
      _fetchChannelReadiness() async {
    try {
      return await (widget.loadSocialPublishingReadiness ??
          _apiClient.loadSocialPublishingReadiness)();
    } on ApiException catch (error) {
      // Installed clients can still use an older API. Missing this additive
      // route proves no permissions; show an unverified connection instead.
      if (error.statusCode == HttpStatus.notFound) return null;
      rethrow;
    }
  }

  String _connectionBinding(SocialPlatform platform) {
    final connection = _connectionDetails[platform];
    return jsonEncode([
      connection?.connectionId,
      connection?.connectionRevision,
      connection?.connectedAt?.toIso8601String(),
      connection?.externalAccountId,
      connection?.displayName
    ]);
  }

  Future<void> _checkSelectedChannelReadiness(
      Set<SocialPlatform> platforms) async {
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    final generation = _connectionLoadGeneration;
    final bindings = {
      for (final platform in platforms) platform: _connectionBinding(platform)
    };
    final accountSet = _accountSetForRequest;
    final previous =
        Map<SocialPlatform, SocialPublishingConnectionReadiness>.of(
            _channelReadiness);
    final raw = await _fetchChannelReadiness();
    if (!mounted ||
        owner != PostDeeAuthSessionStore.instance.session.stableUserId ||
        generation != _connectionLoadGeneration ||
        accountSet != _accountSetForRequest ||
        platforms.any((p) => bindings[p] != _connectionBinding(p))) {
      throw const _PublishOwnerChangedException();
    }
    if (raw == null) {
      setState(() {
        _loadedReadiness = null;
        _readinessLoadError = null;
        _channelReadinessSupported = false;
        _channelReadinessError = null;
        _channelReadiness.clear();
      });
      return;
    }
    // Each channel is checked through the account set this post goes to.
    final values = _readinessForPostSet(raw);
    final checked = <SocialPlatform, SocialPublishingConnectionReadiness>{};
    for (final value in values) {
      final platform = _platformFromApiValue(value.platform);
      if (platform != null) checked[platform] = value;
    }
    for (final platform in platforms) {
      final value = checked[platform];
      final connection = _connectionDetails[platform];
      final priorRevision = previous[platform]?.connectionRevision;
      if ((value?.connectionId != null &&
              connection?.connectionId != null &&
              value!.connectionId != connection!.connectionId) ||
          (priorRevision != null &&
              value?.connectionRevision != priorRevision) ||
          (connection?.connectionRevision != null &&
              value?.connectionRevision != connection!.connectionRevision)) {
        throw ApiException(
            'บัญชี ${publishReviewPlatformLabel(platform)} เปลี่ยนแล้ว '
            'กรุณารีเฟรชช่องทางและตรวจทานใหม่',
            statusCode: 409,
            code: 'PUBLISHING_CONNECTION_CHANGED');
      }
    }
    setState(() {
      _loadedReadiness = raw;
      _readinessLoadError = null;
      _channelReadinessSupported = true;
      _channelReadinessError = null;
      _channelReadiness
        ..clear()
        ..addAll(checked);
    });
    for (final platform in platforms) {
      final value = checked[platform];
      if (value == null || value.blocksPublishing) {
        throw ApiException(
            '${publishReviewPlatformLabel(platform)}: '
            '${_channelReadinessLabel(value)}',
            statusCode: 409,
            code: 'SOCIAL_PUBLISHING_NOT_READY');
      }
    }
  }

  bool _isStepComplete(int step) {
    if (step >= _currentStep) return false;
    return switch (step) {
      0 => _localFilePathController.text.trim().isNotEmpty,
      1 => _clipCaptionComposer == null ? _hasAnyCaption : _composerHasCaption,
      2 => _clipCaptionComposer == null
          ? _destinationsReady : _composerDestinationsReady,
      _ => false,
    };
  }

  void _invalidateAiCaption({bool clearCaptionMetadata = true,
      bool clearPlatformUndo = true}) {
    _captionGeneration++;
    // Its answer would be discarded anyway. Seller actions asked first
    // (_confirmDiscardRunningCaption); for every other cause the closed
    // connection releases the credits.
    _abortAiCaptionRequest();
    _dismissCaptionCancelSheet();
    _captionCancelInFlight = null;
    final controlsContext = _captionControlsSheetContext;
    _captionControlsSheetContext = null;
    _captionControlsOpen = false;
    if (controlsContext != null && controlsContext.mounted) {
      _closeCaptionSheet(controlsContext);
    }
    if (clearPlatformUndo) {
      _platformCaptionsBeforeAi = null;
      _platformCaptionUndoPlatforms = const {};
      _sharedCaptionBeforeAi = null;
    }
    final previewContext = _platformCaptionPreviewContext;
    _platformCaptionPreviewContext = null;
    if (previewContext != null && previewContext.mounted) {
      _closeCaptionSheet(previewContext);
    }
    _isGeneratingCaption = false;
    _aiCaptionWaitStage = null;
    _isChoosingCaption = false;
    _clearCaptionLearningBaseline();
    _clearCaptionValidation();
    _clearDraftSavedFeedback();
    if (clearCaptionMetadata) {
      _aiCaptionFallbackMessage = null;
      _aiCaptionSeoKeywords = const [];
    }
  }

  bool get _aiCaptionReady =>
      !_isGeneratingCaption &&
      _acceptedAiCaption != null &&
      _acceptedAiCaption == (_platformSettings.usePlatformCaptions
          ? jsonEncode(_platformSettings.platformCaptions.map(
              (key, value) => MapEntry(key.apiValue, value)))
          : _captionController.text) &&
      _acceptedAiCaptionSource == _localFilePathController.text &&
      _acceptedAiCaptionOwner ==
          PostDeeAuthSessionStore.instance.session.stableUserId;

  bool get _draftSavedFeedback =>
      _draftSavedSnapshot != null &&
      _draftSavedSnapshot == _formSnapshot &&
      _draftSavedOwner == PostDeeAuthSessionStore.instance.session.stableUserId;

  void _clearCaptionValidation() {
    _captionRequired = false;
    _captionValidationGeneration++;
  }

  void _clearDraftSavedFeedback() {
    _draftFeedbackGeneration++;
    _draftSavedTimer?.cancel();
    _draftSavedTimer = null;
    _draftSavedSnapshot = null;
    _draftSavedOwner = null;
  }

  void _handleFeedbackTextChanged() {
    if (!mounted) return;
    setState(() {
      final textSnapshot = jsonEncode([
        _captionController.text,
        _aiGuidanceController.text,
        _localFilePathController.text,
        _scheduledAtController.text
      ]);
      if (textSnapshot != _tikTokTextSnapshot &&
          !_isSavingDraft &&
          !_isSubmitting &&
          !_isRestoringInitialDraft) {
        _clearTikTokFreshness();
      }
      _tikTokTextSnapshot = textSnapshot;
      if (_captionRequired && _captionController.text.trim().isNotEmpty) {
        _clearCaptionValidation();
        if (_errorMessage == 'เพิ่มแคปชั่นก่อนโพสต์') _errorMessage = null;
      }
      if (_draftSavedSnapshot != null && !_draftSavedFeedback) {
        _clearDraftSavedFeedback();
      }
    });
  }

  String _tikTokConnectionBinding() {
    final connection = _connectionDetails[SocialPlatform.tiktok];
    return jsonEncode([
      connection?.connectionId,
      connection?.connectionRevision,
      connection?.externalAccountId,
      connection?.connectedAt?.toUtc().toIso8601String()
    ]);
  }

  String get _tikTokConsentIntent => jsonEncode([
        _effectiveCaption(SocialPlatform.tiktok),
        _localFilePathController.text,
        _tikTokIntentScheduleText,
        _coverResult?.localImagePath,
        _activeDraftWatermarkEnabled ?? _requestedAutoWatermark,
        (_selectedPlatforms.map((p) => p.apiValue).toList()..sort()),
        _platformSettings.tiktokPublishMode.name,
        _platformSettings.tiktokPrivacyLevel?.apiValue,
        _platformSettings.tiktokAllowComment,
        _platformSettings.tiktokAllowDuet,
        _platformSettings.tiktokAllowStitch,
        _platformSettings.tiktokBrandContentToggle,
        _platformSettings.tiktokBrandOrganicToggle,
        _platformSettings.tiktokIsAigc,
        // TikTok's consent covers the part TikTok is sent, read the way the
        // send reads it (a saved Direct Post part counts while the account
        // limit is unknown).
        if (_channelTrimSendRangesFor(
                {SocialPlatform.tiktok})[SocialPlatform.tiktok]
            case final range?)
          range.toJson(),
      ]);

  void _clearTikTokFreshness() {
    _tikTokIntentGeneration++;
    _tikTokPublishingOptions = null;
    _tikTokConsentedIntent = null;
    _platformSettings = _platformSettings.copyWith(
        tiktokMusicUsageConfirmed: false,
        tiktokBrandedContentPolicyConfirmed: false,
        tiktokCreatorInfoRevision: null,
        tiktokVideoDurationSeconds: null);
  }

  bool get _tikTokDurationConnected =>
      PostDeeAuthSessionStore.instance.session.isSignedIn &&
      !_isLoadingConnections &&
      _connectionsErrorMessage == null &&
      _connectionsOwnerUserId ==
          PostDeeAuthSessionStore.instance.session.stableUserId &&
      _connectedPlatforms.contains(SocialPlatform.tiktok);

  int? get _tikTokGuideMaximum {
    if (!_tikTokDurationConnected) return null;
    if (_tikTokDurationSession?.isCurrent != true ||
        _tikTokDurationBinding != _tikTokConnectionBinding()) {
      return null;
    }
    return _tikTokDurationLimitSeconds;
  }

  void _recordTikTokDurationLimit(TikTokPublishingOptionsResult options,
      AuthSessionBinding session, String binding) {
    _tikTokDurationRequest++;
    _tikTokDurationLimitSeconds = options.creatorInfo.maxVideoPostDurationSec > 0
        ? options.creatorInfo.maxVideoPostDurationSec : null;
    _tikTokDurationSession = session;
    _tikTokDurationBinding = binding;
    _isLoadingTikTokDuration = false;
    _tikTokDurationFailed = _tikTokDurationLimitSeconds == null;
    _tikTokRecentOptions = (
      options: options,
      session: session,
      binding: binding,
      readAt: widget.now()
    );
  }

  void _clearTikTokDurationLimit() {
    _tikTokDurationRequest++;
    _tikTokDurationLimitSeconds = null;
    _tikTokDurationSession = null;
    _tikTokDurationBinding = null;
    _isLoadingTikTokDuration = false;
    _tikTokDurationFailed = false;
    _tikTokRecentOptions = null;
  }

  /// How long recently read TikTok account details may be shown while the
  /// settings sheet loads the latest. Save always waits for the latest.
  static const _tikTokRecentOptionsLifetime = Duration(minutes: 30);

  /// Recent account details for the TikTok connection on screen now, or null
  /// when the account, owner or connection changed or the copy is too old.
  TikTokPublishingOptionsResult? get _reusableTikTokOptions {
    final recent = _tikTokRecentOptions;
    final connection = _connectionDetails[SocialPlatform.tiktok];
    if (recent == null ||
        !_tikTokDurationConnected ||
        !_tikTokDirectPostAvailable ||
        !recent.session.isCurrent ||
        recent.binding != _tikTokConnectionBinding() ||
        recent.options.connectionId != connection?.connectionId ||
        recent.options.creatorInfoRevision != connection?.connectionRevision) {
      return null;
    }
    final age = widget.now().difference(recent.readAt);
    if (age.isNegative || age > _tikTokRecentOptionsLifetime) return null;
    return recent.options;
  }

  Future<void> _loadTikTokDurationLimit() async {
    // The account limit is a Direct Post option; while Direct Post is closed
    // the server refuses it, and a retry could never succeed.
    if (!_tikTokDurationConnected || !_tikTokDirectPostAvailable) return;
    final session = PostDeeAuthSessionStore.instance.captureSession();
    final binding = _tikTokConnectionBinding();
    final connectionGeneration = _connectionLoadGeneration;
    final connection = _connectionDetails[SocialPlatform.tiktok];
    final request = ++_tikTokDurationRequest;
    bool isCurrent() => mounted && session.isCurrent &&
        request == _tikTokDurationRequest &&
        connectionGeneration == _connectionLoadGeneration &&
        _tikTokDurationConnected && binding == _tikTokConnectionBinding();
    setState(() {
      _tikTokDurationLimitSeconds = null;
      _tikTokDurationSession = null;
      _tikTokDurationBinding = null;
      _isLoadingTikTokDuration = true;
      _tikTokDurationFailed = false;
    });
    try {
      if (connection?.connectionId?.trim().isNotEmpty != true ||
          connection?.connectionRevision?.trim().isNotEmpty != true) {
        throw _tikTokOptionsChanged();
      }
      final client = PostDeeApiClient(
          authHeaders: PostDeeApiAuthHeaders(sessionBinding: session));
      final setConnectionId = _tikTokAccountSetConnectionId;
      final UploaderTikTokOptionsLoader loader = setConnectionId == null
          ? widget.loadTikTokDurationOptions ?? client.loadTikTokPublishingOptions
          : () => (widget.loadTikTokAccountOptions ??
                  (id) => client.loadTikTokPublishingOptions(connectionId: id))(
              setConnectionId);
      final options = await loader().timeout(const Duration(seconds: 10));
      if (!isCurrent()) return;
      if (options.connectionId != connection!.connectionId ||
          options.creatorInfoRevision != connection.connectionRevision ||
          options.creatorInfo.maxVideoPostDurationSec <= 0) {
        throw _tikTokOptionsChanged();
      }
      setState(() {
        _recordTikTokDurationLimit(options, session, binding);
      });
    } catch (_) {
      if (!isCurrent()) return;
      setState(() {
        _isLoadingTikTokDuration = false;
        _tikTokDurationFailed = true;
      });
    }
  }

  Future<void> _retryTikTokDurationLimit() async {
    final connection = _connectionDetails[SocialPlatform.tiktok];
    if (connection?.connectionId?.trim().isNotEmpty != true ||
        connection?.connectionRevision?.trim().isNotEmpty != true) {
      await _loadConnections();
    } else {
      await _loadTikTokDurationLimit();
    }
  }

  ApiException _tikTokOptionsChanged() => const ApiException(
      'บัญชีหรือตัวเลือก TikTok เปลี่ยนแล้ว กรุณาเปิดการตั้งค่า TikTok และยืนยันอีกครั้ง',
      statusCode: 409,
      code: 'TIKTOK_PUBLISHING_OPTIONS_CHANGED');

  Future<TikTokPublishingOptionsResult> _loadBoundTikTokOptions() async {
    final session = PostDeeAuthSessionStore.instance.captureSession();
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    final binding = _tikTokConnectionBinding();
    final generation = _tikTokIntentGeneration;
    final connectionGeneration = _connectionLoadGeneration;
    final setConnectionId = _tikTokAccountSetConnectionId;
    final options = setConnectionId == null
        ? await (widget.loadTikTokPublishingOptions ??
            _apiClient.loadTikTokPublishingOptions)()
        : await (widget.loadTikTokAccountOptions ??
            (id) => _apiClient.loadTikTokPublishingOptions(connectionId: id))(
            setConnectionId);
    final connection = _connectionDetails[SocialPlatform.tiktok];
    if (!mounted ||
        !session.isCurrent ||
        owner != PostDeeAuthSessionStore.instance.session.stableUserId ||
        generation != _tikTokIntentGeneration ||
        connectionGeneration != _connectionLoadGeneration ||
        binding != _tikTokConnectionBinding() ||
        connection?.connectionId != options.connectionId ||
        connection?.connectionRevision != options.creatorInfoRevision) {
      throw _tikTokOptionsChanged();
    }
    setState(() => _recordTikTokDurationLimit(options, session, binding));
    return options;
  }

  Future<TikTokPublishingOptionsResult> _revalidateTikTokDirect(
      PlatformPublishSettings settings,
      {bool validateDuration = false}) async {
    if (_tikTokConsentedIntent != _tikTokConsentIntent ||
        _tikTokPublishingOptions?.creatorInfoRevision !=
            settings.tiktokCreatorInfoRevision) {
      throw _tikTokOptionsChanged();
    }
    late final TikTokPublishingOptionsResult options;
    try {
      options = await _loadBoundTikTokOptions();
    } catch (_) {
      if (mounted) setState(_clearTikTokFreshness);
      rethrow;
    }
    if (settings.tiktokCreatorInfoRevision != options.creatorInfoRevision) {
      if (mounted) setState(_clearTikTokFreshness);
      throw _tikTokOptionsChanged();
    }
    final error = settings.validateTikTokCreatorInfo(options.creatorInfo,
        validateDuration: validateDuration);
    if (error != null) {
      if (mounted) setState(_clearTikTokFreshness);
      throw ApiException(error,
          statusCode: 409, code: 'TIKTOK_PUBLISHING_OPTIONS_CHANGED');
    }
    _tikTokPublishingOptions = options;
    return options;
  }

  void _focusRequiredCaption() {
    final generation = ++_captionValidationGeneration;
    final source = _localFilePathController.text;
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          generation != _captionValidationGeneration ||
          !_captionRequired ||
          _currentStep != 1 ||
          _formBusy ||
          !_appIsResumed ||
          source != _localFilePathController.text ||
          owner != PostDeeAuthSessionStore.instance.session.stableUserId) {
        return;
      }
      _captionFocusNode.requestFocus();
      final anchor = _captionAnchorKey.currentContext;
      if (anchor != null) {
        unawaited(Scrollable.ensureVisible(anchor,
            alignment: 0.1,
            duration: _uploaderMotionAllowed(context, _appIsResumed)
                ? const Duration(milliseconds: 180)
                : Duration.zero,
            curve: Curves.easeOutCubic));
      }
    });
  }

  bool get _formBusy =>
      (_clipCaptionComposer != null && !_clipCaptionComposer!.owned) ||
      _composerReviewBusy ||
      (_isClipGroupSharedCaption &&
          (!widget.clipGroupCaptionEnabled ||
              !_clipGroupCaptionOwned || !_clipGroupCaptionSourceReady)) ||
      _isPlanningClipSplit ||
      _isRestoringInitialDraft ||
      _isSavingDraft ||
      _isSubmitting ||
      _isRecoveringSubmission ||
      _isPreparingReview ||
      _isPreparingSubmission ||
      _isLoadingPlatformDefaults ||
      _isLoadingScheduleSubscription;

  String get _formSnapshot => jsonEncode([
        _clipCaptionComposer?.snapshot,
        _localFilePathController.text,
        _captionController.text,
        _captionNeedsReview,
        _aiGuidanceController.text,
        _captionLanguage,
        _scheduledAtController.text,
        _separateScheduleSnapshot,
        ({..._selectedPlatforms, ..._draftUnavailablePlatforms}
            .map((p) => p.apiValue)
            .toList()
          ..sort()),
        _platformSettings.toDraftJson(),
        _activeDraftWatermarkEnabled,
        _coverResult?.localImagePath,
        if (_channelTrimPlanForDraft case final plan?) plan.toJson(),
      ]);

  Map<SocialPlatform, String> get _reviewIdentities {
    if (_isLoadingConnections ||
        _connectionsErrorMessage != null ||
        _connectionsOwnerUserId !=
            PostDeeAuthSessionStore.instance.session.stableUserId) {
      return const {};
    }
    final tikTokOptions = _tikTokPublishingOptions;
    return {
      for (final entry in _connectionDetails.entries)
        if (_socialConnectionIdentity(entry.value) case final name?)
          entry.key: name,
      if (_platformSettings.tiktokPublishMode == TikTokPublishMode.directPost &&
          tikTokOptions != null)
        SocialPlatform.tiktok: tikTokOptions.creatorInfo.creatorNickname,
    };
  }

  /// The clip's real shape (16:9, 9:16, 1:1, ... or its size), null when its
  /// size is unknown.
  String? get _videoAspectLabel {
    final width = _readPositiveInt(_widthController);
    final height = _readPositiveInt(_heightController);
    return width == null || height == null
        ? null
        : videoAspectLabel(width: width, height: height);
  }

  String? _videoMetadataLabel(BuildContext context) {
    final width = _readPositiveInt(_widthController);
    final height = _readPositiveInt(_heightController);
    final size = _readPositiveInt(_sizeBytesController);
    final parts = <String>[
      if (_videoDurationSeconds case final seconds?)
        uploaderText(context, '${_durationClock(seconds)} นาที',
            '${_durationClock(seconds)} min'),
      if (width != null && height != null) ...[
        '$width × $height px',
        if (namedVideoAspectRatio(width: width, height: height)
            case final ratio?)
          ratio,
      ],
      if (size != null)
        size >= 1024 * 1024
            ? '${(size / (1024 * 1024)).toStringAsFixed(1)} MB'
            : size >= 1024
                ? '${(size / 1024).toStringAsFixed(1)} KB'
                : uploaderText(context, '$size ไบต์',
                    '$size ${size == 1 ? 'byte' : 'bytes'}'),
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  Widget _buildVideoMetadata({TextAlign textAlign = TextAlign.left}) {
    final metadata = _videoMetadataLabel(context);
    return metadata == null
        ? const SizedBox.shrink()
        : Text(metadata,
            key: const ValueKey('uploader-video-metadata'),
            textAlign: textAlign,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: AppTheme.textSecondary));
  }

  Widget _press(Widget child, {bool enabled = true}) => PostDeePressFeedback(
        enabled: enabled && _uploaderMotionAllowed(context, _appIsResumed),
        child: child,
      );

  Future<void> _goToStep(int step, {bool validateReview = true}) async {
    if (_clipCaptionComposer != null) {
      await _composerGoToStep(step);
      return;
    }
    if (widget.clipGroupEditor && step == 0) step = 1;
    if (_formBusy) return;
    // Earlier sections remain freely editable. Review uses the same checks as
    // Next and takes the seller directly to the first missing prerequisite.
    if (step == 3 && validateReview && _currentStep != 3) {
      final needsCaption = (!_hasAnyCaption &&
              !_connectedPlatforms.contains(SocialPlatform.youtubeShorts)) ||
          _captionLimitError != null;
      final requiredStep = _localFilePathController.text.trim().isEmpty
          ? 0
          : needsCaption ? 1 : 2;
      await _goToStep(requiredStep, validateReview: false);
      if (mounted) await _nextStep();
      return;
    }
    if (step == 3 && !await _ensurePlatformDefaultsForReview()) {
      _revealFormError();
      return;
    }
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final fromStep = _currentStep;
    setState(() {
      _currentStep = step;
      _clearCaptionValidation();
      _errorMessage = null;
      _successMessage = null;
      _draftUnavailableBlockedPlatforms = null;
      _connectionsErrorBlocked = false;
    });
    if (_formScrollController.hasClients) _formScrollController.jumpTo(0);
    _rememberCaptionOnLeave(fromStep, step);
    if (step == 1) _requestCaptionPreparation();
  }

  Future<void> _nextStep() async {
    if (_clipCaptionComposer != null) { await _composerNext(); return; }
    if (_formBusy) return;
    if (_currentStep == 2 && !await _ensurePlatformDefaultsForReview()) {
      _revealFormError();
      return;
    }
    if (!mounted) return;
    String? error;
    SocialPlatform? invalidSettings;
    var draftUnavailable = false;
    var connectionsFailed = false;
    if (_currentStep == 0 && _preparingClip != null) {
      // The caption can be written while the clip copies.
    } else if (_currentStep == 0 &&
        _localFilePathController.text.trim().isEmpty) {
      error = 'เลือกวิดีโอจากเครื่องก่อน';
    } else if (_currentStep >= 1 && _preparingClip != null) {
      error = 'รอเตรียมคลิปให้เสร็จก่อน แล้วกดถัดไปอีกครั้ง';
    } else if (_currentStep == 1 &&
        !_hasAnyCaption &&
        !_connectedPlatforms.contains(SocialPlatform.youtubeShorts)) {
      error = 'เพิ่มแคปชั่นก่อนโพสต์';
    } else if (_currentStep == 1 && _captionLimitError != null) {
      error = _captionLimitError;
    } else if (_currentStep == 2) {
      if (_isLoadingConnections) {
        error = _waitingForConnectionsMessage;
      } else if (_connectionsErrorMessage != null) {
        error = _connectionsErrorMessage;
        connectionsFailed = true;
      } else if (_selectedReadinessIssue != null) {
        error = _selectedReadinessIssue;
      } else if (_draftUnavailablePlatforms.isNotEmpty) {
        error = _draftUnavailablePlatformsError;
        draftUnavailable = true;
      } else if (_selectedPlatforms.isEmpty) {
        error = 'เชื่อมและเลือกอย่างน้อย 1 ช่องทางก่อน';
      } else if (_selectedPlatformWithoutIdentity != null) {
        error =
            'ยังตรวจไม่ได้ว่าจะโพสต์ลงบัญชีหรือเพจไหน กด “ตรวจอีกครั้ง” หรือเชื่อมต่ออีกครั้ง';
      } else if (_selectedDurationProblem case final problem?) {
        error = '${problem.message} กรุณายกเลิกช่องทางนี้หรือเลือกคลิปใหม่';
      } else if (_postTextValidationError() case final message?) {
        error = message;
      } else {
        final invalid = _selectedPlatforms
            .where((p) => !_resolvedPlatformSettings.canSubmit(p))
            .firstOrNull;
        if (invalid != null) {
          invalidSettings = invalid;
          error = _platformSettingsError(invalid);
        }
      }
    }
    if (error != null) {
      final categoryError = _platformSettings.usePlatformCaptions &&
          (_currentStep == 1 ||
              (_currentStep == 2 && error == _postTextValidationError()));
      final invalidCategory = categoryError
          ? _invalidCaptionCategory(requireCaption: _currentStep == 2)
          : null;
      if (_currentStep == 2 && categoryError && invalidCategory != null) {
        final session = PostDeeAuthSessionStore.instance.captureSession();
        final source = _localFilePathController.text;
        await _goToStep(1);
        if (!mounted || !session.isCurrent ||
            source != _localFilePathController.text) {
          return;
        }
        setState(() {
          _captionEditingPlatform = invalidCategory;
          _captionRequired = _effectiveCaption(invalidCategory).isEmpty;
          _errorMessage = error;
        });
        _revealCaptionCategory();
        return;
      }
      if (_currentStep == 2 && error == _captionLimitError) {
        await _goToStep(1);
        if (mounted) _captionFocusNode.requestFocus();
        return;
      }
      final captionMissing =
          _currentStep == 1 && !_hasAnyCaption;
      setState(() {
        if (invalidCategory != null) _captionEditingPlatform = invalidCategory;
        // Unconnected draft channels and a failed channel check are named by
        // their own notice on the channels step, which turns into this
        // error, not by the top box.
        _errorMessage = draftUnavailable ||
                connectionsFailed ||
                (!categoryError &&
                    (invalidSettings != null || error == _captionLimitError))
            ? null : error;
        _draftUnavailableBlockedPlatforms =
            draftUnavailable ? {..._draftUnavailablePlatforms} : null;
        _connectionsErrorBlocked = connectionsFailed;
        _captionRequired = captionMissing;
        _platformValidationTarget = invalidSettings;
      });
      if (categoryError) {
        _revealCaptionCategory();
      } else if (captionMissing) {
        _focusRequiredCaption();
      }
      if (invalidSettings != null) {
        _revealPlatformValidation(invalidSettings);
      } else if (draftUnavailable) {
        _revealDraftUnavailableNotice();
      } else {
        _revealFormError();
      }
      return;
    }
    // A clip longer than some channels allow is trimmed from the clip
    // step's length card when the seller wants; Next goes straight on.
    // Leaving the caption step remembers an edited AI caption in _goToStep.
    await _goToStep((_currentStep + 1).clamp(0, 3), validateReview: false);
  }

  void _revealPlatformValidation(SocialPlatform platform) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _currentStep != 2 ||
          _platformValidationTarget != platform) {
        return;
      }
      final anchor = _platformValidationAnchors[platform]?.currentContext;
      if (anchor == null) return;
      unawaited(Scrollable.ensureVisible(anchor,
          alignment: 0.5,
          duration: _uploaderMotionAllowed(context, _appIsResumed)
              ? const Duration(milliseconds: 220) : Duration.zero));
    });
  }

  /// Whether Next was refused for exactly these (or a subset of these)
  /// unconnected channels on the current visit to the channels step. A
  /// channel that becomes unconnected later starts as a warning again.
  bool _draftUnavailableBlockedFor(Set<SocialPlatform> unavailable) {
    final blocked = _draftUnavailableBlockedPlatforms;
    return _currentStep == 2 &&
        blocked != null &&
        unavailable.isNotEmpty &&
        blocked.containsAll(unavailable);
  }

  void _revealDraftUnavailableNotice() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _currentStep != 2) return;
      final anchor = _draftUnavailableNoticeAnchor.currentContext;
      if (anchor == null) return;
      unawaited(Scrollable.ensureVisible(anchor,
          alignment: 0.3,
          duration: _uploaderMotionAllowed(context, _appIsResumed)
              ? const Duration(milliseconds: 220) : Duration.zero));
    });
  }

  void _revealFormError() {
    void reveal() {
      if (mounted && _formScrollController.hasClients) {
        _formScrollController.jumpTo(0);
      }
    }

    reveal();
    // The form list can be rebuilt right after an error (a clip split that
    // ends rebuilds it with its earlier saved offset), so reveal the notice
    // again once that frame is laid out.
    WidgetsBinding.instance.addPostFrameCallback((_) => reveal());
  }

  void _openOriginalPost(String postId) {
    if (!mounted) return;
    final onViewPost = widget.onViewPost;
    if (onViewPost != null) {
      onViewPost(postId);
    } else {
      Navigator.of(context).push<void>(MaterialPageRoute(
          builder: (_) => PostDetailLoaderScreen(
              postId: postId, apiClient: _apiClient)));
    }
  }

  String? get _recoveredPostId {
    final recovered = _recoveredPost;
    return recovered != null && recovered.session.isCurrent &&
        recovered.draftId == _activeDraftId ? recovered.postId : null;
  }

  Future<void> _requestExit() async {
    if (_formBusy || _isAskingToExit) return;
    _isAskingToExit = true;
    try {
      if (!await _confirmDiscardRunningCaption() || !mounted) return;
      if (_formSnapshot != _savedFormSnapshot) {
        final action = await showDialog<String>(
            context: context,
            builder: (dialogContext) => AlertDialog(
                  key: const ValueKey('uploader-exit-dialog'),
                  scrollable: MediaQuery.textScalerOf(dialogContext).scale(14) > 20,
                  title: const UploaderText('เก็บโพสต์นี้ไว้ไหม?'),
                  content: const UploaderText(
                      'เก็บเป็นฉบับร่างไว้ในเครื่องเพื่อกลับมาแก้ต่อ ยังไม่ส่งไปโซเชียลและไม่ใช้เครดิตโพสต์'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialogContext, 'cancel'),
                        child: const UploaderText('แก้ไขต่อ')),
                    TextButton(
                        onPressed: () =>
                            Navigator.pop(dialogContext, 'discard'),
                        child: const UploaderText('ออกโดยไม่บันทึก')),
                    PostDeePressFeedback(child: FilledButton(
                        onPressed: !_draftStoreAvailable ||
                                _localFilePathController.text.trim().isEmpty ||
                                _isGeneratingCaption
                            ? null
                            : () => Navigator.pop(dialogContext, 'save'),
                        child: const UploaderText('บันทึกและออก'))),
                  ],
                ));
        if (!mounted || action == null || action == 'cancel') return;
        if (action == 'save') {
          final saved = await _persistCurrentDraft(showSavedMessage: true);
          if (!mounted || saved == null) return;
        }
      }
      if (!mounted) return;
      setState(() => _allowExit = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
    } finally {
      _isAskingToExit = false;
    }
  }

  // "Watch clip" opens the same full-screen look as the review preview.
  Future<void> _openVideoPreview() async {
    final path = _localFilePathController.text.trim();
    if (path.isEmpty) return;
    final ownerSession = PostDeeAuthSessionStore.instance.captureSession();
    final preview = _postPreviewData();
    await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => PostVideoPreviewScreen(
            videoFile: File(path),
            videoName: _selectedVideoName ??
                uploaderText(context, 'คลิปของคุณ', 'Your video'),
            postPreview: preview,
            ownerSession: ownerSession)));
  }

  Set<SocialPlatform> get _clipSplitPlatforms {
    final selected = {..._selectedPlatforms, ..._draftUnavailablePlatforms};
    return selected.isNotEmpty
        ? selected
        : {
            SocialPlatform.tiktok,
            SocialPlatform.youtubeShorts,
            SocialPlatform.instagramReels,
            SocialPlatform.facebookReels,
          };
  }

  List<SocialPlatform> get _clipSplitExceededPlatforms {
    final duration = _videoDurationSeconds;
    if (duration == null || !duration.isFinite || duration <= 0) {
      return const [];
    }
    final direct =
        _platformSettings.tiktokPublishMode == TikTokPublishMode.directPost;
    final exceeded = <SocialPlatform>[];
    for (final platform in _clipSplitPlatforms) {
      if (platform == SocialPlatform.tiktok &&
          direct &&
          _tikTokGuideMaximum == null) {
        continue;
      }
      // A channel with a chosen part already fits.
      if (_channelTrimRangeFor(platform) != null) continue;
      final rule = platformVideoDurationRule(platform,
          tikTokMaxDurationSeconds: direct ? _tikTokGuideMaximum : null);
      if (rule != null && duration > rule.maximumSeconds) {
        exceeded.add(platform);
      }
    }
    return exceeded;
  }

  Future<void> _openClipSplitPlan() async {
    if (widget.clipGroupEditor ||
        _clipCaptionComposer != null ||
        _formBusy ||
        _isGeneratingCaption ||
        _activeDraftUploadedMedia != null ||
        _requiresNewSubmissionAttempt) {
      return;
    }
    final sourceDuration = _videoDurationSeconds;
    var sourcePath = _localFilePathController.text.trim();
    if (sourceDuration == null || sourcePath.isEmpty) return;
    final session = PostDeeAuthSessionStore.instance.captureSession();
    final owner = session.userId;
    final generation = ++_clipSplitGeneration;
    var cancelled = false;
    bool isCancelled() =>
        cancelled ||
        !mounted ||
        !session.isCurrent ||
        generation != _clipSplitGeneration ||
        _localFilePathController.text.trim() != sourcePath;
    setState(() => _isPlanningClipSplit = true);
    final navigator = Navigator.of(context);
    DialogRoute<void>? progressRoute;
    ValueNotifier<ClipSplitProgressState>? progress;
    PostDeeScreenAwakeHold? screenHold;
    try {
      final plan = await navigator.push<ClipSplitPlan>(MaterialPageRoute(
        builder: (_) => ClipSplitScreen(
          sourceDurationSeconds: sourceDuration,
          videoName: _selectedVideoName ?? _readFileNameFromPath(sourcePath),
          videoFile: File(sourcePath),
          ownerSession: session,
          initialPlatforms: _clipSplitPlatforms,
          tikTokDirectPost: _platformSettings.tiktokPublishMode ==
              TikTokPublishMode.directPost,
          tikTokMaxDurationSeconds: _tikTokGuideMaximum,
          frameSource: widget.trimFrameSource,
        ),
      ));
      if (plan == null || isCancelled() || !mounted) return;
      if (owner == null ||
          !PostDeeAuthSessionStore.instance.session.isSignedIn) {
        setState(() =>
            _errorMessage = 'ลงชื่อเข้าใช้ก่อน แล้วจึงเก็บคลิปที่แบ่งไว้เป็นฉบับร่าง');
        return;
      }

      // Open the preparation picture the moment the seller confirms. Keeping
      // the original below copies the whole clip, which takes seconds on a
      // phone; a grey "please wait" bar alone looked frozen.
      // Count only the parts that are cut; full-length drafts are copies.
      final notifier = ValueNotifier(ClipSplitProgressState(
        encodedParts:
            plan.groupedParts.where((part) => !part.isOriginal).length,
        draftCount: plan.groupedParts.length,
        savingSource: true,
      ));
      progress = notifier;
      progressRoute = DialogRoute<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => PopScope(
          canPop: false,
          child: AlertDialog(
            key: const ValueKey('uploader-clip-split-progress'),
            scrollable: true,
            title: Text(uploaderText(dialogContext, 'กำลังเตรียมชุดคลิป',
                'Preparing clip set')),
            content: ValueListenableBuilder(
              valueListenable: notifier,
              builder: (_, value, __) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipSplitProgressStatus(state: value),
                  const SizedBox(height: AppTheme.spaceSm),
                  Text(value.savingSource
                      ? uploaderText(
                          dialogContext,
                          'กำลังเก็บต้นฉบับเป็นฉบับร่าง · ยังไม่อัปโหลด ไม่โพสต์ และไม่ใช้เครดิตโพสต์',
                          'Saving the original as a draft · Nothing uploaded or posted, no post credits used')
                      : uploaderText(
                          dialogContext,
                          'เก็บต้นฉบับเป็นฉบับร่างแล้ว · ยังไม่อัปโหลด ไม่โพสต์ และไม่ใช้เครดิตโพสต์',
                          'Original saved as a draft · Nothing uploaded or posted, no post credits used')),
                  const SizedBox(height: AppTheme.spaceMd),
                  PostDeePressFeedback(child: OutlinedButton(
                    key: const ValueKey('uploader-clip-split-cancel'),
                    onPressed: value.cancelled
                        ? null
                        : () {
                            cancelled = true;
                            notifier.value = value.withCancelled();
                          },
                    child: Text(uploaderText(
                        dialogContext,
                        value.cancelled ? 'กำลังหยุด...' : 'หยุดเตรียมคลิป',
                        value.cancelled ? 'Stopping...' : 'Stop preparation')),
                  )),
                ],
              ),
            ),
          ),
        ),
      );
      unawaited(navigator.push(progressRoute));
      screenHold = PostDeeScreenAwake.hold();

      // Keep the entire current form, cover and original media in its existing
      // draft before opening any newly generated part. This never submits it.
      final original = await _persistCurrentDraft(showSavedMessage: false);
      if (original == null ||
          !mounted ||
          !session.isCurrent ||
          generation != _clipSplitGeneration) {
        return;
      }
      sourcePath = original.videoPath;
      if (isCancelled()) {
        // Stopped while the original was kept: nothing was cut.
        if (cancelled) {
          setState(() {
            _errorMessage = 'หยุดเตรียมคลิปแล้ว ต้นฉบับยังอยู่ในฉบับร่าง';
            _successMessage = null;
          });
          _revealFormError();
        }
        return;
      }
      final store = await _resolveDraftStore();
      if (isCancelled() || !mounted) return;
      if (store == null) {
        setState(() =>
            _errorMessage = 'เปิดพื้นที่เก็บร่างไม่ได้ กรุณาลองอีกครั้ง');
        return;
      }
      notifier.value = notifier.value.withSourceSaved();
      final sourceFile = File(sourcePath);
      // Whether a part was cut without the HDR-to-SDR colour conversion.
      var toneMapSkipped = false;
      // Media3 first on Android, FFmpeg as the fallback (FastClipSegmenter).
      final segment = widget.segmentClip ?? FastClipSegmenter().call;
      // The screen's clock stamps the new group, as it does every later
      // edit; a real-clock createdAt could land after updatedAt.
      final batch = await ClipSplitDraftService(
          segmenter: (request) async {
            final rendered = await segment(request);
            if (rendered.hdrToneMapSkipped) toneMapSkipped = true;
            return rendered;
          },
          now: widget.now)(
        ClipSplitDraftRequest(
          plan: plan,
          inputFile: sourceFile,
          fileName: original.videoName,
          store: store,
          ownerUserId: owner,
          sourceDraftId: original.id,
          caption: _captionController.text,
          aiGuidance: _aiGuidanceController.text,
          captionLanguage: _captionLanguage,
          watermarkEnabled: original.watermarkEnabled,
          platformSettings: _platformSettings,
          sourceMetadata: PublishMediaMetadata(
            durationSeconds: sourceDuration,
            width: original.videoWidth,
            height: original.videoHeight,
            sizeBytes: sourceFile.lengthSync(),
          ),
          isCancelled: isCancelled,
          onPartProgress: (update) {
            if (isCancelled()) return;
            notifier.value = notifier.value.withProgress(update);
          },
        ),
      );
      if (isCancelled()) return;
      if (progressRoute.isActive) navigator.removeRoute(progressRoute);
      progressRoute = null;
      final drafts = {
        for (final draft in [
          ..._drafts,
          if (batch.sourceDraft != null) batch.sourceDraft!,
          ...batch.drafts,
        ]) draft.id: draft,
      }.values.toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      setState(() {
        _drafts = drafts;
        if (batch.group != null) {
          _clipGroupRecords = {
            ..._clipGroupRecords,
            batch.group!.id: batch.group!,
          };
        }
      });
      if (batch.group == null) {
        throw const PublishDraftValidationException(
            'บันทึกชุดคลิปไม่สำเร็จ กรุณาเปิดฉบับร่างเพื่อตรวจรายการ');
      }
      setState(() => _isPlanningClipSplit = false);
      await _adoptClipGroupComposer(batch.group!.id,
          openedSavedDraft: _openedSavedDraft);
      if (toneMapSkipped && mounted && session.isCurrent) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          key: const ValueKey('uploader-clip-split-hdr-notice'),
          content: Text(keepWordsTogether(uploaderText(
              context,
              'บางช่วงของคลิป HDR นี้ปรับสีไม่สำเร็จ อาจดูซีดกว่าคลิปต้นฉบับ',
              'Colors could not be adjusted in some parts of this HDR clip, so they may look paler than the original.'))),
        ));
      }
    } on ClipSplitDraftException catch (error) {
      if (!mounted || !session.isCurrent) return;
      setState(() {
        _errorMessage = error.residualDraftIds.isNotEmpty
                ? 'เตรียมคลิปไม่ครบ มีบางร่างที่เก็บไว้ กรุณาตรวจรายการฉบับร่างก่อนลองใหม่'
                : error.cleanupFailed
                    ? 'เตรียมคลิปไม่สำเร็จ ต้นฉบับยังอยู่ ตรวจพื้นที่ว่างในเครื่องแล้วลองใหม่'
                : error.isCancelled
                    ? 'หยุดเตรียมคลิปแล้ว ต้นฉบับยังอยู่ในฉบับร่าง'
                // Ask about storage only when the phone actually ran out;
                // other failures sent sellers to free space for nothing.
                : error.storageFull
                    ? 'แบ่งคลิปไม่สำเร็จ ตรวจสอบพื้นที่ว่างแล้วลองใหม่ ต้นฉบับยังอยู่ในฉบับร่าง'
                    : 'แบ่งคลิปไม่สำเร็จ ต้นฉบับยังอยู่ กรุณาลองอีกครั้ง';
        _successMessage = null;
      });
      // The notice sits above the form; the split button is further down.
      _revealFormError();
      unawaited(_loadDrafts());
    } catch (_) {
      if (!mounted || !session.isCurrent) return;
      setState(() {
        _errorMessage = 'แบ่งคลิปไม่สำเร็จ ต้นฉบับยังอยู่ กรุณาลองอีกครั้ง';
        _successMessage = null;
      });
      _revealFormError();
    } finally {
      screenHold?.release();
      if (progressRoute != null &&
          progressRoute.isActive &&
          navigator.mounted) {
        navigator.removeRoute(progressRoute);
      }
      progress?.dispose();
      if (mounted && generation == _clipSplitGeneration) {
        setState(() => _isPlanningClipSplit = false);
      }
    }
  }

  Future<void> _openPostPreview() async {
    if (_formBusy || _isGeneratingCaption) return;
    final path = _localFilePathController.text.trim();
    if (path.isEmpty) return;
    final ownerSession = PostDeeAuthSessionStore.instance.captureSession();
    final preview = _postPreviewData();
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => PostVideoPreviewScreen(
        videoFile: File(path),
        videoName: _selectedVideoName ??
            reviewText(context, 'คลิปของคุณ', 'Your video'),
        postPreview: preview,
        ownerSession: ownerSession,
      ),
    ));
  }

  /// What the full-screen preview shows: the caption, the first selected
  /// channel's account and the chosen cover, as far as they are filled in.
  PublishPostPreviewData _postPreviewData() {
    final caption = _captionController.text;
    final settings = _resolvedPlatformSettings.resolvedForCaption(caption);
    final identities = _reviewIdentities;
    final selected = SocialPlatform.values.where(_selectedPlatforms.contains);
    return PublishPostPreviewData(
      caption: caption,
      channels: [
        for (final platform in selected)
          PublishPostPreviewChannel(
            platform: platform,
            caption: settings.effectiveCaption(platform, caption),
            displayName: identities[platform] ?? '',
            title: platform == SocialPlatform.youtubeShorts
                ? settings.youtubeTitle
                : null,
            publishingNote: publishReviewOutcomeFor(
              platform,
              settings: settings,
              scheduledAt: publishReviewTimeFor(platform,
                  scheduledAt: _readScheduledAt(),
                  platformScheduledAt: _separateScheduledAt),
            ),
          ),
      ],
      coverImagePath: _coverResult?.localImagePath,
      coverImageBytes: _coverResult?.imageBytes,
      watermarkEnabled: shouldApplyPostDeeWatermark(
        requested: _activeDraftWatermarkEnabled ?? _requestedAutoWatermark,
        selectedPlatforms: {
          ..._selectedPlatforms,
          ..._draftUnavailablePlatforms,
        },
      ),
    );
  }

  Future<void> _loadVideoPoster() async {
    final generation = ++_posterGeneration;
    final previous = _videoPoster;
    _videoPoster = null;
    if (previous != null) unawaited(previous.cleanupTemporaryFiles());
    final injected = widget.coverImageProcessor;
    // The native processor is available on the mobile targets only.
    if (injected == null && !Platform.isAndroid && !Platform.isIOS) return;
    final path = _localFilePathController.text.trim();
    if (path.isEmpty) return;
    CoverEditorResult? poster;
    try {
      // The whole frame, not the 9:16 cover crop, so a landscape clip's
      // preview shows everything the seller filmed.
      poster = await (injected ?? FfmpegCoverImageProcessor().call)(
          CoverImageRequest(
        videoFile: File(path),
        fileName: _selectedVideoName ?? 'clip.mp4',
        design: const CoverDesign(),
        fullFrame: true,
      ));
      if (!mounted ||
          generation != _posterGeneration ||
          path != _localFilePathController.text.trim()) {
        await poster.cleanupTemporaryFiles();
        return;
      }
      setState(() => _videoPoster = poster);
    } catch (_) {
      await poster?.cleanupTemporaryFiles();
      // Playback remains available when the poster cannot be decoded.
    }
  }

  bool get _requiresNewSubmissionAttempt {
    final activeDraftId = _activeDraftId;
    return activeDraftId != null &&
        _blockedSubmissionDraftIds.contains(activeDraftId);
  }

  @override
  void initState() {
    super.initState();
    _ownsCaptionController = widget.clipGroupSharedCaptionController == null;
    _captionController =
        widget.clipGroupSharedCaptionController ?? TextEditingController();
    WidgetsBinding.instance.addObserver(this);
    _captionQuotaSession = PostDeeAuthSessionStore.instance.captureSession();
    PostDeeAuthSessionStore.instance
        .addListener(_handleCaptionQuotaSessionChanged);
    unawaited(_loadCaptionQuota());
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _appIsResumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _prefillPostAgain();
    _savedFormSnapshot = _formSnapshot;
    _prefillInitialVideo();
    unawaited(_readSelectedVideoDuration());
    final requestedDate = widget.initialScheduleDate?.toLocal();
    if (requestedDate != null &&
        !(widget.initialDraftId?.trim().isNotEmpty ?? false)) {
      final day =
          DateTime(requestedDate.year, requestedDate.month, requestedDate.day);
      if (!day.isBefore(_scheduleDateFromToday(0))) {
        _selectedScheduleDate = day;
      }
    }
    _isRestoringInitialDraft =
        (widget.initialDraftId?.trim().isNotEmpty ?? false) &&
            _localFilePathController.text.isEmpty;
    _initialDraftOwnerUserId =
        PostDeeAuthSessionStore.instance.session.stableUserId;
    unawaited(_loadVideoPoster());
    if (widget.draftStore == null || widget.clipGroupEditor) {
      PostDeeAuthSessionStore.instance.addListener(_handleDraftOwnerChanged);
    }
    _captionStyleOwner = PostDeeAuthSessionStore.instance.session.stableUserId;
    PostDeeAuthSessionStore.instance
        .addListener(_handleCaptionStyleOwnerChanged);
    _captionStyleLoadFuture = _loadCaptionWritingStyle();
    unawaited(_loadCaptionSettingsGuide());
    _aiGuidanceController.addListener(_queueClipGroupCaptionNotifications);
    unawaited(_loadConnections());
    if (!widget.clipGroupEditor) {
      PostDeeAuthSessionStore.instance
          .addListener(_handleChannelPresetOwnerChanged);
      unawaited(_loadChannelPresets());
    }
    unawaited(_loadDrafts());
    unawaited(_loadWatermarkPreference());
    for (final controller in [
      _captionController,
      _aiGuidanceController,
      _localFilePathController,
      _scheduledAtController,
    ]) {
      controller.addListener(_handleFeedbackTextChanged);
    }
    _localFilePathController.addListener(_handlePostQuotaClipChanged);
    _postQuotaClipPath = _localFilePathController.text.trim();
    unawaited(_loadPostQuota());
  }

  @override
  void didUpdateWidget(covariant UploaderScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clipGroupSharedCaptionController !=
        widget.clipGroupSharedCaptionController) {
      final previous = _captionController;
      previous.removeListener(_handleFeedbackTextChanged);
      if (_ownsCaptionController) previous.dispose();
      _ownsCaptionController = widget.clipGroupSharedCaptionController == null;
      _captionController = widget.clipGroupSharedCaptionController ??
          TextEditingController();
      _captionController.addListener(_handleFeedbackTextChanged);
      _invalidateAiCaption();
    }
    if (_isClipGroupSharedCaption &&
        (oldWidget.initialDraftId != widget.initialDraftId ||
            oldWidget.clipGroupOwnerSession != widget.clipGroupOwnerSession)) {
      _invalidateAiCaption();
      _clipGroupCaptionSourceReady = false;
      _clipGroupCaptionContextInvalid = false;
      _lastClipGroupCaptionContext = null;
      _initialDraftRestoreAttempted = false;
      _isRestoringInitialDraft = true;
      _initialDraftOwnerUserId = widget.clipGroupOwnerSession?.userId;
      unawaited(_loadDrafts());
    }
    _queueClipGroupCaptionNotifications();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (_appIsResumed != resumed && mounted) {
      setState(() {
        _appIsResumed = resumed;
        if (!resumed) _clearDraftSavedFeedback();
      });
      if (resumed) {
        unawaited(_loadCaptionQuota());
        unawaited(_loadPostQuota());
        unawaited(_loadTikTokDurationLimit());
      }
    }
  }

  void _handlePostQuotaClipChanged() {
    final path = _localFilePathController.text.trim();
    if (path == _postQuotaClipPath) return;
    _postQuotaClipPath = path;
    // Prepared caption media and kept send files belong to the previous clip.
    _replaceCaptionPreparation(null);
    _discardKeptPublishPreparation();
    _smartPreviewFailed = false;
    _postQuotaRequestId++;
    setState(() {
      _postQuota = null;
      _isLoadingPostQuota = false;
      _postQuotaLoadFailed = false;
    });
    unawaited(_loadPostQuota());
  }

  /// Several posts from one action (a clip set, or one post per channel)
  /// are separate requests the server cannot refuse as a whole, so their
  /// platforms' daily limits are checked together first. A refusal or an
  /// error propagates to the caller's error handling and nothing is created;
  /// a server without the check (older API) lets the posts go ahead, and
  /// each post is still checked when it is created.
  Future<void> _checkPlatformDailyLimits(
      List<PlatformDailyLimitCheckPost> posts) async {
    if (posts.length < 2) return;
    final check = widget.checkPlatformDailyLimits ??
        (widget.createPost == null
            ? _apiClient.checkPlatformDailyLimits
            : null);
    if (check == null) return;
    await check(posts);
  }

  Future<void> _loadPostQuota() async {
    if (!mounted || !PostDeeAuthSessionStore.instance.session.isSignedIn) {
      return;
    }
    final session = _captionQuotaSession;
    final requestId = ++_postQuotaRequestId;
    bool isCurrent() =>
        mounted &&
        session.isCurrent &&
        requestId == _postQuotaRequestId;
    setState(() {
      _postQuota = null;
      _isLoadingPostQuota = true;
      _postQuotaLoadFailed = false;
    });
    try {
      final loader = widget.loadPostQuota ??
          PostDeeApiClient(
            authHeaders: PostDeeApiAuthHeaders(sessionBinding: session),
          ).loadCurrentSubscription;
      final result = await loader();
      if (!isCurrent()) return;
      final limit = result.monthlyPostLimit;
      final used = result.usedPostsThisMonth;
      final remaining = result.remainingPostsThisMonth;
      // Business has no monthly post limit, so its counts are null.
      final unlimited = result.unlimitedPosts;
      if ((!unlimited &&
              (limit == null ||
                  used == null ||
                  remaining == null ||
                  limit < 0 ||
                  used < 0 ||
                  remaining < 0 ||
                  remaining > limit)) ||
          result.addonPostUnits < 0 ||
          (session.userId != null && result.userId != session.userId)) {
        throw const ApiException('Post quota response is unavailable');
      }
      setState(() {
        _postQuota = result;
        _isLoadingPostQuota = false;
      });
    } catch (_) {
      if (!isCurrent()) return;
      setState(() {
        _isLoadingPostQuota = false;
        _postQuotaLoadFailed = true;
      });
    }
  }

  Future<void> _loadCaptionQuota() async {
    if (_isGeneratingCaption) return;
    final requestId = ++_captionQuotaRequestId;
    final session = _captionQuotaSession;
    setState(() {
      _captionQuota = null;
      _isLoadingCaptionQuota = true;
      _captionQuotaLoadFailed = false;
    });
    _captionSettingsChanges.value++;
    try {
      final loader = widget.loadCaptionQuota ??
          PostDeeApiClient(
            authHeaders: PostDeeApiAuthHeaders(sessionBinding: session),
          ).fetchAiCaptionQuota;
      final result = await loader();
      if (!mounted ||
          !session.isCurrent ||
          requestId != _captionQuotaRequestId) {
        return;
      }
      setState(() {
        _captionQuota = result;
        _isLoadingCaptionQuota = false;
      });
      _captionSettingsChanges.value++;
      _maybeStartCaptionPreparation();
    } catch (_) {
      if (!mounted ||
          !session.isCurrent ||
          requestId != _captionQuotaRequestId) {
        return;
      }
      setState(() {
        _isLoadingCaptionQuota = false;
        _captionQuotaLoadFailed = true;
      });
    }
  }

  void _handleCaptionQuotaSessionChanged() {
    // Files a failed send kept for "Try again" never move to another account.
    final keptFiles = _keptPublishPreparation;
    if (keptFiles != null &&
        keptFiles.key.owner.user !=
            PostDeeAuthSessionStore.instance.session.stableUserId) {
      _discardKeptPublishPreparation();
    }
    if (_captionQuotaSession.isCurrent) return;
    final previousOwner = _captionQuotaSession.userId;
    _captionQuotaSession = PostDeeAuthSessionStore.instance.captureSession();
    _captionQuotaRequestId++;
    _postQuotaRequestId++;
    setState(() {
      _latestGeneratedCaption = null;
      _clearTikTokDurationLimit();
      _clearTikTokFreshness();
      _connectionLoadGeneration++;
      _connectionsOwnerUserId = null;
      _captionQuota = null;
      _isLoadingCaptionQuota = false;
      _captionQuotaLoadFailed = false;
      _postQuota = null;
      _isLoadingPostQuota = false;
      _postQuotaLoadFailed = false;
    });
    if (PostDeeAuthSessionStore.instance.session.isSignedIn) {
      unawaited(_loadCaptionQuota());
      unawaited(_loadPostQuota());
      // The regular draft owner listener reloads other owners in production.
      // Injected stores and a new sign-in lifecycle for the same UID need an
      // explicit connection refresh too.
      if (widget.draftStore != null || previousOwner == _captionQuotaSession.userId) {
        unawaited(_loadConnections());
      }
    }
  }

  void _clearCaptionLearningBaseline() {
    _clearAiCaptionReady();
    _captionLearningBaseline = null;
  }

  /// The caption is no longer exactly what AI wrote, but it is still an
  /// edit of it that may be learned.
  void _clearAiCaptionReady() {
    _acceptedAiCaption = null;
    _acceptedAiCaptionOwner = null;
    _acceptedAiCaptionSource = null;
  }

  bool _captionStyleIsCurrent(String? owner, int generation) =>
      mounted &&
      owner == PostDeeAuthSessionStore.instance.session.stableUserId &&
      owner == _captionStyleOwner &&
      generation == _captionStyleGeneration;

  void _handleCaptionStyleOwnerChanged() {
    if (_clipCaptionComposer != null && !_clipCaptionComposer!.owned) {
      final cover=_clearActiveDraftFormState();
      if(cover != null) unawaited(cover.cleanupTemporaryFiles());
      if(mounted) setState(() {_currentStep=0;});
    }
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    if (owner == _captionStyleOwner) return;
    _clearTikTokFreshness();
    _captionStyleOwner = owner;
    _captionStyleGeneration++;
    _invalidateAiCaption();
    final sheetContext = _captionStyleSheetContext;
    _captionStyleSheetContext = null;
    if (sheetContext != null && sheetContext.mounted) {
      _closeCaptionSheet(sheetContext);
    }
    if (!mounted) return;
    _replaceCaptionPreparation(null);
    setState(() {
      _captionWritingProfile = const CaptionWritingStyleProfile();
      _captionLanguage = 'auto';
      _captionStyleLoaded = false;
      _isSavingCaptionStyle = false;
      _captionStyleError = null;
      _captionTier = captionTierStandard;
      _smartPreviewFailed = false;
      _aiCaptionInfoMessage = null;
    });
    _captionStyleLoadFuture = _loadCaptionWritingStyle();
  }

  // A load failure keeps Standard and never blocks generation.
  Future<void> _loadCaptionTier(String owner) async {
    final generation = ++_captionTierGeneration;
    try {
      final tier = await widget.captionTierStore.load(owner);
      if (!mounted ||
          generation != _captionTierGeneration ||
          owner != _captionStyleOwner) {
        return;
      }
      setState(() => _captionTier = tier);
      _captionSettingsChanges.value++;
    } catch (_) {}
  }

  void _setCaptionTier(String tier) {
    if (_formBusy || _isGeneratingCaption || tier == _captionTier) return;
    final owner = _captionStyleOwner;
    _captionTierGeneration++;
    setState(() {
      _captionTier = tier;
      _smartPreviewFailed = false;
      _aiCaptionErrorMessage = null;
      _aiCaptionInfoMessage = null;
    });
    if (owner != null) {
      unawaited(widget.captionTierStore
          .save(owner, tier)
          .catchError((Object _) {}));
    }
    _maybeStartCaptionPreparation();
  }

  /// The saved style this post uses: its account set ("บัญชี 1/2/3", 1
  /// while account sets are off) and its caption language.
  CaptionStyleSlot get _wantedCaptionStyleSlot => CaptionStyleSlot(
      accountSet: _postAccountSet?.setNumber ?? 1,
      captionLanguage: _captionLanguage);

  /// Waits for the style load and loads again when the post's account set or
  /// caption language changed since.
  Future<void> _ensureCaptionStyleSlot() async {
    await _captionStyleLoadFuture;
    if (!mounted ||
        _captionStyleOwner == null ||
        _isSavingCaptionStyle ||
        (_captionStyleLoaded && _wantedCaptionStyleSlot == _captionStyleSlot)) {
      return;
    }
    setState(() => _captionStyleLoaded = false);
    _captionStyleLoadFuture = _loadCaptionWritingStyle();
    await _captionStyleLoadFuture;
  }

  Future<void> _loadCaptionWritingStyle() async {
    final owner = _captionStyleOwner;
    final generation = ++_captionStyleGeneration;
    if (owner == null) return;
    final slot = _wantedCaptionStyleSlot;
    unawaited(_loadCaptionTier(owner));
    if (_isClipGroupSharedCaption) _clipGroupCaptionStyleLoads++;
    try {
      final profile = await _captionStyleStore.load(owner, slot: slot);
      if (!_captionStyleIsCurrent(owner, generation)) return;
      setState(() {
        _captionWritingProfile = profile;
        _captionStyleSlot = slot;
        // A provisional copy writes captions but is never saved back, so
        // nothing replaces the account copy until a real load works.
        _captionStyleLoaded = !profile.provisional;
        if (_captionStyleLoaded) _captionStyleError = null;
      });
    } catch (_) {
      // Optional preferences must not prevent the existing AI flow.
      if (!_captionStyleIsCurrent(owner, generation)) return;
      setState(() {
        _captionWritingProfile = const CaptionWritingStyleProfile();
        _captionStyleSlot = slot;
      });
    } finally {
      if (_isClipGroupSharedCaption) {
        _clipGroupCaptionStyleLoads--;
        if (mounted) setState(() {});
      }
    }
  }

  Future<bool> _saveCaptionWritingStyle(CaptionWritingStyleProfile profile,
      {bool Function()? isCurrent, CaptionStyleSlot? slot}) async {
    final owner = _captionStyleOwner;
    if (owner == null ||
        _isSavingCaptionStyle ||
        !_captionStyleLoaded ||
        (slot != null && slot != _captionStyleSlot)) {
      return false;
    }
    final generation = ++_captionStyleGeneration;
    if (!_captionStyleIsCurrent(owner, generation) ||
        (isCurrent != null && !isCurrent())) {
      return false;
    }
    setState(() => _isSavingCaptionStyle = true);
    final done = Completer<void>();
    _captionStyleSaveInFlight = done.future;
    try {
      await _captionStyleStore.save(owner, profile, slot: _captionStyleSlot);
      if (!_captionStyleIsCurrent(owner, generation)) return false;
      if (isCurrent != null && !isCurrent()) {
        // The confirmed edit may have committed for this owner after a clip
        // change. Reload committed preferences through a new scoped generation.
        setState(() {
          _isSavingCaptionStyle = false;
          _captionStyleLoaded = false;
        });
        _captionStyleLoadFuture = _loadCaptionWritingStyle();
        return false;
      }
      setState(() {
        _captionWritingProfile =
            profile.copyWith(storedOnAccount: _captionWritingProfile.storedOnAccount);
        _captionStyleLoaded = true;
        _captionStyleError = null;
      });
      return true;
    } finally {
      done.complete();
      if (identical(_captionStyleSaveInFlight, done.future)) {
        _captionStyleSaveInFlight = null;
      }
      if (_captionStyleIsCurrent(owner, generation)) {
        setState(() => _isSavingCaptionStyle = false);
      }
    }
  }

  /// "บัญชี 2 · ไทย" for the style sheet: the account set only when the
  /// member may post to more than one.
  /// Which saved style the writing style sheet edits: each account set and
  /// caption language keeps its own (owner decision 2026-11-22), so the
  /// sheet says so in words a seller reads at a glance.
  String _captionStyleSheetSubtitle(BuildContext context) {
    final language = captionOutputLanguageDetails(_captionStyleSlot.captionLanguage);
    final languageLabel =
        language?.nativeName ?? localizeCaptionMessage(context, 'ตามคลิป');
    final set = _postAccountSet;
    if (!_showsAccountSetSelector || set == null) {
      return captionText(context, 'ใช้กับแคปชั่นภาษา: $languageLabel',
          'For caption language: $languageLabel');
    }
    final setLabel = socialAccountSetLabel(context, set);
    return captionText(
        context,
        'ใช้กับ $setLabel · แคปชั่นภาษา: $languageLabel',
        'For $setLabel · caption language: $languageLabel');
  }

  /// How much the seller changed an AI caption before leaving the caption
  /// step: sizes and counts only, never the caption text.
  void _logCaptionStyleEdit(_CaptionLearningBaseline baseline,
      {required bool learned}) {
    var letters = 0;
    if (_platformSettings.usePlatformCaptions) {
      for (final entry in baseline.channels?.entries ??
          const <MapEntry<SocialPlatform, String>>[]) {
        final size = captionStyleEditSize(entry.value,
            _platformSettings.platformCaptions[entry.key] ?? '');
        if (size > letters) letters = size;
      }
    } else if (baseline.shared != null) {
      letters =
          captionStyleEditSize(baseline.shared!, _captionController.text);
    }
    unawaited(PostDeeAnalytics.instance.logCaptionStyleEdit(
      editLetters: letters,
      exampleCount: _captionWritingProfile.rememberEdits
          ? _captionWritingProfile.style.examples.length
          : 0,
      rememberEdits: _captionWritingProfile.rememberEdits,
      mode: _clipCaptionComposer != null
          ? 'clip_set'
          : _platformSettings.usePlatformCaptions
              ? 'per_channel'
              : 'shared',
      learned: learned &&
          _captionStyleLoaded &&
          _captionWritingProfile.rememberEdits,
    ));
  }

  /// The caption as the seller confirmed it: the shared text, or every
  /// channel's text in per-channel mode.
  String _captionLearningSnapshot() => _platformSettings.usePlatformCaptions
      ? jsonEncode(_platformSettings.platformCaptions
          .map((platform, text) => MapEntry(platform.apiValue, text.trim())))
      : _captionController.text.trim();

  /// The seller's edit of the accepted AI caption worth remembering, or
  /// null. In per-channel mode only the most edited channel counts, so one
  /// post teaches one example.
  String? _learnableCaptionEdit(_CaptionLearningBaseline baseline) {
    final aiByChannel = baseline.channels;
    if (_platformSettings.usePlatformCaptions) {
      if (aiByChannel == null) return null;
      String? best;
      var bestSize = 0;
      for (final entry in aiByChannel.entries) {
        final edited =
            (_platformSettings.platformCaptions[entry.key] ?? '').trim();
        if (!isMeaningfulCaptionStyleEdit(entry.value, edited)) continue;
        final size = captionStyleEditSize(entry.value, edited);
        if (size > bestSize) {
          best = edited;
          bestSize = size;
        }
      }
      return best;
    }
    final ai = baseline.shared;
    if (ai == null) return null;
    final edited = _captionController.text.trim();
    return isMeaningfulCaptionStyleEdit(ai, edited) ? edited : null;
  }

  /// Leaving the caption step forward, by Next or the progress bar,
  /// confirms the caption, so an edited AI caption is remembered then.
  void _rememberCaptionOnLeave(int fromStep, int toStep) {
    if (fromStep != 1 || toStep <= 1) return;
    unawaited(_rememberCaptionEdit(_captionLearningSnapshot(),
        _localFilePathController.text, _captionGeneration));
  }

  Future<void> _rememberCaptionEdit(
      String snapshot, String source, int generation) async {
    final owner = _captionStyleOwner;
    bool stillCurrent() =>
        mounted &&
        owner != null &&
        owner == PostDeeAuthSessionStore.instance.session.stableUserId &&
        generation == _captionGeneration &&
        source == _localFilePathController.text &&
        snapshot == _captionLearningSnapshot();
    await _ensureCaptionStyleSlot();
    final baseline = _captionLearningBaseline;
    if (!stillCurrent() ||
        baseline == null ||
        baseline.owner != owner ||
        baseline.source != source) {
      return;
    }
    final caption = _learnableCaptionEdit(baseline);
    _logCaptionStyleEdit(baseline, learned: caption != null);
    if (!_captionStyleLoaded ||
        _captionNeedsReview ||
        !_captionWritingProfile.rememberEdits ||
        caption == null) {
      return;
    }
    final previous = _captionWritingProfile;
    final slot = _captionStyleSlot;
    final earlier = _lastLearnedCaptionEdit;
    final sameClip = earlier != null &&
        earlier.owner == owner &&
        earlier.source == source &&
        earlier.slot == slot;
    // A second edit of the same caption replaces the first one's example,
    // and Undo then removes this caption's example altogether.
    final base = sameClip ? previous.withoutExample(earlier.text) : previous;
    final profile = base.withLearnedCaption(caption);
    if (profile.sameContentAs(base)) return;
    try {
      final saved =
          await _saveCaptionWritingStyle(profile, isCurrent: stillCurrent);
      if (!saved || !stillCurrent()) return;
      final learnedOwner = owner!;
      _lastLearnedCaptionEdit = (
        owner: learnedOwner,
        source: source,
        slot: slot,
        text: profile.style.examples.first,
      );
      _showCaptionStyleLearned(
          learnedOwner, slot, base, profile, sameClip ? null : earlier);
    } catch (error) {
      if (!stillCurrent()) return;
      _reportCaptionStyleSaveFailure(
          captionStyleSaveErrorMessage(error,
              fallback: 'จำสไตล์การเขียนไม่สำเร็จ กรุณาลองใหม่ภายหลัง'));
    }
  }

  /// The seller has left the caption step when learning or Undo runs, so a
  /// failure is shown as a message on whatever step is open, not only in the
  /// caption settings.
  void _reportCaptionStyleSaveFailure(String message) {
    if (!mounted) return;
    setState(() => _captionStyleError = message);
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          key: const ValueKey('uploader-ai-style-save-failed'),
          content: Text(localizeCaptionMessage(context, message))));
  }

  /// Tells the seller that an edit was remembered, with Undo, so the memory
  /// never fills up silently.
  void _showCaptionStyleLearned(
      String owner,
      CaptionStyleSlot slot,
      CaptionWritingStyleProfile undoTarget,
      CaptionWritingStyleProfile learned,
      _LearnedCaptionEdit? earlierEdit) {
    showPostDeeUndoToast(
      context,
      message: localizeCaptionMessage(context,
          'จำสไตล์จากข้อความที่คุณแก้แล้ว (${learned.style.examples.length}/3)'),
      undoLabel: localizeCaptionMessage(context, 'เลิกทำ'),
      onUndo: () => _undoCaptionStyleLearning(
          owner, slot, undoTarget, learned, earlierEdit),
    );
  }

  Future<void> _undoCaptionStyleLearning(
      String owner,
      CaptionStyleSlot slot,
      CaptionWritingStyleProfile undoTarget,
      CaptionWritingStyleProfile learned,
      _LearnedCaptionEdit? earlierEdit) async {
    // A save still running (the sheet, another edit) finishes first, so
    // Undo is never dropped; the checks below then see its result.
    while (_captionStyleSaveInFlight != null) {
      await _captionStyleSaveInFlight;
    }
    // A later edit, deletion or style change since the notice wins over Undo.
    if (!mounted ||
        owner != _captionStyleOwner ||
        owner != PostDeeAuthSessionStore.instance.session.stableUserId ||
        slot != _captionStyleSlot ||
        !_captionWritingProfile.sameContentAs(learned)) {
      return;
    }
    try {
      if (await _saveCaptionWritingStyle(undoTarget, slot: slot)) {
        _lastLearnedCaptionEdit = earlierEdit;
      }
    } catch (error) {
      if (!mounted || owner != _captionStyleOwner) return;
      _reportCaptionStyleSaveFailure(captionStyleSaveErrorMessage(error,
          fallback: 'บันทึกสไตล์ไม่สำเร็จ กรุณาลองใหม่'));
    }
  }

  Future<void> _openCaptionWritingStyle() async {
    if (_isClipGroupSharedCaption && _formBusy) return;
    if (_isClipGroupSharedCaption) {
      setState(() => _isOpeningClipGroupCaptionStyle = true);
    }
    try {
    final owner = _captionStyleOwner;
    final source = _localFilePathController.text;
    final captionGeneration = _captionGeneration;
    await _ensureCaptionStyleSlot();
    if (!mounted ||
        owner == null ||
        owner != PostDeeAuthSessionStore.instance.session.stableUserId ||
        source != _localFilePathController.text ||
        captionGeneration != _captionGeneration) {
      return;
    }
    if (!_captionStyleLoaded) {
      // Editing an empty or offline copy would replace the saved style.
      setState(() => _captionStyleError =
          'โหลดสไตล์การเขียนไม่สำเร็จ ตรวจอินเทอร์เน็ตแล้วลองใหม่');
      return;
    }
    final sheetSlot = _captionStyleSlot;
    await showPostDeeSheet<void>(
      context: context,
      builder: (sheetContext) {
        _captionStyleSheetContext = sheetContext;
        return _CaptionWritingStyleSheet(
          profile: _captionWritingProfile,
          subtitle: _captionStyleSheetSubtitle(context),
          initialGuidance: _platformSettings.usePlatformCaptions
              ? _aiGuidanceController.text
              : null,
          onSave: (profile, guidance) async {
            bool stillCurrent() =>
                mounted &&
                owner ==
                    PostDeeAuthSessionStore.instance.session.stableUserId &&
                source == _localFilePathController.text &&
                captionGeneration == _captionGeneration;
            if (!stillCurrent()) return false;
            final saved = await _saveCaptionWritingStyle(profile,
                isCurrent: stillCurrent, slot: sheetSlot);
            if (!saved || !stillCurrent()) return false;
            if (guidance != null) _aiGuidanceController.text = guidance;
            return true;
          },
        );
      },
    );
    if (!mounted ||
        owner != PostDeeAuthSessionStore.instance.session.stableUserId) {
      return;
    }
    _captionStyleSheetContext = null;
    } finally {
      if (_isClipGroupSharedCaption && mounted) {
        setState(() => _isOpeningClipGroupCaptionStyle = false);
      }
    }
  }

  void _handleDraftOwnerChanged() {
    if (_clipCaptionComposer != null && !_clipCaptionComposer!.owned) {
      final cover=_clearActiveDraftFormState();
      if(cover != null) unawaited(cover.cleanupTemporaryFiles());
      if(mounted) setState(() {_currentStep=0;});
    }
    final nextOwnerUserId =
        PostDeeAuthSessionStore.instance.session.stableUserId;
    if (nextOwnerUserId != null &&
        nextOwnerUserId == _resolvedDraftOwnerUserId &&
        _draftStoreFuture != null) {
      return;
    }
    _invalidateAiCaption();
    _clipSplitGeneration++;
    _clipGroupRouteGeneration++;
    _isOpeningClipGroup = false;
    _isPlanningClipSplit = false;
    _draftLoadGeneration += 1;
    _connectionLoadGeneration += 1;
    final draftSheetContext = _draftSheetContext;
    _draftSheetContext = null;
    if (draftSheetContext != null && draftSheetContext.mounted) {
      Navigator.of(draftSheetContext).pop();
    }
    _resolvedDraftOwnerUserId = null;
    _draftStoreFuture = null;
    if (!mounted) return;
    if (!_isClipGroupSharedCaption) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
    final previousCover = _coverResult;
    setState(() {
      _drafts = const [];
      _clipGroupRecords = const {};
      _draftStoreAvailable = false;
      _isLoadingDrafts = true;
      _activeDraftId = null;
      _activeClipGroupId = null;
      _activeIsClipGroupSource = false;
      _activeDraftCreatedAt = null;
      _activeDraftWatermarkEnabled = null;
      _activeDraftUploadedMedia = null;
      _selectedVideoName = null;
      _setVideoDuration(null);
      _coverResult = null;
      if (!_isClipGroupSharedCaption) _captionController.clear();
      _captionNeedsReview = false;
      _aiGuidanceController.clear();
      _captionLanguage = 'auto';
      _fileNameController.clear();
      _localFilePathController.clear();
      _sizeBytesController.clear();
      _widthController.clear();
      _heightController.clear();
      _scheduledAtController.clear();
      _selectedScheduleDate = null;
      _selectedScheduleTime = null;
      _resetSeparateSchedule();
      _channelTrimPlan = ChannelTrimPlan.empty;
      _scheduleSubscription = null;
      _isLoadingScheduleSubscription = false;
      _selectedPlatforms.clear();
      _draftUnavailablePlatforms.clear();
      _connectedPlatforms.clear();
      _connectionDetails.clear();
      _channelReadiness.clear();
      _loadedConnections = const [];
      _loadedReadiness = null;
      _readinessLoadError = null;
      _chosenAccountSet = widget.clipGroupAccountSet;
      _channelReadinessSupported = false;
      _channelReadinessError = null;
      _platformSettings = const PlatformPublishSettings();
      _tikTokDirectPostSwitched = false;
      _facebookPageDraftSwitched = false;
      _captionEditingPlatform = SocialPlatform.tiktok;
      _platformValidationTarget = null;
      _recoveredPost = null;
      _platformSettingsFromRestoredDraft = false;
      _postAgainNeedsFirstVideo = false;
      _savedPlatformSettingsBindings.clear();
      _platformDefaultsLoadGeneration++;
      _isLoadingPlatformDefaults = false;
      _blockedSubmissionDraftIds.clear();
      _currentStep = 0;
      _savedFormSnapshot = _formSnapshot;
    });
    if (previousCover != null) {
      unawaited(previousCover.cleanupTemporaryFiles());
    }
    unawaited(_loadDrafts());
    unawaited(_loadConnections());
  }

  Future<void> _loadDrafts() async {
    final generation = ++_draftLoadGeneration;
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    try {
      if (_isClipGroupSharedCaption && !_clipGroupCaptionOwned) {
        throw const AuthSessionChangedException();
      }
      final store = await _readStartupDraft(_resolveDraftStore());
      if (generation != _draftLoadGeneration) return;
      if (store == null) {
        if (mounted) {
          setState(() {
            _isLoadingDrafts = false;
            _draftStoreAvailable = false;
          });
        }
        return;
      }
      final drafts = await _readStartupDraft(store.listDrafts());
      if (!mounted || generation != _draftLoadGeneration) return;
      final groups = store is ClipGroupDraftStore
          ? await _readStartupDraft(
              (store as ClipGroupDraftStore).listClipGroups())
          : <ClipGroupDraft>[];
      if (!mounted || generation != _draftLoadGeneration) return;
      setState(() {
        _clipGroupRecords = {
          for (final group in groups)
            if (group.ownerUserId == owner) group.id: group,
        };
        _drafts = projectClipGroupDrafts(drafts, _clipGroupRecords.values);
        _isLoadingDrafts = false;
        _draftStoreAvailable = true;
      });
      if (_isRestoringInitialDraft && !_initialDraftRestoreAttempted) {
        _initialDraftRestoreAttempted = true;
        if (owner == null ||
            owner != _initialDraftOwnerUserId ||
            owner != PostDeeAuthSessionStore.instance.session.stableUserId) {
          _showDraftOwnerChangedError();
          return;
        }
        try {
          final draft = await _readStartupDraft(
              store.loadDraft(widget.initialDraftId!.trim()));
          if (!mounted || generation != _draftLoadGeneration) return;
          if (owner != PostDeeAuthSessionStore.instance.session.stableUserId ||
              (draft != null && draft.ownerUserId != owner)) {
            _showDraftOwnerChangedError();
            return;
          }
          if (draft == null) {
            setState(() {
              _errorMessage =
                  'เปิดฉบับร่างนี้ไม่ได้ อาจถูกลบแล้ว เลือกฉบับร่างอื่นหรือสร้างโพสต์ใหม่';
            });
          } else {
            await _restoreDraft(draft);
            if (widget.clipGroupEditor) {
              setState(() =>
                  _currentStep = widget.clipGroupEditorStep.clamp(1, 2));
              if (_currentStep == 1) _requestCaptionPreparation();
            } else if (_groupIdForDraft(draft) case final groupId?) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) unawaited(_openSavedClipGroup(groupId));
              });
            }
          }
        } catch (_) {
          if (!mounted || generation != _draftLoadGeneration) return;
          setState(() {
            _errorMessage = 'เปิดฉบับร่างไม่สำเร็จ เลือกฉบับร่างอีกครั้ง';
          });
        }
      }
    } catch (_) {
      if (!mounted || generation != _draftLoadGeneration) return;
      setState(() {
        _isLoadingDrafts = false;
        _draftStoreAvailable = false;
        _errorMessage = 'โหลดฉบับร่างในเครื่องไม่สำเร็จ';
      });
    } finally {
      if (mounted && generation == _draftLoadGeneration) {
        setState(() => _isRestoringInitialDraft = false);
      }
    }
  }

  Future<T> _readStartupDraft<T>(Future<T> read) => _isRestoringInitialDraft
      ? read.timeout(const Duration(seconds: 10))
      : read;

  Future<PublishDraftStore?> _resolveDraftStore() async {
    final injectedStore = widget.draftStore;
    if (injectedStore != null) return injectedStore;

    final ownerUserId = PostDeeAuthSessionStore.instance.session.stableUserId;
    if (ownerUserId == null) {
      _resolvedDraftOwnerUserId = null;
      _draftStoreFuture = null;
      return null;
    }
    if (_resolvedDraftOwnerUserId != ownerUserId || _draftStoreFuture == null) {
      _resolvedDraftOwnerUserId = ownerUserId;
      _draftStoreFuture = createPublishDraftStoreForSession();
    }
    try {
      final store = await _draftStoreFuture;
      if (PostDeeAuthSessionStore.instance.session.stableUserId !=
          ownerUserId) {
        return null;
      }
      return store;
    } catch (_) {
      if (_resolvedDraftOwnerUserId == ownerUserId) {
        _draftStoreFuture = null;
      }
      rethrow;
    }
  }

  Future<void> _loadConnections() async {
    final session = PostDeeAuthSessionStore.instance.captureSession();
    final generation = ++_connectionLoadGeneration;
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    bool isCurrent() =>
        mounted &&
        session.isCurrent &&
        generation == _connectionLoadGeneration &&
        owner == PostDeeAuthSessionStore.instance.session.stableUserId;
    if (mounted) {
      setState(() {
        _clearTikTokDurationLimit();
        _isLoadingConnections = true;
        _connectionsErrorMessage = null;
        _connectionsErrorBlocked = false;
        _channelReadinessError = null;
      });
    }

    try {
      final loader =
          widget.loadSocialConnections ?? _apiClient.listSocialConnections;
      final results = await _readConnectionsRetryingOnce(loader, isCurrent);
      if (!isCurrent()) return;

      List<SocialPublishingConnectionReadiness>? readiness;
      String? readinessError;
      try {
        readiness = await _fetchChannelReadiness();
      } catch (error) {
        readinessError = apiErrorMessage(error,
            languageCode: 'th',
            fallbackMessage:
                'ยังตรวจไม่ได้ว่าโพสต์ได้ไหม กด “ตรวจอีกครั้ง” ก่อนโพสต์');
      }
      if (!isCurrent()) return;

      setState(() {
        _connectionsOwnerUserId = owner;
        _loadedConnections = results;
        _loadedReadiness = readiness;
        _readinessLoadError = readinessError;
        _applyLoadedConnections();
      });
    } catch (_) {
      if (!isCurrent()) return;
      setState(() {
        _draftUnavailablePlatforms.addAll(_selectedPlatforms);
        _connectedPlatforms.clear();
        _connectionDetails.clear();
        _loadedConnections = const [];
        _loadedReadiness = null;
        _selectedPlatforms.clear();
        _connectionsErrorMessage =
            'ตรวจสอบช่องทางที่เชื่อมต่อไม่สำเร็จ ลองใหม่อีกครั้ง';
        // Next was pressed while this check ran, so the failure answers it.
        if (_errorMessage == _waitingForConnectionsMessage &&
            _currentStep == 2) {
          _connectionsErrorBlocked = true;
        }
      });
    } finally {
      if (isCurrent()) {
        setState(() {
          _isLoadingConnections = false;
          // The check is over, so "please wait" no longer holds.
          if (_errorMessage == _waitingForConnectionsMessage) {
            _errorMessage = null;
          }
        });
        unawaited(_loadTikTokDurationLimit());
      }
    }
  }

  /// Reads the connected channels, trying once more after a failure that can
  /// pass by itself: a dropped connection (often the first request after the
  /// app comes back from a browser), a timeout or a server error. A refusal
  /// such as 401 or 403 is not retried.
  Future<List<SocialConnectionResult>> _readConnectionsRetryingOnce(
      Future<List<SocialConnectionResult>> Function() read,
      bool Function() isCurrent) async {
    try {
      return await read();
    } on AuthSessionChangedException {
      rethrow;
    } catch (error) {
      if (!isCurrent() ||
          (error is ApiException && !_isRetryablePublishApiError(error))) {
        rethrow;
      }
      return read();
    }
  }

  SocialPlatform? _platformFromApiValue(String apiValue) {
    for (final platform in SocialPlatform.values) {
      if (platform.apiValue == apiValue.toUpperCase()) {
        return platform;
      }
    }
    return null;
  }

  String? _socialConnectionIdentity(SocialConnectionResult connection) {
    final displayName = connection.displayName?.trim() ?? '';
    if (displayName.isNotEmpty) return displayName;
    final externalAccountId = connection.externalAccountId?.trim() ?? '';
    return externalAccountId.isEmpty ? null : externalAccountId;
  }

  SocialPlatform? get _selectedPlatformWithoutIdentity => _selectedPlatforms
      .where(
        (platform) =>
            _connectionDetails[platform] == null ||
            _socialConnectionIdentity(_connectionDetails[platform]!) == null,
      )
      .firstOrNull;

  void _showMissingConnectionIdentityError() {
    setState(() {
      _errorMessage =
          'ยังตรวจไม่ได้ว่าจะโพสต์ลงบัญชีหรือเพจไหน กด “ตรวจอีกครั้ง” หรือเชื่อมต่ออีกครั้ง';
      _successMessage = null;
    });
  }

  Future<void> _openConnections() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => const ConnectionsScreen(),
      ),
    );
    if (mounted) {
      await _loadConnections();
    }
  }

  Future<void> _verifyPhoneFromChecklist() async {
    final verifyPhone = widget.verifyPhone;
    if (verifyPhone == null || _formBusy) return;
    await verifyPhone(context);
    if (mounted) await _loadPostQuota();
  }

  // Plans without AI captions get the package screen instead of an error.
  Future<void> _openPaywallForAiCaptions() async {
    final openPaywall = widget.openPaywall;
    if (openPaywall != null) {
      await openPaywall(context);
    } else {
      await Navigator.of(context).push<void>(MaterialPageRoute<void>(
          builder: (_) =>
              PaywallScreen(loadSubscription: widget.loadSubscription)));
    }
    if (!mounted) return;
    unawaited(_loadCaptionQuota());
    unawaited(_loadPostQuota());
  }

  // Any shape can be posted. A clip that is not 9:16 gets a quiet note on
  // the clip step about the padded copy Facebook (and, for landscape,
  // YouTube) receives.
  Widget _buildAspectNotice() {
    final width = _readPositiveInt(_widthController);
    final height = _readPositiveInt(_heightController);
    if (width == null ||
        height == null ||
        isVerticalNineBySixteen(width: width, height: height)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: PostDeeNotice(
        key: const ValueKey('uploader-aspect-notice'),
        message: width > height
            ? uploaderText(
                context,
                'โพสต์คลิปแนวนอนได้ · สำหรับ Facebook และ YouTube จะเติมแถบดำบนล่างให้อัตโนมัติ',
                'Landscape videos can be posted. Facebook and YouTube get black bars above and below automatically.')
            : uploaderText(
                context,
                'คลิปนี้ไม่ใช่ 9:16 · สำหรับ Facebook จะเติมแถบดำให้อัตโนมัติ',
                'This video is not 9:16. Facebook gets black bars added automatically.'),
        icon: Icons.info_outline_rounded,
        subtle: true,
      ),
    );
  }

  // Shows what blocks the first post before the seller writes a caption,
  // instead of surfacing it on the channels step or at submit.
  Widget _buildPostingChecklist() {
    final needsPhone = _postQuota?.requiresPhoneVerification == true;
    final needsConnection = !_isLoadingConnections &&
        _connectionsErrorMessage == null &&
        _connectedPlatforms.isEmpty;
    if (!needsPhone && !needsConnection) return const SizedBox.shrink();
    final textTheme = Theme.of(context).textTheme;
    Widget row({
      required Key key,
      required IconData icon,
      required String title,
      required String subtitle,
      Key? actionKey,
      String? actionLabel,
      VoidCallback? onAction,
    }) =>
        Padding(
          key: key,
          padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceSm),
          child: LayoutBuilder(builder: (context, constraints) {
            final action = onAction != null && actionLabel != null
                ? TextButton(
                    key: actionKey,
                    onPressed: _formBusy ? null : onAction,
                    child: UploaderText(actionLabel),
                  )
                : null;
            // Narrow screens and large text put the action under the copy
            // so neither gets squeezed.
            final stackAction = constraints.maxWidth < 320 ||
                MediaQuery.textScalerOf(context).scale(14) > 18;
            return Row(
                crossAxisAlignment: stackAction
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.center,
                children: [
                  Icon(icon, size: 20, color: AppTheme.accentCyanInk),
                  const SizedBox(width: AppTheme.spaceSm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        UploaderText(title,
                            style: textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w600)),
                        UploaderText(subtitle,
                            style: textTheme.bodySmall
                                ?.copyWith(color: AppTheme.textSecondary)),
                        if (stackAction && action != null) action,
                      ],
                    ),
                  ),
                  if (!stackAction && action != null) action,
                ]);
          }),
        );

    return Container(
      key: const ValueKey('uploader-posting-checklist'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 4),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.tileRadius),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UploaderText('ก่อนเริ่มโพสต์',
              style: textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700)),
          if (needsPhone)
            row(
              key: const ValueKey('uploader-checklist-verify-phone'),
              icon: Icons.phone_iphone_rounded,
              title: 'ยืนยันเบอร์โทร',
              subtitle: widget.verifyPhone == null
                  ? 'แพ็กเกจ Basic ต้องยืนยันก่อน ยืนยันได้ที่หน้าบัญชี'
                  : 'แพ็กเกจ Basic ต้องยืนยันก่อนโพสต์',
              actionKey:
                  const ValueKey('uploader-checklist-verify-phone-button'),
              actionLabel: 'ยืนยัน',
              onAction: widget.verifyPhone == null
                  ? null
                  : () => unawaited(_verifyPhoneFromChecklist()),
            ),
          if (needsPhone && needsConnection)
            Divider(height: 1, color: AppTheme.border),
          if (needsConnection)
            row(
              key: const ValueKey('uploader-checklist-connect'),
              icon: Icons.link_rounded,
              title: 'เชื่อมโซเชียลอย่างน้อย 1 ช่องทาง',
              subtitle: 'TikTok, YouTube Shorts, Instagram หรือ Facebook',
              actionKey: const ValueKey('uploader-checklist-connect-button'),
              actionLabel: 'เชื่อมต่อ',
              onAction: () => unawaited(_openConnections()),
            ),
        ],
      ),
    );
  }

  void _prefillPostAgain() {
    if (widget.clipGroupEditor ||
        widget.clipGroupSharedCaptionController != null ||
        (widget.initialDraftId?.trim().isNotEmpty ?? false)) {
      return;
    }
    _captionController.text = widget.initialCaption ?? '';
    final settings = widget.initialPlatformSettings;
    if (settings != null) {
      _platformSettings = settings;
      // Explicitly carried post choices take precedence over stored defaults,
      // while the usual connection, media and fresh-consent checks still run.
      _platformSettingsFromRestoredDraft = true;
      _postAgainNeedsFirstVideo = true;
      _clearTikTokFreshness();
    }
    for (final value in widget.initialPlatformApiValues) {
      final platform = _platformFromApiValue(value);
      if (platform != null) _draftUnavailablePlatforms.add(platform);
    }
  }

  /// Loads an injected clip (e.g. the rendered output handed over from the
  /// editor) into the form fields the post flow reads from.
  void _prefillInitialVideo() {
    final path = widget.initialVideoPath?.trim() ?? '';

    if (path.isEmpty) {
      return;
    }

    final name = (widget.initialVideoName ?? '').trim().isNotEmpty
        ? widget.initialVideoName!.trim()
        : _readFileNameFromPath(path);

    _selectedVideoName = name;
    _setVideoDuration(widget.initialVideoDurationSeconds);
    _localFilePathController.text = path;
    _fileNameController.text = name;

    final sizeBytes = widget.initialVideoSizeBytes;
    if (sizeBytes != null && sizeBytes > 0) {
      _sizeBytesController.text = sizeBytes.toString();
    }
    if (widget.initialVideoWidth != null) {
      _widthController.text = widget.initialVideoWidth!.toString();
    }
    if (widget.initialVideoHeight != null) {
      _heightController.text = widget.initialVideoHeight!.toString();
    }
  }

  @override
  void dispose() {
    _preparingClip?.cancel();
    _preparingClip = null;
    _clipSplitGeneration++;
    _captionSettingsChanges.dispose();
    _replaceCaptionPreparation(null);
    _discardKeptPublishPreparation();
    WidgetsBinding.instance.removeObserver(this);
    PostDeeAuthSessionStore.instance
        .removeListener(_handleCaptionQuotaSessionChanged);
    PostDeeAuthSessionStore.instance
        .removeListener(_handleChannelPresetOwnerChanged);
    _channelPresetsGeneration++;
    _captionQuotaRequestId++;
    _connectionLoadGeneration++;
    _videoDurationReadGeneration++;
    _cancelVideoDurationRead();
    _postQuotaRequestId++;
    _localFilePathController.removeListener(_handlePostQuotaClipChanged);
    _aiGuidanceController.removeListener(_queueClipGroupCaptionNotifications);
    _captionGeneration++;
    // A seller who left asked first; when the app removes this screen, the
    // closed request releases the caption's credits. Never a cancel call.
    _abortAiCaptionRequest();
    _dismissCaptionCancelSheet(afterFrame: true);
    _captionQuotaRefreshTimer?.cancel();
    _captionStyleGeneration++;
    _captionValidationGeneration++;
    _draftSavedTimer?.cancel();
    for (final controller in [
      _captionController,
      _aiGuidanceController,
      _localFilePathController,
      _scheduledAtController,
    ]) {
      controller.removeListener(_handleFeedbackTextChanged);
    }
    _captionFocusNode.dispose();
    PostDeeAuthSessionStore.instance
        .removeListener(_handleCaptionStyleOwnerChanged);
    _posterGeneration++;
    unawaited(_videoPoster?.cleanupTemporaryFiles() ?? Future<void>.value());
    if (widget.draftStore == null || widget.clipGroupEditor) {
      PostDeeAuthSessionStore.instance.removeListener(_handleDraftOwnerChanged);
    }
    final cover = _coverResult;
    _coverResult = null;
    if (cover != null) {
      unawaited(cover.cleanupTemporaryFiles());
    }
    if (_ownsCaptionController) _captionController.dispose();
    _fileNameController.dispose();
    _localFilePathController.dispose();
    _sizeBytesController.dispose();
    _widthController.dispose();
    _heightController.dispose();
    _scheduledAtController.dispose();
    _aiGuidanceController.dispose();
    _formScrollController.dispose();
    _clipCaptionComposer?.dispose();
    super.dispose();
  }

  Future<void> _openCoverEditor() async {
    final localFilePath = _localFilePathController.text.trim();
    final videoName = (_selectedVideoName ?? '').trim();
    final videoFile = localFilePath.isEmpty ? null : File(localFilePath);

    if (videoFile == null || videoName.isEmpty || !videoFile.existsSync()) {
      setState(() {
        _errorMessage = 'เลือกคลิปจากเครื่องก่อนเลือกหน้าปก';
        _successMessage = null;
      });
      return;
    }

    final request = CoverEditorRequest(
      videoFile: videoFile,
      videoName: videoName,
      platforms:
          SocialPlatform.values.where(_selectedPlatforms.contains).toList(),
      initialResult: _coverResult,
    );
    final result = widget.openCoverEditor != null
        ? await widget.openCoverEditor!(context, request)
        : await Navigator.of(context).push<CoverEditorResult>(
            MaterialPageRoute<CoverEditorResult>(
              builder: (context) => CoverEditorScreen(
                videoFile: request.videoFile,
                videoName: request.videoName,
                platforms: request.platforms,
                initialResult: request.initialResult,
                processCover: widget.coverImageProcessor,
              ),
            ),
          );

    if (result == null) return;
    if (!mounted) {
      await result.cleanupTemporaryFiles();
      return;
    }

    final previousCover = _coverResult;
    setState(() {
      _clearTikTokFreshness();
      _coverResult = result;
      _errorMessage = null;
      // The new cover image is the confirmation; no extra notice.
      _successMessage = null;
    });
    if (previousCover != null && !identical(previousCover, result)) {
      unawaited(previousCover.cleanupTemporaryFiles());
    }
  }

  Future<CoverEditorResult> _readCoverForUpload({
    required File videoFile,
    required String fileName,
  }) async {
    final cover = _coverResult;
    if (cover == null) {
      throw const CoverImageException('ยังไม่ได้เลือกหน้าปก');
    }
    if (cover.imageFile.existsSync() && cover.imageFile.lengthSync() > 0) {
      return cover;
    }

    if (mounted) {
      setState(() {
        _successMessage = 'กำลังสร้างไฟล์หน้าปกใหม่...';
      });
    }
    final processor =
        widget.coverImageProcessor ?? FfmpegCoverImageProcessor().call;
    final regenerated = await processor(
      CoverImageRequest(
        videoFile: videoFile,
        fileName: fileName,
        design: cover.design,
        durationMs: cover.durationMs,
      ),
    );
    if (!mounted) {
      await regenerated.cleanupTemporaryFiles();
      throw const CoverImageException('ยกเลิกการสร้างหน้าปกแล้ว');
    }
    setState(() => _coverResult = regenerated);
    if (!identical(cover, regenerated)) {
      unawaited(cover.cleanupTemporaryFiles());
    }
    return regenerated;
  }

  int? _readPositiveInt(TextEditingController controller) {
    final value = int.tryParse(controller.text.trim());

    if (value == null || value < 1) {
      return null;
    }

    return value;
  }

  DateTime? _readScheduledAt() {
    final value = _scheduledAtController.text.trim();

    if (value.isEmpty) {
      return null;
    }

    return DateTime.tryParse(value);
  }

  DateTime _scheduleDateFromToday(int daysFromToday) {
    final now = widget.now().toLocal();
    final today = DateTime(now.year, now.month, now.day);

    return today.add(Duration(days: daysFromToday));
  }

  void _syncScheduledAt() {
    final date = _selectedScheduleDate;
    final time = _selectedScheduleTime;

    if (date == null || time == null) {
      _scheduledAtController.clear();
      return;
    }

    // Build the local wall-clock time the user picked, then send it in UTC so
    // the backend stores an absolute instant regardless of server timezone.
    _scheduledAtController.text = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    ).toUtc().toIso8601String();
  }

  void _setScheduledDate(DateTime date) {
    _selectedScheduleDate = DateTime(date.year, date.month, date.day);
    _selectedScheduleTime ??= const TimeOfDay(hour: 18, minute: 30);
    _syncScheduledAt();
  }

  void _setScheduledTime(TimeOfDay time) {
    _selectedScheduleDate ??= _scheduleDateFromToday(1);
    _selectedScheduleTime = time;
    _syncScheduledAt();
  }

  Future<void> _setQuickScheduleDay(int daysFromToday) async {
    if (_scheduleSubscription == null && await _loadSchedulePolicy() == null) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _setScheduledDate(_scheduleDateFromToday(daysFromToday));
    });
  }

  Future<void> _setQuickScheduleTime(TimeOfDay time) async {
    if (_scheduleSubscription == null && await _loadSchedulePolicy() == null) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _setScheduledTime(time);
    });
  }

  Future<void> _pickCustomScheduleTime() async {
    final session = PostDeeAuthSessionStore.instance.captureSession();
    final generation = _draftLoadGeneration;
    bool stillCurrent() =>
        mounted && session.isCurrent && generation == _draftLoadGeneration;
    if (_scheduleSubscription == null && await _loadSchedulePolicy() == null) {
      return;
    }
    if (!mounted || !stillCurrent()) return;
    final picked = await showPostDeeTimePicker(
      context: context,
      languageCode: postDeeLanguageCode(context),
      initialTime:
          _selectedScheduleTime ?? const TimeOfDay(hour: 18, minute: 30),
      date: _selectedScheduleDate ?? _scheduleDateFromToday(1),
    );

    if (picked == null || !stillCurrent()) {
      return;
    }

    setState(() {
      _setScheduledTime(picked);
    });
  }

  Future<void> _pickCustomScheduleDate() async {
    final subscription = await _loadSchedulePolicy();
    if (subscription == null || !mounted) return;
    final limit = postScheduleLimitForPlan(subscription.plan)!;
    final today = _scheduleDateFromToday(0);
    final lastDate = today.add(limit);
    final selected = _selectedScheduleDate ?? _scheduleDateFromToday(1);
    final picked = await showDatePicker(
      context: context,
      // A restored draft may exceed a newly downgraded plan. Clamp only the
      // picker's initial focus; never silently rewrite the saved schedule.
      initialDate: selected.isBefore(today)
          ? today
          : selected.isAfter(lastDate)
              ? lastDate
              : selected,
      firstDate: today,
      lastDate: lastDate,
    );

    if (picked == null || !mounted) {
      return;
    }

    setState(() {
      _setScheduledDate(picked);
    });
  }

  String _readFileNameFromPath(String path) {
    final parts = path.split(RegExp(r'[\\/]'));
    final fileName = parts.isEmpty ? path : parts.last;

    return fileName.trim();
  }

  Future<SubscriptionStatusResult> _loadSubscription() async {
    final loader =
        widget.loadSubscription ?? _apiClient.loadCurrentSubscription;
    return loader();
  }

  Future<SubscriptionStatusResult?> _loadSchedulePolicy() async {
    if (_isLoadingScheduleSubscription) return null;
    final generation = _draftLoadGeneration;
    setState(() => _isLoadingScheduleSubscription = true);
    try {
      final subscription = await _loadSubscription();
      if (!mounted || generation != _draftLoadGeneration) return null;
      if (!subscription.canSchedule ||
          postScheduleLimitForPlan(subscription.plan) == null) {
        setState(() {
          _scheduleSubscription = null;
          _errorMessage = schedulePaidPlanMessage;
          _successMessage = null;
        });
        if (_formScrollController.hasClients) _formScrollController.jumpTo(0);
        return null;
      }
      setState(() {
        _scheduleSubscription = subscription;
        _errorMessage = null;
        _successMessage = null;
      });
      return subscription;
    } catch (_) {
      if (mounted && generation == _draftLoadGeneration) {
        setState(() {
          _scheduleSubscription = null;
          _errorMessage = scheduleSubscriptionUnavailableMessage;
          _successMessage = null;
        });
        if (_formScrollController.hasClients) _formScrollController.jumpTo(0);
      }
      return null;
    } finally {
      if (mounted && generation == _draftLoadGeneration) {
        setState(() => _isLoadingScheduleSubscription = false);
      }
    }
  }

  Future<UploadResult> _uploadCaptionFile({
    required CreateUploadRequest request,
    required File file,
    required bool Function() stillCurrent,
    VoidCallback? onRetry,
  }) {
    final createUpload = widget.createUpload ?? _apiClient.createUpload;
    final uploadFile = widget.uploadVideoFile ?? _apiClient.uploadVideoFile;
    return createAndUploadFileWithRetry(
      request: request,
      file: file,
      createUpload: (request) async {
        if (_isClipGroupSharedCaption &&
            !await _validateInlineCaptionContext(stillCurrent)) {
          throw const _ObsoleteCaptionException();
        }
        if (!stillCurrent()) throw const _ObsoleteCaptionException();
        return createUpload(request);
      },
      uploadFile: (upload, file) async {
        if (_isClipGroupSharedCaption &&
            !await _validateInlineCaptionContext(stillCurrent)) {
          throw const _ObsoleteCaptionException();
        }
        if (!stillCurrent()) throw const _ObsoleteCaptionException();
        return uploadFile(upload, file);
      },
      onRetry: () {
        if (stillCurrent()) onRetry?.call();
      },
    );
  }

  // Prepares the clip media on this device only: nothing is uploaded until the
  // seller taps generate, so opening the AI section never sends audio or video.
  // Standard sends a whole small clip or its audio; Smart sends a 480p preview
  // video with its audio for large clips. A failure is returned, not shown, so a
  // background preparation never puts an error on screen before the tap.
  Future<_PreparedCaptionMedia> _prepareCaptionMedia(String tier,
      {required CaptionVisualProxyCancellation previewCancellation}) async {
    try {
      return await _prepareCaptionMediaOrThrow(tier, previewCancellation);
    } catch (_) {
      return const _PreparedCaptionMediaFailed(
          'เกิดข้อผิดพลาดระหว่างที่ AI เขียนแคปชั่น');
    }
  }

  Future<_PreparedCaptionMedia> _prepareCaptionMediaOrThrow(String tier,
      CaptionVisualProxyCancellation previewCancellation) async {
    final localFilePath = _localFilePathController.text.trim();
    final localVideoFile = localFilePath.isEmpty ? null : File(localFilePath);
    final fileName = _fileNameController.text.trim().isNotEmpty
        ? _fileNameController.text.trim()
        : localVideoFile == null
            ? (_selectedVideoName ?? '').trim()
            : _readFileNameFromPath(localFilePath);
    var sizeBytes = _readPositiveInt(_sizeBytesController);
    final width = _readPositiveInt(_widthController);
    final height = _readPositiveInt(_heightController);
    final hasDimensions = width != null && height != null;

    if (localVideoFile == null) {
      return const _PreparedCaptionMediaFailed(
          'เลือกคลิปจากเครื่องก่อนให้ AI เขียนแคปชั่น');
    }
    if (!localVideoFile.existsSync()) {
      return const _PreparedCaptionMediaFailed('ไม่พบไฟล์วิดีโอในเครื่อง');
    }
    sizeBytes ??= localVideoFile.lengthSync();
    if (fileName.isEmpty || sizeBytes < 1) {
      return const _PreparedCaptionMediaFailed(
          'ไฟล์คลิปนี้ใช้ไม่ได้ ลองเลือกคลิปอื่น');
    }

    // A clip Gemini can take whole (with room for the frames) is sent whole,
    // so it also sees the video, in both modes.
    if (sizeBytes <= aiCaptionWholeClipMaxBytes) {
      return _PreparedCaptionMediaReady(
        file: localVideoFile,
        isAudio: false,
        request: CreateUploadRequest(
          fileName: fileName,
          contentType: 'video/mp4',
          sizeBytes: sizeBytes,
          purpose: 'ai-caption-video',
          width: hasDimensions ? width : null,
          height: hasDimensions ? height : null,
        ),
      );
    }

    // Smart watches a preview of the whole clip and never silently drops it.
    if (tier == captionTierSmart) {
      return _prepareCaptionPreview(localVideoFile,
          smart: true, cancellation: previewCancellation);
    }

    // A bigger clip could only ever get the template caption, so Standard
    // sends its audio instead and still gets a real AI caption.
    CaptionAudioArtifact audio;
    try {
      audio = await (widget.extractCaptionAudio ?? CaptionAudioExtractor().extract)(
          localVideoFile);
    } on CaptionAudioExtractionException {
      // A silent clip can still contain useful visual evidence. Keep the
      // upload inside the API media budget instead of sending a doomed file.
      return _prepareCaptionPreview(localVideoFile,
          smart: false, cancellation: previewCancellation);
    }
    final audioSizeBytes = audio.file.lengthSync();
    if (audioSizeBytes > aiCaptionClipMaxBytes) {
      await _cleanupBestEffort(audio.cleanup);
      return const _PreparedCaptionMediaFailed(
          'คลิปยาวเกินไปสำหรับ AI แคปชั่น ลองตัดให้สั้นลงแล้วลองใหม่');
    }
    return _PreparedCaptionMediaReady(
      file: audio.file,
      isAudio: true,
      cleanup: audio.cleanup,
      request: CreateUploadRequest(
        fileName: _readFileNameFromPath(audio.file.path),
        contentType: 'audio/mp4',
        sizeBytes: audioSizeBytes,
        purpose: 'ai-edit-audio',
      ),
    );
  }

  Future<_PreparedCaptionMedia> _prepareCaptionPreview(File source,
      {required bool smart,
      required CaptionVisualProxyCancellation cancellation}) async {
    CaptionVisualProxyArtifact? proxy;
    final previousEncode = _captionPreviewEncode;
    final thisEncode = Completer<void>();
    _captionPreviewEncode = thisEncode.future;
    try {
      // A replaced preview was cancelled before this one began and stops at
      // once; waiting for it keeps the phone on one whole-clip encode.
      await previousEncode;
      if (cancellation.isCancelled) {
        throw const CaptionVisualProxyException(
            CaptionVisualProxyFailure.cancelled);
      }
      final cancellable = widget.extractCancellableCaptionVisualProxy;
      final legacy = widget.extractCaptionVisualProxy;
      proxy = cancellable != null
          ? await cancellable(source, cancellation)
          : legacy != null
              ? await legacy(source)
              : await CaptionVisualProxyExtractor.captionPreview()
                  .extract(source, cancellation: cancellation);
      final size = proxy.file.lengthSync();
      if (size < 1 || size > aiCaptionClipMaxBytes) {
        throw const CaptionVisualProxyException(
            CaptionVisualProxyFailure.emptyOutput);
      }
      return _PreparedCaptionMediaReady(
        file: proxy.file,
        isAudio: false,
        cleanup: proxy.cleanup,
        request: CreateUploadRequest(
          fileName: _readFileNameFromPath(proxy.file.path),
          contentType: 'video/mp4',
          sizeBytes: size,
          purpose: 'ai-caption-video',
        ),
      );
    } catch (_) {
      final failedProxy = proxy;
      if (failedProxy != null) await _cleanupBestEffort(failedProxy.cleanup);
      return smart
          ? const _PreparedCaptionMediaFailed(aiCaptionSmartPreviewFailedMessage,
              smartPreviewFailed: true)
          : const _PreparedCaptionMediaFailed(
              'เตรียมคลิปสำหรับ AI ไม่สำเร็จ ลองเลือกคลิปที่สั้นลงแล้วลองใหม่');
    } finally {
      thisEncode.complete();
    }
  }

  // Extracts the still frames locally; frames are an enhancement, so any
  // failure means no frames rather than an error.
  Future<List<File>> _prepareCaptionFrames(String sourcePath) async {
    if (sourcePath.isEmpty) return const [];
    final videoFile = File(sourcePath);
    if (!videoFile.existsSync()) return const [];
    try {
      final extractor = widget.extractFrames ?? FfmpegClipFrameExtractor().call;
      return await extractor(videoFile, maxFrames: aiCaptionMaxFrames);
    } catch (_) {
      return const [];
    }
  }

  bool get _canPrepareCaptionMedia =>
      mounted &&
      _captionPreparationRequested &&
      !_isGeneratingCaption &&
      _captionQuota?.isPaid == true &&
      _localFilePathController.text.trim().isNotEmpty;

  // The caption step holds the AI button, so opening it starts the local
  // preparation as the AI settings do. Measured on a real phone, preparing
  // after the tap used most of the 30 s limit. Nothing leaves the phone
  // until the seller taps generate, and free plans prepare nothing.
  void _requestCaptionPreparation() {
    _captionPreparationRequested = true;
    _maybeStartCaptionPreparation();
  }

  // Starts local preparation while the seller chooses channels or the mode.
  void _maybeStartCaptionPreparation() {
    if (!_canPrepareCaptionMedia) return;
    final sourcePath = _localFilePathController.text.trim();
    final tier = _effectiveCaptionTier;
    final current = _captionPreparation;
    if (current != null &&
        current.sourcePath == sourcePath &&
        current.tier == tier) {
      return;
    }
    // The old preview encode stops before a new one starts.
    current?.previewCancellation?.cancel();
    _replaceCaptionPreparation(_newCaptionPreparation(
      sourcePath,
      tier,
      current != null && current.sourcePath == sourcePath
          ? current.takeFramesForReuse()
          : _prepareCaptionFrames(sourcePath),
    ));
  }

  _CaptionPreparation _newCaptionPreparation(
      String sourcePath, String tier, Future<List<File>> frames) {
    final previewCancellation = CaptionVisualProxyCancellation();
    return _CaptionPreparation(
      sourcePath: sourcePath,
      tier: tier,
      previewCancellation: previewCancellation,
      media: _prepareCaptionMedia(tier,
          previewCancellation: previewCancellation),
      frames: frames,
    );
  }

  void _replaceCaptionPreparation(_CaptionPreparation? next) {
    final previous = _captionPreparation;
    _captionPreparation = next;
    if (previous != null && !identical(previous, next)) {
      unawaited(previous.discard(_readSourceFile(previous.sourcePath)));
    }
  }

  File _readSourceFile(String sourcePath) => File(sourcePath);

  // Hands the matching preparation to a generation, or prepares now.
  _CaptionPreparation _takeCaptionPreparation(String tier) {
    final sourcePath = _localFilePathController.text.trim();
    final current = _captionPreparation;
    _captionPreparation = null;
    if (current != null &&
        current.sourcePath == sourcePath &&
        current.tier == tier) {
      return current;
    }
    final reusedFrames = current != null && current.sourcePath == sourcePath
        ? current.takeFramesForReuse()
        : null;
    if (current != null) {
      unawaited(current.discard(_readSourceFile(current.sourcePath)));
    }
    return _newCaptionPreparation(
        sourcePath, tier, reusedFrames ?? _prepareCaptionFrames(sourcePath));
  }

  // A generation that ran out of time while the phone was still preparing
  // gives the preparation back, so a retry picks the preview up where it is
  // instead of encoding the whole clip again. Anything else discards it.
  void _returnCaptionPreparation(
      _CaptionPreparation preparation, bool keepForRetry) {
    if (keepForRetry &&
        mounted &&
        _captionPreparation == null &&
        preparation.sourcePath == _localFilePathController.text.trim() &&
        preparation.tier == _effectiveCaptionTier &&
        preparation.previewCancellation?.isCancelled != true) {
      _captionPreparation = preparation;
      return;
    }
    unawaited(preparation.discard(File(preparation.sourcePath)));
  }

  Future<({String s3Key, bool isAudio})?> _uploadSelectedClipForAiCaption(
    _PreparedCaptionMedia prepared,
    bool Function() stillCurrent,
  ) async {
    switch (prepared) {
      case _PreparedCaptionMediaFailed(:final message, :final smartPreviewFailed):
        if (mounted && stillCurrent()) {
          setState(() {
            _aiCaptionErrorMessage = message;
            _smartPreviewFailed = smartPreviewFailed;
          });
        }
        return null;
      case _PreparedCaptionMediaReady ready:
        void showRetryMessage() {
          if (mounted) {
            setState(() {
              _successMessage = 'กำลังลองอัปโหลดอีกครั้ง...';
            });
          }
        }

        try {
          final upload = await _uploadCaptionFile(
            request: ready.request,
            file: ready.file,
            stillCurrent: stillCurrent,
            onRetry: showRetryMessage,
          );
          return (s3Key: upload.videoS3Key, isAudio: ready.isAudio);
        } finally {
          final cleanup = ready.cleanup;
          if (cleanup != null) await _cleanupBestEffort(cleanup);
        }
    }
  }

  /// Uploads the prepared still frames (a few at a time, inside the upload
  /// session limit) and returns their storage keys in clip order. Frames are an
  /// enhancement: if an upload fails, this returns an empty list so captioning
  /// continues with the clip media alone instead of erroring.
  Future<List<String>> _uploadAiCaptionFrames(
      List<File> frames, String sourcePath, bool Function() stillCurrent) async {
    try {
      final usable = [
        for (final frame in frames)
          if (frame.existsSync() && frame.lengthSync() > 0) frame,
      ];
      if (!stillCurrent() || usable.isEmpty) return const [];
      final frameKeys = List<String?>.filled(usable.length, null);
      var next = 0;
      Future<void> worker() async {
        while (next < usable.length) {
          final index = next++;
          final frame = usable[index];
          // One frame that cannot be sent no longer drops all the others:
          // on Staging (2026-11-27) a single refused upload sent a Smart
          // caption with no frames. It is tried once more, then skipped.
          for (var attempt = 1; attempt <= 2; attempt++) {
            try {
              final upload = await _uploadCaptionFile(
                request: CreateUploadRequest(
                  fileName: 'frame_${index + 1}.jpg',
                  contentType: 'image/jpeg',
                  sizeBytes: frame.lengthSync(),
                ),
                file: frame,
                stillCurrent: stillCurrent,
              );
              frameKeys[index] = upload.videoS3Key;
              break;
            } on _ObsoleteCaptionException {
              rethrow;
            } catch (_) {
              if (!stillCurrent()) rethrow;
            }
          }
        }
      }

      await Future.wait([
        for (var lane = 0; lane < _captionFrameUploadLanes; lane += 1) worker(),
      ]);
      return frameKeys.whereType<String>().toList();
    } catch (_) {
      return const [];
    } finally {
      await cleanupExtractedCaptionFrames(frames, File(sourcePath));
    }
  }

  void _setAdvancedCaptions(bool enabled) {
    if (_isClipGroupSharedCaption) return;
    if (_formBusy || _isGeneratingCaption || _isChoosingCaption) return;
    FocusScope.of(context).unfocus();
    final previousTikTokCaption = _effectiveCaption(SocialPlatform.tiktok);
    setState(() {
      _invalidateAiCaption(clearPlatformUndo: false);
      final captions = _platformSettings.platformCaptions;
      _platformSettings = _platformSettings.copyWith(
        usePlatformCaptions: enabled,
        platformCaptions: enabled && captions.isEmpty
            ? {for (final platform in captionPlatforms)
                platform: _captionController.text}
            : captions,
      );
      if (_effectiveCaption(SocialPlatform.tiktok) != previousTikTokCaption) {
        _clearTikTokFreshness();
      }
      _errorMessage = null;
    });
  }

  void _editPlatformCaption(SocialPlatform platform, String text) {
    final previousTikTokCaption = _effectiveCaption(SocialPlatform.tiktok);
    setState(() {
      _clearAiCaptionReady();
      _clearCaptionValidation();
      _clearDraftSavedFeedback();
      _platformSettings = _platformSettings.copyWith(platformCaptions: {
        ..._platformSettings.platformCaptions,
        platform: text,
      });
      if (_effectiveCaption(SocialPlatform.tiktok) != previousTikTokCaption) {
        _clearTikTokFreshness();
      }
      _errorMessage = null;
    });
  }

  void _setAiCaptionPlatforms(Set<SocialPlatform> selected) {
    if (_formBusy || _isGeneratingCaption || _isSavingCaptionStyle ||
        _platformCaptionPreviewContext != null) {
      return;
    }
    setState(() {
      _platformSettings = _platformSettings.copyWith(aiCaptionPlatforms: {
        for (final platform in captionPlatforms)
          if (selected.contains(platform)) platform,
      });
      _clearAiCaptionReady();
      _clearDraftSavedFeedback();
      _aiCaptionErrorMessage = null;
    });
  }

  String _aiCaptionTargetSnapshot() => jsonEncode([
        _clipCaptionComposer?.snapshot,
        for (final platform in captionPlatforms)
          if (_platformSettings.aiCaptionPlatforms.contains(platform))
            [platform.apiValue, _platformSettings.platformCaptions[platform]],
      ]);

  void _undoPlatformAiCaption() {
    final previous = _platformCaptionsBeforeAi;
    if (previous == null || _formBusy || _isGeneratingCaption) return;
    setState(() {
      final previousTikTokCaption = _effectiveCaption(SocialPlatform.tiktok);
      final restored = Map.of(_platformSettings.platformCaptions);
      for (final platform in _platformCaptionUndoPlatforms) {
        if (previous.containsKey(platform)) {
          restored[platform] = previous[platform]!;
        } else {
          restored.remove(platform);
        }
      }
      _platformSettings = _platformSettings.copyWith(
          platformCaptions: restored,
          youtubeAiTitle: _platformYoutubeAiTitleBeforeAi);
      if (_effectiveCaption(SocialPlatform.tiktok) != previousTikTokCaption) {
        _clearTikTokFreshness();
      }
      _platformCaptionsBeforeAi = null;
      _platformCaptionUndoPlatforms = const {};
      _clearCaptionLearningBaseline();
      _clearCaptionValidation();
      _clearDraftSavedFeedback();
      _captionNeedsReview = _platformCaptionReviewBeforeAi;
      _aiCaptionFallbackMessage = null;
      _aiCaptionErrorMessage = null;
    });
  }

  void _undoSharedAiCaption() {
    final previous = _sharedCaptionBeforeAi;
    if (previous == null || _formBusy || _isGeneratingCaption) return;
    setState(() {
      _captionController.value = TextEditingValue(
        text: previous.text,
        selection: TextSelection.collapsed(offset: previous.text.length),
      );
      _captionNeedsReview = previous.needsReview;
      _aiCaptionFallbackMessage = previous.fallbackMessage;
      _aiCaptionSeoKeywords = previous.seoKeywords;
      _platformSettings =
          _platformSettings.copyWith(youtubeAiTitle: previous.youtubeAiTitle);
      _sharedCaptionBeforeAi = null;
      _clearCaptionLearningBaseline();
      _clearCaptionValidation();
      _clearDraftSavedFeedback();
      _aiCaptionErrorMessage = null;
    });
  }

  String _captionFallbackNotice(RealClipCaptionResult caption) {
    final message = caption.fallbackReason == 'INSUFFICIENT_EVIDENCE'
        ? 'AI ยังจับเนื้อหาคลิปได้ไม่พอ ลองใช้คลิปที่มีเสียงพูดหรือภาพชัดเจนขึ้น ข้อความเดิมยังอยู่'
        : 'AI วิเคราะห์คลิปไม่สำเร็จ ข้อความเดิมยังอยู่ ลองใหม่ได้ภายหลัง';
    return '$message${caption.quota.charged ? '' : ' · ไม่ใช้เครดิต AI'}';
  }

  String _formatRealClipCaption(RealClipCaptionResult result) {
    return _formatCaptionParts(result.caption, result.hashtags);
  }

  String _formatCaptionParts(String value, List<String> tags) {
    final caption = value.trim();
    final seenTags = RegExp(r'#[\p{L}\p{M}\p{N}_]+', unicode: true)
        .allMatches(caption)
        .map((match) => match.group(0)!.toLowerCase())
        .toSet();
    final hashtags = <String>[];
    for (final rawTag in tags) {
      final tagBody = rawTag
          .trim()
          .replaceFirst(RegExp(r'^#+'), '')
          .replaceAll(RegExp(r'\s+'), '');
      if (tagBody.isEmpty) continue;
      final tag = '#$tagBody';
      if (seenTags.add(tag.toLowerCase())) hashtags.add(tag);
    }
    final parts = [
      caption,
      if (hashtags.isNotEmpty) hashtags.join(' '),
    ].where((part) => part.isNotEmpty).toList();

    return parts.join('\n\n');
  }

  String? _captionInputContext() {
    try {
      final path = _localFilePathController.text;
      final stat = File(path).statSync();
      if (stat.type != FileSystemEntityType.file || stat.size < 1) return null;
      return jsonEncode([
        _activeDraftId, _draftLoadGeneration, path, stat.size,
        stat.modified.microsecondsSinceEpoch,
        _aiGuidanceController.text.trim(), _captionLanguage,
        _captionWritingProfile.forGeneration.toJson(),
        _platformSettings.usePlatformCaptions,
        if (_platformSettings.usePlatformCaptions)
          for (final platform in captionPlatforms)
            if (_platformSettings.aiCaptionPlatforms.contains(platform)) platform.apiValue,
      ]);
    } catch (_) {
      return null;
    }
  }

  _GeneratedCaptionResult? get _reusableCaptionResult {
    final result = _latestGeneratedCaption;
    if (result == null || !result.session.isCurrent || result.inputContext == null ||
        result.inputContext != _captionInputContext() ||
        (_isClipGroupSharedCaption &&
            (!_clipGroupCaptionOwned || _clipGroupCaptionContextInvalid))) {
      return null;
    }
    return result;
  }

  Future<void> _reopenCaptionResult() async {
    if (_formBusy || _isGeneratingCaption || _isChoosingCaption || _isSavingCaptionStyle) return;
    final result = _reusableCaptionResult;
    if (result == null) return;
    final generation = _captionGeneration;
    final originalText = _captionController.text;
    final originalTargets = _aiCaptionTargetSnapshot();
    bool stillCurrent() => mounted && generation == _captionGeneration &&
        identical(result, _reusableCaptionResult);
    bool textUnchanged() => _captionController.text == originalText &&
        _aiCaptionTargetSnapshot() == originalTargets;
    setState(() => _isChoosingCaption = true);
    try {
      if (!await _validateInlineCaptionContext(stillCurrent) || !stillCurrent()) return;
      await _reviewCaptionResult(result, stillCurrent, textUnchanged, forcePreview: true);
    } finally {
      if (mounted) setState(() => _isChoosingCaption = false);
    }
  }

  Future<void> _reviewCaptionResult(_GeneratedCaptionResult result,
      bool Function() stillCurrent, bool Function() textUnchanged,
      {bool forcePreview = false}) async {
    bool sameInput() => result.session.isCurrent && result.inputContext != null &&
        result.inputContext == _captionInputContext();
    if (!stillCurrent() || !sameInput()) return;
    final advanced = result.captions.isNotEmpty;
    String? selectedCaption;
    final preview = advanced || forcePreview || result.choices.length > 1 ||
        _captionController.text.trim().isNotEmpty;
    if (preview) {
      setState(() {
        _isGeneratingCaption = false;
        _aiCaptionWaitStage = null;
        _isChoosingCaption = true;
      });
      try {
        if (advanced) {
          final accepted = await showPostDeeSheet<bool>(context: context,
              builder: (sheetContext) {
            _platformCaptionPreviewContext = sheetContext;
            return PlatformCaptionPreviewSheet(captions: result.captions,
                isFallback: false, charged: result.creditsUsed > 0,
                creditsUsed: result.creditsUsed);
          });
          if (accepted != true) return;
        } else {
          selectedCaption = await showPostDeeSheet<String>(context: context,
              builder: (sheetContext) {
            _platformCaptionPreviewContext = sheetContext;
            return CaptionOptionsPreviewSheet(captions: result.choices,
                creditsUsed: result.creditsUsed);
          });
          if (selectedCaption == null) return;
        }
      } finally {
        _platformCaptionPreviewContext = null;
        if (mounted) setState(() => _isChoosingCaption = false);
      }
    } else if (result.choices.isNotEmpty) {
      selectedCaption = result.choices.first;
    }
    if (!stillCurrent() || !sameInput() || !textUnchanged() ||
        !await _validateInlineCaptionContext(stillCurrent) || !stillCurrent() ||
        !sameInput() || !textUnchanged()) {
      return;
    }
    setState(() {
      if (advanced) {
        final previousTikTokCaption = _effectiveCaption(SocialPlatform.tiktok);
        _platformCaptionsBeforeAi = Map.of(_platformSettings.platformCaptions);
        _platformCaptionUndoPlatforms = result.captions.keys.toSet();
        _platformCaptionReviewBeforeAi = _captionNeedsReview;
        _platformYoutubeAiTitleBeforeAi = _platformSettings.youtubeAiTitle;
        _platformSettings = _platformSettings.copyWith(
          platformCaptions: {
            ..._platformSettings.platformCaptions, ...result.captions,
          },
          // The title goes with a YouTube caption AI just wrote; a request for
          // other channels leaves the YouTube title as it was.
          youtubeAiTitle:
              result.captions.containsKey(SocialPlatform.youtubeShorts)
                  ? result.youtubeTitle ?? ''
                  : null,
        );
        if (_effectiveCaption(SocialPlatform.tiktok) != previousTikTokCaption) {
          _clearTikTokFreshness();
        }
        _captionNeedsReview = _captionNeedsReview &&
            result.captions.length < captionPlatforms.length;
        _acceptedAiCaption = jsonEncode(_platformSettings.platformCaptions
            .map((key, value) => MapEntry(key.apiValue, value)));
      } else if (selectedCaption != null) {
        _sharedCaptionBeforeAi = (text: _captionController.text,
          needsReview: _captionNeedsReview, fallbackMessage: _aiCaptionFallbackMessage,
          seoKeywords: List.of(_aiCaptionSeoKeywords),
          youtubeAiTitle: _platformSettings.youtubeAiTitle);
        _captionController.value = TextEditingValue(text: selectedCaption,
            selection: TextSelection.collapsed(offset: selectedCaption.length));
        _captionNeedsReview = false;
        _acceptedAiCaption = selectedCaption;
        _captionRevealRevision++;
        _aiCaptionSeoKeywords = result.seoKeywords;
        // A newer AI caption replaces the AI title, or drops it when this
        // answer had none. A title the seller typed is kept separately.
        _platformSettings = _platformSettings.copyWith(
            youtubeAiTitle: result.youtubeTitle ?? '');
      }
      _acceptedAiCaptionOwner = result.session.userId;
      _acceptedAiCaptionSource = result.sourcePath;
      final aiOwner = result.session.userId;
      _captionLearningBaseline = aiOwner == null ? null : (
        owner: aiOwner,
        source: result.sourcePath,
        shared: advanced ? null : selectedCaption,
        channels: advanced ? Map.of(result.captions) : null,
      );
      _aiCaptionFallbackMessage = null;
    });
  }

  Future<void> _generateAiCaption() async {
    if (_formBusy || _isGeneratingCaption || _isSavingCaptionStyle ||
        _platformCaptionPreviewContext != null) {
      return;
    }
    final quotaSession = _captionQuotaSession;
    final advanced = _platformSettings.usePlatformCaptions;
    final requestedPlatforms = [
      if (advanced)
        for (final platform in captionPlatforms)
          if (_platformSettings.aiCaptionPlatforms.contains(platform)) platform,
    ];
    if (advanced && requestedPlatforms.isEmpty) {
      setState(() => _aiCaptionErrorMessage = 'เลือกช่องทางให้ AI เขียนก่อน');
      return;
    }
    final tier = _effectiveCaptionTier;
    final requiredCredits = captionCreditsPerGeneration(tier);
    if (requestedPlatforms.length > 1 &&
        _captionQuota?.perGenerationPricing != true) {
      setState(() => _aiCaptionErrorMessage =
          'ยังโหลดข้อมูลเครดิต AI ไม่ครบ กรุณาโหลดอีกครั้งแล้วลองใหม่');
      return;
    }
    if (_captionQuota?.isPaid == true &&
        _captionQuota!.availableCount < requiredCredits) {
      setState(() => _aiCaptionErrorMessage =
          _insufficientCaptionCreditsMessage(requiredCredits, tier));
      return;
    }
    // App Store guideline 5.1.2(i): ask before clip audio, frames and guidance
    // leave the phone for the external AI providers.
    if ((_selectedVideoName ?? '').trim().isNotEmpty) {
      final consented = await ensureAiCaptionConsent(
        context,
        ownerUserId: PostDeeAuthSessionStore.instance.session.stableUserId,
        store: resolveAiCaptionConsentStore(widget.aiCaptionConsentStore),
      );
      if (!consented ||
          !mounted ||
          !quotaSession.isCurrent ||
          _formBusy ||
          _isGeneratingCaption ||
          _isSavingCaptionStyle ||
          _platformCaptionPreviewContext != null) {
        return;
      }
    }
    final generation = ++_captionGeneration;
    final cancellation =
        _CaptionCancellation(tier: tier, credits: requiredCredits);
    // The limit counts from the tap and includes preparing and uploading.
    final timeLimit = aiCaptionTimeLimit(tier);
    final startedAt = clock.now();
    Duration remaining() => timeLimit - clock.now().difference(startedAt);
    // Every awaited step also ends at once when the seller taps Cancel, and
    // its time-limit timer stops with it.
    Future<T> withinTimeLimit<T>(Future<T> step) {
      final left = remaining();
      if (cancellation.isClosed || left <= Duration.zero) {
        step.ignore();
        return Future<T>.error(cancellation.isClosed
            ? const _CaptionCancelledException()
            : const _CaptionTimeLimitException());
      }
      final outcome = Completer<T>();
      void fail(Object error, [StackTrace? stack]) {
        if (!outcome.isCompleted) outcome.completeError(error, stack);
      }
      final timer = Timer(left, () => fail(const _CaptionTimeLimitException()));
      unawaited(cancellation.closed
          .then((_) => fail(const _CaptionCancelledException())));
      unawaited(step.then((value) {
        if (!outcome.isCompleted) outcome.complete(value);
      }, onError: fail));
      return outcome.future.whenComplete(timer.cancel);
    }
    if (_isClipGroupSharedCaption) _clipGroupCaptionContextInvalid = false;
    _clearCaptionLearningBaseline();
    final sourcePath = _localFilePathController.text;
    final originalCaption = _captionController.text;
    final originalGuidance = _aiGuidanceController.text;
    final originalLanguage = _captionLanguage;
    final originalTargets = _aiCaptionTargetSnapshot();
    bool textUnchanged() =>
        _captionController.text == originalCaption &&
        _aiGuidanceController.text == originalGuidance &&
        _captionLanguage == originalLanguage &&
        advanced == _platformSettings.usePlatformCaptions &&
        (!advanced || originalTargets == _aiCaptionTargetSnapshot());
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    bool stillCurrent() =>
        mounted &&
        (!_isClipGroupSharedCaption ||
            (_clipGroupCaptionOwned && !_clipGroupCaptionContextInvalid)) &&
        quotaSession.isCurrent &&
        generation == _captionGeneration &&
        sourcePath == _localFilePathController.text &&
        owner == PostDeeAuthSessionStore.instance.session.stableUserId;
    final selectedVideoName = (_selectedVideoName ?? '').trim();

    if (_preparingClip != null) {
      setState(() {
        _aiCaptionErrorMessage =
            'รอเตรียมคลิปให้เสร็จก่อน แล้วค่อยให้ AI เขียนแคปชั่น';
      });
      return;
    }

    if (selectedVideoName.isEmpty) {
      setState(() {
        _aiCaptionErrorMessage =
            'เลือกคลิปก่อน แล้ว AI จะเขียนแคปชั่นจากภาพและเสียงในคลิป';
      });
      return;
    }

    var quotaUpdated = false;
    // True when the limit ran out while the phone was still preparing the
    // clip: nothing was uploaded or requested yet, so nothing is charged.
    var phoneStillPreparing = false;
    final quotaRequestId = ++_captionQuotaRequestId;
    setState(() {
      _isGeneratingCaption = true;
      _captionCancellation = cancellation;
      _captionCancelInFlight = null;
      _isLoadingCaptionQuota = false;
      _aiCaptionErrorMessage = null;
      _aiCaptionInfoMessage = null;
      _smartPreviewFailed = false;
      _aiCaptionProgressMessage = tier == captionTierSmart
          ? 'กำลังเตรียมคลิปให้ AI ดู'
          : 'กำลังเตรียมคลิปให้ AI';
      _aiCaptionWaitStage = AiCaptionWaitStage.preparing;
    });

    // A screen that turns off sends the app to the background, and some
    // Android skins pause it there, so the wait would stall. Held from the
    // tap until the answer is in, whatever the outcome.
    final screenHold = PostDeeScreenAwake.hold();
    try {
      await withinTimeLimit(_ensureCaptionStyleSlot());
      if (!stillCurrent()) return;
      final writingStyle = _captionWritingProfile.forGeneration;
      var subscription = await withinTimeLimit(_loadSubscription());
      if (!stillCurrent()) return;

      if (!subscription.canUseAiCaptions && widget.enableRevenueCatBilling) {
        try {
          final resync = widget.resyncRevenueCatSubscription;
          if (resync != null) {
            await withinTimeLimit(resync());
          } else {
            await withinTimeLimit(_apiClient.resyncRevenueCatSubscription());
          }
          if (!stillCurrent()) return;

          // A resync can echo a plan whose period expires during the request.
          // Only the fresh server subscription decides access and frame mode.
          subscription = await withinTimeLimit(_loadSubscription());
          if (!stillCurrent()) return;
          unawaited(_loadPostQuota());
        } on _CaptionTimeLimitException {
          rethrow;
        } catch (_) {
          if (!stillCurrent()) return;
          setState(() {
            _aiCaptionErrorMessage =
                'ตรวจสอบสิทธิ์แพ็กเกจไม่สำเร็จ กรุณาลองใหม่';
          });
          return;
        }
      }

      if (!subscription.canUseAiCaptions) {
        if (!mounted) {
          return;
        }

        // Show the packages instead of a dead-end error. The finally block
        // clears the busy state before the screen opens.
        unawaited(Future<void>.microtask(() async {
          if (stillCurrent()) await _openPaywallForAiCaptions();
        }));
        return;
      }

      if (_isClipGroupSharedCaption &&
          !await _validateInlineCaptionContext(stillCurrent)) {
        return;
      }
      if (!stillCurrent()) return;
      // Usually prepared on the device while the seller chose channels or the
      // mode. Every paid plan sends still frames so Gemini also sees the clip.
      final preparation = _takeCaptionPreparation(tier);
      final ({String s3Key, bool isAudio}) clipMedia;
      final List<String> selectedFrameKeys;
      var framesHandedOff = false;
      // Frames upload next to the clip instead of after it: on a real phone
      // the ten frames alone took about 8 s once the clip had finished. When
      // this step ends without them (no clip, error, Cancel, time limit) they
      // stop before the next file and delete their local copies.
      var framesStopped = false;
      bool framesWanted() => !framesStopped && stillCurrent();
      var mediaSettled = false;
      unawaited(preparation.media.then((_) => mediaSettled = true,
          onError: (Object _) => mediaSettled = true));
      try {
        final _PreparedCaptionMedia prepared;
        try {
          prepared = await withinTimeLimit(preparation.media);
        } on _CaptionTimeLimitException {
          // Still on the phone: nothing was uploaded or requested yet.
          phoneStillPreparing = !mediaSettled;
          rethrow;
        }
        if (!stillCurrent()) return;
        var frameKeys = Future<List<String>>.value(const <String>[]);
        if (prepared is _PreparedCaptionMediaReady) {
          framesHandedOff = true;
          frameKeys = preparation.frames.then((frames) =>
              _uploadAiCaptionFrames(
                  frames, preparation.sourcePath, framesWanted));
        }
        if (mounted) {
          setState(() => _aiCaptionProgressMessage = 'กำลังส่งคลิปให้ AI');
        }
        final uploaded = await withinTimeLimit(
            _uploadSelectedClipForAiCaption(prepared, stillCurrent));
        if (!stillCurrent() || uploaded == null) return;
        clipMedia = uploaded;
        selectedFrameKeys = await withinTimeLimit(frameKeys);
        if (!stillCurrent()) return;
      } finally {
        framesStopped = true;
        // Frames that never reached the upload step are deleted here, unless
        // a retry can still use the preparation the phone is finishing.
        if (!framesHandedOff) {
          _returnCaptionPreparation(
              preparation, phoneStillPreparing && stillCurrent());
        }
      }
      if (mounted) {
        setState(() {
          _aiCaptionProgressMessage = 'AI กำลังเขียนแคปชั่น';
          _aiCaptionWaitStage = AiCaptionWaitStage.writing;
        });
      }

      final guidance = _aiGuidanceController.text.trim();
      final generator =
          widget.generateRealClipCaption ?? _apiClient.generateCaptionFromClip;
      if (_isClipGroupSharedCaption &&
          !await _validateInlineCaptionContext(stillCurrent)) {
        return;
      }
      if (!mounted || !stillCurrent()) return;
      final appLanguage = postDeeLanguageCode(context);
      final requestContext = _captionInputContext();
      // Checked in the same synchronous step as the send: a confirmed Cancel
      // either stopped the flow before this point or names a sent request.
      if (cancellation.isClosed) throw const _CaptionCancelledException();
      cancellation.paidRequestSent = true;
      // Past the mode's usual time the seller learns why it takes longer.
      // When preparing or uploading already used that time, no note shows.
      final usualLeft =
          aiCaptionUsualTime(tier) - clock.now().difference(startedAt);
      final queueNotice = usualLeft > Duration.zero
          ? Timer(usualLeft, () {
              if (!stillCurrent() ||
                  cancellation.isClosed ||
                  !_isGeneratingCaption ||
                  !identical(_captionCancellation, cancellation)) {
                return;
              }
              setState(
                  () => _aiCaptionProgressMessage = aiCaptionQueueWaitMessage);
            })
          : null;
      final RealClipCaptionResult caption;
      try {
        caption = await withinTimeLimit(generator(
          GenerateRealClipCaptionRequest(
            audioS3Key: clipMedia.isAudio ? clipMedia.s3Key : null,
            videoS3Key: clipMedia.isAudio ? null : clipMedia.s3Key,
            guidance: guidance.isEmpty ? null : guidance,
            captionLanguage: originalLanguage,
            appLanguage: appLanguage,
            selectedFrameKeys: selectedFrameKeys,
            deleteAfterUse: true,
            writingStyle: writingStyle,
            platforms: requestedPlatforms.map((p) => p.apiValue).toList(),
            expectedCredits: requiredCredits,
            pricingModel: captionPricingPerGeneration,
            captionTier: tier,
            // The client closes the request at the limit so the server refunds.
            clientTimeout: remaining(),
            cancelSignal: cancellation.closed,
            clientRequestId: cancellation.clientRequestId,
          ),
        ));
      } finally {
        queueNotice?.cancel();
      }
      // The answer is in and was charged: keep it instead of offering Cancel.
      _endCaptionCancelWindow(cancellation);
      final nextCaption = _formatRealClipCaption(caption);

      // Usage was committed even if the seller edited text or rejects preview.
      if (mounted &&
          quotaSession.isCurrent &&
          quotaRequestId == _captionQuotaRequestId) {
        setState(() {
          _captionQuota = CaptionQuotaResult(
              plan: subscription.plan,
              quota: caption.quota,
              perGenerationPricing: _captionQuota?.perGenerationPricing ?? false,
              smartTierEnabled: _captionQuota?.smartTierEnabled ?? false);
          _captionQuotaLoadFailed = false;
          if (caption.smartAnsweredByBackup) {
            _aiCaptionInfoMessage = aiCaptionSmartBackupMessage;
          }
        });
        quotaUpdated = !caption.quota.usageRefreshPending;
      }

      if (!stillCurrent()) {
        return;
      }

      if (_isClipGroupSharedCaption &&
          !await _validateInlineCaptionContext(stillCurrent)) {
        return;
      }
      if (!stillCurrent()) return;
      if (caption.isFallback) {
        setState(() => _aiCaptionFallbackMessage = _captionFallbackNotice(caption));
        return;
      }
      final captions = <SocialPlatform, String>{};
      if (advanced) {
        for (final platform in requestedPlatforms) {
          final generated = caption.platformCaptions[platform.apiValue];
          if (generated == null || generated.caption.trim().isEmpty) {
            throw const ApiException(
                'ระบบ AI ยังส่งแคปชั่นไม่ครบช่องทางที่เลือก กรุณาลองใหม่ภายหลัง');
          }
          captions[platform] =
              _formatCaptionParts(generated.caption, generated.hashtags);
        }
      }
      final choices = <String>{
        nextCaption,
        for (final option in caption.captionOptions)
          if (option.trim().isNotEmpty)
            _formatCaptionParts(option, caption.hashtags),
      }.where((value) => value.isNotEmpty).take(3).toList();
      final generated = _GeneratedCaptionResult(session: quotaSession,
          inputContext: requestContext, sourcePath: sourcePath,
          creditsUsed: caption.quota.chargedCredits ??
              (caption.quota.charged ? requiredCredits : 0),
          captions: captions, choices: choices,
          seoKeywords: caption.seoKeywords
            .map((keyword) => keyword.trim())
            .where((keyword) => keyword.isNotEmpty)
            .toSet()
            .toList(),
          youtubeTitle: caption.youtubeTitle);
      setState(() => _latestGeneratedCaption = generated);
      if (!textUnchanged()) {
        setState(() => _aiCaptionErrorMessage =
            'คุณแก้ข้อความระหว่างที่ AI ทำงาน จึงเก็บข้อความที่คุณเขียนไว้');
        return;
      }
      // The answer is in; choosing among the captions is the seller's own
      // time, so the screen may sleep again as usual.
      screenHold.release();
      await _reviewCaptionResult(generated, stillCurrent, textUnchanged);
    } on _ObsoleteCaptionException {
      // A stale inline source keeps its existing text and the contextual error.
    } on _CaptionCancelledException {
      // _cancelAiCaption already reset the screen and showed its note.
    } on ApiException catch (error) {
      if (!stillCurrent()) {
        return;
      }
      // The seller's confirmed Cancel ended the request; the cancel answer
      // that follows shows the note.
      if (error.code == 'CAPTION_GENERATION_CANCELLED' &&
          cancellation.sellerCancelPending) {
        cancellation.serverCancelled = true;
        return;
      }

      setState(() {
        _aiCaptionErrorMessage = switch (error.code) {
          'PAID_PLAN_REQUIRED' ||
          'PRO_REQUIRED' =>
            'AI แคปชั่นใช้ได้ตั้งแต่แพ็กเกจ Starter ขึ้นไป',
          'AI_CAPTION_QUOTA_REACHED' =>
            requiredCredits > 1
                ? _insufficientCaptionCreditsMessage(requiredCredits, tier)
                : 'เครดิต AI เดือนนี้หมดแล้ว อัปเกรดแพ็กเกจ หรือรอรอบเดือนถัดไป',
          'AI_CAPTION_COST_CONFIRMATION_REQUIRED' =>
            'กรุณาอัปเดตแอปหรือตรวจสอบช่องทางที่เลือก แล้วลองสร้างแคปชั่นใหม่',
          // The server refunds a timed-out request and a client that left.
          'CAPTION_GENERATION_TIMEOUT' || apiRequestTimeoutCode =>
            aiCaptionBusyMessage,
          // Every AI slot and its queue were full (503): only the AI is
          // busy, PostDee is not down, and nothing was charged.
          _aiMediaBusyCode => aiCaptionBusyMessage,
          'AI_CAPTION_TIER_UNAVAILABLE' =>
            'โหมดฉลาดพิเศษยังใช้ไม่ได้ตอนนี้ ครั้งนี้ไม่เสียเครดิต ลองใช้โหมดมาตรฐานแทน',
          'UPLOAD_AI_CAPTION_VIDEO_INVALID' =>
            'อัปโหลดคลิปให้ AI ไม่สำเร็จ ลองเลือกคลิป MP4 ที่ไฟล์เล็กลง',
          _ => apiErrorMessage(error,
              languageCode: 'th',
              fallbackMessage:
                  'AI เขียนแคปชั่นไม่สำเร็จ กรุณาลองใหม่อีกครั้ง'),
        };
      });
    } on SocketException {
      if (!stillCurrent()) {
        return;
      }

      setState(() {
        _aiCaptionErrorMessage = 'เชื่อมต่อ PostDee ไม่ได้';
      });
    } on _CaptionTimeLimitException {
      // Preparing, uploading or the AI ran past the mode's limit. Nothing was
      // charged: the request either never started or was closed at the limit.
      if (!stillCurrent()) {
        return;
      }

      setState(() {
        if (phoneStillPreparing) {
          // The phone, not the AI, used the time; the preview it is still
          // making waits for the retry. Smart also offers Standard.
          final smart = tier == captionTierSmart;
          _aiCaptionErrorMessage = smart
              ? aiCaptionPhoneSlowSmartMessage
              : aiCaptionPhoneSlowStandardMessage;
          _smartPreviewFailed = smart;
        } else {
          _aiCaptionErrorMessage = aiCaptionBusyMessage;
        }
      });
    } catch (_) {
      if (!stillCurrent()) {
        return;
      }

      setState(() {
        _aiCaptionErrorMessage = 'เกิดข้อผิดพลาดระหว่างที่ AI เขียนแคปชั่น';
      });
    } finally {
      screenHold.release();
      _endCaptionCancelWindow(cancellation);
      if (mounted && generation == _captionGeneration) {
        setState(() {
          _isGeneratingCaption = false;
          _isChoosingCaption = false;
          _aiCaptionProgressMessage = null;
          _aiCaptionWaitStage = null;
        });
      }
      if (mounted && !quotaUpdated) {
        if (cancellation.awaitsRefund) {
          _refreshCaptionQuotaAfterCancel();
        } else {
          unawaited(_loadCaptionQuota());
        }
      }
    }
  }

  /// Hides Cancel for [cancellation]'s generation, if it is still current,
  /// and closes its price warning: the caption has ended without the seller.
  void _endCaptionCancelWindow(_CaptionCancellation cancellation) {
    if (!identical(_captionCancellation, cancellation)) return;
    if (mounted) {
      setState(() => _captionCancellation = null);
    } else {
      _captionCancellation = null;
    }
    _dismissCaptionCancelSheet();
  }

  /// Closes the running AI caption request, if any. Before the answer arrives
  /// the server sees the connection close and releases the reserved credits.
  void _abortAiCaptionRequest({bool awaitsRefund = false}) {
    final cancellation = _captionCancellation;
    _captionCancellation = null;
    cancellation?.close(awaitsRefund: awaitsRefund);
  }

  /// Closes the paid-Cancel price warning, if open. While this screen is torn
  /// down the navigator may be mid-update, so the close waits for the frame.
  void _dismissCaptionCancelSheet({bool afterFrame = false}) {
    final sheetContext = _captionCancelSheetContext;
    _captionCancelSheetContext = null;
    if (sheetContext == null) return;
    void close() {
      if (!sheetContext.mounted) return;
      final route = ModalRoute.of(sheetContext);
      final navigator = route?.navigator;
      if (route == null || !route.isActive || navigator == null) return;
      // Only this sheet closes; a choice sheet opened after it stays.
      route.isCurrent ? navigator.pop() : navigator.removeRoute(route);
    }

    if (afterFrame) {
      WidgetsBinding.instance.addPostFrameCallback((_) => close());
    } else {
      close();
    }
  }

  void _refreshCaptionQuotaAfterCancel() {
    _captionQuotaRefreshTimer?.cancel();
    _captionQuotaRefreshTimer = Timer(aiCaptionCancelQuotaRefreshDelay, () {
      _captionQuotaRefreshTimer = null;
      if (mounted) unawaited(_loadCaptionQuota());
    });
  }

  String _insufficientCaptionCreditsMessage(int requiredCredits, String tier) =>
      tier == captionTierSmart
          ? 'เครดิตไม่พอ ต้องใช้ $requiredCredits เครดิต ลองโหมดมาตรฐาน หรือเติมเครดิต'
          : 'เครดิตไม่พอ ต้องใช้ $requiredCredits เครดิต เติมเครดิตแล้วลองใหม่';

  Future<bool> _shouldApplyAutoWatermark() async {
    try {
      final settings =
          await widget.growthToolSettingsStore.loadSettings('auto_watermark');

      return settings?.isEnabled == true &&
          (settings?.isOptionEnabled('shop_logo') ?? true);
    } catch (_) {
      return false;
    }
  }

  Future<void> _loadWatermarkPreference() async {
    final requested = await _shouldApplyAutoWatermark();
    if (mounted) {
      setState(() {
        if (_requestedAutoWatermark != requested) _clearTikTokFreshness();
        _requestedAutoWatermark = requested;
      });
    }
  }

  Future<bool> _watermarkEnabledForCurrentSelection() async {
    final requested =
        _activeDraftWatermarkEnabled ?? await _shouldApplyAutoWatermark();
    return shouldApplyPostDeeWatermark(
      requested: requested,
      selectedPlatforms: {
        ..._selectedPlatforms,
        ..._draftUnavailablePlatforms,
      },
    );
  }

  String _platformSettingsError(SocialPlatform platform) {
    switch (platform) {
      case SocialPlatform.tiktok:
        return _platformSettings.tiktokValidationMessage ??
            'ตั้งค่า TikTok ในหน้านี้ก่อนโพสต์: เลือกว่าใครดูได้ แล้วยืนยัน';
      case SocialPlatform.youtubeShorts:
        return _resolvedPlatformSettings.youtubeValidationMessage ??
            'ตั้งค่า YouTube ให้ครบก่อนโพสต์';
      case SocialPlatform.facebookReels:
        return 'เลือกว่าจะเผยแพร่หรือเก็บเป็นร่างบนเพจก่อน';
      case SocialPlatform.instagramReels:
        return 'ตั้งค่า Instagram ให้ครบก่อนโพสต์';
      case SocialPlatform.shopeeVideo:
      case SocialPlatform.lazadaVideo:
        return 'ช่องทางนี้ยังไม่พร้อมให้โพสต์';
    }
  }

  /// Applies the watermark to [inputFile]. [isCancelled] stops the render
  /// promptly (the seller's Cancel or a changed owner); its percent shows in
  /// the form and on the publishing screen ("กำลังใส่ลายน้ำวิดีโอ... 45%"),
  /// the main bar moving within [slice].
  Future<WatermarkedVideoResult> _applyAutoWatermark({
    required File inputFile,
    required String fileName,
    required bool Function() isCancelled,
    required _PublishProgressReport report,
    required PublishRenderSlice slice,
    required void Function() ensureOwned,
  }) async {
    final watermarkVideo =
        widget.watermarkVideo ?? FfmpegWatermarkVideoProcessor().call;
    final progress = _renderProgress('กำลังใส่ลายน้ำวิดีโอ...',
        stage: PublishFlowStage.applyingWatermark,
        start: slice.start,
        span: slice.span,
        report: report,
        longClip: (_videoDurationSeconds ?? 0) > _longPreparationClipSeconds);
    try {
      final watermarked = await watermarkVideo(
        WatermarkVideoRequest(
          inputFile: inputFile,
          fileName: fileName,
          isCancelled: isCancelled,
          onProgress: progress.onProgress,
          onAttempt: progress.onAttempt,
        ),
      );
      _noteHdrToneMapSkipped(watermarked.hdrToneMapSkipped);
      return watermarked;
    } catch (_) {
      // A render stopped by a cancel, a changed owner or changed TikTok
      // options reports that, not a watermark failure.
      ensureOwned();
      rethrow;
    } finally {
      progress.close();
    }
  }

  Future<void> _pickVideoFile() async {
    if (widget.clipGroupEditor || _clipCaptionComposer != null) return;
    if (_isPickingVideo) return;
    _isPickingVideo = true;
    Future<PickedVideoFile?>? chosen;
    PendingPickedClip? pending;
    try {
      if (!await _confirmDiscardRunningCaption() || !mounted) return;
      final clipPicker = widget.pickClip ??
          (widget.pickVideo == null && Platform.isAndroid
              ? const AndroidClipPicker().pick
              : null);
      if (clipPicker == null) {
        final picker = widget.pickVideo ?? GalleryVideoPicker().pickVideo;
        chosen = Future<PickedVideoFile?>.value(await picker());
      } else {
        pending = await clipPicker();
        if (pending == null) return;
        if (!mounted) {
          pending.cancel();
          return;
        }
        _startPreparingClip(pending);
        chosen = pending.ready;
      }
    } catch (error) {
      if (mounted) _showVideoPickError(error);
      return;
    } finally {
      _isPickingVideo = false;
    }
    await _useChosenVideo(chosen, pending);
  }

  String? get _pickedThumbnailForSelectedClip {
    final thumbnail = _pickedThumbnail;
    if (thumbnail == null ||
        thumbnail.videoPath != _localFilePathController.text) {
      return null;
    }
    return thumbnail.imagePath;
  }

  void _startPreparingClip(PendingPickedClip pending) {
    _preparingClip?.cancel();
    setState(() {
      _preparingClip = pending;
      _preparingThumbnailPath = null;
      _errorMessage = null;
      _successMessage = null;
    });
    unawaited(pending.thumbnailPath?.then((path) {
      if (!mounted || path == null || !identical(_preparingClip, pending)) {
        return;
      }
      setState(() => _preparingThumbnailPath = path);
    }));
  }

  // Ends the preparing state for [pending] without choosing it.
  void _stopPreparingClip(PendingPickedClip pending) {
    if (!identical(_preparingClip, pending)) return;
    setState(() {
      _preparingClip = null;
      _preparingThumbnailPath = null;
    });
  }

  Future<void> _useChosenVideo(
    Future<PickedVideoFile?> chosen,
    PendingPickedClip? pending,
  ) async {
    PickedVideoFile? video;
    try {
      video = await chosen;
    } on ClipPreparationCancelled {
      if (mounted && pending != null) _stopPreparingClip(pending);
      return;
    } catch (error) {
      if (!mounted) return;
      if (pending != null) {
        // Another clip replaced this one; its failure no longer matters.
        if (!identical(_preparingClip, pending)) return;
        _stopPreparingClip(pending);
      }
      _showVideoPickError(error);
      return;
    }
    if (!mounted) return;
    String? thumbnailPath;
    if (pending != null) {
      if (!identical(_preparingClip, pending) || pending.isCancelled) return;
      thumbnailPath = _preparingThumbnailPath;
      _stopPreparingClip(pending);
    }
    if (video == null) return;
    _pickedThumbnail = thumbnailPath == null
        ? null
        : (videoPath: video.path, imagePath: thumbnailPath);
    await _applyPickedVideo(video);
    await _openClipEditorAfterPick(video.path);
  }

  Future<void> _applyPickedVideo(PickedVideoFile video) async {
    try {
      final fileName = video.name.trim().isNotEmpty
          ? video.name.trim()
          : _readFileNameFromPath(video.path);

      if (fileName.isEmpty ||
          video.path.trim().isEmpty ||
          video.sizeBytes < 1) {
        setState(() {
          _errorMessage = 'ไฟล์คลิปนี้ใช้ไม่ได้ ลองเลือกคลิปอื่น';
          _successMessage = null;
        });
        return;
      }

      final previousCover = _coverResult;
      final previousPath = _localFilePathController.text;
      final previousCaptionSettings = _platformSettings;
      final sourceChanged = previousPath != video.path;
      _invalidateAiCaption(clearCaptionMetadata: false);
      setState(() {
        if (sourceChanged &&
            !(_postAgainNeedsFirstVideo && previousPath.isEmpty)) {
          // A different video needs its own title, declarations and consent.
          // Carry only reusable choices, just as when starting another
          // composer (the YouTube AI answer and the Instagram and Facebook AI
          // labels are among them; their sheets and the review keep them in
          // sight so the member can check them for this clip).
          var reusable = const PlatformPublishSettings();
          final sourceSettings = _platformSettingsFromRestoredDraft
              ? const PlatformPublishSettings()
              : _platformSettings;
          if (_platformSettingsFromRestoredDraft) {
            // Draft manifests predate channel-bound defaults. A replacement
            // video starts fresh and reads the current channel's preferences.
            _savedPlatformSettingsBindings.clear();
          }
          for (final platform in [
            SocialPlatform.tiktok,
            SocialPlatform.youtubeShorts,
            SocialPlatform.instagramReels,
            SocialPlatform.facebookReels,
          ]) {
            reusable =
                PlatformPublishDefaults.fromSettings(platform, sourceSettings)
                    .applyTo(reusable);
          }
          _platformSettings = reusable.copyWith(
            usePlatformCaptions: previousCaptionSettings.usePlatformCaptions,
            platformCaptions: previousCaptionSettings.platformCaptions,
            aiCaptionPlatforms: previousCaptionSettings.aiCaptionPlatforms,
          );
          _platformSettingsFromRestoredDraft = false;
          // Retain where the reusable values came from so switching channels
          // cannot carry the previous channel's preferences into another one.
          _aiCaptionSeoKeywords = const [];
          if (previousPath.isNotEmpty &&
              _hasAnyCaption) {
            _captionNeedsReview = true;
          }
        }
        if (sourceChanged) {
          _postAgainNeedsFirstVideo = false;
          _clearTikTokFreshness();
        }
        _selectedVideoName = fileName;
        _setVideoDuration(video.durationSeconds);
        // Parts were chosen for the previous clip.
        _channelTrimPlan = ChannelTrimPlan.empty;
        _coverResult = null;
        _localFilePathController.text = video.path;
        _fileNameController.text = fileName;
        _sizeBytesController.text = video.sizeBytes.toString();
        _widthController.text = video.width?.toString() ?? '';
        _heightController.text = video.height?.toString() ?? '';
        _aiCaptionErrorMessage = null;
        _errorMessage = null;
        _successMessage = null;
      });
      if (previousCover != null) {
        unawaited(previousCover.cleanupTemporaryFiles());
      }
      unawaited(_loadVideoPoster());
      unawaited(_readSelectedVideoDuration());
      if (!sourceChanged) unawaited(_loadPostQuota());
      unawaited(_analytics.logVideoSelected(
        hasDimensions: video.width != null && video.height != null,
      ));
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showVideoPickError(error);
    }
  }

  void _showVideoPickError(Object error) {
    setState(() {
      _errorMessage = switch (error) {
        VideoMetadataException() => 'อ่านขนาดวิดีโอไม่ได้ กรุณาเลือกวิดีโออื่น',
        PlatformException(code: 'photo_access_denied' ||
            'photo_access_restricted' || 'photo_access_limited') =>
          'กรุณาอนุญาตให้ PostDee เข้าถึงรูปภาพและวิดีโอในการตั้งค่า แล้วลองใหม่',
        _ => 'เลือกวิดีโอไม่ได้ กรุณาลองใหม่อีกครั้ง',
      };
      _successMessage = null;
      // A failed copy may surface after Next took the member to the caption.
      if (_currentStep != 0 && _localFilePathController.text.trim().isEmpty) {
        _currentStep = 0;
      }
    });
    // The notice sits above the form; the picker can be further down.
    _revealFormError();
  }

  Future<void> _saveDraft() async {
    if (_formBusy || _isGeneratingCaption) return;
    _clearDraftSavedFeedback();
    final generation = _draftFeedbackGeneration;
    final draftGeneration = _draftLoadGeneration;
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    final saved = await _persistCurrentDraft(showSavedMessage: true);
    // A managed copy may change the video path. Verify the returned draft
    // against the current form, rather than the path before persistence.
    if (!mounted ||
        saved == null ||
        !_appIsResumed ||
        generation != _draftFeedbackGeneration ||
        draftGeneration != _draftLoadGeneration ||
        owner != PostDeeAuthSessionStore.instance.session.stableUserId ||
        _activeDraftId != saved.id ||
        _localFilePathController.text != saved.videoPath ||
        _captionController.text != saved.caption ||
        _aiGuidanceController.text != saved.aiGuidance ||
        _captionNeedsReview != saved.captionNeedsReview ||
        _formSnapshot != _savedFormSnapshot) {
      return;
    }
    setState(() {
      _draftSavedSnapshot = _formSnapshot;
      _draftSavedOwner = owner;
    });
    _draftSavedTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted && generation == _draftFeedbackGeneration) {
        setState(_clearDraftSavedFeedback);
      }
    });
  }

  Future<void> _startNewSubmissionAttempt() async {
    if (!_requiresNewSubmissionAttempt ||
        _isSavingDraft ||
        _isSubmitting ||
        _isGeneratingCaption) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const UploaderText('ส่งโพสต์นี้อีกครั้ง?'),
        content: const UploaderText(
          'โพสต์เดิมอาจถูกส่งไปแล้ว ตรวจหน้ารายการโพสต์และแอปโซเชียลก่อน '
          'ถ้าส่งอีกครั้ง คลิปอาจขึ้นซ้ำ',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const UploaderText('ยกเลิก'),
          ),
          PostDeePressFeedback(child: FilledButton(
            key: const ValueKey('publish-new-attempt-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const UploaderText('ตรวจแล้ว ส่งอีกครั้ง'),
          )),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final previousDraftId = _activeDraftId;
    final previousCreatedAt = _activeDraftCreatedAt;
    final previousUploadedMedia = _activeDraftUploadedMedia;
    final previousClipGroupId = _activeClipGroupId;
    final previousIsClipGroupSource = _activeIsClipGroupSource;
    VoidCallback? restoreSchedule;
    setState(() {
      restoreSchedule = _beginSeparateNewAttempt();
      _activeDraftId = null;
      _activeClipGroupId = null;
      _activeIsClipGroupSource = false;
      _activeDraftCreatedAt = null;
      _activeDraftUploadedMedia = null;
    });
    final saved = await _persistCurrentDraft(showSavedMessage: false);
    if (!mounted) return;
    if (saved == null) {
      setState(() {
        _activeDraftId = previousDraftId;
        _activeClipGroupId = previousClipGroupId;
        _activeIsClipGroupSource = previousIsClipGroupSource;
        _activeDraftCreatedAt = previousCreatedAt;
        _activeDraftUploadedMedia = previousUploadedMedia;
        restoreSchedule?.call();
      });
      return;
    }
    setState(() {
      _successMessage =
          'เตรียมฉบับร่างสำหรับส่งอีกครั้งแล้ว กรุณาตรวจทานก่อนโพสต์';
    });
  }

  Future<PublishDraft?> _persistCurrentDraft({
    required bool showSavedMessage,
  }) async {
    if (_clipCaptionComposer != null &&
        !_clipCaptionComposer!.submittingReview) {
      return _persistCaptionComposer(showSavedMessage: showSavedMessage);
    }
    if (_isClipGroupSharedCaption) return null;
    if (_isSavingDraft || _isSubmitting || _isGeneratingCaption) return null;
    if (_preparingClip != null) {
      // The draft would keep the previous clip, or none, without this one.
      if (showSavedMessage && mounted) {
        setState(() {
          _errorMessage = 'รอเตรียมคลิปให้เสร็จก่อน แล้วค่อยบันทึกฉบับร่าง';
          _successMessage = null;
        });
        _revealFormError();
      }
      return null;
    }
    _isSavingDraft = true;
    if (mounted) {
      setState(() {
        _errorMessage = null;
        _successMessage = null;
      });
    }
    try {
      return await _persistCurrentDraftWhileLocked(
        showSavedMessage: showSavedMessage,
      );
    } on FileSystemException {
      if (!mounted) return null;
      setState(() {
        _errorMessage = 'บันทึกร่างไม่สำเร็จ ตรวจสอบพื้นที่ว่างในเครื่อง';
      });
      _revealFormError();
      return null;
    } on PublishDraftValidationException catch (error) {
      if (!mounted) return null;
      setState(() => _errorMessage = error.message);
      _revealFormError();
      return null;
    } catch (_) {
      if (!mounted) return null;
      setState(() => _errorMessage = 'บันทึกร่างในเครื่องไม่สำเร็จ');
      _revealFormError();
      return null;
    } finally {
      if (mounted) setState(() => _isSavingDraft = false);
    }
  }

  /// [uploadReceiptOnly]: the send's receipt step, where only the upload
  /// receipt changed since the send saved the draft. A store that can prove
  /// that writes it in place instead of copying and hashing the clip again.
  Future<PublishDraft?> _persistCurrentDraftWhileLocked({
    required bool showSavedMessage,
    bool uploadReceiptOnly = false,
  }) async {
    if (_isClipGroupSharedCaption) return null;
    final preserveTikTokConsent =
        _tikTokConsentedIntent == _tikTokConsentIntent;
    // A historical upload may already belong to an accepted request whose
    // response was lost. Keep its receipt and ID until the seller explicitly
    // confirms the existing "start new request" action.
    if (_blockUnpreparedTikTokReceipt()) return null;
    final ownerUserIdAtStart = widget.draftStore == null
        ? PostDeeAuthSessionStore.instance.session.stableUserId
        : null;
    final draftGenerationAtStart = _draftLoadGeneration;
    final store = await _resolveDraftStore();
    if (!_draftOperationStillOwned(
      ownerUserId: ownerUserIdAtStart,
      generation: draftGenerationAtStart,
    )) {
      return null;
    }
    if (store == null) {
      setState(() {
        _errorMessage = 'ยังเปิดพื้นที่เก็บฉบับร่างในเครื่องไม่ได้';
        _successMessage = null;
      });
      return null;
    }

    final localPath = _localFilePathController.text.trim();
    final videoFile = localPath.isEmpty ? null : File(localPath);
    if (videoFile == null ||
        !videoFile.existsSync() ||
        videoFile.lengthSync() <= 0) {
      setState(() {
        _errorMessage = 'เลือกวิดีโอจากเครื่องก่อนบันทึกร่าง';
        _successMessage = null;
      });
      return null;
    }

    final rawSchedule = _scheduledAtController.text.trim();
    final scheduledAt = _readScheduledAt();
    if (rawSchedule.isNotEmpty && scheduledAt == null) {
      setState(() {
        _errorMessage = 'เวลาโพสต์ไม่ถูกต้อง กรุณาเลือกใหม่';
        _successMessage = null;
      });
      return null;
    }

    final now = widget.now().toUtc();
    final draftId = _activeDraftId ?? 'draft-${now.microsecondsSinceEpoch}';
    final createdAt = _activeDraftCreatedAt ?? now;
    final cover = _coverResult;
    final coverLease = cover?.retainTemporaryFiles();

    try {
      if (widget.beforeClipGroupMemberSave != null) {
        await widget.beforeClipGroupMemberSave!(
            draftId, _captionController.text);
        if (!_draftOperationStillOwned(
            ownerUserId: ownerUserIdAtStart,
            generation: draftGenerationAtStart)) {
          return null;
        }
      }
      final watermarkEnabled = await _watermarkEnabledForCurrentSelection();
      final desiredPlatforms = {
        ..._selectedPlatforms,
        ..._draftUnavailablePlatforms,
      };
      // A store that declines, or cannot update in place, gets the full save.
      final receiptStore =
          uploadReceiptOnly && store is PublishDraftUploadReceiptStore
              ? store as PublishDraftUploadReceiptStore
              : null;
      Future<PublishDraft> save(PublishDraftSaveRequest request) async =>
          await receiptStore?.updateUploadReceipt(request) ??
          await store.saveDraft(request);
      final saved = await save(
        PublishDraftSaveRequest(
          id: draftId,
          createdAt: createdAt,
          updatedAt: now.isBefore(createdAt) ? createdAt : now,
          videoFile: videoFile,
          videoName: (_selectedVideoName ?? '').trim().isNotEmpty
              ? _selectedVideoName!.trim()
              : _readFileNameFromPath(localPath),
          videoSizeBytes:
              _readPositiveInt(_sizeBytesController) ?? videoFile.lengthSync(),
          videoWidth: _readPositiveInt(_widthController),
          videoHeight: _readPositiveInt(_heightController),
          caption: _captionController.text,
          captionNeedsReview: _captionNeedsReview,
          aiGuidance: _aiGuidanceController.text,
          captionLanguage: _captionLanguage,
          watermarkEnabled: watermarkEnabled,
          platformApiValues:
              desiredPlatforms.map((platform) => platform.apiValue).toSet(),
          platformSettings: _platformSettings,
          scheduledAt: scheduledAt,
          platformSchedulePlan: _schedulePlanForDraft,
          channelTrimPlan: _channelTrimPlanForDraft,
          coverImageFile: cover?.imageFile,
          coverDesign: cover?.design,
          coverDurationMs: cover?.durationMs,
          coverSourceKind: cover?.sourceKind ?? CoverSourceKind.videoFrame,
          coverSourceImageFile: cover?.sourceImageFile,
          coverSourceImageName: cover?.sourceImageName,
          uploadedMedia: _activeDraftUploadedMedia,
          clipGroupId: _activeClipGroupId,
          isClipGroupSource: _activeIsClipGroupSource,
        ),
      );
      if (!_draftOperationStillOwned(
        ownerUserId: ownerUserIdAtStart,
        generation: draftGenerationAtStart,
      )) {
        return null;
      }
      final drafts = await store.listDrafts();
      if (!_draftOperationStillOwned(
        ownerUserId: ownerUserIdAtStart,
        generation: draftGenerationAtStart,
      )) {
        return null;
      }
      if (!mounted) return null;
      final persistedCover = saved.cover?.toEditorResult();
      setState(() {
        _activeDraftId = saved.id;
        _activeDraftCreatedAt = saved.createdAt;
        _activeDraftWatermarkEnabled = saved.watermarkEnabled;
        _activeDraftUploadedMedia = saved.uploadedMedia;
        _activeClipGroupId = saved.clipGroupId;
        _activeIsClipGroupSource = saved.isClipGroupSource;
        _platformSettings = saved.platformSettings;
        _selectedVideoName = saved.videoName;
        _localFilePathController.text = saved.videoPath;
        _fileNameController.text = saved.videoName;
        _sizeBytesController.text = saved.videoSizeBytes.toString();
        _widthController.text = saved.videoWidth?.toString() ?? '';
        _heightController.text = saved.videoHeight?.toString() ?? '';
        _coverResult = persistedCover;
        _drafts = projectClipGroupDrafts(drafts, _clipGroupRecords.values);
        _successMessage = showSavedMessage
            ? 'บันทึกร่างในเครื่องแล้ว · ยังไม่โพสต์และไม่ใช้เครดิตโพสต์'
            : null;
        _savedFormSnapshot = _formSnapshot;
        // A managed copy has the same media intent; its local path may change.
        if (preserveTikTokConsent) {
          _tikTokConsentedIntent = _tikTokConsentIntent;
        }
      });
      if (cover != null && !identical(cover, persistedCover)) {
        unawaited(cover.cleanupTemporaryFiles());
      }
      return saved;
    } finally {
      await coverLease?.release();
    }
  }

  bool _blockUnpreparedTikTokReceipt() {
    final receipt = _activeDraftUploadedMedia;
    if (receipt == null ||
        !{..._selectedPlatforms, ..._draftUnavailablePlatforms}
            .contains(SocialPlatform.tiktok)) {
      return false;
    }
    // A trimmed send checks the file TikTok itself receives. Without one in
    // the receipt TikTok's file is still to be prepared, so nothing blocks.
    final tikTokRange = _channelTrimRangeFor(SocialPlatform.tiktok);
    var tikTokVideo = receipt.primaryVideo;
    if (_channelTrimAvailable &&
        (receipt.hasTrimmedVideos || tikTokRange != null)) {
      final video = channelTrimReceiptVideo(receipt,
          platform: SocialPlatform.tiktok, range: tikTokRange);
      if (video == null) return false;
      tikTokVideo = video;
    }
    final needsDurationProof = tikTokVideo.videoDurationSeconds == null ||
        !tikTokVideo.videoDurationSeconds!.isFinite ||
        tikTokVideo.videoDurationSeconds! <= 0;
    final durationProblem = validatePlatformVideoDuration(
      platform: SocialPlatform.tiktok,
      durationSeconds: tikTokVideo.videoDurationSeconds,
      tikTokMaxDurationSeconds:
          _platformSettings.tiktokPublishMode == TikTokPublishMode.directPost
              ? _tikTokPublishingOptions?.creatorInfo.maxVideoPostDurationSec
              : null,
    );
    // Legacy v2 TikTok files still meet TikTok's rules.
    if (isAcceptedTikTokVideoPreparationPolicy(
            tikTokVideo.videoPreparationPolicy) &&
        !needsDurationProof &&
        durationProblem == null) {
      return false;
    }
    setState(() {
      final id = _activeDraftId;
      if (id != null) _blockedSubmissionDraftIds.add(id);
      _errorMessage = needsDurationProof
          ? 'คลิปที่อัปโหลดไว้ครั้งก่อนยังไม่พร้อมสำหรับ TikTok ตรวจโพสต์เดิมก่อนส่งอีกครั้ง'
          : durationProblem != null
              ? '${durationProblem.message} กรุณาตรวจโพสต์เดิมก่อนส่งอีกครั้ง'
              : 'คลิปที่อัปโหลดไว้ครั้งก่อนยังเตรียมสำหรับ TikTok ไม่เสร็จ '
                  'ตรวจโพสต์เดิมก่อนส่งอีกครั้ง';
      _successMessage = null;
    });
    _setUploadStatus(_errorMessage!);
    return true;
  }

  bool _draftBelongsToCurrentSession(PublishDraft draft) {
    if (widget.clipGroupEditor) {
      final binding = widget.clipGroupOwnerSession;
      return binding != null &&
          binding.isCurrent &&
          binding.userId == draft.ownerUserId &&
          binding.userId ==
              PostDeeAuthSessionStore.instance.session.stableUserId &&
          PostDeeAuthSessionStore.instance.session.isSignedIn;
    }
    if (widget.draftStore != null) return true;
    final ownerUserId = PostDeeAuthSessionStore.instance.session.stableUserId;
    return ownerUserId != null &&
        ownerUserId == draft.ownerUserId &&
        ownerUserId == _resolvedDraftOwnerUserId;
  }

  bool _draftOperationStillOwned({
    required String? ownerUserId,
    required int generation,
  }) {
    if (widget.clipGroupEditor) {
      final binding = widget.clipGroupOwnerSession;
      return binding != null &&
          binding.isCurrent &&
          generation == _draftLoadGeneration &&
          binding.userId ==
              PostDeeAuthSessionStore.instance.session.stableUserId &&
          PostDeeAuthSessionStore.instance.session.isSignedIn;
    }
    if (widget.draftStore != null) return true;
    return ownerUserId != null &&
        generation == _draftLoadGeneration &&
        PostDeeAuthSessionStore.instance.session.stableUserId == ownerUserId &&
        _resolvedDraftOwnerUserId == ownerUserId;
  }

  void _showDraftOwnerChangedError() {
    if (!mounted) return;
    setState(() {
      _errorMessage = 'คุณเข้าสู่ระบบ PostDee ด้วยบัญชีอื่นแล้ว กรุณาปิดแล้วเปิดรายการฉบับร่างอีกครั้ง';
      _successMessage = null;
    });
  }

  CoverEditorResult? _clearActiveDraftFormState() {
    // The next caption belongs to a new post, even from the same file.
    _lastLearnedCaptionEdit = null;
    _discardKeptPublishPreparation();
    final keepReview = _clipCaptionComposer?.submittingReview == true &&
        _clipCaptionComposer!.owned;
    if (!keepReview) {
      _clipCaptionComposer?.dispose();
      _clipCaptionComposer = null;
    }
    _invalidateAiCaption();
    _clearTikTokFreshness();
    final previousCover = _coverResult;
    final activeDraftId = _activeDraftId;
    if (activeDraftId != null) {
      _blockedSubmissionDraftIds.remove(activeDraftId);
    }
    _activeDraftId = null;
    _openedSavedDraft = false;
    _activeClipGroupId = null;
    _activeIsClipGroupSource = false;
    _activeDraftCreatedAt = null;
    _activeDraftWatermarkEnabled = null;
    _activeDraftUploadedMedia = null;
    _selectedVideoName = null;
    _setVideoDuration(null);
    _coverResult = null;
    if (!_isClipGroupSharedCaption) _captionController.clear();
    _captionNeedsReview = false;
    _aiGuidanceController.clear();
    _captionLanguage = 'auto';
    _fileNameController.clear();
    _localFilePathController.clear();
    _sizeBytesController.clear();
    _widthController.clear();
    _heightController.clear();
    _scheduledAtController.clear();
    _selectedScheduleDate = null;
    _selectedScheduleTime = null;
    _resetSeparateSchedule();
    _channelTrimPlan = ChannelTrimPlan.empty;
    _selectedPlatforms.clear();
    _draftUnavailablePlatforms.clear();
    _platformSettings = const PlatformPublishSettings();
    _tikTokDirectPostSwitched = false;
    _facebookPageDraftSwitched = false;
    _captionEditingPlatform = SocialPlatform.tiktok;
    _platformValidationTarget = null;
    _recoveredPost = null;
    _platformSettingsFromRestoredDraft = false;
    _postAgainNeedsFirstVideo = false;
    _savedPlatformSettingsBindings.clear();
    _platformDefaultsLoadGeneration++;
    _isLoadingPlatformDefaults = false;
    _savedFormSnapshot = _formSnapshot;
    unawaited(_loadVideoPoster());
    return previousCover;
  }

  Future<void> _restoreDraft(PublishDraft draft) async {
    if (_isClipGroupSharedCaption &&
        (!_clipGroupCaptionOwned || draft.id != widget.initialDraftId)) {
      return;
    }
    if (!_draftBelongsToCurrentSession(draft)) {
      _showDraftOwnerChangedError();
      return;
    }
    final video = File(draft.videoPath);
    if (!video.existsSync() || video.lengthSync() <= 0) {
      setState(() {
        _errorMessage = 'ไม่พบวิดีโอของฉบับร่างนี้ในเครื่อง';
        _successMessage = null;
      });
      return;
    }

    final previousCover = _coverResult;
    final desiredPlatforms = draft.platformApiValues
        .map(_platformFromApiValue)
        .whereType<SocialPlatform>()
        .toSet();
    final localSchedule = draft.scheduledAt?.toLocal();
    final scheduleExpired = draft.scheduledAt != null &&
        !draft.scheduledAt!.isAfter(widget.now().toUtc());

    setState(() {
      _activeDraftId = draft.id;
      _openedSavedDraft = true;
      _activeClipGroupId = draft.clipGroupId;
      _activeIsClipGroupSource = draft.isClipGroupSource;
      _platformValidationTarget = null;
      _recoveredPost = null;
      _platformSettingsFromRestoredDraft = true;
      _captionEditingPlatform = SocialPlatform.tiktok;
      _savedPlatformSettingsBindings.clear();
      _activeDraftCreatedAt = draft.createdAt;
      _activeDraftWatermarkEnabled = draft.watermarkEnabled;
      _activeDraftUploadedMedia = draft.uploadedMedia;
      _selectedVideoName = draft.videoName;
      _setVideoDuration(null);
      _localFilePathController.text = draft.videoPath;
      _fileNameController.text = draft.videoName;
      _sizeBytesController.text = draft.videoSizeBytes.toString();
      _widthController.text = draft.videoWidth?.toString() ?? '';
      _heightController.text = draft.videoHeight?.toString() ?? '';
      if (!_isClipGroupSharedCaption) _captionController.text = draft.caption;
      _captionNeedsReview = draft.captionNeedsReview;
      _aiGuidanceController.text = _isClipGroupSharedCaption
          ? widget.clipGroupCaptionContext?.aiGuidance ?? draft.aiGuidance
          : draft.aiGuidance;
      _captionLanguage = readCaptionOutputLanguage(_isClipGroupSharedCaption
          ? widget.clipGroupCaptionContext?.captionLanguage ?? draft.captionLanguage
          : draft.captionLanguage);
      _selectedPlatforms
        ..clear()
        ..addAll(desiredPlatforms.where(_connectedPlatforms.contains));
      _draftUnavailablePlatforms
        ..clear()
        ..addAll(
          desiredPlatforms.where(
            (platform) => !_connectedPlatforms.contains(platform),
          ),
        );
      _platformSettings = draft.platformSettings.copyWith(
        usePlatformCaptions:
            _isClipGroupSharedCaption ? false : draft.platformSettings.usePlatformCaptions,
        tiktokMusicUsageConfirmed: false,
        tiktokBrandedContentPolicyConfirmed: false,
        tiktokCreatorInfoRevision: null,
        tiktokVideoDurationSeconds: null,
      );
      _tikTokPublishingOptions = null;
      _tikTokConsentedIntent = null;
      _tikTokIntentGeneration++;
      _coverResult = draft.cover?.toEditorResult();
      _scheduledAtController.text =
          draft.scheduledAt?.toUtc().toIso8601String() ?? '';
      _selectedScheduleDate = localSchedule == null
          ? null
          : DateTime(
              localSchedule.year, localSchedule.month, localSchedule.day);
      _selectedScheduleTime = localSchedule == null
          ? null
          : TimeOfDay(hour: localSchedule.hour, minute: localSchedule.minute);
      _restoreSeparateSchedule(draft);
      _channelTrimPlan = draft.channelTrimPlan ?? ChannelTrimPlan.empty;
      _successMessage = 'เปิดฉบับร่างแล้ว';
      // Unconnected draft channels get a quiet hint on the video step and
      // are handled on the channels step, so only an expired time is an
      // error here.
      _errorMessage = _separateScheduleActive
          ? _separatePastTimeError
          : scheduleExpired
              ? 'เวลาเดิมผ่านไปแล้ว เลือกเวลาใหม่หรือเลือกโพสต์เลยก่อนยืนยัน'
              : null;
      _draftUnavailableBlockedPlatforms = null;
      _savedFormSnapshot = _formSnapshot;
      _invalidateAiCaption();
      if (_isClipGroupSharedCaption) _clipGroupCaptionSourceReady = true;
    });
    if (previousCover != null && !identical(previousCover, _coverResult)) {
      unawaited(previousCover.cleanupTemporaryFiles());
    }
    unawaited(_loadVideoPoster());
    unawaited(_readSelectedVideoDuration());
  }

  Future<bool> _deleteDraftAndConfirmAbsent(
    PublishDraftStore store,
    String draftId,
  ) async {
    try {
      await store.deleteDraft(draftId);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _openDrafts() async {
    if (_isLoadingDrafts) return;
    try {
      await Navigator.of(context).push<void>(MaterialPageRoute<void>(
        builder: (routeContext) {
          _draftSheetContext = routeContext;
          return PublishDraftsScreen(
            entries:
                clipGroupDraftList(_drafts, groups: _clipGroupRecords.values),
            now: widget.now,
            onOpen: (entry) => unawaited(_openDraftEntry(entry)),
            onDelete: _deleteDraftEntries,
          );
        },
      ));
    } finally {
      _draftSheetContext = null;
    }
  }

  /// Opening a draft from the grid replaces the form, so a running AI caption
  /// is confirmed first, as it was from the drafts sheet.
  Future<void> _openDraftEntry(ClipGroupDraftListEntry entry) async {
    if (!await _confirmDiscardRunningCaption() || !mounted) return;
    if (entry.isGroup) {
      await _openSavedClipGroup(entry.groupId!);
    } else {
      await _restoreDraft(entry.primaryDraft);
    }
  }

  /// Deletes the drafts chosen on the drafts grid after its one confirmation.
  /// Each entry keeps the owner checks of the single-draft delete; a clip set
  /// is deleted as a whole. Returns null when nothing was deleted because the
  /// seller kept a running AI caption or the account changed.
  Future<PublishDraftsDeleteResult?> _deleteDraftEntries(
      List<ClipGroupDraftListEntry> entries) async {
    if (entries.isEmpty || !mounted) return null;
    final ownerUserIdAtStart = widget.draftStore == null
        ? PostDeeAuthSessionStore.instance.session.stableUserId
        : null;
    final generationAtStart = _draftLoadGeneration;
    final session = PostDeeAuthSessionStore.instance.captureSession();
    if (entries.any((entry) => !_draftBelongsToCurrentSession(entry.primaryDraft))) {
      _showDraftOwnerChangedError();
      return null;
    }
    final store = await _resolveDraftStore();
    if (store == null || !mounted) return null;
    if (!_draftOperationStillOwned(
        ownerUserId: ownerUserIdAtStart, generation: generationAtStart)) {
      _showDraftOwnerChangedError();
      return null;
    }
    // Deleting the open draft clears the form and its running caption.
    final activeId = _activeDraftId;
    final touchesActive = activeId != null &&
        entries.any((entry) =>
            !entry.isGroup && entry.primaryDraft.id == activeId);
    if (touchesActive &&
        (!await _confirmDiscardRunningCaption() || !mounted)) {
      return null;
    }
    var deleted = 0;
    var failed = 0;
    final deletedIds = <String>{};
    for (final entry in entries) {
      if (!mounted ||
          !_draftOperationStillOwned(
              ownerUserId: ownerUserIdAtStart, generation: generationAtStart)) {
        failed += entries.length - deleted - failed;
        break;
      }
      if (entry.isGroup) {
        try {
          await _removeClipGroupEntryWhileOwned(entry, session,
              reload: false);
          deleted += 1;
        } catch (_) {
          failed += 1;
        }
      } else if (await _deleteDraftAndConfirmAbsent(
          store, entry.primaryDraft.id)) {
        deleted += 1;
        deletedIds.add(entry.primaryDraft.id);
      } else {
        failed += 1;
      }
    }
    if (!mounted) return null;
    CoverEditorResult? deletedDraftCover;
    if (deletedIds.isNotEmpty) {
      setState(() {
        _drafts = _drafts
            .where((candidate) => !deletedIds.contains(candidate.id))
            .toList();
        if (activeId != null && deletedIds.contains(activeId)) {
          deletedDraftCover = _clearActiveDraftFormState();
        }
        _errorMessage = null;
      });
    }
    if (deletedDraftCover != null) {
      unawaited(deletedDraftCover!.cleanupTemporaryFiles());
    }
    // One reload refreshes the drafts and the clip-set records together.
    if (_draftOperationStillOwned(
        ownerUserId: ownerUserIdAtStart, generation: generationAtStart)) {
      await _loadDrafts();
    }
    if (!mounted) return null;
    return PublishDraftsDeleteResult(
      deleted: deleted,
      failed: failed,
      entries: clipGroupDraftList(_drafts, groups: _clipGroupRecords.values),
    );
  }

  /// Design screen #7: show the review summary before actually posting. When
  /// no clip is selected yet, skip straight to [_createPost] so its validation
  /// message shows instead of reviewing an empty post.
  Future<void> _reviewThenPost() async {
    if (_clipCaptionComposer != null) { await _composerNext(); return; }
    if (_activeIsClipGroupSource) {
      setState(()=>_errorMessage=uploaderText(context,
        'กรุณาเปิดชุดคลิปจากฉบับร่างก่อนส่ง','Open the clip set from Drafts before sending.'));
      return;
    }
    if (widget.clipGroupEditor) {
      await _saveClipGroupMemberAndClose();
      return;
    }
    if (_isPreparingReview ||
        _isSubmitting ||
        _isSavingDraft ||
        _isGeneratingCaption ||
        _requiresNewSubmissionAttempt) {
      return;
    }
    _isPreparingReview = true;
    if (mounted) setState(() {});
    try {
      await _reviewThenPostWhileLocked();
    } finally {
      _isPreparingReview = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _reviewThenPostWhileLocked() async {
    if (_isLoadingConnections) {
      setState(() {
        _errorMessage = _waitingForConnectionsMessage;
        _successMessage = null;
      });
      return;
    }

    if (_connectionsErrorMessage == null &&
        _draftUnavailablePlatforms.isNotEmpty) {
      setState(() {
        _errorMessage = _draftUnavailablePlatformsError;
        _successMessage = null;
      });
      return;
    }

    if (_selectedPlatforms.isEmpty) {
      final hasConnectionError = _connectionsErrorMessage != null;
      final hasConnectedPlatforms = _connectedPlatforms.isNotEmpty;
      final shouldContinue = await showPostDeeStatusSheet(
        context,
        data: PostDeeStatusSheetData(
          icon: hasConnectionError
              ? Icons.cloud_off_rounded
              : hasConnectedPlatforms
                  ? Icons.touch_app_outlined
                  : Icons.link_off_rounded,
          iconColor: AppTheme.warning,
          iconTint: AppTheme.statusWaitingBackground,
          title: localizeUploaderMessage(context, hasConnectionError
              ? 'ตรวจสอบช่องทางไม่ได้'
              : hasConnectedPlatforms
                  ? 'ยังไม่ได้เลือกช่องทาง'
                  : 'ยังไม่ได้เชื่อมช่องทาง'),
          body: localizeUploaderMessage(context, _connectionsErrorMessage ??
              (hasConnectedPlatforms
                  ? 'เลือกอย่างน้อย 1 ช่องทางก่อนเริ่มโพสต์'
                  : 'เชื่อมอย่างน้อย 1 ช่องทางก่อนโพสต์')),
          primaryLabel: localizeUploaderMessage(context, hasConnectionError
              ? 'ลองใหม่'
              : hasConnectedPlatforms
                  ? 'เลือกทั้งหมด'
                  : 'ไปเชื่อมช่องทาง'),
          secondaryLabel: localizeReviewMessage(context, 'ไว้ก่อน'),
        ),
      );

      if (shouldContinue == true && mounted) {
        if (hasConnectionError) {
          await _loadConnections();
        } else if (hasConnectedPlatforms) {
          _selectAllConnectedPlatforms();
        } else {
          await _openConnections();
        }
      }
      return;
    }

    if (_selectedPlatformWithoutIdentity != null) {
      _showMissingConnectionIdentityError();
      return;
    }

    if (_selectedReadinessIssue case final issue?) {
      setState(() => _errorMessage = issue);
      return;
    }

    if (_selectedDurationProblem case final problem?) {
      setState(() {
        _currentStep = 2;
        _errorMessage = '${problem.message} กรุณายกเลิกช่องทางนี้หรือเลือกคลิปใหม่';
      });
      return;
    }

    if (_preparingClip != null) {
      setState(() {
        _currentStep = 0;
        _errorMessage = 'รอเตรียมคลิปให้เสร็จก่อน แล้วกดถัดไปอีกครั้ง';
        _successMessage = null;
      });
      return;
    }

    final selectedVideoName = (_selectedVideoName ?? '').trim();

    if (selectedVideoName.isEmpty) {
      setState(() => _currentStep = 0);
      await _createPost();
      return;
    }

    final textError = _postTextValidationError();
    if (textError != null) {
      setState(() {
        _currentStep = 1;
        _errorMessage = _captionLimitError != null ? null : textError;
        _successMessage = null;
      });
      return;
    }

    // Separate posts use each channel's own time; the shared one is unused.
    final separatePlan = _separateSendPlan;
    final scheduledAt = separatePlan == null ? _readScheduledAt() : null;
    if (separatePlan == null &&
        _scheduledAtController.text.trim().isNotEmpty &&
        scheduledAt == null) {
      setState(() {
        _errorMessage = 'เวลาตั้งโพสต์ไม่ถูกต้อง กรุณาเลือกใหม่';
        _successMessage = null;
      });
      _revealFormError();
      return;
    }
    final now = widget.now();
    if (scheduledAt != null && !scheduledAt.isAfter(now)) {
      setState(() {
        _errorMessage = 'เวลาเดิมผ่านไปแล้ว เลือกเวลาใหม่หรือเลือกโพสต์เลย';
        _successMessage = null;
      });
      _revealFormError();
      return;
    }
    final separateProblem =
        separatePlan == null ? null : _separateSendProblem(separatePlan);
    if (separateProblem != null) {
      setState(() {
        _errorMessage = separateProblem;
        _successMessage = null;
      });
      _revealFormError();
      return;
    }

    final selectedPlatforms = separatePlan == null
        ? SocialPlatform.values.where(_selectedPlatforms.contains).toList()
        : _separateFlowPlatforms(separatePlan);
    final separateTimes =
        separatePlan == null ? null : _separateFlowTimes(separatePlan);
    // Mixed send-now and scheduled channels read as received, not queued.
    final separateScheduled = separatePlan
            ?.pendingParts(_selectedPlatforms)
            .every((part) => part.scheduledAt != null) ??
        false;
    _separatePostsThisFlow.clear();
    _hdrToneMapSkippedThisFlow = false;

    final cancellation = PublishCancellation();
    final action = await Navigator.of(context).push<PublishFlowAction>(
      MaterialPageRoute<PublishFlowAction>(
        builder: (context) => PublishFlowScreen(
          platforms: selectedPlatforms,
          isScheduled: separatePlan == null
              ? _readScheduledAt() != null
              : separateScheduled,
          publish: (reportProgress) => _createPost(reportProgress, cancellation),
          cancellation: cancellation,
          onViewPost: _openOriginalPost,
          separateSchedule: separateTimes,
          readSeparatePosts: separatePlan == null ? null : _readSeparatePosts,
          readErrorNote: separatePlan == null ? null : _readSeparateRetryNote,
          readDoneNote: _readHdrDoneNote,
        ),
      ),
    );

    if (!mounted) return;

    // A check that stops the send inside the flow (phone, credits, schedule
    // limit) leaves its message at the top of the form, while the seller is
    // still scrolled down at the channels; bring it into view.
    if (action == null &&
        _pendingStatusSheet == null &&
        _errorMessage != null) {
      _revealFormError();
    }

    if (action == null && _pendingStatusSheet != null) {
      await _showPendingStatus();
      return;
    }

    switch (action) {
      case PublishFlowAction.finish:
        widget.onPublishFinished?.call();
      case null:
        break;
    }
  }

  Future<QueuedPostResult?> _createPost([
    PublishProgressReporter? reportProgress,
    PublishCancellation? cancellation,
  ]) async {
    if (widget.clipGroupEditor || _isClipGroupSharedCaption ||
        (_clipCaptionComposer != null &&
            !_clipCaptionComposer!.submittingReview) || _activeIsClipGroupSource) {
      return null;
    }
    if (_isPreparingSubmission ||
        _isSubmitting ||
        _isGeneratingCaption ||
        _requiresNewSubmissionAttempt) {
      return null;
    }
    _isPreparingSubmission = true;
    if (mounted) setState(() {});
    // Preparing and uploading can take minutes. A screen that turns off
    // sends the app to the background, where some phones pause the work.
    final screenHold = PostDeeScreenAwake.hold();
    try {
      return await _createPostWhileLocked(reportProgress, cancellation);
    } finally {
      screenHold.release();
      _isPreparingSubmission = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _recoverUploadedSubmission() async {
    if (_formBusy || _isGeneratingCaption) return;
    final draftId = _activeDraftId;
    if (draftId == null || _activeDraftUploadedMedia == null) return;
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    final recoverySession = PostDeeAuthSessionStore.instance.captureSession();
    final generation = _draftLoadGeneration;
    bool isCurrent() =>
        mounted &&
        _activeDraftId == draftId &&
        owner == PostDeeAuthSessionStore.instance.session.stableUserId &&
        generation == _draftLoadGeneration;
    setState(() {
      _isRecoveringSubmission = true;
      _errorMessage = null;
      _successMessage = null;
    });
    try {
      final store = await _resolveDraftStore();
      if (!isCurrent()) return;
      final draft = await store?.loadDraft(draftId);
      if (!isCurrent()) return;
      final receipt = draft?.uploadedMedia;
      if (draft == null || receipt == null) {
        setState(
            () => _errorMessage = 'ไม่พบข้อมูลโพสต์เดิม ฉบับร่างยังอยู่ในเครื่อง');
        return;
      }
      final platforms = draft.platformApiValues
          .map(_platformFromApiValue)
          .whereType<SocialPlatform>()
          .toSet();
      // Historical incomplete recovery answers must remain incomplete.
      var settings = draft.platformSettings;
      if (settings.youtubeMadeForKids != null &&
          settings.youtubeContainsSyntheticMedia != null) {
        settings = settings.resolvedForCaption(draft.caption);
      }
      // A trimmed draft looks each channel up with its own file.
      final trimFiles = _trimRecoveryFiles(
          draft: draft, receipt: receipt, platforms: platforms);
      _PostMedia? trimMedia(SocialPlatform platform) {
        final video = trimFiles?[platform];
        return video == null
            ? null
            : _trimPostMedia(video,
                sourceFingerprint: receipt.mediaContentFingerprint,
                coverFrameTimeMs: draft.cover?.design.coverFrameTimeMs);
      }

      if (platforms.contains(SocialPlatform.tiktok) &&
          settings.tiktokPublishMode == TikTokPublishMode.directPost) {
        settings = settings.copyWith(
            tiktokVideoDurationSeconds: trimFiles == null
                ? receipt.videoDurationSeconds
                : trimFiles[SocialPlatform.tiktok]?.videoDurationSeconds);
      }
      if (_separatePlanSends(draft.platformSchedulePlan, platforms)) {
        await _recoverSeparateParts(
            draft: draft,
            receipt: receipt,
            settings: settings,
            platforms: platforms,
            recover: widget.recoverPostSubmission ??
                _apiClient.recoverPostSubmission,
            isCurrent: isCurrent,
            session: recoverySession,
            mediaFor: trimFiles == null ? null : trimMedia);
        return;
      }
      final combinedMedia = trimFiles == null
          ? null
          : SocialPlatform.values
              .where(platforms.contains)
              .map(trimMedia)
              .whereType<_PostMedia>()
              .firstOrNull;
      // Look up the persisted original intent, including historical receipts.
      // This endpoint never creates, requeues, uploads, or publishes a post.
      final post = await (widget.recoverPostSubmission ??
              _apiClient.recoverPostSubmission)(
          CreatePostRequest(
              clientRequestId: draft.submissionRequestId,
              caption: _requestCaption(draft.caption, settings, platforms),
              videoS3Key: combinedMedia?.videoS3Key ?? receipt.videoS3Key,
              platformVideoS3Keys: combinedMedia?.platformVideoS3Keys ??
                  receipt.platformVideoS3Keys,
              mediaContentFingerprint:
                  combinedMedia?.mediaContentFingerprint ??
                      receipt.mediaContentFingerprint,
              platforms: draft.platformApiValues.toList(),
              platformSettings:
                  settings.toRecoveryApiJson(selectedPlatforms: platforms),
              scheduledAt: draft.scheduledAt,
              coverImageS3Key: receipt.coverImageS3Key,
              coverFrameTimeMs: combinedMedia == null
                  ? draft.cover?.design.coverFrameTimeMs
                  : combinedMedia.coverFrameTimeMs,
              accountSet: _accountSetForRequest));
      if (!isCurrent()) return;
      setState(() {
        if (post == null) {
          _errorMessage =
              'ยังไม่พบรายการที่ระบบรับไว้ ร่างและข้อมูลอัปโหลดเดิมยังอยู่ '
              'ไม่ได้ส่งโพสต์ใหม่';
          return;
        }
        final status = switch (post.status.toUpperCase()) {
          'QUEUED' => 'PostDee รับแล้ว กำลังรอส่ง',
          'PUBLISHING' => 'กำลังส่ง',
          'PUBLISHED' => 'ส่งสำเร็จ',
          'PARTIAL_PUBLISHED' => 'ส่งสำเร็จเพียงบางช่องทาง',
          'FAILED' => 'ส่งไม่สำเร็จ กรุณาตรวจรายละเอียดในรายการโพสต์',
          _ => 'กรุณาตรวจสถานะในรายการโพสต์',
        };
        _blockedSubmissionDraftIds.add(draftId);
        _recoveredPost = (postId: post.id, draftId: draftId,
            session: recoverySession);
        _successMessage = 'โพสต์นี้ส่งไปก่อนแล้ว: ${post.id} · $status · จึงไม่ส่งซ้ำ '
            'ร่างยังอยู่ในเครื่อง';
      });
    } catch (error) {
      if (!isCurrent()) return;
      setState(() => _errorMessage = apiErrorMessage(error,
          languageCode: 'th',
          fallbackMessage:
              'ตรวจผลครั้งก่อนไม่สำเร็จ ฉบับร่างยังอยู่ในเครื่อง กรุณาลองใหม่'));
    } finally {
      if (mounted) setState(() => _isRecoveringSubmission = false);
      if (isCurrent() && recoverySession.isCurrent) {
        unawaited(_loadPostQuota());
      }
    }
  }

  Future<QueuedPostResult?> _createPostWhileLocked(
    PublishProgressReporter? reportProgress,
    PublishCancellation? cancellation,
  ) async {
    // The bar never moves back, even when a retry or an extra file reports a
    // stage that was already passed. Its budget is PublishProgressBudget:
    // checks to 0.10, renders 0.10-0.45 split by the renders this post
    // needs, the upload 0.45-0.88 by bytes, then cover, post and save.
    var reportedFraction = 0.0;
    void report(PublishFlowStage stage, double fraction,
        {String? detail, bool followsBytes = false}) {
      if (fraction > reportedFraction) reportedFraction = fraction;
      reportProgress?.call(
        PublishFlowProgress(
            stage: stage,
            fraction: reportedFraction,
            detail: detail,
            followsBytes: followsBytes),
      );
    }

    // The member may stop the attempt until the post request starts.
    bool cancelRequested() => cancellation?.isRequested ?? false;

    report(PublishFlowStage.preparing, PublishProgressBudget.preparing);
    _pendingStatusSheet = null;
    _pickVideoAfterStatus = false;
    _pendingInlineError = null;
    final caption = _captionController.text.trim();
    var localFilePath = _localFilePathController.text.trim();
    var localVideoFile = localFilePath.isEmpty ? null : File(localFilePath);
    var fileName = _fileNameController.text.trim().isNotEmpty
        ? _fileNameController.text.trim()
        : localVideoFile == null
            ? ''
            : _readFileNameFromPath(localFilePath);
    var sizeBytes = _readPositiveInt(_sizeBytesController);
    var width = _readPositiveInt(_widthController);
    var height = _readPositiveInt(_heightController);
    // Fixed for this attempt: the per-channel plan, or null for one combined
    // post. Separate posts never read the shared time.
    final separatePlan = _separateSendPlan;
    final scheduledAt = separatePlan == null ? _readScheduledAt() : null;
    // TikTok's own checks run only while TikTok is still to be sent.
    final isTikTokDirect = _selectedPlatforms.contains(SocialPlatform.tiktok) &&
        _platformSettings.tiktokPublishMode == TikTokPublishMode.directPost &&
        separatePlan?.isAccepted(SocialPlatform.tiktok) != true;
    if (isTikTokDirect && _effectiveCaption(SocialPlatform.tiktok).length > 2200) {
      setState(() {
        _errorMessage = 'แคปชั่น TikTok ต้องไม่เกิน 2,200 ตัวอักษร';
        _successMessage = null;
      });
      return null;
    }
    final captionProblem = validatePlatformPublishPreflight(
        selectedPlatforms: _selectedPlatforms, caption: caption,
        platformCaptions: _platformSettings.usePlatformCaptions
            ? _platformSettings.platformCaptions : const {});
    if (captionProblem != null) {
      setState(() => _errorMessage = captionProblem.message);
      return null;
    }

    final invalidPlatform = _selectedPlatforms
        .where((platform) => !_resolvedPlatformSettings.canSubmit(platform))
        .firstOrNull;
    if (invalidPlatform != null) {
      setState(() {
        _errorMessage = _platformSettingsError(invalidPlatform);
        _successMessage = null;
      });
      return null;
    }

    if (isTikTokDirect && _tikTokConsentedIntent != _tikTokConsentIntent) {
      setState(() {
        _clearTikTokFreshness();
        _errorMessage = _tikTokOptionsChanged().message;
      });
      return null;
    }

    if (_selectedPlatformWithoutIdentity != null) {
      _showMissingConnectionIdentityError();
      return null;
    }

    if (localVideoFile == null) {
      setState(() {
        _errorMessage = 'เลือกวิดีโอจากเครื่องก่อนโพสต์';
        _successMessage = null;
      });
      return null;
    }

    if (!localVideoFile.existsSync()) {
      setState(() {
        _errorMessage = 'ไม่พบไฟล์วิดีโอในเครื่อง';
        _successMessage = null;
      });
      return null;
    }

    sizeBytes ??= localVideoFile.lengthSync();

    final textError = _postTextValidationError();
    if (textError != null) {
      setState(() {
        _errorMessage = textError;
        _successMessage = null;
      });
      return null;
    }

    if (fileName.isEmpty) {
      setState(() {
        _errorMessage = 'ไฟล์วิดีโอไม่ถูกต้อง เลือกคลิปใหม่อีกครั้ง';
        _successMessage = null;
      });
      return null;
    }

    if (separatePlan == null &&
        _scheduledAtController.text.trim().isNotEmpty &&
        scheduledAt == null) {
      setState(() {
        _errorMessage = 'เวลาตั้งโพสต์ไม่ถูกต้อง กรุณาเลือกใหม่';
        _successMessage = null;
      });
      return null;
    }

    if (scheduledAt != null && !scheduledAt.isAfter(widget.now())) {
      setState(() {
        _errorMessage = 'เวลาตั้งโพสต์ต้องเป็นเวลาในอนาคต';
        _successMessage = null;
      });
      return null;
    }

    final separateProblem =
        separatePlan == null ? null : _separateSendProblem(separatePlan);
    if (separateProblem != null) {
      setState(() {
        _errorMessage = separateProblem;
        _successMessage = null;
      });
      return null;
    }

    // Any shape may be posted. Each destination gets a file it accepts; only a
    // clip that TikTok cannot take at any size stops, after it is measured.

    // Persist the complete submission locally before the first remote side
    // effect. If the app is killed after the server commits but before the
    // response arrives, reopening this draft reuses the same request ID and
    // cannot create a second post/quota charge.
    final submittedDraft = await _persistCurrentDraft(showSavedMessage: false);
    if (submittedDraft == null) return null;
    final submittedDraftId = submittedDraft.id;
    final submittedTikTokGeneration = _tikTokIntentGeneration;
    final submittedTikTokBinding = _tikTokConnectionBinding();
    final submittedDraftOwnerUserId = widget.draftStore == null
        ? PostDeeAuthSessionStore.instance.session.stableUserId
        : null;
    final submittedDraftGeneration = _draftLoadGeneration;
    final submittedSessionUserId =
        PostDeeAuthSessionStore.instance.session.stableUserId;
    final submittedViewSession =
        PostDeeAuthSessionStore.instance.captureSession();
    final submittedDraftStore = await _resolveDraftStore();
    if (submittedDraftStore == null ||
        _activeDraftId != submittedDraftId ||
        !_draftOperationStillOwned(
          ownerUserId: submittedDraftOwnerUserId,
          generation: submittedDraftGeneration,
        )) {
      _showDraftOwnerChangedError();
      return null;
    }
    bool submissionStillOwned() =>
        mounted &&
        PostDeeAuthSessionStore.instance.session.stableUserId ==
            submittedSessionUserId &&
        _activeDraftId == submittedDraftId &&
        _draftOperationStillOwned(
          ownerUserId: submittedDraftOwnerUserId,
          generation: submittedDraftGeneration,
        );

    void ensureSubmissionStillOwned() {
      if (!submissionStillOwned()) {
        throw const _PublishOwnerChangedException();
      }
      // Every ownership check is also a safe point to stop a cancelled
      // attempt. After the post request starts, a cancel cannot be requested.
      if (cancelRequested()) throw const _PublishCancelledException();
      if (isTikTokDirect &&
          (submittedTikTokGeneration != _tikTokIntentGeneration ||
              submittedTikTokBinding != _tikTokConnectionBinding())) {
        throw _tikTokOptionsChanged();
      }
    }

    localFilePath = submittedDraft.videoPath;
    localVideoFile = File(localFilePath);
    fileName = submittedDraft.videoName;
    sizeBytes = submittedDraft.videoSizeBytes;
    width = submittedDraft.videoWidth;
    height = submittedDraft.videoHeight;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _successMessage = null;
    });

    var didUploadVideo = false;
    WatermarkedVideoResult? generatedWatermarkedVideo;
    // TikTok's prepared main and each destination's own copy; removed once
    // uploaded. A passthrough result is the source and is never deleted.
    final generatedVideos = <TikTokPreparedVideoResult>[];
    double? preparedDurationSeconds;
    var requestSettings = submittedDraft.platformSettings
        .resolvedForCaption(submittedDraft.caption);
    // Temporary files of a send with trimmed channels.
    final trimWork = _TrimSendWork();
    // The whole clip's prepared files while some are still to be uploaded:
    // a failure then keeps them for "Try again" (see the cleanup below).
    _KeptPublishPreparation? keepForRetry;
    final _PublishPreparationOwner preparationOwner = (
      user: submittedSessionUserId,
      draftOwner: submittedDraftOwnerUserId,
      draftId: submittedDraftId,
    );

    try {
      final checkPublishingReadiness = widget.checkPublishingReadiness ??
          _apiClient.checkPublishingReadiness;
      report(PublishFlowStage.checkingAvailability,
          PublishProgressBudget.checkingAvailability);
      ensureSubmissionStillOwned();
      await checkPublishingReadiness();
      ensureSubmissionStillOwned();
      final submittedPlatforms = _platformsToSend(separatePlan);
      await _checkSelectedChannelReadiness(submittedPlatforms);
      ensureSubmissionStillOwned();

      report(PublishFlowStage.checkingPlan, PublishProgressBudget.checkingPlan);
      final subscription = await _loadSubscription();
      ensureSubmissionStillOwned();
      if (mounted) setState(() => _scheduleSubscription = subscription);

      if (scheduledAt != null) {
        if (!subscription.canSchedule ||
            postScheduleLimitForPlan(subscription.plan) == null) {
          if (!mounted) {
            return null;
          }

          setState(() {
            _errorMessage = schedulePaidPlanMessage;
          });
          return null;
        }
        if (!scheduledAt.isAfter(widget.now())) {
          if (!mounted) return null;
          setState(() => _errorMessage = 'เวลาตั้งโพสต์ต้องเป็นเวลาในอนาคต');
          return null;
        }
        if (!isPostScheduleWithinLimit(
            scheduledAt: scheduledAt,
            now: widget.now(),
            plan: subscription.plan)) {
          if (!mounted) return null;
          setState(() =>
              _errorMessage = '${postScheduleLimitMessage(subscription.plan)} '
                  'หากเคยกดยืนยันแล้ว ให้ตรวจปฏิทินก่อนเริ่มโพสต์ใหม่');
          return null;
        }
      }
      final separatePlanProblem = separatePlan == null
          ? null
          : _separatePlanProblem(separatePlan, subscription);
      if (separatePlanProblem != null) {
        if (!mounted) return null;
        setState(() => _errorMessage = separatePlanProblem);
        return null;
      }

      if (subscription.requiresPhoneVerification) {
        if (!mounted) {
          return null;
        }

        setState(() {
          _errorMessage = 'ยืนยันเบอร์โทรก่อน จึงจะใช้เครดิตโพสต์ฟรี 3 เครดิตต่อเดือนได้';
        });
        return null;
      }

      // Each channel uses one post credit. Stop before a long upload when the
      // account clearly cannot cover the selection. Skip this once upload keys
      // are saved: a lost response may already have been accepted and charged,
      // and the server must answer that retry from the original request.
      // Business has no monthly post limit, so it is never stopped here.
      if (!subscription.unlimitedPosts &&
          submittedDraft.uploadedMedia == null &&
          _activeDraftUploadedMedia == null) {
        final available = subscription.availablePostUnits ??
            (subscription.remainingPostsThisMonth == null
                ? null
                : subscription.remainingPostsThisMonth! +
                    (subscription.isPaid ? subscription.addonPostUnits : 0));
        if (available != null && available < submittedPlatforms.length) {
          if (!mounted) return null;
          setState(() => _errorMessage = postCreditShortageMessage);
          return null;
        }
      }

      // One post per channel: check every channel still to be sent before
      // anything is uploaded or created (see _checkPlatformDailyLimits).
      if (separatePlan != null) {
        await _checkPlatformDailyLimits([
          for (final part in separatePlan.pendingParts(_selectedPlatforms))
            PlatformDailyLimitCheckPost(
              platforms: [part.platform.apiValue],
              scheduledAt: part.scheduledAt,
              accountSet: _accountSetForRequest,
              tikTokInboxDraft: part.platform == SocialPlatform.tiktok &&
                  requestSettings.tiktokPublishMode ==
                      TikTokPublishMode.inboxDraft,
            ),
        ]);
        ensureSubmissionStillOwned();
      }

      var uploadVideoFileForRequest = localVideoFile;
      var uploadFileName = fileName;
      var uploadSizeBytes = sizeBytes;
      var didApplyWatermark = false;
      final shouldApplyWatermark = await _watermarkEnabledForCurrentSelection();
      final needsTikTokPreparation =
          _selectedPlatforms.contains(SocialPlatform.tiktok);
      final usesCover = submittedDraft.cover != null &&
          (submittedDraft.uploadedMedia == null ||
              submittedDraft.uploadedMedia!.coverImageS3Key != null ||
              _selectedPlatforms.any((platform) =>
                  platform == SocialPlatform.instagramReels ||
                  platform == SocialPlatform.facebookReels));
      final mediaContentFingerprint = submittedDraft.mediaContentFingerprint ??
          await publishMediaContentFingerprint(
              videoFile: localVideoFile,
              watermarkEnabled: shouldApplyWatermark,
              coverImageFile:
                  usesCover ? File(submittedDraft.cover!.imagePath) : null);
      // A receipt binds its uploads to this exact source.
      final matchingReceipt =
          submittedDraft.uploadedMedia?.mediaContentFingerprint ==
                  mediaContentFingerprint
              ? submittedDraft.uploadedMedia
              : null;
      // Non-null when some channel gets a trimmed part: every channel then
      // gets its own file (see uploader_trim_send.dart). Null keeps the
      // whole-clip path below exactly as it was.
      final trimRanges = _trimSendRanges(
          platforms: submittedPlatforms,
          receipt: matchingReceipt,
          separatePlan: separatePlan);
      if (trimRanges != null &&
          separatePlan != null &&
          separatePlan.splitForTrim &&
          !_schedulePlan.splitForTrim) {
        // Saved with the receipt: these uploads are for per-channel posts.
        _schedulePlan = separatePlan;
      }
      // A saved whole-clip upload is reused only when it is this exact media
      // and every destination still being sent has a file it accepts.
      // Otherwise the files are made and uploaded again; the server matches
      // the retry by its media fingerprint. A trimmed send checks each
      // channel's own file instead.
      final storedMedia = submittedDraft.uploadedMedia;
      final storedUse = trimRanges == null && storedMedia != null
          ? _savedUploadUse(storedMedia,
              mediaContentFingerprint: mediaContentFingerprint,
              platforms: submittedPlatforms,
              tikTokSelected: needsTikTokPreparation)
          : null;
      final cachedMedia =
          storedUse == _SavedUploadUse.reuse ? storedMedia : null;
      Map<SocialPlatform, PublishDraftUploadedVideo>? trimFiles;
      var uploadedVideoS3Key = cachedMedia?.videoS3Key;
      String? coverImageS3Key = cachedMedia?.coverImageS3Key;
      var selectedCover = _coverResult;
      PublishMediaMetadata? verifiedMedia = cachedMedia?.videoMetadata;
      final platformVideoS3Keys = <String, String>{
        ...?cachedMedia?.platformVideoS3Keys
      };
      final platformVideoMetadata = <String, PublishMediaMetadata>{
        ...?cachedMedia?.platformVideoMetadata
      };
      ensureSubmissionStillOwned();
      TikTokPublishingOptionsResult? directOptions;
      if (isTikTokDirect) {
        directOptions = await _revalidateTikTokDirect(requestSettings);
        ensureSubmissionStillOwned();
      }
      final requestCaptionProblem = validatePlatformPublishPreflight(
          selectedPlatforms: submittedPlatforms,
          caption: caption,
          platformCaptions: requestSettings.usePlatformCaptions
              ? requestSettings.platformCaptions : const {});
      if (requestCaptionProblem != null) {
        throw ApiException(requestCaptionProblem.message,
            statusCode: 400, code: requestCaptionProblem.code);
      }
      if (storedUse == _SavedUploadUse.unverified) {
        throw const ApiException(
            'ร่างนี้มีการอัปโหลดครั้งก่อนที่ยังไม่เสร็จ '
            'ร่างยังอยู่ ดูรายการโพสต์ก่อนส่งอีกครั้ง จะได้ไม่โพสต์ซ้ำ',
            statusCode: 400,
            code: 'PUBLISH_MEDIA_UNVERIFIED');
      }
      unawaited(_analytics.logPublishStarted(
        platformCount: _selectedPlatforms.length,
        isScheduled: scheduledAt != null || _separateSchedulesLater(separatePlan),
        watermarkEnabled: shouldApplyWatermark,
      ));

      if (trimRanges != null) {
        // A kept whole-clip set has another key, so this deletes it first.
        final trimmed = await _prepareTrimmedSend(
          work: trimWork,
          keepOwner: preparationOwner,
          draft: submittedDraft,
          sourceFile: localVideoFile,
          fileName: fileName,
          sizeBytes: sizeBytes,
          width: width,
          height: height,
          platforms: submittedPlatforms,
          ranges: trimRanges,
          receipt: matchingReceipt,
          mediaContentFingerprint: mediaContentFingerprint,
          combined: separatePlan == null,
          applyWatermark: shouldApplyWatermark,
          tikTokDirect: isTikTokDirect,
          tikTokMaxDurationSeconds: platformVideoDurationRule(
                  SocialPlatform.tiktok,
                  tikTokMaxDurationSeconds: isTikTokDirect
                      ? directOptions!.creatorInfo.maxVideoPostDurationSec
                      : null)!
              .maximumSeconds,
          caption: caption,
          settings: requestSettings,
          report: report,
          ensureOwned: ensureSubmissionStillOwned,
          isCancelled: () =>
              !submissionStillOwned() ||
              cancelRequested() ||
              (isTikTokDirect &&
                  (submittedTikTokGeneration != _tikTokIntentGeneration ||
                      submittedTikTokBinding != _tikTokConnectionBinding())),
          cancelRequested: cancelRequested,
        );
        trimFiles = trimmed.files;
        coverImageS3Key = trimmed.coverImageS3Key;
        requestSettings = trimmed.settings;
        didApplyWatermark = trimmed.appliedWatermark;
        if (trimmed.uploaded) {
          didUploadVideo = true;
          // The receipt save replaces the cover object, as below.
          selectedCover = _coverResult;
        }
      } else if (cachedMedia == null) {
        final tikTokMaxDurationSeconds = platformVideoDurationRule(
                SocialPlatform.tiktok,
                tikTokMaxDurationSeconds: isTikTokDirect
                    ? directOptions!.creatorInfo.maxVideoPostDurationSec
                    : null)!
            .maximumSeconds;
        final preparationKey = _publishPreparationKey(
            owner: preparationOwner,
            source: localVideoFile,
            sourceFingerprint: mediaContentFingerprint,
            sourceName: fileName,
            watermark: shouldApplyWatermark,
            tikTokMaxDurationSeconds: tikTokMaxDurationSeconds,
            files: _wholeClipPreparationFiles(
                planned: Set<SocialPlatform>.of(_selectedPlatforms),
                sent: submittedPlatforms,
                prepareTikTok: needsTikTokPreparation));
        // Files a failed attempt made from these same inputs are sent again
        // as they are; any other kept set is deleted before anything is made.
        final reused = await _takeKeptPublishPreparation(preparationKey);
        keepForRetry = reused;
        // The watermark, then this source's files (one render until
        // _preparePublishFiles plans them) share the bar's render part.
        final renderBudget = PublishRenderBudget()
          ..expect(reused != null ? 0 : (shouldApplyWatermark ? 1 : 0) + 1);
        if (reused != null) {
          // Nothing is rendered again, so the bar passes the render part.
          final watermarked = reused.watermarked;
          if (watermarked != null) {
            generatedWatermarkedVideo = watermarked;
            uploadVideoFileForRequest = watermarked.file;
            uploadFileName = watermarked.fileName;
            uploadSizeBytes = watermarked.sizeBytes;
            didApplyWatermark = true;
          }
          generatedVideos.addAll(reused.prepared);
          _noteHdrToneMapSkipped(reused.hdrToneMapSkipped);
          report(PublishFlowStage.preparing, PublishProgressBudget.rendersEnd);
          final tikTok = reused.wholeClip!.tikTok;
          if (tikTok != null) {
            preparedDurationSeconds = tikTok.durationSeconds;
            if (isTikTokDirect) {
              requestSettings = requestSettings.copyWith(
                  tiktokVideoDurationSeconds: tikTok.durationSeconds);
              await _revalidateTikTokDirect(requestSettings,
                  validateDuration: true);
            }
          }
          ensureSubmissionStillOwned();
        }
        if (shouldApplyWatermark && reused == null) {
          if (!mounted) {
            return null;
          }

          final watermarkedVideo = await _applyAutoWatermark(
            inputFile: localVideoFile,
            fileName: fileName,
            isCancelled: () => !submissionStillOwned() || cancelRequested(),
            report: report,
            slice: renderBudget.next(),
            ensureOwned: ensureSubmissionStillOwned,
          );
          generatedWatermarkedVideo = watermarkedVideo;
          ensureSubmissionStillOwned();

          uploadVideoFileForRequest = watermarkedVideo.file;
          uploadFileName = watermarkedVideo.fileName;
          uploadSizeBytes = watermarkedVideo.sizeBytes;
          didApplyWatermark = true;
        }

        void requireAccepted(
            SocialPlatform platform, PublishMediaMetadata? media) {
          final problem =
              validatePlatformMediaPreflight(platform: platform, media: media);
          if (problem == null) return;
          if (problem.code.contains('DURATION')) {
            final seconds = media?.durationSeconds;
            setState(() => _setVideoDuration(seconds));
          }
          throw ApiException(problem.message,
              statusCode: 400, code: problem.code);
        }

        // Every file is made from the watermarked copy when a watermark is
        // on, so each destination's file carries it. Planned for every
        // channel of this post, sent now or earlier.
        final publishFiles = reused?.wholeClip ?? await _preparePublishFiles(
          source: uploadVideoFileForRequest,
          sourceName: uploadFileName,
          sourceIsOriginal: !didApplyWatermark,
          planned: Set<SocialPlatform>.of(_selectedPlatforms),
          sent: submittedPlatforms,
          prepareTikTok: needsTikTokPreparation,
          tikTokMaxDurationSeconds: tikTokMaxDurationSeconds,
          temporaries: generatedVideos,
          report: report,
          budget: renderBudget,
          ensureOwned: ensureSubmissionStillOwned,
          isCancelled: () =>
              !submissionStillOwned() ||
              cancelRequested() ||
              (isTikTokDirect &&
                  (submittedTikTokGeneration != _tikTokIntentGeneration ||
                      submittedTikTokBinding != _tikTokConnectionBinding())),
          check: requireAccepted,
          afterTikTok: (prepared) async {
            preparedDurationSeconds = prepared.durationSeconds;
            if (isTikTokDirect) {
              requestSettings = requestSettings.copyWith(
                  tiktokVideoDurationSeconds: prepared.durationSeconds);
              await _revalidateTikTokDirect(requestSettings,
                  validateDuration: true);
            }
          },
        );
        if (publishFiles.mainUnsupported) {
          setState(() {
            _errorMessage = null;
            _successMessage = null;
          });
          _setTikTokVideoShapeStatus();
          return null;
        }
        // Until every file is uploaded, a failure keeps them for a retry.
        keepForRetry ??= _KeptPublishPreparation.of(
            key: preparationKey,
            watermarked: generatedWatermarkedVideo,
            prepared: generatedVideos,
            wholeClip: publishFiles);
        // TikTok's file or the remuxed original replaces the source; the
        // receipt's fingerprint stays the source's.
        uploadVideoFileForRequest = publishFiles.mainFile;
        uploadFileName = publishFiles.mainFileName;
        final uploadContentType = publishFiles.mainContentType;
        uploadSizeBytes = publishFiles.mainSizeBytes ?? uploadSizeBytes;
        width = publishFiles.mainWidth ?? width;
        height = publishFiles.mainHeight ?? height;
        verifiedMedia = publishFiles.mainMedia;
        final rawCreateUpload = widget.createUpload ?? _apiClient.createUpload;
        Future<UploadResult> createUpload(CreateUploadRequest request) async {
          ensureSubmissionStillOwned();
          final result = await rawCreateUpload(request);
          ensureSubmissionStillOwned();
          return result;
        }

        Future<void> uploadVideoFile(UploadResult upload, File file,
            {UploadProgressCallback? onProgress,
            UploadRetryCallback? onRetry}) async {
          ensureSubmissionStillOwned();
          await _sendPublishFile(upload, file,
              isCancelled: cancelRequested,
              onProgress: onProgress,
              onRetry: onRetry);
          ensureSubmissionStillOwned();
        }

        final copies = publishFiles.copies;
        // Main and every own copy move the bar by their bytes together.
        final mainUploadBytes =
            _publishUploadBytes(uploadVideoFileForRequest, uploadSizeBytes);
        final uploadMeter = _publishUploadMeter(report, [
          mainUploadBytes,
          for (final copy in copies)
            _publishUploadBytes(copy.video.file, copy.video.sizeBytes),
        ]);
        uploadMeter.beginFile(mainUploadBytes);
        final upload = await createAndUploadFileWithRetry(
          request: CreateUploadRequest(
            fileName: uploadFileName,
            // The real container: a MOV the remux could not rewrite is sent
            // as video/quicktime.
            contentType: uploadContentType,
            sizeBytes: uploadSizeBytes,
            width: width,
            height: height,
          ),
          file: uploadVideoFileForRequest,
          createUpload: createUpload,
          uploadFile: (upload, file) => uploadVideoFile(upload, file,
              onProgress: uploadMeter.progress,
              onRetry: uploadMeter.retryPart),
          onRetry: () {
            uploadMeter.restartFile();
            if (mounted) {
              setState(() {
                _successMessage = publishUploadLinkExpiredNote;
              });
            }
          },
        );
        uploadMeter.endFile();
        ensureSubmissionStillOwned();
        didUploadVideo = true;
        uploadedVideoS3Key = upload.videoS3Key;
        final uploadedCopies = await _uploadPublishCopies(copies,
            createUpload: createUpload,
            uploadFile: uploadVideoFile,
            temporaries: generatedVideos,
            ensureOwned: ensureSubmissionStillOwned,
            meter: uploadMeter,
            keepUntilAllSent: keepForRetry != null);
        platformVideoS3Keys.addAll(uploadedCopies.keys);
        platformVideoMetadata.addAll(uploadedCopies.metadata);
        // Every file is uploaded; the receipt saved below covers a retry.
        keepForRetry = null;
        for (final video in List.of(generatedVideos)) {
          try {
            await _cleanupPreparedVideo(video);
            generatedVideos.remove(video);
          } catch (_) {
            // The final cleanup retries without repeating the remote upload.
          }
        }
        final uploadedWatermarkedVideo = generatedWatermarkedVideo;
        if (uploadedWatermarkedVideo != null) {
          try {
            await uploadedWatermarkedVideo.cleanupTemporaryFiles();
            generatedWatermarkedVideo = null;
          } catch (_) {
            // The final cleanup block retries. Upload has already completed, so
            // a local cleanup problem must not create an accidental repost.
          }
        }
        ensureSubmissionStillOwned();
        // Keep the chosen image for PostDee history on every destination.
        // Provider-specific thumbnail support remains in the publisher.
        if (selectedCover != null) {
          final cover = await _readCoverForUpload(
            videoFile: localVideoFile,
            fileName: fileName,
          );
          ensureSubmissionStillOwned();
          selectedCover = cover;
          if (mounted) {
            setState(() {
              _successMessage = 'กำลังอัปโหลดหน้าปก...';
            });
          }
          report(PublishFlowStage.uploadingCover,
              PublishProgressBudget.uploadingCover);
          final coverLease = cover.retainTemporaryFiles();
          try {
            final coverUpload = await createAndUploadFileWithRetry(
              request: CreateUploadRequest(
                fileName: 'postdee-cover.jpg',
                contentType: 'image/jpeg',
                sizeBytes: cover.imageFile.lengthSync(),
                width: 1080,
                height: 1920,
              ),
              file: cover.imageFile,
              createUpload: createUpload,
              uploadFile: uploadVideoFile,
            );
            coverImageS3Key = coverUpload.videoS3Key;
          } finally {
            await coverLease?.release();
          }
        }
        // Keep the completed upload keys before the server may accept the post.
        // Retrying or reopening this draft can recover an uncertain response
        // without uploading again, including legacy posts without fingerprints.
        ensureSubmissionStillOwned();
        _activeDraftUploadedMedia = PublishDraftUploadedMedia(
          mediaContentFingerprint: mediaContentFingerprint,
          videoS3Key: uploadedVideoS3Key,
          coverImageS3Key: coverImageS3Key,
          videoPreparationPolicy:
              needsTikTokPreparation ? tikTokVideoPreparationPolicy : null,
          videoDurationSeconds: preparedDurationSeconds,
          videoMetadata: verifiedMedia,
          platformVideoS3Keys: Map.unmodifiable(platformVideoS3Keys),
          platformVideoMetadata: Map.unmodifiable(platformVideoMetadata),
        );
        // Only the receipt changed since the send saved the draft, so a store
        // may write it in place; the checks below hold for either save.
        final savedReceipt = await _persistCurrentDraftWhileLocked(
            showSavedMessage: false, uploadReceiptOnly: true);
        ensureSubmissionStillOwned();
        if (savedReceipt?.uploadedMedia?.mediaContentFingerprint !=
                mediaContentFingerprint ||
            !mapEquals(savedReceipt?.uploadedMedia?.platformVideoS3Keys,
                platformVideoS3Keys)) {
          throw const PublishDraftValidationException(
              'บันทึกร่างไม่สำเร็จ กรุณาลองใหม่');
        }
        selectedCover = _coverResult;
      } else {
        // The saved upload is sent again; no kept file is needed.
        await _takeKeptPublishPreparation(null);
        didApplyWatermark = shouldApplyWatermark;
        if (isTikTokDirect) {
          requestSettings = requestSettings.copyWith(
              tiktokVideoDurationSeconds: cachedMedia.videoDurationSeconds);
        }
      }
      final createPost = widget.createPost ?? _apiClient.createPost;
      report(PublishFlowStage.creatingPost, PublishProgressBudget.creatingPost);
      ensureSubmissionStillOwned();
      // The clip is still on the phone: keep its still for the post's tile
      // now, so Home and the Calendar never download the clip for it.
      final sentVideoS3Key = uploadedVideoS3Key;
      if (sentVideoS3Key != null) {
        PostThumbnailStore.instance.rememberSentPost(
          video: localVideoFile,
          videoS3Key: sentVideoS3Key,
          coverImageS3Key: coverImageS3Key,
          frameTimeMs: selectedCover?.coverFrameTimeMs,
        );
      }
      // Each channel's post carries its own file, fingerprint and cover time.
      final sentCoverFrameTimeMs = selectedCover?.coverFrameTimeMs;
      final sentTrimFiles = trimFiles;
      _PostMedia? trimMediaFor(SocialPlatform platform) {
        final video = sentTrimFiles?[platform];
        return video == null
            ? null
            : _trimPostMedia(video,
                sourceFingerprint: mediaContentFingerprint,
                coverFrameTimeMs: sentCoverFrameTimeMs);
      }

      if (sentTrimFiles != null) {
        _rememberTrimmedSentPosts(
          source: localVideoFile,
          videos: sentTrimFiles.values,
          sourceFingerprint: mediaContentFingerprint,
          coverImageS3Key: coverImageS3Key,
          coverFrameTimeMs: sentCoverFrameTimeMs,
        );
      }
      await _checkSelectedChannelReadiness(submittedPlatforms);
      ensureSubmissionStillOwned();
      // Separate posts re-check TikTok right before TikTok's own request.
      if (isTikTokDirect && separatePlan == null) {
        await _revalidateTikTokDirect(requestSettings, validateDuration: true);
        ensureSubmissionStillOwned();
      }
      // Last safe stop. Once the post request starts, the server may accept
      // it at any moment, so the publishing screen stops offering Cancel.
      if (cancellation != null && !cancellation.commit()) {
        throw const _PublishCancelledException();
      }
      final QueuedPostResult post;
      if (separatePlan == null) {
        // One combined post carries one file; with trims every channel shares
        // it (checked before upload).
        final combinedTrimMedia = sentTrimFiles == null
            ? null
            : trimMediaFor(_selectedPlatforms.first);
        post = await createPost(
          CreatePostRequest(
            clientRequestId: submittedDraft.submissionRequestId,
            caption: _requestCaption(submittedDraft.caption, requestSettings,
                submittedPlatforms),
            videoS3Key: combinedTrimMedia?.videoS3Key ?? uploadedVideoS3Key!,
            platformVideoS3Keys:
                combinedTrimMedia?.platformVideoS3Keys ?? platformVideoS3Keys,
            mediaContentFingerprint:
                combinedTrimMedia?.mediaContentFingerprint ??
                    mediaContentFingerprint,
            platforms: _selectedPlatforms
                .map((platform) => platform.apiValue)
                .toList(),
            platformSettings: requestSettings.toApiJson(
              selectedPlatforms: Set<SocialPlatform>.from(_selectedPlatforms),
            ),
            scheduledAt: scheduledAt,
            coverImageS3Key: coverImageS3Key,
            coverFrameTimeMs: combinedTrimMedia == null
                ? selectedCover?.coverFrameTimeMs
                : combinedTrimMedia.coverFrameTimeMs,
            accountSet: _accountSetForRequest,
          ),
        );
        ensureSubmissionStillOwned();
        if (!_acceptPublishedPost(post,
            draftId: submittedDraftId, session: submittedViewSession)) {
          return post.status.toUpperCase() == 'FAILED' ? post : null;
        }
      } else {
        final sharedVideoS3Key = sentTrimFiles == null
            ? uploadedVideoS3Key!
            : null;
        final sent = await _sendSeparateParts(
          plan: separatePlan,
          draft: submittedDraft,
          store: submittedDraftStore,
          settings: requestSettings,
          mediaFor: sharedVideoS3Key == null
              ? (platform) => trimMediaFor(platform)!
              : (_) => (
                    videoS3Key: sharedVideoS3Key,
                    mediaContentFingerprint: mediaContentFingerprint,
                    coverFrameTimeMs: sentCoverFrameTimeMs,
                    platformVideoS3Keys: platformVideoS3Keys,
                  ),
          coverImageS3Key: coverImageS3Key,
          tikTokDirect: isTikTokDirect,
          createPost: createPost,
          viewSession: submittedViewSession,
          ensureOwned: ensureSubmissionStillOwned,
        );
        if (!sent.accepted) return sent.post;
        post = sent.post!;
        // Checkpoint saves replace the cover object, as the receipt save does.
        selectedCover = _coverResult;
      }
      final postStatus = post.status.toUpperCase();
      // Read before the draft and its selection are cleared below.
      final sentChannels = separatePlan == null
          ? post.platforms.length
          : separatePlan.allParts(_selectedPlatforms).length;
      final sentScheduled =
          scheduledAt != null || _separateSchedulesLater(separatePlan);
      report(PublishFlowStage.finalizing, PublishProgressBudget.finalizing);
      final groupCheckpoint = _clipGroupAcceptedCheckpoint;
      if (groupCheckpoint != null) {
        if (post.videoS3Key != uploadedVideoS3Key) {
          throw const ClipGroupDraftException(
              'ยังยืนยันผลการส่งครั้งก่อนไม่ได้ ดูในรายการโพสต์ก่อนลองใหม่ จะได้ไม่โพสต์ซ้ำ');
        }
        await groupCheckpoint(post);
        ensureSubmissionStillOwned();
      }
      // Each separate post was reported when the server accepted it.
      if (separatePlan == null) widget.onPostAccepted?.call(post);
      _blockedSubmissionDraftIds.remove(submittedDraftId);

      var draftCleanupWarning = '';
      if (_activeDraftId == submittedDraftId &&
          _draftOperationStillOwned(
            ownerUserId: submittedDraftOwnerUserId,
            generation: submittedDraftGeneration,
          )) {
        final deleted = await _deleteDraftAndConfirmAbsent(
          submittedDraftStore,
          submittedDraftId,
        );
        if (deleted) {
          if (_activeDraftId == submittedDraftId &&
              _draftOperationStillOwned(
                ownerUserId: submittedDraftOwnerUserId,
                generation: submittedDraftGeneration,
              ) &&
              mounted) {
            setState(() {
              _drafts = _drafts
                  .where((candidate) => candidate.id != submittedDraftId)
                  .toList();
              _clearActiveDraftFormState();
            });
          }
          try {
            final drafts = await submittedDraftStore.listDrafts();
            if (mounted &&
                _draftOperationStillOwned(
                  ownerUserId: submittedDraftOwnerUserId,
                  generation: submittedDraftGeneration,
                )) {
              setState(() => _drafts =
                  projectClipGroupDrafts(drafts, _clipGroupRecords.values));
            }
          } catch (_) {
            draftCleanupWarning = ' · ลบร่างแล้ว แต่รีเฟรชรายการร่างไม่สำเร็จ';
          }
        } else {
          draftCleanupWarning =
              ' · โพสต์เข้าคิวแล้ว แต่ลบร่างในเครื่องไม่สำเร็จ';
        }
      }

      if (identical(_coverResult, selectedCover)) {
        if (mounted) {
          setState(() => _coverResult = null);
        } else {
          _coverResult = null;
        }
      }
      if (selectedCover != null) {
        unawaited(selectedCover.cleanupTemporaryFiles());
      }

      unawaited(_analytics.logPublishSucceeded(
        platformCount: sentChannels,
        isScheduled: sentScheduled,
      ));

      if (!mounted) {
        return null;
      }

      if (scheduledAt != null && postStatus == 'QUEUED') {
        widget.onScheduledPostCreated?.call(post);
      }

      setState(() {
        final watermarkText = didApplyWatermark ? 'ใส่ลายน้ำแล้ว · ' : '';
        final replayText = post.idempotentReplay ? publishReplayPrefix : '';
        final statusText = switch (postStatus) {
          'PUBLISHING' => 'กำลังส่ง',
          'PUBLISHED' => 'ส่งสำเร็จ',
          'PARTIAL_PUBLISHED' => 'ส่งสำเร็จเพียงบางช่องทาง',
          _ => 'PostDee รับโพสต์สำหรับ $sentChannels ช่องทางแล้ว กำลังส่ง',
        };
        _successMessage =
            '$watermarkText$replayText$statusText: ${post.id}$draftCleanupWarning';
      });
      return post;
    } on _PublishOwnerChangedException {
      _showDraftOwnerChangedError();
      return null;
    } on _PublishCancelledException {
      return _stopCancelledPublish();
    } on UploadCancelledException {
      return _stopCancelledPublish();
    } on CoverImageException catch (error) {
      if (cancelRequested()) return _stopCancelledPublish();
      unawaited(_analytics.logPublishFailed(reason: 'cover'));
      if (!mounted) {
        return null;
      }
      setState(() {
        _errorMessage = null;
        _successMessage = null;
      });
      _setUploadStatus(error.message);
      return null;
    } on TikTokVideoPreparationException catch (error) {
      if (mounted && submissionStillOwned() && cancelRequested()) {
        return _stopCancelledPublish();
      }
      // A render that stayed above a hard limit is not a TikTok problem:
      // only Instagram (and the upload limit) set those limits.
      final overLimit = error.isOverPlatformLimit;
      unawaited(_analytics.logPublishFailed(
          reason: overLimit ? 'platform_limit' : 'tiktok_preparation'));
      if (!mounted) return null;
      if (!submissionStillOwned()) {
        _showDraftOwnerChangedError();
        return null;
      }
      setState(() {
        _errorMessage = null;
        _successMessage = null;
      });
      _setUploadStatus(!overLimit
          ? error.message
          : _platformsToSend(separatePlan)
                  .contains(SocialPlatform.instagramReels)
              ? _instagramQualityLimitMessage
              : _channelQualityLimitMessage);
      return null;
    } on WatermarkVideoException catch (error) {
      if (cancelRequested()) return _stopCancelledPublish();
      unawaited(_analytics.logPublishFailed(reason: 'watermark'));
      if (!mounted) {
        return null;
      }

      setState(() {
        _errorMessage = null;
        _successMessage = null;
      });
      _setUploadStatus(error.message);
      return null;
    } on ApiException catch (error) {
      if (cancelRequested()) return _stopCancelledPublish();
      unawaited(_analytics.logPublishFailed(reason: 'api'));
      if (!mounted) {
        return null;
      }

      setState(() {
        _errorMessage = null;
        _successMessage = null;
      });
      if (isPublishingUnavailable(error)) {
        _setPublishingUnavailableStatus(videoWasUploaded: didUploadVideo);
      } else if (error.code == tikTokDirectPostDisabledCode) {
        // Nothing was sent to TikTok. Refreshing connections picks up the
        // closed switch and moves TikTok to the draft delivery.
        _setUploadStatus(tikTokDirectPostRefusedMessage);
        unawaited(_loadConnections());
      } else if (error.code == facebookPageDraftUnavailableCode) {
        // Nothing was queued. Refreshing connections picks up the closed
        // Page-draft switch and moves Facebook to publishing on the Page.
        _setUploadStatus(facebookPageDraftRefusedMessage);
        unawaited(_loadConnections());
      } else if (error.code == idempotentPostFailedCode ||
          error.code == idempotencyKeyReusedCode) {
        setState(() => _blockedSubmissionDraftIds.add(submittedDraftId));
        _setUploadStatus(
          error.code == idempotentPostFailedCode
              ? 'โพสต์ครั้งก่อนส่งไม่สำเร็จ ร่างยังอยู่ในเครื่อง ตรวจช่องทางก่อนส่งอีกครั้ง'
              : 'ร่างนี้เปลี่ยนไปจากที่เคยส่ง ร่างยังอยู่ในเครื่อง ตรวจช่องทางก่อนส่งอีกครั้ง',
        );
      } else {
        _setUploadStatus(postScheduleApiErrorMessage(error,
                plan: _scheduleSubscription?.plan) ??
            apiErrorMessage(error,
                languageCode: 'th',
                fallbackMessage:
                    'เกิดข้อผิดพลาดระหว่างส่งโพสต์ กรุณาตรวจอินเทอร์เน็ตแล้วลองใหม่'));
        if (error.code == socialAccountLockedCode ||
            error.code == socialAccountReconnectRequiredCode ||
            error.code == accountSetInvalidCode ||
            error.code == platformTargetUnavailableCode) {
          // Nothing was sent. Reload so the account set choice and channel
          // list match the server before the member tries again.
          unawaited(_loadConnections());
        }
        if (_isRetryablePublishApiError(error)) {
          // The draft was persisted before every remote side effect. Retrying
          // therefore reuses its submission request ID and cannot create a
          // second post or quota charge if the first response was lost.
          rethrow;
        }
      }
      return null;
    } on SocketException {
      if (cancelRequested()) return _stopCancelledPublish();
      unawaited(_analytics.logPublishFailed(reason: 'network'));
      if (!mounted) {
        return null;
      }

      setState(() {
        _errorMessage = null;
        _successMessage = null;
      });
      const message = 'เชื่อมต่อ PostDee API ไม่ได้';
      _setUploadStatus(message);
      throw const ApiException(message, code: 'NETWORK_UNAVAILABLE');
    } catch (error) {
      if (cancelRequested()) return _stopCancelledPublish();
      unawaited(_analytics.logPublishFailed(reason: 'unknown'));
      if (!mounted) {
        return null;
      }

      setState(() {
        _errorMessage = null;
        _successMessage = null;
      });
      _setUploadStatus('เกิดข้อผิดพลาดระหว่างสร้างโพสต์');
      return null;
    } finally {
      // Files made before the attempt failed, and not all uploaded yet, are
      // kept for "Try again" with the same inputs. A cancel, another owner
      // or a closed composer deletes them below with everything else.
      final kept = keepForRetry ?? trimWork.keep;
      if (kept != null && submissionStillOwned() && !cancelRequested()) {
        _parkKeptPublishPreparation(kept);
        generatedVideos.removeWhere(kept.prepared.contains);
        if (identical(generatedWatermarkedVideo, kept.watermarked)) {
          generatedWatermarkedVideo = null;
        }
        trimWork.release(kept);
      }
      for (final preparedVideo in List.of(generatedVideos)) {
        try {
          await _cleanupPreparedVideo(preparedVideo);
        } catch (_) {
          if (submissionStillOwned()) {
            setState(() {
              _errorMessage ??=
                  'ล้างไฟล์วิดีโอชั่วคราวไม่สำเร็จ กรุณาตรวจพื้นที่ว่างในเครื่อง';
            });
          }
        }
      }
      generatedVideos.clear();
      final watermarkedVideo = generatedWatermarkedVideo;
      if (watermarkedVideo != null) {
        try {
          await watermarkedVideo.cleanupTemporaryFiles();
        } catch (_) {
          if (submissionStillOwned()) {
            setState(() {
              _errorMessage ??=
                  'ล้างไฟล์วิดีโอชั่วคราวไม่สำเร็จ กรุณาตรวจพื้นที่ว่างในเครื่อง';
            });
          }
        }
      }
      try {
        await trimWork.cleanup();
      } catch (_) {
        if (submissionStillOwned()) {
          setState(() {
            _errorMessage ??=
                'ล้างไฟล์วิดีโอชั่วคราวไม่สำเร็จ กรุณาตรวจพื้นที่ว่างในเครื่อง';
          });
        }
      }
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
        if (submissionStillOwned()) unawaited(_loadPostQuota());
      }
    }
  }

  /// A cancelled attempt sent no post request: leave the draft and the form
  /// as they are and say so in the form's quiet success line, which does not
  /// cover the Post button the way a snackbar would.
  QueuedPostResult? _stopCancelledPublish() {
    if (mounted) {
      setState(() {
        _errorMessage = null;
        _successMessage = 'ยกเลิกการส่งแล้ว ฉบับร่างยังอยู่ในเครื่อง';
      });
      _revealFormError();
    }
    return null;
  }

  void _setPublishingUnavailableStatus({required bool videoWasUploaded}) {
    final body = videoWasUploaded
        ? publishingUnavailableAfterUploadMessage
        : publishingUnavailableBeforeUploadMessage;
    _pendingInlineError =
        _withSeparatePartialPrefix('$publishingUnavailableTitle $body');
    _pendingStatusSheet = PostDeeStatusSheetData(
      icon: Icons.cloud_off_rounded,
      iconColor: AppTheme.warning,
      iconTint: AppTheme.statusWaitingBackground,
      title: publishingUnavailableTitle,
      body: _withSeparatePartialPrefix(body),
      primaryLabel: 'รับทราบ',
      secondaryLabel: null,
    );
    _pickVideoAfterStatus = false;
  }

  /// The one shape problem left: no uniform scale fits TikTok's 360-4096
  /// pixel limits, so TikTok cannot take this clip at all.
  void _setTikTokVideoShapeStatus() {
    const body =
        'วิดีโอมีสัดส่วนกว้างหรือสูงเกินไป จึงปรับขนาดให้ TikTok รับไม่ได้ กรุณาเลือกวิดีโอใหม่';
    _pendingInlineError = _withSeparatePartialPrefix(body);
    _pendingStatusSheet = PostDeeStatusSheetData(
      icon: Icons.aspect_ratio_rounded,
      iconColor: AppTheme.warning,
      iconTint: AppTheme.statusWaitingBackground,
      title: 'TikTok รับสัดส่วนวิดีโอนี้ไม่ได้',
      body: _withSeparatePartialPrefix(body),
      primaryLabel: 'เลือกวิดีโอใหม่',
      secondaryLabel: 'ปิด',
    );
    _pickVideoAfterStatus = true;
  }

  void _updatePublishFilesState(VoidCallback update) {
    if (mounted) setState(update);
  }

  /// Every prepared result cleans up only what it made itself: a
  /// passthrough result that is its input deletes nothing, and a remuxed
  /// copy removes only its own temporary folder.
  Future<void> _cleanupPreparedVideo(TikTokPreparedVideoResult video) =>
      video.cleanupTemporaryFiles();

  void _setUploadStatus(String cause) {
    // Unchanged unless separate posts left accepted channels behind.
    final message = _withSeparatePartialPrefix(cause);
    _pendingInlineError = message;
    _pendingStatusSheet = PostDeeStatusSheetData(
      icon: Icons.cloud_off_rounded,
      iconColor: AppTheme.danger,
      iconTint: AppTheme.statusProblemBackground,
      title: 'อัปโหลดหรือส่งโพสต์ไม่สำเร็จ',
      body: message,
      primaryLabel: 'กลับไปตรวจสอบ',
      secondaryLabel: null,
    );
    _pickVideoAfterStatus = false;
  }

  String _localizeSubmissionError(BuildContext context, String message) {
    final localized = localizeUploaderMessage(context, message);
    final safe = !uploaderUsesThai(context) && localized == message
        ? apiErrorMessage(ApiException(message),
            languageCode: postDeeLanguageCode(context),
            fallbackMessage:
                'Something went wrong while sending your post. Check your internet and try again.')
        : localized;
    return ensureNoticeLanguage(safe,
        postDeeLanguageCode(context),
        'เกิดข้อผิดพลาดระหว่างส่งโพสต์ กรุณาตรวจอินเทอร์เน็ตแล้วลองใหม่',
        'Something went wrong while sending your post. Check your internet and try again.');
  }

  String _localizeReadinessError(BuildContext context, String message) =>
      ensureNoticeLanguage(localizeUploaderMessage(context, message),
          postDeeLanguageCode(context),
          'ยังตรวจไม่ได้ว่าโพสต์ได้ไหม กด “ตรวจอีกครั้ง” ก่อนโพสต์',
          "Couldn't check whether posting is allowed. Tap “Check again” before posting.");

  PostDeeStatusSheetData _localizeSubmissionStatus(
          BuildContext context, PostDeeStatusSheetData data) =>
      PostDeeStatusSheetData(
        icon: data.icon,
        iconColor: data.iconColor,
        iconTint: data.iconTint,
        title: localizeUploaderMessage(context, data.title),
        body: _localizeSubmissionError(context, data.body),
        primaryLabel: localizeUploaderMessage(context, data.primaryLabel),
        secondaryLabel: data.secondaryLabel == null
            ? null
            : localizeUploaderMessage(context, data.secondaryLabel!),
      );

  Future<void> _showPendingStatus() async {
    final data = _pendingStatusSheet;
    final shouldPickVideo = _pickVideoAfterStatus;
    final inlineError = _pendingInlineError;
    _pendingStatusSheet = null;
    _pickVideoAfterStatus = false;
    _pendingInlineError = null;
    if (data == null || !mounted) return;

    final confirmed = await showPostDeeStatusSheet(context,
        data: data, localizeData: _localizeSubmissionStatus);
    if (mounted && inlineError != null) {
      setState(() {
        _errorMessage = inlineError;
        _submissionInlineError = inlineError;
      });
    }
    if (confirmed == true && shouldPickVideo && mounted) {
      await _pickVideoFile();
    }
  }

  void _setPlatformSelected(SocialPlatform platform, bool isSelected) {
    if (widget.clipGroupEditor) return;
    if (isSelected && _durationProblem(platform) != null) return;
    setState(() {
      _clearTikTokFreshness();
      if (isSelected && _connectedPlatforms.contains(platform)) {
        _selectedPlatforms.add(platform);
        _draftUnavailablePlatforms.remove(platform);
      } else {
        _selectedPlatforms.remove(platform);
        _draftUnavailablePlatforms.remove(platform);
      }
    });
  }

  Future<bool> _openPlatformSettings(SocialPlatform platform,
      {String? clipContextLabel}) async {
    if (_platformSettingsSheetOpen) return false;
    _platformSettingsSheetOpen = true;
    try {
      return await _showPlatformSettings(platform, clipContextLabel: clipContextLabel);
    } finally {
      _platformSettingsSheetOpen = false;
    }
  }

  Future<bool> _showPlatformSettings(SocialPlatform platform,
      {String? clipContextLabel}) async {
    if (platform == SocialPlatform.tiktok) setState(_clearTikTokFreshness);
    final session = PostDeeAuthSessionStore.instance.captureSession();
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    final binding = _connectionBinding(platform);
    final form = _formSnapshot;
    final generation = _tikTokIntentGeneration;
    bool isCurrent() =>
        mounted &&
        session.isCurrent &&
        binding == _connectionBinding(platform) &&
        form == _formSnapshot &&
        (platform != SocialPlatform.tiktok ||
            generation == _tikTokIntentGeneration);
    final scope =
        owner == null || !PostDeeAuthSessionStore.instance.session.isSignedIn
            ? null
            : PlatformPublishDefaultsScope.fromConnection(
                apiBaseUrl: AppConfig.apiBaseUrl,
                ownerUserId: owner,
                platform: platform,
                connection: _connectionDetails[platform]);
    final savedBinding = _savedPlatformSettingsBindings[platform];
    final initial = savedBinding != null && savedBinding != binding
        ? _resetPlatformSettings(platform, _platformSettings)
        : _platformSettings;
    final loadDefaults = scope != null &&
        !_platformSettingsFromRestoredDraft &&
        !_isRestoringInitialDraft &&
        savedBinding != binding;
    // Consume storage failures immediately, before the modal's first frame can
    // attach a listener. The form shows a safe notice rather than a raw error.
    final defaults = loadDefaults ? _readPlatformDefaults(scope) : null;
    Widget settingsLoader(
        Widget Function(PlatformPublishSettings, String?) builder) {
      return ListenableBuilder(
          listenable: PostDeeAuthSessionStore.instance,
          builder: (context, _) =>
              FutureBuilder<({PlatformPublishDefaults? value, bool failed})>(
                  future: defaults,
                  builder: (context, snapshot) {
                    if (!isCurrent()) {
                      return PlatformSettingsScaffold(
                          platform: platform,
                          displayName:
                              _connectionDetails[platform]?.displayName ?? '',
                          child: const ChannelText(
                              'บัญชีหรือคลิปเปลี่ยนแล้ว กรุณาปิดแล้วเปิดการตั้งค่าอีกครั้ง'));
                    }
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return PlatformSettingsScaffold(
                          platform: platform,
                          displayName:
                              _connectionDetails[platform]?.displayName ?? '',
                          child: const Row(children: [
                            SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    key: ValueKey(
                                        'uploader-platform-defaults-loading'),
                                    strokeWidth: 2)),
                            SizedBox(width: 12),
                            Expanded(child: ChannelText('กำลังโหลดค่าที่จำไว้')),
                          ]));
                    }
                    final remembered = snapshot.data?.value;
                    final settings = remembered?.platform == platform
                        ? remembered!.applyTo(initial)
                        : initial;
                    final message = snapshot.data?.failed == true
                        ? 'โหลดค่าที่จำไว้ไม่สำเร็จ ตั้งค่าสำหรับคลิปนี้ได้ตามปกติ'
                        : scope != null
                            ? _platformMemoryMessage(platform)
                            : null;
                    return builder(settings, message);
                  }));
    }

    if (platform == SocialPlatform.tiktok) {
      // Read once for this opening, so a background refresh cannot swap the
      // details under a sheet that is already showing them.
      final recentOptions = _reusableTikTokOptions;
      final next = await showPostDeeSheet<TikTokSettingsSelection>(
          context: context,
          builder: (_) => settingsLoader((settings, memoryMessage) =>
              TikTokPublishingSettingsSheet(
                  clipContextLabel: clipContextLabel,
                  initialSettings: settings,
                  memoryMessage: memoryMessage,
                  connectionDisplayName:
                      _connectionDetails[platform]?.displayName,
                  directPostAvailable: _tikTokDirectPostAvailable,
                  directPostPublicOnly: _connectionDetails[platform]
                          ?.directPostPublicOnly ??
                      false,
                  inboxDraftCaptionIncluded: _connectionDetails[platform]
                          ?.inboxDraftCaptionIncluded ??
                      true,
                  onDirectPostUnavailable: () =>
                      _refreshConnectionsAfterTikTokSheet = true,
                  loadOptions: _loadBoundTikTokOptions,
                  recentOptions: recentOptions,
                  isCurrent: isCurrent)));
      if (_refreshConnectionsAfterTikTokSheet && mounted) {
        // Refresh after the sheet closes, so the sheet's own choices are not
        // invalidated while the member is still reading them.
        _refreshConnectionsAfterTikTokSheet = false;
        unawaited(_loadConnections());
      }
      if (next == null || !isCurrent()) return false;
      setState(() {
        _tikTokDirectPostSwitched = false;
        _platformSettings = next.settings;
        if (_platformValidationTarget == platform) {
          _platformValidationTarget = null;
          _errorMessage = null;
        }
        _savedPlatformSettingsBindings[platform] = binding;
        _tikTokPublishingOptions = next.options;
        _tikTokConsentedIntent =
            _platformSettings.tiktokPublishMode == TikTokPublishMode.directPost
                ? _tikTokConsentIntent
                : null;
      });
      if (scope != null) {
        unawaited(_rememberPlatformSettings(scope, session, binding));
      }
      return true;
    }
    final next = await showPostDeeSheet<PlatformPublishSettings>(
      context: context,
      builder: (context) =>
          settingsLoader((settings, memoryMessage) => _PlatformSettingsSheet(
                platform: platform,
                initialSettings: settings,
                memoryMessage: memoryMessage,
                isCurrent: isCurrent,
                caption: _effectiveCaption(platform),
                connection: _connectionDetails[platform],
                coverResult: _coverResult,
              )),
    );
    if (next == null || !isCurrent()) return false;
    setState(() {
      _platformSettings = next;
      if (platform == SocialPlatform.facebookReels) {
        _facebookPageDraftSwitched = false;
      }
      if (_platformValidationTarget == platform) {
        _platformValidationTarget = null;
        _errorMessage = null;
      }
      _savedPlatformSettingsBindings[platform] = binding;
    });
    if (scope != null) {
      unawaited(_rememberPlatformSettings(scope, session, binding));
    }
    return true;
  }

  Future<void> _rememberPlatformSettings(PlatformPublishDefaultsScope scope,
      AuthSessionBinding session, String binding) async {
    final savedForm = _formSnapshot;
    bool isCurrent() =>
        session.isCurrent &&
        (!mounted || binding == _connectionBinding(scope.platform));
    try {
      await widget.platformPublishDefaultsStore.save(
          scope,
          PlatformPublishDefaults.fromSettings(
              scope.platform, _platformSettings),
          isCurrent: isCurrent);
    } catch (_) {
      if (!mounted || !isCurrent() || savedForm != _formSnapshot) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: ChannelText(
              'ใช้การตั้งค่ากับคลิปนี้แล้ว แต่จำค่าไว้ครั้งถัดไปไม่สำเร็จ')));
    }
  }

  Future<({PlatformPublishDefaults? value, bool failed})> _readPlatformDefaults(
      PlatformPublishDefaultsScope scope) async {
    try {
      return (
        value: await widget.platformPublishDefaultsStore
            .load(scope)
            .timeout(const Duration(seconds: 8)),
        failed: false
      );
    } catch (_) {
      return (value: null, failed: true);
    }
  }

  /// Optional platform sheets may be skipped. Resolve their defaults before
  /// showing the immutable review too, so e.g. Instagram feed=false is honored.
  Future<bool> _ensurePlatformDefaultsForReview() async {
    if (_platformSettingsFromRestoredDraft || _isRestoringInitialDraft) {
      return true;
    }
    final sessions = PostDeeAuthSessionStore.instance;
    final owner = sessions.session.stableUserId;
    if (owner == null || !sessions.session.isSignedIn) return true;
    final pending = _selectedPlatforms
        .where((platform) =>
            _savedPlatformSettingsBindings[platform] !=
            _connectionBinding(platform))
        .toList();
    if (pending.isEmpty) return true;
    if (_isLoadingPlatformDefaults) return false;
    final generation = ++_platformDefaultsLoadGeneration;
    final session = sessions.captureSession();
    final form = _formSnapshot;
    final bindings = {for (final p in pending) p: _connectionBinding(p)};
    bool isCurrent() =>
        mounted &&
        session.isCurrent &&
        generation == _platformDefaultsLoadGeneration &&
        form == _formSnapshot &&
        bindings.entries.every((e) => e.value == _connectionBinding(e.key));
    setState(() => _isLoadingPlatformDefaults = true);
    try {
      var settings = _platformSettings;
      for (final platform in pending) {
        final previousBinding = _savedPlatformSettingsBindings[platform];
        if (previousBinding != null && previousBinding != bindings[platform]) {
          settings = _resetPlatformSettings(platform, settings);
        }
        final scope = PlatformPublishDefaultsScope.fromConnection(
            apiBaseUrl: AppConfig.apiBaseUrl,
            ownerUserId: owner,
            platform: platform,
            connection: _connectionDetails[platform]);
        if (scope == null) continue;
        final result = await _readPlatformDefaults(scope);
        if (!isCurrent()) return false;
        if (result.failed) {
          setState(() => _errorMessage =
              'โหลดค่าที่จำไว้ไม่สำเร็จ กรุณาเปิดตั้งค่าช่องทางเพื่อตรวจสอบก่อน');
          return false;
        }
        if (result.value?.platform == platform) {
          settings = result.value!.applyTo(settings);
        }
      }
      if (!isCurrent()) return false;
      setState(() {
        _platformSettings = settings;
        _savedPlatformSettingsBindings.addAll(bindings);
      });
      return true;
    } finally {
      if (mounted && generation == _platformDefaultsLoadGeneration) {
        setState(() => _isLoadingPlatformDefaults = false);
      }
    }
  }

  void _selectAllConnectedPlatforms() {
    if (widget.clipGroupEditor) return;
    final compatible = _connectedPlatforms
        .where((platform) => _durationProblem(platform) == null)
        .toList();
    setState(() {
      _clearTikTokFreshness();
      _selectedPlatforms.addAll(compatible);
    });
  }

  void _clearSelectedPlatforms() {
    if (widget.clipGroupEditor) return;
    setState(() {
      _clearTikTokFreshness();
      _selectedPlatforms.clear();
      _draftUnavailablePlatforms.clear();
    });
  }

  String get _draftUnavailablePlatformsError => draftUnavailableChannelsMessage(
      _draftUnavailablePlatforms.map((platform) => platform.label));

  // Same bookkeeping as unticking each unconnected draft channel; connected
  // selections stay as they are.
  void _removeDraftUnavailablePlatforms() {
    if (widget.clipGroupEditor) return;
    setState(() {
      _clearTikTokFreshness();
      for (final platform in _draftUnavailablePlatforms.toList()) {
        _selectedPlatforms.remove(platform);
        _draftUnavailablePlatforms.remove(platform);
      }
      _errorMessage = null;
    });
  }

  void _clearSchedule() {
    setState(() {
      _selectedScheduleDate = null;
      _selectedScheduleTime = null;
      _scheduledAtController.clear();
    });
  }

  Future<void> _useSuggestedSchedule() async {
    if (await _loadSchedulePolicy() == null || !mounted) return;
    final day = _selectedScheduleDate ?? _scheduleDateFromToday(1);
    var time = _selectedScheduleTime ?? const TimeOfDay(hour: 18, minute: 30);
    if (widget.initialScheduleDate != null && _selectedScheduleTime == null) {
      final now = widget.now().toLocal();
      final candidate =
          DateTime(day.year, day.month, day.day, time.hour, time.minute);
      if (!candidate.isAfter(now)) {
        final next = now.add(const Duration(minutes: 5));
        final lastMinute = DateTime(day.year, day.month, day.day, 23, 59);
        final nextTime = next.isAfter(lastMinute) ? lastMinute : next;
        if (!nextTime.isAfter(now)) {
          setState(() {
            _errorMessage =
                'วันนี้ไม่มีเวลาเหลือสำหรับตั้งโพสต์ เลือกโพสต์เลยหรือวันใหม่';
            _successMessage = null;
          });
          if (_formScrollController.hasClients) {
            _formScrollController.jumpTo(0);
          }
          return;
        }
        time = TimeOfDay(hour: nextTime.hour, minute: nextTime.minute);
      }
    }
    setState(() {
      _selectedScheduleDate = day;
      _selectedScheduleTime = time;
      _syncScheduledAt();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isClipGroupSharedCaption) {
      _queueClipGroupCaptionNotifications();
      return _buildClipGroupSharedCaptionBody(context);
    }
    final body = LayoutBuilder(
        builder: (context, constraints) {
          // Reserve typing space while the keyboard resizes the large-text
          // caption screen; the header and actions remain scrollable.
          final captionKeyboard = _currentStep == 1 &&
              View.of(context).viewInsets.bottom > 0 &&
              MediaQuery.textScalerOf(context).scale(14) > 20;
          return Column(
              children: [
                Expanded(
                  // Scrolling a step down shrinks this header and scrolling
                  // up grows it back, so long steps get more room.
                  child: UploaderCollapsingHeader(
                  scrollController: _formScrollController,
                  resetKey: _currentStep,
                  enabled: !widget.clipGroupEditor,
                  // The underlying composer also resizes when a settings sheet opens its
                  // keyboard. Keep its header scrollable so large text cannot overflow.
                  header: (context, collapse) => ConstrainedBox(
                    key: const ValueKey('uploader-collapsing-header'),
                    constraints:
                        BoxConstraints(maxHeight: constraints.maxHeight *
                            (captionKeyboard ? .25 : .45)),
                    child: SingleChildScrollView(
                      key: const ValueKey('uploader-header-scroll'),
                      primary: false,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        _buildToolbar(context, collapse: collapse),
                        // While a caption is being typed the keyboard leaves
                        // little room; Back/Next below still change steps.
                        if (!(_currentStep == 1 &&
                            View.of(context).viewInsets.bottom > 0))
                          _buildProgress(context, collapse: collapse),
                      ]),
                    ),
                  ),
                  body: IgnorePointer(
                    ignoring: _formBusy,
                    child: _UploaderStepEntrance(
                      key: ValueKey('uploader-step-motion-$_currentStep'),
                      animate: _appIsResumed,
                      child: KeyedSubtree(
                        key: ValueKey('uploader-step-body-$_currentStep'),
                        child: ListView(
                          key: const ValueKey('uploader-scroll'),
                          controller: _formScrollController,
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                          children: [
                            if (_activeDraftUploadedMedia != null) ...[
                              PostDeeNotice(
                                  message: localizeUploaderMessage(context,
                                      'โพสต์นี้เคยอัปโหลดและกดส่งไว้แล้ว '
                                      'ตรวจผลครั้งก่อนได้เลย ไม่ต้องอัปโหลดหรือส่งซ้ำ'),
                                  icon: Icons.history_rounded),
                              Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton.icon(
                                      key: const ValueKey(
                                          'uploader-recover-submission'),
                                      onPressed: _formBusy
                                          ? null
                                          : _recoverUploadedSubmission,
                                      icon: const Icon(
                                          Icons.manage_search_rounded),
                                      label: UploaderText(_isRecoveringSubmission
                                          ? 'กำลังตรวจผลครั้งก่อน...'
                                          : 'ตรวจผลครั้งก่อน'))),
                              const SizedBox(height: 8),
                            ],
                            if (_errorMessage != null &&
                                !(_captionRequired &&
                                    _errorMessage == 'เพิ่มแคปชั่นก่อนโพสต์'))
                              Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Semantics(liveRegion: true,
                                      child: PostDeeNotice(
                                      message: _errorMessage == _submissionInlineError
                                          ? _localizeSubmissionError(context, _errorMessage!)
                                          : _errorMessage == _channelReadinessError
                                              ? _localizeReadinessError(context, _errorMessage!)
                                          : ensureNoticeLanguage(
                                              localizeUploaderMessage(context, _errorMessage!),
                                              postDeeLanguageCode(context),
                                              'ดำเนินการไม่สำเร็จ กรุณาลองใหม่อีกครั้ง',
                                              'Could not complete the action. Please try again.'),
                                      color:
                                          Theme.of(context).colorScheme.error,
                                      icon: Icons.error_outline))),
                            // Success is plain information: a quiet line, so
                            // the boxed notices are the ones needing action.
                            if (_successMessage != null)
                              Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: PostDeeNotice(
                                      message: localizeUploaderMessage(context, _successMessage!),
                                      color: AppTheme.successInk,
                                      icon: Icons.check_circle_outline,
                                      subtle: true)),
                            if (_currentStep == 0 &&
                                _clipCaptionComposer == null &&
                                _activeDraftId != null &&
                                !_isLoadingConnections &&
                                _connectionsErrorMessage == null &&
                                _draftUnavailablePlatforms.isNotEmpty)
                              Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: PostDeeNotice(
                                      key: const ValueKey(
                                          'uploader-draft-unavailable-hint'),
                                      message: draftUnavailableChannelsHint(
                                          context,
                                          _draftUnavailablePlatforms
                                              .map((platform) => platform.label)),
                                      color: AppTheme.warning,
                                      icon: Icons.link_off_rounded,
                                      subtle: true)),
                            if (_recoveredPostId case final postId?)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  key: const ValueKey('uploader-view-recovered-post'),
                                  onPressed: () {
                                    if (_recoveredPostId == postId) {
                                      _openOriginalPost(postId);
                                    }
                                  },
                                  icon: const Icon(Icons.receipt_long_outlined),
                                  label: const UploaderText('ดูโพสต์นี้'),
                                ),
                              ),
                            _UploadStepHeader(
                              key: ValueKey([
                                'uploader-step-video',
                                'uploader-step-caption',
                                'uploader-step-platforms',
                                'uploader-step-review'
                              ][_currentStep]),
                              title: localizeUploaderMessage(
                                  context, _wizardStepTitles[_currentStep]),
                            ),
                            SizedBox(height: _currentStep == 0 ? 12 : 16),
                            if (_currentStep == 0) ...[
                              // First on the step so an owner with nothing
                              // connected finds out before preparing a post.
                              _buildPostingChecklist(),
                              _press(
                                  _VideoPreviewCard(
                                    videoName: _selectedVideoName,
                                    coverImagePath:
                                        _coverResult?.localImagePath ??
                                            _videoPoster?.localImagePath ??
                                            _pickedThumbnailForSelectedClip,
                                    coverImageBytes: _coverResult?.imageBytes ??
                                        _videoPoster?.imageBytes,
                                    videoWidth:
                                        _readPositiveInt(_widthController),
                                    videoHeight:
                                        _readPositiveInt(_heightController),
                                    showsChosenCover: _coverResult != null,
                                    isSubmitting: _formBusy,
                                    onPickVideo: _pickVideoFile,
                                    onPreview: _openVideoPreview,
                                    preparing: _preparingClip,
                                    preparingImagePath: _preparingThumbnailPath,
                                  ),
                                  enabled: !_formBusy),
                              if (_preparingClip != null) ...[
                                const SizedBox(height: 12),
                                Center(
                                  child: TextButton.icon(
                                      key: const ValueKey(
                                          'uploader-video-preview-picker'),
                                      onPressed: _formBusy
                                          ? null
                                          : _pickVideoFile,
                                      icon: const Icon(
                                          Icons.swap_horiz_rounded,
                                          size: 18),
                                      label:
                                          const UploaderText('เปลี่ยนคลิป')),
                                ),
                              ] else if (_selectedVideoName != null) ...[
                                const SizedBox(height: 12),
                                _buildVideoMetadata(
                                    textAlign: TextAlign.center),
                                _buildAspectNotice(),
                                if (_clipCaptionComposer == null)
                                  _buildDurationStatus(),
                                const SizedBox(height: 6),
                                // "ตัดต่อคลิป" gets its own full-width row
                                // right under the clip: three buttons wrapped
                                // it onto a third line, under the bottom bar
                                // whenever a length warning was shown
                                // (Pixel_8, 2026-11-29).
                                if (_clipEditorAvailable) ...[
                                  SizedBox(
                                    width: double.infinity,
                                    child: PostDeePressFeedback(
                                        child: OutlinedButton.icon(
                                            key: const ValueKey(
                                                'uploader-clip-edit-button'),
                                            onPressed:
                                                _clipCaptionComposer == null &&
                                                        !_formBusy
                                                    ? () => unawaited(
                                                        _openClipEditor())
                                                    : null,
                                            icon: const Icon(
                                                Icons.content_cut_rounded,
                                                size: 18),
                                            label: const UploaderText(
                                                'ตัดต่อคลิป'))),
                                  ),
                                  const SizedBox(height: AppTheme.spaceXs),
                                ],
                                Wrap(
                                    alignment: WrapAlignment.center,
                                    spacing: 8,
                                    children: [
                                      TextButton.icon(
                                          key: const ValueKey(
                                              'uploader-video-preview-picker'),
                                          onPressed: _clipCaptionComposer == null
                                              ? _pickVideoFile : null,
                                          icon: const Icon(
                                              Icons.swap_horiz_rounded,
                                              size: 18),
                                          label: const UploaderText('เปลี่ยนคลิป')),
                                      PostDeePressFeedback(child: OutlinedButton.icon(
                                          key: const ValueKey(
                                              'uploader-cover-edit-button'),
                                          onPressed: _clipCaptionComposer == null
                                              ? _openCoverEditor : null,
                                          icon: const Icon(Icons.image_outlined,
                                              size: 18),
                                          label: UploaderText(_coverResult == null
                                              ? 'เลือกหน้าปก'
                                              : 'เปลี่ยนหน้าปก'))),
                                    ]),
                                if (_clipCaptionComposer == null)
                                  _buildDurationWarnings(includeStatus: false),
                              ],
                              const SizedBox(height: 12),
                              _buildPostQuota(),
                              if (_clipCaptionComposer != null) ...[
                                const SizedBox(height: AppTheme.spaceMd),
                                _buildPreparedClips(context),
                              ],
                              if (_clipCaptionComposer == null) ...[
                              const SizedBox(height: AppTheme.spaceMd),
                              VideoDurationGuide(
                                durationSeconds: _videoDurationSeconds,
                                tikTokMaxDurationSeconds: _tikTokGuideMaximum,
                                tikTokPublishMode: _platformSettings.tiktokPublishMode,
                                tikTokConnected: _tikTokDurationConnected,
                                isLoadingTikTokLimit: _isLoadingTikTokDuration,
                                tikTokLimitFailed: _tikTokDurationFailed,
                                onRetryTikTokLimit: _retryTikTokDurationLimit,
                                tikTokDirectPostAvailable:
                                    !_tikTokDirectPostKnownClosed,
                                trimmedRanges: _effectiveChannelTrimPlan.ranges,
                                onTrimToFit: _channelTrimEditable &&
                                        _guideTrimRules.isNotEmpty
                                    ? _offerChannelTrimFromGuide
                                    : null,
                                onEditTrim: _channelTrimEditable
                                    ? _editChannelTrimRange
                                    : null,
                              ),
                              // Splitting into parts, the other way to post
                              // a long clip, as one quiet row under the card.
                              if (_clipSplitExceededPlatforms.isNotEmpty) ...[
                                const SizedBox(height: AppTheme.spaceMd),
                                ClipSplitPrompt(
                                  needsSubmissionRecovery:
                                      _activeDraftUploadedMedia != null ||
                                          _requiresNewSubmissionAttempt,
                                  onOpen: _clipSplitOfferable
                                      ? _openClipSplitPlan
                                      : null,
                                ),
                              ],
                              ],
                              const SizedBox(height: 16),
                            ],
                            if (_currentStep == 1 && _clipCaptionComposer != null)
                              _buildComposerCaption(context),
                            if (_currentStep == 1 && _clipCaptionComposer == null) ...[
                              _buildCaptionCard(context),
                              _buildDurationWarnings(),
                            ],
                            if (_currentStep == 2 && _clipCaptionComposer != null)
                              _buildComposerChannels(context),
                            if (_currentStep == 2 && _clipCaptionComposer == null)
                              _PlatformSelectorSection(
                                selectedPlatforms: {
                                  ..._selectedPlatforms,
                                  ..._draftUnavailablePlatforms
                                },
                                connectedPlatforms: _connectedPlatforms,
                                unavailableDraftPlatforms:
                                    _draftUnavailablePlatforms,
                                isLoadingConnections: _isLoadingConnections,
                                connectionsErrorMessage:
                                    _connectionsErrorMessage,
                                connectionDisplayNames: _reviewIdentities,
                                accountSetSelector:
                                    _buildAccountSetSelector(context),
                                accountSetHints:
                                    _accountSetUnavailableHints(context),
                                accountSetEmptyMessage:
                                    _accountSetEmptyMessage(context),
                                readinessLabels: {
                                  for (final platform in _connectedPlatforms)
                                    platform: _channelReadinessError != null
                                        ? _localizeReadinessError(context, _channelReadinessError!)
                                        : _channelReadinessLabel(
                                            _channelReadiness[platform],
                                            legacy: !_channelReadinessSupported)
                                },
                                animate: _uploaderMotionAllowed(
                                    context, _appIsResumed),
                                platformSettings: _resolvedPlatformSettings,
                                durationWarnings: _durationWarnings,
                                trimLabels: _channelTrimRowLabels(context),
                                trimmablePlatforms: {
                                  for (final platform in _connectedPlatforms)
                                    if (_channelNeedsTrimRange(platform))
                                      platform
                                },
                                onTrimPlatform: _channelTrimEditable
                                    ? _offerChannelTrim : null,
                                onEditTrim: _channelTrimEditable
                                    ? _editChannelTrimRange : null,
                                notes: _tikTokDirectPostNotes,
                                validationPlatform: _platformValidationTarget,
                                validationMessage: _platformValidationTarget == null
                                    ? null : _platformSettingsError(_platformValidationTarget!),
                                validationAnchors: _platformValidationAnchors,
                                presetBar: _channelPresetBar(context),
                                onPlatformChanged: _setPlatformSelected,
                                onOpenPlatformSettings: _openPlatformSettings,
                                onSelectAll: _selectAllConnectedPlatforms,
                                onClearAll: _clearSelectedPlatforms,
                                // Channels are locked in the clip-group editor,
                                // so the action would do nothing there.
                                onRemoveUnavailable: widget.clipGroupEditor
                                    ? null
                                    : _removeDraftUnavailablePlatforms,
                                unavailableDraftBlocked:
                                    _draftUnavailableBlockedFor(
                                        _draftUnavailablePlatforms),
                                connectionsErrorBlocked:
                                    _connectionsErrorBlocked,
                                unavailableNoticeAnchor:
                                    _draftUnavailableNoticeAnchor,
                                onOpenConnections: _openConnections,
                                onRetryConnections: _loadConnections,
                              ),
                            if (_currentStep == 3) ...[
                              PostDeeNotice(
                                key: const ValueKey('uploader-send-foreground-notice'),
                                icon: Icons.info_outline,
                                subtle: true,
                                message: localizeReviewMessage(context,
                                    'เปิดหน้านี้ไว้ระหว่างเตรียมและส่ง ขั้นตอนนี้ยังยกเลิกไม่ได้'),
                              ),
                              const SizedBox(height: 10),
                            ],
                            if (_currentStep == 3 && _clipCaptionComposer != null)
                              _buildComposerReview(context),
                            if (_currentStep == 3 && _clipCaptionComposer == null) ...[
                              if (_captionLimitError case final message?)
                                PostDeeNotice(
                                  message: localizeUploaderMessage(context, message),
                                  actionLabel: localizeReviewMessage(context, 'แก้แคปชั่น'),
                                  onAction: () => _goToStep(1),
                                ),
                              if (_instagramHashtagWarning case final message?)
                                PostDeeNotice(
                                  key: const ValueKey('uploader-review-instagram-hashtag-warning'),
                                  icon: Icons.warning_amber_rounded,
                                  color: AppTheme.warning,
                                  message: keepWordsTogether(message),
                                  actionLabel: localizeReviewMessage(context, 'แก้แคปชั่น'),
                                  onAction: () => _goToStep(1),
                                ),
                              if (_selectedDurationProblem case final problem?)
                                PostDeeNotice(
                                  key: const ValueKey('uploader-selected-duration-error'),
                                  message: localizeUploaderMessage(context,
                                      '${problem.message} กรุณายกเลิกช่องทางนี้หรือเลือกคลิปใหม่'),
                                  actionLabel: localizeReviewMessage(context, 'แก้ช่องทาง'),
                                  onAction: () => _goToStep(2),
                                ),
                              if (_connectionsErrorMessage != null)
                                PostDeeNotice(
                                    message: localizeUploaderMessage(context, _connectionsErrorMessage!),
                                    color: Theme.of(context).colorScheme.error,
                                    icon: Icons.cloud_off_outlined),
                              if (_selectedReadinessIssue case final issue?)
                                PostDeeNotice(
                                      message: _localizeReadinessError(context, issue),
                                    color: Theme.of(context).colorScheme.error,
                                    icon: Icons.link_off_outlined),
                              if (_pastScheduleNotice case final notice?
                                  when _errorMessage == null)
                                PostDeeNotice(
                                    message: localizeUploaderMessage(
                                        context, notice),
                                    color: Theme.of(context).colorScheme.error,
                                    icon: Icons.schedule_outlined),
                              SizedBox(
                                  key:
                                      const ValueKey('uploader-schedule-panel'),
                                  width: double.infinity,
                                  child: PostDeeCard(
                                      padding: const EdgeInsets.all(
                                          AppTheme.spaceMd),
                                      glowColor: AppTheme.accent,
                                      child: PublishSchedulePanel(
                                        now: widget.now,
                                        scheduledAtController:
                                            _scheduledAtController,
                                        selectedDate: _selectedScheduleDate,
                                        selectedTime: _selectedScheduleTime,
                                        schedulePlan:
                                            _scheduleSubscription?.plan,
                                        scheduleAvailable: _postQuota?.canSchedule,
                                        onPostNow: _clearSchedule,
                                        onSchedule: _useSuggestedSchedule,
                                        onQuickDaySelected:
                                            _setQuickScheduleDay,
                                        onTimeSelected: _setQuickScheduleTime,
                                        onPickCustomTime:
                                            _pickCustomScheduleTime,
                                        onPickCustomDate:
                                            _pickCustomScheduleDate,
                                        separateSwitch:
                                            _buildSeparateScheduleSwitch(),
                                        separateBody:
                                            _buildSeparateScheduleRows(),
                                      ))),
                              const SizedBox(height: 20),
                              PublishReviewSummary(
                                videoName:
                                    _selectedVideoName ?? localizeReviewMessage(
                                        context, 'ยังไม่ได้เลือกคลิป'),
                                caption: _captionController.text,
                                platforms: SocialPlatform.values
                                    .where(_selectedPlatforms.contains)
                                    .toList(),
                                scheduledAt: _readScheduledAt(),
                                platformScheduledAt: _separateScheduledAt,
                                watermarkEnabled: shouldApplyPostDeeWatermark(
                                    requested: _activeDraftWatermarkEnabled ??
                                        _requestedAutoWatermark,
                                    selectedPlatforms: {
                                      ..._selectedPlatforms,
                                      ..._draftUnavailablePlatforms
                                    }),
                                platformSettings: _resolvedPlatformSettings,
                                connectionDisplayNames: _reviewIdentities,
                                coverResult: _coverResult,
                                previewImagePath: _videoPoster?.localImagePath,
                                previewImageBytes: _videoPoster?.imageBytes,
                                videoAspectLabel: _videoAspectLabel,
                                showSchedule: false,
                                onPreview: _localFilePathController.text
                                            .trim()
                                            .isEmpty ||
                                        _isGeneratingCaption
                                    ? null
                                    : _openPostPreview,
                                onEditPlatforms: () => _goToStep(2),
                                platformFooters:
                                    _channelTrimReviewFooters(context),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  ),
                ),
                if (captionKeyboard)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                        maxHeight: constraints.maxHeight * .35),
                    child: SingleChildScrollView(
                      key: const ValueKey('uploader-caption-actions-scroll'),
                      primary: false,
                      child: _buildStickyActionBar(context),
                    ),
                  )
                else
                  _buildStickyActionBar(context),
              ],
            );
        });
    // The Stack is always there, so showing or closing the guide never
    // rebuilds the step underneath (scroll, fields, entrance motion).
    final guidedBody = Stack(children: [
      Positioned.fill(child: body),
      if (_showsCaptionSettingsGuide)
        Positioned.fill(child: _buildCaptionSettingsGuide(context)),
    ]);
    final motionBody = TickerMode(enabled: _appIsResumed, child: guidedBody);
    if (!widget.fullScreen) return motionBody;
    return PopScope(
      canPop: _allowExit,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _formBusy) return;
        if (widget.clipGroupEditor && _currentStep <= 1) {
          unawaited(_requestExit());
        } else if (_currentStep > 0) {
          _goToStep(_currentStep - 1);
        } else {
          unawaited(_requestExit());
        }
      },
      child: motionBody,
    );
  }

  Widget _buildPreparedClips(BuildContext context) {
    final composer = _clipCaptionComposer!;
    return PostDeeCard(
      key: const ValueKey('uploader-prepared-clips'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(uploaderText(context, 'คลิปที่แบ่งไว้', 'Split parts'),
              style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: AppTheme.spaceSm),
          for (final item in composer.group.items)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(clipGroupPartLabel(context, composer.group, item)),
              subtitle: Text(captionPlatforms
                  .where((platform) => item.platformApiValues.contains(platform.apiValue))
                  .map((platform) => platform.label).join(' · ')),
            ),
          Text(uploaderText(context,
              'ชุดคลิปนี้แบ่งคลิปไว้แล้ว หากต้องการเปลี่ยนต้นฉบับ ให้สร้างโพสต์ใหม่',
              'This set is already split into parts. To use a different original video, create a new post.'),
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }

  /// [collapse] runs from 0 (full size) to 1 (small, while a step is
  /// scrolled down): the header lifts a little and the draft buttons move up
  /// beside the title with only their icons showing.
  Widget _buildToolbar(BuildContext context, {double collapse = 0}) =>
      widget.clipGroupEditor
      ? _buildClipGroupEditorToolbar(context)
      : Padding(
        padding: EdgeInsets.fromLTRB(16, 8 * (1 - collapse), 12, 0),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          UploaderHeaderTitleActions(
            collapse: collapse,
            title: Row(children: [
              if (widget.fullScreen) ...[
                IconButton(
                    key: const ValueKey('uploader-close'),
                    tooltip:
                        localizeUploaderMessage(context, 'ปิดหน้าสร้างโพสต์'),
                    onPressed: _formBusy ? null : _requestExit,
                    icon: const Icon(Icons.close_rounded)),
                const SizedBox(width: 4),
              ],
              Expanded(
                  child: _UploadPageHeader(
                      collapse: collapse,
                      editingDraft: _openedSavedDraft &&
                          _activeDraftId != null &&
                          !_isRestoringInitialDraft)),
            ]),
            actions: [
              // Both draft actions are quiet text buttons on the theme font,
              // so they sit on one row instead of a text link plus an
              // outlined pill.
              TextButton.icon(
                  key: const ValueKey('uploader-open-drafts'),
                  // Icon-only once the header is small: no wider than the
                  // 48 dp touch target needs.
                  style: ButtonStyle(
                      minimumSize: WidgetStatePropertyAll(
                          Size(lerpDouble(64, 48, collapse)!, 40))),
                  onPressed:
                      _formBusy || _isLoadingDrafts || !_draftStoreAvailable
                          ? null
                          : _openDrafts,
                  icon: const Icon(Icons.folder_open_outlined, size: 17),
                  label: UploaderCollapsingLabel(
                      collapse: collapse,
                      child: UploaderText(
                          'ฉบับร่าง (${clipGroupDraftList(_drafts, groups: _clipGroupRecords.values).length})'))),
              TextButton.icon(
                  key: const ValueKey('uploader-save-draft-button'),
                  // Icon-only once the header is small: no wider than the
                  // 48 dp touch target needs.
                  style: ButtonStyle(
                      minimumSize: WidgetStatePropertyAll(
                          Size(lerpDouble(64, 48, collapse)!, 40))),
                  onPressed: _formBusy ||
                          _isGeneratingCaption ||
                          !_draftStoreAvailable
                      ? null
                      : _saveDraft,
                  icon: _draftSavedFeedback
                      ? Icon(Icons.check,
                          key: const ValueKey('uploader-draft-saved-indicator'),
                          color: AppTheme.successInk,
                          size: 17)
                      : const Icon(Icons.save_outlined, size: 17),
                  label: UploaderCollapsingLabel(
                      collapse: collapse,
                      child: UploaderText(_isSavingDraft
                          ? 'กำลังบันทึก...'
                          : _draftSavedFeedback
                              ? 'บันทึกแล้ว'
                              : 'บันทึกร่าง'))),
            ],
          ),
          if (_isRestoringInitialDraft) ...[
            const SizedBox(height: 8),
            UploaderText('กำลังเปิดฉบับร่าง...',
                key: const ValueKey('uploader-opening-draft'),
                style: TextStyle(color: AppTheme.textSecondary)),
          ],
        ]),
      );

  /// The step circles shrink with [collapse]; the step names stay readable.
  Widget _buildProgress(BuildContext context, {double collapse = 0}) {
    final circle = lerpDouble(26, 20, collapse)!;
    final buttonPadding = lerpDouble(8, 5, collapse)!;
    return Padding(
        key: const ValueKey('uploader-step-progress'),
        padding: EdgeInsets.fromLTRB(12, lerpDouble(8, 2, collapse)!, 12, 0),
        child: LayoutBuilder(builder: (context, constraints) {
          final stepWidth = constraints.maxWidth / 4;
          return Stack(children: [
            for (var index = 0; index < 3; index++)
              Positioned(
                left: stepWidth * (index + 0.5) + circle / 2,
                top: buttonPadding + circle / 2 - 1,
                width: stepWidth - circle,
                height: 2,
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: Stack(fit: StackFit.expand, children: [
                      ColoredBox(
                        key: ValueKey('uploader-progress-connector-$index'),
                        color: AppTheme.border,
                      ),
                      // A finished step's line fills toward the next step
                      // on a spring, as in the step-progress reference.
                      PostDeeSpringValue(
                        target: _isStepComplete(index) ? 1 : 0,
                        spring: PostDeeSprings.soft,
                        animate: _appIsResumed,
                        builder: (context, filled, child) => Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: FractionallySizedBox(
                            key: ValueKey(
                                'uploader-progress-connector-fill-$index'),
                            widthFactor: filled.clamp(0.0, 1.0),
                            heightFactor: 1,
                            child: child,
                          ),
                        ),
                        child: ColoredBox(color: AppTheme.accent),
                      ),
                    ]),
                  ),
                ),
              ),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var index = 0; index < 4; index++)
                Expanded(
                    child: _buildProgressStep(index,
                        circle: circle, buttonPadding: buttonPadding,
                        collapse: collapse)),
            ]),
          ]);
        }),
      );
  }

  Widget _buildProgressStep(int index,
      {double circle = 26, double buttonPadding = 8, double collapse = 0}) {
    final isCurrent = index == _currentStep;
    final isComplete = _isStepComplete(index);
    return _press(
        TextButton(
          key: ValueKey('uploader-progress-$index'),
          onPressed: _formBusy ? null : () => _goToStep(index),
          style: TextButton.styleFrom(
            padding: EdgeInsets.symmetric(
                horizontal: 2, vertical: buttonPadding),
            foregroundColor:
                isCurrent || isComplete
                    ? AppTheme.accentCyanInk
                    : AppTheme.textMuted,
          ),
          child: Semantics(
            selected: isCurrent,
            label: localizeUploaderMessage(context,
                '${_wizardStepLabel(index)}${isComplete ? ' เสร็จแล้ว' : ''}'),
            child: ExcludeSemantics(
              child: Column(children: [
                _UploaderDecorationTransition(
                  key: ValueKey('uploader-progress-circle-$index'),
                  animate: _appIsResumed,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: !isCurrent && !isComplete
                        ? Border.all(color: AppTheme.border)
                        : null,
                    color: isCurrent
                        ? AppTheme.actionBackground
                        : isComplete
                            ? AppTheme.accent.withValues(alpha: 0.12)
                            : AppTheme.glassDeep,
                  ),
                  child: SizedBox(
                    width: circle,
                    height: circle,
                    child: Center(
                      child: isComplete
                          ? PostDeeSpringPop(
                              animate: _appIsResumed,
                              child: Icon(Icons.check_rounded,
                                  key: ValueKey(
                                      'uploader-progress-complete-$index'),
                                  size: lerpDouble(17, 14, collapse),
                                  color: AppTheme.accentCyanInk),
                            )
                          : Text('${index + 1}',
                              textScaler: TextScaler.noScaling,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: AppTheme.fontCaption,
                                color: isCurrent
                                    ? Colors.white
                                    : AppTheme.textMuted,
                              )),
                    ),
                  ),
                ),
                SizedBox(height: lerpDouble(5, 2, collapse)),
                // One word each; with large text it shrinks to fit rather
                // than splitting "ตรวจทาน" into "ตรวจ / ทาน".
                PostDeeOneLine(
                    child: UploaderText(
                        ['คลิป', 'แคปชั่น', 'ช่องทาง', 'ตรวจทาน'][index],
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: AppTheme.fontMicro,
                            fontWeight: FontWeight.w600))),
              ]),
            ),
          ),
        ),
        enabled: !_formBusy);
  }

  Widget _buildClipGroupSharedCaptionBody(BuildContext context) {
    if (!_clipGroupCaptionOwned) {
      return PostDeeNotice(
          key: const ValueKey('clip-group-shared-caption-source-error'),
          message: uploaderText(context,
              'บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดชุดคลิปอีกครั้ง',
              'You switched PostDee accounts. Please reopen this set.'),
          icon: Icons.error_outline);
    }
    if (_isLoadingDrafts || _isRestoringInitialDraft) {
      return Column(
          key: const ValueKey('clip-group-shared-caption-source-loading'),
          mainAxisSize: MainAxisSize.min,
          children: [
            const LinearProgressIndicator(),
            const SizedBox(height: AppTheme.spaceSm),
            Text(uploaderText(context, 'กำลังเปิดคลิปต้นฉบับ...',
                'Opening the original video...')),
          ]);
    }
    if (!_clipGroupCaptionSourceReady) {
      return PostDeeNotice(
          key: const ValueKey('clip-group-shared-caption-source-error'),
          message: uploaderText(context,
              'เปิดคลิปต้นฉบับไม่ได้ ข้อความเดิมยังอยู่ กรุณาเปิดชุดคลิปใหม่',
              'Could not open the original video. Your text is kept. Reopen this clip set.'),
          icon: Icons.error_outline);
    }
    return AbsorbPointer(
      key: const ValueKey('clip-group-shared-caption-editor'),
      absorbing: !widget.clipGroupCaptionEnabled,
      child: _buildCaptionCard(context),
    );
  }

  Widget _buildCaptionCard(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildCaptionActions(context),
          if (!_platformSettings.usePlatformCaptions ||
              _captionController.text.trim().isNotEmpty)
          _UploaderStepEntrance(
            key: const ValueKey('uploader-caption-reveal'),
            animate: _aiCaptionReady && _appIsResumed,
            replayToken: _captionRevealRevision,
            child: KeyedSubtree(
              key: _captionAnchorKey,
              // While the AI works on an empty field, the wait art sits on
              // its text rows: the label floats above it and the hint stays
              // away so nothing overlaps. The field itself is unchanged.
              child: AiCaptionWaitOverlay(
                stage: _aiCaptionWaitArtStage,
                animate: _appIsResumed,
                field: TextField(
                  key: const ValueKey('uploader-caption-field'),
                  controller: _captionController,
                  focusNode: _captionFocusNode,
                  readOnly: _formBusy || _clipCaptionComposer?.sharedLocked == true,
                  minLines: 5,
                  maxLines: 8,
                  decoration: InputDecoration(
                      labelText: MediaQuery.textScalerOf(context).scale(14) > 21
                          ? null : localizeCaptionMessage(context, 'แคปชั่นหลัก'),
                      label: MediaQuery.textScalerOf(context).scale(14) > 21
                          ? Text(localizeCaptionMessage(context, 'แคปชั่นหลัก'),
                              softWrap: true, maxLines: 2) : null,
                      floatingLabelBehavior: _aiCaptionWaitArtStage == null
                          ? null : FloatingLabelBehavior.always,
                      hintText: _aiCaptionWaitArtStage != null ? null
                          : localizeCaptionMessage(context,
                              'เล่าเรื่องคลิปหรือสิ่งที่อยากบอกลูกค้า...'),
                      error: _platformSettings.usePlatformCaptions ? null : _captionRequired
                          ? const CaptionText('เพิ่มแคปชั่นก่อนไปต่อ',
                              key: ValueKey('uploader-caption-required-notice'))
                          : _captionLimitError == null ? null
                              : Semantics(liveRegion: true,
                                  child: CaptionText(_captionLimitError!)))),
              ),
            ),
          ),
          if (!_platformSettings.usePlatformCaptions &&
              _selectedPlatforms.contains(SocialPlatform.instagramReels))
            InstagramHashtagWarning(
                key: const ValueKey('uploader-instagram-hashtag-warning'),
                caption: _captionController.text),
          if (!_platformSettings.usePlatformCaptions && _sharedCaptionBeforeAi != null)
            PostDeePressFeedback(child: OutlinedButton.icon(
              key: const ValueKey('uploader-shared-ai-undo'),
              onPressed: _formBusy || _isGeneratingCaption ? null : _undoSharedAiCaption,
              icon: const Icon(Icons.undo),
              label: const CaptionText('คืนข้อความก่อนใช้ AI'),
            )),
          if (_captionNeedsReview) ...[
            const SizedBox(height: 10),
            Row(
              key: const ValueKey('uploader-caption-review-notice'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: CaptionText(
                    'กรุณาตรวจว่าแคปชั่นตรงกับคลิปที่เลือกก่อนใช้',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                ),
                TextButton(
                  key: const ValueKey('uploader-caption-reviewed'),
                  onPressed: _formBusy
                      ? null
                      : () => setState(() => _captionNeedsReview = false),
                  child: const CaptionText('ตรวจแล้ว'),
                ),
              ],
            ),
          ],
          if (_aiCaptionFallbackMessage != null) ...[
            const SizedBox(height: 10),
            CaptionText(_aiCaptionFallbackMessage!,
                key: const ValueKey('uploader-ai-caption-fallback'),
                style: TextStyle(color: AppTheme.textSecondary)),
          ],
          const SizedBox(height: 12),
          if (_aiCaptionSeoKeywords.isNotEmpty)
            ExpansionTile(
              key: const ValueKey('uploader-ai-seo-keywords'),
              tilePadding: EdgeInsets.zero,
              title: const CaptionText('คำค้นที่ AI แนะนำ'),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(_aiCaptionSeoKeywords.join(', ')),
                  ),
                ),
              ],
            ),
          _buildCaptionModeToggle(),
          const SizedBox(height: AppTheme.spaceMd),
          if (_platformSettings.usePlatformCaptions) ...[
            if (_clipCaptionComposer != null)
              _buildComposerPlatformCaptions(context)
            else
              _buildPlatformCaptionCategory(context),
            if (_platformCaptionsBeforeAi != null)
              PostDeePressFeedback(child: OutlinedButton.icon(
                key: const ValueKey('uploader-platform-ai-undo'),
                onPressed: _formBusy || _isGeneratingCaption
                    ? null : _undoPlatformAiCaption,
                icon: const Icon(Icons.undo),
                label: const CaptionText('คืนข้อความก่อนใช้ AI'),
              )),
          ],
          _buildCaptionQuotaStatus(context),
        ],
      );

  Widget _buildPostQuota() {
    if (_isLoadingPostQuota) {
      return UploaderText('กำลังโหลดเครดิตโพสต์...',
          key: const ValueKey('uploader-post-quota-loading'),
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: AppTheme.textSecondary));
    }
    if (_postQuotaLoadFailed) {
      return Row(children: [
        Expanded(
          child: UploaderText('โหลดเครดิตโพสต์ไม่สำเร็จ',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppTheme.textSecondary)),
        ),
        IconButton(
          key: const ValueKey('uploader-post-quota-retry'),
          tooltip: localizeUploaderMessage(context, 'โหลดเครดิตโพสต์อีกครั้ง'),
          onPressed: _loadPostQuota,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ]);
    }
    final quota = _postQuota;
    return quota == null
        ? const SizedBox.shrink()
        : PostQuotaStrip(subscription: quota);
  }

  // Shown under "สไตล์การเขียน" on the AI settings sheet: the tone and the
  // length the next caption uses, in short words (owner request 2026-11-27;
  // "Auto · Auto · Auto" and later "สไตล์: อัตโนมัติ" told the seller nothing).
  String _captionStyleSummary() {
    final style = _captionWritingProfile.style;
    final tone = localizeCaptionMessage(context, style.tone.shortLabel);
    final length = localizeCaptionMessage(context, style.length.shortLabel);
    return captionText(
        context, 'น้ำเสียง: $tone · $length', 'Tone: $tone · $length');
  }

  Widget _buildStickyActionBar(BuildContext context) {
    if (widget.clipGroupEditor) {
      return _buildClipGroupEditorActionBar(context);
    }
    final groupReview = _currentStep == 3 ? _clipCaptionComposer : null;
    final reviewController = groupReview?.reviewController;
    final canConfirm = reviewController == null
        ? _destinationsReady && _postTextValidationError() == null
        : reviewController.canSubmit || reviewController.isComplete;
    VoidCallback? primaryCallback;
    if (!_formBusy) {
      if (_currentStep != 3) {
        primaryCallback = _nextStep;
      } else if (!_isGeneratingCaption && reviewController != null) {
        if (reviewController.isComplete) {
          primaryCallback = () {
            final cover = _clearActiveDraftFormState();
            if (cover != null) unawaited(cover.cleanupTemporaryFiles());
            _updateClipGroupState(() => _currentStep = 0);
          };
        } else if (reviewController.canSubmit) {
          primaryCallback = reviewController.submit;
        }
      } else if (!_isGeneratingCaption &&
          !_requiresNewSubmissionAttempt && canConfirm) {
        primaryCallback = _reviewThenPost;
      }
    }
    final backAction = _press(
        PostDeePressFeedback(child: OutlinedButton(
          key: const ValueKey('uploader-wizard-back'),
          onPressed: _formBusy ? null : () => _goToStep(_currentStep - 1),
          child: const PostDeeOneLine(
              child: UploaderText('ย้อนกลับ', textAlign: TextAlign.center)),
        )),
        enabled: !_formBusy);
    final primaryAction = SizedBox(
      key: const ValueKey('uploader-sticky-post-button'),
      child: _press(
          PostDeePressFeedback(child: FilledButton(
            key: ValueKey(_currentStep == 3
                ? 'publish-review-confirm'
                : 'uploader-wizard-next'),
            onPressed: primaryCallback,
            style: FilledButton.styleFrom(
                backgroundColor: AppTheme.actionBackground,
                minimumSize: const Size.fromHeight(52)),
            child: reviewController != null
                ? Text(reviewController.isComplete
                    ? uploaderText(context, 'เสร็จแล้ว', 'Done')
                    : uploaderText(context, 'ยืนยันส่งโพสต์', 'Confirm and send'),
                    textAlign: TextAlign.center)
                : UploaderText(
              _formBusy
                  ? 'กำลังดำเนินการ...'
                  : _currentStep == 3
                      ? _reviewConfirmLabel
                      : 'ถัดไป: ${_wizardStepTitles[_currentStep + 1]}',
              textAlign: TextAlign.center,
            ),
          )),
          enabled: !_formBusy &&
              !_isGeneratingCaption &&
              (_currentStep != 3 || canConfirm)),
    );
    return DecoratedBox(
      key: const ValueKey('uploader-sticky-action-bar'),
      decoration: BoxDecoration(
          color: AppTheme.glass,
          border: Border(top: BorderSide(color: AppTheme.borderSoft))),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            16, 12, 16, 10 + MediaQuery.paddingOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(
            key: const ValueKey('uploader-sticky-summary'),
            children: [
              Icon(
                  _currentStep == 3 && canConfirm
                      ? Icons.check_circle_outline
                      : Icons.info_outline,
                  size: 16,
                  color: AppTheme.accentCyanInk),
              const SizedBox(width: 7),
              Expanded(
                child: UploaderText(
                    reviewController != null
                        ? uploaderText(context,
                            'ครั้งนี้ใช้ ${reviewController.freshUnits} เครดิตโพสต์',
                            'This send uses ${reviewController.freshUnits} post credits')
                        : _formBusy
                        ? 'กำลังดำเนินการ...'
                        : _currentStep == 0
                            ? (_preparingClip != null
                                ? 'กำลังเตรียมคลิป...'
                                : _selectedVideoName == null
                                    ? 'เลือกคลิปก่อน'
                                    : 'เลือกคลิปแล้ว')
                            : _currentStep == 1
                                ? (_isGeneratingCaption
                                    // Same message as the AI button,
                                    // translated by the caption copy.
                                    ? localizeCaptionMessage(
                                        context, _aiCaptionBusyLabel)
                                    : 'แคปชั่นแก้ไขได้')
                                : _currentStep == 2
                                    ? (_isLoadingConnections
                                        ? 'กำลังตรวจบัญชี...'
                                        : 'เลือกแล้ว ${_clipCaptionComposer?.group.selectedPlatforms.length ?? _selectedPlatforms.length} ช่องทาง')
                                    : (canConfirm
                                        ? _reviewSummaryLabel
                                        : _captionLimitError != null
                                            ? 'แก้แคปชั่นก่อนส่ง'
                                            : 'ตรวจปลายทางก่อนส่ง'),
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: AppTheme.textSecondary)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_requiresNewSubmissionAttempt)
            PostDeePressFeedback(child: OutlinedButton.icon(
                key: const ValueKey('uploader-start-new-publish-attempt'),
                onPressed: _formBusy ? null : _startNewSubmissionAttempt,
                icon: const Icon(Icons.add_circle_outline_rounded),
                label: const UploaderText('ส่งโพสต์นี้อีกครั้ง'))),
          LayoutBuilder(builder: (context, constraints) {
            final stackActions = _currentStep > 0 &&
                constraints.maxWidth < 400 &&
                MediaQuery.textScalerOf(context).scale(14) > 20;
            if (stackActions) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  backAction,
                  const SizedBox(height: 8),
                  primaryAction,
                ],
              );
            }
            return Row(children: [
              if (_currentStep > 0) ...[
                Expanded(child: backAction),
                const SizedBox(width: 10),
              ],
              Expanded(flex: 2, child: primaryAction),
            ]);
          }),
        ]),
      ),
    );
  }
}

bool _uploaderMotionAllowed(BuildContext context, bool active) =>
    active &&
    TickerMode.valuesOf(context).enabled &&
    !(MediaQuery.maybeOf(context)?.disableAnimations ?? false);

class _UploaderDecorationTransition extends StatefulWidget {
  const _UploaderDecorationTransition({
    super.key,
    required this.decoration,
    required this.animate,
    required this.child,
    this.duration = const Duration(milliseconds: 160),
  });

  final BoxDecoration decoration;
  final bool animate;
  final Widget child;
  final Duration duration;

  @override
  State<_UploaderDecorationTransition> createState() =>
      _UploaderDecorationTransitionState();
}

class _UploaderDecorationTransitionState
    extends State<_UploaderDecorationTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
      vsync: this, duration: widget.duration, value: 1);
  late final Animation<double> _progress =
      _controller.drive(CurveTween(curve: Curves.easeOutCubic));
  late DecorationTween _decoration =
      DecorationTween(begin: widget.decoration, end: widget.decoration);

  void _finishBlockedMotion() {
    if (!_uploaderMotionAllowed(context, widget.animate)) {
      _controller.stop();
      _controller.value = 1;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _finishBlockedMotion();
  }

  @override
  void didUpdateWidget(covariant _UploaderDecorationTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.decoration != oldWidget.decoration) {
      _decoration = DecorationTween(
          begin: _decoration.evaluate(_progress), end: widget.decoration);
      if (_uploaderMotionAllowed(context, widget.animate)) {
        _controller.forward(from: 0);
      }
    }
    _finishBlockedMotion();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _progress,
        child: widget.child,
        builder: (context, child) => DecoratedBox(
            decoration: _decoration.evaluate(_progress), child: child),
      );
}

class _UploaderStepEntrance extends StatefulWidget {
  const _UploaderStepEntrance({
    super.key,
    required this.child,
    required this.animate,
    this.replayToken = 0,
  });

  final Widget child;
  final bool animate;
  final int replayToken;

  @override
  State<_UploaderStepEntrance> createState() => _UploaderStepEntranceState();
}

class _UploaderStepEntranceState extends State<_UploaderStepEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _progress;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 180), value: 1);
    _progress = _controller.drive(CurveTween(curve: Curves.easeOutCubic));
  }

  void _syncMotion() {
    final enabled = _uploaderMotionAllowed(context, widget.animate);
    if (!_started) {
      _started = true;
      if (enabled) _controller.forward(from: 0);
    }
    if (!enabled) {
      _controller.stop();
      _controller.value = 1;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant _UploaderStepEntrance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.replayToken != oldWidget.replayToken &&
        _uploaderMotionAllowed(context, widget.animate)) {
      _controller.forward(from: 0);
    }
    _syncMotion();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _progress,
        child: widget.child,
        builder: (context, child) => Opacity(
          opacity: _progress.value,
          child: Transform.translate(
            offset: Offset(0, 8 * (1 - _progress.value)),
            child: child,
          ),
        ),
      );
}

class _UploadPageHeader extends StatelessWidget {
  const _UploadPageHeader({this.editingDraft = false, this.collapse = 0});

  final bool editingDraft;

  /// Header collapse from 0 to 1; the title steps down to body size.
  final double collapse;

  @override
  Widget build(BuildContext context) {
    // A small header shares its row with the draft buttons, so the title
    // shrinks to fit there rather than wrapping inside a word.
    return PostDeeOneLine(
      alignment: AlignmentDirectional.centerStart,
      child: UploaderText(editingDraft ? 'แก้ไขฉบับร่าง' : 'สร้างโพสต์ใหม่',
          key: const ValueKey('uploader-page-title'),
          style: AppTheme.sectionTitle.copyWith(
              fontSize: lerpDouble(
                  AppTheme.fontHeading, AppTheme.fontBody, collapse))),
    );
  }
}

class _UploadStepHeader extends StatelessWidget {
  const _UploadStepHeader({
    required this.title,
    super.key,
  });

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(title, style: AppTheme.sectionTitle);
  }
}

class _VideoPreviewCard extends StatelessWidget {
  const _VideoPreviewCard({
    required this.videoName,
    required this.coverImagePath,
    required this.coverImageBytes,
    this.videoWidth,
    this.videoHeight,
    this.showsChosenCover = false,
    required this.isSubmitting,
    required this.onPickVideo,
    required this.onPreview,
    this.preparing,
    this.preparingImagePath,
  });

  final String? videoName;

  /// A clip still copying into the app: shown at once with its progress.
  final PendingPickedClip? preparing;
  final String? preparingImagePath;
  final String? coverImagePath;
  final Uint8List? coverImageBytes;

  /// Upright size of the selected clip, when known.
  final int? videoWidth;
  final int? videoHeight;

  /// The image is the seller's chosen 9:16 cover rather than the clip's
  /// full-frame still, so it fills the card as it is.
  final bool showsChosenCover;
  final bool isSubmitting;
  final VoidCallback onPickVideo;
  final VoidCallback onPreview;

  @override
  Widget build(BuildContext context) {
    final preparing = this.preparing;
    if (preparing != null) {
      return Center(
        child: SizedBox(
          width: 174,
          height: 260,
          child: _buildPreparing(context, preparing),
        ),
      );
    }
    final hasVideo = videoName != null;

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: 174,
          maxWidth: 174,
          minHeight: 260,
          maxHeight: hasVideo ? 260 : double.infinity,
        ),
        child: PostDeePressFeedback(child: InkWell(
          key: ValueKey(hasVideo
              ? 'uploader-video-preview-open'
              : 'uploader-video-preview-picker'),
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          onTap: isSubmitting
              ? null
              : hasVideo
                  ? onPreview
                  : onPickVideo,
          child: hasVideo ? _buildSelected(context) : _buildEmpty(context),
        )),
      ),
    );
  }

  Widget _buildPreparing(BuildContext context, PendingPickedClip clip) {
    final imagePath = preparingImagePath;
    final hasImage = imagePath != null && File(imagePath).existsSync();
    return Container(
      key: const ValueKey('uploader-clip-preparing'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1F3A2C), Color(0xFF0E9F6E)],
        ),
      ),
      child: Stack(
        children: [
          if (hasImage)
            Positioned.fill(
              child: Image.file(
                File(imagePath),
                key: const ValueKey('uploader-clip-preparing-image'),
                fit: BoxFit.cover,
              ),
            ),
          Positioned.fill(
            child: ColoredBox(color: Colors.black.withValues(alpha: 0.45)),
          ),
          Center(
            child: ValueListenableBuilder<double?>(
              valueListenable: clip.progress,
              builder: (context, progress, _) {
                final percent =
                    progress == null ? null : (progress * 100).floor();
                return Semantics(
                  label: uploaderText(
                    context,
                    percent == null
                        ? 'กำลังเตรียมคลิป'
                        : 'กำลังเตรียมคลิป $percent%',
                    percent == null
                        ? 'Preparing clip'
                        : 'Preparing clip $percent%',
                  ),
                  child: SizedBox(
                    width: 64,
                    height: 64,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned.fill(
                          child: CircularProgressIndicator(
                            value: progress,
                            strokeWidth: 4,
                            color: Colors.white,
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.25),
                          ),
                        ),
                        if (percent != null)
                          ExcludeSemantics(
                            child: Text(
                              '$percent%',
                              style: const TextStyle(
                                fontSize: AppTheme.fontMicro,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Positioned(
            top: AppTheme.spaceSm,
            left: AppTheme.spaceSm,
            right: AppTheme.spaceSm,
            child: Text(
              clip.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppTheme.fontMicro,
                fontWeight: FontWeight.w700,
                color: Colors.white.withValues(alpha: 0.9),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Dashed placeholder inviting a pick, per the prototype.
  Widget _buildEmpty(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _DashedRRectBorderPainter(
        color: AppTheme.border,
        radius: 18,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.glass,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: AppTheme.mint,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.add_rounded,
                size: 28,
                color: AppTheme.accentCyanInk,
              ),
            ),
            const SizedBox(height: 10),
            UploaderText(
              'เลือกวิดีโอ',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppTheme.fontLabel,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Reels · Shorts\nTikTok',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppTheme.fontMicro,
                height: 1.4,
                color: AppTheme.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Selected clip: green gradient stand-in with a check badge. Every shape
  // can be posted, so the badge never warns about the ratio.
  Widget _buildSelected(BuildContext context) {
    final hasCoverBytes = coverImageBytes?.isNotEmpty == true;
    final hasCoverFile =
        coverImagePath != null && File(coverImagePath!).existsSync();
    final hasCoverImage = hasCoverBytes || hasCoverFile;
    final width = videoWidth;
    final height = videoHeight;
    // A clip that is not 9:16 shows its whole frame on black, the way
    // Facebook and YouTube receive it, instead of a centre crop.
    final letterbox = hasCoverImage &&
        !showsChosenCover &&
        width != null &&
        height != null &&
        !isVerticalNineBySixteen(width: width, height: height);
    final imageFit = letterbox ? BoxFit.contain : BoxFit.cover;

    return Container(
      key: letterbox
          ? const ValueKey('uploader-cover-preview-letterboxed')
          : null,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        color: letterbox ? Colors.black : null,
        gradient: letterbox
            ? null
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF1F3A2C), Color(0xFF0E9F6E)],
              ),
      ),
      child: Stack(
        children: [
          if (hasCoverImage)
            Positioned.fill(
              child: hasCoverBytes
                  ? Image.memory(
                      coverImageBytes!,
                      key: const ValueKey('uploader-cover-preview-image'),
                      fit: imageFit,
                    )
                  : Image.file(
                      File(coverImagePath!),
                      key: const ValueKey('uploader-cover-preview-image'),
                      fit: imageFit,
                    ),
            ),
          Center(
            child: Icon(
              Icons.play_circle_rounded,
              size: 46,
              color: Colors.white.withValues(alpha: 0.92),
            ),
          ),
          Positioned(
              top: AppTheme.spaceSm,
              left: AppTheme.spaceSm,
              right: AppTheme.spaceSm,
              child: Text(
                videoName ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppTheme.fontMicro,
                  fontWeight: FontWeight.w700,
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
            ),
          Positioned(
            bottom: 10,
            left: 10,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.check,
                        key: ValueKey('uploader-video-ratio-ok'),
                        size: 13,
                        color: Colors.white),
                    const SizedBox(width: 4),
                    const UploaderText(
                      'ดูคลิป',
                      style: TextStyle(
                        fontSize: AppTheme.fontMicro,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DashedRRectBorderPainter extends CustomPainter {
  const _DashedRRectBorderPainter({
    required this.color,
    required this.radius,
  })  : dash = 7,
        gap = 6,
        strokeWidth = 1.5;

  final Color color;
  final double radius;
  final double dash;
  final double gap;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      strokeWidth / 2,
      strokeWidth / 2,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = distance + dash;
        canvas.drawPath(
          metric.extractPath(
            distance,
            next > metric.length ? metric.length : next,
          ),
          paint,
        );
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectBorderPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.radius != radius;
  }
}

class _PlatformSelectorSection extends StatelessWidget {
  const _PlatformSelectorSection({
    required this.selectedPlatforms,
    required this.connectedPlatforms,
    required this.unavailableDraftPlatforms,
    required this.isLoadingConnections,
    required this.connectionsErrorMessage,
    required this.platformSettings,
    required this.onPlatformChanged,
    required this.onOpenPlatformSettings,
    required this.onSelectAll,
    required this.onClearAll,
    required this.onOpenConnections,
    required this.onRetryConnections,
    this.onRemoveUnavailable,
    this.unavailableDraftBlocked = false,
    this.connectionsErrorBlocked = false,
    this.unavailableNoticeAnchor,
    this.connectionDisplayNames = const {},
    this.readinessLabels = const {},
    this.durationWarnings = const {},
    this.trimLabels = const {},
    this.trimmablePlatforms = const {},
    this.onTrimPlatform,
    this.onEditTrim,
    this.notes = const {},
    this.validationPlatform,
    this.validationMessage,
    this.validationAnchors = const {},
    this.animate = true,
    this.accountSetSelector,
    this.accountSetHints = const [],
    this.accountSetEmptyMessage,
    this.presetBar,
  });

  final Set<SocialPlatform> selectedPlatforms;

  /// The "post to which account" control, shown above the channels while the
  /// member has more than one usable account set.
  final Widget? accountSetSelector;

  /// Localized lines naming channels the chosen account set has not
  /// connected.
  final List<String> accountSetHints;

  /// Localized line for a chosen account set with no channel connected. It
  /// replaces the status card's second line and the general "supports"
  /// paragraph, so the screen says it once.
  final String? accountSetEmptyMessage;

  /// Saved channel presets, shown above the channel list when present.
  final Widget? presetBar;
  final Set<SocialPlatform> connectedPlatforms;
  final Set<SocialPlatform> unavailableDraftPlatforms;
  final bool isLoadingConnections;
  final String? connectionsErrorMessage;

  /// Next was refused because the channel check failed: the status card is
  /// drawn as the error, so the screen names the failure once.
  final bool connectionsErrorBlocked;
  final PlatformPublishSettings platformSettings;
  final Map<SocialPlatform, String> connectionDisplayNames;
  final Map<SocialPlatform, String> readinessLabels;
  final Map<SocialPlatform, String> durationWarnings;

  /// Localized "trimmed to" line of each channel sent a chosen part.
  final Map<SocialPlatform, String> trimLabels;

  /// Too-long channels without a part, which a tap offers to trim.
  final Set<SocialPlatform> trimmablePlatforms;

  /// Offers trimming for a channel in [trimmablePlatforms]. Null keeps those
  /// rows untappable (trimming unavailable or locked).
  final ValueChanged<SocialPlatform>? onTrimPlatform;

  /// Opens the trimmer for a channel in [trimLabels]. Null hides the action.
  final ValueChanged<SocialPlatform>? onEditTrim;

  /// Quiet per-channel information shown on its row (app-owned Thai copy).
  final Map<SocialPlatform, String> notes;
  final SocialPlatform? validationPlatform;
  final String? validationMessage;
  final Map<SocialPlatform, GlobalKey> validationAnchors;
  final bool animate;
  final void Function(SocialPlatform platform, bool isSelected)
      onPlatformChanged;
  final ValueChanged<SocialPlatform> onOpenPlatformSettings;
  final VoidCallback onSelectAll;
  final VoidCallback onClearAll;
  final VoidCallback onOpenConnections;
  final VoidCallback onRetryConnections;

  /// Drops the draft's unconnected channels from this post. Null hides the
  /// action.
  final VoidCallback? onRemoveUnavailable;

  /// Next was refused because of [unavailableDraftPlatforms]: their notice is
  /// drawn as the error instead of the warning.
  final bool unavailableDraftBlocked;

  /// Lets the screen scroll the unconnected-channels notice into view.
  final GlobalKey? unavailableNoticeAnchor;

  // Short per-platform descriptions from the prototype's connection list.
  static const _subLabels = {
    SocialPlatform.tiktok: 'ส่งคลิปไปแก้ต่อใน TikTok',
    SocialPlatform.youtubeShorts: 'อัปขึ้น YouTube Shorts จากคลิปเดียว',
    SocialPlatform.instagramReels: 'เผยแพร่ Reels ตามบัญชีที่เชื่อม',
    SocialPlatform.facebookReels: 'เลือกเผยแพร่หรือร่างบนเพจ',
    SocialPlatform.shopeeVideo: 'โพสต์วิดีโอขึ้น Shopee Video',
    SocialPlatform.lazadaVideo: 'โพสต์วิดีโอขึ้น Lazada Video',
  };

  @override
  Widget build(BuildContext context) {
    final hasConnectedPlatforms = connectedPlatforms.isNotEmpty;
    final hasConnectionError = connectionsErrorMessage != null;
    final visiblePlatforms = isLoadingConnections || hasConnectionError
        ? <SocialPlatform>[]
        : SocialPlatform.values
            .where(connectedPlatforms.contains)
            .toList(growable: false);
    final unavailableLabels =
        unavailableDraftPlatforms.map((platform) => platform.label);
    final unavailableDraftMessage = isLoadingConnections
        ? channelText(context, 'กำลังตรวจสอบช่องทางที่ฉบับร่างเลือกไว้: ',
                'Checking channels selected in this draft: ') +
            unavailableLabels.join(', ')
        : hasConnectionError
            ? channelText(context, 'ยังตรวจสอบช่องทางที่ฉบับร่างเลือกไว้ไม่ได้: ',
                    'Could not check channels selected in this draft: ') +
                unavailableLabels.join(', ')
            : draftUnavailableChannelsHint(context, unavailableLabels);
    // After Next is refused for these channels the same notice turns into
    // the error, so the screen names the problem once, next to its action.
    final unavailableBlocked = unavailableDraftBlocked &&
        !isLoadingConnections &&
        !hasConnectionError;
    // While the channels cannot be listed, the status card's second line
    // names the draft's channels instead of a notice of their own.
    final draftChannelsInStatus = (isLoadingConnections || hasConnectionError) &&
        unavailableDraftPlatforms.isNotEmpty;
    // After Next is refused for a failed check the status card turns into
    // the error, so the failure is named once, next to its retry.
    final connectionsBlocked = connectionsErrorBlocked &&
        hasConnectionError &&
        !isLoadingConnections;
    final errorColor = Theme.of(context).colorScheme.error;
    final statusColor = connectionsBlocked
        ? errorColor
        : hasConnectedPlatforms
            ? AppTheme.accentCyanInk
            : AppTheme.warning;

    final accountSetSelector = this.accountSetSelector;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (accountSetSelector != null) ...[
          accountSetSelector,
          const SizedBox(height: AppTheme.spaceMd),
        ],
        Semantics(
          button: true,
          liveRegion: connectionsBlocked,
          label: localizeChannelMessage(context, isLoadingConnections
              ? 'กำลังตรวจสอบช่องทาง'
              : hasConnectionError
                  ? 'ตรวจสอบช่องทางไม่ได้ ลองใหม่'
                  : connectedPlatforms.isEmpty
                      ? 'ยังไม่ได้เชื่อมต่อช่องทาง'
                      : 'เชื่อมต่อแล้ว ${connectedPlatforms.length} ช่องทาง'),
          child: PostDeePressFeedback(child: GestureDetector(
            onTap: connectionsErrorMessage != null
                ? onRetryConnections
                : onOpenConnections,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                border: Border.all(
                  color: statusColor.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isLoadingConnections
                        ? Icons.sync_rounded
                        : hasConnectionError
                            ? Icons.cloud_off_rounded
                            : connectedPlatforms.isEmpty
                                ? Icons.link_off_rounded
                                : Icons.check_circle_outline_rounded,
                    color: statusColor,
                    size: 22,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ChannelText(
                          isLoadingConnections
                              ? 'กำลังตรวจสอบช่องทาง...'
                              : connectionsErrorMessage ??
                                  (connectedPlatforms.isEmpty
                                      ? 'ยังไม่ได้เชื่อมต่อช่องทาง'
                                      : 'เชื่อมต่อแล้ว ${connectedPlatforms.length} ช่องทาง'),
                          style: TextStyle(
                            fontSize: AppTheme.fontCaption,
                            fontWeight: FontWeight.w700,
                            color: connectionsBlocked
                                ? errorColor
                                : hasConnectedPlatforms
                                    ? AppTheme.accentCyanInk
                                    : AppTheme.warning,
                          ),
                        ),
                        const SizedBox(height: 1),
                        // The draft line is localized already; ChannelText
                        // leaves text it does not know unchanged.
                        ChannelText(
                          draftChannelsInStatus
                              ? unavailableDraftMessage
                              : isLoadingConnections
                                  ? 'กรุณารอสักครู่'
                                  : hasConnectionError
                                      ? 'ยังตรวจบัญชีที่เชื่อมไว้ไม่ได้ กรุณาลองใหม่ก่อนโพสต์'
                                      : connectedPlatforms.isEmpty
                                          ? accountSetEmptyMessage ??
                                              'เชื่อมต่อบัญชีโซเชียลก่อนเริ่มโพสต์'
                                          : 'เลือกเฉพาะช่องทางที่ต้องการโพสต์รอบนี้',
                          style: TextStyle(
                            fontSize: AppTheme.fontMicro,
                            color: hasConnectedPlatforms
                                ? AppTheme.textSecondary
                                : AppTheme.warning,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    color: statusColor,
                    size: 20,
                  ),
                ],
              ),
            ),
          )),
        ),
        if (!isLoadingConnections &&
            !hasConnectionError &&
            !hasConnectedPlatforms &&
            accountSetEmptyMessage == null) ...[
          const SizedBox(height: AppTheme.spaceMd),
          ChannelText(
              'รองรับ TikTok, YouTube Shorts, Instagram Reels และ Facebook Reels '
              'เชื่อมอย่างน้อย 1 ช่องทางเพื่อโพสต์คลิปนี้',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppTheme.textSecondary)),
        ],
        if (hasConnectionError) ...[
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const ValueKey('uploader-retry-connections'),
              onPressed: isLoadingConnections ? null : onRetryConnections,
              icon: const Icon(Icons.refresh),
              label: const ChannelText('ลองใหม่'),
            ),
          ),
        ],
        if (!hasConnectionError && hasConnectedPlatforms)
          Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: const ValueKey('uploader-refresh-publishing-readiness'),
                onPressed: isLoadingConnections ? null : onRetryConnections,
                icon: const Icon(Icons.refresh, size: 17),
                label: const ChannelText('ตรวจอีกครั้ง'),
              )),
        if (unavailableDraftPlatforms.isNotEmpty && !draftChannelsInStatus) ...[
          const SizedBox(height: 8),
          KeyedSubtree(
            key: unavailableNoticeAnchor,
            child: unavailableBlocked
                ? Semantics(
                    liveRegion: true,
                    child: PostDeeNotice(
                      key: const ValueKey('uploader-draft-unavailable-notice'),
                      message: localizeChannelMessage(context,
                          draftUnavailableChannelsMessage(unavailableLabels)),
                      color: Theme.of(context).colorScheme.error,
                      icon: Icons.error_outline,
                    ))
                : PostDeeNotice(
                    key: const ValueKey('uploader-draft-unavailable-notice'),
                    message: unavailableDraftMessage,
                    color: AppTheme.warning,
                    icon: Icons.link_off_rounded,
                  ),
          ),
          if (onRemoveUnavailable != null &&
              !isLoadingConnections &&
              !hasConnectionError)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const ValueKey('uploader-remove-unavailable-channels'),
                onPressed: onRemoveUnavailable,
                child: const ChannelText('เอาออกจากโพสต์นี้'),
              ),
            ),
        ],
        if (visiblePlatforms.isNotEmpty) ...[
          if (presetBar case final bar?) ...[
            const SizedBox(height: 8),
            bar,
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.end,
            children: [
              TextButton(
                key: const ValueKey('uploader-select-all-platforms'),
                onPressed: !visiblePlatforms.any((platform) =>
                        !selectedPlatforms.contains(platform) &&
                        !durationWarnings.containsKey(platform))
                    ? null
                    : onSelectAll,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                ),
                child: ChannelText(durationWarnings.isEmpty
                    ? 'เลือกทั้งหมด'
                    : 'เลือกทั้งหมดที่รับคลิปนี้ได้'),
              ),
              TextButton(
                key: const ValueKey('uploader-clear-all-platforms'),
                onPressed: selectedPlatforms.isEmpty ? null : onClearAll,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                ),
                child: const ChannelText('ล้างทั้งหมด'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: AppTheme.glass,
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              border: Border.all(color: AppTheme.border),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF122018).withValues(alpha: 0.04),
                  blurRadius: 2,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: Column(
              children: [
                for (var index = 0;
                    index < visiblePlatforms.length;
                    index += 1) ...[
                  if (index > 0) Divider(height: 1, color: AppTheme.borderSoft),
                  _PlatformRow(
                    key: ValueKey(
                        'uploader-platform-row-${visiblePlatforms[index].apiValue}'),
                    platform: visiblePlatforms[index],
                    subLabel: _subLabels[visiblePlatforms[index]] ?? '',
                    connectionDisplayName:
                        connectionDisplayNames[visiblePlatforms[index]],
                    readinessLabel: readinessLabels[visiblePlatforms[index]],
                    blockedReason: durationWarnings[visiblePlatforms[index]],
                    trimLabel: trimLabels[visiblePlatforms[index]],
                    onTrim: _trimAction(visiblePlatforms[index]),
                    onEditTrim: onEditTrim == null ||
                            !trimLabels.containsKey(visiblePlatforms[index])
                        ? null
                        : () => onEditTrim!(visiblePlatforms[index]),
                    note: notes[visiblePlatforms[index]],
                    animate: animate,
                    isSelected: selectedPlatforms.contains(
                      visiblePlatforms[index],
                    ),
                    settingsSummary: _settingsSummary(
                      visiblePlatforms[index],
                      platformSettings,
                    ),
                    onOpenSettings: () =>
                        onOpenPlatformSettings(visiblePlatforms[index]),
                    onChanged: (next) => onPlatformChanged(
                      visiblePlatforms[index],
                      next,
                    ),
                    validationMessage:
                        validationPlatform == visiblePlatforms[index]
                            ? validationMessage
                            : null,
                    validationAnchor:
                        validationAnchors[visiblePlatforms[index]],
                  ),
                ],
              ],
            ),
          ),
        ],
        if (accountSetHints.isNotEmpty) ...[
          const SizedBox(height: AppTheme.spaceSm),
          for (final hint in accountSetHints)
            PostDeeNotice(
              key: ValueKey('uploader-account-set-hint-$hint'),
              message: hint,
              icon: Icons.link_off_rounded,
              subtle: true,
            ),
        ],
      ],
    );
  }

  /// Only a too-long channel without a part is offered trimming; a channel
  /// blocked for another reason (too short) stays untappable.
  VoidCallback? _trimAction(SocialPlatform platform) {
    final trim = onTrimPlatform;
    if (trim == null ||
        !trimmablePlatforms.contains(platform) ||
        !durationWarnings.containsKey(platform)) {
      return null;
    }
    return () => trim(platform);
  }

  String _settingsSummary(
    SocialPlatform platform,
    PlatformPublishSettings settings,
  ) {
    switch (platform) {
      case SocialPlatform.tiktok:
        return settings.tiktokPublishMode == TikTokPublishMode.inboxDraft
            ? 'ร่างใน TikTok'
            : settings.canSubmit(platform)
                ? 'โพสต์ตรง · ${tikTokPrivacyLabel(settings.tiktokPrivacyLevel!)}'
                : 'ต้องตั้งค่าโพสต์ตรง';
      case SocialPlatform.youtubeShorts:
        if (!settings.canSubmit(platform)) return 'ต้องตั้งค่า';
        return switch (settings.youtubeVisibility) {
          YouTubeVisibility.private => 'ส่วนตัว · พร้อม',
          YouTubeVisibility.unlisted => 'ไม่เป็นสาธารณะ · พร้อม',
          YouTubeVisibility.public => 'สาธารณะ · พร้อม',
        };
      case SocialPlatform.instagramReels:
        return settings.instagramShareToFeed ? 'แชร์ในฟีด' : 'ไม่แชร์ในฟีด';
      case SocialPlatform.facebookReels:
        return switch (settings.facebookPublishMode) {
          FacebookPublishMode.publish => 'เผยแพร่บนเพจ',
          FacebookPublishMode.pageDraft => 'ร่างบนเพจ',
          null => 'ต้องตั้งค่า',
        };
      case SocialPlatform.shopeeVideo:
      case SocialPlatform.lazadaVideo:
        return 'ยังไม่รองรับ';
    }
  }
}

class _PlatformRow extends StatelessWidget {
  const _PlatformRow({
    super.key,
    required this.platform,
    required this.subLabel,
    required this.isSelected,
    required this.settingsSummary,
    required this.onChanged,
    required this.onOpenSettings,
    this.connectionDisplayName,
    this.readinessLabel,
    this.blockedReason,
    this.trimLabel,
    this.onTrim,
    this.onEditTrim,
    this.note,
    this.validationMessage,
    this.validationAnchor,
    this.animate = true,
  });

  final SocialPlatform platform;
  final String subLabel;
  final bool isSelected;
  final String settingsSummary;
  final ValueChanged<bool> onChanged;
  final VoidCallback onOpenSettings;
  final String? connectionDisplayName;
  final String? readinessLabel;
  final String? blockedReason;

  /// Localized "trimmed to" line when the channel is sent a chosen part.
  final String? trimLabel;

  /// Offers trimming while the channel is too long ([blockedReason]); null
  /// keeps the blocked row untappable.
  final VoidCallback? onTrim;

  /// Opens the trimmer for the channel's part; null hides the action.
  final VoidCallback? onEditTrim;
  final String? note;

  /// Why Next stopped at this channel's settings. It is drawn as the settings
  /// button's error, inside the selected row's tint, so the step has one
  /// way to fix it.
  final String? validationMessage;

  /// Lets the screen scroll [validationMessage] into view.
  final GlobalKey? validationAnchor;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final identity = connectionDisplayName?.trim();
    final trimmable = blockedReason != null && !isSelected && onTrim != null;
    final trimHint = trimmable
        ? keepWordsTogether(
            trimText(context, 'แตะเพื่อตัดให้พอดี', 'Tap to trim to fit'))
        : null;
    final validation = isSelected ? validationMessage : null;
    return Semantics(
      label: publishReviewPlatformLabel(platform),
      hint: [
        localizeUploaderMessage(context, blockedReason ?? subLabel),
        if (trimHint != null) trimHint,
      ].join(' · '),
      button: true,
      enabled: blockedReason == null || isSelected || trimmable,
      selected: isSelected,
      child: _UploaderDecorationTransition(
        animate: animate,
        duration: PostDeeMotion.stateChange,
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.accent.withValues(alpha: 0.10)
              : Colors.transparent,
        ),
        child: Column(
          children: [
            PostDeePressFeedback(
              enabled: _uploaderMotionAllowed(context, animate),
              child: InkWell(
                key: ValueKey('uploader-platform-${platform.apiValue}'),
                onTap: blockedReason != null && !isSelected
                    ? onTrim
                    : () => onChanged(!isSelected),
                child: UploaderChannelTapArea(child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      SocialPlatformLogo(platform: platform, size: 36),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              publishReviewPlatformLabel(platform),
                              style: TextStyle(
                                fontSize: AppTheme.fontLabel,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              identity == null || identity.isEmpty
                                  ? localizeChannelMessage(context, 'ยังอ่านชื่อบัญชีไม่ได้')
                                  : identity,
                              key: ValueKey(
                                  'uploader-platform-account-${platform.apiValue}'),
                              style: TextStyle(
                                fontSize: AppTheme.fontCaption,
                                color: identity == null || identity.isEmpty
                                    ? Theme.of(context).colorScheme.error
                                    : AppTheme.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 3),
                            ChannelText(
                                blockedReason == null || trimmable
                                    ? settingsSummary
                                    : 'โพสต์ช่องทางนี้ไม่ได้',
                                style: TextStyle(
                                    fontSize: AppTheme.fontMicro,
                                    color: AppTheme.textSecondary)),
                            if (trimLabel case final label?) ...[
                              const SizedBox(height: 3),
                              Text(label,
                                  key: ValueKey(
                                      'uploader-platform-trim-${platform.apiValue}'),
                                  style: TextStyle(
                                      fontSize: AppTheme.fontCaption,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.accentCyanInk)),
                            ],
                            if (readinessLabel != null) ...[
                              const SizedBox(height: 3),
                              UploaderText(readinessLabel!,
                                  key: ValueKey(
                                      'uploader-channel-readiness-${platform.apiValue}'),
                                  style: TextStyle(
                                      fontSize: AppTheme.fontMicro,
                                      color: AppTheme.textSecondary)),
                            ],
                            if (note != null) ...[
                              const SizedBox(height: 3),
                              ChannelText(note!,
                                  key: ValueKey(
                                      'uploader-platform-note-${platform.apiValue}'),
                                  style: TextStyle(
                                      fontSize: AppTheme.fontMicro,
                                      color: AppTheme.textSecondary)),
                            ],
                            if (blockedReason != null) ...[
                              const SizedBox(height: 4),
                              Semantics(
                                liveRegion: true,
                                child: UploaderText(blockedReason!,
                                    key: ValueKey('uploader-platform-duration-${platform.apiValue}'),
                                    style: TextStyle(
                                        fontSize: AppTheme.fontCaption,
                                        color: Theme.of(context).colorScheme.error)),
                              ),
                            ],
                            if (trimHint != null) ...[
                              const SizedBox(height: 3),
                              Text(trimHint,
                                  key: ValueKey(
                                      'uploader-platform-trim-hint-${platform.apiValue}'),
                                  style: TextStyle(
                                      fontSize: AppTheme.fontCaption,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.accentCyanInk)),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      ExcludeSemantics(
                        child: UploaderChannelTileMark(
                            selected: isSelected,
                            animate: animate,
                            icon: isSelected
                                ? Icons.check_circle_rounded
                                : trimmable
                                    ? Icons.content_cut_rounded
                                    : blockedReason != null
                                        ? Icons.block_rounded
                                        : Icons.radio_button_unchecked_rounded,
                            color: isSelected
                                ? AppTheme.accentCyanInk
                                : AppTheme.textMuted,
                            size: 24),
                      ),
                    ],
                  ),
                )),
              ),
            ),
            if (trimLabel != null && onEditTrim != null)
              Padding(
                padding: EdgeInsets.fromLTRB(54, 0, 12, isSelected ? 0 : 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: ValueKey(
                        'uploader-platform-trim-edit-${platform.apiValue}'),
                    onPressed: onEditTrim,
                    icon: const Icon(Icons.content_cut_rounded, size: 17),
                    label: PostDeeOneLine(
                        child: Text(trimText(context, 'แก้ช่วง', 'Edit trim'))),
                  ),
                ),
              ),
            if (isSelected)
              Padding(
                padding: const EdgeInsets.fromLTRB(62, 0, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PostDeePressFeedback(
                      enabled: _uploaderMotionAllowed(context, animate),
                      child: OutlinedButton(
                        key: ValueKey(
                          'uploader-platform-settings-${platform.apiValue}',
                        ),
                        onPressed: onOpenSettings,
                        style: OutlinedButton.styleFrom(
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          side: validation == null
                              ? null
                              : BorderSide(color: AppTheme.danger),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: ChannelText(
                                'ตั้งค่าช่องทาง',
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(Icons.tune_rounded, size: 17),
                          ],
                        ),
                      ),
                    ),
                    if (validation != null) ...[
                      const SizedBox(height: AppTheme.spaceXs),
                      KeyedSubtree(
                        key: validationAnchor,
                        child: Semantics(
                          key: ValueKey(
                              'uploader-platform-validation-${platform.apiValue}'),
                          liveRegion: true,
                          child: UploaderText(validation,
                              style: TextStyle(
                                  fontSize: AppTheme.fontCaption,
                                  color: AppTheme.danger)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PlatformSettingsSheet extends StatefulWidget {
  const _PlatformSettingsSheet({
    required this.platform,
    required this.initialSettings,
    required this.caption,
    this.connection,
    this.coverResult,
    this.memoryMessage,
    this.isCurrent,
  });

  final SocialPlatform platform;
  final PlatformPublishSettings initialSettings;
  final String caption;
  final SocialConnectionResult? connection;
  final CoverEditorResult? coverResult;
  final String? memoryMessage;
  final bool Function()? isCurrent;

  @override
  State<_PlatformSettingsSheet> createState() => _PlatformSettingsSheetState();
}

class _PlatformSettingsSheetState extends State<_PlatformSettingsSheet> {
  late PlatformPublishSettings _settings;
  late final TextEditingController _youtubeTitleController;
  late bool _isEditingYoutubeTitle;
  late bool _hasCustomYoutubeTitle;

  /// Only an explicit `pageDraftEnabled: false` hides the Page-draft choice.
  bool get _pageDraftAvailable => widget.connection?.pageDraftEnabled ?? true;

  @override
  void initState() {
    super.initState();
    _settings = widget.platform == SocialPlatform.facebookReels &&
            !_pageDraftAvailable &&
            widget.initialSettings.facebookPublishMode ==
                FacebookPublishMode.pageDraft
        ? widget.initialSettings
            .copyWith(facebookPublishMode: FacebookPublishMode.publish)
        : widget.initialSettings;
    _youtubeTitleController = TextEditingController(
      text: widget.initialSettings.youtubeTitle,
    );
    _hasCustomYoutubeTitle =
        widget.initialSettings.youtubeTitle.trim().isNotEmpty;
    _isEditingYoutubeTitle = _hasCustomYoutubeTitle;
  }

  @override
  void dispose() {
    _youtubeTitleController.dispose();
    super.dispose();
  }

  PlatformPublishSettings get _currentSettings => _settings.copyWith(
        youtubeTitle:
            _hasCustomYoutubeTitle ? _youtubeTitleController.text.trim() : '',
      );

  @override
  Widget build(BuildContext context) {
    final current = _currentSettings;
    final resolved = current.resolvedForCaption(widget.caption);
    final displayName = widget.connection == null
        ? ''
        : (widget.connection!.displayName?.trim().isNotEmpty == true
            ? widget.connection!.displayName!.trim()
            : widget.connection!.externalAccountId?.trim() ?? '');
    final currentIntent = widget.isCurrent?.call() ?? true;
    final canSave = currentIntent && resolved.canSubmit(widget.platform);

    return PlatformSettingsScaffold(
      platform: widget.platform,
      displayName: displayName,
      memoryMessage: widget.memoryMessage,
      onSave: canSave ? () => Navigator.of(context).pop(current) : null,
      validationMessage: widget.platform == SocialPlatform.youtubeShorts
          ? resolved.youtubeValidationMessage
          : widget.platform == SocialPlatform.facebookReels && !canSave
              ? (_pageDraftAvailable
                  ? 'เลือกเผยแพร่หรือเก็บเป็นร่างบนเพจก่อนบันทึก'
                  : 'เลือกเผยแพร่บนเพจก่อนบันทึก')
              : null,
      child: _buildSettings(current),
    );
  }

  Widget _buildSettings(PlatformPublishSettings current) {
    final youtubeTitle =
        current.resolvedForCaption(widget.caption).youtubeTitle.trim();
    // The preview shows AI's title, and clearing a typed title returns to it.
    final showsAiTitle = current.usesAiYoutubeTitle(widget.caption);
    final automaticIsAi = current
        .copyWith(youtubeTitle: '')
        .usesAiYoutubeTitle(widget.caption);
    final quietStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        );
    switch (widget.platform) {
      case SocialPlatform.tiktok:
        throw StateError('TikTok uses the creator publishing options sheet');
      case SocialPlatform.youtubeShorts:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PlatformSettingsSection(
                title: 'ข้อมูลวิดีโอ',
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const ChannelText('ชื่อที่จะปรากฏบน YouTube Shorts'),
                      const SizedBox(height: 6),
                      Text(
                        youtubeTitle.isEmpty
                            ? localizeChannelMessage(
                                context, 'เพิ่มแคปชั่นหรือชื่อคลิป YouTube')
                            : youtubeTitle,
                        key: const ValueKey('uploader-youtube-title-preview'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      if (showsAiTitle) ...[
                        const SizedBox(height: 2),
                        ChannelText('AI ตั้งชื่อนี้จากคลิป',
                            key: const ValueKey(
                                'uploader-youtube-title-ai-note'),
                            style: quietStyle),
                      ],
                      const SizedBox(height: 6),
                      const ChannelText(
                          'แคปชั่นฉบับเต็มและแฮชแท็กจะใช้เป็นคำอธิบาย'),
                      if (!_isEditingYoutubeTitle)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            key: const ValueKey('uploader-youtube-title-edit'),
                            onPressed: () => setState(() {
                              _youtubeTitleController.text = youtubeTitle;
                              _isEditingYoutubeTitle = true;
                            }),
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            label: const ChannelText('ปรับชื่อเฉพาะ YouTube'),
                          ),
                        ),
                      if (_isEditingYoutubeTitle) ...[
                        const SizedBox(height: 10),
                        TextField(
                          key: const ValueKey('uploader-youtube-title'),
                          controller: _youtubeTitleController,
                          onChanged: (value) => setState(() {
                            _hasCustomYoutubeTitle = value.trim().isNotEmpty;
                          }),
                          decoration: InputDecoration(
                            labelText: localizeChannelMessage(
                                context, 'ชื่อวิดีโอ YouTube'),
                            helper: ChannelText(
                                automaticIsAi
                                    ? 'เว้นว่างเพื่อใช้ชื่อที่ AI ตั้ง'
                                    : 'เว้นว่างเพื่อใช้ชื่อจากแคปชั่น',
                                style: quietStyle),
                            counterText:
                                '${_youtubeTitleController.text.trim().runes.length}/100',
                            error: _hasCustomYoutubeTitle &&
                                    (youtubeTitle.runes.length > 100 ||
                                        youtubeTitle.contains('<') ||
                                        youtubeTitle.contains('>'))
                                ? const ChannelText(
                                    'ชื่อ YouTube ต้องไม่เกิน 100 ตัวอักษร และห้ามมี < หรือ >')
                                : null,
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            key: const ValueKey('uploader-youtube-title-reset'),
                            onPressed: () => setState(() {
                              FocusScope.of(context).unfocus();
                              _youtubeTitleController.clear();
                              _hasCustomYoutubeTitle = false;
                              _isEditingYoutubeTitle = false;
                            }),
                            child: ChannelText(automaticIsAi
                                ? 'ใช้ชื่อที่ AI ตั้ง'
                                : 'ใช้ชื่อจากแคปชั่น'),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      DropdownButtonFormField<YouTubeVisibility>(
                        isExpanded: true,
                        key: const ValueKey('uploader-youtube-visibility'),
                        initialValue: current.youtubeVisibility,
                        decoration: InputDecoration(
                            labelText: localizeChannelMessage(
                                context, 'ใครดูได้')),
                        items: const [
                          DropdownMenuItem(
                            value: YouTubeVisibility.private,
                            child: ChannelText('ส่วนตัว (Private)'),
                          ),
                          DropdownMenuItem(
                            value: YouTubeVisibility.unlisted,
                            child: ChannelText('ไม่เป็นสาธารณะ (Unlisted)'),
                          ),
                          DropdownMenuItem(
                            value: YouTubeVisibility.public,
                            child: ChannelText('สาธารณะ (Public)'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() => _settings = current.copyWith(
                                youtubeVisibility: value,
                              ));
                        },
                      ),
                      const SizedBox(height: AppTheme.spaceSm),
                      Text(
                        channelText(context,
                            switch (current.youtubeVisibility) {
                              YouTubeVisibility.private =>
                                'เฉพาะคุณและคนที่คุณเลือกแชร์ให้เท่านั้นที่ดูได้',
                              YouTubeVisibility.unlisted =>
                                'ทุกคนที่มีลิงก์ดูได้ และส่งลิงก์ต่อได้',
                              YouTubeVisibility.public =>
                                'ทุกคนดูได้ และอาจพบวิดีโอนี้ในการค้นหาหรือหน้าแนะนำ',
                            },
                            switch (current.youtubeVisibility) {
                              YouTubeVisibility.private =>
                                'Only you and people you explicitly share with can watch this video.',
                              YouTubeVisibility.unlisted =>
                                'Anyone with the link can watch and share the link.',
                              YouTubeVisibility.public =>
                                'Anyone can watch. This video may appear in search or recommendations.',
                            }),
                        key: const ValueKey('uploader-youtube-visibility-help'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (current.youtubeVisibility !=
                          YouTubeVisibility.private) ...[
                        const SizedBox(height: 8),
                        ChannelText(
                          'การมองเห็นจริงขึ้นอยู่กับสถานะวิดีโอและบัญชี YouTube '
                          'กรุณาตรวจผลหลังเผยแพร่',
                          style: TextStyle(
                              color: AppTheme.textMuted, fontSize: AppTheme.fontCaption),
                        ),
                      ],
                    ])),
            const SizedBox(height: 12),
            PlatformSettingsSection(
                title: 'ผู้ชมและเนื้อหา',
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _BinarySettingRow(
                        title: 'วิดีโอนี้ทำมาเพื่อเด็กหรือไม่?',
                        value: current.youtubeMadeForKids,
                        yesKey: const ValueKey(
                            'uploader-youtube-made-for-kids-yes'),
                        noKey:
                            const ValueKey('uploader-youtube-made-for-kids-no'),
                        onChanged: (value) => setState(
                          () => _settings =
                              current.copyWith(youtubeMadeForKids: value),
                        ),
                      ),
                      ChannelText(
                          'พิจารณาว่าเด็กเป็นกลุ่มผู้ชมเป้าหมาย ไม่ใช่เพียงเด็กดูได้',
                          style: TextStyle(
                              fontSize: AppTheme.fontCaption, color: AppTheme.textMuted)),
                      const SizedBox(height: 16),
                      _BinarySettingRow(
                        title:
                            'คลิปนี้มีภาพหรือเสียงที่ทำด้วย AI ให้ดูเหมือนจริงไหม?',
                        value: current.youtubeContainsSyntheticMedia,
                        yesKey:
                            const ValueKey('uploader-youtube-synthetic-yes'),
                        noKey: const ValueKey('uploader-youtube-synthetic-no'),
                        onChanged: (value) => setState(
                          () => _settings = current.copyWith(
                            youtubeContainsSyntheticMedia: value,
                          ),
                        ),
                      ),
                      ChannelText(
                          'หมายถึงภาพหรือเสียงที่ AI สร้างหรือดัดแปลงให้ดูเหมือนจริง '
                          'ใช้ AI ช่วยเขียนแคปชั่นอย่างเดียวไม่นับ',
                          key: const ValueKey('uploader-youtube-synthetic-help'),
                          style: TextStyle(
                              fontSize: AppTheme.fontCaption, color: AppTheme.textMuted)),
                    ])),
          ],
        );
      case SocialPlatform.instagramReels:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PlatformSettingsSection(
                title: 'การเผยแพร่ Reels',
                description: 'โพสต์ไปยังบัญชีที่แสดงด้านบน · ตั้งให้เป็นส่วนตัวเฉพาะคลิปนี้ไม่ได้ '
                    'คนที่เห็นบัญชีนี้จะเห็นคลิป',
                child: SwitchListTile(
                  key: const ValueKey('uploader-instagram-share-to-feed'),
                  contentPadding: EdgeInsets.zero,
                  value: current.instagramShareToFeed,
                  onChanged: (value) => setState(
                    () => _settings = current.copyWith(
                      instagramShareToFeed: value,
                    ),
                  ),
                  title: const ChannelText('แชร์ Reels ไปยังฟีด'),
                  subtitle: const ChannelText('ปิดเพื่อแสดงเฉพาะใน Reels'),
                )),
            const SizedBox(height: 12),
            _buildCoverSummary(),
            const SizedBox(height: 12),
            _buildAiDeclaration(current),
          ],
        );
      case SocialPlatform.facebookReels:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PlatformSettingsSection(
                title: 'วิธีเผยแพร่บนเพจ',
                description:
                    'ส่งเป็น Facebook Reels ไปยังเพจที่แสดงด้านบน',
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _SettingsChoiceButton(
                        key: const ValueKey('uploader-facebook-publish'),
                        label: 'เผยแพร่บนเพจ',
                        isSelected: current.facebookPublishMode ==
                            FacebookPublishMode.publish,
                        onPressed: () => setState(
                          () => _settings = current.copyWith(
                            facebookPublishMode: FacebookPublishMode.publish,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (_pageDraftAvailable)
                        _SettingsChoiceButton(
                          key: const ValueKey('uploader-facebook-page-draft'),
                          label: 'เก็บเป็นร่างบนเพจ',
                          subtitle: 'คลิปจะถูกส่งไปเพจ Facebook จริง และใช้เครดิตโพสต์ · '
                              'เปิด Facebook เพื่อเผยแพร่ต่อ · ไม่ใช่ฉบับร่างใน PostDee',
                          isSelected: current.facebookPublishMode ==
                              FacebookPublishMode.pageDraft,
                          onPressed: () => setState(
                            () => _settings = current.copyWith(
                              facebookPublishMode:
                                  FacebookPublishMode.pageDraft,
                            ),
                          ),
                        )
                      else
                        // Why the draft choice is missing.
                        ChannelText(facebookPageDraftClosedMessage,
                            key: const ValueKey(
                                'uploader-facebook-page-draft-closed'),
                            style: TextStyle(
                                fontSize: AppTheme.fontCaption,
                                color: AppTheme.textMuted)),
                    ])),
            const SizedBox(height: 12),
            _buildCoverSummary(),
            const SizedBox(height: 12),
            _buildAiDeclaration(current),
          ],
        );
      case SocialPlatform.shopeeVideo:
      case SocialPlatform.lazadaVideo:
        return const ChannelText('ช่องทางนี้ยังไม่รองรับการโพสต์');
    }
  }

  Widget _buildAiDeclaration(PlatformPublishSettings current) {
    final instagram = widget.platform == SocialPlatform.instagramReels;
    final value = instagram
        ? current.instagramIsAiGenerated
        : current.facebookIsAiGenerated;
    final prefix = instagram ? 'instagram' : 'facebook';
    void change(bool? next) => setState(() => _settings = instagram
        ? current.copyWith(instagramIsAiGenerated: next)
        : current.copyWith(facebookIsAiGenerated: next));
    return PlatformSettingsSection(
      title: 'การเปิดเผยเนื้อหา AI',
      description: 'หมายถึงภาพหรือเสียงในวิดีโอที่สร้างด้วย AI '
          'ใช้ AI ช่วยเขียนแคปชั่นอย่างเดียวไม่นับ',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _BinarySettingRow(
          title: 'วิดีโอนี้มีภาพหรือเสียงที่สร้างด้วย AI หรือไม่?',
          value: value,
          yesKey: ValueKey('uploader-$prefix-ai-yes'),
          noKey: ValueKey('uploader-$prefix-ai-no'),
          onChanged: change,
        ),
        const SizedBox(height: 8),
        if (value == null)
          ChannelText('ยังไม่ระบุ (ไม่บังคับ)',
              style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary))
        else
          Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                  key: ValueKey('uploader-$prefix-ai-clear'),
                  onPressed: () => change(null),
                  child: const ChannelText('ล้างคำตอบ'))),
      ]),
    );
  }

  Widget _buildCoverSummary() {
    final cover = widget.coverResult;
    final imageFallback = ColoredBox(
        color: AppTheme.borderSoft,
        child: Icon(Icons.image_outlined, color: AppTheme.textMuted));
    return PlatformSettingsSection(
      title: 'หน้าปก',
      description: 'เปลี่ยนหน้าปกได้ในขั้นตอน “เลือกคลิป”',
      child: cover == null
          ? const ChannelText(
              'ยังไม่ได้เลือกหน้าปก · ช่องทางนี้จะเลือกภาพจากคลิปให้เอง')
          : Row(children: [
              ClipRRect(
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  child: SizedBox(
                      width: 48,
                      height: 72,
                      child: cover.imageBytes != null
                          ? Image.memory(cover.imageBytes!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => imageFallback)
                          : Image.file(cover.imageFile,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => imageFallback))),
              const SizedBox(width: 12),
              Expanded(
                  child: cover.sourceKind == CoverSourceKind.videoFrame
                      ? Text(channelText(
                          context,
                          'ใช้หน้าปกที่เลือกจากวิดีโอ '
                          'วินาทีที่ ${(cover.coverFrameTimeMs / 1000).toStringAsFixed(1)}',
                          'Using the selected video frame at '
                          '${(cover.coverFrameTimeMs / 1000).toStringAsFixed(1)} seconds'))
                      : const ChannelText('ใช้หน้าปกที่เลือกไว้')),
            ]),
    );
  }
}

class _BinarySettingRow extends StatelessWidget {
  const _BinarySettingRow({
    required this.title,
    required this.value,
    required this.yesKey,
    required this.noKey,
    required this.onChanged,
  });

  final String title;
  final bool? value;
  final Key yesKey;
  final Key noKey;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ChannelText(
          title,
          style: TextStyle(
            color: AppTheme.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _SettingsChoiceButton(
                key: yesKey,
                label: 'ใช่',
                isSelected: value == true,
                onPressed: () => onChanged(true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SettingsChoiceButton(
                key: noKey,
                label: 'ไม่ใช่',
                isSelected: value == false,
                onPressed: () => onChanged(false),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SettingsChoiceButton extends StatelessWidget {
  const _SettingsChoiceButton({
    super.key,
    required this.label,
    required this.isSelected,
    required this.onPressed,
    this.subtitle,
  });

  final String label;
  final String? subtitle;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return PostDeePressFeedback(child: OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        alignment: Alignment.centerLeft,
        backgroundColor:
            isSelected ? AppTheme.accent.withValues(alpha: 0.10) : null,
        side: BorderSide(
          color: isSelected ? AppTheme.accent : AppTheme.border,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
      child: Row(
        children: [
          Icon(
            isSelected
                ? Icons.radio_button_checked_rounded
                : Icons.radio_button_off_rounded,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ChannelText(label),
                if (subtitle != null)
                  ChannelText(
                    subtitle!,
                    style: TextStyle(
                      color: AppTheme.textMuted,
                      fontSize: AppTheme.fontMicro,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ));
  }
}

class _CaptionInstructionsField extends StatelessWidget {
  const _CaptionInstructionsField({
    required this.controller,
    required this.readOnly,
    required this.hint,
  });

  final TextEditingController controller;
  final bool readOnly;
  final String hint;

  @override
  Widget build(BuildContext context) {
    const label = 'บอก AI เพิ่มเติม (ถ้ามี)';
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 20;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (largeText) ...[
          CaptionText(label, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 6),
        ],
        Semantics(
          key: const ValueKey('uploader-ai-guidance-input'),
          label: largeText ? localizeCaptionMessage(context, label) : null,
          child: TextField(
            key: const ValueKey('uploader-ai-guidance-field'),
            controller: controller,
            readOnly: readOnly,
            minLines: 2,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: largeText
                  ? null
                  : localizeCaptionMessage(context, label),
              hintText: localizeCaptionMessage(context, hint),
            ),
          ),
        ),
      ],
    );
  }
}

class _CaptionWritingStyleSheet extends StatefulWidget {
  const _CaptionWritingStyleSheet({
    required this.profile,
    required this.onSave,
    this.initialGuidance,
    this.subtitle,
  });

  final CaptionWritingStyleProfile profile;

  /// Which saved style this is, already in the interface language
  /// ("ใช้กับแคปชั่นภาษา: ตามคลิป"): each account set and caption language
  /// keeps its own.
  final String? subtitle;
  final Future<bool> Function(CaptionWritingStyleProfile, String?) onSave;
  final String? initialGuidance;

  @override
  State<_CaptionWritingStyleSheet> createState() =>
      _CaptionWritingStyleSheetState();
}

class _CaptionWritingStyleSheetState extends State<_CaptionWritingStyleSheet> {
  late CaptionWritingStyleProfile _profile = widget.profile;
  // The profile as last saved. Deleting examples saves from here, so staged
  // tone, length and remember choices wait for Save or Cancel.
  late CaptionWritingStyleProfile _saved = widget.profile;
  late final TextEditingController _guidanceController =
      TextEditingController(text: widget.initialGuidance);
  final TextEditingController _exampleController = TextEditingController();
  bool _addingExample = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _guidanceController.dispose();
    _exampleController.dispose();
    super.dispose();
  }

  /// Adds a caption the seller pasted, after the same cleaning learned
  /// examples get, and keeps the sheet open.
  Future<void> _addExample() async {
    // An empty box has nothing to explain; only cleaned-away text does.
    if (_exampleController.text.trim().isEmpty) return;
    final text = cleanCaptionStyleExample(_exampleController.text);
    if (text.isEmpty) {
      setState(() => _error = 'ไม่มีข้อความที่ใช้เป็นตัวอย่างได้ '
          'หลังตัดแฮชแท็ก ลิงก์ อีเมล และเบอร์โทรออก');
      return;
    }
    final profile = _saved.withAddedExample(text);
    if (_saved.style.examples.contains(profile.style.examples.first)) {
      setState(() => _error = 'มีตัวอย่างนี้อยู่แล้ว');
      return;
    }
    await _save(examplesOnly: profile);
    if (!mounted || !identical(_saved, profile)) return;
    setState(() {
      _addingExample = false;
      _exampleController.clear();
    });
  }

  List<Widget> _addExampleControls(BuildContext context, int count) {
    if (count >= 3) {
      final allPinned = _profile.style.pinnedExamples.length >= 3;
      return [
        PostDeeNotice(
          key: ValueKey(allPinned
              ? 'uploader-ai-style-examples-all-pinned'
              : 'uploader-ai-style-examples-full'),
          subtle: true,
          icon: Icons.info_outline,
          message: localizeCaptionMessage(
              context,
              allPinned
                  ? 'ปักหมุดครบ 3 อันแล้ว ระบบจะไม่จำข้อความใหม่จนกว่าจะเลิกปักหมุด'
                  : 'เก็บได้สูงสุด 3 ตัวอย่าง ลบตัวอย่างเดิมก่อนเพิ่มใหม่'),
        ),
      ];
    }
    if (!_addingExample) {
      return [
        TextButton.icon(
          key: const ValueKey('uploader-ai-style-example-open'),
          onPressed:
              _saving ? null : () => setState(() => _addingExample = true),
          icon: const Icon(Icons.add),
          label: const CaptionText('เพิ่มตัวอย่างของฉัน'),
        ),
      ];
    }
    return [
      TextField(
        key: const ValueKey('uploader-ai-style-example-field'),
        controller: _exampleController,
        readOnly: _saving,
        autofocus: true,
        // An example keeps at most 500 letters; room for the hashtags and
        // links that cleaning removes, and no more.
        inputFormatters: [LengthLimitingTextInputFormatter(2000)],
        // Bring the hint and the Add button up with the box when the
        // keyboard opens, so the seller can add without closing it.
        scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 240),
        minLines: 2,
        maxLines: 5,
        decoration: InputDecoration(
          hintText:
              localizeCaptionMessage(context, 'วางแคปชั่นเก่าที่คุณเขียนเอง'),
        ),
      ),
      const SizedBox(height: AppTheme.spaceXs),
      PostDeeNotice(
        subtle: true,
        icon: Icons.info_outline,
        message: localizeCaptionMessage(
            context, 'ระบบจะตัดแฮชแท็ก ลิงก์ อีเมล และเบอร์โทรออกก่อนเก็บ'),
      ),
      const SizedBox(height: AppTheme.spaceXs),
      Wrap(
        alignment: WrapAlignment.end,
        spacing: AppTheme.spaceSm,
        children: [
          TextButton(
            key: const ValueKey('uploader-ai-style-example-cancel'),
            onPressed: _saving
                ? null
                : () => setState(() {
                      _addingExample = false;
                      _exampleController.clear();
                      _error = null;
                    }),
            child: const CaptionText('ไว้ทีหลัง'),
          ),
          PostDeePressFeedback(
            child: OutlinedButton(
              key: const ValueKey('uploader-ai-style-example-add'),
              onPressed: _saving ? null : _addExample,
              child: const CaptionText('เพิ่มตัวอย่าง'),
            ),
          ),
        ],
      ),
      const SizedBox(height: AppTheme.spaceSm),
    ];
  }

  /// Saves the staged choices and closes, or, with [examplesOnly], saves the
  /// last saved profile with these examples and keeps the sheet open.
  Future<void> _save({CaptionWritingStyleProfile? examplesOnly}) async {
    final profile = examplesOnly ?? _profile;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await widget.onSave(
          profile,
          examplesOnly != null || widget.initialGuidance == null
              ? null
              : _guidanceController.text);
      if (!mounted || !saved) return;
      if (examplesOnly != null) {
        setState(() {
          _saved = examplesOnly;
          _profile = _profile.copyWith(
              style: _profile.style.copyWith(
                  examples: examplesOnly.style.examples,
                  pinnedExamples: examplesOnly.style.pinnedExamples));
        });
      } else {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = captionStyleSaveErrorMessage(error,
            fallback: 'บันทึกสไตล์ไม่สำเร็จ กรุณาลองใหม่'));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// The remembered examples themselves, so the seller can see what is sent
  /// to AI and delete one that does not sound like them.
  List<Widget> _examples(BuildContext context) {
    final examples = _profile.style.examples;
    final textTheme = Theme.of(context).textTheme;
    return [
      CaptionText('ตัวอย่างที่จำไว้ ${examples.length}/3',
          style: textTheme.bodySmall),
      const SizedBox(height: AppTheme.spaceSm),
      if (examples.isEmpty) ...[
        PostDeeNotice(
          key: const ValueKey('uploader-ai-style-examples-empty'),
          subtle: true,
          icon: Icons.info_outline,
          message: localizeCaptionMessage(
              context,
              _profile.rememberEdits
                  ? 'แก้แคปชั่นที่ AI เขียนแล้วกดถัดไป ตัวอย่างจะขึ้นที่นี่'
                  : 'ปิดการจำอยู่ เพิ่มตัวอย่างของคุณเองได้ด้านล่าง'),
        ),
        ..._addExampleControls(context, examples.length),
        const SizedBox(height: AppTheme.spaceSm),
      ] else ...[
        if (!_profile.rememberEdits) ...[
          PostDeeNotice(
            key: const ValueKey('uploader-ai-style-examples-off'),
            subtle: true,
            icon: Icons.info_outline,
            message: localizeCaptionMessage(
                context, 'ปิดการจำอยู่ ตัวอย่างเหล่านี้จะไม่ถูกส่งให้ AI'),
          ),
          const SizedBox(height: AppTheme.spaceSm),
        ],
        PostDeeCard(
          key: const ValueKey('uploader-ai-style-examples'),
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < examples.length; index++) ...[
                if (index > 0)
                  Divider(
                    height: 1,
                    thickness: 1,
                    indent: AppTheme.spaceMd,
                    endIndent: AppTheme.spaceMd,
                    color: AppTheme.borderSoft,
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(AppTheme.spaceMd,
                            AppTheme.spaceMd, 0, AppTheme.spaceMd),
                        // The seller's own words: never run through
                        // the app-copy translators.
                        child: Text(
                          examples[index],
                          key: ValueKey('uploader-ai-style-example-$index'),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyMedium,
                        ),
                      ),
                    ),
                    IconButton(
                      key: ValueKey('uploader-ai-style-example-pin-$index'),
                      tooltip: localizeCaptionMessage(
                          context,
                          _profile.style.isPinned(examples[index])
                              ? 'เลิกปักหมุด'
                              : 'ปักหมุดตัวอย่างนี้'),
                      isSelected: _profile.style.isPinned(examples[index]),
                      onPressed: _saving
                          ? null
                          : () => _save(
                              examplesOnly: _saved.withExamplePinned(
                                  examples[index],
                                  !_saved.style.isPinned(examples[index]))),
                      icon: const Icon(Icons.push_pin_outlined),
                      selectedIcon: Icon(Icons.push_pin,
                          color: AppTheme.accentCyanInk),
                    ),
                    IconButton(
                      key: ValueKey('uploader-ai-style-example-delete-$index'),
                      tooltip: localizeCaptionMessage(context, 'ลบตัวอย่างนี้'),
                      onPressed: _saving
                          ? null
                          : () => _save(
                              examplesOnly:
                                  _saved.withoutExample(examples[index])),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppTheme.spaceXs),
        if (_profile.style.pinnedExamples.isNotEmpty &&
            _profile.style.pinnedExamples.length < 3)
          PostDeeNotice(
            key: const ValueKey('uploader-ai-style-examples-pinned'),
            subtle: true,
            icon: Icons.push_pin_outlined,
            message: localizeCaptionMessage(context,
                'ตัวอย่างที่ปักหมุดจะไม่ถูกแทนที่เมื่อระบบจำข้อความใหม่'),
          ),
        ..._addExampleControls(context, examples.length),
        TextButton.icon(
          key: const ValueKey('uploader-ai-style-clear'),
          onPressed: _saving
              ? null
              : () => _save(
                  examplesOnly: _saved.copyWith(
                      style: _saved.style.copyWith(examples: const []))),
          icon: const Icon(Icons.delete_outline),
          label: const CaptionText('ลบข้อความตัวอย่างที่จำไว้'),
        ),
      ],
    ];
  }

  Widget _choices<T>(
          String title,
          String keyPrefix,
          List<T> values,
          T selected,
          String Function(T) value,
          String Function(T) label,
          void Function(T) onSelected) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CaptionText(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final item in values)
              PostDeePressFeedback(child: ChoiceChip(
                key: ValueKey('uploader-ai-style-$keyPrefix-${value(item)}'),
                label: CaptionText(label(item)),
                selected: item == selected,
                onSelected:
                    _saving ? null : (_) => setState(() => onSelected(item)),
              )),
          ]),
          const SizedBox(height: 12),
        ],
      );

  // How the chosen tone reads, so the chip names are not a guess (owner
  // request 2026-11-27). A sample of the style, not what AI will write.
  Widget _toneExample(BuildContext context, CaptionWritingTone tone) =>
      Container(
        key: const ValueKey('uploader-ai-style-tone-example'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spaceMd, vertical: AppTheme.spaceSm),
        decoration: BoxDecoration(
          color: AppTheme.glassDeep,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        ),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(
                text: '${localizeCaptionMessage(context, 'แบบนี้:')} ',
                style: AppTheme.captionText),
            TextSpan(
                text: keepWordsTogether(
                    localizeCaptionMessage(context, tone.example))),
          ]),
          style: AppTheme.labelText.copyWith(color: AppTheme.textPrimary),
        ),
      );

  @override
  Widget build(BuildContext context) => SafeArea(
        key: const ValueKey('uploader-ai-style-sheet'),
        // The keyboard shrinks the scroll view instead of only adding scroll
        // room: this sheet is taller than the screen, so a focused example
        // box behind the keyboard would otherwise count as visible and never
        // scroll into view.
        minimum: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          key: const ValueKey('uploader-ai-style-scroll'),
          padding: const EdgeInsets.only(bottom: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PostDeeSheetHeader(
                title: localizeCaptionMessage(context, 'สไตล์การเขียน'),
                subtitle: widget.subtitle,
                closeLabel: localizeCaptionMessage(context, 'ปิด'),
                // Like Cancel, closing waits for a save in progress.
                onClose: () {
                  if (!_saving) Navigator.of(context).pop();
                },
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              if (widget.initialGuidance != null) ...[
                _CaptionInstructionsField(
                  controller: _guidanceController,
                  readOnly: _saving,
                  hint: 'เช่น ขอข้อความสั้น / เน้นลูกค้าใหม่',
                ),
                const SizedBox(height: 16),
              ],
              _choices(
                  'น้ำเสียง',
                  'tone',
                  CaptionWritingTone.values,
                  _profile.style.tone,
                  (value) => value.value,
                  (value) => value.label, (value) {
                _profile = _profile.copyWith(
                    style: _profile.style.copyWith(tone: value));
              }),
              _toneExample(context, _profile.style.tone),
              const SizedBox(height: 12),
              _choices(
                  'ความยาว',
                  'length',
                  CaptionWritingLength.values,
                  _profile.style.length,
                  (value) => value.value,
                  (value) => value.label, (value) {
                _profile = _profile.copyWith(
                    style: _profile.style.copyWith(length: value));
              }),
              SwitchListTile(
                key: const ValueKey('uploader-ai-style-remember'),
                contentPadding: EdgeInsets.zero,
                title: const CaptionText('จำสไตล์จากข้อความที่ฉันแก้'),
                // Examples leave the device with every AI request, so the
                // switch says so next to "saved on this device".
                subtitle: Text(keepWordsTogether(localizeCaptionMessage(
                    context,
                    _profile.storedOnAccount
                        ? 'จำเมื่อแก้แคปชั่น AI แล้วกดถัดไป '
                            'เก็บกับบัญชีของคุณเพื่อใช้ได้ทุกเครื่อง '
                            'และส่งเป็นตัวอย่างให้ผู้ให้บริการ AI ภายนอกทุกครั้งที่สร้างแคปชั่น'
                        : 'จำเมื่อแก้แคปชั่น AI แล้วกดถัดไป '
                            'เก็บในเครื่องนี้เฉพาะบัญชีของคุณ '
                            'และส่งเป็นตัวอย่างให้ผู้ให้บริการ AI ภายนอกทุกครั้งที่สร้างแคปชั่น'))),
                value: _profile.rememberEdits,
                onChanged: _saving
                    ? null
                    : (value) => setState(() {
                          _profile = _profile.copyWith(rememberEdits: value);
                        }),
              ),
              ..._examples(context),
              if (_error != null) ...[
                PostDeeNotice(
                    message: localizeCaptionMessage(context, _error!),
                    color: Theme.of(context).colorScheme.error,
                    icon: Icons.error_outline),
                const SizedBox(height: 12),
              ],
              PostDeePressFeedback(child: FilledButton(
                key: const ValueKey('uploader-ai-style-save'),
                onPressed: _saving ? null : () => _save(),
                child: CaptionText(_saving ? 'กำลังบันทึก...' : 'บันทึกสไตล์'),
              )),
              TextButton(
                onPressed: _saving ? null : () => Navigator.of(context).pop(),
                child: const CaptionText('ยกเลิก'),
              ),
            ],
          )),
            ],
          ),
        ),
      );
}


/// Standard / Smart choice for AI captions, shown on every plan when the
/// server advertises Smart. The credit price per generation is always
/// visible. A plan without AI captions may still choose ahead; [needsPlan]
/// adds a line saying the choice applies once they subscribe (owner request
/// 2026-11-27: sellers should know the choice exists before they buy).
class _CaptionTierPicker extends StatelessWidget {
  const _CaptionTierPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.needsPlan = false,
  });

  final String value;
  final ValueChanged<String>? onChanged;
  final bool needsPlan;

  @override
  Widget build(BuildContext context) {
    final smart = value == captionTierSmart;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CaptionText(
          'โหมด AI',
          style: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: AppTheme.spaceXs),
        Wrap(
          spacing: AppTheme.spaceSm,
          runSpacing: AppTheme.spaceXs,
          children: [
            for (final (tier, label) in const [
              (captionTierStandard, 'มาตรฐาน · 1 เครดิต/ครั้ง'),
              (captionTierSmart, 'ฉลาดพิเศษ · 2 เครดิต/ครั้ง'),
            ])
              PostDeePressFeedback(child: ChoiceChip(
                key: ValueKey('uploader-ai-caption-tier-$tier'),
                label: Builder(builder: (context) => DefaultTextStyle(
                    style: DefaultTextStyle.of(context).style,
                    softWrap: true,
                    overflow: TextOverflow.visible,
                    child: CaptionText(label))),
                selected: value == tier,
                showCheckmark: false,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: onChanged == null ? null : (_) => onChanged!(tier),
              )),
          ],
        ),
        const SizedBox(height: AppTheme.spaceXs),
        CaptionText(
          smart
              ? 'ภาษาลื่นขึ้น พลาดน้อยลง AI ดูทั้งคลิป ใช้เวลานานขึ้น (ส่วนใหญ่ไม่เกิน 1 นาที)'
              : 'AI ฟังเสียงและดูภาพจากคลิป ส่วนใหญ่ได้ผลภายใน 30 วินาที',
          key: const ValueKey('uploader-ai-caption-tier-detail'),
          style: textTheme.bodySmall?.copyWith(color: AppTheme.textSecondary),
        ),
        if (needsPlan)
          PostDeeNotice(
            key: const ValueKey('uploader-ai-caption-tier-plan-note'),
            subtle: true,
            icon: Icons.workspace_premium_outlined,
            message: keepWordsTogether(localizeCaptionMessage(
                context, 'เลือกไว้ก่อนได้ ใช้ได้เมื่อสมัครแพ็กเกจ')),
          ),
      ],
    );
  }
}
