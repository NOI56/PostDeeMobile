import 'dart:async';

import 'package:flutter/material.dart';
import 'postdee_toast.dart';

void showPostDeeUndoToast(
  BuildContext context, {
  required String message,
  String undoLabel = 'เลิกทำ',
  FutureOr<void> Function()? onUndo,
  // What the message is about, as in postDeeToast.
  IconData? icon,
  Widget? picture,
  // The default (postDeeToastAboveButtonsMargin) clears the bottom action
  // buttons of screens without the tab bar. On a tab screen the shell
  // Scaffold already lifts the toast above the tab bar, so callers there pass
  // a small gap to sit the toast right on top of it.
  double bottomMargin = 90,
  Duration duration = const Duration(milliseconds: 4500),
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      postDeeToast(
        Text(message),
        key: const ValueKey('postdee-undo-toast'),
        tone: PostDeeToastTone.success,
        icon: icon,
        picture: picture,
        margin: EdgeInsets.fromLTRB(16, 0, 16, bottomMargin),
        duration: duration,
        persist: false,
        dismissDirection: DismissDirection.none,
        actionLabel: onUndo == null ? null : undoLabel,
        onAction:
            onUndo == null ? null : () => unawaited(Future.sync(onUndo)),
      ),
    );
}
