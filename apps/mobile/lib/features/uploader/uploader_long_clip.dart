part of 'uploader_screen.dart';

/// The clip step's first-time guide to the long-clip box. [seen] is null
/// while the account's answer is loading; a failed read counts as seen.
class _LongClipGuideState {
  final link = LayerLink();
  final targetKey = GlobalKey();
  String? owner;
  bool? seen;

  /// The box's one reveal per clip (its path): the clip waiting for it, the
  /// last clip that had it (or lost it to the seller's own scrolling), and
  /// whether a check is already queued for the next frame.
  String? revealPending;
  String? revealDone;
  bool revealQueued = false;
  bool watchingSellerScroll = false;
}

/// The clip step's answer to a clip that is too long (owner decision
/// 2026-12-06): the length card lists the channels chosen on the channels
/// step before it, one box above it offers "trim to fit" and "split into
/// parts", and the first time an account meets that box a dismissible guide
/// explains it.
extension _UploaderLongClip on _UploaderScreenState {
  /// The channels the length card lists, in the card's order: the selected
  /// ones; with none selected the connected ones; with none connected
  /// (nothing connected, still loading, or the load failed) every automatic
  /// one.
  List<SocialPlatform> get _lengthGuidePlatforms {
    final selected = [
      for (final platform in VideoDurationGuide.listable)
        if (_selectedPlatforms.contains(platform)) platform,
    ];
    if (selected.isNotEmpty) return selected;
    final connected = [
      for (final platform in VideoDurationGuide.listable)
        if (_connectedPlatforms.contains(platform)) platform,
    ];
    return connected.isEmpty ? VideoDurationGuide.platforms : connected;
  }

  /// Listed channels the clip is too long for that have no part yet: the
  /// card's "too long" rows. 0 while the clip length is unknown.
  int get _longClipOverLengthCount {
    final duration = _videoDurationSeconds;
    if (duration == null || !duration.isFinite || duration <= 0) return 0;
    return _lengthGuidePlatforms
        .where((platform) =>
            channelNeedsTrim(
                sourceDurationSeconds: duration,
                rule: _channelTrimRule(platform)) &&
            _channelTrimRangeFor(platform) == null)
        .length;
  }

  /// The box's trim tile: only while a listed channel can still be trimmed.
  VoidCallback? get _longClipTrimAction =>
      _channelTrimEditable && _guideTrimRules.isNotEmpty
          ? _offerChannelTrimFromGuide
          : null;

  /// The box's split tile shows while a listed channel is too long for the
  /// post; it is drawn disabled while splitting cannot start.
  bool get _longClipShowsSplit =>
      _clipSplitExceededPlatforms.any(_lengthGuidePlatforms.contains);

  LongClipActions _longClipActions(
          {bool guideCopy = false,
          VoidCallback? onTrimToFit,
          VoidCallback? onSplit}) =>
      LongClipActions(
        overLengthCount: _longClipOverLengthCount,
        onTrimToFit: onTrimToFit,
        showSplit: _longClipShowsSplit,
        onSplit: onSplit,
        splitNeedsSubmissionRecovery:
            _activeDraftUploadedMedia != null || _requiresNewSubmissionAttempt,
        guideCopy: guideCopy,
      );

  /// The box above the length card, with the gap above it; nothing while
  /// neither tile would show.
  List<Widget> _buildLongClipActions() {
    final trim = _longClipTrimAction;
    if ((trim == null && !_longClipShowsSplit) ||
        _longClipOverLengthCount < 1) {
      return const [];
    }
    _queueLongClipReveal();
    return [
      const SizedBox(height: AppTheme.spaceMd),
      CompositedTransformTarget(
        key: _longClipGuide.targetKey,
        link: _longClipGuide.link,
        child: _longClipActions(
          onTrimToFit: trim,
          onSplit: _clipSplitOfferable ? _openClipSplitPlan : null,
        ),
      ),
    ];
  }

  /// The box can start under the Back/Next bar, so it is brought fully into
  /// view once per clip, the first time it shows on the clip step. Called
  /// while building the box; the check runs after that frame.
  void _queueLongClipReveal() {
    final guide = _longClipGuide;
    final clip = _localFilePathController.text;
    if (guide.revealDone == clip ||
        _currentStep != 0 ||
        widget.clipGroupEditor ||
        _clipCaptionComposer != null) {
      return;
    }
    guide.revealPending = clip;
    if (!guide.watchingSellerScroll) {
      guide.watchingSellerScroll = true;
      // The seller's own drag or fling (never a scroll the app makes) takes
      // over: the box waiting for its reveal no longer gets one.
      _formScrollController.addListener(() {
        final positions = _formScrollController.positions;
        if (guide.revealPending != null &&
            positions.length == 1 &&
            longClipSellerScrolling(positions.single)) {
          guide.revealDone = guide.revealPending;
          guide.revealPending = null;
        }
      });
    }
    if (guide.revealQueued) return;
    guide.revealQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      guide.revealQueued = false;
      if (mounted) _revealLongClipBox();
    });
  }

  void _revealLongClipBox() {
    final guide = _longClipGuide;
    final clip = guide.revealPending;
    final box = guide.targetKey.currentContext;
    if (clip == null ||
        clip != _localFilePathController.text ||
        box == null ||
        _currentStep != 0 ||
        !_formScrollController.hasClients) {
      return;
    }
    // The post credits above the box reload for a new clip and their strip
    // is taller than the "loading" line, so the box would slide back under
    // the bar (2026-12-06); a guide still loading may show and reveal it
    // itself. Their answer rebuilds the step and queues this check again.
    if (_isLoadingPostQuota || (guide.seen == null && guide.owner != null)) {
      return;
    }
    guide.revealPending = null;
    guide.revealDone = clip;
    // The first-time guide keeps the box in view itself.
    if (_showsLongClipGuide) return;
    final offset = longClipRevealOffset(box);
    if (offset == null) return;
    if (_uploaderMotionAllowed(context, _appIsResumed)) {
      unawaited(_formScrollController.animateTo(offset,
          duration: const Duration(milliseconds: 220), curve: Curves.ease));
    } else {
      _formScrollController.jumpTo(offset);
    }
  }

  /// A notice the app reveals at the top of the clip step wins over the
  /// box's reveal for this clip: the notice names the box below it, and the
  /// reveal would pull it out of view (the review check sending the seller
  /// here, or Next refused while the post credits load).
  void _yieldLongClipRevealToNotice() {
    if (_currentStep != 0) return;
    _longClipGuide
      ..revealPending = null
      ..revealDone = _localFilePathController.text;
  }

  /// The guide shows once per account, the first time both actions are
  /// offered for a clip too long for a listed connected channel, and waits
  /// while anything else is happening on the step.
  bool get _showsLongClipGuide =>
      _currentStep == 0 &&
      _longClipGuide.seen == false &&
      _longClipGuide.owner != null &&
      _longClipGuide.owner ==
          PostDeeAuthSessionStore.instance.session.stableUserId &&
      _clipCaptionComposer == null &&
      !widget.clipGroupEditor &&
      _lengthGuidePlatforms.any(_connectedPlatforms.contains) &&
      _longClipTrimAction != null &&
      _longClipShowsSplit &&
      _clipSplitOfferable &&
      _longClipOverLengthCount > 0 &&
      !_formBusy &&
      !_isGeneratingCaption &&
      !_channelTrimFlowOpen &&
      !_isPlanningClipSplit &&
      _preparingClip == null;

  Future<void> _loadLongClipGuide() async {
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    if (owner == null || widget.clipGroupEditor) return;
    _longClipGuide.owner = owner;
    var seen = true;
    try {
      seen = await resolveLongClipGuideStore(widget.longClipGuideStore)
          .hasSeen(owner);
    } catch (_) {
      // A broken preference never covers the clip step.
    }
    if (!mounted || _longClipGuide.owner != owner) return;
    _updateChannelTrimState(() => _longClipGuide.seen = seen);
  }

  /// Closes the guide for good on this device: "Got it", or either action
  /// in its copy of the box.
  void _dismissLongClipGuide() {
    final owner = _longClipGuide.owner;
    if (owner == null || _longClipGuide.seen != false) return;
    _updateChannelTrimState(() => _longClipGuide.seen = true);
    unawaited(() async {
      try {
        await resolveLongClipGuideStore(widget.longClipGuideStore)
            .markSeen(owner);
      } catch (_) {
        // The guide is closed for this visit; it may return next time.
      }
    }());
  }

  Widget _buildLongClipGuide(BuildContext context) => LongClipGuideLayer(
        key: const ValueKey('long-clip-guide'),
        link: _longClipGuide.link,
        targetKey: _longClipGuide.targetKey,
        actions: _longClipActions(
          guideCopy: true,
          onTrimToFit: () {
            _dismissLongClipGuide();
            unawaited(_offerChannelTrimFromGuide());
          },
          onSplit: () {
            _dismissLongClipGuide();
            unawaited(_openClipSplitPlan());
          },
        ),
        onDismiss: _dismissLongClipGuide,
      );
}
