import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// A shimmering placeholder block shown while real content loads. Reuse for any
/// loading state instead of a bare spinner so the layout settles in place.
class PostDeeSkeleton extends StatefulWidget {
  const PostDeeSkeleton({
    super.key,
    this.width,
    this.height = 14,
    this.radius = 8,
    this.animate = true,
  });

  final double? width;
  final double height;
  final double radius;
  final bool animate;

  @override
  State<PostDeeSkeleton> createState() => _PostDeeSkeletonState();
}

class _PostDeeSkeletonState extends State<PostDeeSkeleton>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  bool _resumed = true;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _resumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateAnimation();
  }

  @override
  void didUpdateWidget(covariant PostDeeSkeleton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateAnimation();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _updateAnimation();
  }

  void _updateAnimation() {
    final shouldAnimate = widget.animate &&
        _resumed &&
        TickerMode.valuesOf(context).enabled &&
        !(MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    if (shouldAnimate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!shouldAnimate) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = AppTheme.textMuted.withValues(alpha: 0.16);
    final highlight = AppTheme.textMuted.withValues(alpha: 0.32);

    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [base, highlight, base],
                stops: const [0.25, 0.5, 0.75],
                transform: _SkeletonSweep(_controller.value),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SkeletonSweep extends GradientTransform {
  const _SkeletonSweep(this.progress);

  final double progress;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    return Matrix4.translationValues(bounds.width * (progress * 2 - 1), 0, 0);
  }
}

/// One loading area made of skeleton blocks. Screen readers hear [label]
/// once; the blocks themselves are hidden from them.
class PostDeeSkeletonRegion extends StatelessWidget {
  const PostDeeSkeletonRegion({
    super.key,
    required this.label,
    required this.child,
  });

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: true,
      label: label,
      child: ExcludeSemantics(child: child),
    );
  }
}

/// A skeleton stand-in for one line of text drawn in [style].
///
/// The line box is as tall as a real line of that text at the current text
/// scale, so a skeleton row matches the row it replaces and grows with large
/// text. The visible block is about 70% of the scaled font size, centred in
/// that box. Give [width] for a fixed length or [widthFactor] for a share of
/// the available width (which must then be bounded).
class PostDeeSkeletonLine extends StatelessWidget {
  const PostDeeSkeletonLine({
    super.key,
    required this.style,
    this.width,
    this.widthFactor,
  }) : assert(width == null || widthFactor == null);

  final TextStyle style;
  final double? width;
  final double? widthFactor;

  /// The height of one laid-out line of [style] here, including the
  /// ambient [DefaultTextStyle] and the current text scale.
  static double lineHeightOf(BuildContext context, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(
          text: ' ', style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final height = painter.height;
    painter.dispose();
    return height;
  }

  @override
  Widget build(BuildContext context) {
    final fontSize = MediaQuery.textScalerOf(context).scale(
        DefaultTextStyle.of(context).style.merge(style).fontSize ??
            AppTheme.fontBody);
    final blockHeight = fontSize * 0.7;
    final block = PostDeeSkeleton(
      width: widthFactor == null ? width : null,
      height: blockHeight,
      radius: blockHeight / 2,
    );
    return SizedBox(
      height: lineHeightOf(context, style),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        widthFactor: widthFactor == null ? 1 : null,
        child: widthFactor == null
            ? block
            : FractionallySizedBox(widthFactor: widthFactor, child: block),
      ),
    );
  }
}
