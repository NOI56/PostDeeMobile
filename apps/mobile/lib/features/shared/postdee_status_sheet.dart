import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'postdee_line_breaks.dart';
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
            // Flat card with a hairline edge; the dimmed barrier already
            // sets it apart (owner decision 2026-12-01: no drop shadow).
            border: Border.all(color: AppTheme.border),
          ),
          // Scrolls only when large text makes it taller than the screen.
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Owner decision 2026-12-01: no decorative icon chip above
                // the title. The icon fields stay in the data for callers.
                PostDeeBalancedWrap(
                  child: Text(
                    viewData.title,
                    style: TextStyle(
                      fontSize: AppTheme.fontHeading,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                PostDeeBalancedWrap(
                  child: Text(
                    viewData.body,
                    style: TextStyle(
                      fontSize: AppTheme.fontLabel,
                      height: 1.55,
                      color: AppTheme.textSecondary,
                    ),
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
                            child: PostDeeBalancedWrap(child: Text(viewData.secondaryLabel!)),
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
                          child: PostDeeBalancedWrap(child: Text(viewData.primaryLabel)),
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
