import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../platforms/social_platform.dart';
import 'platform_publish_preflight.dart';

/// A trimmed part stays this far under a channel's limit, because an encoded
/// part can come out a few frames longer than the requested range. The exact
/// outgoing file is still measured again before any remote upload.
const channelTrimSafetyMarginSeconds = 0.5;

/// The shortest part the trimmer offers when a channel has no minimum.
const channelTrimFallbackMinimumSeconds = 1.0;

const _ticksPerSecond = 1000000;

double _snap(double seconds) =>
    (seconds * _ticksPerSecond).round() / _ticksPerSecond;

/// One channel's chosen part of the source clip, in source seconds.
@immutable
class ChannelTrimRange {
  const ChannelTrimRange({
    required this.startSeconds,
    required this.endSeconds,
  });

  /// Snaps both ends to microseconds, like the clip split plan does, so a
  /// range read back from a draft compares equal to the one that was saved.
  factory ChannelTrimRange.snapped({
    required double startSeconds,
    required double endSeconds,
  }) =>
      ChannelTrimRange(
        startSeconds: _snap(startSeconds),
        endSeconds: _snap(endSeconds),
      );

  final double startSeconds;
  final double endSeconds;

  double get durationSeconds => endSeconds - startSeconds;

  int get startMilliseconds => (startSeconds * 1000).round();

  int get endMilliseconds => (endSeconds * 1000).round();

  bool get isWellFormed =>
      startSeconds.isFinite &&
      endSeconds.isFinite &&
      startSeconds >= 0 &&
      endSeconds > startSeconds;

  Map<String, Object?> toJson() => {
        'start': startSeconds,
        'end': endSeconds,
      };

  /// Null when [json] is not a well-formed range; never throws.
  static ChannelTrimRange? fromJson(Object? json) {
    if (json is! Map) return null;
    final start = json['start'];
    final end = json['end'];
    if (start is! num || end is! num) return null;
    final range = ChannelTrimRange.snapped(
      startSeconds: start.toDouble(),
      endSeconds: end.toDouble(),
    );
    return range.isWellFormed ? range : null;
  }

  @override
  bool operator ==(Object other) =>
      other is ChannelTrimRange &&
      other.startSeconds == startSeconds &&
      other.endSeconds == endSeconds;

  @override
  int get hashCode => Object.hash(startSeconds, endSeconds);

  @override
  String toString() => 'ChannelTrimRange($startSeconds–$endSeconds)';
}

/// True when [sourceDurationSeconds] is longer than [rule] allows, so the
/// channel can only receive a trimmed part. Unknown durations never need a
/// trim: required-media checks reject them elsewhere.
bool channelNeedsTrim({
  required double? sourceDurationSeconds,
  required PlatformVideoDurationRule? rule,
}) =>
    rule != null &&
    sourceDurationSeconds != null &&
    sourceDurationSeconds.isFinite &&
    sourceDurationSeconds > rule.maximumSeconds;

/// The longest part the trimmer may choose for [rule].
double channelTrimMaximumSeconds(PlatformVideoDurationRule rule) => math.max(
      channelTrimFallbackMinimumSeconds,
      rule.maximumSeconds - channelTrimSafetyMarginSeconds,
    );

/// The shortest part the trimmer may choose for [rule].
double channelTrimMinimumSeconds(PlatformVideoDurationRule rule) => math.max(
      (rule.minimumSeconds ?? 0).toDouble(),
      channelTrimFallbackMinimumSeconds,
    );

/// "Use the limit": the start of the clip, as long as the channel allows.
ChannelTrimRange automaticChannelTrimRange({
  required double sourceDurationSeconds,
  required PlatformVideoDurationRule rule,
}) =>
    ChannelTrimRange.snapped(
      startSeconds: 0,
      endSeconds: math.min(
        sourceDurationSeconds,
        channelTrimMaximumSeconds(rule),
      ),
    );

enum ChannelTrimProblem { invalid, outsideSource, tooShort, tooLong }

/// Null when [range] can be sent to a channel with [rule].
ChannelTrimProblem? validateChannelTrimRange(
  ChannelTrimRange range, {
  required double sourceDurationSeconds,
  required PlatformVideoDurationRule rule,
}) {
  if (!range.isWellFormed ||
      !sourceDurationSeconds.isFinite ||
      sourceDurationSeconds <= 0) {
    return ChannelTrimProblem.invalid;
  }
  // One microsecond of tolerance for values that went through JSON.
  const tolerance = 1 / _ticksPerSecond;
  if (range.endSeconds > sourceDurationSeconds + tolerance) {
    return ChannelTrimProblem.outsideSource;
  }
  if (range.durationSeconds + tolerance < channelTrimMinimumSeconds(rule)) {
    return ChannelTrimProblem.tooShort;
  }
  if (range.durationSeconds > channelTrimMaximumSeconds(rule) + tolerance) {
    return ChannelTrimProblem.tooLong;
  }
  return null;
}

/// The cover time a trimmed channel's post should carry: [coverFrameTimeMs]
/// moved into the part's own timeline and kept inside it. [wasOutside] tells
/// the review step to say the cover frame was outside the chosen part.
({int? timeMs, bool wasOutside}) trimmedCoverFrameTime(
  int? coverFrameTimeMs,
  ChannelTrimRange range,
) {
  if (coverFrameTimeMs == null) return (timeMs: null, wasOutside: false);
  final lengthMs = (range.durationSeconds * 1000).floor();
  final lastMs = math.max(0, lengthMs - 1);
  final shifted = coverFrameTimeMs - range.startMilliseconds;
  final inside = shifted >= 0 && shifted <= lastMs;
  return (timeMs: shifted.clamp(0, lastMs), wasOutside: !inside);
}

/// Per-channel trimmed parts of one draft's clip.
///
/// [sourceDurationSeconds] is the measured length of the clip the ranges were
/// chosen for; a plan for another length is stale and must be dropped.
@immutable
class ChannelTrimPlan {
  const ChannelTrimPlan({
    Map<SocialPlatform, ChannelTrimRange> ranges = const {},
    this.sourceDurationSeconds,
  }) : _ranges = ranges;

  final Map<SocialPlatform, ChannelTrimRange> _ranges;
  final double? sourceDurationSeconds;

  static const empty = ChannelTrimPlan();

  Map<SocialPlatform, ChannelTrimRange> get ranges => Map.unmodifiable(_ranges);

  bool get isEmpty => _ranges.isEmpty;

  bool get isNotEmpty => _ranges.isNotEmpty;

  ChannelTrimRange? rangeFor(SocialPlatform platform) => _ranges[platform];

  bool hasRange(SocialPlatform platform) => _ranges.containsKey(platform);

  ChannelTrimPlan withRange(SocialPlatform platform, ChannelTrimRange range) =>
      ChannelTrimPlan(
        ranges: {..._ranges, platform: range},
        sourceDurationSeconds: sourceDurationSeconds,
      );

  ChannelTrimPlan withRanges(Map<SocialPlatform, ChannelTrimRange> ranges) =>
      ChannelTrimPlan(
        ranges: {..._ranges, ...ranges},
        sourceDurationSeconds: sourceDurationSeconds,
      );

  ChannelTrimPlan without(SocialPlatform platform) => ChannelTrimPlan(
        ranges: {
          for (final entry in _ranges.entries)
            if (entry.key != platform) entry.key: entry.value,
        },
        sourceDurationSeconds: sourceDurationSeconds,
      );

  /// True when [sourceDurationSeconds] matches the clip this plan was made
  /// for (within a millisecond, since probes round differently).
  bool matchesSource(double? durationSeconds) {
    final own = sourceDurationSeconds;
    return own != null &&
        durationSeconds != null &&
        durationSeconds.isFinite &&
        (own - durationSeconds).abs() <= 0.001;
  }

  /// Keeps only ranges that still apply: the clip is the same, the channel is
  /// still too long for its current [ruleFor], and the range is valid for it.
  /// A channel that now fits (for example a longer TikTok account limit)
  /// drops its range and gets the full clip again.
  ChannelTrimPlan normalizedFor({
    required double? sourceDurationSeconds,
    required PlatformVideoDurationRule? Function(SocialPlatform platform)
        ruleFor,
  }) {
    if (!matchesSource(sourceDurationSeconds)) {
      return ChannelTrimPlan(sourceDurationSeconds: sourceDurationSeconds);
    }
    final source = sourceDurationSeconds!;
    final kept = <SocialPlatform, ChannelTrimRange>{};
    for (final entry in _ranges.entries) {
      final rule = ruleFor(entry.key);
      if (rule == null ||
          !channelNeedsTrim(sourceDurationSeconds: source, rule: rule)) {
        continue;
      }
      if (validateChannelTrimRange(entry.value,
              sourceDurationSeconds: source, rule: rule) !=
          null) {
        continue;
      }
      kept[entry.key] = entry.value;
    }
    return ChannelTrimPlan(ranges: kept, sourceDurationSeconds: source);
  }

  /// Distinct ranges among [platforms], each with the channels sharing it, in
  /// [SocialPlatform.values] order. Equal ranges share one cut file.
  List<({ChannelTrimRange range, Set<SocialPlatform> platforms})> groupsFor(
      Iterable<SocialPlatform> platforms) {
    final selected = platforms.toSet();
    final groups = <ChannelTrimRange, Set<SocialPlatform>>{};
    for (final platform in SocialPlatform.values) {
      final range = _ranges[platform];
      if (range == null || !selected.contains(platform)) continue;
      groups.putIfAbsent(range, () => <SocialPlatform>{}).add(platform);
    }
    return [
      for (final entry in groups.entries)
        (range: entry.key, platforms: Set.unmodifiable(entry.value)),
    ];
  }

  Map<String, Object?> toJson() => {
        if (sourceDurationSeconds != null) 'source': sourceDurationSeconds,
        'ranges': {
          for (final platform in SocialPlatform.values)
            if (_ranges.containsKey(platform))
              platform.apiValue: _ranges[platform]!.toJson(),
        },
      };

  /// Null when [json] is absent or not a map. Unknown channels and malformed
  /// ranges are skipped, never thrown, so a damaged plan cannot make the
  /// whole draft unreadable.
  static ChannelTrimPlan? fromJson(Object? json) {
    if (json is! Map) return null;
    final rawSource = json['source'];
    final source = rawSource is num && rawSource.isFinite && rawSource > 0
        ? rawSource.toDouble()
        : null;
    final ranges = <SocialPlatform, ChannelTrimRange>{};
    final rawRanges = json['ranges'];
    if (rawRanges is Map) {
      for (final entry in rawRanges.entries) {
        final platform = SocialPlatform.values
            .where((value) => value.apiValue == entry.key)
            .firstOrNull;
        final range = ChannelTrimRange.fromJson(entry.value);
        if (platform == null || range == null) continue;
        ranges[platform] = range;
      }
    }
    return ChannelTrimPlan(ranges: ranges, sourceDurationSeconds: source);
  }

  @override
  bool operator ==(Object other) =>
      other is ChannelTrimPlan &&
      other.sourceDurationSeconds == sourceDurationSeconds &&
      mapEquals(other._ranges, _ranges);

  @override
  int get hashCode => Object.hash(
        sourceDurationSeconds,
        Object.hashAllUnordered(
          _ranges.entries.map((entry) => Object.hash(entry.key, entry.value)),
        ),
      );
}
