import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'postdee_spring_motion.dart';

/// The mark for something that really succeeded: a mint circle lands with
/// one small overshoot and the check draws itself from left to right, as in
/// the loading-to-success reference. It plays once when it is mounted, so
/// show it only for a result that just arrived.
///
/// The mark is decorative: the text beside it says what happened, so screen
/// readers skip it. Reduced motion, a muted ticker or [animate] set to false
/// show the settled mark at once and schedule no frames. The box is always
/// [size] square; only paint moves.
class PostDeeSuccessMark extends StatelessWidget {
  const PostDeeSuccessMark({
    super.key,
    this.size = 96,
    this.animate = true,
    this.checkKey,
  });

  /// Circle diameter.
  final double size;
  final bool animate;

  /// Key of the [Align] whose `widthFactor` is the drawn share of the check.
  final Key? checkKey;

  static const _checkShare = 54 / 96;
  static const _landFrom = .6;
  static const _drawDelay = Duration(milliseconds: 150);

  @override
  Widget build(BuildContext context) {
    final checkSize = size * _checkShare;
    // Centred at its own size, so a slot that stretches it (a dialog's icon
    // slot does) still gets a round [size] mark.
    return ExcludeSemantics(
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: PostDeeSpringValue(
          initial: _landFrom,
          target: 1,
          spring: PostDeeSprings.settle,
          animate: animate,
          builder: (context, scale, child) => Transform.scale(
            scale: scale,
            transformHitTests: false,
            child: child,
          ),
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration:
                BoxDecoration(color: AppTheme.mint, shape: BoxShape.circle),
            child: SizedBox.square(
              dimension: checkSize,
              child: Align(
                alignment: Alignment.centerLeft,
                child: PostDeeSpringValue(
                  initial: 0,
                  target: 1,
                  delay: _drawDelay,
                  spring: PostDeeSprings.draw,
                  animate: animate,
                  builder: (context, drawn, child) => ClipRect(
                    child: Align(
                      key: checkKey,
                      alignment: Alignment.centerLeft,
                      widthFactor: drawn.clamp(0.0, 1.0),
                      heightFactor: 1,
                      child: child,
                    ),
                  ),
                  child: Icon(Icons.check_rounded,
                      size: checkSize, color: AppTheme.accentCyanInk),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
