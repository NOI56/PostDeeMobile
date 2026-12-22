import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/clip_segmenter.dart';
import 'package:postdee_mobile/features/uploader/device_storage_full.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/publish_picture_shape.dart';
import 'package:postdee_mobile/features/uploader/publish_video_plan.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory fixture;
  late File input;
  late Directory temporary;
  late List<List<String>> commands;
  late Map<String, double> durations;

  setUp(() {
    fixture = Directory.systemTemp.createTempSync('postdee-clip-segment-test-');
    input = File('${fixture.path}/original.mp4')..writeAsBytesSync([1, 2, 3]);
    temporary = Directory('${fixture.path}/parts');
    commands = [];
    durations = {};
  });
  tearDown(() {
    if (fixture.existsSync()) fixture.deleteSync(recursive: true);
  });

  ClipSegmentProbeResult media({
    double duration = 10,
    bool output = false,
    bool hasAudio = true,
    String videoCodec = 'h264',
    int? frames,
    int width = 720,
    int height = 1280,
    int? sizeBytes,
    double fps = 30,
    double? realFps,
    String? colorTransfer,
  }) =>
      ClipSegmentProbeResult(
        metadata: PublishMediaMetadata(
          durationSeconds: duration,
          width: width,
          height: height,
          sizeBytes: sizeBytes ?? (output ? 4 : 3),
          hasAudio: hasAudio,
          videoCodec: videoCodec,
          audioCodec: hasAudio ? 'aac' : null,
          fps: fps,
          realFps: realFps,
          container: 'mov,mp4,m4a,3gp,3g2,mj2',
          colorTransfer: colorTransfer,
        ),
        decodedPrefixFrameCount:
            frames ?? (output ? (duration.clamp(0, 2) * fps).round() : null),
      );

  ClipSegmentRequest request({
    List<ClipSegmentRange>? ranges,
    bool Function()? isCancelled,
    void Function(int, int)? onProgress,
    void Function(ClipSegmentProgress)? onPartProgress,
    String name = 'original.mp4',
  }) =>
      ClipSegmentRequest(
        inputFile: input,
        fileName: name,
        ranges: ranges ??
            const [
              ClipSegmentRange(
                  index: 0,
                  startSeconds: 0,
                  endSeconds: 5,
                  minimumDurationSeconds: 3,
                  maximumDurationSeconds: 5),
              ClipSegmentRange(
                  index: 1,
                  startSeconds: 5,
                  endSeconds: 10,
                  minimumDurationSeconds: 3,
                  maximumDurationSeconds: 5),
            ],
        isCancelled: isCancelled,
        onProgress: onProgress,
        onPartProgress: onPartProgress,
      );

  FfmpegClipSegmenter processor({
    ClipSegmentRunner? run,
    ClipSegmentProbe? probe,
    ClipSegmentProbeResult? source,
    ClipSegmentProbeResult Function(double)? output,
    bool isAndroid = true,
    bool isIOS = false,
    Future<Directory> Function(String)? createTemporaryDirectory,
    Duration timeout = const Duration(seconds: 2),
    Duration stallTimeout = publishRenderStallTimeout,
  }) =>
      FfmpegClipSegmenter(
        isAndroid: isAndroid,
        isIOS: isIOS,
        createTemporaryDirectory:
            createTemporaryDirectory ?? (_) async => temporary..createSync(),
        run: run ??
            (args) async {
              commands.add(args);
              durations[args.last] = double.parse(args[args.indexOf('-t') + 1]);
              File(args.last).writeAsBytesSync([4, 3, 2, 1]);
              return ClipSegmentTask(
                  result: Future.value(true), cancel: () async {});
            },
        probe: probe ??
            (path) async => ClipSegmentTask(
                  result: Future.value(path == input.path
                      ? source ?? media()
                      : output?.call(durations[path]!) ??
                          media(duration: durations[path]!, output: true)),
                  cancel: () async {},
                ),
        renderTimeout: timeout,
        probeTimeout: timeout,
        cancelTimeout: const Duration(milliseconds: 20),
        cancellationPollInterval: const Duration(milliseconds: 2),
        progressPollInterval: const Duration(milliseconds: 2),
        stallTimeout: stallTimeout,
      );

  test('a sideways-stored phone clip is cut upright at the composer size',
      () async {
    // FFmpeg turns frames upright from the rotate flag, but the in-app probe
    // may not report it and sees 1920x1080; scaling to that squashed the
    // upright frames into landscape.
    final source = media(duration: 10, width: 1920, height: 1080);
    final result = await processor(
        source: source,
        output: (seconds) => media(
            duration: seconds,
            output: true,
            width: 1080,
            height: 1920)).call(ClipSegmentRequest(
      inputFile: input,
      fileName: 'original.mp4',
      displayWidth: 1080,
      displayHeight: 1920,
      ranges: const [
        ClipSegmentRange(
            index: 0,
            startSeconds: 0,
            endSeconds: 5,
            minimumDurationSeconds: 3,
            maximumDurationSeconds: 5),
      ],
    ));
    expect(result.parts.single.metadata.width, 1080);
    expect(commands.single, contains('fps=30,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}'));
  });

  test('a composer size for a different video is not trusted', () async {
    final result =
        await processor(source: media(duration: 10)).call(ClipSegmentRequest(
      inputFile: input,
      fileName: 'original.mp4',
      displayWidth: 1920,
      displayHeight: 1080,
      ranges: const [
        ClipSegmentRange(
            index: 0,
            startSeconds: 0,
            endSeconds: 5,
            minimumDurationSeconds: 3,
            maximumDurationSeconds: 5),
      ],
    ));
    expect(result.parts, hasLength(1));
    expect(commands.single, contains('fps=30,${publishFitScaleFilter(720, 1280)},${publishFitPadFilter(720, 1280)}'));
  });

  test('a last part may not end after the probed video track', () async {
    // Why the composer must read the same length as this probe: a file that
    // is 0.03 s longer than its video track used to fail here every time.
    ClipSegmentRange part(int index, double start, double end) =>
        ClipSegmentRange(
            index: index,
            startSeconds: start,
            endSeconds: end,
            minimumDurationSeconds: 3,
            maximumDurationSeconds: 90);
    final source = media(duration: 163.191778, width: 1080, height: 1920);
    await expectLater(
        processor(source: source).call(request(ranges: [
          part(0, 0, 81.610667),
          part(1, 81.610667, 163.221333),
        ])),
        throwsA(isA<ClipSegmentException>().having((e) => e.message, 'message',
            'ช่วงเวลาที่แบ่งคลิปไม่ถูกต้อง กรุณาเลือกใหม่')));
    final result = await processor(
        source: source,
        output: (seconds) => media(
            duration: seconds,
            output: true,
            width: 1080,
            height: 1920)).call(request(ranges: [
      part(0, 0, 81.595889),
      part(1, 81.595889, 163.191778),
    ]));
    expect(result.parts, hasLength(2));
  });

  test('renders every requested range into verified independent files',
      () async {
    final progress = <(int, int)>[];
    final result = await processor().call(
        request(onProgress: (done, total) => progress.add((done, total))));
    expect(result.parts, hasLength(2));
    expect(progress, [(1, 2), (2, 2)]);
    expect(
        commands[0],
        containsAllInOrder(
            ['-ss', '0.000000', '-i', input.path, '-t', '5.000000']));
    expect(
        commands[1],
        containsAllInOrder(
            ['-ss', '5.000000', '-i', input.path, '-t', '5.000000']));
    expect(commands[0], containsAllInOrder(['-c:v', 'h264_mediacodec']));
    expect(commands[0], containsAllInOrder(['-c:a', 'aac']));
    expect(
        commands[0],
        containsAllInOrder(
            ['-flags:v', '-global_header', '-bsf:v', 'extract_extradata']));
    expect(commands[0], isNot(contains('-c:v copy')));
    expect(result.parts.first.metadata.durationSeconds, 5);
    expect(result.parts.first.metadata.sizeBytes, 4);
    expect(result.parts.last.index, 1);
    expect(result.parts.last.startSeconds, 5);
    expect(result.parts.last.endSeconds, 10);
    expect(result.parts.first.fileName, 'original_part_1.mp4');
    expect(input.readAsBytesSync(), [1, 2, 3]);
    await result.cleanupTemporaryFiles();
    await result.cleanupTemporaryFiles();
    expect(temporary.existsSync(), isFalse);
    expect(input.existsSync(), isTrue);
  });

  test('accepts overlapping ranges from different channel plans', () async {
    final result = await processor().call(request(ranges: const [
      ClipSegmentRange(
          index: 4,
          startSeconds: 5,
          endSeconds: 10,
          minimumDurationSeconds: 3,
          maximumDurationSeconds: 5),
      ClipSegmentRange(
          index: 2,
          startSeconds: 0,
          endSeconds: 8,
          minimumDurationSeconds: 3,
          maximumDurationSeconds: 9),
    ]));
    expect(result.parts.map((part) => part.index), [4, 2]);
    await result.cleanupTemporaryFiles();
  });

  test('manual gapped ranges seek to each selected start independently',
      () async {
    final result = await processor().call(request(ranges: const [
      ClipSegmentRange(
          index: 0,
          startSeconds: 1,
          endSeconds: 4,
          minimumDurationSeconds: 3,
          maximumDurationSeconds: 5),
      ClipSegmentRange(
          index: 1,
          startSeconds: 6,
          endSeconds: 9,
          minimumDurationSeconds: 3,
          maximumDurationSeconds: 5),
    ]));
    expect(
        commands[0],
        containsAllInOrder(
            ['-ss', '1.000000', '-i', input.path, '-t', '3.000000']));
    expect(
        commands[1],
        containsAllInOrder(
            ['-ss', '6.000000', '-i', input.path, '-t', '3.000000']));
    expect(result.parts.map((p) => (p.startSeconds, p.endSeconds)),
        [(1, 4), (6, 9)]);
    expect(input.readAsBytesSync(), [1, 2, 3]);
    await result.cleanupTemporaryFiles();
  });

  test('every part seeks before opening the source instead of decoding from 0',
      () async {
    final result = await processor().call(request(ranges: const [
      ClipSegmentRange(
          index: 0,
          startSeconds: 0,
          endSeconds: 3,
          minimumDurationSeconds: 3,
          maximumDurationSeconds: 3),
      ClipSegmentRange(
          index: 1,
          startSeconds: 3,
          endSeconds: 6,
          minimumDurationSeconds: 3,
          maximumDurationSeconds: 3),
      ClipSegmentRange(
          index: 2,
          startSeconds: 6,
          endSeconds: 9,
          minimumDurationSeconds: 3,
          maximumDurationSeconds: 3),
    ]));
    expect(commands, hasLength(3));
    for (final command in commands) {
      final seek = command.indexOf('-ss');
      final open = command.indexOf('-i');
      expect(seek, isNonNegative);
      // An output-side -ss would decode and drop every earlier frame again
      // for each later part.
      expect(seek, lessThan(open));
      expect(command.lastIndexOf('-ss'), seek);
      expect(command.indexOf('-t'), greaterThan(open));
    }
    await result.cleanupTemporaryFiles();
  });

  group('part video bitrate', () {
    PublishMediaMetadata source({
      int sizeBytes = 25000000,
      double? duration = 10,
      int? videoBitRate,
    }) =>
        PublishMediaMetadata(
          durationSeconds: duration,
          width: 1080,
          height: 1920,
          sizeBytes: sizeBytes,
          hasAudio: true,
          videoCodec: 'h264',
          fps: 30,
          videoBitRate: videoBitRate,
        );

    int rate(PublishMediaMetadata media,
            {int width = 1080,
            int height = 1920,
            int fps = 30,
            double part = 60}) =>
        clipSegmentVideoBitsPerSecond(
            source: media,
            width: width,
            height: height,
            frameRate: fps,
            partDurationSeconds: part);

    test('follows the source rate plus 25 percent within the part cap', () {
      expect(rate(source(videoBitRate: 5000000)), 6250000);
      // 25 MB over 10 s is 20 Mbps; plus 25 percent exceeds the recommended
      // 8 Mbps for 1080p30 (61 MB a minute with audio).
      expect(rate(source()), 8000000);
      expect(rate(source(), fps: 60), 12000000,
          reason: '1080p60 parts are about 91 MB a minute');
      expect(rate(source(), width: 720, height: 1280), 5000000);
      expect(rate(source(), width: 720, height: 1280, fps: 60), 7500000);
    });

    test('a light source is not inflated to the floor for its part size', () {
      // The recorded 360x640 Staging source: about 1.10 Mbps, which gets at
      // most 1.5 times its rate instead of the 4 Mbps 360x640 floor.
      expect(
          rate(source(sizeBytes: 24770593, duration: 180),
              width: 360, height: 640, part: 90),
          1651000);
      expect(rate(source(videoBitRate: 3000000)), 4000000,
          reason: 'the floor holds while within 1.5 times the source');
    });

    test('an unreadable source uses the cap for the part size', () {
      expect(rate(source(duration: null)), 8000000);
      expect(rate(source(duration: null), width: 720, height: 1280, fps: 60),
          7500000);
    });

    test('the longest part still fits the upload limit', () {
      // 500 MiB * 0.9 * 8 / 600 s - 192 kbps audio, under the 12 Mbps cap.
      expect(rate(source(videoBitRate: 30000000), fps: 60, part: 600), 6099000);
    });

    test('every rendered part uses the bitrate chosen from its source',
        () async {
      final result =
          await processor(source: media(sizeBytes: 1375000)).call(request());
      expect(commands, hasLength(2));
      for (final command in commands) {
        // 1.1 Mbps gets 1.5 times its rate, not the 4 Mbps 720x1280 floor.
        expect(command, containsAllInOrder(['-b:v', '1650000']));
        expect(command, isNot(contains('6M')));
      }
      await result.cleanupTemporaryFiles();
    });

    test('high-bitrate sources use the recommended part cap', () async {
      final result =
          await processor(source: media(sizeBytes: 25000000)).call(request());
      expect(commands.first, containsAllInOrder(['-b:v', '5000000']));
      await result.cleanupTemporaryFiles();
    });

    test('pieces later joined into a longer part use that part\'s budget',
        () async {
      final pieces = request();
      final result = await processor(source: media(sizeBytes: 25000000))
          .call(ClipSegmentRequest(
        inputFile: pieces.inputFile,
        fileName: pieces.fileName,
        ranges: pieces.ranges,
        bitrateDurationSeconds: 1000,
      ));
      // 500 MiB * 0.9 * 8 / 1000 s - 192 kbps audio, below the 5 Mbps cap.
      for (final command in commands) {
        expect(command, containsAllInOrder(['-b:v', '3582000']));
      }
      await result.cleanupTemporaryFiles();
    });
  });

  group('HDR parts', () {
    String filters(List<String> command) => command[command.indexOf('-vf') + 1];

    ClipSegmentRunner runFailing(int failures) {
      var calls = 0;
      return (args) async {
        commands.add(args);
        durations[args.last] = double.parse(args[args.indexOf('-t') + 1]);
        final succeeded = ++calls > failures;
        if (succeeded) File(args.last).writeAsBytesSync([4, 3, 2, 1]);
        return ClipSegmentTask(
            result: Future.value(succeeded), cancel: () async {});
      };
    }

    test('are tone-mapped to SDR', () async {
      final result =
          await processor(source: media(colorTransfer: 'arib-std-b67'))
              .call(request());
      expect(commands, hasLength(2));
      for (final command in commands) {
        expect(filters(command),
            'fps=30,${publishFitScaleFilter(720, 1280)},$publishHdrToneMapFilter,$publishSdrColorFilter,${publishFitPadFilter(720, 1280)}');
        expect(command, containsAllInOrder(publishSdrColorArguments));
      }
      expect(result.hdrToneMapSkipped, isFalse);
      await result.cleanupTemporaryFiles();
    });

    test('SDR parts are not flagged as skipping the tone-map', () async {
      final result = await processor().call(request());
      expect(result.parts, hasLength(2));
      expect(result.hdrToneMapSkipped, isFalse);
      await result.cleanupTemporaryFiles();
    });

    test('one failed tone-map is retried without it for the rest of the batch',
        () async {
      final result = await processor(
              source: media(colorTransfer: 'smpte2084'), run: runFailing(1))
          .call(request());
      expect(commands.map(filters), [
        'fps=30,${publishFitScaleFilter(720, 1280)},$publishHdrToneMapFilter,$publishSdrColorFilter,${publishFitPadFilter(720, 1280)}',
        'fps=30,${publishFitScaleFilter(720, 1280)},$publishSdrColorFilter,${publishFitPadFilter(720, 1280)}',
        'fps=30,${publishFitScaleFilter(720, 1280)},$publishSdrColorFilter,${publishFitPadFilter(720, 1280)}',
      ]);
      for (final command in commands) {
        // An untoned 8-bit part is still tagged SDR, so nothing later
        // treats it as HDR and tone-maps it again.
        expect(command, containsAllInOrder(publishSdrColorArguments));
      }
      expect(result.parts, hasLength(2));
      expect(result.hdrToneMapSkipped, isTrue);
      await result.cleanupTemporaryFiles();
    });

    test('a later part that loses the tone-map flags the batch', () async {
      var calls = 0;
      final result = await processor(
          source: media(colorTransfer: 'smpte2084'),
          run: (args) async {
            commands.add(args);
            durations[args.last] = double.parse(args[args.indexOf('-t') + 1]);
            final succeeded = ++calls != 2;
            if (succeeded) File(args.last).writeAsBytesSync([4, 3, 2, 1]);
            return ClipSegmentTask(
                result: Future.value(succeeded), cancel: () async {});
          }).call(request());
      expect(commands.map(filters), [
        'fps=30,${publishFitScaleFilter(720, 1280)},$publishHdrToneMapFilter,$publishSdrColorFilter,${publishFitPadFilter(720, 1280)}',
        'fps=30,${publishFitScaleFilter(720, 1280)},$publishHdrToneMapFilter,$publishSdrColorFilter,${publishFitPadFilter(720, 1280)}',
        'fps=30,${publishFitScaleFilter(720, 1280)},$publishSdrColorFilter,${publishFitPadFilter(720, 1280)}',
      ]);
      expect(result.parts, hasLength(2));
      expect(result.hdrToneMapSkipped, isTrue);
      await result.cleanupTemporaryFiles();
    });

    test('an unverified tone-mapped part is also retried once', () async {
      var outputs = 0;
      final result = await processor(
          source: media(colorTransfer: 'smpte2084'),
          output: (duration) => ++outputs == 1
              ? media(duration: duration, output: true, frames: 0)
              : media(duration: duration, output: true)).call(request());
      expect(commands, hasLength(3));
      expect(filters(commands.first), contains('tonemap'));
      expect(filters(commands[1]), isNot(contains('tonemap')));
      expect(result.parts, hasLength(2));
      expect(result.hdrToneMapSkipped, isTrue);
      await result.cleanupTemporaryFiles();
    });

    test('stops when the retry without tone-mapping also fails', () async {
      await expectLater(
          processor(
                  source: media(colorTransfer: 'smpte2084'),
                  run: runFailing(99))
              .call(request()),
          throwsA(isA<ClipSegmentException>()));
      expect(commands, hasLength(2));
      expect(temporary.existsSync(), isFalse);
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });

    test('SDR parts are never tone-mapped or retried', () async {
      await expectLater(processor(run: runFailing(99)).call(request()),
          throwsA(isA<ClipSegmentException>()));
      expect(commands, hasLength(1));
      expect(filters(commands.single), 'fps=30,${publishFitScaleFilter(720, 1280)},${publishFitPadFilter(720, 1280)}');
      expect(commands.single, isNot(contains('-color_trc')));
    });

    test('a 60 FPS HDR part steps to 30 FPS before dropping the tone-map',
        () async {
      await expectLater(
          processor(
                  source: media(fps: 60, colorTransfer: 'smpte2084'),
                  run: runFailing(99))
              .call(request()),
          throwsA(isA<ClipSegmentException>()));
      expect(commands.map(filters), [
        'fps=60,${publishFitScaleFilter(720, 1280)},$publishHdrToneMapFilter,$publishSdrColorFilter,${publishFitPadFilter(720, 1280)}',
        'fps=30,${publishFitScaleFilter(720, 1280)},$publishHdrToneMapFilter,$publishSdrColorFilter,${publishFitPadFilter(720, 1280)}',
        'fps=30,${publishFitScaleFilter(720, 1280)},$publishSdrColorFilter,${publishFitPadFilter(720, 1280)}',
      ]);
      expect(temporary.existsSync(), isFalse);
    });
  });

  group('part frame rate', () {
    test('a part that cannot keep 60 FPS is cut at 30 for the whole batch',
        () async {
      // The phone delivered 30 FPS: rejected at 60, accepted at 30.
      final result = await processor(
              source: media(fps: 60, sizeBytes: 25000000),
              output: (duration) =>
                  media(duration: duration, output: true, realFps: 30))
          .call(request());
      expect(
          commands.map((command) => (
                command[command.indexOf('-vf') + 1],
                command[command.indexOf('-r') + 1],
                command[command.indexOf('-b:v') + 1],
              )),
          [
            ('fps=60,${publishFitScaleFilter(720, 1280)},${publishFitPadFilter(720, 1280)}', '60', '7500000'),
            ('fps=30,${publishFitScaleFilter(720, 1280)},${publishFitPadFilter(720, 1280)}', '30', '5000000'),
            ('fps=30,${publishFitScaleFilter(720, 1280)},${publishFitPadFilter(720, 1280)}', '30', '5000000'),
          ]);
      expect(result.parts.map((part) => part.metadata.fps), [30, 30]);
      expect(result.parts.map((part) => part.file.uri.pathSegments.last),
          ['part_0000.mp4', 'part_0001.mp4']);
      expect(
          temporary
              .listSync()
              .map((entry) => entry.uri.pathSegments.last)
              .toSet(),
          {'part_0000.mp4', 'part_0001.mp4'},
          reason: 'failed attempts and progress files are removed');
      await result.cleanupTemporaryFiles();
    });

    test('a timed-out part is cancelled and retried without losing others',
        () async {
      final hung = Completer<bool>();
      var cancellations = 0;
      var runs = 0;
      final result = await processor(
          source: media(fps: 60),
          output: (duration) => media(duration: duration, output: true),
          timeout: const Duration(milliseconds: 60),
          run: (args) async {
            commands.add(args);
            durations[args.last] = double.parse(args[args.indexOf('-t') + 1]);
            runs += 1;
            if (runs == 1) {
              return ClipSegmentTask(
                  result: hung.future,
                  cancel: () async {
                    cancellations += 1;
                    hung.complete(false);
                  });
            }
            File(args.last).writeAsBytesSync([4, 3, 2, 1]);
            return ClipSegmentTask(
                result: Future.value(true), cancel: () async {});
          }).call(request());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(cancellations, 1);
      expect(commands.map((command) => command[command.indexOf('-r') + 1]),
          ['60', '30', '30']);
      expect(commands[1].last, isNot(commands.first.last));
      expect(result.parts, hasLength(2));
      expect(result.parts.every((part) => part.file.existsSync()), isTrue,
          reason: 'the late cancelled session removes only its own file');
      await result.cleanupTemporaryFiles();
    });

    test('a part whose progress stops is stopped and retried, not cancelled',
        () async {
      final cancelled = <int>[];
      final updates = <ClipSegmentProgress>[];
      var runs = 0;
      final result = await processor(
          source: media(fps: 60),
          output: (duration) => media(duration: duration, output: true),
          timeout: const Duration(seconds: 5),
          stallTimeout: const Duration(milliseconds: 150),
          run: (args) async {
            commands.add(args);
            durations[args.last] = double.parse(args[args.indexOf('-t') + 1]);
            final run = runs++;
            final progress = File(args[args.indexOf('-progress') + 1]);
            if (run == 0) {
              // Reaches 2 s of the 5 s part, then never moves again.
              progress.writeAsStringSync(
                  'out_time_us=2000000\nprogress=continue\n');
              final hung = Completer<bool>();
              return ClipSegmentTask(
                  result: hung.future,
                  cancel: () async {
                    cancelled.add(run);
                    if (!hung.isCompleted) hung.complete(false);
                  });
            }
            progress
                .writeAsStringSync('out_time_us=1000000\nprogress=continue\n');
            File(args.last).writeAsBytesSync([4, 3, 2, 1]);
            // Finish once the progress poll has read this attempt's 1 s. A
            // fixed 10 ms often ended before the asynchronous read did on
            // Windows, whose timers are coarser. The 100 ms cap stays under
            // the 150 ms stall timeout.
            final seenBefore = updates.length;
            Future<bool> finishOnceRead() async {
              final waited = Stopwatch()..start();
              while (!updates
                      .skip(seenBefore)
                      .any((update) => update.partFraction > 0) &&
                  waited.elapsed < const Duration(milliseconds: 100)) {
                await Future<void>.delayed(const Duration(milliseconds: 2));
              }
              return true;
            }

            return ClipSegmentTask(
                result: finishOnceRead(), cancel: () async {});
          }).call(request(onPartProgress: updates.add));
      expect(cancelled, [0]);
      expect(commands.map((command) => command[command.indexOf('-r') + 1]),
          ['60', '30', '30']);
      expect(result.parts, hasLength(2));
      for (var i = 1; i < updates.length; i++) {
        expect(updates[i].overallFraction,
            greaterThanOrEqualTo(updates[i - 1].overallFraction));
      }
      final firstPart =
          updates.where((update) => update.completedParts == 0).toList();
      expect(firstPart.map((update) => update.partFraction).reduce(math.max),
          .4);
      // The retry starts over from 0 instead of holding the stalled 40%.
      final retry = firstPart.indexWhere((update) => update.partAttempt == 2);
      expect(retry, greaterThan(0));
      expect(firstPart[retry].partFraction, 0);
      expect(firstPart.skip(retry).map((update) => update.partFraction),
          contains(closeTo(.2, 1e-9)));
      await result.cleanupTemporaryFiles();
    });

    test('a retried part starts its percent over and reports the attempt',
        () async {
      final updates = <ClipSegmentProgress>[];
      var runs = 0;
      // The phone delivered 30 FPS: the 60 FPS attempt reaches 99%, then
      // fails its output check and is made again at 30.
      final result = await processor(
          source: media(fps: 60, sizeBytes: 25000000),
          output: (duration) =>
              media(duration: duration, output: true, realFps: 30),
          run: (args) async {
            commands.add(args);
            durations[args.last] = double.parse(args[args.indexOf('-t') + 1]);
            final run = runs++;
            File(args[args.indexOf('-progress') + 1]).writeAsStringSync(
                'out_time_us=${run == 0 ? 4990000 : 2000000}\n'
                'progress=continue\n');
            File(args.last).writeAsBytesSync([4, 3, 2, 1]);
            return ClipSegmentTask(
                result: Future.delayed(
                    const Duration(milliseconds: 30), () => true),
                cancel: () async {});
          }).call(request(onPartProgress: updates.add));
      expect(commands.map((command) => command[command.indexOf('-r') + 1]),
          ['60', '30', '30']);
      final firstPart =
          updates.where((update) => update.completedParts == 0).toList();
      final reached = firstPart.indexWhere(
          (update) => update.partAttempt == 1 && update.partFraction == .99);
      expect(reached, greaterThanOrEqualTo(0));
      final retry = firstPart.indexWhere((update) => update.partAttempt == 2);
      expect(retry, greaterThan(reached));
      expect(firstPart[retry].partFraction, 0);
      expect(
          firstPart
              .skip(retry)
              .every((update) => update.partAttempt == 2 &&
                  update.partFraction <= .4 + 1e-9),
          isTrue);
      expect(firstPart.last.partFraction, closeTo(.4, 1e-9));
      // The next part is a first attempt again.
      expect(
          updates
              .where((update) => update.completedParts >= 1)
              .every((update) => update.partAttempt == 1),
          isTrue);
      // The overall bar never goes back, not even during the retry.
      for (var i = 1; i < updates.length; i++) {
        expect(updates[i].overallFraction,
            greaterThanOrEqualTo(updates[i - 1].overallFraction));
      }
      expect(updates.last.overallFraction, 1);
      expect(result.parts, hasLength(2));
      await result.cleanupTemporaryFiles();
    });

    test('a 50 FPS part steps down to 25, not 30', () async {
      final result = await processor(
              source: media(fps: 50),
              output: (duration) =>
                  media(duration: duration, output: true, fps: 25, realFps: 25))
          .call(request());
      expect(commands.map((command) => command[command.indexOf('-r') + 1]),
          ['50', '25', '25']);
      expect(result.parts.map((part) => part.metadata.fps), [25, 25]);
      await result.cleanupTemporaryFiles();
    });

    test('an output probe that times out moves to the next step', () async {
      var outputs = 0;
      var probeCancels = 0;
      final result = await processor(
          source: media(fps: 60),
          timeout: const Duration(milliseconds: 60),
          probe: (path) async {
            if (path == input.path) {
              return ClipSegmentTask(
                  result: Future.value(media(fps: 60)), cancel: () async {});
            }
            if (outputs++ == 0) {
              final hung = Completer<ClipSegmentProbeResult?>();
              return ClipSegmentTask(
                  result: hung.future,
                  cancel: () async {
                    probeCancels += 1;
                    hung.complete(null);
                  });
            }
            return ClipSegmentTask(
                result: Future.value(
                    media(duration: durations[path]!, output: true)),
                cancel: () async {});
          }).call(request());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(probeCancels, 1);
      expect(commands.map((command) => command[command.indexOf('-r') + 1]),
          ['60', '30', '30']);
      expect(result.parts, hasLength(2));
      expect(result.parts.every((part) => part.file.existsSync()), isTrue,
          reason: 'the late probe removes only its own attempt');
      await result.cleanupTemporaryFiles();
    });

    test('a part over Instagram\'s 25 Mbps is made once more at 75%', () async {
      var outputs = 0;
      final result = await processor(
          source: media(sizeBytes: 25000000),
          output: (duration) {
            final media = ClipSegmentProbeResult(
              metadata: PublishMediaMetadata(
                durationSeconds: duration,
                width: 720,
                height: 1280,
                sizeBytes: 4,
                hasAudio: true,
                videoCodec: 'h264',
                audioCodec: 'aac',
                fps: 30,
                container: 'mov,mp4,m4a,3gp,3g2,mj2',
                videoBitRate: outputs++ == 0 ? 26000000 : 4000000,
              ),
              decodedPrefixFrameCount: 60,
            );
            return media;
          }).call(request());
      expect(commands.map((command) => command[command.indexOf('-b:v') + 1]),
          ['5000000', '3750000', '3750000'],
          reason: 'later parts keep the lower bitrate');
      expect(result.parts, hasLength(2));
      await result.cleanupTemporaryFiles();
      commands.clear();
      await expectLater(
          processor(
              source: media(sizeBytes: 25000000),
              output: (duration) => ClipSegmentProbeResult(
                    metadata: PublishMediaMetadata(
                      durationSeconds: duration,
                      width: 720,
                      height: 1280,
                      sizeBytes: 4,
                      hasAudio: true,
                      videoCodec: 'h264',
                      audioCodec: 'aac',
                      fps: 30,
                      container: 'mov,mp4,m4a,3gp,3g2,mj2',
                      videoBitRate: 26000000,
                    ),
                    decodedPrefixFrameCount: 60,
                  )).call(request()),
          throwsA(isA<ClipSegmentException>()));
      expect(commands, hasLength(2));
      expect(temporary.existsSync(), isFalse);
    });

    test('a cancel during a part stops without stepping down', () async {
      var cancelled = false;
      await expectLater(
          processor(
              source: media(fps: 60),
              run: (args) async {
                commands.add(args);
                final done = Completer<bool>();
                scheduleMicrotask(() => cancelled = true);
                return ClipSegmentTask(
                    result: done.future,
                    cancel: () async => done.complete(false));
              }).call(request(isCancelled: () => cancelled)),
          throwsA(isA<ClipSegmentException>()
              .having((error) => error.isCancelled, 'cancelled', isTrue)));
      expect(commands, hasLength(1));
      expect(temporary.existsSync(), isFalse);
    });

    for (final (sourceFps, partFps) in <(double, int)>[
      (60, 60),
      (60000 / 1001, 60),
      (120, 60),
      (50, 50),
      (30000 / 1001, 30),
      (25, 25),
      (24, 24),
      (15, 30),
    ]) {
      test('a $sourceFps FPS source is cut at a constant $partFps', () async {
        final result = await processor(
            source: media(fps: sourceFps),
            output: (duration) => media(
                duration: duration,
                output: true,
                fps: partFps.toDouble(),
                realFps: partFps.toDouble())).call(request());
        for (final command in commands) {
          expect(command, contains('fps=$partFps,${publishFitScaleFilter(720, 1280)},${publishFitPadFilter(720, 1280)}'));
          expect(command,
              containsAllInOrder(['-r', '$partFps', '-fps_mode', 'cfr']));
        }
        expect(result.parts, hasLength(2));
        await result.cleanupTemporaryFiles();
      });
    }

    for (final (label, output)
        in <(String, ClipSegmentProbeResult Function(double))>[
      (
        'a variable-rate part',
        (duration) =>
            media(duration: duration, output: true, fps: 60, realFps: 120)
      ),
      (
        'a part with 30 frames per second decoded',
        (duration) =>
            media(duration: duration, output: true, fps: 60, frames: 60)
      ),
    ]) {
      test('rejects $label', () async {
        await expectLater(
            processor(source: media(fps: 60), output: output).call(request()),
            throwsA(isA<ClipSegmentException>()));
        expect(temporary.existsSync(), isFalse);
        expect(input.readAsBytesSync(), [1, 2, 3]);
      });
    }
  });

  group('part output size', () {
    test('keeps 1080p-class and smaller sources at their own even size', () {
      expect(clipSegmentOutputSize(1080, 1920), (width: 1080, height: 1920));
      expect(clipSegmentOutputSize(721, 1281), (width: 720, height: 1280));
      // Tall screen recordings keep their full 1080 width.
      expect(clipSegmentOutputSize(1080, 2400), (width: 1080, height: 2400));
    });

    test('scales larger sources so the short side is 1080', () {
      expect(clipSegmentOutputSize(2160, 3840), (width: 1080, height: 1920));
      expect(clipSegmentOutputSize(1440, 2560), (width: 1080, height: 1920));
      expect(clipSegmentOutputSize(3840, 2160), (width: 1920, height: 1080));
      expect(clipSegmentOutputSize(3024, 4032), (width: 1080, height: 1440));
      expect(clipSegmentOutputSize(2160, 2160), (width: 1080, height: 1080));
      expect(clipSegmentOutputSize(2161, 3841), (width: 1080, height: 1920));
    });

    test('a 4K source is cut and verified at 1080x1920', () async {
      final result = await processor(
          source: media(width: 2160, height: 3840),
          output: (duration) => media(
              duration: duration,
              output: true,
              width: 1080,
              height: 1920)).call(request());
      for (final command in commands) {
        expect(command, contains('fps=30,${publishFitScaleFilter(1080, 1920)},${publishFitPadFilter(1080, 1920)}'));
      }
      expect(result.parts.first.metadata.width, 1080);
      expect(result.parts.first.metadata.height, 1920);
      await result.cleanupTemporaryFiles();
    });

    test('a 4K part that was not scaled down is rejected', () async {
      await expectLater(
          processor(
              source: media(width: 2160, height: 3840),
              output: (duration) => media(
                  duration: duration,
                  output: true,
                  width: 2160,
                  height: 3840)).call(request()),
          throwsA(isA<ClipSegmentException>()));
      expect(temporary.existsSync(), isFalse);
    });
  });

  test('reports part and overall progress from the FFmpeg progress file',
      () async {
    final updates = <ClipSegmentProgress>[];
    Completer<bool>? activeRender;
    final result = await processor(run: (args) async {
      commands.add(args);
      durations[args.last] = double.parse(args[args.indexOf('-t') + 1]);
      // FFmpeg rewrites this file about twice a second while it encodes.
      File(args[args.indexOf('-progress') + 1]).writeAsStringSync(
          'frame=75\nout_time_us=2500000\nprogress=continue\n');
      File(args.last).writeAsBytesSync([4, 3, 2, 1]);
      activeRender = Completer<bool>();
      return ClipSegmentTask(
          result: activeRender!.future,
          cancel: () async {
            if (!activeRender!.isCompleted) activeRender!.complete(false);
          });
    }).call(request(onPartProgress: (update) {
      updates.add(update);
      // Finish only after the poll observed this part's progress. This also
      // verifies the progress file is read while encoding remains active.
      if (update.partFraction > 0 && !activeRender!.isCompleted) {
        activeRender!.complete(true);
      }
    }));

    for (final command in commands) {
      expect(command.indexOf('-progress'), lessThan(command.indexOf('-i')));
      expect(command[command.indexOf('-progress') + 1],
          startsWith(temporary.path));
    }
    expect(updates.first.completedParts, 0);
    expect(updates.first.totalParts, 2);
    expect(updates.first.overallFraction, 0);
    bool reported(int completed, double part, double overall) =>
        updates.any((u) =>
            u.completedParts == completed &&
            (u.partFraction - part).abs() < 1e-9 &&
            (u.overallFraction - overall).abs() < 1e-9);
    // Half of the first five-second part is a quarter of the ten seconds.
    expect(reported(0, .5, .25), isTrue);
    expect(reported(1, .5, .75), isTrue);
    expect(updates.last.completedParts, 2);
    expect(updates.last.overallFraction, 1);
    for (var i = 1; i < updates.length; i++) {
      expect(updates[i].overallFraction,
          greaterThanOrEqualTo(updates[i - 1].overallFraction));
    }
    expect(result.parts, hasLength(2));
    await result.cleanupTemporaryFiles();
    expect(temporary.existsSync(), isFalse);
  });

  test('without progress output only whole parts are reported', () async {
    final updates = <ClipSegmentProgress>[];
    final result = await processor().call(request(onPartProgress: updates.add));
    expect(updates.map((u) => (u.completedParts, u.overallFraction)),
        containsAllInOrder([(0, 0.0), (1, .5), (2, 1.0)]));
    expect(updates.every((u) => u.partFraction == 0), isTrue);
    await result.cleanupTemporaryFiles();
  });

  test('a failed progress listener cannot cancel or fail verified parts',
      () async {
    var callbacks = 0;
    final result = await processor().call(request(onPartProgress: (_) {
      callbacks++;
      throw StateError('display disposed');
    }));
    expect(result.parts, hasLength(2));
    expect(callbacks, greaterThanOrEqualTo(2));
    await result.cleanupTemporaryFiles();
  });

  test(
      'microsecond boundaries exactly at the limit do not fail from floating subtraction',
      () async {
    // Both values come from exact planner ticks. Binary double subtraction
    // yields 90.00000000000003 for this valid ninety-second interval.
    final result = await processor(source: media(duration: 260.666667))
        .call(request(ranges: const [
      ClipSegmentRange(
          index: 2,
          startSeconds: 170.666667,
          endSeconds: 260.666667,
          minimumDurationSeconds: 3,
          maximumDurationSeconds: 90),
    ]));
    expect(commands.single, containsAllInOrder(['-t', '90.000000']));
    expect(result.parts.single.metadata.durationSeconds, 90);
    await result.cleanupTemporaryFiles();
  });

  test('uses generated paths and keeps unsafe source names out of output paths',
      () async {
    final result =
        await processor().call(request(name: '../../seller; clip.mp4'));
    for (final part in result.parts) {
      expect(part.file.parent.path, temporary.path);
      expect(part.file.path, isNot(contains('seller')));
      expect(part.fileName, isNot(contains('/')));
      expect(part.fileName, isNot(contains('\\')));
    }
    expect(input.readAsBytesSync(), [1, 2, 3]);
    await result.cleanupTemporaryFiles();
  });

  test('iOS uses its platform encoder without reviving the retired editor',
      () async {
    final result =
        await processor(isAndroid: false, isIOS: true).call(request());
    expect(commands.first, contains('h264_videotoolbox'));
    expect(commands.first, isNot(contains('libx264')));
    expect(commands.first, isNot(contains('-global_header')));
    await result.cleanupTemporaryFiles();
  });

  test('silent sources remain silent and never fabricate audio', () async {
    final result = await processor(
            source: media(hasAudio: false),
            output: (duration) =>
                media(duration: duration, output: true, hasAudio: false))
        .call(request());
    expect(result.parts.first.metadata.hasAudio, isFalse);
    await result.cleanupTemporaryFiles();
  });

  for (final ranges in <List<ClipSegmentRange>>[
    [],
    [
      const ClipSegmentRange(
          index: 0,
          startSeconds: -1,
          endSeconds: 5,
          minimumDurationSeconds: 3,
          maximumDurationSeconds: 6)
    ],
    [
      const ClipSegmentRange(
          index: 0,
          startSeconds: 5,
          endSeconds: 5,
          minimumDurationSeconds: 0,
          maximumDurationSeconds: 6)
    ],
    [
      const ClipSegmentRange(
          index: 0,
          startSeconds: 0,
          endSeconds: double.nan,
          minimumDurationSeconds: 0,
          maximumDurationSeconds: 6)
    ],
    [
      const ClipSegmentRange(
          index: 0,
          startSeconds: 0,
          endSeconds: 5,
          minimumDurationSeconds: 3,
          maximumDurationSeconds: 4)
    ],
    [
      const ClipSegmentRange(
          index: 0,
          startSeconds: 0,
          endSeconds: 2,
          minimumDurationSeconds: 3,
          maximumDurationSeconds: 6)
    ],
    [
      const ClipSegmentRange(
          index: 0,
          startSeconds: 8,
          endSeconds: 11,
          minimumDurationSeconds: 3,
          maximumDurationSeconds: 6)
    ],
    [
      const ClipSegmentRange(
          index: 0,
          startSeconds: 0,
          endSeconds: 5,
          minimumDurationSeconds: 3,
          maximumDurationSeconds: 6),
      const ClipSegmentRange(
          index: 0,
          startSeconds: 5,
          endSeconds: 10,
          minimumDurationSeconds: 3,
          maximumDurationSeconds: 6),
    ],
  ]) {
    test('invalid ranges fail before rendering $ranges', () async {
      await expectLater(processor().call(request(ranges: ranges)),
          throwsA(isA<ClipSegmentException>()));
      expect(commands, isEmpty);
      expect(temporary.existsSync(), isFalse);
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });
  }

  test('a range ending past the source end fails', () async {
    await expectLater(
        processor(source: media(duration: 9.5)).call(ClipSegmentRequest(
          inputFile: input,
          fileName: 'original.mp4',
          ranges: const [
            ClipSegmentRange(
                index: 0,
                startSeconds: 5,
                endSeconds: 10,
                minimumDurationSeconds: 3,
                maximumDurationSeconds: 5),
          ],
        )),
        throwsA(isA<ClipSegmentException>()));
    expect(commands, isEmpty);
  });

  test('caps work before allocating any output directory', () async {
    final ranges = List.generate(
        65,
        (index) => ClipSegmentRange(
            index: index,
            startSeconds: 0,
            endSeconds: 5,
            minimumDurationSeconds: 3,
            maximumDurationSeconds: 5));
    await expectLater(processor().call(request(ranges: ranges)),
        throwsA(isA<ClipSegmentException>()));
    expect(commands, isEmpty);
    expect(temporary.existsSync(), isFalse);
  });

  for (final invalid in [
    'too long',
    'too short',
    'audio missing',
    'wrong codec',
    'no decoded frames',
    'wrong dimensions'
  ]) {
    test('rejects $invalid output and discards the complete batch', () async {
      await expectLater(
          processor(
              output: (duration) => media(
                    duration: invalid == 'too long'
                        ? duration + .01
                        : invalid == 'too short'
                            ? duration - 1
                            : duration,
                    output: true,
                    hasAudio: invalid != 'audio missing',
                    videoCodec: invalid == 'wrong codec' ? 'mpeg4' : 'h264',
                    frames: invalid == 'no decoded frames' ? 0 : null,
                    width: invalid == 'wrong dimensions' ? 800 : 720,
                  )).call(request()),
          throwsA(isA<ClipSegmentException>()));
      expect(temporary.existsSync(), isFalse);
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });
  }

  test('a second-part failure discards the earlier successful part', () async {
    var calls = 0;
    await expectLater(
        processor(run: (args) async {
          File(args.last).writeAsBytesSync([4, 3, 2, 1]);
          durations[args.last] = 5;
          return ClipSegmentTask(
              result: Future.value(++calls == 1), cancel: () async {});
        }).call(request()),
        throwsA(isA<ClipSegmentException>()));
    expect(calls, 2);
    expect(temporary.existsSync(), isFalse);
    expect(input.readAsBytesSync(), [1, 2, 3]);
  });

  test('a render that fails on a full phone stops there and says so',
      () async {
    debugStorageFullProbe = (_) async => true;
    addTearDown(() => debugStorageFullProbe = null);
    var calls = 0;
    await expectLater(
        processor(
            source: media(colorTransfer: 'smpte2084'),
            run: (args) async {
              calls += 1;
              return ClipSegmentTask(
                  result: Future.value(false), cancel: () async {});
            }).call(request()),
        throwsA(isA<ClipSegmentException>()
            .having((error) => error.isStorageFull, 'storage full', isTrue)
            .having((error) => error.message, 'message',
                deviceStorageFullMessage)));
    // Not the retry without tone-mapping, which would fill the phone again.
    expect(calls, 1);
    expect(temporary.existsSync(), isFalse);
    expect(input.readAsBytesSync(), [1, 2, 3]);
  });

  test('refuses a directory containing the source without deleting anything',
      () async {
    await expectLater(
        processor(createTemporaryDirectory: (_) async => fixture)
            .call(request()),
        throwsA(isA<ClipSegmentException>()));
    expect(input.readAsBytesSync(), [1, 2, 3]);
    expect(commands, isEmpty);
  });

  test(
      'refuses nonempty temporary directories without deleting unrelated files',
      () async {
    final other = File('${temporary.path}/keep.txt');
    temporary.createSync();
    other.writeAsStringSync('keep');
    await expectLater(
        processor(createTemporaryDirectory: (_) async => temporary)
            .call(request()),
        throwsA(isA<ClipSegmentException>()));
    expect(other.readAsStringSync(), 'keep');
    expect(commands, isEmpty);
  });

  test('source changes while rendering invalidate the batch', () async {
    await expectLater(
        processor(run: (args) async {
          input.writeAsBytesSync([1, 2, 3, 4]);
          File(args.last).writeAsBytesSync([4, 3, 2, 1]);
          durations[args.last] = 5;
          return ClipSegmentTask(
              result: Future.value(true), cancel: () async {});
        }).call(request()),
        throwsA(isA<ClipSegmentException>()));
    expect(temporary.existsSync(), isFalse);
    expect(input.readAsBytesSync(), [1, 2, 3, 4]);
  });

  test('cancelled requests allocate no files and report cancellation',
      () async {
    await expectLater(
        processor().call(request(isCancelled: () => true)),
        throwsA(isA<ClipSegmentException>()
            .having((error) => error.isCancelled, 'cancelled', isTrue)));
    expect(commands, isEmpty);
    expect(temporary.existsSync(), isFalse);
  });

  test('render timeout cancels only its task and deletes unverified output',
      () async {
    final done = Completer<bool>();
    var cancellations = 0;
    await expectLater(
        processor(
            timeout: const Duration(milliseconds: 15),
            run: (_) async => ClipSegmentTask(
                result: done.future,
                cancel: () async {
                  cancellations++;
                  done.complete(false);
                })).call(request()),
        throwsA(isA<ClipSegmentException>()));
    expect(cancellations, 1);
    expect(temporary.existsSync(), isFalse);
    expect(input.readAsBytesSync(), [1, 2, 3]);
  });

  test('late native startup after timeout is cancelled with its own handle',
      () async {
    final started = Completer<ClipSegmentTask<bool>>();
    var cancellations = 0;
    await expectLater(
        processor(
            timeout: const Duration(milliseconds: 15),
            run: (_) => started.future).call(request()),
        throwsA(isA<ClipSegmentException>()));
    started.complete(ClipSegmentTask(
        result: Future.value(false),
        cancel: () async {
          cancellations++;
        }));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(cancellations, 1);
    expect(temporary.existsSync(), isFalse);
  });

  test('owner change cancels an active render and cannot return ready parts',
      () async {
    var cancelled = false;
    var cancellations = 0;
    final done = Completer<bool>();
    await expectLater(
        processor(run: (_) async {
          scheduleMicrotask(() => cancelled = true);
          return ClipSegmentTask(
              result: done.future,
              cancel: () async {
                cancellations++;
                done.complete(false);
              });
        }).call(request(isCancelled: () => cancelled)),
        throwsA(isA<ClipSegmentException>()
            .having((error) => error.isCancelled, 'cancelled', isTrue)));
    expect(cancellations, 1);
    expect(temporary.existsSync(), isFalse);
  });

  test('unsupported devices fail before probing or creating output', () async {
    await expectLater(processor(isAndroid: false).call(request()),
        throwsA(isA<ClipSegmentException>()));
    expect(commands, isEmpty);
    expect(temporary.existsSync(), isFalse);
  });

  group('native session adapters', () {
    const channel = MethodChannel('flutter.arthenica.com/ffmpeg_kit');
    const events = MethodChannel('flutter.arthenica.com/ffmpeg_kit_event');
    late _NativeSessions native;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    setUp(() {
      native = _NativeSessions(input.path);
      messenger.setMockMethodCallHandler(channel, native.handle);
      // Completion events may belong to another Flutter engine. These tests
      // deliberately only return each native MethodChannel execution result.
      messenger.setMockMethodCallHandler(events, (_) async => null);
    });
    tearDown(() {
      native.releasePending();
      messenger.setMockMethodCallHandler(channel, null);
      messenger.setMockMethodCallHandler(events, null);
    });

    FfmpegClipSegmenter nativeProcessor(
            {Duration timeout = const Duration(seconds: 2)}) =>
        FfmpegClipSegmenter(
          isAndroid: true,
          isIOS: false,
          createTemporaryDirectory: (_) => temporary.create(),
          // Native mock initialization can take longer under the full suite.
          // Timeout cases below still request their own short deadline.
          renderTimeout: timeout,
          probeTimeout: timeout,
          cancelTimeout: const Duration(milliseconds: 20),
          cancellationPollInterval: const Duration(milliseconds: 2),
        );

    test(
        'finishes source, render and decoded output probes without global events',
        () async {
      final result = await nativeProcessor().call(request());
      expect(result.parts, hasLength(2));
      expect(native.executions, [
        'ffprobeSessionExecute',
        'ffmpegSessionExecute',
        'ffprobeSessionExecute',
        'ffmpegSessionExecute',
        'ffprobeSessionExecute',
      ]);
      final probes =
          native.sessions.values.where((session) => session.isProbe).toList();
      expect(probes.first.arguments, isNot(contains('-count_frames')));
      expect(probes[1].arguments,
          containsAllInOrder(['-count_frames', '-read_intervals', '0%+2']));
      expect(probes[2].arguments, contains('-count_frames'));
      expect(native.cancelled, isEmpty);
      expect(native.globalCancels, 0);
      expect(result.parts.first.metadata.container, contains('mp4'));
      await result.cleanupTemporaryFiles();
    });

    test('pending render cancels only its session and deletes batch files',
        () async {
      native.pendingRender = true;
      await expectLater(
          nativeProcessor(timeout: const Duration(milliseconds: 100))
              .call(request()),
          throwsA(isA<ClipSegmentException>()));
      expect(native.cancelled, [native.sessions.values.last.id]);
      expect(native.globalCancels, 0);
      expect(temporary.existsSync(), isFalse);
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });

    test(
        'pending output probe cancels only its session and deletes batch files',
        () async {
      native.pendingOutputProbe = true;
      await expectLater(
          nativeProcessor(timeout: const Duration(milliseconds: 100))
              .call(request()),
          throwsA(isA<ClipSegmentException>()));
      expect(native.cancelled, [native.sessions.values.last.id]);
      expect(native.sessions.values.last.arguments, contains('-count_frames'));
      expect(native.globalCancels, 0);
      expect(temporary.existsSync(), isFalse);
    });

    test('missing native session ID never triggers global cancellation',
        () async {
      native.missingSessionId = true;
      await expectLater(nativeProcessor().call(request()),
          throwsA(isA<ClipSegmentException>()));
      expect(native.executions, isEmpty);
      expect(native.cancelled, isEmpty);
      expect(native.globalCancels, 0);
      expect(temporary.existsSync(), isFalse);
    });

    test('failed native render cannot become a saved receipt', () async {
      native.renderReturnCode = 1;
      await expectLater(nativeProcessor().call(request()),
          throwsA(isA<ClipSegmentException>()));
      expect(
          native.executions, ['ffprobeSessionExecute', 'ffmpegSessionExecute']);
      expect(temporary.existsSync(), isFalse);
      expect(native.globalCancels, 0);
    });
  });
}

class _NativeSession {
  _NativeSession(this.id, this.isProbe, this.arguments, this.returnCode);
  final int id;
  final bool isProbe;
  final List<String> arguments;
  int? returnCode;
  final completion = Completer<void>();
  bool completed = false;
}

class _NativeSessions {
  _NativeSessions(this.inputPath);
  final String inputPath;
  final sessions = <int, _NativeSession>{};
  final executions = <String>[];
  final cancelled = <int>[];
  final durations = <String, double>{};
  var globalCancels = 0;
  var pendingRender = false;
  var pendingOutputProbe = false;
  var missingSessionId = false;
  int? renderReturnCode = 0;
  var nextId = 501;

  Future<Object?> handle(MethodCall call) async {
    final args = (call.arguments as Map?) ?? const {};
    switch (call.method) {
      case 'getLogLevel':
        return 32;
      case 'getPlatform':
        return 'android';
      case 'getArch':
        return 'x86_64';
      case 'getPackageName':
        return 'video';
      case 'isLTSBuild':
        return false;
      case 'setLogLevel':
      case 'enableRedirection':
        return null;
      case 'ffprobeSession':
      case 'ffmpegSession':
        final isProbe = call.method == 'ffprobeSession';
        final session = _NativeSession(
            nextId++,
            isProbe,
            List<String>.from(args['arguments'] as List),
            isProbe ? 0 : renderReturnCode);
        sessions[session.id] = session;
        return {
          'sessionId': missingSessionId ? null : session.id,
          'command': session.arguments.join(' ')
        };
      case 'ffprobeSessionExecute':
      case 'ffmpegSessionExecute':
        executions.add(call.method);
        final session = sessions[args['sessionId']]!;
        final pending = session.isProbe
            ? pendingOutputProbe && session.arguments.contains('-count_frames')
            : pendingRender;
        if (!pending) finish(session);
        await session.completion.future;
        return null;
      case 'abstractSessionGetReturnCode':
        final session = sessions[args['sessionId']]!;
        return session.completed ? session.returnCode : null;
      case 'abstractSessionGetAllLogsAsString':
        final session = sessions[args['sessionId']]!;
        final duration = session.arguments.last == inputPath
            ? 10.0
            : durations[session.arguments.last]!;
        return jsonEncode({
          'format': {
            'duration': '$duration',
            'format_name': 'mov,mp4,m4a,3gp,3g2,mj2'
          },
          'streams': [
            {
              'codec_type': 'video',
              'codec_name': 'h264',
              'width': 720,
              'height': 1280,
              'duration': '$duration',
              'avg_frame_rate': '30/1',
              if (session.arguments.contains('-count_frames'))
                'nb_read_frames': '60'
            },
            {'codec_type': 'audio', 'codec_name': 'aac'},
          ],
        });
      case 'cancelSession':
        final session = sessions[args['sessionId']]!;
        cancelled.add(session.id);
        session.returnCode = 255;
        finish(session);
        return null;
      case 'cancel':
        globalCancels++;
        return null;
      default:
        throw StateError('Unexpected native call: ${call.method}');
    }
  }

  void finish(_NativeSession session) {
    if (session.completed) return;
    session.completed = true;
    if (!session.isProbe && session.returnCode == 0) {
      durations[session.arguments.last] =
          double.parse(session.arguments[session.arguments.indexOf('-t') + 1]);
      File(session.arguments.last).writeAsBytesSync([1, 2, 3, 4]);
    }
    session.completion.complete();
  }

  void releasePending() {
    for (final session in sessions.values) {
      if (!session.completed) {
        session.returnCode = 255;
        finish(session);
      }
    }
  }
}
