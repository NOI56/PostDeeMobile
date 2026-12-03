part of 'uploader_screen.dart';

/// Server refusals of a send that leave the draft for another attempt.
extension _UploaderPublishRefusals on _UploaderScreenState {
  /// True for the refusals [_handleDraftRefusal] handles.
  bool _isDraftRefusal(ApiException error) =>
      error.code == uploadMediaExpiredCode ||
      error.code == idempotentPostFailedCode ||
      error.code == idempotencyKeyReusedCode;

  /// Shows [error] and keeps the draft ready for what comes next.
  ///
  /// `409 UPLOAD_MEDIA_EXPIRED`: a file the draft's upload receipt names was
  /// deleted on the server. Uploads no post uses are deleted about 8 days
  /// after they finish, and files of finished posts after media retention.
  /// The server answers a replay of an accepted request before that check,
  /// so nothing was created and no credit was used. The receipt is dropped
  /// and the draft saved without it, so the next send uploads the clip from
  /// the phone again instead of naming the deleted file forever.
  ///
  /// `IDEMPOTENT_POST_FAILED` / `IDEMPOTENCY_KEY_REUSED`: the request ID
  /// belongs to an earlier send, so this draft waits for the explicit
  /// "start a new attempt" action.
  Future<void> _handleDraftRefusal(ApiException error,
      {required String draftId, required bool Function() stillOwned}) async {
    if (error.code == uploadMediaExpiredCode) {
      if (stillOwned() && _activeDraftUploadedMedia != null) {
        _activeDraftUploadedMedia = null;
        try {
          await _persistCurrentDraftWhileLocked(showSavedMessage: false);
        } catch (_) {
          // The receipt is already gone from this screen, so its next send
          // uploads again. A reopened draft gets the same answer and retries.
        }
      }
      if (!mounted) return;
      _setUploadStatus(uploadMediaExpiredMessage);
      return;
    }
    _updatePublishFilesState(() => _blockedSubmissionDraftIds.add(draftId));
    _setUploadStatus(
      error.code == idempotentPostFailedCode
          ? 'โพสต์ครั้งก่อนส่งไม่สำเร็จ ร่างยังอยู่ในเครื่อง ตรวจช่องทางก่อนส่งอีกครั้ง'
          : 'ร่างนี้เปลี่ยนไปจากที่เคยส่ง ร่างยังอยู่ในเครื่อง ตรวจช่องทางก่อนส่งอีกครั้ง',
    );
  }
}
