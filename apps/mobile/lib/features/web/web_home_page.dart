import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_localizations.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../billing/paywall_screen.dart';
import '../home/home_screen.dart';
import '../home/home_service_status_banner.dart';
import '../home/home_stats_card.dart';
import '../link_in_bio/link_in_bio_publication_status.dart';
import '../platforms/connections_screen.dart'
    show connectablePlatforms, listedConnectablePlatforms;
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/postdee_clip_art.dart';
import '../shared/postdee_copy_feedback.dart';
import '../shared/postdee_date_format.dart';
import '../shared/post_send_group_sheet.dart';
import '../shared/post_send_groups.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_skeleton.dart';
import '../shared/postdee_toast.dart';
import 'web_channels_page.dart' show openWebChannelsToConnect;
import 'web_page_header.dart';
import 'web_post_table.dart';
import 'web_posts_page.dart';
import 'web_shell_scope.dart';

part 'web_home_attention_strip.dart';
part 'web_home_channels_card.dart';
part 'web_home_first_post_card.dart';

/// The website's Home destination, in two columns (owner's pick 2026-12-16,
/// "แบบ 3"): the main column holds the seller's posts (three numbers in one
/// card, or the first-post card while the account has no posts, then the
/// latest posts as a table); the side column holds what is around them (the
/// next scheduled posts, post stats while the plan shows them, each channel
/// with its state, the store link). Below
/// [_WebHomeBodyState._twoColumnMinWidth] the side column moves under; a
/// strip at the top of the main column names what needs the member
/// (channels to connect again, failed posts) only while something does.
///
/// It reads the same sources as the phone's Home ([WebShellScope]'s loaders,
/// or the API when a loader is null) and keeps its states: skeletons while
/// loading, the service notices, errors with a retry and the empty Home.
/// There is no draft card, because the website keeps no drafts. A narrow
/// window shows the phone's Home.
class WebHomePage extends StatelessWidget {
  const WebHomePage({
    super.key,
    this.loadLinkProfile,
    this.loadServiceStatus,
    this.loadPostStatsSummary,
    this.loadPostStatsPosts,
    this.apiClient,
    this.now,
  });

  /// Test seams; null reads the API as the phone's Home does.
  final HomeLinkProfileLoader? loadLinkProfile;
  final HomeServiceStatusLoader? loadServiceStatus;
  final PostStatsSummaryLoader? loadPostStatsSummary;
  final PostStatsPostsLoader? loadPostStatsPosts;
  final PostDeeApiClient? apiClient;
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context) {
    final scope = WebShellScope.of(context);
    if (!scope.wide) {
      return PostDeeWebPhoneScreenPage(
        destination: WebDestination.home,
        screen: HomeScreen(
          key: scope.phoneScreenKey(WebDestination.home),
          isActive: scope.isActive(WebDestination.home),
          loadSubscription: scope.loadSubscription,
          loadRecentPosts: scope.loadRecentPosts,
          loadDrafts: scope.loadHomeDrafts,
          loadClipGroups: scope.loadHomeClipGroups,
          loadConnections: scope.loadSocialConnections,
          loadScheduledPosts: scope.loadHomeScheduledPosts,
          loadLinkProfile: loadLinkProfile,
          loadServiceStatus: loadServiceStatus,
          onCreatePost: scope.openComposer,
          onResumeDraft: scope.resumeDraft,
          onPostAgain: scope.postAgain,
          onOpenConnections: scope.openConnections,
          onOpenCalendar: () => scope.open(WebDestination.calendar),
          onOpenNotifications: scope.openNotifications,
          onOpenProfile: () => scope.open(WebDestination.account),
          onOpenLinkInBio: () => scope.open(WebDestination.storeLink),
          userName: scope.displayName,
          now: now,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PostDeeWebPageHeader(
          title: keepWordsTogether(
              webDestinationTitle(context, WebDestination.home)),
          actions: const [PostDeeWebNotificationsButton()],
        ),
        Expanded(
          child: _WebHomeBody(
            // Another account never sees the previous one's numbers.
            key: ValueKey(('web-home', scope.ownerUserId)),
            loadLinkProfile: loadLinkProfile,
            loadServiceStatus: loadServiceStatus,
            loadPostStatsSummary: loadPostStatsSummary,
            loadPostStatsPosts: loadPostStatsPosts,
            apiClient: apiClient,
            now: now,
          ),
        ),
      ],
    );
  }
}

/// What Home counts from the seller's posts of the last seven days (and the
/// scheduled ones after it), read once for the four tiles and Up next.
class _HomeWindow {
  const _HomeWindow({
    required this.upcoming,
    required this.delivered,
    required this.deliveredChannels,
    required this.failed,
    required this.capped,
  });

  /// How far back the delivered and failed tiles count.
  static const days = 7;

  /// Waiting posts with a time after now, soonest first.
  final List<PostSummaryResult> upcoming;
  final int delivered;
  final int deliveredChannels;
  final int failed;

  /// The read stopped at its page limit, so the counts are "at least".
  final bool capped;

  static DateTime _latestActivity(PostSummaryResult post) => [
        post.createdAt,
        if (post.scheduledAt != null) post.scheduledAt!,
        if (post.publishedAt != null) post.publishedAt!,
        if (post.updatedAt != null) post.updatedAt!,
      ].reduce((a, b) => a.isAfter(b) ? a : b);

  factory _HomeWindow.from(
    Iterable<PostSummaryResult> posts, {
    required DateTime now,
    required DateTime since,
    required bool capped,
  }) {
    final upcoming = <PostSummaryResult>[];
    var delivered = 0;
    var failed = 0;
    final channels = <String>{};
    for (final post in posts) {
      final status = post.status.trim().toUpperCase();
      final scheduledAt = post.scheduledAt;
      if (status == 'QUEUED' &&
          scheduledAt != null &&
          scheduledAt.isAfter(now)) {
        upcoming.add(post);
      }
      if (status == 'PUBLISHED') {
        final at = post.publishedAt ?? post.updatedAt ?? post.createdAt;
        if (!at.isBefore(since)) {
          delivered++;
          final results = post.platformResults
              .where((result) => result.status.toUpperCase() == 'PUBLISHED')
              .map((result) => result.platform)
              .toList();
          // An older post without per-channel results went to every channel
          // it lists.
          channels.addAll(results.isEmpty ? post.platforms : results);
        }
      }
      if (status == 'FAILED' && !_latestActivity(post).isBefore(since)) {
        failed++;
      }
    }
    upcoming.sort((a, b) => a.scheduledAt!.compareTo(b.scheduledAt!));
    return _HomeWindow(
      upcoming: upcoming,
      delivered: delivered,
      deliveredChannels: channels.length,
      failed: failed,
      capped: capped,
    );
  }
}

class _WebHomeBody extends StatefulWidget {
  const _WebHomeBody({
    super.key,
    required this.loadLinkProfile,
    required this.loadServiceStatus,
    required this.loadPostStatsSummary,
    required this.loadPostStatsPosts,
    required this.apiClient,
    required this.now,
  });

  final HomeLinkProfileLoader? loadLinkProfile;
  final HomeServiceStatusLoader? loadServiceStatus;
  final PostStatsSummaryLoader? loadPostStatsSummary;
  final PostStatsPostsLoader? loadPostStatsPosts;
  final PostDeeApiClient? apiClient;
  final DateTime Function()? now;

  @override
  State<_WebHomeBody> createState() => _WebHomeBodyState();
}

class _WebHomeBodyState extends State<_WebHomeBody> {
  /// Rows of the latest-posts table (the phone's Home shows three).
  static const latestRows = 6;
  static const upNextRows = 3;

  late final PostDeeApiClient _api = widget.apiClient ?? PostDeeApiClient();
  final _statsKey = GlobalKey<HomeStatsCardState>();

  List<PostSummaryResult> _recent = const [];
  bool _recentLoaded = false;
  bool _recentLoading = false;
  bool _recentFailed = false;

  _HomeWindow? _window;
  bool _windowFailed = false;

  List<SocialPlatform>? _connected;
  // The channels the side column lists (Threads only where the API lists it).
  List<SocialPlatform> _listed = connectablePlatforms;
  Map<String, SocialConnectionResult> _connectionResults = const {};
  bool _connectionsFailed = false;

  LinkInBioProfileResult? _profile;
  bool _profileLoaded = false;
  bool _profileLoading = false;
  bool _profileFailed = false;
  bool _linkCopied = false;
  Timer? _linkCopiedTimer;
  Timer? _sendingTimer;

  var _generation = 0;
  bool _wasActive = false;
  int? _refreshToken;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = WebShellScope.of(context);
    final active = scope.isActive(WebDestination.home);
    final token = scope.calendarRefreshToken;
    // Opening Home, or a post accepted elsewhere, reads everything again.
    final reload =
        active && (!_wasActive || (_refreshToken != null && token != _refreshToken));
    _wasActive = active;
    _refreshToken = token;
    if (!active) {
      _sendingTimer?.cancel();
      _sendingTimer = null;
    }
    if (reload) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadAll());
      });
    }
  }

  @override
  void dispose() {
    _generation++;
    _linkCopiedTimer?.cancel();
    _sendingTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadAll() => Future.wait([
        _loadRecent(),
        _loadWindow(),
        _loadConnections(),
        _loadProfile(),
        // The stats card reads its own numbers; coming back reads them again.
        if (_statsKey.currentState case final stats?) stats.refresh(),
      ]);

  bool _current(int generation) => mounted && generation == _generation;

  Future<void> _loadRecent() async {
    final scope = WebShellScope.of(context);
    final generation = _generation;
    setState(() {
      _recentLoading = true;
      _recentFailed = false;
    });
    try {
      // A row may hold one post per channel of one send (five at most).
      final posts = await (scope.loadRecentPosts ??
          () => _api.listRecentPosts(limit: latestRows * 5))();
      if (!_current(generation)) return;
      setState(() {
        // Only the posts of the rows shown, so the refresh timer follows
        // what the seller sees.
        _recent = [
          for (final row in groupPostsBySend(posts).take(latestRows))
            ...row.posts,
        ];
        _recentLoaded = true;
      });
    } catch (_) {
      if (_current(generation)) setState(() => _recentFailed = true);
    } finally {
      if (_current(generation)) setState(() => _recentLoading = false);
      _syncSendingRefresh();
    }
  }

  /// A post being sent is read again every 30 seconds while Home shows, as
  /// on the phone.
  void _syncSendingRefresh() {
    _sendingTimer?.cancel();
    _sendingTimer = null;
    if (!mounted ||
        !_wasActive ||
        !_recent.any((post) => post.status.toUpperCase() == 'PUBLISHING')) {
      return;
    }
    _sendingTimer = Timer(const Duration(seconds: 30), () {
      _sendingTimer = null;
      if (mounted && _wasActive) {
        unawaited(_loadRecent());
        unawaited(_loadWindow());
      }
    });
  }

  /// The seller's posts active in the last seven days: through the shell's
  /// Calendar loader when it has one, else the bounded paged read
  /// (`activeSince`), page by page up to the Calendar's page limit.
  Future<void> _loadWindow() async {
    final scope = WebShellScope.of(context);
    final generation = _generation;
    final owner = scope.ownerUserId;
    setState(() => _windowFailed = false);
    try {
      final now = _now();
      final since = now.subtract(const Duration(days: _HomeWindow.days));
      final posts = <PostSummaryResult>[];
      var capped = false;
      final loader = scope.loadCalendarPosts;
      if (loader != null) {
        posts.addAll(await loader());
      } else {
        final ids = <String>{};
        String? cursor;
        var pages = 0;
        do {
          final page =
              await _api.listCalendarPostsPage(cursor: cursor, activeSince: since);
          if (!_current(generation)) return;
          for (final post in page.posts) {
            if (ids.add(post.id)) posts.add(post);
          }
          cursor = page.nextCursor;
          pages++;
        } while (cursor != null && pages < PostDeeApiClient.calendarPostMaxPages);
        capped = cursor != null;
      }
      if (!_current(generation)) return;
      // Only the signed-in account's posts, as Home's upcoming read does.
      final owned = posts.where((post) =>
          post is! CalendarPostResult ||
          post.userId == null ||
          post.userId == owner);
      setState(() => _window =
          _HomeWindow.from(owned, now: now, since: since, capped: capped));
    } catch (_) {
      if (_current(generation)) setState(() => _windowFailed = true);
    }
  }

  Future<void> _loadConnections() async {
    final scope = WebShellScope.of(context);
    final generation = _generation;
    setState(() => _connectionsFailed = false);
    try {
      final results = await (scope.loadSocialConnections ??
          _api.listSocialConnections)();
      if (!_current(generation)) return;
      // An account that must be connected again cannot post, so it is not
      // counted as connected (the phone's Home rule).
      // A reminder kind counts for its brand.
      final usable = results
          .where((result) => result.usable)
          .map((result) => platformBrandCode(result.platform))
          .toSet();
      setState(() {
        _listed = listedConnectablePlatforms(results);
        _connectionResults = connectionsByBrand(results);
        _connected = connectablePlatforms
            .where((platform) => usable.contains(platform.apiValue))
            .toList(growable: false);
      });
    } catch (_) {
      if (_current(generation)) setState(() => _connectionsFailed = true);
    }
  }

  Future<void> _loadProfile() async {
    final generation = _generation;
    setState(() {
      _profileLoading = true;
      _profileFailed = false;
    });
    try {
      final profile =
          await (widget.loadLinkProfile ?? _api.loadLinkInBioProfile)();
      if (!_current(generation)) return;
      setState(() {
        _profile = profile;
        _profileLoaded = true;
      });
    } catch (_) {
      if (_current(generation)) setState(() => _profileFailed = true);
    } finally {
      if (_current(generation)) setState(() => _profileLoading = false);
    }
  }

  /// A row of posts sent together asks which channel to open first.
  Future<void> _openRow(PostSendGroup<PostSummaryResult> row) async {
    final post = await pickPostFromSendGroup(context, row);
    if (post == null || !mounted) return;
    await _openPost(post);
  }

  Future<void> _openPost(PostSummaryResult post) async {
    final changed = await WebShellScope.of(context).openPostDetail(post);
    if (!mounted) return;
    if (changed || post.status.toUpperCase() == 'PUBLISHING') {
      await Future.wait([_loadRecent(), _loadWindow()]);
    }
  }

  Future<void> _copyLink(Uri url) async {
    try {
      await Clipboard.setData(ClipboardData(text: url.toString()));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(postDeeToast(
            Text(_text('คัดลอกลิงก์ไม่สำเร็จ กรุณาลองใหม่',
                'Could not copy the link. Please try again.')),
            icon: Icons.link_rounded,
            tone: PostDeeToastTone.error));
      }
      return;
    }
    if (!mounted) return;
    _linkCopiedTimer?.cancel();
    setState(() => _linkCopied = true);
    _linkCopiedTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _linkCopied = false);
    });
  }

  String _text(String thai, String english) =>
      postDeeText(context, thai, english);

  /// The account has no posts at all: the latest-posts read came back empty.
  bool get _firstPost => _recentLoaded && !_recentFailed && _recent.isEmpty;

  /// The channels whose row says "Reconnect", in the card's order.
  List<SocialPlatform> get _reconnectPlatforms => [
        for (final platform in _listed)
          if (_connectionResults[platform.apiValue]?.needsReconnect == true)
            platform,
      ];

  @override
  Widget build(BuildContext context) {
    final scope = WebShellScope.of(context);
    final firstPost = _firstPost;
    final reconnect = _reconnectPlatforms;
    final subscription = scope.subscription;
    // A new account with no channel at all: connecting is the first step. A
    // channel to connect again is the strip's to name.
    final connectFirst = firstPost &&
        _connected != null &&
        _connected!.isEmpty &&
        reconnect.isEmpty;
    final attention = _WebHomeAttentionStrip(
      reconnect: reconnect,
      failedPosts: _window?.failed ?? 0,
      failedCapped: _window?.capped ?? false,
      // One channel named: connecting it starts at once on the Channels
      // page; several leave the member to choose there.
      onReconnect: reconnect.length == 1
          ? () => openWebChannelsToConnect(scope, reconnect.single)
          : () => scope.open(WebDestination.channels),
      onViewFailed: () => openWebPostsWithStatus(scope, 'FAILED'),
    );
    final postStats = subscription?.postStats ?? PostStatsAccess.off;
    return PostDeeWebPageBody(
      child: LayoutBuilder(builder: (context, constraints) {
        final width = constraints.maxWidth;
        final twoColumns = width >= _twoColumnMinWidth;
        final railWidth =
            width >= _wideRailMinWidth ? _railWidth : _narrowRailWidth;
        final mainWidth = twoColumns ? width - railWidth - _gap : width;
        final main = Column(
          key: const ValueKey('web-home-main'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // What needs the member comes first (owner-approved mockup
            // 2026-12-22), at the top of the main column.
            if (attention.visible) ...[
              attention,
              const SizedBox(height: _gap),
            ],
            if (firstPost)
              _WebHomeFirstPostCard(
                isActive: scope.isActive(WebDestination.home),
                onCreate: () => unawaited(scope.openComposer()),
                onConnect: connectFirst
                    ? () => scope.open(WebDestination.channels)
                    : null,
                phoneVerificationNeeded:
                    subscription?.requiresPhoneVerification == true,
              )
            else
              _buildTiles(scope),
            const SizedBox(height: _gap),
            _buildLatestCard(scope, mainWidth),
          ],
        );
        final rail = Column(
          key: const ValueKey('web-home-rail'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Nothing can be scheduled before the first post.
            if (!firstPost) ...[
              _buildUpNextCard(scope),
              const SizedBox(height: _gap),
              // Post stats (paid plans) or the locked teaser (Basic), the
              // phone Home's own card; nothing to count before a first post.
              if (postStats.enabled) ...[
                _buildStatsCard(scope, postStats),
                const SizedBox(height: _gap),
              ],
            ],
            _WebHomeChannelsCard(
              listed: _listed,
              results: _connectionResults,
              loaded: _connected != null,
              failed: _connectionsFailed,
              animate: scope.isActive(WebDestination.home),
              onRetry: () => unawaited(_loadConnections()),
              onOpenChannels: () => scope.open(WebDestination.channels),
              onConnect: (platform) => openWebChannelsToConnect(scope, platform),
            ),
            const SizedBox(height: _gap),
            _buildLinkCard(scope),
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // A service notice is about the whole page, so it sits above
            // both columns.
            HomeServiceStatusBanner(
              isActive: scope.isActive(WebDestination.home),
              loadStatus: widget.loadServiceStatus,
              now: widget.now,
            ),
            if (twoColumns)
              Row(
                key: const ValueKey('web-home-two-columns'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: main),
                  const SizedBox(width: _gap),
                  SizedBox(width: railWidth, child: rail),
                ],
              )
            else ...[
              main,
              const SizedBox(height: _gap),
              rail,
            ],
          ],
        );
      }),
    );
  }

  static const _gap = 20.0;

  /// The side column's width beside the main column.
  static const _railWidth = 340.0;

  /// The side column on a 1280-1366 px laptop, so the columns stay side by
  /// side instead of the side column falling under (study 2026-12-22).
  static const _narrowRailWidth = 300.0;

  /// From this body width the side column takes its full [_railWidth].
  static const _wideRailMinWidth = 1040.0;

  /// Below this body width the side column moves under the main column, so
  /// the latest-posts table keeps room for its columns. A 1280 px window
  /// (968 px of body) keeps two columns; a 1024 px one (712 px) stacks.
  static const _twoColumnMinWidth = 920.0;

  // ------------------------------------------------------------ post stats

  Widget _buildStatsCard(WebShellScope scope, PostStatsAccess access) {
    // Plans open as a website page beside the sidebar with Home in its
    // breadcrumb, as Store link opens them.
    void openPlans() => unawaited(scope.pushPage<void>(PostDeeWebPageRoute<void>(
          builder: (_) => PaywallScreen(
            webParentTitle: webDestinationTitle(context, WebDestination.home),
          ),
        )));
    if (!access.included) return HomeStatsTeaser(onOpenPaywall: openPlans);
    return HomeStatsCard(
      key: _statsKey,
      isActive: scope.isActive(WebDestination.home),
      loadSummary: widget.loadPostStatsSummary,
      loadPosts: widget.loadPostStatsPosts,
      onOpenPaywall: openPlans,
      now: widget.now,
    );
  }

  // ------------------------------------------------------------------ tiles

  Widget _buildTiles(WebShellScope scope) {
    final window = _window;
    if (_windowFailed && window == null) {
      return PostDeeNotice(
        key: const ValueKey('web-home-summary-error'),
        icon: Icons.cloud_off,
        message: _text('โหลดสรุปโพสต์ไม่สำเร็จ', 'Could not load your post summary'),
        color: Theme.of(context).colorScheme.error,
        actionLabel: _text('ลองใหม่', 'Try again'),
        onAction: () => unawaited(_loadWindow()),
      );
    }
    final languageCode = postDeeLanguageCode(context);
    final loading = window == null;
    String count(int value) =>
        window != null && window.capped ? '$value+' : '$value';

    final next = window?.upcoming.firstOrNull;
    final pending = _StatTile(
      key: const ValueKey('web-home-tile-pending'),
      label: _text('รอส่ง', 'Waiting to send'),
      value: window == null ? null : count(window.upcoming.length),
      // Up next already says when nothing is scheduled.
      detail: window == null || next == null
          ? null
          : _text(
                  'ถัดไป ${postDeeDateTime(next.scheduledAt!, languageCode: languageCode, now: _now())}',
                  'Next: ${postDeeDateTime(next.scheduledAt!, languageCode: languageCode, now: _now())}'),
      loading: loading,
      onTap: () => openWebPostsWithStatus(scope, 'PENDING'),
    );
    final channels = window?.deliveredChannels ?? 0;
    final delivered = _StatTile(
      key: const ValueKey('web-home-tile-delivered'),
      label: _text('ส่งสำเร็จใน 7 วันล่าสุด', 'Delivered in the last 7 days'),
      value: window == null ? null : count(window.delivered),
      detail: window == null || window.delivered == 0
          ? null
          : channels == 1
              ? _text('ใน 1 ช่องทาง', 'On 1 channel')
              : _text('ใน $channels ช่องทาง', 'On $channels channels'),
      loading: loading,
      onTap: () => openWebPostsWithStatus(scope, 'PUBLISHED'),
    );
    final failedCount = window?.failed ?? 0;
    final failed = _StatTile(
      key: const ValueKey('web-home-tile-failed'),
      label: _text('ส่งไม่สำเร็จใน 7 วันล่าสุด', 'Failed in the last 7 days'),
      value: window == null ? null : count(failedCount),
      // With failed posts the attention strip above says what to do, so
      // the tile shows only the number.
      detail: window == null || failedCount > 0
          ? null
          : _text('ไม่มีโพสต์ที่ส่งไม่สำเร็จ', 'No failed posts'),
      problem: failedCount > 0,
      loading: loading,
      onTap: () => openWebPostsWithStatus(scope, 'FAILED'),
    );
    final tiles = [pending, delivered, failed];
    // The three numbers share one card, split by hairlines.
    final summary = DecoratedBox(
      key: const ValueKey('web-home-tiles'),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppTheme.border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.radiusMd - 1),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < tiles.length; index++) ...[
                if (index > 0)
                  VerticalDivider(
                      width: 1, thickness: 1, color: AppTheme.border),
                Expanded(child: tiles[index]),
              ],
            ],
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_windowFailed) ...[
          // Older numbers stay; say they may be out of date.
          PostDeeNotice(
            icon: Icons.cloud_off,
            message: _text('อัปเดตสรุปโพสต์ไม่สำเร็จ กำลังแสดงข้อมูลเดิม',
                'Could not update your post summary. Showing earlier numbers.'),
            color: Theme.of(context).colorScheme.error,
            actionLabel: _text('ลองใหม่', 'Try again'),
            onAction: () => unawaited(_loadWindow()),
          ),
          const SizedBox(height: AppTheme.spaceMd),
        ],
        summary,
      ],
    );
  }

  // ----------------------------------------------------------- latest posts

  Widget _buildLatestCard(WebShellScope scope, double width) {
    final l10n = PostDeeLocalizations.of(context);
    final isThai = l10n.locale.languageCode == 'th';
    final columns = WebPostTableColumns.forWidth(width);
    final isActive = scope.isActive(WebDestination.home);
    // Posts sent together at the same time share one row, as on the phone.
    final rows = groupPostsBySend(_recent);
    final Widget body;
    if (!_recentLoaded && (_recentLoading || !_recentFailed)) {
      body = Semantics(
        key: const ValueKey('web-home-latest-loading'),
        label: _text('กำลังโหลดโพสต์ล่าสุด', 'Loading latest posts'),
        child: Column(children: [
          WebPostTableHeader(columns: columns),
          WebPostTableSkeleton(columns: columns, rows: 4, animate: isActive),
        ]),
      );
    } else if (_recentFailed && _recent.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.fromLTRB(
            AppTheme.spaceLg, 0, AppTheme.spaceLg, AppTheme.spaceLg),
        child: PostDeeNotice(
          key: const ValueKey('web-home-latest-error'),
          icon: Icons.cloud_off,
          message: _text('โหลดโพสต์ล่าสุดไม่สำเร็จ', 'Could not load latest posts'),
          color: Theme.of(context).colorScheme.error,
          actionLabel: _text('ลองใหม่', 'Try again'),
          onAction: () => unawaited(_loadRecent()),
        ),
      );
    } else if (_recent.isEmpty) {
      // The first-post card above has the create button; the empty table
      // only says where the posts will be.
      body = Column(
        key: const ValueKey('web-home-latest-empty'),
        children: [
          WebPostTableHeader(columns: columns),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg,
                AppTheme.spaceXl, AppTheme.spaceLg, AppTheme.spaceXl),
            child: PostDeeBalancedWrap(
              child: Text(
                _text('โพสต์ที่สร้างจะแสดงที่นี่', 'Your posts will appear here'),
                textAlign: TextAlign.center,
                style: AppTheme.labelText,
              ),
            ),
          ),
        ],
      );
    } else {
      final clock = _now();
      body = Column(children: [
        if (_recentFailed)
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppTheme.spaceLg, 0, AppTheme.spaceLg, AppTheme.spaceMd),
            child: PostDeeNotice(
              icon: Icons.cloud_off,
              message:
                  _text('โหลดโพสต์ล่าสุดไม่สำเร็จ', 'Could not load latest posts'),
              color: Theme.of(context).colorScheme.error,
              actionLabel: _text('ลองใหม่', 'Try again'),
              onAction: () => unawaited(_loadRecent()),
            ),
          ),
        WebPostTableHeader(columns: columns),
        for (var index = 0; index < rows.length; index++)
          WebPostTableRow(
            key: ValueKey('web-home-post-${rows[index].lead.id}'),
            post: rows[index].display,
            columns: columns,
            now: clock,
            isActive: isActive,
            loadVideoFrame: true,
            showDivider: index < rows.length - 1,
            roundBottom: index == rows.length - 1,
            onTap: () => unawaited(_openRow(rows[index])),
          ),
      ]);
    }
    return _Card(
      key: const ValueKey('web-home-latest'),
      title: isThai ? 'โพสต์ล่าสุด' : l10n.homeLatestPostStatus,
      action: _recent.isEmpty
          ? null
          : _CardLink(
              key: const ValueKey('web-home-view-all'),
              label: isThai ? 'ดูทั้งหมด' : l10n.homeViewAll,
              onPressed: () => scope.open(WebDestination.posts),
            ),
      padBody: false,
      child: body,
    );
  }

  // ---------------------------------------------------------------- up next

  Widget _buildUpNextCard(WebShellScope scope) {
    final window = _window;
    final Widget body;
    if (window == null) {
      body = _windowFailed
          ? PostDeeBalancedWrap(child: Text(_text('โหลดสรุปโพสต์ไม่สำเร็จ', 'Could not load your post summary'),
              style: AppTheme.labelText))
          : Column(children: [
              for (var index = 0; index < 2; index++) ...[
                if (index > 0) const SizedBox(height: AppTheme.spaceMd),
                Row(children: [
                  PostDeeSkeleton(
                      width: _dateChipWidth,
                      height: 44,
                      animate: scope.isActive(WebDestination.home)),
                  const SizedBox(width: AppTheme.spaceMd),
                  Expanded(
                      child: PostDeeSkeleton(
                          height: 14,
                          animate: scope.isActive(WebDestination.home))),
                ]),
              ],
            ]);
    } else if (window.upcoming.isEmpty) {
      body = Text(
        _text('ยังไม่มีโพสต์ที่ตั้งเวลาไว้', 'No scheduled posts yet'),
        key: const ValueKey('web-home-up-next-empty'),
        style: AppTheme.labelText,
      );
    } else {
      final posts = window.upcoming.take(upNextRows).toList();
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < posts.length; index++) ...[
            if (index > 0) const SizedBox(height: AppTheme.spaceXs),
            _UpNextRow(
              key: ValueKey('web-home-up-next-${posts[index].id}'),
              post: posts[index],
              onTap: () => unawaited(_openPost(posts[index])),
            ),
          ],
        ],
      );
    }
    return _Card(
      key: const ValueKey('web-home-up-next'),
      title: _text('ถัดไป', 'Up next'),
      action: _CardLink(
        key: const ValueKey('web-home-open-calendar'),
        label: webDestinationTitle(context, WebDestination.calendar),
        onPressed: () => scope.open(WebDestination.calendar),
      ),
      child: body,
    );
  }

  // ------------------------------------------------------------- store link

  Widget _buildLinkCard(WebShellScope scope) {
    final profile = _profile;
    final url = profile?.publicUrl;
    final published = profile?.isPublished == true && url != null;
    final publication = linkInBioPublicationStatus(profile,
        confirmed: _profileLoaded && !_profileLoading && !_profileFailed);
    final Widget? badge = !_profileLoaded || _profileFailed
        ? null
        : _StatusBadge(
            label: published
                ? _text('เผยแพร่แล้ว', 'Published')
                : profile == null
                    ? _text('ยังไม่ได้สร้าง', 'Not created yet')
                    : profile.isPublished
                        ? _text('ยังตรวจสถานะไม่ได้', 'Status unknown')
                        : _text('ยังไม่เผยแพร่', 'Not published'),
            published: publication,
          );
    final Widget body;
    if (!_profileLoaded && !_profileFailed) {
      body = Semantics(
        label: _text('กำลังตรวจสอบลิงก์ร้าน', 'Checking store link'),
        child: PostDeeSkeleton(
            key: const ValueKey('web-home-link-loading'),
            height: _buttonHeight,
            animate: scope.isActive(WebDestination.home)),
      );
    } else if (_profileFailed && profile == null) {
      body = Row(children: [
        Expanded(
          child: PostDeeBalancedWrap(child: Text(
              _text('ตรวจสอบลิงก์ร้านไม่ได้', 'Could not check store link'),
              style: AppTheme.labelText)),
        ),
        TextButton(
          key: const ValueKey('web-home-link-retry'),
          onPressed: () => unawaited(_loadProfile()),
          child: PostDeeBalancedWrap(child: Text(_text('ลองใหม่', 'Try again'))),
        ),
      ]);
    } else if (published) {
      body = Container(
        key: const ValueKey('web-home-link-url'),
        height: _buttonHeight,
        padding: const EdgeInsetsDirectional.only(
            start: AppTheme.spaceMd, end: AppTheme.spaceXs),
        decoration: BoxDecoration(
          border: Border.all(color: AppTheme.border),
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        ),
        child: Row(children: [
          Expanded(
            child: Text(
              // The address without "https://", as the seller shares it.
              '${url.host}${url.path}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.uiFont(
                  fontSize: AppTheme.fontButton, color: AppTheme.textPrimary),
            ),
          ),
          PostDeePressFeedback(
              child: OutlinedButton(
            key: const ValueKey('web-home-link-copy'),
            onPressed: () => unawaited(_copyLink(url)),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 32),
              padding:
                  const EdgeInsets.symmetric(horizontal: AppTheme.spaceMd),
            ),
            child: PostDeeCopyLabel(
              copied: _linkCopied,
              label: Text(_text('คัดลอก', 'Copy')),
              copiedLabel: Text(_text('คัดลอกแล้ว', 'Copied')),
            ),
          )),
        ]),
      );
    } else if (profile == null) {
      // Not created yet: the badge says so and the one button creates it.
      body = PostDeePressFeedback(
        child: OutlinedButton(
          key: const ValueKey('web-home-open-store-link'),
          onPressed: () => scope.open(WebDestination.storeLink),
          style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(_buttonHeight)),
          child: PostDeeOneLine(
              child: Text(_text('สร้างลิงก์ร้าน', 'Create your store link'))),
        ),
      );
    } else {
      // Not published (or its state is unknown): the badge says which, so
      // only the edit link follows.
      body = const SizedBox.shrink();
    }
    final created = !(_profileLoaded && !_profileFailed && profile == null);
    return _Card(
      key: const ValueKey('web-home-link'),
      title: _text('ลิงก์ร้าน', 'Store link'),
      action: badge,
      footer: created
          ? _CardLink(
              key: const ValueKey('web-home-open-store-link'),
              label: _text('แก้ไขลิงก์ร้าน', 'Edit store link'),
              onPressed: () => scope.open(WebDestination.storeLink),
            )
          : null,
      child: body,
    );
  }

  static const _buttonHeight = 40.0;
  static const _dateChipWidth = 48.0;
}

/// One white card with a hairline: a title row with an optional action at
/// its end, the body, and an optional link under it.
class _Card extends StatelessWidget {
  const _Card({
    super.key,
    required this.title,
    required this.child,
    this.action,
    this.footer,
    this.padBody = true,
  });

  final String title;
  final Widget child;
  final Widget? action;
  final Widget? footer;

  /// False for a table, which runs from edge to edge.
  final bool padBody;

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    final footer = this.footer;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg,
                AppTheme.spaceSm, AppTheme.spaceSm, AppTheme.spaceSm),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Row(children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: PostDeeBalancedWrap(child: Text(
                      title,
                      style: AppTheme.uiFont(
                        fontSize: AppTheme.fontBody,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    )),
                  ),
                ),
                if (action != null) action,
              ]),
            ),
          ),
          if (padBody)
            Padding(
              padding: EdgeInsets.fromLTRB(AppTheme.spaceLg, 0,
                  AppTheme.spaceLg, footer == null ? AppTheme.spaceLg : 0),
              child: child,
            )
          else
            child,
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(AppTheme.spaceSm,
                  AppTheme.spaceXs, AppTheme.spaceSm, AppTheme.spaceSm),
              child: Align(
                  alignment: AlignmentDirectional.centerStart, child: footer),
            ),
        ],
      ),
    );
  }
}

/// A card's text link ("View all", "Calendar"), a borderless button.
class _CardLink extends StatelessWidget {
  const _CardLink({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: AppTheme.accentCyanInk,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceSm),
        textStyle: AppTheme.uiFont(
            fontSize: AppTheme.fontButton, fontWeight: FontWeight.w600),
      ),
      child: PostDeeBalancedWrap(child: Text(label)),
    );
  }
}

/// A published / not published pill with the store link's status dot.
class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.published});

  final String label;
  final bool? published;

  @override
  Widget build(BuildContext context) {
    final done = published == true;
    return Container(
      key: const ValueKey('web-home-link-status'),
      padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceSm + 2, vertical: AppTheme.spaceXs),
      decoration: BoxDecoration(
        color: done
            ? AppTheme.statusDoneBackground
            : AppTheme.statusNeutralBackground,
        borderRadius: BorderRadius.circular(AppTheme.pillRadius),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        LinkInBioPublicationDot(published: published),
        const SizedBox(width: AppTheme.spaceXs + 2),
        PostDeeBalancedWrap(child: Text(
          label,
          style: AppTheme.uiFont(
            fontSize: AppTheme.fontCaption,
            fontWeight: FontWeight.w600,
            color: done ? AppTheme.statusDoneInk : AppTheme.statusNeutralInk,
          ),
        )),
      ]),
    );
  }
}

/// One of Home's three numbers: a label, the number and a short line under
/// it, a cell of the summary card. The whole cell is a button to the place
/// the number comes from.
class _StatTile extends StatelessWidget {
  const _StatTile({
    super.key,
    required this.label,
    required this.value,
    required this.detail,
    required this.loading,
    required this.onTap,
    this.problem = false,
  });

  final String label;

  /// Null while it loads.
  final String? value;
  final String? detail;
  final bool loading;
  final VoidCallback onTap;

  /// Tints the label red (failed posts to look at).
  final bool problem;

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    final detail = this.detail;
    return Semantics(
      button: true,
      label: [label, if (value != null) value, if (detail != null) detail]
          .join(', '),
      excludeSemantics: true,
      child: PostDeePressFeedback(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            hoverColor: AppTheme.glassDeep,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppTheme.spaceLg + 2, vertical: AppTheme.spaceLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PostDeeBalancedWrap(child: Text(
                    label,
                    style: AppTheme.uiFont(
                      fontSize: AppTheme.fontLabel,
                      color:
                          problem ? AppTheme.danger : AppTheme.textSecondary,
                    ),
                  )),
                  const SizedBox(height: AppTheme.spaceXs),
                  if (value == null && loading)
                    PostDeeSkeleton(width: 56, height: 28, animate: loading)
                  else
                    PostDeeBalancedWrap(child: Text(
                      value ?? '–',
                      style: AppTheme.uiFont(
                        fontSize: AppTheme.fontTitle,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    )),
                  const SizedBox(height: AppTheme.spaceXs),
                  if (detail == null && loading)
                    PostDeeSkeleton(width: 96, height: 11, animate: loading)
                  else if (detail != null)
                    PostDeeBalancedWrap(child: Text(
                      detail,
                      style: AppTheme.uiFont(
                        fontSize: AppTheme.fontCaption,
                        color: AppTheme.textSecondary,
                      ),
                    )),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One scheduled post in Up next: a date chip, the caption, and the time
/// with its channels.
class _UpNextRow extends StatelessWidget {
  const _UpNextRow({super.key, required this.post, required this.onTap});

  final PostSummaryResult post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final languageCode = postDeeLanguageCode(context);
    final at = post.scheduledAt!.toLocal();
    final month = postDeeShortMonths(languageCode)[at.month - 1];
    final platforms = [
      for (final value in post.platforms)
        ...SocialPlatform.values
            .where((platform) => platform.apiValue == value)
            .map((platform) => platform.label),
    ];
    final channels = platforms.length <= 2
        ? platforms.join(', ')
        : postDeeText(context, '${platforms.length} ช่องทาง',
            '${platforms.length} channels');
    final title = webPostTitle(context, post);
    final detail =
        [postDeeTime(at), if (channels.isNotEmpty) channels].join(' · ');
    return Semantics(
      button: true,
      label: '$title, ${postDeeDate(at, languageCode: languageCode)}, $detail',
      excludeSemantics: true,
      child: PostDeePressFeedback(
        child: InkWell(
          onTap: onTap,
          hoverColor: AppTheme.glassDeep,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceXs),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: _WebHomeBodyState._dateChipWidth,
                padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceXs),
                decoration: BoxDecoration(
                  border: Border.all(color: AppTheme.border),
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                ),
                child: Column(children: [
                  Text(month,
                      maxLines: 1,
                      style: AppTheme.uiFont(
                          fontSize: AppTheme.fontMicro,
                          color: AppTheme.textSecondary)),
                  PostDeeBalancedWrap(child: Text('${at.day}',
                      style: AppTheme.uiFont(
                          fontSize: AppTheme.fontHeading,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary))),
                ]),
              ),
              const SizedBox(width: AppTheme.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.uiFont(
                            fontSize: AppTheme.fontButton,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary)),
                    Text(detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.uiFont(
                            fontSize: AppTheme.fontLabel,
                            color: AppTheme.textSecondary)),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
