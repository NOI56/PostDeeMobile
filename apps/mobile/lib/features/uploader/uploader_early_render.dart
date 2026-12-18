part of 'uploader_screen.dart';

/// Test-only: lets the early render run on any platform, as it runs on
/// Android phones. Release builds ignore it.
bool debugEarlyPublishRenderOnAnyPlatform = false;

/// What files made ahead of a send are made from, in the terms of the send's
/// [_PublishPreparationKey]: the same owner, clip name, TikTok limit and
/// [_PublishPreparationKey.files] text, computed by the same helpers. The
/// draft ID and the clip's content fingerprint are left out, because a post
/// that was never saved has neither until Post saves it; the clip's path
/// and size stand for its content instead (see [_EarlyPublishRender]).
typedef _EarlyRenderInputs = ({
  String user,
  String? draftOwner,
  String sourcePath,
  String sourceName,
  int tikTokMaxDurationSeconds,
  String files,
});

/// How the files of [_EarlyRenderInputs] are made, as the send makes them.
typedef _EarlyRenderPlan = ({
  Set<SocialPlatform> planned,
  Set<SocialPlatform> sent,
  bool prepareTikTok,
  PublishPictureFit fit,
  int? width,
  int? height,

  /// The trimmed send's files; null for a whole-clip send.
  List<ChannelTrimSendFile>? trimmed,
});

/// The files of a post whose clip must be cut or rendered, made on the
/// phone while the seller writes the caption (owner request 2026-12-12:
/// posting felt slow because every cut and render waited for Post). Post
/// then mostly only uploads. Nothing is uploaded ahead: the privacy policy
/// promises that nothing reaches cloud storage until the member confirms
/// the post.
///
/// The work starts once the seller is past the clip step with a clip that
/// needs a cut or a render (a trimmed part, a landscape clip padded or
/// filled to 9:16, a source above 1080p class or in HDR); a clip that goes
/// out as it is gets nothing. The AI caption goes first: nothing starts
/// while its media is being prepared or the AI is writing, though work
/// already running is not stopped for it.
///
/// Once those files exist, a main file that would be uploaded with the
/// clip's own streams at a phone camera's rate is made smaller as a second
/// step ([_UploaderEarlyShrink]), which a send never waits for; a clip that
/// only needs that step gets its usual files made first.
///
/// Post uses the files only when the send's key matches every input that
/// shapes them ([serves]); anything else is deleted and the send prepares
/// as before. Any change to those inputs, another clip, another post,
/// another account or closing the composer deletes them too.
class _EarlyPublishRender {
  _EarlyPublishRender(this.inputs, this.plan, this.sourceBytes)
      : sourcePaths = {inputs.sourcePath};

  final _EarlyRenderInputs inputs;
  final _EarlyRenderPlan plan;

  /// The clip's size when the work started.
  final int sourceBytes;

  /// The clip's path when the work started, and each copy of it a save has
  /// written into the draft's own folder since: the same bytes.
  final Set<String> sourcePaths;

  /// The composer no longer wants these files; the work stops and its files
  /// are deleted.
  bool cancelled = false;

  /// Set when a send takes the work while it still runs: the send's Cancel
  /// stops it, and its render lines show on the publishing screen.
  bool Function()? sendCancelled;
  _PublishProgressReport? sendReport;

  /// The last render line, shown again when a send takes the work.
  ({PublishFlowStage stage, double fraction, String? detail})? lastProgress;

  /// The send's usual files; null when none were made.
  late final Future<_KeptPublishPreparation?> result;

  /// [result]'s files once made, which the smaller files start from.
  _KeptPublishPreparation? made;

  /// Making [made]'s large main files smaller, once started (at most once).
  Future<_KeptPublishPreparation?>? shrinking;

  /// [made] with its smaller main files, once finished: it then holds every
  /// file kept, and a send takes it instead.
  _KeptPublishPreparation? shrunk;

  /// A send took the work: nothing more starts, and smaller files still
  /// being made stop and are deleted.
  bool taken = false;

  /// The seller left the app or opened a preview while smaller files were
  /// being made: they stop, are deleted, and are made again once the seller
  /// is back or the preview has closed.
  bool shrinkPaused = false;

  /// [current] describes the same files as these.
  bool madeFor(_EarlyRenderInputs current) =>
      sourcePaths.contains(current.sourcePath) &&
      current.user == inputs.user &&
      current.draftOwner == inputs.draftOwner &&
      current.sourceName == inputs.sourceName &&
      current.tikTokMaxDurationSeconds == inputs.tikTokMaxDurationSeconds &&
      current.files == inputs.files;

  /// A send with [key] would prepare exactly these files.
  bool serves(_PublishPreparationKey key) =>
      sourcePaths.contains(key.sourcePath) &&
      key.sourceBytes == sourceBytes &&
      key.owner.user == inputs.user &&
      key.owner.draftOwner == inputs.draftOwner &&
      key.sourceName == inputs.sourceName &&
      key.tikTokMaxDurationSeconds == inputs.tikTokMaxDurationSeconds &&
      key.files == inputs.files;
}

/// How long a send waits for discarded early work to stop before it renders.
const _earlyRenderStopWait = Duration(seconds: 10);

/// The screen's early work, kept beside its state.
class _EarlyRenderSlot {
  _EarlyPublishRender? work;
  bool checkScheduled = false;

  /// Deleted work that has not stopped yet. Nothing new starts until it has,
  /// so two renders never share the phone's video engine.
  Future<void>? stopping;

  /// Looks again whenever the app goes to the background or comes back.
  AppLifecycleListener? lifecycle;

  /// Full-screen previews open over the composer. Nothing renders ahead
  /// while one is open: an older Samsung could not open the clip while a
  /// render held the phone's video engine (owner report 2026-12-18).
  int previewsOpen = 0;
}

final _earlyRenderSlots = Expando<_EarlyRenderSlot>('early publish render');

/// Caption preparations being watched, and those whose media and frames are
/// ready (or failed).
final _watchedCaptionPreparations = Expando<bool>('watched caption media');
final _settledCaptionPreparations = Expando<bool>('settled caption media');

extension _UploaderEarlyRender on _UploaderScreenState {
  _EarlyRenderSlot get _earlyRenderSlot =>
      _earlyRenderSlots[this] ??= _EarlyRenderSlot();

  /// Android only: the web and iPhone keep preparing at Post.
  bool get _earlyRenderPlatform {
    var anyPlatform = false;
    assert(() {
      anyPlatform = debugEarlyPublishRenderOnAnyPlatform;
      return true;
    }());
    return anyPlatform || (!kIsWeb && Platform.isAndroid);
  }

  /// Looks again, once the current change is done, whether files should be
  /// made ahead, kept or deleted. Every state change of the screen calls it.
  void _scheduleEarlyPublishRender() {
    if (!_earlyRenderPlatform || !mounted) return;
    final slot = _earlyRenderSlot;
    slot.lifecycle ??= AppLifecycleListener(onStateChange: (_) {
      if (mounted) _scheduleEarlyPublishRender();
    });
    if (slot.checkScheduled) return;
    slot.checkScheduled = true;
    scheduleMicrotask(() {
      slot.checkScheduled = false;
      if (mounted) _reconcileEarlyPublishRender();
    });
  }

  void _reconcileEarlyPublishRender() {
    // A send (and its own save, which moves the clip) takes the files.
    if (_isSubmitting || _isSavingDraft) return;
    if (_earlyRenderAway || _earlyRenderSlot.previewsOpen > 0) {
      _pauseEarlyPublishRender();
      return;
    }
    final slot = _earlyRenderSlot;
    final work = slot.work;
    // Nothing runs, and nothing may start before the seller leaves the clip
    // step: the usual case on the first steps, kept cheap.
    if (work == null &&
        !UploaderStepOrder.isAfter(_currentStep, UploaderStep.clip)) {
      return;
    }
    final request = _earlyRenderRequest();
    if (work != null) {
      if (request != null && work.madeFor(request.inputs)) {
        _startEarlyShrink(work);
        return;
      }
      slot.work = null;
      unawaited(_discardEarlyRender(work));
    }
    if (request == null || !_earlyRenderMayStart) return;
    slot.work = _startEarlyRender(request.inputs, request.plan);
  }

  /// What a send of the composer as it is now would prepare, or null when
  /// nothing may be made ahead for it: no clip or account, a clip set, a
  /// draft with uploads already saved (its send reuses them), or a TikTok
  /// direct post whose length limit is not known yet.
  ({_EarlyRenderInputs inputs, _EarlyRenderPlan plan})? _earlyRenderRequest() {
    if (!_earlyRenderPlatform ||
        !_channelTrimAvailable ||
        _activeDraftUploadedMedia != null) {
      return null;
    }
    final user = PostDeeAuthSessionStore.instance.session.stableUserId;
    final path = _localFilePathController.text.trim();
    if (user == null || path.isEmpty) return null;
    final separatePlan = _separateSendPlan;
    final sent = _platformsToSend(separatePlan);
    if (sent.isEmpty) return null;
    final prepareTikTok = _selectedPlatforms.contains(SocialPlatform.tiktok);
    // As the send decides TikTok's limit (see _createPostWhileLocked).
    final tikTokDirect = prepareTikTok &&
        _platformSettings.tiktokPublishMode == TikTokPublishMode.directPost &&
        separatePlan?.isAccepted(SocialPlatform.tiktok) != true;
    final directLimit =
        _tikTokPublishingOptions?.creatorInfo.maxVideoPostDurationSec;
    if (tikTokDirect && directLimit == null) return null;
    final tikTokMaxDurationSeconds = platformVideoDurationRule(
            SocialPlatform.tiktok,
            tikTokMaxDurationSeconds: tikTokDirect ? directLimit : null)!
        .maximumSeconds;
    final fit = _pictureFitForPost;
    final width = _readPositiveInt(_widthController);
    final height = _readPositiveInt(_heightController);
    final planned = Set<SocialPlatform>.of(_selectedPlatforms);
    final ranges = _trimSendRanges(
        platforms: sent, receipt: null, separatePlan: separatePlan);
    final trimmed = ranges == null
        ? null
        : assignChannelTrimFiles(platforms: sent, ranges: ranges).needed;
    if (trimmed != null && trimmed.isEmpty) return null;
    final files = trimmed == null
        ? _wholeClipPreparationFiles(
            planned: planned, sent: sent, prepareTikTok: prepareTikTok, fit: fit)
        : _trimPreparationFiles(trimmed,
            width: width,
            height: height,
            displayWidth: width,
            displayHeight: height,
            fit: fit);
    return (
      inputs: (
        user: user,
        draftOwner: widget.draftStore == null ? user : null,
        sourcePath: path,
        // The name the draft is saved with (see _currentDraftSaveRequest).
        sourceName: (_selectedVideoName ?? '').trim().isNotEmpty
            ? _selectedVideoName!.trim()
            : _readFileNameFromPath(path),
        tikTokMaxDurationSeconds: tikTokMaxDurationSeconds,
        files: files,
      ),
      plan: (
        planned: planned,
        sent: sent,
        prepareTikTok: prepareTikTok,
        fit: fit,
        width: width,
        height: height,
        trimmed: trimmed,
      ),
    );
  }

  /// The seller is in another app. Android may end an app in the
  /// background, and a run that ends during a Media3 job counts against the
  /// phone (`Media3CrashGuard`), so nothing renders ahead meanwhile.
  bool get _earlyRenderAway => switch (WidgetsBinding.instance.lifecycleState) {
        AppLifecycleState.hidden ||
        AppLifecycleState.paused ||
        AppLifecycleState.detached =>
          true,
        _ => false,
      };

  /// Stops what renders while the seller is away or a preview is open: work
  /// still making the send's usual files is deleted (it starts again on
  /// return); smaller files being made stop and delete themselves, and the
  /// usual files stay.
  void _pauseEarlyPublishRender() {
    final slot = _earlyRenderSlot;
    final work = slot.work;
    if (work == null) return;
    if (work.made == null) {
      slot.work = null;
      unawaited(_discardEarlyRender(work));
      return;
    }
    final shrinking = work.shrinking;
    if (shrinking == null || work.shrunk != null || work.shrinkPaused) return;
    work.shrinkPaused = true;
    // Made again on return, once this one has stopped.
    unawaited(shrinking.whenComplete(() {
      if (!identical(work.shrinking, shrinking)) return;
      work
        ..shrinking = null
        ..shrinkPaused = false;
    }));
    _noteEarlyRenderStopping(shrinking);
  }

  /// The seller is past the clip step and in the app with no preview open,
  /// nothing else is busy (the clip editor's own render included), earlier
  /// work has stopped, and no other files are kept or made ahead for a send.
  bool get _earlyRenderMayStart =>
      UploaderStepOrder.isAfter(_currentStep, UploaderStep.clip) &&
      !_earlyRenderAway &&
      _earlyRenderSlot.previewsOpen == 0 &&
      _earlyRenderSlot.stopping == null &&
      !_isOpeningClipEditor &&
      !_formBusy &&
      !_channelTrimFlowOpen &&
      _preparingClip == null &&
      _keptPublishPreparation == null &&
      _clipPrefetch == null &&
      !_captionWorkBusy;

  /// The AI caption goes first: its media is being prepared, or may start
  /// once the plan's caption allowance is known, or the AI is writing.
  bool get _captionWorkBusy {
    if (_isGeneratingCaption) return true;
    if (_captionPreparationRequested && _isLoadingCaptionQuota) return true;
    final preparation = _captionPreparation;
    if (preparation == null ||
        _settledCaptionPreparations[preparation] == true) {
      return false;
    }
    if (_watchedCaptionPreparations[preparation] != true) {
      _watchedCaptionPreparations[preparation] = true;
      // Looks again once the media and frames are ready, or have failed.
      unawaited(Future.wait<Object?>([preparation.media, preparation.frames])
          .then<void>((_) {}, onError: (Object _) {})
          .whenComplete(() {
        _settledCaptionPreparations[preparation] = true;
        if (mounted) _scheduleEarlyPublishRender();
      }));
    }
    return true;
  }

  _EarlyPublishRender? _startEarlyRender(
      _EarlyRenderInputs inputs, _EarlyRenderPlan plan) {
    final int sourceBytes;
    try {
      final stat = File(inputs.sourcePath).statSync();
      if (stat.type != FileSystemEntityType.file || stat.size < 1) return null;
      sourceBytes = stat.size;
    } catch (_) {
      return null;
    }
    final work = _EarlyPublishRender(inputs, plan, sourceBytes);
    bool stopped() =>
        work.cancelled ||
        !mounted ||
        PostDeeAuthSessionStore.instance.session.stableUserId !=
            inputs.user ||
        (work.sendCancelled?.call() ?? false);
    work.result = _runEarlyRender(work, plan, stopped).then((kept) {
      work.made = kept;
      // The smaller files may start now.
      if (kept != null && mounted) _scheduleEarlyPublishRender();
      return kept;
    });
    return work;
  }

  /// Starts making [work]'s large main files smaller once its usual files
  /// exist and nothing else is busy (the AI caption first, as for [work]).
  void _startEarlyShrink(_EarlyPublishRender work) {
    final kept = work.made;
    if (kept == null ||
        work.shrinking != null ||
        work.taken ||
        work.cancelled ||
        !_earlyRenderMayStart) {
      return;
    }
    final user = work.inputs.user;
    bool stopped() =>
        work.cancelled ||
        work.taken ||
        work.shrinkPaused ||
        !mounted ||
        PostDeeAuthSessionStore.instance.session.stableUserId != user;
    work.shrinking = _shrinkEarlyRender(work, kept, stopped);
  }

  /// Makes the files as the send would, without its status lines, notes or
  /// caption checks (the send checks captions before it takes them). Any
  /// problem gives null: the send then prepares again and reports it.
  Future<_KeptPublishPreparation?> _runEarlyRender(_EarlyPublishRender work,
      _EarlyRenderPlan plan, bool Function() stopped) async {
    final inputs = work.inputs;
    final source = File(inputs.sourcePath);
    final temporaries = <TikTokPreparedVideoResult>[];
    final trimWork = _TrimSendWork();
    void report(PublishFlowStage stage, double fraction,
        {String? detail, bool followsBytes = false}) {
      work.lastProgress = (stage: stage, fraction: fraction, detail: detail);
      work.sendReport
          ?.call(stage, fraction, detail: detail, followsBytes: followsBytes);
    }

    void ensureOwned() {
      if (stopped()) throw const _PublishCancelledException();
    }

    // The media checks the send makes on each file it prepares.
    void check(SocialPlatform platform, PublishMediaMetadata? media) {
      if (validatePlatformMediaPreflight(platform: platform, media: media) !=
          null) {
        throw const _PublishCancelledException();
      }
    }

    // Kept under a stand-in key until a send's own key takes it.
    final _PublishPreparationKey key = (
      owner: (user: inputs.user, draftOwner: inputs.draftOwner, draftId: ''),
      sourcePath: inputs.sourcePath,
      sourceBytes: work.sourceBytes,
      sourceFingerprint: '',
      sourceName: inputs.sourceName,
      tikTokMaxDurationSeconds: inputs.tikTokMaxDurationSeconds,
      files: inputs.files,
    );
    try {
      if (await _earlyRenderNeeded(source, plan)) {
        ensureOwned();
        _KeptPublishPreparation? kept;
        final trimmed = plan.trimmed;
        if (trimmed != null) {
          final made = await _makeTrimSendFiles(
            work: trimWork,
            needed: trimmed,
            sourceFile: source,
            fileName: inputs.sourceName,
            width: plan.width,
            height: plan.height,
            displayWidth: plan.width,
            displayHeight: plan.height,
            fit: plan.fit,
            tikTokMaxDurationSeconds: inputs.tikTokMaxDurationSeconds,
            renderBudget: PublishRenderBudget()
              ..expect((trimmed.any((need) => need.range != null) ? 1 : 0) +
                  trimmed.length),
            report: report,
            ensureOwned: ensureOwned,
            isCancelled: stopped,
            cancelRequested: stopped,
            check: check,
            showStatus: false,
            noteToneMapSkips: false,
          );
          kept = _KeptPublishPreparation.of(
              key: key,
              prepared: trimWork.prepared,
              segments: trimWork.segments,
              trimFiles: made.files,
              tikTok: made.tikTok);
        } else {
          final files = await _preparePublishFiles(
            source: source,
            sourceName: inputs.sourceName,
            sourceIsOriginal: true,
            planned: plan.planned,
            sent: plan.sent,
            prepareTikTok: plan.prepareTikTok,
            tikTokMaxDurationSeconds: inputs.tikTokMaxDurationSeconds,
            fit: plan.fit,
            temporaries: temporaries,
            report: report,
            budget: PublishRenderBudget()..expect(1),
            ensureOwned: ensureOwned,
            isCancelled: stopped,
            check: check,
            noteToneMapSkips: false,
            showStatus: false,
          );
          if (!files.mainUnsupported) {
            kept = _KeptPublishPreparation.of(
                key: key, prepared: temporaries, wholeClip: files);
          }
        }
        if (kept != null && !stopped()) return kept;
      }
    } catch (_) {
      // The send prepares again and reports any problem in the usual way.
    }
    for (final video in temporaries) {
      try {
        await video.cleanupTemporaryFiles();
      } catch (_) {/* Temporary files; best effort. */}
    }
    try {
      await trimWork.cleanup();
    } catch (_) {/* Temporary files; best effort. */}
    return null;
  }

  /// Whether the send of [plan] would cut or render anything beyond copying
  /// the clip's streams: a trimmed part always is; a whole file is when its
  /// main must be encoded or a channel needs its own copy. A main file worth
  /// making smaller counts too.
  Future<bool> _earlyRenderNeeded(File source, _EarlyRenderPlan plan) async {
    final trimmed = plan.trimmed;
    if (trimmed != null && trimmed.any((need) => need.range != null)) {
      return true;
    }
    final PublishMediaMetadata media;
    try {
      media = await (widget.probePublishMedia ??
          const FfmpegPublishMediaProbe().call)(source);
    } catch (_) {
      return false;
    }
    final video = PublishVideoSource.fromMediaMetadata(media);
    if (video == null) return false;
    final fillContent = await _pictureContentToFill(source, video, plan.fit);
    bool renders(Set<SocialPlatform> planned, Set<SocialPlatform> sent,
        bool prepareTikTok) {
      final files = planPublishVideos(
          source: video,
          platforms: planned,
          mainMustBePrepared: prepareTikTok,
          fit: plan.fit,
          fillContent: fillContent);
      if (files.mainUnsupported) return false;
      return (files.main != null && !files.mainMayPassThrough) ||
          sent.any((platform) =>
              (files.platformVariants[platform] ?? PublishVideoVariant.main) !=
              PublishVideoVariant.main) ||
          // A large main sent with the clip's own streams is made smaller.
          _earlyShrinkWanted(video, files, sent);
    }

    if (trimmed != null) {
      return trimmed.any((need) => renders(
          need.platforms, need.platforms, need.needsTikTokPreparation));
    }
    return renders(plan.planned, plan.sent, plan.prepareTikTok);
  }

  /// The files made ahead for a send with [key], waiting for them when they
  /// are still being made; null when there are none or they are for
  /// something else, which is then deleted. Smaller main files are used when
  /// they are ready and never waited for: unfinished ones stop and are
  /// deleted. Files that are the clip itself (a stream copy that fell back
  /// to the original) are not used once Post has saved the clip into the
  /// draft's folder: the send reads that copy.
  Future<_KeptPublishPreparation?> _takeEarlyPublishRender(
    _PublishPreparationKey? key, {
    _PublishProgressReport? report,
    bool Function()? isCancelled,
  }) async {
    final slot = _earlyRenderSlots[this];
    final work = slot?.work;
    if (slot == null || work == null) return null;
    slot.work = null;
    if (key == null || !work.serves(key)) {
      // The send renders next: let this work stop first, within reason.
      await _discardEarlyRender(work)
          .timeout(_earlyRenderStopWait, onTimeout: () {});
      return null;
    }
    work
      ..taken = true
      ..sendCancelled = isCancelled
      ..sendReport = report;
    final last = work.lastProgress;
    if (report != null) {
      report(PublishFlowStage.preparing, PublishProgressBudget.rendersStart);
      if (last != null) report(last.stage, last.fraction, detail: last.detail);
    }
    final made = await work.result;
    if (made == null) return null;
    final kept = work.shrunk ?? made;
    final shrinking = work.shrinking;
    // Smaller files still being made stop (the work is taken) and delete
    // themselves; nothing else renders until they have.
    if (shrinking != null && work.shrunk == null) {
      _noteEarlyRenderStopping(shrinking);
    }
    if (work.cancelled ||
        !kept.stillOnDisk ||
        (key.sourcePath != work.inputs.sourcePath &&
            kept.references(work.inputs.sourcePath))) {
      unawaited(kept.discard().catchError((Object _) {}));
      // The send renders next: let the smaller encode stop first, within
      // reason, as for discarded work.
      if (shrinking != null && work.shrunk == null) {
        await shrinking
            .then<void>((_) {}, onError: (Object _) {})
            .timeout(_earlyRenderStopWait, onTimeout: () {});
      }
      return null;
    }
    return kept.rekeyed(key);
  }

  /// A save copied the clip at [from] into the draft's own [to]: files made
  /// from [from] are still this clip's files.
  void _earlyPublishRenderClipSaved(String from, String to) {
    final work = _earlyRenderSlots[this]?.work;
    if (work != null && work.sourcePaths.contains(from)) {
      work.sourcePaths.add(to);
    }
  }

  /// A full-screen preview is opening over the composer: nothing renders
  /// ahead until [_releaseEarlyRenderAfterPreview], and running work stops
  /// as when the seller leaves the app. Returns a future that completes once
  /// that work has stopped, for the preview to open its clip after; null
  /// when nothing is stopping.
  Future<void>? _holdEarlyRenderForPreview() {
    if (!_earlyRenderPlatform) return null;
    final slot = _earlyRenderSlot;
    slot.previewsOpen++;
    _pauseEarlyPublishRender();
    return slot.stopping;
  }

  /// The preview opened by [_holdEarlyRenderForPreview] has closed: work
  /// made ahead may start again.
  void _releaseEarlyRenderAfterPreview() {
    final slot = _earlyRenderSlots[this];
    if (slot == null || slot.previewsOpen == 0) return;
    slot.previewsOpen--;
    _scheduleEarlyPublishRender();
  }

  /// Stops any early work and deletes its files once it has stopped.
  void _dropEarlyPublishRender() {
    final slot = _earlyRenderSlots[this];
    // Made again by the next look, while the screen is still open.
    slot?.lifecycle?.dispose();
    slot?.lifecycle = null;
    final work = slot?.work;
    if (slot == null || work == null) return;
    slot.work = null;
    unawaited(_discardEarlyRender(work));
  }

  /// Stops [work] and deletes its files once it has stopped; the returned
  /// future completes then.
  Future<void> _discardEarlyRender(_EarlyPublishRender work) {
    work.cancelled = true;
    final stopped = work.result.then((made) async {
      // Smaller files being made stop first; once made, they hold every
      // file kept.
      try {
        await work.shrinking;
      } catch (_) {/* It deletes its own files. */}
      await (work.shrunk ?? made)?.discard();
    }).then<void>((_) {}, onError: (Object _) {});
    _noteEarlyRenderStopping(stopped);
    return stopped;
  }

  /// Nothing new starts until [stopping] (and anything still stopping
  /// before it) completes, so two renders never share the video engine.
  void _noteEarlyRenderStopping(Future<Object?> stopping) {
    final slot = _earlyRenderSlots[this];
    if (slot == null) return;
    final previous = slot.stopping;
    final done = Future.wait<Object?>([
      if (previous != null) previous,
      stopping,
    ]).then<void>((_) {}, onError: (Object _) {});
    slot.stopping = done;
    unawaited(done.whenComplete(() {
      if (identical(slot.stopping, done)) slot.stopping = null;
      if (mounted) _scheduleEarlyPublishRender();
    }));
  }
}
