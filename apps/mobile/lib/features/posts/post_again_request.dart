import '../../core/auth/auth_session.dart';
import '../../core/network/postdee_api_client.dart';
import '../platforms/social_platform.dart';
import '../uploader/platform_publish_settings.dart';
import '../uploader/threads_topic.dart';

typedef PostAgainHandler = Future<void> Function(PostAgainRequest request);

/// Content for a new post, never the old post's upload or submission identity.
/// The video must be chosen again and every destination is rechecked by the
/// composer. Prior one-post declarations and TikTok capability revisions expire.
class PostAgainRequest {
  PostAgainRequest({
    required this.caption,
    required Set<String> platformApiValues,
    this.platformSettings = const PlatformPublishSettings(),
  }) : platformApiValues = Set.unmodifiable(platformApiValues),
       session = PostDeeAuthSessionStore.instance.captureSession();

  final String caption;
  final Set<String> platformApiValues;
  final PlatformPublishSettings platformSettings;
  final AuthSessionBinding session;

  factory PostAgainRequest.fromPost(
      PostSummaryResult post, Iterable<SocialPlatform> destinations) {
    final platforms = destinations.toSet();
    Map settings(SocialPlatform platform) {
      if (!platforms.contains(platform)) return const {};
      final value = post.platformSettings[platform.apiValue];
      return value is Map ? value : const {};
    }

    final tiktok = settings(SocialPlatform.tiktok);
    final youtube = settings(SocialPlatform.youtubeShorts);
    final instagram = settings(SocialPlatform.instagramReels);
    final facebook = settings(SocialPlatform.facebookReels);
    final threads = settings(SocialPlatform.threads);
    final captions = <SocialPlatform, String>{
      for (final platform in platforms)
        if (settings(platform)['caption'] is String)
          platform: settings(platform)['caption'] as String,
    };
    return PostAgainRequest(
      caption: post.caption,
      platformApiValues: {for (final platform in platforms) platform.apiValue},
      platformSettings: PlatformPublishSettings(
        usePlatformCaptions: captions.isNotEmpty,
        platformCaptions: Map.unmodifiable(captions),
        tiktokPublishMode: tiktok['publishMode'] == 'DIRECT_POST'
            ? TikTokPublishMode.directPost
            : TikTokPublishMode.inboxDraft,
        tiktokPrivacyLevel: TikTokPrivacyLevel.values
            .where((value) => value.apiValue == tiktok['privacyLevel'])
            .firstOrNull,
        tiktokAllowComment: tiktok['disableComment'] == false,
        tiktokAllowDuet: tiktok['disableDuet'] == false,
        tiktokAllowStitch: tiktok['disableStitch'] == false,
        tiktokBrandContentToggle: tiktok['brandContentToggle'] == true,
        tiktokBrandOrganicToggle: tiktok['brandOrganicToggle'] == true,
        tiktokIsAigc: tiktok['isAigc'] == true,
        youtubeTitle:
            youtube['title'] is String ? youtube['title'] as String : '',
        youtubeVisibility: YouTubeVisibility.values
                .where((value) => value.name == youtube['visibility'])
                .firstOrNull ??
            YouTubeVisibility.private,
        youtubeMadeForKids: youtube['madeForKids'] is bool
            ? youtube['madeForKids'] as bool
            : null,
        youtubeContainsSyntheticMedia: youtube['containsSyntheticMedia'] is bool
            ? youtube['containsSyntheticMedia'] as bool
            : null,
        instagramShareToFeed: instagram['shareToFeed'] != false,
        instagramIsAiGenerated: instagram['isAiGenerated'] is bool
            ? instagram['isAiGenerated'] as bool
            : null,
        facebookPublishMode: switch (facebook['publishMode']) {
          'PUBLISH' => FacebookPublishMode.publish,
          'PAGE_DRAFT' => FacebookPublishMode.pageDraft,
          _ => null,
        },
        facebookIsAiGenerated: facebook['isAiGenerated'] is bool
            ? facebook['isAiGenerated'] as bool
            : null,
        // The earlier post's topic; without one the new post follows its
        // caption's first hashtag again.
        threadsTopicTag: threads['topicTag'] is String
            ? cleanThreadsTopic(threads['topicTag'] as String)
            : null,
      ),
    );
  }
}
