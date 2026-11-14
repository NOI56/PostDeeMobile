import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/channel_presets.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';

SocialConnectionAccount _account(String id, {bool locked = false}) =>
    SocialConnectionAccount(connectionId: id, locked: locked);

ChannelPresetChannel _channel(String platform, Map<String, Object?> settings,
        {String? connectionId}) =>
    ChannelPresetChannel(
        platform: platform, connectionId: connectionId, settings: settings);

void main() {
  group('saving the post as a preset', () {
    test('stores only reusable values, never per-clip choices', () {
      const settings = PlatformPublishSettings(
        tiktokPublishMode: TikTokPublishMode.directPost,
        tiktokPrivacyLevel: TikTokPrivacyLevel.publicToEveryone,
        tiktokAllowComment: true,
        tiktokMusicUsageConfirmed: true,
        youtubeTitle: 'My title',
        youtubeVisibility: YouTubeVisibility.public,
        youtubeMadeForKids: false,
        youtubeContainsSyntheticMedia: true,
        youtubeCommunityGuidelinesCertified: true,
        instagramShareToFeed: false,
        instagramIsAiGenerated: true,
        facebookPublishMode: FacebookPublishMode.publish,
        facebookIsAiGenerated: true,
      );
      final channels = channelPresetChannelsFor(
        platforms: {
          SocialPlatform.facebookReels,
          SocialPlatform.tiktok,
          SocialPlatform.youtubeShorts,
          SocialPlatform.instagramReels,
        },
        connectionIdFor: (platform) => 'id-${platform.apiValue}',
        settings: settings,
      );

      expect([for (final channel in channels) channel.toJson()], [
        {
          'platform': 'TIKTOK',
          'connectionId': 'id-TIKTOK',
          'settings': {'mode': 'directPost'},
        },
        {
          'platform': 'YOUTUBE_SHORTS',
          'connectionId': 'id-YOUTUBE_SHORTS',
          'settings': {'visibility': 'public', 'madeForKids': false},
        },
        {
          'platform': 'INSTAGRAM_REELS',
          'connectionId': 'id-INSTAGRAM_REELS',
          'settings': {'shareToFeed': false},
        },
        {
          'platform': 'FACEBOOK_REELS',
          'connectionId': 'id-FACEBOOK_REELS',
          'settings': {'mode': 'publish'},
        },
      ]);
    });

    test('leaves out channels a preset cannot hold', () {
      final channels = channelPresetChannelsFor(
        platforms: {SocialPlatform.shopeeVideo, SocialPlatform.instagramReels},
        connectionIdFor: (_) => null,
        settings: const PlatformPublishSettings(),
      );
      expect(channels.map((channel) => channel.platform), ['INSTAGRAM_REELS']);
      expect(channels.single.connectionId, isNull);
    });
  });

  group('applying a preset', () {
    final preset = ChannelPresetResult(id: 'p1', name: 'Shop', channels: [
      _channel('FACEBOOK_REELS', {'mode': 'pageDraft'}, connectionId: 'fb-old'),
      _channel('TIKTOK', {'mode': 'inboxDraft'}, connectionId: 'tt1'),
      _channel('INSTAGRAM_REELS', {'shareToFeed': false}, connectionId: 'ig2'),
      _channel('YOUTUBE_SHORTS', {'visibility': 'public', 'madeForKids': null},
          connectionId: 'yt1'),
      _channel('SHOPEE_VIDEO', const {}),
    ]);

    ChannelPresetPlan plan({
      Set<SocialPlatform>? connected,
      bool Function(SocialPlatform, Object?)? tooLong,
    }) =>
        planChannelPreset(
          preset,
          connected: connected ??
              {
                SocialPlatform.tiktok,
                SocialPlatform.youtubeShorts,
                SocialPlatform.instagramReels,
                SocialPlatform.facebookReels,
              },
          usableAccounts: (platform) => switch (platform) {
            SocialPlatform.tiktok => [_account('tt1')],
            SocialPlatform.youtubeShorts => [_account('yt1')],
            SocialPlatform.instagramReels => [_account('ig1'), _account('ig2')],
            SocialPlatform.facebookReels => [_account('fb1')],
            _ => const [],
          },
          videoTooLong: (platform, values) =>
              tooLong?.call(platform, values) ?? false,
        );

    test('chooses each usable channel with its account and values', () {
      final result = plan();
      expect(result.platforms, [
        SocialPlatform.tiktok,
        SocialPlatform.youtubeShorts,
        SocialPlatform.instagramReels,
      ]);
      expect(result.accounts, {
        SocialPlatform.tiktok: 'tt1',
        SocialPlatform.youtubeShorts: 'yt1',
        SocialPlatform.instagramReels: 'ig2',
      });
      final settings = result.values.entries.fold(
          const PlatformPublishSettings(),
          (current, entry) => entry.value!.applyTo(current));
      expect(settings.instagramShareToFeed, isFalse);
      expect(settings.youtubeVisibility, YouTubeVisibility.public);
      expect(settings.tiktokPublishMode, TikTokPublishMode.inboxDraft);
      // The saved Page is gone; posting to another Page would surprise.
      expect(result.skipped,
          {SocialPlatform.facebookReels: ChannelPresetSkipReason.accountUnavailable});
    });

    test('names unconnected and too-long channels', () {
      final result = plan(
        connected: {SocialPlatform.youtubeShorts, SocialPlatform.instagramReels},
        tooLong: (platform, _) => platform == SocialPlatform.youtubeShorts,
      );
      expect(result.platforms, [SocialPlatform.instagramReels]);
      expect(result.skipped, {
        SocialPlatform.tiktok: ChannelPresetSkipReason.notConnected,
        SocialPlatform.youtubeShorts: ChannelPresetSkipReason.videoTooLong,
        SocialPlatform.facebookReels: ChannelPresetSkipReason.notConnected,
      });
    });

    test('checks TikTok length with the mode the preset chooses', () {
      final direct = ChannelPresetResult(id: 'p2', name: 'Direct', channels: [
        _channel('TIKTOK', {'mode': 'directPost'}),
      ]);
      Object? seen;
      planChannelPreset(direct,
          connected: {SocialPlatform.tiktok},
          usableAccounts: (_) => [_account('tt1')],
          videoTooLong: (platform, values) {
            seen = values?.applyTo(const PlatformPublishSettings()).tiktokPublishMode;
            return false;
          });
      expect(seen, TikTokPublishMode.directPost);
    });

    test('a locked account is not usable', () {
      final locked = ChannelPresetResult(id: 'p3', name: 'Locked', channels: [
        _channel('INSTAGRAM_REELS', {'shareToFeed': true}, connectionId: 'ig2'),
      ]);
      final result = planChannelPreset(locked,
          connected: {SocialPlatform.instagramReels},
          // usableAccounts already leaves locked accounts out.
          usableAccounts: (_) => [_account('ig1')],
          videoTooLong: (_, __) => false);
      expect(result.platforms, isEmpty);
      expect(result.skipped.values.single,
          ChannelPresetSkipReason.accountUnavailable);
    });

    test('unreadable stored values keep the channel and its settings', () {
      final odd = ChannelPresetResult(id: 'p4', name: 'Odd', channels: [
        _channel('INSTAGRAM_REELS', {'shareToFeed': 'yes', 'extra': 1}),
      ]);
      final result = planChannelPreset(odd,
          connected: {SocialPlatform.instagramReels},
          usableAccounts: (_) => [_account('ig1')],
          videoTooLong: (_, __) => false);
      expect(result.platforms, [SocialPlatform.instagramReels]);
      expect(result.values[SocialPlatform.instagramReels], isNull);
      expect(result.accounts[SocialPlatform.instagramReels], isNull);
    });
  });

  test('a preset matches only the exact channels, accounts and values', () {
    final preset = ChannelPresetResult(id: 'p', name: 'A', channels: [
      _channel('INSTAGRAM_REELS', {'shareToFeed': false}, connectionId: 'ig2'),
    ]);
    List<ChannelPresetChannel> current(
            {String account = 'ig2', bool feed = false, bool youtube = false}) =>
        channelPresetChannelsFor(
          platforms: {
            SocialPlatform.instagramReels,
            if (youtube) SocialPlatform.youtubeShorts,
          },
          connectionIdFor: (platform) =>
              platform == SocialPlatform.instagramReels ? account : 'yt1',
          settings: PlatformPublishSettings(instagramShareToFeed: feed),
        );
    expect(channelPresetMatches(preset, current()), isTrue);
    expect(channelPresetMatches(preset, current(account: 'ig1')), isFalse);
    expect(channelPresetMatches(preset, current(feed: true)), isFalse);
    expect(channelPresetMatches(preset, current(youtube: true)), isFalse);
  });

  group('names', () {
    test('trims and counts characters, not code units', () {
      expect(normalizeChannelPresetName('  ร้านหลัก  '), 'ร้านหลัก');
      expect(normalizeChannelPresetName('ก' * 40), 'ก' * 40);
      expect(normalizeChannelPresetName('😀' * 40), '😀' * 40);
      expect(normalizeChannelPresetName('😀' * 41), isNull);
      expect(normalizeChannelPresetName('   '), isNull);
      expect(normalizeChannelPresetName('a\u0007b'), isNull);
    });

    test('the suggested name skips names already used', () {
      String name(int number) => 'บันทึก $number';
      expect(nextChannelPresetName(name, const []), 'บันทึก 1');
      expect(nextChannelPresetName(name, const ['บันทึก 1', 'ร้าน']),
          'บันทึก 2');
    });

    test('the suggested name is translated without touching the number', () {
      expect(translatePostDeeEnglish('vi', 'Channel set {number}'),
          'Bộ kênh {number}');
      expect(translatePostDeeEnglish('tl', 'Channel set {number}'),
          'Set ng channel {number}');
    });
  });

  group('API answers', () {
    test('one unusable channel entry does not hide the preset', () {
      final preset = ChannelPresetResult.tryParse({
        'id': 'p1',
        'name': 'Shop',
        'channels': [
          {'platform': 'TIKTOK', 'connectionId': null, 'settings': {'mode': 'inboxDraft'}},
          {'platform': 'YOUTUBE_SHORTS', 'connectionId': 7, 'settings': {}},
          'broken',
        ],
        'createdAt': '2026-11-14T10:00:00.000Z',
        'updatedAt': '2026-11-14T10:00:00.000Z',
      });
      expect(preset, isNotNull);
      expect(preset!.channels.map((channel) => channel.platform), ['TIKTOK']);
      expect(preset.createdAt, DateTime.utc(2026, 11, 14, 10));
    });

    test('an entry without id or name is dropped', () {
      expect(ChannelPresetResult.tryParse({'id': '', 'name': 'A', 'channels': []}),
          isNull);
      expect(ChannelPresetResult.tryParse({'id': 'a', 'channels': []}), isNull);
    });

    test('older servers without the routes keep the feature hidden', () {
      expect(channelPresetsUnsupported(const ApiException('x', statusCode: 404)),
          isTrue);
      expect(channelPresetsUnsupported(const ApiException('x', statusCode: 500)),
          isFalse);
      expect(channelPresetsUnsupported(const ApiException('x')), isFalse);
      expect(channelPresetsUnsupported(StateError('x')), isFalse);
    });
  });
}
