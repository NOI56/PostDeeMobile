import 'package:flutter/material.dart';

import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../posts/posts_screen.dart';
import '../shared/postdee_press_feedback.dart';

/// All posts' status as tabs above the table (competitor study 2026-12-22,
/// after Buffer's Queue / Sent tabs; owner-approved mockup), in place of the
/// status menu: All, Waiting, Delivered and Failed. The list's other status
/// filters ("Partly delivered", "Result unknown", any added later) stay one
/// click away in an "Other statuses" tab with a menu, which takes the chosen
/// one's name while it is on, so every filter of
/// [PostsListView.statusOptions] is still reachable. The tabs carry no
/// counts (the server sends none).
class WebPostsStatusTabs extends StatelessWidget {
  const WebPostsStatusTabs({super.key, required this.view});

  final PostsListView view;

  /// A tab's height, a full touch target.
  static const tabHeight = 48.0;

  /// The tabs, in order; every other status goes in "Other statuses".
  static const mainStatuses = ['ALL', 'PENDING', 'PUBLISHED', 'FAILED'];

  /// A status's short name: the menu's label, shortened where the tab row
  /// says the rest ("All statuses" is "All").
  static String label(BuildContext context, String value, String menuLabel) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    return switch (value) {
      'ALL' => text('ทั้งหมด', 'All'),
      'PENDING' => text('รอส่ง', 'Waiting to send'),
      'PUBLISHED' => text('ส่งสำเร็จ', 'Delivered'),
      'PARTIAL_PUBLISHED' => text('ส่งสำเร็จบางช่องทาง', 'Partly delivered'),
      'FAILED' => text('ไม่สำเร็จ', 'Failed'),
      'UNCONFIRMED' => text('ไม่ทราบผล', 'Result unknown'),
      _ => menuLabel,
    };
  }

  void _choose(String value) {
    if (view.status != value) view.onStatusChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final options = view.statusOptions;
    final main = [
      for (final value in mainStatuses)
        if (options.containsKey(value)) value,
    ];
    final others = [
      for (final value in options.keys)
        if (!mainStatuses.contains(value)) value,
    ];
    final otherSelected = others.contains(view.status);
    return DecoratedBox(
      key: const ValueKey('web-posts-status-tabs'),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppTheme.border)),
      ),
      // A long language scrolls the row sideways instead of overflowing at a
      // 1024 px window.
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (var index = 0; index < main.length; index++) ...[
            if (index > 0) const SizedBox(width: AppTheme.spaceMd),
            _StatusTab(
              key: ValueKey('web-posts-status-tab-${main[index]}'),
              label: label(context, main[index], options[main[index]]!),
              selected: view.status == main[index],
              onPressed: () => _choose(main[index]),
            ),
          ],
          if (others.isNotEmpty) ...[
            const SizedBox(width: AppTheme.spaceMd),
            PostDeePressFeedback(
                child: PopupMenuButton<String>(
              key: const ValueKey('web-posts-status-tab-more'),
              tooltip: '',
              initialValue: otherSelected ? view.status : null,
              onSelected: _choose,
              position: PopupMenuPosition.under,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
              itemBuilder: (context) => [
                for (final value in others)
                  PopupMenuItem<String>(
                    key: ValueKey('web-posts-status-menu-$value'),
                    value: value,
                    child: Text(label(context, value, options[value]!)),
                  ),
              ],
              child: _StatusTab(
                label: otherSelected
                    ? label(context, view.status, options[view.status]!)
                    : postDeeText(context, 'สถานะอื่น', 'Other statuses'),
                selected: otherSelected,
                trailing: Icons.expand_more_rounded,
              ),
            )),
          ],
        ]),
      ),
    );
  }
}

class _StatusTab extends StatelessWidget {
  const _StatusTab({
    super.key,
    required this.label,
    required this.selected,
    this.onPressed,
    this.trailing,
  });

  final String label;
  final bool selected;

  /// Null inside a menu button, which takes the tap itself.
  final VoidCallback? onPressed;

  /// The menu arrow of "Other statuses".
  final IconData? trailing;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppTheme.textPrimary : AppTheme.textSecondary;
    final tab = Container(
      height: WebPostsStatusTabs.tabHeight,
      padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceSm),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: selected ? AppTheme.accent : Colors.transparent,
            width: PostDeeWebMetrics.tabUnderline,
          ),
        ),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(
          label,
          maxLines: 1,
          softWrap: false,
          style: AppTheme.uiFont(
            fontSize: AppTheme.fontButton,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: color,
          ),
        ),
        if (trailing case final icon?) ...[
          const SizedBox(width: 2),
          Icon(icon, size: 18, color: color),
        ],
      ]),
    );
    final onPressed = this.onPressed;
    if (onPressed == null) {
      return Semantics(selected: selected, child: tab);
    }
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
              hoverColor: AppTheme.glassDeep,
              child: tab,
            ),
          ),
        ),
      ),
    );
  }
}

/// "Clear filters (2)": shown while any filter is on (search, status,
/// channel, date), with how many, so a filter left on never hides posts
/// without saying so (competitor study 2026-12-22, after Metricool and
/// Buffer). It sets every filter back to all.
class WebPostsClearFilters extends StatelessWidget {
  const WebPostsClearFilters({super.key, required this.view});

  final PostsListView view;

  /// How many filters are on.
  static int activeCount(PostsListView view) => [
        view.search.text.trim().isNotEmpty,
        view.status != 'ALL',
        view.platform != 'ALL',
        view.dateRange != 'ALL',
      ].where((on) => on).length;

  void _clear() {
    if (view.search.text.isNotEmpty) view.onClearSearch();
    if (view.status != 'ALL') view.onStatusChanged('ALL');
    if (view.platform != 'ALL') view.onPlatformChanged('ALL');
    if (view.dateRange != 'ALL') view.onDateRangeChanged('ALL');
  }

  @override
  Widget build(BuildContext context) {
    // Typing in the search box changes the count without a rebuild above.
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: view.search,
      builder: (context, value, child) {
        final count = activeCount(view);
        if (count == 0) return const SizedBox.shrink();
        return TextButton(
          key: const ValueKey('web-posts-clear-filters'),
          onPressed: _clear,
          style: TextButton.styleFrom(
            foregroundColor: AppTheme.accentCyanInk,
            minimumSize: const Size(0, PostDeeWebMetrics.headerActionSize),
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceMd),
            textStyle: AppTheme.uiFont(
                fontSize: AppTheme.fontButton, fontWeight: FontWeight.w600),
          ),
          child: Text(
            postDeeText(
                context, 'ล้างตัวกรอง ($count)', 'Clear filters ($count)'),
            maxLines: 1,
          ),
        );
      },
    );
  }
}
