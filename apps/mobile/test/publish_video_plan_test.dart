import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/publish_video_plan.dart';

const _tikTok = SocialPlatform.tiktok;
const _youtube = SocialPlatform.youtubeShorts;
const _instagram = SocialPlatform.instagramReels;
const _facebook = SocialPlatform.facebookReels;
const _allFour = {_tikTok, _youtube, _instagram, _facebook};

const _main = PublishVideoVariant.main;
const _compact = PublishVideoVariant.compact;
const _portrait = PublishVideoVariant.portrait;

PublishVideoSource _source({
  int width = 1080,
  int height = 1920,
  double duration = 30,
  double? fps = 30,
  double? realFps,
  bool sameRealFps = true,
  String codec = 'h264',
  int? videoBitRate = 12000000,
  int? formatBitRate,
  int? sizeBytes,
  bool hasAudio = true,
  String? audioCodec = 'aac',
  int? audioBitRate,
  int? sampleRate = 48000,
  int? channels = 2,
  String? container = 'mov,mp4,m4a,3gp,3g2,mj2',
  String? colorTransfer,
}) =>
    PublishVideoSource(
      width: width,
      height: height,
      durationSeconds: duration,
      sizeBytes: sizeBytes ??
          (((videoBitRate ?? 12000000) + (hasAudio ? 192000 : 0)) *
                  duration /
                  8)
              .round(),
      averageFrameRate: fps,
      realFrameRate: realFps ?? (sameRealFps ? fps : null),
      videoCodec: codec,
      videoBitRate: videoBitRate,
      formatBitRate: formatBitRate,
      hasAudio: hasAudio,
      audioCodec: hasAudio ? audioCodec : null,
      audioBitRate: audioBitRate,
      audioSampleRate: hasAudio ? sampleRate : null,
      audioChannels: hasAudio ? channels : null,
      container: container,
      colorTransfer: colorTransfer,
    );

typedef _Size = (int width, int height, int fps);
typedef _Portrait = (int width, int height, int x, int y, int fps);

void main() {
  group('target frame rate', () {
    for (final (average, real, expected) in <(double?, double?, int)>[
      (null, null, 30),
      (null, 25, 25),
      (240, 240, 60),
      (120, 120, 60),
      (60000 / 1001, 60000 / 1001, 60),
      (55.01, null, 60),
      (55, null, 50),
      (50, 50, 50),
      (47, null, 50),
      (46.9, null, 30),
      (30, 30, 30),
      (30000 / 1001, 30, 30),
      (29.6, 30, 30),
      (25.5, null, 30),
      (25.49, null, 25),
      (25, 25, 25),
      (24.5, null, 25),
      (24.49, null, 24),
      (24, 24, 24),
      (24000 / 1001, 24000 / 1001, 24),
      (23.5, null, 24),
      (23.49, null, 30),
      (15, 15, 30),
      (double.nan, 50, 50),
      (0, 0, 30),
    ]) {
      test('avg $average / r $real becomes $expected', () {
        expect(targetFrameRate(averageFrameRate: average, realFrameRate: real),
            expected);
      });
    }
  });

  group('video bitrate', () {
    test('caps are the recommended upload rates for the output class', () {
      expect([
        publishVideoBitrate720Standard,
        publishVideoBitrate720High,
        publishVideoBitrate1080Standard,
        publishVideoBitrate1080High,
        publishVideoBitrate1440Standard,
        publishVideoBitrate1440High,
        publishVideoBitrate4KStandard,
        publishVideoBitrate4KHigh,
      ], [
        5000000,
        7500000,
        8000000,
        12000000,
        16000000,
        24000000,
        40000000,
        60000000
      ]);
      for (final (width, height, fps, cap) in <(int, int, int, int)>[
        (360, 640, 30, 5000000),
        (720, 1280, 24, 5000000),
        (720, 1280, 30, 5000000),
        (720, 1280, 60, 7500000),
        (721, 1280, 30, 8000000),
        (1080, 1920, 25, 8000000),
        (1080, 1920, 30, 8000000),
        (1080, 1920, 50, 12000000),
        (1920, 1080, 60, 12000000),
        (1081, 1920, 30, 16000000),
        (1440, 2560, 30, 16000000),
        (2560, 1440, 60, 24000000),
        (1441, 2560, 30, 40000000),
        (2160, 3840, 30, 40000000),
        (2160, 3840, 60, 60000000),
      ]) {
        expect(
            publishVideoBitrateCap(
                width: width, height: height, frameRate: fps),
            cap,
            reason: '${width}x$height@$fps');
        expect(
            publishVideoBitrateFloor(
                width: width, height: height, frameRate: fps),
            cap ~/ 2);
      }
    });

    test(
        'source rate prefers the stream, then container minus audio, then size',
        () {
      expect(
          _source(videoBitRate: 9000000).estimatedVideoBitsPerSecond, 9000000);
      expect(
          _source(
                  videoBitRate: null,
                  formatBitRate: 10000000,
                  audioBitRate: 256000)
              .estimatedVideoBitsPerSecond,
          9744000);
      expect(
          _source(videoBitRate: null, formatBitRate: 10000000)
              .estimatedVideoBitsPerSecond,
          9872000,
          reason: 'an unknown audio rate is assumed to be 128 kbps');
      expect(
          _source(videoBitRate: null, formatBitRate: 10000000, hasAudio: false)
              .estimatedVideoBitsPerSecond,
          10000000);
      expect(
          _source(videoBitRate: null, sizeBytes: 30000000, duration: 20)
              .estimatedVideoBitsPerSecond,
          12000000);
      expect(
          _source(videoBitRate: null, sizeBytes: 0).estimatedVideoBitsPerSecond,
          isNull);
    });

    int rate(PublishVideoSource source,
            {int width = 1080,
            int height = 1920,
            int fps = 30,
            int audio = 192000,
            int? maxFileBytes = publishUploadMaxBytes,
            double? duration,
            int? maxVideo}) =>
        targetVideoBitsPerSecond(
          source: source,
          width: width,
          height: height,
          frameRate: fps,
          audioBitsPerSecond: audio,
          maxFileBytes: maxFileBytes,
          durationSeconds: duration,
          maxVideoBitsPerSecond: maxVideo,
        );

    test('keeps the source rate plus 25 percent inside the floor and cap', () {
      expect(rate(_source(videoBitRate: 5000000)), 6250000);
      expect(rate(_source(videoBitRate: 12000000)), 8000000,
          reason: 'a heavy 1080p30 source gets the 8 Mbps recommendation');
      expect(rate(_source(videoBitRate: 1100000)), 1650000,
          reason: 'a light source gets at most 1.5 times its own rate');
      expect(rate(_source(videoBitRate: 3000000)), 4000000,
          reason: 'the output floor holds while within 1.5 times the source');
      expect(
          rate(
              _source(
                  width: 360,
                  height: 640,
                  videoBitRate: 1100000,
                  duration: 180),
              width: 360,
              height: 640,
              duration: 180),
          1650000,
          reason: 'a 1.1 Mbps 360x640 clip is not inflated to 4 Mbps');
      expect(rate(_source(videoBitRate: 30000000), fps: 60), 12000000);
      expect(rate(_source(videoBitRate: 45000000), width: 2160, height: 3840),
          40000000);
      expect(rate(_source(videoBitRate: 5432100)), 6790000,
          reason: 'rounded down to whole kilobits');
    });

    test('an unknown source rate uses the cap', () {
      expect(rate(_source(videoBitRate: null, sizeBytes: 0)), 8000000);
    });

    test('an explicit video ceiling also lowers the floor', () {
      expect(
          rate(_source(videoBitRate: 30000000),
              width: 1920, height: 1080, fps: 60, maxVideo: 10000000),
          10000000);
      // The floor is half the 10 Mbps ceiling, not half the 12 Mbps cap.
      expect(
          rate(_source(videoBitRate: 3600000),
              width: 1920, height: 1080, fps: 60, maxVideo: 10000000),
          5000000);
      expect(
          rate(_source(videoBitRate: 3600000),
              width: 1920, height: 1080, fps: 60),
          5400000,
          reason: 'without the ceiling: 1.5 times the source, under 6 Mbps');
    });

    test('a long clip is lowered to fit 90 percent of the file limit', () {
      final long = _source(
          width: 2160, height: 3840, duration: 600, videoBitRate: 45000000);
      // 500 MiB * 0.9 * 8 / 600 s - 192 kbps audio.
      expect(rate(long, width: 2160, height: 3840), 6099000);
      expect(
          rate(long, width: 2160, height: 3840, maxFileBytes: null), 40000000);
      expect(
          publishVideoBitsPerSecondForFile(
              maxFileBytes: publishUploadMaxBytes,
              durationSeconds: 600,
              audioBitsPerSecond: 192000),
          6099456);
      expect(
          publishVideoBitsPerSecondForFile(
              maxFileBytes: null, durationSeconds: 600),
          isNull);
    });
  });

  group('frame sizes', () {
    test('TikTok sizes keep 360-4096 without cropping', () {
      expect(tikTokPreparedSize(1080, 1920), (width: 1080, height: 1920));
      expect(tikTokPreparedSize(180, 320), (width: 360, height: 640));
      expect(tikTokPreparedSize(8000, 4500), (width: 4096, height: 2304));
      expect(tikTokPreparedSize(2, 8192), isNull);
    });

    test('every main is TikTok-sized and at most 1080p class', () {
      expect(publishMainSize(2160, 3840), (width: 1080, height: 1920));
      expect(publishMainSize(3840, 2160), (width: 1920, height: 1080));
      expect(publishMainSize(1440, 2560), (width: 1080, height: 1920));
      expect(publishMainSize(8000, 4500), (width: 1920, height: 1080));
      expect(publishMainSize(1080, 2400), (width: 1080, height: 2400),
          reason: 'a tall 1080-wide recording keeps its size');
      expect(publishMainSize(180, 320), (width: 360, height: 640),
          reason: "TikTok's 360 minimum still enlarges tiny clips");
      expect(publishMainSize(2, 8192), isNull);
      expect(_source(width: 2160, height: 3840).isAbove1080Class, isTrue);
      expect(_source(width: 1080, height: 2400).isAbove1080Class, isFalse);
    });

    test('compact copies are 1080p class and at most 1920 wide', () {
      expect(publishCompactSize(3840, 2160), (width: 1920, height: 1080));
      expect(publishCompactSize(2160, 3840), (width: 1080, height: 1920));
      expect(publishCompactSize(2400, 1080), (width: 1920, height: 864));
      expect(publishCompactSize(1080, 2400), (width: 1080, height: 2400));
      expect(publishCompactSize(288, 512), (width: 288, height: 512),
          reason: 'a compact copy is never enlarged');
    });

    test('9:16 allows two percent, like the composer', () {
      expect(isPublishNineBySixteen(1080, 1920), isTrue);
      expect(isPublishNineBySixteen(1080, 1940), isTrue);
      expect(isPublishNineBySixteen(288, 512), isTrue);
      expect(isPublishNineBySixteen(1080, 2000), isFalse);
      expect(isPublishNineBySixteen(1080, 2400), isFalse);
      expect(isPublishNineBySixteen(1920, 1080), isFalse);
      expect(isPublishNineBySixteen(1080, 1080), isFalse);
    });
  });

  group('passthrough', () {
    test('a compliant original may be sent to TikTok untouched', () {
      expect(isPublishVideoPassthroughEligible(_source()), isTrue);
      expect(
          isPublishVideoPassthroughEligible(_source(hasAudio: false)), isTrue);
      expect(
          isPublishVideoPassthroughEligible(
              _source(width: 1920, height: 1080, fps: 60)),
          isTrue);
      expect(
          isPublishVideoPassthroughEligible(_source(width: 1080, height: 2400)),
          isTrue,
          reason: 'a tall 1080-wide recording is still 1080p class');
    });

    for (final (label, source) in <(String, PublishVideoSource)>[
      ('HEVC', _source(codec: 'hevc')),
      ('MP3 audio', _source(audioCodec: 'mp3')),
      ('variable rate', _source(fps: 29.6, realFps: 30)),
      ('NTSC 29.97', _source(fps: 30000 / 1001)),
      ('15 FPS', _source(fps: 15)),
      ('120 FPS', _source(fps: 120)),
      ('missing stream rate', _source(sameRealFps: false)),
      ('below 360', _source(width: 320, height: 568)),
      ('above 4096', _source(width: 2304, height: 4100)),
      ('4K', _source(width: 3840, height: 2160, fps: 60)),
      ('1440p', _source(width: 1440, height: 2560)),
      ('PQ HDR', _source(colorTransfer: 'smpte2084')),
      ('HLG HDR', _source(colorTransfer: 'arib-std-b67')),
      ('over the upload limit', _source(sizeBytes: publishUploadMaxBytes + 1)),
      ('WebM', _source(container: 'matroska,webm')),
      ('unknown container', _source(container: null)),
    ]) {
      test('$label is re-encoded', () {
        expect(isPublishVideoPassthroughEligible(source), isFalse);
      });
    }
  });

  group('plan per source', () {
    final cases = <({
      String label,
      PublishVideoSource source,
      Set<SocialPlatform> platforms,
      bool tikTok,
      _Size? main,
      bool passThrough,
      _Size? compact,
      _Portrait? portrait,
      Map<SocialPlatform, PublishVideoVariant> variants,
    })>[
      (
        label: '1080x1920@30 to all four uses one file',
        source: _source(),
        platforms: _allFour,
        tikTok: true,
        main: (1080, 1920, 30),
        passThrough: true,
        compact: null,
        portrait: null,
        variants: {
          _tikTok: _main,
          _youtube: _main,
          _instagram: _main,
          _facebook: _main
        },
      ),
      (
        label: '1080x1920@60 keeps 60 FPS in one file',
        source: _source(fps: 60, videoBitRate: 20000000),
        platforms: _allFour,
        tikTok: true,
        main: (1080, 1920, 60),
        passThrough: true,
        compact: null,
        portrait: null,
        variants: {
          _tikTok: _main,
          _youtube: _main,
          _instagram: _main,
          _facebook: _main
        },
      ),
      (
        label: '1080x1920@59.94 becomes constant 60',
        source: _source(fps: 60000 / 1001, videoBitRate: 20000000),
        platforms: _allFour,
        tikTok: true,
        main: (1080, 1920, 60),
        passThrough: false,
        compact: null,
        portrait: null,
        variants: {
          _tikTok: _main,
          _youtube: _main,
          _instagram: _main,
          _facebook: _main
        },
      ),
      (
        label: '120 FPS with TikTok is prepared once at 60',
        source: _source(fps: 120, videoBitRate: 30000000),
        platforms: _allFour,
        tikTok: true,
        main: (1080, 1920, 60),
        passThrough: false,
        compact: null,
        portrait: null,
        variants: {
          _tikTok: _main,
          _youtube: _main,
          _instagram: _main,
          _facebook: _main
        },
      ),
      (
        label: '120 FPS without TikTok sends a 60 FPS copy to Instagram '
            'and Facebook',
        source: _source(fps: 120, videoBitRate: 30000000),
        platforms: {_youtube, _instagram, _facebook},
        tikTok: false,
        main: null,
        passThrough: false,
        compact: (1080, 1920, 60),
        portrait: null,
        variants: {_youtube: _main, _instagram: _compact, _facebook: _compact},
      ),
      (
        label: '3840x2160 landscape to all four is one 1080p main and a '
            'padded copy',
        source: _source(
            width: 3840, height: 2160, duration: 60, videoBitRate: 45000000),
        platforms: _allFour,
        tikTok: true,
        main: (1920, 1080, 30),
        passThrough: false,
        compact: null,
        portrait: (1080, 608, 0, 656, 30),
        variants: {
          _tikTok: _main,
          _youtube: _portrait,
          _instagram: _main,
          _facebook: _portrait
        },
      ),
      (
        label: '2160x3840 vertical 4K is one 1080p file for all four',
        source: _source(
            width: 2160, height: 3840, duration: 60, videoBitRate: 45000000),
        platforms: _allFour,
        tikTok: true,
        main: (1080, 1920, 30),
        passThrough: false,
        compact: null,
        portrait: null,
        variants: {
          _tikTok: _main,
          _youtube: _main,
          _instagram: _main,
          _facebook: _main
        },
      ),
      (
        label: 'vertical 4K without TikTok is still one 1080p file',
        source: _source(
            width: 2160, height: 3840, duration: 60, videoBitRate: 45000000),
        platforms: {_youtube, _instagram, _facebook},
        tikTok: false,
        main: (1080, 1920, 30),
        passThrough: false,
        compact: null,
        portrait: null,
        variants: {_youtube: _main, _instagram: _main, _facebook: _main},
      ),
      (
        label: 'vertical 4K to YouTube alone is sent at 1080p too',
        source: _source(
            width: 2160, height: 3840, duration: 60, videoBitRate: 45000000),
        platforms: {_youtube},
        tikTok: false,
        main: (1080, 1920, 30),
        passThrough: false,
        compact: null,
        portrait: null,
        variants: {_youtube: _main},
      ),
      (
        label: '1440p at 60 FPS keeps its rate at 1080p class',
        source: _source(
            width: 1440, height: 2560, fps: 60, videoBitRate: 40000000),
        platforms: {_tikTok, _youtube},
        tikTok: true,
        main: (1080, 1920, 60),
        passThrough: false,
        compact: null,
        portrait: null,
        variants: {_tikTok: _main, _youtube: _main},
      ),
      (
        label: '1080x2400 (9:20) gets a padded Facebook copy',
        source: _source(width: 1080, height: 2400),
        platforms: {_facebook},
        tikTok: false,
        main: null,
        passThrough: false,
        compact: null,
        portrait: (864, 1920, 108, 0, 30),
        variants: {_facebook: _portrait},
      ),
      (
        label: '1080x1080 square keeps YouTube on main',
        source: _source(width: 1080, height: 1080),
        platforms: {_youtube, _facebook},
        tikTok: false,
        main: null,
        passThrough: false,
        compact: null,
        portrait: (1080, 1080, 0, 420, 30),
        variants: {_youtube: _main, _facebook: _portrait},
      ),
      (
        label: 'landscape without TikTok keeps Instagram on the original',
        source: _source(width: 1920, height: 1080),
        platforms: {_youtube, _instagram, _facebook},
        tikTok: false,
        main: null,
        passThrough: false,
        compact: null,
        portrait: (1080, 608, 0, 656, 30),
        variants: {
          _youtube: _portrait,
          _instagram: _main,
          _facebook: _portrait
        },
      ),
      (
        label: 'HDR HEVC with TikTok is tone-mapped once for all',
        source: _source(codec: 'hevc', colorTransfer: 'arib-std-b67'),
        platforms: {_tikTok, _instagram, _facebook},
        tikTok: true,
        main: (1080, 1920, 30),
        passThrough: false,
        compact: null,
        portrait: null,
        variants: {_tikTok: _main, _instagram: _main, _facebook: _main},
      ),
      (
        label: 'long 4K over the upload limit is prepared at 1080p class',
        source: _source(
            width: 2160, height: 3840, duration: 600, videoBitRate: 45000000),
        platforms: {_tikTok, _youtube},
        tikTok: true,
        main: (1080, 1920, 30),
        passThrough: false,
        compact: null,
        portrait: null,
        variants: {_tikTok: _main, _youtube: _main},
      ),
      (
        label: 'compliant 4K is prepared at 1080p class instead of passed '
            'through',
        source: _source(
            width: 2160, height: 3840, duration: 120, videoBitRate: 45000000),
        platforms: {_tikTok},
        tikTok: true,
        main: (1080, 1920, 30),
        passThrough: false,
        compact: null,
        portrait: null,
        variants: {_tikTok: _main},
      ),
      (
        label: 'variable rate (avg 29.6, r 30) becomes constant 30',
        source: _source(fps: 29.6, realFps: 30),
        platforms: {_tikTok},
        tikTok: true,
        main: (1080, 1920, 30),
        passThrough: false,
        compact: null,
        portrait: null,
        variants: {_tikTok: _main},
      ),
      (
        label: '25 FPS stays 25',
        source: _source(fps: 25),
        platforms: {_tikTok, _facebook},
        tikTok: true,
        main: (1080, 1920, 25),
        passThrough: true,
        compact: null,
        portrait: null,
        variants: {_tikTok: _main, _facebook: _main},
      ),
      (
        label: '24 FPS stays 24',
        source: _source(fps: 24),
        platforms: {_tikTok, _facebook},
        tikTok: true,
        main: (1080, 1920, 24),
        passThrough: true,
        compact: null,
        portrait: null,
        variants: {_tikTok: _main, _facebook: _main},
      ),
      (
        label: '23.976 FPS becomes constant 24',
        source: _source(fps: 24000 / 1001),
        platforms: {_tikTok},
        tikTok: true,
        main: (1080, 1920, 24),
        passThrough: false,
        compact: null,
        portrait: null,
        variants: {_tikTok: _main},
      ),
      (
        label: 'tiny 15 FPS screen recording is enlarged for TikTok at 30',
        source: _source(
            width: 288,
            height: 512,
            duration: 20,
            fps: 15,
            videoBitRate: 400000),
        platforms: {_tikTok, _instagram, _facebook},
        tikTok: true,
        main: (360, 640, 30),
        passThrough: false,
        compact: null,
        portrait: null,
        variants: {_tikTok: _main, _instagram: _main, _facebook: _main},
      ),
      (
        label: 'tiny 15 FPS without TikTok gets a 30 FPS copy',
        source: _source(
            width: 288,
            height: 512,
            duration: 20,
            fps: 15,
            videoBitRate: 400000),
        platforms: {_instagram, _facebook},
        tikTok: false,
        main: null,
        passThrough: false,
        compact: (288, 512, 30),
        portrait: null,
        variants: {_instagram: _compact, _facebook: _compact},
      ),
    ];

    for (final c in cases) {
      test(c.label, () {
        final plan = planPublishVideos(
            source: c.source,
            platforms: c.platforms,
            mainMustBePrepared: c.tikTok);
        final main = plan.main;
        expect(
            main == null
                ? null
                : (main.outputWidth, main.outputHeight, main.frameRate),
            c.main,
            reason: 'main');
        expect(plan.mainMayPassThrough, c.passThrough, reason: 'passthrough');
        expect(plan.mainUnsupported, isFalse);
        final compact = plan.compact;
        expect(
            compact == null
                ? null
                : (
                    compact.outputWidth,
                    compact.outputHeight,
                    compact.frameRate
                  ),
            c.compact,
            reason: 'compact');
        final portrait = plan.portrait;
        expect(
            portrait == null
                ? null
                : (
                    portrait.width,
                    portrait.height,
                    portrait.canvas!.x,
                    portrait.canvas!.y,
                    portrait.frameRate
                  ),
            c.portrait,
            reason: 'portrait');
        if (portrait != null) {
          expect((portrait.outputWidth, portrait.outputHeight), (1080, 1920));
        }
        expect(plan.platformVariants, c.variants);
        expect(plan.extraVariants, [
          if (c.compact != null) _compact,
          if (c.portrait != null) _portrait,
        ]);
        for (final variant in plan.platformVariants.values) {
          expect(plan.specFor(variant) != null || variant == _main, isTrue);
        }
      });
    }
  });

  group('encode settings', () {
    test('4K landscape makes a 1080p main and a padded copy at their own rates',
        () {
      final plan = planPublishVideos(
          source: _source(
              width: 3840, height: 2160, duration: 60, videoBitRate: 45000000),
          platforms: _allFour,
          mainMustBePrepared: true);
      expect((plan.main!.outputWidth, plan.main!.outputHeight), (1920, 1080));
      // The 1080p30 upload recommendation, not the 40 Mbps of a 4K file.
      expect(plan.main!.videoBitsPerSecond, 8000000);
      expect(plan.main!.audioSampleRate, isNull);
      expect(plan.main!.audioChannels, isNull);
      expect(plan.main!.audioBitsPerSecond, 192000);
      expect(plan.main!.maxFileBytes, publishUploadMaxBytes);
      expect(plan.main!.canvas, isNull);
      expect(plan.main!.maxVideoBitsPerSecond,
          instagramReelsMaxVideoBitsPerSecond,
          reason: 'the 1080p main goes to Instagram as well');
      expect(plan.compact, isNull);
      // Black bars are nearly free: the 1080x608 picture sets the rate.
      expect(plan.portrait!.videoBitsPerSecond, 5000000);
      expect(plan.portrait!.maxVideoBitsPerSecond, isNull);
      expect(plan.portrait!.audioSampleRate, 48000);
      expect(plan.portrait!.audioChannels, 2);
      expect(plan.portrait!.maxFileBytes, publishUploadMaxBytes);
      for (final spec in [plan.main!, plan.portrait!]) {
        expect(spec.toneMapHdr, isFalse);
      }
    });

    test('a 4K main is 1080p class at the 1080p rate, lower when long', () {
      final plan = planPublishVideos(
          source: _source(
              width: 2160, height: 3840, duration: 600, videoBitRate: 45000000),
          platforms: {_tikTok},
          mainMustBePrepared: true);
      // 500 MiB * 0.9 * 8 / 600 s - 192 kbps fits under the 8 Mbps cap.
      expect(plan.main!.videoBitsPerSecond, 6099000);
      final shorter = planPublishVideos(
          source: _source(
              width: 2160, height: 3840, duration: 120, videoBitRate: 45000000),
          platforms: {_tikTok},
          mainMustBePrepared: true);
      expect((shorter.main!.outputWidth, shorter.main!.outputHeight),
          (1080, 1920));
      expect(shorter.main!.videoBitsPerSecond, 8000000);
    });

    test('tiny and light sources are not inflated to the output floor', () {
      final plan = planPublishVideos(
          source: _source(
              width: 288,
              height: 512,
              duration: 20,
              fps: 15,
              videoBitRate: 400000),
          platforms: {_tikTok},
          mainMustBePrepared: true);
      // 400 kbps * 1.5 instead of the 4 Mbps floor of a 360x640 frame.
      expect(plan.main!.videoBitsPerSecond, 600000);
    });

    test('HDR is tone-mapped in every copy', () {
      final plan = planPublishVideos(
          source: _source(
              width: 1920,
              height: 1080,
              codec: 'hevc',
              colorTransfer: 'smpte2084'),
          platforms: {_tikTok, _facebook, _youtube},
          mainMustBePrepared: true);
      expect(plan.main!.toneMapHdr, isTrue);
      expect(plan.portrait!.toneMapHdr, isTrue);
      expect(plan.platformVariants,
          {_tikTok: _main, _youtube: _portrait, _facebook: _portrait});
      final withoutTikTok = planPublishVideos(
          source: _source(codec: 'hevc', colorTransfer: 'arib-std-b67'),
          platforms: {_instagram, _facebook},
          mainMustBePrepared: false);
      expect(withoutTikTok.main, isNotNull,
          reason: 'HDR is converted to SDR even without TikTok');
      expect(withoutTikTok.main!.toneMapHdr, isTrue);
      expect(withoutTikTok.mainMayPassThrough, isFalse);
      expect(withoutTikTok.mainUnsupported, isFalse);
      expect(withoutTikTok.platformVariants,
          {_instagram: _main, _facebook: _main});
      final sdr = planPublishVideos(
          source: _source(codec: 'hevc'),
          platforms: {_instagram, _facebook},
          mainMustBePrepared: false);
      expect(sdr.main, isNull, reason: 'SDR without TikTok stays untouched');
    });

    test('HDR without TikTok picks each file from the tone-mapped main', () {
      final plan = planPublishVideos(
          source: _source(
              width: 2160,
              height: 3840,
              codec: 'hevc',
              colorTransfer: 'smpte2084',
              videoBitRate: 45000000),
          platforms: {_facebook},
          mainMustBePrepared: false);
      expect((plan.main!.outputWidth, plan.main!.outputHeight), (1080, 1920));
      expect(plan.main!.toneMapHdr, isTrue);
      expect(plan.mainUnsupported, isFalse);
      // The 4K original would need compact; the 1080p-class H.264 main
      // suits Facebook as it is.
      expect(plan.platformVariants, {_facebook: _main});
      expect(plan.compact, isNull);
    });

    test('an HDR shape TikTok cannot take does not block other channels', () {
      final plan = planPublishVideos(
          source: _source(
              width: 2,
              height: 8192,
              codec: 'hevc',
              colorTransfer: 'smpte2084'),
          platforms: {_youtube, _facebook},
          mainMustBePrepared: false);
      expect(plan.main, isNull);
      expect(plan.mainUnsupported, isFalse);
      expect(plan.mainMayPassThrough, isFalse);
    });

    test('Instagram gets compact above 25 Mbps or 300 MB', () {
      final heavy = planPublishVideos(
          source: _source(videoBitRate: 30000000),
          platforms: {_instagram},
          mainMustBePrepared: false);
      expect(heavy.platformVariants, {_instagram: _compact});
      expect(heavy.compact!.videoBitsPerSecond, 8000000);
      final large = planPublishVideos(
          source: _source(duration: 300, videoBitRate: 16000000),
          platforms: {_instagram},
          mainMustBePrepared: false);
      expect(large.platformVariants, {_instagram: _compact});
      // 300 MB * 0.9 * 8 / 300 s - 192 kbps, under the 8 Mbps cap.
      expect(large.compact!.videoBitsPerSecond, 7008000);
      final atLimit = planPublishVideos(
          source: _source(videoBitRate: 25000000),
          platforms: {_instagram},
          mainMustBePrepared: false);
      expect(atLimit.platformVariants, {_instagram: _main},
          reason: 'an original within the 25 Mbps limit is sent as it is');
    });

    test('a main Instagram may take keeps under its 25 Mbps limit', () {
      expect(instagramReelsMaxVideoBitsPerSecond, 25000000);
      expect(instagramReelsTargetVideoBitsPerSecond, 20000000);
      final source = _source(
          width: 1440,
          height: 2560,
          fps: 60,
          codec: 'hevc',
          videoBitRate: 40000000);
      final withInstagram = planPublishVideos(
          source: source,
          platforms: {_tikTok, _instagram},
          mainMustBePrepared: true);
      // The 1080p60 recommendation is already under the 20 Mbps target.
      expect(withInstagram.main!.videoBitsPerSecond, 12000000);
      expect(withInstagram.main!.maxVideoBitsPerSecond, 25000000);
      expect(
          withInstagram.platformVariants, {_tikTok: _main, _instagram: _main});
      final tikTokOnly = planPublishVideos(
          source: source, platforms: {_tikTok}, mainMustBePrepared: true);
      expect(tikTokOnly.main!.videoBitsPerSecond, 12000000);
      expect(tikTokOnly.main!.maxVideoBitsPerSecond, isNull);
      final wide = planPublishVideos(
          source: _source(
              width: 2560, height: 1440, fps: 60, videoBitRate: 40000000),
          platforms: {_tikTok, _instagram},
          mainMustBePrepared: true);
      expect((wide.main!.outputWidth, wide.main!.outputHeight), (1920, 1080));
      expect(wide.main!.videoBitsPerSecond, 12000000);
      expect(wide.platformVariants[_instagram], _main,
          reason: 'the 1920-wide main suits Instagram, so no compact copy');
      expect(wide.compact, isNull);
    });

    test('an over-limit render retries once at 75 percent of its bitrate', () {
      final compact = planPublishVideos(
              source: _source(videoBitRate: 30000000),
              platforms: {_instagram},
              mainMustBePrepared: false)
          .compact!;
      final lower = publishVideoSpecAtLowerBitrate(compact);
      expect(lower.videoBitsPerSecond, 6000000);
      expect(lower.maxVideoBitsPerSecond, compact.maxVideoBitsPerSecond);
      expect((lower.frameRate, lower.outputWidth, lower.audioSampleRate),
          (compact.frameRate, compact.outputWidth, compact.audioSampleRate));
    });

    test('a duration problem is left to preflight instead of a copy', () {
      final plan = planPublishVideos(
          source: _source(duration: 1000, videoBitRate: 2000000),
          platforms: {_instagram, _facebook},
          mainMustBePrepared: false);
      expect(plan.platformVariants, {_instagram: _main, _facebook: _main});
      expect(plan.compact, isNull);
    });

    test('codecs Instagram and Facebook refuse get the compact copy', () {
      final plan = planPublishVideos(
          source: _source(codec: 'vp9', container: 'matroska,webm'),
          platforms: {_instagram, _facebook, _youtube},
          mainMustBePrepared: false);
      expect(plan.platformVariants,
          {_youtube: _main, _instagram: _compact, _facebook: _compact});
    });

    test('a 96 kHz or surround track sends Instagram the stereo copy', () {
      for (final source in [
        _source(sampleRate: 96000),
        _source(channels: 6),
      ]) {
        final plan = planPublishVideos(
            source: source,
            platforms: {_tikTok, _instagram},
            mainMustBePrepared: true);
        expect(plan.platformVariants, {_tikTok: _main, _instagram: _compact});
        expect(plan.compact!.audioSampleRate, 48000);
        expect(plan.compact!.audioChannels, 2);
      }
    });

    test('an impossible TikTok aspect is reported instead of uploaded', () {
      final plan = planPublishVideos(
          source: _source(width: 2, height: 8192),
          platforms: {_tikTok, _youtube},
          mainMustBePrepared: true);
      expect(plan.main, isNull);
      expect(plan.mainUnsupported, isTrue);
      expect(plan.mainMayPassThrough, isFalse);
    });

    test('a larger-than-1080p frame has one 1080p-class retry', () {
      final source = _source(
          width: 3840, height: 2160, duration: 60, videoBitRate: 45000000);
      final plan = planPublishVideos(
          source: source, platforms: _allFour, mainMustBePrepared: true);
      expect(publishVideoSpecAt1080Class(plan.main!, source), isNull,
          reason: 'every planned main is 1080p class already');
      expect(publishVideoSpecAt1080Class(plan.portrait!, source), isNull);
      // A larger spec (one an older plan made) still has its retry.
      const large = PublishVideoEncodeSpec(
        variant: _main,
        width: 3840,
        height: 2160,
        frameRate: 30,
        videoBitsPerSecond: 40000000,
        maxFileBytes: publishUploadMaxBytes,
      );
      final retry = publishVideoSpecAt1080Class(large, source)!;
      expect((retry.outputWidth, retry.outputHeight), (1920, 1080));
      expect(retry.videoBitsPerSecond, 8000000);
      expect(retry.variant, _main);
      expect(retry.frameRate, 30);
      expect(publishVideoSpecAt1080Class(retry, source), isNull);
    });
  });

  group('Facebook file rule', () {
    PublishMediaMetadata media({
      int width = 1080,
      int height = 1920,
      double fps = 30,
      String codec = 'h264',
    }) =>
        PublishMediaMetadata(
          durationSeconds: 30,
          width: width,
          height: height,
          sizeBytes: 1000,
          videoCodec: codec,
          fps: fps,
        );

    test('accepts 9:16 1080p class at 24-60 FPS in H.264 or HEVC', () {
      expect(facebookReelsAcceptsVideo(media()), isTrue);
      expect(facebookReelsAcceptsVideo(media(codec: 'hevc')), isTrue);
      expect(facebookReelsAcceptsVideo(media(fps: 24000 / 1001)), isTrue);
      expect(facebookReelsAcceptsVideo(media(fps: 60)), isTrue);
      expect(
          facebookReelsAcceptsVideo(media(width: 720, height: 1280)), isTrue);
    });

    test('refuses other rates, sizes, shapes and codecs', () {
      expect(facebookReelsAcceptsVideo(media(fps: 23.9)), isFalse);
      expect(facebookReelsAcceptsVideo(media(fps: 120)), isFalse);
      expect(
          facebookReelsAcceptsVideo(media(width: 2160, height: 3840)), isFalse);
      expect(
          facebookReelsAcceptsVideo(media(width: 1920, height: 1080)), isFalse);
      expect(facebookReelsAcceptsVideo(media(codec: 'vp9')), isFalse);
    });
  });

  test('reads a publish probe as the planning source', () {
    const metadata = PublishMediaMetadata(
      durationSeconds: 12.5,
      width: 1080,
      height: 1920,
      sizeBytes: 4000000,
      hasAudio: true,
      videoCodec: 'h264',
      audioCodec: 'aac',
      fps: 30,
      realFps: 30,
      sampleRate: 44100,
      channels: 2,
      container: 'mov,mp4,m4a,3gp,3g2,mj2',
      videoBitRate: 2400000,
      formatBitRate: 2560000,
      audioBitRate: 128000,
      colorTransfer: 'bt709',
    );
    final source = PublishVideoSource.fromMediaMetadata(metadata)!;
    expect((source.width, source.height), (1080, 1920));
    expect(source.durationSeconds, 12.5);
    expect(source.sizeBytes, 4000000);
    expect((source.averageFrameRate, source.realFrameRate), (30, 30));
    expect(source.estimatedVideoBitsPerSecond, 2400000);
    expect(source.formatBitRate, 2560000);
    expect(source.audioBitRate, 128000);
    expect((source.audioSampleRate, source.audioChannels), (44100, 2));
    expect(source.isHdr, isFalse);
    expect(isPublishVideoPassthroughEligible(source), isTrue);
    for (final missing in [
      const PublishMediaMetadata(
          durationSeconds: null, width: 1080, height: 1920, sizeBytes: 1),
      const PublishMediaMetadata(
          durationSeconds: 1, width: null, height: 1920, sizeBytes: 1),
      const PublishMediaMetadata(
          durationSeconds: 1,
          width: 1080,
          height: 1920,
          sizeBytes: 1,
          hasVideo: false),
    ]) {
      expect(PublishVideoSource.fromMediaMetadata(missing), isNull);
    }
  });

  test('HDR above 1080p class is prepared at 1080p class for every copy', () {
    final plan = planPublishVideos(
        source: _source(
            width: 2160,
            height: 3840,
            fps: 60,
            codec: 'hevc',
            colorTransfer: 'arib-std-b67',
            videoBitRate: 45000000),
        platforms: _allFour,
        mainMustBePrepared: true);
    expect((plan.main!.outputWidth, plan.main!.outputHeight), (1080, 1920));
    expect(plan.main!.frameRate, 60);
    expect(plan.main!.toneMapHdr, isTrue);
    // Tone-mapped to SDR, so the SDR 1080p60 recommendation applies.
    expect(plan.main!.videoBitsPerSecond, 12000000);
    expect(plan.mainMayPassThrough, isFalse);
    // The 1080p-class main now suits Instagram and Facebook as well.
    expect(plan.platformVariants, {
      _tikTok: _main,
      _youtube: _main,
      _instagram: _main,
      _facebook: _main,
    });
    final sdr = planPublishVideos(
        source:
            _source(width: 2160, height: 3840, fps: 60, videoBitRate: 45000000),
        platforms: {_tikTok},
        mainMustBePrepared: true);
    expect((sdr.main!.outputWidth, sdr.main!.outputHeight), (1080, 1920),
        reason: 'SDR above 1080p class is prepared at 1080p class too');
    expect(sdr.main!.toneMapHdr, isFalse);
  });

  test('a higher frame rate has one lower-rate retry with its own bitrate', () {
    expect(publishLowerFrameRate(60), 30);
    expect(publishLowerFrameRate(50), 25,
        reason: 'half of 50 keeps the motion even, unlike 30');
    for (final rate in [30, 25, 24]) {
      expect(publishLowerFrameRate(rate), isNull);
    }
    final source = _source(fps: 60, videoBitRate: 20000000);
    final plan = planPublishVideos(
        source: source, platforms: {_tikTok}, mainMustBePrepared: true);
    final retry = publishVideoSpecAtLowerFrameRate(plan.main!, source)!;
    expect(retry.frameRate, 30);
    expect((retry.outputWidth, retry.outputHeight), (1080, 1920));
    expect(plan.main!.videoBitsPerSecond, 12000000);
    expect(retry.videoBitsPerSecond, 8000000);
    expect(retry.variant, _main);
    expect(retry.maxFileBytes, plan.main!.maxFileBytes);
    expect(publishVideoSpecAtLowerFrameRate(retry, source), isNull);
    final compact = planPublishVideos(
            source: _source(fps: 120, videoBitRate: 30000000),
            platforms: {_instagram},
            mainMustBePrepared: false)
        .compact!;
    final compactRetry = publishVideoSpecAtLowerFrameRate(
        compact, _source(fps: 120, videoBitRate: 30000000))!;
    expect(compactRetry.audioSampleRate, 48000);
    expect(compactRetry.audioChannels, 2);
    expect(compactRetry.videoBitsPerSecond, 8000000);
    expect(compactRetry.maxVideoBitsPerSecond,
        instagramReelsMaxVideoBitsPerSecond);
    final portrait = planPublishVideos(
            source: _source(width: 1920, height: 1080, fps: 50),
            platforms: {_facebook},
            mainMustBePrepared: false)
        .portrait!;
    final portraitRetry = publishVideoSpecAtLowerFrameRate(
        portrait, _source(width: 1920, height: 1080, fps: 50))!;
    expect(portrait.frameRate, 50);
    expect(portraitRetry.frameRate, 25);
    expect(portraitRetry.canvas!.y, portrait.canvas!.y);
    expect((portraitRetry.width, portraitRetry.height), (1080, 608));
    expect(
        publishVideoSpecAtLowerFrameRate(
            planPublishVideos(
                    source: _source(fps: 25),
                    platforms: {_tikTok},
                    mainMustBePrepared: true)
                .main!,
            _source(fps: 25)),
        isNull);
  });

  test('a render may take longer for long, large, fast or tone-mapped clips',
      () {
    Duration timeout(double? seconds,
            {int width = 1080,
            int height = 1920,
            int fps = 30,
            bool toneMap = false,
            double cost = 1}) =>
        publishVideoRenderTimeout(
            durationSeconds: seconds,
            width: width,
            height: height,
            frameRate: fps,
            toneMap: toneMap,
            costFactor: cost);
    expect(timeout(10), publishRenderTimeoutFloor);
    // A minute plus 2 s per second of a 1080p30 clip.
    expect(timeout(60), const Duration(minutes: 3));
    expect(timeout(60, fps: 60), const Duration(minutes: 5));
    expect(timeout(60, toneMap: true), const Duration(minutes: 9));
    expect(timeout(60, width: 2160, height: 3840), const Duration(minutes: 9));
    expect(timeout(600, fps: 60), publishRenderTimeoutCeiling);
    expect(timeout(null), publishRenderTimeoutCeiling);
    expect(timeout(double.nan), publishRenderTimeoutCeiling);
    expect(timeout(120, cost: .1), publishRenderTimeoutFloor);
    expect(timeout(60, width: 360, height: 640), const Duration(minutes: 3),
        reason: 'small frames never shorten the plain 1080p allowance');
  });

  test('a render budget follows the larger of the input and the output', () {
    Duration timeout(
            {int width = 1080,
            int height = 1920,
            int fps = 30,
            int? inputWidth,
            int? inputHeight,
            double? inputFps}) =>
        publishVideoRenderTimeout(
            durationSeconds: 60,
            width: width,
            height: height,
            frameRate: fps,
            inputWidth: inputWidth,
            inputHeight: inputHeight,
            inputFrameRate: inputFps);
    // Decoding a 4K source dominates even when the copy is 1080p.
    expect(timeout(inputWidth: 2160, inputHeight: 3840),
        const Duration(minutes: 9));
    expect(timeout(width: 2160, height: 3840, inputWidth: 1080),
        const Duration(minutes: 9),
        reason: 'an incomplete input size is ignored, the output still counts');
    // A 60 FPS source decodes every frame even for a 30 FPS copy.
    expect(timeout(inputWidth: 1080, inputHeight: 1920, inputFps: 60),
        const Duration(seconds: 60 + 240));
    expect(timeout(inputWidth: 360, inputHeight: 640, inputFps: 24),
        const Duration(minutes: 3),
        reason: 'a smaller or slower input never shortens the output budget');
    expect(timeout(inputFps: double.nan), const Duration(minutes: 3));
    expect(publishRenderStallTimeout, const Duration(seconds: 75));
  });

  group('main within caps', () {
    final source = _source(
        width: 1440,
        height: 2560,
        fps: 60,
        videoBitRate: 40000000,
        codec: 'hevc',
        sampleRate: 44100,
        channels: 1);

    test('without caps it is TikTok\'s planned main', () {
      final planned = planPublishVideos(
              source: source, platforms: {_tikTok}, mainMustBePrepared: true)
          .main!;
      final spec = publishMainSpecWithinCaps(source)!;
      expect((spec.width, spec.height, spec.frameRate),
          (planned.width, planned.height, planned.frameRate));
      expect(spec.videoBitsPerSecond, planned.videoBitsPerSecond);
      expect((spec.width, spec.height), (1080, 1920));
      expect(spec.videoBitsPerSecond, 12000000);
      expect(spec.maxFileBytes, publishUploadMaxBytes);
      expect(spec.maxVideoBitsPerSecond, isNull);
      expect(spec.audioSampleRate, isNull);
    });

    test('keeps the file, bitrate and audio limits of a given spec', () {
      const caps = PublishVideoEncodeSpec(
        variant: _compact,
        width: 1,
        height: 1,
        frameRate: 30,
        videoBitsPerSecond: 1,
        audioSampleRate: 48000,
        audioChannels: 2,
        maxFileBytes: instagramReelsMaxFileBytes,
        maxVideoBitsPerSecond: instagramReelsMaxVideoBitsPerSecond,
      );
      final spec = publishMainSpecWithinCaps(source, caps: caps)!;
      expect(spec.variant, _main);
      expect((spec.width, spec.height, spec.frameRate), (1080, 1920, 60),
          reason: 'the frame and rate come from the source, not the caps');
      // The 1080p60 recommendation is under the caps' 20 Mbps target.
      expect(spec.videoBitsPerSecond, 12000000);
      expect(spec.maxVideoBitsPerSecond, instagramReelsMaxVideoBitsPerSecond);
      expect(spec.maxFileBytes, instagramReelsMaxFileBytes);
      expect((spec.audioSampleRate, spec.audioChannels), (48000, 2));
    });

    test('a smaller upload limit still wins over a looser spec', () {
      const caps = PublishVideoEncodeSpec(
        variant: _compact,
        width: 1,
        height: 1,
        frameRate: 30,
        videoBitsPerSecond: 1,
        maxFileBytes: instagramReelsMaxFileBytes,
      );
      final spec = publishMainSpecWithinCaps(source,
          caps: caps, uploadMaxBytes: 100000000)!;
      expect(spec.maxFileBytes, 100000000);
    });

    test('an impossible TikTok aspect has no main', () {
      expect(
          publishMainSpecWithinCaps(_source(width: 4000, height: 200)), isNull);
    });
  });

  group('shrinking a large upload', () {
    test('a 1080p30 file at a phone camera rate becomes 8 Mbps', () {
      final spec = publishShrinkSpec(_source(videoBitRate: 20000000),
          forInstagram: false)!;
      expect(spec.variant, _main);
      expect((spec.width, spec.height, spec.frameRate), (1080, 1920, 30));
      expect(spec.videoBitsPerSecond, publishVideoBitrate1080Standard);
      expect(spec.maxVideoBitsPerSecond, isNull);
      expect(spec.toneMapHdr, isFalse);
      expect(spec.canvas, isNull);
      expect(spec.cropToFill, isFalse);
    });

    test('a 60 FPS file keeps its rate at 12 Mbps', () {
      final spec = publishShrinkSpec(_source(fps: 60, videoBitRate: 30000000),
          forInstagram: false)!;
      expect(spec.frameRate, 60);
      expect(spec.videoBitsPerSecond, publishVideoBitrate1080High);
    });

    test('a smaller frame aims at its own size\'s rate', () {
      final spec = publishShrinkSpec(
          _source(width: 720, height: 1280, videoBitRate: 12000000),
          forInstagram: false)!;
      expect((spec.width, spec.height), (720, 1280));
      expect(spec.videoBitsPerSecond, publishVideoBitrate720Standard);
    });

    test('a file Instagram takes keeps under Instagram\'s hard limit', () {
      final spec = publishShrinkSpec(_source(videoBitRate: 24000000),
          forInstagram: true)!;
      expect(spec.videoBitsPerSecond, publishVideoBitrate1080Standard);
      expect(spec.maxVideoBitsPerSecond, instagramReelsMaxVideoBitsPerSecond);
    });

    test('a file near or below the rate an encode would use is left alone',
        () {
      // 1.5 times 8 Mbps is where shrinking starts for 1080p30.
      expect(publishShrinkSpec(_source(videoBitRate: 11900000),
          forInstagram: false), isNull);
      expect(publishShrinkSpec(_source(videoBitRate: 8000000),
          forInstagram: false), isNull);
      expect(publishShrinkSpec(_source(videoBitRate: 12000000),
          forInstagram: false), isNotNull);
    });

    test('a file without a rate reading is left alone', () {
      final source = PublishVideoSource(
        width: 1080,
        height: 1920,
        durationSeconds: 30,
        sizeBytes: 0,
        averageFrameRate: 30,
        realFrameRate: 30,
        videoCodec: 'h264',
        hasAudio: false,
        container: 'mov,mp4,m4a,3gp,3g2,mj2',
      );
      expect(source.estimatedVideoBitsPerSecond, isNull);
      expect(publishShrinkSpec(source, forInstagram: false), isNull);
    });

    test('HDR, above-1080p and squeezed files are left to the send', () {
      expect(
          publishShrinkSpec(
              _source(videoBitRate: 30000000, colorTransfer: 'smpte2084'),
              forInstagram: false),
          isNull);
      expect(
          publishShrinkSpec(
              _source(width: 2160, height: 3840, videoBitRate: 60000000),
              forInstagram: false),
          isNull);
      final squeezed = PublishVideoSource(
        width: 1080,
        height: 1920,
        durationSeconds: 30,
        sizeBytes: 75000000,
        averageFrameRate: 30,
        realFrameRate: 30,
        videoCodec: 'h264',
        videoBitRate: 20000000,
        hasAudio: false,
        container: 'mov,mp4,m4a,3gp,3g2,mj2',
        pixelAspectRatio: 1.333,
      );
      expect(publishShrinkSpec(squeezed, forInstagram: false), isNull);
    });
  });

  test('FFmpeg progress is read from its latest block', () {
    expect(readFfmpegProgressSeconds('out_time_us=1500000\nprogress=continue'),
        1.5);
    expect(
        readFfmpegProgressSeconds(
            'out_time_us=1000000\nprogress=continue\nout_time_us=2500000\n'),
        2.5);
    expect(readFfmpegProgressSeconds('out_time=00:01:02.500000\n'), 62.5);
    expect(readFfmpegProgressSeconds('progress=continue'), isNull);
  });

  test('content types tell MP4 from MOV by brand, then extension', () {
    String type(String? container, String? brand, String name) =>
        publishVideoContentType(
            container: container, majorBrand: brand, fileName: name);
    const iso = 'mov,mp4,m4a,3gp,3g2,mj2';
    expect(type(iso, 'isom', 'a.mov'), 'video/mp4');
    expect(type(iso, 'mp42', 'a.MOV'), 'video/mp4');
    expect(type(iso, 'qt  ', 'a.mp4'), 'video/quicktime');
    expect(type(iso, null, 'IMG_0001.MOV'), 'video/quicktime');
    expect(type(iso, null, 'clip.mp4'), 'video/mp4');
    expect(type(iso, null, 'clip'), 'video/mp4');
    expect(type('matroska,webm', null, 'a.webm'), 'video/webm');
    expect(type('matroska,webm', null, 'a.mkv'), 'video/x-matroska');
    expect(type(null, null, 'a.MOV'), 'video/quicktime');
    expect(type(null, null, 'a.mp4'), 'video/mp4');
    expect(type(null, null, 'a.avi'), 'application/octet-stream');
  });
}
