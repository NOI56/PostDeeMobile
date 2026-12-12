part of 'uploader_screen.dart';

/// How often a quiet save looks again while the app is away and something
/// that may still change the post on its own is running (an AI caption
/// being written, a picked clip being copied in, a draft being opened).
const _backgroundAutosaveRecheck = Duration(seconds: 2);

/// About five minutes of rechecks per departure, longer than the slowest AI
/// caption, so a phone that keeps the app alive does not poll forever.
const _backgroundAutosaveMaxChecks = 150;

/// A save that failed twice in one departure (for example a full phone) is
/// not tried again until the seller leaves the app the next time.
const _backgroundAutosaveMaxFailures = 2;

/// Earlier caption contexts kept for paid AI results made before a quiet
/// save (see [_UploaderAutosaveFlow._captionContextIsCurrent]).
const _captionContextAliasLimit = 16;

enum _BackgroundAutosaveStep { save, wait, none }

/// The quiet draft save made when the seller leaves the app in the middle of
/// a post (launch audit B4, 2026-12-08). Sellers switch to LINE or TikTok
/// mid-post, and phones that close apps in the background (Xiaomi and POCO
/// on HyperOS among them) then lost the clip, the caption and AI captions
/// that were already paid for.
class _UploaderAutosave {
  /// Cleared when the app leaves the foreground, so one departure starts one
  /// round of saving; set again when the app comes back.
  bool armed = true;

  /// The next look while the app is away, see [_backgroundAutosaveRecheck].
  Timer? recheck;
  int checks = 0;
  int failures = 0;

  /// The quiet save in progress. A save the seller starts, and the send's own
  /// save, wait for it, so all of them write the same draft.
  Future<void>? inFlight;

  /// Changes whenever the form starts on another post (it is cleared or a
  /// saved draft is opened), so a quiet save that ends later never hands its
  /// draft to a different post.
  int lineage = 0;

  /// The form as the last quiet save wrote it, while that save is the latest
  /// one. It is kept apart from the screen's own saved state, so leaving the
  /// screen still asks "keep this post?" until the seller saves.
  String? savedSnapshot;

  /// The draft a quiet save created for this post, while nobody else has
  /// saved it: "Leave without saving" deletes it (lead decision 2026-12-08).
  /// A draft the seller saved, sent, or opened from the drafts list stays.
  ({String id, String? owner})? quietDraft;

  /// Caption input contexts from before a quiet save, mapped to the contexts
  /// after it, for AI results made before the save.
  final contextAliases = <String, String>{};

  /// The form was cleared or a saved draft was opened.
  void startAnotherPost() {
    lineage++;
    savedSnapshot = null;
    quietDraft = null;
  }

  /// Save, the send or another of the screen's own saves wrote the draft, so
  /// it is the seller's now and the screen's saved state is current again.
  void keptBySeller() {
    savedSnapshot = null;
    quietDraft = null;
  }

  void stopChecking() {
    recheck?.cancel();
    recheck = null;
  }

  void dispose() => stopChecking();
}

extension _UploaderAutosaveFlow on _UploaderScreenState {
  /// Called for every app lifecycle change. Only hidden or paused, whichever
  /// comes first, counts as leaving the app: inactive also covers a system
  /// dialog or the notification shade over the app.
  void _handleAutosaveLifecycle(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _autosave
        ..armed = true
        ..stopChecking();
      return;
    }
    if (state != AppLifecycleState.hidden &&
        state != AppLifecycleState.paused) {
      return;
    }
    if (!_autosave.armed) return;
    _autosave
      ..armed = false
      ..checks = 0
      ..failures = 0;
    _checkBackgroundAutosave();
  }

  void _checkBackgroundAutosave() {
    _autosave.stopChecking();
    if (!mounted || _appIsResumed) return;
    if (_autosave.inFlight != null) {
      _scheduleBackgroundAutosaveCheck();
      return;
    }
    switch (_backgroundAutosaveStep) {
      case _BackgroundAutosaveStep.none:
        return;
      case _BackgroundAutosaveStep.wait:
        _scheduleBackgroundAutosaveCheck();
      case _BackgroundAutosaveStep.save:
        // Looked at again afterwards: the post may have changed meanwhile,
        // or an AI caption may still fill it.
        unawaited(_runBackgroundAutosave()
            .whenComplete(_scheduleBackgroundAutosaveCheck));
    }
  }

  void _scheduleBackgroundAutosaveCheck() {
    if (!mounted || _appIsResumed || _autosave.recheck != null) return;
    if (++_autosave.checks > _backgroundAutosaveMaxChecks) return;
    _autosave.recheck =
        Timer(_backgroundAutosaveRecheck, _checkBackgroundAutosave);
  }

  _BackgroundAutosaveStep get _backgroundAutosaveStep {
    if (!mounted ||
        _appIsResumed ||
        _autosave.failures >= _backgroundAutosaveMaxFailures) {
      return _BackgroundAutosaveStep.none;
    }
    // A clip set's caption composer saves through the set's own record.
    if (_clipCaptionComposer case final composer?
        when !widget.clipGroupEditor && !_isClipGroupSharedCaption) {
      return _composerAutosaveStep(composer);
    }
    // A clip set's parts are drafts from the moment it is split, and the
    // set's other editors save through the set's own record.
    if (widget.clipGroupEditor ||
        _isClipGroupSharedCaption ||
        _clipCaptionComposer != null ||
        _activeClipGroupId != null ||
        _isOpeningClipGroup) {
      return _BackgroundAutosaveStep.none;
    }
    // A draft that began sending keeps what its send saved (the upload
    // receipt); the seller decides there whether to send again.
    if (_activeDraftUploadedMedia != null || _requiresNewSubmissionAttempt) {
      return _BackgroundAutosaveStep.none;
    }
    // The seller is answering "keep this post?" right now.
    if (_isAskingToExit) return _BackgroundAutosaveStep.none;
    // A send saves its own draft before it uploads anything. A send, a Save,
    // a clip being copied in or a draft being opened end on their own.
    if (_formBusy || _preparingClip != null || _isLoadingDrafts) {
      return _BackgroundAutosaveStep.wait;
    }
    if (!_draftStoreAvailable) return _BackgroundAutosaveStep.none;
    // A draft keeps a clip. Text alone has nowhere to go: the draft format
    // has no draft without a clip.
    if (!_hasClipFileForAutosave) return _BackgroundAutosaveStep.none;
    if (_scheduledAtController.text.trim().isNotEmpty &&
        _readScheduledAt() == null) {
      return _BackgroundAutosaveStep.none;
    }
    // A post that is already a draft has its clip kept; while AI writes its
    // caption, wait and save once the caption has landed. A new post is
    // saved at once, because its clip is not kept anywhere yet.
    if (_isGeneratingCaption && _activeDraftId != null) {
      return _BackgroundAutosaveStep.wait;
    }
    final written = _autosave.savedSnapshot ?? _savedFormSnapshot;
    return _activeDraftId == null || _formSnapshot != written
        ? _BackgroundAutosaveStep.save
        : _BackgroundAutosaveStep.none;
  }

  /// A split clip set's shared caption, per-channel captions and AI
  /// guidance were saved only on a step move, Save or Save and exit
  /// (2026-12-10 review). Leaving the app with them changed saves them
  /// through the composer's own save ([_persistCaptionComposer]), quietly.
  _BackgroundAutosaveStep _composerAutosaveStep(_ClipCaptionComposer c) {
    // Another account's set, or the seller answering "keep this post?".
    if (!c.owned || _isAskingToExit) return _BackgroundAutosaveStep.none;
    // The review step keeps its own state; the captions were saved on the
    // way there.
    if (_currentStep == UploaderStep.review) {
      return _BackgroundAutosaveStep.none;
    }
    // A save, a send, AI writing the caption or the seller's choice among
    // its answers ends on its own; the save waits for it.
    if (_formBusy ||
        _isOpeningClipGroup ||
        _isLoadingDrafts ||
        _isGeneratingCaption ||
        _isChoosingCaption) {
      return _BackgroundAutosaveStep.wait;
    }
    if (!_draftStoreAvailable) return _BackgroundAutosaveStep.none;
    return _formSnapshot != _savedFormSnapshot
        ? _BackgroundAutosaveStep.save
        : _BackgroundAutosaveStep.none;
  }

  /// The composer's quiet save; a save that ends with the set still unsaved
  /// counts as a failure, as [_saveDraftQuietly]'s do.
  Future<void> _saveComposerQuietly() async {
    final c = _clipCaptionComposer;
    if (c == null || _backgroundAutosaveStep != _BackgroundAutosaveStep.save) {
      return;
    }
    final saved =
        await _persistCaptionComposer(showSavedMessage: false, quiet: true);
    if (saved == null &&
        mounted &&
        identical(c, _clipCaptionComposer) &&
        _formSnapshot != _savedFormSnapshot) {
      _autosave.failures++;
    }
  }

  bool get _hasClipFileForAutosave {
    final path = _localFilePathController.text.trim();
    if (path.isEmpty) return false;
    try {
      final file = File(path);
      return file.existsSync() && file.lengthSync() > 0;
    } catch (_) {
      return false;
    }
  }

  Future<void> _runBackgroundAutosave() {
    final running = _autosave.inFlight;
    if (running != null) return running;
    late final Future<void> save;
    save = (_clipCaptionComposer != null
            ? _saveComposerQuietly()
            : _saveDraftQuietly())
        .whenComplete(() {
      if (identical(_autosave.inFlight, save)) _autosave.inFlight = null;
    });
    _autosave.inFlight = save;
    return save;
  }

  /// Writes the post to its draft and changes nothing the seller sees: no
  /// message, no "saved" check, no step change, and the form keeps its own
  /// clip file. Only the draft ID is taken over (with the draft list), so a
  /// later Save, the next quiet save and the send all write this one draft,
  /// and a sent post removes it as it removes any draft.
  Future<void> _saveDraftQuietly() async {
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    final storeOwner = widget.draftStore == null ? owner : null;
    final generation = _draftLoadGeneration;
    final lineage = _autosave.lineage;
    final draftIdAtStart = _activeDraftId;
    bool stillOwned() =>
        mounted &&
        PostDeeAuthSessionStore.instance.session.stableUserId == owner &&
        _draftOperationStillOwned(ownerUserId: storeOwner, generation: generation);
    bool samePost() =>
        _autosave.lineage == lineage &&
        _activeDraftId == draftIdAtStart &&
        _clipCaptionComposer == null &&
        _activeClipGroupId == null;
    CoverFileLease? coverLease;
    try {
      final store = await _resolveDraftStore();
      // Nothing is written once the seller is back or the post moved on.
      if (store == null ||
          !stillOwned() ||
          !samePost() ||
          _backgroundAutosaveStep != _BackgroundAutosaveStep.save) {
        return;
      }
      final localPath = _localFilePathController.text.trim();
      final now = widget.now().toUtc();
      final draftId = draftIdAtStart ?? 'draft-${now.microsecondsSinceEpoch}';
      final formAtStart = _formSnapshot;
      final captionContextAtStart = _captionInputContext();
      final cover = _coverResult;
      coverLease = cover?.retainTemporaryFiles();
      final saved = await store.saveDraft(_currentDraftSaveRequest(
        draftId: draftId,
        createdAt: _activeDraftCreatedAt ?? now,
        now: now,
        videoFile: File(localPath),
        localPath: localPath,
        scheduledAt: _readScheduledAt(),
        cover: cover,
      ));
      // Recorded even if the screen closed meanwhile ("Leave without
      // saving" waits for this save, then deletes what it created).
      if (draftIdAtStart == null &&
          _autosave.lineage == lineage &&
          PostDeeAuthSessionStore.instance.session.stableUserId == owner) {
        _autosave.quietDraft = (id: saved.id, owner: owner);
      }
      if (!stillOwned()) return;
      final drafts = await store.listDrafts();
      if (!stillOwned()) return;
      final adopt = samePost();
      setState(() {
        _drafts = projectClipGroupDrafts(drafts, _clipGroupRecords.values);
        if (!adopt) return;
        _activeDraftId = saved.id;
        _activeDraftCreatedAt = saved.createdAt;
        // What is on the phone now. The screen's own saved state stays, so
        // leaving still asks "keep this post?" until the seller saves.
        _autosave.savedSnapshot = formAtStart;
      });
      if (adopt) _rememberCaptionContextMove(captionContextAtStart);
    } catch (_) {
      // Quiet by design: the form is untouched and Save still works.
      _autosave.failures++;
    } finally {
      await coverLease?.release();
    }
  }

  /// "ออกโดยไม่บันทึก" (Leave without saving): a draft that exists only
  /// because the app went to the background goes too, as if it had never
  /// been saved. A draft the seller saved, sent, or opened from the drafts
  /// list (or Home) stays. Runs after the screen has closed and is best
  /// effort: a failed delete shows nothing and leaves an ordinary draft.
  void _dropQuietDraftOnLeave() {
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    final injectedStore = widget.draftStore;
    Future<void> drop() async {
      try {
        // A quiet save still writing may be the one that creates the draft.
        final running = _autosave.inFlight;
        if (running != null) await running;
        final quiet = _autosave.quietDraft;
        if (quiet == null ||
            quiet.owner != owner ||
            PostDeeAuthSessionStore.instance.session.stableUserId != owner) {
          return;
        }
        _autosave.quietDraft = null;
        final store = injectedStore ?? await _resolveDraftStore();
        await store?.deleteDraft(quiet.id);
      } catch (_) {
        // The draft stays in the list, where the seller can delete it.
      }
    }

    unawaited(drop());
  }

  /// The save request for the form as it stands, written to [draftId]. Save,
  /// the send and the quiet background save all build it here, so a draft
  /// holds the same fields whichever of them wrote it.
  PublishDraftSaveRequest _currentDraftSaveRequest({
    required String draftId,
    required DateTime createdAt,
    required DateTime now,
    required File videoFile,
    required String localPath,
    required DateTime? scheduledAt,
    required CoverEditorResult? cover,
    bool Function()? isCancelled,
  }) {
    final desiredPlatforms = {
      ..._selectedPlatforms,
      ..._draftUnavailablePlatforms,
    };
    return PublishDraftSaveRequest(
      id: draftId,
      createdAt: createdAt,
      updatedAt: now.isBefore(createdAt) ? createdAt : now,
      videoFile: videoFile,
      videoName: (_selectedVideoName ?? '').trim().isNotEmpty
          ? _selectedVideoName!.trim()
          : _readFileNameFromPath(localPath),
      videoSizeBytes:
          _readPositiveInt(_sizeBytesController) ?? videoFile.lengthSync(),
      videoWidth: _readPositiveInt(_widthController),
      videoHeight: _readPositiveInt(_heightController),
      caption: _captionController.text,
      captionNeedsReview: _captionNeedsReview,
      aiGuidance: _aiGuidanceController.text,
      captionLanguage: _captionLanguage,
      // The retired watermark: nothing applies it. A draft an earlier
      // build saved with it on keeps the flag, which its upload
      // receipt's fingerprint includes; every other draft writes false.
      watermarkEnabled: _watermarkOnDraftIds.contains(draftId),
      platformApiValues:
          desiredPlatforms.map((platform) => platform.apiValue).toSet(),
      platformSettings: _platformSettings,
      scheduledAt: scheduledAt,
      platformSchedulePlan: _schedulePlanForDraft,
      channelTrimPlan: _channelTrimPlanForDraft,
      coverImageFile: cover?.imageFile,
      coverDesign: cover?.design,
      coverDurationMs: cover?.durationMs,
      coverSourceKind: cover?.sourceKind ?? CoverSourceKind.videoFrame,
      coverSourceImageFile: cover?.sourceImageFile,
      coverSourceImageName: cover?.sourceImageName,
      uploadedMedia: _activeDraftUploadedMedia,
      clipGroupId: _activeClipGroupId,
      isClipGroupSource: _activeIsClipGroupSource,
      accountSet: _accountSetForDraft,
      aiCaptionResult: _draftAiCaptionResult,
      pictureFit: _pictureFitForPost,
      isCancelled: isCancelled,
    );
  }

  /// What an AI caption result was made for. The first entry is what a save
  /// of this same post may change: the draft ID it is given, and the file
  /// time of a draft's own clip copy, which every save writes again. The
  /// rest is the clip and the caption inputs.
  String? _captionInputContext() {
    try {
      final path = _localFilePathController.text;
      // A clip that vanished keeps its last-read details (see
      // _captionClipStat), so a paid answer still fits.
      final stat = _captionClipStat(path);
      if (stat == null) return null;
      return jsonEncode([
        [_activeDraftId, stat.modified.microsecondsSinceEpoch],
        _draftLoadGeneration, path, stat.size,
        _aiGuidanceController.text.trim(), _captionLanguage,
        _captionWritingProfile.forGeneration.toJson(),
        _platformSettings.usePlatformCaptions,
        if (_platformSettings.usePlatformCaptions)
          for (final platform in captionPlatforms)
            if (_platformSettings.aiCaptionPlatforms.contains(platform))
              platform.apiValue,
      ]);
    } catch (_) {
      return null;
    }
  }

  /// Whether an AI result made for [context] still fits the form. A quiet
  /// background save only gives the post its draft ID (and writes a draft's
  /// own clip copy again), so a paid result made before one still fits after
  /// it: its preview can still be applied, and "see the AI results again"
  /// stays.
  bool _captionContextIsCurrent(String? context) {
    if (context == null) return false;
    final current = _captionInputContext();
    if (current == null) return false;
    var key = context;
    for (var step = 0; step <= _captionContextAliasLimit; step++) {
      if (key == current) return true;
      final next = _autosave.contextAliases[key];
      if (next == null) return false;
      key = next;
    }
    return false;
  }

  void _rememberCaptionContextMove(String? before) {
    final after = _captionInputContext();
    if (before == null || after == null || before == after) return;
    try {
      final previous = jsonDecode(before);
      final next = jsonDecode(after);
      // Anything but the save's own entry changed: the result no longer fits.
      if (previous is! List ||
          next is! List ||
          previous.length < 2 ||
          jsonEncode(previous.sublist(1)) != jsonEncode(next.sublist(1))) {
        return;
      }
    } catch (_) {
      return;
    }
    final aliases = _autosave.contextAliases;
    if (aliases.length >= _captionContextAliasLimit) {
      aliases.remove(aliases.keys.first);
    }
    aliases[before] = after;
  }
}
