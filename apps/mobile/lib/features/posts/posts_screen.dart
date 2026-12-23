import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/auth/auth_session.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../notifications/post_result_signal.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/post_delivery_outcome.dart';
import '../shared/post_status.dart';
import '../shared/post_status_recheck.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_motion.dart';
import '../shared/post_status_pill.dart';
import '../shared/postdee_notice.dart';
import '../shared/post_send_group_sheet.dart';
import '../shared/post_send_groups.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_skeleton.dart';
import 'post_detail_screen.dart';

typedef PostsLoader = Future<List<PostSummaryResult>> Function();

/// Reads one page of the owner's posts, newest created first. A null cursor
/// reads the first page; a null `nextCursor` marks the last page.
typedef PostsPageLoader = Future<CalendarPostPage> Function(String? cursor);

enum _PostsLoadError { ownerChanged, loadFailed }

/// Builds All posts' own layout from the list state, in place of the phone
/// layout. Used by the website's All posts page, which draws a table.
typedef PostsWideLayoutBuilder = Widget Function(
    BuildContext context, PostsListView view);

/// Builds Post details for a row inside another page (the website's side
/// panel), with the same arguments the phone list opens it with.
typedef PostsDetailBuilder = Widget Function(
  PostSummaryResult post, {
  Key? key,
  VoidCallback? onClose,
  VoidCallback? onChanged,
});

/// Everything the phone list knows and can do, for a layout of its own.
/// The loading, paging, search and filter rules stay in [PostsScreen], so the
/// website's table and the phone list never disagree.
class PostsListView {
  const PostsListView({
    required this.posts,
    required this.visiblePosts,
    required this.visibleRows,
    required this.loading,
    required this.errorMessage,
    required this.ownerInvalidated,
    required this.hasMore,
    required this.loadingMore,
    required this.loadMoreFailed,
    required this.searchingOlder,
    required this.countLabel,
    required this.search,
    required this.status,
    required this.platform,
    required this.dateRange,
    required this.statusOptions,
    required this.platformOptions,
    required this.dateRangeOptions,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onStatusChanged,
    required this.onPlatformChanged,
    required this.onDateRangeChanged,
    required this.reload,
    required this.loadMore,
    required this.retryLoadMore,
    required this.buildDetail,
  });

  /// Every loaded post, newest created first.
  final List<PostSummaryResult> posts;

  /// [posts] after the search and filters.
  final List<PostSummaryResult> visiblePosts;

  /// [visiblePosts] as list rows: posts sent together at the same time share
  /// one row (`post_send_groups.dart`). Open a row through
  /// `pickPostFromSendGroup`.
  final List<PostSendGroup<PostSummaryResult>> visibleRows;

  /// The first read has not answered yet.
  final bool loading;
  final String? errorMessage;

  /// The signed-in account changed; the list is empty and cannot reload.
  final bool ownerInvalidated;

  /// Older pages exist that are not read yet.
  final bool hasMore;
  final bool loadingMore;
  final bool loadMoreFailed;

  /// A search or filter is still reading older pages.
  final bool searchingOlder;

  /// "12 posts", or "12+ posts" while older pages are not read yet.
  final String countLabel;
  final TextEditingController search;
  final String status;
  final String platform;
  final String dateRange;

  /// Filter value -> label, the same choices as the phone's filter pills.
  final Map<String, String> statusOptions;
  final Map<String, String> platformOptions;
  final Map<String, String> dateRangeOptions;
  final VoidCallback onSearchChanged;
  final VoidCallback onClearSearch;
  final ValueChanged<String> onStatusChanged;
  final ValueChanged<String> onPlatformChanged;
  final ValueChanged<String> onDateRangeChanged;
  final Future<void> Function() reload;

  /// Appends the next older page; does nothing while one is being read.
  final Future<void> Function() loadMore;
  final VoidCallback retryLoadMore;
  final PostsDetailBuilder buildDetail;
}

/// Searchable owned activity, including both immediate and scheduled posts.
class PostsScreen extends StatefulWidget {
  const PostsScreen(
      {super.key,
      this.loadPosts,
      this.loadPostsPage,
      this.apiClient,
      this.onPostAgain,
      this.wideLayoutBuilder,
      this.now,
      this.postResultSignal});

  /// A complete-history loader. When set, it is used instead of pages.
  final PostsLoader? loadPosts;

  /// Pages of the history; defaults to the paged API read.
  final PostsPageLoader? loadPostsPage;
  final DateTime Function()? now;
  final PostDeeApiClient? apiClient;
  final PostAgainHandler? onPostAgain;

  /// Replaces the phone layout (null keeps it). The list state, reads and
  /// rules stay the same.
  final PostsWideLayoutBuilder? wideLayoutBuilder;

  /// Post results that reached the app; null uses the app's shared signal.
  final PostResultSignal? postResultSignal;

  @override
  State<PostsScreen> createState() => _PostsScreenState();
}

class _PostsScreenState extends State<PostsScreen> with WidgetsBindingObserver {
  /// Coming back to the app re-reads the list only when it is older than this.
  static const resumeRefreshAge = Duration(seconds: 60);

  late final _apiClient = widget.apiClient ?? PostDeeApiClient();
  final _sessions = PostDeeAuthSessionStore.instance;
  final _search = TextEditingController();
  List<PostSummaryResult> _posts = const [];
  bool _loading = true;
  _PostsLoadError? _error;
  late String? _owner;
  int _generation = 0;
  bool _ownerInvalidated = false;
  // Paging: the cursor of the next older page (null: everything is loaded)
  // and how many pages are on screen, so a refresh re-reads only those.
  String? _nextCursor;
  int _loadedPages = 0;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;
  DateTime? _lastLoadedAt;
  // When that read started.
  DateTime? _lastReadStartedAt;
  String _status = 'ALL';
  String _platform = 'ALL';
  String _dateRange = 'ALL';
  bool _appIsResumed = true;
  StreamSubscription<PostResultEvent>? _postResults;
  // The one timer that reads the list again on its own: shortly after a
  // listed scheduled post's time, and every 30 s while one is sending.
  Timer? _statusRecheckTimer;
  // A post result arrived (or the timer came due) while the list could not
  // read: read it quietly once it can.
  bool _refreshWhenVisible = false;
  // A full read of the list is running (quiet or not).
  bool _reading = false;

  String get _languageCode => postDeeLanguageCode(context);

  String _text(String thai, String english) =>
      postDeeText(context, thai, english);

  String? get _errorMessage => switch (_error) {
        _PostsLoadError.ownerChanged => _text(
            'คุณเข้าสู่ระบบด้วยบัญชีอื่นแล้ว กรุณาเปิดหน้านี้อีกครั้ง',
            'You are now signed in with another account. Open this screen again.'),
        _PostsLoadError.loadFailed => _text(
            'โหลดรายการโพสต์ไม่สำเร็จ กรุณาลองใหม่',
            'Could not load your posts. Please try again.'),
        null => null,
      };

  @override
  void initState() {
    super.initState();
    _owner = _sessions.session.stableUserId;
    _sessions.addListener(_ownerChanged);
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _appIsResumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _postResults = (widget.postResultSignal ?? PostResultSignal.instance)
        .events
        .listen(_onPostResult);
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Also subscribes to the route's "on top" state, so the list hears when a
    // page that covered it closes.
    final onTop = ModalRoute.isCurrentOf(context) ?? true;
    if (onTop && _refreshWhenVisible) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _runPendingRefresh());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appIsResumed = state == AppLifecycleState.resumed;
    if (!_appIsResumed) {
      _statusRecheckTimer?.cancel();
      _statusRecheckTimer = null;
      return;
    }
    if ((ModalRoute.of(context)?.isCurrent ?? true) &&
        // A stuck first read (nothing loaded yet) is read again too.
        _listIsStale) {
      unawaited(_load());
      return;
    }
    // A scheduled post whose time passed while the app was away.
    if (postStatusMayHaveChanged(_posts,
        now: _now(), lastReadAt: _lastReadStartedAt, limitSendingAge: true)) {
      _refreshWhenVisible = true;
    }
    _runPendingRefresh();
    _syncStatusRecheck();
  }

  /// A post result reached the app: read the list quietly now, or once it is
  /// on screen again.
  void _onPostResult(PostResultEvent event) {
    final owner = _sessions.session.stableUserId;
    if (!mounted ||
        _ownerInvalidated ||
        owner == null ||
        owner != _owner ||
        (event.ownerUserId != null && event.ownerUserId != owner)) {
      return;
    }
    _refreshWhenVisible = true;
    _runPendingRefresh();
  }

  /// Runs a waiting quiet read when the list is on top, the app is in front
  /// and no other read of the list is running (that one ends by calling this
  /// again).
  void _runPendingRefresh() {
    if (!_refreshWhenVisible ||
        !mounted ||
        _ownerInvalidated ||
        !_appIsResumed ||
        _reading ||
        _loadingMore ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    unawaited(_load(quiet: true));
  }

  /// One timer at a time, only while the app is in front: shortly after a
  /// listed scheduled post's time, then every 30 s while it still waits or
  /// sends (see [postStatusRecheckDelay]), so its result shows even when no
  /// push arrives.
  void _syncStatusRecheck() {
    _statusRecheckTimer?.cancel();
    _statusRecheckTimer = null;
    if (!mounted || !_appIsResumed || _ownerInvalidated) return;
    final wait = postStatusRecheckDelay(_posts,
        now: _now(), lastReadAt: _lastReadStartedAt, limitSendingAge: true);
    if (wait == null) return;
    _statusRecheckTimer = Timer(wait, () {
      _statusRecheckTimer = null;
      if (!mounted || !_appIsResumed || _ownerInvalidated) return;
      _refreshWhenVisible = true;
      _runPendingRefresh();
    });
  }

  DateTime _now() => widget.now?.call() ?? DateTime.now();

  bool get _listIsStale {
    final loadedAt = _lastLoadedAt;
    return loadedAt == null ||
        _error != null ||
        _now().difference(loadedAt) >= resumeRefreshAge;
  }

  bool get _paged => widget.loadPosts == null;

  Future<CalendarPostPage> _readPage(String? cursor) =>
      widget.loadPostsPage?.call(cursor) ??
      _apiClient.listCalendarPostsPage(cursor: cursor);

  static int _newestFirst(PostSummaryResult a, PostSummaryResult b) =>
      b.createdAt.compareTo(a.createdAt);

  void _ownerChanged() {
    if (_owner == _sessions.session.stableUserId) return;
    _owner = _sessions.session.stableUserId;
    _generation++;
    _ownerInvalidated = true;
    _refreshWhenVisible = false;
    _statusRecheckTimer?.cancel();
    _statusRecheckTimer = null;
    _search.clear();
    setState(() {
      _posts = const [];
      _nextCursor = null;
      _loadedPages = 0;
      _loadingMore = false;
      _loadMoreFailed = false;
      _lastLoadedAt = null;
      _loading = false;
      _error = _PostsLoadError.ownerChanged;
    });
  }

  @override
  void dispose() {
    _statusRecheckTimer?.cancel();
    unawaited(_postResults?.cancel());
    _sessions.removeListener(_ownerChanged);
    WidgetsBinding.instance.removeObserver(this);
    _search.dispose();
    super.dispose();
  }

  /// Reads the list again. The rows already on screen stay there until the
  /// new answer arrives; with pages, only the pages already shown are read.
  /// A [quiet] read (a post result, the status timer) also keeps the
  /// failure notice and the older-page retry as they are, and a failed quiet
  /// read shows nothing; the timer tries again.
  Future<void> _load({bool quiet = false}) async {
    if (_ownerInvalidated || !mounted) return;
    // This read covers any result that arrived before it started.
    _refreshWhenVisible = false;
    _statusRecheckTimer?.cancel();
    _statusRecheckTimer = null;
    final generation = ++_generation;
    final owner = _sessions.session.stableUserId;
    final startedAt = _now();
    bool stillCurrent() =>
        mounted &&
        generation == _generation &&
        owner == _sessions.session.stableUserId;
    _reading = true;
    setState(() {
      // An empty list stays as it is during a quiet read: no loading rows.
      if (!quiet || _posts.isNotEmpty) _loading = true;
      _loadingMore = false;
      if (!quiet) {
        _loadMoreFailed = false;
        _error = null;
      }
    });
    var loaded = false;
    try {
      if (!_paged) {
        final posts = await widget.loadPosts!();
        if (!stillCurrent()) return;
        setState(() {
          _posts = [...posts]..sort(_newestFirst);
          _nextCursor = null;
          _loadedPages = 0;
          _lastLoadedAt = _now();
          _error = null;
        });
      } else {
        final pages = _loadedPages < 1 ? 1 : _loadedPages;
        final posts = <PostSummaryResult>[];
        final ids = <String>{};
        String? cursor;
        var read = 0;
        do {
          final page = await _readPage(cursor);
          if (!stillCurrent()) return;
          for (final post in page.posts) {
            if (ids.add(post.id)) posts.add(post);
          }
          cursor = page.nextCursor;
          read++;
        } while (cursor != null && read < pages);
        setState(() {
          _posts = posts..sort(_newestFirst);
          _nextCursor = cursor;
          _loadedPages = read;
          _lastLoadedAt = _now();
          _error = null;
        });
      }
      loaded = true;
      _lastReadStartedAt = startedAt;
    } catch (_) {
      if (!quiet &&
          mounted &&
          !_ownerInvalidated &&
          generation == _generation) {
        setState(() => _error = _PostsLoadError.loadFailed);
      }
    } finally {
      if (mounted && generation == _generation) {
        _reading = false;
        setState(() => _loading = false);
      }
    }
    if (loaded && stillCurrent()) _loadOlderForFilters();
    if (mounted && generation == _generation) {
      // A result that arrived during this read may not be in its answer.
      _runPendingRefresh();
      _syncStatusRecheck();
    }
  }

  /// Appends the next older page, for scrolling near the end or a search.
  Future<void> _loadMore() async {
    final cursor = _nextCursor;
    if (!_paged ||
        cursor == null ||
        _loading ||
        _loadingMore ||
        _ownerInvalidated ||
        !mounted) {
      return;
    }
    final generation = _generation;
    final owner = _sessions.session.stableUserId;
    bool stillCurrent() =>
        mounted &&
        generation == _generation &&
        owner == _sessions.session.stableUserId;
    setState(() {
      _loadingMore = true;
      _loadMoreFailed = false;
    });
    var loaded = false;
    try {
      final page = await _readPage(cursor);
      if (!stillCurrent()) return;
      final ids = {for (final post in _posts) post.id};
      setState(() {
        _posts = [..._posts, ...page.posts.where((post) => ids.add(post.id))]
          ..sort(_newestFirst);
        _nextCursor = page.nextCursor;
        _loadedPages++;
      });
      loaded = true;
    } catch (_) {
      if (stillCurrent()) setState(() => _loadMoreFailed = true);
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loadingMore = false);
      }
    }
    if (loaded && stillCurrent()) _loadOlderForFilters();
    if (mounted && generation == _generation && !_loadingMore) {
      // A result that waited for this page; an older page may also hold a
      // post that is still sending (a running timer keeps its time).
      _runPendingRefresh();
      if (_statusRecheckTimer == null) _syncStatusRecheck();
    }
  }

  DateTime? get _dateRangeStart {
    final now = _now();
    final today = DateTime(now.year, now.month, now.day);
    return switch (_dateRange) {
      'TODAY' => today,
      '7D' => today.subtract(const Duration(days: 6)),
      '30D' => today.subtract(const Duration(days: 29)),
      _ => null,
    };
  }

  /// A search or filter looks through the whole history, so it keeps reading
  /// older pages until the end (a date range stops once it is passed).
  bool get _filtersNeedOlderPosts {
    if (_search.text.trim().isNotEmpty ||
        _status != 'ALL' ||
        _platform != 'ALL') {
      return true;
    }
    final start = _dateRangeStart;
    if (start == null) return false;
    final oldest = _posts.lastOrNull?.createdAt.toLocal();
    return oldest == null || !oldest.isBefore(start);
  }

  bool get _searchingOlder =>
      _paged &&
      (_loadingMore ||
          (_nextCursor != null && !_loadMoreFailed && _filtersNeedOlderPosts));

  void _loadOlderForFilters() {
    if (_nextCursor != null && !_loadMoreFailed && _filtersNeedOlderPosts) {
      unawaited(_loadMore());
    }
  }

  void _filtersChanged(VoidCallback change) {
    setState(change);
    _loadOlderForFilters();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis == Axis.vertical &&
        notification.metrics.extentAfter < 800 &&
        !_loadMoreFailed) {
      unawaited(_loadMore());
    }
    return false;
  }

  /// Post details with the arguments this list always opens it with; the
  /// panel form ([embedded]) is the website's side panel.
  PostDetailScreen _detail(
    PostSummaryResult post, {
    Key? key,
    bool embedded = false,
    VoidCallback? onClose,
    VoidCallback? onChanged,
  }) =>
      PostDetailScreen(
        key: key,
        post: post,
        apiClient: _apiClient,
        onPostAgain: widget.onPostAgain,
        refreshOnOpen: widget.loadPosts == null,
        loadPost: widget.loadPosts == null
            ? null
            : (id) async => (await widget.loadPosts!())
                .where((post) => post.id == id)
                .firstOrNull,
        embedded: embedded,
        onClose: onClose,
        onChanged: onChanged,
      );

  /// A row of posts sent together asks which channel to open first.
  Future<void> _openRow(PostSendGroup<PostSummaryResult> row) async {
    final post = await pickPostFromSendGroup(context, row);
    if (post == null || !mounted) return;
    await _open(post);
  }

  Future<void> _open(PostSummaryResult post) async {
    final owner = _sessions.session.stableUserId;
    await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => _detail(post)));
    if (mounted &&
        !_ownerInvalidated &&
        owner == _sessions.session.stableUserId) {
      await _load();
    }
  }

  List<PostSummaryResult> get _filteredPosts {
    final query = _search.text.trim().toLowerCase();
    final now = _now();
    final today = DateTime(now.year, now.month, now.day);
    final start = _dateRangeStart;
    return _posts.where((post) {
      if (query.isNotEmpty &&
          !post.caption.toLowerCase().contains(query) &&
          !post.id.toLowerCase().contains(query)) {
        return false;
      }
      // The filter is a brand: a reminder kind's post shows under it.
      if (_platform != 'ALL' &&
          !post.platforms.any((value) => platformBrandCode(value) == _platform)) {
        return false;
      }
      final state = post.status.toUpperCase();
      if (_status == 'PENDING' && state != 'QUEUED' && state != 'PUBLISHING') {
        return false;
      }
      if (_status == 'UNCONFIRMED' &&
          !hasUnconfirmedDeliveryOutcome(post.platformResults)) {
        return false;
      }
      if (_status != 'ALL' &&
          _status != 'PENDING' &&
          _status != 'UNCONFIRMED' &&
          state != _status) {
        return false;
      }
      final created = post.createdAt.toLocal();
      if (start != null &&
          (created.isBefore(start) ||
              !created.isBefore(today.add(const Duration(days: 1))))) {
        return false;
      }
      return true;
    }).toList(growable: false);
  }

  Map<String, String> get _statusOptions => {
        'ALL': _text('ทุกสถานะ', 'All statuses'),
        'PENDING': _text('รอส่ง / กำลังส่ง', 'Waiting / Sending'),
        'PUBLISHED': _text('ส่งสำเร็จ', 'Delivered'),
        'PARTIAL_PUBLISHED': _text('ส่งสำเร็จบางช่องทาง', 'Partly delivered'),
        'FAILED': _text('ส่งไม่สำเร็จ', 'Failed'),
        'UNCONFIRMED': _text('ไม่ทราบผล', 'Result unknown')
      };

  Map<String, String> get _platformOptions => {
        'ALL': _text('ทุกช่องทาง', 'All channels'),
        for (final platform in const [
          SocialPlatform.tiktok,
          SocialPlatform.youtubeShorts,
          SocialPlatform.instagramReels,
          SocialPlatform.facebookReels,
          SocialPlatform.threads,
        ])
          platform.apiValue: platform.label,
      };

  Map<String, String> get _dateRangeOptions => {
        'ALL': _text('ทุกช่วงเวลา', 'All dates'),
        'TODAY': _text('วันนี้', 'Today'),
        '7D': _text('7 วันล่าสุด', 'Last 7 days'),
        '30D': _text('30 วันล่าสุด', 'Last 30 days')
      };

  String _countLabel(int count, {required bool more}) => more
      ? _text('$count+ โพสต์', '$count+ posts')
      : _text('$count โพสต์', '$count post${count == 1 ? '' : 's'}');

  PostsListView _listView(
    List<PostSummaryResult> visible,
    List<PostSendGroup<PostSummaryResult>> rows,
  ) =>
      PostsListView(
        posts: _posts,
        visiblePosts: visible,
        visibleRows: rows,
        loading: _loading && _posts.isEmpty,
        errorMessage: _errorMessage,
        ownerInvalidated: _ownerInvalidated,
        hasMore: _paged && _nextCursor != null,
        loadingMore: _loadingMore,
        loadMoreFailed: _loadMoreFailed,
        searchingOlder: _searchingOlder,
        countLabel: _countLabel(rows.length,
            more: _paged && _nextCursor != null),
        search: _search,
        status: _status,
        platform: _platform,
        dateRange: _dateRange,
        statusOptions: _statusOptions,
        platformOptions: _platformOptions,
        dateRangeOptions: _dateRangeOptions,
        onSearchChanged: () => _filtersChanged(() {}),
        onClearSearch: () {
          _search.clear();
          setState(() {});
        },
        onStatusChanged: (value) => _filtersChanged(() => _status = value),
        onPlatformChanged: (value) => _filtersChanged(() => _platform = value),
        onDateRangeChanged: (value) =>
            _filtersChanged(() => _dateRange = value),
        reload: _load,
        loadMore: _loadMore,
        retryLoadMore: () {
          setState(() => _loadMoreFailed = false);
          unawaited(_loadMore());
        },
        buildDetail: (post, {key, onClose, onChanged}) => _detail(post,
            key: key, embedded: true, onClose: onClose, onChanged: onChanged),
      );

  Widget _filters() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
            key: const ValueKey('posts-search'),
            controller: _search,
            onChanged: (_) => _filtersChanged(() {}),
            decoration: InputDecoration(
              labelText: _text(
                  'ค้นหาแคปชั่นหรือรหัสโพสต์', 'Search caption or post ID'),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: _text('ล้างคำค้นหา', 'Clear search'),
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _search.clear();
                        setState(() {});
                      }),
            )),
        const SizedBox(height: AppTheme.spaceMd),
        // One row of compact filters instead of three full-size form fields,
        // so the list starts near the top of the screen.
        Wrap(
          key: const ValueKey('posts-filter-row'),
          spacing: AppTheme.spaceSm,
          runSpacing: AppTheme.spaceSm,
          children: [
            _filterPill(
              key: const ValueKey('posts-status-filter'),
              label: _text('สถานะ', 'Status'),
              value: _status,
              options: _statusOptions,
              onChanged: (value) => _filtersChanged(() => _status = value),
            ),
            _filterPill(
              key: const ValueKey('posts-platform-filter'),
              label: _text('ช่องทาง', 'Channel'),
              value: _platform,
              options: _platformOptions,
              onChanged: (value) =>
                  _filtersChanged(() => _platform = value),
            ),
            _filterPill(
              key: const ValueKey('posts-date-filter'),
              label: _text('วันที่สร้าง', 'Created date'),
              value: _dateRange,
              options: _dateRangeOptions,
              onChanged: (value) =>
                  _filtersChanged(() => _dateRange = value),
            ),
          ],
        ),
        const SizedBox(height: 12),
      ]);

  // A compact chip that shows only the current choice, so the three filters
  // share one or two short rows instead of three tall form fields.
  Widget _filterPill({
    required Key key,
    required String label,
    required String value,
    required Map<String, String> options,
    required ValueChanged<String> onChanged,
  }) =>
      PostDeePressFeedback(child: PopupMenuButton<String>(
        key: key,
        tooltip: label,
        initialValue: value,
        onSelected: onChanged,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusMd)),
        itemBuilder: (context) => [
          for (final entry in options.entries)
            PopupMenuItem<String>(value: entry.key, child: Text(entry.value)),
        ],
        // 48 dp: the minimum touch height on Android.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: value == 'ALL' ? AppTheme.glass : AppTheme.sel,
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              border: Border.all(
                  color: value == 'ALL' ? AppTheme.border : AppTheme.accent),
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  AppTheme.spaceMd, 6, AppTheme.spaceSm, 6),
              // Wrap lets the label sit above the choice with large text.
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                runAlignment: WrapAlignment.center,
                spacing: AppTheme.spaceSm,
                children: [
                  PostDeeBalancedWrap(child: Text(label, style: AppTheme.captionText)),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(
                      child: PostDeeBalancedWrap(child: Text(options[value] ?? value,
                          style: AppTheme.bodyStrong
                              .copyWith(fontSize: AppTheme.fontLabel))),
                    ),
                    Icon(Icons.expand_more_rounded,
                        size: 18, color: AppTheme.textSecondary),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ));

  @override
  Widget build(BuildContext context) {
    final visible = _filteredPosts;
    // Posts sent together at the same time share one row; the count counts
    // rows, as the seller sees them.
    final rows = groupPostsBySend(visible);
    final wideLayout = widget.wideLayoutBuilder;
    if (wideLayout != null) {
      return wideLayout(context, _listView(visible, rows));
    }
    final searchingOlder = _searchingOlder;
    final more = _paged && _nextCursor != null;
    final count = rows.length;
    return Scaffold(
      appBar: AppBar(title: Text(_text('โพสต์ทั้งหมด', 'All posts'))),
      body: RefreshIndicator(
          onRefresh: _load,
          child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!_ownerInvalidated) _filters(),
                        if (_error != null)
                          PostDeeNotice(
                              icon: Icons.cloud_off,
                              message: _errorMessage!,
                              color: Theme.of(context).colorScheme.error,
                              actionLabel: _text('ลองใหม่', 'Try again'),
                              onAction: _ownerInvalidated ? null : _load),
                        if (_loading && _posts.isEmpty)
                          PostDeeSkeletonRegion(
                              key: const ValueKey('posts-loading'),
                              label: _text(
                                  'กำลังโหลดรายการโพสต์', 'Loading posts'),
                              child: const _PostsLoadingSkeleton())
                        else if (visible.isEmpty &&
                            _error == null &&
                            !searchingOlder)
                          PostDeeNotice(
                              icon: Icons.video_library_outlined,
                              message: _posts.isEmpty
                                  ? _text('ยังไม่มีโพสต์', 'No posts yet')
                                  : _text('ไม่พบโพสต์ที่ตรงกับตัวกรอง',
                                      'No posts match your filters'),
                              color: AppTheme.accentCyanInk)
                        else if (!_ownerInvalidated &&
                            !(visible.isEmpty && searchingOlder))
                          // "+" while older pages are not read yet.
                          PostDeeBalancedWrap(child: Text(_countLabel(count, more: more),
                              style: AppTheme.captionText)),
                        const SizedBox(height: AppTheme.spaceSm),
                      ]),
                ),
              ),
              if (!_ownerInvalidated && visible.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  // Rows share one bordered group with dividers, like Home.
                  sliver: DecoratedSliver(
                    decoration: BoxDecoration(
                      color: AppTheme.glass,
                      borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                      border: Border.all(color: AppTheme.border),
                    ),
                    // A new filter fades the rows in instead of swapping
                    // them in one frame; the card itself stays put.
                    sliver: PostDeeSliverContentFade(
                      trigger: (_status, _platform, _dateRange),
                      sliver: SliverList.separated(
                      itemCount: rows.length,
                      separatorBuilder: (context, index) => Divider(
                        height: 1,
                        thickness: 1,
                        indent: AppTheme.spaceLg,
                        endIndent: AppTheme.spaceLg,
                        color: AppTheme.borderSoft,
                      ),
                      itemBuilder: (context, index) {
                        final row = rows[index];
                        return _AllPostRow(
                          key: ValueKey('all-post-${row.lead.id}'),
                          post: row.display,
                          languageCode: _languageCode,
                          fallbackTitle: _text('โพสต์ (ไม่มีแคปชั่น)', 'Post (no caption)'),
                          onTap: () => _openRow(row),
                        );
                      },
                    ),
                    ),
                  ),
                ),
              if (!_ownerInvalidated &&
                  _posts.isNotEmpty &&
                  (_loadingMore || _loadMoreFailed))
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  sliver: SliverToBoxAdapter(
                    child: _loadMoreFailed
                        ? PostDeeNotice(
                            key: const ValueKey('posts-load-more-error'),
                            icon: Icons.cloud_off,
                            message: _text(
                                'โหลดโพสต์เก่าเพิ่มเติมไม่สำเร็จ',
                                'Could not load older posts.'),
                            color: Theme.of(context).colorScheme.error,
                            actionLabel: _text('ลองใหม่', 'Try again'),
                            onAction: () {
                              setState(() => _loadMoreFailed = false);
                              unawaited(_loadMore());
                            })
                        : Semantics(
                            key: const ValueKey('posts-loading-more'),
                            liveRegion: true,
                            child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: AppTheme.accent)),
                                  const SizedBox(width: AppTheme.spaceSm),
                                  Flexible(
                                    child: PostDeeBalancedWrap(child: Text(
                                        _text('กำลังโหลดโพสต์เก่าเพิ่มเติม',
                                            'Loading older posts'),
                                        style: AppTheme.captionText)),
                                  ),
                                ]),
                          ),
                  ),
                ),
            ],
          ))),
    );
  }
}

/// The time a row shows: when the post was delivered, else when it is
/// scheduled, else when it was made, as the website's table and Home do. A
/// week of scheduled posts made at once shows each post's own time (launch
/// audit 2026-12-08, B14).
String _postDateLabel(PostSummaryResult post, {String languageCode = 'th'}) =>
    postDeeDateTime(post.publishedAt ?? post.scheduledAt ?? post.createdAt,
        languageCode: languageCode);

/// The All posts list before its first rows arrive: the count line and one
/// group of rows shaped like [_AllPostRow], so the list settles in place.
class _PostsLoadingSkeleton extends StatelessWidget {
  const _PostsLoadingSkeleton();

  static const _titleWidths = [0.9, 0.7, 0.8, 0.9, 0.7, 0.8];

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PostDeeSkeletonLine(style: AppTheme.captionText, width: 56),
      const SizedBox(height: AppTheme.spaceSm),
      DecoratedBox(
        key: const ValueKey('posts-loading-group'),
        decoration: BoxDecoration(
          color: AppTheme.glass,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(children: [
          for (var index = 0; index < _titleWidths.length; index++) ...[
            if (index > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: AppTheme.spaceLg,
                endIndent: AppTheme.spaceLg,
                color: AppTheme.borderSoft,
              ),
            _PostRowSkeleton(
                key: ValueKey('posts-loading-row-$index'),
                titleWidth: _titleWidths[index]),
          ],
        ]),
      ),
    ]);
  }
}

class _PostRowSkeleton extends StatelessWidget {
  const _PostRowSkeleton({super.key, required this.titleWidth});

  final double titleWidth;

  @override
  Widget build(BuildContext context) {
    // Same rule as [_AllPostRow]: large text moves the pill under the text.
    final stackStatus = MediaQuery.textScalerOf(context).scale(13.5) > 18;
    final pillLine = PostDeeSkeletonLine.lineHeightOf(
        context,
        const TextStyle(
            fontSize: AppTheme.fontMicro, fontWeight: FontWeight.w700));
    final pill = PostDeeSkeleton(
      width: 72,
      height: (pillLine > 14 ? pillLine : 14) + AppTheme.spaceSm,
      radius: AppTheme.pillRadius,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PostDeeSkeletonLine(
                style: AppTheme.bodyStrong, widthFactor: titleWidth),
            const SizedBox(height: AppTheme.spaceXs),
            PostDeeSkeletonLine(style: AppTheme.captionText, width: 120),
            const SizedBox(height: AppTheme.spaceXs),
            Row(children: [
              const PostDeeSkeleton(
                  width: 16, height: 16, radius: AppTheme.radiusSm),
              const SizedBox(width: AppTheme.spaceXs),
              const PostDeeSkeleton(
                  width: 16, height: 16, radius: AppTheme.radiusSm),
              const SizedBox(width: AppTheme.spaceXs),
              PostDeeSkeletonLine(style: AppTheme.captionText, width: 96),
            ]),
            if (stackStatus) ...[
              const SizedBox(height: AppTheme.spaceSm),
              pill,
            ],
          ]),
        ),
        if (!stackStatus) ...[
          const SizedBox(width: AppTheme.spaceMd),
          pill,
        ],
      ]),
    );
  }
}

class _AllPostRow extends StatelessWidget {
  const _AllPostRow({
    super.key,
    required this.post,
    required this.languageCode,
    required this.fallbackTitle,
    required this.onTap,
  });

  final PostSummaryResult post;
  final String languageCode;
  final String fallbackTitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status =
        postStatusInfo(post, languageCode: languageCode, compact: true);
    final platforms = [
      for (final id in post.platforms)
        (
          id: id,
          platform: SocialPlatform.values
              .where((platform) => platform.apiValue == id)
              .firstOrNull
        )
    ];
    final platformText = platforms
        .map((entry) => entry.platform?.localizedLabel(languageCode) ?? entry.id)
        .join(' · ');
    final stackStatus = MediaQuery.textScalerOf(context).scale(13.5) > 18;
    final badge = PostStatusPill(
      info: status,
      compact: true,
      wrapLabel: stackStatus,
    );
    return PostDeePressFeedback(child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Line breaks in a caption would leave an empty title line.
              PostDeeBalancedWrap(child: Text(
                  post.caption.trim().isEmpty
                      ? fallbackTitle
                      : post.caption
                          .trim()
                          .replaceAll(RegExp(r'\s*\n\s*'), ' '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.bodyStrong)),
              const SizedBox(height: AppTheme.spaceXs),
              PostDeeBalancedWrap(child: Text(_postDateLabel(post, languageCode: languageCode),
                  style: AppTheme.captionText)),
              const SizedBox(height: AppTheme.spaceXs),
              Row(children: [
                for (final entry in platforms.take(5))
                  if (entry.platform != null) ...[
                    SocialPlatformLogo(platform: entry.platform!, size: 16),
                    const SizedBox(width: AppTheme.spaceXs),
                  ],
                Expanded(
                  child: PostDeeBalancedWrap(child: Text(platformText, style: AppTheme.captionText)),
                ),
              ]),
              if (stackStatus) ...[
                const SizedBox(height: AppTheme.spaceSm),
                badge,
              ],
            ]),
          ),
          if (!stackStatus) ...[
            const SizedBox(width: AppTheme.spaceMd),
            badge,
          ],
        ]),
      ),
    ));
  }
}

/// Resolves a notification directly through an authenticated owned-post read.
class PostDetailLoaderScreen extends StatefulWidget {
  const PostDetailLoaderScreen(
      {super.key,
      required this.postId,
      this.loadPosts,
      this.loadPost,
      this.apiClient,
      this.onPostAgain});
  final String postId;
  final PostsLoader? loadPosts;
  final PostDetailReader? loadPost;
  final PostDeeApiClient? apiClient;
  final PostAgainHandler? onPostAgain;

  @override
  State<PostDetailLoaderScreen> createState() => _PostDetailLoaderScreenState();
}

class _PostDetailLoaderScreenState extends State<PostDetailLoaderScreen> {
  final _sessions = PostDeeAuthSessionStore.instance;
  PostSummaryResult? _post;
  bool _loading = true;
  int _generation = 0;
  late String? _owner;
  bool _ownerInvalidated = false;
  bool _loadFailed = false;

  String _text(String thai, String english) =>
      postDeeText(context, thai, english);

  Future<PostSummaryResult?> _readPost(String id) async {
    if (widget.loadPost != null) return widget.loadPost!(id);
    if (widget.loadPosts != null) {
      return (await widget.loadPosts!())
          .where((post) => post.id == id)
          .firstOrNull;
    }
    return (widget.apiClient ?? PostDeeApiClient())
        .getPostById(id, includeMedia: true);
  }

  @override
  void initState() {
    super.initState();
    _owner = _sessions.session.stableUserId;
    _sessions.addListener(_ownerChanged);
    _load();
  }

  void _ownerChanged() {
    if (_owner == _sessions.session.stableUserId) return;
    _generation++;
    _ownerInvalidated = true;
    setState(() {
      _post = null;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _sessions.removeListener(_ownerChanged);
    super.dispose();
  }

  Future<void> _load() async {
    if (_ownerInvalidated) return;
    final generation = ++_generation;
    setState(() => _loading = true);
    try {
      final post = await _readPost(widget.postId);
      if (!mounted ||
          generation != _generation ||
          _owner != _sessions.session.stableUserId) {
        return;
      }
      if (post != null && post.id != widget.postId) {
        throw const ApiException('Post id mismatch');
      }
      setState(() {
        _post = post;
        _loadFailed = false;
      });
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() {
          _post = null;
          _loadFailed = true;
        });
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = _post;
    if (post != null) {
      return PostDetailScreen(
          post: post,
          apiClient: widget.apiClient,
          onPostAgain: widget.onPostAgain,
          loadPost: widget.loadPost != null || widget.loadPosts != null
              ? _readPost
              : null,
          refreshOnOpen: false);
    }
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 20;
    final retry = !_ownerInvalidated && _owner == _sessions.session.stableUserId
        ? _load
        : null;
    // Same title style as [PostDetailScreen], so the title stays put when the
    // post arrives.
    final appBar = AppBar(
        title: Text(_text('รายละเอียดโพสต์', 'Post details'),
            style: const TextStyle(
                fontSize: AppTheme.fontHeading, fontWeight: FontWeight.w700)));
    if (_loading) {
      return Scaffold(
          appBar: appBar,
          body: DecoratedBox(
              decoration: AppTheme.screenBackground,
              child: SafeArea(
                  child: PostDeeSkeletonRegion(
                      key: const ValueKey('post-detail-loading'),
                      label: _text(
                          'กำลังโหลดรายละเอียดโพสต์', 'Loading post details'),
                      child: const _PostDetailLoadingSkeleton()))));
    }
    return Scaffold(
        appBar: appBar,
        body: Center(
            child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      PostDeeNotice(
                          key: const ValueKey('post-detail-unavailable'),
                          icon: Icons.info_outline,
                          message: _ownerInvalidated
                              ? _text(
                                  'คุณเข้าสู่ระบบด้วยบัญชีอื่นแล้ว กรุณาเปิดหน้านี้อีกครั้ง',
                                  'You are now signed in with another account. Open this screen again.')
                              : _loadFailed
                                  ? _text(
                                      'โหลดโพสต์ไม่สำเร็จ กรุณาลองใหม่เมื่อมีอินเทอร์เน็ต',
                                      'Could not load this post. Please try again when you are online.')
                                  : _text(
                                      'ไม่พบโพสต์นี้ในบัญชีที่ใช้งาน อาจถูกยกเลิกหรือถูกนำออก',
                                      'This post was not found in your account. It may have been canceled or removed.'),
                          color: AppTheme.accentCyanInk,
                          actionLabel:
                              largeText ? null : _text('ลองใหม่', 'Try again'),
                          onAction: retry),
                      if (largeText && retry != null)
                        TextButton(
                            onPressed: retry,
                            child: PostDeeBalancedWrap(child: Text(_text('ลองใหม่', 'Try again')))),
                    ]))));
  }
}

/// Post details before the post arrives, shaped like [PostDetailScreen]'s
/// preview row, caption and channel cards. It never scrolls; a short screen
/// or large text clips it instead.
class _PostDetailLoadingSkeleton extends StatelessWidget {
  const _PostDetailLoadingSkeleton();

  static const _captionStyle =
      TextStyle(fontSize: AppTheme.fontLabel, height: 1.55);

  @override
  Widget build(BuildContext context) {
    final pillLine = PostDeeSkeletonLine.lineHeightOf(
        context,
        const TextStyle(
            fontSize: AppTheme.fontCaption, fontWeight: FontWeight.w700));
    final labelStyle = const TextStyle(
        fontSize: AppTheme.fontLabel, fontWeight: FontWeight.w700);
    Widget channelCard() => Container(
          padding: const EdgeInsets.all(AppTheme.spaceMd),
          margin: const EdgeInsets.only(bottom: 9),
          decoration: BoxDecoration(
            color: AppTheme.glass,
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            border: Border.all(color: AppTheme.border),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const PostDeeSkeleton(
                width: 40, height: 40, radius: AppTheme.radiusMd),
            const SizedBox(width: AppTheme.spaceMd),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PostDeeSkeletonLine(style: labelStyle, width: 110),
                    const SizedBox(height: 2),
                    PostDeeSkeletonLine(
                        style: AppTheme.captionText, widthFactor: 0.6),
                  ]),
            ),
          ]),
        );
    return ClipRect(
      child: OverflowBox(
        alignment: Alignment.topCenter,
        minHeight: 0,
        maxHeight: double.infinity,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const PostDeeSkeleton(
                      key: ValueKey('post-detail-loading-preview'),
                      width: 104,
                      height: 140,
                      radius: AppTheme.radiusMd),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          PostDeeSkeleton(
                              width: 92,
                              height: (pillLine > 14 ? pillLine : 14) +
                                  AppTheme.spaceSm,
                              radius: AppTheme.pillRadius),
                          const SizedBox(height: AppTheme.spaceSm),
                          PostDeeSkeletonLine(
                              style: const TextStyle(
                                  fontSize: AppTheme.fontCaption),
                              width: 120),
                        ]),
                  ),
                ]),
                const SizedBox(height: 18),
                PostDeeSkeletonLine(
                    style: const TextStyle(
                        fontSize: AppTheme.fontCaption,
                        fontWeight: FontWeight.w700),
                    width: 56),
                const SizedBox(height: 5),
                const PostDeeSkeletonLine(style: _captionStyle, widthFactor: 1),
                const PostDeeSkeletonLine(style: _captionStyle, widthFactor: 1),
                const PostDeeSkeletonLine(
                    style: _captionStyle, widthFactor: 0.6),
                const SizedBox(height: 18),
                PostDeeSkeletonLine(style: labelStyle, width: 112),
                const SizedBox(height: 10),
                channelCard(),
                channelCard(),
              ]),
        ),
      ),
    );
  }
}
