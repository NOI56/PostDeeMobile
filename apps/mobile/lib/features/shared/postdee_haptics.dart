import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Light touch feedback for the few moments that matter.
///
/// The phone's vibration settings decide whether anything is felt.
abstract final class PostDeeHaptics {
  /// Switching to another bottom-nav tab.
  static void selection(BuildContext context) =>
      _send(context, HapticFeedback.selectionClick);

  /// The main create action.
  static void primary(BuildContext context) =>
      _send(context, HapticFeedback.lightImpact);

  /// A post the server accepted.
  static void success(BuildContext context) =>
      _send(context, HapticFeedback.mediumImpact);

  /// A post that failed, or went out to only some channels.
  static void failure(BuildContext context) =>
      _send(context, HapticFeedback.vibrate);

  static void _send(BuildContext context, Future<void> Function() feedback) {
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) return;
    unawaited(_tryFeedback(feedback));
  }

  static Future<void> _tryFeedback(Future<void> Function() feedback) async {
    try {
      await feedback();
    } on PlatformException {
      // Optional feedback must never interrupt the action.
    } on MissingPluginException {
      // Some platforms do not provide haptics.
    }
  }
}
