import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/media3_render_check.dart';
import 'package:postdee_mobile/features/uploader/native_media_render.dart';
import 'package:postdee_mobile/features/uploader/publish_media3_render.dart';
import 'package:postdee_mobile/features/uploader/publish_picture_shape.dart';
import 'package:postdee_mobile/features/uploader/publish_video_plan.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';

/// What a fake Media3 render does with its request.
typedef _Media3Answer = Future<Media3RenderOutcome> Function(
    MediaRenderRequest request, void Function(double fraction)? onProgress);

/// Records every Media3 render asked for and answers with [answer].
class _FakeMedia3 {
  _FakeMedia3(this.answer);

  final _Media3Answer answer;
  final requests = <MediaRenderRequest>[];
  final expectations = <Media3RenderExpectation>[];
  final timeouts = <Duration?>[];
  final cancelChecks = <bool Function()?>[];

  Future<Media3RenderOutcome> call(
    MediaRenderRequest request,
    Media3RenderExpectation expect, {
    bool Function()? isCancelled,
    void Function(double fraction)? onProgress,
    Duration? timeout,
  }) {
    requests.add(request);
    expectations.add(expect);
    timeouts.add(timeout);
    cancelChecks.add(isCancelled);
    return answer(request, onProgress);
  }
}

/// A Media3 render that wrote [bytes] and passed its own checks.
Future<Media3RenderOutcome> _written(MediaRenderRequest request,
    {List<int> bytes = const [5, 6, 7, 8]}) async {
  File(request.outputPath).writeAsBytesSync(bytes);
  return Media3RenderOutcome(file: File(request.outputPath));
}

/// Progress reports a test has seen, which a fake render waits on instead
/// of on time.
class _ShownProgress {
  final _waits = <({double atLeast, Completer<void> seen})>[];

  /// Records a shown [fraction] and wakes every wait it reaches.
  void add(double fraction) {
    _waits.removeWhere((wait) {
      if (fraction < wait.atLeast) return false;
      wait.seen.complete();
      return true;
    });
  }

  /// Completes at the first report of at least [fraction] from now on.
  Future<void> reaching(double fraction) {
    final seen = Completer<void>();
    _waits.add((atLeast: fraction, seen: seen));
    return seen.future;
  }
}

List<String> _names(Directory directory) => directory.existsSync()
    ? (directory.listSync().map((entry) => entry.uri.pathSegments.last).toList()
      ..sort())
    : const [];

void main() {
  group('golden FFmpeg arguments of today\'s publish renders', () {
    const input = '/work/in.mp4';
    const output = '/work/out.mp4';
    const progress = '/work/out.mp4.progress';

    test('main file on Android with a progress file', () {
      expect(
          publishVideoEncodeArguments(
            inputPath: input,
            outputPath: output,
            spec: const PublishVideoEncodeSpec(
              variant: PublishVideoVariant.main,
              width: 1080,
              height: 1920,
              frameRate: 30,
              videoBitsPerSecond: 8000000,
              maxFileBytes: publishUploadMaxBytes,
            ),
            isAndroid: true,
            progressPath: progress,
          ),
          [
            '-y',
            '-stats_period',
            '0.5',
            '-progress',
            progress,
            '-i',
            input,
            '-map',
            '0:v:0',
            '-map',
            '0:a?',
            '-vf',
            'fps=30,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}',
            '-c:v',
            'h264_mediacodec',
            '-flags:v',
            '-global_header',
            '-bsf:v',
            'extract_extradata',
            '-b:v',
            '8000000',
            '-pix_fmt',
            'yuv420p',
            '-r',
            '30',
            '-fps_mode',
            'cfr',
            '-c:a',
            'aac',
            '-b:a',
            '192k',
            '-movflags',
            '+faststart',
            output,
          ]);
    });

    test('compact copy on iOS with 48 kHz stereo and no progress file', () {
      expect(
          publishVideoEncodeArguments(
            inputPath: input,
            outputPath: output,
            spec: const PublishVideoEncodeSpec(
              variant: PublishVideoVariant.compact,
              width: 1080,
              height: 1920,
              frameRate: 60,
              videoBitsPerSecond: 12000000,
              audioSampleRate: 48000,
              audioChannels: 2,
              maxFileBytes: instagramReelsMaxFileBytes,
              maxVideoBitsPerSecond: instagramReelsMaxVideoBitsPerSecond,
            ),
            isAndroid: false,
          ),
          [
            '-y',
            '-i',
            input,
            '-map',
            '0:v:0',
            '-map',
            '0:a:0?',
            '-vf',
            'fps=60,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}',
            '-c:v',
            'h264_videotoolbox',
            '-b:v',
            '12000000',
            '-pix_fmt',
            'yuv420p',
            '-r',
            '60',
            '-fps_mode',
            'cfr',
            '-c:a',
            'aac',
            '-ar',
            '48000',
            '-ac',
            '2',
            '-b:a',
            '192k',
            '-movflags',
            '+faststart',
            output,
          ]);
    });

    test('portrait copy padded to 1080x1920 on Android', () {
      expect(
          publishVideoEncodeArguments(
            inputPath: input,
            outputPath: output,
            spec: const PublishVideoEncodeSpec(
              variant: PublishVideoVariant.portrait,
              width: 1080,
              height: 608,
              canvas:
                  PublishVideoCanvas(width: 1080, height: 1920, x: 0, y: 656),
              frameRate: 30,
              videoBitsPerSecond: 5000000,
              audioSampleRate: 48000,
              audioChannels: 2,
              maxFileBytes: publishUploadMaxBytes,
            ),
            isAndroid: true,
            progressPath: progress,
          ),
          [
            '-y',
            '-stats_period',
            '0.5',
            '-progress',
            progress,
            '-i',
            input,
            '-map',
            '0:v:0',
            '-map',
            '0:a:0?',
            '-vf',
            'fps=30,${publishFitScaleFilter(1080, 608)},${publishFitPadFilter(1080, 608)},pad=1080:1920:0:656:black',
            '-c:v',
            'h264_mediacodec',
            '-flags:v',
            '-global_header',
            '-bsf:v',
            'extract_extradata',
            '-b:v',
            '5000000',
            '-pix_fmt',
            'yuv420p',
            '-r',
            '30',
            '-fps_mode',
            'cfr',
            '-c:a',
            'aac',
            '-ar',
            '48000',
            '-ac',
            '2',
            '-b:a',
            '192k',
            '-movflags',
            '+faststart',
            output,
          ]);
    });

    const toneMap = 'zscale=t=linear:npl=203,format=gbrpf32le,'
        'zscale=p=bt709,tonemap=tonemap=mobius:param=0.5:desat=0,'
        'zscale=t=bt709:m=bt709:r=tv,format=yuv420p';
    const sdr =
        'setparams=color_primaries=bt709:color_trc=bt709:colorspace=bt709';

    for (final toneMapHdr in [true, false]) {
      test('HDR main ${toneMapHdr ? 'tone-mapped' : 'untoned'} on Android', () {
        expect(
            publishVideoEncodeArguments(
              inputPath: input,
              outputPath: output,
              spec: PublishVideoEncodeSpec(
                variant: PublishVideoVariant.main,
                width: 1080,
                height: 1920,
                frameRate: 30,
                videoBitsPerSecond: 8000000,
                toneMapHdr: toneMapHdr,
                maxFileBytes: publishUploadMaxBytes,
              ),
              isAndroid: true,
              sourceIsHdr: true,
            ),
            [
              '-y',
              '-i',
              input,
              '-map',
              '0:v:0',
              '-map',
              '0:a?',
              '-vf',
              toneMapHdr
                  ? 'fps=30,${publishFitScaleFilter(1080, 1920)},$toneMap,$sdr,${publishFitPadFilter(1080, 1920)}'
                  : 'fps=30,${publishFitScaleFilter(1080, 1920)},$sdr,${publishFitPadFilter(1080, 1920)}',
              '-c:v',
              'h264_mediacodec',
              '-flags:v',
              '-global_header',
              '-bsf:v',
              'extract_extradata',
              '-b:v',
              '8000000',
              '-pix_fmt',
              'yuv420p',
              '-color_primaries',
              'bt709',
              '-color_trc',
              'bt709',
              '-colorspace',
              'bt709',
              '-r',
              '30',
              '-fps_mode',
              'cfr',
              '-c:a',
              'aac',
              '-b:a',
              '192k',
              '-movflags',
              '+faststart',
              output,
            ]);
      });
    }

    test('stream copy', () {
      expect(publishVideoRemuxArguments(inputPath: input, outputPath: output), [
        '-y',
        '-i',
        input,
        '-map',
        '0:v:0',
        '-map',
        '0:a?',
        '-c',
        'copy',
        '-movflags',
        '+faststart',
        output,
      ]);
    });
  });

  group('Media3 first try', () {
    late Directory root;
    late File input;
    late Directory temporary;
    late List<List<String>> commands;
    late List<String> probes;

    setUp(() {
      root = Directory.systemTemp.createTempSync('postdee-media3-prepare-');
      input = File('${root.path}/original.mp4')..writeAsBytesSync([1, 2, 3]);
      temporary = Directory('${root.path}/prepared');
      commands = [];
      probes = [];
    });
    tearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    TikTokVideoMetadata compliant({
      int width = 1080,
      int height = 1920,
      double fps = 30,
      String codec = 'h264',
      bool hasAudio = true,
      int? frames,
      int? sampleRate = 48000,
      int? channels = 2,
      String? colorTransfer,
      int? videoBitRate,
      String? majorBrand,
      double duration = 1,
    }) =>
        TikTokVideoMetadata(
          videoCodec: codec,
          averageFrameRate: fps,
          realFrameRate: fps,
          width: width,
          height: height,
          durationSeconds: duration,
          hasAudio: hasAudio,
          audioCodec: hasAudio ? 'aac' : null,
          decodedPrefixFrameCount: frames,
          audioSampleRate: hasAudio ? sampleRate : null,
          audioChannels: hasAudio ? channels : null,
          container: 'mov,mp4,m4a,3gp,3g2,mj2',
          colorTransfer: colorTransfer,
          videoBitRate: videoBitRate,
          majorBrand: majorBrand,
        );

    // An SDR source that is never sent untouched: TikTok's main file is
    // rendered at 720x1280, 30 FPS.
    final mpeg4 = compliant(
        codec: 'mpeg4', width: 720, height: 1280, fps: 6, sampleRate: 44100);
    final mainOutput = compliant(width: 720, height: 1280, frames: 30);

    /// FFmpeg whose stream copy fails and whose encodes succeed.
    TikTokVideoRunner copyFails() => (arguments) async {
          commands.add(arguments);
          final encodes = !arguments.contains('copy');
          if (encodes) File(arguments.last).writeAsBytesSync([3, 2, 1, 4]);
          return TikTokVideoTask(
              result: Future.value(encodes), cancel: () async {});
        };

    FfmpegTikTokVideoPreparer processor({
      required TikTokVideoMetadata sourceVideo,
      TikTokVideoMetadata? output,
      TikTokVideoMetadata? media3Output,
      bool media3Unreadable = false,
      _FakeMedia3? media3,
      TikTokVideoRunner? run,
      bool isAndroid = true,
      bool isIOS = false,
      Duration timeout = const Duration(seconds: 1),
      void Function(String path)? onProbe,
    }) =>
        FfmpegTikTokVideoPreparer(
          isAndroid: isAndroid,
          isIOS: isIOS,
          createTemporaryDirectory: (_) async => temporary..createSync(),
          probe: (path) async {
            probes.add(path);
            onProbe?.call(path);
            final TikTokVideoMetadata? measured;
            if (path == input.path) {
              measured = sourceVideo;
            } else if (path.contains('media3_')) {
              measured = media3Unreadable ? null : (media3Output ?? output);
            } else {
              measured = output;
            }
            return TikTokVideoTask(
                result: Future.value(measured), cancel: () async {});
          },
          run: run ??
              (arguments) async {
                commands.add(arguments);
                File(arguments.last).writeAsBytesSync([3, 2, 1, 4]);
                return TikTokVideoTask(
                    result: Future.value(true), cancel: () async {});
              },
          renderTimeout: timeout,
          probeTimeout: timeout,
          cancelTimeout: const Duration(milliseconds: 50),
          cancellationPollInterval: const Duration(milliseconds: 2),
          progressPollInterval: const Duration(milliseconds: 2),
          media3Render: media3?.call,
        );

    /// A render that writes [times] (seconds) to its progress file, one at a
    /// time, then succeeds. After each line it waits for [shown] of that
    /// time, never for a fixed delay, so the preparer's poll reads the line
    /// before the next one is written or the render ends, however slowly
    /// it runs. [onStart] runs as the render starts.
    TikTokVideoRunner progressRun(List<double> times,
        {required Future<void> Function(double seconds) shown,
        void Function()? onStart}) {
      return (arguments) async {
        commands.add(arguments);
        onStart?.call();
        final progress = File(arguments[arguments.indexOf('-progress') + 1]);
        final done = Completer<bool>();
        unawaited(() async {
          for (final seconds in times) {
            progress.writeAsStringSync(
                'out_time_us=${(seconds * 1000000).round()}\n'
                'progress=continue\n',
                mode: FileMode.append);
            await shown(seconds);
          }
          File(arguments.last).writeAsBytesSync([3, 2, 1, 4]);
          done.complete(true);
        }());
        return TikTokVideoTask(result: done.future, cancel: () async {});
      };
    }

    /// The FFmpeg commands [request] runs with no Media3 renderer (the
    /// default off Android), cleaned up again.
    Future<List<List<String>>> withoutMedia3(
        TikTokVideoPreparationRequest request,
        {required TikTokVideoMetadata sourceVideo,
        required TikTokVideoMetadata output}) async {
      final result = await processor(sourceVideo: sourceVideo, output: output)
          .call(request);
      await result.cleanupTemporaryFiles();
      final baseline = [...commands];
      commands.clear();
      probes.clear();
      return baseline;
    }

    test('the main file is rendered on Media3 and checked like an FFmpeg one',
        () async {
      final spec =
          publishMainSpecWithinCaps(mpeg4.toPublishVideoSource(sizeBytes: 3))!;
      final media3 = _FakeMedia3((request, _) => _written(request));
      final result = await processor(
              sourceVideo: mpeg4, output: mainOutput, media3: media3)
          .call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'seller clip.mp4'));

      expect(commands, isEmpty, reason: 'FFmpeg never renders');
      final request = media3.requests.single;
      expect(request.id, startsWith('publish-main-'));
      expect(request.id.length, inInclusiveRange(1, 64));
      expect(request.outputPath, endsWith('media3_seller clip_tiktok.mp4'));
      expect(File(request.outputPath).parent.path, temporary.path);
      final item = request.items.single;
      expect(item.inputPath, input.path);
      expect((item.startMicroseconds, item.endMicroseconds), (0, 1000000));
      expect(item.crop, isNull);
      expect(request.fit, MediaRenderFit.fitWhenShapeDiffers);
      expect((request.width, request.height), (720, 1280));
      expect((request.canvasWidth, request.canvasHeight), (null, null));
      expect(request.frameRate, 30);
      expect(request.videoBitsPerSecond, spec.videoBitsPerSecond);
      expect(request.audio.mode, MediaRenderAudioMode.aac);
      expect(request.audio.bitsPerSecond, 192000);
      expect((request.audio.sampleRate, request.audio.channels), (null, null));
      expect(request.overlay, isNull);

      final expectation = media3.expectations.single;
      expect((expectation.width, expectation.height), (720, 1280));
      expect(expectation.frameRate, 30);
      expect(expectation.durationSeconds, 1);
      expect(expectation.durationToleranceSeconds, .25);
      expect(expectation.hasAudio, isTrue);
      expect((expectation.audioSampleRate, expectation.audioChannels),
          (null, null));
      expect(expectation.maxVideoBitsPerSecond, isNull);
      expect(expectation.maxSizeBytes, publishUploadMaxBytes);
      final reference = expectation.references.single;
      expect(reference.sourcePath, input.path);
      expect(reference.ffmpegVideoFilter, 'fps=30,${publishFitScaleFilter(720, 1280)},${publishFitPadFilter(720, 1280)}',
          reason: "today's exact -vf for this render");
      expect((reference.sourceSeconds, reference.outputSeconds), (.5, .5));
      expect(media3.timeouts.single, const Duration(seconds: 1));

      // Today's own output check probed the Media3 file before using it.
      expect(probes, [input.path, request.outputPath]);
      expect(result.fileName, 'seller clip_tiktok.mp4');
      expect(result.file.readAsBytesSync(), [5, 6, 7, 8]);
      expect((result.width, result.height), (720, 1280));
      expect(result.sizeBytes, 4);
      expect(result.frameRate, 30);
      expect(result.isPassthrough, isFalse);
      expect(result.hdrToneMapSkipped, isFalse);
      expect(result.videoPreparationPolicy, tikTokVideoPreparationPolicy);
      expect(result.measuredMedia!.videoCodec, 'h264');
      expect(_names(temporary), ['seller clip_tiktok.mp4']);
      await result.cleanupTemporaryFiles();
      expect(temporary.existsSync(), isFalse);
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });

    test('a checked file Media3 wrote elsewhere becomes the output', () async {
      final media3 = _FakeMedia3((request, _) async {
        File(request.outputPath).writeAsBytesSync([1]);
        final conformed = File('${request.outputPath}.conformed.mp4')
          ..writeAsBytesSync([5, 6, 7, 8]);
        return Media3RenderOutcome(file: conformed);
      });
      final result = await processor(
              sourceVideo: mpeg4, output: mainOutput, media3: media3)
          .call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'a.mp4'));
      expect(result.file.readAsBytesSync(), [5, 6, 7, 8]);
      expect(_names(temporary), ['a_tiktok.mp4']);
      await result.cleanupTemporaryFiles();
    });

    test('a silent source asks Media3 for no sound and expects none', () async {
      final silent = compliant(
          codec: 'mpeg4', width: 720, height: 1280, fps: 6, hasAudio: false);
      final media3 = _FakeMedia3((request, _) => _written(request));
      final result = await processor(
              sourceVideo: silent,
              output: compliant(
                  width: 720, height: 1280, frames: 30, hasAudio: false),
              media3: media3)
          .call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'a.mp4'));
      expect(media3.requests.single.audio.mode, MediaRenderAudioMode.none);
      expect(media3.expectations.single.hasAudio, isFalse);
      expect(commands, isEmpty);
      await result.cleanupTemporaryFiles();
    });

    test('a main file Instagram also takes keeps its capped bitrate', () async {
      final source = compliant(
          codec: 'hevc', width: 1440, height: 2560, videoBitRate: 30000000);
      final spec = planPublishVideos(
              source: source.toPublishVideoSource(sizeBytes: 3),
              platforms: {SocialPlatform.tiktok, SocialPlatform.instagramReels},
              mainMustBePrepared: true)
          .main!;
      final media3 = _FakeMedia3((request, _) => _written(request));
      final result = await processor(
              sourceVideo: source,
              output: compliant(
                  width: 1080,
                  height: 1920,
                  frames: 30,
                  videoBitRate: 19000000),
              media3: media3)
          .call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'a.mp4', spec: spec));
      final request = media3.requests.single;
      // Every prepared main is 1080p class at most (PR #441).
      expect((request.width, request.height), (1080, 1920));
      expect(request.videoBitsPerSecond, spec.videoBitsPerSecond);
      expect(request.videoBitsPerSecond,
          lessThanOrEqualTo(instagramReelsTargetVideoBitsPerSecond));
      expect(media3.expectations.single.maxVideoBitsPerSecond,
          instagramReelsMaxVideoBitsPerSecond);
      expect(commands, isEmpty);
      await result.cleanupTemporaryFiles();
    });

    test('the compact copy keeps Instagram limits and 48 kHz stereo sound',
        () async {
      const spec = PublishVideoEncodeSpec(
        variant: PublishVideoVariant.compact,
        width: 1080,
        height: 1920,
        frameRate: 30,
        videoBitsPerSecond: 8000000,
        audioSampleRate: 48000,
        audioChannels: 2,
        maxFileBytes: instagramReelsMaxFileBytes,
        maxVideoBitsPerSecond: instagramReelsMaxVideoBitsPerSecond,
      );
      final media3 = _FakeMedia3((request, _) => _written(request));
      final result = await processor(
              sourceVideo: compliant(codec: 'hevc', sampleRate: 44100),
              output: compliant(frames: 30),
              media3: media3)
          .call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'a.mp4', spec: spec));
      final request = media3.requests.single;
      expect(request.id, startsWith('publish-compact-'));
      expect((request.width, request.height), (1080, 1920));
      expect(request.videoBitsPerSecond, 8000000);
      expect(request.audio.mode, MediaRenderAudioMode.aac);
      expect((request.audio.sampleRate, request.audio.channels), (48000, 2));
      final expectation = media3.expectations.single;
      expect(
          (expectation.audioSampleRate, expectation.audioChannels), (48000, 2));
      expect(expectation.maxVideoBitsPerSecond, 25000000);
      expect(expectation.maxSizeBytes, instagramReelsMaxFileBytes);
      expect(expectation.references.single.ffmpegVideoFilter,
          'fps=30,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}');
      expect(result.variant, PublishVideoVariant.compact);
      expect(result.fileName, 'a_compact.mp4');
      expect(commands, isEmpty);
      await result.cleanupTemporaryFiles();
    });

    test('the portrait copy is the picture centred on a 1080x1920 canvas',
        () async {
      final landscape = compliant(width: 1920, height: 1080);
      final spec = planPublishVideos(
              source: landscape.toPublishVideoSource(sizeBytes: 3),
              platforms: {SocialPlatform.facebookReels},
              mainMustBePrepared: false)
          .portrait!;
      final media3 = _FakeMedia3((request, _) => _written(request));
      final result = await processor(
              sourceVideo: landscape,
              output: compliant(frames: 30),
              media3: media3)
          .call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'wide.mov', spec: spec));
      final request = media3.requests.single;
      expect(request.fit, MediaRenderFit.fitWhenShapeDiffers);
      expect((request.width, request.height), (1080, 608));
      expect((request.canvasWidth, request.canvasHeight), (1080, 1920));
      expect((request.outputWidth, request.outputHeight), (1080, 1920));
      expect((request.audio.sampleRate, request.audio.channels), (48000, 2));
      final expectation = media3.expectations.single;
      expect((expectation.width, expectation.height), (1080, 1920));
      expect(expectation.references.single.ffmpegVideoFilter,
          'fps=30,${publishFitScaleFilter(1080, 608)},${publishFitPadFilter(1080, 608)},pad=1080:1920:0:656:black');
      expect(result.variant, PublishVideoVariant.portrait);
      expect(result.fileName, 'wide_portrait.mp4');
      expect(commands, isEmpty);
      await result.cleanupTemporaryFiles();
    });

    test('a MOV that cannot be copied is encoded on Media3 first', () async {
      final media3 = _FakeMedia3((request, _) => _written(request));
      final result = await processor(
              sourceVideo: compliant(majorBrand: 'qt  '),
              output: compliant(frames: 30),
              media3: media3,
              run: copyFails())
          .call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'clip.MOV'));
      expect(commands.single, containsAllInOrder(['-c', 'copy']),
          reason: 'only the failed stream copy ran on FFmpeg');
      expect(media3.requests, hasLength(1));
      expect(result.isPassthrough, isFalse);
      expect(result.contentType, 'video/mp4');
      expect(result.fileName, 'clip_tiktok.mp4');
      await result.cleanupTemporaryFiles();
    });

    group('the stream copy and the untouched original never use Media3', () {
      for (final (label, remuxOnly, copies) in [
        ('a compliant original', false, true),
        ('a remuxOnly copy', true, true),
        ('an MP4 original whose copy fails', false, false),
        ('a remuxOnly MP4 whose copy fails', true, false),
      ]) {
        test(label, () async {
          final media3 = _FakeMedia3((request, _) => _written(request));
          final result = await processor(
                  sourceVideo: compliant(majorBrand: 'isom'),
                  output: compliant(majorBrand: 'isom'),
                  media3: media3,
                  run: copies ? null : copyFails())
              .call(TikTokVideoPreparationRequest(
                  inputFile: input, fileName: 'a.mp4', remuxOnly: remuxOnly));
          expect(result.isPassthrough, isTrue);
          expect(media3.requests, isEmpty);
          expect(commands.single, containsAllInOrder(['-c', 'copy']));
          await result.cleanupTemporaryFiles();
        });
      }
    });

    group("every Media3 failure falls back to today's first FFmpeg step", () {
      const compactSpec = PublishVideoEncodeSpec(
        variant: PublishVideoVariant.compact,
        width: 1080,
        height: 1920,
        frameRate: 30,
        videoBitsPerSecond: 8000000,
        audioSampleRate: 48000,
        audioChannels: 2,
        maxFileBytes: 6,
        maxVideoBitsPerSecond: instagramReelsMaxVideoBitsPerSecond,
      );
      final cases = <({
        String label,
        _Media3Answer answer,
        TikTokVideoMetadata? media3Output,
        bool unreadable,
        int? maxDurationSeconds,
      })>[
        (
          label: 'a native failure',
          answer: (request, _) async => const Media3RenderOutcome(
              failure: 'native_error',
              native:
                  MediaRenderResult(ok: false, error: 'unsupported_format')),
          media3Output: null,
          unreadable: false,
          maxDurationSeconds: null,
        ),
        (
          label: 'a failed Media3 check that left its file behind',
          answer: (request, _) async {
            File(request.outputPath).writeAsBytesSync([9, 9]);
            return const Media3RenderOutcome(failure: 'check_similarity');
          },
          media3Output: null,
          unreadable: false,
          maxDurationSeconds: null,
        ),
        (
          label: 'a renderer that throws',
          answer: (request, _) async => throw StateError('no engine'),
          media3Output: null,
          unreadable: false,
          maxDurationSeconds: null,
        ),
        (
          label: 'a success without a file',
          answer: (request, _) async =>
              Media3RenderOutcome(file: File(request.outputPath)),
          media3Output: null,
          unreadable: false,
          maxDurationSeconds: null,
        ),
        (
          label: "an output today's check refuses (frame rate)",
          answer: (request, _) => _written(request),
          media3Output: compliant(fps: 29.97, frames: 30),
          unreadable: false,
          maxDurationSeconds: null,
        ),
        (
          label: "an output today's check refuses (sound format)",
          answer: (request, _) => _written(request),
          media3Output: compliant(frames: 30, sampleRate: 44100),
          unreadable: false,
          maxDurationSeconds: null,
        ),
        (
          label: 'an output that cannot be probed',
          answer: (request, _) => _written(request),
          media3Output: null,
          unreadable: true,
          maxDurationSeconds: null,
        ),
        (
          label: 'an output over the Instagram bitrate limit',
          answer: (request, _) => _written(request),
          media3Output: compliant(frames: 30, videoBitRate: 26000000),
          unreadable: false,
          maxDurationSeconds: null,
        ),
        (
          label: 'an output over the file limit',
          answer: (request, _) => _written(request, bytes: List.filled(10, 7)),
          media3Output: compliant(frames: 30),
          unreadable: false,
          maxDurationSeconds: null,
        ),
        (
          label: 'an output longer than the account allows',
          answer: (request, _) => _written(request),
          media3Output: compliant(frames: 30, duration: 1.2),
          unreadable: false,
          maxDurationSeconds: 1,
        ),
      ];
      for (final failure in cases) {
        test(failure.label, () async {
          final source = compliant(codec: 'hevc');
          final ffmpegOutput = compliant(frames: 30, videoBitRate: 19000000);
          TikTokVideoPreparationRequest request() =>
              TikTokVideoPreparationRequest(
                  inputFile: input,
                  fileName: 'a.mp4',
                  spec: compactSpec,
                  maxDurationSeconds: failure.maxDurationSeconds);
          final baseline = await withoutMedia3(request(),
              sourceVideo: source, output: ffmpegOutput);
          expect(baseline, hasLength(1));

          final media3 = _FakeMedia3(failure.answer);
          final result = await processor(
                  sourceVideo: source,
                  output: ffmpegOutput,
                  media3Output: failure.media3Output,
                  media3Unreadable: failure.unreadable,
                  media3: media3)
              .call(request());

          expect(media3.requests, hasLength(1));
          expect(commands, baseline,
              reason: 'the FFmpeg arguments stay byte-identical');
          expect(commands.single, containsAllInOrder(['-b:v', '8000000']),
              reason: "today's first step, not the lower-bitrate retry");
          expect(result.file.readAsBytesSync(), [3, 2, 1, 4]);
          expect(_names(temporary), ['a_compact.mp4'],
              reason: 'the rejected Media3 file is removed');
          await result.cleanupTemporaryFiles();
          expect(input.readAsBytesSync(), [1, 2, 3]);
        });
      }
    });

    test('when Media3 and every FFmpeg step fail, nothing is left behind',
        () async {
      final media3 = _FakeMedia3((request, _) => _written(request));
      await expectLater(
          processor(
            sourceVideo: mpeg4,
            output: compliant(width: 720, height: 1280, frames: 30, fps: 25),
            media3: media3,
          ).call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'a.mp4')),
          throwsA(isA<TikTokVideoPreparationException>()
              .having((error) => error.isCancelled, 'cancelled', isFalse)));
      expect(media3.requests, hasLength(1));
      expect(commands, hasLength(1));
      expect(temporary.existsSync(), isFalse);
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });

    group('Media3 is never asked', () {
      test('for an HDR source', () async {
        final hdr = compliant(codec: 'hevc', colorTransfer: 'arib-std-b67');
        final request =
            TikTokVideoPreparationRequest(inputFile: input, fileName: 'h.mp4');
        final baseline = await withoutMedia3(request,
            sourceVideo: hdr, output: compliant(frames: 30));
        final media3 = _FakeMedia3((request, _) => _written(request));
        final result = await processor(
                sourceVideo: hdr, output: compliant(frames: 30), media3: media3)
            .call(request);
        expect(media3.requests, isEmpty);
        expect(commands, baseline);
        expect(commands.single.join(' '), contains('tonemap'));
        await result.cleanupTemporaryFiles();
      });

      test('for an HDR remuxOnly source', () async {
        final media3 = _FakeMedia3((request, _) => _written(request));
        final result = await processor(
                sourceVideo:
                    compliant(majorBrand: 'isom', colorTransfer: 'smpte2084'),
                output: compliant(frames: 30),
                media3: media3)
            .call(TikTokVideoPreparationRequest(
                inputFile: input, fileName: 'h.mp4', remuxOnly: true));
        expect(media3.requests, isEmpty);
        expect(commands.single.join(' '), contains('tonemap'));
        await result.cleanupTemporaryFiles();
      });

      test('on iOS', () async {
        final media3 = _FakeMedia3((request, _) => _written(request));
        final result = await processor(
                sourceVideo: mpeg4,
                output: mainOutput,
                media3: media3,
                isAndroid: false,
                isIOS: true)
            .call(TikTokVideoPreparationRequest(
                inputFile: input, fileName: 'a.mp4'));
        expect(media3.requests, isEmpty);
        expect(commands.single, contains('h264_videotoolbox'));
        await result.cleanupTemporaryFiles();
      });

      test('for a spec that tone-maps', () async {
        final media3 = _FakeMedia3((request, _) => _written(request));
        final result = await processor(
                sourceVideo: compliant(codec: 'hevc'),
                output: compliant(frames: 30),
                media3: media3)
            .call(TikTokVideoPreparationRequest(
                inputFile: input,
                fileName: 'a.mp4',
                spec: const PublishVideoEncodeSpec(
                  variant: PublishVideoVariant.main,
                  width: 1080,
                  height: 1920,
                  frameRate: 30,
                  videoBitsPerSecond: 8000000,
                  toneMapHdr: true,
                  maxFileBytes: publishUploadMaxBytes,
                )));
        expect(media3.requests, isEmpty);
        expect(commands, hasLength(1));
        await result.cleanupTemporaryFiles();
      });

      test('without a renderer on this phone (the default off Android)',
          () async {
        final result = await processor(sourceVideo: mpeg4, output: mainOutput)
            .call(TikTokVideoPreparationRequest(
                inputFile: input, fileName: 'a.mp4'));
        expect(commands.single,
            containsAllInOrder(['-vf', 'fps=30,${publishFitScaleFilter(720, 1280)},${publishFitPadFilter(720, 1280)}']));
        await result.cleanupTemporaryFiles();
      });
    });

    test('only specs the native contract accepts are offered to Media3', () {
      const plain = PublishVideoEncodeSpec(
        variant: PublishVideoVariant.main,
        width: 1080,
        height: 1920,
        frameRate: 30,
        videoBitsPerSecond: 8000000,
        maxFileBytes: publishUploadMaxBytes,
      );
      expect(publishSpecFitsMedia3(plain), isTrue);
      expect(publishSpecFitsMedia3(plain.copyWith(toneMapHdr: true)), isFalse);
      expect(publishSpecFitsMedia3(plain.copyWith(width: 1081)), isFalse);
      expect(publishSpecFitsMedia3(plain.copyWith(height: 4098)), isFalse);
      expect(publishSpecFitsMedia3(plain.copyWith(videoBitsPerSecond: 99999)),
          isFalse);
      expect(publishSpecFitsMedia3(plain.copyWith(audioSampleRate: 32000)),
          isFalse);
      expect(publishSpecFitsMedia3(plain.copyWith(audioChannels: 6)), isFalse);
      expect(
          publishSpecFitsMedia3(const PublishVideoEncodeSpec(
            variant: PublishVideoVariant.portrait,
            width: 1080,
            height: 608,
            canvas: PublishVideoCanvas(width: 1080, height: 1920, x: 0, y: 656),
            frameRate: 30,
            videoBitsPerSecond: 5000000,
            maxFileBytes: publishUploadMaxBytes,
          )),
          isTrue);
    });

    group('cancel', () {
      test('a cancelled Media3 render stops without FFmpeg', () async {
        final media3 = _FakeMedia3((request, _) async {
          File(request.outputPath).writeAsBytesSync([1]);
          return const Media3RenderOutcome(cancelled: true);
        });
        await expectLater(
            processor(sourceVideo: mpeg4, output: mainOutput, media3: media3)
                .call(TikTokVideoPreparationRequest(
                    inputFile: input, fileName: 'a.mp4')),
            throwsA(isA<TikTokVideoPreparationException>()
                .having((error) => error.isCancelled, 'cancelled', isTrue)));
        expect(commands, isEmpty);
        expect(temporary.existsSync(), isFalse);
      });

      test('an ownership change during Media3 never falls back', () async {
        var owned = true;
        final media3 = _FakeMedia3((request, _) async {
          owned = false;
          return const Media3RenderOutcome(failure: 'native_error');
        });
        await expectLater(
            processor(sourceVideo: mpeg4, output: mainOutput, media3: media3)
                .call(TikTokVideoPreparationRequest(
                    inputFile: input,
                    fileName: 'a.mp4',
                    isCancelled: () => !owned)),
            throwsA(isA<TikTokVideoPreparationException>()
                .having((error) => error.isCancelled, 'cancelled', isTrue)));
        expect(commands, isEmpty);
        expect(temporary.existsSync(), isFalse);
        expect(media3.cancelChecks.single!(), isTrue,
            reason: 'Media3 polls the same cancel as the request');
      });

      test('a cancel after a good Media3 render never returns it', () async {
        var owned = true;
        final media3 = _FakeMedia3((request, _) async {
          final outcome = await _written(request);
          owned = false;
          return outcome;
        });
        await expectLater(
            processor(sourceVideo: mpeg4, output: mainOutput, media3: media3)
                .call(TikTokVideoPreparationRequest(
                    inputFile: input,
                    fileName: 'a.mp4',
                    isCancelled: () => !owned)),
            throwsA(isA<TikTokVideoPreparationException>()
                .having((error) => error.isCancelled, 'cancelled', isTrue)));
        expect(commands, isEmpty);
        expect(temporary.existsSync(), isFalse);
      });
    });

    group('progress and attempts', () {
      test('Media3 progress counts up to 1 when its file is used', () async {
        final reported = <double>[];
        final attempts = <String>[];
        final media3 = _FakeMedia3((request, onProgress) async {
          for (final fraction in [.3, .6, .6, .2, 1.0, double.nan]) {
            onProgress?.call(fraction);
          }
          return _written(request);
        });
        final result = await processor(
                sourceVideo: mpeg4, output: mainOutput, media3: media3)
            .call(TikTokVideoPreparationRequest(
                inputFile: input,
                fileName: 'a.mp4',
                onProgress: reported.add,
                onAttempt: (attempt, total) =>
                    attempts.add('$attempt/$total')));
        expect(reported, [0, .3, .6, .99, 1]);
        expect(attempts, isEmpty, reason: 'the first render is not announced');
        await result.cleanupTemporaryFiles();
      });

      test('without onAttempt, progress never goes back after a fallback',
          () async {
        final reported = <double>[];
        final shown = _ShownProgress();
        final media3 = _FakeMedia3((request, onProgress) async {
          onProgress?.call(.2);
          onProgress?.call(.6);
          return const Media3RenderOutcome(failure: 'check_frames');
        });
        final result = await processor(
          sourceVideo: mpeg4,
          output: mainOutput,
          media3: media3,
          timeout: const Duration(seconds: 10),
          // The 1 s clip makes each time its fraction; .1 and .3 stay under
          // the .6 already shown, so only .7 and .9 are waited for.
          run: progressRun([.1, .3, .7, .9],
              shown: (seconds) =>
                  seconds > .6 ? shown.reaching(seconds) : Future.value()),
        ).call(TikTokVideoPreparationRequest(
            inputFile: input,
            fileName: 'a.mp4',
            onProgress: (fraction) {
              reported.add(fraction);
              shown.add(fraction);
            }));
        expect(commands, hasLength(1));
        expect(reported.first, 0);
        expect(reported.where((fraction) => fraction == 0), hasLength(1));
        for (var i = 1; i < reported.length; i++) {
          expect(reported[i], greaterThan(reported[i - 1]));
        }
        expect(reported, containsAllInOrder([.2, .6, .7, .9, 1]));
        expect(reported, isNot(contains(.3)));
        await result.cleanupTemporaryFiles();
      });

      test('FFmpeg after Media3 is announced as render 2 and counts from 0',
          () async {
        final events = <String>[];
        final shown = _ShownProgress();
        void Function(double fraction)? media3Progress;
        final media3 = _FakeMedia3((request, onProgress) async {
          media3Progress = onProgress;
          onProgress?.call(.2);
          onProgress?.call(.6);
          return const Media3RenderOutcome(failure: 'timeout');
        });
        final result = await processor(
          sourceVideo: mpeg4,
          output: mainOutput,
          media3: media3,
          timeout: const Duration(seconds: 10),
          run: progressRun([.1, .3, .7],
              shown: shown.reaching,
              // A Media3 report that arrives after its try ended changes
              // nothing.
              onStart: () => media3Progress?.call(.95)),
        ).call(TikTokVideoPreparationRequest(
            inputFile: input,
            fileName: 'a.mp4',
            onProgress: (fraction) {
              events.add('$fraction');
              shown.add(fraction);
            },
            onAttempt: (attempt, total) => events.add('try $attempt/$total')));
        // A 30 FPS 720p main has a one-step ladder; Media3 adds one render.
        expect(events, [
          '0.0',
          '0.2',
          '0.6',
          'try 2/2',
          '0.0',
          '0.1',
          '0.3',
          '0.7',
          '1.0',
        ]);
        await result.cleanupTemporaryFiles();
      });

      test('a Media3 report that arrives while its file is checked is late',
          () async {
        final events = <String>[];
        void Function(double fraction)? media3Progress;
        var lateReports = 0;
        final media3 = _FakeMedia3((request, onProgress) {
          media3Progress = onProgress;
          onProgress?.call(.4);
          return _written(request);
        });
        final result = await processor(
          sourceVideo: mpeg4,
          output: mainOutput,
          media3: media3,
          // Today's checks cannot read the Media3 file, so FFmpeg makes it.
          media3Unreadable: true,
          // Media3 reports again after it answered, while its file is
          // measured.
          onProbe: (path) {
            if (!path.contains('media3_')) return;
            lateReports += 1;
            media3Progress?.call(.95);
          },
        ).call(TikTokVideoPreparationRequest(
            inputFile: input,
            fileName: 'a.mp4',
            onProgress: (fraction) => events.add('$fraction'),
            onAttempt: (attempt, total) => events.add('try $attempt/$total')));
        expect(lateReports, 1);
        expect(events, ['0.0', '0.4', 'try 2/2', '0.0', '1.0']);
        expect(commands, hasLength(1));
        await result.cleanupTemporaryFiles();
      });

      test('the ladder after Media3 keeps counting with Media3 included',
          () async {
        final attempts = <String>[];
        final media3 = _FakeMedia3(
            (request, _) async => const Media3RenderOutcome(failure: 'x'));
        final result = await processor(
          sourceVideo: compliant(fps: 60, codec: 'hevc'),
          // The 60 FPS render is refused, the 30 FPS step is accepted.
          output: compliant(fps: 30, frames: 30),
          media3: media3,
        ).call(TikTokVideoPreparationRequest(
            inputFile: input,
            fileName: 'a.mp4',
            onAttempt: (attempt, total) => attempts.add('$attempt/$total')));
        expect(media3.requests.single.frameRate, 60);
        expect(commands.map((command) => command[command.indexOf('-vf') + 1]),
            ['fps=60,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}', 'fps=30,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}']);
        expect(attempts, ['2/3', '3/3']);
        await result.cleanupTemporaryFiles();
      });

      test('without Media3 the ladder counts exactly as before', () async {
        final attempts = <String>[];
        final result = await processor(
          sourceVideo: compliant(fps: 60, codec: 'hevc'),
          output: compliant(fps: 30, frames: 30),
        ).call(TikTokVideoPreparationRequest(
            inputFile: input,
            fileName: 'a.mp4',
            onAttempt: (attempt, total) => attempts.add('$attempt/$total')));
        expect(attempts, ['2/2']);
        await result.cleanupTemporaryFiles();
      });
    });
  });
}
