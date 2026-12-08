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
