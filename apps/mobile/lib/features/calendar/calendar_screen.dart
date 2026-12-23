import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/auth/auth_session.dart';
import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_localizations.dart';
import '../../core/localization/postdee_phrase_join.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/network/api_error_message.dart';
import '../../core/theme/app_theme.dart';
import '../billing/paywall_screen.dart' show PaywallScreen;
import '../notifications/post_result_signal.dart';
import '../platforms/account_set_picker.dart';
import '../platforms/connections_screen.dart' show connectablePlatforms;
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../platforms/social_platform_logo.dart';
import '../posts/post_change_window.dart';
import '../reminders/reminder_status.dart' show postWaitsForMember;
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_screen_header.dart';
import '../shared/post_schedule_policy.dart';
import '../shared/post_delivery_outcome.dart';
import '../shared/post_status.dart';
import '../shared/post_send_group_sheet.dart';
import '../shared/post_status_pill.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_publishing_motion.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_skeleton.dart';
import '../shared/postdee_status_sheet.dart';
import '../shared/postdee_time_picker.dart';
import '../shared/postdee_notice_card.dart';
import '../shared/postdee_toast.dart';
import '../shared/publishing_availability.dart';
import 'calendar_cover_preview_cache.dart';
import 'calendar_day_count.dart';
import 'calendar_layout_view.dart';
import 'calendar_send_rows.dart';

export 'calendar_layout_view.dart';

part 'calendar_account_offer.dart';

typedef ScheduledPostsLoader = Future<List<ScheduledPostResult>> Function();
typedef CalendarPostsLoader = Future<List<CalendarPostResult>> Function();
typedef CalendarHistoryLoader = Future<List<CalendarPostResult>> Function(
    DateTime activeSince);
typedef ScheduledPostRescheduler = Future<ScheduledPostResult> Function(
  String postId,
  DateTime scheduledAt,
);
typedef ScheduledPostCanceller = Future<void> Function(String postId);
typedef CalendarTimeConverter = DateTime Function(DateTime value);
typedef CalendarSubscriptionLoader = Future<SubscriptionStatusResult>
    Function();
typedef CalendarConnectionsLoader = Future<List<SocialConnectionResult>>
    Function();

/// Opens the composer for a day and, while the calendar shows one account
/// set at a time, the set on screen (null: the composer's default set).
typedef CalendarAddPostForAccountSet = void Function(
    DateTime date, int? accountSet);

/// Draws the Calendar from [view] in place of the phone layout.
typedef CalendarLayoutBuilder = Widget Function(
    BuildContext context, CalendarLayoutView view);

enum _CalendarPendingAction { checkingPlan, rescheduling, canceling }

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({
    super.key,
    this.refreshToken = 0,
    this.isActive = true,
    this.loadScheduledPosts,
    this.loadCalendarPosts,
    this.loadCalendarPostsSince,
    this.reschedulePost,
    this.cancelPost,
    this.loadPost,
    this.loadCoverPost,
    this.extractLegacyCoverFrame,
    this.onAddPost,
    this.onAddPostForDate,
    this.onAddPostForDateInAccountSet,
    this.ownerUserId,
    this.onOpenPostDetail,
    this.onOpenCalendarPostDetail,
    this.toLocalTime,
    this.now,
    this.loadSubscription,
    this.loadSocialConnections,
    this.initialWeekView = true,
    this.layoutBuilder,
    this.postResultSignal,
    this.onBuyMoreAccounts,
    this.loadExtraAccountSets,
    this.onOpenPlans,
  });

  final int refreshToken;
  final bool isActive;
  final ScheduledPostsLoader? loadScheduledPosts;
  final CalendarPostsLoader? loadCalendarPosts;

  /// Loads posts created, scheduled or published on or after the given time.
  /// Used when no complete loader is injected; defaults to the paged API read.
  final CalendarHistoryLoader? loadCalendarPostsSince;
  final ScheduledPostRescheduler? reschedulePost;
  final ScheduledPostCanceller? cancelPost;
  final Future<PostSummaryResult?> Function(String postId)? loadPost;
  final Future<PostSummaryResult?> Function(String postId)? loadCoverPost;
  final CalendarLegacyCoverFrameLoader? extractLegacyCoverFrame;
  final CalendarTimeConverter? toLocalTime;
  final DateTime Function()? now;
  final CalendarSubscriptionLoader? loadSubscription;

  /// Reads the member's account sets so the calendar shows one set at a
  /// time. Without it, the API is read only when the posts come from the API
  /// too; a failed read keeps the calendar without an account filter.
  final CalendarConnectionsLoader? loadSocialConnections;

  /// Jump to the upload flow to schedule a new post.
  final VoidCallback? onAddPost;
  final ValueChanged<DateTime>? onAddPostForDate;

  /// Preferred over [onAddPostForDate]: also names the account set on screen.
  final CalendarAddPostForAccountSet? onAddPostForDateInAccountSet;
  final String? ownerUserId;

  /// Open a read-only result for a post that has finished publishing.
  final ValueChanged<ScheduledPostResult>? onOpenPostDetail;
  final ValueChanged<CalendarPostResult>? onOpenCalendarPostDetail;

  /// Whether the screen opens on the week (the phone) or the month. Read
  /// once, when the screen is created.
  final bool initialWeekView;

  /// Draws the screen instead of the phone layout (the website's wide
  /// Calendar page). Loading, refresh rules, account sets, filters and the
  /// cover cache stay this screen's own, so both layouts behave the same;
  /// null keeps the phone layout.
  final CalendarLayoutBuilder? layoutBuilder;

  /// Post results that reached the app; null uses the app's shared signal.
  final PostResultSignal? postResultSignal;

  /// Opens the purchase of more accounts (Connect channels with its buy
  /// sheet) and completes when the member is back; the accounts are then
  /// read again. Null offers no purchase on the phone; the website never
  /// sells and says to buy in the mobile app instead.
  final Future<void> Function()? onBuyMoreAccounts;

  /// Reads what the member may buy, for one account that cannot buy now;
  /// defaults to the API when the account sets come from the API.
  final CalendarExtraAccountsLoader? loadExtraAccountSets;

  /// Opens the plans for a Pro or Business plan not paid for and completes
  /// when the member is back; defaults to pushing the plans page.
  final Future<void> Function()? onOpenPlans;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen>
    with WidgetsBindingObserver {
  static const _queuedRefreshInterval = Duration(seconds: 30);

  final _apiClient = PostDeeApiClient();
  late AuthSessionBinding _coverSession;
  late CalendarCoverPreviewCache _coverPreviews;
  bool _isLoading = true;
  bool _hasLoaded = false;
  bool _isRefreshing = false;
  late bool _isWeekView = widget.initialWeekView;
  DateTime? _lastUpdated;
  int _ownerGeneration = 0;
  String? _ownerId;
  String? _sessionOwnerId;
  bool _loadInProgress = false;
  bool _reloadRequested = false;
  // What the queued repeat of a running load should read: everything, or
  // only posts active since [_reloadSince] (status polling).
  bool _reloadFull = false;
  DateTime? _reloadSince;
  Future<void>? _activeLoad;
  int _postMutationGeneration = 0;
  bool _appIsResumed = true;
  Object? _loadError;
  List<CalendarPostResult> _posts = const [];
  Timer? _queuedRefreshTimer;
  StreamSubscription<PostResultEvent>? _postResults;
  late DateTime _visibleMonth;
  // Start of the oldest period the user has viewed; history loads back to it.
  late DateTime _historyStart;
  // Start of the window the last successful full read covered; a period that
  // starts before it is still loading (or failed) and has no posts to show.
  DateTime? _loadedSince;
  DateTime? _selectedDay;
  String _platformFilter = 'all';
  // The member's account sets from the last good connections answer; null
  // while sets are off, before the first answer, or when it never came.
  SocialConnectionList? _accountSets;
  // What the member may buy, read with the sets for one account that
  // cannot buy now; null otherwise.
  ExtraAccountSetsStatus? _extraAccountsStatus;
  // The set the calendar shows; null shows the primary set.
  int? _chosenAccountSet;
  String? _pendingActionPostId;
  _CalendarPendingAction? _pendingAction;

  String get _languageCode => _calendarLanguageCode(context);

  String _text(String thai, String english) =>
      _calendarText(context, thai, english);

  String? get _errorMessage {
    final error = _loadError;
    if (error == null) return null;
    if (error is SocketException) {
      return _text(
          'เชื่อมต่อ PostDee ไม่ได้', 'Cannot connect to PostDee');
    }
    return apiErrorMessage(
      error,
      languageCode: _languageCode,
      fallbackMessage: error is ApiException
          ? _text('โหลดปฏิทินโพสต์ไม่สำเร็จ กรุณาลองใหม่อีกครั้ง',
              'Could not load your post calendar. Please try again.')
          : _text(
              'โหลดปฏิทินโพสต์ไม่สำเร็จ', 'Could not load the post calendar'),
    );
  }

  String? get _pendingActionLabel => switch (_pendingAction) {
        _CalendarPendingAction.checkingPlan =>
          _text('กำลังตรวจสอบแพ็กเกจ...', 'Checking plan...'),
        _CalendarPendingAction.rescheduling =>
          _text('กำลังเลื่อนเวลา...', 'Rescheduling...'),
        _CalendarPendingAction.canceling =>
          _text('กำลังยกเลิก...', 'Canceling...'),
        null => null,
      };

  List<String> get _weekdayLabels => postDeeWeekdayLabels(_languageCode);

  String _formatDate(DateTime date) =>
      _formatCalendarDate(date, languageCode: _languageCode);

  String _postCount(int count) =>
      _text('$count โพสต์', '$count post${count == 1 ? '' : 's'}');

  @override
  void initState() {
    super.initState();
    _sessionOwnerId = PostDeeAuthSessionStore.instance.session.stableUserId;
    _ownerId = widget.ownerUserId ?? _sessionOwnerId;
    _coverPreviews = _createCoverPreviews();
    PostDeeAuthSessionStore.instance.addListener(_onSessionChanged);
    WidgetsBinding.instance.addObserver(this);
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    _appIsResumed =
        lifecycleState == null || lifecycleState == AppLifecycleState.resumed;
    final now = _now();
    _visibleMonth = DateTime(now.year, now.month);
    _historyStart = _initialHistoryStart(now);
    _postResults = (widget.postResultSignal ?? PostResultSignal.instance)
        .events
        .listen(_onPostResult);
    if (widget.isActive) {
      unawaited(_loadPosts());
    } else {
      _isLoading = false;
    }
  }

  /// A post result reached the app: read the posts again quietly, the same
  /// read as the 30 s status check. A hidden tab or a background app reads
  /// everything when it comes back, so it needs nothing here.
  void _onPostResult(PostResultEvent event) {
    if (!mounted ||
        !widget.isActive ||
        !_appIsResumed ||
        (event.ownerUserId != null && event.ownerUserId != _ownerId)) {
      return;
    }
    unawaited(_loadPosts(silent: true, readAccountSets: false));
  }

  @override
  void didUpdateWidget(covariant CalendarScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ownerUserId != widget.ownerUserId) {
      _resetOwner();
      if (widget.isActive) unawaited(_loadPosts());
      return;
    }
    if (oldWidget.loadCoverPost != widget.loadCoverPost ||
        oldWidget.extractLegacyCoverFrame != widget.extractLegacyCoverFrame) {
      _replaceCoverPreviews();
    }
    final becameActive = !oldWidget.isActive && widget.isActive;
    final refreshRequested = oldWidget.refreshToken != widget.refreshToken;

    if (!widget.isActive) {
      _queuedRefreshTimer?.cancel();
      _queuedRefreshTimer = null;
    } else if (becameActive || refreshRequested) {
      unawaited(_loadPosts(silent: _posts.isNotEmpty));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (_appIsResumed != resumed) {
      setState(() => _appIsResumed = resumed);
    }
    if (!_appIsResumed) {
      _queuedRefreshTimer?.cancel();
      _queuedRefreshTimer = null;
      return;
    }

    if (widget.isActive) {
      unawaited(_loadPosts(silent: _posts.isNotEmpty));
    }
  }

  @override
  void dispose() {
    _ownerGeneration++;
    unawaited(_postResults?.cancel());
    _coverPreviews.dispose();
    PostDeeAuthSessionStore.instance.removeListener(_onSessionChanged);
    WidgetsBinding.instance.removeObserver(this);
    _queuedRefreshTimer?.cancel();
    super.dispose();
  }

  void _onSessionChanged() {
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    if (_sessionOwnerId == owner) {
      if (!_coverSession.isCurrent) setState(_replaceCoverPreviews);
      return;
    }
    _sessionOwnerId = owner;
    _resetOwner();
    if (widget.isActive &&
        (widget.ownerUserId == null || widget.ownerUserId == owner)) {
      unawaited(_loadPosts());
    }
  }

  void _resetOwner() {
    _ownerGeneration++;
    _postMutationGeneration++;
    _ownerId = widget.ownerUserId ?? _sessionOwnerId;
    _replaceCoverPreviews();
    _queuedRefreshTimer?.cancel();
    _queuedRefreshTimer = null;
    _loadInProgress = false;
    _reloadRequested = false;
    _reloadFull = false;
    _reloadSince = null;
    _activeLoad = null;
    final now = _now();
    setState(() {
      _posts = const [];
      _accountSets = null;
      _extraAccountsStatus = null;
      _chosenAccountSet = null;
      _selectedDay = null;
      _visibleMonth = DateTime(now.year, now.month);
      _historyStart = _initialHistoryStart(now);
      _loadedSince = null;
      _hasLoaded = false;
      _isLoading = widget.isActive;
      _isRefreshing = false;
      _lastUpdated = null;
      _loadError = null;
      _pendingActionPostId = null;
      _pendingAction = null;
    });
  }

  bool _loadStillOwned(int generation, String? sessionOwner) =>
      mounted &&
      generation == _ownerGeneration &&
      sessionOwner == PostDeeAuthSessionStore.instance.session.stableUserId;

  CalendarCoverPreviewCache _createCoverPreviews() {
    final session = PostDeeAuthSessionStore.instance.captureSession();
    _coverSession = session;
    final generation = _ownerGeneration;
    final api = PostDeeApiClient(sessionBinding: session);
    return CalendarCoverPreviewCache(
      extractFrame: widget.extractLegacyCoverFrame,
      loadPost: (id) =>
          widget.loadCoverPost?.call(id) ??
          api.getPostById(id, includeMedia: true),
      isCurrent: () =>
          mounted &&
          session.isCurrent &&
          generation == _ownerGeneration &&
          widget.isActive &&
          _appIsResumed,
    );
  }

  void _replaceCoverPreviews() {
    _coverPreviews.dispose();
    _coverPreviews = _createCoverPreviews();
  }

  /// [readAccountSets] false skips the connections read for background
  /// re-reads of the posts (status polling, an older period).
  /// [refreshSince] re-reads only the posts active since that time (status
  /// polling of the visible month) and keeps the older months already shown.
  Future<void> _loadPosts(
      {bool silent = false,
      bool readAccountSets = true,
      DateTime? refreshSince}) async {
    if (_loadInProgress) {
      if (refreshSince == null) {
        _reloadFull = true;
      } else {
        final pending = _reloadSince;
        _reloadSince = pending == null || refreshSince.isBefore(pending)
            ? refreshSince
            : pending;
      }
      _reloadRequested = true;
      final activeLoad = _activeLoad;
      if (activeLoad != null) await activeLoad;
      return;
    }
    _loadInProgress = true;
    _reloadFull = false;
    _reloadSince = null;

    late final Future<void> load;
    load = _performLoadPosts(
        silent: silent,
        readAccountSets: readAccountSets,
        refreshSince: refreshSince);
    _activeLoad = load;
    try {
      await load;
    } finally {
      if (identical(_activeLoad, load)) _activeLoad = null;
    }
  }

  Future<void> _performLoadPosts(
      {required bool silent,
      required bool readAccountSets,
      DateTime? refreshSince}) async {
    final generation = _ownerGeneration;
    final sessionOwner = PostDeeAuthSessionStore.instance.session.stableUserId;
    final owner = _ownerId;
    if (!silent) _replaceCoverPreviews();
    setState(() {
      _isLoading = !_hasLoaded;
      _isRefreshing = _hasLoaded;
      _loadError = null;
    });

    // Read in parallel with the posts and applied with them, so the first
    // calendar never shows several accounts mixed together.
    final accountSetsLoad = readAccountSets
        ? _loadAccountSets()
        : Future<_CalendarAccountsAnswer?>.value();
    var firstPass = true;
    try {
      do {
        // A repeat reads everything when any caller asked for everything.
        final askedSince = firstPass
            ? refreshSince
            : _reloadFull
                ? null
                : _reloadSince;
        firstPass = false;
        _reloadFull = false;
        _reloadSince = null;
        _reloadRequested = false;
        final mutationGeneration = _postMutationGeneration;
        // A partial read needs a full window underneath it; otherwise (or
        // with a complete-history loader) it reads the whole window.
        final loadedSince = _loadedSince;
        final partial =
            askedSince != null && _loadsHistoryWindow && loadedSince != null;
        final since = partial
            ? (askedSince.isBefore(loadedSince) ? loadedSince : askedSince)
            : _historyStart;
        try {
          final posts = await _loadCalendarPosts(since);
          final accountSets = await accountSetsLoad;

          if (!_loadStillOwned(generation, sessionOwner)) return;
          if (mutationGeneration != _postMutationGeneration) continue;

          final owned = posts
              .where((post) =>
                  owner == null || post.userId == null || post.userId == owner)
              .toList();
          final List<CalendarPostResult> sorted;
          if (partial) {
            // Replace the refreshed part; keep earlier months as they were.
            // A capped answer may be missing older rows, so it only adds.
            final fresh = {for (final post in owned) post.id};
            final capped = posts.length >=
                PostDeeApiClient.calendarPostPageSize *
                    PostDeeApiClient.calendarPostMaxPages;
            sorted = [
              for (final post in _posts)
                if (!fresh.contains(post.id) &&
                    (capped || !_isActiveSince(post, since)))
                  post,
              ...owned,
            ];
          } else {
            sorted = owned;
          }
          sorted.sort((left, right) =>
              _calendarTimeFor(left).compareTo(_calendarTimeFor(right)));

          setState(() {
            if (accountSets != null) {
              _accountSets = accountSets.sets;
              _extraAccountsStatus = accountSets.extras;
            }
            _posts = sorted;
            if (!partial) _loadedSince = since;
            _hasLoaded = true;
            _lastUpdated = _now();
            _loadError = null;
            // Prefer upcoming posts in the visible month. Old scheduled
            // history must never pull the initial calendar into a past month.
            final today = _now();
            // Only the account set on screen counts (all posts without one).
            final firstInMonth = _accountPosts.where((post) {
              final at = _calendarTimeFor(post);
              return at.year == _visibleMonth.year &&
                  at.month == _visibleMonth.month &&
                  !at.isBefore(DateTime(today.year, today.month, today.day));
            }).firstOrNull;
            if (_selectedDay == null && firstInMonth != null) {
              final first = _calendarTimeFor(firstInMonth);
              _selectedDay = DateTime(first.year, first.month, first.day);
            }
          });
        } catch (error) {
          final accountSets = await accountSetsLoad;
          if (!_loadStillOwned(generation, sessionOwner)) return;
          setState(() {
            if (accountSets != null) {
              _accountSets = accountSets.sets;
              _extraAccountsStatus = accountSets.extras;
            }
            _loadError = error;
          });
        }
      } while (_reloadRequested && _loadStillOwned(generation, sessionOwner));
    } finally {
      if (_loadStillOwned(generation, sessionOwner)) {
        _loadInProgress = false;
        setState(() {
          _isLoading = false;
          _isRefreshing = false;
        });
        _syncQueuedRefresh();
      }
    }
  }

  Future<List<CalendarPostResult>> _loadCalendarPosts(DateTime since) async {
    final loader = widget.loadCalendarPosts;
    if (loader != null) return loader();
    final legacyLoader = widget.loadScheduledPosts;
    if (legacyLoader != null) {
      return (await legacyLoader())
          .map(CalendarPostResult.fromScheduledPost)
          .toList();
    }
    final historyLoader = widget.loadCalendarPostsSince;
    if (historyLoader != null) return historyLoader(since);
    return _apiClient.listCalendarPosts(activeSince: since);
  }

  /// The server's `activeSince` rule: created, scheduled or published at or
  /// after [since].
  static bool _isActiveSince(CalendarPostResult post, DateTime since) => [
        post.createdAt,
        post.scheduledAt,
        post.publishedAt,
      ].any((time) => time != null && !time.isBefore(since));

  /// Whether the visible period's posts have arrived. False while an older
  /// period is still loading or its read failed: it must not look empty.
  bool get _periodCovered {
    if (!_hasLoaded) return false;
    if (!_loadsHistoryWindow) return true;
    final since = _loadedSince;
    return since != null && !_periodStart.isBefore(since);
  }

  CalendarConnectionsLoader? get _connectionsLoader =>
      widget.loadSocialConnections ??
      (_loadsHistoryWindow && widget.loadCalendarPostsSince == null
          ? _apiClient.listSocialConnections
          : null);

  /// The account sets answer, best effort: null when there is no loader or
  /// the read failed, which keeps the sets already on screen (none at first)
  /// and shows no error of its own.
  Future<_CalendarAccountsAnswer?> _loadAccountSets() async {
    final loader = _connectionsLoader;
    if (loader == null) return null;
    final SocialConnectionList? sets;
    try {
      sets = socialAccountSetsOf(await loader());
    } catch (_) {
      return null;
    }
    return (sets: sets, extras: await _readExtraAccountsFor(sets));
  }

  bool get _loadsHistoryWindow =>
      widget.loadCalendarPosts == null && widget.loadScheduledPosts == null;

  // The first window covers both the current month and the current week, which
  // can start in the previous month (the default view is a Monday-first week).
  DateTime _initialHistoryStart(DateTime now) {
    final monthStart = DateTime(now.year, now.month);
    final weekStart = DateTime(now.year, now.month, now.day - now.weekday + 1);
    return weekStart.isBefore(monthStart) ? weekStart : monthStart;
  }

  // Loads further back when the visible period starts before the loaded window,
  // after a day change or a week/month switch.
  // Reopening a period whose earlier read failed tries it again.
  void _extendHistoryToVisiblePeriod() {
    final periodStart = _periodStart;
    final earlier = periodStart.isBefore(_historyStart);
    if (_loadsHistoryWindow &&
        (earlier || (_hasLoaded && !_periodCovered && !_loadInProgress))) {
      if (earlier) _historyStart = periodStart;
      unawaited(_loadPosts(silent: true, readAccountSets: false));
    } else if (!_loadInProgress) {
      _syncQueuedRefresh(restart: false);
    }
  }

  /// The months on screen: the visible month, or both months a week spans.
  ({DateTime from, DateTime to}) get _visibleMonths {
    final start = _periodStart;
    final end = _periodEnd;
    return (
      from: DateTime(start.year, start.month),
      to: DateTime(end.year, end.month + 1),
    );
  }

  /// Only queued or sending posts in the months on screen need polling.
  bool get _visibleMonthsHavePendingPost {
    if (!_periodCovered) return false;
    final months = _visibleMonths;
    return _posts.any((post) {
      if (!_needsStatusRefresh(post)) return false;
      final at = _calendarTimeFor(post);
      return !at.isBefore(months.from) && at.isBefore(months.to);
    });
  }

  /// Polls the visible months every 30 s while they hold a queued or sending
  /// post. Other months refresh on a full read (pull to refresh, the tab or
  /// the app opening again). [restart] false keeps a timer already running.
  void _syncQueuedRefresh({bool restart = true}) {
    final needed = mounted &&
        _appIsResumed &&
        widget.isActive &&
        _visibleMonthsHavePendingPost;
    if (!needed || restart) {
      _queuedRefreshTimer?.cancel();
      _queuedRefreshTimer = null;
    }
    if (!needed || _queuedRefreshTimer != null) return;

    _queuedRefreshTimer = Timer(_queuedRefreshInterval, () {
      _queuedRefreshTimer = null;
      if (mounted &&
          _appIsResumed &&
          widget.isActive &&
          _visibleMonthsHavePendingPost) {
        unawaited(_loadPosts(
            silent: true,
            readAccountSets: false,
            refreshSince: _visibleMonths.from));
      }
    });
  }

  DateTime _calendarTimeFor(CalendarPostResult post) {
    final status = post.status.toUpperCase();
    final isFinished = status == 'PUBLISHED' ||
        status == 'PARTIAL_PUBLISHED' ||
        status == 'FAILED';
    final timestamp = (isFinished ? post.publishedAt : null) ??
        post.scheduledAt ??
        post.createdAt;
    return _toLocalTime(timestamp);
  }

  DateTime _toLocalTime(DateTime value) =>
      widget.toLocalTime?.call(value) ?? value.toLocal();

  DateTime _now() => widget.now?.call() ?? DateTime.now();

  // The prototype always keeps one day selected; default to today.
  DateTime get _activeDay {
    final day = (_selectedDay ?? _now()).toLocal();
    return DateTime(day.year, day.month, day.day);
  }

  String _dayKey(DateTime date) => '${date.year}-${date.month}-${date.day}';

  /// The set posts without a set number belong to: the primary set.
  int? get _primaryAccountSetNumber =>
      _accountSets?.primarySet?.setNumber ??
      _accountSets?.accountSets.firstOrNull?.setNumber;

  /// One entry per account set: the member's sets plus any set that only
  /// old posts still name (it was removed after they were made), by number.
  List<SocialAccountSet> get _calendarAccountSets {
    final sets = _accountSets;
    if (sets == null) return const [];
    final entries = [...sets.accountSets];
    final numbers = {for (final set in entries) set.setNumber};
    for (final post in _posts) {
      final number = post.accountSet;
      if (number != null && numbers.add(number)) {
        entries.add(SocialAccountSet(setNumber: number));
      }
    }
    entries.sort((a, b) => a.setNumber.compareTo(b.setNumber));
    return entries;
  }

  /// The set the calendar shows, or null while it shows every post (sets
  /// off, or only one set). A chosen set that is gone falls back to the
  /// primary set.
  int? get _shownAccountSet {
    final entries = _calendarAccountSets;
    if (entries.length < 2) return null;
    final chosen = _chosenAccountSet;
    if (chosen != null && entries.any((set) => set.setNumber == chosen)) {
      return chosen;
    }
    return _primaryAccountSetNumber ?? entries.first.setNumber;
  }

  /// Posts of the set on screen; a post without a set number belongs to the
  /// primary set. Every post while no set is shown.
  List<CalendarPostResult> get _accountPosts {
    final shown = _shownAccountSet;
    if (shown == null) return _posts;
    final primary = _primaryAccountSetNumber;
    return _posts
        .where((post) => (post.accountSet ?? primary) == shown)
        .toList();
  }

  /// The filter is a brand: a reminder kind's post shows under it.
  List<CalendarPostResult> get _visiblePosts => _accountPosts
      .where((p) =>
          _platformFilter == 'all' ||
          p.platforms.any((value) => platformBrandCode(value) == _platformFilter))
      .toList();

  /// [_visiblePosts] as rows: posts sent together at the same time share
  /// one row, and every count counts rows.
  CalendarSendRows get _visibleRows => CalendarSendRows(_visiblePosts);

  Map<String, int> get _dayCounts {
    final counts = <String, int>{};
    for (final post in _visibleRows.shown) {
      final key = _dayKey(_calendarTimeFor(post));
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return counts;
  }

  List<CalendarPostResult> _dayPostsOf(CalendarSendRows rows) => rows.shown
      .where((p) => _isSameDay(_calendarTimeFor(p), _activeDay))
      .toList();

  /// The first day after the selected one that has a post for the current
  /// channel filter. An empty day links there instead of a dead end.
  DateTime? get _nextPostDay {
    final after =
        DateTime(_activeDay.year, _activeDay.month, _activeDay.day + 1);
    for (final post in _visiblePosts) {
      final at = _calendarTimeFor(post);
      if (!at.isBefore(after)) return DateTime(at.year, at.month, at.day);
    }
    return null;
  }

  DateTime get _periodStart => _isWeekView
      ? DateTime(_activeDay.year, _activeDay.month,
          _activeDay.day - _activeDay.weekday + 1)
      : DateTime(_activeDay.year, _activeDay.month);

  DateTime get _periodEnd => _isWeekView
      ? DateTime(_periodStart.year, _periodStart.month, _periodStart.day + 6)
      : DateTime(_activeDay.year, _activeDay.month + 1, 0);

  void _changePeriod(int delta) {
    _selectDay(_isWeekView
        ? DateTime(
            _activeDay.year, _activeDay.month, _activeDay.day + 7 * delta)
        : DateTime(_activeDay.year, _activeDay.month + delta));
  }

  void _selectDay(DateTime date) {
    setState(() {
      _selectedDay = DateTime(date.year, date.month, date.day);
      _visibleMonth = DateTime(date.year, date.month);
    });
    _extendHistoryToVisiblePeriod();
  }

  bool get _hasAddAction =>
      widget.onAddPostForDateInAccountSet != null ||
      widget.onAddPostForDate != null ||
      widget.onAddPost != null;
  bool get _isPastDay {
    final now = _now().toLocal();
    return _activeDay.isBefore(DateTime(now.year, now.month, now.day));
  }

  void _addPostForDay() {
    if (_isPastDay) {
      _showScheduleMessage(_text(
          'วันที่ผ่านมาแล้ว กรุณาเลือกวันนี้หรือวันถัดไป',
          'This date has passed. Choose today or a later date.'));
      return;
    }
    final forAccountSet = widget.onAddPostForDateInAccountSet;
    if (forAccountSet != null) {
      forAccountSet(_activeDay, _shownAccountSet);
    } else if (widget.onAddPostForDate != null) {
      widget.onAddPostForDate!(_activeDay);
    } else {
      widget.onAddPost?.call();
    }
  }

  /// A row of posts sent together asks which channel first, then acts like
  /// a tap on that channel's own post.
  VoidCallback? _rowTapHandler(CalendarSendRows rows, CalendarPostResult shown) {
    final row = rows.rowOf(shown);
    if (!row.isGroup) return _postTapHandler(row.lead);
    if (_pendingActionPostId != null) return null;
    return () async {
      final generation = _ownerGeneration;
      final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
      final post = await pickPostFromSendGroup(context, row);
      if (post == null || !mounted || !_loadStillOwned(generation, owner)) {
        return;
      }
      _postTapHandler(post)?.call();
    };
  }

  VoidCallback? _postTapHandler(CalendarPostResult post) {
    if (_pendingActionPostId != null) return null;

    if (_canEditQueue(post)) {
      return () => _showPostActions(post);
    }

    if (_canOpenPostDetail(post)) return _detailOpener(post);

    return null;
  }

  /// Opens [post]'s details through the host, or null when the host offers
  /// no details page.
  VoidCallback? _detailOpener(CalendarPostResult post) {
    final openCalendarPost = widget.onOpenCalendarPostDetail;
    if (openCalendarPost != null) return () => openCalendarPost(post);
    final openScheduledPost = widget.onOpenPostDetail;
    final scheduledPost = post.toScheduledPost();
    if (scheduledPost != null && openScheduledPost != null) {
      return () => openScheduledPost(scheduledPost);
    }
    return null;
  }

  /// The time can change until the post's reschedule lead before its time;
  /// without a lead (older servers, earlier publishing path) it never closes.
  bool _canReschedule(CalendarPostResult post) =>
      _canEditQueue(post) &&
      postWindowOpen(
          post.scheduledAt!, _now(), postRescheduleLead(post.changeRules));

  /// A waiting post can be canceled until the post's cancel lead before its
  /// time; without a lead it never closes.
  bool _canCancel(CalendarPostResult post) =>
      _canEditQueue(post) &&
      postWindowOpen(post.scheduledAt!, _now(), postCancelLead(post.changeRules));

  String get _rescheduleClosedMessage =>
      _text(postRescheduleWindowClosedThai, postRescheduleWindowClosedEnglish);

  String get _cancelClosedMessage =>
      _text(postCancelWindowClosedThai, postCancelWindowClosedEnglish);

  Future<void> _showPostActions(CalendarPostResult post) async {
    if (!_canEditQueue(post)) return;
    final generation = _ownerGeneration;
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    final canReschedule = _canReschedule(post);
    final canCancel = _canCancel(post);
    // Post details show the clip and caption, edit the caption and post now
    // (launch audit 2026-12-08, B13); the time and cancel stay here.
    final openDetail = _detailOpener(post);

    await showPostDeeSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        top: false,
        child: Column(
          key: const ValueKey('calendar-post-actions-sheet'),
          mainAxisSize: MainAxisSize.min,
          children: [
            if (openDetail != null)
              PostDeePressFeedback(child: ListTile(
                key: const ValueKey('calendar-action-details'),
                leading: Icon(Icons.article_outlined,
                    color: AppTheme.accentCyanInk),
                title: PostDeeBalancedWrap(child: Text(_calendarText(
                    context, 'ดูรายละเอียดโพสต์', 'View post details'))),
                onTap: () {
                  Navigator.of(context).pop();
                  if (!_loadStillOwned(generation, owner)) return;
                  openDetail();
                },
              )),
            PostDeePressFeedback(child: ListTile(
              key: const ValueKey('calendar-action-reschedule'),
              enabled: canReschedule,
              leading: Icon(Icons.schedule,
                  color: canReschedule
                      ? AppTheme.accentCyanInk
                      : AppTheme.textMuted),
              title: PostDeeBalancedWrap(child: Text(_calendarText(context, 'เลื่อนเวลา', 'Reschedule'))),
              // Why the action is off: the server refuses it this close.
              subtitle: canReschedule
                  ? null
                  : Text(_calendarText(context, postRescheduleWindowClosedThai,
                      postRescheduleWindowClosedEnglish)),
              onTap: canReschedule
                  ? () {
                      Navigator.of(context).pop();
                      if (!_loadStillOwned(generation, owner)) return;
                      _reschedule(post);
                    }
                  : null,
            )),
            PostDeePressFeedback(child: ListTile(
              key: const ValueKey('calendar-action-cancel'),
              enabled: canCancel,
              leading: Icon(Icons.delete_outline,
                  color: canCancel ? AppTheme.danger : AppTheme.textMuted),
              title: PostDeeBalancedWrap(child: Text(_calendarText(context, 'ยกเลิกโพสต์', 'Cancel post'),
                  style: canCancel ? TextStyle(color: AppTheme.danger) : null)),
              subtitle: canCancel
                  ? null
                  : Text(_calendarText(context, postCancelWindowClosedThai,
                      postCancelWindowClosedEnglish)),
              onTap: canCancel
                  ? () {
                      Navigator.of(context).pop();
                      if (!_loadStillOwned(generation, owner)) return;
                      _cancel(post);
                    }
                  : null,
            )),
            const SizedBox(height: AppTheme.spaceSm),
          ],
        ),
      ),
    );
  }

  Future<void> _reschedule(CalendarPostResult post) async {
    if (!_canEditQueue(post) || _pendingActionPostId != null) return;
    if (!_canReschedule(post)) {
      _showScheduleMessage(_rescheduleClosedMessage, post: post);
      return;
    }
    final ownerUserId = PostDeeAuthSessionStore.instance.session.stableUserId;
    final generation = _ownerGeneration;

    setState(() {
      _pendingActionPostId = post.id;
      _pendingAction = _CalendarPendingAction.checkingPlan;
    });
    try {
      final subscription = await _loadScheduleSubscription();
      if (!mounted || !_loadStillOwned(generation, ownerUserId)) return;
      final limit = subscription.scheduleAheadLimit;
      if (!subscription.canSchedule || limit == null) {
        _showScheduleMessage(
            getSchedulePaidPlanMessage(languageCode: _languageCode),
            tone: PostDeeToastTone.info);
        return;
      }
      setState(() => _pendingAction = null);
      await _rescheduleWhileLocked(post, limit, ownerUserId, generation);
    } catch (_) {
      if (mounted && _loadStillOwned(generation, ownerUserId)) {
        _showScheduleMessage(getScheduleSubscriptionUnavailableMessage(
            languageCode: _languageCode));
      }
    } finally {
      if (mounted && _loadStillOwned(generation, ownerUserId)) {
        setState(() {
          _pendingActionPostId = null;
          _pendingAction = null;
        });
      }
    }
  }

  Future<SubscriptionStatusResult> _loadScheduleSubscription() =>
      (widget.loadSubscription ?? _apiClient.loadCurrentSubscription)();

  /// With [post] the message shows that post's clip.
  void _showScheduleMessage(String message,
          {PostDeeToastTone tone = PostDeeToastTone.error,
          CalendarPostResult? post}) =>
      ScaffoldMessenger.of(context).showSnackBar(postDeeToast(Text(message),
          icon: post == null ? Icons.calendar_month_rounded : null,
          picture: post == null ? null : PostDeeNoticeClip(post: post),
          tone: tone));

  Future<void> _rescheduleWhileLocked(CalendarPostResult post, Duration limit,
      String? ownerUserId, int generation) async {
    final current = _toLocalTime(post.scheduledAt!);
    final currentNow = _now();
    final today = DateTime(
      currentNow.year,
      currentNow.month,
      currentNow.day,
    );
    final lastDate = today.add(limit);
    final currentDate = DateTime(current.year, current.month, current.day);
    final initialDate = currentDate.isBefore(today)
        ? today
        : currentDate.isAfter(lastDate)
            ? lastDate
            : currentDate;
    final date = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: today,
      lastDate: lastDate,
    );
    if (date == null || !mounted || !_loadStillOwned(generation, ownerUserId)) {
      return;
    }

    final time = await showPostDeeTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
      date: date,
      languageCode: _languageCode,
    );
    if (time == null || !mounted || !_loadStillOwned(generation, ownerUserId)) {
      return;
    }

    final next =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    final subscription = await _loadScheduleSubscription();
    if (!mounted || !_loadStillOwned(generation, ownerUserId)) return;
    if (!subscription.canSchedule || subscription.scheduleAheadLimit == null) {
      _showScheduleMessage(
          getSchedulePaidPlanMessage(languageCode: _languageCode),
          tone: PostDeeToastTone.info);
      return;
    }
    final validationNow = _now();

    // The pickers may have stayed open until the post was too close to move.
    if (!_canReschedule(post)) {
      _showScheduleMessage(_rescheduleClosedMessage, post: post);
      return;
    }

    if (!next.isAfter(validationNow)) {
      ScaffoldMessenger.of(context).showSnackBar(
        postDeeToast(
            Text(_text('เวลาที่เลื่อนต้องเป็นเวลาในอนาคต',
                'The rescheduled time must be in the future.')),
            picture: PostDeeNoticeClip(post: post),
            tone: PostDeeToastTone.error),
      );
      return;
    }

    if (!subscription.allowsScheduleAt(next, now: validationNow)) {
      ScaffoldMessenger.of(context).showSnackBar(
        postDeeToast(
            Text(subscription.scheduleLimitMessage(
                rescheduling: true, languageCode: _languageCode)),
            picture: PostDeeNoticeClip(post: post),
            tone: PostDeeToastTone.info),
      );
      return;
    }

    setState(() {
      _pendingActionPostId = post.id;
      _pendingAction = _CalendarPendingAction.rescheduling;
    });

    try {
      final reschedulePost = widget.reschedulePost ?? _apiClient.reschedulePost;
      if (!mounted || !_loadStillOwned(generation, ownerUserId)) return;
      final updated = await reschedulePost(post.id, next);
      final updatedPost = CalendarPostResult(
        id: updated.id,
        caption: updated.caption,
        updatedAt: updated.updatedAt,
        platformSettings: updated.platformSettings,
        videoS3Key: updated.videoS3Key,
        platforms: updated.platforms,
        status: updated.status,
        createdAt: updated.createdAt,
        scheduledAt: updated.scheduledAt,
        publishedAt: updated.publishedAt,
        platformResults: updated.platformResults,
        userId: updated.userId,
        videoUrl: post.videoUrl,
        coverImageUrl: post.coverImageUrl,
        coverImageS3Key: post.coverImageS3Key,
        coverFrameTimeMs: post.coverFrameTimeMs,
        thumbnailUrl: post.thumbnailUrl,
        mediaDeletedAt: post.mediaDeletedAt,
        changeRules: updated.changeRules,
        // Rescheduling never moves a post to another account set.
        accountSet: post.accountSet,
      );
      if (!mounted || !_loadStillOwned(generation, ownerUserId)) return;
      if (updatedPost.userId != null && updatedPost.userId != _ownerId) return;
      _postMutationGeneration += 1;
      if (mounted) {
        final updatedTime = _calendarTimeFor(updatedPost);
        setState(() {
          _posts = [
            for (final currentPost in _posts)
              if (currentPost.id == updatedPost.id)
                updatedPost
              else
                currentPost,
          ]..sort((left, right) =>
              _calendarTimeFor(left).compareTo(_calendarTimeFor(right)));
          _selectedDay = DateTime(
            updatedTime.year,
            updatedTime.month,
            updatedTime.day,
          );
          _visibleMonth = DateTime(updatedTime.year, updatedTime.month);
        });
      }
    } on ApiException catch (error) {
      if (mounted && _loadStillOwned(generation, ownerUserId)) {
        ScaffoldMessenger.of(context).showSnackBar(
          postDeeToast(
            Text(
              isPublishingUnavailable(error)
                  ? getPublishingUnavailableActionMessage(
                      languageCode: _languageCode)
                  : error.code == postEditWindowClosedCode
                  ? _rescheduleClosedMessage
                  : postScheduleApiErrorMessage(error,
                          plan: subscription.plan,
                          rescheduling: true,
                          languageCode: _languageCode) ??
                      _text('เลื่อนเวลาไม่สำเร็จ ลองใหม่อีกครั้ง',
                          'Could not reschedule. Please try again.'),
            ),
            picture: PostDeeNoticeClip(post: post),
            tone: PostDeeToastTone.error,
          ),
        );
      }
      return;
    } catch (_) {
      if (mounted && _loadStillOwned(generation, ownerUserId)) {
        ScaffoldMessenger.of(context).showSnackBar(
          postDeeToast(
              Text(_text('เลื่อนเวลาไม่สำเร็จ ลองใหม่อีกครั้ง',
                  'Could not reschedule. Please try again.')),
              picture: PostDeeNoticeClip(post: post),
              tone: PostDeeToastTone.error),
        );
      }
      return;
    }

    if (!mounted || !_loadStillOwned(generation, ownerUserId)) return;
    // Keep the action locked until refresh finishes, but stop the spinner
    // once the mutation itself has completed.
    setState(() => _pendingAction = null);
    await _loadPosts();
    if (!mounted || !_loadStillOwned(generation, ownerUserId)) return;

    ScaffoldMessenger.of(context).showSnackBar(
      postDeeToast(
          Text(_text(
              'เลื่อนเป็น ${_formatDate(next)} ${_formatTime(next)}',
              'Rescheduled to ${_formatDate(next)} ${_formatTime(next)}')),
          picture: PostDeeNoticeClip(post: post),
          tone: PostDeeToastTone.success),
    );
  }

  Future<void> _cancel(CalendarPostResult post) async {
    if (!_canEditQueue(post) || _pendingActionPostId != null) return;
    if (!_canCancel(post)) {
      _showScheduleMessage(_cancelClosedMessage, post: post);
      return;
    }
    final generation = _ownerGeneration;
    final ownerUserId = PostDeeAuthSessionStore.instance.session.stableUserId;

    // The app's one confirm look: the floating status card, with the
    // destructive action in the error colour.
    PostDeeStatusSheetData sheet(BuildContext context) => PostDeeStatusSheetData(
          icon: Icons.event_busy_rounded,
          iconColor: AppTheme.danger,
          iconTint: AppTheme.statusProblemBackground,
          title: _calendarText(context, 'ยกเลิกโพสต์นี้?', 'Cancel this post?'),
          body: _calendarText(
              context,
              'โพสต์นี้จะไม่ถูกส่ง และจะหายจากปฏิทิน',
              'This post will not be sent and will leave your calendar.'),
          primaryLabel: _calendarText(context, 'ยกเลิกโพสต์', 'Cancel post'),
          secondaryLabel: _calendarText(context, 'ไม่ยกเลิก', 'Keep post'),
          destructive: true,
        );
    final confirmed = await showPostDeeStatusSheet(context,
        data: sheet(context),
        localizeData: (sheetContext, _) => sheet(sheetContext));

    if (confirmed != true ||
        !mounted ||
        !_loadStillOwned(generation, ownerUserId)) {
      return;
    }
    // The dialog may have stayed open until the post was about to go out.
    if (!_canCancel(post)) {
      _showScheduleMessage(_cancelClosedMessage, post: post);
      return;
    }

    setState(() {
      _pendingActionPostId = post.id;
      _pendingAction = _CalendarPendingAction.canceling;
    });

    try {
      final cancelPost = widget.cancelPost ?? _apiClient.cancelPost;
      await cancelPost(post.id);
      if (!mounted || !_loadStillOwned(generation, ownerUserId)) return;
      _postMutationGeneration += 1;
    } catch (error) {
      // The server kept the post because it is about to go out.
      final windowClosed =
          error is ApiException && error.code == postCancelWindowClosedCode;
      // A channel already has the post, so the server kept it.
      final kept =
          error is ApiException && error.code == postAlreadyPublishedCode;
      if (mounted && _loadStillOwned(generation, ownerUserId)) {
        final keptMessage = _text(
            postAlreadyPublishedMessage, postAlreadyPublishedEnglishMessage);
        // A missing response does not prove that cancellation failed. Read the
        // same owned row without retrying the mutation or sending any video.
        String message;
        try {
          final latest = await (widget.loadPost?.call(post.id) ??
              _apiClient.getPostById(post.id));
          if (!mounted || !_loadStillOwned(generation, ownerUserId)) return;
          if (latest != null && latest.id != post.id) {
            throw const ApiException('Post id mismatch');
          }
          final latestOwner =
              latest is CalendarPostResult ? latest.userId : null;
          if (latestOwner != null && latestOwner != _ownerId) {
            throw const ApiException('Post owner mismatch');
          }
          _postMutationGeneration++;
          setState(() {
            _posts = [
              for (final current in _posts)
                if (current.id != post.id)
                  current
                else if (latest != null)
                  CalendarPostResult(
                    id: latest.id,
                    caption: latest.caption,
                    updatedAt: latest.updatedAt,
                    platformSettings: latest.platformSettings,
                    videoS3Key: latest.videoS3Key,
                    platforms: latest.platforms,
                    status: latest.status,
                    createdAt: latest.createdAt,
                    scheduledAt: latest.scheduledAt,
                    publishedAt: latest.publishedAt,
                    platformResults: latest.platformResults,
                    userId: post.userId,
                    videoUrl: latest.videoUrl,
                    coverImageUrl: latest.coverImageUrl,
                    coverImageS3Key: latest.coverImageS3Key,
                    coverFrameTimeMs: latest.coverFrameTimeMs,
                    thumbnailUrl: latest.thumbnailUrl,
                    mediaDeletedAt: latest.mediaDeletedAt,
                    changeRules: latest.changeRules,
                    accountSet: latest.accountSet ?? post.accountSet,
                  )
            ];
            _lastUpdated = _now();
          });
          message = windowClosed && latest != null
              ? _cancelClosedMessage
              : kept && latest != null
              ? keptMessage
              : latest == null
              ? _text('ไม่พบโพสต์นี้ในรายการแล้ว อาจถูกยกเลิกหรือถูกนำออก',
                  'This post is no longer listed. It may have been canceled or removed.')
              : latest.status.toUpperCase() == 'PUBLISHING'
                  ? _text(
                      'โพสต์เริ่มส่งแล้ว จึงยกเลิกไม่ได้ กรุณาติดตามผลล่าสุด',
                      'This post has started sending and cannot be canceled. Check its latest status.')
                  : latest.status.toUpperCase() != 'QUEUED'
                      ? _text('สถานะโพสต์เปลี่ยนแล้ว กำลังแสดงผลล่าสุด',
                          'The post status has changed. Showing the latest information.')
                      : _text(
                          'ยังยกเลิกไม่สำเร็จ โพสต์นี้ยังรอส่งตามเวลาเดิม กรุณาลองยกเลิกอีกครั้ง',
                          'Not canceled. This post is still scheduled and will be sent. Please try again.');
          _syncQueuedRefresh();
        } catch (_) {
          message = windowClosed
              ? _cancelClosedMessage
              : kept
              ? keptMessage
              : _text(
                  'ตรวจไม่ได้ว่ายกเลิกสำเร็จหรือไม่ โพสต์นี้อาจยังถูกส่ง เมื่อมีอินเทอร์เน็ตให้รีเฟรชเพื่อตรวจอีกครั้ง',
                  'Could not check if this post was canceled. It may still be sent. Refresh when you are online.');
        }
        if (!mounted || !_loadStillOwned(generation, ownerUserId)) return;
        ScaffoldMessenger.of(context).showSnackBar(
            postDeeToast(Text(message), picture: PostDeeNoticeClip(post: post), tone: PostDeeToastTone.error));
      }
      return;
    } finally {
      if (mounted && _loadStillOwned(generation, ownerUserId)) {
        setState(() {
          _pendingActionPostId = null;
          _pendingAction = null;
        });
      }
    }

    if (!mounted || !_loadStillOwned(generation, ownerUserId)) return;
    setState(() => _posts = _posts.where((p) => p.id != post.id).toList());
    ScaffoldMessenger.of(context).showSnackBar(
      postDeeToast(Text(_text('ยกเลิกโพสต์แล้ว', 'Post canceled')),
          picture: PostDeeNoticeClip(post: post),
          tone: PostDeeToastTone.success),
    );
  }

  @override
  Widget build(BuildContext context) {
    final layoutBuilder = widget.layoutBuilder;
    if (layoutBuilder != null) {
      return TickerMode(
        enabled: _motionEnabled,
        child: layoutBuilder(context, _layoutView()),
      );
    }
    final padding = MediaQuery.sizeOf(context).width <= 360 ? 8.0 : 16.0;
    return TickerMode(
      enabled: _motionEnabled,
      child: RefreshIndicator(
        key: const ValueKey('calendar-pull-refresh'),
        onRefresh: _loadPosts,
        color: AppTheme.accent,
        child: SingleChildScrollView(
          key: const ValueKey('calendar-screen'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
              padding, 8, padding, AppTheme.navClearance(context)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(),
              const SizedBox(height: 12),
              if (_showsAccountSetSelector) ...[
                _buildAccountSetSelector(),
                const SizedBox(height: AppTheme.spaceMd),
              ],
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                    child: Wrap(spacing: 5, runSpacing: 6, children: [
                _FilterChip(
                    key: const ValueKey('calendar-week-view'),
                    label: _text('สัปดาห์', 'Week'),
                    animate: _motionEnabled,
                    selected: _isWeekView,
                    onTap: () {
                      setState(() => _isWeekView = true);
                      _extendHistoryToVisiblePeriod();
                    }),
                _FilterChip(
                    key: const ValueKey('calendar-month-view'),
                    label: _text('เดือน', 'Month'),
                    animate: _motionEnabled,
                    selected: !_isWeekView,
                    onTap: () {
                      setState(() => _isWeekView = false);
                      _extendHistoryToVisiblePeriod();
                    }),
                PostDeePressFeedback(
                  enabled: _motionEnabled,
                  child: TextButton(
                    key: const ValueKey('calendar-today'),
                    onPressed: () => _selectDay(_now().toLocal()),
                    style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        foregroundColor: AppTheme.accentCyanInk),
                    child: PostDeeBalancedWrap(child: Text(_text('วันนี้', 'Today'))),
                  ),
                ),
              ])),
                _buildRefreshButton(),
              ]),
              const SizedBox(height: 9),
              _buildMonthCard(),
              const SizedBox(height: 10),
              _buildPeriodSummary(),
              const SizedBox(height: 10),
              _buildPlatformFilter(),
              const SizedBox(height: 16),
              _buildDayContent(),
            ],
          ),
        ),
      ),
    );
  }

  bool get _motionEnabled => widget.isActive && _appIsResumed;

  /// An older period whose posts have not arrived: a small loading row while
  /// the read runs, an error with a retry when it failed. Never "no posts".
  List<Widget> _buildPeriodLoading() {
    final busy = _isLoading || _isRefreshing;
    if (!busy) {
      final reason = _errorMessage;
      return [
        PostDeeNotice(
            key: const ValueKey('calendar-period-error'),
            icon: Icons.error_outline,
            message: reason == null
                ? _text('โหลดโพสต์ช่วงนี้ไม่สำเร็จ กรุณาลองใหม่',
                    'Could not load posts for this period. Please try again.')
                : _text('โหลดโพสต์ช่วงนี้ไม่สำเร็จ\n$reason',
                    'Could not load posts for this period.\n$reason'),
            color: Theme.of(context).colorScheme.error,
            actionLabel: _text('ลองใหม่', 'Try again'),
            onAction: () =>
                _loadPosts(silent: true, readAccountSets: false)),
      ];
    }
    final label =
        _text('กำลังโหลดโพสต์ช่วงนี้...', 'Loading posts for this period...');
    return [
      Semantics(
        key: const ValueKey('calendar-period-loading'),
        label: label,
        liveRegion: true,
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: AppTheme.accent),
                ),
                const SizedBox(width: AppTheme.spaceSm),
                Expanded(
                  child: PostDeeBalancedWrap(child: Text(label,
                      style: TextStyle(
                          fontSize: AppTheme.fontCaption,
                          color: AppTheme.textSecondary))),
                ),
              ]),
              const SizedBox(height: 10),
              PostDeeSkeleton(height: 76, radius: 13, animate: _motionEnabled),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _buildDayContent() => KeyedSubtree(
        // Keep only the current day/owner mounted, including during a fade.
        // Outgoing post controls must never remain actionable or readable.
        key: ValueKey(
            'calendar-content-$_ownerGeneration-${_dayKey(_activeDay)}-$_platformFilter-$_hasLoaded-$_periodCovered-${_shownAccountSet ?? 'all'}'),
        child: _CalendarDayTransition(
          key: const ValueKey('calendar-day-transition'),
          animate: _motionEnabled,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _buildDaySection(context),
          ),
        ),
      );

  String get _updateStatus => _isRefreshing
      ? _text('กำลังอัปเดต…', 'Updating…')
      : _lastUpdated == null
          ? _text('ยังไม่ได้อัปเดตข้อมูล', 'Not updated yet')
          : _text('อัปเดตล่าสุด ${_formatTime(_lastUpdated!)}',
              'Last updated ${_formatTime(_lastUpdated!)}');

  /// A tap target for refreshing without the pull gesture. The surrounding
  /// live region announces refresh progress to screen readers only; the
  /// last-updated time is not printed on the page.
  Widget _buildRefreshButton() {
    final busy = _isLoading || _isRefreshing;
    return Semantics(
      key: const ValueKey('calendar-update-status'),
      container: true,
      liveRegion: true,
      label: _updateStatus,
      child: PostDeePressFeedback(
        enabled: _motionEnabled && !busy,
        child: IconButton(
          key: const ValueKey('calendar-refresh'),
          onPressed: busy ? null : () => _loadPosts(),
          tooltip: _text('รีเฟรช', 'Refresh'),
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          color: AppTheme.accentCyanInk,
          icon: const Icon(Icons.refresh_rounded, size: 22),
        ),
      ),
    );
  }

  /// The account set on screen, framed like Connect channels' selector. It
  /// opens "เลือกบัญชี", whose last row buys more accounts, or a plan
  /// first (calendar_account_offer.dart); there is no rename action here.
  Widget _buildAccountSetSelector() {
    final entries = _calendarAccountSets;
    final shown = _shownAccountSet;
    final selected = entries.firstWhere((set) => set.setNumber == shown,
        orElse: () => entries.first);
    return DecoratedBox(
      key: const ValueKey('calendar-account-set-card'),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.border),
      ),
      child: AccountSetSelectorTile(
        key: ValueKey('calendar-account-set-selector-${selected.setNumber}'),
        set: selected,
        lockKey: const ValueKey('calendar-account-set-selected-locked'),
        showChannelIcons: true,
        channelKeyPrefix: 'calendar-account-set-selector-channel',
        onTap: () => _openAccountSetPicker(entries, selected.setNumber),
      ),
    );
  }

  Future<void> _openAccountSetPicker(
      List<SocialAccountSet> entries, int selected) async {
    final generation = _ownerGeneration;
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    final choice = await showAccountSetPickerSheet(
      context: context,
      sets: entries,
      selectedSetNumber: selected,
      keyPrefix: 'calendar-account-set',
      footer: _accountSheetFooter,
    );
    if (choice == null || !_loadStillOwned(generation, owner)) return;
    if (choice.footer) {
      await _runAccountSheetFooter(generation, owner);
      return;
    }
    final setNumber = choice.setNumber;
    if (setNumber == null || setNumber == selected) return;
    setState(() => _chosenAccountSet = setNumber);
  }

  Widget _buildHeader() {
    final title = _text('ปฏิทินโพสต์', 'Post calendar');
    if (MediaQuery.textScalerOf(context).scale(14) >= 21) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PostDeeScreenHeader(title: title),
        if (_hasAddAction) ...[
          const SizedBox(height: AppTheme.spaceSm),
          Align(alignment: Alignment.centerRight, child: _buildAddPostButton()),
        ],
      ]);
    }
    return PostDeeScreenHeader(
      title: title,
      actions: [if (_hasAddAction) _buildAddPostButton()],
    );
  }

  Widget _buildAddPostButton() {
    return Semantics(
      key: const ValueKey('calendar-add-post'),
      label: _text('สร้างโพสต์สำหรับ ${_formatDate(_activeDay)}',
          'Create post for ${_formatDate(_activeDay)}'),
      button: true,
      enabled: !_isPastDay,
      onTap: _isPastDay ? null : _addPostForDay,
      child: PostDeePressFeedback(
        enabled: _motionEnabled && !_isPastDay,
        // Secondary: the green center button in the bottom nav is the
        // screen's one primary create action. This one creates for the
        // selected day.
        child: ExcludeSemantics(
            child: OutlinedButton(
          onPressed: _isPastDay ? null : _addPostForDay,
          style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14)),
          child: PostDeeBalancedWrap(child: Text(_text('สร้างโพสต์', 'Create post'),
              overflow: TextOverflow.ellipsis)),
        )),
      ),
    );
  }

  Widget _buildMonthCard() {
    final counts = _dayCounts;
    final start = _periodStart;
    final end = _periodEnd;
    final days = _isWeekView ? 7 : end.day;
    final blanks = _isWeekView ? 0 : start.weekday - 1;
    final narrow = MediaQuery.sizeOf(context).width <= 360;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: narrow ? 0 : 8, vertical: 10),
      decoration: BoxDecoration(
          color: AppTheme.glass,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          border: Border.all(color: AppTheme.border)),
      child: Column(children: [
        // On narrow phones the card has no side padding so the day grid keeps
        // its full width; the arrows still sit a small step off the border.
        Padding(
          padding: EdgeInsets.symmetric(
              horizontal: narrow ? AppTheme.spaceXs : 0),
          child: Row(children: [
            _MonthNavButton(
                key: const ValueKey('calendar-previous-period'),
                animate: _motionEnabled,
                icon: Icons.chevron_left,
                label: _isWeekView
                    ? _text('สัปดาห์ก่อนหน้า', 'Previous week')
                    : _text('เดือนก่อนหน้า', 'Previous month'),
                onTap: () => _changePeriod(-1)),
            Expanded(
                child: Column(children: [
              PostDeeBalancedWrap(child: Text(
                  postDeeMonthYear(
                      _activeDay.month, _activeDay.year, _languageCode),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: AppTheme.fontBody,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary))),
              if (_isWeekView)
                PostDeeBalancedWrap(child: Text(
                    '${postDeeDayMonth(start.day, start.month, _languageCode)} – '
                    '${postDeeDayMonth(end.day, end.month, _languageCode)}',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: AppTheme.fontMicro, color: AppTheme.textMuted))),
            ])),
            _MonthNavButton(
                key: const ValueKey('calendar-next-period'),
                animate: _motionEnabled,
                icon: Icons.chevron_right,
                label: _isWeekView
                    ? _text('สัปดาห์ถัดไป', 'Next week')
                    : _text('เดือนถัดไป', 'Next month'),
                onTap: () => _changePeriod(1)),
          ]),
        ),
        const SizedBox(height: 6),
        Row(children: [
          for (final label in _weekdayLabels)
            Expanded(
                child: PostDeeBalancedWrap(child: Text(label,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: AppTheme.fontMicro, color: AppTheme.textMuted)))),
        ]),
        const SizedBox(height: 5),
        _CalendarPeriodSize(
          animate: _motionEnabled,
          child: GridView.count(
            crossAxisCount: 7,
            childAspectRatio: 1,
            mainAxisSpacing: 2,
            crossAxisSpacing: 1,
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var i = 0; i < blanks; i++) const SizedBox.shrink(),
              for (var offset = 0; offset < days; offset++)
                _dayCell(DateTime(start.year, start.month, start.day + offset),
                    counts),
            ],
          ),
        ),
      ]),
    );
  }

  String _dayLabel(DateTime date, int count) {
    final today = _isSameDay(date, _now().toLocal());
    final day =
        '${_formatDate(date)}${today ? ' ${_text('วันนี้', 'Today')}' : ''}';
    return _text('$day มี $count โพสต์',
        postDeeJoinPhrases([day, _postCount(count)], _languageCode));
  }

  /// The state [CalendarScreen.layoutBuilder] draws. Covers are kept for the
  /// selected day only, as the phone keeps them for its day list.
  CalendarLayoutView _layoutView() {
    final covered = _periodCovered;
    final rows = _visibleRows;
    final dayPosts =
        _hasLoaded && covered ? _dayPostsOf(rows) : const <CalendarPostResult>[];
    _coverPreviews.retain(dayPosts.map((post) => post.id));
    final now = _now().toLocal();
    final busy = _isLoading || _isRefreshing;
    final counts = _dayCounts;
    final shown = _shownAccountSet;
    final accountSets = _showsAccountSetSelector
        ? _calendarAccountSets
        : const <SocialAccountSet>[];
    return CalendarLayoutView(
      today: DateTime(now.year, now.month, now.day),
      selectedDay: _activeDay,
      isWeekView: _isWeekView,
      periodStart: _periodStart,
      periodEnd: _periodEnd,
      platformFilter: _platformFilter,
      isLoading: _isLoading && !_hasLoaded,
      isBusy: busy,
      hasLoaded: _hasLoaded,
      periodCovered: covered,
      posts: rows.shown,
      rowOf: rows.rowOf,
      displayTimeOf: _calendarTimeFor,
      dayLabel: (day) => _dayLabel(day, counts[_dayKey(day)] ?? 0),
      periodSummary: _periodSummaryText,
      nextPostDay: dayPosts.isEmpty && covered ? _nextPostDay : null,
      selectedDayIsPast: _isPastDay,
      accountSets: accountSets,
      shownAccountSet: shown,
      updateStatus: _updateStatus,
      // An older period's failed read has its own notice (periodStatus).
      errorNotice: _errorMessage == null || (_hasLoaded && !covered)
          ? null
          : _buildErrorNotice(),
      periodStatus: _hasLoaded && !covered
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _buildPeriodLoading(),
            )
          : null,
      cover: (post, width) => _CalendarPostCover(
          post: post, previews: _coverPreviews, width: width),
      selectDay: _selectDay,
      changePeriod: _changePeriod,
      showWeek: (week) {
        if (week == _isWeekView) return;
        setState(() => _isWeekView = week);
        _extendHistoryToVisiblePeriod();
      },
      filterByPlatform: (platform) =>
          setState(() => _platformFilter = platform),
      showToday: () => _selectDay(_now().toLocal()),
      refresh: busy ? null : () => unawaited(_loadPosts()),
      chooseAccountSet: accountSets.isEmpty
          ? null
          : () => unawaited(_openAccountSetPicker(
              accountSets, shown ?? accountSets.first.setNumber)),
    );
  }

  Widget _dayCell(DateTime date, Map<String, int> counts) {
    final selected = _isSameDay(date, _activeDay);
    final count = counts[_dayKey(date)] ?? 0;
    final today = _isSameDay(date, _now().toLocal());
    final shortCount = MediaQuery.sizeOf(context).width <= 360 ||
        MediaQuery.textScalerOf(context).scale(11) > 14;
    return Semantics(
      key: ValueKey(
          'calendar-day-${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}'),
      label: _dayLabel(date, count),
      button: true,
      selected: selected,
      onTap: () => _selectDay(date),
      child: PostDeePressFeedback(
        key: ValueKey('calendar-day-feedback-${_dayKey(date)}'),
        enabled: _motionEnabled,
        child: ExcludeSemantics(
            child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          onTap: () => _selectDay(date),
          child: _CalendarSelectionDecoration(
            animate: _motionEnabled,
            decoration: BoxDecoration(
                color: selected ? AppTheme.mint : Colors.transparent,
                borderRadius: BorderRadius.circular(AppTheme.radiusMd)),
            child: Column(children: [
              Expanded(
                  child: Center(
                      child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('${date.day}',
                    maxLines: 1,
                    style: TextStyle(
                        fontSize: AppTheme.fontBody,
                        fontWeight: selected || today
                            ? FontWeight.w700
                            : FontWeight.w500,
                        decoration: today && !selected
                            ? TextDecoration.underline
                            : null,
                        color: selected
                            ? AppTheme.accentCyanInk
                            : AppTheme.textPrimary)),
              ))),
              Expanded(
                  child: Center(
                      child: count == 0
                          ? const SizedBox.shrink()
                          : CalendarDayCount(
                              count: count,
                              fullLabel: _postCount(count),
                              languageCode: _languageCode,
                              numberOnly: shortCount,
                              style: TextStyle(
                                  fontSize: AppTheme.fontMicro,
                                  color: selected
                                      ? AppTheme.accentCyanInk
                                      : AppTheme.textMuted)))),
            ]),
          ),
        )),
      ),
    );
  }

  Widget _buildPeriodSummary() {
    final summary = _periodSummaryText;
    if (summary == null) return const SizedBox.shrink();
    return PostDeeBalancedWrap(child: Text(summary,
        key: const ValueKey('calendar-period-summary'),
        style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary)));
  }

  /// "เดือนนี้ 3 โพสต์, รอส่ง 1" ("今月 3件の投稿、送信待ち 1"), or null while
  /// the period is not covered.
  String? get _periodSummaryText {
    if (!_periodCovered) return null;
    final period = _visibleRows.shown.where((post) {
      final date = _calendarTimeFor(post);
      return !date.isBefore(_periodStart) &&
          date.isBefore(
              DateTime(_periodEnd.year, _periodEnd.month, _periodEnd.day + 1));
    }).toList();
    final queued =
        period.where((post) => post.status.toUpperCase() == 'QUEUED').length;
    final review = period
        .where((post) =>
            const ['FAILED', 'PARTIAL_PUBLISHED']
                .contains(post.status.toUpperCase()) ||
            hasUnconfirmedDeliveryOutcome(post.platformResults))
        .length;
    final now = _now().toLocal();
    final current = _isWeekView
        ? !now.isBefore(_periodStart) &&
            now.isBefore(_periodEnd.add(const Duration(days: 1)))
        : now.year == _activeDay.year && now.month == _activeDay.month;
    final label = _isWeekView
        ? (current
            ? _text('สัปดาห์นี้', 'This week')
            : _text('สัปดาห์ที่เลือก', 'Selected week'))
        : (current
            ? _text('เดือนนี้', 'This month')
            : _text('เดือนที่เลือก', 'Selected month'));
    return postDeeJoinPhrases([
      '$label ${_postCount(period.length)}',
      '${_text('รอส่ง', 'Waiting to send')} $queued',
      if (review > 0) '${_text('ต้องตรวจสอบ', 'Needs review')} $review',
    ], _languageCode);
  }

  Widget _buildPlatformFilter() {
    final buttons = [
      _PlatformFilterButton(
          key: const ValueKey('calendar-filter-all'),
          label: _text('ทั้งหมด', 'All'),
          animate: _motionEnabled,
          selected: _platformFilter == 'all',
          onTap: () => setState(() => _platformFilter = 'all')),
      for (final platform in connectablePlatforms)
        _PlatformFilterButton(
            key: ValueKey('calendar-filter-${platform.apiValue}'),
            label: platform.shortLabel,
            animate: _motionEnabled,
            platform: platform,
            selected: _platformFilter == platform.apiValue,
            onTap: () => setState(() => _platformFilter = platform.apiValue)),
    ];
    return LayoutBuilder(
      key: const ValueKey('calendar-platform-filters'),
      builder: (context, constraints) {
        if (MediaQuery.textScalerOf(context).scale(11) > 14.3) {
          return Wrap(spacing: 6, runSpacing: 6, children: [
            for (final button in buttons)
              SizedBox(width: (constraints.maxWidth - 12) / 3, child: button),
          ]);
        }
        return IntrinsicHeight(
            child:
                Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < buttons.length; i++) ...[
            if (i > 0) const SizedBox(width: 5),
            Expanded(child: buttons[i]),
          ],
        ]));
      },
    );
  }

  /// The failed read, with "showing previous data" once something loaded.
  Widget _buildErrorNotice() => PostDeeNotice(
      key: const ValueKey('calendar-error'),
      icon: Icons.error_outline,
      message: _hasLoaded
          ? _lastUpdated == null
              ? _text('อัปเดตไม่สำเร็จ กำลังแสดงข้อมูลเดิม\n$_errorMessage',
                  'Could not update. Showing previous data.\n$_errorMessage')
              : _text(
                  'อัปเดตไม่สำเร็จ กำลังแสดงข้อมูลเดิมจาก ${_formatTime(_lastUpdated!)}\n$_errorMessage',
                  'Could not update. Showing data from ${_formatTime(_lastUpdated!)}.\n$_errorMessage')
          : _errorMessage!,
      color: Theme.of(context).colorScheme.error,
      actionLabel: _text('ลองใหม่', 'Try again'),
      onAction: _loadPosts);

  List<Widget> _buildDaySection(BuildContext context) {
    if (_isLoading && !_hasLoaded) {
      return [
        Semantics(
          key: const ValueKey('calendar-loading'),
          label: _text('กำลังโหลดปฏิทินโพสต์...', 'Loading post calendar...'),
          liveRegion: true,
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: PostDeeSkeleton(
                      width: 140, height: 14, animate: _motionEnabled),
                ),
                const SizedBox(height: 14),
                PostDeeSkeleton(
                    height: 76, radius: 13, animate: _motionEnabled),
                const SizedBox(height: 10),
                PostDeeSkeleton(
                    height: 76, radius: 13, animate: _motionEnabled),
              ],
            ),
          ),
        ),
      ];
    }
    if (_hasLoaded && !_periodCovered) return _buildPeriodLoading();
    final rows = _visibleRows;
    final dayPosts = _dayPostsOf(rows);
    final nextPostDay = dayPosts.isEmpty ? _nextPostDay : null;
    _coverPreviews.retain(dayPosts.map((post) => post.id));
    return [
      if (_errorMessage != null) ...[
        _buildErrorNotice(),
        const SizedBox(height: 10),
      ],
      if (_hasLoaded) ...[
        Row(children: [
          Expanded(
              child: PostDeeBalancedWrap(child: Text(_formatDate(_activeDay),
                  style: TextStyle(
                      fontSize: AppTheme.fontBody,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary)))),
          PostDeeBalancedWrap(child: Text(_postCount(dayPosts.length),
              style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textMuted))),
        ]),
        const SizedBox(height: 10),
        if (dayPosts.isEmpty)
          _EmptyDayCard(
            key: const ValueKey('calendar-empty'),
            animate: _motionEnabled,
            nextPostLabel: nextPostDay == null
                ? null
                : _text('โพสต์ถัดไป ${_formatDate(nextPostDay)}',
                    'Next post: ${_formatDate(nextPostDay)}'),
            onNextPost:
                nextPostDay == null ? null : () => _selectDay(nextPostDay),
            title: _platformFilter == 'all'
                ? _text('วันที่เลือกยังไม่มีโพสต์', 'No posts on this day')
                : _text(
                    'ไม่มีโพสต์สำหรับช่องทางนี้', 'No posts for this channel'),
            actionLabel: _isPastDay
                ? _text('กลับไปวันนี้', 'Back to today')
                : _text('สร้างโพสต์ในวันที่เลือก', 'Create post for this day'),
            onTap: _isPastDay
                ? () => _selectDay(_now().toLocal())
                : _hasAddAction
                    ? _addPostForDay
                    : null,
          )
        else
          for (final (index, post) in dayPosts.indexed) ...[
            if (index > 0) const SizedBox(height: AppTheme.spaceSm),
            _DayPostRow(
                post: post,
                coverPreviews: _coverPreviews,
                animate: _motionEnabled,
                displayAt: _calendarTimeFor(post),
                onTap: _rowTapHandler(rows, post),
                busyLabel: rows
                        .rowOf(post)
                        .posts
                        .any((member) => member.id == _pendingActionPostId)
                    ? _pendingActionLabel
                    : null),
          ],
      ],
    ];
  }
}

class _CalendarDayTransition extends StatefulWidget {
  const _CalendarDayTransition({
    super.key,
    required this.animate,
    required this.child,
  });

  final bool animate;
  final Widget child;

  @override
  State<_CalendarDayTransition> createState() => _CalendarDayTransitionState();
}

class _CalendarDayTransitionState extends State<_CalendarDayTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _started = false;

  bool get _allowed =>
      widget.animate &&
      TickerMode.valuesOf(context).enabled &&
      !MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 180));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant _CalendarDayTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncMotion();
  }

  void _syncMotion() {
    if (!_allowed) {
      _controller.stop();
      _controller.value = 1;
    } else if (!_started) {
      _controller.forward();
    }
    _started = true;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final progress = Curves.easeOutCubic.transform(_controller.value);
          return Transform.translate(
            offset: Offset(0, 8 * (1 - progress)),
            transformHitTests: false,
            child: Opacity(
              key: const ValueKey('calendar-day-content-opacity'),
              opacity: progress,
              child: child,
            ),
          );
        },
        child: widget.child,
      );
}

/// Retargets the visible decoration, and settles it immediately when the tab,
/// parent ticker or accessibility setting blocks motion.
class _CalendarSelectionDecoration extends StatefulWidget {
  const _CalendarSelectionDecoration({
    required this.animate,
    required this.decoration,
    required this.child,
    this.constraints,
    this.padding,
  });

  final bool animate;
  final BoxDecoration decoration;
  final Widget child;
  final BoxConstraints? constraints;
  final EdgeInsetsGeometry? padding;

  @override
  State<_CalendarSelectionDecoration> createState() =>
      _CalendarSelectionDecorationState();
}

class _CalendarSelectionDecorationState
    extends State<_CalendarSelectionDecoration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late DecorationTween _decoration;

  bool get _allowed =>
      widget.animate &&
      TickerMode.valuesOf(context).enabled &&
      !MediaQuery.disableAnimationsOf(context);

  Decoration? get _visibleDecoration =>
      _decoration.transform(Curves.easeOutCubic.transform(_controller.value));

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
      value: 1,
    );
    _decoration =
        DecorationTween(begin: widget.decoration, end: widget.decoration);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _finishIfBlocked();
  }

  @override
  void didUpdateWidget(covariant _CalendarSelectionDecoration oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_allowed) {
      _finishIfBlocked();
    } else if (oldWidget.decoration != widget.decoration) {
      _decoration =
          DecorationTween(begin: _visibleDecoration, end: widget.decoration);
      _controller.forward(from: 0);
    }
  }

  void _finishIfBlocked() {
    if (_allowed) return;
    _controller.stop();
    _decoration =
        DecorationTween(begin: widget.decoration, end: widget.decoration);
    _controller.value = 1;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        builder: (context, child) => Container(
          constraints: widget.constraints,
          padding: widget.padding,
          decoration: _visibleDecoration,
          child: child,
        ),
        child: widget.child,
      );
}

class _CalendarPeriodSize extends StatelessWidget {
  const _CalendarPeriodSize({required this.animate, required this.child});

  final bool animate;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = _calendarMotionDuration(context, animate, 220);
    // Bypass resizing entirely when disabled. A zero-duration AnimatedSize can
    // mutate its own render object during layout when the grid changes height.
    if (duration == Duration.zero) {
      return KeyedSubtree(
          key: const ValueKey('calendar-period-size'), child: child);
    }
    return AnimatedSize(
      key: const ValueKey('calendar-period-size'),
      duration: duration,
      curve: Curves.easeInOutCubic,
      alignment: Alignment.topCenter,
      child: child,
    );
  }
}

class _MonthNavButton extends StatelessWidget {
  const _MonthNavButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    required this.animate,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      button: true,
      onTap: onTap,
      child: PostDeePressFeedback(
        enabled: animate,
        child: ExcludeSemantics(
          child: InkWell(
            borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            onTap: onTap,
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppTheme.glass,
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                border: Border.all(color: AppTheme.border),
              ),
              child: Icon(icon, size: 19, color: AppTheme.textSecondary),
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.animate,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    return Semantics(
        label: label,
        button: true,
        selected: selected,
        onTap: onTap,
        child: PostDeePressFeedback(
            enabled: animate,
            child: ExcludeSemantics(
                child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(AppTheme.pillRadius),
              child: _CalendarSelectionDecoration(
                animate: animate,
                constraints: const BoxConstraints(minHeight: 48),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                // Same look as every other choice chip (see chipTheme):
                // mint with the selected outline when selected, a hairline
                // border otherwise.
                decoration: BoxDecoration(
                  color: selected ? AppTheme.mint : AppTheme.glass,
                  borderRadius: BorderRadius.circular(AppTheme.pillRadius),
                  border: Border.all(
                      color: selected
                          ? AppTheme.selectedOutline
                          : AppTheme.border),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  PostDeeBalancedWrap(child: Text(
                    label,
                    style: TextStyle(
                      fontSize: AppTheme.fontLabel,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected
                          ? AppTheme.accentCyanInk
                          : AppTheme.textSecondary,
                    ),
                  )),
                ]),
              ),
            ))));
  }
}

class _PlatformFilterButton extends StatelessWidget {
  const _PlatformFilterButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.animate,
    this.platform,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool animate;
  final SocialPlatform? platform;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: platform?.label ?? label,
      button: true,
      selected: selected,
      onTap: onTap,
      child: PostDeePressFeedback(
        enabled: animate,
        child: ExcludeSemantics(
            child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          child: _CalendarSelectionDecoration(
            animate: animate,
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
            decoration: BoxDecoration(
                color: selected ? AppTheme.mint : AppTheme.glass,
                border: Border.all(
                    color: selected
                        ? AppTheme.selectedOutline
                        : AppTheme.border),
                borderRadius: BorderRadius.circular(AppTheme.radiusMd)),
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // "All" is a plain label; only channel tiles carry a logo
                  // (owner decision 2026-12-01).
                  if (platform != null) ...[
                    SocialPlatformLogo(platform: platform!, size: 16),
                    const SizedBox(height: 4),
                  ],
                  // One line that shrinks to fit the tile, so a long channel
                  // name on a small phone with large text never splits
                  // mid-word.
                  FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label,
                          maxLines: 1,
                          softWrap: false,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: AppTheme.fontMicro,
                              color: selected
                                  ? AppTheme.accentCyanInk
                                  : AppTheme.textSecondary,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500))),
                ]),
          ),
        )),
      ),
    );
  }
}

class _DayPostRow extends StatelessWidget {
  const _DayPostRow({
    required this.post,
    required this.coverPreviews,
    required this.displayAt,
    required this.onTap,
    required this.busyLabel,
    required this.animate,
  });

  final CalendarPostResult post;
  final CalendarCoverPreviewCache coverPreviews;
  final DateTime displayAt;
  final VoidCallback? onTap;
  final String? busyLabel;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final platforms = post.platforms
        .toSet()
        .map(_platformFor)
        .whereType<SocialPlatform>()
        .toList();
    final languageCode = _calendarLanguageCode(context);
    final postInfo =
        postStatusInfo(post, languageCode: languageCode, compact: true);
    // A reschedule or cancel in progress is a Calendar-only state; it keeps
    // its own words on a neutral pill until the action finishes.
    final info = busyLabel == null
        ? postInfo
        : PostStatusInfo(
            label: busyLabel!,
            icon: Icons.hourglass_top,
            tone: PostStatusTone.neutral,
          );
    final status = info.label;
    final wrapStatus = MediaQuery.textScalerOf(context).scale(13.5) > 18;
    final sending = busyLabel == null &&
        post.status.toUpperCase() == 'PUBLISHING' &&
        !info.waitsForMember &&
        !hasUnconfirmedDeliveryOutcome(post.platformResults);
    final channelSummary = sending
        ? post.platforms.toSet().map((value) {
            final result = post.platformResults
                .where((result) => result.platform == value)
                .firstOrNull;
            return '${_platformFor(value)?.localizedShortLabel(languageCode) ?? value} ${postPlatformDeliveryLabel(result, languageCode: languageCode)}';
          }).join(', ')
        : platforms
            .map((platform) => platform.localizedShortLabel(languageCode))
            .join(', ');
    final color = info.foreground;
    return PostDeePublishingMotion(
      sending: sending,
      animate: animate,
      child: Semantics(
        key: ValueKey('calendar-post-${post.id}'),
        button: onTap != null,
        onTap: onTap,
        label:
            '${_formatTime(displayAt)} ${post.captionPreview} $status $channelSummary',
        child: PostDeePressFeedback(
          enabled: animate && onTap != null,
          child: ExcludeSemantics(
              child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
              decoration: BoxDecoration(
                color: AppTheme.glass,
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                border: Border.all(color: AppTheme.border),
              ),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _CalendarPostCover(post: post, previews: coverPreviews),
                const SizedBox(width: 10),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(_formatTime(displayAt),
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                              fontSize: AppTheme.fontBody,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary)),
                      const SizedBox(height: 4),
                      Text(post.captionPreview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: AppTheme.fontLabel,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textPrimary)),
                      const SizedBox(height: 6),
                      KeyedSubtree(
                        key: ValueKey('calendar-status-${post.id}'),
                        child: PostStatusPill(
                          info: info,
                          compact: true,
                          sending: sending,
                          wrapLabel: wrapStatus,
                        ),
                      ),
                      if (sending) ...[
                        const SizedBox(height: 10),
                        KeyedSubtree(
                          key: ValueKey('calendar-publishing-rail-${post.id}'),
                          child: PostDeePublishingRail(color: color),
                        ),
                        const SizedBox(height: 10),
                        KeyedSubtree(
                          key: ValueKey('calendar-channels-${post.id}'),
                          child: PostDeePlatformDeliveryRow(
                            platforms: post.platforms,
                            results: post.platformResults,
                            languageCode: languageCode,
                          ),
                        ),
                      ] else ...[
                        const SizedBox(height: 7),
                        Wrap(
                            key: ValueKey('calendar-channels-${post.id}'),
                            spacing: 8,
                            runSpacing: 5,
                            children: [
                              for (final platform in platforms)
                                Row(mainAxisSize: MainAxisSize.min, children: [
                                  SocialPlatformLogo(
                                      platform: platform, size: 15),
                                  const SizedBox(width: 4),
                                  Flexible(
                                      child: PostDeeBalancedWrap(child: Text(
                                          platform.localizedShortLabel(
                                              languageCode),
                                          style: TextStyle(
                                              fontSize: AppTheme.fontMicro,
                                              color: AppTheme.textMuted)))),
                                ]),
                              for (final value in post.platforms.toSet().where(
                                  (value) => _platformFor(value) == null))
                                PostDeeBalancedWrap(child: Text(value,
                                    style: TextStyle(
                                        fontSize: AppTheme.fontMicro,
                                        color: AppTheme.textMuted))),
                            ]),
                      ],
                    ])),
                if (busyLabel != null)
                  const SizedBox(
                      key: ValueKey('calendar-post-action-progress'),
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.5))
                else if (onTap != null)
                  Icon(Icons.chevron_right,
                      size: 18, color: AppTheme.textMuted),
              ]),
            ),
          )),
        ),
      ),
    );
  }
}

class _CalendarPostCover extends StatelessWidget {
  const _CalendarPostCover(
      {required this.post, required this.previews, this.width = 48});

  final CalendarPostResult post;
  final CalendarCoverPreviewCache previews;
  final double width;

  @override
  Widget build(BuildContext context) => ClipRRect(
        key: ValueKey('calendar-post-cover-${post.id}'),
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        child: SizedBox(
          width: width,
          height: width * 16 / 9,
          child: FutureBuilder<CalendarCoverPreview?>(
            key: ValueKey((
              previews,
              post.id,
              post.coverImageS3Key,
              post.videoS3Key,
              post.coverFrameTimeMs
            )),
            future: previews.load(post),
            builder: (context, snapshot) {
              final preview = snapshot.data;
              // A still already in memory draws before the future answers.
              final frameBytes = preview?.frameBytes ?? previews.peek(post);
              if (frameBytes != null) {
                return Image.memory(
                  frameBytes,
                  key: ValueKey('calendar-post-cover-image-${post.id}'),
                  fit: BoxFit.cover,
                  cacheWidth: 144,
                  gaplessPlayback: true,
                  excludeFromSemantics: true,
                  errorBuilder: (context, error, stackTrace) => _placeholder(),
                );
              }
              final cover = preview?.imageUrl;
              if (cover == null) return _placeholder();
              return Image.network(
                cover.toString(),
                key: ValueKey('calendar-post-cover-image-${post.id}'),
                fit: BoxFit.cover,
                cacheWidth: 144,
                excludeFromSemantics: true,
                frameBuilder: (context, child, frame, synchronouslyLoaded) =>
                    synchronouslyLoaded || frame != null
                        ? child
                        : _placeholder(),
                errorBuilder: (context, error, stackTrace) => _placeholder(),
              );
            },
          ),
        ),
      );

  Widget _placeholder() => ColoredBox(
        key: ValueKey('calendar-post-cover-placeholder-${post.id}'),
        color: AppTheme.mint,
        child: Icon(Icons.video_library_outlined,
            size: 23, color: AppTheme.textMuted),
      );
}

class _EmptyDayCard extends StatelessWidget {
  const _EmptyDayCard({
    super.key,
    required this.onTap,
    required this.title,
    required this.actionLabel,
    required this.animate,
    this.nextPostLabel,
    this.onNextPost,
  });

  final VoidCallback? onTap;
  final String title;
  final String actionLabel;
  final bool animate;
  final String? nextPostLabel;
  final VoidCallback? onNextPost;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter:
          _DashedRRectBorderPainter(color: AppTheme.border, radius: 15),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
            color: AppTheme.glass, borderRadius: BorderRadius.circular(AppTheme.radiusLg)),
        child: Column(children: [
          PostDeeBalancedWrap(child: Text(title,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: AppTheme.fontLabel,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary))),
          if (onTap != null) ...[
            const SizedBox(height: 4),
            PostDeePressFeedback(
              enabled: animate,
              child: TextButton(
                  onPressed: onTap,
                  style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      foregroundColor: AppTheme.accentCyanInk),
                  child: PostDeeBalancedWrap(child: Text(actionLabel))),
            ),
          ],
          if (nextPostLabel != null && onNextPost != null)
            PostDeePressFeedback(
              enabled: animate,
              child: TextButton(
                  key: const ValueKey('calendar-empty-next'),
                  onPressed: onNextPost,
                  style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      foregroundColor: AppTheme.textSecondary),
                  child: PostDeeBalancedWrap(child: Text(nextPostLabel!, textAlign: TextAlign.center))),
            ),
        ]),
      ),
    );
  }
}

class _DashedRRectBorderPainter extends CustomPainter {
  const _DashedRRectBorderPainter({
    required this.color,
    required this.radius,
  })  : dash = 7,
        gap = 6,
        strokeWidth = 1;

  final Color color;
  final double radius;
  final double dash;
  final double gap;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      strokeWidth / 2,
      strokeWidth / 2,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = distance + dash;
        canvas.drawPath(
          metric.extractPath(
            distance,
            next > metric.length ? metric.length : next,
          ),
          paint,
        );
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectBorderPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.radius != radius;
  }
}

SocialPlatform? _platformFor(String apiValue) {
  for (final platform in SocialPlatform.values) {
    if (platform.apiValue == apiValue) {
      return platform;
    }
  }
  return null;
}

Duration _calendarMotionDuration(
        BuildContext context, bool enabled, int milliseconds) =>
    enabled &&
            TickerMode.valuesOf(context).enabled &&
            !MediaQuery.disableAnimationsOf(context)
        ? Duration(milliseconds: milliseconds)
        : Duration.zero;

bool _isSameDay(DateTime left, DateTime right) =>
    left.year == right.year &&
    left.month == right.month &&
    left.day == right.day;

bool _canEditQueue(CalendarPostResult post) =>
    post.scheduledAt != null && post.status.toUpperCase() == 'QUEUED';

/// A finished post, or one that waits for the member: its details lead to
/// posting it by hand, which nothing else in Calendar does.
bool _canOpenPostDetail(CalendarPostResult post) {
  final status = post.status.toUpperCase();
  return status == 'PUBLISHED' ||
      status == 'PARTIAL_PUBLISHED' ||
      status == 'FAILED' ||
      postWaitsForMember(post);
}

bool _needsStatusRefresh(CalendarPostResult post) {
  final status = post.status.toUpperCase();
  return status == 'QUEUED' || status == 'PUBLISHING';
}

// Calendar times are already in the display time zone (an injected
// converter may return UTC-flagged wall-clock values), so the shared helpers
// get the same wall-clock fields as a local value and never shift them again.
DateTime _wallClock(DateTime date) =>
    DateTime(date.year, date.month, date.day, date.hour, date.minute);

String _formatTime(DateTime date) => postDeeTime(_wallClock(date));

String _calendarLanguageCode(BuildContext context) =>
    Localizations.of<PostDeeLocalizations>(context, PostDeeLocalizations)
        ?.locale
        .languageCode ??
    'th';

String _calendarText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

String _formatCalendarDate(DateTime date, {String languageCode = 'th'}) =>
    postDeeDate(_wallClock(date), languageCode: languageCode);
