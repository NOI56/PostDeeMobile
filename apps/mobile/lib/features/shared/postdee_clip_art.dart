import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../core/motion/postdee_motion_tokens.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/connections_screen.dart' show connectablePlatforms;
import '../platforms/social_platform.dart';
import '../platforms/social_platform_logo.dart';
import 'postdee_spring_motion.dart';

// Shared art: the seller's clip beside the four live channel logos.
//
// The same flat picture appears on onboarding step 2 and on the Home
// "first post" card. It carries no invented content (no names, numbers,
// captions or thumbnails) and is hidden from screen readers, because the
// text next to it carries the meaning.

/// Logo edge as a share of the art height.
const _logoShare = 0.32;

/// Gap between two logos (and between the clip and the grid) as a share of
/// the art height.
const _logoGapShare = 0.08;

/// Mint padding around the content as a share of the art height, so the grid
/// fills the mint ground's height exactly (0.14 + 0.72 + 0.14).
const _groundPadShare = (1 - 2 * _logoShare - _logoGapShare) / 2;

/// Diameter of the "sent" badge's dot as a share of the logo edge (14 px at
/// an art height of 112).
const _badgeShare = 0.39;

/// Ring width of the badge as a share of its dot (1.5 px on a 14 px dot).
const _badgeRingShare = 1.5 / 14;

double _radiusFor(double edge) => edge >= 96
    ? AppTheme.radiusLg
    : (edge >= 40 ? AppTheme.radiusMd : AppTheme.radiusSm);

/// Optical size correction for the bundled logo PNGs, used in the art only.
///
/// The files fill their canvas differently, so at one widget size TikTok
/// (a full-bleed square) looks largest and the others look small. Measured
/// opaque bounds (alpha > 16) of each file, centred on the canvas in every
/// case:
///
/// | Logo            | Canvas  | Opaque box | Opaque share | Scale     |
/// | --------------- | ------- | ---------- | ------------ | --------- |
/// | TikTok          | 240x240 | 240x240    | 1.000        | 1.000     |
/// | YouTube Shorts  | 512x512 | 388x482    | 0.941 (tall) | 512 / 482 |
/// | Instagram Reels | 512x512 | 440x440    | 0.859        | 512 / 440 |
/// | Facebook Reels  | 512x512 | 440x440    | 0.859        | 512 / 440 |
///
/// Each logo is drawn at slot size x scale and centred in its slot, so every
/// visible shape is as tall as the slot and all four share one centre. The
/// Shorts glyph is matched by its height, its larger dimension.
const opticalLogoScale = <SocialPlatform, double>{
  SocialPlatform.tiktok: 1,
  SocialPlatform.youtubeShorts: 512 / 482,
  SocialPlatform.instagramReels: 512 / 440,
  SocialPlatform.facebookReels: 512 / 440,
};

/// The live channels in the app's order (TikTok, YouTube Shorts, Instagram
/// Reels, Facebook Reels). Future targets such as Shopee and Lazada are not
/// drawn because the app cannot post to them yet. Threads (2026-12-01) is
/// left out too: the art's motion is laid out for four logos, and Threads
/// is not offered by every server.
List<SocialPlatform> get postDeeArtChannels => [
      for (final platform in connectablePlatforms)
        if (platform != SocialPlatform.threads) platform,
    ];

/// One flat channel logo in a [size] slot, optically corrected by
/// [opticalLogoScale]. The slot carries the key; the drawn logo may be larger
/// than the slot, but only by its own transparent margin.
class PostDeeArtLogo extends StatelessWidget {
  const PostDeeArtLogo({super.key, required this.platform, required this.size});

  final SocialPlatform platform;
  final double size;

  @override
  Widget build(BuildContext context) {
    final drawn = size * (opticalLogoScale[platform] ?? 1);
    return SizedBox(
      width: size,
      height: size,
      child: OverflowBox(
        minWidth: drawn,
        maxWidth: drawn,
        minHeight: drawn,
        maxHeight: drawn,
        child: SocialPlatformLogo(platform: platform, size: drawn, flat: true),
      ),
    );
  }
}

/// The seller's clip as a video: a solid action-green 9:16 surface with a
/// white play mark and a flat scrubber near the bottom. No thumbnail, so it
/// stands for any clip the seller picks.
///
/// [played] is the solid share of the scrubber (0.4 draws the 2:3 split of
/// the resting picture). [playScale] and [playOpacity] change only how the
/// play mark is painted; the clip's size never changes.
class PostDeeArtClip extends StatelessWidget {
  const PostDeeArtClip({
    super.key,
    required this.height,
    this.played = 0.4,
    this.playScale = 1,
    this.playOpacity = 1,
    this.playKey,
    this.scrubberKey,
  });

  final double height;
  final double played;
  final double playScale;
  final double playOpacity;
  final Key? playKey;
  final Key? scrubberKey;

  /// Key of the solid (played) part of the scrubber.
  static const playedPartKey = ValueKey('postdee-art-clip-played');

  @override
  Widget build(BuildContext context) {
    final width = height * 9 / 16;
    final ink = AppTheme.onDarkPrimary;
    final side = width * 0.14;
    final track = width - 2 * side;
    final playedWidth = track * played.clamp(0.0, 1.0);
    Widget part(Key? key, double partWidth, Color color) => SizedBox(
          key: key,
          width: partWidth,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(AppTheme.pillRadius),
            ),
          ),
        );
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppTheme.actionBackground,
        borderRadius: BorderRadius.circular(_radiusFor(width)),
      ),
      child: Stack(
        children: [
          Center(
            child: Opacity(
              opacity: playOpacity.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: playScale,
                transformHitTests: false,
                child: Icon(
                  Icons.play_arrow_rounded,
                  key: playKey,
                  size: width * 0.34,
                  color: ink,
                ),
              ),
            ),
          ),
          Positioned(
            key: scrubberKey,
            left: side,
            right: side,
            bottom: height * 0.08,
            height: math.max(2.0, width * 0.035),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                part(playedPartKey, playedWidth, ink),
                part(null, track - playedWidth, ink.withValues(alpha: 0.35)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The mint ground holding the clip to the left of the 2x2 logo grid in
/// reading order (the picture of onboarding step 2).
///
/// It can play a one-shot "sent to every channel" beat: the play mark is
/// pressed, the scrubber fills, and each logo acknowledges with a small pulse
/// and a "sent" badge as the fill passes it; after a short hold the badges
/// fade and the scrubber returns, ending exactly on the resting picture. The
/// beat plays once each time [playToken] changes, and once after the first
/// frame when [playOnMount] is true. A [delay] holds the resting picture for
/// that long first (driven by the same controller, so no timer is used), for
/// example while the card around the art fades in. Reduced motion, a muted
/// ticker or [animate] set to false keep the resting picture and schedule
/// nothing.
///
/// The height is fixed; the width follows from it (about 1.49 x height).
/// Motion is paint only, so the art's size never changes while it plays.
class PostDeeClipChannelsArt extends StatefulWidget {
  const PostDeeClipChannelsArt({
    super.key,
    required this.height,
    this.playToken = 0,
    this.playOnMount = false,
    this.animate = true,
    this.delay = Duration.zero,
  });

  final double height;
  final int playToken;
  final bool playOnMount;
  final bool animate;
  final Duration delay;

  /// Key of the mint ground (the art's outer box).
  static const groundKey = ValueKey('postdee-art-ground');

  /// Key of the clip.
  static const clipKey = ValueKey('postdee-art-clip');

  /// Key of the clip's play mark.
  static const playKey = ValueKey('postdee-art-clip-play');

  /// Key of the clip's scrubber.
  static const scrubberKey = ValueKey('postdee-art-clip-scrubber');

  /// Key of the 2x2 logo grid.
  static const gridKey = ValueKey('postdee-art-channel-grid');

  /// Key of a logo slot.
  static Key logoKey(SocialPlatform platform) =>
      ValueKey('postdee-art-logo-${platform.apiValue}');

  /// Key of a logo's "sent" badge; present only while the badge shows.
  static Key badgeKey(SocialPlatform platform) =>
      ValueKey('postdee-art-badge-${platform.apiValue}');

  /// How long one beat runs from start to the resting picture, without
  /// [delay].
  static Duration get beatDuration => _Beat.total;

  @override
  State<PostDeeClipChannelsArt> createState() => _PostDeeClipChannelsArtState();
}

class _PostDeeClipChannelsArtState extends State<PostDeeClipChannelsArt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _beat =
      AnimationController(vsync: this, duration: _Beat.total)
        ..addStatusListener(_onStatus);
  bool _playing = false;

  /// The [PostDeeClipChannelsArt.delay] of the running beat, in milliseconds.
  double _delayMs = 0;

  bool get _motionAllowed =>
      postDeeMotionAllowed(context, animate: widget.animate);

  @override
  void initState() {
    super.initState();
    if (widget.playOnMount) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _play();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_playing && !_motionAllowed) _toRest();
  }

  @override
  void didUpdateWidget(covariant PostDeeClipChannelsArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_motionAllowed) {
      _toRest();
    } else if (widget.playToken != oldWidget.playToken) {
      _play();
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted) {
      setState(_toRest);
    }
  }

  void _play() {
    if (!_motionAllowed) return;
    final delay = widget.delay < Duration.zero ? Duration.zero : widget.delay;
    _delayMs = delay.inMicroseconds / Duration.microsecondsPerMillisecond;
    _beat.duration = delay + _Beat.total;
    setState(() => _playing = true);
    _beat.forward(from: 0);
  }

  /// Back to the resting picture with nothing running. Callers that are not
  /// already inside a rebuild wrap this in setState.
  void _toRest() {
    _playing = false;
    _beat.stop();
    _beat.value = 0;
  }

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final height = widget.height;
    final pad = height * _groundPadShare;
    final gap = height * _logoGapShare;
    final logo = height * _logoShare;
    final dot = logo * _badgeShare;
    final ring = dot * _badgeRingShare;
    final badge = dot + 2 * ring;
    final channels = postDeeArtChannels;

    Widget slot(_BeatFrame frame, int index) {
      final platform = channels[index];
      final badgeOpacity = frame.badgeOpacity[index];
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Transform.scale(
            scale: frame.logoScale[index],
            transformHitTests: false,
            child: PostDeeArtLogo(
              key: PostDeeClipChannelsArt.logoKey(platform),
              platform: platform,
              size: logo,
            ),
          ),
          if (badgeOpacity > 0)
            Positioned(
              key: PostDeeClipChannelsArt.badgeKey(platform),
              top: -badge / 2,
              right: -badge / 2,
              width: badge,
              height: badge,
              child: Opacity(
                opacity: badgeOpacity,
                child: Transform.scale(
                  scale: frame.badgeScale[index],
                  transformHitTests: false,
                  child: _SentBadge(dot: dot, ring: ring),
                ),
              ),
            ),
        ],
      );
    }

    Widget grid(_BeatFrame frame) {
      Widget row(int first) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              slot(frame, first),
              SizedBox(width: gap),
              slot(frame, first + 1),
            ],
          );
      return Column(
        key: PostDeeClipChannelsArt.gridKey,
        mainAxisSize: MainAxisSize.min,
        children: [row(0), SizedBox(height: gap), row(2)],
      );
    }

    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _beat,
        builder: (context, _) {
          final frame = _playing
              ? _Beat.frameAt(
                  _beat.value * (_delayMs + _Beat.totalMs) - _delayMs)
              : _BeatFrame.rest;
          return Container(
            key: PostDeeClipChannelsArt.groundKey,
            height: height,
            padding: EdgeInsets.all(pad),
            decoration: BoxDecoration(
              color: AppTheme.mint,
              borderRadius: BorderRadius.circular(_radiusFor(height)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PostDeeArtClip(
                  key: PostDeeClipChannelsArt.clipKey,
                  height: height - 2 * pad,
                  played: frame.played,
                  playScale: frame.playScale,
                  playKey: PostDeeClipChannelsArt.playKey,
                  scrubberKey: PostDeeClipChannelsArt.scrubberKey,
                ),
                SizedBox(width: gap),
                grid(frame),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The "sent" mark: a solid action-green dot with a white check, cut out of
/// the logo it sits on by a ring in the ground's own colour, so it reads the
/// same on the light and the dark ground.
class _SentBadge extends StatelessWidget {
  const _SentBadge({required this.dot, required this.ring});

  final double dot;
  final double ring;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.actionBackground,
        shape: BoxShape.circle,
        border: Border.all(color: AppTheme.mint, width: ring),
      ),
      child: Center(
        child: Icon(
          Icons.check_rounded,
          size: dot * 0.8,
          color: AppTheme.onDarkPrimary,
        ),
      ),
    );
  }
}

/// What the art shows at one moment of the beat.
class _BeatFrame {
  const _BeatFrame({
    required this.played,
    required this.playScale,
    required this.logoScale,
    required this.badgeScale,
    required this.badgeOpacity,
  });

  final double played;
  final double playScale;
  final List<double> logoScale;
  final List<double> badgeScale;
  final List<double> badgeOpacity;

  static const rest = _BeatFrame(
    played: _Beat.restPlayed,
    playScale: 1,
    logoScale: [1, 1, 1, 1],
    badgeScale: [0, 0, 0, 0],
    badgeOpacity: [0, 0, 0, 0],
  );
}

/// The timeline of the "sent to every channel" beat, as a pure function of
/// the time since it started, so one controller drives every part.
abstract final class _Beat {
  static const restPlayed = 0.4;

  /// The play mark sinking and the scrubber emptying.
  static final pressMs = PostDeeMotion.stateExit.inMicroseconds /
      Duration.microsecondsPerMillisecond;
  static const fillMs = 1100.0;
  static const holdMs = 1200.0;
  static final fadeMs = PostDeeMotion.stateChange.inMicroseconds /
      Duration.microsecondsPerMillisecond;
  static const returnMs = 400.0;

  static const pressedPlayScale = 0.7;
  static const pulsePeak = 1.12;
  static const _marks = [0.25, 0.5, 0.75, 1.0];

  /// Gentle ease-in-out for the playback bar (not a spring).
  static const fillCurve = Cubic(0.45, 0, 0.55, 1);

  static double get fillStartMs => pressMs;
  static double get fillEndMs => pressMs + fillMs;
  static double get endStartMs => fillEndMs + holdMs;
  static double get totalMs => endStartMs + returnMs;
  static Duration get total => Duration(microseconds: (totalMs * 1000).round());

  /// When the fill passes each logo's mark, in milliseconds from the start.
  static final List<double> ackMs = [
    for (final mark in _marks) fillStartMs + fillMs * _inverseFill(mark),
  ];

  /// Initial velocity that makes the logo pulse peak at [pulsePeak].
  static final double _pulseVelocity = () {
    final unit = SpringSimulation(PostDeeSprings.pop, 0, 0, 1);
    var peak = 0.0;
    for (var ms = 0; ms <= 500; ms++) {
      peak = math.max(peak, unit.x(ms / 1000));
    }
    return (pulsePeak - 1) / peak;
  }();

  static double _inverseFill(double share) {
    if (share >= 1) return 1;
    var low = 0.0, high = 1.0;
    for (var i = 0; i < 40; i++) {
      final mid = (low + high) / 2;
      if (fillCurve.transform(mid) < share) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return high;
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  /// The value of a spring from [from] to [to] (with [velocity]) after
  /// [seconds], or exactly [to] once the spring has settled.
  static double _spring(
      double from, double to, double velocity, double seconds) {
    final simulation = SpringSimulation(PostDeeSprings.pop, from, to, velocity);
    return simulation.isDone(seconds) ? to : simulation.x(seconds);
  }

  static _BeatFrame frameAt(double ms) {
    if (ms < 0 || ms >= totalMs) return _BeatFrame.rest;

    final double played;
    if (ms < pressMs) {
      played = _lerp(restPlayed, 0, PostDeeMotion.exit.transform(ms / pressMs));
    } else if (ms < fillEndMs) {
      played = fillCurve.transform((ms - fillStartMs) / fillMs);
    } else if (ms < endStartMs) {
      played = 1;
    } else {
      played = _lerp(
          1, restPlayed, fillCurve.transform((ms - endStartMs) / returnMs));
    }

    final playScale = ms < pressMs
        ? _lerp(1, pressedPlayScale, PostDeeMotion.exit.transform(ms / pressMs))
        : _spring(pressedPlayScale, 1, 0, (ms - pressMs) / 1000);

    final fade = ms < endStartMs
        ? 1.0
        : 1 -
            PostDeeMotion.exit
                .transform(((ms - endStartMs) / fadeMs).clamp(0.0, 1.0));

    final logoScale = <double>[];
    final badgeScale = <double>[];
    final badgeOpacity = <double>[];
    for (final ack in ackMs) {
      if (ms < ack) {
        logoScale.add(1);
        badgeScale.add(0);
        badgeOpacity.add(0);
        continue;
      }
      final seconds = (ms - ack) / 1000;
      logoScale.add(1 + _spring(0, 0, _pulseVelocity, seconds));
      badgeScale.add(_spring(0, 1, 0, seconds));
      badgeOpacity.add(fade);
    }

    return _BeatFrame(
      played: played,
      playScale: playScale,
      logoScale: logoScale,
      badgeScale: badgeScale,
      badgeOpacity: badgeOpacity,
    );
  }
}
