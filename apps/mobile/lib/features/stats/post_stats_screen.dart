import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_account_choice_sheet.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_logo.dart';
import '../posts/post_detail_screen.dart' show PostDetailReader;
import '../posts/posts_screen.dart' show PostDetailLoaderScreen;
import '../shared/post_video_thumbnail.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_skeleton.dart';
import 'post_stats_parts.dart';

/// [accountSet] null reads every account set together.
typedef PostStatsSummaryLoader = Future<PostStatsSummaryResult> Function(
    PostStatsRange range,
    [int? accountSet]);
typedef PostStatsPostsLoader = Future<PostStatsPostsResult> Function(
    PostStatsRange range,
    [int? accountSet]);
typedef PostStatsConnectionsLoader = Future<List<SocialConnectionResult>>
    Function();

/// Post stats (paid plans, 2026-12-01): 7 or 30 days, the totals, the
/// numbers per app and the member's posts ranked by views. Opened from the
/// Home stats card's "ดูทั้งหมด".
///
/// With two or more account sets (2026-12-02) it starts on every account
/// together, the number Home shows. Above the range switch, "ดูยอดของบัญชี"
/// lists every choice as a button ("ทุกบัญชี", then each account by name) so
/// a new member sees at once that one account can be shown on its own; a
/// tap shows that account only. While it shows every account, each post
/// names its account.
class PostStatsScreen extends StatefulWidget {
  const PostStatsScreen({
    super.key,
    this.loadSummary,
    this.loadPosts,
    this.loadSocialConnections,
    this.initialRange = PostStatsRange.sevenDays,
    this.onOpenPaywall,
    this.loadPost,
  });

  /// Test seams; null reads the API.
  final PostStatsSummaryLoader? loadSummary;
  final PostStatsPostsLoader? loadPosts;

  /// The account sets. Null reads the API when the stats come from the API
  /// too; with stats seams and no connections seam nothing is read.
  final PostStatsConnectionsLoader? loadSocialConnections;
  final PostStatsRange initialRange;

  /// Shown as "ดูแพ็กเกจ" when the plan no longer includes stats.
  final VoidCallback? onOpenPaywall;

  /// Reads a tapped post for its details; null reads the API.
  final PostDetailReader? loadPost;

  @override
  State<PostStatsScreen> createState() => _PostStatsScreenState();
}

class _PostStatsScreenState extends State<PostStatsScreen> {
  PostDeeApiClient? _client;
  late PostStatsRange _range = widget.initialRange;
  var _generation = 0;
  bool _loading = true;
  bool _failed = false;
  PostStatsSummaryResult? _summary;
  PostStatsPostsResult? _posts;

  /// The member's account sets, kept only when there are two or more.
  SocialConnectionList? _accountSets;

  /// Whether the account sets were read once. A failed read (for example
  /// offline) is tried again on refresh, so the choice comes back without
  /// leaving the screen (outside review 2026-12-10).
  bool _accountSetsRead = false;

  /// The account set on screen; null shows every set together.
  int? _accountSet;

  /// The server answered a chosen set with every set's numbers (it predates
  /// `accountSet`), so the screen stays on every account.
  bool _accountChoiceUnsupported = false;

  /// The range buttons: the server's `ranges` once a summary arrived (90
  /// days since 2026-12-02); until then, and from an older server, 7 and 30.
  List<PostStatsRange> _offeredRanges = PostStatsSummaryResult.defaultRanges;

  PostDeeApiClient get _api => _client ??= PostDeeApiClient();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(_loadAccountSets());
  }

  String _text(String thai, String english) =>
      postDeeText(context, thai, english);

  PostStatsConnectionsLoader? get _connectionsLoader =>
      widget.loadSocialConnections ??
      (widget.loadSummary == null && widget.loadPosts == null
          ? _api.listSocialConnections
          : null);

  /// Best effort: without the sets the screen shows every account together
  /// with no choice and no error of its own.
  Future<void> _loadAccountSets() async {
    final loader = _connectionsLoader;
    if (loader == null) return;
    try {
      final sets = socialAccountSetsOf(await loader());
      if (!mounted) return;
      _accountSetsRead = true;
      if (sets == null || sets.accountSets.length < 2) return;
      setState(() => _accountSets = sets);
    } catch (_) {
      // Keeps every account together.
    }
  }

  /// Pull to refresh and "try again": the numbers, and the account sets
  /// while they were never read.
  Future<void> _refresh() => Future.wait<void>([
        _load(),
        if (!_accountSetsRead) _loadAccountSets(),
      ]);

  SocialConnectionList? get _shownAccountSets =>
      _accountChoiceUnsupported ? null : _accountSets;

  Future<void> _load() async {
    final generation = ++_generation;
    final range = _range;
    final accountSet = _accountSet;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final results = await Future.wait<Object>([
        (widget.loadSummary ?? _api.loadPostStatsSummary)(range, accountSet),
        (widget.loadPosts ?? _api.loadPostStatsPosts)(range, accountSet),
      ]);
      if (!mounted || generation != _generation) return;
      final summary = results[0] as PostStatsSummaryResult;
      final posts = results[1] as PostStatsPostsResult;
      // An answer that does not name the chosen set holds every set's
      // numbers; never show them under one account's name.
      final ignored = accountSet != null &&
          summary.available &&
          posts.available &&
          (summary.accountSet != accountSet || posts.accountSet != accountSet);
      setState(() {
        _summary = summary;
        _posts = posts;
        _loading = false;
        if (summary.available) _offeredRanges = summary.ranges;
        if (ignored) {
          _accountSet = null;
          _accountChoiceUnsupported = true;
        }
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  void _selectRange(PostStatsRange range) {
    if (range == _range) return;
    setState(() {
      _range = range;
      _summary = null;
      _posts = null;
    });
    unawaited(_load());
  }

  /// [setNumber] null shows every account together.
  void _selectAccountSet(int? setNumber) {
    if (setNumber == _accountSet) return;
    setState(() {
      _accountSet = setNumber;
      _summary = null;
      _posts = null;
    });
    unawaited(_load());
  }

  /// "ดูยอดของบัญชี" over one button per choice, side by side like the range
  /// switch: "ทุกบัญชี" (key `post-stats-account-set-all`), then each set by
  /// name (`post-stats-account-set-<number>`). Owner decision 2026-12-02:
  /// every choice in sight instead of a "เปลี่ยน" sheet, so a new member
  /// knows the accounts can be shown one by one. Many sets scroll sideways.
  Widget _accountSetChoices(SocialConnectionList sets) => Column(
        key: const ValueKey('post-stats-account-sets'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PostDeeBalancedWrap(child: Text(_text('ดูยอดของบัญชี', 'Show stats for'),
              style: AppTheme.labelText)),
          const SizedBox(height: AppTheme.spaceXs),
          SingleChildScrollView(
            key: const ValueKey('post-stats-account-set-scroll'),
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              _accountSetChip(
                key: const ValueKey('post-stats-account-set-all'),
                label: allAccountSetsText(context),
                selected: _accountSet == null,
                onSelected: () => _selectAccountSet(null),
              ),
              for (final set in sets.accountSets) ...[
                const SizedBox(width: AppTheme.spaceSm),
                _accountSetChip(
                  key: ValueKey('post-stats-account-set-${set.setNumber}'),
                  label: socialAccountSetLabel(context, set),
                  selected: _accountSet == set.setNumber,
                  onSelected: () => _selectAccountSet(set.setNumber),
                ),
              ],
            ]),
          ),
        ],
      );

  /// One account button; a long account name ends in "…".
  Widget _accountSetChip({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onSelected,
  }) =>
      PostDeePressFeedback(
        child: ChoiceChip(
          key: key,
          label: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 200),
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          selected: selected,
          showCheckmark: false,
          onSelected: (_) => onSelected(),
        ),
      );

  /// The account a post went to, while every account is on screen; a post
  /// stored without a set belongs to the primary set, as on the calendar.
  /// Null when one account is on screen, or when no post names its set (a
  /// server before `accountSet`).
  String? _postAccountName(PostStatsPostResult post, bool namesSets) {
    final sets = _shownAccountSets;
    if (sets == null || _accountSet != null || !namesSets) return null;
    final number = post.accountSet ??
        sets.primarySet?.setNumber ??
        sets.accountSets.first.setNumber;
    return socialAccountSetLabel(
        context, sets.setNumbered(number) ?? SocialAccountSet(setNumber: number));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_text('สถิติโพสต์', 'Post stats'))),
      body: DecoratedBox(
        decoration: AppTheme.screenBackground,
        child: SafeArea(
          top: false,
          child: RefreshIndicator(
            color: AppTheme.accent,
            onRefresh: _refresh,
            child: ListView(
              key: const ValueKey('post-stats-list'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: AppTheme.screenPadding,
              children: [
                if (_shownAccountSets case final sets?) ...[
                  _accountSetChoices(sets),
                  const SizedBox(height: AppTheme.spaceMd),
                ],
                _rangeSwitch(),
                const SizedBox(height: AppTheme.spaceMd),
                ..._body(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _rangeSwitch() => Wrap(
        key: const ValueKey('post-stats-range-switch'),
        spacing: AppTheme.spaceSm,
        runSpacing: AppTheme.spaceXs,
        children: [
          for (final range in PostStatsRange.values)
            if (range == _range || _offeredRanges.contains(range))
              PostDeePressFeedback(
                  child: ChoiceChip(
                key: ValueKey('post-stats-range-${range.apiValue}'),
                label: Text(switch (range) {
                  PostStatsRange.sevenDays => _text('7 วัน', '7 days'),
                  PostStatsRange.thirtyDays => _text('30 วัน', '30 days'),
                  PostStatsRange.ninetyDays => _text('90 วัน', '90 days'),
                }),
                selected: _range == range,
                showCheckmark: false,
                onSelected: (_) => _selectRange(range),
              )),
        ],
      );

  List<Widget> _body() {
    final summary = _summary;
    final posts = _posts;
    if (_loading && (summary == null || posts == null)) {
      return [_skeleton()];
    }
    if (_failed && (summary == null || posts == null)) {
      return [
        PostDeeNotice(
          key: const ValueKey('post-stats-error'),
          message: _text('โหลดสถิติโพสต์ไม่สำเร็จ', 'Could not load post stats'),
          actionLabel: _text('ลองใหม่', 'Try again'),
          onAction: () => unawaited(_refresh()),
        ),
      ];
    }
    if (summary == null || posts == null) return const [];
    final reason = summary.unavailableReason ?? posts.unavailableReason;
    if (reason != null) {
      final paid = reason == PostStatsUnavailableReason.paidPlanRequired;
      return [
        PostDeeNotice(
          key: const ValueKey('post-stats-unavailable'),
          icon: Icons.lock_outline_rounded,
          color: AppTheme.accentCyanInk,
          message: paid
              ? _text('สถิติโพสต์มีในแพ็กเกจที่ชำระเงิน',
                  'Post stats come with paid plans')
              : _text('สถิติโพสต์ยังไม่เปิดให้ใช้',
                  'Post stats are not available yet'),
          actionLabel: paid && widget.onOpenPaywall != null
              ? _text('ดูแพ็กเกจ', 'See plans')
              : null,
          onAction: paid ? widget.onOpenPaywall : null,
        ),
      ];
    }
    return [
      if (_failed) ...[
        PostDeeNotice(
          message: _text('โหลดสถิติโพสต์ไม่สำเร็จ', 'Could not load post stats'),
          actionLabel: _text('ลองใหม่', 'Try again'),
          onAction: () => unawaited(_refresh()),
        ),
        const SizedBox(height: AppTheme.spaceMd),
      ],
      _totalsCard(summary),
      const SizedBox(height: AppTheme.spaceSm),
      const PostStatsSourceNote(key: ValueKey('post-stats-source-note')),
      if (summary.range == PostStatsRange.ninetyDays) ...[
        const SizedBox(height: AppTheme.spaceXs),
        const PostStatsFirstMonthNote(
            key: ValueKey('post-stats-first-month-note')),
      ],
      if (summary.platforms.isNotEmpty) ...[
        const SizedBox(height: AppTheme.spaceXl),
        PostDeeBalancedWrap(child: Text(_text('แยกตามแอป', 'By app'), style: AppTheme.sectionTitle)),
        const SizedBox(height: AppTheme.spaceSm),
        _card(
          key: const ValueKey('post-stats-platforms'),
          children: [
            for (final platform in summary.platforms) _platformRow(platform),
          ],
        ),
      ],
      const SizedBox(height: AppTheme.spaceSm),
      PostDeeNotice(
        key: const ValueKey('post-stats-count-note'),
        subtle: true,
        icon: Icons.info_outline,
        message: _text('แต่ละแอปนับยอดวิวไม่เหมือนกัน',
            'Each app counts views in its own way'),
      ),
      const SizedBox(height: AppTheme.spaceXl),
      PostDeeBalancedWrap(child: Text(_text('โพสต์ที่มียอดวิวสูงสุด', 'Top posts by views'),
          style: AppTheme.sectionTitle)),
      const SizedBox(height: AppTheme.spaceSm),
      if (posts.posts.isEmpty)
        PostDeeBalancedWrap(child: Text(
            keepWordsTogether(_text('ยังไม่มีโพสต์ที่มีสถิติในช่วงนี้',
                'No posts with stats in this period yet')),
            key: const ValueKey('post-stats-posts-empty'),
            style: AppTheme.labelText))
      else
        _card(
          key: const ValueKey('post-stats-posts'),
          padChildren: false,
          children: [
            for (final (index, post) in posts.posts.indexed)
              _postRow(
                  index + 1,
                  post,
                  _postAccountName(post,
                      posts.posts.any((entry) => entry.accountSet != null))),
          ],
        ),
    ];
  }

  /// [padChildren] false: each child brings its own padding, so a tappable
  /// row's press colour fills the row up to the card's rounded edge.
  Widget _card({
    required Key key,
    required List<Widget> children,
    bool padChildren = true,
  }) {
    final column =
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (index, child) in children.indexed) ...[
        if (index > 0) Divider(height: 1, color: AppTheme.border),
        if (padChildren)
          Padding(padding: const EdgeInsets.all(AppTheme.spaceLg), child: child)
        else
          child,
      ],
    ]);
    return Container(
      key: key,
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppTheme.border),
      ),
      child: padChildren
          ? column
          : ClipRRect(
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              child: column),
    );
  }

  Widget _totalsCard(PostStatsSummaryResult summary) {
    final code = postDeeLanguageCode(context);
    final label = switch (summary.range) {
      PostStatsRange.sevenDays =>
        _text('ยอดวิว 7 วันล่าสุด', 'Views in the last 7 days'),
      PostStatsRange.thirtyDays =>
        _text('ยอดวิว 30 วันล่าสุด', 'Views in the last 30 days'),
      PostStatsRange.ninetyDays =>
        _text('ยอดวิว 90 วันล่าสุด', 'Views in the last 90 days'),
    };
    final views = formatPostStatsCount(summary.totals.views, code);
    return _card(key: const ValueKey('post-stats-totals'), children: [
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PostDeeBalancedWrap(child: Text(label, style: AppTheme.labelText)),
        const SizedBox(height: AppTheme.spaceXs),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppTheme.spaceSm,
          runSpacing: AppTheme.spaceXs,
          children: [
            Semantics(
              label: '$label $views',
              child: ExcludeSemantics(
                child: PostDeeBalancedWrap(child: Text(views,
                    key: const ValueKey('post-stats-total-views'),
                    style: AppTheme.screenTitle)),
              ),
            ),
            PostStatsChangeBadge(
                change: summary.change[PostStatsMetric.views]),
          ],
        ),
        const SizedBox(height: AppTheme.spaceMd),
        PostStatsMetricRow(
          totals: summary.totals,
          metrics: const [
            PostStatsMetric.likes,
            PostStatsMetric.comments,
            PostStatsMetric.shares,
          ],
        ),
      ]),
    ]);
  }

  SocialPlatform? _platformFor(String value) =>
      SocialPlatform.values.where((p) => p.apiValue == value).firstOrNull;

  Widget _platformRow(PostStatsPlatformTotals totals) {
    final platform = _platformFor(totals.platform);
    return Column(
      key: ValueKey('post-stats-platform-${totals.platform}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          if (platform != null) ...[
            SocialPlatformLogo(platform: platform, size: 24),
            const SizedBox(width: AppTheme.spaceSm),
          ],
          Expanded(
            child: PostDeeBalancedWrap(child: Text(platform?.label ?? totals.platform,
                style: AppTheme.bodyStrong)),
          ),
        ]),
        const SizedBox(height: AppTheme.spaceSm),
        PostStatsMetricRow(
            totals: totals.totals, unavailable: totals.unavailable),
      ],
    );
  }

  /// Opens the post's details, read by its id like a notification's post.
  void _openPost(String postId) {
    unawaited(Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) =>
          PostDetailLoaderScreen(postId: postId, loadPost: widget.loadPost),
    )));
  }

  /// One ranked post (2026-12-02): rank, the post's small server still (a
  /// quiet placeholder without one), the caption and its numbers. A tap
  /// opens the post's details. [accountName]: the account the post went to,
  /// shown under the caption while every account is on screen.
  Widget _postRow(int rank, PostStatsPostResult post, String? accountName) {
    final caption = post.captionPreview.trim();
    final platforms =
        post.platforms.map((entry) => _platformFor(entry.platform)).nonNulls;
    return Semantics(
      button: true,
      child: PostDeePressFeedback(
        child: InkWell(
          key: ValueKey('post-stats-post-${post.postId}'),
          onTap: () => _openPost(post.postId),
          child: Padding(
            padding: const EdgeInsets.all(AppTheme.spaceLg),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 24,
                  child: PostDeeBalancedWrap(child: Text('$rank',
                      style: AppTheme.bodyStrong
                          .copyWith(color: AppTheme.textMuted))),
                ),
                const SizedBox(width: AppTheme.spaceSm),
                // The numbers sit under the still and the caption, so all
                // four keep one line on a narrow phone.
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _postStill(post),
                          const SizedBox(width: AppTheme.spaceMd),
                          Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // The caption is the member's own text:
                                  // never translated.
                                  PostDeeBalancedWrap(child: Text(
                                      caption.isEmpty
                                          ? _text('โพสต์ของคุณ', 'Your post')
                                          : caption,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTheme.bodyStrong)),
                                  if (accountName != null)
                                    Text(accountName,
                                        key: ValueKey(
                                            'post-stats-post-account-${post.postId}'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTheme.captionText),
                                  if (platforms.isNotEmpty) ...[
                                    const SizedBox(height: AppTheme.spaceXs),
                                    Wrap(spacing: AppTheme.spaceXs, children: [
                                      for (final platform in platforms)
                                        Semantics(
                                          label: platform.label,
                                          child: SocialPlatformLogo(
                                              platform: platform, size: 16),
                                        ),
                                    ]),
                                  ],
                                ]),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppTheme.spaceSm),
                      PostStatsMetricRow(
                          totals: post.totals,
                          unavailable: _unavailableFor(post)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The post's small server still; the stats list sends no cover or clip
  /// link, so a post without a still shows a quiet placeholder.
  Widget _postStill(PostStatsPostResult post) => ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        child: SizedBox(
          width: 48,
          height: 48,
          child: PostVideoThumbnail(
            postId: post.postId,
            thumbnailUrl: post.thumbnailUrl,
            coverUrl: null,
            videoUrl: null,
            frameTimeMs: null,
            isActive: true,
            createController: null,
            keyPrefix: 'post-stats-still',
          ),
        ),
      );

  /// A number is "—" for a post only when none of its platforms reports it.
  Set<PostStatsMetric> _unavailableFor(PostStatsPostResult post) {
    if (post.platforms.isEmpty) return const {};
    return {
      for (final metric in PostStatsMetric.values)
        if (post.platforms.every((entry) => entry.unavailable.contains(metric)))
          metric,
    };
  }

  Widget _skeleton() => PostDeeSkeletonRegion(
        key: const ValueKey('post-stats-loading'),
        label: _text('กำลังโหลดสถิติโพสต์...', 'Loading post stats...'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const PostDeeSkeleton(height: 132, radius: AppTheme.cardRadius),
          const SizedBox(height: AppTheme.spaceXl),
          PostDeeSkeletonLine(style: AppTheme.sectionTitle, width: 120),
          const SizedBox(height: AppTheme.spaceSm),
          const PostDeeSkeleton(height: 180, radius: AppTheme.cardRadius),
        ]),
      );
}
