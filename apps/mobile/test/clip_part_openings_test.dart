import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/clip_group_caption_context.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/clip_group_part_numbers.dart';
import 'package:postdee_mobile/features/uploader/clip_part_openings.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';

const _facebook = 'FACEBOOK_REELS';
const _youtube = 'YOUTUBE_SHORTS';
const _threads = 'THREADS';

/// Facebook Reels and Threads in two parts of a 4-minute clip, YouTube the
/// whole clip.
ClipGroupDraft _group({Map<String, ClipPartOpening> openings = const {}}) {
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
      item('part-1', 0, 0, 120, {_facebook, _threads}),
      item('part-2', 1, 120, 240, {_facebook, _threads}),
      item('whole', 2, 0, 240, {_youtube}),
    ],
    createdAt: at,
    updatedAt: at,
    captionContext:
        const ClipGroupCaptionContext(aiGuidance: '', captionLanguage: 'th'),
    partOpenings: openings,
  );
}

ClipGroupItem _item(ClipGroupDraft group, String id) =>
    group.items.singleWhere((item) => item.draftId == id);

const _line = ClipPartOpening(
    text: 'บอสเริ่มป้องกันสูงขึ้น', sourceStartSeconds: 120, sourceEndSeconds: 240);

void main() {
  group('captions', () {
    test('the line follows the number, then the shared caption', () {
      final group = _group(openings: {'part-2': _line});
      final numbering = ClipPartNumbering.forItem(group, _item(group, 'part-2'));
      expect(numbering.opening, 'บอสเริ่มป้องกันสูงขึ้น');
      // How builds before 2026-12-11 sent it; read only to find a part
      // they sent.
      expect(numbering.caption(SocialPlatform.facebookReels, 'เก้าหาง #เกม'),
          '(ตอน 2/2) บอสเริ่มป้องกันสูงขึ้น\nเก้าหาง #เกม');
    });

    test('a part without a line, or a whole clip, is as before', () {
      final group = _group(openings: {'part-2': _line});
      expect(
          ClipPartNumbering.forItem(group, _item(group, 'part-1'))
              .caption(SocialPlatform.facebookReels, 'เก้าหาง'),
          '(ตอน 1/2) เก้าหาง');
      expect(
          ClipPartNumbering.forItem(group, _item(group, 'whole'))
              .caption(SocialPlatform.youtubeShorts, 'เก้าหาง'),
          'เก้าหาง');
    });

    test('a line written for other times is not used', () {
      final group = _group(openings: {
        'part-2': const ClipPartOpening(
            text: 'old', sourceStartSeconds: 100, sourceEndSeconds: 240),
      });
      expect(group.partOpeningFor(_item(group, 'part-2')), isNull);
      expect(
          ClipPartNumbering.forItem(group, _item(group, 'part-2'))
              .caption(SocialPlatform.facebookReels, 'เก้าหาง'),
          '(ตอน 2/2) เก้าหาง');
    });

    test('the composer\'s live lines replace the saved ones', () {
      final group = _group(openings: {'part-2': _line});
      final numbering = ClipPartNumbering.forItem(group, _item(group, 'part-2'),
          openings: {'part-2': '  ไลน์ใหม่  '});
      expect(numbering.opening, 'ไลน์ใหม่');
      expect(
          ClipPartNumbering.forItem(group, _item(group, 'part-2'),
                  openings: const {})
              .opening,
          isNull);
    });

    test('the line is left out when the caption already starts with it', () {
      final group = _group(openings: {'part-2': _line});
      expect(
          ClipPartNumbering.forItem(group, _item(group, 'part-2')).caption(
              SocialPlatform.facebookReels, 'บอสเริ่มป้องกันสูงขึ้น\nเก้าหาง'),
          '(ตอน 2/2) บอสเริ่มป้องกันสูงขึ้น\nเก้าหาง');
    });

    test('past a channel\'s limit only the number goes, then nothing', () {
      final group = _group(openings: {'part-2': _line});
      final numbering = ClipPartNumbering.forItem(group, _item(group, 'part-2'));
      final nearlyFull = 'ก' * 485;
      expect(numbering.caption(SocialPlatform.threads, nearlyFull),
          '(ตอน 2/2) $nearlyFull');
      final full = 'ก' * 495;
      expect(numbering.caption(SocialPlatform.threads, full), full);
    });

    test('sent settings carry the line; the YouTube title gets only numbers',
        () {
      final group = _group(openings: {'part-2': _line});
      final settings = ClipPartNumbering.forItem(group, _item(group, 'part-2'))
          .apply(const PlatformPublishSettings(),
              caption: 'เก้าหาง',
              platforms: const [SocialPlatform.facebookReels]);
      expect(settings.platformCaptions[SocialPlatform.facebookReels],
          '(ตอน 2/2) บอสเริ่มป้องกันสูงขึ้น\nเก้าหาง');
    });

    // Since 2026-12-11 a part's separate caption starts with "EP 2" (unless
    // the seller's memory turned it off) and its line, on the first line,
    // where the seller may change or delete them.
    test('with separate captions EP and the line are the first line', () {
      final group = _group(openings: {'part-2': _line});
      final numbering = ClipPartNumbering.forItem(group, _item(group, 'part-2'));
      final opened = numbering.withOpening(
          SocialPlatform.facebookReels, 'เก้าหาง',
          episode: true);
      expect(opened, 'EP 2 บอสเริ่มป้องกันสูงขึ้น\nเก้าหาง');
      expect(
          numbering.withOpening(SocialPlatform.facebookReels, opened,
              episode: true),
          opened);
      expect(numbering.withOpening(SocialPlatform.facebookReels, 'เก้าหาง'),
          'บอสเริ่มป้องกันสูงขึ้น\nเก้าหาง');
      // Reading a part back finds the channel's caption under any of them.
      for (final text in [
        opened,
        'บอสเริ่มป้องกันสูงขึ้น\nเก้าหาง',
        'EP 2\nเก้าหาง',
        'เก้าหาง',
      ]) {
        expect(numbering.withoutOpening(SocialPlatform.facebookReels, text),
            'เก้าหาง');
      }
      // A part without a line gets EP alone; a channel that gets the whole
      // clip, or an empty text, gets nothing.
      final first = ClipPartNumbering.forItem(group, _item(group, 'part-1'));
      expect(
          first.withOpening(SocialPlatform.facebookReels, 'เก้าหาง',
              episode: true),
          'EP 1\nเก้าหาง');
      expect(first.withOpening(SocialPlatform.facebookReels, 'เก้าหาง'),
          'เก้าหาง');
      expect(
          numbering.withOpening(SocialPlatform.youtubeShorts, 'เก้าหาง',
              episode: true),
          'เก้าหาง');
      expect(
          numbering.withOpening(SocialPlatform.facebookReels, '',
              episode: true),
          '');
      // Past the channel's limit the text stays as it is.
      final full = 'ก' * 480;
      expect(
          numbering.withOpening(SocialPlatform.threads, full, episode: true),
          full);
    });

    test('builds before 2026-12-11 sent separate captions with the number',
        () {
      final group = _group(openings: {'part-2': _line});
      final settings = ClipPartNumbering.forItem(group, _item(group, 'part-2'))
          .apply(
              const PlatformPublishSettings(
                  usePlatformCaptions: true,
                  platformCaptions: {
                    SocialPlatform.facebookReels: 'เปิดเรื่องเอง\nเก้าหาง',
                  }),
              caption: 'เก้าหาง',
              platforms: const [SocialPlatform.facebookReels]);
      expect(settings.platformCaptions[SocialPlatform.facebookReels],
          '(ตอน 2/2) เปิดเรื่องเอง\nเก้าหาง');
    });

    test('numbers off means no line either', () {
      final group = _group(openings: {'part-2': _line});
      expect(
          ClipPartNumbering.forItem(group, _item(group, 'part-2'),
                  enabled: false)
              .caption(SocialPlatform.facebookReels, 'เก้าหาง'),
          'เก้าหาง');
    });
  });

  group('saved set', () {
    test('keeps its lines with their times', () {
      final group = _group(openings: {'part-2': _line});
      final json = group.toJson();
      expect((json['partOpenings'] as Map)['part-2'], {
        'text': 'บอสเริ่มป้องกันสูงขึ้น',
        'sourceStartSeconds': 120.0,
        'sourceEndSeconds': 240.0,
      });
      final read = ClipGroupDraft.fromJson(
          Map<String, dynamic>.from(json)..['partOpenings'] = {
            'part-2': Map<String, dynamic>.from(_line.toJson()),
          });
      expect(read.partOpenings, {'part-2': _line});
    });

    test('a set without lines writes none and an older set reads as none',
        () {
      final json = _group().toJson();
      expect(json.containsKey('partOpenings'), isFalse);
      expect(ClipGroupDraft.fromJson(json).partOpenings, isEmpty);
    });

    test('a malformed line is refused', () {
      final json = _group().toJson()
        ..['partOpenings'] = {
          'part-2': {'text': 3, 'sourceStartSeconds': 0, 'sourceEndSeconds': 1}
        };
      expect(() => ClipGroupDraft.fromJson(json), throwsFormatException);
      expect(
          () => ClipGroupDraft.fromJson(_group().toJson()
            ..['partOpenings'] = ['not a map']),
          throwsFormatException);
    });
  });

  group('AI request and answer', () {
    test('parts and frame seconds are sent only with two or more parts', () {
      const parts = [
        RealClipCaptionPart(id: 'p1', startSeconds: 0, endSeconds: 120),
        RealClipCaptionPart(id: 'p2', startSeconds: 120, endSeconds: 240),
      ];
      final json = const GenerateRealClipCaptionRequest(
        audioS3Key: 'audio.m4a',
        selectedFrameKeys: ['f1', 'f2'],
        parts: parts,
        selectedFrameSeconds: [1, 121.5],
      ).toJson();
      expect(json['parts'], [
        {'id': 'p1', 'startSeconds': 0.0, 'endSeconds': 120.0},
        {'id': 'p2', 'startSeconds': 120.0, 'endSeconds': 240.0},
      ]);
      expect(json['selectedFrameSeconds'], [1, 121.5]);
      final mismatched = const GenerateRealClipCaptionRequest(
        audioS3Key: 'audio.m4a',
        selectedFrameKeys: ['f1', 'f2'],
        parts: parts,
        selectedFrameSeconds: [1],
      ).toJson();
      expect(mismatched.containsKey('selectedFrameSeconds'), isFalse);
      final single = const GenerateRealClipCaptionRequest(
        audioS3Key: 'audio.m4a',
        parts: [RealClipCaptionPart(id: 'p1', startSeconds: 0, endSeconds: 1)],
      ).toJson();
      expect(single.containsKey('parts'), isFalse);
    });

    test('only usable lines are read from the answer', () {
      expect(
          readAiPartOpenings({
            'p1': '  The boss   fight starts ',
            'p2': '#tag line',
            'p3': 'x' * 81,
            'p4': '',
            'part5': 'bad id',
            'p6': 6,
          }),
          {'p1': 'The boss fight starts'});
      expect(readAiPartOpenings(null), isEmpty);
      expect(readAiPartOpenings(['p1']), isEmpty);
    });
  });
}
