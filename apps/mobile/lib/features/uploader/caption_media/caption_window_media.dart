import 'dart:io';

import '../clip_frame_extractor.dart';
import 'caption_audio_extractor.dart';
import 'caption_source_windows.dart';
import 'caption_visual_proxy_extractor.dart';

/// Makes the media of a split set's AI caption from the start of every part
/// (see `caption_source_windows.dart`). Injectable so the uploader can be
/// tested without FFmpeg.
abstract interface class CaptionWindowMedia {
  /// The sound of [windows], joined; throws [CaptionAudioExtractionException]
  /// with [CaptionAudioExtractionFailure.noAudioStream] for a silent clip.
  Future<CaptionAudioArtifact> sound(File source, CaptionSourceWindows windows);

  /// The Smart preview of [windows], joined, with [sound] (made by [sound])
  /// as its sound or none.
  Future<CaptionVisualProxyArtifact> preview(
      File source, CaptionSourceWindows windows,
      {File? sound, required CaptionVisualProxyCancellation cancellation});

  /// Still frames spread over [windows], joined.
  Future<List<File>> frames(File source, CaptionSourceWindows windows,
      {int maxFrames});
}

/// The app's [CaptionWindowMedia], on the phone's FFmpeg.
class NativeCaptionWindowMedia implements CaptionWindowMedia {
  const NativeCaptionWindowMedia();

  @override
  Future<CaptionAudioArtifact> sound(
          File source, CaptionSourceWindows windows) =>
      CaptionAudioExtractor().extract(source, windows: windows);

  @override
  Future<CaptionVisualProxyArtifact> preview(
          File source, CaptionSourceWindows windows,
          {File? sound,
          required CaptionVisualProxyCancellation cancellation}) =>
      CaptionVisualProxyExtractor.captionPreview().extract(source,
          cancellation: cancellation, windows: windows, windowsSound: sound);

  @override
  Future<List<File>> frames(File source, CaptionSourceWindows windows,
          {int maxFrames = aiCaptionMaxFrames}) =>
      FfmpegClipFrameExtractor()
          .call(source, maxFrames: maxFrames, windows: windows);
}
