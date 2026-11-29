import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/features/uploader/publish_submission_localizations.dart';
import 'package:postdee_mobile/features/uploader/publish_video_plan.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';
import 'package:postdee_mobile/features/uploader/watermark_video_processor.dart';

class _FailingAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) => Future.error(StateError('asset failed'));
}

class _WatermarkAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData(1);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final language in ['th', 'en']) {
    testWidgets('failed native watermark session has safe $language copy',
        (tester) async {
      const channel = MethodChannel('flutter.arthenica.com/ffmpeg_kit');
      const events = MethodChannel('flutter.arthenica.com/ffmpeg_kit_event');
      var logReads = 0;
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(events, (_) async => null);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
          (call) async {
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
          case 'ffmpegSessionExecute':
            return null;
          case 'ffmpegSession':
            return {
              'sessionId': language == 'th' ? 901 : 902,
              'command': 'private command'
            };
          case 'abstractSessionGetReturnCode':
            return 1;
          case 'abstractSessionGetAllLogsAsString':
            logReads++;
            return 'ffmpeg /private/customer/video.mp4 encoder failed';
          default:
            throw StateError('Unexpected native call: ${call.method}');
        }
      });
      addTearDown(() {
        tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
        tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(events, null);
      });
      final root =
          Directory.systemTemp.createTempSync('postdee-watermark-language-');
      addTearDown(() {
        if (root.existsSync()) root.deleteSync(recursive: true);
      });
      final input = File('${root.path}${Platform.pathSeparator}input.mp4')
        ..writeAsBytesSync([1]);
      final output =
          Directory('${root.path}${Platform.pathSeparator}owned-output');
      final processor = FfmpegWatermarkVideoProcessor(
          assetBundle: _WatermarkAssetBundle(),
          createTemporaryDirectory: (_) => output.create());
      String? message;
      await tester.runAsync(() async {
        try {
          await processor(
              WatermarkVideoRequest(inputFile: input, fileName: 'input.mp4'));
          fail('Native return code 1 must fail');
        } on WatermarkVideoException catch (error) {
          message = error.message;
        }
      });
      expect(message, 'ใส่ลายน้ำวิดีโอไม่สำเร็จ กรุณาลองใหม่');
      expect(logReads, 0);
      expect(output.existsSync(), isFalse);
      expect(input.existsSync(), isTrue);
      await tester.pumpWidget(MaterialApp(
          locale: Locale(language),
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Builder(
              builder: (context) =>
                  Text(localizePublishSubmissionMessage(context, message!)))));
      await tester.pumpAndSettle();
      expect(
          find.text(language == 'th'
              ? 'ใส่ลายน้ำวิดีโอไม่สำเร็จ กรุณาลองใหม่'
              : 'Could not apply the watermark. Try again.'),
          findsOneWidget);
      expect(find.textContaining('ffmpeg'), findsNothing);
      expect(find.textContaining('/private/'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  test('creates a processor without invoking native FFmpeg', () {
    expect(
      FfmpegWatermarkVideoProcessor(),
      isA<FfmpegWatermarkVideoProcessor>(),
    );
  });

  test('managed result removes its full temporary working directory', () async {
    final directory = await Directory.systemTemp.createTemp(
      'postdee-watermark-result-',
    );
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    final output = File(
      '${directory.path}${Platform.pathSeparator}output.mp4',
    );
    await output.writeAsBytes([1, 2, 3], flush: true);
    final result = WatermarkedVideoResult(
      file: output,
      fileName: 'output.mp4',
      sizeBytes: 3,
      workingDirectory: directory,
    );

    await result.cleanupTemporaryFiles();
    await result.cleanupTemporaryFiles();

    expect(await directory.exists(), isFalse);
  });

  test(
    'a watermark result cleans only its owned temporary directory',
    () async {
      final root = Directory.systemTemp.createTempSync(
        'postdee-watermark-result-cleanup-',
      );
      addTearDown(() {
        if (root.existsSync()) root.deleteSync(recursive: true);
      });
      final inputFile = File('${root.path}${Platform.pathSeparator}input.mp4')
        ..writeAsBytesSync([1]);
      final outputDirectory = Directory(
        '${root.path}${Platform.pathSeparator}owned-output',
      )..createSync();
      final outputFile = File(
        '${outputDirectory.path}${Platform.pathSeparator}output.mp4',
      )..writeAsBytesSync([2]);
      final result = WatermarkedVideoResult(
        file: outputFile,
        fileName: 'output.mp4',
        sizeBytes: outputFile.lengthSync(),
        temporaryDirectory: outputDirectory,
      );

      await result.cleanupTemporaryFiles();

      expect(outputDirectory.existsSync(), isFalse);
      expect(inputFile.existsSync(), isTrue);
    },
  );

  test(
    'processor cleans its temporary directory when preparation fails',
    () async {
      final root = Directory.systemTemp.createTempSync(
        'postdee-watermark-processor-error-',
      );
      addTearDown(() {
        if (root.existsSync()) root.deleteSync(recursive: true);
      });
      final inputFile = File('${root.path}${Platform.pathSeparator}input.mp4')
        ..writeAsBytesSync([1]);
      final outputDirectory = Directory(
        '${root.path}${Platform.pathSeparator}owned-output',
      );
      final processor = FfmpegWatermarkVideoProcessor(
        assetBundle: _FailingAssetBundle(),
        createTemporaryDirectory: (_) async {
          await outputDirectory.create();
          return outputDirectory;
        },
      );

      await expectLater(
        processor(
          WatermarkVideoRequest(inputFile: inputFile, fileName: 'input.mp4'),
        ),
        throwsA(isA<StateError>()),
      );

      expect(outputDirectory.existsSync(), isFalse);
      expect(inputFile.existsSync(), isTrue);
    },
  );

  group('hardware H.264 watermark', () {
    late Directory root;
    late File input;
    late Directory output;
    late List<List<String>> commands;
    late List<String> probes;

    setUp(() {
      root = Directory.systemTemp.createTempSync('postdee-watermark-h264-');
      input = File('${root.path}${Platform.pathSeparator}input.mp4')
        ..writeAsBytesSync([1, 2, 3]);
      output = Directory('${root.path}${Platform.pathSeparator}owned-output');
      commands = [];
      probes = [];
    });
    tearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    TikTokVideoMetadata video({
      int width = 1080,
      int height = 1920,
      double fps = 60,
      String codec = 'h264',
      String? audioCodec = 'aac',
      int? frames,
      int? videoBitRate,
      String? colorTransfer,
    }) =>
        TikTokVideoMetadata(
          videoCodec: codec,
          averageFrameRate: fps,
          realFrameRate: fps,
          width: width,
          height: height,
          durationSeconds: 1,
          hasAudio: audioCodec != null,
          audioCodec: audioCodec,
          decodedPrefixFrameCount: frames,
          videoBitRate: videoBitRate,
          colorTransfer: colorTransfer,
        );

    FfmpegWatermarkVideoProcessor processor({
      TikTokVideoMetadata? source,
      TikTokVideoMetadata? rendered,
      bool hardwareSucceeds = true,
      bool Function(List<String> arguments)? succeeds,
      bool isAndroid = true,
      bool isIOS = false,
      TikTokVideoRunner? run,
      Duration renderTimeout = const Duration(minutes: 10),
      Duration stallTimeout = publishRenderStallTimeout,
    }) =>
        FfmpegWatermarkVideoProcessor(
          assetBundle: _WatermarkAssetBundle(),
          createTemporaryDirectory: (_) => output.create(),
          isAndroid: isAndroid,
          isIOS: isIOS,
          renderTimeout: renderTimeout,
          cancelTimeout: const Duration(milliseconds: 20),
          cancellationPollInterval: const Duration(milliseconds: 2),
          progressPollInterval: const Duration(milliseconds: 2),
          stallTimeout: stallTimeout,
          run: run ??
              (arguments) async {
                commands.add(arguments);
                final succeeded = succeeds?.call(arguments) ??
                    (hardwareSucceeds || arguments.contains('mpeg4'));
                if (succeeded) {
                  File(arguments.last).writeAsBytesSync([4, 3, 2, 1]);
                }
                return TikTokVideoTask(
                    result: Future.value(succeeded), cancel: () async {});
              },
          probe: (path) async {
            probes.add(path);
            return TikTokVideoTask(
                result: Future.value(path == input.path
                    ? source
                    : rendered ?? video(frames: 60)),
                cancel: () async {});
          },
        );

    String filterGraph(List<String> command) =>
        command[command.indexOf('-filter_complex') + 1];

    test('keeps the source size and 60 FPS at the publish bitrate', () async {
      final result = await processor(source: video(videoBitRate: 10000000))
          .call(WatermarkVideoRequest(inputFile: input, fileName: 'input.mp4'));
      expect(commands, hasLength(1));
      final command = commands.single;
      expect(
          filterGraph(command),
          '[0:v]fps=60[base];'
          '[1:v]scale=240:-1,format=rgba,colorchannelmixer=aa=0.72[wm];'
          '[base][wm]overlay=W-w-32:H-h-32:format=auto,format=yuv420p[v]');
      expect(
          command,
          containsAllInOrder([
            '-c:v',
            'h264_mediacodec',
            '-flags:v',
            '-global_header',
            '-bsf:v',
            'extract_extradata',
            '-b:v',
            // 10 Mbps plus 25 percent, under the 12 Mbps 1080p60 cap.
            '12000000',
            '-pix_fmt',
            'yuv420p',
            '-r',
            '60',
            '-fps_mode',
            'cfr',
            '-c:a',
            'copy',
          ]));
      expect(command, isNot(contains('mpeg4')));
      expect(probes, [input.path, isNot(input.path)]);
      expect(result.hdrToneMapSkipped, isFalse);
      expect(result.fileName, 'input_watermarked.mp4');
      expect(result.file.existsSync(), isTrue);
      expect(result.sizeBytes, 4);
      expect(
          output.listSync().map((entry) => entry.uri.pathSegments.last).toSet(),
          {'postdee-watermark.png', 'input_watermarked.mp4'});
      await result.cleanupTemporaryFiles();
      expect(output.existsSync(), isFalse);
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });

    test('tone-maps HDR, re-encodes non-AAC audio and evens odd sizes',
        () async {
      final result = await processor(
        source: video(
            width: 1081,
            height: 1921,
            fps: 30,
            codec: 'hevc',
            audioCodec: 'opus',
            colorTransfer: 'smpte2084'),
        rendered: video(fps: 30, frames: 30),
      ).call(WatermarkVideoRequest(inputFile: input, fileName: 'input.mp4'));
      final command = commands.single;
      expect(
          filterGraph(command),
          startsWith(
              '[0:v]fps=30,scale=1080:1920,$publishHdrToneMapFilter[base];'));
      expect(filterGraph(command),
          endsWith('format=yuv420p,$publishSdrColorFilter[v]'));
      expect(command, containsAllInOrder(publishSdrColorArguments));
      expect(command, containsAllInOrder(['-c:a', 'aac', '-b:a', '192k']));
      expect(command, isNot(contains('copy')));
      expect(result.hdrToneMapSkipped, isFalse);
      await result.cleanupTemporaryFiles();
    });

    test('an HDR copy that only renders without tone-mapping is flagged',
        () async {
      final result = await processor(
        source: video(fps: 30, codec: 'hevc', colorTransfer: 'arib-std-b67'),
        rendered: video(fps: 30, frames: 30),
        succeeds: (arguments) =>
            !arguments.contains('mpeg4') &&
            !filterGraph(arguments).contains(publishHdrToneMapFilter),
      ).call(WatermarkVideoRequest(inputFile: input, fileName: 'input.mp4'));
      expect(
          commands.map(filterGraph).map((graph) => graph.split('[base]').first),
          [
            '[0:v]fps=30,$publishHdrToneMapFilter',
            '[0:v]fps=30',
          ]);
      expect(commands.any((command) => command.contains('mpeg4')), isFalse);
      expect(result.hdrToneMapSkipped, isTrue);
      await result.cleanupTemporaryFiles();
    });

    for (final (label, build)
        in <(String, FfmpegWatermarkVideoProcessor Function())>[
      (
        'a failed hardware encode',
        () => processor(source: video(), hardwareSucceeds: false)
      ),
      (
        'an output without decoded frames',
        () => processor(source: video(), rendered: video(frames: 0))
      ),
      ('an unreadable source', () => processor(source: null)),
    ]) {
      test('$label falls back to the earlier MPEG-4 encode', () async {
        final result = await build().call(
            WatermarkVideoRequest(inputFile: input, fileName: 'input.mp4'));
        final legacy = commands.last;
        expect(
            legacy,
            containsAllInOrder([
              '-filter_complex',
              ('[1:v]scale=240:-1,format=rgba,colorchannelmixer=aa=0.72[wm];'
                  '[0:v][wm]overlay=W-w-32:H-h-32:format=auto[v]'),
              '-c:v',
              'mpeg4',
              '-q:v',
              '4',
              '-c:a',
              // AAC is copied; unknown audio becomes AAC, which MP4 holds.
              label == 'an unreadable source' ? 'aac' : 'copy',
            ]));
        expect(commands.where((command) => command.contains('mpeg4')),
            hasLength(1));
        expect(
            output
                .listSync()
                .map((entry) => entry.uri.pathSegments.last)
                .toSet(),
            {'postdee-watermark.png', 'input_watermarked.mp4'},
            reason: 'the H.264 attempt leaves no file behind');
        expect(result.file.path, legacy.last);
        await result.cleanupTemporaryFiles();
        expect(input.readAsBytesSync(), [1, 2, 3]);
      });
    }

    test('a 60 FPS encode that fails steps down to 30 FPS before MPEG-4',
        () async {
      final result = await processor(
        source: video(videoBitRate: 10000000),
        rendered: video(fps: 30, frames: 30),
        succeeds: (arguments) => arguments[arguments.indexOf('-r') + 1] == '30',
      ).call(WatermarkVideoRequest(inputFile: input, fileName: 'input.mp4'));
      expect(commands.map((command) => command[command.indexOf('-r') + 1]),
          ['60', '30']);
      expect(commands.last, containsAllInOrder(['-b:v', '8000000']));
      expect(commands.any((command) => command.contains('mpeg4')), isFalse);
      expect(
          output.listSync().map((entry) => entry.uri.pathSegments.last).toSet(),
          {'postdee-watermark.png', 'input_watermarked.mp4'});
      await result.cleanupTemporaryFiles();
    });

    test('4K HDR is tone-mapped at 1080p class, then steps down in order',
        () async {
      final result = await processor(
        source: video(
            width: 2160,
            height: 3840,
            fps: 60,
            codec: 'hevc',
            colorTransfer: 'arib-std-b67'),
        hardwareSucceeds: false,
      ).call(WatermarkVideoRequest(inputFile: input, fileName: 'input.mp4'));
      expect(
          commands.map(filterGraph).map((graph) => graph.split('[base]').first),
          [
            '[0:v]fps=60,scale=1080:1920,$publishHdrToneMapFilter',
            '[0:v]fps=30,scale=1080:1920,$publishHdrToneMapFilter',
            '[0:v]fps=30,scale=1080:1920',
            ('[1:v]scale=240:-1,format=rgba,colorchannelmixer=aa=0.72[wm];'
                '[0:v][wm]overlay=W-w-32:H-h-32:format=auto,'
                '$publishSdrColorFilter[v]'),
          ]);
      // The MPEG-4 fallback never tone-maps again, but is tagged SDR so later
      // steps do not tone-map it either.
      expect(commands.last, contains('mpeg4'));
      expect(filterGraph(commands.last), isNot(contains('tonemap')));
      for (final command in commands) {
        expect(command, containsAllInOrder(publishSdrColorArguments));
      }
      expect(result.hdrToneMapSkipped, isTrue,
          reason: 'the MPEG-4 last resort is never tone-mapped');
      await result.cleanupTemporaryFiles();
    });

    test('a timed-out hardware encode is cancelled and the next step runs',
        () async {
      final hung = Completer<bool>();
      var cancellations = 0;
      var runs = 0;
      final result = await processor(
        source: video(),
        rendered: video(fps: 30, frames: 30),
        renderTimeout: const Duration(milliseconds: 40),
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
          File(arguments.last).writeAsBytesSync([4, 3, 2, 1]);
          return TikTokVideoTask(
              result: Future.value(true), cancel: () async {});
        },
      ).call(WatermarkVideoRequest(inputFile: input, fileName: 'input.mp4'));
      expect(cancellations, 1);
      expect(commands.map((command) => command[command.indexOf('-r') + 1]),
          ['60', '30']);
      expect(commands.last.last, isNot(commands.first.last));
      expect(result.file.existsSync(), isTrue);
      await result.cleanupTemporaryFiles();
    });

    /// A render that writes [seconds] to its progress file, then succeeds
    /// when [finishes], else hangs until its own session is cancelled.
    TikTokVideoRunner progressRun(
        List<({List<double> seconds, bool finishes})> runs,
        {List<int>? cancellations}) {
      var count = 0;
      return (arguments) async {
        commands.add(arguments);
        final run = count++;
        final plan = runs[run < runs.length ? run : runs.length - 1];
        final progress = File(arguments[arguments.indexOf('-progress') + 1]);
        final done = Completer<bool>();
        // Writes fake progress in the background, like a running render.
        unawaited(() async {
          for (final seconds in plan.seconds) {
            if (done.isCompleted) return;
            progress.writeAsStringSync(
                'out_time_us=${(seconds * 1000000).round()}\n'
                'progress=continue\n',
                mode: FileMode.append);
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
          if (plan.finishes && !done.isCompleted) {
            File(arguments.last).writeAsBytesSync([4, 3, 2, 1]);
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

    for (final mpeg4 in [false, true]) {
      test(
          'a cancel stops the ${mpeg4 ? 'MPEG-4' : 'H.264'} encode '
          'without trying another', () async {
        var owned = true;
        final cancellations = <int>[];
        await expectLater(
            processor(
              source: mpeg4 ? null : video(),
              run: (arguments) async {
                commands.add(arguments);
                final done = Completer<bool>();
                scheduleMicrotask(() => owned = false);
                return TikTokVideoTask(
                    result: done.future,
                    cancel: () async {
                      cancellations.add(commands.length);
                      if (!done.isCompleted) done.complete(false);
                    });
              },
            ).call(WatermarkVideoRequest(
                inputFile: input,
                fileName: 'input.mp4',
                isCancelled: () => !owned)),
            throwsA(isA<WatermarkVideoException>()
                .having((error) => error.isCancelled, 'cancelled', isTrue)));
        expect(commands, hasLength(1));
        expect(commands.single.contains('mpeg4'), mpeg4);
        expect(cancellations, [1], reason: 'only its own session');
        expect(output.existsSync(), isFalse);
        expect(input.readAsBytesSync(), [1, 2, 3]);
      });
    }

    test('an already cancelled request starts nothing', () async {
      await expectLater(
          processor(source: video()).call(WatermarkVideoRequest(
              inputFile: input,
              fileName: 'input.mp4',
              isCancelled: () => true)),
          throwsA(isA<WatermarkVideoException>()
              .having((error) => error.isCancelled, 'cancelled', isTrue)));
      expect(commands, isEmpty);
      expect(output.existsSync(), isFalse);
    });

    test('a stalled H.264 encode is stopped and the next step runs', () async {
      final cancellations = <int>[];
      final result = await processor(
        source: video(),
        rendered: video(fps: 30, frames: 30),
        stallTimeout: const Duration(milliseconds: 200),
        run: progressRun([
          (seconds: [.2], finishes: false),
          (seconds: [.1, .5], finishes: true),
        ], cancellations: cancellations),
      ).call(WatermarkVideoRequest(inputFile: input, fileName: 'input.mp4'));
      expect(cancellations, [0]);
      expect(commands.map((command) => command[command.indexOf('-r') + 1]),
          ['60', '30']);
      expect(
          output.listSync().map((entry) => entry.uri.pathSegments.last).toSet(),
          {'postdee-watermark.png', 'input_watermarked.mp4'},
          reason: 'progress files are removed');
      await result.cleanupTemporaryFiles();
    });

    test('progress rises once from 0 to 1 across retries and MPEG-4', () async {
      final reported = <double>[];
      final result = await processor(
        source: video(fps: 30),
        run: progressRun([
          (seconds: [.3, .6], finishes: false),
          (seconds: [.2, .8], finishes: true),
        ]),
        stallTimeout: const Duration(milliseconds: 200),
      ).call(WatermarkVideoRequest(
          inputFile: input, fileName: 'input.mp4', onProgress: reported.add));
      expect(commands.last, contains('mpeg4'));
      expect(reported.first, 0);
      expect(reported.last, 1);
      for (var i = 1; i < reported.length; i++) {
        expect(reported[i], greaterThan(reported[i - 1]));
      }
      expect(reported.any((fraction) => fraction > 0 && fraction < 1), isTrue);
      await result.cleanupTemporaryFiles();
    });

    test('an announced MPEG-4 fallback counts its own render from 0',
        () async {
      final events = <String>[];
      final result = await processor(
        source: video(fps: 30),
        run: progressRun([
          (seconds: [.3, .6], finishes: false),
          (seconds: [.2, .8], finishes: true),
        ]),
        stallTimeout: const Duration(milliseconds: 200),
      ).call(WatermarkVideoRequest(
          inputFile: input,
          fileName: 'input.mp4',
          onProgress: (fraction) => events.add('$fraction'),
          onAttempt: (attempt, maxAttempts) =>
              events.add('try $attempt/$maxAttempts')));
      expect(commands.last, contains('mpeg4'));
      // A 30 FPS 1080p SDR clip: one H.264 render, then MPEG-4.
      final retry = events.indexOf('try 2/2');
      expect(retry, greaterThan(0), reason: '$events');
      expect(events[retry + 1], '0.0');
      final second = events.sublist(retry + 1).map(double.parse).toList();
      for (var i = 1; i < second.length; i++) {
        expect(second[i], greaterThan(second[i - 1]));
      }
      expect(second.last, 1);
      expect(double.parse(events[retry - 1]), greaterThan(0));
      await result.cleanupTemporaryFiles();
    });

    test('every encode asks FFmpeg for progress before its input', () async {
      final result = await processor(
              source: video(fps: 30), hardwareSucceeds: false)
          .call(WatermarkVideoRequest(inputFile: input, fileName: 'input.mp4'));
      expect(commands, hasLength(2));
      for (final command in commands) {
        expect(command.indexOf('-progress'), lessThan(command.indexOf('-i')));
        expect(
            command[command.indexOf('-progress') + 1], endsWith('.progress'));
      }
      await result.cleanupTemporaryFiles();
    });

    test('SDR sources keep their colour tags in every encode', () async {
      final result = await processor(source: video(), hardwareSucceeds: false)
          .call(WatermarkVideoRequest(inputFile: input, fileName: 'input.mp4'));
      for (final command in commands) {
        expect(command, isNot(contains('-color_trc')));
        expect(filterGraph(command), isNot(contains('setparams')));
      }
      expect(result.hdrToneMapSkipped, isFalse);
      await result.cleanupTemporaryFiles();
    });

    test('a 50 FPS encode that fails steps down to 25 FPS', () async {
      final result = await processor(
        source: video(fps: 50),
        rendered: video(fps: 25, frames: 25),
        succeeds: (arguments) => arguments[arguments.indexOf('-r') + 1] == '25',
      ).call(WatermarkVideoRequest(inputFile: input, fileName: 'input.mp4'));
      expect(commands.map((command) => command[command.indexOf('-r') + 1]),
          ['50', '25']);
      await result.cleanupTemporaryFiles();
    });

    for (final name in ['IMG_0001.MOV', 'clip.mov', 'clip']) {
      test('$name is watermarked into an MP4', () async {
        for (final hardware in [true, false]) {
          commands.clear();
          final result = await processor(
                  source: video(), hardwareSucceeds: hardware)
              .call(WatermarkVideoRequest(inputFile: input, fileName: name));
          expect(result.fileName, endsWith('_watermarked.mp4'));
          expect(commands.last.last, endsWith('_watermarked.mp4'));
          await result.cleanupTemporaryFiles();
        }
      });
    }

    test('a hung MPEG-4 encode is cancelled instead of waited on forever',
        () async {
      final hung = Completer<bool>();
      var cancellations = 0;
      await expectLater(
          processor(
            source: null,
            renderTimeout: const Duration(milliseconds: 40),
            run: (arguments) async {
              commands.add(arguments);
              return TikTokVideoTask(
                  result: hung.future,
                  cancel: () async {
                    cancellations += 1;
                    hung.complete(false);
                  });
            },
          ).call(WatermarkVideoRequest(inputFile: input, fileName: 'a.mp4')),
          throwsA(isA<WatermarkVideoException>()));
      expect(commands.single, contains('mpeg4'));
      expect(cancellations, 1);
      expect(output.existsSync(), isFalse);
      expect(input.readAsBytesSync(), [1, 2, 3]);
    });

    test('other platforms keep the MPEG-4 encode without probing', () async {
      final result = await processor(source: video(), isAndroid: false)
          .call(WatermarkVideoRequest(inputFile: input, fileName: 'input.mp4'));
      expect(commands.single, contains('mpeg4'));
      expect(probes, isEmpty);
      await result.cleanupTemporaryFiles();
    });

    test('iOS uses VideoToolbox without Android extradata flags', () async {
      final result = await processor(
              source: video(), isAndroid: false, isIOS: true)
          .call(WatermarkVideoRequest(inputFile: input, fileName: 'input.mp4'));
      expect(commands.single, contains('h264_videotoolbox'));
      expect(commands.single, isNot(contains('-global_header')));
      await result.cleanupTemporaryFiles();
    });
  });
}
