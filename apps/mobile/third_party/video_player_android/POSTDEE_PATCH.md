# PostDee copy of `video_player_android`

This is `video_player_android` 2.9.6 from pub.dev with two changes. `pubspec.yaml`
of the app points to it with `dependency_overrides`. The example, tests and
pigeon sources are left out; everything else is as published.

## The changes

The published plugin tries only the first decoder a phone lists, with no way
to ask for another. On an older phone (OPPO A15, Galaxy A12: Helio P35) the
video chip refuses a 1080x2400 screen recording, so the clip never opens,
although Android's software decoder plays it.

- `SpareDecoderRenderersFactory.java` (new): tries the phone's other decoders
  when the chip refuses the clip. Pictures larger than a 1080x2400 recording
  still fail, because software plays them as a slideshow; the app's preview
  then makes a smaller copy of the clip to show.
- `TextureVideoPlayer.java` and `PlatformViewVideoPlayer.java`: build the
  player with that factory.

When a phone has no decoder at all for a clip's picture (AV1 on Android 10),
the published plugin plays the sound with no picture, and with a platform view
the whole app stops (seen on a Galaxy A10).

- `ExoPlayerEventListener.java`: such a clip is an error like any other, so the
  app can show it another way.

## Updating

Copy the new version's `lib/`, `android/` (without `src/test`), `pubspec.yaml`,
`LICENSE`, `AUTHORS` and `CHANGELOG.md` over this folder, put the Java changes
back, keep the Media3 version equal to the app's
(`android/app/build.gradle.kts`), and run the app's tests
(`test/video_player_spare_decoder_test.dart` checks the patch is in place).
Drop this folder once the plugin offers decoder fallback itself.
