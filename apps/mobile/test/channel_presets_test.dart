import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/channel_presets.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';

ChannelPresetAccountSet _set(Map<SocialPlatform, String?> accounts,
        {int? number}) =>
    ChannelPresetAccountSet(setNumber: number, accounts: accounts);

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
          // The AI answer is kept since 2026-11-15; the title is not.
          'settings': {
            'visibility': 'public',
            'madeForKids': false,
            'containsSyntheticMedia': true,
          },
        },
        // The Instagram and Facebook AI labels too, since 2026-11-15.
        {
          'platform': 'INSTAGRAM_REELS',
          'connectionId': 'id-INSTAGRAM_REELS',
          'settings': {'shareToFeed': false, 'isAiGenerated': true},
        },
        {
          'platform': 'FACEBOOK_REELS',
          'connectionId': 'id-FACEBOOK_REELS',
          'settings': {'mode': 'publish', 'isAiGenerated': true},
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

    // Account sets off: one account per channel, as before sets existed.
    const allAccounts = {
      SocialPlatform.tiktok: 'tt1',
      SocialPlatform.youtubeShorts: 'yt1',
      SocialPlatform.instagramReels: 'ig2',
      SocialPlatform.facebookReels: 'fb1',
    };

    ChannelPresetPlan plan({
      Map<SocialPlatform, String?> accounts = allAccounts,
    }) =>
        planChannelPreset(preset, current: _set(accounts));

    test('chooses each usable channel with its values', () {
      final result = plan();
      expect(result.setNumber, isNull);
      expect(result.platforms, [
        SocialPlatform.tiktok,
        SocialPlatform.youtubeShorts,
        SocialPlatform.instagramReels,
      ]);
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

    test('names unconnected channels; the clip length leaves none out', () {
      // A clip too long for a channel is the clip step's business (owner
      // decision 2026-12-07), so only the connection decides here.
      final result = plan(
        accounts: {
          SocialPlatform.youtubeShorts: 'yt1',
          SocialPlatform.instagramReels: 'ig2',
        },
      );
      expect(result.platforms,
          [SocialPlatform.youtubeShorts, SocialPlatform.instagramReels]);
      expect(result.skipped, {
        SocialPlatform.tiktok: ChannelPresetSkipReason.notConnected,
        SocialPlatform.facebookReels: ChannelPresetSkipReason.notConnected,
      });
      expect(ChannelPresetSkipReason.values.map((reason) => reason.name),
          isNot(contains('videoTooLong')));
    });

    test('a TikTok Direct Post preset keeps its mode', () {
      final direct = ChannelPresetResult(id: 'p2', name: 'Direct', channels: [
        _channel('TIKTOK', {'mode': 'directPost'}),
      ]);
      final result = planChannelPreset(direct,
          current: _set({SocialPlatform.tiktok: 'tt1'}));
      expect(result.platforms, [SocialPlatform.tiktok]);
      expect(
          result.values[SocialPlatform.tiktok]!
              .applyTo(const PlatformPublishSettings())
              .tiktokPublishMode,
          TikTokPublishMode.directPost);
    });

    test('a saved account the API does not name is not usable', () {
      final mixed = ChannelPresetResult(id: 'p5', name: 'Mixed', channels: [
        _channel('INSTAGRAM_REELS', {'shareToFeed': true}, connectionId: 'ig2'),
        _channel('YOUTUBE_SHORTS', {'visibility': 'public'}),
      ]);
      final result = planChannelPreset(mixed,
          current: _set({
            SocialPlatform.instagramReels: null,
            SocialPlatform.youtubeShorts: null,
          }));
      expect(result.platforms, [SocialPlatform.youtubeShorts]);
      expect(result.skipped,
          {SocialPlatform.instagramReels: ChannelPresetSkipReason.accountUnavailable});
    });

    test('unreadable stored values keep the channel and its settings', () {
      final odd = ChannelPresetResult(id: 'p4', name: 'Odd', channels: [
        _channel('INSTAGRAM_REELS', {'shareToFeed': 'yes', 'extra': 1}),
      ]);
      final result = planChannelPreset(odd,
          current: _set({SocialPlatform.instagramReels: 'ig1'}));
      expect(result.platforms, [SocialPlatform.instagramReels]);
      expect(result.values[SocialPlatform.instagramReels], isNull);
      expect(result.setNumber, isNull);
    });
  });

  group('applying a preset with account sets', () {
    final set1 = _set({
      SocialPlatform.tiktok: 'c1',
      SocialPlatform.youtubeShorts: 'yt1',
      SocialPlatform.instagramReels: 'ig1',
    }, number: 1);
    final set2 = _set({
      SocialPlatform.tiktok: 'c2',
      SocialPlatform.instagramReels: 'ig2',
    }, number: 2);

    ChannelPresetPlan plan(List<ChannelPresetChannel> channels,
            {ChannelPresetAccountSet? current,
            List<ChannelPresetAccountSet>? active}) =>
        planChannelPreset(
          ChannelPresetResult(id: 'p', name: 'Set', channels: channels),
          current: current ?? set1,
          activeSets: active ?? [set1, set2]
        );

    test('a preset saved on another set moves the post to that set', () {
      final result = plan([
        _channel('TIKTOK', {'mode': 'inboxDraft'}, connectionId: 'c2'),
        _channel('INSTAGRAM_REELS', {'shareToFeed': false},
            connectionId: 'ig2'),
      ]);
      expect(result.setNumber, 2);
      expect(result.platforms,
          [SocialPlatform.tiktok, SocialPlatform.instagramReels]);
      expect(result.skipped, isEmpty);
    });

    test('a preset spread over two sets keeps the first set only', () {
      final result = plan([
        _channel('TIKTOK', {'mode': 'inboxDraft'}, connectionId: 'c1'),
        _channel('INSTAGRAM_REELS', {'shareToFeed': false},
            connectionId: 'ig2'),
      ], current: set2);
      expect(result.setNumber, 1);
      expect(result.platforms, [SocialPlatform.tiktok]);
      expect(result.skipped,
          {SocialPlatform.instagramReels: ChannelPresetSkipReason.accountUnavailable});

      // The preset's own channel order decides which set comes first.
      final reversed = plan([
        _channel('INSTAGRAM_REELS', {'shareToFeed': false},
            connectionId: 'ig2'),
        _channel('TIKTOK', {'mode': 'inboxDraft'}, connectionId: 'c1'),
      ]);
      expect(reversed.setNumber, 2);
      expect(reversed.platforms, [SocialPlatform.instagramReels]);
      expect(reversed.skipped,
          {SocialPlatform.tiktok: ChannelPresetSkipReason.accountUnavailable});
    });

    test('a preset whose set is locked stays on the current set', () {
      final result = plan([
        _channel('TIKTOK', {'mode': 'inboxDraft'}, connectionId: 'c2'),
        _channel('YOUTUBE_SHORTS', {'visibility': 'public'}),
      ], active: [set1]);
      expect(result.setNumber, 1);
      expect(result.platforms, [SocialPlatform.youtubeShorts]);
      expect(result.skipped,
          {SocialPlatform.tiktok: ChannelPresetSkipReason.accountUnavailable});
    });

    test('a preset without saved accounts uses the current set', () {
      final result = plan([
        _channel('TIKTOK', {'mode': 'inboxDraft'}),
        _channel('YOUTUBE_SHORTS', {'visibility': 'public'}),
      ], current: set2);
      expect(result.setNumber, 2);
      expect(result.platforms, [SocialPlatform.tiktok]);
      expect(result.skipped,
          {SocialPlatform.youtubeShorts: ChannelPresetSkipReason.notConnected});
    });

    test('reads a set from the connections answer', () {
      final set = ChannelPresetAccountSet.of(const SocialAccountSet(
        setNumber: 2,
        connections: [
          SocialConnectionResult(
              platform: 'TIKTOK', connected: true, connectionId: 'c2'),
          SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: false),
        ],
      ));
      expect(set.setNumber, 2);
      expect(set.accounts, {SocialPlatform.tiktok: 'c2'});
    });

    test('leaves out accounts that must be connected again (2026-12-13)', () {
      final set = ChannelPresetAccountSet.of(
          const SocialAccountSet(
            setNumber: 2,
            connections: [
              SocialConnectionResult(
                  platform: 'TIKTOK',
                  connected: true,
                  connectionId: 'c2',
                  reconnectRequired: true,
                  reconnectReason: 'plan_changed'),
              SocialConnectionResult(
                  platform: 'YOUTUBE_SHORTS',
                  connected: true,
                  connectionId: 'y2'),
              SocialConnectionResult(
                  platform: 'INSTAGRAM_REELS',
                  connected: true,
                  connectionId: 'i2'),
            ],
          ),
          connectAgain: {SocialPlatform.instagramReels});
      expect(set.accounts, {SocialPlatform.youtubeShorts: 'y2'});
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

  group('the YouTube AI answer in a preset (2026-11-15)', () {
    const youtubeAccounts = {SocialPlatform.youtubeShorts: 'yt1'};

    PlatformPublishSettings applied(
        ChannelPresetResult preset, PlatformPublishSettings current) {
      final plan = planChannelPreset(preset,
          current: _set(youtubeAccounts));
      expect(plan.platforms, [SocialPlatform.youtubeShorts]);
      return plan.values[SocialPlatform.youtubeShorts]!.applyTo(current);
    }

    List<ChannelPresetChannel> current(PlatformPublishSettings settings) =>
        channelPresetChannelsFor(
          platforms: {SocialPlatform.youtubeShorts},
          connectionIdFor: (_) => 'yt1',
          settings: settings,
        );

    test('a preset saves the answer and applying it fills the answer', () {
      const chosen = PlatformPublishSettings(
        youtubeTitle: 'Clip title',
        youtubeVisibility: YouTubeVisibility.unlisted,
        youtubeMadeForKids: false,
        youtubeContainsSyntheticMedia: true,
      );
      final saved = ChannelPresetResult(
          id: 'p', name: 'YouTube', channels: current(chosen));
      expect(saved.channels.single.settings, {
        'visibility': 'unlisted',
        'madeForKids': false,
        'containsSyntheticMedia': true,
      });

      final next = applied(saved, const PlatformPublishSettings());
      expect(next.youtubeVisibility, YouTubeVisibility.unlisted);
      expect(next.youtubeMadeForKids, isFalse);
      expect(next.youtubeContainsSyntheticMedia, isTrue);
      // The title is still the next clip's own.
      expect(next.youtubeTitle, isEmpty);
      expect(channelPresetMatches(saved, current(next)), isTrue);
      expect(
          channelPresetMatches(saved,
              current(next.copyWith(youtubeContainsSyntheticMedia: false))),
          isFalse);
    });

    test('an older preset without the answer still applies and matches', () {
      final old = ChannelPresetResult(id: 'old', name: 'Old', channels: [
        _channel('YOUTUBE_SHORTS', {'visibility': 'public', 'madeForKids': false},
            connectionId: 'yt1'),
      ]);
      for (final answer in [true, false, null]) {
        final next = applied(old,
            PlatformPublishSettings(youtubeContainsSyntheticMedia: answer));
        expect(next.youtubeVisibility, YouTubeVisibility.public);
        expect(next.youtubeMadeForKids, isFalse);
        // The post's own answer is left as it was.
        expect(next.youtubeContainsSyntheticMedia, answer);
        expect(channelPresetMatches(old, current(next)), isTrue,
            reason: 'answer $answer');
      }
      expect(
          channelPresetMatches(
              old,
              current(const PlatformPublishSettings(
                  youtubeVisibility: YouTubeVisibility.private,
                  youtubeMadeForKids: false))),
          isFalse);
    });
  });

  group('the Instagram and Facebook AI labels in a preset (2026-11-15)', () {
    const accounts = {
      SocialPlatform.instagramReels: 'ig1',
      SocialPlatform.facebookReels: 'fb1',
    };

    PlatformPublishSettings applied(
        ChannelPresetResult preset, PlatformPublishSettings current) {
      final plan = planChannelPreset(preset,
          current: _set(accounts));
      expect(plan.platforms,
          [SocialPlatform.instagramReels, SocialPlatform.facebookReels]);
      return plan.values.values
          .fold(current, (settings, values) => values!.applyTo(settings));
    }

    List<ChannelPresetChannel> current(PlatformPublishSettings settings) =>
        channelPresetChannelsFor(
          platforms: accounts.keys,
          connectionIdFor: (platform) => accounts[platform],
          settings: settings,
        );

    test('a preset saves the labels and applying it fills them', () {
      for (final label in [true, false, null]) {
        final chosen = const PlatformPublishSettings(
          instagramShareToFeed: false,
          facebookPublishMode: FacebookPublishMode.pageDraft,
        ).copyWith(
            instagramIsAiGenerated: label, facebookIsAiGenerated: label);
        final saved =
            ChannelPresetResult(id: 'p', name: 'Reels', channels: current(chosen));
        expect([for (final channel in saved.channels) channel.settings], [
          {'shareToFeed': false, 'isAiGenerated': label},
          {'mode': 'pageDraft', 'isAiGenerated': label},
        ]);

        final next = applied(
            saved,
            const PlatformPublishSettings(
                instagramIsAiGenerated: true, facebookIsAiGenerated: true));
        expect(next.instagramShareToFeed, isFalse);
        expect(next.instagramIsAiGenerated, label);
        expect(next.facebookPublishMode, FacebookPublishMode.pageDraft);
        expect(next.facebookIsAiGenerated, label);
        expect(channelPresetMatches(saved, current(next)), isTrue,
            reason: 'label $label');
        expect(
            channelPresetMatches(
                saved,
                current(next.copyWith(
                    instagramIsAiGenerated: label == true ? false : true))),
            isFalse);
        expect(
            channelPresetMatches(
                saved,
                current(next.copyWith(
                    facebookIsAiGenerated: label == true ? false : true))),
            isFalse);
      }
    });

    test('an older preset without the labels still applies and matches', () {
      final old = ChannelPresetResult(id: 'old', name: 'Old', channels: [
        _channel('INSTAGRAM_REELS', {'shareToFeed': false}, connectionId: 'ig1'),
        _channel('FACEBOOK_REELS', {'mode': 'publish'}, connectionId: 'fb1'),
      ]);
      for (final label in [true, false, null]) {
        final next = applied(
            old,
            const PlatformPublishSettings().copyWith(
                instagramIsAiGenerated: label, facebookIsAiGenerated: label));
        expect(next.instagramShareToFeed, isFalse);
        expect(next.facebookPublishMode, FacebookPublishMode.publish);
        // The post's own labels are left as they were.
        expect(next.instagramIsAiGenerated, label);
        expect(next.facebookIsAiGenerated, label);
        expect(channelPresetMatches(old, current(next)), isTrue,
            reason: 'label $label');
      }
      expect(
          channelPresetMatches(
              old,
              current(const PlatformPublishSettings(
                  instagramShareToFeed: true,
                  facebookPublishMode: FacebookPublishMode.publish))),
          isFalse);
    });
  });

  group('TikTok Direct Post in a preset (2026-11-15)', () {
    test('saving names a Direct Post TikTok channel only', () {
      expect(
          channelPresetSendsTikTokDirectPost([
            _channel('INSTAGRAM_REELS', {'shareToFeed': true}),
            _channel('TIKTOK', {'mode': 'directPost'}, connectionId: 'tt1'),
          ]),
          isTrue);
      expect(
          channelPresetSendsTikTokDirectPost([
            _channel('TIKTOK', {'mode': 'inboxDraft'}),
          ]),
          isFalse);
      expect(
          channelPresetSendsTikTokDirectPost([
            _channel('INSTAGRAM_REELS', {'shareToFeed': true}),
          ]),
          isFalse);
    });

    test('applying says so only when TikTok is chosen in Direct Post', () {
      ChannelPresetPlan plan(String mode, Map<SocialPlatform, String?> accounts) =>
          planChannelPreset(
              ChannelPresetResult(id: 'p', name: 'TikTok', channels: [
                _channel('TIKTOK', {'mode': mode}),
                _channel('INSTAGRAM_REELS', {'shareToFeed': true}),
              ]),
              current: _set(accounts));
      const both = {
        SocialPlatform.tiktok: 'tt1',
        SocialPlatform.instagramReels: 'ig1',
      };
      expect(plan('directPost', both).tikTokDirectPost, isTrue);
      expect(plan('inboxDraft', both).tikTokDirectPost, isFalse);
      // TikTok was left out, so there is nothing to choose for it.
      expect(
          plan('directPost', {SocialPlatform.instagramReels: 'ig1'})
              .tikTokDirectPost,
          isFalse);
    });
  });

  test('an account keeps at most 3 sets when the server does not say', () {
    expect(channelPresetDefaultLimit, 3);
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
      String name(int number) => 'ชุดช่องทาง $number';
      expect(nextChannelPresetName(name, const []), 'ชุดช่องทาง 1');
      expect(nextChannelPresetName(name, const ['ชุดช่องทาง 1', 'ร้าน']),
          'ชุดช่องทาง 2');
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
