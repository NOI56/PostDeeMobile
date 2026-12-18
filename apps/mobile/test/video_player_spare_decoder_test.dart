import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// PostDee ships its own copy of `video_player_android` because the published
/// one never tries a phone's second decoder, so an older phone (OPPO A15,
/// owner report 2026-12-18) could not open a clip its video chip refuses.
void main() {
  const plugin = 'third_party/video_player_android';
  const java = '$plugin/android/src/main/java/io/flutter/plugins/videoplayer';
  String read(String path) => File(path).readAsStringSync();

  test('the app builds with the patched player', () {
    expect(
        read('pubspec.yaml'),
        matches(RegExp(
            r'dependency_overrides:[\s\S]*video_player_android:\s+'
            'path: $plugin')));
    expect(read('pubspec.lock'), contains('path: "$plugin"'));
  });

  test('both kinds of player try the spare decoder', () {
    expect(read('$java/SpareDecoderRenderersFactory.java'),
        contains('setEnableDecoderFallback(true)'));
    for (final player in [
      'texture/TextureVideoPlayer.java',
      'platformview/PlatformViewVideoPlayer.java',
    ]) {
      expect(
          read('$java/$player'),
          contains('new ExoPlayer.Builder(context, '
              'new SpareDecoderRenderersFactory(context))'),
          reason: player);
    }
  });

  test('a texture player draws on the surface its phone can use', () {
    expect(read('$java/VideoPlayerPlugin.java'),
        contains('VideoSurfaces.create(flutterState.textureRegistry)'));
    expect(read('$java/VideoPlayerPlugin.java'),
        isNot(contains('textureRegistry.createSurfaceProducer()')));
    expect(read('$java/VideoPlayer.java'),
        contains('exoPlayer.addAnalyticsListener(decoderReport);'));
  });

  test('a clip whose picture no decoder plays is an error, not a crash', () {
    final listener = read('$java/ExoPlayerEventListener.java');
    expect(
        listener.indexOf('findUnplayableVideo(exoPlayer.getCurrentTracks())'),
        allOf(isPositive,
            lessThan(listener.indexOf('          sendInitialized();'))));
  });

  test('the player and the app share one Media3 version', () {
    final app = RegExp(r'val media3Version = "([^"]+)"')
        .firstMatch(read('android/app/build.gradle.kts'))!
        .group(1);
    final player = RegExp(r'val exoplayerVersion = "([^"]+)"')
        .firstMatch(read('$plugin/android/build.gradle.kts'))!
        .group(1);
    expect(player, app);
  });
}
