import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/posts/post_again_request.dart';
import 'package:postdee_mobile/features/uploader/first_comment_targets.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';

// Automatic first comment on Instagram professional and Facebook Pages
// (round 2, 2026-12-17): the post's one first comment also goes to an
// automatic Instagram or Facebook channel whose connection says
// `firstCommentEnabled`; older servers never say so and never get it.

const _automaticBrands = {
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
};

const _others = {
  SocialPlatform.tiktok,
  SocialPlatform.youtubeShorts,
  SocialPlatform.threads,
};

const _reminders = {
  SocialPlatform.instagramPersonal,
  SocialPlatform.facebookProfile,
  SocialPlatform.facebookGroup,
};

/// Settings every automatic channel can be sent with.
const _ready = PlatformPublishSettings(
  youtubeTitle: 'Title',
  youtubeMadeForKids: false,
  youtubeContainsSyntheticMedia: false,
  facebookPublishMode: FacebookPublishMode.publish,
  firstComment: '  Price 199, LINE @shop  ',
  reminderNote: '\nUse the trending song\n',
);

SocialConnectionResult _connection(String platform,
        {bool firstCommentEnabled = false, bool connected = true}) =>
    SocialConnectionResult(
      platform: platform,
      connected: connected,
      connectionId: platform.toLowerCase(),
      firstCommentEnabled: firstCommentEnabled,
    );

Map<String, Object?> _settingsOf(Map<String, Object?> json, String key) =>
    json[key] as Map<String, Object?>;

void main() {
  test('the first comment limit is 2,196 code units; the note stays 1,000', () {
    expect(firstCommentMaxLength, 2196);
    expect(reminderNoteMaxLength, 1000);
  });

  group('API settings', () {
    PlatformPublishSettings recorded(Set<SocialPlatform> platforms) =>
        _ready.copyWith(firstCommentAutomaticPlatforms: platforms);

    test('a chosen Instagram or Facebook channel the send recorded gets it',
        () {
      final json = recorded(_automaticBrands)
          .toApiJson(selectedPlatforms: {..._automaticBrands, ..._others});
      expect(_settingsOf(json, 'INSTAGRAM_REELS'), {
        'shareToFeed': true,
        'firstComment': 'Price 199, LINE @shop',
      });
      expect(_settingsOf(json, 'FACEBOOK_REELS'), {
        'publishMode': 'PUBLISH',
        'firstComment': 'Price 199, LINE @shop',
      });
      for (final platform in _others) {
        expect(_settingsOf(json, platform.apiValue).keys,
            isNot(contains('firstComment')),
            reason: platform.apiValue);
      }
      // The note to self stays with reminder channels.
      for (final platform in _automaticBrands) {
        expect(
            _settingsOf(json, platform.apiValue).keys, isNot(contains('note')),
            reason: platform.apiValue);
      }
    });

    test(
        'nothing recorded (an older server or draft): no automatic channel '
        'gets it', () {
      for (final json in [
        _ready.toApiJson(selectedPlatforms: {..._automaticBrands, ..._others}),
        _ready.toRecoveryApiJson(
            selectedPlatforms: {..._automaticBrands, ..._others}, caption: 'c'),
      ]) {
        for (final platform in {..._automaticBrands, ..._others}) {
          expect(_settingsOf(json, platform.apiValue).keys,
              isNot(contains('firstComment')),
              reason: platform.apiValue);
        }
      }
    });

    test('only the recorded channels get it, and only when chosen', () {
      final json = recorded({SocialPlatform.instagramReels})
          .toApiJson(selectedPlatforms: {SocialPlatform.facebookReels});
      expect(json.keys, ['FACEBOOK_REELS']);
      expect(_settingsOf(json, 'FACEBOOK_REELS').keys,
          isNot(contains('firstComment')));
    });

    test(
        'since round 3 YouTube and Threads get it when recorded; a TikTok '
        'inbox draft never does', () {
      final json = recorded({..._others, ..._automaticBrands})
          .toApiJson(selectedPlatforms: _others);
      expect(_settingsOf(json, 'YOUTUBE_SHORTS')['firstComment'],
          'Price 199, LINE @shop');
      expect(_settingsOf(json, 'THREADS')['firstComment'],
          'Price 199, LINE @shop');
      expect(_settingsOf(json, 'TIKTOK').keys, isNot(contains('firstComment')));
    });

    test('a blank comment is left out, so the earlier shape stays', () {
      for (final blank in ['', '  ', '\n\t ']) {
        final json = recorded(_automaticBrands)
            .copyWith(firstComment: blank)
            .toApiJson(selectedPlatforms: _automaticBrands);
        expect(_settingsOf(json, 'INSTAGRAM_REELS'), {'shareToFeed': true});
        expect(_settingsOf(json, 'FACEBOOK_REELS'), {'publishMode': 'PUBLISH'});
      }
    });

    test('reminder channels keep both texts beside automatic ones', () {
      final json = recorded({SocialPlatform.instagramReels}).toApiJson(
          selectedPlatforms: {..._reminders, SocialPlatform.instagramReels});
      for (final platform in _reminders) {
        expect(
            json[platform.apiValue],
            {
              'firstComment': 'Price 199, LINE @shop',
              'note': 'Use the trending song',
            },
            reason: platform.apiValue);
      }
      expect(_settingsOf(json, 'INSTAGRAM_REELS')['firstComment'],
          'Price 199, LINE @shop');
    });

    test('submission recovery repeats exactly what the send carried', () {
      for (final record in [
        _automaticBrands,
        {SocialPlatform.instagramReels},
        {SocialPlatform.facebookReels},
        <SocialPlatform>{},
      ]) {
        for (final selected in [
          _automaticBrands,
          {SocialPlatform.instagramReels},
          {SocialPlatform.facebookReels},
        ]) {
          expect(
              recorded(record)
                  .toRecoveryApiJson(selectedPlatforms: selected, caption: 'c'),
              recorded(record).toApiJson(selectedPlatforms: selected),
              reason: '$record $selected');
        }
      }
    });
  });

  group('drafts', () {
    test('keep the round 1 key, so drafts saved since then still load', () {
      final json = _ready.toDraftJson();
      expect(json['reminderFirstComment'], '  Price 199, LINE @shop  ');
      expect(json.containsKey('firstComment'), isFalse);
      final read =
          PlatformPublishSettings.fromDraftJson(jsonDecode(jsonEncode(json)));
      expect(read.firstComment, '  Price 199, LINE @shop  ');
      expect(read, _ready);

      final saved = PlatformPublishSettings.fromDraftJson({
        ...const PlatformPublishSettings().toDraftJson(),
        'reminderFirstComment': 'Saved in round 1',
      });
      expect(saved.firstComment, 'Saved in round 1');
    });

    test('keep the channels a send recorded, under a key of their own', () {
      final sent =
          _ready.copyWith(firstCommentAutomaticPlatforms: _automaticBrands);
      final json = sent.toDraftJson();
      expect(json['firstCommentAutomaticPlatforms'],
          ['INSTAGRAM_REELS', 'FACEBOOK_REELS']);
      final read =
          PlatformPublishSettings.fromDraftJson(jsonDecode(jsonEncode(json)));
      expect(read.firstCommentAutomaticPlatforms, _automaticBrands);
      expect(read, sent);
      expect(read.hashCode, sent.hashCode);
      expect(read.toRecoveryApiJson(selectedPlatforms: _automaticBrands),
          sent.toApiJson(selectedPlatforms: _automaticBrands));
      // Copies keep the record; it is part of what makes settings equal.
      expect(
          sent.copyWith(youtubeTitle: 'Other').firstCommentAutomaticPlatforms,
          _automaticBrands);
      expect(sent.resolvedForCaption('c').firstCommentAutomaticPlatforms,
          _automaticBrands);
      expect(
          sent
              .withPublicPosting(tikTokDirectPost: true)
              .firstCommentAutomaticPlatforms,
          _automaticBrands);
      expect(sent, isNot(_ready));
    });

    test('a draft from before the record recovers without the comment', () {
      final json = _ready.toDraftJson();
      expect(json.containsKey('firstCommentAutomaticPlatforms'), isFalse);
      final read = PlatformPublishSettings.fromDraftJson(json, strict: true);
      expect(read.firstCommentAutomaticPlatforms, isEmpty);
      final recovery = read.toRecoveryApiJson(
          selectedPlatforms: _automaticBrands, caption: 'c');
      for (final platform in _automaticBrands) {
        expect(_settingsOf(recovery, platform.apiValue).keys,
            isNot(contains('firstComment')),
            reason: platform.apiValue);
      }
    });

    test('a damaged record loses only the record, never the draft', () {
      for (final damaged in [
        42,
        'INSTAGRAM_REELS',
        {'INSTAGRAM_REELS': true},
        ['INSTAGRAM_PERSONAL', 'SHOPEE_VIDEO', 7, null],
      ]) {
        final read = PlatformPublishSettings.fromDraftJson({
          ..._ready.toDraftJson(),
          'firstCommentAutomaticPlatforms': damaged,
        });
        expect(read.firstCommentAutomaticPlatforms, isEmpty,
            reason: '$damaged');
        expect(read.firstComment, _ready.firstComment);
      }
      // Known channels in a list with unknown ones are kept.
      final mixed = PlatformPublishSettings.fromDraftJson({
        ..._ready.toDraftJson(),
        'firstCommentAutomaticPlatforms': ['SHOPEE_VIDEO', 'FACEBOOK_REELS'],
      });
      expect(
          mixed.firstCommentAutomaticPlatforms, {SocialPlatform.facebookReels});
    });

    test('the record is not a change the seller made', () {
      expect(
          jsonEncode(_ready
              .copyWith(firstCommentAutomaticPlatforms: _automaticBrands)
              .toChangeCheckJson()),
          jsonEncode(_ready.toChangeCheckJson()));
    });
  });

  group('connections', () {
    test('firstCommentEnabled is read only as an explicit true', () {
      Map<String, Object?> entry(Object? value, {bool include = true}) => {
            'platform': 'INSTAGRAM_REELS',
            'connected': true,
            if (include) 'firstCommentEnabled': value,
          };
      expect(SocialConnectionResult.fromJson(entry(true)).firstCommentEnabled,
          isTrue);
      expect(
          SocialConnectionResult.fromJson(entry(null, include: false))
              .firstCommentEnabled,
          isFalse);
      for (final value in [false, 'true', 1, null]) {
        expect(
            SocialConnectionResult.fromJson(entry(value)).firstCommentEnabled,
            isFalse,
            reason: '$value');
      }
      expect(
          const SocialConnectionResult(
                  platform: 'FACEBOOK_REELS', connected: true)
              .firstCommentEnabled,
          isFalse);
    });

    test(
        'the automatic set holds chosen Instagram and Facebook channels '
        'whose connection says so', () {
      final connections = {
        SocialPlatform.instagramReels:
            _connection('INSTAGRAM_REELS', firstCommentEnabled: true),
        SocialPlatform.facebookReels: _connection('FACEBOOK_REELS'),
        SocialPlatform.tiktok: _connection('TIKTOK', firstCommentEnabled: true),
      };
      SocialConnectionResult? lookup(SocialPlatform platform) =>
          connections[platform];
      const settings = PlatformPublishSettings();
      expect(
          automaticFirstCommentPlatforms({
            SocialPlatform.instagramReels,
            SocialPlatform.facebookReels,
            SocialPlatform.tiktok,
          }, lookup, settings: settings),
          {SocialPlatform.instagramReels});
      // A TikTok inbox draft (the default) never takes it (round 3).
      expect(
          automaticFirstCommentPlatforms({SocialPlatform.tiktok}, lookup,
              settings: settings),
          isEmpty);
      // A disconnected entry never counts.
      expect(
          automaticFirstCommentPlatforms(
              {SocialPlatform.instagramReels},
              (_) => _connection('INSTAGRAM_REELS',
                  firstCommentEnabled: true, connected: false),
              settings: settings),
          isEmpty);
      expect(
          automaticFirstCommentPlatforms(_automaticBrands, (_) => null,
              settings: settings),
          isEmpty);
    });
  });

  group('which channels take the comment', () {
    test('reminder only, automatic only, both, or none', () {
      expect(
          FirstCommentTargets.of({SocialPlatform.instagramPersonal},
              automatic: const {}),
          FirstCommentTargets.reminder);
      expect(
          FirstCommentTargets.of(
              {SocialPlatform.instagramReels, SocialPlatform.tiktok},
              automatic: {SocialPlatform.instagramReels}),
          FirstCommentTargets.automatic);
      expect(
          FirstCommentTargets.of({
            SocialPlatform.facebookGroup,
            SocialPlatform.facebookReels,
          }, automatic: {
            SocialPlatform.facebookReels
          }),
          FirstCommentTargets.both);
      expect(
          FirstCommentTargets.of(
              {SocialPlatform.instagramReels, SocialPlatform.tiktok},
              automatic: const {}),
          isNull);
      // A channel in the set that is not chosen does not count.
      expect(
          FirstCommentTargets.of({SocialPlatform.tiktok},
              automatic: {SocialPlatform.instagramReels}),
          isNull);
      expect(FirstCommentTargets.reminder.takesNote, isTrue);
      expect(FirstCommentTargets.both.takesNote, isTrue);
      expect(FirstCommentTargets.automatic.takesNote, isFalse);
    });
  });

  group('error FIRST_COMMENT_NOT_AVAILABLE', () {
    const error = ApiException(
        'Automatic first comments are not available for this account yet. '
        'Remove the first comment and try again.',
        statusCode: 409,
        code: firstCommentNotAvailableCode);

    test('has the app\'s own words in Thai and English', () {
      expect(firstCommentNotAvailableCode, 'FIRST_COMMENT_NOT_AVAILABLE');
      expect(apiErrorMessage(error, languageCode: 'th'),
          'คอมเมนต์แรกอัตโนมัติยังใช้กับบัญชีนี้ไม่ได้ ลบคอมเมนต์แรกแล้วลองอีกครั้ง');
      expect(apiErrorMessage(error, languageCode: 'en'),
          'Automatic first comments are not available for this account yet. Remove the first comment and try again.');
    });

    test('is translated for the other interface languages', () {
      expect(apiErrorMessage(error, languageCode: 'vi'),
          'Tài khoản này chưa dùng được bình luận đầu tiên tự động. Hãy xóa bình luận đầu tiên rồi thử lại.');
      expect(apiErrorMessage(error, languageCode: 'ja'),
          'このアカウントでは、最初のコメントの自動投稿はまだ使えません。最初のコメントを削除してもう一度お試しください。');
    });

    test('a saved Thai status reads in English and back', () {
      const thai =
          'คอมเมนต์แรกอัตโนมัติยังใช้กับบัญชีนี้ไม่ได้ ลบคอมเมนต์แรกแล้วลองอีกครั้ง';
      const english =
          'Automatic first comments are not available for this account yet. Remove the first comment and try again.';
      expect(localizeApiErrorMessage(thai, 'en'), english);
      expect(localizeApiErrorMessage(english, 'th'), thai);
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

    test('reads the comment of an earlier Instagram or Facebook post', () {
      for (final (code, platform) in [
        ('INSTAGRAM_REELS', SocialPlatform.instagramReels),
        ('FACEBOOK_REELS', SocialPlatform.facebookReels),
      ]) {
        final request = PostAgainRequest.fromPost(
            post([
              code
            ], {
              code: {'firstComment': 'ราคา 299 บาท'},
            }),
            {platform});
        expect(request.platformSettings.firstComment, 'ราคา 299 บาท',
            reason: code);
        expect(request.platformSettings.reminderNote, isEmpty, reason: code);
      }
    });

    test('a reminder channel\'s comment comes first', () {
      final request = PostAgainRequest.fromPost(
          post([
            'INSTAGRAM_REELS',
            'FACEBOOK_GROUP'
          ], {
            'INSTAGRAM_REELS': {'firstComment': 'automatic'},
            'FACEBOOK_GROUP': {'firstComment': 'reminder', 'note': 'n'},
          }),
          {SocialPlatform.instagramReels, SocialPlatform.facebookGroup});
      expect(request.platformSettings.firstComment, 'reminder');
      expect(request.platformSettings.reminderNote, 'n');
    });

    test('a channel not posted again carries nothing', () {
      final request = PostAgainRequest.fromPost(
          post([
            'INSTAGRAM_REELS',
            'TIKTOK'
          ], {
            'INSTAGRAM_REELS': {'firstComment': 'automatic'},
          }),
          {SocialPlatform.tiktok});
      expect(request.platformSettings.firstComment, isEmpty);
    });
  });
}
