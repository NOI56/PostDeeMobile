import 'package:flutter/material.dart';

import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../web/web_page_header.dart';
import '../web/web_shell_scope.dart';
import 'web_composer_text.dart';

/// The top of the website's create-post page.
///
/// Beside the website's sidebar it is the website page header every other
/// page has (competitor study 2026-12-22): a 64 px bar whose breadcrumb names
/// the page the composer was opened from ("Calendar / Create post"). The
/// breadcrumb closes the page the way the close button did, through the same
/// leave check, and keeps its `web-composer-close` key. A page with
/// breadcrumbs has no notifications bell, by design. Narrow windows keep the
/// close button and the title.
class WebComposerHeader extends StatelessWidget {
  const WebComposerHeader({
    super.key,
    required this.pageHeader,
    required this.onClose,
  });

  /// Whether to draw the website page header ([usesPageHeader]).
  final bool pageHeader;

  /// Null while the post is being sent: the page cannot be left then.
  final VoidCallback? onClose;

  /// True beside the website's sidebar. Without the shell (a widget test)
  /// a window wide enough for the sidebar counts as beside it.
  static bool usesPageHeader(BuildContext context) {
    final scope = WebShellScope.maybeOf(context);
    if (scope != null) return PostDeeLayout.isWeb && scope.wide;
    return PostDeeLayout.isWideWeb(MediaQuery.sizeOf(context).width);
  }

  /// The page the composer was opened from: the destination the shell keeps
  /// on screen behind it, else Home (the shell's first page).
  static String originTitle(BuildContext context) {
    final scope = WebShellScope.maybeOf(context);
    return scope == null
        ? PostDeeLocalizations.of(context).navigationHome
        : webDestinationTitle(context, scope.destination);
  }

  @override
  Widget build(BuildContext context) {
    final title = webComposerText(context, 'สร้างโพสต์', 'Create post');
    if (pageHeader) {
      return PostDeeWebPageHeader(
        key: const ValueKey('web-composer-page-header'),
        title: title,
        breadcrumbs: [
          WebBreadcrumb(
            keepWordsTogether(originTitle(context)),
            key: const ValueKey('web-composer-close'),
            onPressed: onClose,
          ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppTheme.spaceSm, AppTheme.spaceSm,
          AppTheme.spaceLg, AppTheme.spaceXs),
      child: Row(children: [
        IconButton(
          key: const ValueKey('web-composer-close'),
          tooltip: webComposerText(context, 'ปิด', 'Close'),
          onPressed: onClose,
          icon: const Icon(Icons.close_rounded),
        ),
        const SizedBox(width: AppTheme.spaceXs),
        Expanded(
          child: Semantics(
            header: true,
            child: PostDeeBalancedWrap(
                child: Text(title, style: AppTheme.sectionTitle)),
          ),
        ),
      ]),
    );
  }
}
