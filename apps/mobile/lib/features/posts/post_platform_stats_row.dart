import 'package:flutter/material.dart';

import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../stats/post_stats_parts.dart';

/// Post details: the four numbers of one channel under its delivery result
/// (post stats, paid plans). Shown only when the server sent `stats` for
/// that channel; a number the platform never reports shows "—".
class PostPlatformStatsRow extends StatelessWidget {
  const PostPlatformStatsRow(
      {super.key, required this.platform, required this.stats});

  /// The platform API value, for the test key.
  final String platform;
  final PostPlatformStats stats;

  @override
  Widget build(BuildContext context) => Padding(
        key: ValueKey('post-detail-stats-$platform'),
        padding: const EdgeInsets.only(top: AppTheme.spaceSm),
        child: PostStatsMetricRow(
            totals: stats.totals, unavailable: stats.unavailable),
      );
}
