// Times a drag over a clip the way the clip editor, the trim screen and the
// cover picker seek while a finger moves (ClipEditSeekQueue: one seek at a
// time, each waiting for its picture), with the player's scrubbing mode off
// (before 2026-12-16) and on (VideoScrubbing.kt, video_scrubbing.dart), on
// real phones. Fewer seconds a picture means a smoother drag. It also checks
// that the switch reaches the plugin's own player. Local files only: nothing
// is uploaded, posted, or charged. See docs/DEVICE_BENCHMARK.md.

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:postdee_mobile/features/uploader/clip_edit_seek.dart';
import 'package:postdee_mobile/features/uploader/video_scrubbing.dart';
import 'package:video_player/video_player.dart';

import 'device_benchmark_support.dart';

const _stepTimeout = Timeout(Duration(minutes: 15));

/// A drag across 40 % of the clip and back, [steps] seeks each way.
List<Duration> _dragTimes(int durationMs, {int steps = 30}) {
  final forward = [
    for (var step = 0; step < steps; step++)
      Duration(
          milliseconds:
              (durationMs * (0.2 + 0.4 * step / (steps - 1))).round()),
  ];
  return [...forward, ...forward.reversed.skip(1)];
}

String _name(File clip) => clip.path.split(Platform.pathSeparator).last;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final recorder = BenchRecorder();
  late List<File> clips;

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
            .where((file) =>
                _name(file).startsWith('postdee-bench-') ||
                _name(file).contains('screen-recording'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path)))
        : <File>[];
  });

  tearDownAll(() => recorder.writeSummary());

  testWidgets('drags: plain seeks against scrubbing mode, per clip',
      (tester) async {
    expect(videoScrubbingSwitch, isNotNull);
    expect(clips, isNotEmpty);
    for (final clip in clips) {
      final name = _name(clip);
      final player = VideoPlayerController.file(clip);
      await player.initialize();
      // On screen, as in the editor, so the player draws every picture.
      await tester.pumpWidget(Center(
        child: SizedBox(width: 180, height: 320, child: VideoPlayer(player)),
      ));
      await tester.pump();
      final times = _dragTimes(player.value.duration.inMilliseconds);

      Future<Map<String, Object?>> drag({required bool scrub}) async {
        final queue = ClipEditSeekQueue(
          playerFor: (_) => player,
          isActive: () => true,
          // A switch that always answers "no" gives plain seeks.
          scrubbing: scrub ? null : (_, __) async => false,
        );
        await player.seekTo(times.first);
        await tester.pump(const Duration(milliseconds: 300));
        final watch = Stopwatch()..start();
        for (final time in times) {
          queue.want('clip', time, scrub: true);
          await queue.drain();
        }
        final dragMs = watch.elapsedMilliseconds;
        // The finger lifts: off, and the exact frame.
        queue.want('clip', times.last);
        await queue.drain();
        queue.dispose();
        return {
          'seeks': times.length,
          'msPerPicture': (dragMs / times.length).round(),
          'exactAtEndMs': watch.elapsedMilliseconds - dragMs,
        };
      }

      // Plain first, then scrubbing, then plain again, so a warm cache does
      // not favour one side.
      await recorder.time('$name drag (plain)', () => drag(scrub: false),
          details: (result) => result);
      await recorder.time('$name drag (scrubbing mode)',
          () => drag(scrub: true), details: (result) => result);
      await recorder.time('$name drag (plain again)', () => drag(scrub: false),
          details: (result) => result);

      // The switch reaches the plugin's player, both ways.
      final on = await videoScrubbingSwitch!(player, true);
      final off = await videoScrubbingSwitch!(player, false);
      recorder.record('$name scrubbing switch', Duration.zero,
          ok: on && off, details: {'on': on, 'off': off});
      expect(on, isTrue, reason: name);
      expect(off, isTrue, reason: name);

      await tester.pumpWidget(const SizedBox());
      await player.dispose();
    }
  }, timeout: _stepTimeout);
}
