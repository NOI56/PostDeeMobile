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

/// Space between the two buttons when they sit side by side.
const double _buttonGap = 10;

/// Left and right padding inside each button.
const double _labelPadding = 16;

/// Whether [label] fits on one line in a button whose label area is [width].
bool _labelFitsOneLine(BuildContext context, String label, double width) {
  if (width <= 1) return false;
  final painter = TextPainter(
    text: TextSpan(text: label, style: _buttonLabelStyle()),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
    maxLines: 1,
  )..layout(maxWidth: width - 1); // 1 px slack for rounding in the button
  try {
    return !painter.didExceedMaxLines;
  } finally {
    painter.dispose();
  }
}

TextStyle _buttonLabelStyle() =>
    AppTheme.uiFont(fontSize: AppTheme.fontBody, fontWeight: FontWeight.w700);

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
            // Above the keyboard, and above the phone's own buttons or
            // gesture bar, which draw over the app on edge-to-edge Android.
            18 +
                MediaQuery.viewInsetsOf(sheetContext).bottom +
                MediaQuery.paddingOf(sheetContext).bottom,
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
                  // The buttons grow with large text instead of clipping it.
                  // They sit side by side only while both labels fit on one
                  // line; otherwise each takes the full width, one above the
                  // other, so no label breaks in two.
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
                                padding: const EdgeInsets.symmetric(
                                    horizontal: _labelPadding),
                                foregroundColor: AppTheme.textPrimary,
                                side: BorderSide(color: AppTheme.border),
                                shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(AppTheme.radiusMd),
                                ),
                                textStyle: _buttonLabelStyle(),
                              ),
                              child: PostDeeBalancedWrap(
                                  child: Text(viewData.secondaryLabel!,
                                      textAlign: TextAlign.center)),
                            )),
                          );
                    final primary = ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 50),
                      child: PostDeePressFeedback(
                          child: FilledButton(
                        key: viewData.primaryKey,
                        onPressed: () => Navigator.of(sheetContext).pop(true),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: _labelPadding),
                          backgroundColor: viewData.destructive
                              ? AppTheme.dangerFill
                              : AppTheme.actionBackground,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppTheme.radiusMd),
                          ),
                          textStyle: _buttonLabelStyle(),
                        ),
                        child: PostDeeBalancedWrap(
                            child: Text(viewData.primaryLabel,
                                textAlign: TextAlign.center)),
                      )),
                    );
                    final halfLabelWidth =
                        (constraints.maxWidth - _buttonGap) / 2 -
                            2 * _labelPadding;
                    final secondaryLabel = viewData.secondaryLabel;
                    final stack = (constraints.maxWidth < 400 &&
                            MediaQuery.textScalerOf(context).scale(14) > 20) ||
                        (secondaryLabel != null &&
                            !(_labelFitsOneLine(context, viewData.primaryLabel,
                                    halfLabelWidth) &&
                                _labelFitsOneLine(
                                    context, secondaryLabel, halfLabelWidth)));
                    if (stack) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (secondary != null) ...[
                            secondary,
                            const SizedBox(height: _buttonGap),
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
                            const SizedBox(width: _buttonGap),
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
