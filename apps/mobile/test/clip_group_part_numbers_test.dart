import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/clip_group_caption_context.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/clip_group_part_numbers.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';

const _facebook = 'FACEBOOK_REELS';
const _youtube = 'YOUTUBE_SHORTS';
const _tiktok = 'TIKTOK';

/// The owner's screenshots (2026-12-10): one 4-minute clip, Facebook Reels in
/// three parts, YouTube Shorts in two, TikTok the whole clip. Items are saved
/// out of source order on purpose: numbers follow the clip, not the list.
ClipGroupDraft _group({String language = 'auto', bool numbers = true}) {
  ClipGroupItem item(String id, int index, double start, double end,
          Set<String> platforms) =>
      ClipGroupItem(
          draftId: id,
          index: index,
          sourceStartSeconds: start,
          sourceEndSeconds: end,
          platformApiValues: platforms);
  final at = DateTime.utc(2026, 12, 10);
  return ClipGroupDraft(
    id: 'group',
    ownerUserId: 'owner',
    sourceDraftId: 'source',
    title: 'NARUTO',
    sharedCaption: 'shared',
    deliveryMode: ClipGroupDeliveryMode.immediate,
    items: [
      item('fb-3', 0, 180, 240, {_facebook}),
      item('fb-1', 1, 0, 90, {_facebook}),
      item('fb-2', 2, 90, 180, {_facebook}),
      item('yt-1', 3, 0, 179, {_youtube}),
      item('yt-2', 4, 179, 240, {_youtube}),
      item('tt', 5, 0, 240, {_tiktok}),
    ],
    createdAt: at,
    updatedAt: at,
    captionContext:
        ClipGroupCaptionContext(aiGuidance: '', captionLanguage: language),
    numberPartsInCaptions: numbers,
  );
}

ClipGroupItem _item(ClipGroupDraft group, String id) =>
    group.items.singleWhere((item) => item.draftId == id);

const _thai = 'NARUTO: Ninjas Assemble เก้าหางป้องกันสูง\n\n'
    '#NARUTONinjasAssemble #เกมมือถือ';

void main() {
  group('numbers', () {
    test('count each channel\'s own parts in source order', () {
      final group = _group();
      expect(clipGroupPartNumber(group, _item(group, 'fb-1'), _facebook),
          const ClipPartNumber(1, 3));
      expect(clipGroupPartNumber(group, _item(group, 'fb-2'), _facebook),
          const ClipPartNumber(2, 3));
      expect(clipGroupPartNumber(group, _item(group, 'fb-3'), _facebook),
          const ClipPartNumber(3, 3));
      expect(clipGroupPartNumber(group, _item(group, 'yt-2'), _youtube),
          const ClipPartNumber(2, 2));
    });

    test('a channel that gets the whole clip alone has no number', () {
      final group = _group();
      expect(clipGroupPartNumber(group, _item(group, 'tt'), _tiktok), isNull);
      expect(ClipPartNumbering.forItem(group, _item(group, 'tt')).isEmpty,
          isTrue);
    });

    test('a set with numbers turned off has none', () {
      final group = _group(numbers: false);
      expect(ClipPartNumbering.forItem(group, _item(group, 'fb-1')).isEmpty,
          isTrue);
      expect(
          ClipPartNumbering.forItem(group, _item(group, 'fb-1'), enabled: true)
              .parts,
          {SocialPlatform.facebookReels: const ClipPartNumber(1, 3)});
    });
  });

  group('markers', () {
    test('use the caption language word, or the bare number', () {
      const part = ClipPartNumber(1, 3);
      expect(clipPartMarker(part, language: 'th'), '(ตอน 1/3)');
      expect(clipPartMarker(part, language: 'en'), '(Part 1/3)');
      expect(clipPartMarker(part, language: 'fil'), '(Part 1/3)');
      expect(clipPartMarker(part, language: 'vi'), '(Phần 1/3)');
      expect(clipPartMarker(part, language: 'ja'), '(パート1/3)');
      expect(clipPartMarker(part, language: 'es'), '(Parte 1/3)');
      expect(clipPartMarker(part, language: 'pt'), '(Parte 1/3)');
      expect(clipPartMarker(part, language: 'ar'), '(1/3)');
      expect(clipPartMarker(part), '(1/3)');
    });

    test('an Automatic caption is read by its letters', () {
      expect(captionScriptLanguage(_thai), 'th');
      expect(captionScriptLanguage('東京のカフェ #京都カフェ'), 'ja');
      expect(captionScriptLanguage('Áo sơ mi linen mặc mát'), 'vi');
      expect(captionScriptLanguage('ລາຄາດີ'), 'lo');
      expect(captionScriptLanguage('Great shirt for summer #linen'), isNull);
      // Portuguese accents are not Vietnamese.
      expect(captionScriptLanguage('Você vai amar esta camisa'), isNull);
    });
  });

  group('captions', () {
    test('an Automatic Thai caption starts with "(ตอน 1/3)"', () {
      final group = _group();
      final numbers = ClipPartNumbering.forItem(group, _item(group, 'fb-1'));
      expect(numbers.caption(SocialPlatform.facebookReels, _thai),
          '(ตอน 1/3) $_thai');
      expect(numbers.prefixFor(SocialPlatform.facebookReels, _thai),
          '(ตอน 1/3) ');
    });

    test('a chosen caption language wins over the letters', () {
      final group = _group(language: 'en');
      final numbers = ClipPartNumbering.forItem(group, _item(group, 'fb-2'));
      expect(numbers.caption(SocialPlatform.facebookReels, _thai),
          '(Part 2/3) $_thai');
    });

    test('is left alone when empty, already numbered, or too long', () {
      final group = _group(language: 'th');
      final numbers = ClipPartNumbering.forItem(group, _item(group, 'fb-1'));
      expect(numbers.caption(SocialPlatform.facebookReels, '   '), '   ');
      expect(numbers.caption(SocialPlatform.facebookReels, 'EP 1/3 บอสเก้าหาง'),
          'EP 1/3 บอสเก้าหาง');
      expect(numbers.prefixFor(SocialPlatform.facebookReels, 'EP 1/3 บอส'),
          isNull);
      // A channel this part does not number keeps its text.
      expect(numbers.caption(SocialPlatform.threads, _thai), _thai);
      // Instagram allows 2,200 characters: the number must not push past it.
      final instagramGroup = ClipGroupDraft.fromJson({
        ..._group(language: 'th').toJson(),
        'items': [
          for (final item in _group().items)
            {...item.toJson(), 'platformApiValues': ['INSTAGRAM_REELS']},
        ],
      });
      // The first saved item starts last in the clip: part 6 of 6.
      final instagram = ClipPartNumbering.forItem(
          instagramGroup, instagramGroup.items.first);
      final full = 'ก' * 2200;
      expect(instagram.caption(SocialPlatform.instagramReels, full), full);
      expect(instagram.caption(SocialPlatform.instagramReels, 'ก' * 2180),
          startsWith('(ตอน 6/6) '));
    });

    test('the YouTube title gets the number in its caption\'s language', () {
      final group = _group();
      final numbers = ClipPartNumbering.forItem(group, _item(group, 'yt-1'));
      expect(
          numbers.youtubeTitle('NARUTO: Ninjas Assemble', description: _thai),
          '(ตอน 1/2) NARUTO: Ninjas Assemble');
      expect(numbers.youtubeTitle('NARUTO: Ninjas Assemble'),
          '(1/2) NARUTO: Ninjas Assemble');
      final long = 'N' * 95;
      expect(numbers.youtubeTitle(long, description: _thai), long);
    });
  });

  group('settings a part is sent with', () {
    test('write every channel out and number the shared caption', () {
      final group = _group();
      final numbers = ClipPartNumbering.forItem(group, _item(group, 'yt-2'));
      final sent = numbers.apply(
          const PlatformPublishSettings(
              youtubeAiTitle: 'Nine-tails boss fight',
              youtubeMadeForKids: false,
              youtubeContainsSyntheticMedia: false),
          caption: _thai,
          platforms: {SocialPlatform.youtubeShorts});
      expect(sent.usePlatformCaptions, isTrue);
      expect(sent.platformCaptions[SocialPlatform.youtubeShorts],
          '(ตอน 2/2) $_thai');
      expect(sent.youtubeTitle, '(ตอน 2/2) Nine-tails boss fight');
      // Sending twice gives the same text, so a lost answer can be looked up.
      expect(
          numbers
              .apply(sent, caption: _thai, platforms: {
                SocialPlatform.youtubeShorts
              })
              .toDraftJson(),
          sent.toDraftJson());
    });

    test('keep per-channel captions, numbering only numbered channels', () {
      final at = DateTime.utc(2026, 12, 10);
      final group = ClipGroupDraft(
        id: 'group',
        ownerUserId: 'owner',
        sourceDraftId: 'source',
        title: 'Set',
        sharedCaption: 'shared',
        deliveryMode: ClipGroupDeliveryMode.immediate,
        items: [
          ClipGroupItem(
              draftId: 'a',
              index: 0,
              sourceStartSeconds: 0,
              sourceEndSeconds: 60,
              platformApiValues: const {_facebook, _tiktok}),
          ClipGroupItem(
              draftId: 'b',
              index: 1,
              sourceStartSeconds: 60,
              sourceEndSeconds: 120,
              platformApiValues: const {_facebook}),
        ],
        createdAt: at,
        updatedAt: at,
      );
      final sent = ClipPartNumbering.forItem(group, group.items.first).apply(
          const PlatformPublishSettings(
              usePlatformCaptions: true,
              platformCaptions: {
                SocialPlatform.facebookReels: 'Facebook text',
                SocialPlatform.tiktok: 'TikTok text',
              }),
          caption: 'shared',
          platforms: {SocialPlatform.facebookReels, SocialPlatform.tiktok});
      expect(sent.platformCaptions, {
        SocialPlatform.facebookReels: '(1/2) Facebook text',
        SocialPlatform.tiktok: 'TikTok text',
      });
    });

    test('are unchanged for a part without numbers', () {
      const settings = PlatformPublishSettings();
      final group = _group();
      expect(
          identical(
              ClipPartNumbering.forItem(group, _item(group, 'tt')).apply(
                  settings,
                  caption: _thai,
                  platforms: {SocialPlatform.tiktok}),
              settings),
          isTrue);
      expect(
          identical(
              ClipPartNumbering.none.apply(settings,
                  caption: _thai, platforms: {SocialPlatform.facebookReels}),
              settings),
          isTrue);
    });
  });

  group('saved set', () {
    test('keeps "off" and reads older sets as on', () {
      final on = _group();
      expect(on.toJson().containsKey('numberPartsInCaptions'), isFalse);
      expect(ClipGroupDraft.fromJson(on.toJson()).numberPartsInCaptions,
          isTrue);
      final off = on.copyWith(numberPartsInCaptions: false);
      expect(off.toJson()['numberPartsInCaptions'], isFalse);
      expect(ClipGroupDraft.fromJson(off.toJson()).numberPartsInCaptions,
          isFalse);
      expect(
          () => ClipGroupDraft.fromJson(
              {...on.toJson(), 'numberPartsInCaptions': 'no'}),
          throwsFormatException);
    });
  });
}
