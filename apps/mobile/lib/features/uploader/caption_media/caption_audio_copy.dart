import 'dart:io';
import 'dart:math' as math;

import 'package:ffmpeg_kit_flutter_new_video/ffprobe_kit.dart';

import 'caption_media_limits.dart';

// The clip's own sound, copied as it is, for AI captions (2026-12-12).
//
// Test Lab measured FFmpeg's AAC encoder taking 6 s on a Galaxy A10 and 14 s
// on a realme C11 for 60 s of sound, both for the Standard sound file and
// inside the Smart preview. Copying the clip's own AAC track takes well under
// a second and keeps its full quality; the price is a somewhat larger upload
// (about 1 MB a minute at 128 kbps), so only sound that stays small is
// copied. Anything else is encoded as before.

/// The largest sound track the Standard sound file copies; above it the sound
/// is encoded (16 kHz mono, 64 kbps). The first 10 minutes at up to about
/// 167 kbps, or 5 minutes at up to 335 kbps. Since the look grew to 10
/// minutes (2026-12-15), louder-bitrate sound on a clip over 5 minutes (for
/// example 256 or 320 kbps) is encoded instead of copied, so it takes longer
/// to prepare on a slow phone.
const captionAudioCopyMaxBytes = 12 * 1024 * 1024;

/// The most sound the Smart preview ever copies, smaller than
/// [captionAudioCopyMaxBytes] so the preview with its pictures stays well
/// inside the AI clip limit: 5 minutes at up to 223 kbps. A longer look
/// leaves less room for sound; see [captionPreviewAudioCopyBudget].
const captionPreviewAudioCopyMaxBytes = 8 * 1024 * 1024;

/// The largest sound track the Smart preview may copy for a look of
/// [lookSeconds]: what is left of [aiCaptionPreviewMaxBytes] after
/// [captionPreviewPictureBytesPerSecond] of pictures for every second, at
/// most [captionPreviewAudioCopyMaxBytes] and never below 0 (2026-12-15).
/// Up to about 343 s it is exactly [captionPreviewAudioCopyMaxBytes], so a
/// clip of 5 minutes or less is treated as before; at 600 s it is 4,800,000
/// bytes (64 kbps), so most sound on a 10-minute look is encoded. An unknown
/// look gets 0.
int captionPreviewAudioCopyBudget(double lookSeconds) {
  if (!lookSeconds.isFinite) return 0;
  final left = (aiCaptionPreviewMaxBytes -
          math.max(0.0, lookSeconds) * captionPreviewPictureBytesPerSecond)
      .floor();
  return math.max(0, math.min(captionPreviewAudioCopyMaxBytes, left));
}

/// The clip's first sound track, as the copy decision needs it.
class CaptionAudioSource {
  const CaptionAudioSource({
    required this.codec,
    this.channels,
    this.bitsPerSecond,
    this.durationSeconds,
  });

  final String? codec;
  final int? channels;
  final int? bitsPerSecond;
  final double? durationSeconds;

  /// The same sound, [seconds] long: the part of it that is sent.
  CaptionAudioSource lasting(double seconds) => CaptionAudioSource(
        codec: codec,
        channels: channels,
        bitsPerSecond: bitsPerSecond,
        durationSeconds: seconds,
      );
}

/// What one media read found about a clip's sound.
class CaptionAudioInspection {
  const CaptionAudioInspection({required this.hasAudio, this.source});

  final bool hasAudio;

  /// The first sound track, when [hasAudio] and it could be read.
  final CaptionAudioSource? source;
}

/// Reads a clip's sound; null when the clip could not be read at all.
typedef CaptionAudioInspector = Future<CaptionAudioInspection?> Function(
    File source);

/// Whether [source]'s sound can be sent as it is: AAC, mono or stereo, with
/// a known bitrate and length that keep it within [maxBytes]. Only the first
/// [aiCaptionMaxSourceSeconds] count, as only they are sent.
bool captionAudioCanCopy(CaptionAudioSource? source,
    {int maxBytes = captionAudioCopyMaxBytes}) {
  if (source == null || source.codec?.toLowerCase() != 'aac') return false;
  final channels = source.channels;
  if (channels != null && (channels < 1 || channels > 2)) return false;
  final rate = source.bitsPerSecond;
  final duration = source.durationSeconds;
  if (rate == null || rate <= 0 || duration == null || !duration.isFinite) {
    return false;
  }
  if (duration <= 0) return false;
  return rate * aiCaptionSourceSeconds(duration)! / 8 <= maxBytes;
}

int? _wholeNumber(Object? value) => switch (value) {
      final int number => number,
      final num number => number.round(),
      final String text =>
        int.tryParse(text.trim()) ?? double.tryParse(text.trim())?.round(),
      _ => null,
    };

/// The app's [CaptionAudioInspector]: one FFprobe media read.
Future<CaptionAudioInspection?> inspectCaptionAudio(File source) async {
  final session = await FFprobeKit.getMediaInformation(source.path);
  final information = session.getMediaInformation();
  if (information == null) return null;
  for (final stream in information.getStreams()) {
    if (stream.getType() != 'audio') continue;
    final properties = stream.getAllProperties();
    return CaptionAudioInspection(
      hasAudio: true,
      source: CaptionAudioSource(
        codec: stream.getCodec(),
        channels: _wholeNumber(properties?['channels']),
        bitsPerSecond: _wholeNumber(stream.getBitrate()),
        durationSeconds: double.tryParse(information.getDuration() ?? ''),
      ),
    );
  }
  return const CaptionAudioInspection(hasAudio: false);
}
