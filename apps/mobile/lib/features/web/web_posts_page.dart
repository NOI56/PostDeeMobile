import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../posts/posts_screen.dart';
import '../shared/post_send_groups.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import 'web_page_header.dart';
import 'web_post_table.dart';
import 'web_posts_filters.dart';
import 'web_shell_scope.dart';

/// A status filter another page asked All posts to show (Home's tiles and its
/// needs-attention strip), until All posts applies it. The values are
/// [PostsScreen]'s status filters, shown as the status tabs.
final _statusRequest = ValueNotifier<String?>(null);

/// Opens the website's All posts with its status filter set to [status]
/// (`PENDING`, `PUBLISHED`, `FAILED`, ...), the same values as the status
/// tabs.
void openWebPostsWithStatus(WebShellScope scope, String status) {
  _statusRequest.value = status;
  scope.open(WebDestination.posts);
}

/// Drops a request no page applied, so one test cannot leak into the next.
@visibleForTesting
void debugResetWebPostsStatusRequest() => _statusRequest.value = null;

/// The website's All posts destination: status tabs, a toolbar, a table of
/// the seller's posts and a details panel beside it. A row of posts sent
/// together opens in place to show each channel's status (competitor study
/// 2026-12-22); each channel opens its own details.
///
/// The list itself is [PostsScreen] with a table layout, so loading, paging,
/// search and filters follow exactly the phone's rules, and the panel is
/// [PostDetailScreen] in its panel form with the phone's actions.
class WebPostsPage extends StatefulWidget {
  const WebPostsPage({
    super.key,
    this.loadPosts,
    this.loadPostsPage,
    this.apiClient,
    this.now,
  });

  /// Test seams with [PostsScreen]'s meaning; null reads the API.
  final PostsLoader? loadPosts;
  final PostsPageLoader? loadPostsPage;
  final PostDeeApiClient? apiClient;
  final DateTime Function()? now;

  @override
  State<WebPostsPage> createState() => _WebPostsPageState();
}

class _WebPostsPageState extends State<WebPostsPage> {
  // The list is built on the first visit, not when the shell starts, so the
  // website does not read the post history before the seller asks for it.
  var _opened = false;
  PostSummaryResult? _selected;
  String? _selectedOwner;
  String? _pendingStatus;

  /// Set after an action in the panel: once the list has been read again,
  /// a post that left it (canceled) closes the panel.
  var _checkSelection = false;

  /// Rows of posts sent together that show their channels, by the row's
  /// first post. Kept here so opening the panel (which moves the table in
  /// the tree) keeps them open.
  final _expandedRows = <String>{};

  void _toggleRow(String leadId) => setState(() {
        if (!_expandedRows.remove(leadId)) _expandedRows.add(leadId);
      });

  @override
  void initState() {
    super.initState();
    _statusRequest.addListener(_takeStatusRequest);
    _takeStatusRequest();
  }

  @override
  void dispose() {
    _statusRequest.removeListener(_takeStatusRequest);
    super.dispose();
  }

  void _takeStatusRequest() {
    final status = _statusRequest.value;
    if (status == null) return;
    _statusRequest.value = null;
    if (!mounted) return;
    setState(() => _pendingStatus = status);
  }

  void _select(PostSummaryResult post) => setState(() => _selected = post);

  void _closePanel() => setState(() => _selected = null);

  @override
  Widget build(BuildContext context) {
    final scope = WebShellScope.of(context);
    if (scope.destination == WebDestination.posts) _opened = true;
    if (_selectedOwner != scope.ownerUserId) {
      // Another account never sees the previous one's open post.
      _selectedOwner = scope.ownerUserId;
      _selected = null;
      _expandedRows.clear();
    }
    final screen = _opened
        ? PostsScreen(
            // A post accepted elsewhere reads the list again, as reopening
            // it from Home does on the phone.
            key: ValueKey(
                ('web-posts', scope.ownerUserId, scope.calendarRefreshToken)),
            loadPosts: widget.loadPosts,
            loadPostsPage: widget.loadPostsPage,
            apiClient: widget.apiClient,
            now: widget.now,
            onPostAgain: scope.postAgain,
            wideLayoutBuilder: scope.wide ? _buildTable : null,
          )
        : const SizedBox.shrink();
    if (!scope.wide) {
      // A narrow window keeps the phone list (the shell does not show this
      // destination there, but a resize can pass through it).
      return PostDeeWebPhoneScreenPage(
          destination: WebDestination.posts, screen: screen);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PostDeeWebPageHeader(
          title: keepWordsTogether(
              webDestinationTitle(context, WebDestination.posts)),
          actions: [
            // Outlined: the sidebar's create button is the one filled
            // primary action on every web page.
            PostDeePressFeedback(
                child: OutlinedButton(
              key: const ValueKey('web-posts-create'),
              onPressed: () => unawaited(scope.openComposer()),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, PostDeeWebMetrics.headerActionSize),
              ),
              child: PostDeeBalancedWrap(child: Text(postDeeText(context, 'สร้างโพสต์', 'Create post'))),
            )),
          ],
        ),
        Expanded(
          child: DecoratedBox(
            decoration: AppTheme.screenBackground,
            child: screen,
          ),
        ),
      ],
    );
  }

  Widget _buildTable(BuildContext context, PostsListView view) {
    final pending = _pendingStatus;
    if (pending != null && !view.ownerInvalidated) {
      _pendingStatus = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) view.onStatusChanged(pending);
      });
    }
    final selected = _selected;
    if (_checkSelection && selected != null && !view.loading) {
      _checkSelection = false;
      if (!view.posts.any((post) => post.id == selected.id)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _selected?.id == selected.id) _closePanel();
        });
      }
    }
    return _WebPostsLayout(
      view: view,
      selected: selected,
      now: widget.now,
      expandedRows: _expandedRows,
      onToggleRow: _toggleRow,
      onSelect: _select,
      onClose: _closePanel,
      onChanged: () async {
        await view.reload();
        if (mounted) setState(() => _checkSelection = true);
      },
    );
  }
}

class _WebPostsLayout extends StatelessWidget {
  const _WebPostsLayout({
    required this.view,
    required this.selected,
    required this.now,
    required this.expandedRows,
    required this.onToggleRow,
    required this.onSelect,
    required this.onClose,
    required this.onChanged,
  });

  /// From this content width the panel sits beside the table; narrower, it
  /// slides over the table as a drawer. A 1280 px window (1032 px of
  /// content) keeps it beside the table; a 1024 px one gets the drawer.
  static const sidePanelMinWidth = 1000.0;
  static const panelWidth = 400.0;

  /// Beside the table below [roomyPanelMinWidth], so a 1280-1366 px laptop
  /// keeps room for the table's columns (study 2026-12-22).
  static const narrowPanelWidth = 360.0;
  static const roomyPanelMinWidth = 1100.0;

  final PostsListView view;
  final PostSummaryResult? selected;
  final DateTime Function()? now;
  final Set<String> expandedRows;
  final ValueChanged<String> onToggleRow;
  final ValueChanged<PostSummaryResult> onSelect;
  final VoidCallback onClose;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final post = selected;
      final beside = post != null && width >= sidePanelMinWidth;
      final table = _PostsTableArea(
        view: view,
        selectedId: post?.id,
        now: now,
        expandedRows: expandedRows,
        onToggleRow: onToggleRow,
        onSelect: onSelect,
        endPadding: beside
            ? AppTheme.spaceXl
            : PostDeeWebMetrics.pageSidePadding,
      );
      if (post == null) return table;
      final panel = CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): onClose,
        },
        child: FocusScope(
          child: DecoratedBox(
            key: const ValueKey('web-posts-panel'),
            decoration: BoxDecoration(
              color: AppTheme.glass,
              border: BorderDirectional(
                  start: BorderSide(color: AppTheme.border)),
            ),
            child: view.buildDetail(
              post,
              key: ValueKey(('web-post-detail', post.id)),
              onClose: onClose,
              onChanged: onChanged,
            ),
          ),
        ),
      );
      if (beside) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: table),
            SizedBox(
                width: width >= roomyPanelMinWidth
                    ? panelWidth
                    : narrowPanelWidth,
                child: panel),
          ],
        );
      }
      return Stack(
        children: [
          Positioned.fill(child: table),
          Positioned.fill(
            child: ModalBarrier(
              key: const ValueKey('web-posts-panel-scrim'),
              color: AppTheme.textPrimary.withValues(alpha: 0.12),
              dismissible: true,
              onDismiss: onClose,
              semanticsLabel: postDeeText(context, 'ปิด', 'Close'),
            ),
          ),
          PositionedDirectional(
            top: 0,
            bottom: 0,
            end: 0,
            width: math.min(panelWidth, width),
            child: panel,
          ),
        ],
      );
    });
  }
}

class _PostsTableArea extends StatelessWidget {
  const _PostsTableArea({
    required this.view,
    required this.selectedId,
    required this.now,
    required this.expandedRows,
    required this.onToggleRow,
    required this.onSelect,
    required this.endPadding,
  });

  final PostsListView view;
  final String? selectedId;
  final DateTime Function()? now;
  final Set<String> expandedRows;
  final ValueChanged<String> onToggleRow;
  final ValueChanged<PostSummaryResult> onSelect;
  final double endPadding;

  String _text(BuildContext context, String thai, String english) =>
      postDeeText(context, thai, english);

  /// One post opens its details; a row of posts sent together opens in
  /// place to show each channel (each channel is its own post), instead of
  /// first asking for a channel in a sheet.
  void _openRow(PostSendGroup<PostSummaryResult> row) {
    if (row.isGroup) {
      onToggleRow(row.lead.id);
    } else {
      onSelect(row.lead);
    }
  }

  bool _onScroll(ScrollNotification notification) {
    // Same rule as the phone list: read older pages near the end.
    if (notification.metrics.axis == Axis.vertical &&
        notification.metrics.extentAfter < 800 &&
        !view.loadMoreFailed) {
      unawaited(view.loadMore());
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final scope = WebShellScope.of(context);
    final isActive = scope.isActive(WebDestination.posts);
    // Posts sent together at the same time share one row, as on the phone.
    final visible = view.visibleRows;
    final padding = EdgeInsetsDirectional.only(
        start: PostDeeWebMetrics.pageSidePadding, end: endPadding);
    final clock = (now ?? DateTime.now)();
    final showCount = !view.ownerInvalidated &&
        !view.loading &&
        !(visible.isEmpty && view.searchingOlder);
    final emptyMessage = !view.loading &&
            visible.isEmpty &&
            view.errorMessage == null &&
            !view.searchingOlder &&
            !view.ownerInvalidated
        ? (view.posts.isEmpty
            ? _text(context, 'ยังไม่มีโพสต์', 'No posts yet')
            : _text(context, 'ไม่พบโพสต์ที่ตรงกับตัวกรอง',
                'No posts match your filters'))
        : null;

    return LayoutBuilder(builder: (context, constraints) {
      final tableWidth = constraints.maxWidth -
          PostDeeWebMetrics.pageSidePadding -
          endPadding;
      final columns = WebPostTableColumns.forWidth(tableWidth);
      // The table's lines: each row, and under an opened row of posts sent
      // together, one line per channel.
      final lines = <Widget Function({required bool last})>[];
      for (final row in visible) {
        final open = row.isGroup && expandedRows.contains(row.lead.id);
        lines.add(({required bool last}) => WebPostTableRow(
              key: ValueKey('web-posts-row-${row.lead.id}'),
              post: row.display,
              columns: columns,
              now: clock,
              isActive: isActive,
              // An opened row marks the channel line that is open instead.
              selected:
                  !open && row.posts.any((post) => post.id == selectedId),
              showId: !row.isGroup,
              showDivider: !last,
              roundBottom: last,
              expanded: row.isGroup ? open : null,
              onTap: () => _openRow(row),
            ));
        if (!open) continue;
        for (final post in row.postsInChannelOrder) {
          lines.add(({required bool last}) => WebPostTableChannelRow(
                key: ValueKey('web-posts-channel-${post.id}'),
                post: post,
                columns: columns,
                now: clock,
                selected: post.id == selectedId,
                showDivider: !last,
                roundBottom: last,
                onTap: () => onSelect(post),
              ));
        }
      }
      return NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: CustomScrollView(
          key: const ValueKey('web-posts-scroll'),
          slivers: [
            SliverPadding(
              padding: padding.add(const EdgeInsets.only(
                  top: AppTheme.spaceLg, bottom: AppTheme.spaceMd)),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!view.ownerInvalidated) ...[
                      WebPostsStatusTabs(view: view),
                      const SizedBox(height: AppTheme.spaceMd),
                      _Toolbar(
                          view: view,
                          countLabel: showCount ? view.countLabel : null),
                    ],
                    if (view.errorMessage != null) ...[
                      const SizedBox(height: AppTheme.spaceMd),
                      PostDeeNotice(
                        key: const ValueKey('web-posts-error'),
                        icon: Icons.cloud_off,
                        message: view.errorMessage!,
                        color: Theme.of(context).colorScheme.error,
                        actionLabel: _text(context, 'ลองใหม่', 'Try again'),
                        onAction: view.ownerInvalidated ? null : view.reload,
                      ),
                    ],
                    if (emptyMessage != null) ...[
                      const SizedBox(height: AppTheme.spaceMd),
                      PostDeeNotice(
                        key: const ValueKey('web-posts-empty'),
                        icon: Icons.video_library_outlined,
                        message: emptyMessage,
                        color: AppTheme.accentCyanInk,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (view.loading || visible.isNotEmpty)
              SliverPadding(
                padding: padding.add(
                    const EdgeInsets.only(bottom: AppTheme.spaceMd)),
                sliver: DecoratedSliver(
                  decoration: BoxDecoration(
                    color: AppTheme.glass,
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                    border: Border.all(color: AppTheme.border),
                  ),
                  sliver: view.loading
                        ? SliverToBoxAdapter(
                            child: Semantics(
                              key: const ValueKey('web-posts-loading'),
                              label: _text(
                                  context, 'กำลังโหลดรายการโพสต์', 'Loading posts'),
                              child: Column(children: [
                                WebPostTableHeader(
                                    columns: columns, roundTop: true),
                                WebPostTableSkeleton(
                                    columns: columns,
                                    rows: 6,
                                    animate: isActive),
                              ]),
                            ),
                          )
                        : SliverList.builder(
                            itemCount: lines.length + 1,
                            itemBuilder: (context, index) {
                              if (index == 0) {
                                return WebPostTableHeader(
                                    columns: columns, roundTop: true);
                              }
                              return lines[index - 1](
                                  last: index == lines.length);
                            },
                          ),
                ),
              ),
            if (!view.ownerInvalidated &&
                view.posts.isNotEmpty &&
                (view.hasMore || view.loadingMore || view.loadMoreFailed))
              SliverPadding(
                padding: padding.add(
                    const EdgeInsets.only(bottom: AppTheme.spaceXl)),
                sliver: SliverToBoxAdapter(child: _LoadMore(view: view)),
              ),
          ],
        ),
      );
    });
  }
}

/// Search, the channel and date menus, "clear filters" while any filter is
/// on, and the count, in one row.
class _Toolbar extends StatelessWidget {
  const _Toolbar({required this.view, required this.countLabel});

  final PostsListView view;
  final String? countLabel;

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    final searchLabel =
        text('ค้นหาแคปชั่นหรือรหัสโพสต์', 'Search caption or post ID');
    final count = countLabel;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Wrap(
            spacing: AppTheme.spaceSm,
            runSpacing: AppTheme.spaceSm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 300,
                height: PostDeeWebMetrics.headerActionSize,
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: view.search,
                  builder: (context, value, _) => TextField(
                    key: const ValueKey('web-posts-search'),
                    controller: view.search,
                    onChanged: (_) => view.onSearchChanged(),
                    style: AppTheme.uiFont(
                        fontSize: AppTheme.fontButton,
                        color: AppTheme.textPrimary),
                    decoration: InputDecoration(
                      hintText: searchLabel,
                      isDense: true,
                      filled: true,
                      fillColor: AppTheme.glass,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppTheme.spaceMd),
                      prefixIcon: const Icon(Icons.search, size: 18),
                      suffixIcon: value.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: text('ล้างคำค้นหา', 'Clear search'),
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: view.onClearSearch,
                            ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                        borderSide: BorderSide(color: AppTheme.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                        borderSide: BorderSide(color: AppTheme.border),
                      ),
                    ),
                  ),
                ),
              ),
              // Status is the tabs above.
              _FilterMenu(
                key: const ValueKey('web-posts-platform-filter'),
                label: text('ช่องทาง', 'Channel'),
                value: view.platform,
                options: view.platformOptions,
                onChanged: view.onPlatformChanged,
              ),
              _FilterMenu(
                key: const ValueKey('web-posts-date-filter'),
                label: text('วันที่สร้าง', 'Created date'),
                value: view.dateRange,
                options: view.dateRangeOptions,
                onChanged: view.onDateRangeChanged,
              ),
              WebPostsClearFilters(view: view),
            ],
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: AppTheme.spaceMd),
          Semantics(
            liveRegion: true,
            child: PostDeeBalancedWrap(child: Text(
              count,
              key: const ValueKey('web-posts-count'),
              style: AppTheme.uiFont(
                  fontSize: AppTheme.fontLabel, color: AppTheme.textSecondary),
            )),
          ),
        ],
      ],
    );
  }
}

/// A dropdown button showing "Status: All statuses ▾". A chosen filter
/// takes the selected look (mint with the selected outline).
class _FilterMenu extends StatelessWidget {
  const _FilterMenu({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final String value;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final chosen = value != 'ALL';
    return PostDeePressFeedback(
        child: PopupMenuButton<String>(
      tooltip: label,
      initialValue: value,
      onSelected: onChanged,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
      itemBuilder: (context) => [
        for (final entry in options.entries)
          PopupMenuItem<String>(value: entry.key, child: Text(entry.value)),
      ],
      child: Container(
        height: PostDeeWebMetrics.headerActionSize,
        padding: const EdgeInsetsDirectional.only(
            start: AppTheme.spaceMd, end: AppTheme.spaceSm),
        decoration: BoxDecoration(
          color: chosen ? AppTheme.mint : AppTheme.glass,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(
              color: chosen ? AppTheme.selectedOutline : AppTheme.border),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          PostDeeBalancedWrap(child: Text(
            '$label: ${options[value] ?? value}',
            style: AppTheme.uiFont(
              fontSize: AppTheme.fontButton,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
          )),
          const SizedBox(width: AppTheme.spaceXs),
          Icon(Icons.expand_more_rounded,
              size: 18, color: AppTheme.textSecondary),
        ]),
      ),
    ));
  }
}

/// The end of the table: reading older pages, a failed read with a retry,
/// or a button that reads the next page (scrolling near the end also does).
class _LoadMore extends StatelessWidget {
  const _LoadMore({required this.view});

  final PostsListView view;

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    if (view.loadMoreFailed) {
      return PostDeeNotice(
        key: const ValueKey('web-posts-load-more-error'),
        icon: Icons.cloud_off,
        message:
            text('โหลดโพสต์เก่าเพิ่มเติมไม่สำเร็จ', 'Could not load older posts.'),
        color: Theme.of(context).colorScheme.error,
        actionLabel: text('ลองใหม่', 'Try again'),
        onAction: view.retryLoadMore,
      );
    }
    if (view.loadingMore) {
      return Semantics(
        key: const ValueKey('web-posts-loading-more'),
        liveRegion: true,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: AppTheme.accent)),
          const SizedBox(width: AppTheme.spaceSm),
          PostDeeBalancedWrap(child: Text(text('กำลังโหลดโพสต์เก่าเพิ่มเติม', 'Loading older posts'),
              style: AppTheme.captionText)),
        ]),
      );
    }
    return Center(
      child: PostDeePressFeedback(
          child: OutlinedButton(
        key: const ValueKey('web-posts-load-more'),
        onPressed: () => unawaited(view.loadMore()),
        style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, PostDeeWebMetrics.headerActionSize)),
        child: PostDeeBalancedWrap(child: Text(text('โหลดโพสต์เก่าเพิ่มเติม', 'Load older posts'))),
      )),
    );
  }
}
