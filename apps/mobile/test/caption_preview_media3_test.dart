import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_preview_media3.dart';
import 'package:postdee_mobile/features/uploader/clip_segmenter.dart';
import 'package:postdee_mobile/features/uploader/native_media_render.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';

const _capabilities =
    MediaRenderCapabilities(version: 1, constantFrameRate: true, overlay: true);

PublishMediaMetadata _media({
  double? duration = 60,
  int? width = 1080,
  int? height = 1920,
  bool hasVideo = true,
  bool hasAudio = true,
  double? pixelAspectRatio,
}) =>
    PublishMediaMetadata(
      durationSeconds: duration,
      width: width,
      height: height,
      sizeBytes: 1000,
      hasVideo: hasVideo,
      hasAudio: hasAudio,
      pixelAspectRatio: pixelAspectRatio,
    );

void main() {
  late Directory folder;
  late File source;
  late File output;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('caption-preview-media3');
    source = File('${folder.path}/source.mp4')..writeAsBytesSync([1, 2, 3]);
    output = File('${folder.path}/preview.mp4');
  });

  tearDown(() async {
    if (await folder.exists()) await folder.delete(recursive: true);
  });

  group('captionPreviewSize', () {
    test('keeps the short side at 480 and the shape, with even sides', () {
      expect(captionPreviewSize(1080, 1920), (width: 480, height: 854));
      expect(captionPreviewSize(1920, 1080), (width: 854, height: 480));
      expect(captionPreviewSize(720, 720), (width: 480, height: 480));
      // Small clips are scaled up, as FFmpeg's filter does.
      expect(captionPreviewSize(360, 640), (width: 480, height: 854));
    });

    test('is null for an unknown or unusable size', () {
      expect(captionPreviewSize(null, 1920), isNull);
      expect(captionPreviewSize(1080, 0), isNull);
      expect(captionPreviewSize(100, 4000), isNull);
    });
  });

  test('the request asks for 1 picture a second and caption-quality sound', () {
    final request = captionPreviewMedia3Request(
      id: 'p1',
      inputPath: '/clips/a.mp4',
      outputPath: '/work/p.mp4',
      durationSeconds: 59.9999995,
      hasAudio: true,
      width: 480,
      height: 854,
    );
    final arguments = request.toArguments();
    expect(arguments['frameRate'], 1);
    expect(arguments['width'], 480);
    expect(arguments['height'], 854);
    expect(arguments['videoBitrate'], captionPreviewVideoBitsPerSecond);
    expect(arguments['audio'], {
      'mode': 'aac',
      'bitrate': 64000,
      'sampleRate': 16000,
      'channels': 1,
      'silenceForSilentItems': false,
    });
    final items = arguments['items']! as List;
    expect((items.single as Map)['endUs'], 60000000);

    final silent = captionPreviewMedia3Request(
      id: 'p2',
      inputPath: '/clips/a.mp4',
      outputPath: '/work/p.mp4',
      durationSeconds: 10,
      hasAudio: false,
      width: 480,
      height: 854,
    );
    expect((silent.toArguments()['audio']! as Map)['mode'], 'none');
  });

  test('the Media3 time limit grows with the clip', () {
    expect(captionPreviewMedia3Timeout(0), const Duration(seconds: 20));
    expect(captionPreviewMedia3Timeout(60), const Duration(seconds: 50));
  });

  group('renderCaptionPreviewWithMedia3', () {
    Future<bool> run({
      MediaRenderCapabilities? capabilities = _capabilities,
      PublishMediaMetadata? sourceMedia,
      PublishMediaMetadata? outputMedia,
      MediaRenderResult result = const MediaRenderResult(ok: true),
      bool writeOutput = true,
      List<MediaRenderRequest>? requests,
      Completer<MediaRenderResult>? pending,
      Future<void>? whenCancelled,
      void Function()? onCancel,
      Duration timeout = const Duration(seconds: 5),
    }) =>
        renderCaptionPreviewWithMedia3(
          source,
          output,
          whenCancelled: whenCancelled,
          readCapabilities: () async => capabilities,
          probe: (path) async => path == source.path
              ? (sourceMedia ?? _media())
              : (outputMedia ?? _media(duration: 60)),
          render: (request) async {
            requests?.add(request);
            return MediaRenderTask(
              task: ClipSegmentTask(
                result: () async {
                  final answer =
                      pending != null ? await pending.future : result;
                  if (writeOutput && answer.ok) {
                    output.writeAsBytesSync([7, 7, 7]);
                  }
                  return answer;
                }(),
                cancel: () async {
                  onCancel?.call();
                  if (pending != null && !pending.isCompleted) {
                    pending.complete(
                        const MediaRenderResult(ok: false, error: 'cancelled'));
                  }
                },
              ),
              progress: () async => null,
            );
          },
          timeoutFor: (_) => timeout,
        );

    test('a checked Media3 preview is used', () async {
      final requests = <MediaRenderRequest>[];
      expect(await run(requests: requests), isTrue);
      final request = requests.single;
      expect(request.width, 480);
      expect(request.height, 854);
      expect(request.items.single.inputPath, source.path);
      expect(request.outputPath, output.path);
    });

    test('no Media3, or no constant-rate support, means FFmpeg', () async {
      expect(await run(capabilities: null), isFalse);
      expect(
          await run(
              capabilities: const MediaRenderCapabilities(
                  version: 1, constantFrameRate: false, overlay: true)),
          isFalse);
    });

    test('an unreadable or unusual source means FFmpeg', () async {
      expect(await run(sourceMedia: _media(duration: null)), isFalse);
      expect(await run(sourceMedia: _media(width: null)), isFalse);
      expect(await run(sourceMedia: _media(hasVideo: false)), isFalse);
      expect(await run(sourceMedia: _media(pixelAspectRatio: 1.333)), isFalse);
      expect(await run(sourceMedia: _media(pixelAspectRatio: 1.0)), isTrue);
    });

    test('a failed render or an empty file means FFmpeg', () async {
      expect(
          await run(result: const MediaRenderResult(ok: false, error: 'codec')),
          isFalse);
      expect(await run(writeOutput: false), isFalse);
    });

    test('an output of the wrong length or missing sound means FFmpeg',
        () async {
      expect(await run(outputMedia: _media(duration: 40)), isFalse);
      expect(await run(outputMedia: _media(duration: 61.4)), isTrue);
      expect(await run(outputMedia: _media(hasAudio: false)), isFalse);
      expect(
          await run(
              sourceMedia: _media(hasAudio: false),
              outputMedia: _media(hasAudio: false)),
          isTrue);
      expect(await run(outputMedia: _media(hasVideo: false)), isFalse);
    });

    test('a cancel stops the render and answers false', () async {
      final cancelled = Completer<void>();
      var cancels = 0;
      final answer = run(
        pending: Completer<MediaRenderResult>(),
        whenCancelled: cancelled.future,
        onCancel: () => cancels += 1,
      );
      await Future<void>.delayed(Duration.zero);
      cancelled.complete();
      expect(await answer, isFalse);
      expect(cancels, 1);
    });

    test('a render past its time limit is stopped and FFmpeg takes over',
        () async {
      var cancels = 0;
      expect(
          await run(
            pending: Completer<MediaRenderResult>(),
            onCancel: () => cancels += 1,
            timeout: const Duration(milliseconds: 20),
          ),
          isFalse);
      expect(cancels, 1);
    });

    test('a throwing step answers false, never an error', () async {
      expect(
          await renderCaptionPreviewWithMedia3(source, output,
              readCapabilities: () async => throw StateError('channel')),
          isFalse);
    });
  });
}
