import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../platforms/social_platform.dart';
import 'channel_trim.dart';
import 'clip_segmenter.dart';
import 'fast_clip_segmenter.dart';
import 'platform_publish_preflight.dart';
import 'publish_draft.dart';
import 'publish_media_identity.dart';
import 'publish_video_plan.dart';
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

/// The clip cutter a trimmed send uses unless one is injected: the fast
/// engine clip split uses (a stream copy, then Android's video hardware,
/// then FFmpeg), held to [ChannelTrimCutPlan]'s choices.
FastClipSegmenter channelTrimClipSegmenter() => FastClipSegmenter();

/// The renders the publish preparation makes from a part read as [media]
/// for [platforms], by the plan it uses ([planPublishVideos]): TikTok's own
/// file unless the part passes as it is (an exact constant frame rate among
/// other rules), an HDR part's SDR file, and each channel's own copy (a
/// compact or padded 9:16 file). Null when no plan can be made.
int? channelTrimPartRenders(
    PublishMediaMetadata media, Set<SocialPlatform> platforms) {
  final source = PublishVideoSource.fromMediaMetadata(media);
  if (source == null) return null;
  final plan = planPublishVideos(
      source: source,
      platforms: platforms,
      mainMustBePrepared: platforms.contains(SocialPlatform.tiktok));
  if (plan.mainUnsupported) return null;
  return (plan.main != null && !plan.mainMayPassThrough ? 1 : 0) +
      plan.extraVariants.length;
}

/// How one trimmed send cuts its parts from the file it cuts, read as
/// [source] by the publish probe (null when unread).
///
/// Every part is then prepared for its channels as an untrimmed clip is.
/// FFmpeg's part is H.264 at a constant frame rate and the encode rate, so
/// TikTok takes it as it is. A copied part keeps the source's own timing
/// (often variable on phones), rate and size; a part made on the video
/// hardware keeps the source's timing too. Such a part could need a render
/// FFmpeg's part does not: TikTok's own file, or a channel's own copy. So a
/// part may be copied, or made on the hardware, only when its predicted
/// result needs no render for its channels that FFmpeg's part would not,
/// and each part the fast engine makes is checked the same way before it is
/// used ([acceptsFastPart]). A chosen start is never moved to a keyframe.
class ChannelTrimCutPlan {
  ChannelTrimCutPlan._(this.ranges, this._platforms, this._ffmpegRenders);

  factory ChannelTrimCutPlan({
    required List<ChannelTrimSendFile> cuts,
    required PlatformVideoDurationRule Function(SocialPlatform platform)
        ruleFor,
    required PublishMediaMetadata? source,
    int? displayWidth,
    int? displayHeight,
  }) {
    final seconds = [
      for (final cut in cuts)
        (cut.range ?? (throw ArgumentError.value(cut, 'cuts', 'needs a range')))
            .durationSeconds
    ];
    final parts = source == null
        ? null
        : _TrimPartShapes.of(source,
            displayWidth: displayWidth,
            displayHeight: displayHeight,
            longestSeconds:
                seconds.fold<double>(0, (longest, s) => math.max(longest, s)));
    final ranges = <ClipSegmentRange>[];
    final ffmpegRenders = <int?>[];
    for (var index = 0; index < cuts.length; index++) {
      final cut = cuts[index];
      final range = cut.range!;
      final bounds =
          channelTrimSegmentBounds([for (final p in cut.platforms) ruleFor(p)]);
      final ffmpeg = parts == null
          ? null
          : channelTrimPartRenders(parts.ffmpeg(seconds[index]), cut.platforms);
      bool needsNoMore(PublishMediaMetadata? media) {
        if (ffmpeg == null || media == null) return false;
        final renders = channelTrimPartRenders(media, cut.platforms);
        return renders != null && renders <= ffmpeg;
      }

      final copied = parts?.copied(seconds[index]);
      ranges.add(ClipSegmentRange(
        index: index,
        startSeconds: range.startSeconds,
        endSeconds: range.endSeconds,
        minimumDurationSeconds: bounds.minimumSeconds,
        maximumDurationSeconds: bounds.maximumSeconds,
        // A copy too large to upload would only be thrown away.
        copyAllowed: copied != null &&
            copied.sizeBytes <= publishUploadMaxBytes &&
            needsNoMore(copied),
        hardwareAllowed: needsNoMore(parts?.hardware(seconds[index])),
      ));
      ffmpegRenders.add(ffmpeg);
    }
    return ChannelTrimCutPlan._(List.unmodifiable(ranges),
        [for (final cut in cuts) cut.platforms], ffmpegRenders);
  }

  /// One range per cut, in order; a range's index is its cut's position.
  final List<ClipSegmentRange> ranges;
  final List<Set<SocialPlatform>> _platforms;

  /// The renders FFmpeg's part of each cut would need, or null.
  final List<int?> _ffmpegRenders;

  /// [ClipSegmentRequest.acceptsFastPart]: [part], as the fast engine made
  /// it, needs no render for its channels that FFmpeg's part would not.
  bool acceptsFastPart(ClipSegmentRange range, PublishMediaMetadata part) {
    final index = range.index;
    if (index < 0 || index >= _ffmpegRenders.length) return false;
    final ffmpeg = _ffmpegRenders[index];
    final renders = channelTrimPartRenders(part, _platforms[index]);
    return ffmpeg != null && renders != null && renders <= ffmpeg;
  }
}

/// What each engine's part of a source is expected to read as.
class _TrimPartShapes {
  _TrimPartShapes._(this.source, this.sourceSeconds, this.upright, this.size,
      this.frameRate, this.encodeRate);

  static _TrimPartShapes? of(
    PublishMediaMetadata source, {
    required int? displayWidth,
    required int? displayHeight,
    required double longestSeconds,
  }) {
    final width = source.width;
    final height = source.height;
    final seconds = source.durationSeconds;
    if (!source.hasVideo ||
        width == null ||
        height == null ||
        width < 2 ||
        height < 2 ||
        seconds == null ||
        !seconds.isFinite ||
        seconds <= 0) {
      return null;
    }
    // The upright size the seller sees, as the cutter takes it.
    final sameVideo = displayWidth != null &&
        displayHeight != null &&
        ((displayWidth == width && displayHeight == height) ||
            (displayWidth == height && displayHeight == width));
    final upright = sameVideo
        ? (width: displayWidth, height: displayHeight)
        : (width: width, height: height);
    final size = clipSegmentOutputSize(upright.width, upright.height);
    final frameRate = clipSegmentFrameRate(source);
    return _TrimPartShapes._(
      source,
      seconds,
      upright,
      size,
      frameRate,
      clipSegmentVideoBitsPerSecond(
        source: source,
        width: size.width,
        height: size.height,
        frameRate: frameRate,
        partDurationSeconds: longestSeconds,
      ),
    );
  }

  final PublishMediaMetadata source;
  final double sourceSeconds;
  final ({int width, int height}) upright;
  final ({int width, int height}) size;
  final int frameRate;
  final int encodeRate;

  int get _audioRate => source.hasAudio ? publishAudioBitsPerSecond : 0;

  /// FFmpeg's part: H.264 at a constant [frameRate] and [encodeRate], AAC
  /// sound, SDR, in an MP4.
  PublishMediaMetadata ffmpeg(double seconds) => _encoded(seconds,
      fps: frameRate.toDouble(), realFps: frameRate.toDouble());

  /// A part made on the video hardware: as FFmpeg's, but with the source's
  /// own timing, whose stream rate is not known to be exact.
  PublishMediaMetadata? hardware(double seconds) {
    final step = clipNativeFrameStep(source.fps);
    final fps = source.fps;
    if (step == null || fps == null) return null;
    return _encoded(seconds,
        fps: fps / step, realFps: null, colorTransfer: source.colorTransfer);
  }

  PublishMediaMetadata _encoded(double seconds,
          {required double fps,
          required double? realFps,
          String? colorTransfer}) =>
      PublishMediaMetadata(
        durationSeconds: seconds,
        width: size.width,
        height: size.height,
        sizeBytes: ((encodeRate + _audioRate) * seconds / 8).ceil(),
        hasAudio: source.hasAudio,
        videoCodec: 'h264',
        audioCodec: source.hasAudio ? 'aac' : null,
        fps: fps,
        realFps: realFps,
        sampleRate: source.sampleRate,
        channels: source.channels,
        container: publishRenderedContainer,
        videoBitRate: encodeRate,
        colorTransfer: colorTransfer,
      );

  /// A copied part: the source's own streams, timing and rate, in an MP4,
  /// its size the source's share for [seconds].
  PublishMediaMetadata copied(double seconds) => PublishMediaMetadata(
        durationSeconds: seconds,
        width: upright.width,
        height: upright.height,
        sizeBytes: (source.sizeBytes * seconds / sourceSeconds).ceil(),
        hasAudio: source.hasAudio,
        videoCodec: source.videoCodec,
        audioCodec: source.audioCodec,
        fps: source.fps,
        realFps: source.realFps,
        sampleRate: source.sampleRate,
        channels: source.channels,
        container: publishRenderedContainer,
        videoBitRate: PublishVideoSource.fromMediaMetadata(source)
            ?.estimatedVideoBitsPerSecond,
        colorTransfer: source.colorTransfer,
      );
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
