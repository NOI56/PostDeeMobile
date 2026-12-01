import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/channel_trim.dart';
import 'package:postdee_mobile/features/uploader/channel_trim_send.dart';
import 'package:postdee_mobile/features/uploader/clip_segmenter.dart';
import 'package:postdee_mobile/features/uploader/fast_clip_segmenter.dart';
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

/// A clip as the publish probe reads it: [seconds] long, [fps] on average
/// and [realFps] as its stream rate, at [videoBitRate] with AAC sound.
PublishMediaMetadata _clip({
  double seconds = 700,
  int width = 1080,
  int height = 1920,
  double fps = 30,
  double? realFps,
  int videoBitRate = 4000000,
  String? colorTransfer,
}) =>
    PublishMediaMetadata(
      durationSeconds: seconds,
      width: width,
      height: height,
      sizeBytes: ((videoBitRate + 192000) * seconds / 8).round(),
      hasAudio: true,
      videoCodec: 'h264',
      audioCodec: 'aac',
      fps: fps,
      realFps: realFps ?? fps,
      sampleRate: 48000,
      channels: 2,
      container: 'mov,mp4,m4a,3gp,3g2,mj2',
      videoBitRate: videoBitRate,
      colorTransfer: colorTransfer,
    );

ChannelTrimCutPlan _cutPlan(PublishMediaMetadata? clip,
        Map<ChannelTrimRange, Set<SocialPlatform>> cuts) =>
    ChannelTrimCutPlan(
      cuts: [
        for (final cut in cuts.entries)
          ChannelTrimSendFile(range: cut.key, platforms: cut.value),
      ],
      ruleFor: (platform) => platformVideoDurationRule(platform)!,
      source: clip,
      displayWidth: clip?.width,
      displayHeight: clip?.height,
    );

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

  group('cutting a send\'s parts', () {
    final tikTokRange =
        ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 599.5);
    final shortsRange =
        ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 179.5);

    test('ranges stay exact within every channel of the part', () {
      final plan = _cutPlan(_clip(), {
        _laterRange: {_facebook, _shorts},
        tikTokRange: {_tiktok},
      });
      expect(plan.ranges.map((range) => range.index), [0, 1]);
      final shared = plan.ranges.first;
      expect([shared.startSeconds, shared.endSeconds], [30, 119.5]);
      expect([shared.minimumDurationSeconds, shared.maximumDurationSeconds],
          [3, 90]);
      // A chosen start is never moved to a keyframe.
      expect(shared.keyframeSnapSeconds, 0);
      expect(plan.ranges.last.maximumDurationSeconds, 600);
    });

    test(
        'a TikTok part from a constant-rate clip may be copied, never made '
        'on the hardware', () {
      // TikTok takes the copy as it is; a hardware part keeps the clip's
      // own timing and would be encoded again for TikTok.
      final range = _cutPlan(_clip(), {
        tikTokRange: {_tiktok}
      }).ranges.single;
      expect(range.copyAllowed, isTrue);
      expect(range.hardwareAllowed, isFalse);
    });

    test("a TikTok part from a variable-rate clip stays FFmpeg's", () {
      // A phone recording: 29.6 FPS on average against a 30 FPS stream.
      final range = _cutPlan(_clip(fps: 29.6, realFps: 30), {
        tikTokRange: {_tiktok}
      }).ranges.single;
      expect(range.copyAllowed, isFalse);
      expect(range.hardwareAllowed, isFalse);
    });

    test(
        'a Facebook part from a variable-rate phone recording takes the '
        'fast engine', () {
      final range =
          _cutPlan(_clip(fps: 59.4, realFps: 60, videoBitRate: 16000000), {
        _fbRange: {_facebook}
      }).ranges.single;
      expect(range.copyAllowed, isTrue);
      expect(range.hardwareAllowed, isTrue);
    });

    test("a Facebook part above Facebook's 60 FPS stays FFmpeg's", () {
      final range = _cutPlan(_clip(fps: 60.3), {
        _fbRange: {_facebook}
      }).ranges.single;
      expect(range.copyAllowed, isFalse);
      expect(range.hardwareAllowed, isFalse);
    });

    test('an Instagram part whose copy would pass 300 MB is not copied', () {
      // Copied at 16 Mbps the part needs Instagram's own copy; made at the
      // encode rate it does not.
      final range = _cutPlan(_clip(seconds: 200, videoBitRate: 16000000), {
        shortsRange: {_instagram}
      }).ranges.single;
      expect(range.copyAllowed, isFalse);
      expect(range.hardwareAllowed, isTrue);
    });

    test('a copy too large to upload is not tried', () {
      final range = _cutPlan(_clip(seconds: 200, videoBitRate: 24000000), {
        shortsRange: {_shorts}
      }).ranges.single;
      expect(range.copyAllowed, isFalse);
      expect(range.hardwareAllowed, isTrue);
    });

    test('a landscape Shorts part needs its padded copy either way', () {
      final range = _cutPlan(_clip(width: 1920, height: 1080), {
        shortsRange: {_shorts}
      }).ranges.single;
      expect(range.copyAllowed, isTrue);
      expect(range.hardwareAllowed, isTrue);
    });

    test("an HDR or unread clip keeps every part FFmpeg's", () {
      for (final clip in [_clip(colorTransfer: 'smpte2084'), null]) {
        final plan = _cutPlan(clip, {
          _fbRange: {_facebook},
          tikTokRange: {_tiktok},
        });
        for (final range in plan.ranges) {
          expect(range.copyAllowed, isFalse);
          expect(range.hardwareAllowed, isFalse);
        }
      }
      final unread = _cutPlan(null, {
        _fbRange: {_facebook}
      });
      expect(unread.acceptsFastPart(unread.ranges.single, _clip(seconds: 89.5)),
          isFalse);
    });

    test('a made part is used only when its channels need no more renders', () {
      final plan = _cutPlan(_clip(), {
        _fbRange: {_facebook},
        tikTokRange: {_tiktok},
      });
      final facebook = plan.ranges.first;
      final tiktok = plan.ranges.last;
      expect(plan.acceptsFastPart(facebook, _clip(seconds: 89.5, fps: 59.4)),
          isTrue);
      expect(plan.acceptsFastPart(tiktok, _clip(seconds: 599.5)), isTrue);
      // A copy that came out off the exact rate would be encoded again.
      expect(
          plan.acceptsFastPart(
              tiktok, _clip(seconds: 599.5, fps: 29.97, realFps: 30)),
          isFalse);
      expect(
          plan.acceptsFastPart(
              const ClipSegmentRange(
                  index: 7,
                  startSeconds: 0,
                  endSeconds: 1,
                  minimumDurationSeconds: 0,
                  maximumDurationSeconds: 1),
              _clip(seconds: 1)),
          isFalse);
    });

    test('the default cutter is the fast engine clip split uses', () {
      expect(channelTrimClipSegmenter(), isA<FastClipSegmenter>());
    });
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
