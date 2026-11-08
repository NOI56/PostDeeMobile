import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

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

class PostDeeGradientButton extends StatelessWidget {
  const PostDeeGradientButton({
    required this.label,
    required this.onPressed,
    super.key,
    this.icon,
    this.height = 44,
    this.labelMaxLines = 1,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double? height;
  final int? labelMaxLines;

  @override
  Widget build(BuildContext context) {
    final isEnabled = onPressed != null;

    return DecoratedBox(
      // Same solid green and shape as the themed primary button.
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        color: isEnabled ? AppTheme.actionBackground : AppTheme.border,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: height ?? 48),
        child: SizedBox(
          height: height,
          child: TextButton.icon(
            onPressed: onPressed,
            icon: icon == null
                ? const SizedBox.shrink()
                : Icon(icon, color: Colors.white, size: 18),
            label: Text(
              label,
              maxLines: labelMaxLines,
              overflow: labelMaxLines == null
                  ? TextOverflow.clip
                  : TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              ),
            ),
          ),
        ),
      ),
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
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}
