import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_source_windows.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_audio_copy.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_media_limits.dart';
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
    // Only the caption preview has a size stop.
    expect(receivedArguments, isNot(contains('-fs')));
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
    // The AI looks at the first 10 minutes at most.
    expect(receivedArguments, containsAllInOrder(['-t', '600']));
    expect(receivedArguments.indexOf('-t'),
        greaterThan(receivedArguments.indexOf('-i')));
    // An output option that keeps the file inside the AI media budget.
    expect(receivedArguments,
        containsAllInOrder(['-fs', '$aiCaptionPreviewMaxBytes']));
    expect(aiCaptionPreviewMaxBytes, 13200000);
    expect(receivedArguments.indexOf('-fs'),
        greaterThan(receivedArguments.indexOf('-i')));
    expect(receivedArguments.last, artifact.file.path);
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
      final runs = await runWith((_) async =>
          const CaptionPreviewKeyframes(largestGapSeconds: 1.0));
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
      expect(arguments, containsAllInOrder(['-i', '-t', '600']));
    });

    test('a keyframe gap at the limit still decodes keyframes only', () async {
      final runs = await runWith((_) async => const CaptionPreviewKeyframes(
          largestGapSeconds: captionPreviewMaxKeyframeGapSeconds));
      expect(runs.single, contains('-skip_frame:v'));
    });

    test('far-apart keyframes keep the full decode', () async {
      // Duration unknown.
      final unknown = await runWith(
          (_) async => const CaptionPreviewKeyframes(largestGapSeconds: 2.5));
      expect(unknown.single, isNot(contains('-skip_frame:v')));
      expect(unknown.single, isNot(contains('nokey')));
      // A short clip: 12 keyframes are too few pictures.
      final short = await runWith((_) async => const CaptionPreviewKeyframes(
          largestGapSeconds: 2.5, durationSeconds: 30));
      expect(short.single, isNot(contains('-skip_frame:v')));
      expect(short.single, isNot(contains('nokey')));
    });

    test('a long clip with 2 s keyframes decodes keyframes only', () async {
      // The 4:00 POCO M6 Pro clip that used up the caption limit.
      final runs = await runWith((_) async => const CaptionPreviewKeyframes(
          largestGapSeconds: 2.0, durationSeconds: 240.006));
      final arguments = runs.single;
      expect(arguments, containsAllInOrder(['-skip_frame:v', 'nokey', '-i']));
      expect(arguments.indexOf('-skip_frame:v'),
          lessThan(arguments.indexOf('-i')));
      expect(
          arguments,
          contains('fps=1,scale=480:480:force_original_aspect_ratio=increase:'
              'force_divisible_by=2'));
    });

    test('an unknown or failed probe keeps the full decode', () async {
      expect((await runWith((_) async => null)).single,
          isNot(contains('-skip_frame:v')));
      expect((await runWith((_) async => throw StateError('probe'))).single,
          isNot(contains('-skip_frame:v')));
    });

    test('a keyframes-only failure retries once with the full decode',
        () async {
      final runs = await runWith(
          (_) async => const CaptionPreviewKeyframes(largestGapSeconds: 0.5),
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

  group('a split set: the start of every part', () {
    final windows = captionPartWindows([
      (start: 0, end: 120),
      (start: 120, end: 240),
    ])!;

    // A real file, as the preview reads the sound's size.
    File soundFile(int sizeBytes) {
      final directory =
          Directory.systemTemp.createTempSync('postdee-windows-sound-');
      addTearDown(() {
        if (directory.existsSync()) directory.deleteSync(recursive: true);
      });
      return File('${directory.path}${Platform.pathSeparator}sound.m4a')
        ..writeAsBytesSync(Uint8List(sizeBytes));
    }

    Future<(List<List<String>>, String?)> runWith(
        {double gap = 1.0,
        File? sound,
        CaptionSourceWindows? parts,
        bool Function(List<String> arguments)? succeeds}) async {
      final runs = <List<String>>[];
      String? list;
      final extractor = CaptionVisualProxyExtractor.captionPreview(
        probeKeyframeGap: (_) async => CaptionPreviewKeyframes(
            largestGapSeconds: gap, durationSeconds: 600),
        inspectAudio: (_) async => null,
        runFfmpeg: (arguments) async {
          runs.add(arguments);
          list ??= File(arguments[arguments.indexOf('-i') + 1])
              .readAsStringSync();
          final ok = succeeds?.call(arguments) ?? true;
          if (ok) File(arguments.last).writeAsBytesSync([4, 5, 6]);
          return ok;
        },
      );
      final artifact = await extractor.extract(sourceClip(),
          windows: parts ?? windows, windowsSound: sound);
      addTearDown(artifact.cleanup);
      return (runs, list);
    }

    test('joins the windows and copies the sound cut to the same windows',
        () async {
      final sound = soundFile(3);
      final (runs, list) = await runWith(sound: sound);
      final arguments = runs.single;
      expect(
          arguments,
          containsAllInOrder([
            '-skip_frame:v', 'nokey', '-f', 'concat', '-safe', '0', '-i', //
            '-i', sound.path, '-map', '0:v:0', '-map', '1:a:0', //
            '-c:a', 'copy', '-t', '60.000',
          ]));
      expect(list, contains('inpoint 120.000\noutpoint 150.000'));
      // Parts are placed on the joined media, so it is never cut short.
      expect(arguments, isNot(contains('-fs')));
    });

    group('a set of twenty parts (5 minutes together)', () {
      final twenty = captionPartWindows([
        for (var index = 0; index < 20; index++)
          (start: index * 60.0, end: (index + 1) * 60.0),
      ])!;

      test('copies a sound file that fits beside the pictures', () async {
        expect(twenty.totalSeconds, 300);
        expect(captionPreviewAudioCopyBudget(300),
            captionPreviewAudioCopyMaxBytes);
        final sound = soundFile(captionPreviewAudioCopyBudget(300));
        final (runs, _) = await runWith(sound: sound, parts: twenty);
        final arguments = runs.single;
        expect(
            arguments,
            containsAllInOrder([
              '-i', sound.path, '-map', '1:a:0', '-c:a', 'copy', //
              '-t', '300.000',
            ]));
        expect(arguments, isNot(contains('-b:a')));
        expect(arguments, isNot(contains('-fs')));
      });

      test('encodes a sound file over the budget inside the preview',
          () async {
        // The parts' sound was made under the Standard budget (up to 12
        // MiB); with the pictures it would pass the AI media limit.
        final sound = soundFile(captionPreviewAudioCopyBudget(300) + 1);
        final (runs, _) = await runWith(sound: sound, parts: twenty);
        final arguments = runs.single;
        expect(arguments, containsAllInOrder(['-i', sound.path]));
        expect(arguments, containsAllInOrder(['-map', '1:a:0']));
        expect(arguments, isNot(contains('copy')));
        expect(
            arguments,
            containsAllInOrder([
              '-ac', '1', '-ar', '16000', '-c:a', 'aac', '-b:a', '64k', //
              '-t', '300.000',
            ]));
        expect(arguments, isNot(contains('-fs')));
      });

      test('a retry after a failed keyframes-only run still encodes it',
          () async {
        final sound = soundFile(captionPreviewAudioCopyBudget(300) + 1);
        final (runs, _) = await runWith(
            sound: sound,
            parts: twenty,
            succeeds: (arguments) => !arguments.contains('-skip_frame:v'));
        expect(runs, hasLength(2));
        for (final arguments in runs) {
          expect(arguments, isNot(contains('copy')));
          expect(arguments, containsAllInOrder(['-c:a', 'aac', '-b:a', '64k']));
        }
      });
    });

    test('without sound the preview has none', () async {
      final (runs, _) = await runWith();
      expect(runs.single, contains('-an'));
      expect(runs.single, isNot(contains('1:a:0')));
    });

    test('keyframes far apart decode every frame, whatever the clip length',
        () async {
      final (runs, _) = await runWith(gap: 4);
      expect(runs.single, isNot(contains('-skip_frame:v')));
    });

    test('a failed keyframes-only preview decodes every frame', () async {
      final (runs, _) = await runWith(
          succeeds: (arguments) => !arguments.contains('-skip_frame:v'));
      expect(runs, hasLength(2));
      expect(runs.last, isNot(contains('-skip_frame:v')));
      expect(runs.last, containsAllInOrder(['-f', 'concat']));
    });
  });

  group('Smart caption preview sound', () {
    const smallAac = CaptionAudioInspection(
      hasAudio: true,
      source: CaptionAudioSource(
          codec: 'aac',
          channels: 2,
          bitsPerSecond: 128000,
          durationSeconds: 60),
    );

    Future<List<List<String>>> runWith(CaptionAudioInspector inspect,
        {bool Function(List<String> arguments)? succeeds}) async {
      final runs = <List<String>>[];
      final extractor = CaptionVisualProxyExtractor.captionPreview(
        probeKeyframeGap: (_) async =>
            const CaptionPreviewKeyframes(largestGapSeconds: 1.0),
        inspectAudio: inspect,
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

    test('small AAC sound is copied as it is, from the track that was read',
        () async {
      final arguments = (await runWith((_) async => smallAac)).single;
      expect(arguments, containsAllInOrder(['-c:a', 'copy']));
      expect(arguments,
          containsAllInOrder(['-i', '-map', '0:v:0', '-map', '0:a:0']));
      expect(arguments, isNot(contains('-ar')));
      expect(arguments, isNot(contains('-b:a')));
      // Pictures are made as before.
      expect(arguments, contains('-skip_frame:v'));
      expect(
          arguments,
          contains('fps=1,scale=480:480:force_original_aspect_ratio=increase:'
              'force_divisible_by=2'));
    });

    test('other sound, no sound or an unreadable clip is encoded as before',
        () async {
      for (final inspect in <CaptionAudioInspector>[
        (_) async => const CaptionAudioInspection(
            hasAudio: true,
            source: CaptionAudioSource(
                codec: 'opus', bitsPerSecond: 96000, durationSeconds: 60)),
        // Over the preview's copy budget: the first 5 minutes at 256 kbps
        // are 9.6 MB, over 8 MiB.
        (_) async => const CaptionAudioInspection(
            hasAudio: true,
            source: CaptionAudioSource(
                codec: 'aac', bitsPerSecond: 256000, durationSeconds: 300)),
        (_) async => const CaptionAudioInspection(hasAudio: false),
        (_) async => null,
        (_) async => throw StateError('probe'),
      ]) {
        final arguments = (await runWith(inspect)).single;
        expect(arguments, isNot(contains('copy')));
        expect(arguments, isNot(contains('-map')));
        expect(arguments, containsAllInOrder(['-ac', '1', '-ar', '16000']));
        expect(arguments, containsAllInOrder(['-c:a', 'aac', '-b:a', '64k']));
      }
    });

    Future<List<String>> previewOf(int bitsPerSecond, double seconds) async =>
        (await runWith((_) async => CaptionAudioInspection(
            hasAudio: true,
            source: CaptionAudioSource(
                codec: 'aac',
                channels: 2,
                bitsPerSecond: bitsPerSecond,
                durationSeconds: seconds)))).single;

    test('a clip of 5 minutes or less keeps the 8 MiB copy budget', () async {
      // 5 minutes at 223 kbps are 8.36 MB, just inside 8 MiB.
      expect(await previewOf(223000, 300), containsAllInOrder(['-c:a', 'copy']));
      expect(await previewOf(224000, 300), isNot(contains('copy')));
    });

    test('a longer look leaves less room for copied sound', () async {
      // 7 minutes at 128 kbps (6.72 MB) fit beside their pictures.
      expect(await previewOf(128000, 420), containsAllInOrder(['-c:a', 'copy']));
      // 10 minutes at 128 kbps (9.6 MB) do not; at 64 kbps (4.8 MB) they do.
      final loud = await previewOf(128000, 660);
      expect(loud, isNot(contains('copy')));
      expect(loud, containsAllInOrder(['-c:a', 'aac', '-b:a', '64k']));
      expect(await previewOf(64000, 660), containsAllInOrder(['-c:a', 'copy']));
      // Either way the preview stops at 10 minutes and at its size limit.
      for (final arguments in [loud, await previewOf(64000, 660)]) {
        expect(arguments, containsAllInOrder(['-t', '600']));
        expect(arguments,
            containsAllInOrder(['-fs', '$aiCaptionPreviewMaxBytes']));
      }
    });

    test('a failed copy retries once with encoded sound and a full decode',
        () async {
      final runs = await runWith((_) async => smallAac,
          succeeds: (arguments) => !arguments.contains('copy'));
      expect(runs, hasLength(2));
      expect(runs.first, contains('copy'));
      expect(runs.last, isNot(contains('copy')));
      expect(runs.last, isNot(contains('-skip_frame:v')));
      expect(runs.last, containsAllInOrder(['-c:a', 'aac']));
      // The retry keeps the size stop.
      expect(runs.last,
          containsAllInOrder(['-fs', '$aiCaptionPreviewMaxBytes']));
    });
  });

  group('keyframe probe', () {
    test('prints a short CSV listing and never writes a file', () {
      final arguments = captionKeyframeProbeArguments('/clip.mp4');
      expect(arguments, containsAllInOrder(['-of', 'csv=p=0']));
      expect(arguments, contains('packet=pts_time,flags:format=duration'));
      expect(arguments, containsAllInOrder(['-read_intervals', '%+20']));
      // FFmpegKit's FFprobe keeps an output file for later reads.
      expect(arguments, isNot(contains('-o')));
      expect(arguments.last, '/clip.mp4');
    });

    test('reads the largest keyframe gap and the duration', () {
      final keyframes = parseCaptionKeyframeListing([
        '0.000000,K__',
        '0.033333,___',
        '1.000000,K__',
        '1.033333,___',
        '2.500000,K__',
        '2.966667,___',
        '60.000000',
      ].join('\n'));
      expect(keyframes!.largestGapSeconds, closeTo(1.5, 1e-9));
      expect(keyframes.durationSeconds, 60);
    });

    test('counts the stretch after the last keyframe, skips unknown times',
        () {
      final keyframes = parseCaptionKeyframeListing([
        'N/A,K__',
        '0.000000,K__',
        '0.500000,__',
        '3.000000,___',
        '',
      ].join('\r\n'));
      expect(keyframes!.largestGapSeconds, 3);
      expect(keyframes.durationSeconds, isNull);
    });

    test('is null without a keyframe or with unreadable output', () {
      expect(parseCaptionKeyframeListing('0.000000,___\n1.000000,___'),
          isNull);
      expect(parseCaptionKeyframeListing(''), isNull);
      expect(parseCaptionKeyframeListing('nonsense'), isNull);
    });
  });

  group('cancelling the preview', () {
    test('stops the running FFmpeg job and deletes its work', () async {
      final finished = Completer<bool>();
      final started = Completer<void>();
      var cancelCalls = 0;
      late Directory workingDirectory;
      final extractor = CaptionVisualProxyExtractor.captionPreview(
        probeKeyframeGap: (_) async =>
            const CaptionPreviewKeyframes(largestGapSeconds: 1.0),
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
        probeKeyframeGap: (_) async =>
            const CaptionPreviewKeyframes(largestGapSeconds: 1.0),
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

    test('ignores the format object the probe also asks for', () {
      final packets = [
        ('0.000000', 'K__'),
        ('0.100100', '___'),
        ('2.000000', 'K__'),
        ('2.902900', '___'),
      ];
      final withFormat = [
        '{',
        '    "packets": [',
        for (final (time, flags) in packets)
          '        { "pts_time": "$time", "flags": "$flags" },',
        '    ],',
        '    "format": { "duration": "240.006000" }',
        '}',
      ].join('\n');
      expect(largestKeyframeGapSeconds(withFormat),
          closeTo(largestKeyframeGapSeconds(listing(packets))!, 1e-9));
      expect(largestKeyframeGapSeconds(withFormat), closeTo(2.0, 1e-9));
    });
  });

  group('captionProbeDurationSeconds', () {
    String output(String duration) => [
          '{',
          '    "packets": [',
          '        { "pts_time": "0.000000", "flags": "K__" }',
          '    ],',
          '    "format": { "duration": "$duration" }',
          '}',
        ].join('\n');

    test('reads the clip duration', () {
      expect(captionProbeDurationSeconds(output('240.006000')),
          closeTo(240.006, 1e-9));
    });

    test('is null when missing, not a number or not positive', () {
      expect(
          captionProbeDurationSeconds(
              '{ "packets": [ { "pts_time": "0.0", "flags": "K__" } ] }'),
          isNull);
      expect(captionProbeDurationSeconds(output('N/A')), isNull);
      expect(captionProbeDurationSeconds(output('0.000000')), isNull);
      expect(captionProbeDurationSeconds(output('-3')), isNull);
    });
  });

  group('captionPreviewDecodesKeyframesOnly', () {
    bool decide(double gap, [double? duration]) =>
        captionPreviewDecodesKeyframesOnly(CaptionPreviewKeyframes(
            largestGapSeconds: gap, durationSeconds: duration));

    test('close keyframes need no duration', () {
      expect(decide(captionPreviewMaxKeyframeGapSeconds), isTrue);
      expect(decide(0.5), isTrue);
    });

    test('a long clip needs at least 20 keyframes', () {
      expect(captionPreviewLongClipMinKeyframes, 20);
      expect(decide(2.0, 2.0 * captionPreviewLongClipMinKeyframes), isTrue);
      expect(decide(2.0, 2.0 * captionPreviewLongClipMinKeyframes - 0.01),
          isFalse);
    });

    test('a long clip allows gaps up to 10 s', () {
      expect(captionPreviewLongClipMaxKeyframeGapSeconds, 10.0);
      expect(decide(10.0, 600), isTrue);
      expect(decide(10.5, 600), isFalse);
    });

    test('unknown or unusable values keep the full decode', () {
      expect(captionPreviewDecodesKeyframesOnly(null), isFalse);
      expect(decide(double.nan, 600), isFalse);
      expect(decide(-1, 600), isFalse);
      expect(decide(double.infinity, 600), isFalse);
      expect(decide(2.0), isFalse);
      expect(decide(2.0, double.nan), isFalse);
      expect(decide(2.0, double.infinity), isFalse);
      expect(decide(2.0, 0), isFalse);
      expect(decide(2.0, -240), isFalse);
    });
  });
}
