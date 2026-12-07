import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_localizations.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import 'postdee_line_breaks.dart';

/// Opens the app's standard bottom sheet: app surface, drag handle, safe area.
///
/// In a wide browser window the same content opens as a centred dialog over
/// the whole window instead (see [PostDeeWebSheetDialog]); phones, tablets
/// and narrow browser windows keep the bottom sheet.
Future<T?> showPostDeeSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool showDragHandle = true,
  bool useSafeArea = true,
  bool isDismissible = true,
  bool enableDrag = true,
  bool useRootNavigator = false,
  RouteSettings? routeSettings,
  bool? requestFocus,
  Clip? clipBehavior,
  AnimationStyle? sheetAnimationStyle,
}) {
  if (PostDeeLayout.isWideWebWindow(context)) {
    return showDialog<T>(
      context: context,
      // Over the sidebar too: a sheet's choice is a decision for the window.
      useRootNavigator: true,
      barrierDismissible: isDismissible,
      routeSettings: routeSettings,
      requestFocus: requestFocus,
      animationStyle: sheetAnimationStyle,
      builder: (dialogContext) =>
          PostDeeWebSheetDialog(child: Builder(builder: builder)),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    builder: builder,
    backgroundColor: AppTheme.glass,
    isScrollControlled: isScrollControlled,
    showDragHandle: showDragHandle,
    useSafeArea: useSafeArea,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    useRootNavigator: useRootNavigator,
    routeSettings: routeSettings,
    requestFocus: requestFocus,
    clipBehavior: clipBehavior,
    sheetAnimationStyle: sheetAnimationStyle,
  );
}

/// A bottom sheet's content as a centred dialog on the wide website: at most
/// 560 px wide, the sheet surface with a 16 px radius and a hairline border,
/// no drag handle. The content keeps its own [PostDeeSheetHeader] (title and
/// close button) and scrolling, and is told the dialog's width as its
/// screen width, as a sheet is told the phone's.
class PostDeeWebSheetDialog extends StatelessWidget {
  const PostDeeWebSheetDialog({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      key: const ValueKey('postdee-web-sheet-dialog'),
      backgroundColor: AppTheme.glass,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(AppTheme.spaceXl),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        side: BorderSide(color: AppTheme.border),
      ),
      child: LayoutBuilder(builder: (context, constraints) {
        final width = math.min(
            PostDeeWebMetrics.sheetDialogMaxWidth, constraints.maxWidth);
        final media = MediaQuery.of(context);
        return SizedBox(
          width: width,
          child: MediaQuery(
            data: media.copyWith(size: Size(width, media.size.height)),
            child: Padding(
              // The room a drag handle leaves above a sheet's header.
              padding: const EdgeInsets.only(top: AppTheme.spaceMd),
              child: child,
            ),
          ),
        );
      }),
    );
  }
}

/// Opens a floating confirmation card (the family of
/// `showPostDeeStatusSheet`): a transparent bottom sheet on phones, tablets
/// and narrow browser windows, a centred dialog over the whole window on the
/// wide website. [builder] draws the card, margins included.
Future<T?> showPostDeeFloatingCard<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? barrierColor,
}) {
  if (PostDeeLayout.isWideWebWindow(context)) {
    return showDialog<T>(
      context: context,
      useRootNavigator: true,
      barrierColor: barrierColor,
      builder: (dialogContext) => Dialog(
        key: const ValueKey('postdee-web-confirm-dialog'),
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        insetPadding: EdgeInsets.zero,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
              maxWidth: PostDeeWebMetrics.confirmDialogMaxWidth),
          child: Builder(builder: builder),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: barrierColor,
    builder: builder,
  );
}

/// The standard sheet header: title, optional subtitle, optional leading
/// widget (a platform logo, for example) and a close button.
///
/// Title and subtitle stop at two lines by default, so a long account name
/// cannot push a fixed-height sheet off the screen. A sheet that scrolls can
/// pass `null` for [titleMaxLines] / [subtitleMaxLines] to let its own copy
/// wrap fully and stay readable at large text sizes on a narrow phone.
class PostDeeSheetHeader extends StatelessWidget {
  const PostDeeSheetHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.onClose,
    this.showClose = true,
    this.closeLabel,
    this.closeKey,
    this.titleMaxLines = 2,
    this.subtitleMaxLines = 2,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;

  /// Defaults to `Navigator.maybePop(context)`.
  final VoidCallback? onClose;
  final bool showClose;

  /// Defaults to 'ปิด' in Thai and 'Close' otherwise.
  final String? closeLabel;

  /// Key for the close button, for sheets whose tests or callers find it.
  final Key? closeKey;

  /// Line limits; `null` lets the text wrap without truncating.
  final int? titleMaxLines;
  final int? subtitleMaxLines;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    final leading = this.leading;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
      child: Row(
        children: [
          if (leading != null) ...[
            leading,
            const SizedBox(width: AppTheme.spaceMd),
          ],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: PostDeeBalancedWrap(
                    child: Text(
                      title,
                      maxLines: titleMaxLines,
                      overflow:
                          titleMaxLines == null ? null : TextOverflow.ellipsis,
                      style: AppTheme.sectionTitle,
                    ),
                  ),
                ),
                if (subtitle != null && subtitle.isNotEmpty)
                  PostDeeBalancedWrap(
                    child: Text(
                      subtitle,
                      maxLines: subtitleMaxLines,
                      overflow: subtitleMaxLines == null
                          ? null
                          : TextOverflow.ellipsis,
                      style: AppTheme.captionText.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (showClose)
            IconButton(
              key: closeKey,
              tooltip: closeLabel ?? _defaultCloseLabel(context),
              constraints: const BoxConstraints(
                minWidth: kMinInteractiveDimension,
                minHeight: kMinInteractiveDimension,
              ),
              onPressed: onClose ?? () => Navigator.maybePop(context),
              icon: const Icon(Icons.close),
            ),
        ],
      ),
    );
  }
}

String _defaultCloseLabel(BuildContext context) {
  final languageCode =
      Localizations.of<PostDeeLocalizations>(context, PostDeeLocalizations)
              ?.locale
              .languageCode ??
          'th';
  return postDeeTextForLocale(languageCode, 'ปิด', 'Close');
}
