part of 'uploader_screen.dart';

/// Why Next stops: the message, the step that owns the problem (the seller
/// is taken there), and how that step shows it.
class _StepRefusal {
  const _StepRefusal(this.step, this.message,
      {this.draftUnavailable = false,
      this.connectionsFailed = false,
      this.invalidSettings,
      this.postText = false});

  final int step;
  final String message;

  /// Named by the channels step's own notice, not by the top box.
  final bool draftUnavailable;
  final bool connectionsFailed;

  /// The channel whose settings are incomplete; its settings are revealed.
  final SocialPlatform? invalidSettings;

  /// From the whole post's text check: a per-channel caption opens its
  /// category, and a caption over its limit focuses the field.
  final bool postText;
}

/// Moving between the create-post steps. A step keeps its identity
/// ([UploaderStep]); the order the seller walks them comes from
/// [UploaderStepOrder]. Next checks only what the step being left decides.
/// Entering review checks everything in step order and stops on the step
/// that owns the first problem.
extension _UploaderStepNavigation on _UploaderScreenState {
  /// Where Back and the system back button go; null on the first step,
  /// where back asks to leave. The saved-set editor shows one section of a
  /// part, so back always asks to leave it.
  int? get _previousWizardStep => widget.clipGroupEditor
      ? null
      : UploaderStepOrder.previous(_currentStep);

  Future<void> _goToStep(int step, {bool validateReview = true}) async {
    if (_clipCaptionComposer != null) {
      await _composerGoToStep(step);
      return;
    }
    if (widget.clipGroupEditor && step == UploaderStep.clip) {
      step = UploaderStep.caption;
    }
    if (_formBusy) return;
    // Earlier sections remain freely editable. Review runs every check and
    // takes the seller directly to the first missing prerequisite.
    if (step == UploaderStep.review &&
        validateReview &&
        _currentStep != UploaderStep.review) {
      await _enterReview();
      return;
    }
    if (step == UploaderStep.review &&
        !await _ensurePlatformDefaultsForReview()) {
      _revealFormError();
      return;
    }
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _updateStepState(() {
      _currentStep = step;
      _clearCaptionValidation();
      _errorMessage = null;
      _successMessage = null;
      _draftUnavailableBlockedPlatforms = null;
      _connectionsErrorBlocked = false;
    });
    if (_formScrollController.hasClients) _formScrollController.jumpTo(0);
    _rememberCaptionOnReview(step);
    if (step == UploaderStep.caption) _requestCaptionPreparation();
  }

  Future<void> _nextStep() async {
    if (_clipCaptionComposer != null) {
      await _composerNext();
      return;
    }
    if (_formBusy) return;
    final next = UploaderStepOrder.next(_currentStep);
    if (next == null || !mounted) return;
    final refusal = switch (_currentStep) {
      UploaderStep.channels => _channelsRefusal(),
      UploaderStep.clip => _clipRefusal(forReview: false),
      UploaderStep.caption => _captionRefusal(),
      _ => null,
    };
    if (refusal != null) {
      await _refuse(refusal);
      return;
    }
    // A clip longer than a listed channel allows is trimmed or split from
    // the clip step's long-clip box; a chosen channel it is too long for
    // stops the clip step's Next above.
    if (next == UploaderStep.review) {
      await _enterReview();
    } else {
      await _goToStep(next, validateReview: false);
    }
  }

  /// What only the channels decide. With no clip chosen yet nothing is too
  /// long, so the clip's length is checked on the clip step.
  _StepRefusal? _channelsRefusal() {
    if (_isLoadingConnections) {
      return const _StepRefusal(
          UploaderStep.channels, _waitingForConnectionsMessage);
    }
    if (_connectionsErrorMessage case final message?) {
      return _StepRefusal(UploaderStep.channels, message,
          connectionsFailed: true);
    }
    if (_selectedReadinessIssue case final issue?) {
      return _StepRefusal(UploaderStep.channels, issue);
    }
    if (_draftUnavailablePlatforms.isNotEmpty) {
      return _StepRefusal(
          UploaderStep.channels, _draftUnavailablePlatformsError,
          draftUnavailable: true);
    }
    if (_selectedPlatforms.isEmpty) {
      return const _StepRefusal(
          UploaderStep.channels, 'เชื่อมและเลือกอย่างน้อย 1 ช่องทางก่อน');
    }
    if (_selectedPlatformWithoutIdentity != null) {
      return const _StepRefusal(UploaderStep.channels,
          'ยังตรวจไม่ได้ว่าจะโพสต์ลงบัญชีหรือเพจไหน กด “ตรวจอีกครั้ง” หรือเชื่อมต่ออีกครั้ง');
    }
    return null;
  }

  /// The clip step's Next lets a clip that is still copying through (the
  /// caption can be written meanwhile); review waits for it.
  _StepRefusal? _clipRefusal({required bool forReview}) {
    if (_preparingClip != null) {
      return forReview
          ? const _StepRefusal(UploaderStep.clip,
              'รอเตรียมคลิปให้เสร็จก่อน แล้วกดถัดไปอีกครั้ง')
          : null;
    }
    if (_localFilePathController.text.trim().isEmpty) {
      return const _StepRefusal(UploaderStep.clip, 'เลือกวิดีโอจากเครื่องก่อน');
    }
    if (_selectedDurationProblem case final problem?) {
      return _StepRefusal(UploaderStep.clip,
          '${problem.message} กรุณายกเลิกช่องทางนี้หรือเลือกคลิปใหม่');
    }
    return null;
  }

  _StepRefusal? _captionRefusal() {
    if (_preparingClip != null) {
      return const _StepRefusal(UploaderStep.caption,
          'รอเตรียมคลิปให้เสร็จก่อน แล้วกดถัดไปอีกครั้ง');
    }
    if (!_hasAnyCaption &&
        !_connectedPlatforms.contains(SocialPlatform.youtubeShorts)) {
      return const _StepRefusal(UploaderStep.caption, 'เพิ่มแคปชั่นก่อนโพสต์');
    }
    if (_captionLimitError case final message?) {
      return _StepRefusal(UploaderStep.caption, message);
    }
    return null;
  }

  /// Entering review, from the caption step's Next or the header: every
  /// prerequisite in step order, stopping on the first problem's step.
  Future<void> _enterReview() async {
    if (_channelsRefusal() case final refusal?) {
      await _refuse(refusal);
      return;
    }
    // Remembered channel settings are applied before the clip and caption
    // checks, which depend on them (TikTok's mode sets its length and
    // caption limits). A failed read belongs to the channels step.
    final errorBefore = _errorMessage;
    if (!await _ensurePlatformDefaultsForReview()) {
      if (!mounted) return;
      final message = _errorMessage == errorBefore ? null : _errorMessage;
      if (_currentStep != UploaderStep.channels) {
        await _goToStep(UploaderStep.channels, validateReview: false);
        if (!mounted) return;
        if (message != null) _updateStepState(() => _errorMessage = message);
      }
      _revealFormError();
      return;
    }
    if (!mounted) return;
    final refusal = _clipRefusal(forReview: true) ??
        _captionRefusal() ??
        switch (_postTextValidationError()) {
          final String message =>
            _StepRefusal(UploaderStep.caption, message, postText: true),
          null => null,
        };
    if (refusal != null) {
      await _refuse(refusal);
      return;
    }
    final invalid = _selectedPlatforms
        .where((p) => !_resolvedPlatformSettings.canSubmit(p))
        .firstOrNull;
    if (invalid != null) {
      await _refuse(_StepRefusal(
          UploaderStep.channels, _platformSettingsError(invalid),
          invalidSettings: invalid));
      return;
    }
    await _goToStep(UploaderStep.review, validateReview: false);
  }

  /// Takes the seller to the step that owns [refusal] and shows it there
  /// the way that step's own Next always has.
  Future<void> _refuse(_StepRefusal refusal) async {
    final session = PostDeeAuthSessionStore.instance.captureSession();
    final source = _localFilePathController.text;
    final error = refusal.message;
    if (_currentStep != refusal.step) {
      await _goToStep(refusal.step, validateReview: false);
      if (!mounted ||
          _currentStep != refusal.step ||
          !session.isCurrent ||
          source != _localFilePathController.text) {
        return;
      }
    }
    final onCaption = refusal.step == UploaderStep.caption;
    final categoryError = onCaption && _platformSettings.usePlatformCaptions;
    final invalidCategory = categoryError
        ? _invalidCaptionCategory(requireCaption: refusal.postText)
        : null;
    if (refusal.postText && invalidCategory != null) {
      _updateStepState(() {
        _captionEditingPlatform = invalidCategory;
        _captionRequired = _effectiveCaption(invalidCategory).isEmpty;
        _errorMessage = error;
      });
      _revealCaptionCategory();
      return;
    }
    if (refusal.postText && error == _captionLimitError) {
      _captionFocusNode.requestFocus();
      return;
    }
    final captionMissing = onCaption && !_hasAnyCaption;
    _updateStepState(() {
      if (invalidCategory != null) _captionEditingPlatform = invalidCategory;
      // Unconnected draft channels and a failed channel check are named by
      // their own notice on the channels step, which turns into this
      // error, not by the top box.
      _errorMessage = refusal.draftUnavailable ||
              refusal.connectionsFailed ||
              (!categoryError &&
                  (refusal.invalidSettings != null ||
                      error == _captionLimitError))
          ? null
          : error;
      _draftUnavailableBlockedPlatforms =
          refusal.draftUnavailable ? {..._draftUnavailablePlatforms} : null;
      _connectionsErrorBlocked = refusal.connectionsFailed;
      _captionRequired = captionMissing;
      _platformValidationTarget = refusal.invalidSettings;
    });
    if (categoryError) {
      _revealCaptionCategory();
    } else if (captionMissing) {
      _focusRequiredCaption();
    }
    if (refusal.invalidSettings case final platform?) {
      _revealPlatformValidation(platform);
    } else if (refusal.draftUnavailable) {
      _revealDraftUnavailableNotice();
    } else {
      _revealFormError();
    }
  }
}
