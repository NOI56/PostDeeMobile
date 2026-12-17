import 'package:flutter/foundation.dart';

import '../../core/network/postdee_api_client.dart';
import '../platforms/social_platform.dart';
import 'first_comment_targets.dart';
import 'platform_publish_preflight.dart';
import 'threads_topic.dart';

export '../../core/network/postdee_api_client.dart'
    show TikTokCreatorInfo, TikTokPrivacyLevel;

enum TikTokPublishMode {
  inboxDraft,
  directPost,
}

enum YouTubeVisibility {
  private,
  unlisted,
  public,
}

enum FacebookPublishMode {
  pageDraft,
  publish,
}

/// The longest first comment a post may carry, counted in UTF-16 code units
/// (Dart `String.length`) after trimming, as the API counts it: the most an
/// automatic Instagram first comment may hold (round 2, 2026-12-17; 2,200
/// before), for reminder channels and automatic ones alike. TikTok and
/// Threads take less (first_comment_targets.dart, round 3).
const firstCommentMaxLength = 2196;

/// The longest note to self a reminder post may carry, counted like
/// [firstCommentMaxLength].
const reminderNoteMaxLength = 1000;

/// Uses the caption's first sentence; a blank saved title means automatic mode.
String safeYouTubeTitleSuggestion(String caption) {
  for (final line in caption.split(RegExp(r'\r\n?|\n'))) {
    final title = line
        .replaceAll(RegExp(r'[<>]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (title.isNotEmpty) {
      final sentenceEnd = RegExp(r'[.!?。！？](?:\s|$)').firstMatch(title);
      final sentence = sentenceEnd == null
          ? title
          : title.substring(0, sentenceEnd.start + 1);
      return String.fromCharCodes(sentence.runes.take(100)).trim();
    }
  }
  return '';
}

/// User-visible publishing choices that differ between social platforms.
///
/// Direct Post requires fresh creator capabilities in the caller and verified
/// prepared-video duration before serialization. Inbox retains its old shape.
class PlatformPublishSettings {
  const PlatformPublishSettings({
    this.usePlatformCaptions = false,
    this.platformCaptions = const {},
    this.aiCaptionPlatforms = const {},
    this.tiktokPublishMode = TikTokPublishMode.inboxDraft,
    this.tiktokPrivacyLevel,
    this.tiktokCreatorInfoRevision,
    this.tiktokAllowComment = false,
    this.tiktokAllowDuet = false,
    this.tiktokAllowStitch = false,
    this.tiktokBrandContentToggle = false,
    this.tiktokBrandOrganicToggle = false,
    this.tiktokIsAigc = false,
    this.tiktokMusicUsageConfirmed = false,
    this.tiktokBrandedContentPolicyConfirmed = false,
    this.tiktokVideoDurationSeconds,
    this.youtubeTitle = '',
    this.youtubeAiTitle = '',
    this.youtubeVisibility = YouTubeVisibility.public,
    this.youtubeMadeForKids,
    this.youtubeContainsSyntheticMedia,
    this.instagramShareToFeed = true,
    this.instagramIsAiGenerated,
    this.facebookPublishMode,
    this.facebookIsAiGenerated,
    this.threadsTopicTag,
    this.firstComment = '',
    this.reminderNote = '',
    this.firstCommentAutomaticPlatforms = const {},
  });

  /// Per-post caption drafts stay available when the shared editor is active.
  final bool usePlatformCaptions;
  final Map<SocialPlatform, String> platformCaptions;

  /// Per-post generation targets are separate from publishing destinations.
  final Set<SocialPlatform> aiCaptionPlatforms;

  /// Direct Post whenever the server offers it; an inbox draft only while it
  /// is closed (owner decision 2026-12-15, see [withPublicPosting]).
  final TikTokPublishMode tiktokPublishMode;
  final TikTokPrivacyLevel? tiktokPrivacyLevel;
  final String? tiktokCreatorInfoRevision;
  final bool tiktokAllowComment;
  final bool tiktokAllowDuet;
  final bool tiktokAllowStitch;
  final bool tiktokBrandContentToggle;
  final bool tiktokBrandOrganicToggle;
  final bool tiktokIsAigc;
  final bool tiktokMusicUsageConfirmed;
  final bool tiktokBrandedContentPolicyConfirmed;
  final double? tiktokVideoDurationSeconds;
  final String youtubeTitle;

  /// The YouTube title AI wrote with the latest applied AI caption, or empty.
  /// It stands in for the first-line suggestion only while [youtubeTitle] is
  /// empty and the YouTube caption is not (AI YouTube title, 2026-11-27).
  final String youtubeAiTitle;

  /// Public for every new post (owner decision 2026-12-15). Drafts and
  /// submissions saved earlier may hold another value; recovery repeats it.
  final YouTubeVisibility youtubeVisibility;
  final bool? youtubeMadeForKids;
  final bool? youtubeContainsSyntheticMedia;
  final bool instagramShareToFeed;
  final bool? instagramIsAiGenerated;

  /// Publishing on the Page for every new post (owner decision 2026-12-15);
  /// null and Page drafts remain only in drafts saved earlier.
  final FacebookPublishMode? facebookPublishMode;
  final bool? facebookIsAiGenerated;

  /// The Threads topic the member typed, already cleaned by
  /// [cleanThreadsTopic]; empty means no topic. Null follows the first
  /// hashtag of the Threads caption ([threadsTopicSuggestion]) until
  /// [resolvedForCaption] fixes it for review and sending.
  final String? threadsTopicTag;

  /// The post's first comment, as typed; empty means none. One text for the
  /// whole post: every reminder channel of it gets it to paste by hand
  /// (2026-12-17), and since round 2 an automatic Instagram or Facebook
  /// channel whose connection says `firstCommentEnabled` gets it to post
  /// right after the Reel ([firstCommentAutomaticPlatforms]); since round 3
  /// TikTok, YouTube Shorts and Threads too.
  /// Drafts keep it under the round 1 key `reminderFirstComment`.
  final String firstComment;

  /// The seller's private note for posting a reminder post by hand (which
  /// song, what text on the clip), as typed; empty means none. Never posted
  /// and never part of the caption. Shared like [firstComment], but only
  /// reminder channels get it.
  final String reminderNote;

  /// The automatic channels the send gives [firstComment] (round 2,
  /// 2026-12-17; TikTok, YouTube Shorts and Threads since round 3): the
  /// chosen ones whose connection said `firstCommentEnabled` and whose
  /// settings allowed it when the send started
  /// ([automaticFirstCommentPlatforms]). The composer records
  /// it as it saves the draft for the send, so the request and any later
  /// look-up of it (submission recovery, often before connections load)
  /// carry exactly the same settings. Drafts keep it under
  /// `firstCommentAutomaticPlatforms`, only when it is not empty; drafts
  /// from before it have none, so they never send an automatic comment.
  final Set<SocialPlatform> firstCommentAutomaticPlatforms;

  /// The topic Threads gets for [caption]: the typed one, else the caption's
  /// first hashtag. Empty sends no topic.
  String resolvedThreadsTopic(String caption) =>
      threadsTopicTag ??
      threadsTopicSuggestion(effectiveCaption(SocialPlatform.threads, caption));

  String effectiveCaption(SocialPlatform platform, String sharedCaption) =>
      usePlatformCaptions
          ? platformCaptions[platform] ?? sharedCaption
          : sharedCaption;

  /// True when the automatic YouTube title is the one AI wrote: the seller has
  /// not typed a title, AI wrote one, and the YouTube caption is not empty.
  bool usesAiYoutubeTitle(String caption) =>
      youtubeTitle.trim().isEmpty &&
      youtubeAiTitle.trim().isNotEmpty &&
      effectiveCaption(SocialPlatform.youtubeShorts, caption).trim().isNotEmpty;

  /// Resolve only for validation/review/submission. Drafts retain the override
  /// so automatic titles continue to follow edits to their saved caption.
  /// A typed title wins, then the AI title, then the caption's first line.
  /// The Threads topic follows the same rule: a typed one wins, then the
  /// caption's first hashtag.
  PlatformPublishSettings resolvedForCaption(String caption) {
    final withTopic = threadsTopicTag != null
        ? this
        : copyWith(threadsTopicTag: resolvedThreadsTopic(caption));
    return youtubeTitle.trim().isNotEmpty
        ? withTopic
        : withTopic.copyWith(
            youtubeTitle: usesAiYoutubeTitle(caption)
                ? youtubeAiTitle.trim()
                : safeYouTubeTitleSuggestion(
                    effectiveCaption(SocialPlatform.youtubeShorts, caption),
                  ),
          );
  }

  /// Every post goes out public (owner decision 2026-12-15): YouTube is
  /// public, Facebook publishes on the Page, and TikTok posts directly
  /// whenever [tikTokDirectPost] says the server offers it; an inbox draft is
  /// kept only while Direct Post is closed. Remembered settings, channel
  /// presets, restored drafts and "post again" may still hold an older
  /// choice, so composers pass their settings through here before a draft is
  /// saved or sent. Answers the seller gave stay; a draft that becomes a
  /// Direct Post drops what it confirmed, as a change of mode always has.
  PlatformPublishSettings withPublicPosting({required bool tikTokDirectPost}) {
    final toDirect = tikTokDirectPost &&
        tiktokPublishMode == TikTokPublishMode.inboxDraft;
    if (!toDirect &&
        youtubeVisibility == YouTubeVisibility.public &&
        facebookPublishMode == FacebookPublishMode.publish) {
      return this;
    }
    final public = copyWith(
        youtubeVisibility: YouTubeVisibility.public,
        facebookPublishMode: FacebookPublishMode.publish);
    return toDirect
        ? public.copyWith(
            tiktokPublishMode: TikTokPublishMode.directPost,
            tiktokCreatorInfoRevision: null,
            tiktokVideoDurationSeconds: null,
            tiktokMusicUsageConfirmed: false,
            tiktokBrandedContentPolicyConfirmed: false)
        : public;
  }

  /// [toDraftJson] for telling whether the seller changed anything: the
  /// choices [withPublicPosting] makes for them (YouTube public, Facebook on
  /// the Page, TikTok's way of sending) are left out of the comparison, so a
  /// draft saved before 2026-12-15 does not read as changed just because the
  /// composer made it public.
  /// The channels a send recorded for the first comment are not the
  /// seller's change either.
  Map<String, Object?> toChangeCheckJson() => withPublicPosting(
          tikTokDirectPost: true)
      .copyWith(firstCommentAutomaticPlatforms: const {})
      .toDraftJson();

  PlatformPublishSettings copyWith({
    bool? usePlatformCaptions,
    Map<SocialPlatform, String>? platformCaptions,
    Set<SocialPlatform>? aiCaptionPlatforms,
    TikTokPublishMode? tiktokPublishMode,
    Object? tiktokPrivacyLevel = _keepSetting,
    Object? tiktokCreatorInfoRevision = _keepSetting,
    bool? tiktokAllowComment,
    bool? tiktokAllowDuet,
    bool? tiktokAllowStitch,
    bool? tiktokBrandContentToggle,
    bool? tiktokBrandOrganicToggle,
    bool? tiktokIsAigc,
    bool? tiktokMusicUsageConfirmed,
    bool? tiktokBrandedContentPolicyConfirmed,
    Object? tiktokVideoDurationSeconds = _keepSetting,
    String? youtubeTitle,
    String? youtubeAiTitle,
    YouTubeVisibility? youtubeVisibility,
    Object? youtubeMadeForKids = _keepSetting,
    Object? youtubeContainsSyntheticMedia = _keepSetting,
    bool? instagramShareToFeed,
    Object? instagramIsAiGenerated = _keepSetting,
    Object? facebookPublishMode = _keepSetting,
    Object? facebookIsAiGenerated = _keepSetting,
    Object? threadsTopicTag = _keepSetting,
    String? firstComment,
    String? reminderNote,
    Set<SocialPlatform>? firstCommentAutomaticPlatforms,
  }) =>
      PlatformPublishSettings(
        usePlatformCaptions: usePlatformCaptions ?? this.usePlatformCaptions,
        platformCaptions: platformCaptions ?? this.platformCaptions,
        aiCaptionPlatforms: aiCaptionPlatforms ?? this.aiCaptionPlatforms,
        tiktokPublishMode: tiktokPublishMode ?? this.tiktokPublishMode,
        tiktokPrivacyLevel: identical(tiktokPrivacyLevel, _keepSetting)
            ? this.tiktokPrivacyLevel
            : tiktokPrivacyLevel as TikTokPrivacyLevel?,
        tiktokCreatorInfoRevision:
            identical(tiktokCreatorInfoRevision, _keepSetting)
                ? this.tiktokCreatorInfoRevision
                : tiktokCreatorInfoRevision as String?,
        tiktokAllowComment: tiktokAllowComment ?? this.tiktokAllowComment,
        tiktokAllowDuet: tiktokAllowDuet ?? this.tiktokAllowDuet,
        tiktokAllowStitch: tiktokAllowStitch ?? this.tiktokAllowStitch,
        tiktokBrandContentToggle:
            tiktokBrandContentToggle ?? this.tiktokBrandContentToggle,
        tiktokBrandOrganicToggle:
            tiktokBrandOrganicToggle ?? this.tiktokBrandOrganicToggle,
        tiktokIsAigc: tiktokIsAigc ?? this.tiktokIsAigc,
        tiktokMusicUsageConfirmed:
            tiktokMusicUsageConfirmed ?? this.tiktokMusicUsageConfirmed,
        tiktokBrandedContentPolicyConfirmed:
            tiktokBrandedContentPolicyConfirmed ??
                this.tiktokBrandedContentPolicyConfirmed,
        tiktokVideoDurationSeconds:
            identical(tiktokVideoDurationSeconds, _keepSetting)
                ? this.tiktokVideoDurationSeconds
                : (tiktokVideoDurationSeconds as num?)?.toDouble(),
        youtubeTitle: youtubeTitle ?? this.youtubeTitle,
        youtubeAiTitle: youtubeAiTitle ?? this.youtubeAiTitle,
        youtubeVisibility: youtubeVisibility ?? this.youtubeVisibility,
        youtubeMadeForKids: identical(youtubeMadeForKids, _keepSetting)
            ? this.youtubeMadeForKids
            : youtubeMadeForKids as bool?,
        youtubeContainsSyntheticMedia:
            identical(youtubeContainsSyntheticMedia, _keepSetting)
                ? this.youtubeContainsSyntheticMedia
                : youtubeContainsSyntheticMedia as bool?,
        instagramShareToFeed: instagramShareToFeed ?? this.instagramShareToFeed,
        instagramIsAiGenerated: identical(instagramIsAiGenerated, _keepSetting)
            ? this.instagramIsAiGenerated
            : instagramIsAiGenerated as bool?,
        facebookPublishMode: identical(facebookPublishMode, _keepSetting)
            ? this.facebookPublishMode
            : facebookPublishMode as FacebookPublishMode?,
        facebookIsAiGenerated: identical(facebookIsAiGenerated, _keepSetting)
            ? this.facebookIsAiGenerated
            : facebookIsAiGenerated as bool?,
        threadsTopicTag: identical(threadsTopicTag, _keepSetting)
            ? this.threadsTopicTag
            : threadsTopicTag as String?,
        firstComment: firstComment ?? this.firstComment,
        reminderNote: reminderNote ?? this.reminderNote,
        firstCommentAutomaticPlatforms: firstCommentAutomaticPlatforms ??
            this.firstCommentAutomaticPlatforms,
      );

  bool canSubmit(SocialPlatform platform) {
    switch (platform) {
      case SocialPlatform.tiktok:
        return tiktokValidationMessage == null;
      case SocialPlatform.youtubeShorts:
        return youtubeValidationMessage == null;
      case SocialPlatform.instagramReels:
        return true;
      case SocialPlatform.facebookReels:
        return facebookPublishMode != null;
      case SocialPlatform.threads:
        // The topic is optional and always cleaned before it is stored.
        return true;
      case SocialPlatform.instagramPersonal:
      case SocialPlatform.facebookProfile:
      case SocialPlatform.facebookGroup:
        // A reminder kind has no settings: the member posts it by hand.
        return true;
      case SocialPlatform.shopeeVideo:
      case SocialPlatform.lazadaVideo:
        return false;
    }
  }

  /// What the channels step needs before the clip (owner decisions
  /// 2026-12-13 and 2026-12-16): each channel's own answers, TikTok's
  /// agreements and account details included, so nothing is left to fix
  /// after the clip. Null when nothing is missing. YouTube's automatic title
  /// follows the caption, so [canSubmit] still checks that one at review.
  /// Every message here is one [canSubmit] would also refuse.
  String? channelStepMessage(SocialPlatform platform) {
    switch (platform) {
      case SocialPlatform.tiktok:
        return tiktokValidationMessage;
      case SocialPlatform.youtubeShorts:
        // Only a typed title is checked; an empty one follows the caption.
        final title = youtubeTitle.trim();
        if (title.isNotEmpty &&
            (title.runes.length > 100 ||
                title.contains('<') ||
                title.contains('>'))) {
          return 'ชื่อ YouTube ต้องไม่เกิน 100 ตัวอักษร และห้ามมี < หรือ >';
        }
        if (youtubeMadeForKids == null) {
          return 'ระบุว่าวิดีโอ YouTube ทำมาเพื่อเด็กหรือไม่';
        }
        if (youtubeContainsSyntheticMedia == null) {
          return 'ตอบว่าคลิปนี้มีภาพหรือเสียงที่ทำด้วย AI ให้ดูเหมือนจริงไหม';
        }
        return null;
      case SocialPlatform.instagramReels:
      case SocialPlatform.threads:
      case SocialPlatform.instagramPersonal:
      case SocialPlatform.facebookProfile:
      case SocialPlatform.facebookGroup:
        return null;
      case SocialPlatform.facebookReels:
        return facebookPublishMode == null
            ? 'เลือกว่าจะเผยแพร่หรือเก็บเป็นร่างบนเพจก่อน'
            : null;
      case SocialPlatform.shopeeVideo:
      case SocialPlatform.lazadaVideo:
        return 'ช่องทางนี้ยังไม่พร้อมให้โพสต์';
    }
  }

  String? get tiktokValidationMessage {
    if (tiktokPublishMode == TikTokPublishMode.inboxDraft) return null;
    if (tiktokPrivacyLevel == null) return 'เลือกผู้ที่สามารถดูวิดีโอ TikTok';
    if (!_tikTokRevisionPattern.hasMatch(tiktokCreatorInfoRevision ?? '')) {
      return 'ตรวจสอบบัญชี TikTok และตัวเลือกการโพสต์อีกครั้ง';
    }
    if (!tiktokMusicUsageConfirmed) return 'ยอมรับเงื่อนไขการใช้เพลงของ TikTok ก่อน';
    if (tiktokBrandContentToggle &&
        tiktokPrivacyLevel == TikTokPrivacyLevel.selfOnly) {
      return 'ถ้าเลือก “โปรโมตแบรนด์ของบุคคลอื่น” จะตั้งเป็นเฉพาะฉันไม่ได้';
    }
    if (tiktokBrandContentToggle && !tiktokBrandedContentPolicyConfirmed) {
      return 'ยอมรับนโยบาย Branded Content ของ TikTok ก่อน';
    }
    return null;
  }

  String? validateTikTokCreatorInfo(TikTokCreatorInfo creatorInfo,
      {bool validateDuration = true}) {
    if (tiktokPublishMode == TikTokPublishMode.inboxDraft) return null;
    final configurationError = tiktokValidationMessage;
    if (configurationError != null) return configurationError;
    if (!creatorInfo.privacyLevelOptions.contains(tiktokPrivacyLevel)) {
      return 'บัญชี TikTok นี้ไม่รองรับ “ใครดูได้” ที่เลือกไว้ กรุณาเลือกอีกครั้ง';
    }
    if ((tiktokAllowComment && creatorInfo.commentDisabled) ||
        (tiktokAllowDuet && creatorInfo.duetDisabled) ||
        (tiktokAllowStitch && creatorInfo.stitchDisabled)) {
      return 'บัญชี TikTok ปิดการโต้ตอบที่เลือก กรุณาตรวจสอบใหม่';
    }
    if (validateDuration) {
      final duration = tiktokVideoDurationSeconds;
      final maximum = platformVideoDurationRule(SocialPlatform.tiktok,
          tikTokMaxDurationSeconds: creatorInfo.maxVideoPostDurationSec)!
          .maximumSeconds;
      if (creatorInfo.maxVideoPostDurationSec <= 0 ||
          duration == null ||
          !duration.isFinite ||
          duration <= 0 ||
          duration > maximum) {
        return 'ตรวจสอบความยาววิดีโอให้ตรงกับข้อจำกัดบัญชี TikTok';
      }
    }
    return null;
  }

  String? get youtubeValidationMessage {
    final title = youtubeTitle.trim();
    if (title.isEmpty) return 'เพิ่มชื่อวิดีโอ YouTube';
    if (title.runes.length > 100 ||
        title.contains('<') ||
        title.contains('>')) {
      return 'ชื่อ YouTube ต้องไม่เกิน 100 ตัวอักษร และห้ามมี < หรือ >';
    }
    if (youtubeMadeForKids == null) {
      return 'ระบุว่าวิดีโอ YouTube ทำมาเพื่อเด็กหรือไม่';
    }
    if (youtubeContainsSyntheticMedia == null) {
      return 'ตอบว่าคลิปนี้มีภาพหรือเสียงที่ทำด้วย AI ให้ดูเหมือนจริงไหม';
    }
    return null;
  }

  /// A chosen automatic channel in [firstCommentAutomaticPlatforms] gets
  /// [firstComment] while its settings still allow it.
  Map<String, Object?> toApiJson({
    required Set<SocialPlatform> selectedPlatforms,
  }) {
    if (selectedPlatforms.any((platform) => !canSubmit(platform))) {
      throw StateError(
        'TikTok direct publishing requires current creator info.',
      );
    }
    if (selectedPlatforms.contains(SocialPlatform.tiktok) &&
        tiktokPublishMode == TikTokPublishMode.directPost) {
      final duration = tiktokVideoDurationSeconds;
      if (duration == null ||
          !duration.isFinite ||
          duration <= 0 ||
          duration > tikTokPostDeeMaxDurationSeconds) {
        throw StateError(
            'TikTok Direct Post requires verified video duration.');
      }
    }

    return {
      if (selectedPlatforms.contains(SocialPlatform.tiktok))
        'TIKTOK': <String, Object?>{
          ..._captionApiJson(SocialPlatform.tiktok),
          'publishMode': switch (tiktokPublishMode) {
            TikTokPublishMode.inboxDraft => 'INBOX_DRAFT',
            TikTokPublishMode.directPost => 'DIRECT_POST',
          },
          if (tiktokPublishMode == TikTokPublishMode.directPost) ...{
            'privacyLevel': tiktokPrivacyLevel!.apiValue,
            'creatorInfoRevision': tiktokCreatorInfoRevision,
            'disableComment': !tiktokAllowComment,
            'disableDuet': !tiktokAllowDuet,
            'disableStitch': !tiktokAllowStitch,
            'brandContentToggle': tiktokBrandContentToggle,
            'brandOrganicToggle': tiktokBrandOrganicToggle,
            'isAigc': tiktokIsAigc,
            'videoDurationSeconds': tiktokVideoDurationSeconds,
            'musicUsageConfirmed': tiktokMusicUsageConfirmed,
            'brandedContentPolicyConfirmed':
                tiktokBrandedContentPolicyConfirmed,
          },
          ..._automaticFirstCommentJson(SocialPlatform.tiktok),
        },
      if (selectedPlatforms.contains(SocialPlatform.youtubeShorts))
        'YOUTUBE_SHORTS': <String, Object?>{
          ..._captionApiJson(SocialPlatform.youtubeShorts),
          'title': youtubeTitle.trim(),
          'visibility': youtubeVisibility.name,
          'madeForKids': youtubeMadeForKids,
          'containsSyntheticMedia': youtubeContainsSyntheticMedia,
          ..._automaticFirstCommentJson(SocialPlatform.youtubeShorts),
        },
      if (selectedPlatforms.contains(SocialPlatform.instagramReels))
        'INSTAGRAM_REELS': <String, Object?>{
          ..._captionApiJson(SocialPlatform.instagramReels),
          'shareToFeed': instagramShareToFeed,
          if (instagramIsAiGenerated != null)
            'isAiGenerated': instagramIsAiGenerated,
          ..._automaticFirstCommentJson(SocialPlatform.instagramReels),
        },
      if (selectedPlatforms.contains(SocialPlatform.facebookReels))
        'FACEBOOK_REELS': <String, Object?>{
          ..._captionApiJson(SocialPlatform.facebookReels),
          'publishMode': switch (facebookPublishMode) {
            FacebookPublishMode.publish => 'PUBLISH',
            FacebookPublishMode.pageDraft => 'PAGE_DRAFT',
            null => throw StateError('Facebook publish mode is required.'),
          },
          if (facebookIsAiGenerated != null)
            'isAiGenerated': facebookIsAiGenerated,
          ..._automaticFirstCommentJson(SocialPlatform.facebookReels),
        },
      if (selectedPlatforms.contains(SocialPlatform.threads))
        'THREADS': _threadsApiJson(),
      ..._reminderApiJson(selectedPlatforms),
    };
  }

  /// The trimmed [firstComment] for an automatic [platform] the send
  /// recorded ([firstCommentAutomaticPlatforms]), only when there is one and
  /// these settings still allow it ([firstCommentAllowedBySettings]: never
  /// with a TikTok inbox draft, TikTok comments off or a YouTube clip made
  /// for kids, which the API refuses); `{}` otherwise. The send and its
  /// recovery read the same saved settings, so both carry the same.
  Map<String, Object?> _automaticFirstCommentJson(SocialPlatform platform) {
    final comment = firstComment.trim();
    return {
      if (automaticFirstCommentBrands.contains(platform) &&
          firstCommentAutomaticPlatforms.contains(platform) &&
          firstCommentAllowedBySettings(platform, this) &&
          comment.isNotEmpty)
        'firstComment': comment,
    };
  }

  /// A reminder kind's settings: its own caption, the post's first comment
  /// and its note to self, each only when there is one (`{}` otherwise). The
  /// member posts it by hand, so nothing else applies. The two texts go
  /// trimmed to every reminder channel of the post.
  Map<String, Object?> _reminderApiJson(Set<SocialPlatform> selected) {
    final comment = firstComment.trim();
    final note = reminderNote.trim();
    return {
      for (final platform in _reminderCaptionPlatforms)
        if (selected.contains(platform))
          platform.apiValue: <String, Object?>{
            ..._captionApiJson(platform),
            if (comment.isNotEmpty) 'firstComment': comment,
            if (note.isNotEmpty) 'note': note,
          },
    };
  }

  /// `{}` plus the caption override, and the topic only when there is one:
  /// the API refuses an empty topic. Call on [resolvedForCaption]'s result
  /// so the caption's first hashtag is included. The first comment goes as
  /// for every automatic channel.
  Map<String, Object?> _threadsApiJson() {
    final topic = cleanThreadsTopic(threadsTopicTag ?? '');
    return <String, Object?>{
      ..._captionApiJson(SocialPlatform.threads),
      if (topic.isNotEmpty) 'topicTag': topic,
      ..._automaticFirstCommentJson(SocialPlatform.threads),
    };
  }

  /// Serializes a saved intent only for the read-only submission recovery route.
  /// Missing historical answers stay missing. New publishing must use [toApiJson].
  /// [caption] is the post's shared caption: an unresolved Threads topic
  /// follows its first hashtag exactly as the send did.
  /// The first comment goes to the automatic channels the send recorded
  /// ([firstCommentAutomaticPlatforms]), as [toApiJson] sent it.
  Map<String, Object?> toRecoveryApiJson({
    required Set<SocialPlatform> selectedPlatforms,
    String? caption,
  }) =>
      {
        if (selectedPlatforms.contains(SocialPlatform.tiktok))
          'TIKTOK': <String, Object?>{
            ..._captionApiJson(SocialPlatform.tiktok),
            'publishMode': switch (tiktokPublishMode) {
              TikTokPublishMode.inboxDraft => 'INBOX_DRAFT',
              TikTokPublishMode.directPost => 'DIRECT_POST',
            },
            if (tiktokPublishMode == TikTokPublishMode.directPost) ...{
              'privacyLevel': tiktokPrivacyLevel?.apiValue,
              'creatorInfoRevision': tiktokCreatorInfoRevision,
              'disableComment': !tiktokAllowComment,
              'disableDuet': !tiktokAllowDuet,
              'disableStitch': !tiktokAllowStitch,
              'brandContentToggle': tiktokBrandContentToggle,
              'brandOrganicToggle': tiktokBrandOrganicToggle,
              'isAigc': tiktokIsAigc,
              'videoDurationSeconds': tiktokVideoDurationSeconds,
              'musicUsageConfirmed': tiktokMusicUsageConfirmed,
              'brandedContentPolicyConfirmed':
                  tiktokBrandedContentPolicyConfirmed,
            },
            ..._automaticFirstCommentJson(SocialPlatform.tiktok),
          },
        if (selectedPlatforms.contains(SocialPlatform.youtubeShorts))
          'YOUTUBE_SHORTS': <String, Object?>{
            ..._captionApiJson(SocialPlatform.youtubeShorts),
            'visibility': youtubeVisibility.name,
            if (youtubeTitle.trim().isNotEmpty &&
                youtubeMadeForKids != null &&
                youtubeContainsSyntheticMedia != null) ...{
              'title': youtubeTitle.trim(),
              'madeForKids': youtubeMadeForKids,
              'containsSyntheticMedia': youtubeContainsSyntheticMedia,
            },
            ..._automaticFirstCommentJson(SocialPlatform.youtubeShorts),
          },
        if (selectedPlatforms.contains(SocialPlatform.instagramReels))
          'INSTAGRAM_REELS': <String, Object?>{
            ..._captionApiJson(SocialPlatform.instagramReels),
            'shareToFeed': instagramShareToFeed,
            if (instagramIsAiGenerated != null)
              'isAiGenerated': instagramIsAiGenerated,
            ..._automaticFirstCommentJson(SocialPlatform.instagramReels),
          },
        if (selectedPlatforms.contains(SocialPlatform.facebookReels) &&
            facebookPublishMode != null)
          'FACEBOOK_REELS': <String, Object?>{
            ..._captionApiJson(SocialPlatform.facebookReels),
            'publishMode': switch (facebookPublishMode!) {
              FacebookPublishMode.publish => 'PUBLISH',
              FacebookPublishMode.pageDraft => 'PAGE_DRAFT',
            },
            if (facebookIsAiGenerated != null)
              'isAiGenerated': facebookIsAiGenerated,
            ..._automaticFirstCommentJson(SocialPlatform.facebookReels),
          },
        if (selectedPlatforms.contains(SocialPlatform.threads))
          'THREADS': (threadsTopicTag == null && caption != null
                  ? copyWith(threadsTopicTag: resolvedThreadsTopic(caption))
                  : this)
              ._threadsApiJson(),
        ..._reminderApiJson(selectedPlatforms),
      };

  Map<String, Object?> _captionApiJson(SocialPlatform platform) => {
        if (usePlatformCaptions && platformCaptions.containsKey(platform))
          'caption': platformCaptions[platform],
      };

  Map<String, Object?> toDraftJson() => {
        if (usePlatformCaptions) 'usePlatformCaptions': true,
        if (_captionPlatforms.any(aiCaptionPlatforms.contains))
          'aiCaptionPlatforms': [
            for (final platform in _captionPlatforms)
              if (aiCaptionPlatforms.contains(platform)) platform.apiValue,
          ],
        if (platformCaptions.isNotEmpty)
          'platformCaptions': {
            for (final platform in _captionPlatforms)
              if (platformCaptions.containsKey(platform))
                platform.apiValue: platformCaptions[platform],
          },
        'tiktokPublishMode': tiktokPublishMode.name,
        'tiktokPrivacyLevel': tiktokPrivacyLevel?.name,
        'tiktokCreatorInfoRevision': tiktokCreatorInfoRevision,
        'tiktokAllowComment': tiktokAllowComment,
        'tiktokAllowDuet': tiktokAllowDuet,
        'tiktokAllowStitch': tiktokAllowStitch,
        'tiktokBrandContentToggle': tiktokBrandContentToggle,
        'tiktokBrandOrganicToggle': tiktokBrandOrganicToggle,
        'tiktokIsAigc': tiktokIsAigc,
        'tiktokMusicUsageConfirmed': tiktokMusicUsageConfirmed,
        'tiktokBrandedContentPolicyConfirmed':
            tiktokBrandedContentPolicyConfirmed,
        'tiktokVideoDurationSeconds': tiktokVideoDurationSeconds,
        'youtubeTitle': youtubeTitle,
        // Written only when present, so drafts and change checks of posts
        // without an AI title keep their earlier shape.
        if (youtubeAiTitle.isNotEmpty) 'youtubeAiTitle': youtubeAiTitle,
        'youtubeVisibility': youtubeVisibility.name,
        'youtubeMadeForKids': youtubeMadeForKids,
        'youtubeContainsSyntheticMedia': youtubeContainsSyntheticMedia,
        'instagramShareToFeed': instagramShareToFeed,
        if (instagramIsAiGenerated != null)
          'instagramIsAiGenerated': instagramIsAiGenerated,
        'facebookPublishMode': facebookPublishMode?.name,
        if (facebookIsAiGenerated != null)
          'facebookIsAiGenerated': facebookIsAiGenerated,
        // Written only when typed, so drafts without Threads keep their
        // earlier shape.
        if (threadsTopicTag != null) 'threadsTopicTag': threadsTopicTag,
        // Written only when typed, so drafts without them keep their earlier
        // shape (and their upload receipts and change checks still match).
        if (firstComment.isNotEmpty) 'reminderFirstComment': firstComment,
        if (reminderNote.isNotEmpty) 'reminderNote': reminderNote,
        if (firstCommentAutomaticPlatforms
            .any(automaticFirstCommentBrands.contains))
          'firstCommentAutomaticPlatforms': [
            for (final platform in SocialPlatform.values)
              if (automaticFirstCommentBrands.contains(platform) &&
                  firstCommentAutomaticPlatforms.contains(platform))
                platform.apiValue,
          ],
      };

  factory PlatformPublishSettings.fromDraftJson(
    Object? value, {
    bool strict = false,
  }) {
    if (value == null) {
      if (strict) {
        throw const FormatException('platformSettings is required');
      }
      return const PlatformPublishSettings();
    }
    if (value is! Map) {
      throw const FormatException('platformSettings must be an object');
    }
    // Drafts saved before 2026-11-15 may still hold
    // `youtubeCommunityGuidelinesCertified`. PostDee no longer asks for that
    // tick, so the key is read past and never written again.
    final json = Map<String, Object?>.from(value);
    if (strict) {
      const requiredKeys = {
        'tiktokPublishMode',
        'youtubeTitle',
        'youtubeVisibility',
        'youtubeMadeForKids',
        'youtubeContainsSyntheticMedia',
        'instagramShareToFeed',
        'facebookPublishMode',
      };
      if (!json.keys.toSet().containsAll(requiredKeys)) {
        throw const FormatException('platformSettings is incomplete');
      }
    }
    return PlatformPublishSettings(
      usePlatformCaptions: json.containsKey('usePlatformCaptions')
          ? _requiredCaptionMode(json['usePlatformCaptions'])
          : false,
      platformCaptions: json.containsKey('platformCaptions')
          ? _readPlatformCaptionDrafts(json['platformCaptions'])
          : const {},
      aiCaptionPlatforms: json.containsKey('aiCaptionPlatforms')
          ? _readAiCaptionPlatforms(json['aiCaptionPlatforms'])
          : const {},
      tiktokPublishMode: _enumByName(
        TikTokPublishMode.values,
        json['tiktokPublishMode'],
        'tiktokPublishMode',
      ),
      tiktokPrivacyLevel: _nullableEnumByName(TikTokPrivacyLevel.values,
          json['tiktokPrivacyLevel'], 'tiktokPrivacyLevel'),
      tiktokCreatorInfoRevision:
          _nullableTikTokRevision(json['tiktokCreatorInfoRevision']),
      tiktokAllowComment: _optionalTikTokBool(json, 'tiktokAllowComment'),
      tiktokAllowDuet: _optionalTikTokBool(json, 'tiktokAllowDuet'),
      tiktokAllowStitch: _optionalTikTokBool(json, 'tiktokAllowStitch'),
      tiktokBrandContentToggle:
          _optionalTikTokBool(json, 'tiktokBrandContentToggle'),
      tiktokBrandOrganicToggle:
          _optionalTikTokBool(json, 'tiktokBrandOrganicToggle'),
      tiktokIsAigc: _optionalTikTokBool(json, 'tiktokIsAigc'),
      tiktokMusicUsageConfirmed:
          _optionalTikTokBool(json, 'tiktokMusicUsageConfirmed'),
      tiktokBrandedContentPolicyConfirmed:
          _optionalTikTokBool(json, 'tiktokBrandedContentPolicyConfirmed'),
      tiktokVideoDurationSeconds:
          _nullableTikTokDuration(json['tiktokVideoDurationSeconds']),
      youtubeTitle: _stringOrDefault(json['youtubeTitle']),
      // Optional and newer than the manifest; a damaged value only loses the
      // AI title, never the draft.
      youtubeAiTitle: readAiYoutubeTitle(json['youtubeAiTitle']) ?? '',
      youtubeVisibility: _enumByName(
        YouTubeVisibility.values,
        json['youtubeVisibility'],
        'youtubeVisibility',
      ),
      youtubeMadeForKids: _nullableBool(json['youtubeMadeForKids']),
      youtubeContainsSyntheticMedia:
          _nullableBool(json['youtubeContainsSyntheticMedia']),
      instagramShareToFeed:
          _boolOrDefault(json['instagramShareToFeed'], defaultValue: true),
      instagramIsAiGenerated:
          _optionalDeclarationBool(json, 'instagramIsAiGenerated'),
      facebookPublishMode: _nullableEnumByName(
        FacebookPublishMode.values,
        json['facebookPublishMode'],
        'facebookPublishMode',
      ),
      facebookIsAiGenerated:
          _optionalDeclarationBool(json, 'facebookIsAiGenerated'),
      // Optional and newer than the manifest; a damaged value only loses the
      // typed topic, never the draft.
      threadsTopicTag: json['threadsTopicTag'] is String
          ? cleanThreadsTopic(json['threadsTopicTag'] as String)
          : null,
      // Optional and newer than the manifest; drafts saved earlier, and a
      // damaged value, read as no text, never as a broken draft.
      firstComment: _optionalText(json['reminderFirstComment']),
      reminderNote: _optionalText(json['reminderNote']),
      // Newer than the manifest; a damaged value only loses the record.
      firstCommentAutomaticPlatforms: _readFirstCommentAutomaticPlatforms(
          json['firstCommentAutomaticPlatforms']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlatformPublishSettings &&
          other.usePlatformCaptions == usePlatformCaptions &&
          mapEquals(other.platformCaptions, platformCaptions) &&
          setEquals(other.aiCaptionPlatforms, aiCaptionPlatforms) &&
          other.tiktokPublishMode == tiktokPublishMode &&
          other.tiktokPrivacyLevel == tiktokPrivacyLevel &&
          other.tiktokCreatorInfoRevision == tiktokCreatorInfoRevision &&
          other.tiktokAllowComment == tiktokAllowComment &&
          other.tiktokAllowDuet == tiktokAllowDuet &&
          other.tiktokAllowStitch == tiktokAllowStitch &&
          other.tiktokBrandContentToggle == tiktokBrandContentToggle &&
          other.tiktokBrandOrganicToggle == tiktokBrandOrganicToggle &&
          other.tiktokIsAigc == tiktokIsAigc &&
          other.tiktokMusicUsageConfirmed == tiktokMusicUsageConfirmed &&
          other.tiktokBrandedContentPolicyConfirmed ==
              tiktokBrandedContentPolicyConfirmed &&
          other.tiktokVideoDurationSeconds == tiktokVideoDurationSeconds &&
          other.youtubeTitle == youtubeTitle &&
          other.youtubeAiTitle == youtubeAiTitle &&
          other.youtubeVisibility == youtubeVisibility &&
          other.youtubeMadeForKids == youtubeMadeForKids &&
          other.youtubeContainsSyntheticMedia ==
              youtubeContainsSyntheticMedia &&
          other.instagramShareToFeed == instagramShareToFeed &&
          other.instagramIsAiGenerated == instagramIsAiGenerated &&
          other.facebookPublishMode == facebookPublishMode &&
          other.facebookIsAiGenerated == facebookIsAiGenerated &&
          other.threadsTopicTag == threadsTopicTag &&
          other.firstComment == firstComment &&
          other.reminderNote == reminderNote &&
          setEquals(other.firstCommentAutomaticPlatforms,
              firstCommentAutomaticPlatforms);

  @override
  int get hashCode => Object.hashAll([
        usePlatformCaptions,
        Object.hashAll([
          for (final platform in _captionPlatforms)
            if (platformCaptions.containsKey(platform))
              Object.hash(platform, platformCaptions[platform]),
        ]),
        Object.hashAll([
          for (final platform in SocialPlatform.values)
            if (aiCaptionPlatforms.contains(platform)) platform,
        ]),
        tiktokPublishMode,
        tiktokPrivacyLevel,
        tiktokCreatorInfoRevision,
        tiktokAllowComment,
        tiktokAllowDuet,
        tiktokAllowStitch,
        tiktokBrandContentToggle,
        tiktokBrandOrganicToggle,
        tiktokIsAigc,
        tiktokMusicUsageConfirmed,
        tiktokBrandedContentPolicyConfirmed,
        tiktokVideoDurationSeconds,
        youtubeTitle,
        youtubeAiTitle,
        youtubeVisibility,
        youtubeMadeForKids,
        youtubeContainsSyntheticMedia,
        instagramShareToFeed,
        instagramIsAiGenerated,
        facebookPublishMode,
        facebookIsAiGenerated,
        threadsTopicTag,
        firstComment,
        reminderNote,
        Object.hashAll([
          for (final platform in SocialPlatform.values)
            if (firstCommentAutomaticPlatforms.contains(platform)) platform,
        ]),
      ]);
}

/// The reminder kinds (2026-12-17): each keeps a caption of its own.
const _reminderCaptionPlatforms = {
  SocialPlatform.instagramPersonal,
  SocialPlatform.facebookProfile,
  SocialPlatform.facebookGroup,
};

const _captionPlatforms = {
  SocialPlatform.tiktok,
  SocialPlatform.youtubeShorts,
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
  SocialPlatform.threads,
  ..._reminderCaptionPlatforms,
};

bool _requiredCaptionMode(Object? value) {
  if (value is bool) return value;
  throw const FormatException('usePlatformCaptions must be a boolean');
}

Map<SocialPlatform, String> _readPlatformCaptionDrafts(Object? value) {
  if (value is! Map) {
    throw const FormatException('platformCaptions must be an object');
  }
  final captions = <SocialPlatform, String>{};
  for (final entry in value.entries) {
    final platform = _captionPlatforms
        .where((platform) => platform.apiValue == entry.key)
        .firstOrNull;
    if (platform == null || entry.value is! String) {
      throw const FormatException('Invalid platform caption');
    }
    captions[platform] = entry.value as String;
  }
  return Map.unmodifiable(captions);
}

Set<SocialPlatform> _readAiCaptionPlatforms(Object? value) {
  if (value is! List) {
    throw const FormatException('aiCaptionPlatforms must be an array');
  }
  final platforms = <SocialPlatform>{};
  for (final target in value) {
    final platform = _captionPlatforms
        .where((platform) => platform.apiValue == target)
        .firstOrNull;
    if (platform == null) {
      throw const FormatException('Invalid AI caption platform');
    }
    platforms.add(platform);
  }
  return Set.unmodifiable(platforms);
}

final _tikTokRevisionPattern = RegExp(r'^[0-9a-f]{64}$');

String? _nullableTikTokRevision(Object? value) {
  if (value == null) return null;
  if (value is String && _tikTokRevisionPattern.hasMatch(value)) return value;
  throw const FormatException('Invalid TikTok creator revision');
}

double? _nullableTikTokDuration(Object? value) {
  if (value == null) return null;
  if (value is num && value.isFinite && value > 0) return value.toDouble();
  throw const FormatException('Invalid TikTok video duration');
}

bool _optionalTikTokBool(Map<String, Object?> json, String key) {
  if (!json.containsKey(key)) return false;
  if (json[key] is bool) return json[key] as bool;
  throw const FormatException('Expected a TikTok boolean');
}

bool? _optionalDeclarationBool(Map<String, Object?> json, String key) {
  if (!json.containsKey(key)) return null;
  if (json[key] is bool) return json[key] as bool;
  throw FormatException('$key must be a boolean when present');
}

String _optionalText(Object? value) => value is String ? value : '';

/// The automatic channels a draft's send recorded for the first comment;
/// anything else in the list is ignored, and a value that is not a list
/// reads as none.
Set<SocialPlatform> _readFirstCommentAutomaticPlatforms(Object? value) {
  if (value is! List) return const {};
  return Set.unmodifiable({
    for (final platform in automaticFirstCommentBrands)
      if (value.contains(platform.apiValue)) platform,
  });
}

String _stringOrDefault(Object? value) {
  if (value == null) return '';
  if (value is String) return value;
  throw const FormatException('Expected a string');
}

bool? _nullableBool(Object? value) {
  if (value == null || value is bool) return value as bool?;
  throw const FormatException('Expected a boolean');
}

bool _boolOrDefault(Object? value, {bool defaultValue = false}) {
  if (value == null) return defaultValue;
  if (value is bool) return value;
  throw const FormatException('Expected a boolean');
}

T _enumByName<T extends Enum>(
  List<T> values,
  Object? value,
  String fieldName,
) {
  if (value is! String) {
    throw FormatException('$fieldName must be a string');
  }
  for (final candidate in values) {
    if (candidate.name == value) return candidate;
  }
  throw FormatException('$fieldName is unsupported');
}

T? _nullableEnumByName<T extends Enum>(
  List<T> values,
  Object? value,
  String fieldName,
) {
  if (value == null) return null;
  return _enumByName(values, value, fieldName);
}

const _keepSetting = Object();
