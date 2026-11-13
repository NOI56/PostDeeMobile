import 'package:flutter/material.dart';

import '../../core/localization/postdee_localizations.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';

/// Opens the app's standard bottom sheet: app surface, drag handle, safe area.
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
                  child: Text(
                    title,
                    maxLines: titleMaxLines,
                    overflow:
                        titleMaxLines == null ? null : TextOverflow.ellipsis,
                    style: AppTheme.sectionTitle,
                  ),
                ),
                if (subtitle != null && subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: subtitleMaxLines,
                    overflow:
                        subtitleMaxLines == null ? null : TextOverflow.ellipsis,
                    style: AppTheme.captionText.copyWith(
                      color: AppTheme.textSecondary,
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
