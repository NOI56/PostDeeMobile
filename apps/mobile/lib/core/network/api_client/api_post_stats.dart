part of '../postdee_api_client.dart';

/// Post stats on Home (2026-12-01): views, likes, comments and shares of the
/// posts PostDee published, for paid plans. The server reads them a few times
/// a day; see `GET /post-stats/summary`, `GET /post-stats/posts`, the
/// per-platform `stats` of `GET /posts/:id` and `subscription.postStats` in
/// API.md. Everything here is additive: an older server sends none of it and
/// the app then keeps today's Home.

/// The four numbers, in the order the app shows them.
enum PostStatsMetric { views, likes, comments, shares }

/// The ranges the stats screen can ask for. 90 days (2026-12-02) only from a
/// server that lists it in `ranges` (PostStatsSummaryResult.ranges).
enum PostStatsRange {
  sevenDays('7d', 7),
  thirtyDays('30d', 30),
  ninetyDays('90d', 90);

  const PostStatsRange(this.apiValue, this.days);

  final String apiValue;
  final int days;

  /// Null for anything but a known API value.
  static PostStatsRange? fromApi(Object? value) {
    for (final range in values) {
      if (range.apiValue == value) return range;
    }
    return null;
  }
}

/// `subscription.postStats` of the billing status. [enabled] is the server
/// switch, [included] whether the plan includes stats. Missing or malformed
/// (older servers) reads as off, so Home stays as it was.
class PostStatsAccess {
  const PostStatsAccess({required this.enabled, required this.included});

  static const off = PostStatsAccess(enabled: false, included: false);

  final bool enabled;
  final bool included;

  static PostStatsAccess read(Object? raw) {
    if (raw is! Map) return off;
    return PostStatsAccess(
        enabled: raw['enabled'] == true, included: raw['included'] == true);
  }
}

/// Four whole numbers; anything that is not a non-negative whole number
/// reads as 0.
class PostStatsTotals {
  const PostStatsTotals(
      {this.views = 0, this.likes = 0, this.comments = 0, this.shares = 0});

  static const zero = PostStatsTotals();

  final int views;
  final int likes;
  final int comments;
  final int shares;

  int valueOf(PostStatsMetric metric) => switch (metric) {
        PostStatsMetric.views => views,
        PostStatsMetric.likes => likes,
        PostStatsMetric.comments => comments,
        PostStatsMetric.shares => shares,
      };

  bool get isZero => views == 0 && likes == 0 && comments == 0 && shares == 0;

  static int _count(Object? value) {
    if (value is int) return value < 0 ? 0 : value;
    if (value is double && value.isFinite && value >= 0) return value.floor();
    return 0;
  }

  factory PostStatsTotals.fromJson(Object? raw) {
    if (raw is! Map) return zero;
    return PostStatsTotals(
      views: _count(raw['views']),
      likes: _count(raw['likes']),
      comments: _count(raw['comments']),
      shares: _count(raw['shares']),
    );
  }
}

Set<PostStatsMetric> _readUnavailableMetrics(Object? raw) {
  if (raw is! List) return const {};
  return {
    for (final value in raw)
      for (final metric in PostStatsMetric.values)
        if (metric.name == value) metric,
  };
}

DateTime? _readPostStatsTime(Object? raw) =>
    raw is String ? DateTime.tryParse(raw)?.toUtc() : null;

/// `range=7d`, plus `&accountSet=2` for one account set (2026-12-02).
String _postStatsQuery(PostStatsRange range, int? accountSet) =>
    'range=${range.apiValue}${accountSet == null ? '' : '&accountSet=$accountSet'}';

/// One UTC day of the summary: what the member's posts gained that day.
class PostStatsDay {
  const PostStatsDay({required this.day, required this.totals});

  /// Midnight UTC of the day.
  final DateTime day;
  final PostStatsTotals totals;

  static PostStatsDay? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final value = raw['day'];
    final parsed = value is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)
        ? DateTime.tryParse('${value}T00:00:00Z')
        : null;
    if (parsed == null) return null;
    return PostStatsDay(day: parsed, totals: PostStatsTotals.fromJson(raw));
  }
}

/// One platform's numbers; [unavailable] lists the numbers that platform
/// never reports, which the app shows as "—".
class PostStatsPlatformTotals {
  const PostStatsPlatformTotals(
      {required this.platform,
      required this.totals,
      this.unavailable = const {}});

  /// The platform API value, for example `TIKTOK`.
  final String platform;
  final PostStatsTotals totals;
  final Set<PostStatsMetric> unavailable;

  static PostStatsPlatformTotals? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final platform = raw['platform'];
    if (platform is! String || platform.isEmpty) return null;
    return PostStatsPlatformTotals(
      platform: platform,
      totals: PostStatsTotals.fromJson(raw),
      unavailable: _readUnavailableMetrics(raw['unavailable']),
    );
  }
}

List<PostStatsPlatformTotals> _readPlatformTotals(Object? raw) => raw is List
    ? raw.map(PostStatsPlatformTotals.tryParse).nonNulls.toList()
    : const [];

/// Why the server has no stats for this member: the switch is off
/// (`NOT_ENABLED`) or the plan does not include them (`PAID_PLAN_REQUIRED`).
enum PostStatsUnavailableReason { notEnabled, paidPlanRequired, other }

PostStatsUnavailableReason? _readUnavailableReason(Map<String, Object?> json) {
  if (json['available'] == true) return null;
  return switch (json['reason']) {
    'NOT_ENABLED' => PostStatsUnavailableReason.notEnabled,
    'PAID_PLAN_REQUIRED' => PostStatsUnavailableReason.paidPlanRequired,
    _ => PostStatsUnavailableReason.other,
  };
}

/// `GET /post-stats/summary`.
class PostStatsSummaryResult {
  const PostStatsSummaryResult({
    this.unavailableReason,
    this.range = PostStatsRange.sevenDays,
    this.ranges = defaultRanges,
    this.accountSet,
    this.updatedAt,
    this.totals = PostStatsTotals.zero,
    this.previousTotals = PostStatsTotals.zero,
    this.change = const {},
    this.days = const [],
    this.platforms = const [],
  });

  /// Null when stats are available.
  final PostStatsUnavailableReason? unavailableReason;
  final PostStatsRange range;

  /// What a server that sends no `ranges` list answers.
  static const defaultRanges = [
    PostStatsRange.sevenDays,
    PostStatsRange.thirtyDays,
  ];

  /// The ranges this server answers (`ranges`, 2026-12-02), in screen order;
  /// [defaultRanges] from an older server.
  final List<PostStatsRange> ranges;

  /// The account set these numbers are of (`?accountSet=`); null for every
  /// set together, and from a server that does not know the filter.
  final int? accountSet;

  /// The newest time the server read numbers for this member; null before
  /// the first read.
  final DateTime? updatedAt;
  final PostStatsTotals totals;
  final PostStatsTotals previousTotals;

  /// Percent against [previousTotals]; a missing metric (the previous value
  /// was 0) has no badge.
  final Map<PostStatsMetric, double> change;

  /// One entry per UTC day of the range, oldest first.
  final List<PostStatsDay> days;
  final List<PostStatsPlatformTotals> platforms;

  bool get available => unavailableReason == null;

  /// No numbers were ever read for this member.
  bool get isEmpty => updatedAt == null && totals.isZero;

  factory PostStatsSummaryResult.fromJson(Map<String, Object?> json) {
    final reason = _readUnavailableReason(json);
    if (reason != null) {
      return PostStatsSummaryResult(unavailableReason: reason);
    }
    final rawChange = json['change'];
    final change = <PostStatsMetric, double>{};
    if (rawChange is Map) {
      for (final metric in PostStatsMetric.values) {
        final value = rawChange[metric.name];
        if (value is num && value.isFinite) change[metric] = value.toDouble();
      }
    }
    final rawDays = json['days'];
    return PostStatsSummaryResult(
      range: PostStatsRange.fromApi(json['range']) ?? PostStatsRange.sevenDays,
      ranges: _readPostStatsRanges(json['ranges']),
      accountSet: _readSocialAccountSetNumber(json['accountSet']),
      updatedAt: _readPostStatsTime(json['updatedAt']),
      totals: PostStatsTotals.fromJson(json['totals']),
      previousTotals: PostStatsTotals.fromJson(json['previousTotals']),
      change: Map.unmodifiable(change),
      days: rawDays is List
          ? rawDays.map(PostStatsDay.tryParse).nonNulls.toList()
          : const [],
      platforms: _readPlatformTotals(json['platforms']),
    );
  }
}

/// Known ranges of a `ranges` list in screen order; unknown values are
/// skipped, and a missing or unusable list is an older server's 7d and 30d.
List<PostStatsRange> _readPostStatsRanges(Object? raw) {
  if (raw is! List) return PostStatsSummaryResult.defaultRanges;
  final listed = raw.map(PostStatsRange.fromApi).nonNulls.toSet();
  if (listed.isEmpty) return PostStatsSummaryResult.defaultRanges;
  return List.unmodifiable(PostStatsRange.values.where(listed.contains));
}

/// One post of `GET /post-stats/posts`: its gains in the range.
class PostStatsPostResult {
  const PostStatsPostResult({
    required this.postId,
    required this.captionPreview,
    this.publishedAt,
    this.accountSet,
    this.thumbnailUrl,
    this.totals = PostStatsTotals.zero,
    this.platforms = const [],
  });

  final String postId;

  /// The first 80 characters of the member's own caption: never translated.
  final String captionPreview;
  final DateTime? publishedAt;

  /// The account set the post went to; null when it was stored without one
  /// (it then belongs to the primary set, as on the calendar).
  final int? accountSet;

  /// A short-lived link to the post's server still (2026-12-02); null from a
  /// server before it, for a post without one, or when signing failed.
  final Uri? thumbnailUrl;
  final PostStatsTotals totals;
  final List<PostStatsPlatformTotals> platforms;

  static PostStatsPostResult? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final postId = raw['postId'];
    if (postId is! String || postId.isEmpty) return null;
    final caption = raw['captionPreview'];
    return PostStatsPostResult(
      postId: postId,
      captionPreview: caption is String ? caption : '',
      publishedAt: _readPostStatsTime(raw['publishedAt']),
      accountSet: _readSocialAccountSetNumber(raw['accountSet']),
      thumbnailUrl: _readPostStatsPreviewUrl(raw['thumbnailUrl']),
      totals: PostStatsTotals.fromJson(raw['totals']),
      platforms: _readPlatformTotals(raw['platforms']),
    );
  }
}

/// An http(s) link with a host and no user info, as the post list accepts.
Uri? _readPostStatsPreviewUrl(Object? value) {
  if (value is! String) return null;
  final uri = Uri.tryParse(value.trim());
  return uri != null &&
          (uri.scheme == 'https' || uri.scheme == 'http') &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty
      ? uri
      : null;
}

/// `GET /post-stats/posts`: posts ranked by views gained in the range.
class PostStatsPostsResult {
  const PostStatsPostsResult({
    this.unavailableReason,
    this.range = PostStatsRange.sevenDays,
    this.accountSet,
    this.posts = const [],
  });

  final PostStatsUnavailableReason? unavailableReason;
  final PostStatsRange range;

  /// As [PostStatsSummaryResult.accountSet].
  final int? accountSet;
  final List<PostStatsPostResult> posts;

  bool get available => unavailableReason == null;

  factory PostStatsPostsResult.fromJson(Map<String, Object?> json) {
    final reason = _readUnavailableReason(json);
    if (reason != null) return PostStatsPostsResult(unavailableReason: reason);
    final rawPosts = json['posts'];
    return PostStatsPostsResult(
      range: PostStatsRange.fromApi(json['range']) ?? PostStatsRange.sevenDays,
      accountSet: _readSocialAccountSetNumber(json['accountSet']),
      posts: rawPosts is List
          ? rawPosts.map(PostStatsPostResult.tryParse).nonNulls.toList()
          : const [],
    );
  }
}

/// The latest totals of one channel of a post (`stats` of a platform entry
/// in `GET /posts/:id`). Sent only while stats are on and the plan includes
/// them.
class PostPlatformStats {
  const PostPlatformStats(
      {required this.totals, this.unavailable = const {}, this.updatedAt});

  final PostStatsTotals totals;
  final Set<PostStatsMetric> unavailable;
  final DateTime? updatedAt;

  static PostPlatformStats? tryParse(Object? raw) {
    if (raw is! Map) return null;
    return PostPlatformStats(
      totals: PostStatsTotals.fromJson(raw),
      unavailable: _readUnavailableMetrics(raw['unavailable']),
      updatedAt: _readPostStatsTime(raw['updatedAt']),
    );
  }
}
