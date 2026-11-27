import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

void showPostDeeUndoToast(
  BuildContext context, {
  required String message,
  String undoLabel = 'เลิกทำ',
  FutureOr<void> Function()? onUndo,
  // 90 clears the bottom action buttons of screens without the tab bar. On a
  // tab screen the shell Scaffold already lifts the toast above the tab bar,
  // so callers there pass a small gap to sit the toast right on top of it.
  double bottomMargin = 90,
  Duration duration = const Duration(milliseconds: 4500),
}) {
  final messenger = ScaffoldMessenger.of(context);
  final successColor = AppTheme.statusDoneInk;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        key: const ValueKey('postdee-undo-toast'),
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.fromLTRB(16, 0, 16, bottomMargin),
        padding: const EdgeInsets.fromLTRB(16, 11, 8, 11),
        duration: duration,
        persist: false,
        dismissDirection: DismissDirection.none,
        backgroundColor: Color.alphaBlend(AppTheme.sel, AppTheme.charcoal),
        elevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          side: BorderSide(color: AppTheme.border),
        ),
        content: Row(
          children: [
            Icon(
              Icons.check_circle_rounded,
              size: 20,
              color: successColor,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: AppTheme.uiFont(
                  color: AppTheme.textPrimary,
                  fontSize: AppTheme.fontLabel,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        action: onUndo == null
            ? null
            : SnackBarAction(
                label: undoLabel,
                textColor: successColor,
                onPressed: () => unawaited(Future.sync(onUndo)),
              ),
      ),
    );
}
