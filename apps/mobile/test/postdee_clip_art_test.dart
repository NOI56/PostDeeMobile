import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/platforms/social_platform_logo.dart';
import 'package:postdee_mobile/features/shared/postdee_clip_art.dart';

const _reading = [
  SocialPlatform.tiktok,
  SocialPlatform.youtubeShorts,
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
];

Widget _host(
  Widget child, {
  bool disableAnimations = false,
  bool tickerEnabled = true,
}) =>
    MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: disableAnimations),
          child: TickerMode(
            enabled: tickerEnabled,
            child: Scaffold(body: Center(child: child)),
          ),
        ),
      ),
    );

Finder get _ground => find.byKey(PostDeeClipChannelsArt.groundKey);

Finder _badge(SocialPlatform platform) =>
    find.byKey(PostDeeClipChannelsArt.badgeKey(platform));

List<bool> _badgesShown() =>
    [for (final p in _reading) _badge(p).evaluate().isNotEmpty];

double _playedShare(WidgetTester tester) {
  final scrubber =
      tester.getSize(find.byKey(PostDeeClipChannelsArt.scrubberKey)).width;
  final played = tester
      .getSize(find.descendant(
          of: find.byKey(PostDeeClipChannelsArt.scrubberKey),
          matching: find.byKey(PostDeeArtClip.playedPartKey)))
      .width;
  return played / scrubber;
}

/// The nearest widget of type [T] above [of].
T _nearest<T extends Widget>(Finder of) {
  T? found;
  of.evaluate().single.visitAncestorElements((element) {
    if (element.widget is T) {
      found = element.widget as T;
      return false;
    }
    return true;
  });
  return found!;
}

double _transformScale(WidgetTester tester, Finder of) =>
    _nearest<Transform>(of).transform.entry(0, 0);

double _logoScale(WidgetTester tester, SocialPlatform platform) =>
    _transformScale(
        tester, find.byKey(PostDeeClipChannelsArt.logoKey(platform)));

double _playScale(WidgetTester tester) =>
    _transformScale(tester, find.byKey(PostDeeClipChannelsArt.playKey));

void _expectRest(WidgetTester tester) {
  expect(_badgesShown(), everyElement(isFalse));
  expect(_playedShare(tester), closeTo(0.4, 1e-9));
  expect(_playScale(tester), 1);
  for (final platform in _reading) {
    expect(_logoScale(tester, platform), 1);
  }
}

/// Pumps one beat in [step] slices from now, calling [onFrame] with the time
/// since the beat started.
Future<void> _runBeat(
  WidgetTester tester, {
  Duration step = const Duration(milliseconds: 10),
  Duration? until,
  required void Function(int ms) onFrame,
}) async {
  final end = until ?? PostDeeClipChannelsArt.beatDuration;
  var elapsed = Duration.zero;
  while (elapsed < end) {
    await tester.pump(step);
    elapsed += step;
    onFrame(elapsed.inMilliseconds);
  }
}

void main() {
  setUp(() => AppTheme.applyThemeMode(ThemeMode.light));

  for (final height in [112.0, 200.0]) {
    testWidgets('rest geometry matches the step 2 picture at $height',
        (tester) async {
      await tester.pumpWidget(_host(PostDeeClipChannelsArt(height: height)));

      final pad = height * 0.14;
      final gap = height * 0.08;
      final logo = height * 0.32;
      final clipHeight = height - 2 * pad;
      final clipWidth = clipHeight * 9 / 16;
      final ground = tester.getRect(_ground);
      expect(ground.height, closeTo(height, 1e-6));
      expect(ground.width,
          closeTo(2 * pad + clipWidth + gap + logo + gap + logo, 1e-6));
      final decoration =
          tester.widget<Container>(_ground).decoration! as BoxDecoration;
      expect(decoration.color, AppTheme.mint);
      expect(decoration.borderRadius, BorderRadius.circular(AppTheme.radiusLg));
      expect(decoration.boxShadow, isNull);
      expect(decoration.gradient, isNull);

      final clip = tester.getRect(find.byKey(PostDeeClipChannelsArt.clipKey));
      expect(clip.left, closeTo(ground.left + pad, 1e-6));
      expect(clip.top, closeTo(ground.top + pad, 1e-6));
      expect(clip.height, closeTo(2 * logo + gap, 1e-6));
      expect(clip.width / clip.height, closeTo(9 / 16, 1e-9));

      final gridLeft = clip.right + gap;
      for (var i = 0; i < 4; i++) {
        final platform = _reading[i];
        final slot = find.byKey(PostDeeClipChannelsArt.logoKey(platform));
        final rect = tester.getRect(slot);
        expect(rect.width, closeTo(logo, 1e-6));
        expect(rect.height, closeTo(logo, 1e-6));
        expect(rect.left, closeTo(gridLeft + (i % 2) * (logo + gap), 1e-6),
            reason: platform.name);
        expect(
            rect.top, closeTo(ground.top + pad + (i ~/ 2) * (logo + gap), 1e-6),
            reason: platform.name);
        final drawn = tester.widget<SocialPlatformLogo>(find.descendant(
            of: slot, matching: find.byType(SocialPlatformLogo)));
        expect(drawn.flat, isTrue);
        expect(drawn.size, closeTo(logo * opticalLogoScale[platform]!, 1e-9));
      }

      final play = find.byKey(PostDeeClipChannelsArt.playKey);
      final icon = tester.widget<Icon>(play);
      expect(icon.icon, Icons.play_arrow_rounded);
      expect(icon.size, closeTo(clipWidth * 0.34, 1e-9));
      expect(icon.color, AppTheme.onDarkPrimary);
      expect(tester.getCenter(play).dx, closeTo(clip.center.dx, 1e-6));

      final scrubber =
          tester.getRect(find.byKey(PostDeeClipChannelsArt.scrubberKey));
      expect(scrubber.left, closeTo(clip.left + clipWidth * 0.14, 1e-6));
      expect(scrubber.right, closeTo(clip.right - clipWidth * 0.14, 1e-6));
      expect(scrubber.bottom, closeTo(clip.bottom - clipHeight * 0.08, 1e-6));
      expect(scrubber.height, closeTo(math.max(2, clipWidth * 0.035), 1e-6));
      expect(_playedShare(tester), closeTo(0.4, 1e-9));
      _expectRest(tester);
      expect(postDeeArtChannels, _reading);
    });
  }

  testWidgets('the clip honours played, play scale and opacity at one size',
      (tester) async {
    const playKey = ValueKey('play');
    const scrubberKey = ValueKey('scrubber');
    await tester.pumpWidget(_host(const PostDeeArtClip(
        key: ValueKey('clip'),
        height: 160,
        playKey: playKey,
        scrubberKey: scrubberKey)));
    final restSize = tester.getSize(find.byKey(const ValueKey('clip')));
    expect(restSize, const Size(90, 160));

    await tester.pumpWidget(_host(const PostDeeArtClip(
        key: ValueKey('clip'),
        height: 160,
        played: 0.75,
        playScale: 0.5,
        playOpacity: 0.3,
        playKey: playKey,
        scrubberKey: scrubberKey)));
    expect(tester.getSize(find.byKey(const ValueKey('clip'))), restSize);
    final track = tester.getSize(find.byKey(scrubberKey)).width;
    final played = tester
        .getSize(find.descendant(
            of: find.byKey(scrubberKey),
            matching: find.byKey(PostDeeArtClip.playedPartKey)))
        .width;
    expect(played / track, closeTo(0.75, 1e-9));
    expect(_transformScale(tester, find.byKey(playKey)), closeTo(0.5, 1e-9));
    expect(_nearest<Opacity>(find.byKey(playKey)).opacity, closeTo(0.3, 1e-9));
    // The icon keeps its layout size; only its paint is scaled.
    expect(tester.getSize(find.byKey(playKey)).width, closeTo(90 * 0.34, 1e-9));
  });

  testWidgets('the beat acknowledges each channel in order and ends at rest',
      (tester) async {
    await tester.pumpWidget(
        _host(const PostDeeClipChannelsArt(height: 112, playOnMount: true)));
    final restSize = tester.getSize(_ground);
    _expectRest(tester);

    final firstSeen = List<int?>.filled(4, null);
    final playedWhenSeen = List<double>.filled(4, 0);
    final peak = List<double>.filled(4, 1);
    var allFourSeen = false;
    var lowestPlayed = 1.0;
    var lowestPlayScale = 1.0;
    await tester.pump(); // The post-frame start.
    await _runBeat(tester, onFrame: (ms) {
      expect(tester.getSize(_ground), restSize, reason: 'size at $ms ms');
      final shown = _badgesShown();
      final played = _playedShare(tester);
      lowestPlayed = math.min(lowestPlayed, played);
      lowestPlayScale = math.min(lowestPlayScale, _playScale(tester));
      for (var i = 0; i < 4; i++) {
        if (shown[i] && firstSeen[i] == null) {
          firstSeen[i] = ms;
          playedWhenSeen[i] = played;
        }
        peak[i] = math.max(peak[i], _logoScale(tester, _reading[i]));
      }
      // Never a later badge without every earlier one.
      for (var i = 1; i < 4; i++) {
        if (shown[i]) expect(shown[i - 1], isTrue, reason: 'at $ms ms');
      }
      if (shown.every((s) => s)) allFourSeen = true;
    });

    expect(firstSeen, everyElement(isNotNull));
    for (var i = 1; i < 4; i++) {
      expect(firstSeen[i]!, greaterThan(firstSeen[i - 1]!));
    }
    for (var i = 0; i < 4; i++) {
      expect(playedWhenSeen[i], greaterThanOrEqualTo((i + 1) * 0.25 - 1e-9));
      expect(peak[i], inInclusiveRange(1.09, 1.13), reason: 'pulse $i');
    }
    expect(allFourSeen, isTrue);
    expect(lowestPlayed, closeTo(0, 0.02));
    expect(lowestPlayScale, lessThan(0.75));

    await tester.pump(const Duration(milliseconds: 100));
    _expectRest(tester);
    expect(tester.getSize(_ground), restSize);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('all four badges hold together, then fade before the end',
      (tester) async {
    await tester.pumpWidget(
        _host(const PostDeeClipChannelsArt(height: 112, playOnMount: true)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1500));
    expect(_badgesShown(), everyElement(isTrue));
    expect(_playedShare(tester), closeTo(1, 1e-9));
    final badge = tester.getRect(_badge(SocialPlatform.tiktok));
    final logo = tester.getRect(
        find.byKey(PostDeeClipChannelsArt.logoKey(SocialPlatform.tiktok)));
    // Centred on the logo's top-right corner, about 0.39 of the logo plus a
    // ring on each side.
    expect(badge.center.dx, closeTo(logo.right, 0.01));
    expect(badge.center.dy, closeTo(logo.top, 0.01));
    expect(badge.width, closeTo(17, 0.1));
    await tester.pump(const Duration(milliseconds: 1100));
    // The scrubber is returning and the badges are gone.
    expect(_badgesShown(), everyElement(isFalse));
    await tester.pump(const Duration(milliseconds: 400));
    _expectRest(tester);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a new play token replays and a mid-beat change restarts it',
      (tester) async {
    Widget art(int token) =>
        _host(PostDeeClipChannelsArt(height: 112, playToken: token));
    await tester.pumpWidget(art(0));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.binding.hasScheduledFrame, isFalse);
    _expectRest(tester);

    await tester.pumpWidget(art(1));
    await tester.pump(); // The beat's first tick.
    await tester.pump(const Duration(milliseconds: 1400));
    expect(_badgesShown(), everyElement(isTrue));
    await tester.pump(PostDeeClipChannelsArt.beatDuration);
    _expectRest(tester);
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.pumpWidget(art(2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(_badgesShown().where((s) => s), isNotEmpty);
    await tester.pumpWidget(art(3));
    expect(_badgesShown(), everyElement(isFalse));
    await tester.pump();
    final total = PostDeeClipChannelsArt.beatDuration.inMilliseconds;
    // Past where the first beat would have ended: the restarted one is still
    // holding its badges, so only one beat is running.
    await tester.pump(Duration(milliseconds: total - 600));
    expect(_badgesShown(), everyElement(isTrue));
    await tester.pump(const Duration(milliseconds: 700));
    _expectRest(tester);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  for (final mode in ['reduced', 'animate-false', 'ticker']) {
    testWidgets('$mode shows the static picture and schedules nothing',
        (tester) async {
      Widget art(int token) => _host(
            PostDeeClipChannelsArt(
              height: 112,
              playToken: token,
              playOnMount: true,
              animate: mode != 'animate-false',
            ),
            disableAnimations: mode == 'reduced',
            tickerEnabled: mode != 'ticker',
          );
      await tester.pumpWidget(art(0));
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      _expectRest(tester);
      await tester.pumpWidget(art(1));
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 300));
        _expectRest(tester);
      }
    });

    testWidgets('$mode switched on mid-beat jumps to rest and stops',
        (tester) async {
      Widget art({required bool blocked}) => _host(
            PostDeeClipChannelsArt(
              height: 112,
              playOnMount: true,
              animate: mode != 'animate-false' || !blocked,
            ),
            disableAnimations: mode == 'reduced' && blocked,
            tickerEnabled: mode != 'ticker' || !blocked,
          );
      await tester.pumpWidget(art(blocked: false));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      expect(_badgesShown().where((s) => s), isNotEmpty);
      await tester.pumpWidget(art(blocked: true));
      _expectRest(tester);
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      // Allowing motion again does not resume the old beat.
      await tester.pumpWidget(art(blocked: false));
      await tester.pump(const Duration(milliseconds: 900));
      _expectRest(tester);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  }

  testWidgets('a delay holds the resting picture before the beat',
      (tester) async {
    await tester.pumpWidget(_host(const PostDeeClipChannelsArt(
        height: 112, playOnMount: true, delay: Duration(milliseconds: 300))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 290));
    _expectRest(tester);
    await tester.pump(const Duration(milliseconds: 1300));
    expect(_badgesShown(), everyElement(isTrue));
    final total = PostDeeClipChannelsArt.beatDuration.inMilliseconds;
    await tester.pump(Duration(milliseconds: total + 300 - 1590 - 10));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pump(const Duration(milliseconds: 20));
    _expectRest(tester);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('disposing mid-beat leaves no ticker or timer behind',
      (tester) async {
    await tester.pumpWidget(
        _host(const PostDeeClipChannelsArt(height: 112, playOnMount: true)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpWidget(_host(const SizedBox()));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('the art adds nothing to the semantics tree', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
        _host(const PostDeeClipChannelsArt(height: 112, playOnMount: true)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1400));
    expect(find.bySemanticsLabel(RegExp('logo')), findsNothing);
    await tester.pump(PostDeeClipChannelsArt.beatDuration);
    semantics.dispose();
  });
}
