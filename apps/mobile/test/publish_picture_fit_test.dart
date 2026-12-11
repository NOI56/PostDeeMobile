import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/publish_media3_render.dart';
import 'package:postdee_mobile/features/uploader/publish_picture_shape.dart';
import 'package:postdee_mobile/features/uploader/publish_video_plan.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';

// The landscape "whole picture / fill the screen" choice (owner request
// 2026-12-10): a landscape clip either keeps its whole picture with black
// above and below on vertical screens, or its middle fills a 9:16 frame.

const _everyChannel = {
  SocialPlatform.tiktok,
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
  SocialPlatform.youtubeShorts,
  SocialPlatform.threads,
};

PublishVideoSource _source({
  int width = 1920,
  int height = 1080,
  String? colorTransfer,
  double frameRate = 30,
}) =>
    PublishVideoSource(
      width: width,
      height: height,
      durationSeconds: 40,
      sizeBytes: 40000000,
      averageFrameRate: frameRate,
      realFrameRate: frameRate,
      videoCodec: 'h264',
      videoBitRate: 8000000,
      hasAudio: true,
      audioCodec: 'aac',
      audioSampleRate: 48000,
      audioChannels: 2,
      container: 'mov,mp4,m4a,3gp,3g2,mj2',
      colorTransfer: colorTransfer,
    );

void main() {
  group('the plan', () {
    test('the whole picture stays the default, unchanged', () {
      final source = _source();
      final plain = planPublishVideos(
          source: source, platforms: _everyChannel, mainMustBePrepared: true);
      final whole = planPublishVideos(
          source: source,
          platforms: _everyChannel,
          mainMustBePrepared: true,
          fit: PublishPictureFit.whole);
      expect(whole.platformVariants, plain.platformVariants);
      expect(whole.platformVariants[SocialPlatform.facebookReels],
          PublishVideoVariant.portrait);
      expect(whole.main!.cropToFill, isFalse);
      expect(whole.portrait!.cropToFill, isFalse);
      expect((whole.main!.width, whole.main!.height), (1920, 1080));
    });

    test('fill makes one 9:16 file that every channel takes', () {
      final plan = planPublishVideos(
          source: _source(),
          platforms: _everyChannel,
          mainMustBePrepared: true,
          fit: PublishPictureFit.fill);
      final main = plan.main!;
      expect((main.width, main.height), (1080, 1920));
      expect(main.canvas, isNull);
      expect(main.cropToFill, isTrue);
      expect(plan.mainMayPassThrough, isFalse);
      expect(plan.portrait, isNull);
      expect(plan.compact, isNull);
      for (final platform in _everyChannel) {
        expect(plan.platformVariants[platform], PublishVideoVariant.main,
            reason: platform.apiValue);
      }
    });

    test('fill is made even without TikTok, never sent untouched', () {
      final plan = planPublishVideos(
          source: _source(width: 1280, height: 720),
          platforms: {SocialPlatform.youtubeShorts},
          mainMustBePrepared: false,
          fit: PublishPictureFit.fill);
      expect(plan.main?.cropToFill, isTrue);
      expect((plan.main!.width, plan.main!.height), (1080, 1920));
      expect(plan.mainMayPassThrough, isFalse);
      expect(plan.platformVariants[SocialPlatform.youtubeShorts],
          PublishVideoVariant.main);
    });

    test('fill changes nothing for a clip that is not landscape', () {
      for (final (width, height) in const [(1080, 1920), (1080, 1080)]) {
        final source = _source(width: width, height: height);
        final whole = planPublishVideos(
            source: source, platforms: _everyChannel, mainMustBePrepared: true);
        final fill = planPublishVideos(
            source: source,
            platforms: _everyChannel,
            mainMustBePrepared: true,
            fit: PublishPictureFit.fill);
        expect(fill.platformVariants, whole.platformVariants);
        expect(fill.main!.cropToFill, isFalse);
        expect((fill.main!.width, fill.main!.height),
            (whole.main!.width, whole.main!.height));
      }
    });

    test('an HDR landscape clip still gets its colours converted', () {
      final plan = planPublishVideos(
          source: _source(colorTransfer: 'smpte2084'),
          platforms: {SocialPlatform.facebookReels},
          mainMustBePrepared: false,
          fit: PublishPictureFit.fill);
      expect(plan.main!.cropToFill, isTrue);
      expect(plan.main!.toneMapHdr, isTrue);
    });

    test('every retry of a filled file is filled too', () {
      final source = _source(frameRate: 60);
      final main = planPublishVideos(
              source: source,
              platforms: {SocialPlatform.tiktok},
              mainMustBePrepared: true,
              fit: PublishPictureFit.fill)
          .main!;
      expect(publishVideoSpecAtLowerFrameRate(main, source)!.cropToFill,
          isTrue);
      expect(publishVideoSpecAtLowerBitrate(main).cropToFill, isTrue);
      expect(main.copyWith(videoBitsPerSecond: 1000000).cropToFill, isTrue);
    });

    test('a draft stores only fill, and reads anything else as whole', () {
      expect(PublishPictureFit.fill.draftValue, 'fill');
      expect(PublishPictureFit.whole.draftValue, isNull);
      expect(PublishPictureFit.fromDraftValue('fill'), PublishPictureFit.fill);
      for (final value in [null, 'whole', 'stretch', 3]) {
        expect(PublishPictureFit.fromDraftValue(value), PublishPictureFit.whole);
      }
    });
  });

  group('the render', () {
    final filled = planPublishVideos(
            source: _source(),
            platforms: _everyChannel,
            mainMustBePrepared: true,
            fit: PublishPictureFit.fill)
        .main!;

    test('FFmpeg cuts the middle in square pixels before it scales', () {
      expect(
          publishVideoEncodeFilter(filled),
          [
            'fps=30',
            publishSquarePixelsFilter,
            publishFillCropFilter(1080, 1920),
            publishFitScaleFilter(1080, 1920),
            publishFitPadFilter(1080, 1920),
          ].join(','));
      expect(publishFillCropFilter(1080, 1920),
          "crop=w='min(iw,max(2,trunc(ih*1080/1920/2)*2))'"
          ":h='min(ih,max(2,trunc(iw*1920/1080/2)*2))'");
    });

    test('a small still is scaled once, by the shape viewers see', () {
      // Owner, 2026-12-12: widening a clip stored in non-square pixels to
      // its full size first (5333x2400 for a 1080x2400 game recording at
      // 400:81) and shrinking it after made each strip still about three
      // times slower. One scale by the seen shape (`sar` counts the pixel
      // ratio, and is 1 when the file gives none) fills the box instead.
      expect(
          publishSquarePixelsFillScaleFilter(108, 192),
          "scale=w='max(108,ceil(192*iw*sar/ih/2)*2)'"
          ":h='max(192,ceil(108*ih/(iw*sar)/2)*2)',setsar=1");
      expect(publishSquarePixelsFillScaleFilter(108, 192),
          isNot(contains(publishSquarePixelsFilter)));
    });

    test('the whole picture is never cut', () {
      final whole = planPublishVideos(
              source: _source(),
              platforms: _everyChannel,
              mainMustBePrepared: true)
          .main!;
      expect(publishVideoEncodeFilter(whole), isNot(contains('crop=')));
    });

    test('the cut is the middle of the picture, full height or full width',
        () {
      final wide = publishFillCropFractions(
          sourceWidth: 1920, sourceHeight: 1080, width: 1080, height: 1920);
      expect(wide.width, closeTo(1080 * 1080 / 1920 / 1920, 1e-9));
      expect(wide.height, 1.0);
      expect(wide.left, closeTo((1 - wide.width) / 2, 1e-9));
      expect(wide.top, 0.0);
      final tall = publishFillCropFractions(
          sourceWidth: 1080, sourceHeight: 2400, width: 1080, height: 1920);
      expect(tall.width, 1.0);
      expect(tall.height, closeTo(1920 / 2400, 1e-9));
      expect(tall.top, closeTo((1 - tall.height) / 2, 1e-9));
    });

    test('Media3 is asked for the same cut of the upright picture', () {
      final request = publishMedia3Request(
        id: 'fill',
        inputPath: '/in.mp4',
        outputPath: '/out.mp4',
        spec: filled,
        sourceDurationSeconds: 40,
        sourceHasAudio: true,
        sourceWidth: 1920,
        sourceHeight: 1080,
      );
      final crop = request.items.single.crop!;
      expect(crop.width, closeTo(0.31640625, 1e-9));
      expect(crop.left, closeTo((1 - 0.31640625) / 2, 1e-9));
      expect((crop.top, crop.height), (0.0, 1.0));
      expect((request.width, request.height), (1080, 1920));
      expect(publishSpecFitsMedia3(filled), isTrue);
    });

    test('Media3 cuts nothing for the whole picture', () {
      final whole = planPublishVideos(
              source: _source(),
              platforms: _everyChannel,
              mainMustBePrepared: true)
          .main!;
      final request = publishMedia3Request(
        id: 'whole',
        inputPath: '/in.mp4',
        outputPath: '/out.mp4',
        spec: whole,
        sourceDurationSeconds: 40,
        sourceHasAudio: true,
      );
      expect(request.items.single.crop, isNull);
    });

    test('a filled Media3 request without the source size is refused', () {
      expect(
          () => publishMedia3Request(
                id: 'fill',
                inputPath: '/in.mp4',
                outputPath: '/out.mp4',
                spec: filled,
                sourceDurationSeconds: 40,
                sourceHasAudio: true,
              ),
          throwsArgumentError);
    });
  });
}
