import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'postdee_line_breaks.dart';

/// Shared inline notice for error / empty / info states: a tinted rounded box
/// with a leading icon, a message, and an optional trailing action. Replaces the
/// per-screen copies so every banner looks and behaves the same.
///
/// Set [subtle] for plain information that needs no attention color: it draws
/// a quiet line of text without the tinted box or an icon, so errors stay the
/// only boxed notices on a screen and the screen is not dotted with small
/// decorative icons (owner decision 2026-12-01). A subtle notice given a
/// [color] tints its text (green for "saved", amber for a heads-up); without
/// one the text stays the ordinary label colour. [icon] is drawn by the boxed
/// notice only.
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
  /// a [subtle] notice uses it for its text and, without one, keeps the
  /// ordinary label colour.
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
        child: SizedBox(
          width: double.infinity,
          child: PostDeeBalancedWrap(
            child: Text(
              message,
              style: color == null
                  ? AppTheme.labelText
                  : AppTheme.labelText.copyWith(color: color),
            ),
          ),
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
              child: PostDeeBalancedWrap(
                child: Text(
                  message,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppTheme.textSecondary,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                ),
              ),
            ),
            if (hasAction) ...[
              const SizedBox(width: AppTheme.spaceSm),
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(foregroundColor: tone),
                child: PostDeeBalancedWrap(child: Text(actionLabel!)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
