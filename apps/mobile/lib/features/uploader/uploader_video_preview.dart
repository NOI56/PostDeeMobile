part of 'uploader_screen.dart';

/// The composer's two full-screen previews: "watch clip" on the clip step
/// and "พรีวิว" on the review step. Both offer the clip editor's scissors in
/// the top-right corner wherever the editor works (owner request
/// 2026-12-02), so a clip can be edited however long it is. While either is
/// open, nothing is made ahead of a send, so the clip has the phone's video
/// engine to itself (owner report 2026-12-18).
extension _UploaderVideoPreview on _UploaderScreenState {
  // "Watch clip" opens the same full-screen look as the review preview.
  Future<void> _openVideoPreview() async {
    final path = _localFilePathController.text.trim();
    if (path.isEmpty) return;
    final ownerSession = PostDeeAuthSessionStore.instance.captureSession();
    final preview = _postPreviewData();
    final videoEngineFree = _holdEarlyRenderForPreview();
    final PostVideoPreviewAction? action;
    try {
      action = await Navigator.of(context).push<PostVideoPreviewAction>(
          MaterialPageRoute(
              builder: (_) => PostVideoPreviewScreen(
                  videoFile: File(path),
                  videoName: _selectedVideoName ??
                      uploaderText(context, 'คลิปของคุณ', 'Your video'),
                  postPreview: preview,
                  ownerSession: ownerSession,
                  offerClipEdit: _clipEditorAvailable,
                  fillsScreen: _previewFillsScreen,
                  fillContent: _previewFillContent,
                  pictureAspectRatio: _clipPictureAspectRatio,
                  videoEngineFree: videoEngineFree)));
    } finally {
      _releaseEarlyRenderAfterPreview();
    }
    await _afterVideoPreview(action, path);
  }

  Future<void> _openPostPreview() async {
    if (_formBusy || _isGeneratingCaption) return;
    final path = _localFilePathController.text.trim();
    if (path.isEmpty) return;
    final ownerSession = PostDeeAuthSessionStore.instance.captureSession();
    final preview = _postPreviewData();
    final videoEngineFree = _holdEarlyRenderForPreview();
    final PostVideoPreviewAction? action;
    try {
      action = await Navigator.of(context).push<PostVideoPreviewAction>(
        MaterialPageRoute(
          builder: (_) => PostVideoPreviewScreen(
            videoFile: File(path),
            videoName: _selectedVideoName ??
                reviewText(context, 'คลิปของคุณ', 'Your video'),
            postPreview: preview,
            ownerSession: ownerSession,
            offerClipEdit: _clipEditorAvailable,
            fillsScreen: _previewFillsScreen,
            fillContent: _previewFillContent,
            pictureAspectRatio: _clipPictureAspectRatio,
            videoEngineFree: videoEngineFree,
          ),
        ),
      );
    } finally {
      _releaseEarlyRenderAfterPreview();
    }
    await _afterVideoPreview(action, path);
  }

  /// Opens the editor when the preview closed through its scissors, for the
  /// clip it showed only.
  Future<void> _afterVideoPreview(
      PostVideoPreviewAction? action, String previewedPath) async {
    if (action != PostVideoPreviewAction.editClip ||
        !mounted ||
        _localFilePathController.text.trim() != previewedPath) {
      return;
    }
    await _openClipEditorFromPreview();
  }
}
