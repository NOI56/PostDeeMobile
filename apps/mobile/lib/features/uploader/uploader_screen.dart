import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';

import '../../core/auth/auth_session.dart';
import '../../core/config/app_config.dart';
import '../../core/models/caption_language.dart';
import '../../core/models/caption_writing_style.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/monitoring/postdee_analytics.dart';
import '../../core/theme/app_theme.dart';
import '../ai_editing/ai_edit_audio_extractor.dart';
import '../ai_editing/ai_edit_visual_proxy_extractor.dart';
import '../ai_editing/review_video_timeline.dart';
import '../billing/paywall_screen.dart';
import '../captions/caption_writing_style_store.dart';
import '../captions/caption_tier_store.dart';
import '../platforms/connections_screen.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_logo.dart';
import '../posts/posts_screen.dart';
import '../shared/growth_tool_settings_store.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_status_sheet.dart';
import '../shared/postdee_time_picker.dart';
import '../shared/post_schedule_policy.dart';
import '../shared/publishing_availability.dart';
import 'clip_frame_extractor.dart';
import 'clip_group_draft.dart';
import 'clip_group_caption_context.dart';
import 'clip_group_caption_selector.dart';
import 'clip_group_draft_store.dart';
import 'clip_group_draft_edit.dart';
import 'clip_group_draft_list.dart';
import 'clip_group_localizations.dart';
import 'clip_group_review_screen.dart';
import 'clip_group_submission.dart';
import 'clip_segmenter.dart';
import 'clip_split_draft_service.dart';
import 'clip_split_plan.dart';
import 'clip_split_prompt.dart';
import 'clip_split_screen.dart';
import 'caption_quota_strip.dart';
import 'caption_localizations.dart';
import 'caption_language_picker.dart';
import 'channel_localizations.dart';
import 'review_localizations.dart';
import 'post_quota_strip.dart';
import 'cover_editor_screen.dart';
import 'cover_image_processor.dart';
import 'platform_publish_settings.dart';
import 'platform_caption_fields.dart';
import 'platform_publish_defaults_store.dart';
import 'platform_settings_scaffold.dart';
import 'platform_publish_preflight.dart';
import 'publish_draft.dart';
import 'publish_draft_store.dart';
import 'publish_draft_store_factory.dart';
import 'publish_media_identity.dart';
import 'publish_media_probe.dart';
import 'publish_flow_screen.dart';
import 'publish_review_screen.dart';
import 'publish_post_preview.dart';
import 'post_video_preview_screen.dart';
import 'tiktok_video_preparer.dart';
import 'tiktok_publishing_settings_sheet.dart';
import 'uploader_localizations.dart';
import 'video_picker_service.dart';
import 'video_duration_guide.dart';
import 'watermark_video_processor.dart';

export '../shared/post_schedule_policy.dart';

part 'uploader_clip_group.dart';
part 'uploader_clip_group_composer.dart';

typedef UploaderTemplateLoader = Future<List<TextTemplateResult>> Function();
typedef UploaderSubscriptionLoader = Future<SubscriptionStatusResult>
    Function();
typedef UploaderCaptionQuotaLoader = Future<CaptionQuotaResult> Function();
typedef UploaderSubscriptionResync = Future<void> Function();
typedef UploaderCaptionGenerator = Future<CaptionResult> Function(
    List<String> keywords);
typedef UploaderRealClipCaptionGenerator = Future<RealClipCaptionResult>
    Function(GenerateRealClipCaptionRequest request);
typedef UploaderUploadCreator = Future<UploadResult> Function(
    CreateUploadRequest request);
typedef UploaderVideoUploader = Future<void> Function(
  UploadResult upload,
  File videoFile,
);
typedef UploaderPostCreator = Future<QueuedPostResult> Function(
    CreatePostRequest request);
typedef UploaderPostRecovery = Future<QueuedPostResult?> Function(
    CreatePostRequest request);
typedef UploaderPublishingReadinessChecker = Future<void> Function();
typedef UploaderAudioExtractor = Future<AiEditAudioArtifact> Function(
    File source);
typedef UploaderCaptionVisualProxyExtractor = Future<AiEditVisualProxyArtifact>
    Function(File source);

/// Matches the API's real-clip caption clip limit: Gemini takes media inline
/// (base64) up to 20 MB, so a larger clip can never be captioned whole. Above
/// it the app sends only the clip's audio (64 kbps mono, about 30 minutes), or
/// for Smart a 480p preview video with its audio.
const aiCaptionClipMaxBytes = 15000000;

/// Room kept next to a whole clip for the still frames (10 × about 150 KB), so
/// the clip plus its frames still fit the API's inline media budget.
const aiCaptionFrameBudgetBytes = 1500000;
const aiCaptionWholeClipMaxBytes = aiCaptionClipMaxBytes - aiCaptionFrameBudgetBytes;

/// From the tap to a result: Standard answers within 30 s and Smart, which
/// watches the clip, within 60 s. Otherwise nothing is charged.
const aiCaptionStandardTimeLimit = Duration(seconds: 30);
const aiCaptionSmartTimeLimit = Duration(seconds: 60);
const aiCaptionBusyMessage =
    'AI ยังไม่ว่างตอนนี้ ข้อความเดิมยังอยู่ ลองใหม่อีกครั้ง ไม่เสียเครดิต';
const aiCaptionSmartPreviewFailedMessage =
    'เตรียมวิดีโอสำหรับโหมดฉลาดพิเศษไม่สำเร็จ ลองใหม่ หรือใช้โหมดมาตรฐาน (1 เครดิต) แทน';
// Smart keeps its 2-credit price when the backup writes (owner, 2026-11-08);
// the notice only tells the seller which AI answered.
const aiCaptionSmartBackupMessage =
    'AI ฉลาดพิเศษไม่ว่างตอนนี้ จึงใช้ AI สำรองเขียนแคปชั่นนี้แทน';
const _captionFrameUploadLanes = 3;

/// The AI caption flow passed its mode's time limit (not a network timeout).
class _CaptionTimeLimitException implements Exception {
  const _CaptionTimeLimitException();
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
  }) : _frames = frames {
    media.ignore();
    frames.ignore();
  }

  final String sourcePath;
  final String tier;
  final Future<_PreparedCaptionMedia> media;
  Future<List<File>>? _frames;

  Future<List<File>> get frames => _frames ?? Future.value(const <File>[]);

  /// Moves the frames to another preparation of the same clip.
  Future<List<File>> takeFramesForReuse() {
    final frames = _frames ?? Future.value(const <File>[]);
    _frames = null;
    return frames;
  }

  /// Deletes every temporary file this preparation made; never the clip.
  Future<void> discard(File source) async {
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
      SocialPublishingState.ready => 'สิทธิ์เผยแพร่พร้อม · ตรวจแล้ว',
      SocialPublishingState.connected =>
        'เชื่อมต่อแล้ว · ยังยืนยันสิทธิ์เผยแพร่ไม่ได้',
      SocialPublishingState.reconnectRequired => 'ต้องเชื่อมบัญชีใหม่ก่อนโพสต์',
      SocialPublishingState.permissionMissing =>
        'สิทธิ์เผยแพร่ไม่ครบ กรุณาเชื่อมบัญชีใหม่',
      SocialPublishingState.notConnected =>
        'ช่องทางนี้ไม่ได้เชื่อมต่อ กรุณาเชื่อมใหม่',
      SocialPublishingState.unavailable => 'ยังตรวจสิทธิ์ไม่ได้ กรุณาลองใหม่',
      null => legacy
          ? 'เชื่อมต่อแล้ว · ยังยืนยันสิทธิ์เผยแพร่ไม่ได้'
          : 'ยังตรวจสิทธิ์ไม่ได้ กรุณารีเฟรชช่องทาง',
    };
typedef UploaderTikTokOptionsLoader = Future<TikTokPublishingOptionsResult>
    Function();

String _captionCount(int value) => value.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (match) => '${match[1]},');

String _platformMemoryMessage(SocialPlatform platform) => switch (platform) {
      SocialPlatform.tiktok => 'เมื่อบันทึก จะจำวิธีส่งให้ช่องนี้บนเครื่องนี้ '
          'ผู้ชมและการโต้ตอบต้องเลือกใหม่ทุกคลิป',
      SocialPlatform.youtubeShorts =>
        'เมื่อบันทึก จะจำการมองเห็นและกลุ่มผู้ชมให้ช่องนี้บนเครื่องนี้ '
            'ตรวจเนื้อหา AI และยืนยันกฎใหม่ทุกคลิป',
      SocialPlatform.instagramReels =>
        'เมื่อบันทึก จะจำการแชร์ไปยังฟีดให้บัญชีนี้บนเครื่องนี้',
      SocialPlatform.facebookReels =>
        'เมื่อบันทึก จะจำวิธีเผยแพร่ให้เพจนี้บนเครื่องนี้',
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
          youtubeContainsSyntheticMedia: null,
          youtubeCommunityGuidelinesCertified: false),
      SocialPlatform.instagramReels => settings.copyWith(
          instagramShareToFeed: true, instagramIsAiGenerated: null),
      SocialPlatform.facebookReels => settings.copyWith(
          facebookPublishMode: null, facebookIsAiGenerated: null),
      _ => settings,
    };

class _PublishOwnerChangedException implements Exception {
  const _PublishOwnerChangedException();
}

class _ObsoleteCaptionException implements Exception {
  const _ObsoleteCaptionException();
}

class _GeneratedCaptionResult {
  _GeneratedCaptionResult({required this.session, required this.inputContext,
    required this.sourcePath, required this.creditsUsed,
    required List<String> choices, required Map<SocialPlatform, String> captions,
    required List<String> seoKeywords})
      : choices = List.unmodifiable(choices), captions = Map.unmodifiable(captions),
        seoKeywords = List.unmodifiable(seoKeywords);
  final AuthSessionBinding session;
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

class UploaderScreen extends StatefulWidget {
  const UploaderScreen({
    super.key,
    this.loadTemplates,
    this.loadSubscription,
    this.loadCaptionQuota,
    this.loadPostQuota,
    this.resyncRevenueCatSubscription,
    this.enableRevenueCatBilling = AppConfig.enableRevenueCatBilling,
    this.captionWritingStyleStore =
        const SharedPreferencesCaptionWritingStyleStore(),
    this.captionTierStore = const SharedPreferencesCaptionTierStore(),
    this.platformPublishDefaultsStore =
        const SharedPreferencesPlatformPublishDefaultsStore(),
    this.generateCaption,
    this.generateRealClipCaption,
    this.pickVideo,
    this.createUpload,
    this.uploadVideoFile,
    this.createPost,
    this.recoverPostSubmission,
    this.checkPublishingReadiness,
    this.loadSocialConnections,
    this.loadSocialPublishingReadiness,
    this.probePublishMedia,
    this.readVideoMetadata,
    this.loadTikTokPublishingOptions,
    this.loadTikTokDurationOptions,
    this.onScheduledPostCreated,
    this.onPublishFinished,
    this.onViewPost,
    this.analytics,
    this.watermarkVideo,
    this.prepareTikTokVideo,
    this.segmentClip,
    this.openCoverEditor,
    this.coverImageProcessor,
    this.draftStore,
    this.initialDraftId,
    this.clipGroupEditor = false,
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
    this.now = DateTime.now,
    this.extractFrames,
    this.extractCaptionAudio,
    this.extractCaptionVisualProxy,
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

  final UploaderTemplateLoader? loadTemplates;
  final UploaderSubscriptionLoader? loadSubscription;
  final UploaderCaptionQuotaLoader? loadCaptionQuota;
  final UploaderSubscriptionLoader? loadPostQuota;
  final UploaderSubscriptionResync? resyncRevenueCatSubscription;
  final bool enableRevenueCatBilling;
  final CaptionWritingStyleStore captionWritingStyleStore;

  /// Remembers the last AI caption mode per account on this device.
  final CaptionTierStore captionTierStore;
  final PlatformPublishDefaultsStore platformPublishDefaultsStore;
  final UploaderCaptionGenerator? generateCaption;
  final UploaderRealClipCaptionGenerator? generateRealClipCaption;
  final UploaderVideoPicker? pickVideo;
  final UploaderUploadCreator? createUpload;
  final UploaderVideoUploader? uploadVideoFile;
  final UploaderPostCreator? createPost;
  final UploaderPostRecovery? recoverPostSubmission;
  final UploaderPublishingReadinessChecker? checkPublishingReadiness;
  final UploaderConnectionsLoader? loadSocialConnections;
  final UploaderSocialReadinessLoader? loadSocialPublishingReadiness;
  final PublishMediaProbe? probePublishMedia;
  final VideoMetadataReader? readVideoMetadata;
  final UploaderTikTokOptionsLoader? loadTikTokPublishingOptions;
  // Read-only capability lookup, separate from the Direct Post consent flow.
  final UploaderTikTokOptionsLoader? loadTikTokDurationOptions;
  final UploaderScheduledPostCreated? onScheduledPostCreated;
  final VoidCallback? onPublishFinished;
  final ValueChanged<String>? onViewPost;
  final PostDeeAnalytics? analytics;
  final UploaderWatermarkVideoProcessor? watermarkVideo;
  final UploaderTikTokVideoPreparer? prepareTikTokVideo;
  final UploaderClipSegmenter? segmentClip;
  final UploaderCoverEditorLauncher? openCoverEditor;
  final CoverImageProcessor? coverImageProcessor;
  final PublishDraftStore? draftStore;
  // Resume a persisted draft by reloading it from the current owner's store.
  // An explicitly handed-over clip takes precedence over this request.
  final String? initialDraftId;
  final bool clipGroupEditor;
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
  // Use the current panel element for scrolling. Reparenting a GlobalKey here
  // during draft deletion leaves stale geometry in the modal semantics tree.
  BuildContext? _aiCaptionActionContext;
  bool _aiCaptionExpanded = false;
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
  final Set<SocialPlatform> _selectedPlatforms = {};
  final Set<SocialPlatform> _draftUnavailablePlatforms = {};
  final Set<SocialPlatform> _connectedPlatforms = {};
  final Map<SocialPlatform, SocialConnectionResult> _connectionDetails = {};
  final Map<SocialPlatform, SocialPublishingConnectionReadiness>
      _channelReadiness = {};
  bool _channelReadinessSupported = false;
  String? _channelReadinessError;
  PlatformPublishSettings _platformSettings = const PlatformPublishSettings();
  bool _platformSettingsFromRestoredDraft = false;
  final Map<SocialPlatform, String> _savedPlatformSettingsBindings = {};
  bool _platformSettingsSheetOpen = false;
  bool _isLoadingPlatformDefaults = false;
  int _platformDefaultsLoadGeneration = 0;
  TikTokPublishingOptionsResult? _tikTokPublishingOptions;
  int? _tikTokDurationLimitSeconds;
  AuthSessionBinding? _tikTokDurationSession;
  String? _tikTokDurationBinding;
  int _tikTokDurationRequest = 0;
  bool _isLoadingTikTokDuration = false;
  bool _tikTokDurationFailed = false;
  int _tikTokIntentGeneration = 0;
  String? _tikTokTextSnapshot;
  String? _tikTokConsentedIntent;
  final List<TextTemplateResult> _templates = [];
  bool _isSubmitting = false;
  bool _isRecoveringSubmission = false;
  bool _isPreparingReview = false;
  bool _isPreparingSubmission = false;
  bool _isPlanningClipSplit = false;
  int _clipSplitGeneration = 0;
  bool _isLoadingTemplates = false;
  bool _isGeneratingCaption = false;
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
  String? _successMessage;
  String? _errorMessage;
  String? _templateErrorMessage;
  String? _aiCaptionErrorMessage;
  String? _aiCaptionFallbackMessage;
  // AI caption mode: the remembered choice, used only while the server
  // advertises an enabled Smart tier (otherwise Standard).
  String _captionTier = captionTierStandard;
  int _captionTierGeneration = 0;
  bool _smartPreviewFailed = false;
  String? _aiCaptionInfoMessage;
  String? _aiCaptionProgressMessage;
  _CaptionPreparation? _captionPreparation;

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
      _isSavingCaptionStyle ||
      _isLoadingTemplates;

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
            'ข้อมูลชุดคลิปเปลี่ยนแล้ว ข้อความเดิมยังอยู่ กรุณาเปิดชุดคลิปใหม่';
      });
    }
    return valid;
  }

  void _closeCaptionSheet(BuildContext sheetContext) {
    if (!sheetContext.mounted) return;
    if (!_isClipGroupSharedCaption) {
      Navigator.of(sheetContext).pop();
      return;
    }
    final route = ModalRoute.of(sheetContext);
    if (route != null && route.isActive) {
      route.navigator?.removeRoute(route);
    }
  }
  String? _resolvedDraftOwnerUserId;
  Future<PublishDraftStore?>? _draftStoreFuture;
  BuildContext? _draftSheetContext;
  int _draftLoadGeneration = 0;
  PostDeeStatusSheetData? _pendingStatusSheet;
  bool _pickVideoAfterStatus = false;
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
  bool _captionStyleLoaded = false;
  bool _isSavingCaptionStyle = false;
  String? _captionStyleError;
  BuildContext? _captionStyleSheetContext;
  BuildContext? _platformCaptionPreviewContext;
  _GeneratedCaptionResult? _latestGeneratedCaption;
  Map<SocialPlatform, String>? _platformCaptionsBeforeAi;
  Set<SocialPlatform> _platformCaptionUndoPlatforms = const {};
  bool _platformCaptionReviewBeforeAi = false;
  ({String text, bool needsReview, String? fallbackMessage, List<String> seoKeywords})?
      _sharedCaptionBeforeAi;
  String? _acceptedAiCaption;
  String? _acceptedAiCaptionOwner;
  String? _acceptedAiCaptionSource;
  bool _requestedAutoWatermark = false;
  SubscriptionStatusResult? _scheduleSubscription;
  bool _isLoadingScheduleSubscription = false;

  static const _wizardStepTitles = [
    'เลือกคลิป',
    'เขียนแคปชัน',
    'เลือกช่องทาง',
    'ตรวจทาน',
  ];

  String _wizardStepLabel(int step) =>
      'ขั้นตอนที่ ${step + 1} จาก 4 · ${_wizardStepTitles[step]}';

  PlatformPublishSettings get _resolvedPlatformSettings =>
      _platformSettings.resolvedForCaption(_captionController.text);

  String _effectiveCaption(SocialPlatform platform) => _platformSettings
      .effectiveCaption(platform, _captionController.text).trim();

  bool get _hasAnyCaption => _platformSettings.usePlatformCaptions
      ? captionPlatforms.any((p) => _effectiveCaption(p).isNotEmpty)
      : _captionController.text.trim().isNotEmpty;

  String? _platformCaptionError(SocialPlatform platform) {
    final text = _effectiveCaption(platform);
    if (_captionRequired && text.isEmpty) return 'เพิ่มแคปชั่นสำหรับช่องทางนี้';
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

  List<String> get _captionLimits {
    final caption = _captionController.text.trim();
    return [
      if (_selectedPlatforms.contains(SocialPlatform.tiktok) &&
          _platformSettings.tiktokPublishMode == TikTokPublishMode.directPost)
        'TikTok: ${_captionCount(caption.length)} / 2,200 ตัวอักษร',
      if (_selectedPlatforms.contains(SocialPlatform.youtubeShorts))
        'YouTube: ${_captionCount(utf8.encode(caption).length)} / 5,000 ไบต์',
      if (_selectedPlatforms.contains(SocialPlatform.instagramReels))
        'Instagram: ${_captionCount(caption.length)} / 2,200 ตัวอักษร',
      if (_selectedPlatforms.contains(SocialPlatform.facebookReels))
        'Facebook: ${_captionCount(caption.length)} / 63,206 ตัวอักษร',
    ];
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
          : 'เพิ่มแคปชันหรือชื่อคลิป YouTube ก่อนโพสต์';
    }
    return 'เพิ่มแคปชั่นก่อนโพสต์';
  }

  bool get _destinationsReady =>
      publishReviewCanConfirm(
        platforms: _selectedPlatforms.toList(),
        platformSettings: _resolvedPlatformSettings,
        connectionDisplayNames: _reviewIdentities,
        scheduledAt: _readScheduledAt(),
      ) &&
      !_isLoadingConnections &&
      _connectionsErrorMessage == null &&
      _selectedReadinessIssue == null &&
      _selectedDurationProblem == null &&
      _draftUnavailablePlatforms.isEmpty;

  PublishPreflightProblem? _durationProblem(SocialPlatform platform) =>
      validatePlatformVideoDuration(
        platform: platform,
        durationSeconds: _videoDurationSeconds,
        tikTokMaxDurationSeconds:
            _platformSettings.tiktokPublishMode == TikTokPublishMode.directPost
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

  Widget _buildDurationWarnings() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_videoDurationSeconds == null &&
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
    final previous =
        Map<SocialPlatform, SocialPublishingConnectionReadiness>.of(
            _channelReadiness);
    final values = await _fetchChannelReadiness();
    if (!mounted ||
        owner != PostDeeAuthSessionStore.instance.session.stableUserId ||
        generation != _connectionLoadGeneration ||
        platforms.any((p) => bindings[p] != _connectionBinding(p))) {
      throw const _PublishOwnerChangedException();
    }
    if (values == null) {
      setState(() {
        _channelReadinessSupported = false;
        _channelReadinessError = null;
        _channelReadiness.clear();
      });
      return;
    }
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
      1 => _hasAnyCaption,
      2 => _destinationsReady,
      _ => false,
    };
  }

  void _invalidateAiCaption({bool clearCaptionMetadata = true,
      bool clearPlatformUndo = true}) {
    _captionGeneration++;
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
        _scheduledAtController.text,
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
  }

  void _clearTikTokDurationLimit() {
    _tikTokDurationRequest++;
    _tikTokDurationLimitSeconds = null;
    _tikTokDurationSession = null;
    _tikTokDurationBinding = null;
    _isLoadingTikTokDuration = false;
    _tikTokDurationFailed = false;
  }

  Future<void> _loadTikTokDurationLimit() async {
    if (!_tikTokDurationConnected) return;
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
      final loader = widget.loadTikTokDurationOptions ??
          PostDeeApiClient(authHeaders:
              PostDeeApiAuthHeaders(sessionBinding: session))
              .loadTikTokPublishingOptions;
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
      'บัญชีหรือตัวเลือก TikTok เปลี่ยนแล้ว กรุณาเปิดการตั้งค่า TikTok และยืนยันใหม่',
      statusCode: 409,
      code: 'TIKTOK_PUBLISHING_OPTIONS_CHANGED');

  Future<TikTokPublishingOptionsResult> _loadBoundTikTokOptions() async {
    final session = PostDeeAuthSessionStore.instance.captureSession();
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    final binding = _tikTokConnectionBinding();
    final generation = _tikTokIntentGeneration;
    final connectionGeneration = _connectionLoadGeneration;
    final options = await (widget.loadTikTokPublishingOptions ??
        _apiClient.loadTikTokPublishingOptions)();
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
        ({..._selectedPlatforms, ..._draftUnavailablePlatforms}
            .map((p) => p.apiValue)
            .toList()
          ..sort()),
        _platformSettings.toDraftJson(),
        _activeDraftWatermarkEnabled,
        _coverResult?.localImagePath,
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

  String? get _videoAspectLabel {
    final width = _readPositiveInt(_widthController);
    final height = _readPositiveInt(_heightController);
    return width != null &&
            height != null &&
            _isVerticalNineBySixteen(width: width, height: height)
        ? '9:16'
        : null;
  }

  String? _videoMetadataLabel(BuildContext context) {
    final width = _readPositiveInt(_widthController);
    final height = _readPositiveInt(_heightController);
    final size = _readPositiveInt(_sizeBytesController);
    final parts = <String>[
      if (_videoDurationSeconds case final seconds?)
        uploaderText(context, '${_durationClock(seconds)} นาที',
            '${_durationClock(seconds)} min'),
      if (width != null && height != null) '$width × $height px',
      if (_videoAspectLabel != null) '9:16',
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
      if (_formBusy || _isGeneratingCaption) return;
      if (step < 1) { await _requestExit(); return; }
      if (step >= 3) { await _composerNext(); return; }
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() { _currentStep=step; _errorMessage=null; });
      if (_formScrollController.hasClients) _formScrollController.jumpTo(0);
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
    setState(() {
      _currentStep = step;
      _clearCaptionValidation();
      _errorMessage = null;
      _successMessage = null;
    });
    if (_formScrollController.hasClients) _formScrollController.jumpTo(0);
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
    if (_currentStep == 0 && _localFilePathController.text.trim().isEmpty) {
      error = 'เลือกวิดีโอจากเครื่องก่อน';
    } else if (_currentStep == 1 &&
        !_hasAnyCaption &&
        !_connectedPlatforms.contains(SocialPlatform.youtubeShorts)) {
      error = 'เพิ่มแคปชั่นก่อนโพสต์';
    } else if (_currentStep == 1 && _captionLimitError != null) {
      error = _captionLimitError;
    } else if (_currentStep == 2) {
      if (_isLoadingConnections) {
        error = 'กำลังตรวจสอบช่องทางที่เชื่อมต่อ กรุณารอสักครู่';
      } else if (_connectionsErrorMessage != null) {
        error = _connectionsErrorMessage;
      } else if (_selectedReadinessIssue != null) {
        error = _selectedReadinessIssue;
      } else if (_selectedPlatforms.isEmpty ||
          _draftUnavailablePlatforms.isNotEmpty) {
        error = 'เชื่อมและเลือกอย่างน้อย 1 ช่องทางก่อน';
      } else if (_selectedPlatformWithoutIdentity != null) {
        error =
            'ยังยืนยันบัญชีหรือเพจปลายทางไม่ได้ กรุณารีเฟรชช่องทางหรือเชื่อมต่อใหม่';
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
      if (_currentStep == 2 && error == _captionLimitError) {
        await _goToStep(1);
        if (mounted) _captionFocusNode.requestFocus();
        return;
      }
      final captionMissing =
          _currentStep == 1 && !_hasAnyCaption;
      setState(() {
        _errorMessage = invalidSettings != null || error == _captionLimitError
            ? null : error;
        _captionRequired = captionMissing;
        _platformValidationTarget = invalidSettings;
      });
      if (captionMissing) _focusRequiredCaption();
      if (invalidSettings != null) {
        _revealPlatformValidation(invalidSettings);
      } else {
        _revealFormError();
      }
      return;
    }
    final leavingCaption = _currentStep == 1;
    final caption = _captionController.text.trim();
    final source = _localFilePathController.text;
    final generation = _captionGeneration;
    await _goToStep((_currentStep + 1).clamp(0, 3), validateReview: false);
    if (leavingCaption && _currentStep == 2) {
      unawaited(_rememberCaptionEdit(caption, source, generation));
    }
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

  void _revealFormError() {
    if (!mounted || !_formScrollController.hasClients) return;
    _formScrollController.jumpTo(0);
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
      if (_formSnapshot != _savedFormSnapshot) {
        final action = await showDialog<String>(
            context: context,
            builder: (dialogContext) => AlertDialog(
                  key: const ValueKey('uploader-exit-dialog'),
                  scrollable: MediaQuery.textScalerOf(dialogContext).scale(14) > 20,
                  title: const UploaderText('เก็บโพสต์นี้ไว้ไหม?'),
                  content: const UploaderText(
                      'เก็บร่างไว้ในเครื่องเพื่อกลับมาแก้ต่อ ยังไม่ส่งไปโซเชียลและไม่ใช้หน่วยโพสต์'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialogContext, 'cancel'),
                        child: const UploaderText('แก้ไขต่อ')),
                    TextButton(
                        onPressed: () =>
                            Navigator.pop(dialogContext, 'discard'),
                        child: const UploaderText('ออกโดยไม่บันทึก')),
                    FilledButton(
                        onPressed: !_draftStoreAvailable ||
                                _localFilePathController.text.trim().isEmpty ||
                                _isGeneratingCaption
                            ? null
                            : () => Navigator.pop(dialogContext, 'save'),
                        child: const UploaderText('บันทึกแล้วออก')),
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

  Future<void> _openVideoPreview() async {
    final path = _localFilePathController.text.trim();
    if (path.isEmpty) return;
    await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => PostVideoPreviewScreen(
            videoFile: File(path),
            videoName: _selectedVideoName ??
                uploaderText(context, 'คลิปของคุณ', 'Your video'))));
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
    ValueNotifier<({int completed, int total, bool cancelled})>? progress;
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
        ),
      ));
      if (plan == null || isCancelled()) return;
      if (owner == null ||
          !PostDeeAuthSessionStore.instance.session.isSignedIn) {
        setState(() =>
            _errorMessage = 'ลงชื่อเข้าใช้ก่อนเก็บตอนที่แบ่งเป็นร่าง');
        return;
      }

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
      if (isCancelled()) return;
      final store = await _resolveDraftStore();
      if (isCancelled() || !mounted) return;
      if (store == null) {
        setState(() =>
            _errorMessage = 'เปิดพื้นที่เก็บร่างไม่ได้ กรุณาลองอีกครั้ง');
        return;
      }

      final notifier = ValueNotifier(
          (completed: 0, total: plan.groupedParts.length, cancelled: false));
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
                  const LinearProgressIndicator(),
                  const SizedBox(height: AppTheme.spaceMd),
                  Text(uploaderText(
                      dialogContext,
                      'เตรียมแล้ว ${value.completed} / ${value.total} รายการ',
                      '${value.completed} / ${value.total} items prepared')),
                  const SizedBox(height: AppTheme.spaceSm),
                  Text(uploaderText(
                      dialogContext,
                      'ต้นฉบับเก็บเป็นร่างแล้ว · ยังไม่อัปโหลด ไม่โพสต์ และไม่ใช้โควตา',
                      'Original saved as a draft · No upload, posts or post units used')),
                  const SizedBox(height: AppTheme.spaceMd),
                  OutlinedButton(
                    key: const ValueKey('uploader-clip-split-cancel'),
                    onPressed: value.cancelled
                        ? null
                        : () {
                            cancelled = true;
                            notifier.value = (
                              completed: value.completed,
                              total: value.total,
                              cancelled: true,
                            );
                          },
                    child: Text(uploaderText(
                        dialogContext,
                        value.cancelled ? 'กำลังหยุด...' : 'หยุดเตรียมคลิป',
                        value.cancelled ? 'Stopping...' : 'Stop preparation')),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      unawaited(navigator.push(progressRoute));
      final sourceFile = File(sourcePath);
      final batch = await ClipSplitDraftService(segmenter: widget.segmentClip)(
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
          onProgress: (completed, total) {
            if (isCancelled()) return;
            notifier.value = (
              completed: completed,
              total: total,
              cancelled: false,
            );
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
      await _openSavedClipGroup(batch.group!.id);
    } on ClipSplitDraftException catch (error) {
      if (!mounted || !session.isCurrent) return;
      setState(() {
        _errorMessage = error.residualDraftIds.isNotEmpty
                ? 'เตรียมคลิปไม่ครบ มีบางร่างที่เก็บไว้ กรุณาตรวจรายการฉบับร่างก่อนลองใหม่'
                : error.cleanupFailed
                    ? 'เตรียมคลิปไม่สำเร็จ และยังล้างไฟล์ชั่วคราวไม่ครบ ต้นฉบับยังอยู่ กรุณาตรวจพื้นที่ว่าง'
                : error.isCancelled
                    ? 'หยุดเตรียมคลิปแล้ว ต้นฉบับยังอยู่ในฉบับร่าง'
                    : 'แบ่งคลิปไม่สำเร็จ ตรวจสอบพื้นที่ว่างแล้วลองใหม่ ต้นฉบับยังอยู่ในฉบับร่าง';
        _successMessage = null;
      });
      unawaited(_loadDrafts());
    } catch (_) {
      if (!mounted || !session.isCurrent) return;
      setState(() {
        _errorMessage = 'แบ่งคลิปไม่สำเร็จ ต้นฉบับยังอยู่ กรุณาลองอีกครั้ง';
        _successMessage = null;
      });
    } finally {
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
    final caption = _captionController.text;
    final settings = _resolvedPlatformSettings.resolvedForCaption(caption);
    final identities = _reviewIdentities;
    final selected = SocialPlatform.values.where(_selectedPlatforms.contains);
    final preview = PublishPostPreviewData(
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
              scheduledAt: _readScheduledAt(),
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

  Future<void> _loadVideoPoster() async {
    final generation = ++_posterGeneration;
    final previous = _videoPoster;
    _videoPoster = null;
    if (previous != null) unawaited(previous.cleanupTemporaryFiles());
    // The native processor is available on the mobile targets only.
    if (!Platform.isAndroid && !Platform.isIOS) return;
    final path = _localFilePathController.text.trim();
    if (path.isEmpty) return;
    CoverEditorResult? poster;
    try {
      poster = await FfmpegCoverImageProcessor().call(CoverImageRequest(
        videoFile: File(path),
        fileName: _selectedVideoName ?? 'clip.mp4',
        design: const CoverDesign(),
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
    _aiGuidanceController.addListener(_queueClipGroupCaptionNotifications);
    unawaited(_loadConnections());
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
    // Prepared caption media belongs to the previous clip.
    _replaceCaptionPreparation(null);
    _smartPreviewFailed = false;
    _postQuotaRequestId++;
    setState(() {
      _postQuota = null;
      _isLoadingPostQuota = false;
      _postQuotaLoadFailed = false;
    });
    unawaited(_loadPostQuota());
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
      if (limit == null ||
          used == null ||
          remaining == null ||
          limit < 0 ||
          used < 0 ||
          remaining < 0 ||
          remaining > limit ||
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

  Future<void> _loadCaptionWritingStyle() async {
    final owner = _captionStyleOwner;
    final generation = ++_captionStyleGeneration;
    if (owner == null) return;
    unawaited(_loadCaptionTier(owner));
    if (_isClipGroupSharedCaption) _clipGroupCaptionStyleLoads++;
    try {
      final profile = await widget.captionWritingStyleStore.load(owner);
      if (!_captionStyleIsCurrent(owner, generation)) return;
      setState(() {
        _captionWritingProfile = profile;
        _captionStyleLoaded = true;
      });
    } catch (_) {
      // Optional local preferences must not prevent the existing AI flow.
      if (!_captionStyleIsCurrent(owner, generation)) return;
      setState(
          () => _captionWritingProfile = const CaptionWritingStyleProfile());
    } finally {
      if (_isClipGroupSharedCaption) {
        _clipGroupCaptionStyleLoads--;
        if (mounted) setState(() {});
      }
    }
  }

  Future<bool> _saveCaptionWritingStyle(CaptionWritingStyleProfile profile,
      {bool Function()? isCurrent}) async {
    final owner = _captionStyleOwner;
    if (owner == null || _isSavingCaptionStyle) return false;
    final generation = ++_captionStyleGeneration;
    if (!_captionStyleIsCurrent(owner, generation) ||
        (isCurrent != null && !isCurrent())) {
      return false;
    }
    setState(() => _isSavingCaptionStyle = true);
    try {
      await widget.captionWritingStyleStore.save(owner, profile);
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
        _captionWritingProfile = profile;
        _captionStyleLoaded = true;
        _captionStyleError = null;
      });
      return true;
    } finally {
      if (_captionStyleIsCurrent(owner, generation)) {
        setState(() => _isSavingCaptionStyle = false);
      }
    }
  }

  Future<void> _rememberCaptionEdit(
      String caption, String source, int generation) async {
    if (_platformSettings.usePlatformCaptions) return;
    final owner = _captionStyleOwner;
    bool stillCurrent() =>
        mounted &&
        owner != null &&
        owner == PostDeeAuthSessionStore.instance.session.stableUserId &&
        generation == _captionGeneration &&
        source == _localFilePathController.text &&
        caption == _captionController.text.trim();
    await _captionStyleLoadFuture;
    if (!stillCurrent() ||
        !_captionStyleLoaded ||
        _captionNeedsReview ||
        !_captionWritingProfile.rememberEdits ||
        caption.isEmpty ||
        _acceptedAiCaption == null ||
        _acceptedAiCaption!.trim() == caption ||
        _acceptedAiCaptionOwner != owner ||
        _acceptedAiCaptionSource != source) {
      return;
    }
    final profile = _captionWritingProfile.withLearnedCaption(caption);
    if (jsonEncode(profile.toJson()) ==
        jsonEncode(_captionWritingProfile.toJson())) {
      return;
    }
    try {
      await _saveCaptionWritingStyle(profile, isCurrent: stillCurrent);
      if (!stillCurrent()) return;
    } catch (_) {
      if (!stillCurrent()) return;
      setState(() =>
          _captionStyleError = 'จำรูปแบบข้อความไม่สำเร็จ กรุณาลองใหม่ภายหลัง');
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
    await _captionStyleLoadFuture;
    if (!mounted ||
        owner == null ||
        owner != PostDeeAuthSessionStore.instance.session.stableUserId ||
        source != _localFilePathController.text ||
        captionGeneration != _captionGeneration) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        _captionStyleSheetContext = sheetContext;
        return _CaptionWritingStyleSheet(
          profile: _captionWritingProfile,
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
                isCurrent: stillCurrent);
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
      _scheduleSubscription = null;
      _isLoadingScheduleSubscription = false;
      _selectedPlatforms.clear();
      _draftUnavailablePlatforms.clear();
      _connectedPlatforms.clear();
      _connectionDetails.clear();
      _channelReadiness.clear();
      _channelReadinessSupported = false;
      _channelReadinessError = null;
      _platformSettings = const PlatformPublishSettings();
      _platformValidationTarget = null;
      _recoveredPost = null;
      _platformSettingsFromRestoredDraft = false;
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
        _channelReadinessError = null;
      });
    }

    try {
      final loader =
          widget.loadSocialConnections ?? _apiClient.listSocialConnections;
      final results = await loader();
      if (!isCurrent()) return;

      final connected = results
          .where((result) => result.connected)
          .map((result) => _platformFromApiValue(result.platform))
          .whereType<SocialPlatform>()
          .toSet();
      final connectionDetails = <SocialPlatform, SocialConnectionResult>{};
      for (final result in results.where((result) => result.connected)) {
        final platform = _platformFromApiValue(result.platform);
        if (platform != null) connectionDetails[platform] = result;
      }

      List<SocialPublishingConnectionReadiness>? readiness;
      String? readinessError;
      try {
        readiness = await _fetchChannelReadiness();
      } catch (error) {
        readinessError = apiErrorMessage(error,
            fallbackMessage:
                'ตรวจสิทธิ์เผยแพร่ไม่สำเร็จ กรุณารีเฟรชช่องทางก่อนโพสต์');
      }
      if (!isCurrent()) return;

      for (final value
          in readiness ?? <SocialPublishingConnectionReadiness>[]) {
        final platform = _platformFromApiValue(value.platform);
        final connection = connectionDetails[platform];
        if (connection == null) continue;
        if ((value.connectionId != null &&
                connection.connectionId != null &&
                value.connectionId != connection.connectionId) ||
            (connection.connectionRevision != null &&
                value.connectionRevision != connection.connectionRevision)) {
          readinessError =
              'บัญชี ${publishReviewPlatformLabel(platform!)} เปลี่ยนแล้ว '
              'กรุณารีเฟรชช่องทางและตรวจทานใหม่';
          break;
        }
      }

      setState(() {
        final previousTikTokBinding = _tikTokConnectionBinding();
        _connectionsOwnerUserId = owner;
        final desiredPlatforms = {
          ..._selectedPlatforms,
          ..._draftUnavailablePlatforms,
        };
        _connectedPlatforms
          ..clear()
          ..addAll(connected);
        _connectionDetails
          ..clear()
          ..addAll(connectionDetails);
        _channelReadinessSupported = readiness != null;
        _channelReadinessError = readinessError;
        _channelReadiness.clear();
        for (final value
            in readiness ?? <SocialPublishingConnectionReadiness>[]) {
          final platform = _platformFromApiValue(value.platform);
          if (platform != null) _channelReadiness[platform] = value;
        }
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
        if (previousTikTokBinding != _tikTokConnectionBinding()) {
          _clearTikTokFreshness();
        }
      });
    } catch (_) {
      if (!isCurrent()) return;
      setState(() {
        _draftUnavailablePlatforms.addAll(_selectedPlatforms);
        _connectedPlatforms.clear();
        _connectionDetails.clear();
        _selectedPlatforms.clear();
        _connectionsErrorMessage =
            'ตรวจสอบช่องทางที่เชื่อมต่อไม่สำเร็จ ลองใหม่อีกครั้ง';
      });
    } finally {
      if (isCurrent()) {
        setState(() => _isLoadingConnections = false);
        unawaited(_loadTikTokDurationLimit());
      }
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
          'ยังยืนยันบัญชีหรือเพจปลายทางไม่ได้ กรุณารีเฟรชช่องทางหรือเชื่อมต่อใหม่';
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

  bool get _hasNonVerticalVideo {
    final width = _readPositiveInt(_widthController);
    final height = _readPositiveInt(_heightController);
    return width != null &&
        height != null &&
        !_isVerticalNineBySixteen(width: width, height: height);
  }

  // Warn as soon as the clip is picked. Posting still rejects it at submit,
  // but AI captions accept any ratio, so the seller may continue.
  Widget _buildAspectWarning() {
    if (!_hasNonVerticalVideo) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        liveRegion: true,
        child: PostDeeNotice(
          key: const ValueKey('uploader-aspect-warning'),
          message: uploaderText(
              context,
              'คลิปนี้ไม่ใช่แนวตั้ง 9:16 จึงโพสต์ไม่ได้ เปลี่ยนเป็นคลิปแนวตั้ง เช่น 1080x1920',
              'This video is not vertical 9:16, so it cannot be posted. Choose a vertical video such as 1080x1920.'),
          icon: Icons.crop_portrait_rounded,
          color: Theme.of(context).colorScheme.error,
        ),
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
      margin: const EdgeInsets.only(top: 12),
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
    _clipSplitGeneration++;
    _replaceCaptionPreparation(null);
    WidgetsBinding.instance.removeObserver(this);
    PostDeeAuthSessionStore.instance
        .removeListener(_handleCaptionQuotaSessionChanged);
    _captionQuotaRequestId++;
    _connectionLoadGeneration++;
    _videoDurationReadGeneration++;
    _cancelVideoDurationRead();
    _postQuotaRequestId++;
    _localFilePathController.removeListener(_handlePostQuotaClipChanged);
    _aiGuidanceController.removeListener(_queueClipGroupCaptionNotifications);
    _captionGeneration++;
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
        _errorMessage = 'เลือกวิดีโอจริงจากเครื่องก่อนแต่งหน้าปก';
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
      _successMessage = 'บันทึกหน้าปกแล้ว';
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

  bool _isVerticalNineBySixteen({
    required int width,
    required int height,
  }) {
    if (height <= width) {
      return false;
    }

    final expectedHeight = width * 16 / 9;
    final tolerance = expectedHeight * 0.02;

    return (height - expectedHeight).abs() <= tolerance;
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
      languageCode: reviewUsesThai(context) ? 'th' : 'en',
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
  Future<_PreparedCaptionMedia> _prepareCaptionMedia(String tier) async {
    try {
      return await _prepareCaptionMediaOrThrow(tier);
    } catch (_) {
      return const _PreparedCaptionMediaFailed(
          'เกิดข้อผิดพลาดระหว่างให้ AI คิดแคปชั่น');
    }
  }

  Future<_PreparedCaptionMedia> _prepareCaptionMediaOrThrow(String tier) async {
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
          'เลือกคลิปจริงจากเครื่องก่อนให้ AI คิดแคปชั่น');
    }
    if (!localVideoFile.existsSync()) {
      return const _PreparedCaptionMediaFailed('ไม่พบไฟล์วิดีโอในเครื่อง');
    }
    sizeBytes ??= localVideoFile.lengthSync();
    if (fileName.isEmpty || sizeBytes < 1) {
      return const _PreparedCaptionMediaFailed('ไฟล์วิดีโอที่เลือกมีข้อมูลไม่ครบ');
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
      return _prepareCaptionPreview(localVideoFile, smart: true);
    }

    // A bigger clip could only ever get the template caption, so Standard
    // sends its audio instead and still gets a real AI caption.
    AiEditAudioArtifact audio;
    try {
      audio = await (widget.extractCaptionAudio ?? AiEditAudioExtractor().extract)(
          localVideoFile);
    } on AiEditAudioExtractionException {
      // A silent clip can still contain useful visual evidence. Keep the
      // upload inside the API media budget instead of sending a doomed file.
      return _prepareCaptionPreview(localVideoFile, smart: false);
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
      {required bool smart}) async {
    AiEditVisualProxyArtifact? proxy;
    try {
      proxy = await (widget.extractCaptionVisualProxy ??
          AiEditVisualProxyExtractor.captionPreview().extract)(source);
      final size = proxy.file.lengthSync();
      if (size < 1 || size > aiCaptionClipMaxBytes) {
        throw const AiEditVisualProxyException(
            AiEditVisualProxyFailure.emptyOutput);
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
      _aiCaptionExpanded &&
      !_isGeneratingCaption &&
      _captionQuota?.isPaid == true &&
      _localFilePathController.text.trim().isNotEmpty;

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
    _replaceCaptionPreparation(_CaptionPreparation(
      sourcePath: sourcePath,
      tier: tier,
      media: _prepareCaptionMedia(tier),
      frames: current != null && current.sourcePath == sourcePath
          ? current.takeFramesForReuse()
          : _prepareCaptionFrames(sourcePath),
    ));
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
    return _CaptionPreparation(
      sourcePath: sourcePath,
      tier: tier,
      media: _prepareCaptionMedia(tier),
      frames: reusedFrames ?? _prepareCaptionFrames(sourcePath),
    );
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
              _successMessage = 'ลิงก์อัปโหลดหมดอายุ กำลังลองใหม่...';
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

  Future<void> _loadTemplates() async {
    setState(() {
      _isLoadingTemplates = true;
      _templateErrorMessage = null;
    });

    try {
      final loader = widget.loadTemplates ?? _apiClient.listTemplates;
      final templates = await loader();

      if (!mounted) {
        return;
      }

      setState(() {
        _templates
          ..clear()
          ..addAll(templates);
      });
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _templateErrorMessage = error.message;
      });
    } on SocketException {
      if (!mounted) {
        return;
      }

      setState(() {
        _templateErrorMessage = 'เชื่อมต่อ PostDee API ไม่ได้';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _templateErrorMessage = 'เกิดข้อผิดพลาดระหว่างโหลดเทมเพลต';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingTemplates = false;
        });
      }
    }
  }

  void _insertTemplate(TextTemplateResult template) {
    final currentCaption = _captionController.text.trimRight();
    final nextCaption = currentCaption.isEmpty
        ? template.body
        : '$currentCaption\n\n${template.body}';

    _captionController.value = TextEditingValue(
      text: nextCaption,
      selection: TextSelection.collapsed(offset: nextCaption.length),
    );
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
      _clearCaptionLearningBaseline();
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
      _clearCaptionLearningBaseline();
      _clearDraftSavedFeedback();
      _aiCaptionErrorMessage = null;
    });
  }

  String _aiCaptionTargetSnapshot() => jsonEncode([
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
      _platformSettings = _platformSettings.copyWith(platformCaptions: restored);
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
    return '$message${caption.quota.charged ? '' : ' · ไม่หักโควตา AI'}';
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
        _isChoosingCaption = true;
      });
      try {
        if (advanced) {
          final accepted = await showModalBottomSheet<bool>(context: context,
              isScrollControlled: true, useSafeArea: true, builder: (sheetContext) {
            _platformCaptionPreviewContext = sheetContext;
            return PlatformCaptionPreviewSheet(captions: result.captions,
                isFallback: false, charged: result.creditsUsed > 0,
                creditsUsed: result.creditsUsed);
          });
          if (accepted != true) return;
        } else {
          selectedCaption = await showModalBottomSheet<String>(context: context,
              isScrollControlled: true, useSafeArea: true, builder: (sheetContext) {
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
        _platformSettings = _platformSettings.copyWith(platformCaptions: {
          ..._platformSettings.platformCaptions, ...result.captions,
        });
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
          seoKeywords: List.of(_aiCaptionSeoKeywords));
        _captionController.value = TextEditingValue(text: selectedCaption,
            selection: TextSelection.collapsed(offset: selectedCaption.length));
        _captionNeedsReview = false;
        _acceptedAiCaption = selectedCaption;
        _captionRevealRevision++;
        _aiCaptionSeoKeywords = result.seoKeywords;
      }
      _acceptedAiCaptionOwner = result.session.userId;
      _acceptedAiCaptionSource = result.sourcePath;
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
    final requiredCredits = (advanced ? requestedPlatforms.length : 1) *
        captionCreditsPerChannel(tier);
    if (_captionQuota?.isPaid == true &&
        _captionQuota!.availableCount < requiredCredits) {
      setState(() => _aiCaptionErrorMessage =
          _insufficientCaptionCreditsMessage(requiredCredits, tier));
      return;
    }
    final generation = ++_captionGeneration;
    // The limit counts from the tap and includes preparing and uploading.
    final timeLimit = aiCaptionTimeLimit(tier);
    final startedAt = clock.now();
    Duration remaining() => timeLimit - clock.now().difference(startedAt);
    Future<T> withinTimeLimit<T>(Future<T> step) {
      final left = remaining();
      if (left <= Duration.zero) {
        step.ignore();
        return Future<T>.error(const _CaptionTimeLimitException());
      }
      return step.timeout(left,
          onTimeout: () => throw const _CaptionTimeLimitException());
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

    if (selectedVideoName.isEmpty) {
      setState(() {
        _aiCaptionErrorMessage =
            'เลือกคลิปก่อน แล้ว AI จะคิดแคปชั่นจากเสียงในคลิปนั้น';
      });
      return;
    }

    var quotaUpdated = false;
    final quotaRequestId = ++_captionQuotaRequestId;
    setState(() {
      _isGeneratingCaption = true;
      _isLoadingCaptionQuota = false;
      _aiCaptionErrorMessage = null;
      _aiCaptionInfoMessage = null;
      _smartPreviewFailed = false;
      _aiCaptionProgressMessage = tier == captionTierSmart
          ? 'กำลังเตรียมวิดีโอให้ AI ดู'
          : 'กำลังเตรียมคลิปให้ AI';
    });

    try {
      await withinTimeLimit(Future<void>.value(_captionStyleLoadFuture));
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
      try {
        final prepared = await withinTimeLimit(preparation.media);
        if (!stillCurrent()) return;
        if (mounted) {
          setState(() => _aiCaptionProgressMessage = 'กำลังส่งคลิปให้ AI');
        }
        final uploaded = await withinTimeLimit(
            _uploadSelectedClipForAiCaption(prepared, stillCurrent));
        if (!stillCurrent() || uploaded == null) return;
        clipMedia = uploaded;
        framesHandedOff = true;
        selectedFrameKeys = await withinTimeLimit(preparation.frames.then(
            (frames) => _uploadAiCaptionFrames(
                frames, preparation.sourcePath, stillCurrent)));
        if (!stillCurrent()) return;
      } finally {
        // Frames that never reached the upload step are deleted here.
        if (!framesHandedOff) {
          unawaited(preparation.discard(File(preparation.sourcePath)));
        }
      }
      if (mounted) {
        setState(() => _aiCaptionProgressMessage = 'AI กำลังเขียนแคปชั่น');
      }

      final guidance = _aiGuidanceController.text.trim();
      final generator =
          widget.generateRealClipCaption ?? _apiClient.generateCaptionFromClip;
      if (_isClipGroupSharedCaption &&
          !await _validateInlineCaptionContext(stillCurrent)) {
        return;
      }
      if (!mounted || !stillCurrent()) return;
      final appLanguage = reviewUsesThai(context) ? 'th' : 'en';
      final requestContext = _captionInputContext();
      final caption = await withinTimeLimit(generator(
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
          captionTier: tier,
          // The client closes the request at the limit so the server refunds.
          clientTimeout: remaining(),
        ),
      ));
      final nextCaption = _formatRealClipCaption(caption);

      // Usage was committed even if the seller edited text or rejects preview.
      if (mounted &&
          quotaSession.isCurrent &&
          quotaRequestId == _captionQuotaRequestId) {
        setState(() {
          _captionQuota = CaptionQuotaResult(
              plan: subscription.plan,
              quota: caption.quota,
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
            .toList());
      setState(() => _latestGeneratedCaption = generated);
      if (!textUnchanged()) {
        setState(() => _aiCaptionErrorMessage =
            'คุณแก้ข้อความระหว่างที่ AI ทำงาน จึงเก็บข้อความที่คุณเขียนไว้');
        return;
      }
      await _reviewCaptionResult(generated, stillCurrent, textUnchanged);
    } on _ObsoleteCaptionException {
      // A stale inline source keeps its existing text and the contextual error.
    } on ApiException catch (error) {
      if (!stillCurrent()) {
        return;
      }

      setState(() {
        _aiCaptionErrorMessage = switch (error.code) {
          'PAID_PLAN_REQUIRED' ||
          'PRO_REQUIRED' =>
            'AI แคปชั่นใช้ได้ในแพ็กเกจ Starter หรือ Pro กรุณาตรวจสอบแพ็กเกจของคุณ',
          'AI_CAPTION_QUOTA_REACHED' =>
            requiredCredits > 1
                ? _insufficientCaptionCreditsMessage(requiredCredits, tier)
                : 'ใช้โควตา AI แคปชั่นของเดือนนี้ครบแล้ว สมาชิก Starter หรือ Pro ดูแพ็กเติมได้ในหน้าเลือกแพ็กเกจ หรือรอรอบเดือนถัดไป',
          'AI_CAPTION_COST_CONFIRMATION_REQUIRED' =>
            'กรุณาอัปเดตแอปหรือตรวจสอบช่องทางที่เลือก แล้วลองสร้างแคปชั่นใหม่',
          // The server refunds a timed-out request and a client that left.
          'CAPTION_GENERATION_TIMEOUT' || apiRequestTimeoutCode =>
            aiCaptionBusyMessage,
          'AI_CAPTION_TIER_UNAVAILABLE' =>
            'โหมดฉลาดพิเศษยังใช้ไม่ได้ตอนนี้ ใช้โหมดมาตรฐานแทน ไม่เสียเครดิต',
          'UPLOAD_AI_CAPTION_VIDEO_INVALID' =>
            'อัปโหลดคลิปให้ AI ไม่สำเร็จ กรุณาเลือกไฟล์ MP4 ที่มีขนาดไม่เกินกำหนด',
          _ => apiErrorMessage(error,
              fallbackMessage:
                  'ให้ AI คิดแคปชั่นไม่สำเร็จ กรุณาลองใหม่อีกครั้ง'),
        };
      });
    } on SocketException {
      if (!stillCurrent()) {
        return;
      }

      setState(() {
        _aiCaptionErrorMessage = 'เชื่อมต่อ PostDee API ไม่ได้';
      });
    } on _CaptionTimeLimitException {
      // Preparing, uploading or the AI ran past the mode's limit. Nothing was
      // charged: the request either never started or was closed at the limit.
      if (!stillCurrent()) {
        return;
      }

      setState(() {
        _aiCaptionErrorMessage = aiCaptionBusyMessage;
      });
    } catch (_) {
      if (!stillCurrent()) {
        return;
      }

      setState(() {
        _aiCaptionErrorMessage = 'เกิดข้อผิดพลาดระหว่างให้ AI คิดแคปชั่น';
      });
    } finally {
      if (mounted && generation == _captionGeneration) {
        setState(() {
          _isGeneratingCaption = false;
          _isChoosingCaption = false;
          _aiCaptionProgressMessage = null;
        });
      }
      if (mounted && !quotaUpdated) unawaited(_loadCaptionQuota());
    }
  }

  String _insufficientCaptionCreditsMessage(int requiredCredits, String tier) =>
      tier == captionTierSmart
          ? 'เครดิตไม่พอ ต้องใช้ $requiredCredits เครดิต ลองโหมดมาตรฐาน ลดช่องทาง หรือเติมเครดิต'
          : 'เครดิตไม่พอ ต้องใช้ $requiredCredits เครดิต ลดช่องทางหรือเติมเครดิตแล้วลองใหม่';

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
            'เปิดการตั้งค่า TikTok เพื่อเลือกการมองเห็นและยืนยันก่อนโพสต์';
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

  Future<WatermarkedVideoResult> _applyAutoWatermark({
    required File inputFile,
    required String fileName,
  }) {
    final watermarkVideo =
        widget.watermarkVideo ?? FfmpegWatermarkVideoProcessor().call;

    return watermarkVideo(
      WatermarkVideoRequest(
        inputFile: inputFile,
        fileName: fileName,
      ),
    );
  }

  Future<void> _pickVideoFile() async {
    if (widget.clipGroupEditor) return;
    final picker = widget.pickVideo ?? GalleryVideoPicker().pickVideo;

    try {
      final video = await picker();

      if (!mounted || video == null) {
        return;
      }

      final fileName = video.name.trim().isNotEmpty
          ? video.name.trim()
          : _readFileNameFromPath(video.path);

      if (fileName.isEmpty ||
          video.path.trim().isEmpty ||
          video.sizeBytes < 1) {
        setState(() {
          _errorMessage = 'ไฟล์วิดีโอที่เลือกมีข้อมูลไม่ครบ';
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
        if (sourceChanged) {
          // A different video needs its own declarations and consent. Carry
          // only reusable choices, just as when starting another composer.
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
        _selectedVideoName = fileName;
        _setVideoDuration(video.durationSeconds);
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
      setState(() {
        _errorMessage = 'เลือกวิดีโอไม่ได้: $error';
        _successMessage = null;
      });
    }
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
        title: const UploaderText('เริ่มรายการโพสต์ใหม่?'),
        content: const UploaderText(
          'กรุณาตรวจหน้ารายการโพสต์และแพลตฟอร์มปลายทางก่อน '
          'เพราะรายการเดิมอาจถูกส่งไปแล้ว การเริ่มรายการใหม่อาจโพสต์ซ้ำได้',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const UploaderText('ยกเลิก'),
          ),
          FilledButton(
            key: const ValueKey('publish-new-attempt-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const UploaderText('ตรวจแล้ว เริ่มรายการใหม่'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final previousDraftId = _activeDraftId;
    final previousCreatedAt = _activeDraftCreatedAt;
    final previousUploadedMedia = _activeDraftUploadedMedia;
    final previousClipGroupId = _activeClipGroupId;
    final previousIsClipGroupSource = _activeIsClipGroupSource;
    setState(() {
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
      });
      return;
    }
    setState(() {
      _successMessage =
          'สร้างร่างสำหรับรายการโพสต์ใหม่แล้ว กรุณาตรวจทานก่อนโพสต์';
    });
  }

  Future<PublishDraft?> _persistCurrentDraft({
    required bool showSavedMessage,
  }) async {
    if (_clipCaptionComposer != null) {
      return _persistCaptionComposer(showSavedMessage: showSavedMessage);
    }
    if (_isClipGroupSharedCaption) return null;
    if (_isSavingDraft || _isSubmitting || _isGeneratingCaption) return null;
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
      return null;
    } on PublishDraftValidationException catch (error) {
      if (!mounted) return null;
      setState(() => _errorMessage = error.message);
      return null;
    } catch (_) {
      if (!mounted) return null;
      setState(() => _errorMessage = 'บันทึกร่างในเครื่องไม่สำเร็จ');
      return null;
    } finally {
      if (mounted) setState(() => _isSavingDraft = false);
    }
  }

  Future<PublishDraft?> _persistCurrentDraftWhileLocked({
    required bool showSavedMessage,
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
      final saved = await store.saveDraft(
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
            ? 'บันทึกร่างในเครื่องแล้ว · ยังไม่อัปโหลด ไม่โพสต์ และไม่ใช้โควตา'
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
    final needsDurationProof = receipt.videoDurationSeconds == null ||
        !receipt.videoDurationSeconds!.isFinite ||
        receipt.videoDurationSeconds! <= 0;
    final durationProblem = validatePlatformVideoDuration(
      platform: SocialPlatform.tiktok,
      durationSeconds: receipt.videoDurationSeconds,
      tikTokMaxDurationSeconds:
          _platformSettings.tiktokPublishMode == TikTokPublishMode.directPost
              ? _tikTokPublishingOptions?.creatorInfo.maxVideoPostDurationSec
              : null,
    );
    if (receipt.videoPreparationPolicy == tikTokVideoPreparationPolicy &&
        !needsDurationProof &&
        durationProblem == null) {
      return false;
    }
    setState(() {
      final id = _activeDraftId;
      if (id != null) _blockedSubmissionDraftIds.add(id);
      _errorMessage = needsDurationProof
          ? 'ร่างนี้มีไฟล์อัปโหลดเดิมที่ยังไม่มีข้อมูลระยะเวลาสำหรับ TikTok กรุณาตรวจรายการเดิมก่อนเริ่มรายการโพสต์ใหม่'
          : durationProblem != null
              ? '${durationProblem.message} กรุณาตรวจรายการเดิมก่อนเริ่มรายการโพสต์ใหม่'
              : 'ร่างนี้มีไฟล์อัปโหลดเดิมที่ยังไม่ผ่านการเตรียมวิดีโอ TikTok '
                  'กรุณาตรวจรายการโพสต์และปลายทางก่อนเริ่มรายการโพสต์ใหม่';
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
      _errorMessage = 'บัญชีที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดรายการฉบับร่างใหม่';
      _successMessage = null;
    });
  }

  CoverEditorResult? _clearActiveDraftFormState() {
    _clipCaptionComposer?.dispose();
    _clipCaptionComposer=null;
    _invalidateAiCaption();
    _clearTikTokFreshness();
    final previousCover = _coverResult;
    final activeDraftId = _activeDraftId;
    if (activeDraftId != null) {
      _blockedSubmissionDraftIds.remove(activeDraftId);
    }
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
    _selectedPlatforms.clear();
    _draftUnavailablePlatforms.clear();
    _platformSettings = const PlatformPublishSettings();
    _platformValidationTarget = null;
    _recoveredPost = null;
    _platformSettingsFromRestoredDraft = false;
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
      _activeClipGroupId = draft.clipGroupId;
      _activeIsClipGroupSource = draft.isClipGroupSource;
      _platformValidationTarget = null;
      _recoveredPost = null;
      _platformSettingsFromRestoredDraft = true;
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
        youtubeCommunityGuidelinesCertified: false,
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
      _successMessage = 'เปิดฉบับร่างแล้ว';
      _errorMessage = scheduleExpired
          ? 'เวลาเดิมผ่านไปแล้ว เลือกเวลาใหม่หรือเลือกโพสต์เลยก่อนยืนยัน'
          : _draftUnavailablePlatforms.isEmpty
              ? null
              : 'บางช่องทางในร่างยังไม่ได้เชื่อมต่อ กรุณาเชื่อมใหม่ก่อนโพสต์';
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

  Future<void> _deleteDraft(PublishDraft draft) async {
    final ownerUserIdAtStart = widget.draftStore == null
        ? PostDeeAuthSessionStore.instance.session.stableUserId
        : null;
    final draftGenerationAtStart = _draftLoadGeneration;
    if (!_draftBelongsToCurrentSession(draft)) {
      _showDraftOwnerChangedError();
      return;
    }
    final store = await _resolveDraftStore();
    if (!_draftOperationStillOwned(
      ownerUserId: ownerUserIdAtStart,
      generation: draftGenerationAtStart,
    )) {
      _showDraftOwnerChangedError();
      return;
    }
    if (store == null || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: MediaQuery.textScalerOf(context).scale(14) > 20,
        title: const UploaderText('ลบฉบับร่างนี้?'),
        content: const UploaderText(
          'วิดีโอและหน้าปกที่เก็บไว้กับฉบับร่างนี้จะถูกลบจากพื้นที่ของแอป',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const UploaderText('ยกเลิก'),
          ),
          FilledButton(
            key: const ValueKey('publish-draft-delete-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const UploaderText('ลบร่าง'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (!_draftOperationStillOwned(
      ownerUserId: ownerUserIdAtStart,
      generation: draftGenerationAtStart,
    )) {
      _showDraftOwnerChangedError();
      return;
    }
    final deleted = await _deleteDraftAndConfirmAbsent(store, draft.id);
    if (!deleted) {
      if (!mounted) return;
      setState(() => _errorMessage = 'ลบฉบับร่างไม่สำเร็จ');
      return;
    }
    if (!_draftOperationStillOwned(
      ownerUserId: ownerUserIdAtStart,
      generation: draftGenerationAtStart,
    )) {
      return;
    }
    if (!mounted) return;
    CoverEditorResult? deletedDraftCover;
    setState(() {
      _drafts = _drafts.where((candidate) => candidate.id != draft.id).toList();
      if (_activeDraftId == draft.id) {
        deletedDraftCover = _clearActiveDraftFormState();
      }
      _errorMessage = null;
      _successMessage = 'ลบฉบับร่างแล้ว';
    });
    if (deletedDraftCover != null) {
      unawaited(deletedDraftCover!.cleanupTemporaryFiles());
    }

    try {
      final drafts = await store.listDrafts();
      if (mounted &&
          _draftOperationStillOwned(
            ownerUserId: ownerUserIdAtStart,
            generation: draftGenerationAtStart,
          )) {
        setState(() => _drafts =
            projectClipGroupDrafts(drafts, _clipGroupRecords.values));
      }
    } catch (_) {
      // The requested draft is already gone and the local list was updated.
      // A later screen refresh can retry loading the remaining drafts.
    }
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

  Widget _draftSheetContent(BuildContext context, Widget child) {
    if (MediaQuery.textScalerOf(context).scale(14) <= 20) return child;
    return SingleChildScrollView(
      key: const ValueKey('uploader-drafts-scroll'),
      child: child,
    );
  }

  Future<void> _openDrafts() async {
    if (_isLoadingDrafts) return;
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) {
          _draftSheetContext = sheetContext;
          return StatefulBuilder(
            builder: (context, setSheetState) => SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: _draftSheetContent(context, Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    UploaderText(
                      'ฉบับร่างในเครื่อง',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 4),
                    const UploaderText(
                      'ยังไม่อัปโหลด ไม่ส่งไปแพลตฟอร์ม และไม่ใช้โควตา',
                    ),
                    const SizedBox(height: 4),
                    const UploaderText(
                      'แอปคัดลอกวิดีโอและหน้าปกไว้ในพื้นที่แอปของเครื่องนี้ '
                      'ร่างไม่ซิงก์ข้ามอุปกรณ์ และอาจรวมอยู่ในข้อมูลสำรองของระบบ',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    const SizedBox(height: 16),
                    if (_drafts.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Center(child: UploaderText('ยังไม่มีฉบับร่างในเครื่อง')),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          primary: MediaQuery.textScalerOf(context).scale(14) > 20
                              ? false
                              : null,
                          physics: MediaQuery.textScalerOf(context).scale(14) > 20
                              ? const NeverScrollableScrollPhysics()
                              : null,
                          itemCount: clipGroupDraftList(_drafts,
                                  groups: _clipGroupRecords.values).length,
                          separatorBuilder: (_, __) => const Divider(),
                          itemBuilder: (context, index) {
                            final entry = clipGroupDraftList(_drafts,
                                groups: _clipGroupRecords.values)[index];
                            final draft = entry.primaryDraft;
                            return ListTile(
                              key: ValueKey('publish-draft-${draft.id}'),
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(entry.isGroup
                                  ? Icons.video_library_outlined
                                  : Icons.video_file_outlined),
                              title: Text(
                                entry.displayTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: entry.isGroup
                                  ? Text(uploaderText(context, 'ชุดคลิปที่บันทึกไว้',
                                      'Saved clip set'))
                                  : UploaderText(
                                      '${draft.platformApiValues.length} ช่องทาง · เก็บในเครื่อง'),
                              trailing: IconButton(
                                key: ValueKey(
                                  'publish-draft-delete-${draft.id}',
                                ),
                                tooltip: entry.isGroup
                                    ? uploaderText(context, 'ลบชุดคลิป', 'Delete clip set')
                                    : localizeUploaderMessage(context, 'ลบฉบับร่าง'),
                                onPressed: () async {
                                  if (entry.isGroup) {
                                    await _deleteClipGroupEntry(entry);
                                  } else {
                                    await _deleteDraft(draft);
                                  }
                                  if (mounted) setSheetState(() {});
                                },
                                icon: const Icon(Icons.delete_outline),
                              ),
                              onTap: () async {
                                Navigator.of(sheetContext).pop();
                                if (entry.isGroup) {
                                  await _openSavedClipGroup(entry.groupId!);
                                } else {
                                  await _restoreDraft(draft);
                                }
                              },
                            );
                          },
                        ),
                      ),
                  ],
                )),
              ),
            ),
          );
        },
      );
    } finally {
      _draftSheetContext = null;
    }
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
        _errorMessage = 'กำลังตรวจสอบช่องทางที่เชื่อมต่อ กรุณารอสักครู่';
        _successMessage = null;
      });
      return;
    }

    if (_connectionsErrorMessage == null &&
        _draftUnavailablePlatforms.isNotEmpty) {
      setState(() {
        _errorMessage = 'เชื่อมช่องทางที่เก็บไว้ในร่างให้ครบก่อนโพสต์: '
            '${_draftUnavailablePlatforms.map((platform) => platform.label).join(', ')}';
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
          iconColor: const Color(0xFFF59E0B),
          iconTint: const Color(0x24F59E0B),
          title: localizeUploaderMessage(context, hasConnectionError
              ? 'ตรวจสอบช่องทางไม่ได้'
              : hasConnectedPlatforms
                  ? 'ยังไม่ได้เลือกช่องทาง'
                  : 'ยังไม่ได้เชื่อมช่องทาง'),
          body: localizeUploaderMessage(context, _connectionsErrorMessage ??
              (hasConnectedPlatforms
                  ? 'เลือกอย่างน้อย 1 ช่องทางก่อนเริ่มโพสต์'
                  : 'ต้องเชื่อมอย่างน้อย 1 ช่องทางก่อนจึงจะเริ่มโพสต์ได้')),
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

    final scheduledAt = _readScheduledAt();
    if (_scheduledAtController.text.trim().isNotEmpty && scheduledAt == null) {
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

    final selectedPlatforms =
        SocialPlatform.values.where(_selectedPlatforms.contains).toList();

    final action = await Navigator.of(context).push<PublishFlowAction>(
      MaterialPageRoute<PublishFlowAction>(
        builder: (context) => PublishFlowScreen(
          platforms: selectedPlatforms,
          isScheduled: _readScheduledAt() != null,
          publish: _createPost,
          onViewPost: _openOriginalPost,
        ),
      ),
    );

    if (!mounted) return;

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
  ]) async {
    if (widget.clipGroupEditor || _isClipGroupSharedCaption ||
        _clipCaptionComposer != null || _activeIsClipGroupSource) {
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
    try {
      return await _createPostWhileLocked(reportProgress);
    } finally {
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
            () => _errorMessage = 'ไม่พบข้อมูลการส่งเดิม ร่างยังอยู่ในเครื่อง');
        return;
      }
      final platforms = draft.platformApiValues
          .map(_platformFromApiValue)
          .whereType<SocialPlatform>()
          .toSet();
      // Historical incomplete recovery answers must remain incomplete.
      var settings = draft.platformSettings;
      if (settings.youtubeMadeForKids != null &&
          settings.youtubeContainsSyntheticMedia != null &&
          settings.youtubeCommunityGuidelinesCertified) {
        settings = settings.resolvedForCaption(draft.caption);
      }
      if (platforms.contains(SocialPlatform.tiktok) &&
          settings.tiktokPublishMode == TikTokPublishMode.directPost) {
        settings = settings.copyWith(
            tiktokVideoDurationSeconds: receipt.videoDurationSeconds);
      }
      // Look up the persisted original intent, including historical receipts.
      // This endpoint never creates, requeues, uploads, or publishes a post.
      final post = await (widget.recoverPostSubmission ??
              _apiClient.recoverPostSubmission)(
          CreatePostRequest(
              clientRequestId: draft.submissionRequestId,
              caption: _requestCaption(draft.caption, settings, platforms),
              videoS3Key: receipt.videoS3Key,
              mediaContentFingerprint: receipt.mediaContentFingerprint,
              platforms: draft.platformApiValues.toList(),
              platformSettings:
                  settings.toRecoveryApiJson(selectedPlatforms: platforms),
              scheduledAt: draft.scheduledAt,
              coverImageS3Key: receipt.coverImageS3Key,
              coverFrameTimeMs: draft.cover?.design.coverFrameTimeMs));
      if (!isCurrent()) return;
      setState(() {
        if (post == null) {
          _errorMessage =
              'ยังไม่พบรายการที่ระบบรับไว้ ร่างและข้อมูลอัปโหลดเดิมยังอยู่ '
              'ไม่ได้ส่งโพสต์ใหม่';
          return;
        }
        final status = switch (post.status.toUpperCase()) {
          'QUEUED' => 'รับรายการแล้ว กำลังรอส่ง',
          'PUBLISHING' => 'กำลังส่ง',
          'PUBLISHED' => 'ส่งสำเร็จ',
          'PARTIAL_PUBLISHED' => 'ส่งสำเร็จเพียงบางช่องทาง',
          'FAILED' => 'ส่งไม่สำเร็จ กรุณาตรวจรายละเอียดในรายการโพสต์',
          _ => 'กรุณาตรวจสถานะในรายการโพสต์',
        };
        _blockedSubmissionDraftIds.add(draftId);
        _recoveredPost = (postId: post.id, draftId: draftId,
            session: recoverySession);
        _successMessage = 'พบรายการเดิม: ${post.id} · $status · ไม่ได้ส่งซ้ำ '
            'ร่างยังอยู่ในเครื่อง';
      });
    } catch (error) {
      if (!isCurrent()) return;
      setState(() => _errorMessage = apiErrorMessage(error,
          fallbackMessage:
              'ตรวจผลการส่งเดิมไม่สำเร็จ ร่างยังอยู่ในเครื่อง กรุณาลองใหม่'));
    } finally {
      if (mounted) setState(() => _isRecoveringSubmission = false);
      if (isCurrent() && recoverySession.isCurrent) {
        unawaited(_loadPostQuota());
      }
    }
  }

  Future<QueuedPostResult?> _createPostWhileLocked(
    PublishProgressReporter? reportProgress,
  ) async {
    void report(PublishFlowStage stage, double fraction) {
      reportProgress?.call(
        PublishFlowProgress(stage: stage, fraction: fraction),
      );
    }

    report(PublishFlowStage.preparing, 0.08);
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
    final scheduledAt = _readScheduledAt();
    final isTikTokDirect = _selectedPlatforms.contains(SocialPlatform.tiktok) &&
        _platformSettings.tiktokPublishMode == TikTokPublishMode.directPost;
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
        _errorMessage = 'เลือกวิดีโอจริงจากเครื่องก่อนโพสต์';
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

    if (_scheduledAtController.text.trim().isNotEmpty && scheduledAt == null) {
      setState(() {
        _errorMessage = 'เวลาตั้งโพสต์ต้องเป็นรูปแบบ ISO ที่ถูกต้อง';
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

    if (width != null &&
        height != null &&
        !_isVerticalNineBySixteen(width: width, height: height)) {
      setState(() {
        _errorMessage = null;
        _successMessage = null;
      });
      _pendingInlineError = 'ใช้วิดีโอแนวตั้ง 9:16 เช่น 1080x1920';
      _pendingStatusSheet = const PostDeeStatusSheetData(
        icon: Icons.crop_portrait_rounded,
        iconColor: Color(0xFFEC4899),
        iconTint: Color(0x24EC4899),
        title: 'สัดส่วนวิดีโอไม่ใช่ 9:16',
        body: 'ใช้วิดีโอแนวตั้ง 9:16 เช่น 1080x1920',
        primaryLabel: 'เลือกวิดีโอใหม่',
        secondaryLabel: 'ปิด',
      );
      _pickVideoAfterStatus = true;
      return null;
    }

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
    TikTokPreparedVideoResult? generatedTikTokVideo;
    double? preparedDurationSeconds;
    var requestSettings = submittedDraft.platformSettings
        .resolvedForCaption(submittedDraft.caption);

    try {
      final checkPublishingReadiness = widget.checkPublishingReadiness ??
          _apiClient.checkPublishingReadiness;
      report(PublishFlowStage.checkingAvailability, 0.18);
      ensureSubmissionStillOwned();
      await checkPublishingReadiness();
      ensureSubmissionStillOwned();
      final submittedPlatforms = Set<SocialPlatform>.of(_selectedPlatforms);
      await _checkSelectedChannelReadiness(submittedPlatforms);
      ensureSubmissionStillOwned();

      report(PublishFlowStage.checkingPlan, 0.28);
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

      if (subscription.requiresPhoneVerification) {
        if (!mounted) {
          return null;
        }

        setState(() {
          _errorMessage = 'ยืนยันเบอร์โทรก่อนโพสต์ฟรี 3 หน่วยต่อเดือน';
        });
        return null;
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
      final cachedMedia =
          submittedDraft.uploadedMedia?.mediaContentFingerprint ==
                      mediaContentFingerprint &&
                  (!needsTikTokPreparation ||
                      submittedDraft.uploadedMedia?.videoPreparationPolicy ==
                          tikTokVideoPreparationPolicy)
              ? submittedDraft.uploadedMedia
              : null;
      var uploadedVideoS3Key = cachedMedia?.videoS3Key;
      String? coverImageS3Key = cachedMedia?.coverImageS3Key;
      var selectedCover = _coverResult;
      PublishMediaMetadata? verifiedMedia = cachedMedia?.videoMetadata;
      final needsMediaPreflight = submittedPlatforms.any((platform) =>
          platform == SocialPlatform.youtubeShorts ||
          platform == SocialPlatform.instagramReels ||
          platform == SocialPlatform.facebookReels);
      ensureSubmissionStillOwned();
      TikTokPublishingOptionsResult? directOptions;
      if (isTikTokDirect) {
        directOptions = await _revalidateTikTokDirect(requestSettings);
        ensureSubmissionStillOwned();
      }
      if (cachedMedia != null && needsMediaPreflight) {
        final problem = validatePlatformPublishPreflight(
            selectedPlatforms: submittedPlatforms,
            caption: caption,
            platformCaptions: requestSettings.usePlatformCaptions
                ? requestSettings.platformCaptions : const {},
            media: verifiedMedia,
            requireMedia: true);
        if (problem != null) {
          throw ApiException(
              verifiedMedia == null
                  ? 'ร่างนี้มีไฟล์อัปโหลดเดิมที่ยังไม่มีข้อมูลตรวจคลิป '
                      'เก็บร่างไว้แล้ว กรุณาตรวจรายการโพสต์ก่อนเริ่มรายการใหม่'
                  : problem.message,
              statusCode: 400,
              code: problem.code);
        }
      }
      unawaited(_analytics.logPublishStarted(
        platformCount: _selectedPlatforms.length,
        isScheduled: scheduledAt != null,
        watermarkEnabled: shouldApplyWatermark,
      ));

      if (cachedMedia == null) {
        if (shouldApplyWatermark) {
          if (!mounted) {
            return null;
          }

          setState(() {
            _successMessage = 'กำลังใส่ลายน้ำวิดีโอ...';
          });
          report(PublishFlowStage.applyingWatermark, 0.38);

          final watermarkedVideo = await _applyAutoWatermark(
            inputFile: localVideoFile,
            fileName: fileName,
          );
          generatedWatermarkedVideo = watermarkedVideo;
          ensureSubmissionStillOwned();

          uploadVideoFileForRequest = watermarkedVideo.file;
          uploadFileName = watermarkedVideo.fileName;
          uploadSizeBytes = watermarkedVideo.sizeBytes;
          didApplyWatermark = true;
        }

        if (needsTikTokPreparation) {
          ensureSubmissionStillOwned();
          setState(() =>
              _successMessage = 'กำลังเตรียมวิดีโอ TikTok เป็น 30 FPS...');
          report(PublishFlowStage.preparing, 0.42);
          final prepare =
              widget.prepareTikTokVideo ?? FfmpegTikTokVideoPreparer().call;
          final prepared = await prepare(TikTokVideoPreparationRequest(
            inputFile: uploadVideoFileForRequest,
            fileName: uploadFileName,
            isCancelled: () =>
                !submissionStillOwned() ||
                (isTikTokDirect &&
                    (submittedTikTokGeneration != _tikTokIntentGeneration ||
                        submittedTikTokBinding != _tikTokConnectionBinding())),
            maxDurationSeconds: platformVideoDurationRule(SocialPlatform.tiktok,
                tikTokMaxDurationSeconds: isTikTokDirect
                    ? directOptions!.creatorInfo.maxVideoPostDurationSec : null)!
                    .maximumSeconds,
          ));
          generatedTikTokVideo = prepared;
          preparedDurationSeconds = prepared.durationSeconds;
          ensureSubmissionStillOwned();
          if (prepared.videoPreparationPolicy != tikTokVideoPreparationPolicy) {
            throw const TikTokVideoPreparationException(
                'วิดีโอ TikTok ยังไม่ผ่านการตรวจ จึงหยุดก่อนอัปโหลด');
          }
          uploadVideoFileForRequest = prepared.file;
          uploadFileName = prepared.fileName;
          uploadSizeBytes = prepared.sizeBytes;
          width = prepared.width;
          height = prepared.height;
          if (isTikTokDirect) {
            requestSettings = requestSettings.copyWith(
                tiktokVideoDurationSeconds: prepared.durationSeconds);
            await _revalidateTikTokDirect(requestSettings,
                validateDuration: true);
            ensureSubmissionStillOwned();
          }
        }

        if (needsMediaPreflight) {
          try {
            verifiedMedia = await (widget.probePublishMedia ??
                const FfmpegPublishMediaProbe()
                    .call)(uploadVideoFileForRequest);
          } catch (_) {
            ensureSubmissionStillOwned();
            throw const ApiException(
                'อ่านรายละเอียดคลิปไม่สำเร็จ ยังไม่ได้อัปโหลด '
                'กรุณาลองใหม่หรือเลือกคลิปอีกครั้ง',
                statusCode: 400,
                code: 'PUBLISH_MEDIA_UNVERIFIED');
          }
          ensureSubmissionStillOwned();
          final problem = validatePlatformPublishPreflight(
              selectedPlatforms: submittedPlatforms,
              caption: caption,
              platformCaptions: requestSettings.usePlatformCaptions
                  ? requestSettings.platformCaptions : const {},
              media: verifiedMedia,
              requireMedia: true);
          if (problem != null) {
            if (problem.code.contains('DURATION')) {
              final seconds = verifiedMedia.durationSeconds;
              setState(() => _setVideoDuration(seconds));
            }
            throw ApiException(problem.message,
                statusCode: 400, code: problem.code);
          }
        }
        final rawCreateUpload = widget.createUpload ?? _apiClient.createUpload;
        final rawUploadVideoFile =
            widget.uploadVideoFile ?? _apiClient.uploadVideoFile;
        Future<UploadResult> createUpload(CreateUploadRequest request) async {
          ensureSubmissionStillOwned();
          final result = await rawCreateUpload(request);
          ensureSubmissionStillOwned();
          return result;
        }

        Future<void> uploadVideoFile(UploadResult upload, File file) async {
          ensureSubmissionStillOwned();
          await rawUploadVideoFile(upload, file);
          ensureSubmissionStillOwned();
        }

        report(PublishFlowStage.uploadingVideo, 0.5);
        final upload = await createAndUploadFileWithRetry(
          request: CreateUploadRequest(
            fileName: uploadFileName,
            contentType: 'video/mp4',
            sizeBytes: uploadSizeBytes,
            width: width,
            height: height,
          ),
          file: uploadVideoFileForRequest,
          createUpload: createUpload,
          uploadFile: uploadVideoFile,
          onRetry: () {
            report(PublishFlowStage.retryingUpload, 0.55);
            if (mounted) {
              setState(() {
                _successMessage = 'ลิงก์อัปโหลดหมดอายุ กำลังลองใหม่...';
              });
            }
          },
        );
        ensureSubmissionStillOwned();
        didUploadVideo = true;
        uploadedVideoS3Key = upload.videoS3Key;
        report(PublishFlowStage.uploadingVideo, 0.72);
        final uploadedTikTokVideo = generatedTikTokVideo;
        if (uploadedTikTokVideo != null) {
          try {
            await uploadedTikTokVideo.cleanupTemporaryFiles();
            generatedTikTokVideo = null;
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
          report(PublishFlowStage.uploadingCover, 0.8);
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
        );
        final savedReceipt =
            await _persistCurrentDraftWhileLocked(showSavedMessage: false);
        ensureSubmissionStillOwned();
        if (savedReceipt?.uploadedMedia?.mediaContentFingerprint !=
            mediaContentFingerprint) {
          throw const PublishDraftValidationException(
              'บันทึกข้อมูลอัปโหลดไม่สำเร็จ กรุณาลองใหม่');
        }
        selectedCover = _coverResult;
      } else {
        didApplyWatermark = shouldApplyWatermark;
        if (isTikTokDirect) {
          requestSettings = requestSettings.copyWith(
              tiktokVideoDurationSeconds: cachedMedia.videoDurationSeconds);
        }
      }
      final createPost = widget.createPost ?? _apiClient.createPost;
      report(PublishFlowStage.creatingPost, 0.9);
      ensureSubmissionStillOwned();
      await _checkSelectedChannelReadiness(submittedPlatforms);
      ensureSubmissionStillOwned();
      if (isTikTokDirect) {
        await _revalidateTikTokDirect(requestSettings, validateDuration: true);
        ensureSubmissionStillOwned();
      }
      final post = await createPost(
        CreatePostRequest(
          clientRequestId: submittedDraft.submissionRequestId,
          caption: _requestCaption(submittedDraft.caption, requestSettings,
              submittedPlatforms),
          videoS3Key: uploadedVideoS3Key!,
          mediaContentFingerprint: mediaContentFingerprint,
          platforms:
              _selectedPlatforms.map((platform) => platform.apiValue).toList(),
          platformSettings: requestSettings.toApiJson(
            selectedPlatforms: Set<SocialPlatform>.from(_selectedPlatforms),
          ),
          scheduledAt: scheduledAt,
          coverImageS3Key: coverImageS3Key,
          coverFrameTimeMs: selectedCover?.coverFrameTimeMs,
        ),
      );
      ensureSubmissionStillOwned();
      final postStatus = post.status.toUpperCase();
      if (postStatus == 'FAILED') {
        // A replay can resolve to an existing failed post. Keep its original
        // draft/receipt and require an explicit new intent before sending again.
        setState(() {
          _blockedSubmissionDraftIds.add(submittedDraftId);
          _recoveredPost = (postId: post.id, draftId: submittedDraftId,
              session: submittedViewSession);
          _successMessage = null;
          _errorMessage = 'รายการเดิมส่งไม่สำเร็จ '
              'เปิดรายละเอียดเพื่อตรวจสิ่งที่ต้องแก้ ร่างและข้อมูลอัปโหลดยังอยู่';
        });
        return post;
      }
      const acceptedPostStatuses = {
        'QUEUED',
        'PUBLISHING',
        'PUBLISHED',
        'PARTIAL_PUBLISHED',
      };
      if (!acceptedPostStatuses.contains(postStatus)) {
        _setUploadStatus(
          'ระบบตอบสถานะโพสต์ที่ยังยืนยันไม่ได้ กรุณาตรวจรายการโพสต์ก่อนลองใหม่',
        );
        return null;
      }
      report(PublishFlowStage.finalizing, 0.96);
      final groupCheckpoint = _clipGroupAcceptedCheckpoint;
      if (groupCheckpoint != null) {
        if (post.videoS3Key != uploadedVideoS3Key) {
          throw const ClipGroupDraftException(
              'ข้อมูลโพสต์ที่ตอบกลับไม่ตรงกับคลิป กรุณาตรวจรายการเดิม');
        }
        await groupCheckpoint(post);
        ensureSubmissionStillOwned();
      }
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
        platformCount: post.platforms.length,
        isScheduled: scheduledAt != null,
      ));

      if (!mounted) {
        return null;
      }

      if (scheduledAt != null && postStatus == 'QUEUED') {
        widget.onScheduledPostCreated?.call(post);
      }

      setState(() {
        final watermarkText = didApplyWatermark ? 'ใส่ลายน้ำแล้ว · ' : '';
        final replayText = post.idempotentReplay ? 'พบรายการเดิม · ' : '';
        final statusText = switch (postStatus) {
          'PUBLISHING' => 'กำลังส่ง',
          'PUBLISHED' => 'ส่งสำเร็จ',
          'PARTIAL_PUBLISHED' => 'ส่งสำเร็จเพียงบางช่องทาง',
          _ => 'รับรายการ ${post.platforms.length} ช่องทางแล้ว กำลังส่ง',
        };
        _successMessage =
            '$watermarkText$replayText$statusText: ${post.id}$draftCleanupWarning';
      });
      return post;
    } on _PublishOwnerChangedException {
      _showDraftOwnerChangedError();
      return null;
    } on CoverImageException catch (error) {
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
      unawaited(_analytics.logPublishFailed(reason: 'tiktok_preparation'));
      if (!mounted) return null;
      if (!submissionStillOwned()) {
        _showDraftOwnerChangedError();
        return null;
      }
      setState(() {
        _errorMessage = null;
        _successMessage = null;
      });
      _setUploadStatus(error.message);
      return null;
    } on WatermarkVideoException catch (error) {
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
      } else if (error.code == idempotentPostFailedCode ||
          error.code == idempotencyKeyReusedCode) {
        setState(() => _blockedSubmissionDraftIds.add(submittedDraftId));
        _setUploadStatus(
          error.code == idempotentPostFailedCode
              ? 'รายการโพสต์เดิมจบด้วยสถานะล้มเหลว ร่างยังอยู่ในเครื่อง กรุณาตรวจปลายทางก่อนเริ่มรายการโพสต์ใหม่'
              : 'ข้อมูลในร่างเปลี่ยนจากคำขอเดิม ร่างยังอยู่ในเครื่อง กรุณาตรวจปลายทางก่อนเริ่มรายการโพสต์ใหม่',
        );
      } else {
        _setUploadStatus(postScheduleApiErrorMessage(error,
                plan: _scheduleSubscription?.plan) ??
            apiErrorMessage(error,
                fallbackMessage:
                    'เกิดข้อผิดพลาดระหว่างส่งโพสต์ กรุณาตรวจการเชื่อมต่อแล้วลองใหม่'));
        if (_isRetryablePublishApiError(error)) {
          // The draft was persisted before every remote side effect. Retrying
          // therefore reuses its submission request ID and cannot create a
          // second post or quota charge if the first response was lost.
          rethrow;
        }
      }
      return null;
    } on SocketException {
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
      final preparedVideo = generatedTikTokVideo;
      if (preparedVideo != null) {
        try {
          await preparedVideo.cleanupTemporaryFiles();
        } catch (_) {
          if (submissionStillOwned()) {
            setState(() {
              _errorMessage ??=
                  'ล้างไฟล์วิดีโอชั่วคราวไม่สำเร็จ กรุณาตรวจพื้นที่ว่างในเครื่อง';
            });
          }
        }
      }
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
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
        if (submissionStillOwned()) unawaited(_loadPostQuota());
      }
    }
  }

  void _setPublishingUnavailableStatus({required bool videoWasUploaded}) {
    final body = videoWasUploaded
        ? publishingUnavailableAfterUploadMessage
        : publishingUnavailableBeforeUploadMessage;
    _pendingInlineError = '$publishingUnavailableTitle $body';
    _pendingStatusSheet = PostDeeStatusSheetData(
      icon: Icons.cloud_off_rounded,
      iconColor: const Color(0xFFF59E0B),
      iconTint: const Color(0x24F59E0B),
      title: publishingUnavailableTitle,
      body: body,
      primaryLabel: 'รับทราบ',
      secondaryLabel: null,
    );
    _pickVideoAfterStatus = false;
  }

  void _setUploadStatus(String message) {
    _pendingInlineError = message;
    _pendingStatusSheet = PostDeeStatusSheetData(
      icon: Icons.cloud_off_rounded,
      iconColor: const Color(0xFFEF4444),
      iconTint: const Color(0x1FEF4444),
      title: 'อัปโหลด/คิวโพสต์ขัดข้อง',
      body: message,
      primaryLabel: 'กลับไปตรวจสอบ',
      secondaryLabel: null,
    );
    _pickVideoAfterStatus = false;
  }

  String _localizeSubmissionError(BuildContext context, String message) {
    final localized = localizeUploaderMessage(context, message);
    if (uploaderUsesThai(context) || localized != message) return localized;
    return apiErrorMessage(ApiException(message),
        languageCode: 'en',
        fallbackMessage:
            'An error occurred while sending your post. Check your connection and try again.');
  }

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

  Future<void> _openPlatformSettings(SocialPlatform platform,
      {String? clipContextLabel}) async {
    if (_platformSettingsSheetOpen) return;
    _platformSettingsSheetOpen = true;
    try {
      await _showPlatformSettings(platform, clipContextLabel: clipContextLabel);
    } finally {
      _platformSettingsSheetOpen = false;
    }
  }

  Future<void> _showPlatformSettings(SocialPlatform platform,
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
                              'บัญชีหรือคลิปเปลี่ยนแล้ว กรุณาเปิดการตั้งค่าใหม่'));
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
      final next = await showModalBottomSheet<TikTokSettingsSelection>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => settingsLoader((settings, memoryMessage) =>
              TikTokPublishingSettingsSheet(
                  clipContextLabel: clipContextLabel,
                  initialSettings: settings,
                  memoryMessage: memoryMessage,
                  connectionDisplayName:
                      _connectionDetails[platform]?.displayName,
                  loadOptions: _loadBoundTikTokOptions,
                  isCurrent: isCurrent)));
      if (next == null || !isCurrent()) return;
      setState(() {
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
      return;
    }
    final next = await showModalBottomSheet<PlatformPublishSettings>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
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
    if (next == null || !isCurrent()) return;
    setState(() {
      _platformSettings = next;
      if (_platformValidationTarget == platform) {
        _platformValidationTarget = null;
        _errorMessage = null;
      }
      _savedPlatformSettingsBindings[platform] = binding;
    });
    if (scope != null) {
      unawaited(_rememberPlatformSettings(scope, session, binding));
    }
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
                // The underlying composer also resizes when a settings sheet opens its
                // keyboard. Keep its header scrollable so large text cannot overflow.
                ConstrainedBox(
                  constraints:
                      BoxConstraints(maxHeight: constraints.maxHeight *
                          (captionKeyboard ? .25 : .45)),
                  child: SingleChildScrollView(
                    key: const ValueKey('uploader-header-scroll'),
                    primary: false,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      _buildToolbar(context),
                      _buildProgress(context),
                    ]),
                  ),
                ),
                Expanded(
                  child: IgnorePointer(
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
                                      'มีข้อมูลอัปโหลดของคำขอเดิม '
                                      'ตรวจผลการส่งได้โดยไม่อัปโหลดหรือส่งโพสต์ซ้ำ'),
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
                                          ? 'กำลังตรวจผลการส่งเดิม...'
                                          : 'ตรวจผลการส่งเดิม'))),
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
                                          : localizeUploaderMessage(context, _errorMessage!),
                                      color:
                                          Theme.of(context).colorScheme.error,
                                      icon: Icons.error_outline))),
                            if (_successMessage != null)
                              Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: PostDeeNotice(
                                      message: localizeUploaderMessage(context, _successMessage!),
                                      color: AppTheme.successInk,
                                      icon: Icons.check_circle_outline)),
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
                              title: localizeUploaderMessage(context,
                                  _wizardStepLabel(_currentStep)),
                            ),
                            const SizedBox(height: 6),
                            UploaderText(
                                [
                                  'เริ่มจากคลิปแนวตั้งที่อยากโพสต์',
                                  'เขียนเอง หรือกดให้ AI ช่วยเมื่อพร้อม',
                                  'เลือกบัญชีปลายทางและตั้งค่าของแต่ละช่องทาง',
                                  'ตรวจข้อมูลและเลือกเวลาที่ต้องการโพสต์'
                                ][_currentStep],
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: AppTheme.textSecondary)),
                            SizedBox(height: _currentStep == 0 ? 12 : 20),
                            if (_currentStep == 0) ...[
                              _press(
                                  _VideoPreviewCard(
                                    videoName: _selectedVideoName,
                                    coverImagePath:
                                        _coverResult?.localImagePath ??
                                            _videoPoster?.localImagePath,
                                    coverImageBytes: _coverResult?.imageBytes ??
                                        _videoPoster?.imageBytes,
                                    isSubmitting: _formBusy,
                                    onPickVideo: _pickVideoFile,
                                    onPreview: _openVideoPreview,
                                    isVertical: !_hasNonVerticalVideo,
                                  ),
                                  enabled: !_formBusy),
                              if (_selectedVideoName != null) ...[
                                const SizedBox(height: 12),
                                _buildVideoMetadata(
                                    textAlign: TextAlign.center),
                                _buildAspectWarning(),
                                _buildDurationWarnings(),
                                const SizedBox(height: 6),
                                Wrap(
                                    alignment: WrapAlignment.center,
                                    spacing: 8,
                                    children: [
                                      TextButton.icon(
                                          key: const ValueKey(
                                              'uploader-video-preview-picker'),
                                          onPressed: _pickVideoFile,
                                          icon: const Icon(
                                              Icons.swap_horiz_rounded,
                                              size: 18),
                                          label: const UploaderText('เปลี่ยนคลิป')),
                                      OutlinedButton.icon(
                                          key: const ValueKey(
                                              'uploader-cover-edit-button'),
                                          onPressed: _openCoverEditor,
                                          icon: const Icon(Icons.image_outlined,
                                              size: 18),
                                          label: UploaderText(_coverResult == null
                                              ? 'แต่งหน้าปก'
                                              : 'แก้หน้าปก')),
                                    ]),
                                if (_coverResult != null)
                                  Text(uploaderText(context,
                                      'เลือกเฟรมที่ ${formatReviewVideoClock(Duration(milliseconds: _coverResult!.coverFrameTimeMs))}',
                                      'Selected frame at ${formatReviewVideoClock(Duration(milliseconds: _coverResult!.coverFrameTimeMs))}'),
                                      key:
                                          const ValueKey('uploader-cover-time'),
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall),
                              ],
                              const SizedBox(height: 12),
                              _buildPostQuota(),
                              _buildPostingChecklist(),
                              if (_clipSplitExceededPlatforms.isNotEmpty) ...[
                                const SizedBox(height: AppTheme.spaceMd),
                                ClipSplitPrompt(
                                  exceededPlatforms: _clipSplitExceededPlatforms,
                                  hasSelectedChannels: _selectedPlatforms.isNotEmpty,
                                  needsSubmissionRecovery:
                                      _activeDraftUploadedMedia != null ||
                                          _requiresNewSubmissionAttempt,
                                  onOpen: _formBusy ||
                                          _isGeneratingCaption ||
                                          _activeDraftUploadedMedia != null ||
                                          _requiresNewSubmissionAttempt
                                      ? null
                                      : _openClipSplitPlan,
                                ),
                                const SizedBox(height: AppTheme.spaceMd),
                              ],
                              VideoDurationGuide(
                                durationSeconds: _videoDurationSeconds,
                                tikTokMaxDurationSeconds: _tikTokGuideMaximum,
                                tikTokPublishMode: _platformSettings.tiktokPublishMode,
                                tikTokConnected: _tikTokDurationConnected,
                                isLoadingTikTokLimit: _isLoadingTikTokDuration,
                                tikTokLimitFailed: _tikTokDurationFailed,
                                onRetryTikTokLimit: _retryTikTokDurationLimit,
                              ),
                              const SizedBox(height: 16),
                            ],
                            if (_currentStep == 1 && _clipCaptionComposer != null)
                              _buildComposerCaption(context),
                            if (_currentStep == 1 && _clipCaptionComposer == null) ...[
                              if (_selectedVideoName != null) ...[
                                Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _VideoPreviewCard(
                                          videoName: _selectedVideoName,
                                          coverImagePath:
                                              _coverResult?.localImagePath ??
                                                  _videoPoster?.localImagePath,
                                          coverImageBytes:
                                              _coverResult?.imageBytes ??
                                                  _videoPoster?.imageBytes,
                                          isSubmitting: _formBusy,
                                          onPickVideo: _pickVideoFile,
                                          onPreview: _openVideoPreview,
                                          compact: true),
                                      const SizedBox(width: 12),
                                      Expanded(
                                          child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                            Text(_selectedVideoName!,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontWeight:
                                                        FontWeight.w600)),
                                            const SizedBox(height: 4),
                                            _buildVideoMetadata(),
                                            TextButton.icon(
                                                onPressed: _openVideoPreview,
                                                icon: const Icon(
                                                    Icons.play_circle_outline,
                                                    size: 18),
                                                label: const CaptionText('ดูคลิป')),
                                          ])),
                                    ]),
                                const SizedBox(height: 20),
                              ],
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
                                readinessLabels: {
                                  for (final platform in _connectedPlatforms)
                                    platform: _channelReadinessError ??
                                        _channelReadinessLabel(
                                            _channelReadiness[platform],
                                            legacy: !_channelReadinessSupported)
                                },
                                animate: _uploaderMotionAllowed(
                                    context, _appIsResumed),
                                platformSettings: _resolvedPlatformSettings,
                                durationWarnings: _durationWarnings,
                                validationPlatform: _platformValidationTarget,
                                validationMessage: _platformValidationTarget == null
                                    ? null : _platformSettingsError(_platformValidationTarget!),
                                validationAnchors: _platformValidationAnchors,
                                onPlatformChanged: _setPlatformSelected,
                                onOpenPlatformSettings: _openPlatformSettings,
                                onSelectAll: _selectAllConnectedPlatforms,
                                onClearAll: _clearSelectedPlatforms,
                                onOpenConnections: _openConnections,
                                onRetryConnections: _loadConnections,
                              ),
                            if (_currentStep == 3) ...[
                              PostDeeNotice(
                                key: const ValueKey('uploader-send-foreground-notice'),
                                icon: Icons.info_outline,
                                color: AppTheme.accentCyanInk,
                                message: localizeReviewMessage(context,
                                    'ระหว่างเตรียมและส่งข้อมูล กรุณาเปิดแอปหน้านี้ไว้ '
                                    'ยังยกเลิกไม่ได้จนจบขั้นตอน'),
                              ),
                              const SizedBox(height: 10),
                              if (_captionLimitError case final message?)
                                PostDeeNotice(
                                  message: localizeUploaderMessage(context, message),
                                  actionLabel: localizeReviewMessage(context, 'แก้แคปชัน'),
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
                                    message: localizeUploaderMessage(context, issue),
                                    color: Theme.of(context).colorScheme.error,
                                    icon: Icons.link_off_outlined),
                              if (_readScheduledAt() case final schedule?
                                  when _errorMessage == null &&
                                      !schedule.isAfter(widget.now()))
                                PostDeeNotice(
                                    message: localizeUploaderMessage(context,
                                        'เวลาเดิมผ่านไปแล้ว เลือกเวลาใหม่หรือเลือกโพสต์เลยก่อนยืนยัน'),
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
                                      child: _SchedulePanel(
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
                              ),
                            ],
                          ],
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
    final motionBody = TickerMode(enabled: _appIsResumed, child: body);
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

  Widget _buildToolbar(BuildContext context) => widget.clipGroupEditor
      ? _buildClipGroupEditorToolbar(context)
      : Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 12, 0),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Expanded(child: _UploadPageHeader()),
            if (widget.fullScreen)
              IconButton(
                  key: const ValueKey('uploader-close'),
                  tooltip: localizeUploaderMessage(context, 'ปิดหน้าสร้างโพสต์'),
                  onPressed: _formBusy ? null : _requestExit,
                  icon: const Icon(Icons.close_rounded)),
          ]),
          const SizedBox(height: 8),
          Wrap(alignment: WrapAlignment.end, spacing: 8, children: [
            TextButton.icon(
                key: const ValueKey('uploader-open-drafts'),
                style: TextButton.styleFrom(
                    textStyle: const TextStyle(fontSize: 12)),
                onPressed:
                    _formBusy || _isLoadingDrafts || !_draftStoreAvailable
                        ? null
                        : _openDrafts,
                icon: const Icon(Icons.folder_open_outlined, size: 17),
                label: UploaderText(
                    'ฉบับร่าง (${clipGroupDraftList(_drafts, groups: _clipGroupRecords.values).length})')),
            OutlinedButton.icon(
                key: const ValueKey('uploader-save-draft-button'),
                style: OutlinedButton.styleFrom(
                    textStyle: const TextStyle(fontSize: 12)),
                onPressed:
                    _formBusy || _isGeneratingCaption || !_draftStoreAvailable
                        ? null
                        : _saveDraft,
                icon: _draftSavedFeedback
                    ? Icon(Icons.check,
                        key: const ValueKey('uploader-draft-saved-indicator'),
                        color: AppTheme.successInk,
                        size: 17)
                    : const Icon(Icons.save_outlined, size: 17),
                label: UploaderText(_isSavingDraft
                    ? 'กำลังบันทึก...'
                    : _draftSavedFeedback
                        ? 'บันทึกแล้ว'
                        : 'บันทึกร่าง')),
          ]),
          if (_isRestoringInitialDraft) ...[
            const SizedBox(height: 8),
            UploaderText('กำลังเปิดฉบับร่าง...',
                key: const ValueKey('uploader-opening-draft'),
                style: TextStyle(color: AppTheme.textSecondary)),
          ],
        ]),
      );

  Widget _buildProgress(BuildContext context) => Padding(
        key: const ValueKey('uploader-step-progress'),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: LayoutBuilder(builder: (context, constraints) {
          final stepWidth = constraints.maxWidth / 4;
          return Stack(children: [
            for (var index = 0; index < 3; index++)
              Positioned(
                left: stepWidth * (index + 0.5) + 13,
                top: 20,
                width: stepWidth - 26,
                height: 2,
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: ColoredBox(
                      key: ValueKey('uploader-progress-connector-$index'),
                      color: AppTheme.border,
                    ),
                  ),
                ),
              ),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var index = 0; index < 4; index++)
                Expanded(child: _buildProgressStep(index)),
            ]),
          ]);
        }),
      );

  Widget _buildProgressStep(int index) {
    final isCurrent = index == _currentStep;
    final isComplete = _isStepComplete(index);
    return _press(
        TextButton(
          key: ValueKey('uploader-progress-$index'),
          onPressed: _formBusy ? null : () => _goToStep(index),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
            foregroundColor:
                isCurrent || isComplete ? AppTheme.accent : AppTheme.textMuted,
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
                        ? AppTheme.accent
                        : isComplete
                            ? AppTheme.accent.withValues(alpha: 0.12)
                            : AppTheme.glassDeep,
                  ),
                  child: SizedBox(
                    width: 26,
                    height: 26,
                    child: Center(
                      child: isComplete
                          ? Icon(Icons.check_rounded,
                              key:
                                  ValueKey('uploader-progress-complete-$index'),
                              size: 17,
                              color: AppTheme.accent)
                          : Text('${index + 1}',
                              textScaler: TextScaler.noScaling,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                                color: isCurrent
                                    ? Colors.white
                                    : AppTheme.textMuted,
                              )),
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                UploaderText(['คลิป', 'แคปชัน', 'ช่องทาง', 'ตรวจทาน'][index],
                    maxLines: MediaQuery.textScalerOf(context).scale(11) > 15
                        ? null
                        : 2,
                    overflow: MediaQuery.textScalerOf(context).scale(11) > 15
                        ? null
                        : TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w600)),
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
              'บัญชีที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดชุดคลิปใหม่',
              'Your account changed. Reopen this clip set.'),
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
          if (!_isClipGroupSharedCaption && _clipCaptionComposer == null) ...[
          PostDeeCard(
            padding: EdgeInsets.zero,
            child: SwitchListTile.adaptive(
              key: const ValueKey('uploader-platform-captions-toggle'),
              title: const CaptionText('ใช้แคปชั่นแยกตามช่องทาง'),
              subtitle: CaptionText(_platformSettings.usePlatformCaptions
                  ? 'เขียนเอง หรือเลือกช่องทางที่ต้องการให้ AI เขียน'
                  : 'ตอนนี้ใช้แคปชั่นเดียวกันทุกช่องทาง'),
              secondary: const Icon(Icons.tune, color: AppTheme.accent),
              value: _platformSettings.usePlatformCaptions,
              onChanged: _formBusy || _isGeneratingCaption || _isChoosingCaption
                  ? null : _setAdvancedCaptions,
            ),
          ),
          const SizedBox(height: 12),
          ],
          if (!_platformSettings.usePlatformCaptions)
            Align(alignment: Alignment.centerRight,
                child: TextButton.icon(
                    key: const ValueKey('uploader-ai-open-shortcut'),
                    onPressed: _formBusy || _isGeneratingCaption || _isChoosingCaption
                        ? null : () async {
                      FocusManager.instance.primaryFocus?.unfocus();
                      setState(() => _aiCaptionExpanded = true);
                      await WidgetsBinding.instance.endOfFrame;
                      if (!mounted) return;
                      final anchor = _aiCaptionActionContext;
                      if (anchor != null && anchor.mounted) {
                        await Scrollable.ensureVisible(anchor,
                          alignment: .7,
                          duration: _uploaderMotionAllowed(context, _appIsResumed)
                              ? const Duration(milliseconds: 200) : Duration.zero);
                      }
                    },
                    icon: const Icon(Icons.auto_awesome, size: 18),
                    label: const CaptionText('เปิดตัวช่วย AI'))),
          if (_platformSettings.usePlatformCaptions) ...[
            _buildAiCaptionPanel(),
            const SizedBox(height: 12),
            PlatformCaptionFields(
              captions: _platformSettings.platformCaptions,
              readOnly: _formBusy,
              onChanged: _editPlatformCaption,
              validationMessage: _platformCaptionError,
            ),
            if (_platformCaptionsBeforeAi != null)
              OutlinedButton.icon(
                key: const ValueKey('uploader-platform-ai-undo'),
                onPressed: _formBusy || _isGeneratingCaption
                    ? null : _undoPlatformAiCaption,
                icon: const Icon(Icons.undo),
                label: const CaptionText('คืนข้อความก่อนใช้ AI'),
              ),
          ],
          if (!_platformSettings.usePlatformCaptions)
          _UploaderStepEntrance(
            key: const ValueKey('uploader-caption-reveal'),
            animate: _aiCaptionReady && _appIsResumed,
            replayToken: _captionRevealRevision,
            child: KeyedSubtree(
              key: _captionAnchorKey,
              child: TextField(
                  key: const ValueKey('uploader-caption-field'),
                  controller: _captionController,
                  focusNode: _captionFocusNode,
                  readOnly: _formBusy,
                  minLines: 5,
                  maxLines: 8,
                  decoration: InputDecoration(
                      labelText: localizeCaptionMessage(context, 'แคปชั่น'),
                      hintText: localizeCaptionMessage(context,
                          'เล่าเรื่องคลิปหรือสิ่งที่อยากบอกลูกค้า...'),
                      error: _captionRequired
                          ? const CaptionText('เพิ่มแคปชันก่อนไปต่อ',
                              key: ValueKey('uploader-caption-required-notice'))
                          : _captionLimitError == null ? null
                              : Semantics(liveRegion: true,
                                  child: CaptionText(_captionLimitError!)))),
            ),
          ),
          if (!_platformSettings.usePlatformCaptions && _captionLimits.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(_captionLimits.map((limit) =>
                    localizeCaptionMessage(context, limit)).join('\n'),
                key: const ValueKey('uploader-caption-limits'),
                style: TextStyle(fontSize: 12, height: 1.5,
                    color: AppTheme.textSecondary)),
            if (_selectedPlatforms.contains(SocialPlatform.youtubeShorts))
              CaptionText('YouTube นับความยาวเป็นไบต์ ภาษาไทยอาจใช้หลายไบต์ต่ออักษร',
                  style: TextStyle(fontSize: 11.5,
                      color: AppTheme.textMuted)),
          ],
          if (!_platformSettings.usePlatformCaptions && _sharedCaptionBeforeAi != null)
            OutlinedButton.icon(
              key: const ValueKey('uploader-shared-ai-undo'),
              onPressed: _formBusy || _isGeneratingCaption ? null : _undoSharedAiCaption,
              icon: const Icon(Icons.undo),
              label: const CaptionText('คืนข้อความก่อนใช้ AI'),
            ),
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
          if (_clipCaptionComposer != null) _buildComposerPlatformCaptions(context),
          if (!_platformSettings.usePlatformCaptions) _buildAiCaptionPanel(),
          if (!_platformSettings.usePlatformCaptions)
          ExpansionTile(
              key: const ValueKey('uploader-templates-panel'),
              tilePadding: EdgeInsets.zero,
              title: const CaptionText('เทมเพลตแคปชัน'),
              leading: const Icon(Icons.text_snippet_outlined),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: CaptionText(
                        'เทมเพลต',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                    Flexible(
                      child: OutlinedButton(
                        onPressed: _isLoadingTemplates ? null : _loadTemplates,
                        child: CaptionText(_isLoadingTemplates
                            ? 'กำลังโหลดเทมเพลต...'
                            : 'โหลดเทมเพลต'),
                      ),
                    ),
                  ],
                ),
                if (_templateErrorMessage != null) ...[
                  const SizedBox(height: AppTheme.spaceSm),
                  CaptionText(
                    _templateErrorMessage!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ],
                if (_templates.isNotEmpty) ...[
                  const SizedBox(height: AppTheme.spaceSm),
                  ..._templates.map(
                    (template) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.text_snippet_outlined,
                            color: Theme.of(context).colorScheme.secondary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(template.title),
                                const SizedBox(height: AppTheme.spaceXs),
                                Text(
                                  template.body,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => _insertTemplate(template),
                            child: const CaptionText('ใส่แคปชั่น'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ]),
        ],
      );

  Widget _buildPostQuota() {
    if (_isLoadingPostQuota) {
      return UploaderText('กำลังโหลดโควตาโพสต์...',
          key: const ValueKey('uploader-post-quota-loading'),
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: AppTheme.textSecondary));
    }
    if (_postQuotaLoadFailed) {
      return Row(children: [
        Expanded(
          child: UploaderText('โหลดโควตาโพสต์ไม่สำเร็จ',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppTheme.textSecondary)),
        ),
        IconButton(
          key: const ValueKey('uploader-post-quota-retry'),
          tooltip: localizeUploaderMessage(context, 'โหลดโควตาโพสต์ใหม่'),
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

  // "Auto · Auto · Auto" told the seller nothing. Name the style once and
  // list only the choices the seller actually changed.
  String _captionStyleSummary() {
    final style = _captionWritingProfile.style;
    final labels = [
      if (style.tone != CaptionWritingTone.auto) style.tone.label,
      if (style.length != CaptionWritingLength.auto) style.length.label,
      if (style.emoji == CaptionWritingEmoji.none) style.emoji.label,
      if (style.emoji == CaptionWritingEmoji.light) 'อีโมจิเล็กน้อย',
    ];
    final summary = labels.isEmpty
        ? localizeCaptionMessage(context, 'อัตโนมัติ')
        : labels
            .map((label) => localizeCaptionMessage(context, label))
            .join(' · ');
    return uploaderText(context, 'สไตล์: $summary', 'Style: $summary');
  }

  Widget _buildAiCaptionPanel() => _AiCaptionPanel(
        expanded: _aiCaptionExpanded,
        onToggle: () {
          FocusManager.instance.primaryFocus?.unfocus();
          setState(() => _aiCaptionExpanded = !_aiCaptionExpanded);
          // Opening the section prepares this clip on the device only.
          _maybeStartCaptionPreparation();
        },
        captionTier: _effectiveCaptionTier,
        smartTierAvailable: _captionQuota?.isPaid == true &&
            _captionQuota?.smartTierEnabled == true,
        onCaptionTierChanged: _setCaptionTier,
        infoMessage: _aiCaptionInfoMessage,
        progressMessage: _aiCaptionProgressMessage,
        onUseStandard: _smartPreviewFailed
            ? () => _setCaptionTier(captionTierStandard)
            : null,
        onActionBuilt: (context) => _aiCaptionActionContext = context,
        onReopenResult: _reusableCaptionResult == null ? null : _reopenCaptionResult,
        guidanceController: _aiGuidanceController,
        captionLanguage: _captionLanguage,
        languageSelectionScope: (
          owner: _captionStyleOwner,
          draft: _draftLoadGeneration,
          draftId: _activeDraftId,
          clip: _localFilePathController.text,
          captionGeneration: _captionGeneration,
        ),
        onLanguageChanged: (value) {
          if (_formBusy ||
              _isGeneratingCaption ||
              _isSavingCaptionStyle ||
              _isChoosingCaption ||
              value == null ||
              value == _captionLanguage) {
            return;
          }
          setState(() {
            _captionLanguage = readCaptionOutputLanguage(value);
            _clearDraftSavedFeedback();
            _aiCaptionErrorMessage = null;
          });
        },
        isChoosingCaption: _isChoosingCaption,
        selectedVideoName: _selectedVideoName,
        isGenerating: _isGeneratingCaption,
        captionReady: _aiCaptionReady,
        formBusy: _formBusy,
        errorMessage: _aiCaptionErrorMessage,
        styleSummary: _captionStyleSummary(),
        styleError: _captionStyleError,
        isSavingStyle: _isSavingCaptionStyle,
        onOpenStyle: _openCaptionWritingStyle,
        onGenerate: _generateAiCaption,
        quota: _captionQuota,
        isLoadingQuota: _isLoadingCaptionQuota,
        quotaLoadFailed: _captionQuotaLoadFailed,
        onRetryQuota: _loadCaptionQuota,
        selectedPlatformCount: _platformSettings.usePlatformCaptions
            ? _platformSettings.aiCaptionPlatforms.length
            : null,
        platformTargets: _platformSettings.usePlatformCaptions
            ? PlatformCaptionAiTargets(
                selectedPlatforms: _platformSettings.aiCaptionPlatforms,
                enabled:
                    !_formBusy && !_isGeneratingCaption && !_isSavingCaptionStyle,
                onChanged: _setAiCaptionPlatforms,
              )
            : null,
        animate: _uploaderMotionAllowed(context, _appIsResumed),
      );

  Widget _buildStickyActionBar(BuildContext context) {
    if (widget.clipGroupEditor) {
      return _buildClipGroupEditorActionBar(context);
    }
    final canConfirm = _destinationsReady && _postTextValidationError() == null;
    final backAction = _press(
        OutlinedButton(
          key: const ValueKey('uploader-wizard-back'),
          onPressed: _formBusy ? null : () => _goToStep(_currentStep - 1),
          child: const UploaderText('ย้อนกลับ', textAlign: TextAlign.center),
        ),
        enabled: !_formBusy);
    final primaryAction = SizedBox(
      key: const ValueKey('uploader-sticky-post-button'),
      child: _press(
          FilledButton(
            key: ValueKey(_currentStep == 3
                ? 'publish-review-confirm'
                : 'uploader-wizard-next'),
            onPressed: _formBusy ||
                    (_currentStep == 3 &&
                        (_isGeneratingCaption ||
                            _requiresNewSubmissionAttempt ||
                            !canConfirm))
                ? null
                : _currentStep == 3
                    ? _reviewThenPost
                    : _nextStep,
            style: FilledButton.styleFrom(
                backgroundColor: AppTheme.actionBackground,
                minimumSize: const Size.fromHeight(52)),
            child: UploaderText(
              _formBusy
                  ? 'กำลังดำเนินการ...'
                  : _currentStep == 3
                      ? (_readScheduledAt() == null
                          ? 'ยืนยันส่ง ${_selectedPlatforms.length} ช่องทาง'
                          : 'ยืนยันตั้งเวลา')
                      : 'ถัดไป: ${_wizardStepTitles[_currentStep + 1]}',
              textAlign: TextAlign.center,
            ),
          ),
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
                    _formBusy
                        ? 'กำลังดำเนินการ...'
                        : _currentStep == 0
                            ? (_selectedVideoName == null
                                ? 'เลือกคลิปก่อน'
                                : 'เลือกคลิปแล้ว')
                            : _currentStep == 1
                                ? (_isGeneratingCaption
                                    ? 'AI กำลังคิดแคปชัน...'
                                    : 'แคปชันแก้ไขได้')
                                : _currentStep == 2
                                    ? (_isLoadingConnections
                                        ? 'กำลังตรวจบัญชี...'
                                        : 'เลือกแล้ว ${_clipCaptionComposer?.targets().length ?? _selectedPlatforms.length} ช่องทาง')
                                    : (canConfirm
                                        ? '${_readScheduledAt() == null ? 'ส่ง' : 'ตั้งเวลา'} ${_selectedPlatforms.length} ช่องทาง'
                                        : _captionLimitError != null
                                            ? 'แก้แคปชันก่อนส่ง'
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
            OutlinedButton.icon(
                key: const ValueKey('uploader-start-new-publish-attempt'),
                onPressed: _formBusy ? null : _startNewSubmissionAttempt,
                icon: const Icon(Icons.add_circle_outline_rounded),
                label: const UploaderText('เริ่มรายการโพสต์ใหม่')),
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
  });

  final BoxDecoration decoration;
  final bool animate;
  final Widget child;

  @override
  State<_UploaderDecorationTransition> createState() =>
      _UploaderDecorationTransitionState();
}

class _UploaderDecorationTransitionState
    extends State<_UploaderDecorationTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 160), value: 1);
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
  const _UploadPageHeader();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 320 ||
          MediaQuery.textScalerOf(context).scale(12.5) > 18;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                UploaderText(
                  'สร้างโพสต์ใหม่',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                if (!compact) ...[
                  const SizedBox(height: 2),
                  UploaderText(
                    'อัปโหลดครั้งเดียว แล้วเลือกช่องทางที่ต้องการ',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    });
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
    return Text(
      title,
      style: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
        color: AppTheme.textPrimary,
      ),
    );
  }
}

class _VideoPreviewCard extends StatelessWidget {
  const _VideoPreviewCard({
    required this.videoName,
    required this.coverImagePath,
    required this.coverImageBytes,
    required this.isSubmitting,
    required this.onPickVideo,
    required this.onPreview,
    this.compact = false,
    this.isVertical = true,
  });

  final String? videoName;
  final String? coverImagePath;
  final Uint8List? coverImageBytes;
  final bool isSubmitting;
  final VoidCallback onPickVideo;
  final VoidCallback onPreview;
  final bool compact;
  // False when the known size is not 9:16, so the badge stops showing a check.
  final bool isVertical;

  @override
  Widget build(BuildContext context) {
    final hasVideo = videoName != null;

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: compact ? 72 : 174,
          maxWidth: compact ? 72 : 174,
          minHeight: compact ? 108 : 260,
          maxHeight: compact ? 108 : hasVideo ? 260 : double.infinity,
        ),
        child: InkWell(
          key: ValueKey(hasVideo
              ? 'uploader-video-preview-open'
              : 'uploader-video-preview-picker'),
          borderRadius: BorderRadius.circular(18),
          onTap: isSubmitting
              ? null
              : hasVideo
                  ? onPreview
                  : onPickVideo,
          child: hasVideo ? _buildSelected(context) : _buildEmpty(context),
        ),
      ),
    );
  }

  // Dashed placeholder inviting a 9:16 pick, per the prototype.
  Widget _buildEmpty(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _DashedRRectBorderPainter(
        color: AppTheme.border,
        radius: 18,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.glass,
          borderRadius: BorderRadius.circular(18),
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
              'เลือกวิดีโอ 9:16',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Reels · Shorts\nTikTok',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                height: 1.4,
                color: AppTheme.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Selected clip: green gradient stand-in with the 9:16 check badge.
  Widget _buildSelected(BuildContext context) {
    final hasCoverBytes = coverImageBytes?.isNotEmpty == true;
    final hasCoverFile =
        coverImagePath != null && File(coverImagePath!).existsSync();
    final hasCoverImage = hasCoverBytes || hasCoverFile;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1F3A2C), Color(0xFF0E9F6E)],
        ),
        boxShadow: [
          BoxShadow(
            color: AppTheme.accent.withValues(alpha: 0.5),
            blurRadius: 26,
            spreadRadius: -12,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          if (hasCoverImage)
            Positioned.fill(
              child: hasCoverBytes
                  ? Image.memory(
                      coverImageBytes!,
                      key: const ValueKey('uploader-cover-preview-image'),
                      fit: BoxFit.cover,
                    )
                  : Image.file(
                      File(coverImagePath!),
                      key: const ValueKey('uploader-cover-preview-image'),
                      fit: BoxFit.cover,
                    ),
            ),
          Center(
            child: Icon(
              Icons.play_circle_rounded,
              semanticLabel: compact
                  ? localizeCaptionMessage(context, 'ดูคลิป')
                  : null,
              size: 46,
              color: Colors.white.withValues(alpha: 0.92),
            ),
          ),
          if (!compact)
            Positioned(
              top: 10,
              left: 10,
              right: 10,
              child: Text(
                videoName ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
            ),
          if (!compact)
          Positioned(
            bottom: 10,
            left: 10,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                        isVertical
                            ? Icons.check
                            : Icons.warning_amber_rounded,
                        key: ValueKey(isVertical
                            ? 'uploader-video-ratio-ok'
                            : 'uploader-video-ratio-warning'),
                        size: 13,
                        color: Colors.white),
                    const SizedBox(width: 4),
                    const UploaderText(
                      'ดูคลิป',
                      style: TextStyle(
                        fontSize: 10,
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
    this.connectionDisplayNames = const {},
    this.readinessLabels = const {},
    this.durationWarnings = const {},
    this.validationPlatform,
    this.validationMessage,
    this.validationAnchors = const {},
    this.animate = true,
  });

  final Set<SocialPlatform> selectedPlatforms;
  final Set<SocialPlatform> connectedPlatforms;
  final Set<SocialPlatform> unavailableDraftPlatforms;
  final bool isLoadingConnections;
  final String? connectionsErrorMessage;
  final PlatformPublishSettings platformSettings;
  final Map<SocialPlatform, String> connectionDisplayNames;
  final Map<SocialPlatform, String> readinessLabels;
  final Map<SocialPlatform, String> durationWarnings;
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
    final unavailableDraftMessage = isLoadingConnections
        ? channelText(context, 'กำลังตรวจสอบช่องทางที่ฉบับร่างเลือกไว้: ',
            'Checking channels selected in this draft: ')
        : hasConnectionError
            ? channelText(context, 'ยังตรวจสอบช่องทางที่ฉบับร่างเลือกไว้ไม่ได้: ',
                'Could not check channels selected in this draft: ')
            : channelText(context, 'ฉบับร่างเลือกไว้แต่ยังไม่ได้เชื่อม: ',
                'Selected in this draft but not connected: ');
    final statusColor = hasConnectedPlatforms
        ? AppTheme.accentCyanInk
        : const Color(0xFFB5740B);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          label: localizeChannelMessage(context, isLoadingConnections
              ? 'กำลังตรวจสอบช่องทาง'
              : hasConnectionError
                  ? 'ตรวจสอบช่องทางไม่ได้ ลองใหม่'
                  : connectedPlatforms.isEmpty
                      ? 'ยังไม่ได้เชื่อมต่อช่องทาง'
                      : 'เชื่อมต่อแล้ว ${connectedPlatforms.length} ช่องทาง'),
          child: GestureDetector(
            onTap: connectionsErrorMessage != null
                ? onRetryConnections
                : onOpenConnections,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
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
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: hasConnectedPlatforms
                                ? AppTheme.accentCyanInk
                                : AppTheme.isLightMode
                                    ? const Color(0xFF8A5908)
                                    : const Color(0xFFF3C173),
                          ),
                        ),
                        const SizedBox(height: 1),
                        ChannelText(
                          isLoadingConnections
                              ? 'กรุณารอผลการตรวจสอบสถานะช่องทาง'
                              : hasConnectionError
                                  ? 'ยังยืนยันสถานะบัญชีไม่ได้ กรุณาลองใหม่ก่อนโพสต์'
                                  : connectedPlatforms.isEmpty
                                      ? 'เชื่อมต่อบัญชีโซเชียลก่อนเริ่มโพสต์'
                                      : 'เลือกเฉพาะช่องทางที่ต้องการโพสต์รอบนี้',
                          style: TextStyle(
                            fontSize: 11,
                            color: hasConnectedPlatforms
                                ? AppTheme.textSecondary
                                : AppTheme.isLightMode
                                    ? const Color(0xFFA06A12)
                                    : const Color(0xFFD9AC5E),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right,
                    color: Color(0xFFB5740B),
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (!isLoadingConnections &&
            !hasConnectionError &&
            !hasConnectedPlatforms) ...[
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
                label: const ChannelText('ตรวจสิทธิ์อีกครั้ง'),
              )),
        if (unavailableDraftPlatforms.isNotEmpty) ...[
          const SizedBox(height: 8),
          PostDeeNotice(
            message: unavailableDraftMessage +
                unavailableDraftPlatforms
                    .map((platform) => platform.label)
                    .join(', '),
            color: const Color(0xFFB5740B),
            icon: Icons.link_off_rounded,
          ),
        ],
        if (visiblePlatforms.isNotEmpty) ...[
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
                    : 'เลือกทั้งหมดที่รองรับ'),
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
              borderRadius: BorderRadius.circular(16),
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
                    platform: visiblePlatforms[index],
                    subLabel: _subLabels[visiblePlatforms[index]] ?? '',
                    connectionDisplayName:
                        connectionDisplayNames[visiblePlatforms[index]],
                    readinessLabel: readinessLabels[visiblePlatforms[index]],
                    blockedReason: durationWarnings[visiblePlatforms[index]],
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
                  ),
                  if (validationPlatform == visiblePlatforms[index] &&
                      selectedPlatforms.contains(visiblePlatforms[index]) &&
                      validationMessage != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                      child: KeyedSubtree(
                        key: validationAnchors[visiblePlatforms[index]],
                        child: Semantics(
                          key: ValueKey('uploader-platform-validation-${visiblePlatforms[index].apiValue}'),
                          liveRegion: true,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              UploaderText(validationMessage!, style: TextStyle(
                                  color: Theme.of(context).colorScheme.error)),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  key: ValueKey('uploader-platform-validation-edit-${visiblePlatforms[index].apiValue}'),
                                  onPressed: () => onOpenPlatformSettings(visiblePlatforms[index]),
                                  icon: const Icon(Icons.tune_rounded),
                                  label: const ChannelText('แก้การตั้งค่าช่องทางนี้'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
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
    required this.platform,
    required this.subLabel,
    required this.isSelected,
    required this.settingsSummary,
    required this.onChanged,
    required this.onOpenSettings,
    this.connectionDisplayName,
    this.readinessLabel,
    this.blockedReason,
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
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final identity = connectionDisplayName?.trim();
    return Semantics(
      label: publishReviewPlatformLabel(platform),
      hint: localizeUploaderMessage(context, blockedReason ?? subLabel),
      button: true,
      enabled: blockedReason == null || isSelected,
      selected: isSelected,
      child: _UploaderDecorationTransition(
        animate: animate,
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
                    ? null
                    : () => onChanged(!isSelected),
                child: Padding(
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
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              identity == null || identity.isEmpty
                                  ? localizeChannelMessage(context, 'ยังยืนยันบัญชีไม่ได้')
                                  : identity,
                              key: ValueKey(
                                  'uploader-platform-account-${platform.apiValue}'),
                              style: TextStyle(
                                fontSize: 12,
                                color: identity == null || identity.isEmpty
                                    ? Theme.of(context).colorScheme.error
                                    : AppTheme.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 3),
                            ChannelText(
                                blockedReason == null
                                    ? settingsSummary
                                    : 'โพสต์ช่องทางนี้ไม่ได้',
                                style: TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.textSecondary)),
                            if (readinessLabel != null) ...[
                              const SizedBox(height: 3),
                              UploaderText(readinessLabel!,
                                  key: ValueKey(
                                      'uploader-channel-readiness-${platform.apiValue}'),
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: AppTheme.textSecondary)),
                            ],
                            if (blockedReason != null) ...[
                              const SizedBox(height: 4),
                              Semantics(
                                liveRegion: true,
                                child: UploaderText(blockedReason!,
                                    key: ValueKey('uploader-platform-duration-${platform.apiValue}'),
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: Theme.of(context).colorScheme.error)),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      ExcludeSemantics(
                        child: Icon(
                            isSelected
                                ? Icons.check_circle_rounded
                                : blockedReason != null
                                    ? Icons.block_rounded
                                    : Icons.radio_button_unchecked_rounded,
                            color: isSelected
                                ? AppTheme.accent
                                : AppTheme.textMuted,
                            size: 24),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (isSelected)
              Padding(
                padding: const EdgeInsets.fromLTRB(62, 0, 12, 10),
                child: SizedBox(
                  width: double.infinity,
                  child: PostDeePressFeedback(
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

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings;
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
              ? 'เลือกเผยแพร่หรือเก็บเป็นร่างบนเพจก่อนบันทึก'
              : null,
      child: _buildSettings(current),
    );
  }

  Widget _buildSettings(PlatformPublishSettings current) {
    final youtubeTitle =
        current.resolvedForCaption(widget.caption).youtubeTitle.trim();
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
                                context, 'เพิ่มแคปชันหรือชื่อคลิป YouTube')
                            : youtubeTitle,
                        key: const ValueKey('uploader-youtube-title-preview'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      const ChannelText(
                          'แคปชันฉบับเต็มและแฮชแท็กจะใช้เป็นคำอธิบาย'),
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
                                'เว้นว่างเพื่อใช้ชื่อจากแคปชัน',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    )),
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
                            child: const ChannelText('ใช้ชื่อจากแคปชัน'),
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
                                context, 'การมองเห็น')),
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
                              color: AppTheme.textMuted, fontSize: 12),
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
                              fontSize: 12, color: AppTheme.textMuted)),
                      const SizedBox(height: 16),
                      _BinarySettingRow(
                        title: 'มีสื่อสังเคราะห์ที่ดูเหมือนจริงหรือไม่?',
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
                          'หมายถึงภาพหรือเสียงที่สร้างหรือดัดแปลงให้ดูเหมือนจริง '
                          'การช่วยคิดแคปชั่นอย่างเดียวไม่ถือเป็นสื่อสังเคราะห์ในวิดีโอ',
                          style: TextStyle(
                              fontSize: 12, color: AppTheme.textMuted)),
                      const SizedBox(height: 12),
                      CheckboxListTile(
                        key: const ValueKey(
                          'uploader-youtube-guidelines-certified',
                        ),
                        contentPadding: EdgeInsets.zero,
                        value: current.youtubeCommunityGuidelinesCertified,
                        onChanged: (value) => setState(
                          () => _settings = current.copyWith(
                            youtubeCommunityGuidelinesCertified: value ?? false,
                          ),
                        ),
                        title: const ChannelText(
                          'ฉันยืนยันว่าวิดีโอเป็นไปตามกฎชุมชน YouTube',
                        ),
                        controlAffinity: ListTileControlAffinity.leading,
                      ),
                    ])),
          ],
        );
      case SocialPlatform.instagramReels:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PlatformSettingsSection(
                title: 'การเผยแพร่ Reels',
                description: 'เผยแพร่ไปยังบัญชีที่แสดงด้านบน '
                    'Instagram ไม่มี Private รายโพสต์ในช่องทางนี้',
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
                      _SettingsChoiceButton(
                        key: const ValueKey('uploader-facebook-page-draft'),
                        label: 'เก็บเป็นร่างบนเพจ',
                        subtitle: 'ส่งออกจริงและใช้โควตาโพสต์ · เปิด Facebook '
                            'เพื่อเผยแพร่ต่อ ต่างจากบันทึกร่างใน PostDee',
                        isSelected: current.facebookPublishMode ==
                            FacebookPublishMode.pageDraft,
                        onPressed: () => setState(
                          () => _settings = current.copyWith(
                            facebookPublishMode: FacebookPublishMode.pageDraft,
                          ),
                        ),
                      ),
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
          'การใช้ AI ช่วยคิดแคปชั่นอย่างเดียวไม่รวมอยู่ในข้อนี้',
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
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary))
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
      title: 'ภาพปก',
      description: 'เปลี่ยนภาพปกได้ในขั้นตอนคลิป',
      child: cover == null
          ? const ChannelText(
              'ยังไม่ได้เลือกปก · แพลตฟอร์มจะเลือกเฟรมจากวิดีโอ')
          : Row(children: [
              ClipRRect(
                  borderRadius: BorderRadius.circular(8),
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
                          'ใช้ปกที่เลือกจากวิดีโอ '
                          'วินาทีที่ ${(cover.coverFrameTimeMs / 1000).toStringAsFixed(1)}',
                          'Using the selected video frame at '
                          '${(cover.coverFrameTimeMs / 1000).toStringAsFixed(1)} seconds'))
                      : const ChannelText('ใช้ภาพปกที่เลือกไว้')),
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
    return OutlinedButton(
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
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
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
    const label = 'คำแนะนำเพิ่มเติม (ถ้ามี)';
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
  });

  final CaptionWritingStyleProfile profile;
  final Future<bool> Function(CaptionWritingStyleProfile, String?) onSave;
  final String? initialGuidance;

  @override
  State<_CaptionWritingStyleSheet> createState() =>
      _CaptionWritingStyleSheetState();
}

class _CaptionWritingStyleSheetState extends State<_CaptionWritingStyleSheet> {
  late CaptionWritingStyleProfile _profile = widget.profile;
  late final TextEditingController _guidanceController =
      TextEditingController(text: widget.initialGuidance);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _guidanceController.dispose();
    super.dispose();
  }

  Future<void> _save({bool clearExamples = false}) async {
    final profile = clearExamples
        ? _profile.copyWith(style: _profile.style.copyWith(examples: const []))
        : _profile;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await widget.onSave(
          profile,
          clearExamples || widget.initialGuidance == null
              ? null
              : _guidanceController.text);
      if (!mounted || !saved) return;
      if (clearExamples) {
        setState(() => _profile = profile);
      } else {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'บันทึกสไตล์ไม่สำเร็จ กรุณาลองใหม่');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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
              ChoiceChip(
                key: ValueKey('uploader-ai-style-$keyPrefix-${value(item)}'),
                label: CaptionText(label(item)),
                selected: item == selected,
                onSelected:
                    _saving ? null : (_) => setState(() => onSelected(item)),
              ),
          ]),
          const SizedBox(height: 12),
        ],
      );

  @override
  Widget build(BuildContext context) => SafeArea(
        key: const ValueKey('uploader-ai-style-sheet'),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CaptionText('สไตล์การเขียน',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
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
              _choices(
                  'Emoji',
                  'emoji',
                  CaptionWritingEmoji.values,
                  _profile.style.emoji,
                  (value) => value.value,
                  (value) => value.label, (value) {
                _profile = _profile.copyWith(
                    style: _profile.style.copyWith(emoji: value));
              }),
              SwitchListTile(
                key: const ValueKey('uploader-ai-style-remember'),
                contentPadding: EdgeInsets.zero,
                title: const CaptionText('จำสไตล์จากข้อความที่ฉันแก้'),
                subtitle: const CaptionText('จำเมื่อแก้แคปชัน AI แล้วกดถัดไป '
                    'เก็บในเครื่องนี้เฉพาะบัญชีของคุณ'),
                value: _profile.rememberEdits,
                onChanged: _saving
                    ? null
                    : (value) => setState(() {
                          _profile = _profile.copyWith(rememberEdits: value);
                        }),
              ),
              CaptionText('ตัวอย่างที่จำไว้ ${_profile.style.examples.length}/3',
                  style: Theme.of(context).textTheme.bodySmall),
              TextButton.icon(
                key: const ValueKey('uploader-ai-style-clear'),
                onPressed: _saving || _profile.style.examples.isEmpty
                    ? null
                    : () => _save(clearExamples: true),
                icon: const Icon(Icons.delete_outline),
                label: const CaptionText('ลบข้อความตัวอย่างที่จำไว้'),
              ),
              if (_error != null) ...[
                PostDeeNotice(
                    message: localizeCaptionMessage(context, _error!),
                    color: Theme.of(context).colorScheme.error,
                    icon: Icons.error_outline),
                const SizedBox(height: 12),
              ],
              FilledButton(
                key: const ValueKey('uploader-ai-style-save'),
                onPressed: _saving ? null : () => _save(),
                child: CaptionText(_saving ? 'กำลังบันทึก...' : 'บันทึกสไตล์'),
              ),
              TextButton(
                onPressed: _saving ? null : () => Navigator.of(context).pop(),
                child: const CaptionText('ยกเลิก'),
              ),
            ],
          ),
        ),
      );
}

class _AiCaptionPanel extends StatelessWidget {
  const _AiCaptionPanel({
    required this.expanded,
    required this.onToggle,
    this.onActionBuilt,
    this.onReopenResult,
    required this.guidanceController,
    required this.captionLanguage,
    required this.languageSelectionScope,
    required this.onLanguageChanged,
    required this.isChoosingCaption,
    required this.selectedVideoName,
    required this.isGenerating,
    required this.captionReady,
    required this.formBusy,
    required this.onGenerate,
    required this.quota,
    required this.isLoadingQuota,
    required this.quotaLoadFailed,
    required this.onRetryQuota,
    required this.styleSummary,
    required this.onOpenStyle,
    required this.isSavingStyle,
    this.styleError,
    this.errorMessage,
    this.animate = true,
    this.selectedPlatformCount,
    this.platformTargets,
    this.captionTier = captionTierStandard,
    this.smartTierAvailable = false,
    this.onCaptionTierChanged,
    this.infoMessage,
    this.progressMessage,
    this.onUseStandard,
  });

  final String captionTier;
  final bool smartTierAvailable;
  final ValueChanged<String>? onCaptionTierChanged;
  final String? infoMessage;
  final String? progressMessage;
  final VoidCallback? onUseStandard;

  final bool expanded;
  final VoidCallback onToggle;
  final TextEditingController guidanceController;
  final ValueChanged<BuildContext>? onActionBuilt;
  final VoidCallback? onReopenResult;
  final String captionLanguage;
  final Object languageSelectionScope;
  final ValueChanged<String?> onLanguageChanged;
  final bool isChoosingCaption;
  final String? selectedVideoName;
  final bool isGenerating;
  final bool captionReady;
  final bool formBusy;
  final String? errorMessage;
  final VoidCallback onGenerate;
  final CaptionQuotaResult? quota;
  final bool isLoadingQuota;
  final bool quotaLoadFailed;
  final VoidCallback onRetryQuota;
  final String styleSummary;
  final VoidCallback onOpenStyle;
  final bool isSavingStyle;
  final String? styleError;
  final bool animate;
  final int? selectedPlatformCount;
  final Widget? platformTargets;

  @override
  Widget build(BuildContext context) {
    final clipName = selectedVideoName?.trim();
    final compact = platformTargets != null;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 20;
    final channelCount = selectedPlatformCount ?? 1;
    final requiredCredits = channelCount * captionCreditsPerChannel(captionTier);
    final insufficientCredits =
        quota?.isPaid == true && quota!.availableCount < requiredCredits;
    final aiLocked = quota != null && !quota!.isPaid;
    final motion =
        animate &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    final summary = isGenerating
        ? progressMessage ?? 'กำลังเตรียมแคปชันจากคลิปที่เลือก'
        : errorMessage != null || styleError != null
        ? 'มีข้อความแจ้งเตือน · กดเปิดเพื่อดู'
        : onReopenResult != null && !expanded
        ? 'มีผล AI ที่สร้างไว้ · กดเปิดดู'
        : expanded
        ? 'กดพับเพื่อซ่อนตัวเลือก AI'
        : 'กดเปิดเมื่อต้องการให้ AI ช่วย';

    return DecoratedBox(
      key: const ValueKey('uploader-ai-caption-panel'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppTheme.borderSoft),
        color: compact ? AppTheme.glassDeep : null,
        gradient: compact
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppTheme.accent.withValues(alpha: 0.16),
                  AppTheme.glassDeep,
                ],
              ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spaceMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              expanded: expanded,
              child: TextButton(
                key: const ValueKey('uploader-ai-card-toggle'),
                onPressed: formBusy ? null : onToggle,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 48),
                  foregroundColor: AppTheme.textPrimary,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.auto_awesome,
                      color: AppTheme.accent,
                      size: 18,
                    ),
                    const SizedBox(width: AppTheme.spaceSm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CaptionText(
                            compact
                                ? 'ให้ AI ช่วยเขียน'
                                : 'AI แคปชั่นจากคลิปจริง',
                            key: const ValueKey('uploader-ai-real-clip-title'),
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: AppTheme.spaceXs),
                          CaptionText(
                            summary,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppTheme.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppTheme.spaceSm),
                    AnimatedRotation(
                      turns: expanded ? .5 : 0,
                      duration: motion
                          ? const Duration(milliseconds: 180)
                          : Duration.zero,
                      child: const Icon(Icons.expand_more),
                    ),
                  ],
                ),
              ),
            ),
            ExcludeFocus(
              excluding: !expanded,
              child: ExcludeSemantics(
                excluding: !expanded,
                child: TickerMode(
                  enabled: expanded && TickerMode.valuesOf(context).enabled,
                  child: Offstage(
                    key: const ValueKey('uploader-ai-card-content'),
                    offstage: !expanded,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: AppTheme.spaceMd),
                        if (compact) ...[
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              key: const ValueKey('uploader-ai-style-button'),
                              onPressed:
                                  formBusy || isGenerating || isSavingStyle
                                  ? null
                                  : onOpenStyle,
                              icon: const Icon(Icons.tune, size: 16),
                              label: const CaptionText('สไตล์'),
                            ),
                          ),
                          const SizedBox(height: 4),
                          CaptionText(
                            'เลือกช่องทางให้ AI เขียน',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppTheme.textSecondary),
                          ),
                        ] else ...[
                          if (quota == null)
                            Align(
                              alignment: Alignment.centerRight,
                              child: Text(
                                quota?.plan == 'BUSINESS'
                                    ? 'Business'
                                    : 'Starter/Pro',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: AppTheme.accentCyanInk,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          const SizedBox(height: AppTheme.spaceSm),
                          Text(
                            clipName == null || clipName.isEmpty
                                ? localizeCaptionMessage(
                                    context,
                                    'เลือกคลิปก่อน แล้วให้ AI ฟังเสียงจริงในคลิปเพื่อทำ Hook, SEO และแฮชแท็ก',
                                  )
                                : captionText(
                                    context,
                                    'คลิปที่เลือก: $clipName',
                                    'Selected video: $clipName',
                                  ),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: AppTheme.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          Text(
                            styleSummary,
                            key: const ValueKey('uploader-ai-style-summary'),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                        if (styleError != null)
                          PostDeeNotice(
                            message: localizeCaptionMessage(
                              context,
                              styleError!,
                            ),
                            color: Theme.of(context).colorScheme.error,
                            icon: Icons.error_outline,
                          ),
                        if (errorMessage != null) ...[
                          const SizedBox(height: AppTheme.spaceSm),
                          PostDeeNotice(
                            message: localizeCaptionMessage(
                              context,
                              errorMessage!,
                            ),
                            color: Theme.of(context).colorScheme.error,
                            icon: Icons.error_outline,
                            // Smart could not prepare its video: offer Standard.
                            actionLabel: onUseStandard == null
                                ? null
                                : localizeCaptionMessage(
                                    context, 'ใช้โหมดมาตรฐานแทน'),
                            onAction: formBusy || isGenerating
                                ? null
                                : onUseStandard,
                          ),
                        ],
                        if (infoMessage != null) ...[
                          const SizedBox(height: AppTheme.spaceSm),
                          PostDeeNotice(
                            key: const ValueKey('uploader-ai-caption-info'),
                            message: localizeCaptionMessage(
                              context,
                              infoMessage!,
                            ),
                            color: AppTheme.accent,
                            icon: Icons.info_outline,
                          ),
                        ],
                        const SizedBox(height: 10),
                        CaptionLanguagePicker(
                          key: const ValueKey('uploader-caption-language'),
                          value: captionLanguage,
                          selectionScope: languageSelectionScope,
                          onChanged:
                              formBusy ||
                                  isGenerating ||
                                  isSavingStyle ||
                                  isChoosingCaption
                              ? null
                              : onLanguageChanged,
                        ),
                        if (smartTierAvailable) ...[
                          const SizedBox(height: AppTheme.spaceMd),
                          _CaptionTierPicker(
                            key: const ValueKey('uploader-ai-caption-tier'),
                            value: captionTier,
                            onChanged: formBusy ||
                                    isGenerating ||
                                    isSavingStyle ||
                                    isChoosingCaption
                                ? null
                                : onCaptionTierChanged,
                          ),
                        ],
                        const SizedBox(height: AppTheme.spaceMd),
                        if (platformTargets != null) ...[
                          platformTargets!,
                          const SizedBox(height: 12),
                        ],
                        if (isLoadingQuota) ...[
                          CaptionText(
                            'กำลังโหลดโควตา...',
                            key: const ValueKey('uploader-ai-quota-loading'),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppTheme.textSecondary),
                          ),
                          const SizedBox(height: 8),
                        ] else if (quotaLoadFailed) ...[
                          Row(
                            children: [
                              Expanded(
                                child: CaptionText(
                                  'โหลดโควตาไม่สำเร็จ',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: AppTheme.textSecondary),
                                ),
                              ),
                              IconButton(
                                key: const ValueKey('uploader-ai-quota-retry'),
                                tooltip: localizeCaptionMessage(
                                  context,
                                  'โหลดโควตาอีกครั้ง',
                                ),
                                onPressed: isGenerating ? null : onRetryQuota,
                                icon: const Icon(Icons.refresh, size: 18),
                              ),
                            ],
                          ),
                        ] else if (quota != null) ...[
                          CaptionQuotaStrip(
                            plan: quota!.plan,
                            quota: quota!.quota,
                          ),
                          const SizedBox(height: 8),
                        ],
                        if (insufficientCredits) ...[
                          CaptionText(
                            compact
                                ? 'เครดิตไม่พอ ลดช่องทางหรือเติมเครดิต'
                                : 'เครดิตไม่พอ เติมเครดิตเพื่อให้ AI ช่วยเขียน',
                            key: const ValueKey(
                              'uploader-ai-insufficient-credits',
                            ),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                          ),
                          const SizedBox(height: 8),
                        ],
                        // A plan without AI captions sees a quiet path to the packages.
                        // The tap still re-checks the fresh plan, so a stale Basic quota
                        // never blocks someone who has just upgraded.
                        if (aiLocked)
                          Builder(
                            builder: (actionContext) {
                              onActionBuilt?.call(actionContext);
                              return OutlinedButton.icon(
                                key: const ValueKey(
                                  'uploader-ai-generate-button',
                                ),
                                onPressed:
                                    formBusy || isGenerating || isSavingStyle
                                    ? null
                                    : onGenerate,
                                icon: const Icon(
                                  Icons.workspace_premium_outlined,
                                  size: 18,
                                ),
                                label: const CaptionText(
                                  'ดูแพ็กเกจเพื่อใช้ AI',
                                ),
                              );
                            },
                          )
                        else
                          Builder(
                            builder: (actionContext) {
                              onActionBuilt?.call(actionContext);
                              return PostDeePressFeedback(
                                enabled:
                                    animate &&
                                    !insufficientCredits &&
                                    !formBusy &&
                                    !isGenerating &&
                                    !isSavingStyle &&
                                    selectedPlatformCount != 0,
                                child: PostDeeGradientButton(
                                  key: const ValueKey(
                                    'uploader-ai-generate-button',
                                  ),
                                  height: compact || largeText ? null : 48,
                                  labelMaxLines: compact || largeText
                                      ? null
                                      : 1,
                                  label: localizeCaptionMessage(
                                    context,
                                    isGenerating
                                        ? progressMessage ?? 'กำลังเตรียมแคปชัน...'
                                        : isSavingStyle
                                        ? 'กำลังบันทึกสไตล์...'
                                        : requiredCredits == 0
                                        ? 'เลือกช่องทางให้ AI เขียน'
                                        : 'สร้างแคปชั่น · $requiredCredits เครดิต',
                                  ),
                                  icon: Icons.auto_awesome,
                                  onPressed:
                                      formBusy ||
                                          insufficientCredits ||
                                          isGenerating ||
                                          isSavingStyle ||
                                          selectedPlatformCount == 0
                                      ? null
                                      : onGenerate,
                                ),
                              );
                            },
                          ),
                        if (!aiLocked) ...[
                          const SizedBox(height: AppTheme.spaceSm),
                          CaptionText(
                            'ใช้เครดิตเมื่อสร้างผลลัพธ์แล้ว เปิดดูหรือเลือกใช้ไม่หักเพิ่ม',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppTheme.textSecondary),
                          ),
                        ],
                        if (onReopenResult != null)
                          TextButton.icon(
                            key: const ValueKey('uploader-ai-reopen-result'),
                            onPressed:
                                formBusy ||
                                    isGenerating ||
                                    isChoosingCaption ||
                                    isSavingStyle
                                ? null
                                : onReopenResult,
                            icon: const Icon(Icons.history, size: 18),
                            label: const CaptionText(
                              'ดูผล AI ที่สร้างไว้ · ไม่ใช้เครดิตเพิ่ม',
                            ),
                          ),
                        if (isGenerating || captionReady) ...[
                          const SizedBox(height: 10),
                          Semantics(
                            liveRegion: true,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ExcludeSemantics(
                                  child: SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: isGenerating
                                        ? (_uploaderMotionAllowed(
                                                context,
                                                animate,
                                              )
                                              ? const CircularProgressIndicator(
                                                  key: ValueKey(
                                                    'uploader-ai-waiting-indicator',
                                                  ),
                                                  strokeWidth: 2,
                                                )
                                              : const Icon(
                                                  Icons.hourglass_empty,
                                                  key: ValueKey(
                                                    'uploader-ai-waiting-indicator',
                                                  ),
                                                  size: 18,
                                                ))
                                        : Icon(
                                            Icons.check_circle_outline,
                                            color: AppTheme.successInk,
                                            size: 18,
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: CaptionText(
                                    isGenerating
                                        ? 'กำลังเตรียมแคปชันจากคลิปที่เลือก'
                                        : 'แคปชันพร้อมแล้ว ตรวจข้อความก่อนใช้',
                                    key: isGenerating
                                        ? null
                                        : const ValueKey(
                                            'uploader-ai-caption-ready',
                                          ),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (!compact) ...[
                          const SizedBox(height: 4),
                          ExpansionTile(
                            key: const ValueKey('uploader-ai-open-panel'),
                            maintainState: true,
                            tilePadding: EdgeInsets.zero,
                            childrenPadding: const EdgeInsets.only(bottom: 8),
                            title: const CaptionText(
                              'ปรับสไตล์และคำแนะนำ',
                              style: TextStyle(fontSize: 13),
                            ),
                            children: [
                              SizedBox(
                                width: double.infinity,
                                child: PostDeePressFeedback(
                                  enabled:
                                      animate &&
                                      !isGenerating &&
                                      !isSavingStyle,
                                  child: OutlinedButton.icon(
                                    key: const ValueKey(
                                      'uploader-ai-style-button',
                                    ),
                                    onPressed: isGenerating || isSavingStyle
                                        ? null
                                        : onOpenStyle,
                                    icon: const Icon(Icons.tune),
                                    label: const CaptionText('สไตล์การเขียน'),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              _CaptionInstructionsField(
                                controller: guidanceController,
                                readOnly: formBusy,
                                hint:
                                    'เช่น ขอขายจริงใจ / อยากได้แนวตลก / เน้นลูกค้าแม่และเด็ก',
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScheduleDayOption {
  const _ScheduleDayOption({
    required this.label,
    required this.daysFromToday,
    required this.keySuffix,
  });

  final String label;
  final int daysFromToday;
  final String keySuffix;
}

class _ScheduleTimeOption {
  const _ScheduleTimeOption({
    required this.label,
    required this.time,
    required this.keySuffix,
  });

  final String label;
  final TimeOfDay time;
  final String keySuffix;
}

class _SchedulePanel extends StatelessWidget {
  const _SchedulePanel({
    required this.now,
    required this.scheduledAtController,
    required this.selectedDate,
    required this.selectedTime,
    required this.onPostNow,
    required this.onSchedule,
    required this.onQuickDaySelected,
    required this.onTimeSelected,
    required this.onPickCustomTime,
    required this.onPickCustomDate,
    this.schedulePlan,
    this.scheduleAvailable,
  });

  static const _dayOptions = [
    _ScheduleDayOption(
      label: 'วันนี้',
      daysFromToday: 0,
      keySuffix: 'today',
    ),
    _ScheduleDayOption(
      label: 'พรุ่งนี้',
      daysFromToday: 1,
      keySuffix: 'tomorrow',
    ),
  ];

  static const _timeOptions = [
    _ScheduleTimeOption(
      label: '09:00',
      time: TimeOfDay(hour: 9, minute: 0),
      keySuffix: '0900',
    ),
    _ScheduleTimeOption(
      label: '12:00',
      time: TimeOfDay(hour: 12, minute: 0),
      keySuffix: '1200',
    ),
    _ScheduleTimeOption(
      label: '18:30',
      time: TimeOfDay(hour: 18, minute: 30),
      keySuffix: '1830',
    ),
  ];

  static const _thaiMonths = [
    'ม.ค.',
    'ก.พ.',
    'มี.ค.',
    'เม.ย.',
    'พ.ค.',
    'มิ.ย.',
    'ก.ค.',
    'ส.ค.',
    'ก.ย.',
    'ต.ค.',
    'พ.ย.',
    'ธ.ค.',
  ];

  static const _englishMonths = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  final DateTime Function() now;
  final TextEditingController scheduledAtController;
  final DateTime? selectedDate;
  final TimeOfDay? selectedTime;
  final VoidCallback onPostNow;
  final VoidCallback onSchedule;
  final ValueChanged<int> onQuickDaySelected;
  final ValueChanged<TimeOfDay> onTimeSelected;
  final VoidCallback onPickCustomTime;
  final VoidCallback onPickCustomDate;
  final String? schedulePlan;
  final bool? scheduleAvailable;

  DateTime _todayDate() {
    final currentTime = now().toLocal();
    return DateTime(currentTime.year, currentTime.month, currentTime.day);
  }

  bool _isSameDate(DateTime left, DateTime right) =>
      left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;

  bool _isSameTime(TimeOfDay left, TimeOfDay right) =>
      left.hour == right.hour && left.minute == right.minute;

  _ScheduleDayOption? _readQuickSelectedDay(DateTime date, DateTime today) {
    for (final option in _dayOptions) {
      final optionDate = today.add(Duration(days: option.daysFromToday));

      if (_isSameDate(date, optionDate)) {
        return option;
      }
    }

    return null;
  }

  bool _isQuickTime(TimeOfDay time) {
    for (final option in _timeOptions) {
      if (_isSameTime(time, option.time)) {
        return true;
      }
    }

    return false;
  }

  String _formatDate(BuildContext context, DateTime date) {
    final today = _todayDate();

    if (_isSameDate(date, today)) {
      return reviewText(context, 'วันนี้', 'Today');
    }

    if (_isSameDate(date, today.add(const Duration(days: 1)))) {
      return reviewText(context, 'พรุ่งนี้', 'Tomorrow');
    }

    final months = reviewUsesThai(context) ? _thaiMonths : _englishMonths;
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  String _formatTime(TimeOfDay time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');

    return '$hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final hasSchedule = scheduledAtController.text.trim().isNotEmpty &&
        selectedDate != null &&
        selectedTime != null;
    final today = _todayDate();
    final quickSelectedDay = selectedDate == null
        ? null
        : _readQuickSelectedDay(selectedDate!, today);
    final hasCustomTime = selectedTime != null && !_isQuickTime(selectedTime!);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: AppTheme.accent.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(AppTheme.tileRadius),
              ),
              child: const Padding(
                padding: EdgeInsets.all(7),
                child: Icon(
                  Icons.calendar_month,
                  color: AppTheme.accent,
                  size: 18,
                ),
              ),
            ),
            const SizedBox(width: AppTheme.spaceSm),
            Expanded(
              child: ReviewText(
                'ตั้งเวลาโพสต์',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _ScheduleModeButton(
                label: 'โพสต์เลย',
                testKey: const ValueKey('uploader-schedule-now'),
                icon: Icons.flash_on_outlined,
                isSelected: !hasSchedule,
                onPressed: onPostNow,
              ),
            ),
            const SizedBox(width: AppTheme.spaceSm),
            Expanded(
              child: _ScheduleModeButton(
                label: 'ตั้งเวลา',
                testKey: const ValueKey('uploader-schedule-later'),
                icon: Icons.schedule_outlined,
                isSelected: hasSchedule,
                onPressed: onSchedule,
              ),
            ),
          ],
        ),
        if (scheduleAvailable == false) ...[
          const SizedBox(height: AppTheme.spaceSm),
          Text(
            reviewText(context,
                'การตั้งเวลาใช้ Starter หรือ Pro · เก็บร่างในเครื่องไว้ก่อนได้',
                'Scheduling needs Starter or Pro. You can save a local draft first.'),
            key: const ValueKey('uploader-schedule-access-hint'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (!hasSchedule && selectedDate != null) ...[
          const SizedBox(height: 10),
          Text(
            reviewText(
                context,
                'วันที่จากปฏิทิน: ${_formatDate(context, selectedDate!)} · กดตั้งเวลาเพื่อเลือกเวลา',
                'Calendar date: ${_formatDate(context, selectedDate!)} · Tap Schedule to choose a time.'),
            key: const ValueKey('uploader-calendar-date-hint'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppTheme.textSecondary,
                ),
          ),
        ],
        if (hasSchedule) ...[
          const SizedBox(height: 10),
          DecoratedBox(
            key: const ValueKey('uploader-schedule-summary'),
            decoration: BoxDecoration(
              color: AppTheme.accentCyan.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(AppTheme.tileRadius),
              border: Border.all(
                color: AppTheme.accentCyan.withValues(alpha: 0.34),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(
                children: [
                  Icon(
                    Icons.event_available_outlined,
                    color: AppTheme.accentCyanInk,
                    size: 17,
                  ),
                  const SizedBox(width: AppTheme.spaceSm),
                  Expanded(
                    child: Text(
                      reviewText(
                          context,
                          'ลงโพสต์ ${_formatDate(context, selectedDate!)} เวลา ${_formatTime(selectedTime!)} น.',
                          'Post ${_formatDate(context, selectedDate!)} at ${_formatTime(selectedTime!)}'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppTheme.textPrimary,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          ReviewText(
            'เลือกวัน',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: AppTheme.textSecondary,
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in _dayOptions)
                _SchedulePickerChip(
                  key: ValueKey('uploader-schedule-day-${option.keySuffix}'),
                  label: option.label,
                  icon: option.daysFromToday == 0
                      ? Icons.today_outlined
                      : Icons.event_outlined,
                  isSelected: quickSelectedDay?.keySuffix == option.keySuffix,
                  onPressed: () => onQuickDaySelected(option.daysFromToday),
                ),
              _SchedulePickerChip(
                key: const ValueKey('uploader-schedule-day-custom'),
                label: selectedDate == null || quickSelectedDay != null
                    ? 'เลือกวัน'
                    : _formatDate(context, selectedDate!),
                icon: Icons.edit_calendar_outlined,
                isSelected: selectedDate != null && quickSelectedDay == null,
                onPressed: onPickCustomDate,
              ),
            ],
          ),
          const SizedBox(height: 10),
          ReviewText(
            'เลือกเวลา',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: AppTheme.textSecondary,
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in _timeOptions)
                _SchedulePickerChip(
                  key: ValueKey('uploader-schedule-time-${option.keySuffix}'),
                  label: option.label,
                  icon: Icons.schedule_outlined,
                  isSelected: selectedTime != null &&
                      _isSameTime(selectedTime!, option.time),
                  onPressed: () => onTimeSelected(option.time),
                ),
              _SchedulePickerChip(
                key: const ValueKey('uploader-schedule-time-custom'),
                label: hasCustomTime ? _formatTime(selectedTime!) : 'กำหนดเอง',
                icon: Icons.edit_calendar_outlined,
                isSelected: hasCustomTime,
                onPressed: onPickCustomTime,
              ),
            ],
          ),
        ],
        const SizedBox(height: AppTheme.spaceSm),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.public,
              size: 16,
              color: AppTheme.textSecondary,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    switch (schedulePlan) {
                      'STARTER' =>
                        localizeReviewMessage(context,
                            'แพ็กเกจ Starter ตั้งเวลาล่วงหน้าได้สูงสุด 14 วัน'),
                      'PRO' => localizeReviewMessage(context,
                          'แพ็กเกจ Pro ตั้งเวลาล่วงหน้าได้สูงสุด 30 วัน'),
                      'BUSINESS' => localizeReviewMessage(context,
                          'แพ็กเกจ Business ตั้งเวลาล่วงหน้าได้สูงสุด 30 วัน'),
                      _ => getSchedulePlanSummary(
                          languageCode: reviewUsesThai(context) ? 'th' : 'en'),
                    },
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SchedulePickerChip extends StatelessWidget {
  const _SchedulePickerChip({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onPressed,
    super.key,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(button: true, selected: isSelected, child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
      child: InkWell(
      borderRadius: BorderRadius.circular(AppTheme.pillRadius),
      onTap: onPressed,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.accent.withValues(alpha: 0.18)
              : AppTheme.glassDeep,
          borderRadius: BorderRadius.circular(AppTheme.pillRadius),
          border: Border.all(
            color: isSelected ? AppTheme.accent : AppTheme.border,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color:
                    isSelected ? AppTheme.accentCyan : AppTheme.textSecondary,
              ),
              const SizedBox(width: 5),
              Flexible(
                  child: ReviewText(
                label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: isSelected
                          ? AppTheme.textPrimary
                          : AppTheme.textSecondary,
                      fontWeight: FontWeight.w800,
                    ),
              )),
            ],
          ),
        ),
      ),
    )));
  }
}

class _ScheduleModeButton extends StatelessWidget {
  const _ScheduleModeButton({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onPressed,
    this.testKey,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onPressed;
  final Key? testKey;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      key: testKey,
      constraints: const BoxConstraints(minHeight: 48),
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 15),
        label: ReviewText(label),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: const Size(0, 48),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
          backgroundColor:
              isSelected ? AppTheme.accent.withValues(alpha: 0.16) : null,
          side: BorderSide(
            color: isSelected ? AppTheme.accent : AppTheme.border,
          ),
        ),
      ),
    );
  }
}

/// Standard / Smart choice for AI captions, shown only when the server
/// advertises Smart. The credit price per channel is always visible.
class _CaptionTierPicker extends StatelessWidget {
  const _CaptionTierPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final String value;
  final ValueChanged<String>? onChanged;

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
              (captionTierStandard, 'มาตรฐาน · 1 เครดิต/ช่องทาง'),
              (captionTierSmart, 'ฉลาดพิเศษ · 2 เครดิต/ช่องทาง'),
            ])
              ChoiceChip(
                key: ValueKey('uploader-ai-caption-tier-$tier'),
                label: CaptionText(label),
                selected: value == tier,
                showCheckmark: false,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: onChanged == null ? null : (_) => onChanged!(tier),
              ),
          ],
        ),
        const SizedBox(height: AppTheme.spaceXs),
        CaptionText(
          smart
              ? 'ภาษาลื่นขึ้น พลาดน้อยลง AI ดูทั้งคลิป ใช้เวลานานขึ้น (ไม่เกิน 1 นาที)'
              : 'AI ฟังเสียงและดูภาพจากคลิป ได้ผลภายใน 30 วินาที',
          key: const ValueKey('uploader-ai-caption-tier-detail'),
          style: textTheme.bodySmall?.copyWith(color: AppTheme.textSecondary),
        ),
      ],
    );
  }
}
