import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/clip_edit_playback.dart';
import 'package:postdee_mobile/features/uploader/clip_edit_project.dart';
import 'package:video_player/video_player.dart';
// Reuses video_player's existing platform fake; no native player is started.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'post_video_preview_english_test.dart' show PreviewEnglishPlatform;

ClipEditSource _source(String id) => ClipEditSource(
    id: id,
    path: '$id.mp4',
    name: '$id.mp4',
    sizeBytes: 1000,
    durationSeconds: 60);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PreviewEnglishPlatform platform;
  late ClipEditSparePlayers spares;

  setUp(() {
    final previous = VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = platform = PreviewEnglishPlatform();
    addTearDown(() => VideoPlayerPlatform.instance = previous);
    spares = ClipEditSparePlayers(
        create: (File file) => VideoPlayerController.file(file),
        isActive: () => true,
        onTick: (_) {});
  });

  test('a phone never holds more than one spare', () async {
    final first = await spares.spareFor(_source('a'));
    expect(await spares.spareFor(_source('a')), same(first));
    final second = await spares.spareFor(_source('b'));
    expect(spares.players, [second]);
    await pumpEventQueue();
    expect(platform.disposeCounts, {1: 1});

    // Nor when the clip changes while the first one still opens.
    final late = spares.spareFor(_source('a'));
    final wanted = await spares.spareFor(_source('c'));
    expect(await late, isNull);
    expect(spares.players, [wanted]);
    spares.dropAll();
    await pumpEventQueue();
    expect(platform.disposeCounts, hasLength(platform.sources.length));
  });

  test('a spare that cannot open is not tried again', () async {
    platform.failedInitializations = 1;
    expect(await spares.spareFor(_source('a')), isNull);
    expect(await spares.spareFor(_source('a')), isNull);
    expect(platform.sources, hasLength(1));
    await pumpEventQueue();
    expect(platform.disposeCounts, {1: 1});
  });

  test('a spare that opens after playing stopped is let go', () async {
    final opening = spares.spareFor(_source('a'));
    spares.dropAll();
    expect(await opening, isNull);
    expect(spares.players, isEmpty);
    await pumpEventQueue();
    expect(platform.disposeCounts, {1: 1});
  });
}
