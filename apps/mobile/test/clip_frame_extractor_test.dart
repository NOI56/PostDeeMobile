import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_source_windows.dart';
import 'package:postdee_mobile/features/uploader/clip_frame_extractor.dart';

void main() {
  test(
      'cleanup deletes extraction outputs and always preserves the source clip',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('postdee-frame-cleanup-test-');
    addTearDown(() => directory.delete(recursive: true));
    final source = File('${directory.path}/clip.mp4')
      ..writeAsBytesSync([1, 2, 3]);
    final frame = File('${directory.path}/frame.jpg')..writeAsBytesSync([4, 5]);
    await cleanupExtractedCaptionFrames([frame, source], source);
    expect(await frame.exists(), isFalse);
    expect(await source.readAsBytes(), [1, 2, 3]);
    expect(await directory.exists(), isTrue);
  });

  // FFmpegKit.execute re-splits a command string, so a quote in a file path
  // could break out of its argument. Each path must stay one argument.
  test('frame extraction passes each path as a single FFmpeg argument', () {
    expect(
      buildClipFrameArguments(
        seconds: 1.5,
        inputPath: "/tmp/seller's clip -vf x.mp4",
        outputPath: '/tmp/out dir/frame_1.jpg',
      ),
      [
        '-y',
        '-ss',
        '1.50',
        '-i',
        "/tmp/seller's clip -vf x.mp4",
        '-frames:v',
        '1',
        '-vf',
        'scale=480:480:force_original_aspect_ratio=increase:force_divisible_by=2',
        '-q:v',
        '3',
        '/tmp/out dir/frame_1.jpg',
      ],
    );
  });

  group('frame extraction lanes', () {
    // Real phone (2026-11-27): one frame at a time took about 10 s for a clip
    // with keyframes 8 s apart, the slowest part of an AI caption.
    Future<(List<File>, int, Directory)> extract({
      Set<int> failing = const {},
      Duration delay = const Duration(milliseconds: 20),
      ({int width, int height})? size,
      List<List<String>>? runs,
    }) async {
      final source = await Directory.systemTemp.createTemp('frame-lanes-src-');
      addTearDown(() => source.delete(recursive: true));
      final clip = File('${source.path}/clip.mp4')..writeAsBytesSync([1, 2, 3]);
      var running = 0;
      var mostRunning = 0;
      final extractor = FfmpegClipFrameExtractor(
        nativeFfmpegAvailable: true,
        probeDuration: size == null ? (_) async => 20 : null,
        probeSource: size == null
            ? null
            : (_) async =>
                (duration: 20.0, width: size.width, height: size.height),
        runFfmpeg: (arguments) async {
          runs?.add(arguments);
          running += 1;
          if (running > mostRunning) mostRunning = running;
          await Future<void>.delayed(delay);
          running -= 1;
          final output = File(arguments.last);
          final index = int.parse(
              RegExp(r'frame_(\d+)\.jpg$').firstMatch(output.path)!.group(1)!);
          if (failing.contains(index)) return false;
          output.writeAsBytesSync([index]);
          return true;
        },
      );
      final frames = await extractor(clip);
      final directory = frames.isEmpty ? source : frames.first.parent;
      if (frames.isNotEmpty) addTearDown(() => directory.delete(recursive: true));
      return (frames, mostRunning, directory);
    }

    test('extracts several frames at once and keeps them in clip order', () async {
      final (frames, mostRunning, _) = await extract();
      expect(frames, hasLength(10));
      expect(mostRunning, captionFrameExtractionLanes);
      expect(captionFrameExtractionLanes, greaterThan(1));
      expect([for (final frame in frames) frame.readAsBytesSync().single],
          [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
    });

    test('a 4K clip takes its frames one at a time on two threads', () async {
      final runs = <List<String>>[];
      final (frames, mostRunning, _) = await extract(
          size: (width: 2160, height: 3840), runs: runs);
      expect(frames, hasLength(10));
      expect(mostRunning, 1);
      expect([for (final frame in frames) frame.readAsBytesSync().single],
          [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
      for (final arguments in runs) {
        // A decoder option: it only works in front of the input.
        expect(arguments, containsAllInOrder(['-threads', '2', '-i']));
      }
    });

    Future<List<double>> frameSecondsOf(double duration) async {
      final runs = <List<String>>[];
      final source = await Directory.systemTemp.createTemp('frame-cap-src-');
      addTearDown(() => source.delete(recursive: true));
      final clip = File('${source.path}/clip.mp4')..writeAsBytesSync([1]);
      final frames = await FfmpegClipFrameExtractor(
        nativeFfmpegAvailable: true,
        probeDuration: (_) async => duration,
        runFfmpeg: (arguments) async {
          runs.add(arguments);
          File(arguments.last).writeAsBytesSync([1]);
          return true;
        },
      )(clip);
      addTearDown(() => frames.first.parent.delete(recursive: true));
      expect(frames, hasLength(10));
      return [
        for (final arguments in runs)
          double.parse(arguments[arguments.indexOf('-ss') + 1]),
      ];
    }

    test('a clip over 10 minutes takes its frames from the first 10',
        () async {
      final seconds = await frameSecondsOf(660);
      expect(seconds.reduce((a, b) => a > b ? a : b), lessThan(600));
      expect(seconds.reduce((a, b) => a > b ? a : b), greaterThan(500));
    });

    test('a 7-minute clip takes its frames from the whole clip', () async {
      final seconds = await frameSecondsOf(420);
      expect(seconds.reduce((a, b) => a > b ? a : b), lessThan(420));
      expect(seconds.reduce((a, b) => a > b ? a : b), greaterThan(350));
    });

    test('a 1080p clip keeps the usual lanes and threads', () async {
      final runs = <List<String>>[];
      final (frames, mostRunning, _) = await extract(
          size: (width: 1080, height: 1920), runs: runs);
      expect(frames, hasLength(10));
      expect(mostRunning, captionFrameExtractionLanes);
      for (final arguments in runs) {
        expect(arguments, isNot(contains('-threads')));
      }
    });

    test('a frame that fails is skipped without losing the others', () async {
      final (frames, _, _) = await extract(failing: {2, 7});
      expect([for (final frame in frames) frame.readAsBytesSync().single],
          [1, 3, 4, 5, 6, 8, 9, 10]);
    });

    test('no frames leaves no temporary folder behind', () async {
      final before = Directory.systemTemp
          .listSync()
          .where((entry) => entry.path.contains('postdee-frames-'))
          .length;
      final (frames, _, _) = await extract(failing: {1, 2, 3, 4, 5, 6, 7, 8, 9, 10});
      expect(frames, isEmpty);
      final after = Directory.systemTemp
          .listSync()
          .where((entry) => entry.path.contains('postdee-frames-'))
          .length;
      expect(after, before);
    });
  });

  group('captionFramesNeedLargeClipCare', () {
    test('only clips bigger than 1080p, either way round', () {
      expect(captionFramesNeedLargeClipCare(2160, 3840), isTrue);
      expect(captionFramesNeedLargeClipCare(3840, 2160), isTrue);
      expect(captionFramesNeedLargeClipCare(1440, 2560), isTrue);
      expect(captionFramesNeedLargeClipCare(1080, 1920), isFalse);
      expect(captionFramesNeedLargeClipCare(1920, 1080), isFalse);
      expect(captionFramesNeedLargeClipCare(720, 1280), isFalse);
    });

    test('an unknown size keeps the usual lanes', () {
      expect(captionFramesNeedLargeClipCare(null, 3840), isFalse);
      expect(captionFramesNeedLargeClipCare(2160, null), isFalse);
      expect(captionFramesNeedLargeClipCare(0, 0), isFalse);
    });
  });

  group('caption frame timestamps', () {
    test('a 3-minute clip gets one frame near the start and nine spread over the rest', () {
      final timestamps = captionFrameTimestamps(180, aiCaptionMaxFrames);
      expect(timestamps, hasLength(10));
      expect(timestamps.first, 1);
      final gaps = [
        for (var index = 1; index < timestamps.length; index += 1)
          timestamps[index] - timestamps[index - 1],
      ];
      for (final gap in gaps) {
        expect(gap, closeTo(17.9, 0.01));
      }
      expect(timestamps.last, lessThan(180));
    });

    test('short clips get at most one frame per second without duplicates', () {
      final five = captionFrameTimestamps(5, aiCaptionMaxFrames);
      expect(five, [1, 2, 3, 4]);
      expect(captionFrameTimestamps(10, aiCaptionMaxFrames), hasLength(9));
      expect(captionFrameTimestamps(1.5, aiCaptionMaxFrames), [0]);
      for (final duration in [2.0, 3.3, 7.9, 12.0, 61.0]) {
        final timestamps = captionFrameTimestamps(duration, aiCaptionMaxFrames);
        expect(timestamps.toSet(), hasLength(timestamps.length));
        expect(timestamps.every((seconds) => seconds < duration), isTrue);
      }
    });

    test('an unknown duration keeps the single frame at the start', () {
      expect(captionFrameTimestamps(null, aiCaptionMaxFrames), [0]);
      expect(captionFrameTimestamps(0, aiCaptionMaxFrames), [0]);
    });
  });

  group('a split set: the start of every part', () {
    test('stills spread over the joined windows, timed on that media',
        () async {
      final windows = captionPartWindows([
        (start: 0, end: 120),
        (start: 120, end: 240),
        (start: 240, end: 360),
      ])!;
      final seeks = <double>[];
      final extractor = FfmpegClipFrameExtractor(
        probeSource: (_) async => (duration: 360.0, width: 1080, height: 1920),
        nativeFfmpegAvailable: true,
        runFfmpeg: (arguments) async {
          seeks.add(double.parse(arguments[arguments.indexOf('-ss') + 1]));
          File(arguments.last).writeAsBytesSync([1]);
          return true;
        },
      );
      final source = File('${Directory.systemTemp.path}/windows-clip.mp4')
        ..writeAsBytesSync([1]);
      addTearDown(() => source.deleteSync());
      final frames = await extractor(source, maxFrames: 10, windows: windows);
      addTearDown(() => frames.first.parent.deleteSync(recursive: true));
      final times = [for (final frame in frames) captionFrameSeconds[frame]!];
      expect(times, captionFrameTimestamps(90, 10));
      seeks.sort();
      for (final (index, time) in times.indexed) {
        expect(seeks[index], closeTo(windows.sourceSecondAt(time), 0.01));
      }
      // Every part shows up in the stills.
      expect(seeks.where((s) => s < 30), isNotEmpty);
      expect(seeks.where((s) => s >= 120 && s < 150), isNotEmpty);
      expect(seeks.where((s) => s >= 240 && s < 270), isNotEmpty);
    });
  });
}
