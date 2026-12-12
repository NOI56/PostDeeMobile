part of 'uploader_screen.dart';

// Per-channel settings helpers of the create-post screen, kept out of
// uploader_screen.dart so that file does not grow (Threads, 2026-12-01).

/// What a channel's settings remember on this device. TikTok's rules leave
/// everything but the sending method to each clip; the other channels also
/// remember their AI answer, which the member checks for each clip
/// (owner decisions 2026-11-15).
String _platformMemoryMessage(SocialPlatform platform) => switch (platform) {
      SocialPlatform.tiktok =>
        'จำได้เฉพาะวิธีส่ง ส่วนใครดูได้ การโต้ตอบ และการยืนยัน '
            'ต้องเลือกทุกคลิปตามกฎของ TikTok',
      SocialPlatform.youtubeShorts =>
        'บันทึกแล้วเครื่องนี้จะจำใครดูได้ คำตอบเรื่องเนื้อหาสำหรับเด็ก '
            'และคำตอบเรื่อง AI ของช่องนี้ แต่ต้องเช็กคำตอบเรื่อง AI ทุกคลิป',
      SocialPlatform.instagramReels =>
        'บันทึกแล้วเครื่องนี้จะจำการแชร์ไปยังฟีดและคำตอบเรื่อง AI '
            'ของบัญชีนี้ แต่ต้องเช็กคำตอบเรื่อง AI ทุกคลิป',
      SocialPlatform.facebookReels =>
        'บันทึกแล้วเครื่องนี้จะจำวิธีเผยแพร่และคำตอบเรื่อง AI '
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
          youtubeVisibility: YouTubeVisibility.private,
          youtubeMadeForKids: null,
          youtubeContainsSyntheticMedia: null),
      SocialPlatform.instagramReels => settings.copyWith(
          instagramShareToFeed: true, instagramIsAiGenerated: null),
      SocialPlatform.facebookReels => settings.copyWith(
          facebookPublishMode: null, facebookIsAiGenerated: null),
      // Back to the caption's first hashtag.
      SocialPlatform.threads => settings.copyWith(threadsTopicTag: null),
      _ => settings,
    };

/// The channel row's one-line Threads summary: the topic the post gets
/// ([settings] already resolved for the caption), or that it has none.
String _threadsSettingsSummary(PlatformPublishSettings settings) =>
    threadsTopicOutcome(settings.threadsTopicTag ?? '');

/// The channel row's one-line summary of [platform]'s settings. It follows
/// what the channels step asks (owner decision 2026-12-13), so a channel
/// whose step answers are given reads as set even before review asks
/// TikTok's agreements or YouTube's title from the caption.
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
      // The automatic title follows the caption, checked at review.
      if (settings.channelStepMessage(platform) != null) return 'ต้องตั้งค่า';
      return switch (settings.youtubeVisibility) {
        YouTubeVisibility.private => 'ส่วนตัว',
        YouTubeVisibility.unlisted => 'ไม่เป็นสาธารณะ',
        YouTubeVisibility.public => 'สาธารณะ',
      };
    case SocialPlatform.instagramReels:
      return settings.instagramShareToFeed ? 'แชร์ในฟีด' : 'ไม่แชร์ในฟีด';
    case SocialPlatform.facebookReels:
      return switch (settings.facebookPublishMode) {
        FacebookPublishMode.publish => 'เผยแพร่บนเพจ',
        FacebookPublishMode.pageDraft => 'ร่างบนเพจ',
        null => 'ต้องตั้งค่า',
      };
    case SocialPlatform.threads:
      return _threadsSettingsSummary(settings);
    case SocialPlatform.shopeeVideo:
    case SocialPlatform.lazadaVideo:
      return 'ยังไม่รองรับ';
  }
}
