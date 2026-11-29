import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_press_feedback.dart';

/// Copy for the clip editor and its crop screen. Thai is written at the call
/// site; English is the source other languages translate
/// (`clipEditUiTranslations` in `postdee_copy_clip_edit.dart`).
String clipEditText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

/// The clip editor's look. It is always dark, like a video editor, whatever
/// the app's theme.
abstract final class ClipEditStyle {
  static const background = Colors.black;

  /// Round buttons (close, play, undo, redo).
  static const button = Color(0xFF1E2220);

  /// The tool tiles along the bottom.
  static const tile = Color(0xFF1C201E);
  static const text = Colors.white;
  static const textSecondary = Color(0xFFA3AFA8);
  static const textDisabled = Color(0xFF5C6460);

  /// Ruler ticks and other quiet marks.
  static const tick = Color(0xFF8C9690);

  /// Outside a crop or a trimmed piece.
  static const dim = Color(0x99000000);

  /// The edge of the finished frame in the preview.
  static const frameEdge = Color(0xFF2E3431);

  /// The selection frame and its handles.
  static const selection = Colors.white;
  static const grip = Color(0xFF2A302C);

  /// A short confirmation, such as "Clip split".
  static const toast = Color(0xF01E2220);
  static const toastIcon = Color(0xFF6EE0B2);

  static const buttonSize = 44.0;
  static const tileWidth = 79.0;
  static const tileHeight = 58.0;
  static const tileRadius = AppTheme.radiusMd;

  /// Dark colours for Material widgets inside the editor (snack bars,
  /// dialogs, progress), so they never come out in the light theme.
  static ThemeData theme(ThemeData base) => base.copyWith(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: background,
        colorScheme: base.colorScheme.copyWith(
          brightness: Brightness.dark,
          surface: tile,
          onSurface: text,
          onSurfaceVariant: textSecondary,
        ),
        iconTheme: const IconThemeData(color: text),
      );
}

/// A 44 dp round button on the editor's dark background.
class ClipEditRoundButton extends StatelessWidget {
  const ClipEditRoundButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.light = false,
    this.iconSize = 24,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  /// White with a dark icon, for the action that moves on (next, done).
  final bool light;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final background = light ? Colors.white : ClipEditStyle.button;
    final foreground = light ? const Color(0xFF111111) : ClipEditStyle.text;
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
            shape: const CircleBorder(),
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
          borderRadius: BorderRadius.circular(ClipEditStyle.tileRadius),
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
