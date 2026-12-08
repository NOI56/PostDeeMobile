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
    this.destructive = false,
    this.sheetKey,
    this.primaryKey,
    this.secondaryKey,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconTint;
  final String title;
  final String body;
  final String primaryLabel;
  final String? secondaryLabel;

  /// A confirm that deletes, discards or cancels something: the primary
  /// button takes the theme's error colour instead of the action green.
  final bool destructive;

  /// Optional keys for callers and tests that find the card or a button.
  final Key? sheetKey;
  final Key? primaryKey;
  final Key? secondaryKey;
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
      return KeyedSubtree(
        key: viewData.sheetKey,
        child: Padding(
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
            // The text scrolls only when large text makes the card taller
            // than the screen; the buttons stay in view below it.
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 22, 22, 0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Owner decision 2026-12-01: no decorative icon
                        // chip above the title. The icon fields stay in the
                        // data for callers.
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
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
                  // The buttons grow with large text instead of clipping it,
                  // and stack on a narrow screen with large text.
                  child: LayoutBuilder(builder: (context, constraints) {
                    final secondary = viewData.secondaryLabel == null
                        ? null
                        : ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 50),
                            child: PostDeePressFeedback(
                                child: OutlinedButton(
                              key: viewData.secondaryKey,
                              onPressed: () =>
                                  Navigator.of(sheetContext).pop(false),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppTheme.textPrimary,
                                side: BorderSide(color: AppTheme.border),
                                shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(AppTheme.radiusMd),
                                ),
                                textStyle: AppTheme.uiFont(
                                  fontSize: AppTheme.fontBody,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              child: PostDeeBalancedWrap(
                                  child: Text(viewData.secondaryLabel!)),
                            )),
                          );
                    final primary = ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 50),
                      child: PostDeePressFeedback(
                          child: FilledButton(
                        key: viewData.primaryKey,
                        onPressed: () => Navigator.of(sheetContext).pop(true),
                        style: FilledButton.styleFrom(
                          backgroundColor: viewData.destructive
                              ? AppTheme.dangerFill
                              : AppTheme.actionBackground,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppTheme.radiusMd),
                          ),
                          textStyle: AppTheme.uiFont(
                            fontSize: AppTheme.fontBody,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: PostDeeBalancedWrap(
                            child: Text(viewData.primaryLabel)),
                      )),
                    );
                    final stack = constraints.maxWidth < 400 &&
                        MediaQuery.textScalerOf(context).scale(14) > 20;
                    if (stack) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (secondary != null) ...[
                            secondary,
                            const SizedBox(height: 10),
                          ],
                          primary,
                        ],
                      );
                    }
                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (secondary != null) ...[
                            Expanded(child: secondary),
                            const SizedBox(width: 10),
                          ],
                          Expanded(child: primary),
                        ],
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
