import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';

void main() {
  group('safe YouTube title suggestion', () {
    test('uses the first usable caption line without forbidden characters', () {
      expect(
          safeYouTubeTitleSuggestion(
              '\n <> \n  รีวิว\t <สินค้า>   ใหม่  \n#รีวิว'),
          'รีวิว สินค้า ใหม่');
    });

    test('returns no invented title for an empty caption', () {
      expect(safeYouTubeTitleSuggestion(' \n\t<>\r\n '), isEmpty);
    });

    test('limits titles to 100 Unicode code points without splitting emoji',
        () {
      final title = safeYouTubeTitleSuggestion('${'😀' * 99}กขค');
      expect(title, '${'😀' * 99}ก');
      expect(title.runes.length, 100);
    });

    test('keeps a complete title at the exact Unicode boundary', () {
      final title = '🎬${'ก' * 99}';
      expect(safeYouTubeTitleSuggestion(title), title);
    });

    test('uses the first sentence without breaking URLs or decimal numbers',
        () {
      expect(
          safeYouTubeTitleSuggestion(
              '\n ดู https://postdee.app ราคา 19.99 บาท! รายละเอียด\n#รีวิว'),
          'ดู https://postdee.app ราคา 19.99 บาท!');
      expect(safeYouTubeTitleSuggestion('พร้อมไหม？ มาลองกัน'), 'พร้อมไหม？');
      expect(safeYouTubeTitleSuggestion('เริ่มเลย。 รายละเอียด'), 'เริ่มเลย。');
    });
  });

  group('automatic YouTube title settings', () {
    const automatic = PlatformPublishSettings(
      youtubeMadeForKids: false,
      youtubeContainsSyntheticMedia: true,
      youtubeVisibility: YouTubeVisibility.unlisted,
    );

    test('resolves against the current caption while retaining automatic mode',
        () {
      expect(automatic.resolvedForCaption('ชื่อแรก! รายละเอียด').youtubeTitle,
          'ชื่อแรก!');
      final resolved = automatic.resolvedForCaption('ชื่อใหม่\n#แท็ก');
      expect(resolved.youtubeTitle, 'ชื่อใหม่');
      expect(resolved.canSubmit(SocialPlatform.youtubeShorts), isTrue);
      expect(resolved.youtubeVisibility, YouTubeVisibility.unlisted);
      expect(resolved.youtubeContainsSyntheticMedia, isTrue);
      expect(automatic.youtubeTitle, isEmpty);
      expect(PlatformPublishSettings.fromDraftJson(automatic.toDraftJson()),
          automatic);
    });

    test('preserves custom and legacy saved titles across caption edits', () {
      const custom = PlatformPublishSettings(youtubeTitle: 'ชื่อที่ตั้งเอง');
      final restored =
          PlatformPublishSettings.fromDraftJson(custom.toDraftJson());
      expect(restored.resolvedForCaption('แคปชั่นใหม่').youtubeTitle,
          'ชื่อที่ตั้งเอง');
    });

    test('does not invent a title when caption and override are empty', () {
      final resolved = automatic.resolvedForCaption(' \n\t ');
      expect(resolved.youtubeTitle, isEmpty);
      expect(resolved.canSubmit(SocialPlatform.youtubeShorts), isFalse);
    });

    test('resolved submission and recovery use the exact saved caption title',
        () {
      final resolved =
          automatic.resolvedForCaption('ชื่อที่บันทึกไว้! รายละเอียด');
      final options =
          resolved.toApiJson(selectedPlatforms: {SocialPlatform.youtubeShorts});
      expect(options['YOUTUBE_SHORTS'], {
        'title': 'ชื่อที่บันทึกไว้!',
        'visibility': 'unlisted',
        'madeForKids': false,
        'containsSyntheticMedia': true,
      });
      expect(
          resolved.toRecoveryApiJson(
              selectedPlatforms: {SocialPlatform.youtubeShorts}),
          options);
    });
  });

  group('AI YouTube title (2026-11-27)', () {
    const answered = PlatformPublishSettings(
      youtubeMadeForKids: false,
      youtubeContainsSyntheticMedia: false,
      youtubeAiTitle: 'รีวิวกระเป๋าผ้าใบใหม่ใส่ของได้เยอะ',
    );

    test('a title the seller typed wins over the AI title', () {
      final custom = answered.copyWith(youtubeTitle: 'ชื่อที่ตั้งเอง');
      expect(custom.resolvedForCaption('แคปชั่นยาว').youtubeTitle,
          'ชื่อที่ตั้งเอง');
      expect(custom.usesAiYoutubeTitle('แคปชั่นยาว'), isFalse);
    });

    test('the AI title replaces the first-line suggestion', () {
      final resolved = answered.resolvedForCaption(
          'แคปชั่นบรรทัดแรกที่ยาวมากและไม่มีเครื่องหมายจบประโยค\n#รีวิว');
      expect(resolved.youtubeTitle, 'รีวิวกระเป๋าผ้าใบใหม่ใส่ของได้เยอะ');
      expect(answered.usesAiYoutubeTitle('แคปชั่น'), isTrue);
      expect(
          resolved.toApiJson(selectedPlatforms: {SocialPlatform.youtubeShorts})[
              'YOUTUBE_SHORTS'],
          containsPair('title', 'รีวิวกระเป๋าผ้าใบใหม่ใส่ของได้เยอะ'));
    });

    test('an empty YouTube caption never uses the AI title', () {
      expect(answered.resolvedForCaption(' \n ').youtubeTitle, isEmpty);
      expect(answered.usesAiYoutubeTitle(' '), isFalse);
      final separate = answered.copyWith(
        usePlatformCaptions: true,
        platformCaptions: {
          SocialPlatform.tiktok: 'TikTok',
          SocialPlatform.youtubeShorts: '',
        },
      );
      expect(separate.resolvedForCaption('หลัก').youtubeTitle, isEmpty);
      final withYouTubeCaption = separate.copyWith(platformCaptions: {
        SocialPlatform.youtubeShorts: 'แคปชั่น YouTube! รายละเอียด',
      });
      expect(withYouTubeCaption.resolvedForCaption('').youtubeTitle,
          'รีวิวกระเป๋าผ้าใบใหม่ใส่ของได้เยอะ');
    });

    test('without an AI title the first-line suggestion stays', () {
      final plain = answered.copyWith(youtubeAiTitle: '');
      expect(plain.resolvedForCaption('ชื่อแรก! รายละเอียด').youtubeTitle,
          'ชื่อแรก!');
      expect(plain.usesAiYoutubeTitle('ชื่อแรก! รายละเอียด'), isFalse);
    });

    test('drafts keep the AI title and older drafts read as none', () {
      final restored = PlatformPublishSettings.fromDraftJson(
          jsonDecode(jsonEncode(answered.toDraftJson())),
          strict: true);
      expect(restored, answered);
      expect(restored.youtubeAiTitle, answered.youtubeAiTitle);
      expect(answered.copyWith(youtubeAiTitle: ''), isNot(answered));
      // No key when empty, so older snapshots and drafts stay byte-identical.
      const empty = PlatformPublishSettings();
      expect(empty.toDraftJson(), isNot(contains('youtubeAiTitle')));
      final legacy = PlatformPublishSettings.fromDraftJson(
          empty.toDraftJson(),
          strict: true);
      expect(legacy.youtubeAiTitle, isEmpty);
      // A damaged saved AI title is dropped instead of failing the draft.
      for (final bad in [42, 'bad <title>', 'ก' * 101, '   ']) {
        final json = {...empty.toDraftJson(), 'youtubeAiTitle': bad};
        expect(PlatformPublishSettings.fromDraftJson(json).youtubeAiTitle,
            isEmpty);
      }
    });
  });

  group('read-only submission recovery settings', () {
    test('preserves every completed current publishing choice', () {
      const settings = PlatformPublishSettings(
        youtubeTitle: 'ชื่อที่ยืนยันไว้',
        youtubeVisibility: YouTubeVisibility.unlisted,
        youtubeMadeForKids: true,
        youtubeContainsSyntheticMedia: false,
        instagramShareToFeed: false,
        facebookPublishMode: FacebookPublishMode.pageDraft,
      );
      const platforms = {
        SocialPlatform.tiktok,
        SocialPlatform.youtubeShorts,
        SocialPlatform.instagramReels,
        SocialPlatform.facebookReels,
      };
      expect(settings.toRecoveryApiJson(selectedPlatforms: platforms),
          settings.toApiJson(selectedPlatforms: platforms));
    });

    test('old YouTube answers serialize only the persisted visibility', () {
      // Submissions saved before every post went out public (2026-12-15)
      // may hold private; recovery repeats exactly what was stored.
      for (final settings in [
        const PlatformPublishSettings(
            youtubeVisibility: YouTubeVisibility.private),
        const PlatformPublishSettings(
            youtubeTitle: 'ชื่อเดิม',
            youtubeVisibility: YouTubeVisibility.private),
        const PlatformPublishSettings(
          youtubeVisibility: YouTubeVisibility.private,
          youtubeMadeForKids: false,
          youtubeContainsSyntheticMedia: false,
        ),
      ]) {
        expect(
            settings.toRecoveryApiJson(
                selectedPlatforms: {SocialPlatform.youtubeShorts}),
            {
              'YOUTUBE_SHORTS': {'visibility': 'private'},
            });
        expect(
            PlatformPublishSettings.fromDraftJson(settings.toDraftJson())
                .youtubeVisibility,
            YouTubeVisibility.private);
        expect(
            () => settings
                .toApiJson(selectedPlatforms: {SocialPlatform.youtubeShorts}),
            throwsStateError);
      }
    });

    test('does not invent private visibility for an incomplete saved choice',
        () {
      const settings =
          PlatformPublishSettings(youtubeVisibility: YouTubeVisibility.public);
      expect(
          settings.toRecoveryApiJson(
              selectedPlatforms: {SocialPlatform.youtubeShorts}),
          {
            'YOUTUBE_SHORTS': {'visibility': 'public'},
          });
    });

    test('omits an unrecorded legacy Facebook mode instead of inventing one',
        () {
      const settings = PlatformPublishSettings();
      expect(
          settings.toRecoveryApiJson(selectedPlatforms: {
            SocialPlatform.instagramReels,
            SocialPlatform.facebookReels,
          }),
          {
            'INSTAGRAM_REELS': {'shareToFeed': true},
          });
      expect(
          () => settings
              .toApiJson(selectedPlatforms: {SocialPlatform.facebookReels}),
          throwsStateError);
    });

    test(
        'preserves a Direct snapshot without asserting current publishing readiness',
        () {
      const settings = PlatformPublishSettings(
        tiktokPublishMode: TikTokPublishMode.directPost,
        tiktokPrivacyLevel: TikTokPrivacyLevel.selfOnly,
        tiktokAllowComment: true,
      );
      final snapshot = settings
          .toRecoveryApiJson(selectedPlatforms: {SocialPlatform.tiktok});
      expect(snapshot, {
        'TIKTOK': {
          'publishMode': 'DIRECT_POST',
          'privacyLevel': 'SELF_ONLY',
          'creatorInfoRevision': null,
          'disableComment': false,
          'disableDuet': true,
          'disableStitch': true,
          'brandContentToggle': false,
          'brandOrganicToggle': false,
          'isAigc': false,
          'videoDurationSeconds': null,
          'musicUsageConfirmed': false,
          'brandedContentPolicyConfirmed': false,
        },
      });
      expect(
          () => settings.toApiJson(selectedPlatforms: {SocialPlatform.tiktok}),
          throwsStateError);
    });

    test('does not invent an unrecorded TikTok privacy choice', () {
      const settings = PlatformPublishSettings(
          tiktokPublishMode: TikTokPublishMode.directPost);
      final snapshot = settings
          .toRecoveryApiJson(selectedPlatforms: {SocialPlatform.tiktok});
      expect((snapshot['TIKTOK'] as Map)['privacyLevel'], isNull);
      expect((snapshot['TIKTOK'] as Map)['musicUsageConfirmed'], isFalse);
    });

    test('serializes no platforms that were not in the original selection', () {
      expect(
          const PlatformPublishSettings()
              .toRecoveryApiJson(selectedPlatforms: {}),
          isEmpty);
    });
  });

  group('optional Meta AI-generated declarations', () {
    const platforms = {
      SocialPlatform.instagramReels,
      SocialPlatform.facebookReels,
    };

    test('legacy unanswered declarations retain their exact API shape', () {
      const settings = PlatformPublishSettings(
        facebookPublishMode: FacebookPublishMode.publish,
      );
      final legacyDraft = settings.toDraftJson();
      expect(legacyDraft, isNot(contains('instagramIsAiGenerated')));
      expect(legacyDraft, isNot(contains('facebookIsAiGenerated')));
      final restored =
          PlatformPublishSettings.fromDraftJson(legacyDraft, strict: true);
      expect(restored.instagramIsAiGenerated, isNull);
      expect(restored.facebookIsAiGenerated, isNull);
      expect(restored.canSubmit(SocialPlatform.instagramReels), isTrue);
      expect(restored.canSubmit(SocialPlatform.facebookReels), isTrue);
      const expected = {
        'INSTAGRAM_REELS': {'shareToFeed': true},
        'FACEBOOK_REELS': {'publishMode': 'PUBLISH'},
      };
      expect(restored.toApiJson(selectedPlatforms: platforms), expected);
      expect(
          restored.toRecoveryApiJson(selectedPlatforms: platforms), expected);
    });

    test('round-trips every explicit boolean through drafts and recovery', () {
      for (final instagramAnswer in [true, false]) {
        for (final facebookAnswer in [true, false]) {
          final settings = PlatformPublishSettings(
            instagramShareToFeed: false,
            instagramIsAiGenerated: instagramAnswer,
            facebookPublishMode: FacebookPublishMode.pageDraft,
            facebookIsAiGenerated: facebookAnswer,
          );
          final restored = PlatformPublishSettings.fromDraftJson(
              settings.toDraftJson(),
              strict: true);
          expect(restored, settings);
          expect(restored.hashCode, settings.hashCode);
          final expected = {
            'INSTAGRAM_REELS': {
              'shareToFeed': false,
              'isAiGenerated': instagramAnswer,
            },
            'FACEBOOK_REELS': {
              'publishMode': 'PAGE_DRAFT',
              'isAiGenerated': facebookAnswer,
            },
          };
          expect(restored.toApiJson(selectedPlatforms: platforms), expected);
          expect(restored.toRecoveryApiJson(selectedPlatforms: platforms),
              expected);
          expect(restored.toApiJson(selectedPlatforms: {}), isEmpty);
        }
      }
    });

    test('copying preserves, updates and clears each nullable declaration', () {
      const settings = PlatformPublishSettings(
        instagramIsAiGenerated: true,
        facebookIsAiGenerated: false,
      );
      expect(settings.copyWith(), settings);
      final instagramCleared = settings.copyWith(instagramIsAiGenerated: null);
      expect(instagramCleared.instagramIsAiGenerated, isNull);
      expect(instagramCleared.facebookIsAiGenerated, isFalse);
      final facebookCleared = settings.copyWith(facebookIsAiGenerated: null);
      expect(facebookCleared.instagramIsAiGenerated, isTrue);
      expect(facebookCleared.facebookIsAiGenerated, isNull);
      expect({settings, instagramCleared, facebookCleared}, hasLength(3));
      expect(settings.copyWith(instagramIsAiGenerated: false), isNot(settings));
      expect(settings.copyWith(facebookIsAiGenerated: true), isNot(settings));
      final cleared = settings.copyWith(
          instagramIsAiGenerated: null, facebookIsAiGenerated: null);
      expect(cleared, const PlatformPublishSettings());
      expect(cleared.toDraftJson(), isNot(contains('instagramIsAiGenerated')));
      expect(cleared.toDraftJson(), isNot(contains('facebookIsAiGenerated')));
    });

    test('rejects malformed optional declarations in otherwise valid drafts',
        () {
      for (final key in ['instagramIsAiGenerated', 'facebookIsAiGenerated']) {
        for (final invalid in <Object?>['true', 0, null, [], {}]) {
          for (final strict in [false, true]) {
            expect(
              () => PlatformPublishSettings.fromDraftJson({
                ...const PlatformPublishSettings().toDraftJson(),
                key: invalid
              }, strict: strict),
              throwsFormatException,
              reason: '$key must preserve an explicit boolean',
            );
          }
        }
      }
    });
  });

  const revision =
      'aabbccddeeff00112233445566778899aabbccddeeff00112233445566778899';
  const creator = TikTokCreatorInfo(
    creatorAvatarUrl: 'https://example.test/avatar.png',
    creatorUsername: 'fixture_creator',
    creatorNickname: 'Fixture creator',
    privacyLevelOptions: TikTokPrivacyLevel.values,
    commentDisabled: false,
    duetDisabled: true,
    stitchDisabled: false,
    maxVideoPostDurationSec: 3600,
  );
  const direct = PlatformPublishSettings(
    tiktokPublishMode: TikTokPublishMode.directPost,
    tiktokPrivacyLevel: TikTokPrivacyLevel.selfOnly,
    tiktokCreatorInfoRevision: revision,
    tiktokMusicUsageConfirmed: true,
    tiktokVideoDurationSeconds: 5.5,
  );

  test(
      'Direct has no selected privacy or implicit consent/interaction defaults',
      () {
    const settings = PlatformPublishSettings();
    expect(settings.tiktokPrivacyLevel, isNull);
    expect(settings.tiktokCreatorInfoRevision, isNull);
    expect(settings.tiktokAllowComment, isFalse);
    expect(settings.tiktokAllowDuet, isFalse);
    expect(settings.tiktokAllowStitch, isFalse);
    expect(settings.tiktokBrandContentToggle, isFalse);
    expect(settings.tiktokBrandOrganicToggle, isFalse);
    expect(settings.tiktokIsAigc, isFalse);
    expect(settings.tiktokMusicUsageConfirmed, isFalse);
    expect(settings.tiktokBrandedContentPolicyConfirmed, isFalse);
    expect(settings.tiktokVideoDurationSeconds, isNull);
  });

  test('Direct serializes exact choices with inverse interaction flags', () {
    final settings = direct.copyWith(
      tiktokPrivacyLevel: TikTokPrivacyLevel.mutualFollowFriends,
      tiktokAllowComment: true,
      tiktokAllowStitch: true,
      tiktokBrandContentToggle: true,
      tiktokBrandOrganicToggle: true,
      tiktokIsAigc: true,
      tiktokBrandedContentPolicyConfirmed: true,
    );
    expect(settings.canSubmit(SocialPlatform.tiktok), isTrue);
    expect(settings.validateTikTokCreatorInfo(creator), isNull);
    expect(settings.toApiJson(selectedPlatforms: {SocialPlatform.tiktok}), {
      'TIKTOK': {
        'publishMode': 'DIRECT_POST',
        'privacyLevel': 'MUTUAL_FOLLOW_FRIENDS',
        'creatorInfoRevision': revision,
        'disableComment': false,
        'disableDuet': true,
        'disableStitch': false,
        'brandContentToggle': true,
        'brandOrganicToggle': true,
        'isAigc': true,
        'videoDurationSeconds': 5.5,
        'musicUsageConfirmed': true,
        'brandedContentPolicyConfirmed': true,
      },
    });
  });

  test(
      'Direct configuration can be ready before actual prepared duration exists',
      () {
    final settings = direct.copyWith(tiktokVideoDurationSeconds: null);
    expect(settings.canSubmit(SocialPlatform.tiktok), isTrue);
    expect(settings.validateTikTokCreatorInfo(creator, validateDuration: false),
        isNull);
    expect(settings.validateTikTokCreatorInfo(creator), isNotNull);
    expect(() => settings.toApiJson(selectedPlatforms: {SocialPlatform.tiktok}),
        throwsStateError);
  });

  test('Direct requires privacy, music and third-party policy consent', () {
    expect(
        direct
            .copyWith(tiktokPrivacyLevel: null)
            .canSubmit(SocialPlatform.tiktok),
        isFalse);
    expect(
        direct
            .copyWith(tiktokCreatorInfoRevision: null)
            .canSubmit(SocialPlatform.tiktok),
        isFalse);
    expect(
        direct
            .copyWith(tiktokCreatorInfoRevision: 'outdated')
            .canSubmit(SocialPlatform.tiktok),
        isFalse);
    expect(
        direct
            .copyWith(tiktokMusicUsageConfirmed: false)
            .canSubmit(SocialPlatform.tiktok),
        isFalse);
    expect(
        direct
            .copyWith(tiktokBrandContentToggle: true)
            .canSubmit(SocialPlatform.tiktok),
        isFalse);
    expect(
        direct
            .copyWith(
                tiktokBrandContentToggle: true,
                tiktokBrandedContentPolicyConfirmed: true)
            .canSubmit(SocialPlatform.tiktok),
        isFalse);
    expect(
        direct
            .copyWith(
                tiktokPrivacyLevel: TikTokPrivacyLevel.publicToEveryone,
                tiktokBrandContentToggle: true,
                tiktokBrandedContentPolicyConfirmed: true)
            .canSubmit(SocialPlatform.tiktok),
        isTrue);
  });

  test('Direct validates current creator privacy and disabled interactions',
      () {
    expect(
        direct
            .copyWith(tiktokAllowDuet: true)
            .validateTikTokCreatorInfo(creator),
        isNotNull);
    const restricted = TikTokCreatorInfo(
      creatorAvatarUrl: '',
      creatorUsername: 'fixture',
      creatorNickname: 'Fixture',
      privacyLevelOptions: [TikTokPrivacyLevel.selfOnly],
      commentDisabled: true,
      duetDisabled: true,
      stitchDisabled: true,
      maxVideoPostDurationSec: 5,
    );
    for (final settings in [
      direct.copyWith(tiktokPrivacyLevel: TikTokPrivacyLevel.publicToEveryone),
      direct.copyWith(tiktokAllowComment: true),
      direct.copyWith(tiktokAllowStitch: true),
      direct,
    ]) {
      expect(settings.validateTikTokCreatorInfo(restricted), isNotNull);
    }
    expect(
        direct
            .copyWith(tiktokVideoDurationSeconds: 5)
            .validateTikTokCreatorInfo(restricted),
        isNull);
  });

  test('Direct caps creator duration at 600 seconds and rejects unusable proof',
      () {
    expect(
        direct
            .copyWith(tiktokVideoDurationSeconds: 600)
            .validateTikTokCreatorInfo(creator),
        isNull);
    for (final duration in [0.0, -1.0, 600.001, double.nan, double.infinity]) {
      final settings = direct.copyWith(tiktokVideoDurationSeconds: duration);
      expect(settings.validateTikTokCreatorInfo(creator), isNotNull);
      expect(
          () => settings.toApiJson(selectedPlatforms: {SocialPlatform.tiktok}),
          throwsStateError);
    }
  });

  test('Direct draft choices round-trip without changing old strict v3 fields',
      () {
    final settings = direct.copyWith(
        tiktokPrivacyLevel: TikTokPrivacyLevel.followerOfCreator,
        tiktokAllowComment: true);
    expect(
        PlatformPublishSettings.fromDraftJson(settings.toDraftJson(),
            strict: true),
        settings);
    final legacy = const PlatformPublishSettings().toDraftJson()
      ..removeWhere(
          (key, _) => key.startsWith('tiktok') && key != 'tiktokPublishMode');
    expect(PlatformPublishSettings.fromDraftJson(legacy, strict: true),
        const PlatformPublishSettings());
    expect(
        settings
            .copyWith(
                tiktokPrivacyLevel: null, tiktokVideoDurationSeconds: null)
            .tiktokPrivacyLevel,
        isNull);
    expect(
        settings
            .copyWith(tiktokVideoDurationSeconds: null)
            .tiktokVideoDurationSeconds,
        isNull);
    expect(
        settings, isNot(settings.copyWith(tiktokMusicUsageConfirmed: false)));
    expect({settings, settings.copyWith(tiktokMusicUsageConfirmed: false)},
        hasLength(2));
  });

  test('malformed optional Direct draft fields fail closed', () {
    for (final field in <Map<String, Object?>>[
      {'tiktokPrivacyLevel': 'everyone'},
      {'tiktokAllowComment': 'true'},
      {'tiktokMusicUsageConfirmed': 1},
      {'tiktokVideoDurationSeconds': -1},
      {'tiktokCreatorInfoRevision': 'invalid'},
      {'tiktokVideoDurationSeconds': '5'},
      {'tiktokBrandContentToggle': null},
    ]) {
      expect(
          () => PlatformPublishSettings.fromDraftJson(
              {...direct.toDraftJson(), ...field}),
          throwsFormatException);
    }
  });

  test('builds safe defaults only for selected platforms', () {
    const settings = PlatformPublishSettings(
      youtubeTitle: 'คลิปสินค้าใหม่',
      youtubeMadeForKids: false,
      youtubeContainsSyntheticMedia: true,
      facebookPublishMode: FacebookPublishMode.pageDraft,
    );

    // New settings are public on YouTube (owner decision 2026-12-15); a
    // stored Facebook choice is sent as it is.
    expect(
      settings.toApiJson(
        selectedPlatforms: const {
          SocialPlatform.tiktok,
          SocialPlatform.youtubeShorts,
          SocialPlatform.instagramReels,
          SocialPlatform.facebookReels,
        },
      ),
      {
        'TIKTOK': {'publishMode': 'INBOX_DRAFT'},
        'YOUTUBE_SHORTS': {
          'title': 'คลิปสินค้าใหม่',
          'visibility': 'public',
          'madeForKids': false,
          'containsSyntheticMedia': true,
        },
        'INSTAGRAM_REELS': {'shareToFeed': true},
        'FACEBOOK_REELS': {'publishMode': 'PAGE_DRAFT'},
      },
    );

    expect(
      settings.toApiJson(
        selectedPlatforms: const {SocialPlatform.youtubeShorts},
      ),
      {
        'YOUTUBE_SHORTS': {
          'title': 'คลิปสินค้าใหม่',
          'visibility': 'public',
          'madeForKids': false,
          'containsSyntheticMedia': true,
        },
      },
    );
  });

  group('YouTube without the community-guidelines tick (2026-11-15)', () {
    const answered = PlatformPublishSettings(
      youtubeTitle: 'รีวิวสินค้า',
      youtubeVisibility: YouTubeVisibility.public,
      youtubeMadeForKids: false,
      youtubeContainsSyntheticMedia: false,
    );

    test('the API body carries only title, visibility and the two answers',
        () {
      final body =
          answered.toApiJson(selectedPlatforms: {SocialPlatform.youtubeShorts});
      expect(body['YOUTUBE_SHORTS'], {
        'title': 'รีวิวสินค้า',
        'visibility': 'public',
        'madeForKids': false,
        'containsSyntheticMedia': false,
      });
      expect(body['YOUTUBE_SHORTS'],
          isNot(contains('communityGuidelinesCertified')));
      // Recovery of a completed choice sends the same shape.
      expect(
          answered.toRecoveryApiJson(
              selectedPlatforms: {SocialPlatform.youtubeShorts}),
          body);
    });

    test('only the AI answer is still required after the audience answer', () {
      final unanswered =
          answered.copyWith(youtubeContainsSyntheticMedia: null);
      expect(unanswered.canSubmit(SocialPlatform.youtubeShorts), isFalse);
      expect(unanswered.youtubeValidationMessage,
          'ตอบว่าคลิปนี้มีภาพหรือเสียงที่ทำด้วย AI ให้ดูเหมือนจริงไหม');
      expect(answered.youtubeValidationMessage, isNull);
    });

    test('new drafts no longer store the tick', () {
      final json = answered.toDraftJson();
      expect(json, isNot(contains('youtubeCommunityGuidelinesCertified')));
      expect(PlatformPublishSettings.fromDraftJson(json, strict: true),
          answered);
    });

    test('older drafts that hold the tick still load and ignore it', () {
      for (final strict in [false, true]) {
        for (final oldValue in <Object?>[true, false, null]) {
          final restored = PlatformPublishSettings.fromDraftJson({
            ...answered.toDraftJson(),
            'youtubeCommunityGuidelinesCertified': oldValue,
          }, strict: strict);
          expect(restored, answered, reason: 'tick was $oldValue');
          // A draft that never ticked the box no longer needs to.
          expect(restored.canSubmit(SocialPlatform.youtubeShorts), isTrue);
          expect(restored.toDraftJson(),
              isNot(contains('youtubeCommunityGuidelinesCertified')));
        }
      }
    });
  });

  test('round-trips user choices through local draft json', () {
    const settings = PlatformPublishSettings(
      youtubeTitle: 'Summer collection',
      youtubeVisibility: YouTubeVisibility.unlisted,
      youtubeMadeForKids: true,
      youtubeContainsSyntheticMedia: false,
      instagramShareToFeed: false,
      facebookPublishMode: FacebookPublishMode.publish,
    );

    expect(
      PlatformPublishSettings.fromDraftJson(settings.toDraftJson()),
      settings,
    );
  });

  test('legacy drafts without platform settings receive safe defaults', () {
    final settings = PlatformPublishSettings.fromDraftJson(null);

    expect(settings, const PlatformPublishSettings());
    expect(settings.canSubmit(SocialPlatform.facebookReels), isFalse);
  });

  test('YouTube requires explicit safe publishing answers', () {
    const incomplete = PlatformPublishSettings();
    const complete = PlatformPublishSettings(
      youtubeTitle: 'รีวิวสินค้า',
      youtubeMadeForKids: false,
      youtubeContainsSyntheticMedia: false,
    );

    expect(incomplete.canSubmit(SocialPlatform.youtubeShorts), isFalse);
    expect(complete.canSubmit(SocialPlatform.youtubeShorts), isTrue);
    expect(
      const PlatformPublishSettings(
        youtubeTitle: 'bad <title>',
        youtubeMadeForKids: false,
        youtubeContainsSyntheticMedia: false,
      ).canSubmit(SocialPlatform.youtubeShorts),
      isFalse,
    );
  });

  test('direct TikTok posting remains fail-closed without creator info', () {
    const settings = PlatformPublishSettings(
      tiktokPublishMode: TikTokPublishMode.directPost,
    );

    expect(settings.canSubmit(SocialPlatform.tiktok), isFalse);
    expect(
      () => settings.toApiJson(
        selectedPlatforms: const {SocialPlatform.tiktok},
      ),
      throwsStateError,
    );
  });

  test('copyWith can explicitly clear nullable answers', () {
    const settings = PlatformPublishSettings(
      youtubeMadeForKids: true,
      youtubeContainsSyntheticMedia: false,
      facebookPublishMode: FacebookPublishMode.publish,
    );
    final cleared = settings.copyWith(
      youtubeMadeForKids: null,
      youtubeContainsSyntheticMedia: null,
      facebookPublishMode: null,
    );

    expect(cleared.youtubeMadeForKids, isNull);
    expect(cleared.youtubeContainsSyntheticMedia, isNull);
    expect(cleared.facebookPublishMode, isNull);
  });

  // Owner decision 2026-12-13: every chosen channel's own answers come
  // before the clip; what belongs to the clip and caption waits for review.
  group('answers the channels step needs before the clip', () {
    const tiktokDirect =
        PlatformPublishSettings(tiktokPublishMode: TikTokPublishMode.directPost);
    final revision = 'a' * 64;

    test(
        'TikTok Direct Post needs every answer, agreements included; a draft needs nothing',
        () {
      const draft = PlatformPublishSettings();
      expect(draft.channelStepMessage(SocialPlatform.tiktok), isNull);
      expect(tiktokDirect.channelStepMessage(SocialPlatform.tiktok),
          'เลือกผู้ที่สามารถดูวิดีโอ TikTok');
      final chosen = tiktokDirect.copyWith(
          tiktokPrivacyLevel: TikTokPrivacyLevel.followerOfCreator);
      // Every TikTok answer is given on the channels step (owner decision
      // 2026-12-16), so nothing sends the seller back after the clip.
      expect(chosen.channelStepMessage(SocialPlatform.tiktok),
          'ตรวจสอบบัญชี TikTok และตัวเลือกการโพสต์อีกครั้ง');
      final read = chosen.copyWith(tiktokCreatorInfoRevision: revision);
      expect(read.channelStepMessage(SocialPlatform.tiktok),
          'ยอมรับเงื่อนไขการใช้เพลงของ TikTok ก่อน');
      final agreed = read.copyWith(tiktokMusicUsageConfirmed: true);
      expect(agreed.channelStepMessage(SocialPlatform.tiktok), isNull);
      expect(agreed.channelStepMessage(SocialPlatform.tiktok),
          agreed.tiktokValidationMessage);
    });

    test('TikTok: another brand cannot be promoted to only me', () {
      final settings = tiktokDirect.copyWith(
          tiktokPrivacyLevel: TikTokPrivacyLevel.selfOnly,
          tiktokCreatorInfoRevision: revision,
          tiktokMusicUsageConfirmed: true,
          tiktokBrandContentToggle: true);
      expect(settings.channelStepMessage(SocialPlatform.tiktok),
          'ถ้าเลือก “โปรโมตแบรนด์ของบุคคลอื่น” จะตั้งเป็นเฉพาะฉันไม่ได้');
    });

    test('YouTube needs its two answers but not the title from the caption',
        () {
      const unanswered = PlatformPublishSettings();
      expect(unanswered.channelStepMessage(SocialPlatform.youtubeShorts),
          'ระบุว่าวิดีโอ YouTube ทำมาเพื่อเด็กหรือไม่');
      final kids = unanswered.copyWith(youtubeMadeForKids: false);
      expect(kids.channelStepMessage(SocialPlatform.youtubeShorts),
          'ตอบว่าคลิปนี้มีภาพหรือเสียงที่ทำด้วย AI ให้ดูเหมือนจริงไหม');
      final answered = kids.copyWith(youtubeContainsSyntheticMedia: false);
      expect(answered.channelStepMessage(SocialPlatform.youtubeShorts), isNull);
      // The automatic title comes from the caption, checked at review.
      expect(answered.canSubmit(SocialPlatform.youtubeShorts), isFalse);
    });

    test('YouTube: a typed title must already be a valid title', () {
      final settings = const PlatformPublishSettings(
              youtubeMadeForKids: false, youtubeContainsSyntheticMedia: false)
          .copyWith(youtubeTitle: 'a <b>');
      expect(settings.channelStepMessage(SocialPlatform.youtubeShorts),
          'ชื่อ YouTube ต้องไม่เกิน 100 ตัวอักษร และห้ามมี < หรือ >');
    });

    test('Facebook needs publish or Page draft', () {
      const unanswered = PlatformPublishSettings();
      expect(unanswered.channelStepMessage(SocialPlatform.facebookReels),
          'เลือกว่าจะเผยแพร่หรือเก็บเป็นร่างบนเพจก่อน');
      expect(
          unanswered
              .copyWith(facebookPublishMode: FacebookPublishMode.publish)
              .channelStepMessage(SocialPlatform.facebookReels),
          isNull);
    });

    test('Instagram and Threads have nothing that must be answered', () {
      const settings = PlatformPublishSettings();
      expect(settings.channelStepMessage(SocialPlatform.instagramReels), isNull);
      expect(settings.channelStepMessage(SocialPlatform.threads), isNull);
    });

    test('a channel answered for the full check passes the channels step', () {
      final settings = PlatformPublishSettings(
          tiktokPublishMode: TikTokPublishMode.directPost,
          tiktokPrivacyLevel: TikTokPrivacyLevel.publicToEveryone,
          tiktokCreatorInfoRevision: revision,
          tiktokMusicUsageConfirmed: true,
          youtubeTitle: 'Title',
          youtubeMadeForKids: false,
          youtubeContainsSyntheticMedia: true,
          facebookPublishMode: FacebookPublishMode.pageDraft);
      for (final platform in [
        SocialPlatform.tiktok,
        SocialPlatform.youtubeShorts,
        SocialPlatform.instagramReels,
        SocialPlatform.facebookReels,
        SocialPlatform.threads,
      ]) {
        expect(settings.channelStepMessage(platform), isNull,
            reason: platform.apiValue);
      }
    });
  });
}
