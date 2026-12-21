import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/auth/auth_session.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/connections_screen.dart'
    show connectablePlatforms, listedConnectablePlatforms;
import '../platforms/social_platform.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/post_send_group_sheet.dart';
import '../shared/post_send_groups.dart';
import '../shared/post_status_recheck.dart';
import '../shared/postdee_clip_art.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_skeleton.dart';
import '../shared/postdee_toast.dart';
import '../uploader/clip_group_draft.dart';
import '../uploader/clip_group_draft_list.dart';
import '../uploader/clip_group_draft_store.dart';
import '../uploader/publish_draft.dart';
import '../uploader/publish_draft_label.dart';
import '../uploader/publish_draft_store_factory.dart';
import 'home_channel_warning_bar.dart';
import 'home_draft_thumbnail.dart';
import 'home_load_health.dart';
import 'home_stats_card.dart';

typedef HomeDraftsLoader = Future<List<PublishDraft>> Function();
typedef HomeClipGroupsLoader = Future<List<ClipGroupDraft>> Function();
typedef HomeConnectionsLoader = Future<List<SocialConnectionResult>> Function();
typedef HomeUpcomingPostsLoader = Future<List<PostSummaryResult>> Function();

/// The fade between hero cards. The first-post art waits this long before
/// its beat so the beat starts on a fully visible card.
const _heroFadeDuration = Duration(milliseconds: 180);

/// The next useful action and a small preview of the seller's own pending work.
/// Saved drafts are device-local; a connected account is not a readiness check.
class HomeActivitySection extends StatefulWidget {
  const HomeActivitySection({
    super.key,
    this.isActive = true,
    this.refreshToken = 0,
    this.hasPosts,
    this.loadDrafts,
    this.loadClipGroups,
    this.loadConnections,
    this.loadScheduledPosts,
    required this.onCreatePost,
    required this.onResumeDraft,
    this.onOpenConnections,
    this.onOpenCalendar,
    this.onOpenPost,
    this.now,
    this.createDraftThumbnailController,
    this.postStats = PostStatsAccess.off,
    this.loadPostStatsSummary,
    this.loadPostStatsPosts,
    this.onOpenPaywall,
    this.quietErrors = false,
    this.onLoadResult,
  });

  final bool isActive;
  final int refreshToken;
  final bool? hasPosts;
  /// Replaces the device draft store read. A caller that passes this must also
  /// pass [loadClipGroups] when it has clip sets: without the records a set is
  /// named by a part's file name and the parts' save time, not by its shared
  /// caption and latest save, so Home disagrees with the drafts sheet.
  final HomeDraftsLoader? loadDrafts;

  /// Clip-set records for the signed-in owner. Used only with [loadDrafts];
  /// without [loadDrafts] Home reads the records from the device store itself.
  final HomeClipGroupsLoader? loadClipGroups;
  final HomeConnectionsLoader? loadConnections;
  final HomeUpcomingPostsLoader? loadScheduledPosts;
  final Future<void> Function() onCreatePost;
  final Future<void> Function(PublishDraft draft) onResumeDraft;
  final VoidCallback? onOpenConnections;
  final VoidCallback? onOpenCalendar;

  /// Opens a post's details; the "next scheduled post" card is tappable
  /// only with it (launch audit 2026-12-08, B13).
  final ValueChanged<PostSummaryResult>? onOpenPost;
  final DateTime Function()? now;
  final HomeDraftThumbnailControllerFactory? createDraftThumbnailController;

  /// Post stats (`subscription.postStats`). Only while enabled does Home
  /// swap the connections card for a warning bar (when a channel needs
  /// attention) and the stats card, or the free-plan teaser.
  final PostStatsAccess postStats;
  final PostStatsSummaryLoader? loadPostStatsSummary;
  final PostStatsPostsLoader? loadPostStatsPosts;
  final VoidCallback? onOpenPaywall;

  /// Home already shows one "could not connect" notice for every card, so
  /// the server-read cards (channels, stats, the next scheduled post) hide
  /// their own errors and retry buttons: a card with data keeps it, a card
  /// without hides (launch audit 2026-12-08, B15). Saved drafts are read on
  /// the phone and keep their own retry.
  final bool quietErrors;

  /// How each server read ended, so Home can tell a lone failure from
  /// everything failing together.
  final HomeLoadResultCallback? onLoadResult;

  @override
  State<HomeActivitySection> createState() => HomeActivitySectionState();
}

class HomeActivitySectionState extends State<HomeActivitySection>
    with WidgetsBindingObserver {
  final _apiClient = PostDeeApiClient();
  String? _ownerUserId;
  var _ownerGeneration = 0;
  var _draftGeneration = 0;
  var _connectionsGeneration = 0;
  var _upcomingGeneration = 0;
  bool _loadingDrafts = true;
  bool _loadingConnections = true;
  bool _loadingUpcoming = true;
  bool _draftError = false;
  bool _connectionsError = false;
  bool _upcomingError = false;
  bool _openingComposer = false;
  bool _hasLoadedDrafts = false;
  bool _hasLoadedConnections = false;
  bool _hasLoadedUpcoming = false;
  Future<bool>? _activeRefresh;
  PublishDraft? _latestDraft;
  String? _latestDraftTitle;
  bool _latestDraftHasCaptionTitle = false;
  DateTime? _latestDraftSavedAt;
  String? _draftCoverPath;
  List<SocialPlatform> _connectedPlatforms = const [];
  // The channels the count is out of (Threads only where the API lists it).
  int _channelTotal = connectablePlatforms.length;
  List<SocialConnectionResult> _connections = const [];
  List<PostSummaryResult> _scheduledPosts = const [];
  // A new key per owner, so another account never sees the previous numbers.
  var _statsKey = GlobalKey<HomeStatsCardState>();

  bool get _showsStatsCard =>
      widget.postStats.enabled && widget.postStats.included;

  /// A member with no usable channel and no saved draft (a new member): the
  /// real first step is connecting a channel, so that button is the filled
  /// one and "create a post" steps back to an outlined button (launch audit
  /// 2026-12-08, C16).
  bool get _connectFirst =>
      _hasLoadedConnections &&
      _connectedPlatforms.isEmpty &&
      _latestDraft == null;

  /// Counts the times Home has been opened (the section turning active). The
  /// first-post art plays its beat once per visit: on the visit's change of
  /// this value when the card is already showing, or when the card first
  /// appears during a visit that has not played yet.
  var _homeVisit = 0;
  var _heroArtPlayedVisit = -1;

  // Redraws the "next scheduled post" card when that post's time comes, so it
  // moves on to the following post without waiting for a read. No network.
  Timer? _upcomingTimer;
  bool _appIsResumed = true;

  String? get _currentOwner {
    final session = PostDeeAuthSessionStore.instance.session;
    return session.isSignedIn ? session.stableUserId : null;
  }

  @override
  void initState() {
    super.initState();
    _ownerUserId = _currentOwner;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _appIsResumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    PostDeeAuthSessionStore.instance.addListener(_handleOwnerChanged);
    if (widget.isActive) _refresh();
  }

  @override
  void dispose() {
    _upcomingTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    PostDeeAuthSessionStore.instance.removeListener(_handleOwnerChanged);
    super.dispose();
  }

  void _syncUpcomingTimer() {
    _upcomingTimer?.cancel();
    _upcomingTimer = null;
    final at = _upcomingPost?.scheduledAt;
    if (!mounted || !widget.isActive || !_appIsResumed || at == null) return;
    final wait = at.difference((widget.now ?? DateTime.now)());
    if (wait > scheduledPostRecheckLookahead) return;
    // One second past the time, so the card's own check sees it as passed.
    _upcomingTimer = Timer(wait + const Duration(seconds: 1), () {
      _upcomingTimer = null;
      if (!mounted) return;
      setState(() {});
      _syncUpcomingTimer();
    });
  }

  @override
  void didUpdateWidget(covariant HomeActivitySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) _homeVisit++;
    if (widget.isActive &&
        (!oldWidget.isActive ||
            widget.refreshToken != oldWidget.refreshToken ||
            widget.loadDrafts != oldWidget.loadDrafts ||
            widget.loadClipGroups != oldWidget.loadClipGroups ||
            widget.loadConnections != oldWidget.loadConnections ||
            widget.loadScheduledPosts != oldWidget.loadScheduledPosts)) {
      _refresh();
    }
    if (widget.isActive != oldWidget.isActive) _syncUpcomingTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appIsResumed = state == AppLifecycleState.resumed;
    _syncUpcomingTimer();
    if (state == AppLifecycleState.resumed &&
        widget.isActive &&
        (ModalRoute.of(context)?.isCurrent ?? true)) {
      _refresh();
    }
  }

  void _handleOwnerChanged() {
    final owner = _currentOwner;
    if (!mounted || owner == _ownerUserId) return;
    _ownerGeneration++;
    _activeRefresh = null;
    setState(() {
      _ownerUserId = owner;
      _latestDraft = null;
      _latestDraftTitle = null;
      _latestDraftHasCaptionTitle = false;
      _latestDraftSavedAt = null;
      _draftCoverPath = null;
      _connectedPlatforms = const [];
      _connections = const [];
      _statsKey = GlobalKey<HomeStatsCardState>();
      _scheduledPosts = const [];
      _draftError = false;
      _connectionsError = false;
      _upcomingError = false;
      _loadingDrafts = true;
      _loadingConnections = true;
      _loadingUpcoming = true;
      _openingComposer = false;
      _hasLoadedDrafts = false;
      _hasLoadedConnections = false;
      _hasLoadedUpcoming = false;
      _heroArtPlayedVisit = -1;
    });
    _syncUpcomingTimer();
    if (widget.isActive) _refresh();
  }

  bool _stillOwned(String owner, int generation) =>
      mounted &&
      owner == _currentOwner &&
      owner == _ownerUserId &&
      generation == _ownerGeneration;

  void _refresh() {
    unawaited(refresh());
  }

  /// Completes after every source responds. Calls for the same owner share the
  /// in-flight future; switching accounts immediately starts a separate load.
  Future<bool> refresh({bool preserveContent = true}) {
    final owner = _ownerUserId;
    if (!mounted ||
        !widget.isActive ||
        owner == null ||
        owner != _currentOwner) {
      return Future.value(false);
    }
    final active = _activeRefresh;
    if (active != null) return active;
    final completion = Completer<bool>();
    _activeRefresh = completion.future;
    unawaited(
        _completeRefresh(owner, _ownerGeneration, preserveContent, completion));
    return completion.future;
  }

  Future<void> _completeRefresh(String owner, int ownerGeneration,
      bool preserveContent, Completer<bool> completion) async {
    try {
      final results = await Future.wait([
        _loadDrafts(preserveContent: preserveContent),
        _loadConnections(preserveContent: preserveContent),
        _loadUpcoming(preserveContent: preserveContent),
        if (_showsStatsCard)
          _statsKey.currentState?.refresh() ?? Future<bool>.value(true),
      ]);
      completion.complete(_stillOwned(owner, ownerGeneration) &&
          results.every((success) => success));
    } catch (_) {
      completion.complete(false);
    } finally {
      if (identical(_activeRefresh, completion.future)) _activeRefresh = null;
    }
  }

  Future<bool> _loadDrafts({bool preserveContent = true}) async {
    final owner = _ownerUserId;
    if (owner == null) return false;
    final ownerGeneration = _ownerGeneration;
    final generation = ++_draftGeneration;
    setState(() {
      _loadingDrafts = true;
      _draftError = false;
      if (!preserveContent) {
        _latestDraft = null;
        _latestDraftTitle = null;
        _latestDraftHasCaptionTitle = false;
        _latestDraftSavedAt = null;
        _draftCoverPath = null;
        _hasLoadedDrafts = false;
      }
    });
    try {
      final loader = widget.loadDrafts;
      List<PublishDraft> drafts;
      List<ClipGroupDraft> groups = const [];
      if (loader != null) {
        drafts = await loader();
        if (!_stillOwned(owner, ownerGeneration) ||
            generation != _draftGeneration) {
          return false;
        }
        final groupLoader = widget.loadClipGroups;
        if (groupLoader != null) {
          groups = await groupLoader();
          drafts = projectClipGroupDrafts(drafts, groups);
        }
      } else {
        final store = await createPublishDraftStoreForSession();
        if (!_stillOwned(owner, ownerGeneration) ||
            generation != _draftGeneration) {
          return false;
        }
        if (store == null) {
          throw StateError('Draft store is unavailable.');
        }
        final localDrafts = await store.listDrafts();
        if (!_stillOwned(owner, ownerGeneration) ||
            generation != _draftGeneration) {
          return false;
        }
        if (store is ClipGroupDraftStore) {
          groups = await (store as ClipGroupDraftStore).listClipGroups();
          drafts = projectClipGroupDrafts(localDrafts, groups);
        } else {
          drafts = localDrafts;
        }
      }
      if (!_stillOwned(owner, ownerGeneration) ||
          generation != _draftGeneration) {
        return false;
      }
      // A set whose every part was taken has nothing left to continue.
      final entries = clipGroupDraftList(
              drafts.where((draft) => draft.ownerUserId == owner),
              groups: groups)
          .where((entry) => !entry.isFinishedGroup)
          .toList();
      final latest = entries.firstOrNull?.primaryDraft;
      final coverPath = await _readableCoverPath(latest);
      if (!_stillOwned(owner, ownerGeneration) ||
          generation != _draftGeneration) {
        return false;
      }
      setState(() {
        _latestDraft = latest;
        _latestDraftTitle = entries.firstOrNull?.displayTitle;
        _latestDraftHasCaptionTitle =
            entries.firstOrNull?.hasCaptionTitle ?? false;
        _latestDraftSavedAt = entries.firstOrNull?.updatedAt;
        _draftCoverPath = coverPath;
        _loadingDrafts = false;
        _hasLoadedDrafts = true;
      });
      return true;
    } catch (_) {
      if (!_stillOwned(owner, ownerGeneration) ||
          generation != _draftGeneration) {
        return false;
      }
      setState(() {
        _draftError = true;
        _loadingDrafts = false;
      });
      return false;
    }
  }

  Future<String?> _readableCoverPath(PublishDraft? draft) async {
    final path = draft?.cover?.imagePath;
    if (path == null || path.isEmpty) return null;
    RandomAccessFile? image;
    try {
      image = await File(path).open(mode: FileMode.read);
      return path;
    } catch (_) {
      return null;
    } finally {
      await image?.close();
    }
  }

  Future<bool> _loadConnections({bool preserveContent = true}) async {
    final owner = _ownerUserId;
    if (owner == null) return false;
    final ownerGeneration = _ownerGeneration;
    final generation = ++_connectionsGeneration;
    setState(() {
      _loadingConnections = true;
      _connectionsError = false;
      if (!preserveContent) {
        _connectedPlatforms = const [];
        _connections = const [];
        _hasLoadedConnections = false;
      }
    });
    try {
      final results =
          await (widget.loadConnections ?? _apiClient.listSocialConnections)();
      if (!_stillOwned(owner, ownerGeneration) ||
          generation != _connectionsGeneration) {
        return false;
      }
      // An account that must be connected again cannot post, so it is not
      // counted or shown as connected. A reminder kind counts for its brand.
      final connected = results
          .where((result) => result.usable)
          .map((result) => platformBrandCode(result.platform))
          .toSet();
      setState(() {
        _channelTotal = listedConnectablePlatforms(results).length;
        _connectedPlatforms = connectablePlatforms
            .where((platform) => connected.contains(platform.apiValue))
            .toList();
        _connections = results;
        _loadingConnections = false;
        _hasLoadedConnections = true;
      });
      widget.onLoadResult?.call(HomeLoadSource.connections, null);
      return true;
    } catch (error) {
      if (!_stillOwned(owner, ownerGeneration) ||
          generation != _connectionsGeneration) {
        return false;
      }
      setState(() {
        _connectionsError = true;
        _loadingConnections = false;
      });
      widget.onLoadResult?.call(HomeLoadSource.connections, error);
      return false;
    }
  }

  Future<bool> _loadUpcoming({bool preserveContent = true}) async {
    final owner = _ownerUserId;
    if (owner == null) return false;
    final ownerGeneration = _ownerGeneration;
    final generation = ++_upcomingGeneration;
    setState(() {
      _loadingUpcoming = true;
      _upcomingError = false;
      if (!preserveContent) {
        _scheduledPosts = const [];
        _hasLoadedUpcoming = false;
      }
    });
    try {
      final loader = widget.loadScheduledPosts;
      final List<PostSummaryResult> posts;
      if (loader != null) {
        posts = await loader();
      } else {
        // Bounded read; an older server returns the full list, which
        // _upcomingPost filters the same way.
        final scheduled = await _apiClient.listUpcomingScheduledPosts();
        posts = scheduled
            .where((post) => post.userId == null || post.userId == owner)
            .map((post) => PostSummaryResult(
                  id: post.id,
                  caption: post.caption,
                  videoS3Key: post.videoS3Key,
                  platforms: post.platforms,
                  status: post.status,
                  createdAt: post.createdAt,
                  scheduledAt: post.scheduledAt,
                  publishedAt: post.publishedAt,
                  platformResults: post.platformResults,
                  changeRules: post.changeRules,
                  sendGroupId: post.sendGroupId,
                ))
            .toList();
      }
      if (!_stillOwned(owner, ownerGeneration) ||
          generation != _upcomingGeneration) {
        return false;
      }
      setState(() {
        _scheduledPosts = posts;
        _loadingUpcoming = false;
        _hasLoadedUpcoming = true;
      });
      _syncUpcomingTimer();
      widget.onLoadResult?.call(HomeLoadSource.scheduledPosts, null);
      return true;
    } catch (error) {
      if (!_stillOwned(owner, ownerGeneration) ||
          generation != _upcomingGeneration) {
        return false;
      }
      setState(() {
        _upcomingError = true;
        _loadingUpcoming = false;
      });
      widget.onLoadResult?.call(HomeLoadSource.scheduledPosts, error);
      return false;
    }
  }

  PostSummaryResult? get _upcomingPost => _upcomingRow?.display;

  /// The next waiting post, with the other channels of its send that go at
  /// the same time (`post_send_groups.dart`), so the card names them all.
  PostSendGroup<PostSummaryResult>? get _upcomingRow {
    final now = (widget.now ?? DateTime.now)();
    final upcoming = _scheduledPosts
        .where((post) =>
            post.status.toUpperCase() == 'QUEUED' &&
            post.scheduledAt != null &&
            post.scheduledAt!.isAfter(now))
        .toList()
      ..sort((left, right) => left.scheduledAt!.compareTo(right.scheduledAt!));
    return groupPostsBySend(upcoming).firstOrNull;
  }

  Future<void> _openComposer({PublishDraft? draft}) async {
    final owner = _ownerUserId;
    if (_openingComposer || owner == null || owner != _currentOwner) return;
    if (draft != null && draft.ownerUserId != owner) return;
    final ownerGeneration = _ownerGeneration;
    setState(() => _openingComposer = true);
    try {
      if (draft == null) {
        await widget.onCreatePost();
      } else {
        await widget.onResumeDraft(draft);
      }
    } catch (_) {
      if (mounted && _stillOwned(owner, ownerGeneration)) {
        ScaffoldMessenger.of(context).showSnackBar(postDeeToast(
            Text(
              _text('เปิดหน้าโพสต์ไม่สำเร็จ กรุณาลองใหม่',
                  'Could not open the post. Please retry.'),
            ),
            icon: Icons.movie_rounded,
            tone: PostDeeToastTone.error));
      }
    } finally {
      if (_stillOwned(owner, ownerGeneration)) {
        setState(() => _openingComposer = false);
        _refresh();
      }
    }
  }

  String _text(String thai, String english) =>
      postDeeText(context, thai, english);

  Widget _card({required Widget child, bool mint = false}) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: mint ? AppTheme.mint : AppTheme.glass,
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          border: Border.all(
              color: mint
                  ? AppTheme.accent.withValues(alpha: 0.2)
                  : AppTheme.border),
        ),
        child: child,
      );

  Widget _loading(String label) => Semantics(
        label: label,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PostDeeBalancedWrap(child: Text(label,
              style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary))),
          const SizedBox(height: 10),
          PostDeeSkeleton(height: 14, animate: widget.isActive),
          const SizedBox(height: 7),
          Align(
              alignment: Alignment.centerLeft,
              child: PostDeeSkeleton(
                  width: 116, height: 10, animate: widget.isActive)),
        ]),
      );

  Widget _retry(String message, String key, VoidCallback onRetry) =>
      LayoutBuilder(builder: (context, constraints) {
        final text = PostDeeBalancedWrap(child: Text(message,
            style: TextStyle(color: AppTheme.textSecondary)));
        final button = TextButton(
            key: ValueKey(key),
            onPressed: onRetry,
            child: PostDeeBalancedWrap(
                child: Text(_text('ลองใหม่', 'Try again'))));
        // Large text or a narrow card: the button moves under the message
        // instead of squeezing it (as on the channel warning bar).
        final stack = constraints.maxWidth < 300 ||
            MediaQuery.textScalerOf(context).scale(14) > 18;
        if (stack) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                text,
                Align(alignment: AlignmentDirectional.centerEnd, child: button),
              ]);
        }
        return Row(children: [
          Expanded(child: text),
          const SizedBox(width: 8),
          button,
        ]);
      });

  Widget _buildHero() {
    if (_loadingDrafts && !_hasLoadedDrafts) {
      return _card(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _loading(_text('กำลังตรวจสอบร่าง...', 'Checking saved drafts...')),
            const SizedBox(height: 12),
            PostDeeSkeleton(height: 144, radius: 12, animate: widget.isActive),
            const SizedBox(height: 12),
            _createNewPostButton(),
          ]));
    }
    if (_draftError && !_hasLoadedDrafts) {
      return _card(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _retry(_text('ตรวจสอบร่างไม่ได้', 'Could not check saved drafts'),
                'home-retry-drafts', () => unawaited(_loadDrafts())),
            const SizedBox(height: 8),
            _createNewPostButton(),
          ]));
    }
    final draft = _latestDraft;
    final isGroup = draft?.clipGroupId != null;
    final firstPost = widget.hasPosts == false;
    final title = draft != null
        ? isGroup
            ? _text('ทำชุดคลิปต่อ', 'Continue your clip group')
            : _text('ทำโพสต์ต่อ', 'Continue your post')
        : firstPost
            ? _text('เริ่มโพสต์แรกของคุณ', 'Create your first post')
            // The button below already says "create a new post".
            : _text('โพสต์คลิปถัดไป', 'Post your next clip');
    return _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_draftError) ...[
              _retry(_text('ตรวจสอบร่างไม่ได้', 'Could not check saved drafts'),
                  'home-retry-drafts', () => unawaited(_loadDrafts())),
              const SizedBox(height: 8),
            ],
            if (draft == null) ...[
              const SizedBox(height: 14),
              _firstPostArt(),
              const SizedBox(height: 16),
            ],
            PostDeeBalancedWrap(child: Text(title,
                textAlign: draft == null ? TextAlign.center : TextAlign.start,
                style: AppTheme.sectionTitle)),
            const SizedBox(height: AppTheme.spaceMd),
            if (draft != null)
              _savedDraftBody(draft)
            else ...[
              // Owner decision 2026-12-01: no gray line repeating what the
              // title, the art and the button already say.
              const SizedBox(height: AppTheme.spaceXs),
              _createNewPostButton(
                  label: firstPost
                      ? _text('สร้างโพสต์แรก', 'Create first post')
                      : _text('สร้างโพสต์ใหม่', 'Create a new post')),
              const SizedBox(height: 4),
            ],
          ],
        ));
  }

  /// The clip sent to every channel, in place of a generic upload icon. Its
  /// beat plays once per Home visit while Home is active; a data refresh or
  /// a rebuild keeps the same art and does not replay it.
  Widget _firstPostArt() {
    final playOnMount =
        widget.isActive && _heroArtPlayedVisit != _homeVisit;
    // Recorded during build on purpose: the art reads playOnMount only when
    // it mounts and replays later only when the visit changes, so this marks
    // the visit as played without needing another rebuild.
    if (widget.isActive) _heroArtPlayedVisit = _homeVisit;
    return Center(
      key: const ValueKey('home-first-post-art'),
      child: PostDeeClipChannelsArt(
        height: 112,
        playToken: _homeVisit,
        playOnMount: playOnMount,
        animate: widget.isActive,
        delay: _heroFadeDuration,
      ),
    );
  }

  // Colour, height and shape come from the app-wide button theme.
  ButtonStyle get _primaryButtonStyle => FilledButton.styleFrom(
        minimumSize: const Size(0, AppTheme.buttonMinHeight),
        padding: const EdgeInsets.symmetric(horizontal: 10),
      );

  Widget _createNewPostButton({String? label}) {
    final onPressed =
        _openingComposer ? null : () => unawaited(_openComposer());
    final child = PostDeeBalancedWrap(
        child: Text(label ?? _text('สร้างโพสต์ใหม่', 'Create a new post')));
    return PostDeePressFeedback(
        enabled: !_openingComposer,
        // Connecting a channel is the filled action until one is connected.
        child: _connectFirst
            ? OutlinedButton(
                key: const ValueKey('home-create-post'),
                onPressed: onPressed,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, AppTheme.buttonMinHeight),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: child,
              )
            : FilledButton(
                key: const ValueKey('home-create-post'),
                onPressed: onPressed,
                style: _primaryButtonStyle,
                child: child,
              ));
  }

  Widget _savedDraftBody(PublishDraft draft) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // A small 9:16 frame of the real clip identifies the draft
              // better than a wide placeholder band.
              ClipRRect(
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                child: SizedBox(
                  width: 64,
                  height: 114,
                  child: HomeDraftThumbnail(
                    key: ValueKey(
                        'home-draft-preview/$_ownerUserId/${draft.id}/${draft.videoPath}'),
                    videoPath: draft.videoPath,
                    coverPath: _draftCoverPath,
                    isActive: widget.isActive,
                    createController: widget.createDraftThumbnailController,
                  ),
                ),
              ),
              const SizedBox(width: AppTheme.spaceLg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PostDeeBalancedWrap(child: Text(
                      _draftCardTitle(draft),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.bodyStrong,
                    )),
                    const SizedBox(height: AppTheme.spaceXs),
                    PostDeeBalancedWrap(child: Text(
                        draft.clipGroupId != null
                            ? _text('ชุดคลิปที่บันทึกไว้', 'Saved clip group')
                            : _text('ร่างที่บันทึกในเครื่องนี้',
                                'Saved draft on this device'),
                        key: draft.clipGroupId != null
                            ? const ValueKey('home-saved-clip-group')
                            : null,
                        style: AppTheme.labelText)),
                    const SizedBox(height: AppTheme.spaceSm),
                    PostDeeBalancedWrap(child: Text(
                        _text('ถัดไป: ${_nextDraftStep(draft)}',
                            'Next: ${_nextDraftStep(draft)}'),
                        style: AppTheme.labelText.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppTheme.accentCyanInk))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spaceLg),
          LayoutBuilder(builder: (context, constraints) {
            final stack = constraints.maxWidth < 320 ||
                MediaQuery.textScalerOf(context).scale(14) > 18;
            final continueButton = PostDeePressFeedback(
              enabled: !_openingComposer,
              child: FilledButton(
                key: const ValueKey('home-resume-draft'),
                onPressed: _openingComposer
                    ? null
                    : () => unawaited(_openComposer(draft: draft)),
                style: _primaryButtonStyle,
                child: PostDeeBalancedWrap(child: Text(draft.clipGroupId != null
                    ? _text('ตรวจทั้งชุด', 'Review group')
                    : _text('ทำต่อ', 'Continue'))),
              ),
            );
            final newButton = PostDeePressFeedback(
              enabled: !_openingComposer,
              child: OutlinedButton(
                key: const ValueKey('home-create-post'),
                onPressed:
                    _openingComposer ? null : () => unawaited(_openComposer()),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, AppTheme.buttonMinHeight),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: PostDeeBalancedWrap(child: Text(_text('สร้างโพสต์ใหม่', 'Create a new post'),
                    textAlign: TextAlign.center)),
              ),
            );
            if (stack) {
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    continueButton,
                    const SizedBox(height: 8),
                    newButton,
                  ]);
            }
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: continueButton),
              const SizedBox(width: 10),
              Expanded(child: newButton),
            ]);
          }),
        ],
      );

  String _nextDraftStep(PublishDraft draft) {
    if (draft.clipGroupId != null) return _text('ตรวจทั้งชุด', 'Review group');
    // Drafts persist fields, not a UI-step index. This is the next required
    // action inferred from those saved fields, not where the user last stopped,
    // in the order Create post asks for them: channels, then the caption.
    if (draft.platformApiValues.isEmpty) return _text('ช่องทาง', 'Channels');
    if (draft.caption.trim().isEmpty || draft.captionNeedsReview) {
      return _text('แคปชั่น', 'Caption');
    }
    return _text('ตรวจทาน', 'Review');
  }

  /// Null while Home's one "could not connect" notice stands in for a
  /// channels card that never loaded.
  Widget? _buildConnections() {
    if (_loadingConnections && !_hasLoadedConnections) {
      return _card(
          child: _loading(
              _text('กำลังตรวจสอบช่องทาง...', 'Checking channels...')));
    }
    if (_connectionsError && !_hasLoadedConnections) {
      if (widget.quietErrors) return null;
      return _card(
          child: _retry(
              _text('ตรวจสอบช่องทางไม่ได้', 'Could not check channels'),
              'home-retry-connections',
              () => unawaited(_loadConnections())));
    }
    return _card(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_connectionsError && !widget.quietErrors) ...[
        _retry(_text('ตรวจสอบช่องทางไม่ได้', 'Could not check channels'),
            'home-retry-connections', () => unawaited(_loadConnections())),
        const SizedBox(height: 8),
      ],
      Row(children: [
        // Connected channels show their logos on a line under the count, so
        // the count keeps the full width on small phones with large text.
        // With no channel yet the count and the button say it all (owner
        // decision 2026-12-01: no lead icon, no repeating sub-line).
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PostDeeBalancedWrap(child: Text(
              _text(
                  'เชื่อมต่อแล้ว ${_connectedPlatforms.length}/$_channelTotal ช่องทาง',
                  'Connected ${_connectedPlatforms.length}/$_channelTotal channels'),
              style: TextStyle(
                  fontSize: AppTheme.fontLabel,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary))),
          if (_connectedPlatforms.isNotEmpty) ...[
            const SizedBox(height: 6),
            _ConnectedLogoRow(platforms: _connectedPlatforms),
          ],
        ])),
        const SizedBox(width: 4),
        PostDeePressFeedback(
            enabled: widget.onOpenConnections != null,
            child: () {
              final label = PostDeeBalancedWrap(child: Text(
                  _connectedPlatforms.isEmpty && !_connectionsError
                      // "เชื่อมต่อ" overflows this row at 320 dp, 2x text.
                      ? _text('เชื่อม', 'Connect')
                      : _text('จัดการ', 'Manage')));
              // A new member's first step is the one filled button.
              return _connectFirst && !_connectionsError
                  ? FilledButton(
                      key: const ValueKey('home-manage-connections'),
                      onPressed: widget.onOpenConnections,
                      child: label)
                  : TextButton(
                      key: const ValueKey('home-manage-connections'),
                      onPressed: widget.onOpenConnections,
                      child: label);
            }()),
      ])
    ]));
  }

  /// Post stats in the connections card's place: the warning bar only when
  /// a channel needs attention, then the stats card or the free teaser.
  List<Widget> _buildStatsArea() {
    final checkFailed =
        _connectionsError && !_hasLoadedConnections && !widget.quietErrors;
    final warning =
        _hasLoadedConnections ? homeChannelWarningFor(_connections) : null;
    return [
      if (warning != null || checkFailed) ...[
        HomeChannelWarningBar(
          warning: warning,
          onOpenConnections: widget.onOpenConnections,
          onRetry: checkFailed ? () => unawaited(_loadConnections()) : null,
          primaryAction: _connectFirst,
        ),
        const SizedBox(height: 12),
      ],
      if (widget.postStats.included)
        HomeStatsCard(
          key: _statsKey,
          isActive: widget.isActive,
          loadSummary: widget.loadPostStatsSummary,
          loadPosts: widget.loadPostStatsPosts,
          onOpenPaywall: widget.onOpenPaywall,
          now: widget.now,
          quietErrors: widget.quietErrors,
          onLoadResult: widget.onLoadResult,
        )
      else
        HomeStatsTeaser(onOpenPaywall: widget.onOpenPaywall),
    ];
  }

  /// The caption names a draft. Without one, a raw camera file name such as
  /// "1000001914.mp4" tells the seller nothing, so the save time does.
  String _draftCardTitle(PublishDraft draft) {
    final title = (_latestDraftTitle ??
            (draft.caption.trim().isEmpty ? draft.videoName : draft.caption))
        .trim();
    if (!draftNeedsSaveTimeTitle(
        title: title,
        hasCaptionTitle: _latestDraftHasCaptionTitle,
        videoName: draft.videoName)) {
      return title;
    }
    final thai = Localizations.localeOf(context).languageCode == 'th';
    final saved = draftSavedAtLabel(_latestDraftSavedAt ?? draft.updatedAt,
        now: (widget.now ?? DateTime.now)(), thai: thai,
        languageCode: postDeeLanguageCode(context));
    return draftSaveTimeTitle(saved,
        isGroup: draft.clipGroupId != null, thai: thai,
        languageCode: postDeeLanguageCode(context));
  }

  String _scheduleLabel(DateTime time) {
    final local = time.toLocal();
    final today = (widget.now ?? DateTime.now)().toLocal();
    final isToday = local.year == today.year &&
        local.month == today.month &&
        local.day == today.day;
    if (!isToday) {
      return postDeeDateTime(local,
          languageCode: Localizations.localeOf(context).languageCode,
          now: today);
    }
    return '${_text('วันนี้', 'Today')} · ${postDeeTime(local)}';
  }

  Widget _buildUpcoming() {
    if (_loadingUpcoming && !_hasLoadedUpcoming) {
      return _card(
          child: _loading(
              _text('กำลังโหลดโพสต์ที่ตั้งเวลาไว้...', 'Loading scheduled posts...')));
    }
    if (_upcomingError && (!_hasLoadedUpcoming || _upcomingPost == null)) {
      return _card(
          child: _retry(
              _text('โหลดโพสต์ที่ตั้งเวลาไว้ไม่สำเร็จ', 'Could not load scheduled posts'),
              'home-retry-upcoming',
              () => unawaited(_loadUpcoming())));
    }
    final row = _upcomingRow;
    if (row == null) return const SizedBox.shrink();
    final post = row.display;
    final content =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (_upcomingError && !widget.quietErrors) ...[
        _retry(_text('โหลดโพสต์ที่ตั้งเวลาไว้ไม่สำเร็จ', 'Could not load scheduled posts'),
            'home-retry-upcoming', () => unawaited(_loadUpcoming())),
        const SizedBox(height: 8),
      ],
      // Owner decision 2026-12-01: no decorative icon before the title.
      Row(children: [
        Expanded(
            child: PostDeeBalancedWrap(child: Text(_text('โพสต์ที่จะส่งถัดไป', 'Next scheduled post'),
                style: TextStyle(
                    fontSize: AppTheme.fontBody,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary)))),
        PostDeePressFeedback(
            enabled: widget.onOpenCalendar != null,
            child: TextButton(
                key: const ValueKey('home-open-calendar'),
                onPressed: widget.onOpenCalendar,
                child: PostDeeBalancedWrap(child: Text(_text('ดูปฏิทิน', 'Calendar'))))),
      ]),
      PostDeeBalancedWrap(child: Text(_scheduleLabel(post.scheduledAt!),
          style: TextStyle(
              fontSize: AppTheme.fontLabel,
              fontWeight: FontWeight.w700,
              color: AppTheme.accentCyanInk))),
      const SizedBox(height: 6),
      PostDeeBalancedWrap(child: Text(
          post.caption.trim().isEmpty
              ? _text('โพสต์ของคุณ', 'Your post')
              : post.caption.trim(),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              fontSize: AppTheme.fontBody,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary))),
      const SizedBox(height: 5),
      PostDeeBalancedWrap(child: Text(
          post.platforms
              .map((value) =>
                  SocialPlatform.values
                      .where((platform) => platform.apiValue == value)
                      .firstOrNull
                      ?.label ??
                  value)
              .join(' · '),
          style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary))),
    ]);
    final openPost = widget.onOpenPost;
    if (openPost == null) return _card(child: content);
    // The whole card opens the post's details: its clip and caption, caption
    // edits and posting now (launch audit 2026-12-08, B13). The calendar
    // button inside keeps its own tap.
    return PostDeePressFeedback(
      child: Material(
        key: const ValueKey('home-upcoming-post'),
        color: AppTheme.glass,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          side: BorderSide(color: AppTheme.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          // Posts sent together ask which channel to open first.
          onTap: () async {
            final chosen = await pickPostFromSendGroup(context, row);
            if (chosen != null && mounted) openPost(chosen);
          },
          child: Padding(padding: const EdgeInsets.all(16), child: content),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_ownerUserId == null) {
      return _card(
          child: Text(
              _text('เข้าสู่ระบบเพื่อดูโพสต์ของคุณ', 'Sign in to see your posts'),
              style: TextStyle(color: AppTheme.textSecondary)));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _HomeHeroTransition(
        key: ValueKey('home-hero-owner-$_ownerGeneration'),
        enabled: widget.isActive,
        child: KeyedSubtree(
          key: ValueKey(_hasLoadedDrafts
              ? 'loaded-${_latestDraft?.id ?? 'new'}'
              : _draftError
                  ? 'error'
                  : 'loading'),
          child: _buildHero(),
        ),
      ),
      if (widget.postStats.enabled) ...[
        const SizedBox(height: 12),
        ..._buildStatsArea(),
      ] else if (_buildConnections() case final connections?) ...[
        const SizedBox(height: 12),
        connections,
      ],
      if ((!_hasLoadedUpcoming && _loadingUpcoming) ||
          (_upcomingError && !widget.quietErrors) ||
          _upcomingPost != null) ...[
        const SizedBox(height: 12),
        _buildUpcoming(),
      ],
    ]);
  }
}

/// Only the current card stays mounted, so a fading draft cannot leave old
/// buttons or semantics behind after the data changes.
class _HomeHeroTransition extends StatefulWidget {
  const _HomeHeroTransition({
    super.key,
    required this.enabled,
    required this.child,
  });

  final bool enabled;
  final Widget child;

  @override
  State<_HomeHeroTransition> createState() => _HomeHeroTransitionState();
}

class _HomeHeroTransitionState extends State<_HomeHeroTransition>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  bool _resumed = true;
  bool _tickerEnabled = true;
  bool _reduceMotion = false;

  bool get _allowed =>
      widget.enabled && _resumed && _tickerEnabled && !_reduceMotion;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _heroFadeDuration,
      value: 1,
    );
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _resumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _finishIfBlocked();
  }

  @override
  void didUpdateWidget(covariant _HomeHeroTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_allowed) {
      _finishIfBlocked();
    } else if (oldWidget.child.key != widget.child.key) {
      _controller.forward(from: 0);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _finishIfBlocked();
  }

  void _finishIfBlocked() {
    if (_allowed) return;
    _controller.stop();
    _controller.value = 1;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        builder: (context, child) => Opacity(
          key: const ValueKey('home-hero-content-opacity'),
          opacity: Curves.easeOutCubic.transform(_controller.value),
          child: child,
        ),
        child: widget.child,
      );
}

/// The connected channels as one row of small logos under the count. They
/// sit side by side, not overlapping: a platform logo is recognised by its
/// whole shape, and an overlap hid half of the TikTok mark.
class _ConnectedLogoRow extends StatelessWidget {
  const _ConnectedLogoRow({required this.platforms});

  final List<SocialPlatform> platforms;

  static const _logoSize = 16.0;
  static const _gap = 4.0;

  @override
  Widget build(BuildContext context) {
    final shown = platforms.take(connectablePlatforms.length).toList();
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < shown.length; i++) ...[
        if (i > 0) const SizedBox(width: _gap),
        Semantics(
          label: shown[i].label,
          child: SocialPlatformLogo(platform: shown[i], size: _logoSize),
        ),
      ],
    ]);
  }
}
