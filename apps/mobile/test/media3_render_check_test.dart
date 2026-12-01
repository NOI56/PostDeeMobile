import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/clip_segmenter.dart'
    show ClipSegmentTask;
import 'package:postdee_mobile/features/uploader/media3_render_check.dart';
import 'package:postdee_mobile/features/uploader/native_media_render.dart';

/// FFprobe's JSON for an output.
String _probeJson({
  int width = 1080,
  int height = 1920,
  String averageRate = '30/1',
  String realRate = '30/1',
  double duration = 10,
  String videoCodec = 'h264',
  String? colorTransfer,
  int audioStreams = 1,
  String audioCodec = 'aac',
  int sampleRate = 48000,
  int channels = 2,
  double videoStart = 0,
  double audioStart = 0,
  int videoBitRate = 6000000,
  String container = 'mov,mp4,m4a,3gp,3g2,mj2',
}) =>
    jsonEncode({
      'streams': [
        {
          'codec_type': 'video',
          'codec_name': videoCodec,
          'width': width,
          'height': height,
          'avg_frame_rate': averageRate,
          'r_frame_rate': realRate,
          'duration': '$duration',
          'start_time': '$videoStart',
          'bit_rate': '$videoBitRate',
          if (colorTransfer != null) 'color_transfer': colorTransfer,
        },
        for (var index = 0; index < audioStreams; index++)
          {
            'codec_type': 'audio',
            'codec_name': audioCodec,
            'sample_rate': '$sampleRate',
            'channels': channels,
            'start_time': '$audioStart',
            'bit_rate': '192000',
          },
      ],
      'format': {
        'format_name': container,
        'duration': '$duration',
        'bit_rate': '6200000',
      },
    });

/// A native renderer that writes the output and answers as told.
class _FakeNative {
  _FakeNative({
    this.result = const MediaRenderResult(
        ok: true, videoEncoder: 'c2.test.avc.encoder', frames: 300),
    this.answers = true,
    this.progress = const [.2, .5, .9],
  });

  final MediaRenderResult result;

  /// False: the render never answers until it is cancelled.
  final bool answers;
  final List<double?> progress;
  MediaRenderRequest? request;
  var cancels = 0;
  var progressReads = 0;
  final _answer = Completer<MediaRenderResult>();

  Future<MediaRenderTask> call(MediaRenderRequest request) async {
    this.request = request;
    // Partial or finished, the file exists while the render runs.
    File(request.outputPath).writeAsBytesSync([0, 0, 0, 1]);
    if (answers) {
      scheduleMicrotask(() {
        if (!_answer.isCompleted) _answer.complete(result);
      });
    }
    return MediaRenderTask(
      task: ClipSegmentTask(
        result: _answer.future,
        cancel: () async {
          cancels++;
          // MediaRenderer.kt deletes its partial file and answers once.
          final file = File(request.outputPath);
          if (file.existsSync()) file.deleteSync();
          if (!_answer.isCompleted) {
            _answer.complete(
                const MediaRenderResult(ok: false, error: 'cancelled'));
          }
        },
      ),
      progress: () async {
        final value = progress.isEmpty
            ? null
            : progress[progressReads.clamp(0, progress.length - 1)];
        progressReads++;
        return value;
      },
    );
  }
}

/// FFmpeg and FFprobe stand-ins that record every call.
class _FakeTools {
  _FakeTools({
    String? probe,
    this.probeAfterConform,
    this.decodedFrames = 60,
    this.conformSucceeds = true,
    this.tailDecodes = true,
    this.similarity = .93,
    this.regionSimilarity = .9,
    this.onConform,
  }) : probe = probe ?? _probeJson();

  final String probe;
  final String? probeAfterConform;
  final int? decodedFrames;
  final bool conformSucceeds;
  final bool tailDecodes;
  final double? similarity;
  final double? regionSimilarity;
  final void Function()? onConform;
  final ffmpegCalls = <List<String>>[];
  final ffprobeCalls = <List<String>>[];
  var conformed = false;

  ClipSegmentTask<Media3ToolRun> _done(Media3ToolRun run) =>
      ClipSegmentTask(result: Future.value(run), cancel: () async {});

  Future<ClipSegmentTask<Media3ToolRun>> ffmpeg(List<String> arguments) async {
    ffmpegCalls.add(arguments);
    if (arguments.contains('+faststart')) {
      onConform?.call();
      if (!conformSucceeds) {
        return _done(const Media3ToolRun(succeeded: false));
      }
      final input = arguments[arguments.indexOf('-i') + 1];
      File(input).copySync(arguments.last);
      conformed = true;
      return _done(const Media3ToolRun(succeeded: true));
    }
    if (arguments.contains('-xerror')) {
      return _done(Media3ToolRun(succeeded: tailDecodes));
    }
    final graph = arguments[arguments.indexOf('-filter_complex') + 1];
    final value = graph.contains(',crop=') ? regionSimilarity : similarity;
    return _done(Media3ToolRun(
      succeeded: value != null,
      output: value == null
          ? ''
          : '[Parsed_ssim_4 @ 0x1] SSIM Y:0.95 U:0.97 V:0.97 '
              'All:$value (12.0)',
    ));
  }

  Future<ClipSegmentTask<Media3ToolRun>> ffprobe(List<String> arguments) async {
    ffprobeCalls.add(arguments);
    if (arguments.contains('-count_frames')) {
      return _done(Media3ToolRun(
          succeeded: decodedFrames != null, output: '$decodedFrames\n'));
    }
    return _done(Media3ToolRun(
      succeeded: true,
      output: conformed ? (probeAfterConform ?? probe) : probe,
    ));
  }
}

void main() {
  late Directory work;
  late String outputPath;
  final reports = <Media3RenderReport>[];
  final kept = <String>[];

  setUp(() {
    work = Directory.systemTemp.createTempSync('media3_check_test_');
    outputPath = '${work.path}${Platform.pathSeparator}render.mp4';
    reports.clear();
    kept.clear();
  });
  tearDown(() {
    if (work.existsSync()) work.deleteSync(recursive: true);
  });

  MediaRenderRequest request({
    MediaRenderOverlay? overlay,
    int? canvasWidth,
    int? canvasHeight,
    int width = 1080,
    int height = 1920,
  }) =>
      MediaRenderRequest(
        id: 'render-1',
        outputPath: outputPath,
        items: [
          MediaRenderItem(
            inputPath: '${work.path}${Platform.pathSeparator}source.mp4',
            startMicroseconds: 0,
            endMicroseconds: 10000000,
          ),
        ],
        fit: MediaRenderFit.stretch,
        width: width,
        height: height,
        canvasWidth: canvasWidth,
        canvasHeight: canvasHeight,
        frameRate: 30,
        videoBitsPerSecond: 6000000,
        audio: const MediaRenderAudio(mode: MediaRenderAudioMode.aac),
        overlay: overlay,
      );

  Media3RenderExpectation expectation({
    bool hasAudio = true,
    int? audioSampleRate,
    int? audioChannels,
    int? maxVideoBitsPerSecond,
    int? maxSizeBytes,
    List<Media3ReferenceFrame> references = const [],
  }) =>
      Media3RenderExpectation(
        width: 1080,
        height: 1920,
        frameRate: 30,
        durationSeconds: 10,
        hasAudio: hasAudio,
        audioSampleRate: audioSampleRate,
        audioChannels: audioChannels,
        maxVideoBitsPerSecond: maxVideoBitsPerSecond,
        maxSizeBytes: maxSizeBytes,
        references: references,
      );

  Media3RenderChecker checker(_FakeNative native, _FakeTools tools,
          {Duration stallTimeout = const Duration(seconds: 30)}) =>
      Media3RenderChecker(
        render: native.call,
        ffmpeg: tools.ffmpeg,
        ffprobe: tools.ffprobe,
        keepRejected: (file, label) async => kept.add(label),
        onReport: reports.add,
        progressPollInterval: const Duration(milliseconds: 5),
        cancellationPollInterval: const Duration(milliseconds: 5),
        stallTimeout: stallTimeout,
        cancelTimeout: const Duration(milliseconds: 200),
      );

  final reference = Media3ReferenceFrame(
    sourcePath: '/clips/source.mp4',
    sourceSeconds: 1.5,
    ffmpegVideoFilter: 'fps=30,scale=1080:1920,setsar=1',
    outputSeconds: 1.5,
    region: (808, 1819, 240, 69),
  );

  group('success', () {
    test('a good render is conformed, checked and returned', () async {
      final native = _FakeNative();
      final tools = _FakeTools();
      final progress = <double>[];

      final outcome = await checker(native, tools)(
        request(),
        expectation(
            audioSampleRate: 48000,
            audioChannels: 2,
            maxVideoBitsPerSecond: 8000000,
            maxSizeBytes: 1 << 30,
            references: [reference]),
        onProgress: progress.add,
        timeout: const Duration(seconds: 10),
      );

      expect(outcome.failure, isNull);
      expect(outcome.cancelled, isFalse);
      expect(outcome.file!.path, outputPath);
      expect(outcome.file!.existsSync(), isTrue);
      expect(outcome.native!.videoEncoder, 'c2.test.avc.encoder');
      expect(outcome.succeeded, isTrue);
      expect(File('$outputPath.conform.mp4').existsSync(), isFalse);
      // The stream-copy pass, exactly.
      expect(tools.ffmpegCalls.first, [
        '-y',
        '-hide_banner',
        '-nostats',
        '-v',
        'error',
        '-i',
        outputPath,
        '-map',
        '0',
        '-c',
        'copy',
        '-movflags',
        '+faststart',
        '$outputPath.conform.mp4',
      ]);
      // Tail decode, then the frame and its region by SSIM.
      expect(tools.ffmpegCalls[1], contains('-xerror'));
      expect(tools.ffmpegCalls, hasLength(4));
      // The first two seconds are counted from the video stream alone.
      expect(tools.ffprobeCalls.where((call) => call.contains('-count_frames')),
          everyElement(containsAllInOrder(['-select_streams', 'v:0'])));
      expect(progress, isNotEmpty);
      for (var index = 1; index < progress.length; index++) {
        expect(progress[index], greaterThan(progress[index - 1]));
      }
      expect(progress.last, 1.0);
      expect(reports.single.outcome, 'ok');
      expect(reports.single.renderKind, 'publish');
      expect(reports.single.failure, isNull);
      expect(reports.single.diagnostics.join('\n'), isNot(contains(work.path)));
      expect(kept, isEmpty);
    });

    test('without a time limit the publish render budget applies', () async {
      final outcome =
          await checker(_FakeNative(), _FakeTools())(request(), expectation());

      expect(outcome.succeeded, isTrue);
    });
  });

  group('stopping', () {
    test('a render that never answers times out and leaves no file', () async {
      final native = _FakeNative(answers: false, progress: [.1, .2, .3, .4]);

      final outcome = await checker(native, _FakeTools())(
        request(),
        expectation(),
        timeout: const Duration(milliseconds: 150),
      );

      expect(outcome.failure, 'timeout');
      expect(outcome.cancelled, isFalse);
      expect(outcome.file, isNull);
      expect(native.cancels, 1);
      expect(File(outputPath).existsSync(), isFalse);
      expect(reports.single.outcome, 'failed');
    });

    test('a render whose progress stops is stalled', () async {
      final native = _FakeNative(answers: false, progress: [.3]);

      final outcome = await checker(native, _FakeTools(),
              stallTimeout: const Duration(milliseconds: 60))(
          request(), expectation(),
          timeout: const Duration(seconds: 10));

      expect(outcome.failure, 'stalled');
      expect(native.cancels, 1);
      expect(File(outputPath).existsSync(), isFalse);
    });

    test('before any progress the stall limit is longer', () async {
      final native = _FakeNative(answers: false, progress: const []);
      final clock = Stopwatch()..start();

      final outcome = await checker(native, _FakeTools(),
              stallTimeout: const Duration(milliseconds: 60))(
          request(), expectation(),
          timeout: const Duration(seconds: 10));

      expect(outcome.failure, 'stalled');
      expect(clock.elapsedMilliseconds, greaterThanOrEqualTo(180));
    });

    test('a cancel stops the native render, deletes and reports cancelled',
        () async {
      final native = _FakeNative(answers: false);
      var cancelled = false;
      Timer(const Duration(milliseconds: 40), () => cancelled = true);

      final outcome = await checker(native, _FakeTools())(
        request(),
        expectation(),
        isCancelled: () => cancelled,
        timeout: const Duration(seconds: 10),
      );

      expect(outcome.cancelled, isTrue);
      expect(outcome.failure, isNull);
      expect(outcome.file, isNull);
      expect(native.cancels, 1);
      expect(File(outputPath).existsSync(), isFalse);
      expect(reports.single.outcome, 'cancelled');
    });

    test('a cancel during the checks deletes the file and is no failure',
        () async {
      var cancelled = false;
      final tools = _FakeTools(onConform: () => cancelled = true);

      final outcome = await checker(_FakeNative(), tools)(
        request(),
        expectation(references: [reference]),
        isCancelled: () => cancelled,
      );

      expect(outcome.cancelled, isTrue);
      expect(outcome.failure, isNull);
      expect(File(outputPath).existsSync(), isFalse);
      expect(File('$outputPath.conform.mp4').existsSync(), isFalse);
      expect(kept, isEmpty);
    });

    test('an already cancelled render never starts', () async {
      final native = _FakeNative();

      final outcome = await checker(native, _FakeTools())(
          request(), expectation(),
          isCancelled: () => true);

      expect(outcome.cancelled, isTrue);
      expect(native.request, isNull);
    });
  });

  group('native failures', () {
    for (final (code, failure) in [
      ('unavailable', 'unavailable'),
      ('unsupported_hdr', 'unsupported_hdr'),
      ('unsupported_format', 'unsupported_format'),
      ('bad_args', 'native_error'),
      ('ERROR_CODE_ENCODER_INIT_FAILED', 'native_error'),
      ('cancelled', 'native_error'),
    ]) {
      test('$code becomes $failure', () async {
        final outcome = await checker(
            _FakeNative(result: MediaRenderResult(ok: false, error: code)),
            _FakeTools())(request(), expectation());

        expect(outcome.failure, failure);
        expect(outcome.cancelled, isFalse);
        expect(outcome.native!.error, code);
        expect(File(outputPath).existsSync(), isFalse);
        expect(reports.single.nativeError, code);
      });
    }

    test('a native cancel after the seller cancelled is a cancel', () async {
      final native = _FakeNative(
          result: const MediaRenderResult(ok: false, error: 'cancelled'));

      // The seller cancels once the render has started; the native answer
      // (cancelled) arrives before the cancel poll sees it.
      final outcome = await checker(native, _FakeTools())(
          request(), expectation(),
          isCancelled: () => native.request != null);

      expect(outcome.cancelled, isTrue);
      expect(outcome.failure, isNull);
    });

    test('a renderer that throws on start is a native error', () async {
      final checker = Media3RenderChecker(
        render: (_) async => throw StateError('no engine'),
        ffmpeg: _FakeTools().ffmpeg,
        ffprobe: _FakeTools().ffprobe,
        onReport: reports.add,
      );

      final outcome = await checker(request(), expectation());

      expect(outcome.failure, 'native_error');
    });
  });

  group('checks', () {
    Future<Media3RenderOutcome> run(_FakeTools tools,
            {Media3RenderExpectation? expect}) =>
        checker(_FakeNative(), tools)(
            request(), expect ?? expectation(references: [reference]));

    test('a failed stream copy is conform_failed', () async {
      final outcome = await run(_FakeTools(conformSucceeds: false));

      expect(outcome.failure, 'conform_failed');
      expect(File(outputPath).existsSync(), isFalse);
      expect(File('$outputPath.conform.mp4').existsSync(), isFalse);
      expect(kept, ['publish-conform_failed']);
    });

    test('a stream copy that loses a stream is conform_failed', () async {
      final outcome =
          await run(_FakeTools(probeAfterConform: _probeJson(audioStreams: 0)));

      expect(outcome.failure, 'conform_failed');
    });

    final rejections = <String, (_FakeTools, Media3RenderExpectation?)>{
      'check_codec (HEVC)': (
        _FakeTools(probe: _probeJson(videoCodec: 'hevc')),
        null
      ),
      'check_codec (not MP4)': (
        _FakeTools(probe: _probeJson(container: 'matroska,webm')),
        null
      ),
      'check_hdr': (
        _FakeTools(probe: _probeJson(colorTransfer: 'smpte2084')),
        null
      ),
      'check_size': (_FakeTools(probe: _probeJson(width: 1088)), null),
      'check_rate (average)': (
        _FakeTools(probe: _probeJson(averageRate: '2997/100')),
        null
      ),
      'check_rate (stream)': (
        _FakeTools(probe: _probeJson(realRate: '30030/1000')),
        null
      ),
      'check_frames (too few)': (_FakeTools(decodedFrames: 57), null),
      'check_frames (too many)': (_FakeTools(decodedFrames: 63), null),
      'check_frames (unreadable)': (_FakeTools(decodedFrames: null), null),
      'check_duration': (_FakeTools(probe: _probeJson(duration: 10.3)), null),
      'check_audio (missing)': (
        _FakeTools(probe: _probeJson(audioStreams: 0)),
        null
      ),
      'check_audio (unexpected)': (_FakeTools(), expectation(hasAudio: false)),
      'check_audio (codec)': (
        _FakeTools(probe: _probeJson(audioCodec: 'mp3')),
        null
      ),
      'check_audio (two tracks)': (
        _FakeTools(probe: _probeJson(audioStreams: 2)),
        null
      ),
      'check_audio (sample rate)': (
        _FakeTools(probe: _probeJson(sampleRate: 44100)),
        expectation(audioSampleRate: 48000)
      ),
      'check_audio (channels)': (
        _FakeTools(probe: _probeJson(channels: 1)),
        expectation(audioChannels: 2)
      ),
      'check_sync': (_FakeTools(probe: _probeJson(audioStart: .05)), null),
      'check_bitrate': (
        _FakeTools(),
        expectation(maxVideoBitsPerSecond: 5000000)
      ),
      'check_bytes': (_FakeTools(), expectation(maxSizeBytes: 2)),
      'check_decode': (_FakeTools(tailDecodes: false), null),
      'check_similarity (frame)': (_FakeTools(similarity: .41), null),
      'check_similarity (region)': (_FakeTools(regionSimilarity: .3), null),
      'check_similarity (unreadable)': (_FakeTools(similarity: null), null),
    };
    for (final MapEntry(key: name, value: (tools, expected))
        in rejections.entries) {
      test('$name rejects and deletes the file', () async {
        final outcome = await run(tools, expect: expected);

        expect(outcome.failure, name.split(' ').first);
        expect(outcome.file, isNull);
        expect(outcome.cancelled, isFalse);
        expect(File(outputPath).existsSync(), isFalse);
        expect(File('$outputPath.conform.mp4').existsSync(), isFalse);
        expect(kept, ['publish-${name.split(' ').first}']);
        expect(reports.single.outcome, 'failed');
        expect(reports.single.failure, name.split(' ').first);
      });
    }

    test('sound within one frame of the picture is in sync', () async {
      final outcome = await run(_FakeTools(probe: _probeJson(audioStart: .03)));

      expect(outcome.succeeded, isTrue);
    });

    test('a silent expected output with no sound passes', () async {
      final outcome = await run(_FakeTools(probe: _probeJson(audioStreams: 0)),
          expect: expectation(hasAudio: false));

      expect(outcome.succeeded, isTrue);
    });

    test('a native success without a file is a native error', () async {
      final native = _FakeNative();
      final outcome = await Media3RenderChecker(
        render: (request) async {
          final task = await native(request);
          File(request.outputPath).deleteSync();
          return task;
        },
        ffmpeg: _FakeTools().ffmpeg,
        ffprobe: _FakeTools().ffprobe,
        onReport: reports.add,
      )(request(), expectation());

      expect(outcome.failure, 'native_error');
    });
  });

  group('reference frames', () {
    test('the source is seeked, filtered and compared at 256x256', () {
      final arguments = media3SimilarityArguments(
          request: request(), reference: reference, outputPath: outputPath);

      expect(arguments, [
        '-hide_banner',
        '-nostats',
        '-v',
        'info',
        '-ss',
        '1.500000',
        '-i',
        '/clips/source.mp4',
        '-ss',
        '1.500000',
        '-i',
        outputPath,
        '-filter_complex',
        ('[0:v:0]fps=30,scale=1080:1920,setsar=1,setpts=PTS-STARTPTS,'
            'scale=256:256:flags=bilinear,format=yuv420p,setsar=1[ref];'
            '[1:v:0]setpts=PTS-STARTPTS,'
            'scale=256:256:flags=bilinear,format=yuv420p,setsar=1[out];'
            '[ref][out]ssim'),
        '-frames:v',
        '1',
        '-an',
        '-f',
        'null',
        '-',
      ]);
    });

    test('the watermark logo is drawn on the reference like today', () {
      final arguments = media3SimilarityArguments(
        request: request(
            overlay: const MediaRenderOverlay(
                pngPath: '/work/logo.png',
                widthPx: 240,
                marginRightPx: 32,
                marginBottomPx: 32,
                alpha: .72)),
        reference: reference,
        outputPath: outputPath,
        region: (808, 1819, 240, 69),
      );

      expect(arguments.sublist(12, 14), ['-i', '/work/logo.png']);
      final graph = arguments[arguments.indexOf('-filter_complex') + 1];
      expect(
          graph,
          '[2:v]scale=240:-1,format=rgba,colorchannelmixer=aa=0.72[wm];'
          '[0:v:0]fps=30,scale=1080:1920,setsar=1,setpts=PTS-STARTPTS[base];'
          '[base][wm]overlay=x=1048-w:y=1888-h:format=auto,format=yuv420p,'
          'crop=240:69:808:1819,'
          'scale=256:256:flags=bilinear,format=yuv420p,setsar=1[ref];'
          '[1:v:0]setpts=PTS-STARTPTS,crop=240:69:808:1819,'
          'scale=256:256:flags=bilinear,format=yuv420p,setsar=1[out];'
          '[ref][out]ssim');
    });

    test('a logo on a canvas sits at the picture corner', () {
      final arguments = media3SimilarityArguments(
        request: request(
            width: 1080,
            height: 810,
            canvasWidth: 1080,
            canvasHeight: 1920,
            overlay: const MediaRenderOverlay(
                pngPath: '/work/logo.png',
                widthPx: 240,
                marginRightPx: 32,
                marginBottomPx: 32,
                alpha: .72)),
        reference: const Media3ReferenceFrame(
            sourcePath: '/clips/source.mp4',
            sourceSeconds: 0,
            ffmpegVideoFilter: '',
            outputSeconds: 0),
        outputPath: outputPath,
      );

      final graph = arguments[arguments.indexOf('-filter_complex') + 1];
      // The picture sits at y 554 (FFmpeg pad, rounded down to even).
      expect(graph, contains('overlay=x=1048-w:y=1332-h'));
      expect(graph, contains('[0:v:0]setpts=PTS-STARTPTS[base]'));
    });

    test('canvas offsets round down to even like FFmpeg pad', () {
      expect(media3CanvasOffset(810, 1920), 554);
      expect(media3CanvasOffset(608, 1920), 656);
      expect(media3CanvasOffset(1080, 1080), 0);
      expect(media3CanvasOffset(1200, 1080), 0);
    });
  });

  test('render kinds come from the request shape', () {
    expect(media3RenderKind(request()), 'publish');
    expect(
        media3RenderKind(request(
            overlay: const MediaRenderOverlay(
                pngPath: '/l.png',
                widthPx: 240,
                marginRightPx: 32,
                marginBottomPx: 32,
                alpha: .72))),
        'watermark');
    expect(media3RenderKind(request(canvasWidth: 1080, canvasHeight: 1920)),
        'portrait');
    expect(
        media3RenderKind(MediaRenderRequest(
          id: 'x',
          outputPath: outputPath,
          items: const [
            MediaRenderItem(
                inputPath: '/a.mp4', startMicroseconds: 0, endMicroseconds: 1),
            MediaRenderItem(
                inputPath: '/b.mp4', startMicroseconds: 0, endMicroseconds: 1),
          ],
          fit: MediaRenderFit.fit,
          width: 1080,
          height: 1920,
          frameRate: 30,
          videoBitsPerSecond: 6000000,
          audio: MediaRenderAudio.none,
        )),
        'clip_edit');
  });
}
