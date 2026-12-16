import 'package:flutter/foundation.dart';

import '../platforms/social_platform.dart';

/// One channel's own publish time. Null [scheduledAt] = post as soon as
/// confirmed.
@immutable
class PlatformSchedulePart {
  const PlatformSchedulePart({required this.platform, this.scheduledAt});

  final SocialPlatform platform;
  final DateTime? scheduledAt;

  @override
  bool operator ==(Object other) =>
      other is PlatformSchedulePart &&
      other.platform == platform &&
      other.scheduledAt == scheduledAt;

  @override
  int get hashCode => Object.hash(platform, scheduledAt);

  @override
  String toString() =>
      'PlatformSchedulePart(${platform.apiValue}, ${scheduledAt?.toIso8601String() ?? 'now'})';
}

/// Per-channel publish times of one draft, plus what the server already
/// accepted.
///
/// Each channel becomes its own post, so [acceptedPostIds] and
/// [submissionStarted] are what keep a retry from sending a channel twice.
@immutable
class PlatformSchedulePlan {
  // The constructor stays const so an empty plan can be a constant; times
  // are converted to UTC when read instead, so a local time passed in here
  // still compares, orders and serializes as the same instant.
  const PlatformSchedulePlan({
    Map<SocialPlatform, DateTime?> times = const {},
    Map<SocialPlatform, String> acceptedPostIds = const {},
    this.submissionStarted = false,
    this.splitForTrim = false,
    this.splitForReminder = false,
  })  : _times = times,
        _acceptedPostIds = acceptedPostIds;

  final Map<SocialPlatform, DateTime?> _times;
  final Map<SocialPlatform, String> _acceptedPostIds;

  /// True once a per-channel post request may have been sent. From then on
  /// the draft must keep sending with per-channel request ids.
  final bool submissionStarted;

  /// True when the channels go as separate posts only because some of them
  /// receive a trimmed part of the clip, not because the seller chose a time
  /// per channel. Every part then uses the post's one shared time, and
  /// reopening the draft does not turn on "schedule each channel".
  final bool splitForTrim;

  /// True when the channels go as separate posts only because reminder
  /// channels and automatic ones were chosen together, which the server
  /// takes only as separate posts (reminder channels, 2026-12-16). As with
  /// [splitForTrim], every part uses the post's one shared time and
  /// reopening the draft does not turn on "schedule each channel".
  final bool splitForReminder;

  /// UTC instants per channel; a null value means post now.
  Map<SocialPlatform, DateTime?> get times => Map.unmodifiable({
        for (final entry in _times.entries) entry.key: entry.value?.toUtc(),
      });

  /// Channel -> id of the post the server accepted for it.
  Map<SocialPlatform, String> get acceptedPostIds =>
      Map.unmodifiable(_acceptedPostIds);

  bool get hasAccepted => _acceptedPostIds.isNotEmpty;

  bool isAccepted(SocialPlatform platform) =>
      _acceptedPostIds.containsKey(platform);

  /// Null both for post now and for a channel the plan has no entry for.
  DateTime? timeFor(SocialPlatform platform) => _times[platform]?.toUtc();

  /// Channels of [selected] not accepted yet. Order: post-now first, then
  /// earliest time; ties follow [SocialPlatform.values] order.
  List<PlatformSchedulePart> pendingParts(Iterable<SocialPlatform> selected) =>
      _orderedParts(selected.where((platform) => !isAccepted(platform)));

  /// Same ordering as [pendingParts], accepted channels of [selected]
  /// included.
  List<PlatformSchedulePart> allParts(Iterable<SocialPlatform> selected) =>
      _orderedParts(selected);

  PlatformSchedulePlan withTime(
    SocialPlatform platform,
    DateTime? scheduledAt,
  ) =>
      _copy(times: {...times, platform: scheduledAt?.toUtc()});

  PlatformSchedulePlan withAccepted(SocialPlatform platform, String postId) {
    if (postId.isEmpty) {
      throw ArgumentError.value(postId, 'postId', 'must not be empty');
    }
    return _copy(acceptedPostIds: {..._acceptedPostIds, platform: postId});
  }

  PlatformSchedulePlan markStarted() => _copy(submissionStarted: true);

  /// Times for exactly [selected] (missing ones seeded with [fallback],
  /// others dropped). Accepted entries and [submissionStarted] are always
  /// kept, because they describe posts that already exist on the server.
  PlatformSchedulePlan normalizedFor(
    Iterable<SocialPlatform> selected, {
    DateTime? fallback,
  }) {
    final current = times;
    final seed = fallback?.toUtc();
    return _copy(times: {
      for (final platform in selected)
        platform: current.containsKey(platform) ? current[platform] : seed,
    });
  }

  /// A fresh plan for a new submission attempt: only channels of [selected]
  /// not accepted, nothing accepted, not started. An accepted channel is
  /// dropped so it can never be sent again under a new request id.
  PlatformSchedulePlan forNewAttempt(Iterable<SocialPlatform> selected) {
    final current = times;
    return PlatformSchedulePlan(times: {
      for (final platform in selected)
        if (!isAccepted(platform) && current.containsKey(platform))
          platform: current[platform],
    });
  }

  Map<String, Object?> toJson() {
    final current = times;
    return {
      'times': {
        for (final platform in SocialPlatform.values)
          if (current.containsKey(platform))
            platform.apiValue: current[platform]?.toIso8601String(),
      },
      'accepted': {
        for (final platform in SocialPlatform.values)
          if (_acceptedPostIds.containsKey(platform))
            platform.apiValue: _acceptedPostIds[platform],
      },
      'started': submissionStarted,
      // Absent from older drafts and from the seller's own per-channel plan.
      if (splitForTrim) 'trimSplit': true,
      if (splitForReminder) 'reminderSplit': true,
    };
  }

  /// Null when [json] is absent or not a map. Unknown channel keys and
  /// malformed entries are ignored, never thrown, so a damaged plan cannot
  /// make the whole draft unreadable.
  static PlatformSchedulePlan? fromJson(Object? json) {
    if (json is! Map) return null;
    final times = <SocialPlatform, DateTime?>{};
    final rawTimes = json['times'];
    if (rawTimes is Map) {
      for (final entry in rawTimes.entries) {
        final platform = _platformFor(entry.key);
        if (platform == null) continue;
        final value = entry.value;
        if (value == null) {
          times[platform] = null;
        } else if (value is String) {
          final parsed = DateTime.tryParse(value);
          if (parsed != null) times[platform] = parsed.toUtc();
        }
      }
    }
    final accepted = <SocialPlatform, String>{};
    final rawAccepted = json['accepted'];
    if (rawAccepted is Map) {
      for (final entry in rawAccepted.entries) {
        final platform = _platformFor(entry.key);
        final value = entry.value;
        if (platform == null || value is! String || value.isEmpty) continue;
        accepted[platform] = value;
      }
    }
    return PlatformSchedulePlan(
      times: times,
      acceptedPostIds: accepted,
      submissionStarted: json['started'] == true,
      splitForTrim: json['trimSplit'] == true,
      splitForReminder: json['reminderSplit'] == true,
    );
  }

  List<PlatformSchedulePart> _orderedParts(Iterable<SocialPlatform> platforms) {
    final parts = [
      for (final platform in platforms.toSet())
        PlatformSchedulePart(
            platform: platform, scheduledAt: timeFor(platform)),
    ];
    parts.sort((a, b) {
      final aAt = a.scheduledAt;
      final bAt = b.scheduledAt;
      if (aAt == null && bAt != null) return -1;
      if (aAt != null && bAt == null) return 1;
      if (aAt != null && bAt != null) {
        final byTime = aAt.compareTo(bAt);
        if (byTime != 0) return byTime;
      }
      return a.platform.index.compareTo(b.platform.index);
    });
    return List.unmodifiable(parts);
  }

  PlatformSchedulePlan _copy({
    Map<SocialPlatform, DateTime?>? times,
    Map<SocialPlatform, String>? acceptedPostIds,
    bool? submissionStarted,
  }) =>
      PlatformSchedulePlan(
        times: Map.unmodifiable(times ?? this.times),
        acceptedPostIds: Map.unmodifiable(acceptedPostIds ?? _acceptedPostIds),
        submissionStarted: submissionStarted ?? this.submissionStarted,
        splitForTrim: splitForTrim,
        splitForReminder: splitForReminder,
      );

  static SocialPlatform? _platformFor(Object? apiValue) {
    if (apiValue is! String) return null;
    for (final platform in SocialPlatform.values) {
      if (platform.apiValue == apiValue) return platform;
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is PlatformSchedulePlan &&
      other.submissionStarted == submissionStarted &&
      other.splitForTrim == splitForTrim &&
      other.splitForReminder == splitForReminder &&
      mapEquals(other.times, times) &&
      mapEquals(other._acceptedPostIds, _acceptedPostIds);

  @override
  int get hashCode => Object.hash(
        submissionStarted,
        splitForTrim,
        splitForReminder,
        Object.hashAllUnordered(
          times.entries.map((entry) => Object.hash(entry.key, entry.value)),
        ),
        Object.hashAllUnordered(
          _acceptedPostIds.entries
              .map((entry) => Object.hash(entry.key, entry.value)),
        ),
      );

  @override
  String toString() => 'PlatformSchedulePlan(${toJson()})';
}

/// Request id of one channel's post: stable per draft and channel, so a retry
/// can never create a second post. A `submit_` + 64-hex base plus the longest
/// channel value stays well inside the server's 128-character limit.
String separateScheduleRequestId(
  String baseRequestId,
  SocialPlatform platform,
) =>
    '$baseRequestId:${platform.apiValue}';

/// The group the server keeps on every per-channel post of one send, so post
/// lists can show the channels sent at the same time as one row. It is the
/// draft's own request id, so a retry or recovery of the same send keeps it.
String separateSendGroupId(String baseRequestId) => baseRequestId;
