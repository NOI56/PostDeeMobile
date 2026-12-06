import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'postdee_line_breaks.dart';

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

/// How long a toast with a button stays by default: long enough to read it
/// and reach the button (Material 3's long snackbar time), then it leaves by
/// itself. A plain toast stays 4 seconds.
const postDeeActionToastDuration = Duration(seconds: 10);

/// The one bottom toast of the app (owner's pick 2026-12-01, "แบบ 3"): a
/// floating card above the tab bar and the system buttons, tinted by [tone],
/// with a leading icon. Inline boxes inside a page are `PostDeeNotice`.
///
/// Show it the usual way, so each caller keeps its own messenger handling:
/// `ScaffoldMessenger.of(context).showSnackBar(postDeeToast(Text(message)))`.
/// [content] is normally a `Text`; it takes the toast text style. Give an
/// [actionLabel] together with [onAction] for a button such as "เลิกทำ".
/// Every toast leaves by itself after [duration] ([postDeeActionToastDuration]
/// by default when it has a button), unlike a bare SnackBar with an action,
/// which would stay on screen until it is used. Pass [persist] true only for
/// a toast that must wait for the member.
SnackBar postDeeToast(
  Widget content, {
  Key? key,
  PostDeeToastTone tone = PostDeeToastTone.info,
  String? actionLabel,
  VoidCallback? onAction,
  Duration? duration,
  EdgeInsetsGeometry margin = AppTheme.toastMargin,
  bool persist = false,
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
    duration: duration ??
        (actionLabel == null
            ? const Duration(milliseconds: 4000)
            : postDeeActionToastDuration),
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
            // A plain Text message keeps a word or two off a lone last line.
            child: PostDeeBalancedWrap(child: content),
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
