import 'dart:math' as math;

import '../platforms/social_platform.dart';
import 'platform_publish_preflight.dart';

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

/// Instagram accepts up to 25 Mbps of video; the compact copy stays under it.
const instagramReelsMaxVideoBitsPerSecond = 25000000;
const instagramCompactMaxVideoBitsPerSecond = 24000000;

/// Below this the picture is unusable; such a file would not fit anyway.
const _minimumVideoBitsPerSecond = 250000;

/// FFprobe reports rational rates, so compare them with this tolerance.
const publishFrameRateTolerance = .001;

/// Assumed audio rate when a container rate must be split without one.
const _assumedAudioBitsPerSecond = 128000;

const _hdrColorTransfers = {'smpte2084', 'arib-std-b67'};

/// The MP4 demuxer name FFprobe reports for every file PostDee renders.
const publishRenderedContainer = 'mov,mp4,m4a,3gp,3g2,mj2';

/// FFmpeg filters that tone-map PQ or HLG video to SDR BT.709 (needs zimg).
const publishHdrToneMapFilter = 'zscale=t=linear:npl=100,format=gbrpf32le,'
    'zscale=p=bt709,tonemap=tonemap=hable:desat=0,'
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

/// What is known about the file a post starts from (the original or its
/// watermarked copy). Width and height are upright, with rotation applied.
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

  /// PQ (HDR10) or HLG video, which is tone-mapped to SDR when re-encoded.
  bool get isHdr => _hdrColorTransfers.contains(colorTransfer);

  bool get isLandscape => width > height;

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
  final base = shortSide <= 720
      ? 8000000
      : shortSide <= publish1080ClassShortSide
          ? 16000000
          : 40000000;
  return frameRate > 30 ? base * 3 ~/ 2 : base;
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
  });

  final PublishVideoVariant variant;

  /// The picture after scaling, never cropped. It is the whole output frame
  /// unless [canvas] pads it with black.
  final int width;
  final int height;
  final PublishVideoCanvas? canvas;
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
  }) =>
      PublishVideoEncodeSpec(
        variant: variant,
        width: width ?? this.width,
        height: height ?? this.height,
        canvas: canvas,
        frameRate: frameRate,
        videoBitsPerSecond: videoBitsPerSecond ?? this.videoBitsPerSecond,
        audioBitsPerSecond: audioBitsPerSecond,
        audioSampleRate: audioSampleRate,
        audioChannels: audioChannels,
        toneMapHdr: toneMapHdr ?? this.toneMapHdr,
        maxFileBytes: maxFileBytes,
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
    ),
  );
}

/// The same encode at 30 FPS, for one retry when a phone's hardware encoder
/// cannot keep a higher rate. The bitrate is chosen again for 30 FPS. Null
/// when [spec] is already at 30 FPS or below.
PublishVideoEncodeSpec? publishVideoSpecAt30Fps(
    PublishVideoEncodeSpec spec, PublishVideoSource source) {
  if (spec.frameRate <= 30) return null;
  return PublishVideoEncodeSpec(
    variant: spec.variant,
    width: spec.width,
    height: spec.height,
    canvas: spec.canvas,
    frameRate: 30,
    videoBitsPerSecond: targetVideoBitsPerSecond(
      source: source,
      width: spec.width,
      height: spec.height,
      frameRate: 30,
      audioBitsPerSecond: source.hasAudio ? spec.audioBitsPerSecond : 0,
      maxFileBytes: spec.maxFileBytes,
      maxVideoBitsPerSecond: spec.variant == PublishVideoVariant.compact
          ? instagramCompactMaxVideoBitsPerSecond
          : null,
    ),
    audioBitsPerSecond: spec.audioBitsPerSecond,
    audioSampleRate: spec.audioSampleRate,
    audioChannels: spec.audioChannels,
    toneMapHdr: spec.toneMapHdr,
    maxFileBytes: spec.maxFileBytes,
  );
}

/// The original may be sent to TikTok untouched: H.264, AAC or silent,
/// exactly constant at a target rate (average and stream rate agree), each
/// side 360-4096, SDR, MP4/MOV, and within the upload limit.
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
      !source.isHdr &&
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
  int? maxVideoBitsPerSecond,
  bool compactAudio = false,
}) {
  final audio = source.hasAudio ? publishAudioBitsPerSecond : 0;
  return PublishVideoEncodeSpec(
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
      maxVideoBitsPerSecond: maxVideoBitsPerSecond,
    ),
    audioSampleRate: compactAudio ? publishCompactAudioSampleRate : null,
    audioChannels: compactAudio ? publishCompactAudioChannels : null,
    toneMapHdr: source.isHdr,
    maxFileBytes: maxFileBytes,
  );
}

PublishVideoEncodeSpec? _mainSpec(
    PublishVideoSource source, int frameRate, int uploadMaxBytes) {
  final prepared = tikTokPreparedSize(source.width, source.height);
  if (prepared == null) return null;
  // Tone-mapping cost grows with pixels (about 8x a plain scale at 4K), and
  // the destinations show about 1080 wide, so HDR is prepared at 1080p class.
  final size = source.isHdr &&
          math.min(prepared.width, prepared.height) > publish1080ClassShortSide
      ? publishShortSideClassSize(prepared.width, prepared.height)
      : prepared;
  final spec = _encodeSpec(
    variant: PublishVideoVariant.main,
    source: source,
    size: size,
    frameRate: frameRate,
    maxFileBytes: uploadMaxBytes,
  );
  final floor = _sourceFloor(
      source, _cappedRate(size.width, size.height, frameRate, null));
  if (!spec.isAbove1080Class || spec.videoBitsPerSecond >= floor) return spec;
  // A larger-than-1080p file that only fits below its floor would look worse
  // than a 1080p-class encode at the same rate.
  return _encodeSpec(
    variant: PublishVideoVariant.main,
    source: source,
    size: publishShortSideClassSize(size.width, size.height),
    frameRate: frameRate,
    maxFileBytes: uploadMaxBytes,
  );
}

PublishVideoEncodeSpec _compactSpec(
        PublishVideoSource source, int frameRate, int uploadMaxBytes) =>
    _encodeSpec(
      variant: PublishVideoVariant.compact,
      source: source,
      size: publishCompactSize(source.width, source.height),
      frameRate: frameRate,
      maxFileBytes: math.min(instagramReelsMaxFileBytes, uploadMaxBytes),
      maxVideoBitsPerSecond: instagramCompactMaxVideoBitsPerSecond,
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
    );

/// Instagram takes this file: the publish preflight passes (a duration
/// problem is not fixed by another copy, so it is left to that check) and
/// the video rate is within Instagram's limit.
bool _instagramAccepts(PublishMediaMetadata media) {
  final problem = validatePlatformMediaPreflight(
      platform: SocialPlatform.instagramReels, media: media);
  if (problem != null && problem.code != 'INSTAGRAM_DURATION_INVALID') {
    return false;
  }
  final rate = media.videoBitRate;
  return rate == null || rate <= instagramReelsMaxVideoBitsPerSecond;
}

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

  /// How to prepare `videoS3Key`. Null uploads the source untouched.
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

/// Plans the files for one post from its [source] (the original, or the
/// watermarked copy when a watermark is applied).
///
/// [mainMustBePrepared] is true when TikTok is selected: main is then the
/// prepared file (or the source passed through when it already complies).
/// Otherwise main is the source untouched. Instagram gets main when main
/// passes its preflight, else compact. Facebook gets portrait when the clip
/// is not 9:16, else main when main suits Facebook, else compact. YouTube
/// gets portrait for a landscape clip, else main. Every other destination,
/// TikTok included, gets main.
PublishVideoPlan planPublishVideos({
  required PublishVideoSource source,
  required Set<SocialPlatform> platforms,
  required bool mainMustBePrepared,
  int uploadMaxBytes = publishUploadMaxBytes,
}) {
  final frameRate = targetFrameRate(
      averageFrameRate: source.averageFrameRate,
      realFrameRate: source.realFrameRate);
  final main =
      mainMustBePrepared ? _mainSpec(source, frameRate, uploadMaxBytes) : null;
  final passThrough = main != null &&
      isPublishVideoPassthroughEligible(source, uploadMaxBytes: uploadMaxBytes);
  final mainMedia = main == null || passThrough
      ? _sourceMedia(source)
      : _expectedMedia(main, source);
  final mainWidth = mainMedia.width!;
  final mainHeight = mainMedia.height!;

  final variants = <SocialPlatform, PublishVideoVariant>{};
  for (final platform in SocialPlatform.values.where(platforms.contains)) {
    variants[platform] = switch (platform) {
      SocialPlatform.instagramReels => _instagramAccepts(mainMedia)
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
