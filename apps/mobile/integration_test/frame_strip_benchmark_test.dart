// Times the stills of the frame strips under the sliders (clip editor,
// split, trim, cover picker) and the crop screen on real phones: FFmpeg,
// their reader before 2026-12-16, against the phone's own reader the app
// uses now (VideoStills.kt, video_strip_stills.dart). It also keeps both
// readers' stills of every other clip pushed (for example the clip-shape
// matrix: turned, squeezed, HDR) in the app's external files folder, which
// Test Lab pulls, so their shapes can be compared. Local files only:
// nothing is uploaded, posted, or charged. See docs/DEVICE_BENCHMARK.md.

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:postdee_mobile/features/calendar/calendar_legacy_cover_frame.dart';
import 'package:postdee_mobile/features/uploader/cover_frame_stills.dart';
import 'package:postdee_mobile/features/uploader/jpeg_image_size.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:postdee_mobile/features/uploader/video_strip_stills.dart';

import 'device_benchmark_support.dart';

const _stepTimeout = Timeout(Duration(minutes: 15));

/// Reads [count] stills spread across a [durationMs] clip like the app's
/// frame strips, [lanes] at a time, and reports how many came back at
/// [width] x [height] and when the first one arrived.
Future<Map<String, Object?>> _readStrip({
  required int durationMs,
  required int count,
  required int width,
  required int height,
  required int lanes,
  required Future<Uint8List?> Function(int timeMs) read,
  List<int>? order,
}) async {
  final watch = Stopwatch()..start();
  int? firstMs;
  var next = 0;
  var readCount = 0;
  var rightSize = 0;
  Future<void> lane() async {
    while (next < count) {
      final index = order == null ? next++ : order[next++];
      final bytes = await read(((index + 0.5) / count * durationMs).round());
      firstMs ??= watch.elapsedMilliseconds;
      if (bytes == null || bytes.isEmpty) continue;
      readCount++;
      final size = readJpegImageSize(bytes);
      if (size?.width == width && size?.height == height) rightSize++;
    }
  }

  await Future.wait([for (var index = 0; index < lanes; index++) lane()]);
  return {
    'stills': count,
    'read': readCount,
    'rightSize': rightSize,
    'firstSeconds': (firstMs ?? 0) / 1000,
  };
}

Future<Uint8List?> _phoneStill(File clip, int timeMs, int width, int height,
        {int toleranceMs = 0, bool hardware = false}) =>
    nativeVideoStillReader!(NativeVideoStillRequest(
      path: clip.path,
      frameTimeMs: timeMs,
      width: width,
      height: height,
      toleranceMs: toleranceMs,
      hardware: hardware,
    ));

Future<Uint8List?> _ffmpegStill(File clip, int timeMs, int width, int height,
        {bool keyframeSeek = false}) =>
    FfmpegCalendarLegacyCoverFrame(
            outputWidth: width,
            outputHeight: height,
            keyframeSeek: keyframeSeek)
        .fromFile(clip, frameTimeMs: timeMs);

/// Reads the whole file once, so neither reader pays for a cold disk.
Future<void> _warm(File clip) async {
  await for (final _ in clip.openRead()) {}
}

String _name(File clip) => clip.path.split(Platform.pathSeparator).last;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final recorder = BenchRecorder();
  late List<File> clips;
  late Directory out;

  setUpAll(() async {
    recorder.device = await readBenchDevice();
    recorder.record('device', Duration.zero,
        ok: true, details: recorder.device);
    final support = await getApplicationSupportDirectory();
    final folder = Directory(
        '${support.path}${Platform.pathSeparator}$benchClipFolderName');
    clips = folder.existsSync()
        ? (folder
            .listSync()
            .whereType<File>()
            .where((file) => file.path.endsWith('.mp4'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path)))
        : <File>[];
    final external = await getExternalStorageDirectory();
    out = Directory(
        '${external!.path}${Platform.pathSeparator}frame-strip-stills')
      ..createSync(recursive: true);
  });

  tearDownAll(() => recorder.writeSummary());

  testWidgets('the phone reader is there', (tester) async {
    expect(nativeVideoStillReader, isNotNull);
    expect(clips, isNotEmpty);
  });

  testWidgets('strips: FFmpeg (before) against the phone (now), per clip',
      (tester) async {
    for (final clip in clips.where((clip) => _name(clip).startsWith(
          'postdee-bench-',
        ))) {
      final name = _name(clip);
      // The size and length the app reads when a clip is picked.
      final media = (await const FfmpegVideoMetadataReader().call(clip.path))!;
      final seconds = media.durationSeconds!;
      final durationMs = (seconds * 1000).floor();
      // The clip editor shows one still per 3 s, 4 to 24 of them.
      final count = (seconds / 3).ceil().clamp(4, 24);
      await _warm(clip);
      final before = await recorder.time(
        '$name editor strip $count (FFmpeg)',
        () => _readStrip(
          durationMs: durationMs,
          count: count,
          width: stripStillWidth,
          height: stripStillHeight,
          lanes: 3,
          read: (timeMs) =>
              _ffmpegStill(clip, timeMs, stripStillWidth, stripStillHeight),
        ),
        details: (result) => result,
      );
      await recorder.time(
        '$name editor strip $count (FFmpeg, keyframe)',
        () => _readStrip(
          durationMs: durationMs,
          count: count,
          width: stripStillWidth,
          height: stripStillHeight,
          lanes: 3,
          read: (timeMs) => _ffmpegStill(
              clip, timeMs, stripStillWidth, stripStillHeight,
              keyframeSeek: true),
        ),
        details: (result) => result,
      );
      final now = await recorder.time(
        '$name editor strip $count (phone)',
        () => _readStrip(
          durationMs: durationMs,
          count: count,
          width: stripStillWidth,
          height: stripStillHeight,
          lanes: 3,
          read: (timeMs) => _phoneStill(
              clip, timeMs, stripStillWidth, stripStillHeight,
              toleranceMs: stripStillToleranceMs(durationMs, count)),
        ),
        details: (result) => result,
      );
      final hardware = await recorder.time(
        '$name editor strip $count (phone, hardware)',
        () => _readStrip(
          durationMs: durationMs,
          count: count,
          width: stripStillWidth,
          height: stripStillHeight,
          lanes: 3,
          read: (timeMs) => _phoneStill(
              clip, timeMs, stripStillWidth, stripStillHeight,
              toleranceMs: stripStillToleranceMs(durationMs, count),
              hardware: true),
        ),
        details: (result) => result,
      );
      await recorder.time(
        '$name cover strip 10 (FFmpeg)',
        () => _readStrip(
          durationMs: durationMs,
          count: coverFrameStillCount,
          width: coverFrameStillWidth,
          height: coverFrameStillHeight,
          lanes: 1,
          read: (timeMs) => const FfmpegCoverFrameStills().call(clip, timeMs),
        ),
        details: (result) => result,
      );
      final cover = await recorder.time(
        '$name cover strip 10 (phone)',
        () => _readStrip(
          durationMs: durationMs,
          count: coverFrameStillCount,
          width: coverFrameStillWidth,
          height: coverFrameStillHeight,
          lanes: 1,
          read: (timeMs) => _phoneStill(
              clip, timeMs, coverFrameStillWidth, coverFrameStillHeight,
              toleranceMs:
                  stripStillToleranceMs(durationMs, coverFrameStillCount)),
        ),
        details: (result) => result,
      );
      await recorder.time(
        '$name cover strip 10 (phone, hardware)',
        () => _readStrip(
          durationMs: durationMs,
          count: coverFrameStillCount,
          width: coverFrameStillWidth,
          height: coverFrameStillHeight,
          lanes: 1,
          read: (timeMs) => _phoneStill(
              clip, timeMs, coverFrameStillWidth, coverFrameStillHeight,
              toleranceMs:
                  stripStillToleranceMs(durationMs, coverFrameStillCount),
              hardware: true),
        ),
        details: (result) => result,
      );
      // What the app does now: the phone's reader and FFmpeg side by side,
      // three stills at a time, from the middle of the strip outwards.
      resetNativeVideoStillMemory();
      final order = spreadStillOrder(count);
      final app = await recorder.time(
        '$name editor strip $count (app: phone + FFmpeg)',
        () => _readStrip(
          durationMs: durationMs,
          count: count,
          width: stripStillWidth,
          height: stripStillHeight,
          lanes: 3,
          order: order,
          read: (timeMs) => readStripStill(clip, timeMs,
              toleranceMs: stripStillToleranceMs(durationMs, count)),
        ),
        details: (result) => result,
      );
      // Opening the same screen again: every still is remembered.
      await recorder.time(
        '$name editor strip $count (app, opened again)',
        () => _readStrip(
          durationMs: durationMs,
          count: count,
          width: stripStillWidth,
          height: stripStillHeight,
          lanes: 3,
          order: order,
          read: (timeMs) => readStripStill(clip, timeMs,
              toleranceMs: stripStillToleranceMs(durationMs, count)),
        ),
        details: (result) => result,
      );
      resetNativeVideoStillMemory();
      final appCover = await recorder.time(
        '$name cover strip 10 (app: phone + FFmpeg)',
        () => _readStrip(
          durationMs: durationMs,
          count: coverFrameStillCount,
          width: coverFrameStillWidth,
          height: coverFrameStillHeight,
          lanes: 3,
          order: spreadStillOrder(coverFrameStillCount),
          read: (timeMs) => coverFrameStillReader(
              toleranceMs: stripStillToleranceMs(
                  durationMs, coverFrameStillCount))(clip, timeMs),
        ),
        details: (result) => result,
      );
      expect(app['rightSize'], count, reason: name);
      expect(appCover['rightSize'], coverFrameStillCount, reason: name);
      expect(hardware['stills'], count);
      expect(before['stills'], count);
      expect(now['rightSize'], count, reason: name);
      expect(cover['rightSize'], coverFrameStillCount, reason: name);
    }
  }, timeout: _stepTimeout);

  testWidgets('shapes: both readers keep each clip\'s picture, per clip',
      (tester) async {
    for (final clip in clips) {
      final name = _name(clip);
      final base = name.substring(0, name.length - 4);
      try {
        final media =
            (await const FfmpegVideoMetadataReader().call(clip.path))!;
        // The crop screen's still: the clip's own shape, long side 256.
        final scale = 256 / math.max(media.width, media.height);
        int even(double value) => math.max(2, (value / 2).round() * 2);
        final width = even(media.width * scale);
        final height = even(media.height * scale);
        final atMs =
            math.min(1000, ((media.durationSeconds ?? 2) * 500).floor());
        final stills = <String, Uint8List?>{
          'ffmpeg-exact': await _ffmpegStill(clip, atMs, width, height),
          'phone-exact': await _phoneStill(clip, atMs, width, height),
          'ffmpeg-strip':
              await _ffmpegStill(clip, atMs, stripStillWidth, stripStillHeight),
          'phone-strip': await _phoneStill(
              clip, atMs, stripStillWidth, stripStillHeight,
              toleranceMs: 500),
          'phone-hw-exact':
              await _phoneStill(clip, atMs, width, height, hardware: true),
        };
        for (final MapEntry(:key, :value) in stills.entries) {
          if (value == null) continue;
          await File('${out.path}${Platform.pathSeparator}$base.$key.jpg')
              .writeAsBytes(value, flush: true);
        }
        recorder.record('$name shapes', Duration.zero, ok: true, details: {
          'display': '${media.width}x${media.height}',
          for (final MapEntry(:key, :value) in stills.entries)
            key: value == null ? 'none' : '${readJpegImageSize(value)}',
        });
      } catch (error) {
        recorder.record('$name shapes', Duration.zero,
            ok: false, error: '$error');
      }
    }
  }, timeout: _stepTimeout);
}
