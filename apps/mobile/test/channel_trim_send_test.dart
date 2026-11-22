import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/channel_trim.dart';
import 'package:postdee_mobile/features/uploader/channel_trim_send.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_media_identity.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';

const _tiktok = SocialPlatform.tiktok;
const _shorts = SocialPlatform.youtubeShorts;
const _instagram = SocialPlatform.instagramReels;
const _facebook = SocialPlatform.facebookReels;
const _source =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

final _fbRange = ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 89.5);
final _laterRange =
    ChannelTrimRange.snapped(startSeconds: 30, endSeconds: 119.5);

PublishDraftUploadedVideo _video(String key,
        {ChannelTrimRange? range, bool tikTok = false}) =>
    PublishDraftUploadedVideo(
      videoS3Key: key,
      range: range,
      videoPreparationPolicy: tikTok ? tikTokVideoPreparationPolicy : null,
      videoDurationSeconds: range?.durationSeconds ?? 252,
    );

void main() {
  group('trimmed fingerprint', () {
    test('is the source fingerprint plus the range in microseconds', () {
      final expected = sha256
          .convert(utf8.encode(
              jsonEncode(['postdee-trimmed-media-v1', _source, 0, 89500000])))
          .toString();
      expect(
          trimmedMediaContentFingerprint(
              sourceFingerprint: _source, range: _fbRange),
          expected);
    });

    test('differs per range and from the source', () {
      final fb = trimmedMediaContentFingerprint(
          sourceFingerprint: _source, range: _fbRange);
      final later = trimmedMediaContentFingerprint(
          sourceFingerprint: _source, range: _laterRange);
      expect(fb, isNot(later));
      expect(fb, isNot(_source));
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(fb), isTrue);
      // Equal ranges read back from a draft give the same identity.
      expect(
          trimmedMediaContentFingerprint(
              sourceFingerprint: _source,
              range: ChannelTrimRange.fromJson(_fbRange.toJson())!),
          fb);
    });
  });

  group('file assignment', () {
    test('untrimmed channels share the whole clip, equal ranges one cut', () {
      final assignment = assignChannelTrimFiles(
        platforms: {_tiktok, _shorts, _facebook},
        ranges: {_shorts: _fbRange, _facebook: _fbRange},
      );
      expect(assignment.reused, isEmpty);
      expect(assignment.needed, hasLength(2));
      expect(assignment.needed.first.range, isNull);
      expect(assignment.needed.first.platforms, {_tiktok});
      expect(assignment.needed.first.needsTikTokPreparation, isTrue);
      expect(assignment.needed.last.range, _fbRange);
      expect(assignment.needed.last.platforms, {_shorts, _facebook});
      expect(assignment.needed.last.needsTikTokPreparation, isFalse);
    });

    test('every channel trimmed needs no whole clip', () {
      final assignment = assignChannelTrimFiles(
        platforms: {_facebook},
        ranges: {_facebook: _fbRange},
      );
      expect(assignment.needed.single.range, _fbRange);
      expect(assignment.needed.single.platforms, {_facebook});
    });

    test('a receipt file is reused only for the same range and preparation',
        () {
      final receipt = PublishDraftUploadedMedia.fromVideos(
        mediaContentFingerprint: _source,
        videos: [
          _video('uploads/whole.mp4'),
          _video('uploads/fb.mp4', range: _fbRange),
        ],
      );
      final assignment = assignChannelTrimFiles(
        platforms: {_tiktok, _instagram, _facebook, _shorts},
        ranges: {_facebook: _fbRange, _shorts: _laterRange},
        receipt: receipt,
      );
      // Instagram takes the unprepared whole clip; TikTok needs its own
      // prepared copy; Shorts has a range nothing was uploaded for.
      expect(assignment.reused.keys, {_instagram, _facebook});
      expect(assignment.reused[_instagram]!.videoS3Key, 'uploads/whole.mp4');
      expect(assignment.reused[_facebook]!.videoS3Key, 'uploads/fb.mp4');
      expect(assignment.needed.map((need) => need.range), [null, _laterRange]);
      expect(assignment.needed.first.platforms, {_tiktok});
    });

    test('a channel keeps the file of its earlier attempt', () {
      final receipt = PublishDraftUploadedMedia.fromVideos(
        mediaContentFingerprint: _source,
        videos: [
          _video('uploads/fb.mp4', range: _fbRange),
          _video('uploads/fb-tiktok.mp4', range: _fbRange, tikTok: true),
        ],
      );
      final assignment = assignChannelTrimFiles(
        platforms: {_tiktok, _facebook},
        ranges: {_tiktok: _fbRange, _facebook: _fbRange},
        receipt: receipt,
      );
      expect(assignment.needed, isEmpty);
      expect(assignment.reused[_facebook]!.videoS3Key, 'uploads/fb.mp4');
      expect(assignment.reused[_tiktok]!.videoS3Key, 'uploads/fb-tiktok.mp4');
    });
  });

  test('a shared cut must fit the strictest channel', () {
    final bounds = channelTrimSegmentBounds([
      platformVideoDurationRule(_facebook)!,
      platformVideoDurationRule(_shorts)!,
      platformVideoDurationRule(_tiktok)!,
    ]);
    expect(bounds.minimumSeconds, 3);
    expect(bounds.maximumSeconds, 90);
    expect(() => channelTrimSegmentBounds(const []), throwsArgumentError);
  });

  test('a trimmed post carries its own key, fingerprint and cover time', () {
    final whole = channelTrimPostMedia(
        video: _video('uploads/whole.mp4'),
        sourceFingerprint: _source,
        coverFrameTimeMs: 40000);
    expect(whole.videoS3Key, 'uploads/whole.mp4');
    expect(whole.mediaContentFingerprint, _source);
    expect(whole.coverFrameTimeMs, 40000);

    final part = channelTrimPostMedia(
        video: _video('uploads/later.mp4', range: _laterRange),
        sourceFingerprint: _source,
        coverFrameTimeMs: 40000);
    expect(part.videoS3Key, 'uploads/later.mp4');
    expect(
        part.mediaContentFingerprint,
        trimmedMediaContentFingerprint(
            sourceFingerprint: _source, range: _laterRange));
    expect(part.coverFrameTimeMs, 10000);
  });

  group('receipt', () {
    test('a receipt without trims describes one whole-clip file', () {
      const receipt = PublishDraftUploadedMedia(
          mediaContentFingerprint: _source, videoS3Key: 'uploads/whole.mp4');
      expect(receipt.hasTrimmedVideos, isFalse);
      expect(receipt.videos.single.videoS3Key, 'uploads/whole.mp4');
      expect(receipt.videos.single.range, isNull);
    });

    test('the first file is the primary and later files are appended', () {
      final receipt = PublishDraftUploadedMedia.fromVideos(
        mediaContentFingerprint: _source,
        coverImageS3Key: 'uploads/cover.jpg',
        videos: [_video('uploads/fb.mp4', range: _fbRange)],
      );
      expect(receipt.videoS3Key, 'uploads/fb.mp4');
      expect(receipt.videoRange, _fbRange);
      expect(receipt.hasTrimmedVideos, isTrue);
      final extended = receipt.withVideos([_video('uploads/whole.mp4')]);
      expect(extended.mediaContentFingerprint, _source);
      expect(extended.coverImageS3Key, 'uploads/cover.jpg');
      expect(extended.videos.map((video) => video.videoS3Key),
          ['uploads/fb.mp4', 'uploads/whole.mp4']);
      expect(
          () => PublishDraftUploadedMedia.fromVideos(
              mediaContentFingerprint: _source, videos: const []),
          throwsArgumentError);
    });
  });
}
