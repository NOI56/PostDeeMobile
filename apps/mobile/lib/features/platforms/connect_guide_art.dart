import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/motion/postdee_motion_tokens.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_clip_art.dart' show PostDeeArtLogo;
import '../shared/postdee_spring_motion.dart';
import 'social_platform.dart';

/// The connect guide's one-shot beat as pure functions of the time since it
/// started, so one clock drives the picture and the step numbers.
///
/// Step 1 lights alone first (the connection page opens), step 2 stays lit
/// while the line draws from PostDee to the channel (the seller approves
/// PostDee there), and step 3 lights when the line arrives and the check
/// pops (PostDee comes back). Every number ends mint again.
abstract final class ConnectGuideBeat {
  static double _ms(Duration duration) =>
      duration.inMicroseconds / Duration.microsecondsPerMillisecond;

  /// Step 1 alone before the line starts.
  static const double _leadMs = 400;

  /// Step 3 lit after the line arrives, before it fades.
  static const double _holdMs = 400;

  static final double _drawMs = _ms(PostDeeMotion.linkDraw);
  static final double _lightInMs = _ms(PostDeeMotion.contentFade);
  static final double _lightOutMs = _ms(PostDeeMotion.stateChange);
  static final double _dotOutMs = _ms(PostDeeMotion.stateExit);

  /// When the line starts drawing, in milliseconds from the start.
  static double get drawStartMs => _leadMs;

  /// When the line reaches the channel and the check pops.
  static double get arrivalMs => _leadMs + _drawMs;

  /// When the last number is mint again and the beat is over.
  static double get totalMs => arrivalMs + _holdMs + _lightOutMs;

  static Duration get total =>
      Duration(microseconds: (totalMs * 1000).round());

  /// Milliseconds since the start for a clock value from 0 to 1.
  static double msAt(double clock) => clock.clamp(0.0, 1.0) * totalMs;

  /// The drawn share of the line.
  static double trackAt(double ms) => PostDeeMotion.enter
      .transform(((ms - drawStartMs) / _drawMs).clamp(0.0, 1.0));

  /// Opacity of the dot riding the line's head: in as the line starts,
  /// gone by the time it arrives.
  static double dotOpacityAt(double ms) {
    if (ms <= drawStartMs || ms >= arrivalMs) return 0;
    final fadeIn = ((ms - drawStartMs) / _lightInMs).clamp(0.0, 1.0);
    final fadeOut = ((arrivalMs - ms) / _dotOutMs).clamp(0.0, 1.0);
    return math.min(fadeIn, fadeOut);
  }

  /// Whether the check on the channel tile shows.
  static bool badgeShownAt(double ms) => ms >= arrivalMs;

  static List<(double, double)> get _windows => [
        (0, drawStartMs),
        (drawStartMs, arrivalMs),
        (arrivalMs, arrivalMs + _holdMs),
      ];

  /// How lit step [index] (0-based) is: 0 is mint, 1 is the action green.
  static double stepLightAt(int index, double ms) {
    final windows = _windows;
    if (index < 0 || index >= windows.length) return 0;
    final (start, end) = windows[index];
    if (ms < start || ms >= end + _lightOutMs) return 0;
    final lightIn = PostDeeMotion.enter
        .transform(((ms - start) / _lightInMs).clamp(0.0, 1.0));
    final lightOut = ms <= end
        ? 1.0
        : 1 - PostDeeMotion.exit.transform((ms - end) / _lightOutMs);
    return lightIn * lightOut;
  }
}

/// The connect guide's picture: PostDee's mark and the channel's logo on two
/// surface tiles on a mint ground, joined by a short flat line.
///
/// [beat] is the guide's clock (0 at the start of the beat, 1 when it has
/// settled; see [ConnectGuideBeat]). Pass `kAlwaysCompleteAnimation` for the
/// settled picture. The art never changes size while it plays and is hidden
/// from screen readers: the steps below it carry the meaning.
class ConnectGuideArt extends StatelessWidget {
  const ConnectGuideArt({
    super.key,
    required this.platform,
    required this.beat,
  });

  final SocialPlatform platform;
  final Animation<double> beat;

  static const groundKey = ValueKey('connect-guide-art');
  static const markKey = ValueKey('connect-guide-art-mark');
  static const channelKey = ValueKey('connect-guide-art-channel');
  static const trackKey = ValueKey('connect-guide-art-track');
  static const fillKey = ValueKey('connect-guide-art-fill');
  static const dotKey = ValueKey('connect-guide-art-dot');

  /// Present only once the line has arrived.
  static const badgeKey = ValueKey('connect-guide-art-badge');

  static const double height = 84;
  static const double _tile = 50;
  static const double _slot = 38;
  static const double _trackMax = 120;
  static const double _bar = 4;
  static const double _dot = 12;
  static const double _badge = 22;

  /// The mark's file has wide transparent padding; the sign-in screen draws
  /// it at this scale inside its box, and the art does the same.
  static const double _markScale = 1.55;

  @override
  Widget build(BuildContext context) {
    Widget tile({required Key key, required Widget child, Widget? corner}) =>
        SizedBox(
          width: _tile,
          height: _tile,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppTheme.glass,
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                  ),
                  child: Center(
                    child: SizedBox(
                        key: key, width: _slot, height: _slot, child: child),
                  ),
                ),
              ),
              if (corner != null)
                Positioned(
                  top: -6,
                  right: -6,
                  width: _badge,
                  height: _badge,
                  child: corner,
                ),
            ],
          ),
        );

    final mark = ClipRRect(
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      child: Transform.scale(
        scale: _markScale,
        child: Image.asset(
          'assets/images/brand/postdee_mark.png',
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
        ),
      ),
    );

    return ExcludeSemantics(
      child: Container(
        key: groundKey,
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
        decoration: BoxDecoration(
          color: AppTheme.mint,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        ),
        child: AnimatedBuilder(
          animation: beat,
          builder: (context, _) {
            final ms = ConnectGuideBeat.msAt(beat.value);
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                tile(key: markKey, child: mark),
                const SizedBox(width: AppTheme.spaceMd),
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _trackMax),
                    child: _LinkTrack(
                      drawn: ConnectGuideBeat.trackAt(ms),
                      dotOpacity: ConnectGuideBeat.dotOpacityAt(ms),
                    ),
                  ),
                ),
                const SizedBox(width: AppTheme.spaceMd),
                tile(
                  key: channelKey,
                  child: PostDeeArtLogo(platform: platform, size: _slot),
                  corner: ConnectGuideBeat.badgeShownAt(ms)
                      ? const PostDeeSpringPop(
                          key: badgeKey,
                          from: 0.4,
                          child: _LinkedBadge(),
                        )
                      : null,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The flat line between the tiles: a track, its drawn part and a dot on
/// the drawn part's head. Its own size never changes.
class _LinkTrack extends StatelessWidget {
  const _LinkTrack({required this.drawn, required this.dotOpacity});

  final double drawn;
  final double dotOpacity;

  @override
  Widget build(BuildContext context) {
    const bar = ConnectGuideArt._bar;
    const dot = ConnectGuideArt._dot;
    return SizedBox(
      key: ConnectGuideArt.trackKey,
      height: dot,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final head = width * drawn.clamp(0.0, 1.0);
          final barShape = BorderRadius.circular(AppTheme.pillRadius);
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: (dot - bar) / 2,
                height: bar,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                      color: AppTheme.track, borderRadius: barShape),
                ),
              ),
              Positioned(
                left: 0,
                top: (dot - bar) / 2,
                height: bar,
                width: head,
                child: DecoratedBox(
                  key: ConnectGuideArt.fillKey,
                  decoration: BoxDecoration(
                      color: AppTheme.actionBackground,
                      borderRadius: barShape),
                ),
              ),
              if (dotOpacity > 0)
                Positioned(
                  left: head - dot / 2,
                  top: 0,
                  width: dot,
                  height: dot,
                  child: Opacity(
                    key: ConnectGuideArt.dotKey,
                    opacity: dotOpacity,
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppTheme.actionBackground,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// The "linked" check on the channel tile's corner.
class _LinkedBadge extends StatelessWidget {
  const _LinkedBadge();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.actionBackground,
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Icon(
            Icons.check_rounded,
            size: ConnectGuideArt._badge * 0.64,
            color: AppTheme.onDarkPrimary,
          ),
        ),
      );
}
