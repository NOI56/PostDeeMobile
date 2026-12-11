part of 'uploader_screen.dart';

/// The notices above a step's title: the note that the post was sent
/// before, the red error, the success line, the hint about channels the
/// draft can no longer use, and "ดูโพสต์นี้".
///
/// They share one row of the step's list, which is there even when it holds
/// nothing. The list keeps its rows by position, so a notice in a row of its
/// own moved every row under it when it came or went, and a caption box that
/// was being typed in was rebuilt and lost its keyboard (owner report
/// 2026-12-11: typing the first letter of a missing channel caption removed
/// the red notice, and only that letter went in).
extension _UploaderStepNotices on _UploaderScreenState {
  Widget _buildStepNotices(BuildContext context) => Column(
        key: const ValueKey('uploader-step-notices'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_activeDraftUploadedMedia != null) ...[
            PostDeeNotice(
                message: localizeUploaderMessage(
                    context,
                    'โพสต์นี้เคยอัปโหลดและกดส่งไว้แล้ว '
                    'ตรวจผลครั้งก่อนได้เลย ไม่ต้องอัปโหลดหรือส่งซ้ำ'),
                icon: Icons.history_rounded),
            Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                    key: const ValueKey('uploader-recover-submission'),
                    onPressed: _formBusy ? null : _recoverUploadedSubmission,
                    child: UploaderText(_isRecoveringSubmission
                        ? 'กำลังตรวจผลครั้งก่อน...'
                        : 'ตรวจผลครั้งก่อน'))),
            const SizedBox(height: 8),
          ],
          if (_errorMessage != null &&
              !(_captionRequired && _errorMessage == 'เพิ่มแคปชั่นก่อนโพสต์'))
            Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Semantics(
                    liveRegion: true,
                    child: PostDeeNotice(
                        message: _errorMessage == _submissionInlineError
                            ? _localizeSubmissionError(context, _errorMessage!)
                            : _errorMessage == _channelReadinessError
                                ? _localizeReadinessError(
                                    context, _errorMessage!)
                                : ensureNoticeLanguage(
                                    localizeUploaderMessage(
                                        context, _errorMessage!),
                                    postDeeLanguageCode(context),
                                    'ดำเนินการไม่สำเร็จ กรุณาลองใหม่อีกครั้ง',
                                    'Could not complete the action. Please try again.'),
                        color: Theme.of(context).colorScheme.error,
                        icon: Icons.error_outline))),
          // Success is plain information: a quiet line, so
          // the boxed notices are the ones needing action.
          if (_successMessage != null)
            Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: PostDeeNotice(
                    message: localizeUploaderMessage(context, _successMessage!),
                    color: AppTheme.successInk,
                    icon: Icons.check_circle_outline,
                    subtle: true)),
          if (_currentStep == 0 &&
              _clipCaptionComposer == null &&
              _activeDraftId != null &&
              !_isLoadingConnections &&
              _connectionsErrorMessage == null &&
              _draftUnavailablePlatforms.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: PostDeeNotice(
                    key: const ValueKey('uploader-draft-unavailable-hint'),
                    message: draftUnavailableChannelsHint(
                        context,
                        _draftUnavailablePlatforms
                            .map((platform) => platform.label)),
                    color: AppTheme.warning,
                    icon: Icons.link_off_rounded,
                    subtle: true)),
          if (_recoveredPostId case final postId?)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const ValueKey('uploader-view-recovered-post'),
                onPressed: () {
                  if (_recoveredPostId == postId) {
                    _openOriginalPost(postId);
                  }
                },
                child: const UploaderText('ดูโพสต์นี้'),
              ),
            ),
        ],
      );
}
