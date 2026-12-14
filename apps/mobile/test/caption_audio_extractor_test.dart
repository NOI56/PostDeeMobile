import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_audio_copy.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_source_windows.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_audio_extractor.dart';

void main() {
  late Directory root;
  late File source;
  var directorySequence = 0;

  Future<Directory> createWorkingDirectory() async {
    directorySequence += 1;
    return Directory(
      '${root.path}${Platform.pathSeparator}working-$directorySequence',
    ).create();
  }

  setUp(() async {
    root =
        await Directory.systemTemp.createTemp('postdee-audio-extractor-test-');
    source = File('${root.path}${Platform.pathSeparator}source.mp4');
    await source.writeAsBytes([1, 2, 3]);
  });

  tearDown(() async {
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  test('extracts bounded mono AAC and cleans its temporary directory',
      () async {
    List<String>? capturedArguments;
    var probeCalls = 0;
    final extractor = CaptionAudioExtractor(
      hasAudioStream: (_) async {
        probeCalls += 1;
        return true;
      },
      runFfmpeg: (arguments) async {
        capturedArguments = arguments;
        await File(arguments.last).writeAsBytes([4, 5, 6]);
        return true;
      },
      createWorkingDirectory: createWorkingDirectory,
    );

    final artifact = await extractor.extract(source);

    expect(capturedArguments, [
      '-y',
      '-i',
      source.path,
      '-vn',
      '-ac',
      '1',
      '-ar',
      '16000',
      '-c:a',
      'aac',
      '-b:a',
      '64k',
      '-t',
      '600',
      artifact.file.path,
    ]);
    expect(probeCalls, 2, reason: 'source and output must both contain audio');
    expect(artifact.file.path, endsWith('.m4a'));

    final workingDirectory = artifact.file.parent;
    await artifact.cleanup();
    await artifact.cleanup();
    expect(await workingDirectory.exists(), isFalse);
  });

  test('extracts long audio into balanced chunks no longer than 30 seconds',
      () async {
    List<String>? capturedArguments;
    final extractor = CaptionAudioExtractor(
      hasAudioStream: (_) async => true,
      probeDuration: (_) async => 75,
      runFfmpeg: (arguments) async {
        capturedArguments = arguments;
        final pattern = arguments.last;
        for (var index = 0; index < 3; index += 1) {
          final path = pattern.replaceFirst(
            '%03d',
            index.toString().padLeft(3, '0'),
          );
          await File(path).writeAsBytes([4, 5, 6]);
        }
        return true;
      },
      createWorkingDirectory: createWorkingDirectory,
    );

    final artifact = await extractor.extractChunks(source);

    expect(
        capturedArguments,
        containsAllInOrder([
          '-f',
          'segment',
          '-segment_times',
          '25.000,50.000',
          '-reset_timestamps',
          '1',
        ]));
    expect(artifact.chunks, hasLength(3));
    expect(
      artifact.chunks.map((chunk) => chunk.startSeconds),
      [0, 25, 50],
    );
    expect(
      artifact.chunks.map((chunk) => chunk.file.path),
      everyElement(endsWith('.m4a')),
    );

    final workingDirectory = artifact.chunks.first.file.parent;
    await artifact.cleanup();
    await artifact.cleanup();
    expect(await workingDirectory.exists(), isFalse);
  });

  test('balances a 2:30 clip without producing a tiny final chunk', () {
    final seconds = balancedCaptionAudioChunkSeconds(150.635);

    expect(seconds, closeTo(25.1058, 0.0001));
    expect(seconds, lessThanOrEqualTo(captionAudioChunkSeconds));
    expect(150.635 / seconds, closeTo(6, 0.0001));
    expect(
      balancedCaptionAudioSegmentTimes(150.635),
      hasLength(5),
    );
    expect(
      balancedCaptionAudioSegmentTimes(150.635).last,
      closeTo(125.5292, 0.0001),
    );
  });

  test('retries transient probes exactly once and reuses known duration',
      () async {
    var streamProbeCalls = 0;
    var durationProbeCalls = 0;
    final extractor = CaptionAudioExtractor(
      hasAudioStream: (_) async {
        streamProbeCalls += 1;
        if (streamProbeCalls == 1) {
          throw StateError('temporary probe failure');
        }
        return true;
      },
      probeDuration: (_) async {
        durationProbeCalls += 1;
        return null;
      },
      runFfmpeg: (arguments) async {
        await File(arguments.last.replaceFirst('%03d', '000'))
            .writeAsBytes([4, 5, 6]);
        return true;
      },
      createWorkingDirectory: createWorkingDirectory,
      probeRetryDelay: Duration.zero,
    );

    final artifact = await extractor.extractChunks(
      source,
      knownDurationSeconds: 12,
    );

    expect(streamProbeCalls, 3, reason: 'source retry plus output inspection');
    expect(durationProbeCalls, 0);
    await artifact.cleanup();
  });

  test('retries an unavailable audio-stream result exactly once', () async {
    var streamProbeCalls = 0;
    final extractor = CaptionAudioExtractor(
      hasAudioStream: (_) async {
        streamProbeCalls += 1;
        if (streamProbeCalls == 1) {
          return null;
        }
        return true;
      },
      runFfmpeg: (arguments) async {
        await File(arguments.last).writeAsBytes([4, 5, 6]);
        return true;
      },
      createWorkingDirectory: createWorkingDirectory,
      probeRetryDelay: Duration.zero,
    );

    final artifact = await extractor.extract(source);

    expect(
      streamProbeCalls,
      3,
      reason: 'source unavailable retry plus output inspection',
    );
    await artifact.cleanup();
  });

  test('retries an invalid duration once before continuing', () async {
    var durationProbeCalls = 0;
    final extractor = CaptionAudioExtractor(
      hasAudioStream: (_) async => true,
      probeDuration: (_) async {
        durationProbeCalls += 1;
        return durationProbeCalls == 1 ? null : 12;
      },
      runFfmpeg: (arguments) async {
        await File(arguments.last.replaceFirst('%03d', '000'))
            .writeAsBytes([4, 5, 6]);
        return true;
      },
      createWorkingDirectory: createWorkingDirectory,
      probeRetryDelay: Duration.zero,
    );

    final artifact = await extractor.extractChunks(source);

    expect(durationProbeCalls, 2);
    await artifact.cleanup();
  });

  test('rejects a clip without audio before running FFmpeg', () async {
    var runnerCalled = false;
    final extractor = CaptionAudioExtractor(
      hasAudioStream: (_) async => false,
      runFfmpeg: (_) async {
        runnerCalled = true;
        return true;
      },
      createWorkingDirectory: createWorkingDirectory,
    );

    await expectLater(
      extractor.extract(source),
      throwsA(
        isA<CaptionAudioExtractionException>().having(
          (error) => error.failure,
          'failure',
          CaptionAudioExtractionFailure.noAudioStream,
        ),
      ),
    );
    expect(runnerCalled, isFalse);
  });

  test('rejects and cleans an invalid FFmpeg output', () async {
    Directory? workingDirectory;
    var probeCalls = 0;
    final extractor = CaptionAudioExtractor(
      hasAudioStream: (_) async {
        probeCalls += 1;
        return probeCalls == 1;
      },
      runFfmpeg: (arguments) async {
        final output = File(arguments.last);
        workingDirectory = output.parent;
        await output.writeAsBytes([4, 5, 6]);
        return true;
      },
      createWorkingDirectory: createWorkingDirectory,
    );

    await expectLater(
      extractor.extract(source),
      throwsA(
        isA<CaptionAudioExtractionException>().having(
          (error) => error.failure,
          'failure',
          CaptionAudioExtractionFailure.emptyOutput,
        ),
      ),
    );
    expect(await workingDirectory!.exists(), isFalse);
  });

  group("the clip's own sound", () {
    const smallAac = CaptionAudioInspection(
      hasAudio: true,
      source: CaptionAudioSource(
          codec: 'aac',
          channels: 2,
          bitsPerSecond: 128000,
          durationSeconds: 60),
    );

    Future<(CaptionAudioArtifact, List<List<String>>)> extractWith(
      CaptionAudioInspection? Function(File file) inspect, {
      bool Function(List<String> arguments)? succeeds,
      CaptionSourceWindows? windows,
      void Function(List<String> arguments)? onRun,
    }) async {
      final runs = <List<String>>[];
      final extractor = CaptionAudioExtractor(
        inspectAudio: (file) async => inspect(file),
        runFfmpeg: (arguments) async {
          runs.add(arguments);
          onRun?.call(arguments);
          final ok = succeeds?.call(arguments) ?? true;
          if (ok) await File(arguments.last).writeAsBytes([4, 5, 6]);
          return ok;
        },
        createWorkingDirectory: createWorkingDirectory,
        probeRetryDelay: Duration.zero,
      );
      final artifact = await extractor.extract(source, windows: windows);
      addTearDown(artifact.cleanup);
      return (artifact, runs);
    }

    group('a split set: the start of every part', () {
      final windows = captionPartWindows([
        (start: 0, end: 120),
        (start: 120, end: 240),
        (start: 240, end: 360),
      ])!;

      test('copies the track up to the last window, then cuts the windows',
          () async {
        String? list;
        final (artifact, runs) = await extractWith((_) => smallAac,
            windows: windows, onRun: (arguments) {
          if (arguments.contains('concat')) {
            list = File(arguments[arguments.indexOf('-i') + 1])
                .readAsStringSync();
          }
        });
        expect(runs, hasLength(2));
        expect(runs.first, [
          '-y', '-t', '270.000', '-i', source.path, //
          '-map', '0:a:0', '-c:a', 'copy', runs.first.last,
        ]);
        expect(runs.last, [
          '-y', '-f', 'concat', '-safe', '0', '-i', runs.last[6], //
          '-map', '0:a:0', '-c:a', 'copy', '-t', '90.000', artifact.file.path,
        ]);
        expect(list, contains("file '${runs.first.last}'"));
        expect(list, contains('inpoint 240.000\noutpoint 270.000'));
        // Only the sound that is sent stays.
        expect(artifact.file.parent.listSync(), [
          isA<File>().having((f) => f.path, 'path', artifact.file.path)
        ]);
      });

      test('the copy budget counts only the windows', () async {
        // 1 Mbps for 10 minutes is too big whole, 90 s of it is not.
        const big = CaptionAudioInspection(
          hasAudio: true,
          source: CaptionAudioSource(
              codec: 'aac',
              channels: 2,
              bitsPerSecond: 600000,
              durationSeconds: 600),
        );
        final (_, runs) = await extractWith((_) => big, windows: windows);
        expect(runs.last, contains('concat'));
      });

      test('other sound is encoded from each window', () async {
        const opus = CaptionAudioInspection(
          hasAudio: true,
          source: CaptionAudioSource(
              codec: 'opus',
              channels: 2,
              bitsPerSecond: 96000,
              durationSeconds: 600),
        );
        final (artifact, runs) =
            await extractWith((_) => opus, windows: windows);
        expect(runs.single, [
          '-y',
          ...captionWindowsSoundInputs(source.path, windows),
          '-ac', '1', '-ar', '16000', '-c:a', 'aac', '-b:a', '64k', //
          '-t', '90.000', artifact.file.path,
        ]);
      });

      test('a failed cut is encoded instead', () async {
        final (_, runs) = await extractWith((_) => smallAac,
            windows: windows,
            succeeds: (arguments) => !arguments.contains('concat'));
        expect(runs, hasLength(3));
        expect(runs.last, contains('[sound]'));
      });
    });

    test('small AAC sound is copied as it is, from its first track', () async {
      final (artifact, runs) = await extractWith((_) => smallAac);
      expect(runs.single, [
        '-y',
        '-i',
        source.path,
        '-map',
        '0:a:0',
        '-c:a',
        'copy',
        '-t',
        '600',
        artifact.file.path,
      ]);
      expect(artifact.file.path, endsWith('.m4a'));
      expect(await artifact.file.readAsBytes(), [4, 5, 6]);
    });

    test('an 11-minute clip sends its first 10 minutes', () async {
      // 600 s at 128 kbps are 9.6 MB, inside the 12 MiB copy budget.
      final (artifact, runs) = await extractWith((_) =>
          const CaptionAudioInspection(
              hasAudio: true,
              source: CaptionAudioSource(
                  codec: 'aac',
                  channels: 2,
                  bitsPerSecond: 128000,
                  durationSeconds: 660)));
      expect(runs.single, [
        '-y', '-i', source.path, '-map', '0:a:0', '-c:a', 'copy', //
        '-t', '600', artifact.file.path,
      ]);
    });

    test('louder sound on a clip over 5 minutes is encoded', () async {
      // 7 minutes at 256 kbps are 13.4 MB, over the 12 MiB copy budget; the
      // first 5 minutes alone (9.6 MB) would have been copied.
      final (_, runs) = await extractWith((_) => const CaptionAudioInspection(
          hasAudio: true,
          source: CaptionAudioSource(
              codec: 'aac',
              channels: 2,
              bitsPerSecond: 256000,
              durationSeconds: 420)));
      expect(runs.single, isNot(contains('copy')));
      expect(runs.single,
          containsAllInOrder(['-c:a', 'aac', '-b:a', '64k', '-t', '600']));
    });

    test('a copy that fails or holds no sound is encoded instead', () async {
      final (failed, failedRuns) = await extractWith((_) => smallAac,
          succeeds: (arguments) => !arguments.contains('copy'));
      expect(failedRuns, hasLength(2));
      expect(failedRuns.last, containsAllInOrder(['-c:a', 'aac', '-b:a', '64k']));
      expect(await failed.file.readAsBytes(), [4, 5, 6]);

      // The copied file reads back without sound; the encoded one has it.
      var outputReads = 0;
      final (silent, silentRuns) = await extractWith((file) {
        if (file.path == source.path) return smallAac;
        outputReads += 1;
        return CaptionAudioInspection(hasAudio: outputReads > 1);
      });
      expect(silentRuns, hasLength(2));
      expect(silentRuns.last, containsAllInOrder(['-c:a', 'aac']));
      expect(await silent.file.exists(), isTrue);
    });

    test('other, large or unknown sound is encoded as before', () async {
      for (final audio in const [
        CaptionAudioSource(
            codec: 'mp3', bitsPerSecond: 128000, durationSeconds: 60),
        // Its first 10 minutes are 38.4 MB, over the 12 MiB copy budget.
        CaptionAudioSource(
            codec: 'aac', bitsPerSecond: 512000, durationSeconds: 600),
        CaptionAudioSource(codec: 'aac', durationSeconds: 60),
        CaptionAudioSource(codec: 'aac', bitsPerSecond: 128000),
        CaptionAudioSource(
            codec: 'aac',
            channels: 6,
            bitsPerSecond: 384000,
            durationSeconds: 60),
      ]) {
        final (_, runs) = await extractWith(
            (_) => CaptionAudioInspection(hasAudio: true, source: audio));
        expect(runs.single, containsAllInOrder(['-ac', '1', '-ar', '16000']));
        expect(runs.single, isNot(contains('copy')));
      }
    });
  });
}
