import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Decorative artwork for one onboarding step.
///
/// The flow only knows this constructor: it passes the zero-based [step] and
/// the [height] of the art slot. The artwork itself is purely decorative, so it
/// is hidden from screen readers; the step title carries the meaning.
class OnboardingStepArt extends StatelessWidget {
  const OnboardingStepArt({super.key, required this.step, required this.height});

  final int step;
  final double height;

  static const _icons = [
    Icons.hub_outlined,
    Icons.movie_outlined,
    Icons.calendar_month_outlined,
  ];

  // The mint tile's design size; it shrinks when the slot is shorter.
  static const _tileSize = 128.0;

  @override
  Widget build(BuildContext context) {
    final side = height < _tileSize ? height : _tileSize;
    final scale = side / _tileSize;
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: Center(
          child: Container(
            width: side,
            height: side,
            decoration: BoxDecoration(
              color: AppTheme.mint,
              borderRadius: BorderRadius.circular(36 * scale),
            ),
            child: Icon(
              _icons[step.clamp(0, _icons.length - 1)],
              size: 62 * scale,
              color: AppTheme.accentCyanInk,
            ),
          ),
        ),
      ),
    );
  }
}
