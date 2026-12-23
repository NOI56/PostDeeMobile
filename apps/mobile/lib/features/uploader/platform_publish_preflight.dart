import 'dart:convert';

import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import 'threads_topic.dart';
import 'uploader_failure_messages.dart';

/// Metadata read from the file that is actually sent, including rendered files.
/// A missing value remains unknown and never implies provider compatibility.
class PublishMediaMetadata {
  const PublishMediaMetadata({
    required this.durationSeconds,
    required this.width,
    required this.height,
    required this.sizeBytes,
    this.hasVideo = true,
    this.hasAudio = false,
    this.videoCodec,
    this.audioCodec,
    this.fps,
    this.sampleRate,
    this.channels,
    this.container,
    this.realFps,
    this.videoBitRate,
    this.formatBitRate,
    this.audioBitRate,
    this.colorTransfer,
    this.pixelAspectRatio,
  });

  final double? durationSeconds;
  final int? width;
  final int? height;
  final int sizeBytes;
  final bool hasVideo;
  final bool hasAudio;
  final String? videoCodec;
  final String? audioCodec;
  final double? fps;
  final int? sampleRate;
  final int? channels;
  final String? container;

  /// FFprobe `r_frame_rate`. [fps] is the average rate, else this rate.
  final double? realFps;

  /// Video stream `bit_rate`.
  final int? videoBitRate;

  /// Container `bit_rate`, which includes audio.
  final int? formatBitRate;

  /// Audio stream `bit_rate`.
  final int? audioBitRate;

  /// Video `color_transfer`, such as `smpte2084` or `arib-std-b67` for HDR.
  final String? colorTransfer;

  /// The width-to-height ratio of one stored pixel when the file's pixels
  /// are not square (`readVideoPixelAspectRatio`); null for square pixels.
  /// [width] and [height] are already the square-pixel picture's size.
  final double? pixelAspectRatio;

  // Fields added after drafts began storing this metadata are written only
  // when known, so a receipt without them keeps its original JSON shape.
  Map<String, Object?> toJson() => {
        'durationSeconds': durationSeconds,
        'width': width,
        'height': height,
        'sizeBytes': sizeBytes,
        'hasVideo': hasVideo,
        'hasAudio': hasAudio,
        'videoCodec': videoCodec,
        'audioCodec': audioCodec,
        'fps': fps,
        'sampleRate': sampleRate,
        'channels': channels,
        'container': container,
        if (realFps != null) 'realFps': realFps,
        if (videoBitRate != null) 'videoBitRate': videoBitRate,
        if (formatBitRate != null) 'formatBitRate': formatBitRate,
        if (audioBitRate != null) 'audioBitRate': audioBitRate,
        if (colorTransfer != null) 'colorTransfer': colorTransfer,
        if (pixelAspectRatio != null) 'pixelAspectRatio': pixelAspectRatio,
      };

  factory PublishMediaMetadata.fromJson(Map<String, Object?> json) {
    const keys = {
      'durationSeconds',
      'width',
      'height',
      'sizeBytes',
      'hasVideo',
      'hasAudio',
      'videoCodec',
      'audioCodec',
      'fps',
      'sampleRate',
      'channels',
      'container',
      'realFps',
      'videoBitRate',
      'formatBitRate',
      'audioBitRate',
      'colorTransfer',
      'pixelAspectRatio',
    };
    if (json.keys.any((key) => !keys.contains(key)) ||
        json['sizeBytes'] is! int ||
        (json['sizeBytes'] as int) <= 0 ||
        json['hasVideo'] is! bool ||
        json['hasAudio'] is! bool) {
      throw const FormatException('Invalid publish media metadata');
    }
    double? positiveDouble(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is num && value.isFinite && value > 0) return value.toDouble();
      throw const FormatException('Invalid publish media metadata');
    }

    int? positiveInt(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is int && value > 0) return value;
      throw const FormatException('Invalid publish media metadata');
    }

    String? boundedString(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is String && value.isNotEmpty && value.length <= 128) {
        return value;
      }
      throw const FormatException('Invalid publish media metadata');
    }

    return PublishMediaMetadata(
      durationSeconds: positiveDouble('durationSeconds'),
      width: positiveInt('width'),
      height: positiveInt('height'),
      sizeBytes: json['sizeBytes'] as int,
      hasVideo: json['hasVideo'] as bool,
      hasAudio: json['hasAudio'] as bool,
      videoCodec: boundedString('videoCodec'),
      audioCodec: boundedString('audioCodec'),
      fps: positiveDouble('fps'),
      sampleRate: positiveInt('sampleRate'),
      channels: positiveInt('channels'),
      container: boundedString('container'),
      realFps: positiveDouble('realFps'),
      videoBitRate: positiveInt('videoBitRate'),
      formatBitRate: positiveInt('formatBitRate'),
      audioBitRate: positiveInt('audioBitRate'),
      colorTransfer: boundedString('colorTransfer'),
      pixelAspectRatio: positiveDouble('pixelAspectRatio'),
    );
  }
}

class PublishPreflightProblem {
  const PublishPreflightProblem({
    required this.code,
    required this.message,
    this.platform,
  });

  final String code;
  final String message;
  final SocialPlatform? platform;
}

class PlatformVideoDurationRule {
  const PlatformVideoDurationRule({
    this.minimumSeconds,
    required this.maximumSeconds,
  });

  final int? minimumSeconds;
  final int maximumSeconds;
}

const tikTokPostDeeMaxDurationSeconds = 600;

/// Threads takes one video of up to 5 minutes (API.md, "Threads").
const threadsMaxDurationSeconds = 300;

/// Threads takes a video file of up to 1 GB.
const threadsMaxVideoBytes = 1000000000;

/// PostDee limits shared by channel guidance and publish preflight.
/// A TikTok account can impose a smaller limit; an unknown or invalid account
/// limit retains PostDee's ceiling until the account is checked. A reminder
/// kind takes its brand's limits (Facebook profiles and groups keep the
/// Page's 90 seconds for now).
PlatformVideoDurationRule? platformVideoDurationRule(
  SocialPlatform platform, {
  int? tikTokMaxDurationSeconds,
}) {
  switch (platform.brand) {
    case SocialPlatform.tiktok:
      return PlatformVideoDurationRule(
        maximumSeconds: tikTokMaxDurationSeconds != null &&
                tikTokMaxDurationSeconds > 0 &&
                tikTokMaxDurationSeconds < tikTokPostDeeMaxDurationSeconds
            ? tikTokMaxDurationSeconds
            : tikTokPostDeeMaxDurationSeconds,
      );
    case SocialPlatform.youtubeShorts:
      return const PlatformVideoDurationRule(maximumSeconds: 180);
    case SocialPlatform.instagramReels:
      return const PlatformVideoDurationRule(
          minimumSeconds: 3, maximumSeconds: 900);
    case SocialPlatform.facebookReels:
      return const PlatformVideoDurationRule(
          minimumSeconds: 3, maximumSeconds: 90);
    case SocialPlatform.threads:
      // Up to 5 minutes; the API leaves this check to the app.
      return const PlatformVideoDurationRule(
          maximumSeconds: threadsMaxDurationSeconds);
    case SocialPlatform.instagramPersonal:
    case SocialPlatform.facebookProfile:
    case SocialPlatform.facebookGroup:
    case SocialPlatform.shopeeVideo:
    case SocialPlatform.lazadaVideo:
      return null;
  }
}

/// Shared duration validation for early channel hints and verified final media.
/// Missing or invalid measurements stay unknown; required-media checks below
/// still reject them before upload.
PublishPreflightProblem? validatePlatformVideoDuration({
  required SocialPlatform platform,
  required double? durationSeconds,
  int? tikTokMaxDurationSeconds,
}) {
  if (durationSeconds == null ||
      !durationSeconds.isFinite ||
      durationSeconds <= 0) {
    return null;
  }
  final rule = platformVideoDurationRule(platform,
      tikTokMaxDurationSeconds: tikTokMaxDurationSeconds);
  if (rule == null ||
      (durationSeconds <= rule.maximumSeconds &&
          (rule.minimumSeconds == null ||
              durationSeconds >= rule.minimumSeconds!))) {
    return null;
  }
  PublishPreflightProblem problem(String code, String message) =>
      PublishPreflightProblem(code: code, message: message, platform: platform);
  // A reminder kind has its brand's limit under its own name
  // (uploader_localizations.dart translates both).
  final name = thaiChannelLabel(platform);

  if (platform == SocialPlatform.youtubeShorts) {
    return problem('YOUTUBE_SHORTS_DURATION_INVALID',
        'YouTube Shorts ต้องใช้คลิปยาวไม่เกิน 3 นาที');
  }
  if (platform.brand == SocialPlatform.instagramReels) {
    return problem('INSTAGRAM_DURATION_INVALID',
        '$name ต้องใช้คลิปยาวตั้งแต่ 3 วินาทีถึง 15 นาที');
  }
  if (platform.brand == SocialPlatform.facebookReels) {
    return problem('FACEBOOK_DURATION_INVALID',
        '$name ต้องใช้คลิปยาวตั้งแต่ 3 วินาทีถึง 1 นาที 30 วินาที');
  }
  if (platform == SocialPlatform.threads) {
    return problem(
        'THREADS_DURATION_INVALID', 'Threads ต้องใช้คลิปยาวไม่เกิน 5 นาที');
  }
  if (platform == SocialPlatform.tiktok) {
    final maximumSeconds = rule.maximumSeconds;
    if (durationSeconds > maximumSeconds) {
      final minutes = maximumSeconds ~/ 60;
      final seconds = maximumSeconds % 60;
      final limit = [
        if (minutes > 0) '$minutes นาที',
        if (seconds > 0) '$seconds วินาที',
      ].join(' ');
      return problem(
          'TIKTOK_DURATION_INVALID', 'TikTok ต้องใช้คลิปยาวไม่เกิน $limit');
    }
  }
  return null;
}

PublishPreflightProblem? validatePlatformPublishPreflight({
  required Set<SocialPlatform> selectedPlatforms,
  required String caption,
  Map<SocialPlatform, String> platformCaptions = const {},
  PublishMediaMetadata? media,
  bool requireMedia = false,
}) {
  PublishPreflightProblem problem(
          SocialPlatform platform, String code, String message) =>
      PublishPreflightProblem(code: code, message: message, platform: platform);

  // Apply limits to the exact trimmed caption that is serialized to the API.
  for (final platform
      in SocialPlatform.values.where(selectedPlatforms.contains)) {
    final text = (platformCaptions[platform] ?? caption).trim();
    if (platform == SocialPlatform.youtubeShorts) {
      if (utf8.encode(text).length > 5000) {
        return problem(platform, 'YOUTUBE_DESCRIPTION_TOO_LONG',
            'แคปชั่นยาวเกินที่ YouTube รับได้ กรุณาย่อแคปชั่นก่อนโพสต์');
      }
      if (text.contains('<') || text.contains('>')) {
        return problem(platform, 'YOUTUBE_DESCRIPTION_INVALID',
            'คำอธิบาย YouTube ห้ามมี < หรือ > กรุณาแก้แคปชั่นก่อนโพสต์');
      }
    } else if (platform.brand == SocialPlatform.instagramReels &&
        text.length > 2200) {
      return problem(platform, 'INSTAGRAM_CAPTION_TOO_LONG',
          'แคปชั่น Instagram ต้องไม่เกิน 2,200 ตัวอักษร');
    } else if (platform.brand == SocialPlatform.facebookReels &&
        text.length > 63206) {
      return problem(platform, 'FACEBOOK_CAPTION_TOO_LONG',
          'แคปชั่น Facebook ต้องไม่เกิน 63,206 ตัวอักษร');
    } else if (platform == SocialPlatform.threads &&
        text.length > threadsCaptionMaxLength) {
      return problem(platform, 'THREADS_CAPTION_TOO_LONG',
          'แคปชั่น Threads ต้องไม่เกิน 500 ตัวอักษร');
    }
  }
  if (!requireMedia) return null;

  for (final platform
      in SocialPlatform.values.where(selectedPlatforms.contains)) {
    final mediaProblem =
        validatePlatformMediaPreflight(platform: platform, media: media);
    if (mediaProblem != null) return mediaProblem;
  }
  return null;
}

/// Checks one destination against the metadata of the exact file it will
/// receive. A post may send different files to different destinations, so
/// call this once per destination with that destination's file. TikTok and
/// destinations without media rules return null; TikTok's file is checked
/// by its preparer.
PublishPreflightProblem? validatePlatformMediaPreflight({
  required SocialPlatform platform,
  required PublishMediaMetadata? media,
}) {
  PublishPreflightProblem problem(
          SocialPlatform platform, String code, String message) =>
      PublishPreflightProblem(code: code, message: message, platform: platform);

  // A reminder kind is checked as its brand: the member hands the same
  // file to that app.
  final rules = platform.brand;
  if (rules != SocialPlatform.youtubeShorts &&
      rules != SocialPlatform.instagramReels &&
      rules != SocialPlatform.facebookReels &&
      rules != SocialPlatform.threads) {
    return null;
  }
  final duration = media?.durationSeconds;
  if (media == null ||
      !media.hasVideo ||
      media.sizeBytes <= 0 ||
      duration == null ||
      !duration.isFinite ||
      duration <= 0 ||
      media.width == null ||
      media.width! <= 0 ||
      media.height == null ||
      media.height! <= 0) {
    return problem(platform, 'PUBLISH_MEDIA_UNVERIFIED',
        'ยังตรวจสอบข้อมูลคลิปสำหรับ ${thaiChannelLabel(platform)} ไม่สำเร็จ กรุณาลองอีกครั้งหรือเลือกคลิปใหม่');
  }
  if (platform == SocialPlatform.threads) {
    // Threads takes MP4 or MOV up to 1 GB. It gets Instagram's file
    // (publish_video_plan.dart), so its other limits are Instagram's.
    final containerNames =
        media.container?.split(',').map((name) => name.trim().toLowerCase());
    if (containerNames == null ||
        !containerNames.any((name) => name == 'mov' || name == 'mp4')) {
      return problem(platform, 'THREADS_CONTAINER_INVALID',
          'Threads ต้องใช้คลิป MOV หรือ MP4 ที่ตรวจสอบรูปแบบไฟล์ได้');
    }
    if (media.sizeBytes > threadsMaxVideoBytes) {
      return problem(platform, 'THREADS_SIZE_INVALID',
          'คลิป Threads ต้องมีขนาดไม่เกิน 1 GB');
    }
  }
  if (rules == SocialPlatform.instagramReels) {
    final containerNames =
        media.container?.split(',').map((name) => name.trim().toLowerCase());
    if (containerNames == null ||
        !containerNames.any((name) => name == 'mov' || name == 'mp4')) {
      return problem(platform, 'INSTAGRAM_CONTAINER_INVALID',
          'Instagram ต้องใช้คลิป MOV หรือ MP4 ที่ตรวจสอบรูปแบบไฟล์ได้');
    }
  }
  final durationProblem = validatePlatformVideoDuration(
    platform: platform,
    durationSeconds: duration,
  );
  if (durationProblem != null) return durationProblem;
  if (rules == SocialPlatform.instagramReels) {
    if (media.sizeBytes > 300000000) {
      return problem(platform, 'INSTAGRAM_SIZE_INVALID',
          'คลิป Instagram ต้องมีขนาดไม่เกิน 300 MB');
    }
    if (media.width! > 1920) {
      return problem(platform, 'INSTAGRAM_WIDTH_INVALID',
          'คลิป Instagram ต้องมีความกว้างไม่เกิน 1,920 พิกเซล');
    }
    final fps = media.fps;
    if (fps == null || !fps.isFinite || fps < 23 || fps > 60) {
      return problem(platform, 'INSTAGRAM_FRAME_RATE_INVALID',
          instagramFileRejectedMessage);
    }
    if (media.videoCodec != 'h264' && media.videoCodec != 'hevc') {
      return problem(platform, 'INSTAGRAM_VIDEO_CODEC_INVALID',
          instagramFileRejectedMessage);
    }
    if (media.hasAudio &&
        (media.audioCodec != 'aac' ||
            media.sampleRate == null ||
            media.sampleRate! <= 0 ||
            media.sampleRate! > 48000 ||
            (media.channels != 1 && media.channels != 2))) {
      return problem(platform, 'INSTAGRAM_AUDIO_INVALID',
          instagramFileRejectedMessage);
    }
  }
  // The provider still checks actual Reel encoding. Facebook Feed Video
  // width limits do not establish Reel compatibility.
  return null;
}
