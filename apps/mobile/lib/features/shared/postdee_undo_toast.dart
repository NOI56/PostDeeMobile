import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

void showPostDeeUndoToast(
  BuildContext context, {
  required String message,
  String undoLabel = 'เลิกทำ',
  FutureOr<void> Function()? onUndo,
}) {
  final messenger = ScaffoldMessenger.of(context);
  final successColor = AppTheme.statusDoneInk;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        key: const ValueKey('postdee-undo-toast'),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 90),
        padding: const EdgeInsets.fromLTRB(16, 11, 8, 11),
        duration: const Duration(milliseconds: 4500),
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
