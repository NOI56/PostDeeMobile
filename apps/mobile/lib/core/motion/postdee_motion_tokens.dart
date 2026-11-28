import 'package:flutter/animation.dart';

/// Durations and curves for continuity and state motion, so every screen
/// moves with the same feel. Motion explains where something went or what
/// changed; it never decorates an entrance.
///
/// Springs for small feedback moments live in `PostDeeSprings`
/// (`features/shared/postdee_spring_motion.dart`).
abstract final class PostDeeMotion {
  /// The incoming bottom tab fading in.
  static const Duration tabFade = Duration(milliseconds: 170);

  /// A routine state change arriving: a status word, a row collapsing.
  static const Duration stateChange = Duration(milliseconds: 200);

  /// The old state leaving, faster than the new one arrives, so the two
  /// overlap only briefly.
  static const Duration stateExit = Duration(milliseconds: 100);

  /// A list's content changing in place, such as a filter result.
  static const Duration contentFade = Duration(milliseconds: 150);

  /// The seller's clip travelling into a pushed screen.
  static const Duration sharedArrive = Duration(milliseconds: 330);

  /// The clip travelling back when that screen closes.
  static const Duration sharedReturn = Duration(milliseconds: 280);

  /// A balance rolling from its old value to the new one.
  static const Duration countRoll = Duration(milliseconds: 360);

  /// One cycle of the three typing dots while the helper writes an answer.
  static const Duration typingPulse = Duration(milliseconds: 1200);

  /// One cycle of the rings around the one control a forced guide waits for.
  static const Duration attentionPulse = Duration(milliseconds: 1500);

  /// A refused code shaking once in its boxes.
  static const Duration inputShake = Duration(milliseconds: 380);

  /// The line joining PostDee to a channel in the connect guide's picture.
  static const Duration linkDraw = Duration(milliseconds: 700);

  /// Decelerating curve for everything that arrives or moves.
  static const Curve enter = Curves.easeOutCubic;

  /// Curve for content that is leaving.
  static const Curve exit = Curves.easeOut;

  /// How far a pressed control travels inward along its longest side, in
  /// logical pixels, like a real button under a finger. The depth therefore
  /// follows size: see [pressDepthFor]. Every press sink in the app uses
  /// these through `PostDeePressFeedback`.
  static const double pressTravel = 6;

  /// The deepest a press goes: small controls (icon buttons, nav items).
  static const double pressDeepest = .90;

  /// The shallowest a press goes: wide controls (full-width buttons, rows).
  static const double pressShallowest = .97;

  /// The control sinking once the finger lands.
  static const Duration pressDown = Duration(milliseconds: 110);

  /// The control rising again after the finger lifts.
  static const Duration pressUp = Duration(milliseconds: 160);

  /// Curve for both halves of a press.
  static const Curve press = Curves.easeOutCubic;

  /// The scale a control of [size] sinks to: it moves in by [pressTravel]
  /// along its longest side, clamped between [pressDeepest] and
  /// [pressShallowest]. An empty size gets the deepest press.
  static double pressDepthFor(Size size) {
    final longest = size.longestSide;
    if (longest <= 0) return pressDeepest;
    return (1 - pressTravel / longest).clamp(pressDeepest, pressShallowest);
  }
}
