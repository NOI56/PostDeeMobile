import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/posts/post_again_request.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';

PostSummaryResult _post(Map<String, Object?> settings, {int? accountSet}) =>
    PostSummaryResult(
      id: 'previous-post',
      caption: 'Main caption',
      videoS3Key: 'previous-upload',
      platforms: const ['TIKTOK', 'YOUTUBE_SHORTS', 'FACEBOOK_REELS'],
      status: 'PARTIAL_PUBLISHED',
      createdAt: DateTime(2026, 11, 1),
      platformSettings: settings,
      accountSet: accountSet,
    );

void main() {
  test('carries the reminder first comment and note, not to automatic channels',
      () {
    final post = PostSummaryResult(
      id: 'reminder-post',
      caption: 'Main caption',
      videoS3Key: 'previous-upload',
      platforms: const ['INSTAGRAM_PERSONAL', 'FACEBOOK_GROUP'],
      status: 'FAILED',
      createdAt: DateTime(2026, 12, 17),
      platformSettings: const {
        'INSTAGRAM_PERSONAL': {'firstComment': 'ราคา 299 บาท', 'note': 'ใช้เพลงฮิต'},
        'FACEBOOK_GROUP': {'firstComment': 'ราคา 299 บาท', 'note': 'ใช้เพลงฮิต'},
      },
    );
    final request = PostAgainRequest.fromPost(
        post, {SocialPlatform.instagramPersonal, SocialPlatform.facebookGroup});
    expect(request.platformSettings.reminderFirstComment, 'ราคา 299 บาท');
    expect(request.platformSettings.reminderNote, 'ใช้เพลงฮิต');

    // Only automatic channels again: nothing to carry.
    final automatic =
        PostAgainRequest.fromPost(_post(const {}), {SocialPlatform.tiktok});
    expect(automatic.platformSettings.reminderFirstComment, isEmpty);
    expect(automatic.platformSettings.reminderNote, isEmpty);
  });

  test('carries the account set the earlier post went to', () {
    expect(
        PostAgainRequest.fromPost(
                _post(const {}, accountSet: 2), {SocialPlatform.tiktok})
            .accountSet,
        2);
    // Older APIs say nothing: the composer keeps its usual choice.
    expect(
        PostAgainRequest.fromPost(_post(const {}), {SocialPlatform.tiktok})
            .accountSet,
        isNull);
  });

  test('only failed destinations carry captions, including explicit blanks',
      () {
    final request = PostAgainRequest.fromPost(
        _post({
          'TIKTOK': {'caption': 'TikTok caption'},
          'YOUTUBE_SHORTS': {'caption': ''},
          'FACEBOOK_REELS': {'caption': 'Already delivered'},
        }),
        {SocialPlatform.tiktok, SocialPlatform.youtubeShorts});

    expect(request.caption, 'Main caption');
    expect(request.platformApiValues, {'TIKTOK', 'YOUTUBE_SHORTS'});
    expect(request.platformSettings.usePlatformCaptions, isTrue);
    expect(request.platformSettings.platformCaptions, {
      SocialPlatform.tiktok: 'TikTok caption',
      SocialPlatform.youtubeShorts: '',
    });
    expect(() => request.platformApiValues.add('FACEBOOK_REELS'),
        throwsUnsupportedError);
  });

  test('preserves choices but requires new TikTok and YouTube confirmations',
      () {
    final request = PostAgainRequest.fromPost(
        _post({
          'TIKTOK': {
            'publishMode': 'DIRECT_POST',
            'privacyLevel': 'SELF_ONLY',
            'creatorInfoRevision': 'previous-revision',
            'disableComment': false,
            'brandContentToggle': true,
            'isAigc': true,
            'videoDurationSeconds': 12,
            'musicUsageConfirmed': true,
            'brandedContentPolicyConfirmed': true,
          },
          'YOUTUBE_SHORTS': {
            'title': 'Original title',
            'visibility': 'unlisted',
            'madeForKids': false,
            'containsSyntheticMedia': true,
            'communityGuidelinesCertified': true,
          },
        }),
        {SocialPlatform.tiktok, SocialPlatform.youtubeShorts});

    final settings = request.platformSettings;
    expect(settings.tiktokPublishMode, TikTokPublishMode.directPost);
    expect(settings.tiktokPrivacyLevel, TikTokPrivacyLevel.selfOnly);
    expect(settings.tiktokAllowComment, isTrue);
    expect(settings.tiktokBrandContentToggle, isTrue);
    expect(settings.tiktokIsAigc, isTrue);
    expect(settings.tiktokCreatorInfoRevision, isNull);
    expect(settings.tiktokVideoDurationSeconds, isNull);
    expect(settings.tiktokMusicUsageConfirmed, isFalse);
    expect(settings.tiktokBrandedContentPolicyConfirmed, isFalse);
    expect(settings.youtubeTitle, 'Original title');
    expect(settings.youtubeVisibility, YouTubeVisibility.unlisted);
    expect(settings.youtubeMadeForKids, isFalse);
    expect(settings.youtubeContainsSyntheticMedia, isTrue);
    // An older post's certification flag is ignored; PostDee no longer asks
    // for one, so the carried answers are enough for YouTube.
    expect(settings.canSubmit(SocialPlatform.youtubeShorts), isTrue);
    expect(
        settings.toApiJson(selectedPlatforms: {SocialPlatform.youtubeShorts})[
            'YOUTUBE_SHORTS'],
        isNot(contains('communityGuidelinesCertified')));
  });

  test('preserves Facebook Reel draft choice and optional declarations', () {
    final settings = PostAgainRequest.fromPost(
            _post({
              'FACEBOOK_REELS': {
                'publishMode': 'PAGE_DRAFT',
                'isAiGenerated': false
              },
              'INSTAGRAM_REELS': {'shareToFeed': false, 'isAiGenerated': true},
            }),
            {SocialPlatform.facebookReels, SocialPlatform.instagramReels})
        .platformSettings;
    expect(settings.facebookPublishMode, FacebookPublishMode.pageDraft);
    expect(settings.facebookIsAiGenerated, isFalse);
    expect(settings.instagramShareToFeed, isFalse);
    expect(settings.instagramIsAiGenerated, isTrue);
  });

  test('missing historical choices remain unanswered and use safe defaults',
      () {
    final settings = PostAgainRequest.fromPost(_post({}), {
      SocialPlatform.youtubeShorts,
      SocialPlatform.facebookReels
    }).platformSettings;
    expect(settings.usePlatformCaptions, isFalse);
    expect(settings.youtubeVisibility, YouTubeVisibility.private);
    expect(settings.youtubeMadeForKids, isNull);
    expect(settings.youtubeContainsSyntheticMedia, isNull);
    expect(settings.canSubmit(SocialPlatform.youtubeShorts), isFalse);
    expect(settings.facebookPublishMode, isNull);
  });
}
