import 'dart:math' as math;

import '../platforms/social_platform.dart';
import 'picture_content_box.dart';
import 'platform_publish_preflight.dart';
import 'publish_picture_shape.dart' show squarePixelVideoSize;

/// The server's default `UPLOAD_MAX_SIZE_BYTES` (500 MiB).
const publishUploadMaxBytes = 524288000;

/// Instagram Reels file ceiling, the same value the publish preflight checks.
const instagramReelsMaxFileBytes = 300000000;

/// An encode aims at this share of a file limit. The rest covers the MP4
/// container and hardware encoders that overshoot their average bitrate.
const publishFileBudgetRatio = 0.9;

/// TikTok's accepted range for each side of the frame.
const publishVideoMinSide = 360;
const publishVideoMaxSide = 4096;

/// A 1080p-class frame has a short side of at most this many pixels.
const publish1080ClassShortSide = 1080;

/// The compact copy is never wider than this.
const publishCompactMaxWidth = 1920;

/// The padded 9:16 canvas shared by Facebook Reels and YouTube Shorts.
const publishPortraitCanvasWidth = 1080;
const publishPortraitCanvasHeight = 1920;

const publishAudioBitsPerSecond = 192000;

/// Compact and portrait copies use AAC that Instagram and Facebook accept.
const publishCompactAudioSampleRate = 48000;
const publishCompactAudioChannels = 2;

/// Recommended upload bitrates: the most video bits per second a re-encode
/// uses, from YouTube's SDR upload table (HDR sources are tone-mapped to
/// SDR, so these apply to them too). "Standard" is 24-30 FPS, "high" is
/// 48-60 FPS. Change a value here to change it everywhere.
const publishVideoBitrate720Standard = 5000000;
const publishVideoBitrate720High = 7500000;
const publishVideoBitrate1080Standard = 8000000;
const publishVideoBitrate1080High = 12000000;
const publishVideoBitrate1440Standard = 16000000;
const publishVideoBitrate1440High = 24000000;
const publishVideoBitrate4KStandard = 40000000;
const publishVideoBitrate4KHigh = 60000000;

/// Instagram refuses video above 25 Mbps and documents no slack. It is the
/// only platform bitrate limit; other platforms are checked by file size.
const instagramReelsMaxVideoBitsPerSecond = 25000000;

/// An encode that must stay under a hard limit aims at this share of it
/// (20 Mbps for Instagram), since hardware encoders overshoot their target.
const publishVideoLimitTargetPercent = 80;

/// Instagram-bound encodes aim at most here.
const instagramReelsTargetVideoBitsPerSecond =
    instagramReelsMaxVideoBitsPerSecond * publishVideoLimitTargetPercent ~/ 100;

/// A render measured above its hard limit is made once more at this share
/// of its bitrate.
const publishVideoOverLimitBitratePercent = 75;

/// Each render may take this long per second of clip for a plain 1080p-class
/// 30 FPS encode, scaled by pixels, frame rate and tone-mapping, plus a
/// minute to start, within the floor and ceiling below.
const publishRenderSecondsPerClipSecond = 2.0;

/// A render whose FFmpeg progress time has not moved for this long is
/// stopped and counts as a failed attempt, so the next step of its retry
/// ladder runs instead of waiting for the whole render budget.
const publishRenderStallTimeout = Duration(seconds: 75);

/// Before FFmpeg reports its first media time (seeking, tone-map setup,
/// hardware encoder start), a render may stay silent this many times
/// longer than [publishRenderStallTimeout] before it counts as stalled.
const publishRenderFirstProgressGrace = 3;

/// Tone-mapping costs about this many plain encodes per frame.
const publishToneMapRenderCost = 4.0;
const publishRenderTimeoutFloor = Duration(minutes: 2);
const publishRenderTimeoutCeiling = Duration(minutes: 30);

/// Below this the picture is unusable; such a file would not fit anyway.
const _minimumVideoBitsPerSecond = 250000;

/// FFprobe reports rational rates, so compare them with this tolerance.
const publishFrameRateTolerance = .001;

/// Assumed audio rate when a container rate must be split without one.
const _assumedAudioBitsPerSecond = 128000;

/// Video `color_transfer` values of HDR: PQ (HDR10) and HLG.
const publishHdrColorTransfers = {'smpte2084', 'arib-std-b67'};

/// True when [colorTransfer] (an FFprobe `color_transfer`) is PQ or HLG.
bool isHdrColorTransfer(String? colorTransfer) =>
    publishHdrColorTransfers.contains(colorTransfer?.trim().toLowerCase());

/// The MP4 demuxer name FFprobe reports for every file PostDee renders.
const publishRenderedContainer = 'mov,mp4,m4a,3gp,3g2,mj2';

/// FFmpeg filters that tone-map PQ or HLG video to SDR BT.709 (needs zimg).
///
/// HDR reference white (203 nits, BT.2408) becomes SDR white, so skin,
/// clothes and walls keep the colours seen in the phone's gallery. Mobius
/// leaves everything up to half of that white untouched and folds brighter
/// highlights (lamps, sky) smoothly into the top instead of clipping them.
/// In a round trip of a phone frame through HLG and PQ this kept the picture
/// closest to the original (PSNR about 29 dB, against about 22 dB for the
/// earlier `npl=100` Hable curve, which came out darker and greyer).
const publishHdrToneMapFilter = 'zscale=t=linear:npl=203,format=gbrpf32le,'
    'zscale=p=bt709,tonemap=tonemap=mobius:param=0.5:desat=0,'
    'zscale=t=bt709:m=bt709:r=tv,format=yuv420p';

/// Marks frames as SDR BT.709. Every encode of an HDR source ends with it,
/// tone-mapped or not, so a later probe never treats the output as HDR and
/// tone-maps it again.
const publishSdrColorFilter =
    'setparams=color_primaries=bt709:color_trc=bt709:colorspace=bt709';

/// Output tags that mark every encode of an HDR source as SDR BT.709.
const publishSdrColorArguments = [
  '-color_primaries',
  'bt709',
  '-color_trc',
  'bt709',
  '-colorspace',
  'bt709',
];

/// Which file a destination receives. One post uploads at most three files.
enum PublishVideoVariant {
  /// `videoS3Key`. TikTok always uses it.
  main,

  /// A 1080p-class copy for Instagram or Facebook when main exceeds them.
  compact,

  /// A 1080x1920 canvas with the whole clip letterboxed, for Facebook and
  /// YouTube when the clip itself is not 9:16 or is landscape.
  portrait,
}

double? _validRate(double? value) =>
    value != null && value.isFinite && value > 0 ? value : null;

int? _positive(int? value) => value != null && value > 0 ? value : null;

/// What is known about the file a post starts from (the original or a
/// trimmed part). Width and height are upright, with rotation applied.
class PublishVideoSource {
  const PublishVideoSource({
    required this.width,
    required this.height,
    required this.durationSeconds,
    required this.sizeBytes,
    this.averageFrameRate,
    this.realFrameRate,
    this.videoCodec,
    this.videoBitRate,
    this.formatBitRate,
    this.hasAudio = false,
    this.audioCodec,
    this.audioBitRate,
    this.audioSampleRate,
    this.audioChannels,
    this.container,
    this.colorTransfer,
    this.pixelAspectRatio,
  });

  final int width;
  final int height;
  final double durationSeconds;
  final int sizeBytes;

  /// FFprobe `avg_frame_rate`.
  final double? averageFrameRate;

  /// FFprobe `r_frame_rate`.
  final double? realFrameRate;
  final String? videoCodec;

  /// Video stream `bit_rate`.
  final int? videoBitRate;

  /// Container `bit_rate`, which includes audio.
  final int? formatBitRate;
  final bool hasAudio;
  final String? audioCodec;
  final int? audioBitRate;
  final int? audioSampleRate;
  final int? audioChannels;

  /// FFprobe `format_name`, for example `mov,mp4,m4a,3gp,3g2,mj2`.
  final String? container;

  /// Video stream `color_transfer`.
  final String? colorTransfer;

  /// The width-to-height ratio of one stored pixel when the file's pixels
  /// are not square; null for square pixels. [width] and [height] are
  /// already the square-pixel picture's size.
  final double? pixelAspectRatio;

  /// The file stores square pixels. Such a file may go out untouched; one
  /// that does not is always re-encoded in square pixels, because a
  /// destination may show its stored pixels as they are (squeezed).
  bool get hasSquarePixels => pixelAspectRatio == null;

  /// PQ (HDR10) or HLG video, which is tone-mapped to SDR when re-encoded.
  bool get isHdr => isHdrColorTransfer(colorTransfer);

  bool get isLandscape => width > height;

  /// Width / height as viewers see it, non-square pixels made square.
  double get squarePixelShape {
    final square = squarePixelVideoSize(width, height, pixelAspectRatio);
    return square.width / square.height;
  }

  /// The short side is above 1080 pixels (1440p, 4K). Every destination
  /// shows short videos at about 1080p, so such a clip is always sent as a
  /// 1080p-class main file (owner decision 2026-12-02).
  bool get isAbove1080Class =>
      math.min(width, height) > publish1080ClassShortSide;

  /// The average rate, or the stream rate when the average is unknown.
  double? get frameRate =>
      _validRate(averageFrameRate) ?? _validRate(realFrameRate);

  /// Source video rate: the stream's own rate, else the container rate minus
  /// audio, else the whole file over its duration.
  int? get estimatedVideoBitsPerSecond {
    final stream = _positive(videoBitRate);
    if (stream != null) return stream;
    final format = _positive(formatBitRate);
    if (format != null) {
      final audio = hasAudio
          ? (_positive(audioBitRate) ?? _assumedAudioBitsPerSecond)
          : 0;
      if (format - audio > 0) return format - audio;
    }
    if (sizeBytes > 0 && durationSeconds.isFinite && durationSeconds > 0) {
      return (sizeBytes * 8 / durationSeconds).round();
    }
    return null;
  }

  bool get _isMp4OrMov {
    final names = container?.split(',').map((name) => name.trim());
    return names != null && names.any((name) => name == 'mp4' || name == 'mov');
  }

  /// Reads a probe of the exact file. Returns null when the size or duration
  /// is unknown, because no encode can then be planned safely.
  static PublishVideoSource? fromMediaMetadata(PublishMediaMetadata media) {
    final width = media.width;
    final height = media.height;
    final duration = media.durationSeconds;
    if (!media.hasVideo ||
        width == null ||
        height == null ||
        width < 2 ||
        height < 2 ||
        duration == null ||
        !duration.isFinite ||
        duration <= 0) {
      return null;
    }
    return PublishVideoSource(
      width: width,
      height: height,
      durationSeconds: duration,
      sizeBytes: media.sizeBytes,
      averageFrameRate: media.fps,
      realFrameRate: media.realFps,
      videoCodec: media.videoCodec,
      videoBitRate: media.videoBitRate,
      formatBitRate: media.formatBitRate,
      hasAudio: media.hasAudio,
      audioCodec: media.audioCodec,
      audioBitRate: media.audioBitRate,
      audioSampleRate: media.sampleRate,
      audioChannels: media.channels,
      container: media.container,
      colorTransfer: media.colorTransfer,
      pixelAspectRatio: media.pixelAspectRatio,
    );
  }
}

/// The constant output rate for a source: common rates keep their rhythm,
/// anything faster becomes 60, and anything slower than 23.5 becomes 30.
/// Uses the average rate, else the stream rate; unknown means 30.
int targetFrameRate({double? averageFrameRate, double? realFrameRate}) {
  final rate = _validRate(averageFrameRate) ?? _validRate(realFrameRate);
  if (rate == null) return 30;
  if (rate > 55) return 60;
  if (rate >= 47) return 50;
  if (rate >= 25.5) return 30;
  if (rate >= 24.5) return 25;
  if (rate >= 23.5) return 24;
  return 30;
}

/// The highest video rate an encode of this output size and rate uses.
int publishVideoBitrateCap({
  required int width,
  required int height,
  required int frameRate,
}) {
  final shortSide = math.min(width, height);
  final high = frameRate > 30;
  if (shortSide <= 720) {
    return high ? publishVideoBitrate720High : publishVideoBitrate720Standard;
  }
  if (shortSide <= publish1080ClassShortSide) {
    return high ? publishVideoBitrate1080High : publishVideoBitrate1080Standard;
  }
  if (shortSide <= 1440) {
    return high ? publishVideoBitrate1440High : publishVideoBitrate1440Standard;
  }
  return high ? publishVideoBitrate4KHigh : publishVideoBitrate4KStandard;
}

/// What an encode aims at below a hard video bitrate [limit].
int publishVideoLimitTarget(int limit) =>
    limit * publishVideoLimitTargetPercent ~/ 100;

/// The time one render may take: a minute to start plus
/// [publishRenderSecondsPerClipSecond] per second of clip, scaled by pixels
/// (against 1920x1080), frame rate (against 30), tone-mapping and
/// [costFactor], kept between [publishRenderTimeoutFloor] and
/// [publishRenderTimeoutCeiling]. An unknown duration gets the ceiling.
///
/// Pixels and frame rate are the larger of the output ([width], [height],
/// [frameRate]) and the input ([inputWidth], [inputHeight],
/// [inputFrameRate]), when given: phones spend most of a render decoding, so
/// a 1080p copy of a 4K source gets a 4K-sized budget.
Duration publishVideoRenderTimeout({
  required double? durationSeconds,
  required int width,
  required int height,
  required int frameRate,
  int? inputWidth,
  int? inputHeight,
  double? inputFrameRate,
  bool toneMap = false,
  double costFactor = 1,
}) {
  final duration = durationSeconds;
  if (duration == null || !duration.isFinite || duration <= 0) {
    return publishRenderTimeoutCeiling;
  }
  final inputPixels = inputWidth != null &&
          inputHeight != null &&
          inputWidth > 0 &&
          inputHeight > 0
      ? inputWidth * inputHeight
      : 0;
  final pixels =
      math.max(1.0, math.max(width * height, inputPixels) / (1920 * 1080));
  final inputRate = _validRate(inputFrameRate) ?? 0;
  final rate = math.max(1.0, math.max(frameRate.toDouble(), inputRate) / 30);
  final seconds = 60 +
      duration *
          publishRenderSecondsPerClipSecond *
          pixels *
          rate *
          (toneMap ? publishToneMapRenderCost : 1) *
          costFactor;
  final timeout = Duration(milliseconds: (seconds * 1000).round());
  if (timeout < publishRenderTimeoutFloor) return publishRenderTimeoutFloor;
  if (timeout > publishRenderTimeoutCeiling) return publishRenderTimeoutCeiling;
  return timeout;
}

/// Media time FFmpeg has processed, from its `-progress` output, whose later
/// blocks supersede earlier ones. `out_time_ms` is microseconds in FFmpeg.
double? readFfmpegProgressSeconds(String content) {
  final values = <String, String>{};
  for (final line in content.split(RegExp(r'\r?\n'))) {
    final separator = line.indexOf('=');
    if (separator > 0) {
      values[line.substring(0, separator)] = line.substring(separator + 1);
    }
  }
  final microseconds =
      int.tryParse(values['out_time_us'] ?? values['out_time_ms'] ?? '');
  if (microseconds != null) {
    return microseconds / Duration.microsecondsPerSecond;
  }
  final parts = (values['out_time'] ?? '').split(':');
  if (parts.length != 3) return null;
  final hours = int.tryParse(parts[0]);
  final minutes = int.tryParse(parts[1]);
  final seconds = double.tryParse(parts[2]);
  if (hours == null || minutes == null || seconds == null) return null;
  return hours * 3600 + minutes * 60 + seconds;
}

/// The upload content type of a file in [container] (FFprobe `format_name`)
/// with MP4 brand [majorBrand]: `video/mp4` for MP4, `video/quicktime` for a
/// QuickTime MOV (brand `qt`), `video/webm` or `video/x-matroska` for those,
/// else from the file name's extension. MP4 and MOV share one FFprobe
/// format name, so only the brand (or extension) tells them apart.
String publishVideoContentType({
  required String? container,
  required String? majorBrand,
  required String fileName,
}) {
  final names = container?.split(',').map((name) => name.trim()) ?? const [];
  final extension = RegExp(r'\.([^./\\]+)$')
      .firstMatch(fileName.trim().toLowerCase())
      ?.group(1);
  if (names.contains('mov') || names.contains('mp4')) {
    final brand = majorBrand?.trim().toLowerCase();
    if (brand != null && brand.isNotEmpty) {
      return brand == 'qt' ? 'video/quicktime' : 'video/mp4';
    }
    return extension == 'mov' || extension == 'qt'
        ? 'video/quicktime'
        : 'video/mp4';
  }
  if (names.contains('webm') || names.contains('matroska')) {
    return extension == 'webm' ? 'video/webm' : 'video/x-matroska';
  }
  return switch (extension) {
    'mp4' || 'm4v' => 'video/mp4',
    'mov' || 'qt' => 'video/quicktime',
    'webm' => 'video/webm',
    'mkv' => 'video/x-matroska',
    _ => 'application/octet-stream',
  };
}

/// Half the cap: the lowest video rate for this output size and rate. An
/// encode lowers it to 1.5 times a known source rate, and a file limit may
/// force less.
int publishVideoBitrateFloor({
  required int width,
  required int height,
  required int frameRate,
}) =>
    publishVideoBitrateCap(
        width: width, height: height, frameRate: frameRate) ~/
    2;

/// The most video bits per second that keep a file of [durationSeconds]
/// within [publishFileBudgetRatio] of [maxFileBytes], or null when either is
/// unknown.
int? publishVideoBitsPerSecondForFile({
  required int? maxFileBytes,
  required double durationSeconds,
  int audioBitsPerSecond = 0,
}) {
  if (maxFileBytes == null ||
      maxFileBytes <= 0 ||
      !durationSeconds.isFinite ||
      durationSeconds <= 0) {
    return null;
  }
  return (maxFileBytes * publishFileBudgetRatio * 8 / durationSeconds -
          audioBitsPerSecond)
      .floor();
}

/// The floor an encode of [source] actually uses: the output's floor, but
/// never more than 1.5 times the source's own rate, so a light clip is not
/// inflated. An unknown source rate keeps the output's floor.
int _sourceFloor(PublishVideoSource source, int cap) {
  final floor = cap ~/ 2;
  final sourceRate = source.estimatedVideoBitsPerSecond;
  return sourceRate == null
      ? floor
      : math.min(floor, (sourceRate * 1.5).round());
}

int _cappedRate(int width, int height, int frameRate, int? maxVideo) {
  final cap = publishVideoBitrateCap(
      width: width, height: height, frameRate: frameRate);
  return maxVideo != null && maxVideo < cap ? maxVideo : cap;
}

/// The video bitrate for one encode of [source]: the source's own rate plus
/// 25 percent, kept between the floor and cap for this output, then lowered
/// so the file fits [maxFileBytes]. The floor is at most 1.5 times the
/// source's rate, so a light source is never inflated to the output floor.
/// Only the file limit may go below that floor; callers re-plan a
/// larger-than-1080p frame at 1080p class instead. An unknown source rate
/// uses the cap. Rounded down to whole kilobits.
int targetVideoBitsPerSecond({
  required PublishVideoSource source,
  required int width,
  required int height,
  required int frameRate,
  int audioBitsPerSecond = 0,
  int? maxFileBytes,
  double? durationSeconds,
  int? maxVideoBitsPerSecond,
}) {
  final cap = _cappedRate(width, height, frameRate, maxVideoBitsPerSecond);
  final floor = _sourceFloor(source, cap);
  final sourceRate = source.estimatedVideoBitsPerSecond;
  var rate = sourceRate == null
      ? cap
      : math.min(cap, math.max(floor, (sourceRate * 1.25).round()));
  final fit = publishVideoBitsPerSecondForFile(
    maxFileBytes: maxFileBytes,
    durationSeconds: durationSeconds ?? source.durationSeconds,
    audioBitsPerSecond: audioBitsPerSecond,
  );
  if (fit != null && rate > fit) rate = fit;
  return math.max(_minimumVideoBitsPerSecond, rate ~/ 1000 * 1000);
}

/// TikTok's 360-4096 rule: scale uniformly, rounding to even pixels. Returns
/// null for an aspect so extreme that both limits cannot hold without
/// cropping or padding.
({int width, int height})? tikTokPreparedSize(int width, int height) {
  if (width < 2 || height < 2) return null;
  final shortest = math.min(width, height);
  final longest = math.max(width, height);
  final numerator = shortest < publishVideoMinSide
      ? publishVideoMinSide
      : (longest > publishVideoMaxSide ? publishVideoMaxSide : 1);
  final denominator = shortest < publishVideoMinSide
      ? shortest
      : (longest > publishVideoMaxSide ? longest : 1);
  final preparedWidth = width * numerator ~/ denominator ~/ 2 * 2;
  final preparedHeight = height * numerator ~/ denominator ~/ 2 * 2;
  if (preparedWidth < publishVideoMinSide ||
      preparedHeight < publishVideoMinSide ||
      preparedWidth > publishVideoMaxSide ||
      preparedHeight > publishVideoMaxSide) {
    return null;
  }
  return (width: preparedWidth, height: preparedHeight);
}

/// The frame of every prepared main file: TikTok's 360-4096 size
/// ([tikTokPreparedSize]) with the short side at most 1080 pixels. Short
/// videos are shown at about 1080p on every destination, so a larger file
/// would only take longer to prepare and upload (owner decision 2026-12-02).
/// Null when no uniform scale fits TikTok's limits.
({int width, int height})? publishMainSize(int width, int height) {
  final prepared = tikTokPreparedSize(width, height);
  if (prepared == null) return null;
  return publishShortSideClassSize(prepared.width, prepared.height);
}

int _even(double value) => math.max(2, (value / 2).round() * 2);

/// Keeps a frame whose short side is at most [maxShortSide] at its own even
/// size; scales a larger one so the short side equals [maxShortSide] with the
/// same aspect. Capping the short side keeps tall 1080x2400 recordings at
/// full width.
({int width, int height}) publishShortSideClassSize(int width, int height,
    {int maxShortSide = publish1080ClassShortSide}) {
  final shortSide = math.min(width, height);
  if (shortSide <= maxShortSide) {
    return (width: width ~/ 2 * 2, height: height ~/ 2 * 2);
  }
  final scale = maxShortSide / shortSide;
  return width <= height
      ? (width: maxShortSide, height: _even(height * scale))
      : (width: _even(width * scale), height: maxShortSide);
}

/// The compact copy: 1080p class, at most 1920 wide, same aspect, never
/// enlarged.
({int width, int height}) publishCompactSize(int width, int height) {
  final size = publishShortSideClassSize(width, height);
  if (size.width <= publishCompactMaxWidth) return size;
  return (
    width: publishCompactMaxWidth,
    height: _even(size.height * publishCompactMaxWidth / size.width),
  );
}

bool _sameFrameRate(double? value, int target) =>
    value != null && (value - target).abs() < publishFrameRateTolerance;

/// 9:16 within 2 percent, the same rule as the composer's 9:16 check.
bool isPublishNineBySixteen(int width, int height) {
  if (width < 1 || height < 1 || height <= width) return false;
  final expectedHeight = width * 16 / 9;
  return (height - expectedHeight).abs() <= expectedHeight * 0.02;
}

/// Where the scaled picture sits inside a padded output frame.
class PublishVideoCanvas {
  const PublishVideoCanvas({
    required this.width,
    required this.height,
    required this.x,
    required this.y,
  });

  final int width;
  final int height;

  /// Left and top offsets of the picture, even for 4:2:0 chroma.
  final int x;
  final int y;
}

/// How a landscape clip is shown on the vertical (9:16) screens every
/// destination plays Reels and Shorts on, as the seller chose on the clip
/// step (owner request 2026-12-10). It changes nothing for a clip that is
/// not landscape.
enum PublishPictureFit {
  /// The whole picture, with black above and below on a vertical screen.
  /// The default, also for a seller who never opens the choice.
  whole,

  /// The middle of the picture fills a 9:16 frame; the left and right edges
  /// are cut off.
  fill;

  /// The value a draft stores, or null for [whole], which drafts leave out.
  String? get draftValue => this == fill ? name : null;

  /// [fill] only for the stored `fill`; anything else (absent, unknown, or
  /// from a later build) is [whole].
  static PublishPictureFit fromDraftValue(Object? value) =>
      value == fill.name ? fill : whole;
}

/// One encode. Every output is H.264 video at a constant [frameRate] with
/// AAC audio when the source has audio, in an MP4 with faststart.
class PublishVideoEncodeSpec {
  const PublishVideoEncodeSpec({
    required this.variant,
    required this.width,
    required this.height,
    this.canvas,
    required this.frameRate,
    required this.videoBitsPerSecond,
    this.audioBitsPerSecond = publishAudioBitsPerSecond,
    this.audioSampleRate,
    this.audioChannels,
    this.toneMapHdr = false,
    required this.maxFileBytes,
    this.maxVideoBitsPerSecond,
    this.cropToFill = false,
    this.fillContent,
  });

  final PublishVideoVariant variant;

  /// The picture after scaling. It is the whole output frame unless
  /// [canvas] pads it with black.
  final int width;
  final int height;
  final PublishVideoCanvas? canvas;

  /// The middle of the source's picture is cut to this spec's shape before
  /// it is scaled, so it fills [width] x [height] ([PublishPictureFit.fill]).
  /// False keeps the whole picture, never cropped.
  final bool cropToFill;

  /// With [cropToFill], the picture between black bars baked into the
  /// source's frame: its middle is cut instead of the whole frame's. Null
  /// cuts the middle of the whole frame.
  final PictureContentBox? fillContent;
  final int frameRate;
  final int videoBitsPerSecond;
  final int audioBitsPerSecond;

  /// Null keeps the source's sample rate and channel layout.
  final int? audioSampleRate;
  final int? audioChannels;

  /// Convert PQ/HLG video to SDR BT.709.
  final bool toneMapHdr;

  /// The output is rejected before upload when larger than this.
  final int maxFileBytes;

  /// A destination's hard video bitrate limit (Instagram's 25 Mbps) when
  /// this file may go there. The encode aims at [publishVideoLimitTarget]
  /// of it; a render measured above it is made once more at a lower rate.
  final int? maxVideoBitsPerSecond;

  int get outputWidth => canvas?.width ?? width;
  int get outputHeight => canvas?.height ?? height;

  /// A frame whose short side is above 1080 pixels.
  bool get isAbove1080Class =>
      math.min(outputWidth, outputHeight) > publish1080ClassShortSide;

  PublishVideoEncodeSpec copyWith({
    int? width,
    int? height,
    int? videoBitsPerSecond,
    bool? toneMapHdr,
    int? audioSampleRate,
    int? audioChannels,
  }) =>
      PublishVideoEncodeSpec(
        variant: variant,
        width: width ?? this.width,
        height: height ?? this.height,
        canvas: canvas,
        frameRate: frameRate,
        videoBitsPerSecond: videoBitsPerSecond ?? this.videoBitsPerSecond,
        audioBitsPerSecond: audioBitsPerSecond,
        audioSampleRate: audioSampleRate ?? this.audioSampleRate,
        audioChannels: audioChannels ?? this.audioChannels,
        toneMapHdr: toneMapHdr ?? this.toneMapHdr,
        maxFileBytes: maxFileBytes,
        maxVideoBitsPerSecond: maxVideoBitsPerSecond,
        cropToFill: cropToFill,
        fillContent: fillContent,
      );
}

/// The same encode at 1080p class, for one retry when a phone's hardware
/// encoder cannot produce a larger frame. Null when [spec] is already 1080p
/// class or padded to a canvas.
PublishVideoEncodeSpec? publishVideoSpecAt1080Class(
    PublishVideoEncodeSpec spec, PublishVideoSource source) {
  if (!spec.isAbove1080Class || spec.canvas != null) return null;
  final size = publishShortSideClassSize(spec.width, spec.height);
  return spec.copyWith(
    width: size.width,
    height: size.height,
    videoBitsPerSecond: targetVideoBitsPerSecond(
      source: source,
      width: size.width,
      height: size.height,
      frameRate: spec.frameRate,
      audioBitsPerSecond: source.hasAudio ? spec.audioBitsPerSecond : 0,
      maxFileBytes: spec.maxFileBytes,
      maxVideoBitsPerSecond: _targetCeiling(spec.maxVideoBitsPerSecond),
    ),
  );
}

int? _targetCeiling(int? limit) =>
    limit == null ? null : publishVideoLimitTarget(limit);

/// The rate a phone falls back to when its encoder cannot keep [frameRate]:
/// half of it, so motion keeps an even rhythm (60 to 30, 50 to 25). Null for
/// 30 FPS and below.
int? publishLowerFrameRate(int frameRate) => switch (frameRate) {
      60 => 30,
      50 => 25,
      _ => null,
    };

/// The same encode at [publishLowerFrameRate], for one retry when a phone's
/// hardware encoder cannot keep a higher rate. The bitrate is chosen again
/// for that rate. Null when there is no lower rate.
PublishVideoEncodeSpec? publishVideoSpecAtLowerFrameRate(
    PublishVideoEncodeSpec spec, PublishVideoSource source) {
  final frameRate = publishLowerFrameRate(spec.frameRate);
  if (frameRate == null) return null;
  return PublishVideoEncodeSpec(
    variant: spec.variant,
    width: spec.width,
    height: spec.height,
    canvas: spec.canvas,
    frameRate: frameRate,
    videoBitsPerSecond: targetVideoBitsPerSecond(
      source: source,
      width: spec.width,
      height: spec.height,
      frameRate: frameRate,
      audioBitsPerSecond: source.hasAudio ? spec.audioBitsPerSecond : 0,
      maxFileBytes: spec.maxFileBytes,
      maxVideoBitsPerSecond: _targetCeiling(spec.maxVideoBitsPerSecond),
    ),
    audioBitsPerSecond: spec.audioBitsPerSecond,
    audioSampleRate: spec.audioSampleRate,
    audioChannels: spec.audioChannels,
    toneMapHdr: spec.toneMapHdr,
    maxFileBytes: spec.maxFileBytes,
    maxVideoBitsPerSecond: spec.maxVideoBitsPerSecond,
    cropToFill: spec.cropToFill,
    fillContent: spec.fillContent,
  );
}

/// The same encode at [publishVideoOverLimitBitratePercent] of its bitrate,
/// for one retry when the render measured above
/// [PublishVideoEncodeSpec.maxVideoBitsPerSecond].
PublishVideoEncodeSpec publishVideoSpecAtLowerBitrate(
        PublishVideoEncodeSpec spec) =>
    spec.copyWith(
      videoBitsPerSecond: math.max(
          _minimumVideoBitsPerSecond,
          spec.videoBitsPerSecond *
              publishVideoOverLimitBitratePercent ~/
              100 ~/
              1000 *
              1000),
    );

/// The original may be sent to TikTok untouched: H.264, AAC or silent,
/// exactly constant at a target rate (average and stream rate agree), each
/// side 360-4096 with the short side at most 1080 ([publishMainSize]), SDR,
/// MP4/MOV, and within the upload limit.
bool isPublishVideoPassthroughEligible(PublishVideoSource source,
    {int uploadMaxBytes = publishUploadMaxBytes}) {
  final average = _validRate(source.averageFrameRate);
  final real = _validRate(source.realFrameRate);
  final target =
      targetFrameRate(averageFrameRate: average, realFrameRate: real);
  bool inRange(int side) =>
      side >= publishVideoMinSide && side <= publishVideoMaxSide;
  return source.videoCodec == 'h264' &&
      (!source.hasAudio || source.audioCodec == 'aac') &&
      _sameFrameRate(average, target) &&
      _sameFrameRate(real, target) &&
      inRange(source.width) &&
      inRange(source.height) &&
      !source.isAbove1080Class &&
      !source.isHdr &&
      source.hasSquarePixels &&
      source._isMp4OrMov &&
      source.sizeBytes > 0 &&
      source.sizeBytes <= uploadMaxBytes;
}

PublishVideoEncodeSpec _encodeSpec({
  required PublishVideoVariant variant,
  required PublishVideoSource source,
  required ({int width, int height}) size,
  PublishVideoCanvas? canvas,
  required int frameRate,
  required int maxFileBytes,
  int? videoBitrateLimit,
  bool compactAudio = false,
}) {
  final audio = source.hasAudio ? publishAudioBitsPerSecond : 0;
  return PublishVideoEncodeSpec(
    cropToFill: source is _FilledPublishVideoSource,
    fillContent:
        source is _FilledPublishVideoSource ? source.content : null,
    variant: variant,
    width: size.width,
    height: size.height,
    canvas: canvas,
    frameRate: frameRate,
    // Black bars cost almost nothing to encode, so a padded frame is rated
    // by its picture, not by the whole canvas.
    videoBitsPerSecond: targetVideoBitsPerSecond(
      source: source,
      width: size.width,
      height: size.height,
      frameRate: frameRate,
      audioBitsPerSecond: audio,
      maxFileBytes: maxFileBytes,
      maxVideoBitsPerSecond: _targetCeiling(videoBitrateLimit),
    ),
    audioSampleRate: compactAudio ? publishCompactAudioSampleRate : null,
    audioChannels: compactAudio ? publishCompactAudioChannels : null,
    toneMapHdr: source.isHdr,
    maxFileBytes: maxFileBytes,
    maxVideoBitsPerSecond: videoBitrateLimit,
  );
}

PublishVideoEncodeSpec? _mainSpec(
    PublishVideoSource source, int frameRate, int uploadMaxBytes,
    {int? videoBitrateLimit}) {
  // Every main is 1080p class at most: the destinations show short videos
  // at about 1080p, and a 4K file takes far longer to prepare and upload.
  final size = publishMainSize(source.width, source.height);
  if (size == null) return null;
  return _encodeSpec(
    variant: PublishVideoVariant.main,
    source: source,
    size: size,
    frameRate: frameRate,
    maxFileBytes: uploadMaxBytes,
    videoBitrateLimit: videoBitrateLimit,
  );
}

/// TikTok's main file for [source] (what [planPublishVideos] plans with
/// TikTok alone), kept within the limits of [caps] when given: its
/// [PublishVideoEncodeSpec.maxFileBytes] (and never above [uploadMaxBytes]),
/// its [PublishVideoEncodeSpec.maxVideoBitsPerSecond], and its AAC sample
/// rate and channels. The frame size and rate still come from [source].
/// Null when no uniform scale fits TikTok's 360-4096 limits.
PublishVideoEncodeSpec? publishMainSpecWithinCaps(
  PublishVideoSource source, {
  PublishVideoEncodeSpec? caps,
  int uploadMaxBytes = publishUploadMaxBytes,
}) {
  final frameRate = targetFrameRate(
      averageFrameRate: source.averageFrameRate,
      realFrameRate: source.realFrameRate);
  final spec = _mainSpec(
    source,
    frameRate,
    caps == null ? uploadMaxBytes : math.min(uploadMaxBytes, caps.maxFileBytes),
    videoBitrateLimit: caps?.maxVideoBitsPerSecond,
  );
  return caps == null
      ? spec
      : spec?.copyWith(
          audioSampleRate: caps.audioSampleRate,
          audioChannels: caps.audioChannels);
}

/// A main file that would be uploaded with its source's own streams is
/// worth encoding again once its video rate is at least this share of the
/// rate the encode uses (owner decision 2026-12-12): a phone records
/// 1080p30 at about 17-20 Mbps, while 8 Mbps is the recommended upload rate,
/// so the upload is about half as big.
const publishShrinkMinimumRatePercent = 150;

/// A smaller main is used only when it is at most this share of the file it
/// replaces; otherwise the untouched file, which looks better, is sent.
const publishShrinkMaximumSizePercent = 85;

/// The encode that makes a smaller main from [source], a file whose own
/// streams would otherwise be uploaded: the 1080p-class main
/// [planPublishVideos] plans for it, at the recommended rate for its size and
/// frame rate (8 Mbps for 1080p up to 30 FPS, 12 Mbps above), kept under
/// Instagram's hard limit when Instagram or Threads takes main
/// ([forInstagram]). Null when [source] is not worth shrinking or is left to
/// the send's own rules: its video rate is unknown or below
/// [publishShrinkMinimumRatePercent] of the encode's, it is HDR, above
/// 1080p class or in non-square pixels, or no uniform size fits it.
PublishVideoEncodeSpec? publishShrinkSpec(
  PublishVideoSource source, {
  required bool forInstagram,
  int uploadMaxBytes = publishUploadMaxBytes,
}) {
  final rate = source.estimatedVideoBitsPerSecond;
  if (rate == null ||
      source.isHdr ||
      source.isAbove1080Class ||
      !source.hasSquarePixels) {
    return null;
  }
  final spec = _mainSpec(
    source,
    targetFrameRate(
        averageFrameRate: source.averageFrameRate,
        realFrameRate: source.realFrameRate),
    uploadMaxBytes,
    videoBitrateLimit: forInstagram ? instagramReelsMaxVideoBitsPerSecond : null,
  );
  if (spec == null ||
      rate * 100 < spec.videoBitsPerSecond * publishShrinkMinimumRatePercent) {
    return null;
  }
  return spec;
}

PublishVideoEncodeSpec _compactSpec(
        PublishVideoSource source, int frameRate, int uploadMaxBytes) =>
    _encodeSpec(
      variant: PublishVideoVariant.compact,
      source: source,
      size: publishCompactSize(source.width, source.height),
      frameRate: frameRate,
      maxFileBytes: math.min(instagramReelsMaxFileBytes, uploadMaxBytes),
      // Compact exists for Instagram and Facebook, so it always keeps under
      // Instagram's hard limit.
      videoBitrateLimit: instagramReelsMaxVideoBitsPerSecond,
      compactAudio: true,
    );

PublishVideoEncodeSpec _portraitSpec(
    PublishVideoSource source, int frameRate, int uploadMaxBytes) {
  const canvasWidth = publishPortraitCanvasWidth;
  const canvasHeight = publishPortraitCanvasHeight;
  final scale =
      math.min(canvasWidth / source.width, canvasHeight / source.height);
  final width = math.min(canvasWidth, _even(source.width * scale));
  final height = math.min(canvasHeight, _even(source.height * scale));
  return _encodeSpec(
    variant: PublishVideoVariant.portrait,
    source: source,
    size: (width: width, height: height),
    canvas: PublishVideoCanvas(
      width: canvasWidth,
      height: canvasHeight,
      x: (canvasWidth - width) ~/ 2 ~/ 2 * 2,
      y: (canvasHeight - height) ~/ 2 ~/ 2 * 2,
    ),
    frameRate: frameRate,
    maxFileBytes: uploadMaxBytes,
    compactAudio: true,
  );
}

/// Metadata the rendered file is expected to have. The size is a deliberate
/// over-estimate so a borderline file is not sent where it may not fit.
PublishMediaMetadata _expectedMedia(
        PublishVideoEncodeSpec spec, PublishVideoSource source) =>
    PublishMediaMetadata(
      durationSeconds: source.durationSeconds,
      width: spec.outputWidth,
      height: spec.outputHeight,
      sizeBytes: math.max(
          1,
          ((spec.videoBitsPerSecond +
                      (source.hasAudio ? spec.audioBitsPerSecond : 0)) *
                  source.durationSeconds /
                  8 /
                  publishFileBudgetRatio)
              .ceil()),
      hasAudio: source.hasAudio,
      videoCodec: 'h264',
      audioCodec: source.hasAudio ? 'aac' : null,
      fps: spec.frameRate.toDouble(),
      realFps: spec.frameRate.toDouble(),
      sampleRate: spec.audioSampleRate ?? source.audioSampleRate,
      channels: spec.audioChannels ?? source.audioChannels,
      container: publishRenderedContainer,
      videoBitRate: spec.videoBitsPerSecond,
    );

PublishMediaMetadata _sourceMedia(PublishVideoSource source) =>
    PublishMediaMetadata(
      durationSeconds: source.durationSeconds,
      width: source.width,
      height: source.height,
      sizeBytes: source.sizeBytes,
      hasAudio: source.hasAudio,
      videoCodec: source.videoCodec,
      audioCodec: source.audioCodec,
      fps: source.frameRate,
      realFps: _validRate(source.realFrameRate),
      sampleRate: source.audioSampleRate,
      channels: source.audioChannels,
      container: source.container,
      videoBitRate: source.estimatedVideoBitsPerSecond,
      colorTransfer: source.colorTransfer,
      pixelAspectRatio: source.pixelAspectRatio,
    );

/// Instagram takes this file: the publish preflight passes (a duration
/// problem is not fixed by another copy, so it is left to that check) and
/// the video rate is within Instagram's limit. An untouched original is
/// judged by its measured rate against the hard limit; an encode for
/// Instagram aims at [instagramReelsTargetVideoBitsPerSecond].
bool _instagramAccepts(PublishMediaMetadata media) {
  final problem = validatePlatformMediaPreflight(
      platform: SocialPlatform.instagramReels, media: media);
  if (problem != null && problem.code != 'INSTAGRAM_DURATION_INVALID') {
    return false;
  }
  final rate = media.videoBitRate;
  return rate == null || rate <= instagramReelsMaxVideoBitsPerSecond;
}

/// Threads takes the file Instagram would take (2026-12-01): both are Meta
/// destinations, and the API is sent the Instagram file for Threads, so the
/// two always get the same file from one source.
bool threadsAcceptsVideo(PublishMediaMetadata media) => _instagramAccepts(media);

/// Facebook Reels takes a 9:16 file of 1080p class at 24-60 FPS in H.264
/// or HEVC. 23.976 FPS counts as 24.
bool facebookReelsAcceptsVideo(PublishMediaMetadata media) {
  final width = media.width;
  final height = media.height;
  final fps = media.fps;
  return width != null &&
      height != null &&
      isPublishNineBySixteen(width, height) &&
      math.min(width, height) <= publish1080ClassShortSide &&
      fps != null &&
      fps >= 23.97 &&
      fps <= 60 + publishFrameRateTolerance &&
      (media.videoCodec == 'h264' || media.videoCodec == 'hevc');
}

/// [source] as [PublishPictureFit.fill] renders it: the middle of its
/// picture ([content] when it sits between black bars) cut to 9:16 and
/// scaled to the 1080x1920 portrait canvas, in square pixels. Every spec
/// planned from it crops to fill ([PublishVideoEncodeSpec.cropToFill]), and
/// it never passes through.
class _FilledPublishVideoSource extends PublishVideoSource {
  _FilledPublishVideoSource(PublishVideoSource source, {this.content})
      : super(
          width: publishPortraitCanvasWidth,
          height: publishPortraitCanvasHeight,
          durationSeconds: source.durationSeconds,
          sizeBytes: source.sizeBytes,
          averageFrameRate: source.averageFrameRate,
          realFrameRate: source.realFrameRate,
          videoCodec: source.videoCodec,
          videoBitRate: source.videoBitRate,
          formatBitRate: source.formatBitRate,
          hasAudio: source.hasAudio,
          audioCodec: source.audioCodec,
          audioBitRate: source.audioBitRate,
          audioSampleRate: source.audioSampleRate,
          audioChannels: source.audioChannels,
          container: source.container,
          colorTransfer: source.colorTransfer,
        );

  final PictureContentBox? content;
}

/// Which files to make for one post and which file each destination gets.
class PublishVideoPlan {
  const PublishVideoPlan({
    required this.main,
    required this.mainMayPassThrough,
    required this.mainUnsupported,
    required this.compact,
    required this.portrait,
    required this.platformVariants,
  });

  /// How to prepare `videoS3Key`. Null uploads the source untouched: an SDR
  /// clip of 1080p class or smaller without TikTok, or a clip whose shape
  /// fits no uniform TikTok scale.
  final PublishVideoEncodeSpec? main;

  /// The source already meets TikTok's rules, so the preparer may return it
  /// as main without re-encoding.
  final bool mainMayPassThrough;

  /// Main must be prepared, but no uniform scale fits TikTok's 360-4096
  /// limits. The post cannot go to TikTok with this clip.
  final bool mainUnsupported;
  final PublishVideoEncodeSpec? compact;
  final PublishVideoEncodeSpec? portrait;

  /// The file each selected destination receives.
  final Map<SocialPlatform, PublishVideoVariant> platformVariants;

  PublishVideoEncodeSpec? specFor(PublishVideoVariant variant) =>
      switch (variant) {
        PublishVideoVariant.main => main,
        PublishVideoVariant.compact => compact,
        PublishVideoVariant.portrait => portrait,
      };

  /// Extra files to prepare and upload besides main, in a stable order.
  List<PublishVideoVariant> get extraVariants => [
        if (compact != null) PublishVideoVariant.compact,
        if (portrait != null) PublishVideoVariant.portrait,
      ];
}

/// Plans the files for one post from its [source] (the original, or a
/// trimmed part of it).
///
/// [mainMustBePrepared] is true when TikTok is selected: main is then the
/// prepared file (or the source passed through when it already complies).
/// Every prepared main is 1080p class at most ([publishMainSize]). An HDR
/// source, one above 1080p class, or one stored in non-square pixels is
/// prepared as well when TikTok is not selected, so every destination gets
/// the SDR 1080p-class square-pixel main and its file is chosen from that
/// main; when no uniform TikTok scale fits, such a clip
/// stays untouched and is not reported as unsupported. Otherwise main is the
/// source untouched. Instagram gets main when main
/// passes its preflight, else compact. Facebook gets portrait when the clip
/// is not 9:16, else main when main suits Facebook, else compact. YouTube
/// gets portrait for a landscape clip, else main. Every other destination,
/// TikTok included, gets main.
///
/// With [PublishPictureFit.fill] a landscape [source] is planned as the
/// 1080x1920 picture its cut middle makes ([_FilledPublishVideoSource]):
/// main is always prepared, never passed through, and every destination
/// takes that one 9:16 file unless Instagram's limits need compact. So is a
/// source whose frame is not landscape when [fillContent] (its picture, read
/// by `readPictureContent`) is a wide picture between black bars
/// ([widePictureInBars]): the middle of that picture is cut.
PublishVideoPlan planPublishVideos({
  required PublishVideoSource source,
  required Set<SocialPlatform> platforms,
  required bool mainMustBePrepared,
  PublishPictureFit fit = PublishPictureFit.whole,
  PictureContentBox? fillContent,
  int uploadMaxBytes = publishUploadMaxBytes,
}) {
  final content = source.isLandscape
      ? null
      : widePictureInBars(fillContent, frameShape: source.squarePixelShape);
  final fills = fit == PublishPictureFit.fill &&
      (source.isLandscape || content != null);
  if (fills) source = _FilledPublishVideoSource(source, content: content);
  final frameRate = targetFrameRate(
      averageFrameRate: source.averageFrameRate,
      realFrameRate: source.realFrameRate);
  var main = fills ||
          mainMustBePrepared ||
          source.isHdr ||
          source.isAbove1080Class ||
          !source.hasSquarePixels
      ? _mainSpec(source, frameRate, uploadMaxBytes)
      : null;
  // A prepared main narrow enough for Instagram may be Instagram's file, so
  // it keeps under Instagram's limit. Wider mains go to Instagram as compact.
  // Threads takes Instagram's file, so it counts as Instagram here.
  if (main != null &&
      (platforms.contains(SocialPlatform.instagramReels) ||
          platforms.contains(SocialPlatform.threads)) &&
      main.outputWidth <= publishCompactMaxWidth) {
    main = _mainSpec(source, frameRate, uploadMaxBytes,
        videoBitrateLimit: instagramReelsMaxVideoBitsPerSecond);
  }
  final passThrough = main != null &&
      !fills &&
      isPublishVideoPassthroughEligible(source, uploadMaxBytes: uploadMaxBytes);
  final mainMedia = main == null || passThrough
      ? _sourceMedia(source)
      : _expectedMedia(main, source);
  final mainWidth = mainMedia.width!;
  final mainHeight = mainMedia.height!;

  final variants = <SocialPlatform, PublishVideoVariant>{};
  for (final platform in SocialPlatform.values.where(platforms.contains)) {
    variants[platform] = switch (platform) {
      SocialPlatform.instagramReels ||
      SocialPlatform.threads =>
        _instagramAccepts(mainMedia)
            ? PublishVideoVariant.main
            : PublishVideoVariant.compact,
      SocialPlatform.facebookReels =>
        !isPublishNineBySixteen(mainWidth, mainHeight)
            ? PublishVideoVariant.portrait
            : facebookReelsAcceptsVideo(mainMedia)
                ? PublishVideoVariant.main
                : PublishVideoVariant.compact,
      SocialPlatform.youtubeShorts => mainWidth > mainHeight
          ? PublishVideoVariant.portrait
          : PublishVideoVariant.main,
      _ => PublishVideoVariant.main,
    };
  }
  final usesCompact = variants.containsValue(PublishVideoVariant.compact);
  final usesPortrait = variants.containsValue(PublishVideoVariant.portrait);
  return PublishVideoPlan(
    main: main,
    mainMayPassThrough: passThrough,
    mainUnsupported: mainMustBePrepared && main == null,
    compact:
        usesCompact ? _compactSpec(source, frameRate, uploadMaxBytes) : null,
    portrait:
        usesPortrait ? _portraitSpec(source, frameRate, uploadMaxBytes) : null,
    platformVariants: Map.unmodifiable(variants),
  );
}
