part of 'uploader_screen.dart';

/// "เลือกหน้าปก" on the clip step: opens the cover picker for the composer's
/// clip, with the clip's real picture shape so a clip stored in non-square
/// pixels is not squeezed there (owner, 2026-12-11).
extension _UploaderCoverEditor on _UploaderScreenState {
  Future<void> _openCoverEditor() async {
    final localFilePath = _localFilePathController.text.trim();
    final videoName = (_selectedVideoName ?? '').trim();
    final videoFile = localFilePath.isEmpty ? null : File(localFilePath);

    if (videoFile == null || videoName.isEmpty || !videoFile.existsSync()) {
      setState(() {
        _errorMessage = 'เลือกคลิปจากเครื่องก่อนเลือกหน้าปก';
        _successMessage = null;
      });
      return;
    }

    final request = CoverEditorRequest(
      videoFile: videoFile,
      videoName: videoName,
      platforms:
          SocialPlatform.values.where(_selectedPlatforms.contains).toList(),
      initialResult: _coverResult,
      pictureAspectRatio: _clipPictureAspectRatio,
      pictureContent: _previewFillContent,
    );
    final result = widget.openCoverEditor != null
        ? await widget.openCoverEditor!(context, request)
        : await Navigator.of(context).push<CoverEditorResult>(
            MaterialPageRoute<CoverEditorResult>(
              builder: (context) => CoverEditorScreen(
                videoFile: request.videoFile,
                videoName: request.videoName,
                platforms: request.platforms,
                initialResult: request.initialResult,
                processCover: widget.coverImageProcessor,
                pictureAspectRatio: request.pictureAspectRatio,
                pictureContent: request.pictureContent,
              ),
            ),
          );

    if (result == null) return;
    if (!mounted) {
      await result.cleanupTemporaryFiles();
      return;
    }

    final previousCover = _coverResult;
    setState(() {
      _clearTikTokFreshness();
      _coverResult = result;
      _errorMessage = null;
      // The new cover image is the confirmation; no extra notice.
      _successMessage = null;
    });
    if (previousCover != null && !identical(previousCover, result)) {
      unawaited(previousCover.cleanupTemporaryFiles());
    }
  }
}
