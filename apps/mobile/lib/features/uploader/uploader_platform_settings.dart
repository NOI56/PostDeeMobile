part of 'uploader_screen.dart';

// Per-channel settings helpers of the create-post screen, kept out of
// uploader_screen.dart so that file does not grow (Threads, 2026-12-01).

/// What a channel's settings remember on this device. TikTok's rules leave
/// every choice to each clip; the other channels remember their AI answer,
/// which the member checks for each clip (owner decisions 2026-11-15). Who
/// can view and how a post goes out are not choices: every post goes out
/// public (owner decision 2026-12-15).
String _platformMemoryMessage(SocialPlatform platform) => switch (platform) {
      SocialPlatform.tiktok =>
        'ตามกฎของ TikTok ต้องตั้งค่าโพสต์ใหม่ทุกคลิป '
            'เครื่องนี้จึงไม่จำค่าของ TikTok',
      SocialPlatform.youtubeShorts =>
        'บันทึกแล้วเครื่องนี้จะจำคำตอบเรื่องเนื้อหาสำหรับเด็ก '
            'และคำตอบเรื่อง AI ของช่องนี้ แต่ต้องเช็กคำตอบเรื่อง AI ทุกคลิป',
      SocialPlatform.instagramReels =>
        'บันทึกแล้วเครื่องนี้จะจำการแชร์ไปยังฟีดและคำตอบเรื่อง AI '
            'ของบัญชีนี้ แต่ต้องเช็กคำตอบเรื่อง AI ทุกคลิป',
      SocialPlatform.facebookReels =>
        'บันทึกแล้วเครื่องนี้จะจำคำตอบเรื่อง AI '
            'ของเพจนี้ แต่ต้องเช็กคำตอบเรื่อง AI ทุกคลิป',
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
          youtubeVisibility: YouTubeVisibility.public,
          youtubeMadeForKids: null,
          youtubeContainsSyntheticMedia: null),
      SocialPlatform.instagramReels => settings.copyWith(
          instagramShareToFeed: true, instagramIsAiGenerated: null),
      SocialPlatform.facebookReels => settings.copyWith(
          facebookPublishMode: FacebookPublishMode.publish,
          facebookIsAiGenerated: null),
      // Back to the caption's first hashtag.
      SocialPlatform.threads => settings.copyWith(threadsTopicTag: null),
      _ => settings,
    };

/// The channel row's one-line Threads summary: the topic the post gets
/// ([settings] already resolved for the caption), or that it has none.
String _threadsSettingsSummary(PlatformPublishSettings settings) =>
    threadsTopicOutcome(settings.threadsTopicTag ?? '');

/// The channel row's one-line summary of [platform]'s settings. It follows
/// what the channels step asks (owner decisions 2026-12-13 and 2026-12-16),
/// so a channel whose answers are all given, TikTok's agreements included,
/// reads as set; YouTube's title follows the caption at review.
String _channelRowSettingsSummary(
    SocialPlatform platform, PlatformPublishSettings settings) {
  switch (platform) {
    case SocialPlatform.tiktok:
      return settings.tiktokPublishMode == TikTokPublishMode.inboxDraft
          ? 'ร่างใน TikTok'
          : settings.channelStepMessage(platform) == null
              ? 'โพสต์ตรง · ${tikTokPrivacyLabel(settings.tiktokPrivacyLevel!)}'
              : 'ต้องตั้งค่าโพสต์ตรง';
    case SocialPlatform.youtubeShorts:
      // The automatic title follows the caption, checked at review. Every
      // post goes out public (owner decision 2026-12-15).
      return settings.channelStepMessage(platform) != null
          ? 'ต้องตั้งค่า'
          : 'สาธารณะ';
    case SocialPlatform.instagramReels:
      return settings.instagramShareToFeed ? 'แชร์ในฟีด' : 'ไม่แชร์ในฟีด';
    case SocialPlatform.facebookReels:
      // Every post is published on the Page (owner decision 2026-12-15).
      return 'เผยแพร่บนเพจ';
    case SocialPlatform.threads:
      return _threadsSettingsSummary(settings);
    case SocialPlatform.instagramPersonal:
    case SocialPlatform.facebookProfile:
    case SocialPlatform.facebookGroup:
      return _reminderChannelRowSummary;
    case SocialPlatform.shopeeVideo:
    case SocialPlatform.lazadaVideo:
      return 'ยังไม่รองรับ';
  }
}
