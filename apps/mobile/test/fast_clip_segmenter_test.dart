import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/clip_segmenter.dart';
import 'package:postdee_mobile/features/uploader/fast_clip_segmenter.dart';
import 'package:postdee_mobile/features/uploader/native_clip_cutter.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';

ClipSegmentRange _range(int index, double start, double end,
        {double minimum = 0,
        double maximum = 600,
        double snap = 0,
        bool copy = true,
        bool hardware = true}) =>
    ClipSegmentRange(
      index: index,
      startSeconds: start,
      endSeconds: end,
      minimumDurationSeconds: minimum,
      maximumDurationSeconds: maximum,
      keyframeSnapSeconds: snap,
      copyAllowed: copy,
      hardwareAllowed: hardware,
    );

/// A keyframe every second, as phones record.
final _everySecond = [
  for (var second = 0; second <= 220; second++) second * 1.0
];

/// Facebook's three parts and YouTube's two parts of a 220.5 s clip.
final _facebookAndYouTube = [
  _range(0, 0, 73.5, maximum: 90),
  _range(1, 73.5, 147, maximum: 90),
  _range(2, 147, 220.5, maximum: 90),
  _range(3, 0, 110.25, maximum: 180),
  _range(4, 110.25, 220.5, maximum: 180),
];

PublishMediaMetadata _meta({
  required double duration,
  int width = 1080,
  int height = 1920,
  double fps = 30,
  String codec = 'h264',
  int videoBitRate = 6000000,
  String? colorTransfer,
  bool hasAudio = true,
  int sizeBytes = 4,
  String audioCodec = 'aac',
}) =>
    PublishMediaMetadata(
      durationSeconds: duration,
      width: width,
      height: height,
      sizeBytes: sizeBytes,
      hasAudio: hasAudio,
      videoCodec: codec,
      audioCodec: hasAudio ? audioCodec : null,
      fps: fps,
      realFps: fps,
      container: 'mov,mp4,m4a,3gp,3g2,mj2',
      videoBitRate: videoBitRate,
      colorTransfer: colorTransfer,
    );

/// [media] lasting [seconds] instead.
PublishMediaMetadata _lasting(PublishMediaMetadata media, double seconds) =>
    PublishMediaMetadata(
      durationSeconds: seconds,
      width: media.width,
      height: media.height,
      sizeBytes: media.sizeBytes,
      hasAudio: media.hasAudio,
      videoCodec: media.videoCodec,
      audioCodec: media.audioCodec,
      fps: media.fps,
      realFps: media.realFps,
      container: media.container,
      videoBitRate: media.videoBitRate,
    );

void main() {
  late Directory fixture;
  late File input;
  late Map<String, ClipSegmentProbeResult> outputs;
  late List<NativeClipCutRequest> cuts;
  late List<ClipSegmentRequest> ffmpegCalls;
  late List<List<String>> joins;
  late List<String> joinLists;
  late List<List<String>> checks;
  late List<List<String>> moves;
  late List<ClipSplitEngineReport> reports;
  late PublishMediaMetadata source;
  late int ffmpegBatches;
  late int? sourceReorderFrames;
  late List<List<String>> cutBacks;
  late bool cutBackSucceeds;

  setUp(() {
    fixture = Directory.systemTemp.createTempSync('postdee-fast-split-test-');
    input = File('${fixture.path}/original.mp4')..writeAsBytesSync([1, 2, 3]);
    outputs = {};
    cuts = [];
    ffmpegCalls = [];
    joins = [];
    joinLists = [];
    checks = [];
    moves = [];
    reports = [];
    source = _meta(duration: 220.5, sizeBytes: 3);
    ffmpegBatches = 0;
    sourceReorderFrames = null;
    cutBacks = [];
    cutBackSucceeds = true;
  });
  tearDown(() {
    if (fixture.existsSync()) fixture.deleteSync(recursive: true);
  });

  ClipSegmentProbeResult probed(PublishMediaMetadata media,
          {int? reorderFrames}) =>
      ClipSegmentProbeResult(
        metadata: media,
        decodedPrefixFrameCount:
            ((media.durationSeconds!.clamp(0, 2)) * media.fps!).round(),
        videoReorderFrames: reorderFrames,
      );

  void register(String path, PublishMediaMetadata media) {
    File(path).writeAsBytesSync([4, 3, 2, 1]);
    outputs[path] = probed(media);
  }

  /// A native cutter that makes every part, unless [fail] says otherwise.
  NativeClipCutter nativeCutter(
          {NativeClipCutResult? Function(NativeClipCutRequest)? fail,
          Duration delay = Duration.zero,
          String optimization = 'SUCCEEDED'}) =>
      (request) async {
        cuts.add(request);
        final result = () async {
          if (delay > Duration.zero) await Future<void>.delayed(delay);
          final failure = fail?.call(request);
          if (failure != null) return failure;
          final seconds =
              (request.endMicroseconds - request.startMicroseconds) / 1000000;
          register(
            request.outputPath,
            request.mode == NativeClipCutMode.copy
                ? _meta(duration: seconds, videoBitRate: 6000000)
                : _meta(
                    duration: seconds,
                    width: request.width!,
                    height: request.height!,
                    fps: request.frameRate!.toDouble(),
                    videoBitRate: request.videoBitsPerSecond),
          );
          return NativeClipCutResult(ok: true, optimization: optimization);
        }();
        return NativeClipCutTask(
          task: ClipSegmentTask(result: result, cancel: () async {}),
          progress: () async => .5,
        );
      };

  /// A native cutter whose encoded parts keep the source's own timing, as
  /// Media3 does: [fpsAt] FPS for a part that starts at that second.
  NativeClipCutter sourceTimed(double Function(double startSeconds) fpsAt) =>
      (request) async {
        final started = await nativeCutter()(request);
        final made = await started.task.result;
        final media = outputs[request.outputPath]!.metadata;
        outputs[request.outputPath] = probed(PublishMediaMetadata(
          durationSeconds: media.durationSeconds,
          width: media.width,
          height: media.height,
          sizeBytes: media.sizeBytes,
          hasAudio: true,
          videoCodec: 'h264',
          audioCodec: 'aac',
          fps: fpsAt(request.startMicroseconds / 1000000),
          container: media.container,
          videoBitRate: media.videoBitRate,
        ));
        return NativeClipCutTask(
            task: ClipSegmentTask(
                result: Future.value(made), cancel: () async {}),
            progress: () async => null);
      };

  /// A native cutter that, as Media3 does with a B-frame source, loses the
  /// three pictures (0.1 s at 30 FPS) shown just before an end that is not
  /// the source's end: they come after that end's reference picture in
  /// decode order, and Media3 stops reading at the reference picture.
  NativeClipCutter reordering() => (request) async {
        final started = await nativeCutter()(request);
        final made = await started.task.result;
        if (request.endMicroseconds <
            (source.durationSeconds! * 1000000).round()) {
          final before = outputs[request.outputPath]!.metadata;
          outputs[request.outputPath] =
              probed(_lasting(before, before.durationSeconds! - .1));
        }
        return NativeClipCutTask(
            task: ClipSegmentTask(
                result: Future.value(made), cancel: () async {}),
            progress: () async => null);
      };

  /// An FFmpeg segmenter that makes every requested range in its own folder.
  UploaderClipSegmenter ffmpeg({double Function(ClipSegmentRange)? duration}) =>
      (request) async {
        ffmpegCalls.add(request);
        final folder = Directory('${fixture.path}/ffmpeg-${ffmpegBatches++}')
          ..createSync();
        final parts = <ClipSegmentResult>[];
        for (final range in request.ranges) {
          final path = '${folder.path}/part_${range.index}.mp4';
          final media = _meta(
              duration: duration?.call(range) ?? range.durationSeconds,
              videoBitRate: 8000000,
              hasAudio: source.hasAudio);
          register(path, media);
          parts.add(ClipSegmentResult(
            file: File(path),
            fileName: 'original_part_${parts.length + 1}.mp4',
            index: range.index,
            startSeconds: range.startSeconds,
            endSeconds: range.endSeconds,
            metadata: media,
          ));
          request.onPartProgress?.call(ClipSegmentProgress(
            completedParts: parts.length,
            totalParts: request.ranges.length,
            partFraction: 0,
            overallFraction: parts.length / request.ranges.length,
          ));
        }
        return ClipSegmentBatchResult(parts: parts, workingDirectory: folder);
      };

  FastClipSegmenter segmenter({
    NativeClipCutter? nativeCut,
    UploaderClipSegmenter? ffmpegSegmenter,
    bool isAndroid = true,
    bool isIOS = false,
    double similarity = .97,
    bool decodes = true,
    double Function(List<String> arguments)? joinedDuration,
    List<double>? keyframes,
    int Function(double start, double seconds)? sourceFrames,
    List<String>? kept,
    double joinedFps = 30,
    Future<bool> Function(String path)? indexAtFront,
  }) =>
      FastClipSegmenter(
        ffmpeg: ffmpegSegmenter ?? ffmpeg(),
        nativeCut: nativeCut,
        isAndroid: isAndroid,
        isIOS: isIOS,
        probe: (path) async => ClipSegmentTask(
            result: Future.value(path == input.path
                ? probed(source, reorderFrames: sourceReorderFrames)
                : outputs[path]),
            cancel: () async {}),
        run: (arguments) async {
          if (arguments.contains('+faststart') &&
              !arguments.contains('-t') &&
              !arguments.contains('-bsf:v') &&
              !arguments.contains('concat')) {
            // Moving a part's index to the front keeps everything else.
            moves.add(arguments);
            final part = arguments[arguments.indexOf('-i') + 1];
            File(arguments.last).writeAsBytesSync([4, 3, 2, 1]);
            outputs[arguments.last] = outputs[part]!;
            return ClipSegmentTask(
                result: Future.value(true), cancel: () async {});
          }
          // Cutting a hardware part made past its cut back to its range
          // keeps everything else, and the shorter file replaces the part.
          final from = arguments[arguments.indexOf('-i') + 1];
          if (arguments.contains('-t') &&
              !arguments.contains('-ss') &&
              outputs.containsKey(from)) {
            cutBacks.add(arguments);
            if (!cutBackSucceeds) {
              return ClipSegmentTask(
                  result: Future.value(false), cancel: () async {});
            }
            final before = outputs[from]!;
            final after = ClipSegmentProbeResult(
              metadata: _lasting(
                  before.metadata,
                  math.min(
                      double.parse(arguments[arguments.indexOf('-t') + 1]),
                      before.metadata.durationSeconds!)),
              decodedPrefixFrameCount: before.decodedPrefixFrameCount,
            );
            File(arguments.last).writeAsBytesSync([4, 3, 2, 1]);
            outputs[arguments.last] = after;
            outputs[from] = after;
            return ClipSegmentTask(
                result: Future.value(true), cancel: () async {});
          }
          joins.add(arguments);
          // Cutting a part's last picture back to its range keeps everything
          // else, and the shortened file then replaces the part.
          final trim = RegExp(r'min\(DURATION\\,([0-9.]+)/TB')
              .firstMatch(arguments.join(' '));
          if (trim != null) {
            final part = arguments[arguments.indexOf('-i') + 1];
            final before = outputs[part]!;
            final media = before.metadata;
            final after = ClipSegmentProbeResult(
              metadata: PublishMediaMetadata(
                durationSeconds: double.parse(trim.group(1)!),
                width: media.width,
                height: media.height,
                sizeBytes: media.sizeBytes,
                hasAudio: media.hasAudio,
                videoCodec: media.videoCodec,
                audioCodec: media.audioCodec,
                fps: media.fps,
                container: media.container,
                videoBitRate: media.videoBitRate,
              ),
              decodedPrefixFrameCount: before.decodedPrefixFrameCount,
            );
            File(arguments.last).writeAsBytesSync([4, 3, 2, 1]);
            outputs[arguments.last] = after;
            outputs[part] = after;
            return ClipSegmentTask(
                result: Future.value(true), cancel: () async {});
          }
          // A join's list is read now: it is deleted once the join has run.
          final list = arguments.contains('concat')
              ? File(arguments[arguments.indexOf('-i') + 1]).readAsStringSync()
              : null;
          if (list != null) joinLists.add(list);
          final planned = list == null
              ? 0.0
              : list
                  .split('\n')
                  .where((line) => line.startsWith('duration '))
                  .map((line) => double.parse(line.substring(9)))
                  .fold<double>(0, (sum, seconds) => sum + seconds);
          final seconds = joinedDuration?.call(arguments) ??
              (planned > 0
                  ? planned
                  : double.parse(arguments[arguments.lastIndexOf('-t') + 1]));
          register(
              arguments.last,
              _meta(
                  duration: seconds,
                  videoBitRate: 8000000,
                  fps: joinedFps,
                  hasAudio: source.hasAudio));
          return ClipSegmentTask(
              result: Future.value(true), cancel: () async {});
        },
        check: (arguments) async {
          checks.add(arguments);
          final picture = arguments.any((value) => value.contains('ssim'));
          return ClipSegmentTask(
            result: Future.value(ClipCheckRun(
              succeeded: picture || decodes,
              output: picture
                  ? '[Parsed_ssim_4] SSIM Y:0.99 U:0.98 V:0.98 '
                      'All:$similarity (17.1)'
                  : '',
            )),
            cancel: () async {},
          );
        },
        readKeyframes: (path, windows) async => ClipSegmentTask(
            result: Future.value(keyframes), cancel: () async {}),
        countFrames: (path, start, seconds) async => ClipSegmentTask(
            result: Future.value(
                sourceFrames?.call(start, seconds) ?? (seconds * 30).round()),
            cancel: () async {}),
        keepRejected:
            kept == null ? null : (file, label) async => kept.add(label),
        readIndexAtFront: indexAtFront,
        createTemporaryDirectory: (prefix) async =>
            Directory('${fixture.path}/work')..createSync(),
        onReport: reports.add,
        nativeTimeout: const Duration(seconds: 5),
        probeTimeout: const Duration(seconds: 5),
        checkTimeout: const Duration(seconds: 5),
        joinTimeout: const Duration(seconds: 5),
        cancelTimeout: const Duration(milliseconds: 20),
        cancellationPollInterval: const Duration(milliseconds: 2),
        progressPollInterval: const Duration(milliseconds: 2),
      );

  ClipSegmentRequest request(List<ClipSegmentRange> ranges,
          {bool Function()? isCancelled,
          void Function(ClipSegmentProgress)? onPartProgress,
          void Function(int, int)? onProgress}) =>
      ClipSegmentRequest(
        inputFile: input,
        fileName: 'original.mp4',
        ranges: ranges,
        isCancelled: isCancelled,
        onPartProgress: onPartProgress,
        onProgress: onProgress,
      );

  group('pieces encoded once', () {
    test('overlapping channel plans become pieces covering the clip once', () {
      final pieces = clipSplitPieces(_facebookAndYouTube)!;
      expect(pieces.map((piece) => [piece.startSeconds, piece.endSeconds]), [
        [0, 73.5],
        [73.5, 110.25],
        [110.25, 147],
        [147, 220.5],
      ]);
      expect(pieces.map((piece) => piece.index), [0, 1, 2, 3]);
      expect(
          clipSplitPiecesFor(_facebookAndYouTube[3], pieces)!
              .map((piece) => piece.index),
          [0, 1]);
      expect(
          clipSplitPiecesFor(_facebookAndYouTube[0], pieces)!
              .map((piece) => piece.index),
          [0]);
    });

    test('ranges that do not overlap are left alone', () {
      expect(clipSplitPieces([_range(0, 0, 90), _range(1, 90, 180)]), isNull);
      expect(clipSplitPieces([_range(0, 0, 90)]), isNull);
    });

    test('a piece shorter than two seconds is not worth a separate encode', () {
      expect(clipSplitPieces([_range(0, 0, 180), _range(1, 0, 179.5)]), isNull);
    });

    test('gapped ranges only produce pieces inside some range', () {
      final pieces = clipSplitPieces(
          [_range(0, 0, 60), _range(1, 30, 90), _range(2, 100, 130)])!;
      expect(pieces.map((piece) => [piece.startSeconds, piece.endSeconds]), [
        [0, 30],
        [30, 60],
        [60, 90],
        [100, 130],
      ]);
    });
  });

  test('hardware parts report steady progress and clean up', () async {
    final progress = <ClipSegmentProgress>[];
    final finished = <int>[];
    // Keyframes cannot be read, so nothing is copied as it is: the light
    // source is encoded on the hardware, once, as pieces.
    final batch = await segmenter(nativeCut: nativeCutter())(request(
        _facebookAndYouTube,
        onPartProgress: progress.add,
        onProgress: (completed, _) => finished.add(completed)));

    expect(ffmpegCalls, isEmpty);
    expect(cuts.map((cut) => cut.mode).toSet(), {NativeClipCutMode.transcode});
    expect(cuts.first.inputPath, input.path);
    expect(cuts, hasLength(4));
    expect(batch.parts.map((part) => part.index), [0, 1, 2, 3, 4]);
    expect(batch.parts.first.fileName, 'original_part_1.mp4');
    expect(batch.parts[3].endSeconds, 110.25);
    expect(reports.single.firstEngine, ClipSplitEngine.copy);
    expect(reports.single.transcodeParts, 5);
    expect(reports.single.skipReason, 'none');
    expect(reports.single.succeeded, isTrue);
    expect(finished, [1, 2, 3, 4, 5]);
    expect(progress.last.completedParts, 5);
    expect(progress.last.overallFraction, 1);
    for (var index = 1; index < progress.length; index++) {
      expect(progress[index].overallFraction,
          greaterThanOrEqualTo(progress[index - 1].overallFraction));
    }

    await batch.cleanupTemporaryFiles();
    expect(Directory('${fixture.path}/work').existsSync(), isFalse);
  });

  group('an FFmpeg part made again', () {
    /// FFmpeg takes its first range to [reached], fails it, and starts it
    /// over as attempt 2, which reaches [retried] before the batch is made.
    UploaderClipSegmenter retrying(
            {double reached = .9, double retried = .3}) =>
        (request) async {
          final first = request.ranges.first.durationSeconds;
          final total = request.ranges
              .fold<double>(0, (sum, range) => sum + range.durationSeconds);
          final held = reached * first / total;
          void emit(double part, int attempt) =>
              request.onPartProgress?.call(ClipSegmentProgress(
                completedParts: 0,
                totalParts: request.ranges.length,
                partFraction: part,
                overallFraction: held,
                partAttempt: attempt,
              ));
          emit(reached, 1);
          emit(0, 2);
          emit(retried, 2);
          return ffmpeg()(request);
        };

    test('the part percent starts over and the attempt reaches the display',
        () async {
      final progress = <ClipSegmentProgress>[];
      await segmenter(ffmpegSegmenter: retrying())(request(
          [_range(0, 0, 90), _range(1, 90, 180)],
          onPartProgress: progress.add));
      expect(
          progress.map((update) =>
              (update.completedParts, update.partFraction, update.partAttempt)),
          containsAllInOrder(
              [(0, .9, 1), (0, 0.0, 2), (0, .3, 2), (1, 0.0, 1)]));
      expect(progress.every((update) => !update.methodChanged), isTrue);
      expect(progress.last.partAttempt, 1);
      for (var index = 1; index < progress.length; index++) {
        expect(progress[index].overallFraction,
            greaterThanOrEqualTo(progress[index - 1].overallFraction));
      }
    });

    test('a piece made again shows its own percent from 0', () async {
      final progress = <ClipSegmentProgress>[];
      await segmenter(ffmpegSegmenter: retrying(reached: .8, retried: .5))(
          request(_facebookAndYouTube, onPartProgress: progress.add));
      expect(
          progress
              .where((update) => update.partAttempt == 2)
              .map((update) => update.partFraction),
          [0, .5]);
      expect(progress.last.completedParts, 5);
      expect(progress.last.partAttempt, 1);
      for (var index = 1; index < progress.length; index++) {
        expect(progress[index].overallFraction,
            greaterThanOrEqualTo(progress[index - 1].overallFraction));
      }
    });
  });

  group('copying without encoding', () {
    List<ClipSegmentRange> automatic() => [
          for (final range in _facebookAndYouTube)
            _range(range.index, range.startSeconds, range.endSeconds,
                maximum: range.maximumDurationSeconds,
                snap: clipSplitKeyframeSnapSeconds),
        ];

    test('automatic cut points move to keyframes and parts are copied',
        () async {
      final batch = await segmenter(
          nativeCut: nativeCutter(),
          keyframes: _everySecond)(request(automatic()));

      expect(cuts, isEmpty);
      expect(ffmpegCalls, isEmpty);
      expect(joins, hasLength(5));
      for (final command in joins) {
        expect(command, containsAllInOrder(['-c', 'copy']));
        expect(command, isNot(contains('libx264')));
        // Split parts are rewritten when they are sent.
        expect(command, isNot(contains('+faststart')));
      }
      // Seeks land just past each keyframe's printed time.
      expect(joins.map((command) => command[command.indexOf('-ss') + 1]), [
        '0.000500',
        '73.000500',
        '147.000500',
        '0.000500',
        '110.000500',
      ]);
      expect(batch.parts.map((part) => [part.startSeconds, part.endSeconds]), [
        [0, 73],
        [73, 147],
        [147, 220.5],
        [0, 110],
        [110, 220.5],
      ]);
      // Copied frames are the source's own: only the tail is decoded.
      expect(checks.where((args) => args.contains('explode')), hasLength(5));
      expect(
          checks.where((args) => args.any((a) => a.contains('ssim'))), isEmpty);
      expect(reports.single.copyParts, 5);
      expect(reports.single.diagnostics.join('\n'), contains('moved 3 of 3'));
    });

    test('a source just over the encode rate is still copied', () async {
      // A CapCut export at 8.05 Mbps against the 8 Mbps encode rate:
      // encoding it took 82 s on a POCO M6 Pro, copying about 12 s.
      source = _meta(duration: 220.5, videoBitRate: 8050000, sizeBytes: 3);
      await segmenter(nativeCut: nativeCutter(), keyframes: _everySecond)(
          request(automatic()));
      expect(cuts, isEmpty);
      expect(reports.single.copyParts, 5);
      expect(reports.single.skipReason, 'none');
    });

    test('a source well over the encode rate is encoded', () async {
      source = _meta(duration: 220.5, videoBitRate: 9000000, sizeBytes: 3);
      await segmenter(nativeCut: nativeCutter(), keyframes: _everySecond)(
          request(automatic()));
      expect(reports.single.copyParts, 0);
      expect(reports.single.skipReason, 'copy_bitrate');
    });

    test('a cut point the seller chose stays exact', () async {
      final batch =
          await segmenter(nativeCut: nativeCutter(), keyframes: _everySecond)(
              request([_range(0, 0, 73.5), _range(1, 73.5, 147)]));

      // The first part starts on a keyframe and is copied as it is; the
      // second starts between keyframes and is encoded on the hardware.
      expect(joins, hasLength(1));
      expect(cuts.single.mode, NativeClipCutMode.transcode);
      expect(cuts.single.startMicroseconds, 73500000);
      expect(batch.parts.map((part) => [part.startSeconds, part.endSeconds]), [
        [0, 73.5],
        [73.5, 147],
      ]);
      expect(reports.single.copyParts, 1);
      expect(reports.single.transcodeParts, 1);
    });

    test('a B-frame copy that runs past its end is copied again shorter',
        () async {
      final batch = await segmenter(
        nativeCut: nativeCutter(),
        keyframes: _everySecond,
        // Decode order keeps three frames (0.1 s) past every requested end.
        joinedDuration: (arguments) =>
            double.parse(arguments[arguments.lastIndexOf('-t') + 1]) + .1,
      )(request([
        for (final range in _facebookAndYouTube)
          _range(range.index, range.startSeconds, range.endSeconds,
              maximum: range.maximumDurationSeconds,
              snap: clipSplitKeyframeSnapSeconds),
      ]));

      expect(cuts, isEmpty);
      // Every part was copied twice, the second time 0.1 s shorter.
      expect(joins, hasLength(10));
      final first = joins[0];
      final second = joins[1];
      expect(double.parse(second[second.lastIndexOf('-t') + 1]),
          closeTo(double.parse(first[first.lastIndexOf('-t') + 1]) - .1, 1e-6));
      expect(batch.parts, hasLength(5));
      expect(reports.single.copyParts, 5);
      expect(reports.single.diagnostics,
          contains(contains('copied again 0.100 s shorter')));
    });

    test('a move never breaks a part length limit', () async {
      final batch = await segmenter(
          nativeCut: nativeCutter(), keyframes: [0, 89, 90.6, 179])(request([
        _range(0, 0, 90, maximum: 90, snap: 1),
        _range(1, 90, 180, maximum: 90, snap: 1),
      ]));
      // 90 cannot move: 90.6 makes part 1 too long and 89 makes part 2 too
      // long. 180 moves to 179, which keeps part 2 within 90 s.
      expect(batch.parts.map((part) => [part.startSeconds, part.endSeconds]), [
        [0, 90],
        [90, 179],
      ]);
      expect(reports.single.diagnostics, contains(contains('moved 1 of 2')));
    });

    test('unreadable keyframes copy nothing as it is', () async {
      final batch = await segmenter(nativeCut: nativeCutter())(request([
        for (final range in _facebookAndYouTube)
          _range(range.index, range.startSeconds, range.endSeconds,
              maximum: range.maximumDurationSeconds,
              snap: clipSplitKeyframeSnapSeconds),
      ]));
      expect(joins.where((command) => command.contains('-c')), isEmpty);
      expect(
          cuts.map((cut) => cut.mode).toSet(), {NativeClipCutMode.transcode});
      expect(batch.parts.first.endSeconds, 73.5);
      expect(reports.single.diagnostics, contains('keyframes: unreadable'));
    });

    test('a part from the start is copied when audio starts a little earlier',
        () async {
      // AAC priming moves the file start, so the first picture is at 0.0213.
      final batch = await segmenter(nativeCut: nativeCutter(), keyframes: [
        for (final k in _everySecond) k + .0213
      ])(request([_range(0, 0, 73.5), _range(1, 0, 110.25)]));
      expect(cuts, isEmpty);
      expect(joins.map((command) => command[command.indexOf('-ss') + 1]),
          ['0.021800', '0.021800']);
      expect(batch.parts.map((part) => part.startSeconds), [0, 0]);
    });

    NativeClipCutter shortStart(int decoded) => (request) async {
          final started = await nativeCutter()(request);
          final made = await started.task.result;
          final media = outputs[request.outputPath]!.metadata;
          outputs[request.outputPath] = ClipSegmentProbeResult(
              metadata: media, decodedPrefixFrameCount: decoded);
          return NativeClipCutTask(
              task: ClipSegmentTask(
                  result: Future.value(made), cancel: () async {}),
              progress: () async => null);
        };

    test('a hardware part whose picture starts late is not used', () async {
      source = _meta(
          duration: 220.5, fps: 58.4, videoBitRate: 20000000, sizeBytes: 3);
      final kept = <String>[];
      final batch = await segmenter(
        // 86 pictures where the source has 114 (seen on a phone), so the
        // part's first half second would freeze or show black.
        nativeCut: shortStart(86),
        sourceFrames: (start, seconds) => 114,
        kept: kept,
      )(request(_facebookAndYouTube));
      expect(cuts, hasLength(1));
      expect(ffmpegCalls, hasLength(1));
      expect(batch.parts, hasLength(5));
      expect(reports.single.fallbackReason, 'check_failed');
      expect(reports.single.diagnostics,
          contains(contains('decoded prefix (need 112)')));
      // A test build keeps the rejected part for inspection.
      expect(kept, ['transcode-0.0s']);
    });

    test('a variable-rate source is judged by its own frame count', () async {
      source = _meta(
          duration: 220.5, fps: 58.4, videoBitRate: 20000000, sizeBytes: 3);
      // The phone recorded 114 frames in each two seconds (not 120); the
      // parts hold 113, one fewer at most.
      final batch = await segmenter(
        nativeCut: shortStart(113),
        sourceFrames: (start, seconds) => 114,
        joinedFps: 60,
      )(request(_facebookAndYouTube));
      expect(ffmpegCalls, isEmpty);
      expect(batch.parts, hasLength(5));
      expect(reports.single.transcodeParts, 5);
    });

    test('a variable-rate part averaging under 60 FPS is accepted', () async {
      // Media3 keeps a phone recording's own timing: 58.2 FPS on average.
      source = _meta(
          duration: 220.5, fps: 58.24, videoBitRate: 20000000, sizeBytes: 3);
      final batch = await segmenter(
        nativeCut: (request) async {
          final started = await nativeCutter()(request);
          final made = await started.task.result;
          final media = outputs[request.outputPath]!.metadata;
          outputs[request.outputPath] = probed(PublishMediaMetadata(
            durationSeconds: media.durationSeconds,
            width: media.width,
            height: media.height,
            sizeBytes: media.sizeBytes,
            hasAudio: true,
            videoCodec: 'h264',
            audioCodec: 'aac',
            fps: 58.2,
            container: media.container,
            videoBitRate: media.videoBitRate,
          ));
          return NativeClipCutTask(
              task: ClipSegmentTask(
                  result: Future.value(made), cancel: () async {}),
              progress: () async => null);
        },
        sourceFrames: (start, seconds) => 116,
        joinedFps: 59.4,
      )(request(_facebookAndYouTube));
      expect(ffmpegCalls, isEmpty);
      expect(batch.parts, hasLength(5));
      expect(reports.single.joinedParts, 3);
    });

    test('frames dropped on purpose to 60 FPS are not counted as missing',
        () async {
      source = _meta(
          duration: 220.5, fps: 120, videoBitRate: 20000000, sizeBytes: 3);
      final batch = await segmenter(
        nativeCut: shortStart(119),
        sourceFrames: (start, seconds) => 240,
        joinedFps: 60,
      )(request(_facebookAndYouTube));
      expect(ffmpegCalls, isEmpty);
      expect(batch.parts, hasLength(5));
    });

    test('the part counter starts over when the split moves to FFmpeg',
        () async {
      source = _meta(duration: 220.5, videoBitRate: 20000000, sizeBytes: 3);
      final progress = <ClipSegmentProgress>[];
      await segmenter(
        // Media3 reaches the end of the first piece, then fails its check.
        nativeCut: (request) async {
          cuts.add(request);
          return NativeClipCutTask(
            task: ClipSegmentTask(
                result: Future<NativeClipCutResult>.delayed(
                    const Duration(milliseconds: 40),
                    () => const NativeClipCutResult(
                        ok: false, error: 'ERROR_CODE_ENCODING_FAILED')),
                cancel: () async {}),
            progress: () async => 1,
          );
        },
      )(request([_range(0, 0, 90), _range(1, 90, 180)],
          onPartProgress: progress.add));
      final highest = progress
          .takeWhile((update) => update.completedParts == 0)
          .map((update) => update.partFraction)
          .reduce(math.max);
      expect(highest, .99);
      // FFmpeg then shows its own progress instead of holding 99%.
      final restart = progress.indexWhere(
          (update) => update.completedParts == 0 && update.partFraction == 0,
          progress.indexWhere((update) => update.partFraction == .99));
      expect(restart, greaterThan(0));
      // The drop is explained until the part is done, then cleared.
      expect(progress[restart].methodChanged, isTrue);
      expect(progress.take(restart).every((update) => !update.methodChanged),
          isTrue);
      expect(
          progress
              .where((update) => update.completedParts >= 1)
              .every((update) => !update.methodChanged),
          isTrue);
      for (var index = 1; index < progress.length; index++) {
        expect(progress[index].overallFraction,
            greaterThanOrEqualTo(progress[index - 1].overallFraction));
      }
      expect(progress.last.completedParts, 2);
    });

    test('keyframe times are read relative to the file start', () {
      expect(
          parseClipKeyframes('0.033000,K__\n0.066000,___\n'
              '1.033000,K_\n1.033000,K_\n0.033000\n'),
          [0, closeTo(1, 1e-9)]);
      expect(parseClipKeyframes(''), isEmpty);
    });
  });

  test('a heavy source is encoded on the video hardware at the publish rate',
      () async {
    source = _meta(duration: 220.5, videoBitRate: 20000000, sizeBytes: 3);
    final batch = await segmenter(nativeCut: nativeCutter())(
        request(_facebookAndYouTube));

    expect(ffmpegCalls, isEmpty);
    expect(cuts.map((cut) => cut.mode).toSet(), {NativeClipCutMode.transcode});
    final cut = cuts.first;
    expect([cut.width, cut.height, cut.frameRate], [1080, 1920, 30]);
    expect(cut.videoBitsPerSecond, 8000000);
    expect(cut.audioBitsPerSecond, 192000);
    expect(cut.dropFrames, isFalse);
    // Facebook's and YouTube's plans overlap, so the clip is encoded once as
    // four pieces; three parts are joined from two pieces each.
    expect(cuts.map((cut) => [cut.startMicroseconds, cut.endMicroseconds]), [
      [0, 73500000],
      [73500000, 110250000],
      [110250000, 147000000],
      [147000000, 220500000],
    ]);
    expect(joins, hasLength(3));
    // Each encoded piece gets a picture check; only join seams are decoded.
    expect(checks.where((args) => args.any((a) => a.contains('ssim'))),
        hasLength(4));
    expect(checks.where((args) => args.contains('explode')), hasLength(3));
    expect(batch.parts, hasLength(5));
    expect(batch.parts.map((part) => [part.startSeconds, part.endSeconds]), [
      [0, 73.5],
      [73.5, 147],
      [147, 220.5],
      [0, 110.25],
      [110.25, 220.5],
    ]);
    expect(batch.parts.map((part) => part.file.path).toSet(), hasLength(5));
    expect(reports.single.firstEngine, ClipSplitEngine.transcode);
    expect(reports.single.transcodeParts, 5);
    expect(reports.single.joinedParts, 3);
    expect(reports.single.skipReason, 'copy_bitrate');
  });

  test('without overlapping plans each part is encoded on its own', () async {
    source = _meta(duration: 220.5, videoBitRate: 20000000, sizeBytes: 3);
    final batch = await segmenter(nativeCut: nativeCutter())(request([
      _range(0, 0, 73.5, maximum: 90),
      _range(1, 73.5, 147, maximum: 90),
      _range(2, 147, 220.5, maximum: 90),
    ]));
    expect(cuts, hasLength(3));
    expect(joins, isEmpty);
    expect(batch.parts.map((part) => part.fileName), [
      'original_part_1.mp4',
      'original_part_2.mp4',
      'original_part_3.mp4',
    ]);
    expect(reports.single.joinedParts, 0);
  });

  test('a failed hardware piece leaves only its parts to FFmpeg', () async {
    source = _meta(duration: 220.5, videoBitRate: 20000000, sizeBytes: 3);
    final batch = await segmenter(
      nativeCut: nativeCutter(
          fail: (cut) => cut.startMicroseconds == 110250000
              ? const NativeClipCutResult(
                  ok: false, error: 'ERROR_CODE_ENCODING_FAILED')
              : null),
    )(request(_facebookAndYouTube));

    // Pieces 1 and 2 were made, so Facebook part 1 (piece 1) and YouTube
    // part 1 (pieces 1 and 2) are kept; the parts that need piece 3 or later
    // go to FFmpeg, which encodes them once as its own pieces.
    expect(cuts, hasLength(3));
    expect(batch.parts, hasLength(5));
    expect(batch.parts.first.file.path, contains('work'));
    expect(
        ffmpegCalls.single.ranges.map((r) => [r.startSeconds, r.endSeconds]), [
      [73.5, 110.25],
      [110.25, 147],
      [147, 220.5],
    ]);
    expect(reports.single.transcodeParts, 2);
    expect(reports.single.ffmpegParts, 3);
    expect(reports.single.fallbackReason, 'native_error');
  });

  test('a 4K source is scaled to 1080p class on the hardware', () async {
    source = _meta(
        duration: 220.5,
        width: 2160,
        height: 3840,
        videoBitRate: 5000000,
        sizeBytes: 3);
    await segmenter(nativeCut: nativeCutter())(request(_facebookAndYouTube));
    expect(cuts.first.mode, NativeClipCutMode.transcode);
    expect([cuts.first.width, cuts.first.height], [1080, 1920]);
    expect(reports.single.skipReason, 'copy_size');
  });

  test('a 120 FPS source drops frames to 60 on the hardware', () async {
    source = _meta(duration: 220.5, fps: 120, sizeBytes: 3);
    await segmenter(nativeCut: nativeCutter())(request(_facebookAndYouTube));
    expect(cuts.first.mode, NativeClipCutMode.transcode);
    expect(cuts.first.frameRate, 60);
    expect(cuts.first.dropFrames, isTrue);
  });

  group('frame rates Media3 can make', () {
    test('Media3 drops frames only where whole steps reach 54-60 FPS', () {
      // Its frame dropper keeps every n-th frame, so 40 FPS cannot become
      // 30 and 70 FPS cannot become 60.
      expect(clipNativeFrameStep(null), 1);
      for (final fps in <double>[
        24,
        30,
        35.02,
        40,
        46.9,
        52,
        55,
        59.94,
        60.5
      ]) {
        expect(clipNativeFrameStep(fps), 1, reason: '$fps FPS');
      }
      expect(clipNativeFrameStep(110), 2);
      expect(clipNativeFrameStep(119.88), 2);
      expect(clipNativeFrameStep(120), 2);
      expect(clipNativeFrameStep(180), 3);
      expect(clipNativeFrameStep(240), 4);
      for (final fps in <double>[61, 70, 90, 100, 144]) {
        expect(clipNativeFrameStep(fps), isNull, reason: '$fps FPS');
      }
    });

    test('a 40 FPS recording keeps its own rate on the hardware', () async {
      // Asking Media3 for 30 FPS kept every frame anyway, the part failed its
      // check and the split was made again on FFmpeg (a POCO M6 Pro spent
      // 36 s of a 77 s part for nothing).
      source =
          _meta(duration: 220.5, fps: 40, videoBitRate: 20000000, sizeBytes: 3);
      final batch = await segmenter(
        nativeCut: sourceTimed((_) => 40),
        sourceFrames: (start, seconds) => (seconds * 40).round(),
        joinedFps: 40,
      )(request(_facebookAndYouTube));
      expect(cuts.map((cut) => cut.dropFrames).toSet(), {false});
      expect(ffmpegCalls, isEmpty);
      expect(batch.parts, hasLength(5));
      expect(reports.single.transcodeParts, 5);
      expect(reports.single.joinedParts, 3);
    });

    test('a rate Media3 cannot step down to 60 goes straight to FFmpeg',
        () async {
      source =
          _meta(duration: 220.5, fps: 70, videoBitRate: 20000000, sizeBytes: 3);
      final batch = await segmenter(nativeCut: nativeCutter())(
          request(_facebookAndYouTube));
      expect(cuts, isEmpty);
      expect(ffmpegCalls, hasLength(1));
      expect(batch.parts, hasLength(5));
      expect(reports.single.skipReason, 'fps');
      expect(reports.single.firstEngine, ClipSplitEngine.ffmpeg);
    });

    test('a part slower than the source average is judged by its own frames',
        () async {
      // A screen recording idles at low rates: 35 FPS on average, but only
      // 21 in its first half.
      source =
          _meta(duration: 150, fps: 35, videoBitRate: 20000000, sizeBytes: 3);
      double rate(double start) => start < 1 ? 21 : 49;
      final batch = await segmenter(
        nativeCut: sourceTimed(rate),
        sourceFrames: (start, seconds) => (seconds * rate(start)).round(),
      )(request([_range(0, 0, 75), _range(1, 75, 150)]));
      expect(cuts.map((cut) => cut.dropFrames), [false, false]);
      expect(ffmpegCalls, isEmpty);
      expect(batch.parts, hasLength(2));
      expect(reports.single.transcodeParts, 2);
    });

    test('a part ending in a slow stretch has its last picture cut back',
        () async {
      // Media3 writes the last picture with the gap before it, so a part
      // ending in a 10 FPS stretch ran 84 ms past its range (POCO M6 Pro).
      source =
          _meta(duration: 150, fps: 35, videoBitRate: 20000000, sizeBytes: 3);
      final batch = await segmenter(
        nativeCut: (request) async {
          final started = await sourceTimed((_) => 35)(request);
          final made = await started.task.result;
          final before = outputs[request.outputPath]!;
          outputs[request.outputPath] = ClipSegmentProbeResult(
            metadata: _meta(
                duration: before.metadata.durationSeconds! + .084,
                fps: 35,
                videoBitRate: 8000000),
            decodedPrefixFrameCount: before.decodedPrefixFrameCount,
          );
          return NativeClipCutTask(
              task: ClipSegmentTask(
                  result: Future.value(made), cancel: () async {}),
              progress: () async => null);
        },
        sourceFrames: (start, seconds) => (seconds * 35).round(),
      )(request([_range(0, 0, 75), _range(1, 75, 150)]));
      expect(ffmpegCalls, isEmpty);
      final trims = joins.where((command) =>
          command.contains('setts=duration=min(DURATION\\,75.000000/TB-PTS)'));
      expect(trims, hasLength(2));
      expect(trims.first, containsAllInOrder(['-c', 'copy']));
      expect(
          batch.parts.map((part) => part.metadata.durationSeconds), [75, 75]);
      expect(reports.single.transcodeParts, 2);
    });

    test('a part far past its range is not cut back', () async {
      source =
          _meta(duration: 150, fps: 35, videoBitRate: 20000000, sizeBytes: 3);
      await segmenter(
        nativeCut: (request) async {
          final started = await sourceTimed((_) => 35)(request);
          final made = await started.task.result;
          final before = outputs[request.outputPath]!;
          outputs[request.outputPath] = ClipSegmentProbeResult(
            metadata: _meta(
                duration: before.metadata.durationSeconds! + 1.5,
                fps: 35,
                videoBitRate: 8000000),
            decodedPrefixFrameCount: before.decodedPrefixFrameCount,
          );
          return NativeClipCutTask(
              task: ClipSegmentTask(
                  result: Future.value(made), cancel: () async {}),
              progress: () async => null);
        },
        sourceFrames: (start, seconds) => (seconds * 35).round(),
      )(request([_range(0, 0, 75), _range(1, 75, 150)]));
      expect(joins.where((command) => command.join(' ').contains('DURATION')),
          isEmpty);
      expect(ffmpegCalls, hasLength(1));
      expect(reports.single.diagnostics, contains(contains('duration')));
    });

    test('a hardware part missing frames of its range is not used', () async {
      source =
          _meta(duration: 150, fps: 35, videoBitRate: 20000000, sizeBytes: 3);
      final batch = await segmenter(
        nativeCut: sourceTimed((_) => 21),
        // The source holds 35 FPS after its first two seconds, so a 21 FPS
        // part lost 40 percent of its pictures.
        sourceFrames: (start, seconds) =>
            seconds <= 2 ? 42 : (seconds * 35).round(),
      )(request([_range(0, 0, 75), _range(1, 75, 150)]));
      expect(ffmpegCalls, hasLength(1));
      expect(batch.parts, hasLength(2));
      expect(reports.single.fallbackReason, 'check_failed');
      expect(reports.single.diagnostics, contains(contains('frame rate')));
    });

    test('pieces of a variable-rate source join when their rates differ',
        () async {
      source =
          _meta(duration: 220.5, fps: 33, videoBitRate: 20000000, sizeBytes: 3);
      // Pieces start at 0, 73.5, 110.25 and 147 seconds.
      double rate(double start) => start < 100 ? 30 : 35;
      final batch = await segmenter(
        nativeCut: sourceTimed(rate),
        sourceFrames: (start, seconds) => (seconds * rate(start)).round(),
        joinedFps: 32.5,
      )(request(_facebookAndYouTube));
      expect(ffmpegCalls, isEmpty);
      expect(batch.parts, hasLength(5));
      expect(reports.single.joinedParts, 3);
    });
  });

  group('B-frame sources cut at chosen points', () {
    // Three parts of a 60 s camera-rate clip at points the seller chose, as
    // the device benchmark cuts them (docs/DEVICE_BENCHMARK.md).
    List<ClipSegmentRange> exactThirds() => [
          _range(0, 0, 20.4, minimum: 3, maximum: 90),
          _range(1, 20.4, 40.7, minimum: 3, maximum: 90),
          _range(2, 40.7, 60, minimum: 3, maximum: 90),
        ];

    setUp(() {
      source = _meta(duration: 60, videoBitRate: 12000000, sizeBytes: 3);
      sourceReorderFrames = 2;
    });

    test('a part is made past its cut and cut back exactly', () async {
      // Media3 dropped the three pictures before 20.4 s, the part came out
      // 20.300 s and every part was made again on FFmpeg (12-15 s lost on
      // the Test Lab phones).
      final batch =
          await segmenter(nativeCut: reordering())(request(exactThirds()));

      expect(cuts.map((cut) => cut.mode).toSet(), {NativeClipCutMode.transcode});
      // Half a second past every cut but the source's end.
      expect(cuts.map((cut) => cut.startMicroseconds),
          [0, 20400000, 40700000]);
      expect(cuts.map((cut) => cut.endMicroseconds),
          [20900000, 41200000, 60000000]);
      // The extra is cut off by a copy, not encoded again.
      expect(cutBacks.map((command) => command[command.indexOf('-t') + 1]),
          ['20.400000', '20.300000']);
      for (final command in cutBacks) {
        expect(command, containsAllInOrder(['-c', 'copy']));
        expect(command, isNot(contains('libx264')));
      }
      // The last two seconds of every part cut back are decoded.
      expect(checks.where((args) => args.contains('explode')), hasLength(2));
      expect(ffmpegCalls, isEmpty);
      expect(batch.parts.map((part) => part.metadata.durationSeconds),
          [closeTo(20.4, 1e-6), closeTo(20.3, 1e-6), closeTo(19.3, 1e-6)]);
      expect(reports.single.transcodeParts, 3);
      expect(reports.single.fallbackReason, 'none');
      expect(reports.single.diagnostics,
          contains(contains('made 0.500 s past its cut and cut back')));
    });

    test('a part ending near the source end is made to the end', () async {
      await segmenter(nativeCut: reordering())(
          request([_range(0, 0, 59.8, minimum: 3, maximum: 90)]));
      expect(cuts.single.endMicroseconds, 60000000);
      expect(cutBacks.single[cutBacks.single.indexOf('-t') + 1], '59.800000');
      expect(ffmpegCalls, isEmpty);
    });

    test('pieces of overlapping plans are cut back before they join',
        () async {
      source = _meta(duration: 220.5, videoBitRate: 12000000, sizeBytes: 3);
      final batch = await segmenter(nativeCut: reordering())(
          request(_facebookAndYouTube));
      expect(cuts.map((cut) => cut.endMicroseconds),
          [74000000, 110750000, 147500000, 220500000]);
      expect(cutBacks, hasLength(3));
      expect(ffmpegCalls, isEmpty);
      expect(batch.parts, hasLength(5));
      expect(reports.single.transcodeParts, 5);
    });

    test('a part whose cut back fails is made by FFmpeg', () async {
      cutBackSucceeds = false;
      final batch =
          await segmenter(nativeCut: reordering())(request(exactThirds()));
      expect(cutBacks, hasLength(1));
      expect(ffmpegCalls, hasLength(1));
      expect(batch.parts, hasLength(3));
      expect(reports.single.fallbackReason, 'check_failed');
      expect(reports.single.diagnostics, contains(contains('cut back')));
    });

    test('a source without B-frames keeps its exact ends', () async {
      sourceReorderFrames = 0;
      await segmenter(nativeCut: nativeCutter())(request(exactThirds()));
      expect(cuts.map((cut) => cut.endMicroseconds),
          [20400000, 40700000, 60000000]);
      expect(cutBacks, isEmpty);
      expect(reports.single.transcodeParts, 3);
    });
  });

  test('HDR sources stay on FFmpeg, encoded once as pieces', () async {
    source =
        _meta(duration: 220.5, colorTransfer: 'arib-std-b67', sizeBytes: 3);
    final batch = await segmenter(nativeCut: nativeCutter())(
        request(_facebookAndYouTube));

    expect(cuts, isEmpty);
    expect(ffmpegCalls, hasLength(1));
    expect(
        ffmpegCalls.single.ranges.map((r) => [r.startSeconds, r.endSeconds]), [
      [0, 73.5],
      [73.5, 110.25],
      [110.25, 147],
      [147, 220.5],
    ]);
    // Joined parts must still fit the upload limit at the piece bitrate.
    expect(ffmpegCalls.single.bitrateDurationSeconds, 110.25);
    // Facebook 2 and both YouTube parts are joined; Facebook 1 and 3 are
    // single pieces.
    expect(joins, hasLength(3));
    final join = joins.first;
    expect(join.sublist(0, 6), ['-y', '-f', 'concat', '-safe', '0', '-i']);
    // AAC sound is copied from the source for the part's own range.
    expect(join, containsAllInOrder(['-c:v', 'copy', '-c:a', 'copy']));
    expect(join, containsAllInOrder(['-ss', '73.500000', '-t', '73.500000']));
    expect(batch.parts.map((part) => part.index), [0, 1, 2, 3, 4]);
    expect(batch.parts.map((part) => part.fileName), [
      'original_part_1.mp4',
      'original_part_2.mp4',
      'original_part_3.mp4',
      'original_part_4.mp4',
      'original_part_5.mp4',
    ]);
    expect(batch.parts[1].startSeconds, 73.5);
    expect(batch.parts[1].endSeconds, 147);
    expect(batch.parts.map((part) => part.file.path).toSet(), hasLength(5));
    // Each join seam is decoded once.
    expect(checks.where((args) => args.contains('explode')), hasLength(3));
    expect(reports.single.firstEngine, ClipSplitEngine.ffmpeg);
    expect(reports.single.skipReason, 'hdr');
    expect(reports.single.ffmpegParts, 5);
    expect(reports.single.joinedParts, 3);
  });

  test('joined pieces start where planned and the picture starts at 0',
      () async {
    // Without a duration the concat demuxer used each file's longest stream,
    // and a Media3 piece's sound runs past its picture, so the picture
    // started 33 ms late and moved later at each seam (sound 33-48 ms early
    // on a POCO M6 Pro).
    source = _meta(duration: 220.5, videoBitRate: 20000000, sizeBytes: 3);
    final batch = await segmenter(nativeCut: nativeCutter())(
        request(_facebookAndYouTube));
    expect(joinLists, hasLength(3));
    // Facebook part 2 is the pieces 73.5-110.25 and 110.25-147.
    expect(joinLists.first.split('\n'), [
      'ffconcat version 1.0',
      startsWith('file '),
      'duration 36.750000',
      startsWith('file '),
      'duration 36.750000',
      '',
    ]);
    for (final join in joins) {
      expect(
          join,
          containsAllInOrder(
              ['-c:v', 'copy', '-bsf:v', 'setts=ts=TS-STARTPTS']));
      // Only the sound's own range is cut: an output limit dropped the last
      // picture.
      expect(join.where((value) => value == '-t'), hasLength(1));
    }
    expect(batch.parts, hasLength(5));
    expect(reports.single.joinedParts, 3);
  });

  test('joins without sound cut nothing', () async {
    source = _meta(
        duration: 220.5,
        colorTransfer: 'arib-std-b67',
        sizeBytes: 3,
        hasAudio: false);
    final batch = await segmenter()(request(_facebookAndYouTube));
    expect(joins, hasLength(3));
    for (final join in joins) {
      expect(join, isNot(contains('-t')));
      expect(join, isNot(contains('-c:a')));
    }
    expect(batch.parts, hasLength(5));
    expect(reports.single.joinedParts, 3);
  });

  test('an FFmpeg part cut without HDR conversion is passed on', () async {
    source =
        _meta(duration: 220.5, colorTransfer: 'arib-std-b67', sizeBytes: 3);
    final inner = ffmpeg();
    final batch = await segmenter(
      nativeCut: nativeCutter(),
      ffmpegSegmenter: (request) async {
        final made = await inner(request);
        return ClipSegmentBatchResult(
            parts: made.parts,
            workingDirectory: made.workingDirectory,
            hdrToneMapSkipped: true);
      },
    )(request(_facebookAndYouTube));
    expect(batch.hdrToneMapSkipped, isTrue);
  });

  test('joins encode sound that is not AAC', () async {
    source = _meta(
        duration: 220.5,
        colorTransfer: 'arib-std-b67',
        sizeBytes: 3,
        audioCodec: 'mp3');
    await segmenter()(request(_facebookAndYouTube));
    expect(joins, isNotEmpty);
    for (final join in joins) {
      expect(join, containsAllInOrder(['-c:a', 'aac', '-b:a', '192k']));
    }
  });

  test('a join that fails its check is encoded directly instead', () async {
    final batch = await segmenter(
      joinedDuration: (arguments) => arguments.contains('73.500000')
          ? 70
          : double.parse(arguments[arguments.lastIndexOf('-t') + 1]),
    )(request(_facebookAndYouTube));

    expect(ffmpegCalls, hasLength(2));
    expect(ffmpegCalls.last.ranges.map((range) => range.index), [1]);
    expect(batch.parts[1].file.path, contains('ffmpeg-1'));
    expect(reports.single.joinedParts, 2);
    expect(reports.single.ffmpegParts, 5);
  });

  test('a part that cannot be copied is encoded on the hardware', () async {
    final batch = await segmenter(
      nativeCut: nativeCutter(),
      keyframes: _everySecond,
      // The copy of the part starting at 73 s comes out 2 s too long.
      joinedDuration: (arguments) =>
          double.parse(arguments[arguments.lastIndexOf('-t') + 1]) +
          (arguments.contains('73.000500') ? 2 : 0),
    )(request([
      for (final range in _facebookAndYouTube)
        _range(range.index, range.startSeconds, range.endSeconds,
            maximum: range.maximumDurationSeconds,
            snap: clipSplitKeyframeSnapSeconds),
    ]));

    expect(cuts.map((cut) => [cut.startMicroseconds, cut.endMicroseconds]), [
      [73000000, 147000000],
    ]);
    expect(batch.parts, hasLength(5));
    expect(ffmpegCalls, isEmpty);
    expect(reports.single.copyParts, 4);
    expect(reports.single.transcodeParts, 1);
    expect(reports.single.fallbackReason, 'check_failed');
  });

  test('a part whose picture does not match falls back to FFmpeg', () async {
    final batch = await segmenter(nativeCut: nativeCutter(), similarity: .2)(
        request(_facebookAndYouTube));

    // The first hardware piece failed the picture check, so FFmpeg made
    // every part, encoding the clip once.
    expect(cuts.map((cut) => cut.mode), [NativeClipCutMode.transcode]);
    expect(ffmpegCalls, hasLength(1));
    expect(ffmpegCalls.single.ranges, hasLength(4));
    expect(batch.parts, hasLength(5));
    expect(reports.single.fallbackReason, 'check_failed');
    expect(reports.single.ffmpegParts, 5);
    expect(
        Directory('${fixture.path}/work')
            .listSync()
            .whereType<File>()
            .where((file) => file.path.contains('clip-')),
        isEmpty);
  });

  test('a copied part that does not decode cleanly is not used', () async {
    final batch = await segmenter(
        nativeCut: nativeCutter(),
        keyframes: _everySecond,
        decodes: false)(request([
      _range(0, 0, 90, snap: 1),
      _range(1, 90, 180, snap: 1),
    ]));
    // Both copies fail their tail decode; both parts are encoded instead.
    expect(cuts.map((cut) => cut.mode),
        [NativeClipCutMode.transcode, NativeClipCutMode.transcode]);
    expect(batch.parts, hasLength(2));
    expect(reports.single.copyParts, 0);
    expect(reports.single.fallbackReason, 'check_failed');
  });

  test('a phone without the native engine uses FFmpeg', () async {
    final batch = await segmenter(
      nativeCut: nativeCutter(fail: (_) => NativeClipCutResult.unavailable),
    )(request([_range(0, 0, 90), _range(1, 90, 180)]));
    expect(ffmpegCalls, hasLength(1));
    expect(batch.parts, hasLength(2));
    expect(reports.single.fallbackReason, 'unavailable');
  });

  test('iOS encodes overlapping plans once with FFmpeg', () async {
    final batch = await segmenter(isAndroid: false, isIOS: true)(
        request(_facebookAndYouTube));
    expect(cuts, isEmpty);
    expect(ffmpegCalls.single.ranges, hasLength(4));
    expect(batch.parts, hasLength(5));
    expect(reports.single.skipReason, 'not_android');
  });

  group('trims at send time', () {
    ClipSegmentRequest trim(List<ClipSegmentRange> ranges,
            {ClipSegmentPartCheck? accepts}) =>
        ClipSegmentRequest(
          inputFile: input,
          fileName: 'original.mp4',
          ranges: ranges,
          copyAtSourceRate: true,
          indexAtFront: true,
          acceptsFastPart: accepts,
        );

    List<List<String>> copies() => [
          for (final command in joins)
            if (!command.contains('concat')) command
        ];

    test('a part from a keyframe is copied with its index at the front',
        () async {
      final batch = await segmenter(
          nativeCut: nativeCutter(),
          keyframes: _everySecond)(trim([_range(0, 0, 179.5)]));

      expect(cuts, isEmpty);
      expect(ffmpegCalls, isEmpty);
      final copy = copies().single;
      expect(copy, containsAllInOrder(['-c', 'copy']));
      expect(copy, containsAllInOrder(['-movflags', '+faststart']));
      expect(copy.last, batch.parts.single.file.path);
      // The range stays exact: a trim never moves a cut point.
      expect(batch.parts.single.startSeconds, 0);
      expect(batch.parts.single.endSeconds, 179.5);
      expect(reports.single.copyParts, 1);
    });

    test('a source over the split encode rate is still copied', () async {
      // A 20 Mbps phone recording: a split encodes it at 8 Mbps instead.
      source = _meta(duration: 220.5, videoBitRate: 20000000, sizeBytes: 3);
      await segmenter(nativeCut: nativeCutter(), keyframes: _everySecond)(
          trim([_range(0, 0, 179.5)]));
      expect(cuts, isEmpty);
      expect(reports.single.copyParts, 1);
      expect(reports.single.skipReason, 'none');
    });

    test("a source over Instagram's hard limit is not copied", () async {
      source = _meta(duration: 220.5, videoBitRate: 30000000, sizeBytes: 3);
      await segmenter(
          nativeCut: nativeCutter(),
          keyframes: _everySecond,
          indexAtFront: (_) async => true)(trim([_range(0, 0, 179.5)]));
      expect(copies(), isEmpty);
      expect(cuts.single.mode, NativeClipCutMode.transcode);
      expect(reports.single.skipReason, 'copy_bitrate');
    });

    test('a part that may not be copied is made on the hardware', () async {
      final batch = await segmenter(
          nativeCut: nativeCutter(),
          keyframes: _everySecond,
          indexAtFront: (_) async =>
              true)(trim([_range(0, 0, 89.5, copy: false)]));
      expect(copies(), isEmpty);
      expect(cuts.single.mode, NativeClipCutMode.transcode);
      expect(batch.parts.single.endSeconds, 89.5);
      expect(reports.single.transcodeParts, 1);
    });

    test(
        'a part that may not be made on the hardware is encoded on its own by '
        'FFmpeg', () async {
      source = _meta(duration: 700, sizeBytes: 3);
      final batch = await segmenter(
          nativeCut: nativeCutter(), indexAtFront: (_) async => true)(trim([
        _range(0, 0, 599.5, copy: false, hardware: false),
        _range(1, 0, 179.5, copy: false),
      ]));

      // Only the part that may use the hardware does.
      expect(cuts.map((cut) => [cut.startMicroseconds, cut.endMicroseconds]), [
        [0, 179500000]
      ]);
      expect(ffmpegCalls.single.ranges.map((range) => range.index), [0]);
      expect(joinLists, isEmpty);
      expect(batch.parts.map((part) => part.index), [0, 1]);
      expect(reports.single.transcodeParts, 1);
      expect(reports.single.ffmpegParts, 1);
    });

    test(
        "parts that reach FFmpeg are not joined from pieces when one must be "
        "FFmpeg's own", () async {
      source = _meta(duration: 700, colorTransfer: 'smpte2084', sizeBytes: 3);
      await segmenter(nativeCut: nativeCutter())(trim([
        _range(0, 0, 599.5, copy: false, hardware: false),
        _range(1, 0, 179.5),
      ]));
      expect(cuts, isEmpty);
      expect(
          ffmpegCalls.single.ranges
              .map((range) => [range.startSeconds, range.endSeconds]),
          [
            [0, 599.5],
            [0, 179.5]
          ]);
      expect(joinLists, isEmpty);
    });

    test('a fast part its channels cannot use is made by the next engine',
        () async {
      final asked = <(int, double)>[];
      final batch = await segmenter(
          nativeCut: nativeCutter(),
          keyframes: _everySecond,
          indexAtFront: (_) async =>
              true)(trim([_range(0, 0, 89.5)], accepts: (range, part) {
        asked.add((range.index, part.durationSeconds!));
        return false;
      }));

      // The copy and the hardware part were both asked about and refused;
      // FFmpeg's part is used as it is.
      expect(asked, [(0, 89.5), (0, 89.5)]);
      expect(copies(), hasLength(1));
      expect(cuts.single.mode, NativeClipCutMode.transcode);
      expect(ffmpegCalls.single.ranges.single.index, 0);
      expect(batch.parts.single.file.path, contains('ffmpeg-'));
      expect(File(copies().single.last).existsSync(), isFalse);
      expect(File(cuts.single.outputPath).existsSync(), isFalse);
      expect(reports.single.copyParts, 0);
      expect(reports.single.transcodeParts, 0);
      expect(reports.single.ffmpegParts, 1);
      expect(reports.single.fallbackReason, 'not_accepted');
    });

    test('a fast part its channels can use is kept', () async {
      final batch = await segmenter(
              nativeCut: nativeCutter(), keyframes: _everySecond)(
          trim([_range(0, 0, 89.5)], accepts: (range, part) => part.fps == 30));
      expect(ffmpegCalls, isEmpty);
      expect(batch.parts.single.file.path, copies().single.last);
    });

    test('a hardware part gets its index moved to the front', () async {
      final checked = <String>[];
      final batch = await segmenter(
          nativeCut: nativeCutter(),
          indexAtFront: (path) async {
            checked.add(path);
            return false;
          })(trim([_range(0, 0, 89.5)]));

      expect(checked, [cuts.single.outputPath]);
      final move = moves.single;
      expect(move, containsAllInOrder(['-c', 'copy']));
      expect(move, containsAllInOrder(['-movflags', '+faststart']));
      expect(move[move.indexOf('-i') + 1], cuts.single.outputPath);
      expect(batch.parts.single.file.path, cuts.single.outputPath);
      expect(batch.parts.single.file.existsSync(), isTrue);
      expect(File(move.last).existsSync(), isFalse);
      expect(reports.single.transcodeParts, 1);
    });

    test('a hardware part with its index at the front is kept as it is',
        () async {
      await segmenter(
          nativeCut: nativeCutter(),
          indexAtFront: (_) async => true)(trim([_range(0, 0, 89.5)]));
      expect(moves, isEmpty);
      expect(reports.single.transcodeParts, 1);
    });

    test('joined hardware parts are written with the index at the front',
        () async {
      await segmenter(
          nativeCut: nativeCutter(), indexAtFront: (_) async => true)(trim([
        _range(0, 0, 89.5),
        _range(1, 0, 179.5),
      ]));
      final join = joins.where((command) => command.contains('concat')).single;
      expect(join, containsAllInOrder(['-movflags', '+faststart']));
    });

    test('a split part never has its index moved', () async {
      final checked = <String>[];
      await segmenter(
          nativeCut: nativeCutter(),
          indexAtFront: (path) async {
            checked.add(path);
            return false;
          })(request(_facebookAndYouTube));
      expect(checked, isEmpty);
      expect(moves, isEmpty);
      for (final command in joins) {
        expect(command, isNot(contains('+faststart')));
      }
    });
  });

  group('index at the front', () {
    List<int> box(String type, int size) => [
          size >> 24 & 255,
          size >> 16 & 255,
          size >> 8 & 255,
          size & 255,
          ...type.codeUnits,
          ...List<int>.filled(size - 8, 0),
        ];

    Future<bool> read(List<int> bytes) {
      final file = File('${fixture.path}/boxes.mp4')..writeAsBytesSync(bytes);
      return mp4IndexAtFront(file.path);
    }

    test('moov before mdat is at the front', () async {
      expect(
          await read(
              [...box('ftyp', 24), ...box('moov', 40), ...box('mdat', 16)]),
          isTrue);
    });

    test('mdat before moov is not', () async {
      expect(
          await read([
            ...box('ftyp', 24),
            ...box('free', 16),
            ...box('mdat', 16),
            ...box('moov', 40),
          ]),
          isFalse);
    });

    test('a box with a 64-bit size is skipped by that size', () async {
      final large = [
        ...[0, 0, 0, 1],
        ...'free'.codeUnits,
        ...[0, 0, 0, 0, 0, 0, 0, 24],
        ...List<int>.filled(8, 0),
      ];
      expect(await read([...box('ftyp', 24), ...large, ...box('moov', 16)]),
          isTrue);
    });

    test('an unreadable or missing file is not', () async {
      expect(await read([4, 3, 2, 1]), isFalse);
      // A box that runs to the end of the file hides what follows.
      expect(await read([...box('ftyp', 24), 0, 0, 0, 0, ...'free'.codeUnits]),
          isFalse);
      expect(await mp4IndexAtFront('${fixture.path}/missing.mp4'), isFalse);
    });
  });

  test('cancelling during a native part stops and removes the work', () async {
    var cancelled = false;
    final future =
        segmenter(nativeCut: nativeCutter(delay: const Duration(seconds: 2)))(
            request(_facebookAndYouTube, isCancelled: () => cancelled));
    await Future<void>.delayed(const Duration(milliseconds: 30));
    cancelled = true;
    await expectLater(
        future,
        throwsA(isA<ClipSegmentException>()
            .having((error) => error.isCancelled, 'isCancelled', isTrue)));
    expect(ffmpegCalls, isEmpty);
    expect(reports, isEmpty);
    expect(Directory('${fixture.path}/work').existsSync(), isFalse);
  });

  test('invalid ranges fail with the split message before any work', () async {
    await expectLater(
        segmenter(nativeCut: nativeCutter())(request([_range(0, 200, 230)])),
        throwsA(isA<ClipSegmentException>()));
    expect(cuts, isEmpty);
    expect(ffmpegCalls, isEmpty);
  });

  test('an FFmpeg failure is reported and passed on', () async {
    source = _meta(duration: 220.5, colorTransfer: 'smpte2084', sizeBytes: 3);
    await expectLater(
        segmenter(
          nativeCut: nativeCutter(),
          ffmpegSegmenter: (_) async => throw const ClipSegmentException(
              'แบ่งคลิปไม่สำเร็จ กรุณาลองอีกครั้ง'),
        )(request(_facebookAndYouTube)),
        throwsA(isA<ClipSegmentException>()));
    expect(reports.single.succeeded, isFalse);
    expect(Directory('${fixture.path}/work').existsSync(), isFalse);
  });

  test('frames are counted from the file start inside the window', () {
    const csv = '0.016667,K__\n0.033333,___\n0.050000,___\n1.990000,___\n'
        '2.010000,___\n0.016667\n';
    // Start time 0.016667: the frames sit at 0, 0.0167, 0.0333, 1.9733 and
    // 1.9933 s; the window [0, 2) holds all five.
    expect(countClipFrames(csv, start: 0, seconds: 2), 5);
    expect(countClipFrames(csv, start: 0, seconds: 1), 3);
    expect(countClipFrames('', start: 0, seconds: 2), 0);
  });
}
