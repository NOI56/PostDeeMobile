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
    test('caps and floors follow the output short side and rate', () {
      for (final (width, height, fps, cap) in <(int, int, int, int)>[
        (360, 640, 30, 8000000),
        (720, 1280, 30, 8000000),
        (720, 1280, 60, 12000000),
        (721, 1280, 30, 16000000),
        (1080, 1920, 30, 16000000),
        (1080, 1920, 50, 24000000),
        (1920, 1080, 60, 24000000),
        (1081, 1920, 30, 40000000),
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
      expect(rate(_source(videoBitRate: 12000000)), 15000000);
      expect(rate(_source(videoBitRate: 30000000)), 16000000);
      expect(rate(_source(videoBitRate: 1100000)), 1650000,
          reason: 'a light source gets at most 1.5 times its own rate');
      expect(rate(_source(videoBitRate: 6000000)), 8000000,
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
      expect(rate(_source(videoBitRate: 30000000), fps: 60), 24000000);
      expect(rate(_source(videoBitRate: 45000000), width: 2160, height: 3840),
          40000000);
      expect(rate(_source(videoBitRate: 12345678)), 15432000,
          reason: 'rounded down to whole kilobits');
    });

    test('an unknown source rate uses the cap', () {
      expect(rate(_source(videoBitRate: null, sizeBytes: 0)), 16000000);
    });

    test('an explicit video ceiling also lowers the floor', () {
      expect(
          rate(_source(videoBitRate: 30000000),
              width: 1920, height: 1080, fps: 60, maxVideo: 20000000),
          20000000);
      expect(
          rate(_source(videoBitRate: 7000000),
              width: 1920, height: 1080, fps: 60, maxVideo: 20000000),
          10000000);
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
              _source(width: 3840, height: 2160, fps: 60)),
          isTrue);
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
        label: '3840x2160 landscape to all four',
        source: _source(
            width: 3840, height: 2160, duration: 60, videoBitRate: 45000000),
        platforms: _allFour,
        tikTok: true,
        main: (3840, 2160, 30),
        passThrough: true,
        compact: (1920, 1080, 30),
        portrait: (1080, 608, 0, 656, 30),
        variants: {
          _tikTok: _main,
          _youtube: _portrait,
          _instagram: _compact,
          _facebook: _portrait
        },
      ),
      (
        label: '2160x3840 vertical 4K',
        source: _source(
            width: 2160, height: 3840, duration: 60, videoBitRate: 45000000),
        platforms: _allFour,
        tikTok: true,
        main: (2160, 3840, 30),
        passThrough: true,
        compact: (1080, 1920, 30),
        portrait: null,
        variants: {
          _tikTok: _main,
          _youtube: _main,
          _instagram: _compact,
          _facebook: _compact
        },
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
        label: '4K that fits at a lower rate stays 4K',
        source: _source(
            width: 2160, height: 3840, duration: 120, videoBitRate: 45000000),
        platforms: {_tikTok},
        tikTok: true,
        main: (2160, 3840, 30),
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
    test('4K landscape files carry their own rates and audio', () {
      final plan = planPublishVideos(
          source: _source(
              width: 3840, height: 2160, duration: 60, videoBitRate: 45000000),
          platforms: _allFour,
          mainMustBePrepared: true);
      expect(plan.main!.videoBitsPerSecond, 40000000);
      expect(plan.main!.audioSampleRate, isNull);
      expect(plan.main!.audioChannels, isNull);
      expect(plan.main!.audioBitsPerSecond, 192000);
      expect(plan.main!.maxFileBytes, publishUploadMaxBytes);
      expect(plan.main!.canvas, isNull);
      expect(plan.compact!.videoBitsPerSecond, 16000000);
      expect(plan.compact!.audioSampleRate, 48000);
      expect(plan.compact!.audioChannels, 2);
      expect(plan.compact!.maxFileBytes, instagramReelsMaxFileBytes);
      // Black bars are nearly free: the 1080x608 picture sets the rate.
      expect(plan.portrait!.videoBitsPerSecond, 8000000);
      expect(plan.portrait!.audioSampleRate, 48000);
      expect(plan.portrait!.audioChannels, 2);
      expect(plan.portrait!.maxFileBytes, publishUploadMaxBytes);
      for (final spec in [plan.main!, plan.compact!, plan.portrait!]) {
        expect(spec.toneMapHdr, isFalse);
      }
    });

    test('the long 4K main fits the upload limit at 1080p class', () {
      final plan = planPublishVideos(
          source: _source(
              width: 2160, height: 3840, duration: 600, videoBitRate: 45000000),
          platforms: {_tikTok},
          mainMustBePrepared: true);
      expect(plan.main!.videoBitsPerSecond, 6099000);
      final shorter = planPublishVideos(
          source: _source(
              width: 2160, height: 3840, duration: 120, videoBitRate: 45000000),
          platforms: {_tikTok},
          mainMustBePrepared: true);
      // 500 MiB * 0.9 * 8 / 120 s - 192 kbps, above the 20 Mbps 4K floor.
      expect(shorter.main!.videoBitsPerSecond, 31265000);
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
      final untouched = planPublishVideos(
          source: _source(codec: 'hevc', colorTransfer: 'arib-std-b67'),
          platforms: {_instagram, _facebook},
          mainMustBePrepared: false);
      expect(untouched.main, isNull);
      expect(untouched.platformVariants, {_instagram: _main, _facebook: _main},
          reason: 'HEVC HDR within their limits is accepted as is');
    });

    test('Instagram gets compact above 25 Mbps or 300 MB', () {
      final heavy = planPublishVideos(
          source: _source(videoBitRate: 30000000),
          platforms: {_instagram},
          mainMustBePrepared: false);
      expect(heavy.platformVariants, {_instagram: _compact});
      expect(heavy.compact!.videoBitsPerSecond, 16000000);
      final large = planPublishVideos(
          source: _source(duration: 200, videoBitRate: 16000000),
          platforms: {_instagram},
          mainMustBePrepared: false);
      expect(large.platformVariants, {_instagram: _compact});
      // 300 MB * 0.9 * 8 / 200 s - 192 kbps.
      expect(large.compact!.videoBitsPerSecond, 10608000);
      final atLimit = planPublishVideos(
          source: _source(videoBitRate: 25000000),
          platforms: {_instagram},
          mainMustBePrepared: false);
      expect(atLimit.platformVariants, {_instagram: _main});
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
      final retry = publishVideoSpecAt1080Class(plan.main!, source)!;
      expect((retry.outputWidth, retry.outputHeight), (1920, 1080));
      expect(retry.videoBitsPerSecond, 16000000);
      expect(retry.variant, _main);
      expect(retry.frameRate, 30);
      expect(publishVideoSpecAt1080Class(retry, source), isNull);
      expect(publishVideoSpecAt1080Class(plan.portrait!, source), isNull);
      expect(publishVideoSpecAt1080Class(plan.compact!, source), isNull);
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
    expect(plan.main!.videoBitsPerSecond, 24000000);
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
    expect((sdr.main!.outputWidth, sdr.main!.outputHeight), (2160, 3840),
        reason: 'SDR keeps its own size');
  });

  test('a higher frame rate has one 30 FPS retry with its own bitrate', () {
    final source = _source(fps: 60, videoBitRate: 20000000);
    final plan = planPublishVideos(
        source: source, platforms: {_tikTok}, mainMustBePrepared: true);
    final retry = publishVideoSpecAt30Fps(plan.main!, source)!;
    expect(retry.frameRate, 30);
    expect((retry.outputWidth, retry.outputHeight), (1080, 1920));
    expect(plan.main!.videoBitsPerSecond, 24000000);
    expect(retry.videoBitsPerSecond, 16000000);
    expect(retry.variant, _main);
    expect(retry.maxFileBytes, plan.main!.maxFileBytes);
    expect(publishVideoSpecAt30Fps(retry, source), isNull);
    final compact = planPublishVideos(
            source: _source(fps: 120, videoBitRate: 30000000),
            platforms: {_instagram},
            mainMustBePrepared: false)
        .compact!;
    final compactRetry = publishVideoSpecAt30Fps(
        compact, _source(fps: 120, videoBitRate: 30000000))!;
    expect(compactRetry.audioSampleRate, 48000);
    expect(compactRetry.audioChannels, 2);
    expect(compactRetry.videoBitsPerSecond, 16000000);
    final portrait = planPublishVideos(
            source: _source(width: 1920, height: 1080, fps: 50),
            platforms: {_facebook},
            mainMustBePrepared: false)
        .portrait!;
    final portraitRetry = publishVideoSpecAt30Fps(
        portrait, _source(width: 1920, height: 1080, fps: 50))!;
    expect(portraitRetry.canvas!.y, portrait.canvas!.y);
    expect((portraitRetry.width, portraitRetry.height), (1080, 608));
    expect(
        publishVideoSpecAt30Fps(
            planPublishVideos(
                    source: _source(fps: 25),
                    platforms: {_tikTok},
                    mainMustBePrepared: true)
                .main!,
            _source(fps: 25)),
        isNull);
  });
}
