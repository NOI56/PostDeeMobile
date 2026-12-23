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

  /// Next goes straight back to the review check from the step the review
  /// gate sent the seller back to, so they are not walked through the steps
  /// in between again.
  bool get _returnsToReview =>
      _clipCaptionComposer == null &&
      !widget.clipGroupEditor &&
      _reviewReturnStep == _currentStep;

  Future<void> _goToStep(int step, {bool validateReview = true}) async {
    if (_clipCaptionComposer != null) {
      await _composerGoToStep(step);
      return;
    }
    if (widget.clipGroupEditor && step == UploaderStep.clip) {
      step = UploaderStep.caption;
    }
    if (_formBusy) return;
    // The channels come first and cannot be skipped (owner decision
    // 2026-12-10): leaving them for a later step through the header runs
    // the same check as their Next. Review runs every check below.
    if (validateReview &&
        UploaderStepOrder.channelsCannotBeSkipped &&
        _currentStep == UploaderStep.channels &&
        step != UploaderStep.review &&
        UploaderStepOrder.isAfter(step, UploaderStep.channels) &&
        !await _channelsLetSellerLeave()) {
      return;
    }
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
      _keepLastChannelTime();
      _currentStep = step;
      _reviewReturnStep = null;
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
    if (_currentStep == UploaderStep.channels) {
      if (!await _channelsLetSellerLeave()) return;
    } else {
      final refusal = switch (_currentStep) {
        UploaderStep.clip => _clipRefusal(forReview: false),
        UploaderStep.caption => _captionRefusal(),
        _ => null,
      };
      if (refusal != null) {
        await _refuse(refusal);
        return;
      }
    }
    // A clip longer than a listed channel allows is trimmed or split from
    // the clip step's long-clip box; a chosen channel it is too long for
    // stops the clip step's Next above.
    if (next == UploaderStep.review || _returnsToReview) {
      await _enterReview();
    } else {
      await _goToStep(next, validateReview: false);
    }
  }

  /// Leaving the channels step for a later one, by Next or the header: the
  /// channels step's own check, then the remembered channel settings, so
  /// the clip step's length checks already use TikTok's remembered mode,
  /// then each chosen channel's own answers. A problem or a failed read
  /// keeps the seller on the channels step. True when the seller may go on.
  Future<bool> _channelsLetSellerLeave() async {
    if (_channelsRefusal() case final refusal?) {
      await _refuse(refusal);
      return false;
    }
    if (!await _ensurePlatformDefaultsForReview()) {
      if (mounted && _currentStep == UploaderStep.channels) {
        _revealFormError();
      }
      return false;
    }
    if (!mounted || _currentStep != UploaderStep.channels) return false;
    return _channelSettingsLetSellerLeave();
  }

  /// The settings sheets opened on the channels step ask only that step's
  /// answers, unless Next there returns to the review check, which asks
  /// everything.
  bool get _channelSettingsBeforeClip =>
      _clipCaptionComposer == null &&
      !widget.clipGroupEditor &&
      _currentStep == UploaderStep.channels &&
      !_returnsToReview;

  /// The first chosen channel whose own answers the channels step still
  /// needs, or null. The saved-set editor's channels are locked, and its
  /// review asks for them as before.
  SocialPlatform? get _channelSettingsMissing => widget.clipGroupEditor
      ? null
      : _selectedPlatforms
          .where((p) => _platformSettings.channelStepMessage(p) != null)
          .firstOrNull;

  /// Every chosen channel's own answers come before the clip, for all five
  /// channels (owner decision 2026-12-13): the first channel still missing
  /// one gets its settings sheet where the seller is, and saving checks
  /// the next. A channel closed unsaved, or still incomplete after its
  /// sheet, keeps the seller here with its notice. TikTok's agreements are
  /// asked here too (owner decision 2026-12-16), so a later step never sends
  /// the seller back; YouTube's automatic title follows the caption.
  Future<bool> _channelSettingsLetSellerLeave() async {
    final asked = <SocialPlatform>{};
    while (true) {
      final missing = _channelSettingsMissing;
      if (missing == null) return true;
      // Point to the same choice shown below the channels. If dismissed,
      // unavailable or stale, the full settings still collect the answer.
      if (missing == SocialPlatform.tiktok &&
          (_pendingTikTokAudience?.isCurrent() ?? false)) {
        final audience = _tikTokAudienceAnchor.currentContext;
        if (audience != null && audience.mounted) {
          await Scrollable.ensureVisible(audience,
              alignment: 0.5, duration: const Duration(milliseconds: 220));
          return false;
        }
      }
      if (asked.add(missing)) {
        switch (await _askMissingPlatformSettings(missing, beforeClip: true)) {
          case null:
            return false;
          case true:
            continue;
          case false:
            break;
        }
      }
      if (!mounted || _currentStep != UploaderStep.channels) return false;
      await _refuse(_StepRefusal(
          UploaderStep.channels, _platformSettingsError(missing),
          invalidSettings: missing));
      return false;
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

  /// Applies a change to the channel choice. A channels-step message in the
  /// top box that the change fixed goes with it.
  void _changeChannelChoice(VoidCallback change) {
    final before = _channelsRefusal()?.message;
    _updateStepState(() {
      change();
      _clearFixedChannelsError(before);
    });
  }

  /// Clears the top box when it still shows the channels step's message
  /// [before] a channel change and that problem is gone; an error from
  /// anywhere else stays.
  void _clearFixedChannelsError(String? before) {
    if (before != null &&
        _errorMessage == before &&
        _channelsRefusal()?.message != before) {
      _errorMessage = null;
    }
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
      return _StepRefusal(
          UploaderStep.clip, '${problem.message}$_clipTooLongWayOut');
    }
    return null;
  }

  /// The way out the clip step offers for a clip that is too long: the
  /// long-clip box's tiles below the message, exactly as the box draws them.
  String get _clipTooLongWayOut {
    // The saved-set editor has no clip step, so no box to point at.
    final boxShows = !widget.clipGroupEditor && _longClipOverLengthCount >= 1;
    final trim = boxShows && _longClipTrimAction != null;
    final split = boxShows && _longClipShowsSplit;
    return switch ((trim, split)) {
      (true, true) =>
        ' เลือก “ตัดคลิปให้พอดี” หรือ “แบ่งเป็นหลายตอน” ด้านล่าง หรือเลือกคลิปใหม่',
      (true, false) => ' เลือก “ตัดคลิปให้พอดี” ด้านล่าง หรือเลือกคลิปใหม่',
      (false, true) => ' เลือก “แบ่งเป็นหลายตอน” ด้านล่าง หรือเลือกคลิปใหม่',
      (false, false) => ' กรุณายกเลิกช่องทางนี้หรือเลือกคลิปใหม่',
    };
  }

  /// "Edit clip" on review's notice for a chosen channel the clip no longer
  /// fits: the clip step, with its message in the top box exactly as the
  /// review check would show it, and its Next returns to that check.
  Future<void> _editClipFromReview() async {
    if (_formBusy) return;
    if (_clipRefusal(forReview: true) case final refusal?) {
      await _refuseOnTheWayToReview(refusal, UploaderStep.review);
      return;
    }
    await _goToStep(UploaderStep.clip, validateReview: false);
    _rememberReviewReturn(UploaderStep.clip, UploaderStep.review);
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
  /// prerequisite in step order, stopping on the first problem's step. A
  /// channel whose settings still need an answer gets its settings sheet
  /// where the seller is; saving it runs the whole check again.
  /// [askedSettings] are the channels whose sheet this attempt has opened.
  Future<void> _enterReview(
      {Set<SocialPlatform> askedSettings = const {}}) async {
    // Review waits for the AI caption (owner 2026-12-16); Next and the
    // header's review step are off meanwhile.
    if (_isGeneratingCaption) return;
    final from = _currentStep;
    if (_channelsRefusal() case final refusal?) {
      await _refuseOnTheWayToReview(refusal, from);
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
        _rememberReviewReturn(UploaderStep.channels, from);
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
      await _refuseOnTheWayToReview(refusal, from);
      return;
    }
    final invalid = _selectedPlatforms
        .where((p) => !_resolvedPlatformSettings.canSubmit(p))
        .firstOrNull;
    if (invalid != null) {
      // Each channel's sheet opens once per attempt; one still incomplete
      // after saving is shown on the channels step instead.
      if (!widget.clipGroupEditor && !askedSettings.contains(invalid)) {
        switch (await _askMissingPlatformSettings(invalid)) {
          case null:
            return;
          case true:
            await _enterReview(askedSettings: {...askedSettings, invalid});
            return;
          case false:
            break;
        }
      }
      await _refuseOnTheWayToReview(
          _StepRefusal(UploaderStep.channels, _platformSettingsError(invalid),
              invalidSettings: invalid),
          from);
      return;
    }
    await _goToStep(UploaderStep.review, validateReview: false);
  }

  /// Opens [platform]'s settings sheet over the step the seller is on, for
  /// the review gate or, [beforeClip], the channels step's Next. True when
  /// saved; false when closed unsaved or it could not open; null when the
  /// post changed meanwhile, so the attempt stops.
  Future<bool?> _askMissingPlatformSettings(SocialPlatform platform,
      {bool beforeClip = false}) async {
    final session = PostDeeAuthSessionStore.instance.captureSession();
    final source = _localFilePathController.text;
    final step = _currentStep;
    FocusManager.instance.primaryFocus?.unfocus();
    final saved =
        await _openPlatformSettings(platform, beforeClip: beforeClip);
    if (!mounted ||
        !session.isCurrent ||
        source != _localFilePathController.text ||
        _currentStep != step) {
      return null;
    }
    return saved;
  }

  /// [_refuse] for the review gate entered from step [from]: a step before
  /// it is remembered, so its Next returns to the review check.
  Future<void> _refuseOnTheWayToReview(_StepRefusal refusal, int from) async {
    if (await _refuse(refusal)) _rememberReviewReturn(refusal.step, from);
  }

  void _rememberReviewReturn(int step, int from) {
    if (!mounted ||
        widget.clipGroupEditor ||
        _currentStep != step ||
        !UploaderStepOrder.isBefore(step, from)) {
      return;
    }
    _updateStepState(() => _reviewReturnStep = step);
  }

  /// Takes the seller to the step that owns [refusal] and shows it there
  /// the way that step's own Next always has. False when the post changed
  /// on the way, so nothing was shown.
  Future<bool> _refuse(_StepRefusal refusal) async {
    final session = PostDeeAuthSessionStore.instance.captureSession();
    final source = _localFilePathController.text;
    final error = refusal.message;
    if (_currentStep != refusal.step) {
      await _goToStep(refusal.step, validateReview: false);
      if (!mounted ||
          _currentStep != refusal.step ||
          !session.isCurrent ||
          source != _localFilePathController.text) {
        return false;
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
      return true;
    }
    if (refusal.postText && error == _captionLimitError) {
      _captionFocusNode.requestFocus();
      return true;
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
    return true;
  }
}
