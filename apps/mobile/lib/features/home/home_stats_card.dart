import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_skeleton.dart';
import '../stats/post_stats_parts.dart';
import '../stats/post_stats_screen.dart';

export '../stats/post_stats_screen.dart'
    show PostStatsPostsLoader, PostStatsSummaryLoader;

BoxDecoration get _cardDecoration => BoxDecoration(
      color: AppTheme.glass,
      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      border: Border.all(color: AppTheme.border),
    );

/// Home's post stats card, design B (owner decision 2026-12-01): views of
/// the last 7 days as one large number with a change badge, one bar per day
/// (today darker) with the weekday under it, then likes, comments and
/// shares. "ดูทั้งหมด" opens [PostStatsScreen]. Shown only while
/// `subscription.postStats` is enabled and included; it loads its own
/// numbers, and Home's refresh calls [HomeStatsCardState.refresh].
class HomeStatsCard extends StatefulWidget {
  const HomeStatsCard({
    super.key,
    this.isActive = true,
    this.loadSummary,
    this.loadPosts,
    this.onOpenPaywall,
  });

  final bool isActive;

  /// Test seams; null reads the API.
  final PostStatsSummaryLoader? loadSummary;
  final PostStatsPostsLoader? loadPosts;

  /// Opens the plans; used when the server says the plan no longer includes
  /// stats.
  final VoidCallback? onOpenPaywall;

  @override
  State<HomeStatsCard> createState() => HomeStatsCardState();
}

class HomeStatsCardState extends State<HomeStatsCard> {
  PostDeeApiClient? _client;
  PostStatsSummaryResult? _summary;
  bool _loading = true;
  bool _failed = false;
  Future<bool>? _active;
  var _generation = 0;

  @override
  void initState() {
    super.initState();
    unawaited(refresh());
  }

  /// Reads the summary again; calls during a read share it. Completes with
  /// whether the read succeeded.
  Future<bool> refresh() => _active ??= _load().whenComplete(() {
        _active = null;
      });

  Future<bool> _load() async {
    final generation = ++_generation;
    // The first read starts in initState, where the state already says
    // "loading" and setState is not allowed.
    if (mounted && (!_loading || _failed)) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      final loader = widget.loadSummary ??
          (_client ??= PostDeeApiClient()).loadPostStatsSummary;
      final summary = await loader(PostStatsRange.sevenDays);
      if (!mounted || generation != _generation) return false;
      setState(() {
        _summary = summary;
        _loading = false;
      });
      return true;
    } catch (_) {
      if (!mounted || generation != _generation) return false;
      setState(() {
        _failed = true;
        _loading = false;
      });
      return false;
    }
  }

  String _text(String thai, String english) =>
      postDeeText(context, thai, english);

  void _openStats() {
    unawaited(Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (context) => PostStatsScreen(
        loadSummary: widget.loadSummary,
        loadPosts: widget.loadPosts,
        onOpenPaywall: widget.onOpenPaywall,
      ),
    )));
  }

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    if (summary == null) {
      if (_failed) {
        return _card(key: 'home-stats-error', children: [_retryRow()]);
      }
      return _skeleton();
    }
    switch (summary.unavailableReason) {
      case null:
        break;
      case PostStatsUnavailableReason.paidPlanRequired:
        // The plan changed since the billing status was read.
        return HomeStatsTeaser(onOpenPaywall: widget.onOpenPaywall);
      case PostStatsUnavailableReason.notEnabled:
      case PostStatsUnavailableReason.other:
        return const SizedBox.shrink(key: ValueKey('home-stats-off'));
    }
    final label = _text('ยอดวิว 7 วันล่าสุด', 'Views in the last 7 days');
    if (summary.isEmpty) {
      return _card(key: 'home-stats-empty', children: [
        if (_failed) ...[_retryRow(), const SizedBox(height: AppTheme.spaceSm)],
        PostDeeBalancedWrap(child: Text(label, style: AppTheme.labelText)),
        const SizedBox(height: AppTheme.spaceSm),
        // Owner decision 2026-12-01: text only, no decorative chart icon.
        PostDeeBalancedWrap(child: Text(
            keepWordsTogether(_text(
                'โพสต์แรกผ่าน PostDee แล้วตัวเลขจะขึ้นที่นี่',
                'Post through PostDee and your numbers will show up here')),
            style: AppTheme.labelText.copyWith(color: AppTheme.textPrimary))),
      ]);
    }
    final code = postDeeLanguageCode(context);
    final views = formatPostStatsCount(summary.totals.views, code);
    return _card(key: 'home-stats-card', children: [
      if (_failed) ...[_retryRow(), const SizedBox(height: AppTheme.spaceSm)],
      LayoutBuilder(builder: (context, constraints) {
        final title = Text(label,
            style: AppTheme.labelText.copyWith(fontWeight: FontWeight.w600));
        final viewAll = PostDeePressFeedback(
          child: TextButton(
            key: const ValueKey('home-stats-view-all'),
            onPressed: _openStats,
            child: PostDeeBalancedWrap(child: Text(_text('ดูทั้งหมด', 'View all'))),
          ),
        );
        // Large text or a narrow phone: the link moves under the label.
        if (constraints.maxWidth < 280 ||
            MediaQuery.textScalerOf(context).scale(14) > 18) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [title, viewAll]);
        }
        return Row(children: [Expanded(child: title), viewAll]);
      }),
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppTheme.spaceSm,
        runSpacing: AppTheme.spaceXs,
        children: [
          Semantics(
            label: '$label $views',
            child: ExcludeSemantics(
              child: PostDeeBalancedWrap(child: Text(views,
                  key: const ValueKey('home-stats-views'),
                  style: AppTheme.screenTitle)),
            ),
          ),
          PostStatsChangeBadge(change: summary.change[PostStatsMetric.views]),
        ],
      ),
      const SizedBox(height: AppTheme.spaceMd),
      _HomeStatsBars(days: summary.days, languageCode: code),
      const SizedBox(height: AppTheme.spaceMd),
      Divider(height: 1, color: AppTheme.border),
      const SizedBox(height: AppTheme.spaceMd),
      PostStatsMetricRow(
        totals: summary.totals,
        metrics: const [
          PostStatsMetric.likes,
          PostStatsMetric.comments,
          PostStatsMetric.shares,
        ],
      ),
      // Owner decision 2026-12-02: what the numbers count instead of the
      // last-updated time.
      const SizedBox(height: AppTheme.spaceSm),
      const PostStatsSourceNote(key: ValueKey('home-stats-note')),
    ]);
  }

  Widget _retryRow() => LayoutBuilder(builder: (context, constraints) {
        final text = PostDeeBalancedWrap(child: Text(
            _text('โหลดสถิติโพสต์ไม่สำเร็จ', 'Could not load post stats'),
            style: TextStyle(color: AppTheme.textSecondary)));
        final button = TextButton(
          key: const ValueKey('home-stats-retry'),
          onPressed: () => unawaited(refresh()),
          child: PostDeeBalancedWrap(child: Text(_text('ลองใหม่', 'Try again'))),
        );
        // Large text or a narrow card: the button moves under the message.
        if (constraints.maxWidth < 300 ||
            MediaQuery.textScalerOf(context).scale(14) > 18) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                text,
                Align(alignment: AlignmentDirectional.centerEnd, child: button),
              ]);
        }
        return Row(children: [
          Expanded(child: text),
          const SizedBox(width: AppTheme.spaceSm),
          button,
        ]);
      });

  Widget _card({required String key, required List<Widget> children}) =>
      Container(
        key: ValueKey(key),
        padding: const EdgeInsets.all(AppTheme.spaceLg),
        decoration: _cardDecoration,
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children),
      );

  Widget _skeleton() => Container(
        padding: const EdgeInsets.all(AppTheme.spaceLg),
        decoration: _cardDecoration,
        child: PostDeeSkeletonRegion(
          key: const ValueKey('home-stats-loading'),
          label: _text('กำลังโหลดสถิติโพสต์...', 'Loading post stats...'),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PostDeeSkeletonLine(style: AppTheme.labelText, width: 132),
                const SizedBox(height: AppTheme.spaceXs),
                PostDeeSkeletonLine(style: AppTheme.screenTitle, width: 88),
                const SizedBox(height: AppTheme.spaceMd),
                PostDeeSkeleton(
                    height: _HomeStatsBars.barHeight,
                    radius: AppTheme.radiusSm,
                    animate: widget.isActive),
                const SizedBox(height: AppTheme.spaceMd),
                PostDeeSkeletonLine(style: AppTheme.labelText, width: 160),
              ]),
        ),
      );
}

/// One bar per day of [days], scaled to the busiest day; the last (today)
/// is the darker green.
class _HomeStatsBars extends StatelessWidget {
  const _HomeStatsBars({required this.days, required this.languageCode});

  static const barHeight = 56.0;

  final List<PostStatsDay> days;
  final String languageCode;

  @override
  Widget build(BuildContext context) {
    final shown = days.length > 7 ? days.sublist(days.length - 7) : days;
    if (shown.isEmpty) return const SizedBox.shrink();
    final most = shown.fold<int>(0, (top, day) => math.max(top, day.totals.views));
    final label = postDeeText(context, 'ยอดวิว', 'Views');
    return Column(
      key: const ValueKey('home-stats-bars'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: barHeight,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final (index, day) in shown.indexed)
              Expanded(
                child: Semantics(
                  label: '${postStatsWeekdayLabel(day.day, languageCode)} '
                      '$label ${formatPostStatsCount(day.totals.views, languageCode)}',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: most == 0
                            ? 0.06
                            : math.max(0.06, day.totals.views / most),
                        child: DecoratedBox(
                          key: ValueKey(index == shown.length - 1
                              ? 'home-stats-bar-today'
                              : 'home-stats-bar-$index'),
                          decoration: BoxDecoration(
                            color: index == shown.length - 1
                                ? AppTheme.actionBackground
                                : AppTheme.accent.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(
                                AppTheme.radiusSm / 2),
                          ),
                          child: const SizedBox(width: double.infinity),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: AppTheme.spaceXs),
        ExcludeSemantics(
          child: Row(children: [
            for (final (index, day) in shown.indexed)
              Expanded(
                child: PostDeeOneLine(
                  child: Text(
                    postStatsWeekdayLabel(day.day, languageCode),
                    key: ValueKey('home-stats-weekday-$index'),
                    style: AppTheme.captionText.copyWith(
                      fontWeight: index == shown.length - 1
                          ? FontWeight.w700
                          : FontWeight.w400,
                      color: index == shown.length - 1
                          ? AppTheme.textPrimary
                          : AppTheme.textMuted,
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ],
    );
  }
}

/// The free-plan teaser in the stats card's place: what stats show, two
/// hidden tiles and "ดูแพ็กเกจ". No numbers are drawn, real or made up.
class HomeStatsTeaser extends StatelessWidget {
  const HomeStatsTeaser({super.key, this.onOpenPaywall});

  final VoidCallback? onOpenPaywall;

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    return Container(
      key: const ValueKey('home-stats-teaser'),
      padding: const EdgeInsets.all(AppTheme.spaceLg),
      decoration: _cardDecoration,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Owner decision 2026-12-01: no decorative chart chip beside the
        // title and no lock icon on the button.
        PostDeeBalancedWrap(child: Text(text('ดูว่าโพสต์ไหนปัง', 'See which posts take off'),
            style: AppTheme.bodyStrong)),
        const SizedBox(height: 2),
        PostDeeBalancedWrap(child: Text(
            keepWordsTogether(text(
                'ยอดวิว ไลก์ คอมเมนต์ และแชร์ของทุกโพสต์ ในที่เดียว',
                'Views, likes, comments and shares of every post in one place')),
            style: AppTheme.labelText)),
        const SizedBox(height: AppTheme.spaceMd),
        Row(children: [
          Expanded(child: _MaskedTile(metric: PostStatsMetric.views)),
          const SizedBox(width: AppTheme.spaceSm),
          Expanded(child: _MaskedTile(metric: PostStatsMetric.likes)),
        ]),
        const SizedBox(height: AppTheme.spaceMd),
        // Seeing plans is a side step on Home, never its main action: the
        // filled button is creating a post or, for a new member, connecting
        // a channel (launch audit 2026-12-08, C16).
        PostDeePressFeedback(
          enabled: onOpenPaywall != null,
          child: OutlinedButton(
            key: const ValueKey('home-stats-teaser-plans'),
            onPressed: onOpenPaywall,
            child: PostDeeBalancedWrap(child: Text(text('ดูแพ็กเกจ', 'See plans'))),
          ),
        ),
      ]),
    );
  }
}

class _MaskedTile extends StatelessWidget {
  const _MaskedTile({required this.metric});

  final PostStatsMetric metric;

  @override
  Widget build(BuildContext context) {
    final label = postStatsMetricLabel(context, metric);
    return Semantics(
      label: '$label · '
          '${postDeeText(context, 'มีในแพ็กเกจที่ชำระเงิน', 'Included with paid plans')}',
      child: ExcludeSemantics(
        child: Container(
          key: ValueKey('home-stats-teaser-tile-${metric.name}'),
          padding: const EdgeInsets.all(AppTheme.spaceMd),
          decoration: BoxDecoration(
            color: AppTheme.sel,
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            border: Border.all(color: AppTheme.border),
          ),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(postStatsMetricIcon(metric),
                  size: 16, color: AppTheme.textSecondary),
              const SizedBox(width: AppTheme.spaceXs),
              Flexible(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.captionText)),
            ]),
            const SizedBox(height: AppTheme.spaceXs),
            PostDeeBalancedWrap(child: Text('• • •',
                style: AppTheme.sectionTitle
                    .copyWith(color: AppTheme.textMuted))),
          ]),
        ),
      ),
    );
  }
}
