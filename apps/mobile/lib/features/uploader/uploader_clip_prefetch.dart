part of 'uploader_screen.dart';

/// The next clip of a clip set, prepared while the clip before it uploads
/// (owner request 2026-12-02: faster posting of several clips). Preparing
/// uses the phone's video engine and uploading uses the network, so the two
/// overlap instead of waiting for each other.
///
/// The files are made under the same [_PublishPreparationKey] the clip's own
/// send computes. That send uses them only when its key is equal (same
/// account, draft, clip bytes and fingerprint, channels and TikTok limit);
/// any difference makes it prepare from the start, so a file made ahead is
/// never sent for anything else.
class _ClipPrefetch {
  _ClipPrefetch(this.key);

  final _PublishPreparationKey key;

  /// Set when the clip set stops, the account changes or another send no
  /// longer wants these files; the work stops and its files are deleted.
  bool cancelled = false;

  late final Future<_KeptPublishPreparation?> result;
}

extension _UploaderClipPrefetch on _UploaderScreenState {
  /// Starts preparing [draft]'s whole-clip files for [platforms] in the
  /// background, unless a prefetch is already running or the clip is one
  /// this does not cover: no fingerprint yet, an upload receipt (its send
  /// reuses that), per-channel trims or schedules (their sends plan their
  /// own files), or a TikTok direct post without its duration limit.
  /// [stillCurrent] turning false (the set stopped, the account changed)
  /// cancels it.
  void _startClipPrefetch({
    required PublishDraft draft,
    required Set<SocialPlatform> platforms,
    required PlatformPublishSettings settings,
    required TikTokPublishingOptionsResult? tikTokOptions,
    required bool Function() stillCurrent,
  }) {
    // The clip's own send may already have started (its draft is loaded):
    // it prepares its files itself, so nothing is made twice.
    if (_clipPrefetch != null ||
        !mounted ||
        platforms.isEmpty ||
        _activeDraftId == draft.id) {
      return;
    }
    final fingerprint = draft.mediaContentFingerprint;
    if (fingerprint == null ||
        draft.uploadedMedia != null ||
        draft.channelTrimPlan != null ||
        draft.platformSchedulePlan != null) {
      return;
    }
    final prepareTikTok = platforms.contains(SocialPlatform.tiktok);
    final tikTokDirect = prepareTikTok &&
        settings.tiktokPublishMode == TikTokPublishMode.directPost;
    final directLimit = tikTokOptions?.creatorInfo.maxVideoPostDurationSec;
    if (tikTokDirect && directLimit == null) return;
    final tikTokMaxDurationSeconds = platformVideoDurationRule(
            SocialPlatform.tiktok,
            tikTokMaxDurationSeconds: tikTokDirect ? directLimit : null)!
        .maximumSeconds;
    final user = PostDeeAuthSessionStore.instance.session.stableUserId;
    final source = File(draft.videoPath);
    // The same key the clip's own send computes (see _createPostWhileLocked).
    final key = _publishPreparationKey(
      owner: (
        user: user,
        draftOwner: widget.draftStore == null ? user : null,
        draftId: draft.id,
      ),
      source: source,
      sourceFingerprint: fingerprint,
      sourceName: draft.videoName,
      tikTokMaxDurationSeconds: tikTokMaxDurationSeconds,
      files: _wholeClipPreparationFiles(
          planned: platforms,
          sent: platforms,
          prepareTikTok: prepareTikTok,
          fit: draft.pictureFit),
    );
    if (key == null) return;
    final prefetch = _ClipPrefetch(key);
    _clipPrefetch = prefetch;
    bool stopped() =>
        prefetch.cancelled ||
        !mounted ||
        PostDeeAuthSessionStore.instance.session.stableUserId != user ||
        !stillCurrent();
    prefetch.result = _runClipPrefetch(
      prefetch,
      source: source,
      sourceName: draft.videoName,
      platforms: platforms,
      prepareTikTok: prepareTikTok,
      tikTokMaxDurationSeconds: tikTokMaxDurationSeconds,
      fit: draft.pictureFit,
      stopped: stopped,
    );
  }

  /// Makes the files as the clip's own send would, without its progress
  /// lines or notes. Any problem gives null: the clip's own send then
  /// prepares again and reports it in the usual way.
  Future<_KeptPublishPreparation?> _runClipPrefetch(
    _ClipPrefetch prefetch, {
    required File source,
    required String sourceName,
    required Set<SocialPlatform> platforms,
    required bool prepareTikTok,
    required int tikTokMaxDurationSeconds,
    required PublishPictureFit fit,
    required bool Function() stopped,
  }) async {
    final temporaries = <TikTokPreparedVideoResult>[];
    try {
      final files = await _preparePublishFiles(
        source: source,
        sourceName: sourceName,
        sourceIsOriginal: true,
        planned: platforms,
        sent: platforms,
        prepareTikTok: prepareTikTok,
        tikTokMaxDurationSeconds: tikTokMaxDurationSeconds,
        fit: fit,
        temporaries: temporaries,
        report: (stage, fraction, {detail, followsBytes = false}) {},
        budget: PublishRenderBudget()..expect(1),
        ensureOwned: () {
          if (stopped()) throw const _PublishCancelledException();
        },
        isCancelled: stopped,
        check: (platform, media) {
          if (validatePlatformMediaPreflight(
                  platform: platform, media: media) !=
              null) {
            throw const _PublishCancelledException();
          }
        },
        noteToneMapSkips: false,
        // The clip being sent owns the status line.
        showStatus: false,
      );
      if (!stopped() && !files.mainUnsupported) {
        final kept = _KeptPublishPreparation.of(
            key: prefetch.key, prepared: temporaries, wholeClip: files);
        if (kept != null) return kept;
      }
    } catch (_) {
      // The clip's own send prepares again and reports any problem.
    }
    for (final video in temporaries) {
      try {
        await video.cleanupTemporaryFiles();
      } catch (_) {/* Temporary files; best effort. */}
    }
    return null;
  }

  /// The files made ahead for [key], waiting for them when they are still
  /// being made. A prefetch for anything else is cancelled and deleted.
  Future<_KeptPublishPreparation?> _takeClipPrefetch(
      _PublishPreparationKey? key) async {
    final prefetch = _clipPrefetch;
    if (prefetch == null) return null;
    _clipPrefetch = null;
    if (key == null || prefetch.key != key) {
      _discardClipPrefetch(prefetch);
      return null;
    }
    final kept = await prefetch.result;
    if (kept == null) return null;
    if (prefetch.cancelled || !kept.stillOnDisk) {
      unawaited(kept.discard().catchError((Object _) {}));
      return null;
    }
    return kept;
  }

  /// Stops any prefetch and deletes its files once it has stopped.
  void _dropClipPrefetch() {
    final prefetch = _clipPrefetch;
    _clipPrefetch = null;
    if (prefetch != null) _discardClipPrefetch(prefetch);
  }

  void _discardClipPrefetch(_ClipPrefetch prefetch) {
    prefetch.cancelled = true;
    unawaited(prefetch.result
        .then((kept) => kept?.discard())
        .catchError((Object _) {}));
  }
}
