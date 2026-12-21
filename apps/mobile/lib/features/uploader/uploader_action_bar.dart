part of 'uploader_screen.dart';

/// The Back/Next bar under each create-post step.
extension _UploaderActionBar on _UploaderScreenState {
  /// The bar shrinks as soon as the seller scrolls a step down and grows
  /// again when they scroll back up ([UploaderShrinkingFooter]). At
  /// [collapse] 1 its status line has folded away and the buttons are a
  /// little shorter, but they stay on screen. Its height changes evenly with
  /// [collapse].
  Widget _buildStickyActionBar(BuildContext context, {double collapse = 0}) {
    if (widget.clipGroupEditor) {
      return _buildClipGroupEditorActionBar(context);
    }
    final groupReview = _currentStep == 3 ? _clipCaptionComposer : null;
    final reviewController = groupReview?.reviewController;
    final canConfirm = reviewController == null
        ? _destinationsReady && _postTextValidationError() == null
        : reviewController.canSubmit || reviewController.isComplete;
    // Null on the first step, which has no Back button.
    final previousStep = _previousWizardStep;
    final nextStep = _returnsToReview
        ? UploaderStep.review
        : UploaderStepOrder.next(_currentStep);
    VoidCallback? primaryCallback;
    if (!_formBusy) {
      if (_currentStep != 3) {
        // Review waits for the AI caption (owner 2026-12-16), so Next stays
        // off while it writes; a clip set does not change step meanwhile.
        if (!_isGeneratingCaption ||
            (_clipCaptionComposer == null && nextStep != UploaderStep.review)) {
          primaryCallback = _nextStep;
        }
      } else if (!_isGeneratingCaption && reviewController != null) {
        if (reviewController.isComplete) {
          primaryCallback = () {
            final cover = _clearActiveDraftFormState();
            if (cover != null) unawaited(cover.cleanupTemporaryFiles());
            _updateClipGroupState(
                () => _currentStep = UploaderStepOrder.first);
          };
        } else if (reviewController.canSubmit) {
          primaryCallback = reviewController.submit;
        }
      } else if (!_isGeneratingCaption &&
          !_requiresNewSubmissionAttempt && canConfirm) {
        primaryCallback = _reviewThenPost;
      }
    }
    final backAction = _press(
        PostDeePressFeedback(child: OutlinedButton(
          key: const ValueKey('uploader-wizard-back'),
          onPressed: _formBusy || previousStep == null
              ? null
              : () => _goToStep(previousStep),
          child: const PostDeeOneLine(
              child: UploaderText('ย้อนกลับ', textAlign: TextAlign.center)),
        )),
        enabled: !_formBusy);
    final primaryAction = SizedBox(
      key: const ValueKey('uploader-sticky-post-button'),
      child: _press(
          PostDeePressFeedback(child: FilledButton(
            key: ValueKey(_currentStep == 3
                ? 'publish-review-confirm'
                : 'uploader-wizard-next'),
            onPressed: primaryCallback,
            style: FilledButton.styleFrom(
                backgroundColor: AppTheme.actionBackground,
                // Never below the theme's touch-size buttons (Back).
                minimumSize: Size.fromHeight(
                    lerpDouble(52, AppTheme.buttonMinHeight, collapse)!)),
            child: reviewController != null
                ? PostDeeBalancedWrap(child: Text(reviewController.isComplete
                    ? uploaderText(context, 'เสร็จแล้ว', 'Done')
                    : reviewController.confirmLabel ??
                        uploaderText(context, 'ยืนยันส่งโพสต์', 'Confirm and send'),
                    textAlign: TextAlign.center))
                : UploaderText(
              _formBusy
                  ? 'กำลังดำเนินการ...'
                  : _currentStep == 3 || nextStep == null
                      ? _reviewConfirmLabel
                      : 'ถัดไป: ${_UploaderScreenState._wizardStepTitles[nextStep]}',
              textAlign: TextAlign.center,
            ),
          )),
          enabled: !_formBusy &&
              !_isGeneratingCaption &&
              (_currentStep != 3 || canConfirm)),
    );
    // A single post's review names the post credits it uses (2026-12-21).
    // A send now shows it in place of the summary, which only repeated the
    // confirm button; a schedule keeps its summary (its button does not say
    // how many channels) and shows the credits on a line below.
    final creditLine = _currentStep == 3 &&
            reviewController == null &&
            canConfirm &&
            !_formBusy
        ? _reviewCreditLine
        : null;
    final creditBelow = creditLine != null && _reviewSchedules;
    TextStyle? lineStyle({bool warning = false}) =>
        Theme.of(context).textTheme.bodySmall?.copyWith(
            color: warning ? AppTheme.warning : AppTheme.textSecondary);
    final statusStyle = lineStyle(
        warning: creditLine != null && !creditBelow && creditLine.short);
    // A clip kept only online says it is downloading, with its percentage.
    final preparingClip = _preparingClip;
    final onlineClip = reviewController == null &&
            !_formBusy &&
            _currentStep == 0 &&
            preparingClip != null &&
            preparingClip.source != PickedClipSource.phone
        ? preparingClip
        : null;
    return DecoratedBox(
      key: const ValueKey('uploader-sticky-action-bar'),
      decoration: BoxDecoration(
          color: AppTheme.glass,
          border: Border(top: BorderSide(color: AppTheme.borderSoft))),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            16,
            lerpDouble(12, 8, collapse)!,
            16,
            lerpDouble(10, 6, collapse)! + MediaQuery.paddingOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          UploaderShrinkingFooterFold(
            collapse: collapse,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
              Row(
            key: const ValueKey('uploader-sticky-summary'),
            children: [
              Expanded(
                child: onlineClip != null
                    ? UploaderPreparingClipStatus(
                        clip: onlineClip, style: statusStyle)
                    : UploaderText(
                    reviewController != null
                        ? uploaderText(context,
                            'ครั้งนี้ใช้ ${reviewController.freshUnits} เครดิตโพสต์',
                            'This send uses ${reviewController.freshUnits} post ${reviewController.freshUnits == 1 ? 'credit' : 'credits'}')
                        : _formBusy
                        ? 'กำลังดำเนินการ...'
                        : _currentStep == 0
                            ? (_preparingClip != null
                                ? 'กำลังเตรียมคลิป...'
                                : _selectedVideoName == null
                                    ? 'เลือกคลิปก่อน'
                                    : 'เลือกคลิปแล้ว')
                            : _currentStep == 1
                                ? (_isGeneratingCaption
                                    // Same message as the AI button,
                                    // translated by the caption copy.
                                    ? localizeCaptionMessage(
                                        context, _aiCaptionBusyLabel)
                                    : 'แคปชั่นแก้ไขได้')
                                : _currentStep == 2
                                    ? (_isLoadingConnections
                                        ? 'กำลังตรวจบัญชี...'
                                        : 'เลือกแล้ว ${_clipCaptionComposer?.group.selectedPlatforms.length ?? _selectedPlatforms.length} ช่องทาง')
                                    : (canConfirm
                                        ? creditLine != null && !creditBelow
                                            ? creditLine.text
                                            : _reviewSummaryLabel
                                        : _captionLimitError != null
                                            ? 'แก้แคปชั่นก่อนส่ง'
                                            : 'ตรวจปลายทางก่อนส่ง'),
                    style: statusStyle),
              ),
            ],
          ),
              if (creditBelow)
                UploaderText(creditLine.text,
                    key: const ValueKey('uploader-review-credit-line'),
                    style: lineStyle(warning: creditLine.short)),
                ]),
            ),
          ),
          if (_requiresNewSubmissionAttempt)
            PostDeePressFeedback(child: OutlinedButton(
                key: const ValueKey('uploader-start-new-publish-attempt'),
                onPressed: _formBusy ? null : _startNewSubmissionAttempt,
                child: const UploaderText('ส่งโพสต์นี้อีกครั้ง'))),
          LayoutBuilder(builder: (context, constraints) {
            final stackActions = previousStep != null &&
                constraints.maxWidth < 400 &&
                MediaQuery.textScalerOf(context).scale(14) > 20;
            if (stackActions) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  backAction,
                  const SizedBox(height: 8),
                  primaryAction,
                ],
              );
            }
            return Row(children: [
              if (previousStep != null) ...[
                Expanded(child: backAction),
                const SizedBox(width: 10),
              ],
              Expanded(flex: 2, child: primaryAction),
            ]);
          }),
        ]),
      ),
    );
  }
}
