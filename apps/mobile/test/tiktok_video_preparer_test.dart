import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/publish_picture_shape.dart';
import 'package:postdee_mobile/features/uploader/publish_video_plan.dart';
import 'package:postdee_mobile/features/uploader/device_storage_full.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';

void main() {
  test('quality-preserving preparation uses a new receipt policy version', () {
    expect(tikTokVideoPreparationPolicy, 'publish-video-v3');
    expect(publishVideoPreparationPolicy, tikTokVideoPreparationPolicy);
    expect(legacyTikTokVideoPreparationPolicies, {'tiktok-cfr30-h264-aac-v2'});
    expect(isAcceptedTikTokVideoPreparationPolicy('publish-video-v3'), isTrue);
    expect(isAcceptedTikTokVideoPreparationPolicy('tiktok-cfr30-h264-aac-v2'),
        isTrue,
        reason: 'drafts that already uploaded a v2 TikTok file stay postable');
    for (final policy in [null, '', 'tiktok-cfr30-h264-aac-v1', 'other']) {
      expect(isAcceptedTikTokVideoPreparationPolicy(policy), isFalse,
          reason: '$policy');
    }
  });

  test('reads fractional FPS and rejects missing or invalid frame rates', () {
    expect(readVideoFrameRate('30000/1001'), closeTo(29.97003, .00001));
    expect(readVideoFrameRate('60000/1001'), closeTo(59.94006, .00001));
    expect(readVideoFrameRate('30'), 30);
    for (final value in [null, '', '0/0', '30/0', '-24', 'NaN', 'Infinity']) {
      expect(readVideoFrameRate(value), isNull, reason: '$value');
    }
  });

  const source = TikTokVideoMetadata(
    videoCodec: 'mpeg4',
    averageFrameRate: 6,
    realFrameRate: 6,
    width: 720,
    height: 1280,
    durationSeconds: 1,
    hasAudio: true,
    audioCodec: 'mp3',
  );
  const valid = TikTokVideoMetadata(
    videoCodec: 'h264',
    averageFrameRate: 30,
    realFrameRate: 30,
    width: 720,
    height: 1280,
    durationSeconds: 1,
    hasAudio: true,
    audioCodec: 'aac',
    decodedPrefixFrameCount: 30,
  );

  test(
      'probe rejects audio-only output and reads display rotation plus stream rates',
      () {
    expect(
        readTikTokVideoMetadata({
          'streams': [
            {'codec_type': 'audio', 'codec_name': 'aac'}
          ]
        }),
        isNull);
    final metadata = readTikTokVideoMetadata({
      'format': {'duration': '2.0'},
      'streams': [
        {
          'codec_type': 'video',
          'codec_name': 'h264',
          'width': 1280,
          'height': 720,
          'avg_frame_rate': '30000/1001',
          'r_frame_rate': '30/1',
          'side_data_list': [
            {'rotation': -90}
          ]
        },
        {'codec_type': 'audio', 'codec_name': 'aac'},
      ],
    });
    expect(metadata!.width, 720);
    expect(metadata.height, 1280);
    expect(metadata.durationSeconds, 2);
    expect(metadata.averageFrameRate, closeTo(29.97003, .00001));
    expect(metadata.realFrameRate, 30);
    expect(metadata.hasAudio, isTrue);
    expect(metadata.audioCodec, 'aac');
  });

  test('probe reads bitrates, audio format, container and HDR transfer', () {
    final metadata = readTikTokVideoMetadata({
      'format': {
        'duration': '4.0',
        'bit_rate': '10256000',
        'format_name': 'mov,mp4,m4a,3gp,3g2,mj2'
      },
      'streams': [
        {
          'codec_type': 'video',
          'codec_name': 'hevc',
          'width': 3840,
          'height': 2160,
          'avg_frame_rate': '60/1',
          'r_frame_rate': '60/1',
          'bit_rate': '10000000',
          'color_transfer': 'arib-std-b67',
        },
        {
          'codec_type': 'audio',
          'codec_name': 'aac',
          'bit_rate': '256000',
          'sample_rate': '48000',
          'channels': 2,
        },
      ],
    })!;
    expect(metadata.videoBitRate, 10000000);
    expect(metadata.formatBitRate, 10256000);
    expect(metadata.audioBitRate, 256000);
    expect((metadata.audioSampleRate, metadata.audioChannels), (48000, 2));
    expect(metadata.container, contains('mp4'));
    expect(metadata.colorTransfer, 'arib-std-b67');
    final source = metadata.toPublishVideoSource(sizeBytes: 5128000);
    expect(source.isHdr, isTrue);
    expect(source.estimatedVideoBitsPerSecond, 10000000);
    expect(source.sizeBytes, 5128000);
    expect(isPublishVideoPassthroughEligible(source), isFalse);
  });

  test('a 60 FPS spec needs 60 FPS stream rates and two seconds of frames', () {
    const spec = PublishVideoEncodeSpec(
      variant: PublishVideoVariant.main,
      width: 1080,
      height: 1920,
      frameRate: 60,
      videoBitsPerSecond: 12000000,
      maxFileBytes: 1000,
    );
    const sixty = TikTokVideoMetadata(
        videoCodec: 'h264',
        averageFrameRate: 60,
        realFrameRate: 60,
        width: 1080,
        height: 1920,
        durationSeconds: 3);
    TikTokVideoMetadata output(int frames, {double fps = 60}) =>
        TikTokVideoMetadata(
            videoCodec: 'h264',
            averageFrameRate: fps,
            realFrameRate: fps,
            width: 1080,
            height: 1920,
            durationSeconds: 3,
            decodedPrefixFrameCount: frames);
    for (final (frames, accepted) in [
      (120, true),
      (118, true),
      (122, true),
      (117, false),
      (123, false),
    ]) {
      expect(
          isCompatibleTikTokPreparedVideo(output(frames),
              source: sixty, spec: spec),
          accepted,
          reason: '$frames frames');
    }
    expect(
        isCompatibleTikTokPreparedVideo(output(60, fps: 30),
            source: sixty, spec: spec),
        isFalse);
    expect(isCompatibleTikTokPreparedVideo(output(120), source: sixty), isTrue,
        reason: 'without a spec the source rate sets the TikTok target');
  });

  test('prepared output requires real H264 CFR30 and preserves source audio',
      () {
    expect(isCompatibleTikTokPreparedVideo(valid, source: source), isTrue);
    for (final output in [
      const TikTokVideoMetadata(
          videoCodec: 'mpeg4',
          averageFrameRate: 30,
          realFrameRate: 30,
          width: 720,
          height: 1280,
          durationSeconds: 1,
          decodedPrefixFrameCount: 30),
      const TikTokVideoMetadata(
          videoCodec: 'h264',
          averageFrameRate: 6,
          realFrameRate: 6,
          width: 720,
          height: 1280,
          durationSeconds: 1,
          decodedPrefixFrameCount: 30),
      const TikTokVideoMetadata(
          videoCodec: 'h264',
          averageFrameRate: 30,
          realFrameRate: 60,
          width: 720,
          height: 1280,
          durationSeconds: 1,
          decodedPrefixFrameCount: 30),
      const TikTokVideoMetadata(
          videoCodec: 'h264',
          averageFrameRate: 30,
          realFrameRate: 30,
          width: 720,
          height: 1280,
          durationSeconds: 1,
          decodedPrefixFrameCount: 30),
      const TikTokVideoMetadata(
          videoCodec: 'h264',
          averageFrameRate: 30,
          realFrameRate: 30,
          width: 721,
          height: 1280,
          durationSeconds: 1,
          hasAudio: true,
          audioCodec: 'aac',
          decodedPrefixFrameCount: 30),
      const TikTokVideoMetadata(
          videoCodec: 'h264',
          averageFrameRate: 30,
          realFrameRate: 30,
          width: 720,
          height: 1280,
          durationSeconds: .1,
          hasAudio: true,
          audioCodec: 'aac',
          decodedPrefixFrameCount: 3),
    ]) {
      expect(isCompatibleTikTokPreparedVideo(output, source: source), isFalse);
    }
  });

  test(
      'requires enough actually decoded prefix frames despite valid H264 stream headers',
      () {
    TikTokVideoMetadata output({int? frames, double duration = 1}) =>
        readTikTokVideoMetadata({
          'streams': [
            {
              'codec_type': 'video',
              'codec_name': 'h264',
              'width': 720,
              'height': 1280,
              'duration': '$duration',
              'avg_frame_rate': '30/1',
              'r_frame_rate': '30/1',
              'nb_frames': '${(duration * 30).round()}',
              if (frames != null) 'nb_read_frames': '$frames'
            },
            {'codec_type': 'audio', 'codec_name': 'aac'},
          ],
        })!;
    expect(isCompatibleTikTokPreparedVideo(output(frames: 2), source: source),
        isFalse);
    expect(isCompatibleTikTokPreparedVideo(output(), source: source), isFalse);
    expect(isCompatibleTikTokPreparedVideo(output(frames: 30), source: source),
        isTrue);
    expect(isCompatibleTikTokPreparedVideo(output(frames: 28), source: source),
        isTrue);
    expect(isCompatibleTikTokPreparedVideo(output(frames: 27), source: source),
        isFalse);
    expect(isCompatibleTikTokPreparedVideo(output(frames: -1), source: source),
        isFalse);
    expect(isCompatibleTikTokPreparedVideo(output(frames: 33), source: source),
        isFalse);
    for (final duration in [2.0, 120.0]) {
      final longerSource = TikTokVideoMetadata(
          videoCodec: 'mpeg4',
          averageFrameRate: 6,
          realFrameRate: 6,
          width: 720,
          height: 1280,
          durationSeconds: duration,
          hasAudio: true,
          audioCodec: 'aac');
      expect(
          isCompatibleTikTokPreparedVideo(
              output(frames: 60, duration: duration),
              source: longerSource),
          isTrue);
      expect(
          isCompatibleTikTokPreparedVideo(
              output(frames: 57, duration: duration),
              source: longerSource),
          isFalse);
    }
  });

  test(
      'non-finite or non-positive output durations fail before frame-count arithmetic',
      () {
    for (final duration in [double.nan, double.infinity, 0.0, -1.0]) {
      final output = TikTokVideoMetadata(
          videoCodec: 'h264',
          averageFrameRate: 30,
          realFrameRate: 30,
          width: 720,
          height: 1280,
          durationSeconds: duration,
          decodedPrefixFrameCount: 30,
          hasAudio: true,
          audioCodec: 'aac');
      expect(isCompatibleTikTokPreparedVideo(output, source: source), isFalse);
    }
  });

  test(
      'silent clips remain valid while an existing audio stream must become AAC',
      () {
    const silent = TikTokVideoMetadata(
        videoCodec: 'h264',
        averageFrameRate: 30,
        realFrameRate: 30,
        width: 720,
        height: 1280,
        durationSeconds: 1,
        decodedPrefixFrameCount: 30);
    const mp3 = TikTokVideoMetadata(
        videoCodec: 'h264',
        averageFrameRate: 30,
        realFrameRate: 30,
        width: 720,
        height: 1280,
        durationSeconds: 1,
        hasAudio: true,
        audioCodec: 'mp3',
        decodedPrefixFrameCount: 30);
    expect(isCompatibleTikTokPreparedVideo(silent, source: silent), isTrue);
    expect(isCompatibleTikTokPreparedVideo(mp3, source: source), isFalse);
  });

  test('the progress file is read on from where the last read stopped',
      () async {
    final root = Directory.systemTemp.createTempSync('postdee-progress-');
    addTearDown(() => root.deleteSync(recursive: true));
    final file = File('${root.path}/render.progress');
    final reader = FfmpegProgressFileReader(file);
    await expectLater(reader.read(), throwsA(isA<FileSystemException>()));
    file.writeAsStringSync('out_time_us=500000\nprogress=continue\nout_ti');
    expect(await reader.read(), .5);
    final firstOffset = reader.offset;
    expect(firstOffset, file.lengthSync());
    file.writeAsStringSync('me_us=1500000\nout_time=00:00:01.500000\n',
        mode: FileMode.append);
    expect(await reader.read(), 1.5,
        reason: 'a line split between reads is joined');
    expect(reader.offset, greaterThan(firstOffset));
    expect(reader.ended, isFalse);
    expect(await reader.read(), 1.5, reason: 'nothing new keeps the value');
    file.writeAsStringSync('out_time_us=N/A\nout_time=N/A\nprogress=end\n',
        mode: FileMode.append);
    expect(await reader.read(), 1.5);
    expect(reader.ended, isTrue);
    file.writeAsStringSync('out_time_us=250000\n');
    expect(await reader.read(), .25, reason: 'a rewritten file starts over');
  });

  group('on-device preparation', () {
    late Directory root;
    late File input;
    late Directory temporary;
    late List<List<String>> commands;
    late List<String> probes;

    setUp(() {
      root =
          Directory.systemTemp.createTempSync('postdee-tiktok-prepare-test-');
      input = File('${root.path}/original.mp4')..writeAsBytesSync([1, 2, 3]);
      temporary = Directory('${root.path}/prepared');
      commands = [];
      probes = [];
    });
    tearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    FfmpegTikTokVideoPreparer processor({
      TikTokVideoMetadata sourceVideo = source,
      TikTokVideoMetadata? output = valid,
      TikTokVideoRunner? run,
      TikTokVideoProbe? probe,
      bool isAndroid = true,
      bool isIOS = false,
      Duration timeout = const Duration(seconds: 1),
      Duration stallTimeout = publishRenderStallTimeout,
    }) =>
        FfmpegTikTokVideoPreparer(
          isAndroid: isAndroid,
          isIOS: isIOS,
          createTemporaryDirectory: (_) async => temporary..createSync(),
          probe: probe ??
              (path) async {
                probes.add(path);
                return TikTokVideoTask(
                    result:
                        Future.value(path == input.path ? sourceVideo : output),
                    cancel: () async {});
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
          stallTimeout: stallTimeout,
        );

    TikTokVideoMetadata dimensionVideo(int width, int height,
            {bool prepared = false}) =>
        TikTokVideoMetadata(
          videoCodec: prepared ? 'h264' : 'mpeg4',
          averageFrameRate: prepared ? 30 : 6,
          realFrameRate: prepared ? 30 : 6,
          width: width,
          height: height,
          durationSeconds: 1,
          hasAudio: true,
          audioCodec: prepared ? 'aac' : 'mp3',
          decodedPrefixFrameCount: prepared ? 30 : null,
          videoBitRate: prepared ? null : 100000000,
        );

    test('upscales a small portrait upload copy to TikTok minimum dimensions',
        () async {
      const smallSource = TikTokVideoMetadata(
          videoCodec: 'h264',
          averageFrameRate: 30,
          realFrameRate: 30,
          width: 180,
          height: 320,
          durationSeconds: 1,
          hasAudio: true,
          audioCodec: 'aac');
      const enlargedOutput = TikTokVideoMetadata(
          videoCodec: 'h264',
          averageFrameRate: 30,
          realFrameRate: 30,
          width: 360,
          height: 640,
          durationSeconds: 1,
          hasAudio: true,
          audioCodec: 'aac',
          decodedPrefixFrameCount: 30);

      final result =
          await processor(sourceVideo: smallSource, output: enlargedOutput)
              .call(TikTokVideoPreparationRequest(
                  inputFile: input, fileName: 'small.mp4'));

      expect(result.width, 360);
      expect(result.height, 640);
      expect(
          commands.single, containsAllInOrder(['-vf', 'fps=30,${publishFitScaleFilter(360, 640)},${publishFitPadFilter(360, 640)}']));
      expect(input.readAsBytesSync(), [1, 2, 3]);
      await result.cleanupTemporaryFiles();
    });

    for (final dimensions in [
      (
        label: 'small landscape',
        width: 320,
        height: 180,
        outWidth: 640,
        outHeight: 360
      ),
      (
        label: 'small odd portrait',
        width: 181,
        height: 321,
        outWidth: 360,
        outHeight: 638
      ),
      (
        label: 'odd standard portrait',
        width: 721,
        height: 1281,
        outWidth: 720,
        outHeight: 1280
      ),
      (
        label: 'valid portrait',
        width: 1080,
        height: 1920,
        outWidth: 1080,
        outHeight: 1920
      ),
      (
        label: 'minimum boundary',
        width: 360,
        height: 640,
        outWidth: 360,
        outHeight: 640
      ),
      (
        label: 'maximum boundary',
        width: 4096,
        height: 360,
        outWidth: 4096,
        outHeight: 360
      ),
      // Above 1080p class: TikTok's size, then the 1080p-class main.
      (
        label: 'large portrait',
        width: 4500,
        height: 8000,
        outWidth: 1080,
        outHeight: 1920
      ),
      (
        label: 'large landscape',
        width: 8000,
        height: 4500,
        outWidth: 1920,
        outHeight: 1080
      ),
      (
        label: 'large at minimum scaled edge',
        width: 8192,
        height: 720,
        outWidth: 4096,
        outHeight: 360
      ),
    ]) {
      test('prepares ${dimensions.label} within even TikTok dimension limits',
          () async {
        final result = await processor(
          sourceVideo: dimensionVideo(dimensions.width, dimensions.height),
          output: dimensionVideo(dimensions.outWidth, dimensions.outHeight,
              prepared: true),
        ).call(TikTokVideoPreparationRequest(
            inputFile: input, fileName: 'dimensions.mp4'));

        expect(result.width, dimensions.outWidth);
        expect(result.height, dimensions.outHeight);
        expect(
            commands.single,
            containsAllInOrder([
              '-vf',
              [
                'fps=30',
                publishFitScaleFilter(
                    dimensions.outWidth, dimensions.outHeight),
                publishFitPadFilter(dimensions.outWidth, dimensions.outHeight),
              ].join(','),
            ]));
        // A 100 Mbps source gets the cap for its output size instead of a
        // fixed 6 Mbps.
        expect(
            commands.single,
            containsAllInOrder([
              '-b:v',
              '${publishVideoBitrateCap(width: dimensions.outWidth, height: dimensions.outHeight, frameRate: 30)}',
              '-pix_fmt',
              'yuv420p',
            ]));
        expect(input.readAsBytesSync(), [1, 2, 3]);
        expect(probes, [input.path, result.file.path]);
        await result.cleanupTemporaryFiles();
      });
    }

    test('sizes a rotated phone video using its displayed portrait dimensions',
        () async {
      final rotatedSource = readTikTokVideoMetadata({
        'streams': [
          {
            'codec_type': 'video',
            'codec_name': 'h264',
            'width': 320,
            'height': 180,
            'duration': '1',
            'avg_frame_rate': '30/1',
            'r_frame_rate': '30/1',
            'side_data_list': [
              {'rotation': -90}
            ],
          },
          {'codec_type': 'audio', 'codec_name': 'aac'},
        ],
      })!;

      final result = await processor(
        sourceVideo: rotatedSource,
        output: dimensionVideo(360, 640, prepared: true),
      ).call(TikTokVideoPreparationRequest(
          inputFile: input, fileName: 'rotated.mp4'));

      expect(result.width, 360);
      expect(result.height, 640);
      expect(
          commands.single, containsAllInOrder(['-vf', 'fps=30,${publishFitScaleFilter(360, 640)},${publishFitPadFilter(360, 640)}']));
      expect(input.readAsBytesSync(), [1, 2, 3]);
      await result.cleanupTemporaryFiles();
    });

    for (final dimensions in [(2, 8192), (8192, 2), (4097, 360)]) {
      test(
          'rejects impossible aspect ${dimensions.$1}x${dimensions.$2} '
          'before allocating or rendering', () async {
        final incompatibleSource = dimensionVideo(dimensions.$1, dimensions.$2);
        expect(
            isCompatibleTikTokPreparedVideo(valid, source: incompatibleSource),
            isFalse);
        await expectLater(
          processor(sourceVideo: incompatibleSource).call(
              TikTokVideoPreparationRequest(
                  inputFile: input, fileName: 'extreme.mp4')),
          throwsA(isA<TikTokVideoPreparationException>().having(
              (error) => error.message, 'message', contains('กว้างหรือสูงเกิน'))),
        );

        expect(commands, isEmpty);
        expect(probes, [input.path]);
        expect(temporary.existsSync(), isFalse);
        expect(input.readAsBytesSync(), [1, 2, 3]);
      });
    }

    test(
        'validates the required enlarged dimensions instead of source size '
        'or any in-range render', () async {
      final smallSource = dimensionVideo(180, 320);
      expect(
          isCompatibleTikTokPreparedVideo(
              dimensionVideo(360, 640, prepared: true),
              source: smallSource),
          isTrue);
      for (final wrongDimensions in [(180, 320), (360, 642), (720, 1280)]) {
        final wrongOutput = dimensionVideo(
            wrongDimensions.$1, wrongDimensions.$2,
            prepared: true);
        expect(
            isCompatibleTikTokPreparedVideo(wrongOutput, source: smallSource),
            isFalse);
        await expectLater(
          processor(sourceVideo: smallSource, output: wrongOutput).call(
              TikTokVideoPreparationRequest(
                  inputFile: input, fileName: 'wrong.mp4')),
          throwsA(isA<TikTokVideoPreparationException>()),
        );
        expect(temporary.existsSync(), isFalse);
        expect(input.readAsBytesSync(), [1, 2, 3]);
      }
    });

    test(
        'normalizes after watermark to H264 AAC CFR30 and validates actual output',
        () async {
      final result = await processor().call(TikTokVideoPreparationRequest(
          inputFile: input, fileName: 'seller_watermarked.mp4'));
      expect(
          commands.single,
          containsAllInOrder([
            '-i',
            input.path,
            '-map',
            '0:v:0',
            '-map',
            '0:a?',
            '-vf',
            'fps=30,${publishFitScaleFilter(720, 1280)},${publishFitPadFilter(720, 1280)}',
            '-c:v',
            'h264_mediacodec',
          ]));
      expect(commands.single, containsAllInOrder(['-c:a', 'aac']));
      expect(
          commands.single,
          containsAllInOrder([
            '-flags:v',
            '-global_header',
            '-bsf:v',
            'extract_extradata',
          ]),
          reason:
              'Android encoders cannot resume reliably after the MP4 global-header dummy frame/EOS flush');
      expect(commands.single, isNot(contains('mpeg4')));
      expect(probes, [input.path, result.file.path]);
      expect(result.fileName, 'seller_watermarked_tiktok.mp4');
      expect(result.videoPreparationPolicy, tikTokVideoPreparationPolicy);
      expect(result.width, 720);
      expect(result.height, 1280);
      expect(result.sizeBytes, 4);
      expect(temporary.existsSync(), isTrue);
      await result.cleanupTemporaryFiles();
      expect(temporary.existsSync(), isFalse);
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });

    test('exposes the verified output duration rather than a default value',
        () async {
      const output = TikTokVideoMetadata(
        videoCodec: 'h264',
        averageFrameRate: 30,
        realFrameRate: 30,
        width: 720,
        height: 1280,
        durationSeconds: 1.2,
        hasAudio: true,
        audioCodec: 'aac',
        decodedPrefixFrameCount: 36,
      );
      final result = await processor(output: output).call(
          TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'clip.mp4'));
      expect(result.durationSeconds, 1.2);
      await result.cleanupTemporaryFiles();
    });

    test(
        'rejects a direct clip beyond its current duration limit before render',
        () async {
      const longSource = TikTokVideoMetadata(
        videoCodec: 'h264',
        averageFrameRate: 30,
        realFrameRate: 30,
        width: 720,
        height: 1280,
        durationSeconds: 601,
      );
      await expectLater(
          processor(sourceVideo: longSource).call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'long.mp4', maxDurationSeconds: 600)),
          throwsA(isA<TikTokVideoPreparationException>()));
      expect(commands, isEmpty);
      expect(temporary.existsSync(), isFalse);
    });

    test('iOS uses platform H264 without adding a GPL encoder', () async {
      final result = await processor(isAndroid: false, isIOS: true).call(
          TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'seller.mp4'));
      expect(commands.single, contains('h264_videotoolbox'));
      expect(commands.single, isNot(contains('libx264')));
      expect(commands.single, isNot(contains('-global_header')));
      expect(commands.single, isNot(contains('extract_extradata')));
      await result.cleanupTemporaryFiles();
    });

    test(
        'unsupported hardware fails before running instead of falling back to MPEG4',
        () async {
      await expectLater(
          processor(isAndroid: false).call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'seller.mp4')),
          throwsA(isA<TikTokVideoPreparationException>()));
      expect(commands, isEmpty);
      expect(temporary.existsSync(), isFalse);
    });

    for (final output in <TikTokVideoMetadata?>[
      null,
      const TikTokVideoMetadata(
          videoCodec: 'mpeg4',
          averageFrameRate: 30,
          realFrameRate: 30,
          width: 720,
          height: 1280,
          durationSeconds: 1,
          hasAudio: true,
          audioCodec: 'aac'),
      const TikTokVideoMetadata(
          videoCodec: 'h264',
          averageFrameRate: 6,
          realFrameRate: 6,
          width: 720,
          height: 1280,
          durationSeconds: 1,
          hasAudio: true,
          audioCodec: 'aac'),
      const TikTokVideoMetadata(
          videoCodec: 'h264',
          averageFrameRate: 30,
          realFrameRate: 30,
          width: 720,
          height: 1280,
          durationSeconds: 1),
    ]) {
      test(
          'rejects unsafe native output ${output?.videoCodec}/${output?.averageFrameRate}/${output?.hasAudio}',
          () async {
        await expectLater(
            processor(output: output).call(TikTokVideoPreparationRequest(
                inputFile: input, fileName: 'seller.mp4')),
            throwsA(isA<TikTokVideoPreparationException>()));
        expect(temporary.existsSync(), isFalse);
        expect(input.existsSync(), isTrue);
      });
    }

    test('nonzero native result never becomes a prepared receipt', () async {
      await expectLater(
          processor(
              run: (_) async => TikTokVideoTask(
                  result: Future.value(false),
                  cancel: () async {})).call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'seller.mp4')),
          throwsA(isA<TikTokVideoPreparationException>()));
      expect(temporary.existsSync(), isFalse);
    });

    test('timeout cancels only its own render and removes temporary output',
        () async {
      final done = Completer<bool>();
      var cancellations = 0;
      await expectLater(
          processor(
              timeout: const Duration(milliseconds: 15),
              run: (_) async => TikTokVideoTask(
                  result: done.future,
                  cancel: () async {
                    cancellations += 1;
                    done.complete(false);
                  })).call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'seller.mp4')),
          throwsA(isA<TikTokVideoPreparationException>()));
      expect(cancellations, 1);
      expect(temporary.existsSync(), isFalse);
    });

    test(
        'output probe timeout cancels its own probe and deletes unverified output',
        () async {
      final done = Completer<TikTokVideoMetadata?>();
      var cancellations = 0;
      await expectLater(
          processor(
            timeout: const Duration(milliseconds: 15),
            probe: (path) async => path == input.path
                ? TikTokVideoTask(
                    result: Future.value(source), cancel: () async {})
                : TikTokVideoTask(
                    result: done.future,
                    cancel: () async {
                      cancellations += 1;
                      done.complete(null);
                    }),
          ).call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'seller.mp4')),
          throwsA(isA<TikTokVideoPreparationException>()));
      expect(cancellations, 1);
      expect(temporary.existsSync(), isFalse);
    });

    test(
        'late native startup is cancelled after the timeout without returning a receipt',
        () async {
      final started = Completer<TikTokVideoTask<bool>>();
      var cancellations = 0;
      await expectLater(
          processor(
                  timeout: const Duration(milliseconds: 15),
                  run: (_) => started.future)
              .call(TikTokVideoPreparationRequest(
                  inputFile: input, fileName: 'seller.mp4')),
          throwsA(isA<TikTokVideoPreparationException>()));
      started.complete(TikTokVideoTask(
          result: Future.value(false),
          cancel: () async {
            cancellations += 1;
          }));
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(cancellations, 1);
      expect(temporary.existsSync(), isFalse);
    });

    test('owner change cancels render and cannot return a ready result',
        () async {
      final done = Completer<bool>();
      var owned = true;
      var cancellations = 0;
      final pending = processor(run: (_) async {
        scheduleMicrotask(() => owned = false);
        return TikTokVideoTask(
            result: done.future,
            cancel: () async {
              cancellations += 1;
              done.complete(false);
            });
      }).call(TikTokVideoPreparationRequest(
          inputFile: input, fileName: 'seller.mp4', isCancelled: () => !owned));
      await expectLater(
          pending, throwsA(isA<TikTokVideoPreparationException>()));
      expect(cancellations, 1);
      expect(temporary.existsSync(), isFalse);
    });

    test('missing input does not allocate temporary files', () async {
      input.deleteSync();
      await expectLater(
          processor().call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'seller.mp4')),
          throwsA(isA<TikTokVideoPreparationException>()));
      expect(commands, isEmpty);
      expect(temporary.existsSync(), isFalse);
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
      double? pixelAspectRatio,
    }) =>
        TikTokVideoMetadata(
          pixelAspectRatio: pixelAspectRatio,
          videoCodec: codec,
          averageFrameRate: fps,
          realFrameRate: fps,
          width: width,
          height: height,
          durationSeconds: 1,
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

    String filters(List<String> command) => command[command.indexOf('-vf') + 1];

    TikTokVideoRunner failUntil(int successfulRun) {
      var runs = 0;
      return (arguments) async {
        commands.add(arguments);
        runs += 1;
        final succeeded = runs >= successfulRun;
        if (succeeded) File(arguments.last).writeAsBytesSync([3, 2, 1, 4]);
        return TikTokVideoTask(
            result: Future.value(succeeded), cancel: () async {});
      };
    }

    test('a compliant original is copied into a faststart MP4 untouched',
        () async {
      final result =
          await processor(sourceVideo: compliant(), output: compliant()).call(
              TikTokVideoPreparationRequest(
                  inputFile: input, fileName: 'seller clip.mov'));
      expect(result.isPassthrough, isTrue);
      expect(result.file.path, isNot(input.path));
      expect(result.file.parent.path, temporary.path);
      expect(result.fileName, 'seller clip.mp4');
      expect(result.sizeBytes, 4);
      expect((result.width, result.height), (1080, 1920));
      expect(result.frameRate, 30);
      expect(result.durationSeconds, 1);
      expect(result.variant, PublishVideoVariant.main);
      expect(result.videoPreparationPolicy, tikTokVideoPreparationPolicy);
      expect(commands.single, [
        '-y',
        '-i',
        input.path,
        '-map',
        '0:v:0',
        '-map',
        '0:a?',
        '-c',
        'copy',
        '-movflags',
        '+faststart',
        result.file.path,
      ]);
      expect(probes, [input.path, result.file.path]);
      await result.cleanupTemporaryFiles();
      expect(temporary.existsSync(), isFalse);
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });

    for (final (label, run, output)
        in <(String, TikTokVideoRunner?, TikTokVideoMetadata?)>[
      ('a failed copy', failUntil(99), compliant()),
      (
        'a copy with other dimensions',
        null,
        compliant(width: 720, height: 1280)
      ),
      ('a copy with another codec', null, compliant(codec: 'hevc')),
      ('a copy without its audio', null, compliant(hasAudio: false)),
      ('an unreadable copy', null, null),
    ]) {
      test('$label sends an MP4 original untouched instead', () async {
        final result = await processor(
                sourceVideo: compliant(majorBrand: 'isom'),
                output: output,
                run: run)
            .call(TikTokVideoPreparationRequest(
                inputFile: input, fileName: 'seller clip.mp4'));
        expect(result.isPassthrough, isTrue);
        expect(result.file.path, input.path);
        expect(result.fileName, 'seller clip.mp4');
        expect(result.contentType, 'video/mp4');
        expect(result.sizeBytes, 3);
        expect(commands, hasLength(1));
        expect(temporary.existsSync(), isFalse);
        await result.cleanupTemporaryFiles();
        expect(input.readAsBytesSync(), [1, 2, 3]);
      });
    }

    TikTokVideoRunner copyFails({bool encodes = true}) => (arguments) async {
          commands.add(arguments);
          final succeeded = !arguments.contains('copy') && encodes;
          if (succeeded) File(arguments.last).writeAsBytesSync([3, 2, 1, 4]);
          return TikTokVideoTask(
              result: Future.value(succeeded), cancel: () async {});
        };

    for (final remuxOnly in [false, true]) {
      test(
          'a MOV that cannot be copied is encoded as MP4 '
          '(remuxOnly $remuxOnly)', () async {
        final result = await processor(
          sourceVideo: compliant(majorBrand: 'qt  '),
          output: compliant(frames: 30),
          run: copyFails(),
        ).call(TikTokVideoPreparationRequest(
            inputFile: input, fileName: 'clip.MOV', remuxOnly: remuxOnly));
        expect(commands.first, containsAllInOrder(['-c', 'copy']));
        expect(commands.last, contains('h264_mediacodec'));
        expect(result.isPassthrough, isFalse);
        expect(result.contentType, 'video/mp4');
        expect(result.fileName, 'clip_tiktok.mp4');
        expect(result.file.path, isNot(input.path));
        await result.cleanupTemporaryFiles();
        expect(input.readAsBytesSync(), [1, 2, 3]);
      });
    }

    test('a MOV that can be neither copied nor encoded keeps its real type',
        () async {
      final result = await processor(
        sourceVideo: compliant(majorBrand: 'qt  '),
        run: copyFails(encodes: false),
      ).call(TikTokVideoPreparationRequest(
          inputFile: input, fileName: 'IMG_0001.MOV', remuxOnly: true));
      expect(result.file.path, input.path);
      expect(result.isPassthrough, isTrue);
      expect(result.fileName, 'IMG_0001.MOV');
      expect(result.contentType, 'video/quicktime',
          reason: 'never labelled MP4 when it is a MOV');
      expect(commands, hasLength(2));
      expect(temporary.existsSync(), isFalse);
    });

    test('a stream copy is always labelled MP4', () async {
      final result = await processor(
              sourceVideo: compliant(majorBrand: 'qt  '),
              output: compliant(majorBrand: 'isom'))
          .call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'clip.mov', remuxOnly: true));
      expect(result.isPassthrough, isTrue);
      expect(result.contentType, 'video/mp4');
      expect(result.fileName, 'clip.mp4');
      await result.cleanupTemporaryFiles();
    });

    test('a cancel during the MOV encode fallback still stops', () async {
      var owned = true;
      await expectLater(
          processor(
            sourceVideo: compliant(majorBrand: 'qt  '),
            run: (arguments) async {
              commands.add(arguments);
              if (arguments.contains('copy')) {
                return TikTokVideoTask(
                    result: Future.value(false), cancel: () async {});
              }
              final done = Completer<bool>();
              scheduleMicrotask(() => owned = false);
              return TikTokVideoTask(
                  result: done.future,
                  cancel: () async => done.complete(false));
            },
          ).call(TikTokVideoPreparationRequest(
              inputFile: input,
              fileName: 'clip.mov',
              remuxOnly: true,
              isCancelled: () => !owned)),
          throwsA(isA<TikTokVideoPreparationException>()
              .having((error) => error.isCancelled, 'cancelled', isTrue)));
      expect(commands, hasLength(2));
    });

    test('a render over its hard bitrate limit is made once more at 75%',
        () async {
      const spec = PublishVideoEncodeSpec(
        variant: PublishVideoVariant.compact,
        width: 1080,
        height: 1920,
        frameRate: 30,
        videoBitsPerSecond: 8000000,
        audioSampleRate: 48000,
        audioChannels: 2,
        maxFileBytes: 1000,
        maxVideoBitsPerSecond: 25000000,
      );
      Future<(TikTokPreparedVideoResult?, Object?)> prepare(
          List<int> measuredRates) async {
        commands.clear();
        var outputs = 0;
        try {
          final result = await processor(
            probe: (path) async {
              probes.add(path);
              final measured = path == input.path
                  ? null
                  : measuredRates[
                      math.min(outputs++, measuredRates.length - 1)];
              return TikTokVideoTask(
                  result: Future.value(path == input.path
                      ? compliant(codec: 'hevc')
                      : compliant(frames: 30, videoBitRate: measured)),
                  cancel: () async {});
            },
          ).call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'a.mp4', spec: spec));
          return (result, null);
        } catch (error) {
          return (null, error);
        }
      }

      final (fixed, _) = await prepare([26000000, 19000000]);
      expect(commands.map((command) => command[command.indexOf('-b:v') + 1]),
          ['8000000', '6000000']);
      expect(fixed!.variant, PublishVideoVariant.compact);
      await fixed.cleanupTemporaryFiles();
      final (_, error) = await prepare([26000000, 25500000]);
      expect(commands, hasLength(2), reason: 'only one lower-bitrate render');
      expect(
          error,
          isA<TikTokVideoPreparationException>()
              .having((error) => error.message, 'message',
                  contains('ไม่สมบูรณ์'))
              .having(
                  (error) => error.isOverPlatformLimit, 'over limit', isTrue));
      expect(temporary.existsSync(), isFalse);
    });

    test('a frame above 1080p class tries 1080p before failing over a limit',
        () async {
      final source = compliant(
          codec: 'hevc', width: 1440, height: 2560, videoBitRate: 30000000);
      // Every planned main is 1080p class now; a larger spec still steps
      // down to 1080p before the render counts as over a limit.
      expect(
          planPublishVideos(
                  source: source.toPublishVideoSource(sizeBytes: 3),
                  platforms: {
                    SocialPlatform.tiktok,
                    SocialPlatform.instagramReels
                  },
                  mainMustBePrepared: true)
              .main!
              .isAbove1080Class,
          isFalse);
      const spec = PublishVideoEncodeSpec(
        variant: PublishVideoVariant.main,
        width: 1440,
        height: 2560,
        frameRate: 30,
        videoBitsPerSecond: 16000000,
        maxFileBytes: publishUploadMaxBytes,
        maxVideoBitsPerSecond: instagramReelsMaxVideoBitsPerSecond,
      );
      Future<(TikTokPreparedVideoResult?, Object?)> prepare(
          List<int> measuredRates) async {
        commands.clear();
        var outputs = 0;
        try {
          final result = await processor(
            probe: (path) async {
              if (path == input.path) {
                return TikTokVideoTask(
                    result: Future.value(source), cancel: () async {});
              }
              final size = RegExp(r'pad=(\d+):(\d+)')
                  .firstMatch(filters(commands.last))!;
              return TikTokVideoTask(
                  result: Future.value(compliant(
                      width: int.parse(size.group(1)!),
                      height: int.parse(size.group(2)!),
                      frames: 30,
                      videoBitRate: measuredRates[
                          math.min(outputs++, measuredRates.length - 1)])),
                  cancel: () async {});
            },
          ).call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'a.mp4', spec: spec));
          return (result, null);
        } catch (error) {
          return (null, error);
        }
      }

      final (fixed, _) = await prepare([26000000, 26000000, 9000000]);
      expect(commands.map(filters), [
        'fps=30,${publishFitScaleFilter(1440, 2560)},${publishFitPadFilter(1440, 2560)}',
        'fps=30,${publishFitScaleFilter(1440, 2560)},${publishFitPadFilter(1440, 2560)}',
        'fps=30,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}',
      ]);
      expect((fixed!.width, fixed.height), (1080, 1920));
      await fixed.cleanupTemporaryFiles();
      final (_, error) = await prepare([26000000]);
      expect(commands, hasLength(3));
      expect(
          error,
          isA<TikTokVideoPreparationException>().having(
              (error) => error.isOverPlatformLimit, 'over limit', isTrue));
      expect(temporary.existsSync(), isFalse);
    });

    test('a MOV fallback encode keeps the given caps and reports its file',
        () async {
      final mov = compliant(
          majorBrand: 'qt  ',
          width: 1080,
          height: 1920,
          fps: 60,
          videoBitRate: 40000000,
          sampleRate: 44100,
          channels: 1);
      final caps = planPublishVideos(
              source: mov.toPublishVideoSource(sizeBytes: 3),
              platforms: {SocialPlatform.instagramReels},
              mainMustBePrepared: false)
          .compact!;
      final encoded = compliant(
          width: 1080,
          height: 1920,
          fps: 60,
          frames: 60,
          videoBitRate: 11000000);
      final result = await processor(
        sourceVideo: mov,
        output: encoded,
        run: copyFails(),
      ).call(TikTokVideoPreparationRequest(
          inputFile: input, fileName: 'clip.MOV', remuxOnly: true, spec: caps));
      expect(
          commands.last,
          containsAllInOrder([
            '-vf',
            'fps=60,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}',
            // The 1080p60 recommendation, under the caps' 20 Mbps target.
            '-b:v',
            '12000000',
            '-c:a',
            'aac',
            '-ar',
            '48000',
            '-ac',
            '2',
          ]),
          reason: 'TikTok main rules within the Instagram caps, not the copy');
      expect(result.isPassthrough, isFalse);
      expect(result.variant, PublishVideoVariant.main);
      final media = result.measuredMedia!;
      expect((media.width, media.height), (1080, 1920));
      expect(media.videoBitRate, 11000000);
      expect(media.videoCodec, 'h264');
      expect(media.sizeBytes, result.sizeBytes);
      expect((media.sampleRate, media.channels), (48000, 2));
      await result.cleanupTemporaryFiles();
    });

    test('every result exposes what was measured in its own file', () async {
      final copy =
          await processor(sourceVideo: compliant(), output: compliant()).call(
              TikTokVideoPreparationRequest(
                  inputFile: input, fileName: 'a.mp4', remuxOnly: true));
      expect(copy.measuredMedia?.sizeBytes, 4);
      expect(copy.measuredMedia?.container, 'mov,mp4,m4a,3gp,3g2,mj2');
      await copy.cleanupTemporaryFiles();
      final original = await processor(
              sourceVideo: compliant(majorBrand: 'isom', videoBitRate: 7000000),
              run: failUntil(99))
          .call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'a.mp4', remuxOnly: true));
      expect(original.file.path, input.path);
      expect(original.measuredMedia?.sizeBytes, 3);
      expect(original.measuredMedia?.videoBitRate, 7000000);
      final unreadable = await processor(
          probe: (path) async => TikTokVideoTask(
              result: Future.value(null),
              cancel: () async {})).call(TikTokVideoPreparationRequest(
          inputFile: input, fileName: 'clip.mp4', remuxOnly: true));
      expect(unreadable.measuredMedia, isNull);
    });

    test('an output probe that times out moves to the next step', () async {
      var probeCancels = 0;
      var outputs = 0;
      final result = await processor(
        sourceVideo: compliant(fps: 60, codec: 'hevc'),
        timeout: const Duration(milliseconds: 40),
        probe: (path) async {
          probes.add(path);
          if (path == input.path) {
            return TikTokVideoTask(
                result: Future.value(compliant(fps: 60, codec: 'hevc')),
                cancel: () async {});
          }
          if (outputs++ == 0) {
            final hung = Completer<TikTokVideoMetadata?>();
            return TikTokVideoTask(
                result: hung.future,
                cancel: () async {
                  probeCancels += 1;
                  hung.complete(null);
                });
          }
          return TikTokVideoTask(
              result: Future.value(compliant(fps: 30, frames: 30)),
              cancel: () async {});
        },
      ).call(
          TikTokVideoPreparationRequest(inputFile: input, fileName: 'a.mp4'));
      expect(probeCancels, 1);
      expect(commands.map(filters),
          ['fps=60,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}', 'fps=30,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}']);
      expect(result.frameRate, 30);
      await result.cleanupTemporaryFiles();
    });

    test('a 50 FPS source steps down to 25, not 30', () async {
      final result = await processor(
        sourceVideo: compliant(fps: 50, codec: 'hevc'),
        output: compliant(fps: 25, frames: 25),
        run: failUntil(2),
      ).call(
          TikTokVideoPreparationRequest(inputFile: input, fileName: 'a.mp4'));
      expect(commands.map(filters),
          ['fps=50,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}', 'fps=25,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}']);
      expect(commands.last, containsAllInOrder(['-r', '25']));
      expect(result.frameRate, 25);
      await result.cleanupTemporaryFiles();
    });

    test('reports render progress from FFmpeg, then 1 when ready', () async {
      final reported = <double>[];
      final result = await processor(
        run: (arguments) async {
          commands.add(arguments);
          File(arguments[arguments.indexOf('-progress') + 1])
              .writeAsStringSync('out_time_us=500000\nprogress=continue\n');
          final done = Completer<bool>();
          Timer(const Duration(milliseconds: 60), () {
            File(arguments.last).writeAsBytesSync([3, 2, 1, 4]);
            done.complete(true);
          });
          return TikTokVideoTask(result: done.future, cancel: () async {});
        },
      ).call(TikTokVideoPreparationRequest(
          inputFile: input, fileName: 'a.mp4', onProgress: reported.add));
      expect(commands.single,
          containsAllInOrder(['-y', '-stats_period', '0.5', '-progress']));
      expect(reported.first, 0);
      expect(reported, contains(.5));
      expect(reported.last, 1);
      for (var i = 1; i < reported.length; i++) {
        expect(reported[i], greaterThanOrEqualTo(reported[i - 1]));
      }
      expect(temporary.listSync().map((entry) => entry.uri.pathSegments.last),
          ['a_tiktok.mp4'],
          reason: 'the progress file is removed');
      await result.cleanupTemporaryFiles();
    });

    test('a failing progress listener never stops preparation', () async {
      final result = await processor().call(TikTokVideoPreparationRequest(
          inputFile: input,
          fileName: 'a.mp4',
          onProgress: (_) => throw StateError('display disposed')));
      expect(result.sizeBytes, 4);
      await result.cleanupTemporaryFiles();
    });

    test('the stall watchdog asks for a progress file even without a listener',
        () async {
      final result = await processor().call(
          TikTokVideoPreparationRequest(inputFile: input, fileName: 'a.mp4'));
      final progress =
          commands.single[commands.single.indexOf('-progress') + 1];
      expect(progress, endsWith('a_tiktok.mp4.progress'));
      expect(File(progress).existsSync(), isFalse);
      await result.cleanupTemporaryFiles();
    });

    /// A render that writes [times] (seconds) to its progress file, one every
    /// [step], then succeeds when [completes], else hangs until cancelled.
    TikTokVideoRunner progressRun(List<List<double>> timesPerRun,
        {List<bool>? completes,
        Duration step = const Duration(milliseconds: 5),
        List<int>? cancellations}) {
      var runs = 0;
      return (arguments) async {
        commands.add(arguments);
        final run = runs++;
        final progress = File(arguments[arguments.indexOf('-progress') + 1]);
        final done = Completer<bool>();
        final times = timesPerRun[math.min(run, timesPerRun.length - 1)];
        final finishes =
            completes == null || completes[math.min(run, completes.length - 1)];
        // Writes fake progress in the background, like a running render.
        unawaited(() async {
          for (final seconds in times) {
            if (done.isCompleted) return;
            progress.writeAsStringSync(
                'out_time_us=${(seconds * 1000000).round()}\n'
                'progress=continue\n',
                mode: FileMode.append);
            await Future<void>.delayed(step);
          }
          if (finishes && !done.isCompleted) {
            File(arguments.last).writeAsBytesSync([3, 2, 1, 4]);
            done.complete(true);
          }
        }());
        return TikTokVideoTask(
            result: done.future,
            cancel: () async {
              cancellations?.add(run);
              if (!done.isCompleted) done.complete(false);
            });
      };
    }

    test('a render whose progress stops is stopped and the next step runs',
        () async {
      final cancellations = <int>[];
      final reported = <double>[];
      final result = await processor(
        sourceVideo: compliant(fps: 60, codec: 'hevc'),
        output: compliant(fps: 30, frames: 30),
        timeout: const Duration(seconds: 5),
        stallTimeout: const Duration(milliseconds: 150),
        run: progressRun([
          [.1, .2],
          [.1, .2, .3]
        ], completes: [
          false,
          true
        ], cancellations: cancellations),
      ).call(TikTokVideoPreparationRequest(
          inputFile: input, fileName: 'a.mp4', onProgress: reported.add));
      expect(cancellations, [0], reason: 'only the stalled session is stopped');
      expect(commands.map(filters),
          ['fps=60,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}', 'fps=30,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}']);
      expect(result.frameRate, 30);
      expect(reported.last, 1);
      await result.cleanupTemporaryFiles();
    });

    test('a slow render that keeps moving is never stopped as stalled',
        () async {
      final cancellations = <int>[];
      final result = await processor(
        sourceVideo: compliant(codec: 'hevc'),
        output: compliant(frames: 30),
        timeout: const Duration(seconds: 5),
        stallTimeout: const Duration(milliseconds: 250),
        run: progressRun([
          [for (var i = 1; i <= 10; i++) i / 20]
        ],
            step: const Duration(milliseconds: 40),
            cancellations: cancellations),
      ).call(
          TikTokVideoPreparationRequest(inputFile: input, fileName: 'a.mp4'));
      expect(commands, hasLength(1));
      expect(cancellations, isEmpty);
      await result.cleanupTemporaryFiles();
    });

    test('a late first progress line gets a longer grace than later gaps',
        () async {
      final directory = Directory.systemTemp.createTempSync('render-watch-');
      addTearDown(() => directory.deleteSync(recursive: true));
      final progress = File('${directory.path}/progress.txt');
      final watch = FfmpegRenderWatch(
        progressFile: progress,
        pollInterval: const Duration(milliseconds: 10),
        stallTimeout: const Duration(milliseconds: 100),
      );
      var stalled = false;
      unawaited(watch.stalled.then((_) => stalled = true));
      // Silent for longer than one stall window, but within the first grace.
      await Future<void>.delayed(const Duration(milliseconds: 180));
      expect(stalled, isFalse, reason: 'setup time before the first frame');
      progress.writeAsStringSync('out_time_us=1000000\nprogress=continue\n');
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(stalled, isFalse);
      // After the first media time, the normal window applies.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(stalled, isTrue);
      await watch.stop();
    });

    test('a stall is a failed attempt, never a cancel', () async {
      await expectLater(
          processor(
            sourceVideo: compliant(codec: 'hevc'),
            timeout: const Duration(seconds: 5),
            stallTimeout: const Duration(milliseconds: 40),
            run: progressRun([[]], completes: [false]),
          ).call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'a.mp4')),
          throwsA(isA<TikTokVideoPreparationException>()
              .having((error) => error.isCancelled, 'cancelled', isFalse)
              .having((error) => error.isOverPlatformLimit, 'over limit',
                  isFalse)));
      expect(commands, hasLength(1));
      expect(temporary.existsSync(), isFalse);
    });

    test('progress never goes back to 0 when the ladder retries', () async {
      final reported = <double>[];
      final result = await processor(
        sourceVideo: compliant(fps: 60, codec: 'hevc'),
        output: compliant(fps: 30, frames: 30),
        timeout: const Duration(seconds: 5),
        run: progressRun([
          [.2, .6],
          [.1, .3, .7, .9]
        ], step: const Duration(milliseconds: 20)),
        // The first render is refused (60 FPS output wanted, 30 measured).
      ).call(TikTokVideoPreparationRequest(
          inputFile: input, fileName: 'a.mp4', onProgress: reported.add));
      expect(commands, hasLength(2));
      expect(reported.where((fraction) => fraction == 0), hasLength(1));
      for (var i = 1; i < reported.length; i++) {
        expect(reported[i], greaterThan(reported[i - 1]));
      }
      expect(reported.first, 0);
      expect(reported.last, 1);
      expect(reported.any((fraction) => fraction > 0 && fraction < 1), isTrue);
      await result.cleanupTemporaryFiles();
    });

    test('an announced retry on the ladder counts its own render from 0',
        () async {
      final events = <String>[];
      final result = await processor(
        sourceVideo: compliant(fps: 60, codec: 'hevc'),
        output: compliant(fps: 30, frames: 30),
        timeout: const Duration(seconds: 5),
        run: progressRun([
          [.2, .6],
          [.1, .3, .7, .9]
        ], step: const Duration(milliseconds: 20)),
        // The first render is refused (60 FPS output wanted, 30 measured).
      ).call(TikTokVideoPreparationRequest(
          inputFile: input,
          fileName: 'a.mp4',
          onProgress: (fraction) => events.add('$fraction'),
          onAttempt: (attempt, maxAttempts) =>
              events.add('try $attempt/$maxAttempts')));
      expect(commands, hasLength(2));
      final retry = events.indexWhere((event) => event.startsWith('try 2/'));
      expect(retry, greaterThan(0), reason: '$events');
      // At most the renders this spec's ladder allows, never fewer than 2.
      expect(int.parse(events[retry].split('/').last),
          inInclusiveRange(2, 5));
      expect(events.where((event) => event.startsWith('try')), hasLength(1));
      // The second render starts again at 0 right after it is announced.
      expect(events[retry + 1], '0.0');
      final first = events.sublist(0, retry).map(double.parse).toList();
      final second = events.sublist(retry + 1).map(double.parse).toList();
      expect(first.first, 0);
      expect(first.last, lessThan(1));
      for (final render in [first, second]) {
        for (var i = 1; i < render.length; i++) {
          expect(render[i], greaterThan(render[i - 1]));
        }
      }
      expect(second.last, 1);
      await result.cleanupTemporaryFiles();
    });

    test('a timed-out copy is cancelled and the original sent', () async {
      final done = Completer<bool>();
      var cancellations = 0;
      final result = await processor(
              sourceVideo: compliant(),
              timeout: const Duration(milliseconds: 30),
              run: (arguments) async {
                commands.add(arguments);
                return TikTokVideoTask(
                    result: done.future,
                    cancel: () async {
                      cancellations += 1;
                      done.complete(false);
                    });
              })
          .call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'seller.mp4'));
      expect(cancellations, 1);
      expect(result.file.path, input.path);
      expect(result.isPassthrough, isTrue);
    });

    test('remuxOnly copies the untouched main without planning an encode',
        () async {
      // Neither H.264 nor CFR: a TikTok encode would re-encode this file.
      final result = await processor(sourceVideo: source, output: source).call(
          TikTokVideoPreparationRequest(
              inputFile: input,
              fileName: 'clip.mov',
              remuxOnly: true,
              spec: const PublishVideoEncodeSpec(
                  variant: PublishVideoVariant.compact,
                  width: 1,
                  height: 1,
                  frameRate: 30,
                  videoBitsPerSecond: 1,
                  maxFileBytes: 1)));
      expect(result.isPassthrough, isTrue);
      expect(result.variant, PublishVideoVariant.main);
      expect(result.fileName, 'clip.mp4');
      expect(result.file.path, isNot(input.path));
      expect(commands.single, containsAllInOrder(['-c', 'copy']));
      expect(commands.single, isNot(contains('-c:v')));
      expect((result.width, result.height), (720, 1280));
      expect(result.hdrToneMapSkipped, isFalse);
      await result.cleanupTemporaryFiles();
      expect(temporary.existsSync(), isFalse);
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });

    test('remuxOnly never blocks the post when it cannot copy', () async {
      final desktop = await processor(isAndroid: false).call(
          TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'clip.mp4', remuxOnly: true));
      expect(desktop.file.path, input.path);
      expect(desktop.isPassthrough, isTrue);
      expect(commands, isEmpty);
      expect(probes, isEmpty);
      final unreadable = await processor(
          probe: (path) async => TikTokVideoTask(
              result: Future.value(null),
              cancel: () async {})).call(TikTokVideoPreparationRequest(
          inputFile: input, fileName: 'clip.mp4', remuxOnly: true));
      expect(unreadable.file.path, input.path);
      expect((unreadable.width, unreadable.height), (0, 0));
      expect(unreadable.hdrToneMapSkipped, isFalse,
          reason: 'an unreadable source is not known to be HDR');
      expect(commands, isEmpty);
    });

    test('remuxOnly still honours a cancel and a duration limit', () async {
      await expectLater(
          processor().call(TikTokVideoPreparationRequest(
              inputFile: input,
              fileName: 'clip.mp4',
              remuxOnly: true,
              isCancelled: () => true)),
          throwsA(isA<TikTokVideoPreparationException>()));
      await expectLater(
          processor(sourceVideo: compliant()).call(
              TikTokVideoPreparationRequest(
                  inputFile: input,
                  fileName: 'clip.mp4',
                  remuxOnly: true,
                  maxDurationSeconds: 0)),
          throwsA(isA<TikTokVideoPreparationException>()));
      expect(commands, isEmpty);
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });

    TikTokVideoMetadata hdrSource(
            {String majorBrand = 'isom',
            int width = 1080,
            int height = 1920}) =>
        compliant(
            codec: 'hevc',
            colorTransfer: 'arib-std-b67',
            majorBrand: majorBrand,
            width: width,
            height: height);

    TikTokVideoRunner onlyCopySucceeds() => (arguments) async {
          commands.add(arguments);
          final succeeded = arguments.contains('copy');
          if (succeeded) File(arguments.last).writeAsBytesSync([3, 2, 1, 4]);
          return TikTokVideoTask(
              result: Future.value(succeeded), cancel: () async {});
        };

    test('remuxOnly tone-maps an HDR source instead of copying it', () async {
      final progress = <double>[];
      final result = await processor(
              sourceVideo: hdrSource(), output: compliant(frames: 30))
          .call(TikTokVideoPreparationRequest(
              inputFile: input,
              fileName: 'hdr.mp4',
              remuxOnly: true,
              onProgress: progress.add));
      expect(commands.single, isNot(contains('copy')));
      expect(commands.single, contains('h264_mediacodec'));
      expect(filters(commands.single),
          'fps=30,${publishFitScaleFilter(1080, 1920)},$publishHdrToneMapFilter,$publishSdrColorFilter,${publishFitPadFilter(1080, 1920)}');
      expect(result.isPassthrough, isFalse);
      expect(result.hdrToneMapSkipped, isFalse);
      expect(result.variant, PublishVideoVariant.main);
      expect(result.fileName, 'hdr_tiktok.mp4');
      expect(result.contentType, 'video/mp4');
      expect(result.measuredMedia!.videoCodec, 'h264');
      expect(progress.last, 1);
      await result.cleanupTemporaryFiles();
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });

    test('a remuxOnly HDR encode keeps the given caps', () async {
      final result = await processor(
              sourceVideo: hdrSource(), output: compliant(frames: 30))
          .call(TikTokVideoPreparationRequest(
              inputFile: input,
              fileName: 'hdr.mp4',
              remuxOnly: true,
              spec: const PublishVideoEncodeSpec(
                variant: PublishVideoVariant.main,
                width: publishPortraitCanvasWidth,
                height: publishPortraitCanvasHeight,
                frameRate: 30,
                videoBitsPerSecond: instagramReelsMaxVideoBitsPerSecond,
                audioSampleRate: publishCompactAudioSampleRate,
                audioChannels: publishCompactAudioChannels,
                maxFileBytes: instagramReelsMaxFileBytes,
                maxVideoBitsPerSecond: instagramReelsMaxVideoBitsPerSecond,
              )));
      expect(commands.single,
          containsAllInOrder(['-c:a', 'aac', '-ar', '48000', '-ac', '2']));
      expect(result.isPassthrough, isFalse);
      expect(result.hdrToneMapSkipped, isFalse);
      await result.cleanupTemporaryFiles();
    });

    test('a remuxOnly HDR file that only renders untoned is flagged', () async {
      final result = await processor(
        sourceVideo: hdrSource(),
        output: compliant(frames: 30),
        run: failUntil(2),
      ).call(TikTokVideoPreparationRequest(
          inputFile: input, fileName: 'hdr.mp4', remuxOnly: true));
      expect(commands.map(filters), [
        'fps=30,${publishFitScaleFilter(1080, 1920)},$publishHdrToneMapFilter,$publishSdrColorFilter,${publishFitPadFilter(1080, 1920)}',
        'fps=30,${publishFitScaleFilter(1080, 1920)},$publishSdrColorFilter,${publishFitPadFilter(1080, 1920)}',
      ]);
      expect(result.isPassthrough, isFalse);
      expect(result.hdrToneMapSkipped, isTrue);
      await result.cleanupTemporaryFiles();
    });

    test('when no HDR encode works, remuxOnly sends the copy and flags it',
        () async {
      final hdr = hdrSource();
      final result = await processor(
        sourceVideo: hdr,
        output: hdr,
        run: onlyCopySucceeds(),
      ).call(TikTokVideoPreparationRequest(
          inputFile: input, fileName: 'hdr.mp4', remuxOnly: true));
      expect(commands, hasLength(3));
      expect(commands.last, containsAllInOrder(['-c', 'copy']));
      expect(result.isPassthrough, isTrue);
      expect(result.file.path, isNot(input.path));
      expect(result.contentType, 'video/mp4');
      expect(result.hdrToneMapSkipped, isTrue);
      await result.cleanupTemporaryFiles();
      expect(temporary.existsSync(), isFalse);
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });

    test('remuxOnly encodes a 4K SDR source once at 1080p class', () async {
      final uhd = compliant(width: 2160, height: 3840, videoBitRate: 45000000);
      final result = await processor(
        sourceVideo: uhd,
        output: compliant(frames: 30, videoBitRate: 8000000),
      ).call(TikTokVideoPreparationRequest(
          inputFile: input, fileName: 'clip.mp4', remuxOnly: true));
      expect(commands, hasLength(1),
          reason: 'no stream copy of the 4K file is made first');
      expect(filters(commands.single), 'fps=30,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}');
      expect(commands.single, containsAllInOrder(['-b:v', '8000000']));
      expect(result.isPassthrough, isFalse);
      expect((result.width, result.height), (1080, 1920));
      expect(result.hdrToneMapSkipped, isFalse);
      expect(input.readAsBytesSync(), [1, 2, 3]);
      await result.cleanupTemporaryFiles();
    });

    test('remuxOnly encodes a source in non-square pixels instead of copying it',
        () async {
      // The 2026-12-10 clip: stored 1080x2400 in 400:81 pixels, a 2400x1080
      // picture. A stream copy would keep the stored pixels, which a
      // destination may show squeezed.
      final stored = compliant(
          width: 2400,
          height: 1080,
          videoBitRate: 8000000,
          pixelAspectRatio: 400 / 81);
      final result = await processor(
        sourceVideo: stored,
        output: compliant(
            width: 2400, height: 1080, frames: 30, videoBitRate: 8000000),
      ).call(TikTokVideoPreparationRequest(
          inputFile: input, fileName: 'game.mp4', remuxOnly: true));
      expect(commands, hasLength(1), reason: 'no stream copy is made first');
      expect(filters(commands.single),
          'fps=30,${publishFitScaleFilter(2400, 1080)},${publishFitPadFilter(2400, 1080)}');
      expect(result.isPassthrough, isFalse);
      expect((result.width, result.height), (2400, 1080));
      await result.cleanupTemporaryFiles();
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });

    test('when the 1080p encode of a 4K source fails, remuxOnly sends a copy '
        'without the HDR note', () async {
      final uhd = compliant(width: 2160, height: 3840, videoBitRate: 45000000);
      final result = await processor(
        sourceVideo: uhd,
        output: uhd,
        run: onlyCopySucceeds(),
      ).call(TikTokVideoPreparationRequest(
          inputFile: input, fileName: 'clip.mp4', remuxOnly: true));
      expect(filters(commands.first), 'fps=30,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}');
      expect(commands.last, containsAllInOrder(['-c', 'copy']));
      expect(result.isPassthrough, isTrue);
      expect(result.hdrToneMapSkipped, isFalse);
      await result.cleanupTemporaryFiles();
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });

    test('an HDR MOV that cannot be encoded or copied is not encoded twice',
        () async {
      final result = await processor(
        sourceVideo: hdrSource(majorBrand: 'qt  '),
        run: copyFails(encodes: false),
      ).call(TikTokVideoPreparationRequest(
          inputFile: input, fileName: 'IMG_0001.MOV', remuxOnly: true));
      // Two tone-map ladder renders, then one copy; no second ladder.
      expect(commands, hasLength(3));
      expect(commands.last, containsAllInOrder(['-c', 'copy']));
      expect(result.file.path, input.path);
      expect(result.contentType, 'video/quicktime');
      expect(result.hdrToneMapSkipped, isTrue);
      expect(temporary.existsSync(), isFalse);
    });

    test('an HDR shape no main fits is copied and flagged in remuxOnly',
        () async {
      final odd = hdrSource(width: 2, height: 8192);
      final result = await processor(sourceVideo: odd, output: odd).call(
          TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'odd.mp4', remuxOnly: true));
      expect(commands.single, containsAllInOrder(['-c', 'copy']));
      expect(result.isPassthrough, isTrue);
      expect(result.hdrToneMapSkipped, isTrue);
      await result.cleanupTemporaryFiles();
    });

    test('a cancel during the remuxOnly HDR encode stops without a copy',
        () async {
      var owned = true;
      await expectLater(
          processor(
            sourceVideo: hdrSource(),
            run: (arguments) async {
              commands.add(arguments);
              final done = Completer<bool>();
              scheduleMicrotask(() => owned = false);
              return TikTokVideoTask(
                  result: done.future,
                  cancel: () async => done.complete(false));
            },
          ).call(TikTokVideoPreparationRequest(
              inputFile: input,
              fileName: 'hdr.mp4',
              remuxOnly: true,
              isCancelled: () => !owned)),
          throwsA(isA<TikTokVideoPreparationException>()
              .having((error) => error.isCancelled, 'cancelled', isTrue)));
      expect(commands, hasLength(1));
      expect(commands.single, isNot(contains('copy')));
      expect(temporary.existsSync(), isFalse);
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });

    test('passthrough can be refused and never applies to other copies',
        () async {
      final refused = await processor(
              sourceVideo: compliant(), output: compliant(frames: 30))
          .call(TikTokVideoPreparationRequest(
              inputFile: input,
              fileName: 'seller.mp4',
              allowPassthrough: false));
      expect(refused.isPassthrough, isFalse);
      expect(refused.file.path, isNot(input.path));
      expect(commands, hasLength(1));
      await refused.cleanupTemporaryFiles();
      const spec = PublishVideoEncodeSpec(
        variant: PublishVideoVariant.compact,
        width: 1080,
        height: 1920,
        frameRate: 30,
        videoBitsPerSecond: 8000000,
        audioSampleRate: 48000,
        audioChannels: 2,
        maxFileBytes: 1000,
      );
      final copy = await processor(
              sourceVideo: compliant(), output: compliant(frames: 30))
          .call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'seller.mp4', spec: spec));
      expect(copy.isPassthrough, isFalse);
      expect(copy.variant, PublishVideoVariant.compact);
      expect(copy.fileName, 'seller_compact.mp4');
      expect(commands, hasLength(2));
      await copy.cleanupTemporaryFiles();
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });

    test('keeps a 60 FPS source at a constant 60 instead of 30', () async {
      final result = await processor(
              sourceVideo: compliant(fps: 60000 / 1001, videoBitRate: 8000000),
              output: compliant(fps: 60, frames: 60))
          .call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'sixty.mp4'));
      expect(filters(commands.single), 'fps=60,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}');
      expect(commands.single,
          containsAllInOrder(['-r', '60', '-fps_mode', 'cfr']));
      // 8 Mbps plus 25 percent, under the 12 Mbps 1080p60 recommendation.
      expect(commands.single, containsAllInOrder(['-b:v', '10000000']));
      expect(result.frameRate, 60);
      expect(result.isPassthrough, isFalse);
      await result.cleanupTemporaryFiles();
    });

    test('an encoder that cannot keep 60 FPS is retried once at 30', () async {
      final result = await processor(
              sourceVideo: compliant(fps: 60000 / 1001, videoBitRate: 8000000),
              // The phone delivered 30 FPS: rejected at 60, accepted at 30.
              output: compliant(fps: 30, frames: 30))
          .call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'sixty.mp4'));
      expect(commands.map(filters),
          ['fps=60,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}', 'fps=30,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}']);
      expect(
          commands.last, containsAllInOrder(['-b:v', '8000000', '-r', '30']));
      expect(result.frameRate, 30);
      expect(result.fileName, 'sixty_tiktok.mp4');
      expect(temporary.listSync().map((entry) => entry.uri.pathSegments.last),
          ['sixty_tiktok.mp4'],
          reason: 'the retry file becomes the result and nothing else is left');
      await result.cleanupTemporaryFiles();
    });

    test('a timed-out render is cancelled and retried at the next step',
        () async {
      final hung = Completer<bool>();
      var cancellations = 0;
      var runs = 0;
      final result = await processor(
              sourceVideo: compliant(fps: 60, codec: 'hevc'),
              output: compliant(fps: 30, frames: 30),
              timeout: const Duration(milliseconds: 40),
              run: (arguments) async {
                commands.add(arguments);
                runs += 1;
                if (runs == 1) {
                  return TikTokVideoTask(
                      result: hung.future,
                      cancel: () async {
                        cancellations += 1;
                        hung.complete(false);
                      });
                }
                File(arguments.last).writeAsBytesSync([3, 2, 1, 4]);
                return TikTokVideoTask(
                    result: Future.value(true), cancel: () async {});
              })
          .call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'a.mp4'));
      expect(cancellations, 1);
      expect(commands.map(filters),
          ['fps=60,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}', 'fps=30,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}']);
      expect(commands.last.last, isNot(commands.first.last),
          reason: 'the retry never writes where the cancelled session wrote');
      expect(result.frameRate, 30);
      await result.cleanupTemporaryFiles();
    });

    test('an ownership change stops the retry ladder at once', () async {
      var owned = true;
      await expectLater(
          processor(
            sourceVideo:
                compliant(codec: 'mpeg4', width: 3840, height: 2160, fps: 60),
            run: (arguments) async {
              commands.add(arguments);
              final done = Completer<bool>();
              scheduleMicrotask(() => owned = false);
              return TikTokVideoTask(
                  result: done.future,
                  cancel: () async => done.complete(false));
            },
          ).call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'a.mp4', isCancelled: () => !owned)),
          throwsA(isA<TikTokVideoPreparationException>()));
      expect(commands, hasLength(1));
      expect(temporary.existsSync(), isFalse);
    });

    test('a 4K 60 FPS encode starts at 1080p, steps to 30 FPS, then stops',
        () async {
      await expectLater(
          processor(
            sourceVideo: compliant(
                codec: 'mpeg4',
                width: 3840,
                height: 2160,
                fps: 60,
                videoBitRate: 30000000),
            run: failUntil(99),
          ).call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'uhd.mp4')),
          throwsA(isA<TikTokVideoPreparationException>()));
      expect(commands.map(filters), [
        'fps=60,${publishFitScaleFilter(1920, 1080)},${publishFitPadFilter(1920, 1080)}',
        'fps=30,${publishFitScaleFilter(1920, 1080)},${publishFitPadFilter(1920, 1080)}',
      ]);
      expect(commands.map((command) => command[command.indexOf('-b:v') + 1]),
          ['12000000', '8000000']);
      expect(temporary.existsSync(), isFalse);
    });

    test('SDR sources keep their own colour tags', () async {
      final result = await processor().call(
          TikTokVideoPreparationRequest(inputFile: input, fileName: 'a.mp4'));
      expect(filters(commands.single), isNot(contains('setparams')));
      expect(commands.single, isNot(contains('-color_trc')));
      await result.cleanupTemporaryFiles();
    });

    test('follows the source bitrate within the output cap', () async {
      final result = await processor(
              sourceVideo: compliant(codec: 'hevc', videoBitRate: 5000000),
              output: compliant(frames: 30))
          .call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'seller.mp4'));
      expect(commands.single, containsAllInOrder(['-b:v', '6250000']));
      await result.cleanupTemporaryFiles();
    });

    test('renders a letterboxed portrait copy with stereo 48 kHz audio',
        () async {
      final landscape = compliant(width: 1920, height: 1080);
      final spec = planPublishVideos(
              source: landscape.toPublishVideoSource(sizeBytes: 3),
              platforms: {SocialPlatform.facebookReels},
              mainMustBePrepared: false)
          .portrait!;
      final result =
          await processor(sourceVideo: landscape, output: compliant(frames: 30))
              .call(TikTokVideoPreparationRequest(
                  inputFile: input, fileName: 'wide.mov', spec: spec));
      expect(
          commands.single,
          containsAllInOrder([
            '-map',
            '0:v:0',
            '-map',
            '0:a:0?',
            '-vf',
            'fps=30,${publishFitScaleFilter(1080, 608)},${publishFitPadFilter(1080, 608)},pad=1080:1920:0:656:black',
          ]));
      expect(
          commands.single,
          containsAllInOrder(
              ['-c:a', 'aac', '-ar', '48000', '-ac', '2', '-b:a', '192k']));
      expect(result.variant, PublishVideoVariant.portrait);
      expect(result.fileName, 'wide_portrait.mp4');
      expect((result.width, result.height), (1080, 1920));
      await result.cleanupTemporaryFiles();
      for (final output in [
        compliant(frames: 30, sampleRate: 44100),
        compliant(frames: 30, channels: 1),
        compliant(width: 1920, height: 1080, frames: 30),
      ]) {
        await expectLater(
            processor(sourceVideo: landscape, output: output).call(
                TikTokVideoPreparationRequest(
                    inputFile: input, fileName: 'wide.mov', spec: spec)),
            throwsA(isA<TikTokVideoPreparationException>()));
        expect(temporary.existsSync(), isFalse);
      }
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });

    test('tone-maps HDR and retries once without it when that fails', () async {
      final result = await processor(
        sourceVideo: compliant(codec: 'hevc', colorTransfer: 'arib-std-b67'),
        output: compliant(frames: 30),
        run: failUntil(2),
      ).call(
          TikTokVideoPreparationRequest(inputFile: input, fileName: 'hdr.mp4'));
      expect(commands, hasLength(2));
      expect(filters(commands.first),
          'fps=30,${publishFitScaleFilter(1080, 1920)},$publishHdrToneMapFilter,$publishSdrColorFilter,${publishFitPadFilter(1080, 1920)}');
      expect(filters(commands.last),
          'fps=30,${publishFitScaleFilter(1080, 1920)},$publishSdrColorFilter,${publishFitPadFilter(1080, 1920)}',
          reason: 'an untoned 8-bit file is still tagged SDR, never HDR');
      for (final command in commands) {
        expect(command, containsAllInOrder(publishSdrColorArguments));
      }
      expect(result.hdrToneMapSkipped, isTrue);
      await result.cleanupTemporaryFiles();
    });

    test('only an HDR render made without tone-mapping is flagged', () async {
      final hdr = compliant(codec: 'hevc', colorTransfer: 'arib-std-b67');
      final toned =
          await processor(sourceVideo: hdr, output: compliant(frames: 30)).call(
              TikTokVideoPreparationRequest(
                  inputFile: input, fileName: 'hdr.mp4'));
      expect(commands, hasLength(1));
      expect(toned.hdrToneMapSkipped, isFalse);
      await toned.cleanupTemporaryFiles();
      final sdr = await processor(
              sourceVideo: compliant(codec: 'mpeg4'),
              output: compliant(frames: 30))
          .call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'sdr.mp4'));
      expect(sdr.isPassthrough, isFalse);
      expect(sdr.hdrToneMapSkipped, isFalse);
      await sdr.cleanupTemporaryFiles();
      final landscape = compliant(
          codec: 'hevc', colorTransfer: 'smpte2084', width: 1920, height: 1080);
      final spec = planPublishVideos(
              source: landscape.toPublishVideoSource(sizeBytes: 3),
              platforms: {SocialPlatform.facebookReels},
              mainMustBePrepared: false)
          .portrait!;
      commands.clear();
      final portrait = await processor(
        sourceVideo: landscape,
        output: compliant(frames: 30),
        run: failUntil(2),
      ).call(TikTokVideoPreparationRequest(
          inputFile: input, fileName: 'wide.mov', spec: spec));
      expect(commands, hasLength(2));
      expect(portrait.variant, PublishVideoVariant.portrait);
      expect(portrait.hdrToneMapSkipped, isTrue);
      await portrait.cleanupTemporaryFiles();
    });

    test('a 4K source is encoded at 1080p class from the first try', () async {
      final result = await processor(
        sourceVideo: compliant(
            codec: 'mpeg4', width: 3840, height: 2160, videoBitRate: 30000000),
        output: compliant(width: 1920, height: 1080, frames: 30),
      ).call(
          TikTokVideoPreparationRequest(inputFile: input, fileName: 'uhd.mp4'));
      expect(commands.map(filters), ['fps=30,${publishFitScaleFilter(1920, 1080)},${publishFitPadFilter(1920, 1080)}']);
      expect(commands.single, containsAllInOrder(['-b:v', '8000000']));
      expect((result.width, result.height), (1920, 1080));
      await result.cleanupTemporaryFiles();
    });

    test('a compliant 4K original is encoded at 1080p instead of passed through',
        () async {
      final result = await processor(
        sourceVideo:
            compliant(width: 2160, height: 3840, videoBitRate: 45000000),
        output: compliant(frames: 30),
      ).call(
          TikTokVideoPreparationRequest(inputFile: input, fileName: 'uhd.mp4'));
      expect(result.isPassthrough, isFalse);
      expect(filters(commands.single), 'fps=30,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}');
      expect((result.width, result.height), (1080, 1920));
      await result.cleanupTemporaryFiles();
    });

    test('HDR starts at 1080p class and steps to 30 FPS, then untoned',
        () async {
      await expectLater(
          processor(
            sourceVideo: compliant(
                codec: 'hevc',
                width: 3840,
                height: 2160,
                fps: 60,
                colorTransfer: 'smpte2084'),
            run: failUntil(99),
          ).call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'hdr.mp4')),
          throwsA(isA<TikTokVideoPreparationException>().having(
              (error) => error.message,
              'message',
              'เตรียมวิดีโอสำหรับ TikTok ไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่หรือใช้โทรศัพท์เครื่องอื่น')));
      expect(commands.map(filters), [
        'fps=60,${publishFitScaleFilter(1920, 1080)},$publishHdrToneMapFilter,$publishSdrColorFilter,${publishFitPadFilter(1920, 1080)}',
        'fps=30,${publishFitScaleFilter(1920, 1080)},$publishHdrToneMapFilter,$publishSdrColorFilter,${publishFitPadFilter(1920, 1080)}',
        'fps=30,${publishFitScaleFilter(1920, 1080)},$publishSdrColorFilter,${publishFitPadFilter(1920, 1080)}',
      ]);
      expect(temporary.existsSync(), isFalse);
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });

    test('a failed 1080p SDR encode is not retried', () async {
      await expectLater(
          processor(run: failUntil(99)).call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'seller.mp4')),
          throwsA(isA<TikTokVideoPreparationException>().having(
              (error) => error.isOverPlatformLimit, 'over limit', isFalse)));
      expect(commands, hasLength(1));
    });

    test('an encode that fails on a full phone says so', () async {
      debugStorageFullProbe = (_) async => true;
      addTearDown(() => debugStorageFullProbe = null);
      await expectLater(
          processor(run: failUntil(99)).call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'seller.mp4')),
          throwsA(isA<TikTokVideoPreparationException>().having(
              (error) => error.message, 'message', deviceStorageFullMessage)));
      expect(commands, hasLength(1));
      expect(temporary.existsSync(), isFalse);
    });

    test('rejects an output larger than its file limit', () async {
      const spec = PublishVideoEncodeSpec(
        variant: PublishVideoVariant.main,
        width: 720,
        height: 1280,
        frameRate: 30,
        videoBitsPerSecond: 4000000,
        maxFileBytes: 3,
      );
      await expectLater(
          processor().call(TikTokVideoPreparationRequest(
              inputFile: input, fileName: 'seller.mp4', spec: spec)),
          throwsA(isA<TikTokVideoPreparationException>()
              .having((error) => error.message, 'message',
                  'แปลงวิดีโอแล้วภาพหรือเสียงไม่สมบูรณ์ จึงยังไม่อัปโหลด ลองเลือกวิดีโออื่นหรือใช้โทรศัพท์เครื่องอื่น')
              .having(
                  (error) => error.isOverPlatformLimit, 'over limit', isTrue)));
      expect(commands, hasLength(1));
      expect(temporary.existsSync(), isFalse);
    });

    test('copy messages name the selected channels and never 30 FPS', () async {
      const spec = PublishVideoEncodeSpec(
        variant: PublishVideoVariant.portrait,
        width: 1080,
        height: 608,
        canvas: PublishVideoCanvas(width: 1080, height: 1920, x: 0, y: 656),
        frameRate: 30,
        videoBitsPerSecond: 8000000,
        maxFileBytes: 1000,
      );
      Future<String> failure(TikTokVideoPreparationRequest request,
          {bool isAndroid = true, TikTokVideoRunner? run}) async {
        try {
          await processor(isAndroid: isAndroid, run: run).call(request);
        } on TikTokVideoPreparationException catch (error) {
          return error.message;
        }
        fail('Preparation must fail');
      }

      final messages = [
        await failure(
            TikTokVideoPreparationRequest(
                inputFile: input, fileName: 'a.mp4', spec: spec),
            isAndroid: false),
        await failure(
            TikTokVideoPreparationRequest(inputFile: input, fileName: 'a.mp4'),
            isAndroid: false),
        await failure(
            TikTokVideoPreparationRequest(
                inputFile: input, fileName: 'a.mp4', spec: spec),
            run: failUntil(99)),
      ];
      expect(messages, [
        'เครื่องนี้ยังเตรียมวิดีโอสำหรับช่องทางที่เลือกไม่ได้ ลองใช้โทรศัพท์เครื่องอื่น',
        'เครื่องนี้ยังเตรียมวิดีโอสำหรับ TikTok ไม่ได้ ลองใช้โทรศัพท์เครื่องอื่น',
        'เตรียมวิดีโอสำหรับช่องทางที่เลือกไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่หรือใช้โทรศัพท์เครื่องอื่น',
      ]);
      expect(messages.where((message) => message.contains('FPS')), isEmpty);
    });
  });
}
