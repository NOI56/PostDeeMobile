import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/native_media_render.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/publish_media3_render.dart';
import 'package:postdee_mobile/features/uploader/publish_media_probe.dart';
import 'package:postdee_mobile/features/uploader/publish_picture_shape.dart';
import 'package:postdee_mobile/features/uploader/publish_video_plan.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';

// The 2026-12-10 report: a landscape game recording stored as 1080x2400 in
// pixels 400:81 wide (a 2400x1080 picture, shown landscape by every player)
// was read as a 1080x2400 portrait clip and posted squeezed to Facebook
// Reels and YouTube Shorts.
const _reelStream = {
  'codec_type': 'video',
  'codec_name': 'h264',
  'width': 1080,
  'height': 2400,
  'sample_aspect_ratio': '400:81',
  'avg_frame_rate': '30/1',
  'r_frame_rate': '30/1',
  'duration': '80.633333',
};

Map<String, Object?> _probe(Map<String, Object?> video) => {
      'format': {
        'duration': '80.633333',
        'format_name': 'mov,mp4,m4a,3gp,3g2,mj2',
        'bit_rate': '9000000',
      },
      'streams': [
        video,
        {
          'codec_type': 'audio',
          'codec_name': 'aac',
          'sample_rate': '48000',
          'channels': 2,
        },
      ],
    };

void main() {
  group('pixel aspect ratio', () {
    test('reads a non-square ratio and treats square or unknown as null', () {
      expect(readVideoPixelAspectRatio(const {'sample_aspect_ratio': '400:81'}),
          closeTo(400 / 81, 1e-9));
      expect(readVideoPixelAspectRatio(const {'sample_aspect_ratio': '1:2'}),
          .5);
      for (final raw in ['1:1', '0:1', 'N/A', '1001:1000', '', '4:0', 'x:y']) {
        expect(readVideoPixelAspectRatio({'sample_aspect_ratio': raw}), isNull,
            reason: raw);
      }
      expect(readVideoPixelAspectRatio(const {'width': 1080}), isNull);
      expect(readVideoPixelAspectRatio(null), isNull);
      expect(readVideoPixelAspectRatio(const {'sample_aspect_ratio': '102:100'}),
          closeTo(1.02, 1e-9));
    });

    test('widens or heightens the stored size the way Media3 does', () {
      expect(squarePixelVideoSize(1080, 2400, 400 / 81),
          (width: 5333, height: 2400));
      expect(squarePixelVideoSize(1920, 1080, .5), (width: 1920, height: 2160));
      expect(squarePixelVideoSize(1080, 1920, null), (width: 1080, height: 1920));
    });
  });

  group('probes read the picture viewers see', () {
    test('the publish probe turns the stored size into the picture', () {
      final media = readPublishMediaMetadata(_probe(_reelStream),
          sizeBytes: 90000000);
      expect((media.width, media.height), (5333, 2400));
      expect(media.pixelAspectRatio, closeTo(400 / 81, 1e-9));
      final source = PublishVideoSource.fromMediaMetadata(media)!;
      expect(source.isLandscape, isTrue);
      expect(source.hasSquarePixels, isFalse);
    });

    test('non-square pixels are widened before a rotation turns them', () {
      final media = readPublishMediaMetadata(
          _probe({
            ..._reelStream,
            'side_data_list': [
              {'rotation': -90}
            ],
          }),
          sizeBytes: 90000000);
      expect((media.width, media.height), (2400, 5333));
    });

    test('the preparer probe reads the same picture', () {
      final metadata = readTikTokVideoMetadata(_probe(_reelStream))!;
      expect((metadata.width, metadata.height), (5333, 2400));
      expect(metadata.pixelAspectRatio, closeTo(400 / 81, 1e-9));
      final source = metadata.toPublishVideoSource(sizeBytes: 90000000);
      expect(source.hasSquarePixels, isFalse);
      expect(
          metadata.toPublishMediaMetadata(sizeBytes: 1).pixelAspectRatio,
          closeTo(400 / 81, 1e-9));
    });

    test('square pixels keep their stored size', () {
      final media = readPublishMediaMetadata(
          _probe({..._reelStream, 'sample_aspect_ratio': '1:1'}),
          sizeBytes: 90000000);
      expect((media.width, media.height), (1080, 2400));
      expect(media.pixelAspectRatio, isNull);
    });

    test('the picker trusts the pixel ratio and does not ask the player',
        () async {
      final dimensions = await resolveVideoDimensionsForDisplay(
        videoPath: 'game.mp4',
        width: 1080,
        height: 2400,
        streamProperties: _reelStream,
        readDisplayDimensions: (_) async =>
            fail('the player reports stored pixels, not the picture'),
      );
      expect((dimensions.width, dimensions.height), (5333, 2400));
    });

    test('a saved reading keeps its pixel ratio, and older ones load', () {
      const media = PublishMediaMetadata(
          durationSeconds: 80.6,
          width: 5333,
          height: 2400,
          sizeBytes: 9,
          pixelAspectRatio: 400 / 81);
      final json = media.toJson();
      expect(json['pixelAspectRatio'], 400 / 81);
      expect(PublishMediaMetadata.fromJson(json).pixelAspectRatio, 400 / 81);
      final square = const PublishMediaMetadata(
              durationSeconds: 1, width: 2, height: 2, sizeBytes: 1)
          .toJson();
      expect(square.containsKey('pixelAspectRatio'), isFalse);
    });
  });

  group('the plan for that clip', () {
    test('Facebook and YouTube get the landscape picture on a 9:16 canvas',
        () {
      final source = PublishVideoSource.fromMediaMetadata(
          readPublishMediaMetadata(_probe(_reelStream), sizeBytes: 90000000))!;
      final plan = planPublishVideos(
        source: source,
        platforms: {SocialPlatform.facebookReels, SocialPlatform.youtubeShorts},
        mainMustBePrepared: false,
      );
      expect(plan.platformVariants, {
        SocialPlatform.facebookReels: PublishVideoVariant.portrait,
        SocialPlatform.youtubeShorts: PublishVideoVariant.portrait,
      });
      final portrait = plan.portrait!;
      // Full width, 486 rows of picture in the middle of 1920 (before: an
      // 864x1920 squeezed picture with 108-pixel bars at the sides).
      expect((portrait.width, portrait.height), (1080, 486));
      expect((portrait.canvas!.width, portrait.canvas!.height), (1080, 1920));
      expect((portrait.canvas!.x, portrait.canvas!.y), (0, 716));
    });

    test('a non-square file is always re-encoded, never sent untouched', () {
      final source = PublishVideoSource.fromMediaMetadata(
          readPublishMediaMetadata(_probe(_reelStream), sizeBytes: 90000000))!;
      expect(isPublishVideoPassthroughEligible(source), isFalse);
      final plan = planPublishVideos(
        source: source,
        platforms: {SocialPlatform.instagramReels},
        mainMustBePrepared: false,
      );
      expect(plan.main, isNotNull);
      expect(plan.mainMayPassThrough, isFalse);
      expect(
          _shape(plan.main!.width, plan.main!.height), closeTo(5333 / 2400, .01));
    });
  });

  group('renders fit a picture of another shape instead of stretching it',
      () {
    test('FFmpeg scale keeps today\'s exact size for the planned shape', () {
      final filter = publishFitScaleFilter(1080, 608);
      expect(
          filter,
          "scale=w='if(lte(abs(dar*608/1080-1),0.01),1080,"
          "if(gt(dar*608,1080),1080,max(2,trunc(608*dar/2)*2)))'"
          ":h='if(lte(abs(dar*608/1080-1),0.01),608,"
          "if(gt(dar*608,1080),max(2,trunc(1080/dar/2)*2),608))'");
      expect(publishFitPadFilter(1080, 608),
          'setsar=1,pad=1080:608:(ow-iw)/2:(oh-ih)/2:black');
    });

    test('the publish filter pads a fitted picture before the canvas', () {
      const spec = PublishVideoEncodeSpec(
        variant: PublishVideoVariant.portrait,
        width: 864,
        height: 1920,
        canvas: PublishVideoCanvas(width: 1080, height: 1920, x: 108, y: 0),
        frameRate: 30,
        videoBitsPerSecond: 8000000,
        audioBitsPerSecond: 192000,
        maxFileBytes: 500000000,
      );
      expect(
          publishVideoEncodeFilter(spec),
          'fps=30,${publishFitScaleFilter(864, 1920)},'
          '${publishFitPadFilter(864, 1920)},pad=1080:1920:108:0:black');
    });

    test('Media3 is asked to fit a picture whose shape differs', () {
      const spec = PublishVideoEncodeSpec(
        variant: PublishVideoVariant.main,
        width: 1080,
        height: 1920,
        frameRate: 30,
        videoBitsPerSecond: 8000000,
        audioBitsPerSecond: 192000,
        maxFileBytes: 500000000,
      );
      final request = publishMedia3Request(
        id: 'publish-main-1',
        inputPath: 'in.mp4',
        outputPath: 'out.mp4',
        spec: spec,
        sourceDurationSeconds: 10,
        sourceHasAudio: true,
      );
      expect(request.fit, MediaRenderFit.fitWhenShapeDiffers);
      expect(request.toArguments()['fit'], 'fitWhenShapeDiffers');
    });
  });

  // The 2026-12-14 report: a landscape game recording read as its stored
  // 720 x 1600 portrait frame, while the clip card's full-frame still (what
  // FFmpeg decodes) was landscape, 1080 x 486.
  group('a read size that disagrees with the decoded still', () {
    test('turns to the still when the turned size has its shape', () {
      expect(
          videoSizeMatchingPicture(
              width: 720, height: 1600, pictureWidth: 1080, pictureHeight: 486),
          (width: 1600, height: 720));
      expect(
          videoSizeMatchingPicture(
              width: 1920, height: 1080, pictureWidth: 1080, pictureHeight: 1920),
          (width: 1080, height: 1920));
    });

    test('lengthens the short side to the shape of the still otherwise', () {
      // Stored 1080 x 2400 in pixels four times as wide: a 1.8:1 picture.
      expect(
          videoSizeMatchingPicture(
              width: 1080, height: 2400, pictureWidth: 1080, pictureHeight: 600),
          (width: 4320, height: 2400));
      // A picture taller than read.
      expect(
          videoSizeMatchingPicture(
              width: 1920, height: 1080, pictureWidth: 1080, pictureHeight: 1080),
          (width: 1920, height: 1920));
    });

    test("keeps a size that already has the still's shape", () {
      // The still is fitted in 1080 x 1920 at even sides.
      for (final (width, height, stillWidth, stillHeight) in const [
        (1080, 1920, 1080, 1920),
        (720, 1600, 864, 1920),
        (1920, 1080, 1080, 608),
        (3840, 2160, 1080, 608),
        (1080, 1080, 1080, 1080),
        // A narrow panorama: 4000 x 400 fits as 1080 x 108.
        (4000, 400, 1080, 108),
        // The square-pixel size of a 400:81 clip and its still.
        (5333, 2400, 1080, 486),
      ]) {
        expect(
            videoSizeMatchingPicture(
                width: width,
                height: height,
                pictureWidth: stillWidth,
                pictureHeight: stillHeight),
            isNull,
            reason: '${width}x$height with a ${stillWidth}x$stillHeight still');
      }
    });

    test('ignores an unknown or empty size', () {
      expect(
          videoSizeMatchingPicture(
              width: 0, height: 1600, pictureWidth: 1080, pictureHeight: 486),
          isNull);
      expect(
          videoSizeMatchingPicture(
              width: 720, height: 1600, pictureWidth: 1080, pictureHeight: 0),
          isNull);
    });
  });
}

double _shape(int width, int height) => width / height;
