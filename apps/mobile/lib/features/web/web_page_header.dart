import 'package:flutter/material.dart';

import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_localizations.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../notifications/push_notification.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import 'web_shell_scope.dart';

/// One step before the title in a page header ("Calendar / Post details").
class WebBreadcrumb {
  const WebBreadcrumb(this.label, {this.onPressed, this.key});

  final String label;

  /// Goes back to that page; null shows the label as plain text.
  final VoidCallback? onPressed;
  final Key? key;
}

/// The bar at the top of every website page: title (with optional
/// breadcrumbs) on the left, actions on the right, an optional tab row
/// under it.
///
/// Actions are outlined 36-40 px buttons with at most one filled primary.
///
/// Inside the website shell a page without breadcrumbs (a destination such
/// as Home, Calendar or Channels) ends its actions with the notifications
/// bell ([PostDeeWebNotificationsButton]), so the bell sits in the same
/// place on every page (competitor study 2026-12-22). A bell passed in
/// [actions] moves to that place instead of showing twice; a page opened
/// from another page (with breadcrumbs) shows it only when it passes one.
class PostDeeWebPageHeader extends StatelessWidget {
  const PostDeeWebPageHeader({
    super.key,
    required this.title,
    this.breadcrumbs,
    this.actions = const [],
    this.bottom,
    this.showNotifications = true,
  });

  final String title;
  final List<WebBreadcrumb>? breadcrumbs;
  final List<Widget> actions;

  /// Usually a [PostDeeWebPageTabs].
  final Widget? bottom;

  /// Whether a destination page adds the notifications bell by itself.
  final bool showNotifications;

  @override
  Widget build(BuildContext context) {
    final crumbs = breadcrumbs ?? const <WebBreadcrumb>[];
    final passedBell =
        actions.whereType<PostDeeWebNotificationsButton>().firstOrNull;
    final bell = passedBell ??
        (showNotifications &&
                crumbs.isEmpty &&
                PostDeeWebNotificationsButton.isAvailable(context)
            ? const PostDeeWebNotificationsButton()
            : null);
    final shownActions = [
      for (final action in actions)
        if (action is! PostDeeWebNotificationsButton) action,
      if (bell != null) bell,
    ];
    final titleStyle = AppTheme.uiFont(
      fontSize: PostDeeWebMetrics.pageTitleSize,
      fontWeight: FontWeight.w700,
      color: AppTheme.textPrimary,
    );
    final crumbStyle = titleStyle.copyWith(
      fontWeight: FontWeight.w400,
      color: AppTheme.textSecondary,
    );
    final bottom = this.bottom;
    return DecoratedBox(
      key: const ValueKey('web-page-header'),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        border: Border(bottom: BorderSide(color: AppTheme.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: PostDeeWebMetrics.pageSidePadding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: PostDeeWebMetrics.headerHeight,
              child: Row(
                children: [
                  for (final crumb in crumbs) ...[
                    _Breadcrumb(crumb: crumb, style: crumbStyle),
                    ExcludeSemantics(child: PostDeeBalancedWrap(child: Text(' / ', style: crumbStyle))),
                  ],
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        key: const ValueKey('web-page-title'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: titleStyle,
                      ),
                    ),
                  ),
                  for (final action in shownActions) ...[
                    const SizedBox(width: AppTheme.spaceSm),
                    action,
                  ],
                ],
              ),
            ),
            if (bottom != null) bottom,
          ],
        ),
      ),
    );
  }
}

class _Breadcrumb extends StatelessWidget {
  const _Breadcrumb({required this.crumb, required this.style});

  final WebBreadcrumb crumb;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final onPressed = crumb.onPressed;
    if (onPressed == null) {
      return PostDeeBalancedWrap(child: Text(crumb.label, key: crumb.key, style: style));
    }
    // A borderless button sinks through the theme, so it needs no wrapper.
    return TextButton(
      key: crumb.key,
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: AppTheme.textSecondary,
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceXs),
        minimumSize: const Size(0, PostDeeWebMetrics.headerActionSize),
        textStyle: AppTheme.uiFont(
          fontSize: PostDeeWebMetrics.pageTitleSize,
          fontWeight: FontWeight.w400,
        ),
      ),
      child: PostDeeBalancedWrap(child: Text(crumb.label)),
    );
  }
}

/// A row of tabs under a page header; the selected one has a 2 px accent
/// underline.
class PostDeeWebPageTabs extends StatelessWidget {
  const PostDeeWebPageTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
    this.tabKeys,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// One key per tab, for tests and callers that find a tab.
  final List<Key>? tabKeys;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var index = 0; index < labels.length; index++) ...[
          if (index > 0) const SizedBox(width: AppTheme.spaceXl),
          _WebPageTab(
            key: tabKeys?[index],
            label: labels[index],
            selected: index == selectedIndex,
            onPressed: () => onSelected(index),
          ),
        ],
      ],
    );
  }
}

class _WebPageTab extends StatelessWidget {
  const _WebPageTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: label,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: PostDeePressFeedback(
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onPressed,
              child: Container(
                height: PostDeeWebMetrics.tabHeight,
                padding:
                    const EdgeInsets.symmetric(horizontal: AppTheme.spaceXs),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: selected ? AppTheme.accent : Colors.transparent,
                      width: PostDeeWebMetrics.tabUnderline,
                    ),
                  ),
                ),
                child: PostDeeBalancedWrap(child: Text(
                  label,
                  style: AppTheme.uiFont(
                    fontSize: AppTheme.fontButton,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: selected
                        ? AppTheme.textPrimary
                        : AppTheme.textSecondary,
                  ),
                )),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A website page's body: the page background, 24 px above and 32 px beside
/// the content, which is at most [maxWidth] wide and starts at the left
/// edge instead of sitting in a centred phone column.
///
/// [scrollable] (the default) scrolls the whole body; pass false for a child
/// that scrolls itself (a list, a split view).
class PostDeeWebPageBody extends StatelessWidget {
  const PostDeeWebPageBody({
    super.key,
    required this.child,
    this.maxWidth = PostDeeWebMetrics.pageMaxWidth,
    this.scrollable = true,
  });

  final Widget child;
  final double maxWidth;
  final bool scrollable;

  static const _padding = EdgeInsets.fromLTRB(
    PostDeeWebMetrics.pageSidePadding,
    PostDeeWebMetrics.pageTopPadding,
    PostDeeWebMetrics.pageSidePadding,
    PostDeeWebMetrics.pageTopPadding,
  );

  @override
  Widget build(BuildContext context) {
    final content = Align(
      alignment: AlignmentDirectional.topStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
    return DecoratedBox(
      key: const ValueKey('web-page-body'),
      decoration: AppTheme.screenBackground,
      child: scrollable
          ? SingleChildScrollView(padding: _padding, child: content)
          : Padding(padding: _padding, child: content),
    );
  }
}

/// A phone screen inside a website page, in the phone-width column at the
/// page's left edge. The screen's own 16 px gutter lines its content up with
/// the header title.
///
/// For destination pages that still embed the phone screen; a page drawn
/// for the browser uses [PostDeeWebPageBody] instead.
class PostDeeWebPhoneScreenColumn extends StatelessWidget {
  const PostDeeWebPhoneScreenColumn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(
          start: PostDeeWebMetrics.pageSidePadding - AppTheme.spaceLg),
      child: PostDeeWebFrame(
        maxWidth: PostDeeLayout.webContentMaxWidth,
        alignment: AlignmentDirectional.topStart,
        child: child,
      ),
    );
  }
}

/// The header's notifications bell: an outlined 40 px button with the unread
/// dot Home's bell shows. It opens the list inside the content area. Needs a
/// [WebShellScope] above it ([isAvailable]).
///
/// [PostDeeWebPageHeader] adds it to destination pages by itself; a page
/// that draws its own header puts it last among its actions.
class PostDeeWebNotificationsButton extends StatelessWidget {
  const PostDeeWebNotificationsButton({super.key});

  static const _dot = 8.0;

  /// Whether [context] is inside the website shell, which the bell needs.
  static bool isAvailable(BuildContext context) =>
      WebShellScope.maybeOf(context) != null;

  @override
  Widget build(BuildContext context) {
    final scope = WebShellScope.of(context);
    final label = postDeeText(context, 'การแจ้งเตือน', 'Notifications');
    return ListenableBuilder(
      listenable: PostDeeNotificationCenter.instance,
      builder: (context, _) {
        final unread = PostDeeNotificationCenter.instance.hasUnread;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            PostDeePressFeedback(
              child: IconButton.outlined(
                key: const ValueKey('web-header-notifications'),
                tooltip: label,
                onPressed: scope.openNotifications,
                style: IconButton.styleFrom(
                  fixedSize:
                      const Size.square(PostDeeWebMetrics.headerActionSize),
                  minimumSize:
                      const Size.square(PostDeeWebMetrics.headerActionSize),
                  foregroundColor: AppTheme.textPrimary,
                  side: BorderSide(color: AppTheme.border),
                ),
                icon: const Icon(Icons.notifications_none_rounded),
              ),
            ),
            if (unread)
              PositionedDirectional(
                top: AppTheme.spaceSm,
                end: AppTheme.spaceSm,
                child: IgnorePointer(
                  child: DecoratedBox(
                    key: const ValueKey('web-header-notifications-badge'),
                    decoration: BoxDecoration(
                      color: AppTheme.danger,
                      shape: BoxShape.circle,
                      // Cut-out ring in the header colour, as on Home.
                      border: Border.all(color: AppTheme.glass, width: 2),
                    ),
                    child: const SizedBox.square(dimension: _dot),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The page title for [destination], the same words as its sidebar row and,
/// for the four tabs, the phone's bottom nav.
String webDestinationTitle(BuildContext context, WebDestination destination) {
  final l10n = PostDeeLocalizations.of(context);
  return switch (destination) {
    WebDestination.home => l10n.navigationHome,
    WebDestination.calendar => l10n.captionTab,
    WebDestination.posts => postDeeText(context, 'โพสต์ทั้งหมด', 'All posts'),
    WebDestination.channels => postDeeText(context, 'ช่องทาง', 'Channels'),
    WebDestination.storeLink => l10n.navigationStoreLink,
    WebDestination.account => l10n.navigationAccount,
  };
}

/// A destination's placeholder page: the web header and, below it, the phone
/// screen in its column. Each page file replaces this with its own layout.
class PostDeeWebPhoneScreenPage extends StatelessWidget {
  const PostDeeWebPhoneScreenPage({
    super.key,
    required this.destination,
    required this.screen,
  });

  final WebDestination destination;
  final Widget screen;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PostDeeWebPageHeader(
          title: keepWordsTogether(webDestinationTitle(context, destination)),
          actions: const [PostDeeWebNotificationsButton()],
        ),
        Expanded(child: PostDeeWebPhoneScreenColumn(child: screen)),
      ],
    );
  }
}
