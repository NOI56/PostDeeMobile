import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'postdee_line_breaks.dart';
import 'postdee_motion.dart';
import 'postdee_spring_motion.dart';

class PostDeeCard extends StatelessWidget {
  const PostDeeCard({
    required this.child,
    super.key,
    this.padding = const EdgeInsets.all(AppTheme.spaceLg),
    this.glowColor,
    this.radius = AppTheme.cardRadius,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? glowColor;
  final double radius;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    // Flat surface with a hairline border, like every other card. A drop
    // shadow under some cards and not others made screens look unrelated;
    // glowColor stays on the API but is not painted. A Material surface keeps
    // list-tile ink visible on top of the card colour.
    return Material(
      color: AppTheme.glass,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: borderColor ?? AppTheme.border),
      ),
      child: Padding(
        padding: padding,
        child: child,
      ),
    );
  }
}

class PostDeeGradientButton extends StatefulWidget {
  const PostDeeGradientButton({
    required this.label,
    required this.onPressed,
    super.key,
    this.icon,
    this.height = 44,
    this.labelMaxLines = 1,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double? height;
  final int? labelMaxLines;

  /// Shows a disabled button as working on something: mint with a deep-green
  /// label and no icon, so a progress label stays readable. A plainly
  /// disabled button keeps the grey look; an enabled one ignores this.
  final bool busy;

  @override
  State<PostDeeGradientButton> createState() => _PostDeeGradientButtonState();
}

/// How the button looks for one label.
typedef _GradientButtonLook = ({
  String label,
  IconData? icon,
  Color background,
  Color foreground,
});

class _PostDeeGradientButtonState extends State<PostDeeGradientButton>
    with SingleTickerProviderStateMixin {
  // Runs while a new label replaces the old one; at rest it holds 1.
  late final AnimationController _swap;
  _GradientButtonLook? _outgoing;

  @override
  void initState() {
    super.initState();
    _swap = AnimationController(
        vsync: this, duration: PostDeeMotion.stateChange, value: 1)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed &&
            _outgoing != null &&
            mounted) {
          setState(() => _outgoing = null);
        }
      });
  }

  _GradientButtonLook _lookOf(PostDeeGradientButton button) {
    final enabled = button.onPressed != null;
    final working = button.busy && !enabled;
    return (
      label: button.label,
      icon: working ? null : button.icon,
      // Same solid green and shape as the themed primary button.
      background: enabled
          ? AppTheme.actionBackground
          : (working ? AppTheme.mint : AppTheme.border),
      foreground: working ? AppTheme.accentCyanInk : Colors.white,
    );
  }

  void _settle() {
    _swap.stop();
    _swap.value = 1;
    _outgoing = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!postDeeMotionAllowed(context)) _settle();
  }

  @override
  void didUpdateWidget(covariant PostDeeGradientButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.label == widget.label) return;
    if (!postDeeMotionAllowed(context)) {
      _settle();
      return;
    }
    // Cross-fade in place: the old label leaves quickly while the new one
    // arrives. Only the new label sizes the button.
    _outgoing = _lookOf(oldWidget);
    _swap.forward(from: 0);
  }

  @override
  void dispose() {
    _swap.dispose();
    super.dispose();
  }

  TextStyle _labelStyle(_GradientButtonLook look) =>
      TextStyle(color: look.foreground, fontWeight: FontWeight.w700);

  /// The leaving label, painted without a Text widget or semantics so only
  /// the current label is read or found.
  Widget _ghost(BuildContext context, _GradientButtonLook look) {
    final base = Theme.of(context).textTheme.labelLarge ??
        DefaultTextStyle.of(context).style;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (look.icon != null) ...[
              Icon(look.icon, color: look.foreground, size: 18),
              const SizedBox(width: AppTheme.spaceSm),
            ],
            Flexible(
              child: RichText(
                text: TextSpan(
                    text: look.label, style: base.merge(_labelStyle(look))),
                maxLines: widget.labelMaxLines,
                overflow: widget.labelMaxLines == null
                    ? TextOverflow.clip
                    : TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                textScaler: MediaQuery.textScalerOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final look = _lookOf(widget);
    return AnimatedBuilder(
      animation: _swap,
      builder: (context, _) {
        final outgoing = _outgoing;
        final progress = _swap.value;
        final arrive = outgoing == null
            ? 1.0
            : PostDeeMotion.enter.transform(progress);
        final leaveProgress = (progress *
                PostDeeMotion.stateChange.inMicroseconds /
                PostDeeMotion.stateExit.inMicroseconds)
            .clamp(0.0, 1.0);
        final leave = outgoing == null
            ? 0.0
            : 1 - PostDeeMotion.exit.transform(leaveProgress);
        final background = outgoing == null
            ? look.background
            : Color.lerp(outgoing.background, look.background, arrive)!;
        final working = widget.busy && widget.onPressed == null;
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            color: background,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: widget.height ?? 48),
            child: SizedBox(
              height: widget.height,
              child: Stack(
                fit: StackFit.passthrough,
                alignment: Alignment.center,
                children: [
                  TextButton.icon(
                    onPressed: widget.onPressed,
                    // A working button drops its icon so the label sits in
                    // the middle; a plain one keeps its spacing without one.
                    icon: working
                        ? null
                        : look.icon == null
                            ? const SizedBox.shrink()
                            : Opacity(
                                opacity: arrive,
                                child: Icon(look.icon,
                                    color: look.foreground, size: 18),
                              ),
                    label: Opacity(
                      opacity: arrive,
                      child: PostDeeBalancedWrap(child: Text(
                        look.label,
                        maxLines: widget.labelMaxLines,
                        overflow: widget.labelMaxLines == null
                            ? TextOverflow.clip
                            : TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: _labelStyle(look),
                      )),
                    ),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                      ),
                    ),
                  ),
                  if (outgoing != null && leave > 0)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ExcludeSemantics(
                          child: Opacity(
                            opacity: leave,
                            child: _ghost(context, outgoing),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class PostDeeSoftPill extends StatelessWidget {
  const PostDeeSoftPill({
    required this.label,
    super.key,
    this.icon,
    this.color = AppTheme.accent,
    this.isSelected = false,
  });

  final String label;
  final IconData? icon;
  final Color color;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    // On light surfaces a faint glass fill + low-alpha border nearly disappears,
    // so an unselected pill uses a soft tint of its own accent and a stronger
    // border there. Dark mode keeps the original glass look.
    final isLight = AppTheme.isLightMode;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.pillRadius),
        gradient: isSelected ? AppTheme.brandGradient : null,
        color: isSelected
            ? null
            : (isLight
                ? color.withValues(alpha: 0.12)
                : AppTheme.glassDeep.withValues(alpha: 0.82)),
        border: Border.all(
          color: isSelected
              ? Colors.transparent
              : color.withValues(alpha: isLight ? 0.55 : 0.28),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                color: isSelected ? Colors.white : color,
                size: 15,
              ),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: AppTheme.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PostDeeSectionHeader extends StatelessWidget {
  const PostDeeSectionHeader({
    required this.title,
    super.key,
    this.trailing,
  });

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: PostDeeBalancedWrap(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}
