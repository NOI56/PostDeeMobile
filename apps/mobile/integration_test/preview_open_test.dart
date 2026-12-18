// Opens clips of many formats in the app's own preview on real phones and
// logs which ones do not open, which ones needed a small copy and how long
// that took (POSTDEE_PREVIEW lines). Local files only: nothing is uploaded,
// posted or charged. See docs/DEVICE_BENCHMARK.md, "Clips an older phone
// cannot open".

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:postdee_mobile/features/uploader/post_video_preview_screen.dart';
import 'package:postdee_mobile/features/uploader/preview_video_decoder.dart';
import 'package:video_player/video_player.dart';

import 'device_benchmark_support.dart';

// Android's log cuts longer lines, so a player's answer is shortened.
void _log(Map<String, Object?> entry) => debugPrint(
    'POSTDEE_PREVIEW ${jsonEncode({
          for (final MapEntry(:key, :value) in entry.entries)
            if (value is String && value.length > 600)
              key: value.substring(0, 600)
            else if (value != null)
              key: value,
        })}',
    wrapWidth: null);

Future<List<File>> _clips() async {
  final support = await getApplicationSupportDirectory();
  return Directory('${support.path}/$benchClipFolderName')
      .listSync()
      .whereType<File>()
      .where((file) => RegExp(r'/p\d\d-[^/]*\.mp4$').hasMatch(file.path))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
}

final _percent = find.byKey(const ValueKey('post-video-preview-copy-percent'));

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the preview shows each clip', (tester) async {
    _log(await readBenchDevice());
    for (final clip in await _clips()) {
      final watch = Stopwatch()..start();
      await tester.pumpWidget(MaterialApp(
        home: PostVideoPreviewScreen(
          key: ValueKey(clip.path),
          videoFile: clip,
          videoName: 'clip.mp4',
        ),
      ));
      var outcome = 'waiting';
      var copied = false;
      int? moved;
      PreviewVideoDecoder? decoder;
      String? size;
      while (watch.elapsed < const Duration(seconds: 150)) {
        await tester.pump(const Duration(milliseconds: 200));
        copied = copied || _percent.evaluate().isNotEmpty;
        if (find.byIcon(Icons.videocam_off_outlined).evaluate().isNotEmpty) {
          outcome = 'not opened';
          break;
        }
        if (find.byType(VideoPlayer).evaluate().isNotEmpty) {
          outcome = 'shown';
          break;
        }
      }
      final openMs = watch.elapsedMilliseconds;
      if (outcome == 'shown') {
        final controller =
            tester.widget<VideoPlayer>(find.byType(VideoPlayer)).controller;
        decoder = await previewVideoDecoderReader?.call(controller);
        await controller.play();
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 150));
        }
        // A copy made while the clip itself was already open counts as well.
        if (find.byType(VideoPlayer).evaluate().isNotEmpty) {
          moved = (await controller.position)?.inMilliseconds;
          size = '${controller.value.size}';
        } else {
          outcome = 'stopped while playing';
        }
      }
      _log({
        'screen': clip.uri.pathSegments.last,
        'outcome': outcome,
        'copy': copied,
        'openMs': openMs,
        'size': size,
        'moved': moved,
        'decoder': decoder?.name,
        'surface': decoder?.surface,
        'refused': decoder?.refused,
        'refusal': decoder?.refusal,
      });
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 500));
    }
  }, timeout: const Timeout(Duration(minutes: 14)));

  testWidgets('the player says why a clip does not open', (tester) async {
    for (final clip in await _clips()) {
      final controller = VideoPlayerController.file(clip);
      final watch = Stopwatch()..start();
      String? error;
      try {
        await controller.initialize().timeout(const Duration(seconds: 8));
      } catch (problem) {
        error = '$problem';
      }
      _log({
        'clip': clip.uri.pathSegments.last,
        'view': 'textureView',
        'ok': error == null,
        'ms': watch.elapsedMilliseconds,
        'error': error,
      });
      await controller
          .dispose()
          .timeout(const Duration(seconds: 5))
          .catchError((_) {});
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
