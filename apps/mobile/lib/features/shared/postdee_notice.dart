import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Shared inline notice for error / empty / info states: a tinted rounded box
/// with a leading icon, a message, and an optional trailing action. Replaces the
/// per-screen copies so every banner looks and behaves the same.
///
/// Set [subtle] for plain information that needs no attention color: it draws
/// a quiet icon-and-text line without the tinted box, so errors stay the only
/// boxed notices on a screen. A subtle notice given a [color] tints its icon
/// only (a green check for "saved", an amber link for a heads-up); the text
/// stays the ordinary label colour.
class PostDeeNotice extends StatelessWidget {
  const PostDeeNotice({
    required this.message,
    super.key,
    this.icon = Icons.error_outline,
    this.color,
    this.actionLabel,
    this.onAction,
    this.subtle = false,
  });

  final String message;
  final IconData icon;

  /// Accent used for the icon, border and tint. Defaults to the error color;
  /// a [subtle] notice without one uses the muted text colour for its icon.
  final Color? color;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool subtle;

  @override
  Widget build(BuildContext context) {
    final tone = color ?? Theme.of(context).colorScheme.error;
    final hasAction = actionLabel != null && onAction != null;

    if (subtle) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceXs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color ?? AppTheme.textMuted, size: 18),
            const SizedBox(width: AppTheme.spaceSm),
            Expanded(
              child: Text(message, style: AppTheme.labelText),
            ),
          ],
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: tone.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spaceMd),
        child: Row(
          children: [
            Icon(icon, color: tone, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                    ),
              ),
            ),
            if (hasAction) ...[
              const SizedBox(width: AppTheme.spaceSm),
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(foregroundColor: tone),
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
