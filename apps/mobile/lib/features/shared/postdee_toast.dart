import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// What a bottom toast tells the member. Each tone has its own tint and icon
/// so a failure, a confirmation and a plain hint look different at a glance.
enum PostDeeToastTone {
  /// Something could not be done (a failed save, a refused request).
  error,

  /// Something finished as asked (saved, deleted, copied, sent).
  success,

  /// A neutral hint or status, including "not allowed yet" with a way out.
  info,
}

/// Margin for a toast on a screen whose Back/Next or Save buttons are part
/// of the page rather than the Scaffold's bottom bar, such as create post:
/// the toast clears those buttons, as the undo toast always has.
const postDeeToastAboveButtonsMargin = EdgeInsets.fromLTRB(16, 0, 16, 90);

/// The one bottom toast of the app (owner's pick 2026-12-01, "แบบ 3"): a
/// floating card above the tab bar and the system buttons, tinted by [tone],
/// with a leading icon. Inline boxes inside a page are `PostDeeNotice`.
///
/// Show it the usual way, so each caller keeps its own messenger handling:
/// `ScaffoldMessenger.of(context).showSnackBar(postDeeToast(Text(message)))`.
/// [content] is normally a `Text`; it takes the toast text style. Give an
/// [actionLabel] together with [onAction] for a button such as "เลิกทำ".
/// As with any SnackBar, a toast with an action stays until it is used
/// unless [persist] is false.
SnackBar postDeeToast(
  Widget content, {
  Key? key,
  PostDeeToastTone tone = PostDeeToastTone.info,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(milliseconds: 4000),
  EdgeInsetsGeometry margin = AppTheme.toastMargin,
  bool? persist,
  DismissDirection? dismissDirection,
}) {
  assert(
    (actionLabel == null) == (onAction == null),
    'Give actionLabel and onAction together.',
  );
  final (icon, ink, background, border) = switch (tone) {
    PostDeeToastTone.error => (
        Icons.error_rounded,
        AppTheme.danger,
        AppTheme.toastErrorBackground,
        AppTheme.toastErrorBorder,
      ),
    PostDeeToastTone.success => (
        Icons.check_circle_rounded,
        AppTheme.statusDoneInk,
        AppTheme.toastSuccessBackground,
        AppTheme.toastSuccessBorder,
      ),
    PostDeeToastTone.info => (
        Icons.info_rounded,
        AppTheme.statusNeutralInk,
        AppTheme.toastInfoBackground,
        AppTheme.toastInfoBorder,
      ),
  };
  // A grey button label reads as disabled, so a neutral toast's action takes
  // the app's green ink instead of its grey icon colour.
  final actionInk = tone == PostDeeToastTone.info ? AppTheme.accentCyanInk : ink;
  return SnackBar(
    key: key,
    behavior: SnackBarBehavior.floating,
    margin: margin,
    padding: EdgeInsetsDirectional.fromSTEB(
        14, 13, actionLabel == null ? AppTheme.spaceLg : AppTheme.spaceSm, 13),
    duration: duration,
    persist: persist,
    dismissDirection: dismissDirection,
    backgroundColor: background,
    elevation: 3,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      side: BorderSide(color: border),
    ),
    content: Row(
      children: [
        Icon(
          icon,
          key: ValueKey('postdee-toast-icon-${tone.name}'),
          size: 22,
          color: ink,
        ),
        const SizedBox(width: AppTheme.spaceMd),
        Expanded(
          child: DefaultTextStyle.merge(
            style: AppTheme.toastText(AppTheme.textPrimary),
            child: content,
          ),
        ),
      ],
    ),
    action: actionLabel == null || onAction == null
        ? null
        : SnackBarAction(
            label: actionLabel,
            textColor: actionInk,
            onPressed: onAction,
          ),
  );
}
