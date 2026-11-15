import 'dart:typed_data';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/theme/app_theme.dart';
import 'post_video_thumbnail.dart';
import 'postdee_motion.dart';
import 'postdee_spring_motion.dart';

/// The hero tag for one post's clip in one place, for example
/// `PostDeeSharedClipTag('home-latest-post', post.id)`. The scope keeps the
/// tag unique when the same post is listed by more than one section.
@immutable
class PostDeeSharedClipTag {
  const PostDeeSharedClipTag(this.scope, this.postId);

  final String scope;
  final String postId;

  @override
  bool operator ==(Object other) =>
      other is PostDeeSharedClipTag &&
      other.scope == scope &&
      other.postId == postId;

  @override
  int get hashCode => Object.hash(PostDeeSharedClipTag, scope, postId);

  @override
  String toString() => 'PostDeeSharedClipTag($scope, $postId)';
}

/// What a [PostDeeSharedClip] currently shows, so its flight can draw the
/// same picture without loading anything new. [PostVideoThumbnail] fills it
/// in when it sits inside a shared clip.
class PostDeeSharedClipSlot {
  /// The post's still saved on the phone, when the clip shows it.
  Uint8List? still;
  Uri? coverUrl;
  int? coverCacheWidth;

  /// Whether this clip's own placeholder draws a play icon.
  bool placeholderIcon = false;

  VideoPlayerController? Function()? _readyVideo;

  /// The paused player whose frame is on screen now, if any. The flight
  /// shows this same player's frame; it never creates a player of its own.
  VideoPlayerController? get readyVideo => _readyVideo?.call();

  void attachVideo(VideoPlayerController? Function() readyVideo) =>
      _readyVideo = readyVideo;

  void detachVideo(VideoPlayerController? Function() readyVideo) {
    if (_readyVideo == readyVideo) _readyVideo = null;
  }
}

/// A post's clip that travels between two screens: wrap the thumbnail on
/// the list and the preview on the detail screen with the same [tag].
///
/// The flight starts with what the leaving screen showed (its cover, its
/// paused frame or the quiet placeholder) and fades in what the arriving
/// screen shows only once that is ready, so it is never blank. Both screens
/// keep their own picture alive during the flight, so no player is created
/// or disposed by the move. Overlays outside the wrapper, such as a play
/// button, stay with their page. With reduced motion there is no flight.
class PostDeeSharedClip extends StatefulWidget {
  const PostDeeSharedClip({
    super.key,
    required this.tag,
    required this.child,
    this.borderRadius = AppTheme.radiusMd,
    this.landing = PostDeeMotion.sharedArrive,
    this.coverUrl,
    this.coverCacheWidth,
  });

  final Object tag;
  final Widget child;

  /// Corner radius of [child]; the flight's corners move between the two.
  final double borderRadius;

  /// How long a flight that ends at this clip takes. Opening a screen uses
  /// [PostDeeMotion.sharedArrive]; returning to a list uses the shorter
  /// [PostDeeMotion.sharedReturn].
  final Duration landing;

  /// A cover [child] draws without [PostVideoThumbnail], for the flight.
  final Uri? coverUrl;
  final int? coverCacheWidth;

  static PostDeeSharedClipSlot? slotOf(BuildContext context) => context
      .getInheritedWidgetOfExactType<_PostDeeSharedClipScope>()
      ?.slot;

  @override
  State<PostDeeSharedClip> createState() => _PostDeeSharedClipState();
}

class _PostDeeSharedClipState extends State<PostDeeSharedClip> {
  final _childKey = GlobalKey(debugLabel: 'PostDeeSharedClip child');
  final _slot = PostDeeSharedClipSlot();
  Curve _curve = PostDeeMotion.enter;

  // The flight runs on the page route's clock (both pages use the same
  // page transition, so this route's duration matches the one that flies).
  // The clip lands within [PostDeeSharedClip.landing] and then holds still
  // while the page transition finishes.
  Curve _landingCurve(BuildContext context) {
    final route = ModalRoute.of(context);
    final routeDuration =
        route is PageRoute ? route.transitionDuration : Duration.zero;
    if (routeDuration <= widget.landing) return PostDeeMotion.enter;
    return Interval(
      0,
      widget.landing.inMicroseconds / routeDuration.inMicroseconds,
      curve: PostDeeMotion.enter,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.coverUrl != null) {
      _slot
        ..coverUrl = widget.coverUrl
        ..coverCacheWidth = widget.coverCacheWidth;
    }
    final curve = _curve = _landingCurve(context);
    return HeroMode(
      enabled: postDeeMotionAllowed(context),
      child: Hero(
        tag: widget.tag,
        createRectTween: (begin, end) =>
            _CurvedRectTween(begin: begin, end: end, curve: curve),
        flightShuttleBuilder: _buildFlight,
        // Both ends keep their picture (and any paused player) alive but
        // hidden while the flight draws it, so nothing reloads on landing.
        placeholderBuilder: (context, size, child) => SizedBox.fromSize(
          size: size,
          child: Offstage(child: TickerMode(enabled: false, child: child)),
        ),
        child: KeyedSubtree(
          key: _childKey,
          child: _PostDeeSharedClipScope(slot: _slot, child: widget.child),
        ),
      ),
    );
  }

  static Widget _buildFlight(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext fromHeroContext,
    BuildContext toHeroContext,
  ) {
    final from = fromHeroContext.findAncestorStateOfType<_PostDeeSharedClipState>();
    final to = toHeroContext.findAncestorStateOfType<_PostDeeSharedClipState>();
    return _PostDeeSharedClipFlight(
      animation: animation,
      reverse: direction == HeroFlightDirection.pop,
      from: from?._slot ?? PostDeeSharedClipSlot(),
      to: to?._slot ?? PostDeeSharedClipSlot(),
      fromRadius: from?.widget.borderRadius ?? AppTheme.radiusMd,
      toRadius: to?.widget.borderRadius ?? AppTheme.radiusMd,
      curve: to?._curve ?? PostDeeMotion.enter,
    );
  }
}

class _PostDeeSharedClipScope extends InheritedWidget {
  const _PostDeeSharedClipScope({required this.slot, required super.child});

  final PostDeeSharedClipSlot slot;

  @override
  bool updateShouldNotify(_PostDeeSharedClipScope oldWidget) =>
      !identical(slot, oldWidget.slot);
}

class _CurvedRectTween extends RectTween {
  _CurvedRectTween({super.begin, super.end, required this.curve});

  final Curve curve;

  @override
  Rect? lerp(double t) => super.lerp(curve.transform(t));
}

/// The flying clip: the leaving picture, with the arriving picture fading
/// in over it once it is ready, inside corners that move between the ends.
class _PostDeeSharedClipFlight extends StatelessWidget {
  const _PostDeeSharedClipFlight({
    required this.animation,
    required this.reverse,
    required this.from,
    required this.to,
    required this.fromRadius,
    required this.toRadius,
    required this.curve,
  });

  final Animation<double> animation;
  final bool reverse;
  final PostDeeSharedClipSlot from;
  final PostDeeSharedClipSlot to;
  final double fromRadius;
  final double toRadius;
  final Curve curve;

  static const _arrivingFade = Interval(.3, 1);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final t = reverse ? 1 - animation.value : animation.value;
          final progress = curve.transform(t.clamp(0.0, 1.0));
          return ClipRRect(
            key: const ValueKey('postdee-shared-clip-flight'),
            borderRadius: BorderRadius.circular(
                lerpDouble(fromRadius, toRadius, progress)!),
            child: ColoredBox(
              color: AppTheme.glassDeep,
              child: Stack(fit: StackFit.expand, children: [
                _ClipPicture(slot: from, fallbackSurface: true),
                PostDeeFade(
                  opacity: _arrivingFade.transform(progress),
                  child: _ClipPicture(slot: to, fallbackSurface: false),
                ),
              ]),
            ),
          );
        },
      );
}

/// Draws what a slot shows without creating a player or a new download:
/// the same saved still, the same paused player's frame, or the same cover
/// from the image cache.
class _ClipPicture extends StatelessWidget {
  const _ClipPicture({required this.slot, required this.fallbackSurface});

  final PostDeeSharedClipSlot slot;

  /// The leaving side falls back to the quiet placeholder surface; the
  /// arriving side shows nothing until its picture is ready.
  final bool fallbackSurface;

  Widget _fallback() => fallbackSurface
      ? PostVideoThumbnailPlaceholder(showIcon: slot.placeholderIcon)
      : const SizedBox.shrink();

  @override
  Widget build(BuildContext context) {
    final still = slot.still;
    if (still != null) {
      return Image.memory(
        still,
        key: const ValueKey('postdee-shared-clip-still'),
        fit: BoxFit.cover,
        gaplessPlayback: true,
        excludeFromSemantics: true,
        errorBuilder: (context, error, stackTrace) => _fallback(),
      );
    }
    final video = slot.readyVideo;
    if (video != null) {
      final size = video.value.size;
      return FittedBox(
        key: const ValueKey('postdee-shared-clip-video'),
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: VideoPlayer(video),
        ),
      );
    }
    final cover = slot.coverUrl;
    if (cover == null) return _fallback();
    return Image.network(
      cover.toString(),
      key: const ValueKey('postdee-shared-clip-cover'),
      fit: BoxFit.cover,
      cacheWidth: slot.coverCacheWidth,
      excludeFromSemantics: true,
      gaplessPlayback: true,
      frameBuilder: (context, child, frame, synchronouslyLoaded) =>
          synchronouslyLoaded || frame != null ? child : _fallback(),
      errorBuilder: (context, error, stackTrace) => _fallback(),
    );
  }
}

/// Shows an overlay that sits on a shared clip, such as a play button, once
/// the page has arrived: the flying clip covers it until then, so it fades
/// in over [PostDeeMotion.contentFade] instead of popping in when the flight
/// ends. Without a running page transition or with reduced motion it simply
/// shows.
class PostDeeSharedClipOverlay extends StatefulWidget {
  const PostDeeSharedClipOverlay({super.key, required this.child});

  final Widget child;

  @override
  State<PostDeeSharedClipOverlay> createState() =>
      _PostDeeSharedClipOverlayState();
}

class _PostDeeSharedClipOverlayState extends State<PostDeeSharedClipOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: PostDeeMotion.contentFade,
    value: 1,
  );
  Animation<double>? _route;
  bool _checked = false;

  void _routeStatus(AnimationStatus status) {
    if (status.isCompleted) {
      _route?.removeStatusListener(_routeStatus);
      _route = null;
      _fade.forward();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_checked) {
      if (!postDeeMotionAllowed(context)) _fade.value = 1;
      return;
    }
    _checked = true;
    final modal = ModalRoute.of(context);
    final route = modal?.animation;
    // A page that is being pushed is first built offstage (where its
    // animation reads as complete) so heroes can measure it.
    final arriving = route != null &&
        (modal!.offstage ||
            route.status == AnimationStatus.forward ||
            route.isDismissed);
    if (!arriving || !postDeeMotionAllowed(context)) return;
    _fade.value = 0;
    _route = route..addStatusListener(_routeStatus);
  }

  @override
  void dispose() {
    _route?.removeStatusListener(_routeStatus);
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _fade,
        child: widget.child,
        builder: (context, child) => PostDeeFade(
          opacity: PostDeeMotion.enter.transform(_fade.value),
          child: child,
        ),
      );
}
