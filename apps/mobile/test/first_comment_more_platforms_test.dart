import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/posts/post_again_request.dart';
import 'package:postdee_mobile/features/uploader/first_comment_targets.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';

// Automatic first comment on TikTok, YouTube Shorts and Threads (round 3,
// 2026-12-17): the post's one first comment also goes to these channels
// when their connection says `firstCommentEnabled`, TikTok only as a Direct
// Post that allows comments and YouTube only when not made for kids.
// TikTok takes at most 150 characters and Threads 500, so the comment's
// limit is the smallest of the channels that take it.

const _newBrands = {
  SocialPlatform.tiktok,
  SocialPlatform.youtubeShorts,
  SocialPlatform.threads,
};

final _rev = 'a' * 64;

/// Settings every automatic channel can be sent with: TikTok posts
/// directly and allows comments, YouTube is not made for kids.
PlatformPublishSettings _ready({
  TikTokPublishMode mode = TikTokPublishMode.directPost,
  bool allowComment = true,
  bool madeForKids = false,
  String comment = '  Price 199  ',
  Set<SocialPlatform> recorded = const {},
}) =>
    PlatformPublishSettings(
      tiktokPublishMode: mode,
      tiktokPrivacyLevel: TikTokPrivacyLevel.publicToEveryone,
      tiktokCreatorInfoRevision: _rev,
      tiktokAllowComment: allowComment,
      tiktokMusicUsageConfirmed: true,
      tiktokVideoDurationSeconds: 30,
      youtubeTitle: 'Title',
      youtubeMadeForKids: madeForKids,
      youtubeContainsSyntheticMedia: false,
      facebookPublishMode: FacebookPublishMode.publish,
      threadsTopicTag: 'sale',
      firstComment: comment,
      firstCommentAutomaticPlatforms: recorded,
    );

SocialConnectionResult _connection(SocialPlatform platform,
        {bool firstCommentEnabled = true, bool connected = true}) =>
    SocialConnectionResult(
      platform: platform.apiValue,
      connected: connected,
      connectionId: platform.apiValue.toLowerCase(),
      firstCommentEnabled: firstCommentEnabled,
    );

Map<String, Object?> _settingsOf(Map<String, Object?> json, String key) =>
    json[key] as Map<String, Object?>;

void main() {
  test('TikTok, YouTube Shorts and Threads join the automatic platforms', () {
    expect(automaticFirstCommentBrands, {
      SocialPlatform.instagramReels,
      SocialPlatform.facebookReels,
      ..._newBrands,
    });
    expect(tikTokFirstCommentMaxLength, 150);
    expect(threadsFirstCommentMaxLength, 500);
    expect(firstCommentMaxLength, 2196);
  });

  group('settings that allow it', () {
    test('TikTok only as a Direct Post that allows comments', () {
      expect(firstCommentAllowedBySettings(SocialPlatform.tiktok, _ready()),
          isTrue);
      expect(
          firstCommentAllowedBySettings(
              SocialPlatform.tiktok, _ready(allowComment: false)),
          isFalse);
      expect(
          firstCommentAllowedBySettings(SocialPlatform.tiktok,
              _ready(mode: TikTokPublishMode.inboxDraft)),
          isFalse);
      // The defaults are an inbox draft with comments off.
      expect(
          firstCommentAllowedBySettings(
              SocialPlatform.tiktok, const PlatformPublishSettings()),
          isFalse);
      // Only a public post: TikTok adds it once the post is public, and the
      // API refuses it on any other audience.
      expect(
          firstCommentAllowedBySettings(SocialPlatform.tiktok,
              _ready().copyWith(tiktokPrivacyLevel: TikTokPrivacyLevel.selfOnly)),
          isFalse);
      expect(
          firstCommentAllowedBySettings(
              SocialPlatform.tiktok,
              _ready().copyWith(
                  tiktokPrivacyLevel: TikTokPrivacyLevel.publicToEveryone)),
          isTrue);
    });

    test('YouTube only when the clip is not made for kids', () {
      expect(
          firstCommentAllowedBySettings(SocialPlatform.youtubeShorts, _ready()),
          isTrue);
      expect(
          firstCommentAllowedBySettings(
              SocialPlatform.youtubeShorts, _ready(madeForKids: true)),
          isFalse);
      // Not answered yet: the comment is offered; the send needs an answer.
      expect(
          firstCommentAllowedBySettings(
              SocialPlatform.youtubeShorts, const PlatformPublishSettings()),
          isTrue);
    });

    test('Threads, Instagram and Facebook always; other kinds never', () {
      const settings = PlatformPublishSettings();
      for (final platform in [
        SocialPlatform.threads,
        SocialPlatform.instagramReels,
        SocialPlatform.facebookReels,
      ]) {
        expect(firstCommentAllowedBySettings(platform, settings), isTrue,
            reason: platform.apiValue);
      }
      for (final platform in [
        SocialPlatform.instagramPersonal,
        SocialPlatform.facebookProfile,
        SocialPlatform.facebookGroup,
        SocialPlatform.shopeeVideo,
        SocialPlatform.lazadaVideo,
      ]) {
        expect(firstCommentAllowedBySettings(platform, settings), isFalse,
            reason: platform.apiValue);
      }
    });
  });

  group('the channels that take it', () {
    SocialConnectionResult? lookup(SocialPlatform platform) =>
        _connection(platform);

    test('need their connection to say so and their settings to allow it', () {
      expect(
          automaticFirstCommentPlatforms(_newBrands, lookup,
              settings: _ready()),
          _newBrands);
      expect(
          automaticFirstCommentPlatforms(_newBrands, lookup,
              settings: _ready(allowComment: false, madeForKids: true)),
          {SocialPlatform.threads});
      expect(
          automaticFirstCommentPlatforms(
              _newBrands,
              (platform) => _connection(platform,
                  firstCommentEnabled: platform != SocialPlatform.threads),
              settings: _ready()),
          {SocialPlatform.tiktok, SocialPlatform.youtubeShorts});
      expect(
          automaticFirstCommentPlatforms(
              _newBrands, (platform) => _connection(platform, connected: false),
              settings: _ready()),
          isEmpty);
    });

    test('before the settings, only the connections count', () {
      expect(firstCommentEnabledConnections(_newBrands, lookup), _newBrands);
      expect(
          firstCommentEnabledConnections(
              {SocialPlatform.tiktok, SocialPlatform.facebookGroup}, lookup),
          {SocialPlatform.tiktok});
    });

    test('word the card like Instagram and Facebook', () {
      expect(
          FirstCommentTargets.of({SocialPlatform.threads},
              automatic: {SocialPlatform.threads}),
          FirstCommentTargets.automatic);
      expect(
          FirstCommentTargets.of(
              {SocialPlatform.tiktok, SocialPlatform.instagramPersonal},
              automatic: {SocialPlatform.tiktok}),
          FirstCommentTargets.both);
      expect(
          FirstCommentTargets.of({SocialPlatform.tiktok}, automatic: const {}),
          isNull);
    });
  });

  group('limit', () {
    test('the smallest limit of the channels that take it', () {
      expect(firstCommentMaxLengthFor(const {}), 2196);
      expect(
          firstCommentMaxLengthFor({
            SocialPlatform.instagramReels,
            SocialPlatform.facebookReels,
            SocialPlatform.youtubeShorts,
          }),
          2196);
      expect(firstCommentMaxLengthFor({SocialPlatform.threads}), 500);
      expect(
          firstCommentMaxLengthFor(
              {SocialPlatform.threads, SocialPlatform.instagramReels}),
          500);
      expect(
          firstCommentMaxLengthFor(
              {SocialPlatform.threads, SocialPlatform.tiktok}),
          150);
      expect(firstCommentLimitPlatform({SocialPlatform.youtubeShorts}), isNull);
      expect(
          firstCommentLimitPlatform(
              {SocialPlatform.threads, SocialPlatform.tiktok}),
          SocialPlatform.tiktok);
    });

    test('is counted after trimming, as the API counts it', () {
      final tikTok = {SocialPlatform.tiktok};
      expect(firstCommentTooLongFor('${'x' * 150}  \n', tikTok), isNull);
      expect(firstCommentTooLongFor('x' * 151, tikTok), SocialPlatform.tiktok);
      // Thai marks count as code units of their own.
      expect(firstCommentTooLongFor('กิ' * 76, tikTok), SocialPlatform.tiktok);
      final threads = {SocialPlatform.threads, SocialPlatform.facebookReels};
      expect(firstCommentTooLongFor('x' * 500, threads), isNull);
      expect(
          firstCommentTooLongFor('x' * 501, threads), SocialPlatform.threads);
      // TikTok's limit wins while both take it.
      expect(
          firstCommentTooLongFor(
              'x' * 300, {SocialPlatform.threads, SocialPlatform.tiktok}),
          SocialPlatform.tiktok);
      // Instagram, Facebook, YouTube and reminder channels keep 2,196, which
      // the field never lets the seller pass.
      expect(
          firstCommentTooLongFor('x' * 2196,
              {SocialPlatform.instagramReels, SocialPlatform.youtubeShorts}),
          isNull);
    });

    test('says which channel stops the send, in every language', () {
      expect(firstCommentTooLongMessage('x' * 151, {SocialPlatform.tiktok}),
          'คอมเมนต์แรกสำหรับ TikTok ยาวได้ไม่เกิน 150 ตัวอักษร');
      expect(firstCommentTooLongMessage('x' * 501, {SocialPlatform.threads}),
          'คอมเมนต์แรกสำหรับ Threads ยาวได้ไม่เกิน 500 ตัวอักษร');
      expect(firstCommentTooLongMessage('x' * 150, {SocialPlatform.tiktok}),
          isNull);
      expect(tikTokFirstCommentTooLongEnglishMessage,
          'A first comment for TikTok can be at most 150 characters.');
      expect(threadsFirstCommentTooLongEnglishMessage,
          'A first comment for Threads can be at most 500 characters.');
      for (final english in [
        tikTokFirstCommentTooLongEnglishMessage,
        threadsFirstCommentTooLongEnglishMessage,
        'On TikTok the comment appears once TikTok has finished checking the clip, which can take from minutes to hours.',
      ]) {
        for (final language in ['vi', 'tl', 'ja', 'es', 'pt']) {
          expect(translatePostDeeEnglish(language, english), isNot(english),
              reason: '$language: $english');
        }
      }
    });
  });

  group('API settings', () {
    test('a recorded channel whose settings allow it gets the comment', () {
      final json = _ready(recorded: _newBrands)
          .resolvedForCaption('caption')
          .toApiJson(selectedPlatforms: _newBrands);
      final tikTok = _settingsOf(json, 'TIKTOK');
      expect(tikTok['publishMode'], 'DIRECT_POST');
      expect(tikTok['disableComment'], isFalse);
      expect(tikTok['firstComment'], 'Price 199');
      expect(_settingsOf(json, 'YOUTUBE_SHORTS')['firstComment'], 'Price 199');
      expect(_settingsOf(json, 'THREADS'),
          {'topicTag': 'sale', 'firstComment': 'Price 199'});
    });

    test('never with a TikTok inbox draft, TikTok comments off or kids', () {
      for (final settings in [
        _ready(recorded: _newBrands, mode: TikTokPublishMode.inboxDraft),
        _ready(recorded: _newBrands, allowComment: false),
      ]) {
        for (final json in [
          settings.toApiJson(selectedPlatforms: {SocialPlatform.tiktok}),
          settings
              .toRecoveryApiJson(selectedPlatforms: {SocialPlatform.tiktok}),
        ]) {
          expect(_settingsOf(json, 'TIKTOK').keys,
              isNot(contains('firstComment')));
        }
      }
      final kids = _ready(recorded: _newBrands, madeForKids: true);
      for (final json in [
        kids.toApiJson(selectedPlatforms: {SocialPlatform.youtubeShorts}),
        kids.toRecoveryApiJson(
            selectedPlatforms: {SocialPlatform.youtubeShorts}),
      ]) {
        expect(_settingsOf(json, 'YOUTUBE_SHORTS').keys,
            isNot(contains('firstComment')));
      }
    });

    test('not recorded (an older server or draft): none of them gets it', () {
      final json = _ready().toApiJson(selectedPlatforms: _newBrands);
      for (final platform in _newBrands) {
        expect(_settingsOf(json, platform.apiValue).keys,
            isNot(contains('firstComment')),
            reason: platform.apiValue);
      }
    });

    test('submission recovery repeats exactly what the send carried', () {
      for (final recorded in [
        _newBrands,
        {SocialPlatform.tiktok},
        {SocialPlatform.youtubeShorts, SocialPlatform.threads},
        <SocialPlatform>{},
      ]) {
        for (final settings in [
          _ready(recorded: recorded),
          _ready(recorded: recorded, allowComment: false),
          _ready(recorded: recorded, madeForKids: true),
          _ready(recorded: recorded, mode: TikTokPublishMode.inboxDraft),
        ]) {
          for (final selected in [
            _newBrands,
            {SocialPlatform.tiktok},
            {SocialPlatform.threads},
          ]) {
            expect(
                settings.toRecoveryApiJson(
                    selectedPlatforms: selected, caption: 'c'),
                settings.toApiJson(selectedPlatforms: selected),
                reason: '$recorded $selected');
          }
        }
      }
    });
  });

  group('drafts', () {
    test('keep the record of TikTok, YouTube and Threads', () {
      final sent = _ready(recorded: {
        SocialPlatform.threads,
        SocialPlatform.instagramReels,
        SocialPlatform.tiktok,
      });
      final json = sent.toDraftJson();
      expect(json['firstCommentAutomaticPlatforms'],
          ['TIKTOK', 'INSTAGRAM_REELS', 'THREADS']);
      final read =
          PlatformPublishSettings.fromDraftJson(jsonDecode(jsonEncode(json)));
      expect(read.firstCommentAutomaticPlatforms, {
        SocialPlatform.threads,
        SocialPlatform.instagramReels,
        SocialPlatform.tiktok,
      });
      expect(read, sent);
      expect(read.toRecoveryApiJson(selectedPlatforms: _newBrands),
          sent.toApiJson(selectedPlatforms: _newBrands));
    });
  });

  group('post again', () {
    PostSummaryResult post(
            List<String> platforms, Map<String, Object?> settings) =>
        PostSummaryResult(
          id: 'previous-post',
          caption: 'Main caption',
          videoS3Key: 'previous-upload',
          platforms: platforms,
          status: 'FAILED',
          createdAt: DateTime(2026, 12, 17),
          platformSettings: settings,
        );

    test('reads the comment of an earlier TikTok, YouTube or Threads post', () {
      for (final platform in _newBrands) {
        final request = PostAgainRequest.fromPost(
            post([
              platform.apiValue
            ], {
              platform.apiValue: {'firstComment': 'ราคา 299 บาท'},
            }),
            {platform});
        expect(request.platformSettings.firstComment, 'ราคา 299 บาท',
            reason: platform.apiValue);
      }
    });

    test('a reminder, Instagram or Facebook comment comes first', () {
      final request = PostAgainRequest.fromPost(
          post([
            'TIKTOK',
            'FACEBOOK_REELS'
          ], {
            'TIKTOK': {'firstComment': 'tiktok'},
            'FACEBOOK_REELS': {'firstComment': 'facebook'},
          }),
          {SocialPlatform.tiktok, SocialPlatform.facebookReels});
      expect(request.platformSettings.firstComment, 'facebook');
    });

    test('a channel not posted again carries nothing', () {
      final request = PostAgainRequest.fromPost(
          post([
            'THREADS',
            'YOUTUBE_SHORTS'
          ], {
            'THREADS': {'firstComment': 'threads'},
          }),
          {SocialPlatform.youtubeShorts});
      expect(request.platformSettings.firstComment, isEmpty);
    });
  });
}
