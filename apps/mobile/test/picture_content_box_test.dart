import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/picture_content_box.dart';
import 'package:postdee_mobile/features/uploader/publish_media3_render.dart';
import 'package:postdee_mobile/features/uploader/publish_picture_shape.dart';
import 'package:postdee_mobile/features/uploader/publish_video_plan.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';

// A portrait clip with a landscape picture and black bars baked into its
// frame (owner request 2026-12-15, item 3 of the 2026-12-14 clip-shape
// check): "fill the screen" cuts the middle of that picture.

/// What FFmpeg 8's `bbox` wrote (`metadata=mode=print`) for the frame's 400
/// rows averaged to two pixels each, in two frames of the check's clip 09: a
/// 720 x 324 landscape picture at y = 638 in a 720 x 1600 frame. Rows 159 and
/// 240 hold half picture and half bar.
const _barsRows = '''
frame:0    pts:0       pts_time:0
lavfi.bbox.x1=0
lavfi.bbox.x2=1
lavfi.bbox.y1=159
lavfi.bbox.y2=240
lavfi.bbox.w=2
lavfi.bbox.h=82
frame:1    pts:512     pts_time:0.0333333
lavfi.bbox.x1=0
lavfi.bbox.x2=1
lavfi.bbox.y1=159
lavfi.bbox.y2=240
lavfi.bbox.w=2
lavfi.bbox.h=82
''';

/// The same frames' 400 columns, each averaged over the whole height.
const _barsColumns = '''
frame:0    pts:0       pts_time:0
lavfi.bbox.x1=0
lavfi.bbox.x2=399
lavfi.bbox.y1=0
lavfi.bbox.y2=1
lavfi.bbox.w=400
lavfi.bbox.h=2
frame:1    pts:512     pts_time:0.0333333
lavfi.bbox.x1=0
lavfi.bbox.x2=399
lavfi.bbox.y1=0
lavfi.bbox.y2=1
lavfi.bbox.w=400
lavfi.bbox.h=2
''';

/// `bbox` writes nothing for a frame that is black all over.
const _blackReport = '';

String _rows(int first, int last) => 'frame:0    pts:0       pts_time:0\n'
    'lavfi.bbox.x1=0\nlavfi.bbox.x2=1\n'
    'lavfi.bbox.y1=$first\nlavfi.bbox.y2=$last\n';

String _columns(int first, int last) => 'frame:0    pts:0       pts_time:0\n'
    'lavfi.bbox.x1=$first\nlavfi.bbox.x2=$last\n'
    'lavfi.bbox.y1=0\nlavfi.bbox.y2=1\n';

const _bars = PictureContentBox(left: 0, top: .4, width: 1, height: .2);

const _everyChannel = {
  SocialPlatform.tiktok,
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
  SocialPlatform.youtubeShorts,
  SocialPlatform.threads,
};

PublishVideoSource _source({int width = 720, int height = 1600}) =>
    PublishVideoSource(
      width: width,
      height: height,
      durationSeconds: 40,
      sizeBytes: 40000000,
      averageFrameRate: 30,
      realFrameRate: 30,
      videoCodec: 'h264',
      videoBitRate: 8000000,
      hasAudio: true,
      audioCodec: 'aac',
      audioSampleRate: 48000,
      audioChannels: 2,
      container: 'mov,mp4,m4a,3gp,3g2,mj2',
    );

void main() {
  group('finding the picture between the bars', () {
    test('reads the picture from the rows and columns bbox reports', () {
      // The half-picture edge rows are left out, so the cut stays on the
      // picture and never shows a sliver of bar.
      expect(
          pictureContentFromReports(rows: [_barsRows], columns: [_barsColumns]),
          _bars);
    });

    test('takes the smallest box holding every sampled picture', () {
      final box = pictureContentFromReports(rows: [
        _rows(159, 240),
        _rows(149, 220),
        _rows(169, 250),
      ], columns: [
        _barsColumns
      ])!;
      expect((box.top, box.height), (150 / 400, 100 / 400));
      // A bright scene reaching the edges shows there are no bars.
      expect(
          pictureContentFromReports(
              rows: [_barsRows, _rows(0, 399)],
              columns: [_barsColumns, _columns(0, 399)]),
          const PictureContentBox(left: 0, top: 0, width: 1, height: 1));
      // Side bars are found the same way.
      expect(
          pictureContentFromReports(
              rows: [_rows(0, 399)], columns: [_columns(99, 300)]),
          const PictureContentBox(
              left: 100 / 400, top: 0, width: 200 / 400, height: 1));
    });

    test('a black frame shows nothing; no picture at all gives null', () {
      expect(
          pictureContentFromReports(
              rows: [_blackReport, _barsRows],
              columns: [_blackReport, _barsColumns]),
          _bars);
      expect(
          pictureContentFromReports(
              rows: [_blackReport], columns: [_blackReport]),
          isNull);
      // Rows without columns (or the reverse) are not a picture.
      expect(
          pictureContentFromReports(rows: [_barsRows], columns: [_blackReport]),
          isNull);
      expect(
          pictureContentFromReports(
              rows: const ['', 'garbage'], columns: [_barsColumns]),
          isNull);
      // A picture no taller than its two half-bar edge rows is none.
      expect(
          pictureContentFromReports(
              rows: [_rows(200, 201)], columns: [_barsColumns]),
          isNull);
    });

    test('five frames spread over the clip are checked', () {
      expect(pictureContentSampleTimes(100), [10, 30, 50, 70, 90]);
      expect(pictureContentSampleTimes(null), [0, 1, 3, 6, 10]);
      expect(pictureContentSampleTimes(double.nan), [0, 1, 3, 6, 10]);
    });

    test(
        'one FFmpeg run averages two frames at each time into rows and columns',
        () {
      final arguments =
          pictureContentDetectArguments(inputPath: '/clip.mp4', times: const [
        1,
        2.5
      ], reportPaths: const [
        (rows: '/r/rows-0.txt', columns: '/r/columns-0.txt'),
        (rows: '/r/rows-1.txt', columns: '/r/columns-1.txt'),
      ]);
      expect(arguments.sublist(0, 10), [
        '-v', 'error', //
        '-ss', '1.000', '-i', '/clip.mp4',
        '-ss', '2.500', '-i', '/clip.mp4',
      ]);
      expect(arguments.sublist(10, 20), [
        '-map',
        '0:v:0',
        '-an',
        '-frames:v',
        '2',
        '-vf',
        "scale=2:400:flags=area,format=yuv420p,bbox=min_val=24,metadata=mode=print:file='/r/rows-0.txt'",
        '-f',
        'null',
        '-',
      ]);
      expect(arguments.sublist(20, 30), [
        '-map',
        '0:v:0',
        '-an',
        '-frames:v',
        '2',
        '-vf',
        "scale=400:2:flags=area,format=yuv420p,bbox=min_val=24,metadata=mode=print:file='/r/columns-0.txt'",
        '-f',
        'null',
        '-',
      ]);
      expect(arguments.sublist(30, 32), ['-map', '1:v:0']);
      expect(arguments, hasLength(50));
    });

    test('uses only filters the app\'s own FFmpeg has', () {
      // The app's FFmpeg build has no `cropdetect`: the first version of this
      // reader used it, passed on desktop FFmpeg and silently found nothing
      // on phones (Pixel_8, 2026-12-15).
      final filters = pictureContentDetectArguments(
          inputPath: '/clip.mp4',
          times: const [1],
          reportPaths: const [(rows: '/r', columns: '/c')]).join(' ');
      expect(filters, isNot(contains('cropdetect')));
      expect(filters, contains('bbox='));
    });
  });

  group('which pictures can fill the screen', () {
    test('a wide picture between bars in a portrait frame', () {
      expect(widePictureInBars(_bars, frameShape: 720 / 1600), _bars);
      // 4:3 in a 9:16 frame: wide enough. A square picture is not.
      const fourByThree =
          PictureContentBox(left: 0, top: .2890625, width: 1, height: .421875);
      expect(widePictureInBars(fourByThree, frameShape: 9 / 16), fourByThree);
      const square =
          PictureContentBox(left: 0, top: .21875, width: 1, height: .5625);
      expect(widePictureInBars(square, frameShape: 9 / 16), isNull);
    });

    test('a frame with no bars, thin dark edges or a tall picture does not',
        () {
      const whole = PictureContentBox(left: 0, top: 0, width: 1, height: 1);
      expect(widePictureInBars(whole, frameShape: 9 / 16), isNull);
      const thinEdges =
          PictureContentBox(left: 0, top: .05, width: 1, height: .9);
      expect(widePictureInBars(thinEdges, frameShape: 9 / 16), isNull);
      // 4:5 between bars in a 9:16 frame is still taller than wide.
      const fourByFive =
          PictureContentBox(left: 0, top: .15, width: 1, height: .703125);
      expect(widePictureInBars(fourByFive, frameShape: 9 / 16), isNull);
      expect(widePictureInBars(null, frameShape: 9 / 16), isNull);
    });

    test('a landscape frame keeps the choice it always had', () {
      expect(widePictureInBars(_bars, frameShape: 16 / 9), isNull);
    });
  });

  group('the plan', () {
    test('fill cuts the middle of the picture into one 9:16 file', () {
      final plan = planPublishVideos(
          source: _source(),
          platforms: _everyChannel,
          mainMustBePrepared: true,
          fit: PublishPictureFit.fill,
          fillContent: _bars);
      final main = plan.main!;
      expect(main.cropToFill, isTrue);
      expect(main.fillContent, _bars);
      expect((main.outputWidth, main.outputHeight), (1080, 1920));
      expect(plan.mainMayPassThrough, isFalse);
      for (final platform in _everyChannel) {
        expect(plan.platformVariants[platform], PublishVideoVariant.main,
            reason: platform.name);
      }
      // Every retry keeps the cut.
      expect(publishVideoSpecAtLowerBitrate(main).fillContent, _bars);
    });

    test('without fill, or without a wide picture, nothing is cut', () {
      final whole = planPublishVideos(
          source: _source(),
          platforms: _everyChannel,
          mainMustBePrepared: true,
          fillContent: _bars);
      expect(whole.main?.cropToFill ?? false, isFalse);
      const noBars = PictureContentBox(left: 0, top: 0, width: 1, height: 1);
      for (final content in [null, noBars]) {
        final plan = planPublishVideos(
            source: _source(),
            platforms: _everyChannel,
            mainMustBePrepared: true,
            fit: PublishPictureFit.fill,
            fillContent: content);
        expect(plan.main?.cropToFill ?? false, isFalse);
        expect(plan.main?.fillContent, isNull);
      }
    });

    test('a landscape frame cuts its own middle, as before', () {
      final plan = planPublishVideos(
          source: _source(width: 1920, height: 1080),
          platforms: _everyChannel,
          mainMustBePrepared: true,
          fit: PublishPictureFit.fill,
          fillContent: _bars);
      expect(plan.main!.cropToFill, isTrue);
      expect(plan.main!.fillContent, isNull);
    });
  });

  group('the render', () {
    final filled = planPublishVideos(
            source: _source(),
            platforms: _everyChannel,
            mainMustBePrepared: true,
            fit: PublishPictureFit.fill,
            fillContent: _bars)
        .main!;

    test('FFmpeg cuts the picture out of the bars, then its middle', () {
      expect(
          publishVideoEncodeFilter(filled),
          [
            'fps=30',
            publishSquarePixelsFilter,
            pictureContentCropFilter(_bars),
            publishFillCropFilter(1080, 1920),
            publishFitScaleFilter(1080, 1920),
            publishFitPadFilter(1080, 1920),
          ].join(','));
      expect(
          pictureContentCropFilter(_bars),
          "crop=w='max(2,trunc(iw*1.00000/2)*2)'"
          ":h='max(2,trunc(ih*0.20000/2)*2)'"
          ":x='trunc(iw*0.00000/2)*2'"
          ":y='trunc(ih*0.40000/2)*2'");
    });

    test('the cut is the middle of the picture, in frame fractions', () {
      // 720 x 320 picture: its 9:16 middle is 180 x 320, at x = 270.
      final cut = contentFillCrop(_bars,
          frameWidth: 720, frameHeight: 1600, width: 1080, height: 1920);
      expect(cut.width, closeTo(180 / 720, 1e-9));
      expect(cut.left, closeTo(270 / 720, 1e-9));
      expect(cut.top, closeTo(.4, 1e-9));
      expect(cut.height, closeTo(.2, 1e-9));
      // A picture taller than 9:16 (540 x 1080) keeps its width and loses
      // top and bottom.
      const tall = PictureContentBox(left: .25, top: 0, width: .5, height: 1);
      final tallCut = contentFillCrop(tall,
          frameWidth: 1080, frameHeight: 1080, width: 1080, height: 1920);
      expect((tallCut.left, tallCut.width), (.25, .5));
      expect(tallCut.height, closeTo(.5 / (9 / 16), 1e-9));
      expect(tallCut.top, closeTo((1 - .5 / (9 / 16)) / 2, 1e-9));
    });

    test('Media3 is asked for the same cut', () {
      final request = publishMedia3Request(
        id: 'bars',
        inputPath: '/in.mp4',
        outputPath: '/out.mp4',
        spec: filled,
        sourceDurationSeconds: 40,
        sourceHasAudio: true,
        sourceWidth: 720,
        sourceHeight: 1600,
      );
      final crop = request.items.single.crop!;
      expect(crop.left, closeTo(.375, 1e-9));
      expect(crop.width, closeTo(.25, 1e-9));
      expect(crop.top, closeTo(.4, 1e-9));
      expect(crop.height, closeTo(.2, 1e-9));
      expect((request.width, request.height), (1080, 1920));
    });
  });

  group('the chosen cover', () {
    // Owner request 2026-12-15: the cover a post that fills from the
    // picture sends is cut from that picture too, and the app shows the
    // chosen cover cut the same way.
    const bars = PictureContentBox(left: 0, top: .4, width: 1, height: .2);

    void expectBox(PictureContentBox actual, PictureContentBox expected) {
      expect(actual.left, closeTo(expected.left, 1e-9));
      expect(actual.top, closeTo(expected.top, 1e-9));
      expect(actual.width, closeTo(expected.width, 1e-9));
      expect(actual.height, closeTo(expected.height, 1e-9));
    }

    test('a 9:16 frame is its own cover, so the picture sits where it was', () {
      expectBox(pictureContentInCover(bars, frameShape: 9 / 16), bars);
    });

    test('a frame wider than 9:16 loses its sides in the cover', () {
      // 3:4: the cover keeps the middle three quarters of the width.
      expectBox(
          pictureContentInCover(bars, frameShape: .75),
          const PictureContentBox(
              left: -.125 / .75, top: .4, width: 1 / .75, height: .2));
    });

    test('a frame taller than 9:16 loses its top and bottom in the cover', () {
      // 9:20: the cover keeps the middle 80% of the height.
      expectBox(
          pictureContentInCover(bars, frameShape: .45),
          const PictureContentBox(
              left: 0, top: .3 / .8, width: 1, height: .2 / .8));
    });

    test('an unknown frame shape leaves the box alone', () {
      expect(pictureContentInCover(bars, frameShape: 0), bars);
      expect(pictureContentInCover(bars, frameShape: double.nan), bars);
    });
  });
}
