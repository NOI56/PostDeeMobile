import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/media3_render_check.dart';
import 'package:postdee_mobile/features/uploader/native_media_render.dart';

MediaRenderRequest _fullRequest() => const MediaRenderRequest(
      id: 'render-1',
      outputPath: '/data/work/render-1.mp4',
      items: [
        MediaRenderItem(
          inputPath: '/data/clips/a.mp4',
          startMicroseconds: 0,
          endMicroseconds: 5000000,
        ),
        MediaRenderItem(
          inputPath: '/data/clips/b.mp4',
          startMicroseconds: 1500000,
          endMicroseconds: 3000000000,
          crop: MediaRenderCrop(left: .125, top: 0, width: .75, height: 1),
        ),
      ],
      fit: MediaRenderFit.fit,
      width: 1080,
      height: 1080,
      canvasWidth: 1080,
      canvasHeight: 1920,
      frameRate: 30,
      videoBitsPerSecond: 8000000,
      audio: MediaRenderAudio(
        mode: MediaRenderAudioMode.aac,
        sampleRate: 48000,
        channels: 2,
        silenceForSilentItems: true,
      ),
      overlay: MediaRenderOverlay(
        pngPath: '/data/work/logo.png',
        widthPx: 240,
        marginRightPx: 32,
        marginBottomPx: 32,
        alpha: .72,
      ),
    );

MediaRenderRequest _minimalRequest() => const MediaRenderRequest(
      id: 'render-2',
      outputPath: '/data/work/render-2.mp4',
      items: [
        MediaRenderItem(
          inputPath: '/data/clips/a.mp4',
          startMicroseconds: 0,
          endMicroseconds: 59000000,
        ),
      ],
      fit: MediaRenderFit.stretch,
      width: 1080,
      height: 1920,
      frameRate: 60,
      videoBitsPerSecond: 12000000,
      audio: MediaRenderAudio(mode: MediaRenderAudioMode.copy),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('test/media_render');
  final calls = <MethodCall>[];

  void answer(Object? Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return handler(call);
    });
  }

  setUp(calls.clear);
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  group('arguments', () {
    test('a full request sends exactly the map MediaRenderer.kt reads', () {
      expect(_fullRequest().toArguments(), {
        'id': 'render-1',
        'outputPath': '/data/work/render-1.mp4',
        'items': [
          {'inputPath': '/data/clips/a.mp4', 'startUs': 0, 'endUs': 5000000},
          {
            'inputPath': '/data/clips/b.mp4',
            'startUs': 1500000,
            'endUs': 3000000000,
            'crop': {'left': .125, 'top': 0.0, 'width': .75, 'height': 1.0},
          },
        ],
        'fit': 'fit',
        'width': 1080,
        'height': 1080,
        'canvasWidth': 1080,
        'canvasHeight': 1920,
        'frameRate': 30,
        'videoBitrate': 8000000,
        'audio': {
          'mode': 'aac',
          'bitrate': 192000,
          'sampleRate': 48000,
          'channels': 2,
          'silenceForSilentItems': true,
        },
        'overlay': {
          'pngPath': '/data/work/logo.png',
          'widthPx': 240,
          'marginRightPx': 32,
          'marginBottomPx': 32,
          'alpha': .72,
        },
      });
      // Crop fractions are doubles, so the codec sends them as Double.
      final crop = ((_fullRequest().toArguments()['items'] as List)[1]
          as Map)['crop'] as Map;
      expect(crop.values, everyElement(isA<double>()));
    });

    test('a minimal request leaves every optional key out', () {
      expect(_minimalRequest().toArguments(), {
        'id': 'render-2',
        'outputPath': '/data/work/render-2.mp4',
        'items': [
          {'inputPath': '/data/clips/a.mp4', 'startUs': 0, 'endUs': 59000000},
        ],
        'fit': 'stretch',
        'width': 1080,
        'height': 1920,
        'frameRate': 60,
        'videoBitrate': 12000000,
        'audio': {
          'mode': 'copy',
          'bitrate': 192000,
          'silenceForSilentItems': false,
        },
      });
      expect(_minimalRequest().outputWidth, 1080);
      expect(_fullRequest().outputHeight, 1920);
      expect(MediaRenderAudio.none.toArguments()['mode'], 'none');
    });
  });

  group('render', () {
    test('a success reply is read with its encoder, frames and time', () async {
      answer((call) => call.method == 'render'
          ? {
              'ok': true,
              'videoEncoder': 'c2.qti.avc.encoder',
              'frames': 1800,
              'elapsedMs': 12345,
            }
          : null);

      final task =
          await startNativeMediaRender(_fullRequest(), channel: channel);
      final result = await task.task.result;

      expect(result.ok, isTrue);
      expect(result.error, isNull);
      expect(result.videoEncoder, 'c2.qti.avc.encoder');
      expect(result.frames, 1800);
      expect(result.elapsed, const Duration(milliseconds: 12345));
      expect(calls.single.method, 'render');
      expect(calls.single.arguments, _fullRequest().toArguments());
    });

    test('a failure reply keeps a short code and message', () async {
      answer((call) => {
            'ok': false,
            'error': 'unsupported_hdr',
            'message': 'x' * 300,
          });

      final result = await (await startNativeMediaRender(_minimalRequest(),
              channel: channel))
          .task
          .result;

      expect(result.ok, isFalse);
      expect(result.error, 'unsupported_hdr');
      expect(result.message, hasLength(200));
      expect(result.cancelled, isFalse);
    });

    test('a failure without a code is unknown; cancelled is recognised',
        () async {
      answer((call) => {'ok': false});
      final unknown = await (await startNativeMediaRender(_minimalRequest(),
              channel: channel))
          .task
          .result;
      expect(unknown.error, 'unknown');

      answer((call) => {'ok': false, 'error': 'cancelled'});
      final cancelled = await (await startNativeMediaRender(_minimalRequest(),
              channel: channel))
          .task
          .result;
      expect(cancelled.cancelled, isTrue);
    });

    test('a missing plugin is unavailable and never throws', () async {
      const missing = MethodChannel('test/media_render_missing');

      final task =
          await startNativeMediaRender(_minimalRequest(), channel: missing);

      final result = await task.task.result;
      expect(result.ok, isFalse);
      expect(result.error, 'unavailable');
      expect(await task.progress(), isNull);
      await task.task.cancel();
    });

    test('a null reply is unavailable', () async {
      answer((call) => null);

      final result = await (await startNativeMediaRender(_minimalRequest(),
              channel: channel))
          .task
          .result;

      expect(result.error, 'unavailable');
    });

    test('a platform error becomes a failed result, never an exception',
        () async {
      answer((call) => throw PlatformException(code: 'boom'));

      final task =
          await startNativeMediaRender(_minimalRequest(), channel: channel);

      final result = await task.task.result;
      expect(result.ok, isFalse);
      expect(result.error, 'platform_boom');
      expect(await task.progress(), isNull);
      await task.task.cancel();
    });

    test('progress reads percent, unknown as null, and cancel sends the id',
        () async {
      var percent = 55;
      answer((call) => switch (call.method) {
            'progress' => percent,
            'cancel' => null,
            _ => {'ok': true},
          });

      final task =
          await startNativeMediaRender(_minimalRequest(), channel: channel);

      expect(await task.progress(), .55);
      percent = -1;
      expect(await task.progress(), isNull);
      percent = 150;
      expect(await task.progress(), 1.0);
      await task.task.cancel();
      final cancel = calls.lastWhere((call) => call.method == 'cancel');
      expect(cancel.arguments, {'id': 'render-2'});
      final progress = calls.firstWhere((call) => call.method == 'progress');
      expect(progress.arguments, {'id': 'render-2'});
    });
  });

  group('capabilities', () {
    test('are read from the native reply', () async {
      answer((call) => {'version': 1, 'cfr': true, 'overlay': true});

      final capabilities =
          await readNativeMediaRenderCapabilities(channel: channel);

      expect(capabilities!.version, 1);
      expect(capabilities.constantFrameRate, isTrue);
      expect(capabilities.overlay, isTrue);
      expect(calls.single.method, 'capabilities');
    });

    test('missing keys mean no support', () async {
      answer((call) => {'version': 'one'});

      final capabilities =
          await readNativeMediaRenderCapabilities(channel: channel);

      expect(capabilities!.version, 0);
      expect(capabilities.constantFrameRate, isFalse);
      expect(capabilities.overlay, isFalse);
    });

    test('a missing plugin, an error or no reply is null', () async {
      expect(
          await readNativeMediaRenderCapabilities(
              channel: const MethodChannel('test/media_render_missing')),
          isNull);
      answer((call) => throw PlatformException(code: 'boom'));
      expect(await readNativeMediaRenderCapabilities(channel: channel), isNull);
      answer((call) => null);
      expect(await readNativeMediaRenderCapabilities(channel: channel), isNull);
    });
  });

  group('kill switch', () {
    test('switched off, nothing native is called', () async {
      answer((call) => {'ok': true, 'version': 1, 'cfr': true});

      final task = await startNativeMediaRender(_minimalRequest(),
          channel: channel, enabled: false);
      final result = await task.task.result;
      final capabilities = await readNativeMediaRenderCapabilities(
          channel: channel, enabled: false);

      expect(result.error, 'unavailable');
      expect(capabilities, isNull);
      expect(calls, isEmpty);
    });

    test('the default renderer is Media3 only on Android with constant rate',
        () async {
      var reads = 0;
      Future<MediaRenderCapabilities?> supported() async {
        reads++;
        return const MediaRenderCapabilities(
            version: 1, constantFrameRate: true, overlay: true);
      }

      expect(
          await defaultMedia3CheckedRender(
              readCapabilities: supported, isAndroid: true),
          isNotNull);
      expect(
          await defaultMedia3CheckedRender(
              readCapabilities: supported, isAndroid: false),
          isNull);
      expect(
          await defaultMedia3CheckedRender(
              readCapabilities: supported, isAndroid: true, enabled: false),
          isNull);
      expect(reads, 1);
      expect(
          await defaultMedia3CheckedRender(
              readCapabilities: () async => const MediaRenderCapabilities(
                  version: 1, constantFrameRate: false, overlay: true),
              isAndroid: true),
          isNull);
      expect(
          await defaultMedia3CheckedRender(
              readCapabilities: () async => null, isAndroid: true),
          isNull);
      // Tests run on a computer: no Media3 there by default.
      expect(await defaultMedia3CheckedRender(readCapabilities: supported),
          isNull);
    });
  });
}
