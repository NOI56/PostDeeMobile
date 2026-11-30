import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_skeleton.dart';
import 'post_stats_parts.dart';

typedef PostStatsSummaryLoader = Future<PostStatsSummaryResult> Function(
    PostStatsRange range);
typedef PostStatsPostsLoader = Future<PostStatsPostsResult> Function(
    PostStatsRange range);

/// Post stats (paid plans, 2026-12-01): 7 or 30 days, the totals, the
/// numbers per app and the member's posts ranked by views. Opened from the
/// Home stats card's "ดูทั้งหมด".
class PostStatsScreen extends StatefulWidget {
  const PostStatsScreen({
    super.key,
    this.loadSummary,
    this.loadPosts,
    this.initialRange = PostStatsRange.sevenDays,
    this.onOpenPaywall,
  });

  /// Test seams; null reads the API.
  final PostStatsSummaryLoader? loadSummary;
  final PostStatsPostsLoader? loadPosts;
  final PostStatsRange initialRange;

  /// Shown as "ดูแพ็กเกจ" when the plan no longer includes stats.
  final VoidCallback? onOpenPaywall;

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

  PostDeeApiClient get _api => _client ??= PostDeeApiClient();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  String _text(String thai, String english) =>
      postDeeText(context, thai, english);

  Future<void> _load() async {
    final generation = ++_generation;
    final range = _range;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final results = await Future.wait<Object>([
        (widget.loadSummary ?? _api.loadPostStatsSummary)(range),
        (widget.loadPosts ?? _api.loadPostStatsPosts)(range),
      ]);
      if (!mounted || generation != _generation) return;
      setState(() {
        _summary = results[0] as PostStatsSummaryResult;
        _posts = results[1] as PostStatsPostsResult;
        _loading = false;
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
            onRefresh: _load,
            child: ListView(
              key: const ValueKey('post-stats-list'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: AppTheme.screenPadding,
              children: [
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
            PostDeePressFeedback(
                child: ChoiceChip(
              key: ValueKey('post-stats-range-${range.apiValue}'),
              label: Text(range == PostStatsRange.sevenDays
                  ? _text('7 วัน', '7 days')
                  : _text('30 วัน', '30 days')),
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
          actionLabel: _text('ลองใหม่', 'Retry'),
          onAction: () => unawaited(_load()),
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
          actionLabel: _text('ลองใหม่', 'Retry'),
          onAction: () => unawaited(_load()),
        ),
        const SizedBox(height: AppTheme.spaceMd),
      ],
      _totalsCard(summary),
      if (summary.platforms.isNotEmpty) ...[
        const SizedBox(height: AppTheme.spaceXl),
        Text(_text('แยกตามแอป', 'By app'), style: AppTheme.sectionTitle),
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
      Text(_text('โพสต์ยอดวิวสูงสุด', 'Top posts by views'),
          style: AppTheme.sectionTitle),
      const SizedBox(height: AppTheme.spaceSm),
      if (posts.posts.isEmpty)
        Text(
            keepWordsTogether(_text('ยังไม่มีโพสต์ที่มีสถิติในช่วงนี้',
                'No posts with stats in this period yet')),
            key: const ValueKey('post-stats-posts-empty'),
            style: AppTheme.labelText)
      else
        _card(
          key: const ValueKey('post-stats-posts'),
          children: [
            for (final (index, post) in posts.posts.indexed)
              _postRow(index + 1, post),
          ],
        ),
    ];
  }

  Widget _card({required Key key, required List<Widget> children}) =>
      Container(
        key: key,
        decoration: BoxDecoration(
          color: AppTheme.glass,
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (index, child) in children.indexed) ...[
            if (index > 0) Divider(height: 1, color: AppTheme.border),
            Padding(
                padding: const EdgeInsets.all(AppTheme.spaceLg), child: child),
          ],
        ]),
      );

  Widget _totalsCard(PostStatsSummaryResult summary) {
    final code = postDeeLanguageCode(context);
    final label = summary.range == PostStatsRange.thirtyDays
        ? _text('ยอดวิว 30 วันล่าสุด', 'Views in the last 30 days')
        : _text('ยอดวิว 7 วันล่าสุด', 'Views in the last 7 days');
    final views = formatPostStatsCount(summary.totals.views, code);
    return _card(key: const ValueKey('post-stats-totals'), children: [
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: AppTheme.labelText),
        const SizedBox(height: AppTheme.spaceXs),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppTheme.spaceSm,
          runSpacing: AppTheme.spaceXs,
          children: [
            Semantics(
              label: '$label $views',
              child: ExcludeSemantics(
                child: Text(views,
                    key: const ValueKey('post-stats-total-views'),
                    style: AppTheme.screenTitle),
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
            child: Text(platform?.label ?? totals.platform,
                style: AppTheme.bodyStrong),
          ),
        ]),
        const SizedBox(height: AppTheme.spaceSm),
        PostStatsMetricRow(
            totals: totals.totals, unavailable: totals.unavailable),
      ],
    );
  }

  Widget _postRow(int rank, PostStatsPostResult post) {
    final caption = post.captionPreview.trim();
    final platforms =
        post.platforms.map((entry) => _platformFor(entry.platform)).nonNulls;
    return Row(
      key: ValueKey('post-stats-post-${post.postId}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 24,
          child: Text('$rank',
              style: AppTheme.bodyStrong.copyWith(color: AppTheme.textMuted)),
        ),
        const SizedBox(width: AppTheme.spaceSm),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // The caption is the member's own text: never translated.
            Text(caption.isEmpty ? _text('โพสต์ของคุณ', 'Your post') : caption,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.bodyStrong),
            if (platforms.isNotEmpty) ...[
              const SizedBox(height: AppTheme.spaceXs),
              Wrap(spacing: AppTheme.spaceXs, children: [
                for (final platform in platforms)
                  Semantics(
                    label: platform.label,
                    child: SocialPlatformLogo(platform: platform, size: 16),
                  ),
              ]),
            ],
            const SizedBox(height: AppTheme.spaceSm),
            PostStatsMetricRow(
                totals: post.totals, unavailable: _unavailableFor(post)),
          ]),
        ),
      ],
    );
  }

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
