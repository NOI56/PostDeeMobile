import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/auth/auth_session.dart';
import '../../core/localization/postdee_localizations.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/network/api_error_message.dart';
import '../../core/theme/app_theme.dart';
import '../billing/free_welcome_copy.dart';
import '../billing/paywall_screen.dart';
import '../link_in_bio/link_in_bio_publication_status.dart';
import '../link_in_bio/link_in_bio_screen.dart';
import '../notifications/post_result_signal.dart';
import '../notifications/push_notification.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../platforms/social_platform_logo.dart';
import '../posts/post_detail_screen.dart';
import '../posts/posts_screen.dart';
import '../shared/post_delivery_outcome.dart';
import '../shared/post_send_group_sheet.dart';
import '../shared/post_send_groups.dart';
import '../shared/post_status.dart';
import '../shared/post_status_pill.dart';
import '../shared/post_status_recheck.dart';
import '../shared/post_thumbnail_store.dart';
import '../shared/post_video_thumbnail.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_motion.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_shared_clip.dart';
import '../shared/postdee_skeleton.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_screen_header.dart';
import '../shared/postdee_publishing_motion.dart';
import '../shared/postdee_rolling_count.dart';
import '../shared/postdee_spring_motion.dart';
import '../uploader/publish_draft.dart';
import '../uploader/uploader_screen.dart';
import 'home_activity_section.dart';
import 'home_draft_thumbnail.dart';
import 'home_load_health.dart';
import 'home_service_status_banner.dart';
import 'home_stats_card.dart' show PostStatsPostsLoader, PostStatsSummaryLoader;
import '../profile/profile_avatar.dart';
import '../reminders/reminder_finish_screen.dart';
import '../reminders/reminder_home_card.dart';

typedef HomeSubscriptionLoader = Future<SubscriptionStatusResult> Function();
typedef HomeRecentPostsLoader = Future<List<PostSummaryResult>> Function();
typedef HomeLinkProfileLoader = Future<LinkInBioProfileResult?> Function();
typedef HomeVideoThumbnailControllerFactory
    = PostVideoThumbnailControllerFactory;

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.isActive = true,
    this.loadSubscription,
    this.loadRecentPosts,
    this.loadAllPosts,
    this.createVideoThumbnailController,
    this.createDraftThumbnailController,
    this.onViewAllPosts,
    this.onOpenNotifications,
    this.onOpenProfile,
    this.onOpenLinkInBio,
    this.loadDrafts,
    this.loadClipGroups,
    this.loadConnections,
    this.loadScheduledPosts,
    this.loadLinkProfile,
    this.loadServiceStatus,
    this.onCreatePost,
    this.onResumeDraft,
    this.onPostAgain,
    this.onOpenConnections,
    this.onOpenCalendar,
    this.now,
    this.userName,
    this.loadPostStatsSummary,
    this.loadPostStatsPosts,
    this.postResultSignal,
  });

  /// Whether the home tab is currently visible in the app shell.
  ///
  /// The latest-post list refreshes whenever this changes from false to true.
  final bool isActive;
  final HomeSubscriptionLoader? loadSubscription;
  final HomeRecentPostsLoader? loadRecentPosts;
  final PostsLoader? loadAllPosts;
  final HomeVideoThumbnailControllerFactory? createVideoThumbnailController;
  final HomeDraftThumbnailControllerFactory? createDraftThumbnailController;
  final VoidCallback? onViewAllPosts;
  final VoidCallback? onOpenNotifications;
  final VoidCallback? onOpenProfile;
  final VoidCallback? onOpenLinkInBio;
  /// Pass [loadClipGroups] with this; see [HomeActivitySection.loadDrafts].
  final Future<List<PublishDraft>> Function()? loadDrafts;
  final HomeClipGroupsLoader? loadClipGroups;
  final Future<List<SocialConnectionResult>> Function()? loadConnections;
  final HomeRecentPostsLoader? loadScheduledPosts;
  final HomeLinkProfileLoader? loadLinkProfile;
  final HomeServiceStatusLoader? loadServiceStatus;
  final Future<void> Function()? onCreatePost;
  final Future<void> Function(PublishDraft)? onResumeDraft;
  final PostAgainHandler? onPostAgain;
  final VoidCallback? onOpenConnections;
  final VoidCallback? onOpenCalendar;
  final DateTime Function()? now;

  /// Real signed-in display name, appended to the greeting. When null/empty the
  /// greeting shows without a name (no hardcoded demo name).
  final String? userName;
  // Post stats test seams; see [HomeActivitySection.postStats].
  final PostStatsSummaryLoader? loadPostStatsSummary;
  final PostStatsPostsLoader? loadPostStatsPosts;

  /// Post results that reached the app; null uses the app's shared signal.
  final PostResultSignal? postResultSignal;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final _apiClient = PostDeeApiClient();
  SubscriptionStatusResult? _subscription;
  List<PostSummaryResult> _recentPosts = const [];

  /// Posts of the latest read waiting for the member to post a reminder.
  List<PostSummaryResult> _reminderPosts = const [];
  bool _isLoadingSubscription = true;
  bool _isLoadingPosts = true;
  bool _hasLoadedPosts = false;
  Future<bool>? _postsLoadFuture;
  Future<bool>? _subscriptionLoadFuture;
  Future<void>? _dashboardRefreshFuture;
  final _activityKey = GlobalKey<HomeActivitySectionState>();
  final _shopKey = GlobalKey<_LinkInBioShortcutCardState>();
  final _statusKey = GlobalKey<HomeServiceStatusBannerState>();
  bool? _refreshSucceeded;
  bool _postsLoadFailed = false;
  Object? _subscriptionError;
  var _subscriptionLoadGeneration = 0;
  var _activityRefreshToken = 0;
  String? _ownerUserId;
  var _ownerGeneration = 0;
  bool _openingComposer = false;
  // The one timer that reads the latest posts again on its own: every 30 s
  // while one is sending, and shortly after a listed scheduled post's time.
  Timer? _sendingRefreshTimer;
  bool _appIsResumed = true;
  StreamSubscription<PostResultEvent>? _postResultSubscription;
  // A post result arrived (or a timer came due) while Home could not read:
  // read the latest posts once Home is on screen again.
  bool _refreshPostsWhenVisible = false;
  // When the read behind the posts on screen started.
  DateTime? _postsReadAt;
  // Which server reads could not reach PostDee; two or more show one notice.
  final _loadHealth = HomeLoadHealth();

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _appIsResumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _ownerUserId = PostDeeAuthSessionStore.instance.session.stableUserId;
    PostDeeAuthSessionStore.instance.addListener(_handleOwnerChanged);
    WidgetsBinding.instance.addObserver(this);
    _postResultSubscription =
        (widget.postResultSignal ?? PostResultSignal.instance)
            .events
            .listen(_handlePostResult);
    _loadSubscription();
    if (widget.isActive) {
      _loadRecentPosts();
    } else {
      _isLoadingPosts = false;
    }
  }

  @override
  void dispose() {
    _sendingRefreshTimer?.cancel();
    unawaited(_postResultSubscription?.cancel());
    PostDeeAuthSessionStore.instance.removeListener(_handleOwnerChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Also subscribes to the route's "on top" state, so Home hears when a
    // page that covered it closes.
    final onTop = ModalRoute.isCurrentOf(context) ?? true;
    if (onTop && _refreshPostsWhenVisible) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _runPendingPostsRefresh());
    }
  }

  /// A post result reached the app. Read the latest posts quietly now, or
  /// once Home is on screen again.
  void _handlePostResult(PostResultEvent event) {
    final owner = _ownerUserId;
    if (!mounted ||
        owner == null ||
        (event.ownerUserId != null && event.ownerUserId != owner)) {
      return;
    }
    _refreshPostsWhenVisible = true;
    _runPendingPostsRefresh();
  }

  void _runPendingPostsRefresh() {
    if (!_refreshPostsWhenVisible ||
        !mounted ||
        !widget.isActive ||
        !_appIsResumed ||
        _ownerUserId == null ||
        _postsLoadFuture != null ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    unawaited(_loadRecentPosts(preserveContent: true));
  }

  void _handleOwnerChanged() {
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    if (!mounted || owner == _ownerUserId) return;
    _ownerUserId = owner;
    _ownerGeneration++;
    _refreshPostsWhenVisible = false;
    _postsReadAt = null;
    _sendingRefreshTimer?.cancel();
    _sendingRefreshTimer = null;
    _subscriptionLoadGeneration++;
    _postsLoadFuture = null;
    _subscriptionLoadFuture = null;
    _dashboardRefreshFuture = null;
    setState(() {
      _loadHealth.clear();
      _subscription = null;
      _recentPosts = const [];
      _reminderPosts = const [];
      _hasLoadedPosts = false;
      _postsLoadFailed = false;
      _subscriptionError = null;
      _isLoadingPosts = widget.isActive;
      _isLoadingSubscription = true;
      _openingComposer = false;
      _refreshSucceeded = null;
    });
    _loadSubscription();
    if (widget.isActive) _loadRecentPosts();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appIsResumed = state == AppLifecycleState.resumed;
    _syncSendingRefresh();
    if (state != AppLifecycleState.resumed || !widget.isActive) return;
    // A sending post, a scheduled post whose time passed while the app was
    // away, or a result that arrived meanwhile: read the posts again now, or
    // once the page over Home closes.
    if (postStatusMayHaveChanged(_recentPosts,
        now: _now(), lastReadAt: _postsReadAt)) {
      _refreshPostsWhenVisible = true;
    }
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _loadSubscription();
    if (_refreshPostsWhenVisible) _loadRecentPosts(preserveContent: true);
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncSendingRefresh();

    if (!oldWidget.isActive && widget.isActive) {
      _loadRecentPosts();
      _loadSubscription();
    }
  }

  Future<bool> _loadRecentPosts({bool preserveContent = false}) {
    final pending = _postsLoadFuture;
    if (pending != null) return pending;
    final operation = _performRecentPostsLoad(preserveContent: preserveContent);
    _postsLoadFuture = operation;
    unawaited(operation.then((_) {
      if (identical(_postsLoadFuture, operation)) {
        _postsLoadFuture = null;
        _syncSendingRefresh();
        // A result that arrived during this read may not be in its answer.
        _runPendingPostsRefresh();
      }
    }));
    return operation;
  }

  /// One timer at a time, only while Home is shown and the app is in front:
  /// every 30 s while a post is sending, and shortly after a listed scheduled
  /// post's time, so its result shows even when no push arrives.
  void _syncSendingRefresh() {
    _sendingRefreshTimer?.cancel();
    _sendingRefreshTimer = null;
    if (!mounted ||
        !widget.isActive ||
        !_appIsResumed ||
        _ownerUserId == null) {
      return;
    }
    final wait = postStatusRecheckDelay(_recentPosts,
        now: _now(), lastReadAt: _postsReadAt);
    if (wait == null) return;
    _sendingRefreshTimer = Timer(wait, () {
      _sendingRefreshTimer = null;
      if (!mounted || !widget.isActive || !_appIsResumed) return;
      if (ModalRoute.of(context)?.isCurrent ?? true) {
        unawaited(_loadRecentPosts(preserveContent: true));
      } else {
        _refreshPostsWhenVisible = true;
        _syncSendingRefresh();
      }
    });
  }

  Future<bool> _performRecentPostsLoad({required bool preserveContent}) async {
    final ownerGeneration = _ownerGeneration;
    final startedAt = _now();
    // This read covers any result that arrived before it started.
    _refreshPostsWhenVisible = false;
    setState(() {
      _isLoadingPosts =
          !_hasLoadedPosts && (!preserveContent || _recentPosts.isEmpty);
      _postsLoadFailed = false;
      _refreshSucceeded = null;
    });

    try {
      final loader = widget.loadRecentPosts ??
          () => _apiClient.listRecentPosts(
              limit: homeLatestPostsReadLimit, waitingReminders: true);
      final posts = await loader();
      final waiting = posts is RecentPostList ? posts.waitingReminderPosts : null;

      if (mounted && ownerGeneration == _ownerGeneration) {
        setState(() {
          // Only the posts of the rows shown, so the refresh timers follow
          // what the seller sees.
          _recentPosts = [
            for (final row
                in groupPostsBySend(posts).take(homeLatestPostRows))
              ...row.posts,
          ];
          _reminderPosts = postsWaitingForMember(waiting ?? posts);
          _postsReadAt = startedAt;
          _hasLoadedPosts = true;
          _postsLoadFailed = false;
        });
        _recordLoad(HomeLoadSource.latestPosts, null);
        return true;
      }
    } catch (error) {
      if (mounted && ownerGeneration == _ownerGeneration) {
        setState(() {
          _postsLoadFailed = true;
        });
        _recordLoad(HomeLoadSource.latestPosts, error);
      }
    } finally {
      if (mounted && ownerGeneration == _ownerGeneration) {
        setState(() => _isLoadingPosts = false);
      }
    }

    return false;
  }

  Future<bool> _loadSubscription({
    bool preserveContent = false,
    bool force = false,
  }) {
    final pending = _subscriptionLoadFuture;
    if (!force && pending != null) return pending;
    final operation =
        _performSubscriptionLoad(preserveContent: preserveContent);
    _subscriptionLoadFuture = operation;
    unawaited(operation.then((_) {
      if (identical(_subscriptionLoadFuture, operation)) {
        _subscriptionLoadFuture = null;
      }
    }));
    return operation;
  }

  Future<bool> _performSubscriptionLoad({required bool preserveContent}) async {
    final loadGeneration = ++_subscriptionLoadGeneration;
    setState(() {
      _isLoadingSubscription = _subscription == null;
      _subscriptionError = null;
      _refreshSucceeded = null;
    });

    try {
      final loader =
          widget.loadSubscription ?? _apiClient.loadCurrentSubscription;
      final subscription = await loader();

      if (!mounted || loadGeneration != _subscriptionLoadGeneration) {
        return false;
      }

      setState(() {
        _subscription = subscription;
      });
      _recordLoad(HomeLoadSource.plan, null);
      return true;
    } catch (error) {
      if (!mounted || loadGeneration != _subscriptionLoadGeneration) {
        return false;
      }

      setState(() {
        _subscriptionError = error;
      });
      _recordLoad(HomeLoadSource.plan, error);
    } finally {
      if (mounted && loadGeneration == _subscriptionLoadGeneration) {
        setState(() {
          _isLoadingSubscription = false;
        });
      }
    }
    return false;
  }

  /// Notes how a server read ended. Cards report from their own loads, which
  /// can end while Home builds (a card's first read), so the rebuild then
  /// waits for the frame.
  void _recordLoad(HomeLoadSource source, Object? error) {
    if (!mounted || !_loadHealth.record(source, error)) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  Future<void> _refreshDashboard() {
    if (!mounted || !widget.isActive || _ownerUserId == null) {
      return Future<void>.value();
    }
    final pending = _dashboardRefreshFuture;
    if (pending != null) return pending;
    final operation = _performDashboardRefresh();
    _dashboardRefreshFuture = operation;
    unawaited(operation.then((_) {
      if (identical(_dashboardRefreshFuture, operation)) {
        _dashboardRefreshFuture = null;
      }
    }));
    return operation;
  }

  Future<void> _performDashboardRefresh() async {
    final ownerGeneration = _ownerGeneration;
    setState(() => _refreshSucceeded = null);
    bool succeeded;
    try {
      // Service notices are best-effort, so they never count as a failed refresh.
      final statusRefresh =
          _statusKey.currentState?.refresh() ?? Future<void>.value();
      final results = await Future.wait<bool>([
        _loadSubscription(preserveContent: true),
        _loadRecentPosts(preserveContent: true),
        _activityKey.currentState?.refresh(preserveContent: true) ??
            Future<bool>.value(false),
        _shopKey.currentState?.refresh(preserveContent: true) ??
            Future<bool>.value(false),
      ]);
      await statusRefresh;
      succeeded = results.every((result) => result);
    } catch (_) {
      succeeded = false;
    }
    if (mounted && ownerGeneration == _ownerGeneration) {
      setState(() => _refreshSucceeded = succeeded);
    }
  }

  Future<void> _openPaywall() async {
    final loader =
        widget.loadSubscription ?? _apiClient.loadCurrentSubscription;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => PaywallScreen(
            loadSubscription: loader,
            onAddonPurchased: () {
              if (mounted) _loadSubscription(force: true);
            }),
      ),
    );

    if (mounted) {
      await _loadSubscription(force: true);
    }
  }

  /// Where the member finishes a reminder post; Home reads its posts again
  /// on the way back.
  Future<void> _openReminderPost(PostSummaryResult post) async {
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
        builder: (_) => ReminderFinishScreen(
            postId: post.id, scheduledAt: post.scheduledAt)));
    if (mounted) await _loadRecentPosts(preserveContent: true);
  }

  /// [fromLatestPosts] is false for the "next scheduled post" card, which
  /// has no thumbnail for the clip to grow from.
  Future<void> _openPostDetail(PostSummaryResult post,
      {bool fromLatestPosts = true}) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (context) =>
            PostDetailScreen(
                post: post,
                onPostAgain: widget.onPostAgain,
                createVideoThumbnailController:
                    widget.createVideoThumbnailController,
                sharedClipTag:
                    fromLatestPosts ? homeLatestPostClipTag(post.id) : null),
      ),
    );

    if (!fromLatestPosts && changed != true && mounted) {
      // A caption edit returns nothing; read the next post again.
      setState(() => _activityRefreshToken++);
    }
    // A publish-now or cancel changed the post list, so reload it.
    if (changed == true && mounted) {
      setState(() => _activityRefreshToken++);
      await Future.wait([_loadRecentPosts(), _loadSubscription()]);
    } else if (mounted &&
        widget.isActive &&
        post.status.toUpperCase() == 'PUBLISHING') {
      await _loadRecentPosts(preserveContent: true);
    }
  }

  /// A row of posts sent together asks which channel to open first.
  Future<void> _openLatestRow(PostSendGroup<PostSummaryResult> row) async {
    final post = await pickPostFromSendGroup(context, row);
    if (post == null || !mounted) return;
    await _openPostDetail(post);
  }

  Future<void> _openAllPosts() async {
    if (widget.onViewAllPosts != null) {
      widget.onViewAllPosts!();
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PostsScreen(
          loadPosts: widget.loadAllPosts, onPostAgain: widget.onPostAgain),
    ));
    if (mounted) {
      setState(() => _activityRefreshToken++);
      await Future.wait([_loadRecentPosts(), _loadSubscription()]);
    }
  }

  Future<void> _createPost() async {
    if (_openingComposer) return;
    final ownerGeneration = _ownerGeneration;
    setState(() => _openingComposer = true);
    try {
      if (widget.onCreatePost != null) {
        await widget.onCreatePost!();
      } else {
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => const UploaderScreen(),
        ));
      }
      if (mounted && ownerGeneration == _ownerGeneration) {
        setState(() => _activityRefreshToken++);
        await Future.wait([_loadRecentPosts(), _loadSubscription()]);
      }
    } finally {
      if (mounted && ownerGeneration == _ownerGeneration) {
        setState(() => _openingComposer = false);
      }
    }
  }

  Future<void> _resumeDraft(PublishDraft draft) async {
    if (widget.onResumeDraft != null) {
      await widget.onResumeDraft!(draft);
    } else {
      if (PostDeeAuthSessionStore.instance.session.stableUserId !=
          draft.ownerUserId) {
        return;
      }
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => UploaderScreen(initialDraftId: draft.id),
      ));
    }
    if (mounted) {
      setState(() => _activityRefreshToken++);
      await Future.wait([_loadRecentPosts(), _loadSubscription()]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = PostDeeLocalizations.of(context);
    final isThai = l10n.locale.languageCode == 'th';
    String localizeText(String thai, String english) => postDeeTextForLocale(l10n.locale.languageCode, thai, english);
    final subscriptionErrorMessage = _subscriptionError == null
        ? null
        : apiErrorMessage(
            _subscriptionError!,
            languageCode: l10n.locale.languageCode,
            fallbackMessage: localizeText('ตรวจสอบแพ็กเกจไม่สำเร็จ กรุณาลองใหม่อีกครั้ง', 'Could not check your plan. Please try again.'),
          );
    final postsErrorMessage = !_postsLoadFailed
        ? null
        : localizeText('โหลดโพสต์ล่าสุดไม่สำเร็จ', 'Could not load latest posts');
    // Offline or PostDee down: one notice with one "Try again" stands in for
    // every card's error (launch audit 2026-12-08, B15).
    final failedTogether = _loadHealth.failedTogether;
    final showPlan = !failedTogether ||
        _subscription != null ||
        _isLoadingSubscription;
    final showLatestPosts = !failedTogether ||
        _recentPosts.isNotEmpty ||
        _isLoadingPosts ||
        !_postsLoadFailed;
    final name = widget.userName?.trim();
    // Without a name the avatar shows a person icon, not a made-up letter.
    final avatarInitial = (name != null && name.isNotEmpty)
        ? name.characters.first.toUpperCase()
        : null;

    // No page fill of its own: the shell paints AppTheme.screenBackground
    // behind every tab, so Home sits on the same page as the other tabs.
    return KeyedSubtree(
        key: const ValueKey('home-page'),
        child: RefreshIndicator(
            key: const ValueKey('home-pull-refresh'),
            color: AppTheme.accent,
            onRefresh: _refreshDashboard,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                  16, 8, 16, AppTheme.navClearance(context)),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _HomeHeader(
                      isActive: widget.isActive,
                      title: isThai ? 'หน้าหลัก' : l10n.homeTab,
                      avatarInitial: avatarInitial,
                      notificationsLabel: l10n.notificationsAction,
                      accountLabel: l10n.userAccountAction,
                      onNotificationsPressed: widget.onOpenNotifications,
                      onAccountPressed: widget.onOpenProfile,
                    ),
                    HomeServiceStatusBanner(
                      key: _statusKey,
                      isActive: widget.isActive,
                      loadStatus: widget.loadServiceStatus,
                      now: widget.now,
                    ),
                    if (failedTogether) ...[
                      const SizedBox(height: 14),
                      PostDeeNotice(
                        key: const ValueKey('home-offline-notice'),
                        icon: Icons.cloud_off_rounded,
                        message: localizeText(
                            'เชื่อมต่อ PostDee ไม่ได้ กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่',
                            'Cannot connect to PostDee. Check your internet connection and try again.'),
                        actionLabel: localizeText('ลองใหม่', 'Try again'),
                        onAction: () => unawaited(_refreshDashboard()),
                      ),
                    ],
                    if (showPlan) ...[
                      const SizedBox(height: 14),
                      _PlanSummaryCard(
                        subscription: _subscription,
                        isLoading: _isLoadingSubscription,
                        errorMessage:
                            failedTogether ? null : subscriptionErrorMessage,
                        onTap: _openPaywall,
                        onRetry: _loadSubscription,
                        animateSkeleton:
                            widget.isActive && _ownerUserId != null,
                      ),
                    ],
                    // Only a failed refresh says something (owner decision
                    // 2026-12-01: no "up to date" line when nothing is wrong).
                    if (_refreshSucceeded == false && !failedTogether) ...[
                      const SizedBox(height: 8),
                      PostDeeBalancedWrap(child: Text(
                        localizeText('อัปเดตข้อมูลยังไม่ครบ ลองใหม่ในส่วนที่มีปัญหา', 'Some updates failed. Retry the affected section'),
                        key: const ValueKey('home-refresh-status'),
                        style: TextStyle(
                          fontSize: AppTheme.fontMicro,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      )),
                    ],
                    const SizedBox(height: 14),
                    if (_reminderPosts.isNotEmpty) ...[
                      ReminderHomeCard(
                          posts: _reminderPosts, onOpen: _openReminderPost),
                      const SizedBox(height: 14),
                    ],
                    HomeActivitySection(
                      key: _activityKey,
                      isActive: widget.isActive,
                      hasPosts: _isLoadingPosts || _postsLoadFailed
                          ? null
                          : _recentPosts.isNotEmpty,
                      loadDrafts: widget.loadDrafts,
                      loadClipGroups: widget.loadClipGroups,
                      loadConnections: widget.loadConnections,
                      loadScheduledPosts: widget.loadScheduledPosts,
                      onCreatePost: _createPost,
                      onResumeDraft: _resumeDraft,
                      onOpenConnections: widget.onOpenConnections,
                      onOpenCalendar: widget.onOpenCalendar,
                      onOpenPost: (post) => unawaited(
                          _openPostDetail(post, fromLatestPosts: false)),
                      now: widget.now,
                      createDraftThumbnailController:
                          widget.createDraftThumbnailController,
                      refreshToken: _activityRefreshToken,
                      postStats: _subscription?.postStats ?? PostStatsAccess.off,
                      loadPostStatsSummary: widget.loadPostStatsSummary,
                      loadPostStatsPosts: widget.loadPostStatsPosts,
                      onOpenPaywall: () => unawaited(_openPaywall()),
                      quietErrors: failedTogether,
                      onLoadResult: _recordLoad,
                    ),
                    if (showLatestPosts) ...[
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: PostDeeBalancedWrap(child: Text(
                              isThai ? 'โพสต์ล่าสุด' : l10n.homeLatestPostStatus,
                              style: TextStyle(
                                fontSize: AppTheme.fontHeading,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary,
                              ),
                            )),
                          ),
                          if (_recentPosts.isNotEmpty)
                            PostDeePressFeedback(
                                child: TextButton(
                              onPressed: _openAllPosts,
                              child: PostDeeBalancedWrap(child: Text(
                                isThai ? 'ดูทั้งหมด' : l10n.homeViewAll,
                                style: TextStyle(
                                  fontSize: AppTheme.fontCaption,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.accentCyanInk,
                                ),
                              )),
                            )),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _LatestPostList(
                        rows: groupPostsBySend(_recentPosts),
                        isLoading: _isLoadingPosts,
                        errorMessage: failedTogether ? null : postsErrorMessage,
                        onRetry: _loadRecentPosts,
                        onOpenRow: _openLatestRow,
                        isActive: widget.isActive,
                        createVideoThumbnailController:
                            widget.createVideoThumbnailController,
                        onCreatePost: _openingComposer ? null : _createPost,
                        now: widget.now,
                      ),
                    ],
                    const SizedBox(height: 16),
                    _LinkInBioShortcutCard(
                      key: _shopKey,
                      isActive: widget.isActive,
                      loadProfile: widget.loadLinkProfile,
                      onOpen: widget.onOpenLinkInBio,
                      quietErrors: failedTogether,
                      onLoadResult: _recordLoad,
                    ),
                  ]),
            )));
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.isActive,
    required this.title,
    required this.avatarInitial,
    required this.notificationsLabel,
    required this.accountLabel,
    required this.onNotificationsPressed,
    required this.onAccountPressed,
  });

  final bool isActive;
  final String title;

  /// The first letter of the member's name; null shows a person icon.
  final String? avatarInitial;
  final String notificationsLabel;
  final String accountLabel;
  final VoidCallback? onNotificationsPressed;
  final VoidCallback? onAccountPressed;

  @override
  Widget build(BuildContext context) {
    return PostDeeScreenHeader(
      title: title,
      actions: [
        // The red dot only shows while there are unread notifications.
        ListenableBuilder(
          listenable: PostDeeNotificationCenter.instance,
          builder: (context, _) => _RoundHeaderButton(
            label: notificationsLabel,
            icon: Icons.notifications_none_rounded,
            onPressed: onNotificationsPressed,
            hasBadge: PostDeeNotificationCenter.instance.hasUnread,
            isActive: isActive,
          ),
        ),
        Semantics(
          label: accountLabel,
          button: true,
          child: PostDeePressFeedback(
            enabled: onAccountPressed != null,
            child: GestureDetector(
              onTap: onAccountPressed,
              behavior: HitTestBehavior.opaque,
              // A 48 dp touch target around the 36 dp avatar.
              child: SizedBox(
                width: 48,
                height: 48,
                child: Center(
                  child: ProfileAvatar(
                    size: 36,
                    fallback: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppTheme.mint,
                        shape: BoxShape.circle,
                      ),
                      child: SizedBox(
                        width: 36,
                        height: 36,
                        child: Center(
                          child: avatarInitial == null
                              ? Icon(Icons.person_rounded,
                                  key: const ValueKey('home-avatar-person'),
                                  size: 22,
                                  color: AppTheme.accentCyanInk)
                              : PostDeeBalancedWrap(child: Text(
                                  avatarInitial!,
                                  style: TextStyle(
                                    fontSize: AppTheme.fontBody,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.accentCyanInk,
                                  ),
                                )),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The round header button; for the bell, [hasBadge] shows the unread dot.
///
/// When the dot appears while Home is the active tab and the app is in the
/// foreground, the bell swings once from near its top and settles on a
/// spring while the dot pops in, all on one controller. A dot that is
/// already there when Home is built, or that arrives while another tab
/// shows, is simply there. Paint only: the 48 px target, the label and the
/// press feedback do not move.
class _RoundHeaderButton extends StatefulWidget {
  const _RoundHeaderButton({
    required this.label,
    required this.icon,
    this.onPressed,
    this.hasBadge = false,
    this.isActive = true,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool hasBadge;

  /// Whether Home is the visible tab.
  final bool isActive;

  @override
  State<_RoundHeaderButton> createState() => _RoundHeaderButtonState();
}

class _RoundHeaderButtonState extends State<_RoundHeaderButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ring;

  bool get _motionAllowed => postDeeMotionAllowed(context);

  static bool get _appInForeground {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  @override
  void initState() {
    super.initState();
    _ring = AnimationController(vsync: this, duration: _BellRing.total);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Also registers the dependencies, so a later change lands here.
    if (!_motionAllowed) _toRest();
  }

  @override
  void didUpdateWidget(covariant _RoundHeaderButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    final arrived = !oldWidget.hasBadge && widget.hasBadge;
    if (!widget.hasBadge || !widget.isActive || !_motionAllowed) {
      _toRest();
    } else if (arrived && _appInForeground) {
      _ring.forward(from: 0);
    }
  }

  /// The resting bell with nothing running; the next build shows it.
  void _toRest() {
    if (_ring.isAnimating) _ring.stop();
  }

  @override
  void dispose() {
    _ring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = widget.onPressed;
    return PostDeePressFeedback(
      enabled: onPressed != null,
      child: Semantics(
        label: widget.label,
        button: true,
        enabled: onPressed != null,
        onTap: onPressed,
        child: ExcludeSemantics(
          child: InkWell(
            borderRadius: BorderRadius.circular(AppTheme.pillRadius),
            onTap: onPressed,
            child: AnimatedBuilder(
              animation: _ring,
              builder: (context, _) {
                final frame = _ring.isAnimating
                    ? _BellRing.frameAt(_ring.value * _BellRing.totalMs)
                    : _BellFrame.rest;
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: Transform.rotate(
                        key: const ValueKey('home-notifications-bell-swing'),
                        angle: frame.angle,
                        alignment: _BellRing.pivot,
                        transformHitTests: false,
                        child: Icon(widget.icon,
                            color: AppTheme.textPrimary, size: 24),
                      ),
                    ),
                    if (widget.hasBadge)
                      Positioned(
                        top: 11,
                        right: 12,
                        child: Transform.scale(
                          key: const ValueKey('home-notifications-badge'),
                          scale: frame.dotScale,
                          transformHitTests: false,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppTheme.danger,
                              shape: BoxShape.circle,
                              // Cut-out ring in the page colour behind the
                              // header.
                              border: Border.all(
                                  color: AppTheme.pitchBlack, width: 2),
                            ),
                            child: const SizedBox(width: 8, height: 8),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// What the bell shows at one moment of its swing.
class _BellFrame {
  const _BellFrame({required this.angle, required this.dotScale});

  /// Rotation of the bell, in radians.
  final double angle;
  final double dotScale;

  static const rest = _BellFrame(angle: 0, dotScale: 1);
}

/// The bell's one swing as a pure function of the time since it started,
/// so one controller drives both the bell and the dot.
abstract final class _BellRing {
  static const totalMs = 700.0;
  static Duration get total => Duration(microseconds: (totalMs * 1000).round());

  /// Near the top of the bell glyph in its 44 px box.
  static const pivot = Alignment(0, -.45);

  static const peakDegrees = 11.0;
  static const dotFrom = .7;
  static const dotVelocity = 6.0;

  /// Initial velocity that makes the first swing peak at [peakDegrees].
  static final double _swingVelocity = () {
    final unit = SpringSimulation(PostDeeSprings.pop, 0, 0, 1);
    var peak = 0.0;
    for (var ms = 0; ms <= 300; ms++) {
      peak = math.max(peak, unit.x(ms / 1000));
    }
    return peakDegrees * math.pi / 180 / peak;
  }();

  static double _spring(
      double from, double to, double velocity, double seconds) {
    final simulation = SpringSimulation(PostDeeSprings.pop, from, to, velocity);
    return simulation.isDone(seconds) ? to : simulation.x(seconds);
  }

  static _BellFrame frameAt(double ms) {
    if (ms < 0 || ms >= totalMs) return _BellFrame.rest;
    final seconds = ms / 1000;
    return _BellFrame(
      angle: _spring(0, 0, _swingVelocity, seconds),
      dotScale: _spring(dotFrom, 1, dotVelocity, seconds),
    );
  }
}

class _LinkInBioShortcutCard extends StatefulWidget {
  const _LinkInBioShortcutCard({
    super.key,
    this.onOpen,
    required this.isActive,
    this.loadProfile,
    this.quietErrors = false,
    this.onLoadResult,
  });

  final VoidCallback? onOpen;
  final bool isActive;
  final HomeLinkProfileLoader? loadProfile;

  /// Home's one "could not connect" notice stands in for this tile's
  /// failure line and retry button; the tile still opens Store link.
  final bool quietErrors;
  final HomeLoadResultCallback? onLoadResult;

  @override
  State<_LinkInBioShortcutCard> createState() => _LinkInBioShortcutCardState();
}

class _LinkInBioShortcutCardState extends State<_LinkInBioShortcutCard>
    with WidgetsBindingObserver {
  LinkInBioProfileResult? _profile;
  bool _loading = true;
  bool _failed = false;
  bool _hasLoaded = false;
  Future<bool>? _loadFuture;
  int _generation = 0;
  String? _owner;

  @override
  void initState() {
    super.initState();
    _owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    PostDeeAuthSessionStore.instance.addListener(_onSessionChanged);
    WidgetsBinding.instance.addObserver(this);
    if (widget.isActive) _load();
  }

  @override
  void dispose() {
    _generation++;
    _loadFuture = null;
    PostDeeAuthSessionStore.instance.removeListener(_onSessionChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onSessionChanged() {
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    if (_owner == owner) return;
    _owner = owner;
    _generation++;
    _loadFuture = null;
    setState(() {
      _profile = null;
      _loading = true;
      _failed = false;
      _hasLoaded = false;
    });
    if (widget.isActive) _load();
  }

  @override
  void didUpdateWidget(covariant _LinkInBioShortcutCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive) _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        widget.isActive &&
        (ModalRoute.of(context)?.isCurrent ?? true)) {
      _load();
    }
  }

  Future<bool> _load() => refresh(preserveContent: false);

  Future<bool> refresh({bool preserveContent = true}) {
    final pending = _loadFuture;
    if (pending != null) return pending;
    final operation = _performLoad(preserveContent: preserveContent);
    _loadFuture = operation;
    unawaited(operation.then((_) {
      if (identical(_loadFuture, operation)) _loadFuture = null;
    }));
    return operation;
  }

  Future<bool> _performLoad({required bool preserveContent}) async {
    final generation = ++_generation;
    final owner = _owner;
    setState(() {
      _loading = !_hasLoaded;
      _failed = false;
    });
    try {
      if (owner == null) {
        throw const AuthSessionChangedException();
      }
      final profile = await (widget.loadProfile ??
          PostDeeApiClient().loadLinkInBioProfile)();
      if (!mounted || generation != _generation || owner != _owner) {
        return false;
      }
      setState(() {
        _profile = profile;
        _loading = false;
        _hasLoaded = true;
      });
      widget.onLoadResult?.call(HomeLoadSource.storeLink, null);
      return true;
    } catch (error) {
      if (!mounted || generation != _generation || owner != _owner) {
        return false;
      }
      setState(() {
        _failed = true;
        _loading = false;
      });
      widget.onLoadResult?.call(HomeLoadSource.storeLink, error);
      return false;
    }
  }

  Future<void> _open(BuildContext context) async {
    if (widget.onOpen != null) {
      widget.onOpen!();
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => const LinkInBioScreen(),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    String localizeText(String thai, String english) => postDeeTextForLocale(Localizations.localeOf(context).languageCode, thai, english);
    // Same green family as the rest of Home, not a one-off cyan.
    final accent = AppTheme.accentCyanInk;
    final published =
        _profile?.isPublished == true && _profile?.publicUrl != null;
    final publication = linkInBioPublicationStatus(_profile,
        confirmed: _hasLoaded && !_loading && !_failed && _owner != null);
    final quietFailure = widget.quietErrors && _failed;
    final subtitle = _loading
        ? (localizeText('กำลังตรวจสอบลิงก์ร้าน', 'Checking store link'))
        : _failed
            ? (localizeText('ตรวจสอบลิงก์ร้านไม่ได้', 'Could not check store link'))
            : published
                ? (localizeText('เผยแพร่แล้ว', 'Published'))
                : _profile == null
                    ? (localizeText('สร้างลิงก์ร้าน', 'Create your store link'))
                    : _profile!.isPublished
                        ? (localizeText('ยังตรวจสถานะไม่ได้', 'Status unknown'))
                        : (localizeText('ยังไม่เผยแพร่', 'Not published'));
    return PostDeePressFeedback(
      child: Semantics(
        button: true,
        explicitChildNodes: true,
        label: localizeText('ลิงก์ร้าน', 'Store link'),
        hint: localizeText('เปิดลิงก์ร้าน', 'Open your store link'),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Material(
            key: const ValueKey('home-link-in-bio-shortcut'),
            color: AppTheme.glass,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              side: BorderSide(color: AppTheme.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _open(context),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    // Owner decision 2026-12-01: no decorative link chip and
                    // no "จัดการ"/"เปิด" pill; the chevron already says the
                    // tile opens.
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ExcludeSemantics(
                              child: Text(
                            localizeText('ลิงก์ร้าน', 'Store link'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AppTheme.fontBody,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          )),
                          if (!quietFailure) ...[
                            const SizedBox(height: 2),
                            Row(children: [
                              LinkInBioPublicationDot(published: publication),
                              const SizedBox(width: 6),
                              Flexible(
                                child: _loading && !_hasLoaded
                                    ? Semantics(
                                        label: subtitle,
                                        child: PostDeeSkeleton(
                                          key: const ValueKey(
                                              'home-shop-skeleton'),
                                          width: 130,
                                          height: 11,
                                          animate:
                                              widget.isActive && _owner != null,
                                        ),
                                      )
                                    : Text(
                                        subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: AppTheme.fontMicro,
                                          color: AppTheme.textMuted,
                                        ),
                                      ),
                              ),
                            ]),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: AppTheme.spaceSm),
                    if (_failed && !quietFailure) ...[
                      IconButton(
                        key: const ValueKey('home-shop-retry'),
                        tooltip:
                            localizeText('ตรวจลิงก์ร้านอีกครั้ง', 'Check store link again'),
                        onPressed: _load,
                        icon: Icon(Icons.refresh_rounded,
                            color: accent, size: 20),
                      ),
                      const SizedBox(width: AppTheme.spaceXs),
                    ],
                    Icon(
                      Icons.chevron_right_rounded,
                      color: AppTheme.textMuted,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlanSummaryCard extends StatelessWidget {
  const _PlanSummaryCard({
    required this.subscription,
    required this.isLoading,
    required this.errorMessage,
    required this.onTap,
    required this.onRetry,
    this.animateSkeleton = false,
  });

  final SubscriptionStatusResult? subscription;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback onTap;
  final VoidCallback onRetry;
  final bool animateSkeleton;

  String _planTitle(PostDeeLocalizations l10n) {
    String localizeText(String thai, String english) => postDeeTextForLocale(l10n.locale.languageCode, thai, english);
    final current = subscription;

    if (isLoading) {
      return localizeText('กำลังโหลดแพ็กเกจ', 'Loading plan');
    }

    if (current == null && errorMessage != null) {
      return localizeText('ตรวจสอบแพ็กเกจไม่ได้', 'Could not check plan');
    }

    // Basic is the plan's name everywhere else (packages, composer, Account),
    // so Home uses it too instead of a separate "free package" label.
    if (current == null) {
      return localizeText('แพ็กเกจ Basic', 'Basic plan');
    }

    return switch (current.plan.toUpperCase()) {
      'BUSINESS' => localizeText('แพ็กเกจ Business', 'Business plan'),
      'PRO' => localizeText('แพ็กเกจ Pro', 'Pro plan'),
      'STARTER' => localizeText('แพ็กเกจ Starter', 'Starter plan'),
      'BASIC' || 'FREE' => localizeText('แพ็กเกจ Basic', 'Basic plan'),
      _ => current.plan,
    };
  }

  // Monthly post units included per plan (design handoff: free 3, Starter
  // 120, Pro 250).
  int _planIncludedUnits() {
    final effectiveLimit = subscription?.monthlyPostLimit;
    if (effectiveLimit != null) return effectiveLimit;
    return switch (subscription?.plan.toUpperCase()) {
      'PRO' => 250,
      'STARTER' => 120,
      _ => 3,
    };
  }

  String _planSubtitle(PostDeeLocalizations l10n) {
    String localizeText(String thai, String english) => postDeeTextForLocale(l10n.locale.languageCode, thai, english);

    if (isLoading) {
      return l10n.homeLoading;
    }

    if (errorMessage != null) {
      return errorMessage!;
    }

    // Business has no monthly post limit, so there is no count to show.
    if (subscription?.unlimitedPosts == true) {
      return localizeText('โพสต์ไม่จำกัด', 'Unlimited posts');
    }
    // Basic's one-time welcome credits: the offer, what is left with its
    // end date, or why posting stopped. Never a monthly allowance.
    final welcome = subscription?.basicFreeWelcome;
    if (welcome != null) {
      return freeWelcomeSummaryText(l10n.locale.languageCode, welcome);
    }
    final remainingPosts = subscription?.remainingPostsThisMonth;
    if (remainingPosts == null) {
      return localizeText('ยังไม่ทราบเครดิตคงเหลือ', 'Post credits not known yet');
    }
    final includedUnits = _planIncludedUnits();
    if (subscription?.requiresPhoneVerification == true) {
      return localizeText('ยืนยันเบอร์เพื่อรับ $includedUnits เครดิตโพสต์ฟรี', 'Verify your phone to get $includedUnits free post credits');
    }
    return _balanceText(l10n, _planBalance()!);
  }

  /// The post credits the seller can spend now, when the line shows them
  /// (not while loading, on an error, an unknown balance or the phone gate).
  int? _planBalance() {
    if (isLoading || errorMessage != null) return null;
    if (subscription?.unlimitedPosts == true) return null;
    final welcome = subscription?.basicFreeWelcome;
    if (welcome != null) {
      return welcome.isActive && welcome.remainingPostUnits > 0
          ? welcome.remainingPostUnits
          : null;
    }
    final remainingPosts = subscription?.remainingPostsThisMonth;
    if (remainingPosts == null ||
        subscription?.requiresPhoneVerification == true) {
      return null;
    }
    // One number the seller can act on: this month's quota plus purchased
    // credits when the plan can spend them. Account shows the split.
    return subscription?.isPaid == true
        ? subscription?.availablePostUnits ?? remainingPosts
        : remainingPosts;
  }

  String _balanceText(PostDeeLocalizations l10n, int available) {
    final welcome = subscription?.basicFreeWelcome;
    if (welcome != null) {
      return freeWelcomePostsLeftText(
          l10n.locale.languageCode, available, welcome.expiresAt);
    }
    return postDeeTextForLocale(
        l10n.locale.languageCode,
        'เหลือ $available เครดิตโพสต์',
        available == 1
            ? '$available post credit left'
            : '$available post credits left');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = PostDeeLocalizations.of(context);
    final title = _planTitle(l10n);
    final subtitle = _planSubtitle(l10n);
    final balance = _planBalance();
    final isPro = subscription?.plan.toUpperCase() == 'PRO';
    final isBusiness = subscription?.isBusiness == true;
    final canSpendCredits = subscription?.isPaid == true;
    final bankPosts = subscription?.addonPostUnits ?? 0;
    final bankCaptions = subscription?.addonAiCaptions ?? 0;
    final hasBank = bankPosts > 0 || bankCaptions > 0;
    String localizeText(String thai, String english) => postDeeTextForLocale(l10n.locale.languageCode, thai, english);
    final showUpgrade = !isLoading &&
        errorMessage == null &&
        subscription != null &&
        !isBusiness &&
        (!isPro || subscription!.businessPlanAvailable);

    return PostDeePressFeedback(
      child: Material(
        key: const ValueKey('home-plan-summary'),
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          onTap: onTap,
          // The whole line opens the plan, so it gets a full 48 dp touch
          // height even when it shows a single line of text.
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Row(children: [
              Expanded(
                child: Wrap(
                  spacing: 10,
                  runSpacing: 3,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    PostDeeBalancedWrap(child: Text(title,
                        key: const ValueKey('home-plan-title'),
                        style: TextStyle(
                            fontSize: AppTheme.fontCaption,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textSecondary))),
                    if (isLoading && subscription == null && animateSkeleton)
                      PostDeeSkeleton(
                        key: const ValueKey('home-plan-skeleton'),
                        width: 145,
                        height: 12,
                        animate: animateSkeleton,
                      )
                    // Only a balance rolls; Home keeps the old plan on
                    // screen while it refreshes, so a new balance rolls in.
                    else if (balance != null)
                      PostDeeRollingCount(
                          value: balance,
                          text: (units) => _balanceText(l10n, units),
                          textKey: const ValueKey('home-plan-subtitle'),
                          style: TextStyle(
                              fontSize: AppTheme.fontCaption,
                              color: AppTheme.textSecondary))
                    else
                      PostDeeBalancedWrap(child: Text(subtitle,
                          key: const ValueKey('home-plan-subtitle'),
                          style: TextStyle(
                              fontSize: AppTheme.fontCaption,
                              color: AppTheme.textSecondary))),
                    // Spendable purchased credits are already in the
                    // subtitle total; locked ones stay visible with the
                    // note below.
                    if (hasBank && !canSpendCredits)
                      PostDeeBalancedWrap(child: Text(
                          localizeText('เครดิตซื้อเพิ่มคงเหลือ: โพสต์ $bankPosts เครดิต · AI $bankCaptions เครดิต', 'Purchased credits left: $bankPosts post · $bankCaptions AI'),
                          key: const ValueKey('home-addon-balance'),
                          style: TextStyle(
                              fontSize: AppTheme.fontCaption,
                              color: AppTheme.textSecondary))),
                    if (hasBank && !canSpendCredits)
                      PostDeeBalancedWrap(child: Text(
                          localizeText('เครดิตยังอยู่ ใช้ได้เมื่อสมัคร Starter ขึ้นไป', 'Your credits are kept. Subscribe to Starter or above to use them.'),
                          style: TextStyle(
                              fontSize: AppTheme.fontMicro,
                              color: AppTheme.textMuted))),
                  ],
                ),
              ),
              if (errorMessage != null)
                IconButton(
                  key: const ValueKey('home-plan-retry'),
                  onPressed: onRetry,
                  tooltip: localizeText('ตรวจแพ็กเกจอีกครั้ง', 'Check plan again'),
                  icon: Icon(Icons.refresh_rounded,
                      size: 20, color: AppTheme.accentCyanInk),
                )
              else if (showUpgrade)
                PostDeeBalancedWrap(child: Text(
                  localizeText('อัปเกรด', 'Upgrade'),
                  style: TextStyle(
                      fontSize: AppTheme.fontCaption,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.accentCyanInk),
                ))
              else
                Icon(Icons.chevron_right_rounded,
                    color: AppTheme.textMuted, size: 18),
            ]),
          ),
        ),
      ),
    );
  }
}

class _LatestPostList extends StatelessWidget {
  const _LatestPostList({
    required this.rows,
    required this.isLoading,
    required this.errorMessage,
    required this.onRetry,
    required this.onOpenRow,
    required this.isActive,
    required this.createVideoThumbnailController,
    required this.onCreatePost,
    this.now,
  });

  /// One row per post, or per group of posts sent together.
  final List<PostSendGroup<PostSummaryResult>> rows;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback onRetry;
  final ValueChanged<PostSendGroup<PostSummaryResult>> onOpenRow;
  final bool isActive;
  final HomeVideoThumbnailControllerFactory? createVideoThumbnailController;
  final VoidCallback? onCreatePost;
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context) {
    if (isLoading && rows.isEmpty) {
      // Same white group card as the loaded list, so the skeleton reads as
      // a card on the tinted page.
      return DecoratedBox(
        key: const ValueKey('home-latest-posts-loading'),
        decoration: BoxDecoration(
          color: AppTheme.glass,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          border: Border.all(color: AppTheme.border),
        ),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              PostDeeSkeleton(
                width: double.infinity,
                height: 48,
                animate: isActive &&
                    PostDeeAuthSessionStore.instance.session.stableUserId !=
                        null,
              ),
              const SizedBox(height: AppTheme.spaceMd),
              PostDeeSkeleton(
                width: double.infinity,
                height: 48,
                animate: isActive &&
                    PostDeeAuthSessionStore.instance.session.stableUserId !=
                        null,
              ),
            ],
          ),
        ),
      );
    }

    if (errorMessage != null && rows.isEmpty) {
      return _LatestPostsErrorState(
        message: errorMessage!,
        onRetry: onRetry,
      );
    }

    if (rows.isEmpty) {
      return _LatestPostsEmptyState(onCreatePost: onCreatePost);
    }

    return Column(
      children: [
        if (errorMessage != null) ...[
          _LatestPostsErrorState(message: errorMessage!, onRetry: onRetry),
          const SizedBox(height: 9),
        ],
        // One grouped list with dividers instead of a stack of cards.
        DecoratedBox(
          key: const ValueKey('home-latest-posts-group'),
          decoration: BoxDecoration(
            color: AppTheme.glass,
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            border: Border.all(color: AppTheme.border),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var index = 0; index < rows.length; index += 1) ...[
                  _LatestPostRow(
                    key: ValueKey(rows[index].lead.id),
                    post: rows[index].display,
                    onTap: () => onOpenRow(rows[index]),
                    isActive: isActive,
                    createVideoThumbnailController:
                        createVideoThumbnailController,
                    now: now,
                  ),
                  if (index < rows.length - 1)
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: AppTheme.spaceMd,
                      endIndent: AppTheme.spaceMd,
                      color: AppTheme.borderSoft,
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _LatestPostsErrorState extends StatelessWidget {
  const _LatestPostsErrorState({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    String localizeText(String thai, String english) => postDeeTextForLocale(Localizations.localeOf(context).languageCode, thai, english);
    final colors = Theme.of(context).colorScheme;

    return DecoratedBox(
      key: const ValueKey('home-latest-posts-error'),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        child: Column(
          children: [
            Icon(
              Icons.cloud_off_rounded,
              color: colors.onErrorContainer,
              size: 28,
            ),
            const SizedBox(height: 8),
            PostDeeBalancedWrap(child: Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colors.onErrorContainer,
                    fontWeight: FontWeight.w700,
                  ),
            )),
            const SizedBox(height: 8),
            // Every "try again" button is plain text, without a refresh icon.
            PostDeePressFeedback(
                child: TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: colors.onErrorContainer,
                minimumSize: const Size(48, 48),
              ),
              child: PostDeeBalancedWrap(
                  child: Text(localizeText('ลองใหม่', 'Try again'))),
            )),
          ],
        ),
      ),
    );
  }
}

class _LatestPostsEmptyState extends StatelessWidget {
  const _LatestPostsEmptyState({required this.onCreatePost});
  final VoidCallback? onCreatePost;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      key: const ValueKey('home-latest-posts-empty'),
      foregroundPainter: _DashedRRectBorderPainter(
        color: AppTheme.border,
        radius: 16,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.glass,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Owner decision 2026-12-01: no decorative icon chip.
              PostDeeBalancedWrap(child: Text(
                postDeeText(context, 'ยังไม่มีโพสต์', 'No posts yet'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppTheme.fontBody,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              )),
              const SizedBox(height: 6),
              PostDeeBalancedWrap(child: Text(
                postDeeText(context, 'โพสต์ที่สร้างจะแสดงที่นี่', 'Your posts will appear here'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppTheme.fontCaption,
                  height: 1.5,
                  color: AppTheme.textSecondary,
                ),
              )),
              const SizedBox(height: 8),
              PostDeePressFeedback(
                  enabled: onCreatePost != null,
                  child: TextButton(
                    key: const ValueKey('home-empty-create-post'),
                    onPressed: onCreatePost,
                    child: PostDeeBalancedWrap(child: Text(
                        postDeeText(context, 'สร้างโพสต์', 'Create post'))),
                  )),
            ],
          ),
        ),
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
    return oldDelegate.color != color ||
        oldDelegate.radius != radius ||
        oldDelegate.dash != dash ||
        oldDelegate.gap != gap ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

/// The shared-clip tag of a Home latest-post row, which Post details uses
/// to grow that row's thumbnail into its preview.
Object homeLatestPostClipTag(String postId) =>
    PostDeeSharedClipTag('home-latest-post', postId);

/// Home lists this many latest rows.
const homeLatestPostRows = 3;

/// Posts read for those rows: a row may hold one post per channel of one
/// send (five channels at most), so three rows need at most fifteen posts.
const homeLatestPostsReadLimit = homeLatestPostRows * 5;

class _LatestPostRow extends StatelessWidget {
  const _LatestPostRow({
    super.key,
    required this.post,
    required this.onTap,
    required this.isActive,
    required this.createVideoThumbnailController,
    this.now,
  });

  final PostSummaryResult post;
  final VoidCallback onTap;
  final bool isActive;
  final HomeVideoThumbnailControllerFactory? createVideoThumbnailController;
  final DateTime Function()? now;

  static SocialPlatform? _platformFor(String apiValue) {
    for (final platform in SocialPlatform.values) {
      if (platform.apiValue == apiValue) {
        return platform;
      }
    }
    return null;
  }

  String _relativeTime(String languageCode) {
    final isThai = languageCode == 'th';
    String localizeText(String thai, String english) => postDeeTextForLocale(languageCode, thai, english);
    String englishTime(int count, String unit, {bool future = false}) {
      final duration = '$count $unit${count == 1 ? '' : 's'}';
      return translatePostDeeEnglish(languageCode,
          future ? 'in $duration' : '$duration ago');
    }

    final reference = post.publishedAt ?? post.scheduledAt ?? post.createdAt;
    final currentTime = (now ?? DateTime.now)();
    final diff = currentTime.difference(reference.toLocal());

    if (diff.isNegative) {
      final ahead = reference.toLocal().difference(currentTime);
      if (ahead.inDays >= 1) {
        return isThai
            ? 'อีก ${ahead.inDays} วัน'
            : englishTime(ahead.inDays, 'day', future: true);
      }
      if (ahead.inHours >= 1) {
        return isThai
            ? 'อีก ${ahead.inHours} ชม.'
            : englishTime(ahead.inHours, 'hour', future: true);
      }
      final minutes = ahead.inMinutes.clamp(1, 59);
      return isThai
          ? 'อีก $minutes นาที'
          : englishTime(minutes, 'minute', future: true);
    }

    if (diff.inDays >= 1) {
      return isThai
          ? '${diff.inDays} วันก่อน'
          : englishTime(diff.inDays, 'day');
    }
    if (diff.inHours >= 1) {
      return isThai
          ? '${diff.inHours} ชม.ก่อน'
          : englishTime(diff.inHours, 'hour');
    }
    if (diff.inMinutes >= 1) {
      return isThai
          ? '${diff.inMinutes} นาทีก่อน'
          : englishTime(diff.inMinutes, 'minute');
    }
    return localizeText('เมื่อสักครู่', 'Just now');
  }

  @override
  Widget build(BuildContext context) {
    final platforms =
        post.platforms.map(_platformFor).whereType<SocialPlatform>().toList();
    final languageCode = Localizations.localeOf(context).languageCode;
    // Same words, icon and colours as All posts and Post details.
    final status =
        postStatusInfo(post, languageCode: languageCode, compact: true);
    final unconfirmed = hasUnconfirmedDeliveryOutcome(post.platformResults);
    final sending = post.status.toUpperCase() == 'PUBLISHING' &&
        !unconfirmed &&
        !status.waitsForMember;
    final stackStatus = MediaQuery.textScalerOf(context).scale(13.5) > 18;
    final statusBadge = ConstrainedBox(
      constraints: BoxConstraints(
          maxWidth: sending || stackStatus
              ? 190
              : languageCode == 'th'
                  ? 114
                  : 160),
      child: PostStatusPill(info: status, compact: true, sending: sending),
    );
    final caption = post.caption.trim();
    final title = caption.isEmpty ? _relativeTime(languageCode) : caption;
    final sub = platforms.isEmpty
        ? _relativeTime(languageCode)
        : platforms.map((p) => p.localizedLabel(languageCode)).join(' · ');

    return Semantics(
      button: true,
      label: title,
      child: PostDeePublishingMotion(
        key: ValueKey('home-publishing-${post.id}'),
        sending: sending,
        animate: isActive,
        child: PostDeePressFeedback(
          child: InkWell(
            onTap: onTap,
            child: Container(
              // Rows sit inside the grouped list; a sending row gets a faint
              // tint instead of its own bordered card.
              color: sending
                  ? status.foreground.withValues(alpha: .05)
                  : Colors.transparent,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      crossAxisAlignment: sending
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.center,
                      children: [
                        // The clip grows into Post details' preview.
                        PostDeeSharedClip(
                          tag: homeLatestPostClipTag(post.id),
                          landing: PostDeeMotion.sharedReturn,
                          child: ClipRRect(
                            borderRadius:
                                BorderRadius.circular(AppTheme.radiusMd),
                            child: SizedBox(
                              width: 48,
                              height: 48,
                              child: PostVideoThumbnail(
                                postId: post.id,
                                thumbnailUrl: post.thumbnailUrl,
                                coverUrl: post.coverImageUrl,
                                videoUrl: post.videoUrl,
                                frameTimeMs: post.coverFrameTimeMs,
                                isActive: isActive,
                                createController:
                                    createVideoThumbnailController,
                                stillKey: PostThumbnailKeys.forPost(
                                  videoS3Key: post.videoS3Key,
                                  coverImageS3Key: post.coverImageS3Key,
                                  frameTimeMs: post.coverFrameTimeMs,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              PostDeeBalancedWrap(child: Text(
                                title,
                                maxLines: sending ? 2 : 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: AppTheme.fontLabel,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textPrimary,
                                ),
                              )),
                              if (!sending) ...[
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    for (final platform
                                        in platforms.take(5)) ...[
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(right: 3),
                                        child: SocialPlatformLogo(
                                          platform: platform,
                                          size: 16,
                                        ),
                                      ),
                                    ],
                                    if (platforms.isNotEmpty)
                                      const SizedBox(width: 3),
                                    Expanded(
                                      child: Text(
                                        sub,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: AppTheme.fontMicro,
                                          color: AppTheme.textMuted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              if (sending || stackStatus) ...[
                                const SizedBox(height: 6),
                                statusBadge,
                              ],
                            ],
                          ),
                        ),
                        if (!sending && !stackStatus) ...[
                          const SizedBox(width: 6),
                          statusBadge,
                        ],
                      ],
                    ),
                  ),
                  if (sending) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          KeyedSubtree(
                            key: ValueKey('home-publishing-rail-${post.id}'),
                            child: PostDeePublishingRail(color: status.foreground),
                          ),
                          const SizedBox(height: 10),
                          KeyedSubtree(
                            key:
                                ValueKey('home-publishing-channels-${post.id}'),
                            child: PostDeePlatformDeliveryRow(
                              platforms: post.platforms,
                              results: post.platformResults,
                              languageCode: languageCode,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
