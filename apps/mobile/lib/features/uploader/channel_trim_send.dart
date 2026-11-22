import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../platforms/social_platform.dart';
import 'channel_trim.dart';
import 'platform_publish_preflight.dart';
import 'publish_draft.dart';
import 'publish_media_identity.dart';
import 'tiktok_video_preparer.dart';

/// One video file a send still has to prepare and upload: the whole clip
/// ([range] null) or one trimmed part, with the sent channels it goes to.
@immutable
class ChannelTrimSendFile {
  const ChannelTrimSendFile({required this.range, required this.platforms});

  final ChannelTrimRange? range;
  final Set<SocialPlatform> platforms;

  /// A file TikTok receives goes through TikTok's own preparation; the other
  /// channels sharing it get that prepared file too, as the whole clip
  /// always did.
  bool get needsTikTokPreparation => platforms.contains(SocialPlatform.tiktok);

  @override
  String toString() => 'ChannelTrimSendFile($range, '
      '${platforms.map((platform) => platform.apiValue).join(',')})';
}

/// Which file each sent channel uses: one already in the upload receipt, or
/// one still to upload.
@immutable
class ChannelTrimSendAssignment {
  const ChannelTrimSendAssignment({
    required this.reused,
    required this.needed,
  });

  /// Channels whose file is already uploaded, with that receipt file.
  final Map<SocialPlatform, PublishDraftUploadedVideo> reused;

  /// Files still to prepare and upload: the whole clip first, then the
  /// trimmed parts in channel order. Each range appears at most once.
  final List<ChannelTrimSendFile> needed;
}

/// True when [video] can go to [platform]: it holds [range] and, for TikTok,
/// passed TikTok's preparation (an earlier accepted policy counts). Other
/// channels take either preparation.
bool channelTrimVideoFits(
  PublishDraftUploadedVideo video, {
  required SocialPlatform platform,
  required ChannelTrimRange? range,
}) =>
    video.range == range &&
    (platform != SocialPlatform.tiktok ||
        isAcceptedTikTokVideoPreparationPolicy(video.videoPreparationPolicy));

/// The receipt file [platform] uses for [range]: the first fitting one that
/// [accepts] (when given), so a channel keeps the file of its earlier attempt
/// when a newer one was added for another channel. Null when none is
/// uploaded yet.
PublishDraftUploadedVideo? channelTrimReceiptVideo(
  PublishDraftUploadedMedia? receipt, {
  required SocialPlatform platform,
  required ChannelTrimRange? range,
  bool Function(PublishDraftUploadedVideo video)? accepts,
}) {
  if (receipt == null) return null;
  for (final video in receipt.videos) {
    if (channelTrimVideoFits(video, platform: platform, range: range) &&
        (accepts?.call(video) ?? true)) {
      return video;
    }
  }
  return null;
}

/// Assigns every channel of [platforms] its file. A channel with an entry in
/// [ranges] gets that trimmed part, every other channel the whole clip. A
/// channel reuses a fitting file of [receipt] that [accepts] (when given)
/// for it; the rest share one new file per range, so equal ranges are cut
/// and uploaded once.
ChannelTrimSendAssignment assignChannelTrimFiles({
  required Iterable<SocialPlatform> platforms,
  required Map<SocialPlatform, ChannelTrimRange> ranges,
  PublishDraftUploadedMedia? receipt,
  bool Function(SocialPlatform platform, PublishDraftUploadedVideo video)?
      accepts,
}) {
  final reused = <SocialPlatform, PublishDraftUploadedVideo>{};
  final pending = <ChannelTrimRange?, Set<SocialPlatform>>{};
  final selected = platforms.toSet();
  for (final platform in SocialPlatform.values.where(selected.contains)) {
    final range = ranges[platform];
    final existing = channelTrimReceiptVideo(receipt,
        platform: platform,
        range: range,
        accepts: accepts == null ? null : (video) => accepts(platform, video));
    if (existing != null) {
      reused[platform] = existing;
    } else {
      pending.putIfAbsent(range, () => <SocialPlatform>{}).add(platform);
    }
  }
  final needed = [
    if (pending.containsKey(null))
      ChannelTrimSendFile(
          range: null, platforms: Set.unmodifiable(pending[null]!)),
    for (final entry in pending.entries)
      if (entry.key != null)
        ChannelTrimSendFile(
            range: entry.key, platforms: Set.unmodifiable(entry.value)),
  ];
  return ChannelTrimSendAssignment(
    reused: Map.unmodifiable(reused),
    needed: List.unmodifiable(needed),
  );
}

/// The length a cut must come out at for every channel it goes to: the
/// longest minimum and the shortest maximum of their [rules].
({double minimumSeconds, double maximumSeconds}) channelTrimSegmentBounds(
    Iterable<PlatformVideoDurationRule> rules) {
  var minimum = 0.0;
  double? maximum;
  for (final rule in rules) {
    minimum = math.max(minimum, (rule.minimumSeconds ?? 0).toDouble());
    final ruleMaximum = rule.maximumSeconds.toDouble();
    maximum = maximum == null ? ruleMaximum : math.min(maximum, ruleMaximum);
  }
  if (maximum == null) {
    throw ArgumentError.value(rules, 'rules', 'must not be empty');
  }
  return (minimumSeconds: minimum, maximumSeconds: maximum);
}

/// What one channel's post request carries for its [video]: that file's key,
/// the fingerprint of exactly that part, and the cover time moved into the
/// part's own timeline.
({String videoS3Key, String mediaContentFingerprint, int? coverFrameTimeMs})
    channelTrimPostMedia({
  required PublishDraftUploadedVideo video,
  required String sourceFingerprint,
  required int? coverFrameTimeMs,
}) {
  final range = video.range;
  return (
    videoS3Key: video.videoS3Key,
    mediaContentFingerprint: range == null
        ? sourceFingerprint
        : trimmedMediaContentFingerprint(
            sourceFingerprint: sourceFingerprint, range: range),
    coverFrameTimeMs: range == null
        ? coverFrameTimeMs
        : trimmedCoverFrameTime(coverFrameTimeMs, range).timeMs,
  );
}
