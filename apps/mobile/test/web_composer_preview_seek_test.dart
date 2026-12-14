import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_parts.dart';
import 'package:video_player/video_player.dart';
// The fake replaces the platform interface already used by video_player.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _WebPreviewPlatform extends VideoPlayerPlatform {
  final events = <int, StreamController<VideoEvent>>{};
  final played = <int>[];
  final paused = <int>[];
  final seeks = <Duration>[];
  var position = Duration.zero;

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    events[1] = StreamController<VideoEvent>(onListen: () {
      events[1]!.add(VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(seconds: 40),
          size: const Size(1080, 1920)));
    });
    return 1;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => events[playerId]!.stream;

  @override
  Future<void> dispose(int playerId) async => events[playerId]?.close();

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Future<void> play(int playerId) async => played.add(playerId);

  @override
  Future<void> pause(int playerId) async => paused.add(playerId);

  @override
  Future<void> seekTo(int playerId, Duration to) async {
    seeks.add(to);
    position = to;
  }

  @override
  Future<Duration> getPosition(int playerId) async => position;

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const ColoredBox(color: Colors.blue);
}

void main() {
  late VideoPlayerPlatform previous;
  late _WebPreviewPlatform platform;

  setUp(() {
    previous = VideoPlayerPlatform.instance;
    platform = _WebPreviewPlatform();
    VideoPlayerPlatform.instance = platform;
  });
  tearDown(() => VideoPlayerPlatform.instance = previous);

  testWidgets(
      'the website preview has the same seek bar as every other preview',
      (tester) async {
    // Owner, 2026-12-14: every preview plays and seeks the same way.
    final controller =
        VideoPlayerController.networkUrl(Uri.parse('blob:chosen-video'));
    await tester.runAsync(controller.initialize);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: WebComposerPreview(controller: controller, hasVideo: true),
      ),
    ));
    await tester.pump();
    final bar = find.byKey(const ValueKey('post-video-preview-seek'));
    expect(bar, findsOneWidget);
    expect(find.text('0:00'), findsOneWidget);
    expect(find.text('0:40'), findsOneWidget);
    // The play button sits above the bar, inside the 9:16 frame.
    final frame =
        tester.getRect(find.byKey(const ValueKey('web-composer-preview')));
    final play = find.byKey(const ValueKey('web-composer-preview-play'));
    expect(tester.getRect(play).bottom, lessThanOrEqualTo(tester.getRect(bar).top));
    expect(frame.contains(tester.getRect(bar).bottomCenter - const Offset(0, 1)),
        isTrue);

    await tester.tap(bar);
    await tester.pumpAndSettle();
    expect(platform.seeks.last, const Duration(seconds: 20));
    expect(find.text('0:20'), findsOneWidget);
    expect(platform.played, isEmpty);

    // A playing clip holds during a drag, then plays on.
    await tester.tap(play);
    await tester.pump();
    expect(controller.value.isPlaying, isTrue);
    final gesture = await tester.startGesture(tester.getCenter(bar));
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump();
    expect(controller.value.isPlaying, isFalse);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(platform.seeks.last, greaterThan(const Duration(seconds: 20)));
    expect(controller.value.isPlaying, isTrue);
    expect(platform.played, [1, 1]);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(controller.dispose);
  });
}
