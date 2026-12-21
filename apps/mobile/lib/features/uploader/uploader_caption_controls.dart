part of 'uploader_screen.dart';

extension _UploaderCaptionControls on _UploaderScreenState {
  /// Credits ran short: the plans screen is the way on (packs are retired).
  bool get _aiCaptionErrorOffersPlans =>
      isCaptionCreditShortageMessage(_aiCaptionErrorMessage);

  bool get _captionControlsBusy =>
      _formBusy ||
      _clipCaptionComposer?.sharedLocked == true ||
      _isGeneratingCaption ||
      _isChoosingCaption ||
      _isSavingCaptionStyle ||
      _captionControlsOpen;

  Future<void> _openCaptionSettings() async {
    if (_captionControlsBusy) return;
    final session = PostDeeAuthSessionStore.instance.captureSession();
    final source = _localFilePathController.text;
    final generation = _captionGeneration;
    final step = _currentStep;
    _updateCaptionState(() {
      _captionControlsOpen = true;
      _captionPreparationRequested = true;
    });
    _maybeStartCaptionPreparation();
    try {
      await _captionStyleLoadFuture;
      if (!mounted ||
          !session.isCurrent ||
          source != _localFilePathController.text ||
          generation != _captionGeneration ||
          step != _currentStep) {
        return;
      }
      await showPostDeeSheet<void>(
        context: context,
        builder: (sheetContext) {
          _captionControlsSheetContext = sheetContext;
          return ListenableBuilder(
              listenable: _captionSettingsChanges,
              builder: (context, _) =>
                  StatefulBuilder(builder: (context, refresh) {
                    bool current() =>
                        mounted &&
                        sheetContext.mounted &&
                        session.isCurrent &&
                        source == _localFilePathController.text &&
                        generation == _captionGeneration &&
                        step == _currentStep;
                    return Padding(
                      key: const ValueKey('uploader-ai-settings-sheet'),
                      padding: EdgeInsets.only(
                          bottom: MediaQuery.viewInsetsOf(context).bottom),
                      child: SingleChildScrollView(
                        padding:
                            const EdgeInsets.only(bottom: AppTheme.spaceXl),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            PostDeeSheetHeader(
                              titleMaxLines: null,
                              subtitleMaxLines: null,
                              title: localizeCaptionMessage(
                                  context, 'ตั้งค่า AI แคปชั่น'),
                              closeKey:
                                  const ValueKey('uploader-ai-settings-close'),
                              closeLabel:
                                  localizeCaptionMessage(context, 'ปิด'),
                              onClose: () => Navigator.of(context).pop(),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: AppTheme.spaceLg),
                              child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: AppTheme.spaceXs),
                            CaptionLanguagePicker(
                              key: const ValueKey('uploader-caption-language'),
                              value: _captionLanguage,
                              selectionScope: (
                                owner: session.userId,
                                source: source,
                                generation: generation
                              ),
                              onChanged: (value) {
                                if (!current()) return;
                                _updateCaptionState(() {
                                  _captionLanguage =
                                      readCaptionOutputLanguage(value);
                                  _clearDraftSavedFeedback();
                                  _aiCaptionErrorMessage = null;
                                });
                                refresh(() {});
                                // Each caption language keeps its own style.
                                unawaited(_ensureCaptionStyleSlot().then((_) {
                                  if (current()) refresh(() {});
                                }));
                              },
                            ),
                            // The post's account set, chosen here too because
                            // each set keeps its own writing style and AI
                            // writes before the channels step.
                            if (_showsAccountSetSelector ||
                                _unavailableRequiredAccountSet != null) ...[
                              const SizedBox(height: AppTheme.spaceMd),
                              UploaderAccountSetSelector(
                                key: const ValueKey(
                                    'uploader-ai-account-set-selector'),
                                sets: _activeAccountSets,
                                value: _accountSetForRequest,
                                unavailableMessage:
                                    _accountSetUnavailableMessage(context),
                                onChanged: _accountSetChoiceEnabled &&
                                        _activeAccountSets.isNotEmpty
                                    ? (setNumber) {
                                        if (!current()) return;
                                        _chooseAccountSet(setNumber);
                                        refresh(() {});
                                        unawaited(_ensureCaptionStyleSlot()
                                            .then((_) {
                                          if (current()) refresh(() {});
                                        }));
                                      }
                                    : null,
                              ),
                            ],
                            // Every plan sees the mode choice so sellers know
                            // it exists before they subscribe.
                            if (_captionQuota?.smartTierEnabled == true) ...[
                              const SizedBox(height: AppTheme.spaceMd),
                              _CaptionTierPicker(
                                key: const ValueKey('uploader-ai-caption-tier'),
                                value: _effectiveCaptionTier,
                                needsPlan: _captionQuota?.canUseCaptions != true,
                                onChanged: (value) {
                                  if (!current()) return;
                                  _setCaptionTier(value);
                                  refresh(() {});
                                },
                              ),
                            ],
                            const SizedBox(height: AppTheme.spaceMd),
                            // One row that names the style in use and opens
                            // it (owner request 2026-11-27: a summary line
                            // above a separate button read as two things).
                            PostDeePressFeedback(child: OutlinedButton(
                              key: const ValueKey('uploader-ai-style-button'),
                              style: OutlinedButton.styleFrom(
                                alignment: Alignment.centerLeft,
                                foregroundColor: AppTheme.textPrimary,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: AppTheme.spaceMd,
                                    vertical: AppTheme.spaceSm),
                              ),
                              onPressed: () async {
                                if (!current()) return;
                                await _openCaptionWritingStyle();
                                if (current()) refresh(() {});
                              },
                              child: Row(children: [
                                Expanded(
                                    child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CaptionText('สไตล์การเขียน',
                                        style: AppTheme.bodyStrong),
                                    PostDeeBalancedWrap(child: Text(
                                        keepWordsTogether(
                                            _captionStyleSummary()),
                                        key: const ValueKey(
                                            'uploader-ai-style-summary'),
                                        style: AppTheme.labelText)),
                                  ],
                                )),
                                const SizedBox(width: AppTheme.spaceSm),
                                Icon(Icons.chevron_right,
                                    color: AppTheme.textMuted),
                              ]),
                            )),
                            const SizedBox(height: AppTheme.spaceMd),
                            _CaptionInstructionsField(
                              controller: _aiGuidanceController,
                              readOnly: false,
                              hint:
                                  'เช่น ขอขายจริงใจ / อยากได้แนวตลก / เน้นลูกค้าแม่และเด็ก',
                            ),
                            if (_captionStyleError != null) ...[
                              const SizedBox(height: AppTheme.spaceSm),
                              PostDeeNotice(
                                  message: localizeCaptionMessage(
                                      context, _captionStyleError!)),
                            ],
                            const SizedBox(height: AppTheme.spaceMd),
                          ],
                        )),
                          ],
                        ),
                      ),
                    );
                  }));
        },
      );
    } finally {
      if (mounted && generation == _captionGeneration) {
        _updateCaptionState(() {
          _captionControlsSheetContext = null;
          _captionControlsOpen = false;
        });
      }
    }
  }

  /// The first-visit guide covers the caption step until this account has
  /// opened the AI caption settings from it once, or closed it with "Got
  /// it" (2026-12-21), on every plan. It waits
  /// while the settings button is unavailable and never shows for another
  /// account than the one it was loaded for.
  bool get _showsCaptionSettingsGuide =>
      _currentStep == 1 &&
      _captionGuideSeen == false &&
      _captionGuideOwner != null &&
      _captionGuideOwner ==
          PostDeeAuthSessionStore.instance.session.stableUserId &&
      !_isClipGroupSharedCaption &&
      !_captionControlsBusy;

  Future<void> _loadCaptionSettingsGuide() async {
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    if (owner == null || _isClipGroupSharedCaption) return;
    _captionGuideOwner = owner;
    var seen = true;
    try {
      seen = await resolveCaptionSettingsGuideStore(
              widget.captionSettingsGuideStore)
          .hasSeen(owner);
    } catch (_) {
      // A broken preference never blocks the caption step.
    }
    if (!mounted || _captionGuideOwner != owner) return;
    _updateCaptionState(() => _captionGuideSeen = seen);
  }

  void _openCaptionSettingsFromGuide() {
    if (_closeCaptionSettingsGuide()) unawaited(_openCaptionSettings());
  }

  /// "Got it": the seller types or asks AI with the saved settings.
  void _dismissCaptionSettingsGuide() => _closeCaptionSettingsGuide();

  /// Closes the guide and remembers it for this account. False when it was
  /// not showing.
  bool _closeCaptionSettingsGuide() {
    final owner = _captionGuideOwner;
    if (owner == null || !_showsCaptionSettingsGuide) return false;
    _updateCaptionState(() => _captionGuideSeen = true);
    unawaited(() async {
      try {
        await resolveCaptionSettingsGuideStore(
                widget.captionSettingsGuideStore)
            .markSeen(owner);
      } catch (_) {
        // The guide is closed for this visit; it may return next time.
      }
    }());
    return true;
  }

  Widget _buildCaptionSettingsGuide(BuildContext context) =>
      CaptionSettingsGuideLayer(
        key: const ValueKey('caption-settings-guide'),
        link: _captionGuideLink,
        targetKey: _captionGuideTargetKey,
        title: localizeCaptionMessage(
            context, 'ตั้งค่าแคปชั่นเพิ่มเติมได้ที่นี่'),
        message: localizeCaptionMessage(context,
            'เลือกภาษา สไตล์การเขียน และบอก AI ว่าอยากได้แคปชั่นแบบไหน'),
        buttonLabel: localizeCaptionMessage(context, 'ตั้งค่า AI แคปชั่น'),
        dismissLabel: uploaderText(context, 'เข้าใจแล้ว', 'Got it'),
        onOpenSettings: _openCaptionSettingsFromGuide,
        onDismiss: _dismissCaptionSettingsGuide,
      );

  /// The caption channels "choose channels for AI" and the separate
  /// captions' channel menu offer (owner requests 2026-12-11): the post's
  /// own, else the connected ones before any is chosen, else every caption
  /// channel PostDee posts to itself (a reminder kind only once added).
  List<SocialPlatform> get _captionChannelChoices {
    final own = captionPlatforms.where(_selectedPlatforms.contains).toList();
    if (own.isNotEmpty) return own;
    final connected =
        captionPlatforms.where(_connectedPlatforms.contains).toList();
    return connected.isEmpty
        ? captionPlatforms.where((platform) => !platform.isReminder).toList()
        : connected;
  }

  /// The channel whose separate caption is on screen: the one last picked,
  /// or the first offered when that one is not offered.
  SocialPlatform get _visibleCaptionPlatform {
    final choices = _captionChannelChoices;
    return choices.contains(_captionEditingPlatform)
        ? _captionEditingPlatform
        : choices.first;
  }

  /// The seller's last answer per channel on this device. A missing or
  /// broken preference only means nothing is ticked in advance.
  Future<Map<SocialPlatform, bool>> _rememberedAiCaptionTargets(
      String? owner) async {
    if (owner == null || owner.isEmpty) return const {};
    try {
      return await resolveCaptionAiTargetMemoryStore().load(owner);
    } catch (_) {
      return const {};
    }
  }

  void _rememberAiCaptionTargets(String? owner, List<SocialPlatform> offered,
      Set<SocialPlatform> chosen) {
    if (owner == null || owner.isEmpty) return;
    unawaited(() async {
      try {
        await resolveCaptionAiTargetMemoryStore().remember(owner, {
          for (final platform in offered) platform: chosen.contains(platform),
        });
      } catch (_) {
        // Not remembered this time; the choice still applies to this post.
      }
    }());
  }

  Future<void> _onGenerateCaptionPressed() async {
    if (_captionControlsBusy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    // A free member's AI credits start with a verified phone (2026-12-21).
    if (_aiWaitsForPhone) {
      await _offerPhoneVerification();
      return;
    }
    // Basic's welcome caption credits are used up: the way on is a plan.
    if (_captionQuota?.usesFreeWelcome == true &&
        _captionQuota!.availableCount == 0) {
      await _openPaywallForAiCaptions();
      return;
    }
    final quotedTier = _effectiveCaptionTier;
    if (_platformSettings.usePlatformCaptions) {
      final session = PostDeeAuthSessionStore.instance.captureSession();
      final source = _localFilePathController.text;
      final generation = _captionGeneration;
      final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
      final offered = _captionChannelChoices;
      _updateCaptionState(() => _captionControlsOpen = true);
      Set<SocialPlatform>? confirmed;
      try {
        final remembered = await _rememberedAiCaptionTargets(owner);
        if (!mounted ||
            !session.isCurrent ||
            source != _localFilePathController.text ||
            generation != _captionGeneration ||
            !_platformSettings.usePlatformCaptions) {
          return;
        }
        var selected = preselectAiCaptionTargets(
            offered: offered,
            remembered: remembered,
            current: _platformSettings.aiCaptionPlatforms);
        confirmed = await showPostDeeSheet<Set<SocialPlatform>>(
          context: context,
          builder: (sheetContext) {
            _captionControlsSheetContext = sheetContext;
            return StatefulBuilder(
                builder: (context, refresh) => SingleChildScrollView(
                      key: const ValueKey('uploader-ai-target-sheet'),
                      padding: const EdgeInsets.only(bottom: AppTheme.spaceXl),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            PostDeeSheetHeader(
                              titleMaxLines: null,
                              subtitleMaxLines: null,
                              title: localizeCaptionMessage(
                                  context, 'เลือกช่องทางให้ AI เขียน'),
                              closeKey:
                                  const ValueKey('uploader-ai-target-close'),
                              closeLabel:
                                  localizeCaptionMessage(context, 'ปิด'),
                              onClose: () => Navigator.of(context).pop(),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: AppTheme.spaceLg),
                              child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: AppTheme.spaceXs),
                            PlatformCaptionAiTargets(
                                platforms: offered,
                                showBulkActions: true,
                                selectedPlatforms: selected,
                                onChanged: (value) =>
                                    refresh(() => selected = value)),
                            const SizedBox(height: AppTheme.spaceMd),
                            CaptionText('คิดเครดิตต่อครั้ง ไม่ว่ากี่ช่องทาง',
                                style: Theme.of(context).textTheme.bodySmall),
                            const SizedBox(height: AppTheme.spaceSm),
                            PostDeePressFeedback(child: FilledButton(
                              key: const ValueKey('uploader-ai-target-confirm'),
                              onPressed: selected.isEmpty
                                  ? null
                                  : () => Navigator.of(context).pop(selected),
                              child: CaptionText(
                                  'สร้างแคปชั่น · ${captionCreditsPerGeneration(quotedTier)} เครดิต'),
                            )),
                            const SizedBox(height: AppTheme.spaceMd),
                          ])),
                          ]),
                    ));
          },
        );
      } finally {
        if (mounted && generation == _captionGeneration) {
          _updateCaptionState(() {
            _captionControlsSheetContext = null;
            _captionControlsOpen = false;
          });
        }
      }
      if (confirmed == null ||
          !mounted ||
          !session.isCurrent ||
          source != _localFilePathController.text ||
          generation != _captionGeneration ||
          !_platformSettings.usePlatformCaptions) {
        return;
      }
      _setAiCaptionPlatforms(confirmed);
      _rememberAiCaptionTargets(owner, offered, confirmed);
    }
    if (mounted && quotedTier != _effectiveCaptionTier) {
      _updateCaptionState(() => _aiCaptionInfoMessage =
          'การตั้งค่า AI เปลี่ยนแล้ว กรุณากดให้ AI เขียนแคปชั่นอีกครั้ง');
      return;
    }
    if (mounted) await _generateAiCaption();
  }

  bool get _showsAiCaptionCancelNote {
    final message = _aiCaptionInfoMessage;
    return _aiCaptionErrorMessage == null &&
        message != null &&
        (message == aiCaptionCancelledMessage ||
            message == aiCaptionCancelledUnknownMessage ||
            _aiCaptionCancelledChargedPattern.hasMatch(message));
  }

  /// Stops the running AI caption before its answer arrives, after the seller
  /// has seen the price: a Cancel the server confirms keeps the credits of
  /// the generation's mode in every phase.
  void _cancelAiCaption() {
    final cancellation = _captionCancellation;
    if (!_isGeneratingCaption ||
        cancellation == null ||
        cancellation.confirming ||
        cancellation.sellerCancelPending) {
      return;
    }
    unawaited(_confirmAiCaptionCancel(cancellation));
  }

  /// Every seller action that would throw the running AI caption away asks
  /// first, like Cancel. True when nothing is running or the seller's
  /// confirmed Cancel ended it; false while the seller keeps waiting.
  Future<bool> _confirmDiscardRunningCaption() async {
    if (_captionCancelInFlight != null) return false;
    final cancellation = _captionCancellation;
    if (!_isGeneratingCaption || cancellation == null) return true;
    if (cancellation.confirming || cancellation.sellerCancelPending) {
      return false;
    }
    return _confirmAiCaptionCancel(cancellation);
  }

  /// Resets the caption area after a Cancel; the seller's text and settings
  /// stay as they were.
  void _resetAfterAiCaptionCancel(String note) {
    _updateCaptionState(() {
      _captionGeneration++;
      _isGeneratingCaption = false;
      _isChoosingCaption = false;
      _aiCaptionProgressMessage = null;
      _aiCaptionWaitStage = null;
      _aiCaptionErrorMessage = null;
      _smartPreviewFailed = false;
      _aiCaptionInfoMessage = note;
    });
  }

  /// True once the seller's confirmed Cancel has ended [cancellation]'s
  /// caption; false when it keeps running or ended without that Cancel.
  Future<bool> _confirmAiCaptionCancel(
      _CaptionCancellation cancellation) async {
    var generation = _captionGeneration;
    bool running() =>
        mounted &&
        generation == _captionGeneration &&
        identical(_captionCancellation, cancellation);
    cancellation.confirming = true;
    bool? confirmed;
    try {
      confirmed = await _showCaptionCancelSheet(cancellation);
    } finally {
      // Only one warning is open at a time, and this one has closed.
      _captionCancelSheetContext = null;
      cancellation.confirming = false;
    }
    if (confirmed != true || !running()) return false;

    // Decided and acted on in one synchronous step. Before the paid request
    // the flow stops here, so the request can never go out; once it is out
    // it stays open until the server has answered, because a connection
    // that closes first is refunded and the answer may still arrive.
    final requestSent = cancellation.paidRequestSent;
    if (!requestSent) {
      _captionCancellation = null;
      cancellation.close(awaitsRefund: false);
      generation = ++_captionGeneration;
    }
    _updateCaptionState(() {
      cancellation.sellerCancelPending = true;
      _captionCancelInFlight = cancellation;
    });
    final cancel =
        widget.cancelRealClipCaption ?? _apiClient.cancelCaptionGeneration;
    CaptionGenerationCancelResult? answer;
    try {
      answer = await cancel(cancellation.clientRequestId,
          requestSent: requestSent,
          captionTier: cancellation.tier,
          expectedCredits: cancellation.credits);
    } catch (_) {
      answer = null;
    }
    if (!mounted) return false;
    cancellation.sellerCancelPending = false;
    final stillShown = identical(_captionCancelInFlight, cancellation);
    if (stillShown) _captionCancelInFlight = null;
    final settled = answer != null && answer.cancelled;
    // Without the server's word neither a charge nor a refund is promised.
    final note = !settled
        ? aiCaptionCancelledUnknownMessage
        : answer.chargedCredits > 0
            ? aiCaptionCancelledChargedMessage(answer.chargedCredits)
            : aiCaptionCancelledMessage;

    if (!requestSent) {
      // A changed clip or account already reset the caption area.
      if (!stillShown || generation != _captionGeneration) return false;
      _resetAfterAiCaptionCancel(note);
      if (settled) {
        unawaited(_loadCaptionQuota());
      } else {
        _refreshCaptionQuotaAfterCancel();
      }
      return true;
    }
    if (answer != null && !answer.cancelled && running()) {
      // Nothing was running any more; the answer or error arrives as usual.
      _updateCaptionState(() {});
      return false;
    }
    // A confirmed cancel shows its note even if the request already ended on
    // its own; only a newer caption replaces it.
    if (generation != _captionGeneration) return false;
    if (identical(_captionCancellation, cancellation)) {
      // A settled cancel reads the balance at once; otherwise any refund
      // follows the closed connection.
      _abortAiCaptionRequest(awaitsRefund: !settled);
    } else if (!settled && !cancellation.serverCancelled) {
      return false; // The request ended with its answer or error first.
    }
    _resetAfterAiCaptionCancel(note);
    return true;
  }

  /// The price warning before a Cancel. True only when the seller chose to
  /// cancel; the back gesture, the barrier and "keep waiting" keep waiting.
  Future<bool?> _showCaptionCancelSheet(
      _CaptionCancellation cancellation) {
    final credits = cancellation.credits;
    return showPostDeeSheet<bool>(
      context: context,
      builder: (sheetContext) {
        _captionCancelSheetContext = sheetContext;
        // The caption may have ended before this first build.
        if (!identical(_captionCancellation, cancellation)) {
          _dismissCaptionCancelSheet(afterFrame: true);
        }
        return SingleChildScrollView(
          key: const ValueKey('uploader-ai-cancel-sheet'),
          padding: const EdgeInsets.only(bottom: AppTheme.spaceXl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PostDeeSheetHeader(
                titleMaxLines: null,
                title: localizeCaptionMessage(
                    sheetContext, 'ยกเลิกตอนนี้จะเสีย $credits เครดิต'),
                closeLabel: localizeCaptionMessage(sheetContext, 'ปิด'),
                onClose: () => Navigator.of(sheetContext).pop(),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CaptionText(
                        'AI ยังเขียนแคปชั่นไม่เสร็จ ถ้ายกเลิก คุณจะไม่ได้แคปชั่นนี้ และไม่ได้เครดิตคืน',
                        style: AppTheme.bodyText
                            .copyWith(color: AppTheme.textSecondary)),
                    const SizedBox(height: AppTheme.spaceLg),
                    PostDeePressFeedback(
                        child: FilledButton(
                      key: const ValueKey('uploader-ai-cancel-keep-waiting'),
                      onPressed: () => Navigator.of(sheetContext).pop(false),
                      child: const CaptionText('รอ AI ต่อ',
                          textAlign: TextAlign.center),
                    )),
                    const SizedBox(height: AppTheme.spaceSm),
                    PostDeePressFeedback(
                        child: OutlinedButton(
                      key: const ValueKey('uploader-ai-cancel-confirm'),
                      onPressed: () => Navigator.of(sheetContext).pop(true),
                      child: CaptionText('ยกเลิก เสีย $credits เครดิต',
                          textAlign: TextAlign.center),
                    )),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// What the AI button and the step's status line both say while a caption
  /// is running.
  String get _aiCaptionBusyLabel => _captionCancelInFlight != null
      ? 'กำลังยกเลิก...'
      : _aiCaptionProgressMessage ?? 'กำลังเตรียมแคปชั่น...';

  /// The stage the wait art in the shared caption field shows, or null when
  /// it is not shown: only while the AI works and that field is on screen
  /// and still empty. Typing into it hands the wait back to the spinner.
  AiCaptionWaitStage? get _aiCaptionWaitArtStage =>
      _isGeneratingCaption &&
              !_platformSettings.usePlatformCaptions &&
              _captionController.text.isEmpty
          ? _aiCaptionWaitStage ?? AiCaptionWaitStage.preparing
          : null;

  /// The stage the separate captions' channel boxes show while AI writes
  /// them, or null. Only the boxes of the channels AI writes show it (owner
  /// pick 2026-12-14, sample option 1); they are read-only meanwhile, so the
  /// art stays for the whole wait.
  AiCaptionWaitStage? get _aiCaptionChannelWaitStage =>
      _isGeneratingCaption && _platformSettings.usePlatformCaptions
          ? _aiCaptionWaitStage ?? AiCaptionWaitStage.preparing
          : null;

  /// Whether a channel box on screen shows the wait art now.
  bool get _aiCaptionChannelWaitArtShown {
    if (_aiCaptionChannelWaitStage == null) return false;
    final composer = _clipCaptionComposer;
    return composer == null
        ? _platformSettings.aiCaptionPlatforms.contains(_visibleCaptionPlatform)
        : _composerWaitArtShown(composer);
  }

  Widget _buildCaptionActions(BuildContext context) {
    final cost = captionCreditsPerGeneration(_effectiveCaptionTier);
    final insufficient = _captionQuota?.canUseCaptions == true &&
        _captionQuota!.availableCount < cost;
    // Basic's welcome credits cannot be topped up: once none are left, the
    // button leads to the plans like a locked plan.
    final locked = _captionQuota != null &&
        (!_captionQuota!.canUseCaptions ||
            (_captionQuota!.usesFreeWelcome &&
                _captionQuota!.availableCount == 0));
    final motion = _uploaderMotionAllowed(context, _appIsResumed);
    // One moving indicator at a time: a field's wait art moves, so the
    // status line shows a still mark beside it.
    final waitArtMoves = motion &&
        (_aiCaptionWaitArtStage != null || _aiCaptionChannelWaitArtShown);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
            child: PostDeeGradientButton(
          key: const ValueKey('uploader-ai-generate-button'),
          height: null,
          labelMaxLines: null,
          label: !_isGeneratingCaption && locked && _aiWaitsForPhone
              ? uploaderText(context, 'ยืนยันเบอร์เพื่อใช้ AI ฟรี',
                  'Verify your phone to use AI free')
              : localizeCaptionMessage(
                  context,
                  _isGeneratingCaption
                      ? _aiCaptionBusyLabel
                      : locked
                          ? 'ดูแพ็กเกจเพื่อใช้ AI'
                          : 'สร้างแคปชั่น · $cost เครดิต'),
          onPressed: _captionControlsBusy || (insufficient && !locked)
              ? null
              : _onGenerateCaptionPressed,
          busy: _isGeneratingCaption,
        )),
        const SizedBox(width: AppTheme.spaceSm),
        CompositedTransformTarget(
          key: _captionGuideTargetKey,
          link: _captionGuideLink,
          child: IconButton(
            key: const ValueKey('uploader-ai-settings-button'),
            tooltip: localizeCaptionMessage(context, 'ตั้งค่า AI แคปชั่น'),
            onPressed: _captionControlsBusy ? null : _openCaptionSettings,
            icon: const Icon(Icons.settings_outlined),
            color: AppTheme.accentCyanInk,
          ),
        ),
      ]),
      if (_isGeneratingCaption) ...[
        const SizedBox(height: AppTheme.spaceSm),
        Semantics(
            liveRegion: true,
            child: Row(children: [
              SizedBox(
                  width: 18,
                  height: 18,
                  child: waitArtMoves
                      ? Icon(Icons.edit_note_rounded,
                          key: const ValueKey('uploader-ai-waiting-indicator'),
                          size: 18,
                          color: AppTheme.textSecondary)
                      : motion
                          ? const CircularProgressIndicator(
                              key: ValueKey('uploader-ai-waiting-indicator'),
                              strokeWidth: 2)
                          : const Icon(Icons.hourglass_empty,
                              key: ValueKey('uploader-ai-waiting-indicator'),
                              size: 18)),
              const SizedBox(width: AppTheme.spaceSm),
              // The button names the stage; this line only asks to wait.
              const Expanded(child: CaptionText('รอสักครู่')),
              if (_captionCancellation != null &&
                  !_captionCancellation!.sellerCancelPending)
                TextButton(
                  key: const ValueKey('uploader-ai-cancel-button'),
                  onPressed: _cancelAiCaption,
                  child: const CaptionText('ยกเลิก'),
                ),
            ])),
      ],
      if (_aiCaptionErrorMessage != null || _aiCaptionInfoMessage != null) ...[
        const SizedBox(height: AppTheme.spaceSm),
        PostDeeNotice(
          key: const ValueKey('uploader-ai-caption-info'),
          // Cancelling is the seller's own choice: a quiet line, not a box.
          subtle: _showsAiCaptionCancelNote,
          icon: _showsAiCaptionCancelNote
              ? Icons.info_outline
              : Icons.error_outline,
          message: ensureNoticeLanguage(
              localizeCaptionMessage(
                  context, _aiCaptionErrorMessage ?? _aiCaptionInfoMessage!),
              postDeeLanguageCode(context),
              'AI เขียนแคปชั่นไม่สำเร็จ กรุณาลองใหม่อีกครั้ง',
              'AI could not write a caption. Please try again.'),
          actionLabel: _smartPreviewFailed
              ? localizeCaptionMessage(context, 'ใช้โหมดมาตรฐานแทน')
              : _aiCaptionErrorOffersPlans
                  ? localizeCaptionMessage(context, 'ดูแพ็กเกจ')
                  : null,
          onAction: _captionControlsBusy
              ? null
              : _smartPreviewFailed
                  ? () => _setCaptionTier(captionTierStandard)
                  : _aiCaptionErrorOffersPlans
                      ? _openPaywallForAiCaptions
                      : null,
        ),
      ],
      if (_reusableCaptionResult != null)
        TextButton(
          key: const ValueKey('uploader-ai-reopen-result'),
          onPressed: _captionControlsBusy ? null : _reopenCaptionResult,
          child: const CaptionText('ดูผล AI ที่สร้างไว้ · ไม่ใช้เครดิตเพิ่ม'),
        ),
      const SizedBox(height: AppTheme.spaceMd),
    ]);
  }

  Widget _buildCaptionQuotaStatus(BuildContext context) {
    if (_isLoadingCaptionQuota) {
      return const CaptionText('กำลังโหลดเครดิต AI...',
          key: ValueKey('uploader-ai-quota-loading'));
    }
    if (_captionQuotaLoadFailed ||
        (_platformSettings.usePlatformCaptions &&
            _captionQuota?.perGenerationPricing == false)) {
      return Row(children: [
        Expanded(
            child: CaptionText(_captionQuotaLoadFailed
                ? 'โหลดเครดิต AI ไม่สำเร็จ'
                : 'ยังโหลดข้อมูลเครดิต AI ไม่ครบ กรุณาโหลดอีกครั้งแล้วลองใหม่')),
        IconButton(
          key: const ValueKey('uploader-ai-quota-retry'),
          tooltip: localizeCaptionMessage(context, 'โหลดเครดิต AI อีกครั้ง'),
          onPressed: _captionControlsBusy ? null : _loadCaptionQuota,
          icon: const Icon(Icons.refresh),
        ),
      ]);
    }
    final quota = _captionQuota;
    if (quota == null) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CaptionQuotaStrip(
          plan: quota.plan,
          quota: quota.quota,
          freeWelcome: quota.freeWelcome),
      if (quota.canUseCaptions &&
          !(quota.usesFreeWelcome && quota.availableCount == 0) &&
          quota.availableCount <
              captionCreditsPerGeneration(_effectiveCaptionTier))
        Row(children: [
          Expanded(
              child: CaptionText(
                  captionCreditShortageMessage(
                      tier: _effectiveCaptionTier,
                      availableCredits: quota.availableCount,
                      freeWelcome: quota.usesFreeWelcome,
                      business: quota.plan == 'BUSINESS'),
                  key: const ValueKey('uploader-ai-insufficient-credits'))),
          // Business is the top plan: there is no bigger plan to offer.
          if (quota.plan != 'BUSINESS')
            TextButton(
              key: const ValueKey('uploader-ai-insufficient-credits-plans'),
              onPressed:
                  _captionControlsBusy ? null : _openPaywallForAiCaptions,
              child: const CaptionText('ดูแพ็กเกจ'),
            ),
        ]),
      const SizedBox(height: AppTheme.spaceSm),
    ]);
  }

  SocialPlatform? _invalidCaptionCategory({bool requireCaption = false}) {
    final targets = _selectedPlatforms.where(captionPlatforms.contains);
    if (requireCaption) {
      for (final platform in targets) {
        if (_effectiveCaption(platform).isEmpty &&
            !(platform == SocialPlatform.youtubeShorts &&
                _platformSettings.youtubeTitle.trim().isNotEmpty)) {
          return platform;
        }
      }
    }
    return targets.where((p) => _platformCaptionError(p) != null).firstOrNull;
  }

  void _revealCaptionCategory() {
    final session = PostDeeAuthSessionStore.instance.captureSession();
    final source = _localFilePathController.text;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !session.isCurrent ||
          _currentStep != 1 ||
          !_platformSettings.usePlatformCaptions ||
          source != _localFilePathController.text) {
        return;
      }
      final anchor = _captionCategoryAnchorKey.currentContext;
      if (anchor != null) {
        unawaited(Scrollable.ensureVisible(anchor, alignment: 0.1));
      }
    });
  }

  Widget _buildPlatformCaptionCategory(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KeyedSubtree(
            key: _captionCategoryAnchorKey,
            child: CaptionPlatformCategoryDropdown(
              fieldKey: const ValueKey('uploader-caption-platform'),
              value: _visibleCaptionPlatform,
              platforms: _captionChannelChoices,
              label: uploaderText(context, 'ช่องทาง', 'Channel'),
              onChanged: _formBusy
                  ? null
                  : (platform) {
                      if (platform == null || _formBusy) return;
                      FocusManager.instance.primaryFocus?.unfocus();
                      _updateCaptionState(
                          () => _captionEditingPlatform = platform);
                    },
            ),
          ),
          const SizedBox(height: AppTheme.spaceMd),
          PlatformCaptionFields(
            // The main caption is hidden here, so a channel without its own
            // text shows the main caption it would be sent with.
            captions: {
              for (final platform in captionPlatforms)
                platform: _platformSettings.platformCaptions[platform] ??
                    _captionController.text,
            },
            visiblePlatforms: [_visibleCaptionPlatform],
            // Typing while AI writes would throw its result away (owner
            // request 2026-12-11), so the boxes wait with it.
            readOnly: _formBusy || _isGeneratingCaption,
            onChanged: _editPlatformCaption,
            validationMessage: _platformCaptionError,
            aiWaitStage: _aiCaptionChannelWaitStage,
            aiWaitPlatforms: _platformSettings.aiCaptionPlatforms,
            animateAiWait: _appIsResumed,
          ),
        ],
      );

  Widget _buildCaptionModeToggle() => PostDeeCard(
        padding: EdgeInsets.zero,
        child: SwitchListTile.adaptive(
          key: const ValueKey('uploader-platform-captions-toggle'),
          title: PostDeeBalancedWrap(child: Text(keepWordsTogether(
              localizeCaptionMessage(context, 'ใช้แคปชั่นแยกตามช่องทาง')))),
          subtitle: PostDeeBalancedWrap(child: Text(keepWordsTogether(localizeCaptionMessage(
              context,
              _platformSettings.usePlatformCaptions
                  ? 'เขียนเอง หรือเลือกช่องทางที่ต้องการให้ AI เขียน'
                  : 'ตอนนี้ใช้แคปชั่นเดียวกันทุกช่องทาง')))),
          value: _platformSettings.usePlatformCaptions,
          onChanged: _captionControlsBusy ? null : _setAdvancedCaptions,
        ),
      );
}
