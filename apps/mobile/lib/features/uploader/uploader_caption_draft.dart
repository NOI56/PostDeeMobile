part of 'uploader_screen.dart';

/// A single post's latest AI caption answer kept with its draft (2026-12-10,
/// see [PublishDraftAiCaptionResult]), so captions already paid for survive
/// the phone closing the app before the seller picks one.
extension _UploaderCaptionDraft on _UploaderScreenState {
  /// Only a single post keeps its answer with its draft; a clip set's parts
  /// and editors save through the set's own record.
  bool get _keepsAiCaptionWithDraft =>
      !widget.clipGroupEditor &&
      !_isClipGroupSharedCaption &&
      _clipCaptionComposer == null &&
      _activeClipGroupId == null &&
      !_activeIsClipGroupSource;

  /// The answer's place in the form snapshot: a new answer is a change, so
  /// the background save keeps it as it keeps edited text.
  int? get _aiCaptionDraftToken =>
      _keepsAiCaptionWithDraft ? _latestGeneratedCaption?.serial : null;

  /// What an answer was made for, as [_captionInputContext] says, without
  /// what saving and reopening change or what is not the post's own: the
  /// save's own entry, the draft list's generation, the clip's path (a draft
  /// keeps its own copy) and the account's writing style, which is read
  /// again after the app starts.
  String? _captionInputFit() {
    try {
      final stat = File(_localFilePathController.text).statSync();
      if (stat.type != FileSystemEntityType.file || stat.size < 1) return null;
      return jsonEncode([
        stat.size,
        _aiGuidanceController.text.trim(),
        _captionLanguage,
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

  /// Whether [result] still fits the form: an answer made on this screen by
  /// its caption context, one read back from a draft by that draft, its clip
  /// copy and [_captionInputFit].
  bool _captionResultFits(_GeneratedCaptionResult result) {
    final fit = result.draftFit;
    if (fit == null) return _captionContextIsCurrent(result.inputContext);
    return _keepsAiCaptionWithDraft &&
        result.draftId == _activeDraftId &&
        result.sourcePath == _localFilePathController.text &&
        fit == _captionInputFit();
  }

  /// The answer a save of this post keeps with its draft, while it still
  /// fits the post.
  PublishDraftAiCaptionResult? get _draftAiCaptionResult {
    if (!_keepsAiCaptionWithDraft) return null;
    final result = _reusableCaptionResult;
    final fit = _captionInputFit();
    if (result == null || fit == null) return null;
    return PublishDraftAiCaptionResult(
      choices: result.choices,
      platformCaptions: {
        for (final entry in result.captions.entries)
          entry.key.apiValue: entry.value,
      },
      seoKeywords: result.seoKeywords,
      youtubeTitle: result.youtubeTitle,
      creditsUsed: result.creditsUsed,
      inputFit: fit,
    );
  }

  /// The answer [draft] kept, bound to [draft]; null when it kept none.
  _GeneratedCaptionResult? _captionResultFromDraft(PublishDraft draft,
      {int? serial}) {
    final saved = draft.aiCaptionResult;
    if (saved == null) return null;
    return _GeneratedCaptionResult(
      session: PostDeeAuthSessionStore.instance.captureSession(),
      inputContext: null,
      draftId: draft.id,
      draftFit: saved.inputFit,
      serial: serial,
      sourcePath: draft.videoPath,
      creditsUsed: saved.creditsUsed,
      choices: saved.choices,
      captions: {
        for (final entry in saved.platformCaptions.entries)
          if (_platformFromApiValue(entry.key) case final platform?)
            platform: entry.value,
      },
      seoKeywords: saved.seoKeywords,
      youtubeTitle: saved.youtubeTitle,
    );
  }

  /// Opening a single post's draft brings back the answer it kept, or none,
  /// so "ดูผล AI ที่สร้างไว้" offers it again without another charge. Runs
  /// inside the restore's setState, before its saved snapshot.
  void _restoreDraftCaptionResult(PublishDraft draft) {
    if (widget.clipGroupEditor ||
        _isClipGroupSharedCaption ||
        draft.clipGroupId != null ||
        draft.isClipGroupSource) {
      return;
    }
    _latestGeneratedCaption = _captionResultFromDraft(draft);
  }

  /// The screen's own save gives a new post the draft's clip copy, so the
  /// answer it kept stays bound to that draft from now on, under the same
  /// serial (it is not a change). [before] is the answer when the save
  /// started; an answer that landed during the save stays as it is.
  void _keepCaptionResultWithSavedDraft(
      PublishDraft saved, _GeneratedCaptionResult? before) {
    if (before == null ||
        saved.aiCaptionResult == null ||
        !identical(_latestGeneratedCaption, before)) {
      return;
    }
    _latestGeneratedCaption =
        _captionResultFromDraft(saved, serial: before.serial);
  }
}
