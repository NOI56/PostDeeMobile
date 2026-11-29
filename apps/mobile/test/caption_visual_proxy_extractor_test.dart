import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_visual_proxy_extractor.dart';

void main() {
  test('creates a low-bandwidth proxy that still spans the whole clip',
      () async {
    final sourceDirectory = Directory.systemTemp.createTempSync(
      'postdee-visual-proxy-source-',
    );
    addTearDown(() {
      if (sourceDirectory.existsSync()) {
        sourceDirectory.deleteSync(recursive: true);
      }
    });
    final source = File(
      '${sourceDirectory.path}${Platform.pathSeparator}source.mp4',
    )..writeAsBytesSync([1, 2, 3]);
    late List<String> receivedArguments;

    final extractor = CaptionVisualProxyExtractor(
      runFfmpeg: (arguments) async {
        receivedArguments = arguments;
        File(arguments.last).writeAsBytesSync([4, 5, 6]);
        return true;
      },
    );

    final artifact = await extractor.extract(source);

    expect(receivedArguments, containsAllInOrder(['-i', source.path]));
    expect(receivedArguments, contains('fps=1,scale=360:-2'));
    expect(receivedArguments, containsAllInOrder(['-ac', '1', '-ar', '16000']));
    expect(receivedArguments, isNot(contains('-t')));
    expect(artifact.file.path.toLowerCase().endsWith('.mp4'), isTrue);
    expect(artifact.file.lengthSync(), greaterThan(0));
    final workingDirectory = artifact.workingDirectory;
    expect(workingDirectory.existsSync(), isTrue);

    await artifact.cleanup();

    expect(workingDirectory.existsSync(), isFalse);
  });

  test('the Smart caption preview uses 480p frames and caption-quality audio', () async {
    final sourceDirectory = Directory.systemTemp.createTempSync('postdee-caption-preview-source-');
    addTearDown(() {
      if (sourceDirectory.existsSync()) sourceDirectory.deleteSync(recursive: true);
    });
    final source = File('${sourceDirectory.path}${Platform.pathSeparator}source.mp4')
      ..writeAsBytesSync([1, 2, 3]);
    late List<String> receivedArguments;
    final extractor = CaptionVisualProxyExtractor.captionPreview(
      runFfmpeg: (arguments) async {
        receivedArguments = arguments;
        File(arguments.last).writeAsBytesSync([4, 5, 6]);
        return true;
      },
    );

    final artifact = await extractor.extract(source);
    addTearDown(artifact.cleanup);

    expect(receivedArguments, contains(
        'fps=1,scale=480:480:force_original_aspect_ratio=increase:force_divisible_by=2'));
    expect(receivedArguments, containsAllInOrder(['-ac', '1', '-ar', '16000']));
    expect(receivedArguments, containsAllInOrder(['-b:a', '64k']));
    expect(receivedArguments, isNot(contains('-an')));
    expect(receivedArguments, isNot(contains('-t')));
  });

  test('rejects an empty visual proxy', () async {
    final sourceDirectory = Directory.systemTemp.createTempSync(
      'postdee-empty-visual-proxy-',
    );
    addTearDown(() {
      if (sourceDirectory.existsSync()) {
        sourceDirectory.deleteSync(recursive: true);
      }
    });
    final source = File(
      '${sourceDirectory.path}${Platform.pathSeparator}source.mp4',
    )..writeAsBytesSync([1]);
    final extractor = CaptionVisualProxyExtractor(
      runFfmpeg: (_) async => true,
    );

    await expectLater(
      extractor.extract(source),
      throwsA(
        isA<CaptionVisualProxyException>().having(
          (error) => error.failure,
          'failure',
          CaptionVisualProxyFailure.emptyOutput,
        ),
      ),
    );
  });

  File sourceClip() {
    final directory =
        Directory.systemTemp.createTempSync('postdee-caption-keyframes-');
    addTearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    return File('${directory.path}${Platform.pathSeparator}source.mp4')
      ..writeAsBytesSync([1, 2, 3]);
  }

  group('Smart caption preview decoding', () {
    Future<List<List<String>>> runWith(CaptionVisualProxyKeyframeProbe probe,
        {bool Function(List<String> arguments)? succeeds}) async {
      final runs = <List<String>>[];
      final extractor = CaptionVisualProxyExtractor.captionPreview(
        probeKeyframeGap: probe,
        runFfmpeg: (arguments) async {
          runs.add(arguments);
          final ok = succeeds?.call(arguments) ?? true;
          if (ok) File(arguments.last).writeAsBytesSync([4, 5, 6]);
          return ok;
        },
      );
      final artifact = await extractor.extract(sourceClip());
      addTearDown(artifact.cleanup);
      return runs;
    }

    test('close keyframes decode only keyframes, still at 1 frame a second',
        () async {
      final runs = await runWith((_) async => 1.0);
      final arguments = runs.single;
      // A decoder option: it only works in front of the input it applies to.
      expect(arguments, containsAllInOrder(['-skip_frame:v', 'nokey', '-i']));
      expect(arguments.indexOf('-skip_frame:v'),
          lessThan(arguments.indexOf('-i')));
      expect(
          arguments,
          contains('fps=1,scale=480:480:force_original_aspect_ratio=increase:'
              'force_divisible_by=2'));
      expect(arguments, containsAllInOrder(['-ac', '1', '-ar', '16000']));
      expect(arguments, containsAllInOrder(['-b:a', '64k']));
      expect(arguments, isNot(contains('-t')));
    });

    test('a keyframe gap at the limit still decodes keyframes only', () async {
      final runs =
          await runWith((_) async => captionPreviewMaxKeyframeGapSeconds);
      expect(runs.single, contains('-skip_frame:v'));
    });

    test('far-apart keyframes keep the full decode', () async {
      final runs = await runWith((_) async => 2.5);
      expect(runs.single, isNot(contains('-skip_frame:v')));
      expect(runs.single, isNot(contains('nokey')));
    });

    test('an unknown or failed probe keeps the full decode', () async {
      expect((await runWith((_) async => null)).single,
          isNot(contains('-skip_frame:v')));
      expect((await runWith((_) async => throw StateError('probe'))).single,
          isNot(contains('-skip_frame:v')));
    });

    test('a keyframes-only failure retries once with the full decode',
        () async {
      final runs = await runWith((_) async => 0.5,
          succeeds: (arguments) => !arguments.contains('-skip_frame:v'));
      expect(runs, hasLength(2));
      expect(runs.first, contains('-skip_frame:v'));
      expect(runs.last, isNot(contains('-skip_frame:v')));
    });

    test('an injected FFmpeg runner never reaches the native probe', () async {
      final runs = <List<String>>[];
      final extractor = CaptionVisualProxyExtractor.captionPreview(
        runFfmpeg: (arguments) async {
          runs.add(arguments);
          File(arguments.last).writeAsBytesSync([4]);
          return true;
        },
      );
      final artifact = await extractor.extract(sourceClip());
      addTearDown(artifact.cleanup);
      expect(runs.single, isNot(contains('-skip_frame:v')));
    });
  });

  group('cancelling the preview', () {
    test('stops the running FFmpeg job and deletes its work', () async {
      final finished = Completer<bool>();
      final started = Completer<void>();
      var cancelCalls = 0;
      late Directory workingDirectory;
      final extractor = CaptionVisualProxyExtractor.captionPreview(
        probeKeyframeGap: (_) async => 1.0,
        createWorkingDirectory: () async => workingDirectory =
            Directory.systemTemp.createTempSync('postdee-cancel-work-'),
        startFfmpeg: (arguments) async {
          File(arguments.last).writeAsBytesSync([9]);
          started.complete();
          return CaptionVisualProxyFfmpegJob(
            result: finished.future,
            cancel: () async {
              cancelCalls++;
              // FFmpeg ends a cancelled session with a failure code.
              if (!finished.isCompleted) finished.complete(false);
            },
          );
        },
      );
      final cancellation = CaptionVisualProxyCancellation();
      final result =
          extractor.extract(sourceClip(), cancellation: cancellation);
      await started.future;

      cancellation.cancel();

      await expectLater(
        result,
        throwsA(isA<CaptionVisualProxyException>().having(
            (error) => error.failure,
            'failure',
            CaptionVisualProxyFailure.cancelled)),
      );
      expect(cancelCalls, 1);
      expect(workingDirectory.existsSync(), isFalse);
    });

    test('a preview cancelled before it starts runs no FFmpeg job', () async {
      var jobs = 0;
      final extractor = CaptionVisualProxyExtractor.captionPreview(
        probeKeyframeGap: (_) async => 1.0,
        startFfmpeg: (arguments) async {
          jobs++;
          return CaptionVisualProxyFfmpegJob(
              result: Future.value(true), cancel: () async {});
        },
      );
      final cancellation = CaptionVisualProxyCancellation()..cancel();
      await expectLater(
          extractor.extract(sourceClip(), cancellation: cancellation),
          throwsA(isA<CaptionVisualProxyException>().having(
              (error) => error.failure,
              'failure',
              CaptionVisualProxyFailure.cancelled)));
      expect(jobs, 0);
    });
  });

  group('largestKeyframeGapSeconds', () {
    String listing(List<(String, String)> packets) => [
          '{',
          '    "packets": [',
          for (final (time, flags) in packets)
            '        { "pts_time": "$time", "flags": "$flags" },',
          '    ]',
          '}',
        ].join('\n');

    test('reads the largest gap between keyframes', () {
      expect(
          largestKeyframeGapSeconds(listing([
            ('0.000000', 'K__'),
            ('0.033333', '___'),
            ('1.000000', 'K__'),
            ('2.100000', 'K__'),
            ('2.500000', '___'),
          ])),
          closeTo(1.1, 1e-9));
    });

    test('counts the stretch after the last keyframe', () {
      // One keyframe in a 9 s listing: frames after it need a full decode.
      expect(
          largestKeyframeGapSeconds(listing([
            ('0.000000', 'K__'),
            ('4.000000', '___'),
            ('9.000000', '___'),
          ])),
          closeTo(9, 1e-9));
    });

    test('handles B-frame order and skips packets without a time', () {
      expect(
          largestKeyframeGapSeconds(listing([
            ('0.000000', 'K__'),
            ('0.066667', '___'),
            ('0.033333', '___'),
            ('N/A', 'K__'),
            ('1.000000', 'K_D'),
          ])),
          closeTo(1, 1e-9));
    });

    test('is null with no keyframe or unreadable output', () {
      expect(largestKeyframeGapSeconds(listing([('0.5', '___')])), isNull);
      expect(largestKeyframeGapSeconds('error: invalid data'), isNull);
    });
  });
}
