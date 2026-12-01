import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_press_feedback.dart';

/// Copy for the clip editor and its crop screen. Thai is written at the call
/// site; English is the source other languages translate
/// (`clipEditUiTranslations` in `postdee_copy_clip_edit.dart`).
String clipEditText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

/// The clip editor's look. It follows the app's theme: light pages, cards and
/// the app green in light mode, the dark palette in dark mode (owner
/// decision 2026-11-29). Only the video itself sits on black, because the
/// finished clip's bars are black.
abstract final class ClipEditStyle {
  /// The page, like every other full-screen flow.
  static Color get background => AppTheme.pitchBlack;

  /// Round buttons (close, play, undo, redo) and the tool tiles: the app's
  /// flat card surface with its hairline border.
  static Color get button => AppTheme.glass;
  static Color get tile => AppTheme.glass;
  static Color get border => AppTheme.border;

  static Color get text => AppTheme.textPrimary;
  static Color get textSecondary => AppTheme.textSecondary;
  static Color get textDisabled =>
      AppTheme.textMuted.withValues(alpha: AppTheme.isLightMode ? 0.45 : 0.6);

  /// Ruler ticks and other quiet marks.
  static Color get tick => AppTheme.textMuted;

  /// Outside a crop, drawn over the video.
  static const dim = Color(0x99000000);

  /// The edge of the finished frame where it leaves black bands on the
  /// stage: a soft light line, since the stage is black in both themes.
  static const frameEdge = Color(0x33FFFFFF);

  /// The video area and its black bars.
  static const video = Colors.black;

  /// Before a still frame arrives.
  static Color get placeholder => AppTheme.track;

  /// The play line across the strip.
  static Color get playLine => AppTheme.textPrimary;

  /// The selection frame and its handles: the app's action green, with a
  /// white grip on the handles.
  static const selection = AppTheme.actionBackground;
  static const grip = Colors.white;

  /// Marks drawn over the video itself (the crop grid, the crop badge on a
  /// piece), so white in both themes. The crop frame and its corners use
  /// [selection].
  static const cropFrame = Colors.white;

  /// A short confirmation, such as "Clip split".
  static Color get toast => AppTheme.glass;
  static Color get toastIcon => AppTheme.accentCyanInk;

  /// Dims the page while the edited clip is prepared.
  static const scrim = Color(0x8A000000);

  static const buttonSize = 44.0;
  static const tileWidth = 79.0;
  static const tileHeight = 58.0;
  static const tileRadius = AppTheme.radiusMd;

  /// The app theme with the editor's page colour.
  static ThemeData theme(ThemeData base) =>
      base.copyWith(scaffoldBackgroundColor: background);
}

/// A 44 dp round button: a card-surface circle, or the app green for the
/// action that moves on.
class ClipEditRoundButton extends StatelessWidget {
  const ClipEditRoundButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.primary = false,
    this.iconSize = 24,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  /// The app green with a white icon, for the action that moves on (next,
  /// done).
  final bool primary;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final background =
        primary ? AppTheme.actionBackground : ClipEditStyle.button;
    final foreground = primary ? Colors.white : ClipEditStyle.text;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        onTap: onPressed,
        excludeSemantics: true,
        child: PostDeePressFeedback(
          enabled: enabled,
          child: Material(
            color: background,
            shape: CircleBorder(
              side: primary
                  ? BorderSide.none
                  : BorderSide(color: ClipEditStyle.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: SizedBox.square(
                dimension: ClipEditStyle.buttonSize,
                child: Icon(icon,
                    size: iconSize,
                    color: enabled
                        ? foreground
                        : foreground.withValues(alpha: 0.35)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One tool along the bottom: an icon over a short label.
class ClipEditToolTile extends StatelessWidget {
  const ClipEditToolTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final color =
        onPressed == null ? ClipEditStyle.textDisabled : ClipEditStyle.text;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: PostDeePressFeedback(
        enabled: onPressed != null,
        child: Material(
          color: ClipEditStyle.tile,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ClipEditStyle.tileRadius),
            side: BorderSide(color: ClipEditStyle.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              width: ClipEditStyle.tileWidth,
              height: ClipEditStyle.tileHeight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 22, color: color),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          color: color,
                          fontSize: AppTheme.fontCaption,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
