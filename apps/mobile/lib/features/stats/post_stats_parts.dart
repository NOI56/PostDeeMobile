import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/localization/postdee_ui_languages.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_line_breaks.dart';

/// Shared pieces of post stats: number formatting, the metric labels and
/// icons, the change badge and the row of numbers used on Home, the stats
/// screen and Post details.

/// A count the way the member's language shortens it: whole numbers with
/// grouping below 10,000, then "12.4K", "1.2M", "3B" (Japanese: "1.2万",
/// "3億"). Vietnamese writes the decimal with a comma. Shortened values are
/// cut, never rounded up, so 999,999 shows "999K" and not "1000K".
/// Brazilian Portuguese writes numbers like Vietnamese ("12,4K", "9.800").
String formatPostStatsCount(int value, String languageCode) {
  final code = postDeeCanonicalLanguageCode(languageCode);
  final decimal = _commaDecimal(code) ? ',' : '.';
  final group = _commaDecimal(code) ? '.' : ',';
  final count = value < 0 ? 0 : value;
  if (code == 'ja') {
    if (count >= 100000000) return '${_short(count / 100000000, decimal)}億';
    if (count >= 10000) return '${_short(count / 10000, decimal)}万';
    return _grouped(count, group);
  }
  if (count >= 1000000000) return '${_short(count / 1000000000, decimal)}B';
  if (count >= 1000000) return '${_short(count / 1000000, decimal)}M';
  if (count >= 10000) return '${_short(count / 1000, decimal)}K';
  return _grouped(count, group);
}

String _short(double value, String decimal) {
  if (value >= 100) return value.floor().toString();
  final tenths = (value * 10).floor();
  final whole = tenths ~/ 10;
  final rest = tenths % 10;
  return rest == 0 ? '$whole' : '$whole$decimal$rest';
}

/// Languages that write a decimal comma and group thousands with a dot.
/// Latin-American Spanish keeps the dot, as Mexico writes it.
bool _commaDecimal(String code) => code == 'vi' || code == 'pt';

String _grouped(int value, String group) {
  final digits = value.toString();
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(group);
    out.write(digits[i]);
  }
  return out.toString();
}

/// "26.5%" from the server's one-decimal percent, without a sign (the badge
/// arrow carries the direction).
String formatPostStatsPercent(double value, String languageCode) {
  final code = postDeeCanonicalLanguageCode(languageCode);
  final tenths = (value.abs() * 10).round();
  final whole = tenths ~/ 10;
  final rest = tenths % 10;
  final decimal = _commaDecimal(code) ? ',' : '.';
  return rest == 0 ? '$whole%' : '$whole$decimal$rest%';
}

/// The short weekday name of a UTC day in the member's language, as the
/// Calendar grid writes it.
String postStatsWeekdayLabel(DateTime utcDay, String languageCode) =>
    postDeeWeekdayLabels(languageCode)[utcDay.weekday - 1];

String postStatsMetricLabel(BuildContext context, PostStatsMetric metric) =>
    switch (metric) {
      PostStatsMetric.views => postDeeText(context, 'ยอดวิว', 'Views'),
      PostStatsMetric.likes => postDeeText(context, 'ไลก์', 'Likes'),
      PostStatsMetric.comments => postDeeText(context, 'คอมเมนต์', 'Comments'),
      PostStatsMetric.shares => postDeeText(context, 'แชร์', 'Shares'),
    };

IconData postStatsMetricIcon(PostStatsMetric metric) => switch (metric) {
      PostStatsMetric.views => Icons.visibility_outlined,
      PostStatsMetric.likes => Icons.favorite_border_rounded,
      PostStatsMetric.comments => Icons.chat_bubble_outline_rounded,
      PostStatsMetric.shares => Icons.share_outlined,
    };

/// ▲ 26.5% (green), ▼ 15% (red) or 0% against the period before; nothing
/// when there is no change to show (the previous period had none).
class PostStatsChangeBadge extends StatelessWidget {
  const PostStatsChangeBadge({super.key, required this.change});

  final double? change;

  @override
  Widget build(BuildContext context) {
    final value = change;
    if (value == null) return const SizedBox.shrink();
    final code = postDeeLanguageCode(context);
    final percent = formatPostStatsPercent(value, code);
    final up = value > 0;
    final down = value < 0;
    final background = up
        ? AppTheme.statusDoneBackground
        : down
            ? AppTheme.statusProblemBackground
            : AppTheme.statusNeutralBackground;
    final ink = up
        ? AppTheme.statusDoneInk
        : down
            ? AppTheme.statusProblemInk
            : AppTheme.statusNeutralInk;
    final label = up
        ? postDeeText(context, 'เพิ่มขึ้น $percent จากช่วงก่อนหน้า',
            'Up $percent from the period before')
        : down
            ? postDeeText(context, 'ลดลง $percent จากช่วงก่อนหน้า',
                'Down $percent from the period before')
            : postDeeText(context, 'เท่ากับช่วงก่อนหน้า',
                'Same as the period before');
    return Semantics(
      label: label,
      child: ExcludeSemantics(
        child: Container(
          key: ValueKey(up
              ? 'post-stats-change-up'
              : down
                  ? 'post-stats-change-down'
                  : 'post-stats-change-flat'),
          padding: const EdgeInsets.symmetric(
              horizontal: AppTheme.spaceSm, vertical: 2),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(AppTheme.pillRadius),
          ),
          child: PostDeeBalancedWrap(child: Text(
            '${up ? '▲ ' : down ? '▼ ' : ''}$percent',
            style: AppTheme.uiFont(
                fontSize: AppTheme.fontCaption,
                fontWeight: FontWeight.w600,
                color: ink),
          )),
        ),
      ),
    );
  }
}

/// One number with its icon, or "—" when the platform never reports it.
class PostStatsMetricItem extends StatelessWidget {
  const PostStatsMetricItem({
    super.key,
    required this.metric,
    required this.value,
    this.unavailable = false,
  });

  final PostStatsMetric metric;
  final int value;
  final bool unavailable;

  @override
  Widget build(BuildContext context) {
    final label = postStatsMetricLabel(context, metric);
    final text = unavailable
        ? '—'
        : formatPostStatsCount(value, postDeeLanguageCode(context));
    return Semantics(
      label: unavailable
          ? postDeeText(context, '$label ไม่มีข้อมูล', '$label: not available')
          : '$label $text',
      child: ExcludeSemantics(
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(postStatsMetricIcon(metric),
              size: 16, color: AppTheme.textSecondary),
          const SizedBox(width: AppTheme.spaceXs),
          PostDeeBalancedWrap(child: Text(text,
              style: AppTheme.labelText.copyWith(
                  fontWeight: FontWeight.w600, color: AppTheme.textPrimary))),
        ]),
      ),
    );
  }
}

/// The numbers of one post, platform or range in one wrapping row.
class PostStatsMetricRow extends StatelessWidget {
  const PostStatsMetricRow({
    super.key,
    required this.totals,
    this.unavailable = const {},
    this.metrics = PostStatsMetric.values,
  });

  final PostStatsTotals totals;
  final Set<PostStatsMetric> unavailable;
  final List<PostStatsMetric> metrics;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: AppTheme.spaceLg,
        runSpacing: AppTheme.spaceXs,
        children: [
          for (final metric in metrics)
            PostStatsMetricItem(
              key: ValueKey('post-stats-metric-${metric.name}'),
              metric: metric,
              value: totals.valueOf(metric),
              unavailable: unavailable.contains(metric),
            ),
        ],
      );
}

/// What the numbers count (2026-12-02): only posts sent through PostDee, and
/// each app may be a little ahead for a while. Under the stats screen's
/// totals, and on Home's card in place of the last-updated time.
class PostStatsSourceNote extends StatelessWidget {
  const PostStatsSourceNote({super.key});

  @override
  Widget build(BuildContext context) => PostDeeBalancedWrap(child: Text(
        keepWordsTogether(postDeeText(
            context,
            'นับเฉพาะโพสต์ที่ส่งผ่าน PostDee ยอดอาจช้ากว่าในแอปเล็กน้อย',
            'Counts posts sent through PostDee only. Numbers may be a little '
                'behind each app.')),
        style: AppTheme.captionText,
      ));
}

/// Under [PostStatsSourceNote] in the 90-day view (2026-12-02): each post is
/// read for its first 30 days only (the provider stops refreshing then), so
/// an older post's later views are not in the 90-day numbers.
class PostStatsFirstMonthNote extends StatelessWidget {
  const PostStatsFirstMonthNote({super.key});

  @override
  Widget build(BuildContext context) => PostDeeBalancedWrap(child: Text(
        keepWordsTogether(postDeeText(
            context,
            'ยอดของแต่ละโพสต์นับถึง 30 วันหลังโพสต์',
            "Each post's numbers are counted up to 30 days after posting.")),
        style: AppTheme.captionText,
      ));
}
