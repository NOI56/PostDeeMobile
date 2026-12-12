part of 'uploader_screen.dart';

// A split set made from a clip longer than AI captions look at shows the AI
// the start of every part (owner decision 2026-12-12), so every part gets its
// opening line; see caption_media/caption_source_windows.dart. A set from a
// shorter clip is shown whole, as before.
extension _UploaderCaptionWindows on _UploaderScreenState {
  /// The part starts the AI caption of the set on screen shows: null outside
  /// a set, once a part may have been sent, when the AI is not shown the
  /// set's clip, for a clip AI captions see whole, and without two to
  /// [_maxCaptionParts] numbered parts that do not overlap.
  CaptionSourceWindows? _captionSourceWindows() {
    final c = _clipCaptionComposer;
    if (c == null ||
        c.sharedLocked ||
        _localFilePathController.text.trim() != c.source.videoPath ||
        !aiCaptionClipIsLonger(_videoDurationSeconds)) {
      return null;
    }
    final items = _composerNumberedItems(c);
    if (items.length > _maxCaptionParts) return null;
    return captionPartWindows([
      for (final item in items)
        (start: item.sourceStartSeconds, end: item.sourceEndSeconds),
    ]);
  }

  /// Standard sends the parts' sound; Smart, or a clip without sound, the
  /// preview of the parts with their sound.
  Future<_PreparedCaptionMedia> _prepareWindowCaptionMedia(
      File source,
      CaptionSourceWindows windows,
      String tier,
      CaptionVisualProxyCancellation cancellation) async {
    final media = widget.captionWindowMedia ?? const NativeCaptionWindowMedia();
    CaptionAudioArtifact? sound;
    try {
      sound = await media.sound(source, windows);
    } on CaptionAudioExtractionException {
      // A clip without usable sound still gets the preview's pictures.
      sound = null;
    }
    if (tier != captionTierSmart && sound != null) {
      final size = sound.file.lengthSync();
      if (size > aiCaptionClipMaxBytes) {
        await _cleanupBestEffort(sound.cleanup);
        return const _PreparedCaptionMediaFailed(
            'คลิปยาวเกินไปสำหรับ AI แคปชั่น ลองตัดให้สั้นลงแล้วลองใหม่');
      }
      return _PreparedCaptionMediaReady(
        file: sound.file,
        isAudio: true,
        cleanup: sound.cleanup,
        request: CreateUploadRequest(
          fileName: _readFileNameFromPath(sound.file.path),
          contentType: 'audio/mp4',
          sizeBytes: size,
          purpose: 'ai-edit-audio',
        ),
      );
    }
    final previewSound = sound;
    try {
      return await _prepareCaptionPreview(source,
          smart: tier == captionTierSmart,
          cancellation: cancellation,
          make: () => media.preview(source, windows,
              sound: previewSound?.file, cancellation: cancellation));
    } finally {
      // The preview carries its own copy of the sound.
      if (previewSound != null) await _cleanupBestEffort(previewSound.cleanup);
    }
  }
}
