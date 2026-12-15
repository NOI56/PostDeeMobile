part of 'uploader_screen.dart';

/// Uploading the chosen cover. When the post fills the screen from a wide
/// picture between black bars (owner request 2026-12-15), the chosen frame is
/// cut from that picture the way the video is, so the cover Instagram and
/// Facebook show has no bars either. The chosen cover itself stays as it is:
/// the seller may switch back to the whole picture.
extension _UploaderCoverUpload on _UploaderScreenState {
  /// Uploads [chosen] and returns its key. With [pictureContent] (the
  /// picture the send's files were filled from) a cover cut from it is made
  /// from [videoFile] at the chosen frame for this upload only, then
  /// deleted. When that cover cannot be made, [chosen] is sent: a cover
  /// with bars is better than no post.
  Future<String> _uploadChosenCover(
    CoverEditorResult chosen, {
    required File videoFile,
    required String fileName,
    required PictureContentBox? pictureContent,
    required UploadCreator createUpload,
    required UploadFileSender uploadFile,
  }) async {
    final cut = pictureContent == null ||
            chosen.sourceKind != CoverSourceKind.videoFrame
        ? null
        : await _cutCoverLikeVideo(chosen,
            videoFile: videoFile,
            fileName: fileName,
            pictureContent: pictureContent);
    final cover = cut ?? chosen;
    final coverLease = cover.retainTemporaryFiles();
    try {
      final coverUpload = await createAndUploadFileWithRetry(
        request: CreateUploadRequest(
          fileName: 'postdee-cover.jpg',
          contentType: 'image/jpeg',
          sizeBytes: cover.imageFile.lengthSync(),
          width: 1080,
          height: 1920,
        ),
        file: cover.imageFile,
        createUpload: createUpload,
        uploadFile: uploadFile,
      );
      return coverUpload.videoS3Key;
    } finally {
      await coverLease?.release();
      await cut?.cleanupTemporaryFiles();
    }
  }

  Future<CoverEditorResult?> _cutCoverLikeVideo(
    CoverEditorResult chosen, {
    required File videoFile,
    required String fileName,
    required PictureContentBox pictureContent,
  }) async {
    final processor =
        widget.coverImageProcessor ?? FfmpegCoverImageProcessor().call;
    try {
      return await processor(CoverImageRequest(
        videoFile: videoFile,
        fileName: fileName,
        design: chosen.design,
        durationMs: chosen.durationMs,
        pictureContent: pictureContent,
      ));
    } catch (_) {
      return null;
    }
  }
}
