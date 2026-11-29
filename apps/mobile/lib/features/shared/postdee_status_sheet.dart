import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'postdee_press_feedback.dart';
import 'postdee_sheet.dart';

class PostDeeStatusSheetData {
  const PostDeeStatusSheetData({
    required this.icon,
    required this.iconColor,
    required this.iconTint,
    required this.title,
    required this.body,
    required this.primaryLabel,
    this.secondaryLabel = 'ปิด',
  });

  final IconData icon;
  final Color iconColor;
  final Color iconTint;
  final String title;
  final String body;
  final String primaryLabel;
  final String? secondaryLabel;
}

Future<bool?> showPostDeeStatusSheet(
  BuildContext context, {
  required PostDeeStatusSheetData data,
  PostDeeStatusSheetData Function(BuildContext, PostDeeStatusSheetData)?
      localizeData,
}) {
  // A centred dialog over the whole window on the wide website.
  return showPostDeeFloatingCard<bool>(
    context: context,
    barrierColor: const Color(0xFF0A120E).withValues(alpha: 0.5),
    builder: (sheetContext) {
      final viewData = localizeData?.call(sheetContext, data) ?? data;
      return Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          18,
          18,
          18 + MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: DecoratedBox(
          key: const ValueKey('postdee-system-status-sheet'),
          decoration: BoxDecoration(
            color: AppTheme.glass,
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            boxShadow: const [
              BoxShadow(
                color: Color(0x550A120E),
                blurRadius: 50,
                spreadRadius: -16,
                offset: Offset(0, 24),
              ),
            ],
          ),
          // Scrolls only when large text makes it taller than the screen.
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: viewData.iconTint,
                    borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                  ),
                  child:
                      Icon(viewData.icon, size: 28, color: viewData.iconColor),
                ),
                const SizedBox(height: 14),
                Text(
                  viewData.title,
                  style: TextStyle(
                    fontSize: AppTheme.fontHeading,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  viewData.body,
                  style: TextStyle(
                    fontSize: AppTheme.fontLabel,
                    height: 1.55,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    if (viewData.secondaryLabel != null) ...[
                      Expanded(
                        child: SizedBox(
                          height: 50,
                          child: PostDeePressFeedback(child: OutlinedButton(
                            onPressed: () =>
                                Navigator.of(sheetContext).pop(false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.textPrimary,
                              side: BorderSide(color: AppTheme.border),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                              ),
                              textStyle: AppTheme.uiFont(
                                fontSize: AppTheme.fontBody,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            child: Text(viewData.secondaryLabel!),
                          )),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: PostDeePressFeedback(child: FilledButton(
                          onPressed: () => Navigator.of(sheetContext).pop(true),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.actionBackground,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                            ),
                            textStyle: AppTheme.uiFont(
                              fontSize: AppTheme.fontBody,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          child: Text(viewData.primaryLabel),
                        )),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
