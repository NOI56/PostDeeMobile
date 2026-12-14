import 'media3_render_check.dart';
import 'native_media_render.dart';
import 'picture_content_box.dart' show contentFillCrop;
import 'publish_picture_shape.dart';
import 'publish_video_plan.dart';

// How a per-channel publish file is asked of Android's Media3 engine: the
// same picture, rate, bitrate and sound today's FFmpeg render of a
// PublishVideoEncodeSpec makes, so a Media3 file can take its place. The
// FFmpeg render stays the fallback, unchanged.

/// Sample rates the native renderer accepts (see [MediaRenderAudio]).
const _media3SampleRates = {16000, 44100, 48000};

bool _evenSide(int value) => value >= 2 && value <= 4096 && value.isEven;

/// Whether [spec] is something Media3 may render first: SDR (no
/// tone-mapping), even sizes and a canvas the native contract accepts, and
/// a frame rate, bitrate and sound format within its range. Anything else
/// goes straight to FFmpeg.
bool publishSpecFitsMedia3(PublishVideoEncodeSpec spec) {
  final canvas = spec.canvas;
  final sampleRate = spec.audioSampleRate;
  final channels = spec.audioChannels;
  return !spec.toneMapHdr &&
      _evenSide(spec.width) &&
      _evenSide(spec.height) &&
      (canvas == null ||
          (_evenSide(canvas.width) &&
              _evenSide(canvas.height) &&
              canvas.width >= spec.width &&
              canvas.height >= spec.height)) &&
      spec.frameRate >= 1 &&
      spec.frameRate <= 120 &&
      spec.videoBitsPerSecond >= 100000 &&
      spec.videoBitsPerSecond <= 100000000 &&
      (sampleRate == null || _media3SampleRates.contains(sampleRate)) &&
      (channels == null || channels == 1 || channels == 2);
}

/// The whole source as one piece. The end is rounded up so the last frame
/// is never cut off; Media3 stops at the source's real end.
int _endMicroseconds(double durationSeconds) =>
    (durationSeconds * Duration.microsecondsPerSecond).ceil();

/// The Media3 render of [spec] from the whole of [inputPath]: scaled to
/// exactly `spec.width` x `spec.height` when the picture has that shape, or
/// fitted inside it on black when it does not, as `publishVideoEncodeFilter`
/// does, centred on the black [PublishVideoCanvas] when there is one, at the
/// constant `spec.frameRate` and today's first-attempt video bitrate. The sound is
/// encoded as AAC at the spec's bitrate, sample rate and channels, as
/// FFmpeg does; a silent source stays silent. A spec that fills
/// ([PublishVideoEncodeSpec.cropToFill]) first cuts the middle of the
/// [sourceWidth] x [sourceHeight] upright picture to its shape, as
/// [publishFillCropFilter] does, or the middle of the picture between black
/// bars when the spec has one ([contentFillCrop]).
MediaRenderRequest publishMedia3Request({
  required String id,
  required String inputPath,
  required String outputPath,
  required PublishVideoEncodeSpec spec,
  required double sourceDurationSeconds,
  required bool sourceHasAudio,
  int? sourceWidth,
  int? sourceHeight,
}) =>
    MediaRenderRequest(
      id: id,
      outputPath: outputPath,
      items: [
        MediaRenderItem(
          inputPath: inputPath,
          startMicroseconds: 0,
          endMicroseconds: _endMicroseconds(sourceDurationSeconds),
          crop: spec.cropToFill
              ? _fillCrop(spec, sourceWidth, sourceHeight)
              : null,
        ),
      ],
      fit: MediaRenderFit.fitWhenShapeDiffers,
      width: spec.width,
      height: spec.height,
      canvasWidth: spec.canvas?.width,
      canvasHeight: spec.canvas?.height,
      frameRate: spec.frameRate,
      videoBitsPerSecond: spec.videoBitsPerSecond,
      audio: sourceHasAudio
          ? MediaRenderAudio(
              mode: MediaRenderAudioMode.aac,
              bitsPerSecond: spec.audioBitsPerSecond,
              sampleRate: spec.audioSampleRate,
              channels: spec.audioChannels,
            )
          : MediaRenderAudio.none,
    );

MediaRenderCrop _fillCrop(
    PublishVideoEncodeSpec spec, int? sourceWidth, int? sourceHeight) {
  if (sourceWidth == null ||
      sourceHeight == null ||
      sourceWidth < 2 ||
      sourceHeight < 2) {
    throw ArgumentError('A filled render needs the upright source size');
  }
  final content = spec.fillContent;
  final cut = content != null
      ? contentFillCrop(content,
          frameWidth: sourceWidth,
          frameHeight: sourceHeight,
          width: spec.width,
          height: spec.height)
      : publishFillCropFractions(
          sourceWidth: sourceWidth,
          sourceHeight: sourceHeight,
          width: spec.width,
          height: spec.height);
  return MediaRenderCrop(
      left: cut.left, top: cut.top, width: cut.width, height: cut.height);
}

/// What the Media3 render of [spec] must be: the output frame, the constant
/// rate, the source's length, sound exactly when the source has it (with
/// the spec's sample rate and channels when it sets them), the
/// destination's hard bitrate and file limits, and the picture of a
/// reference frame made from the middle of the source with today's exact
/// FFmpeg [ffmpegVideoFilter].
Media3RenderExpectation publishMedia3Expectation({
  required PublishVideoEncodeSpec spec,
  required String inputPath,
  required double sourceDurationSeconds,
  required bool sourceHasAudio,
  required String ffmpegVideoFilter,
}) {
  final middle = sourceDurationSeconds / 2;
  return Media3RenderExpectation(
    width: spec.outputWidth,
    height: spec.outputHeight,
    frameRate: spec.frameRate,
    durationSeconds: sourceDurationSeconds,
    hasAudio: sourceHasAudio,
    audioSampleRate: sourceHasAudio ? spec.audioSampleRate : null,
    audioChannels: sourceHasAudio ? spec.audioChannels : null,
    maxVideoBitsPerSecond: spec.maxVideoBitsPerSecond,
    maxSizeBytes: spec.maxFileBytes,
    references: [
      Media3ReferenceFrame(
        sourcePath: inputPath,
        sourceSeconds: middle,
        ffmpegVideoFilter: ffmpegVideoFilter,
        outputSeconds: middle,
      ),
    ],
  );
}
