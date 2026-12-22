part of 'uploader_screen.dart';

/// The existing uploader owns the caption page. The durable group journal still
/// owns its immutable media destinations, receipts and submission identities.
class _ClipCaptionComposer {
  _ClipCaptionComposer(
      {required this.group,
      required this.source,
      required this.drafts,
      required this.store,
      required this.groupStore,
      required this.session,
      required VoidCallback onChanged})
      : _onChanged = onChanged {
    for (final item in group.items) {
      if (group.partOpeningFor(item) case final line?) {
        openings[item.draftId] = TextEditingController(text: line)
          ..addListener(onChanged);
      }
    }
    for (final item in group.items) {
      final draft = drafts[item.draftId];
      if (draft == null) continue;
      captions[item.draftId] = TextEditingController(text: draft.caption)
        ..addListener(onChanged);
      settings[item.draftId] = draft.platformSettings;
      for (final platform in SocialPlatform.values
          .where((p) => item.platformApiValues.contains(p.apiValue))) {
        platformCaptions['${item.draftId}:${platform.apiValue}'] =
            TextEditingController(
                text: draft.platformSettings.platformCaptions[platform] ?? '')
              ..addListener(onChanged);
      }
      if (!item.usesSharedCaption) custom.add(item.draftId);
    }
  }
  ClipGroupDraft group;
  final PublishDraft source;
  final Map<String, PublishDraft> drafts;
  final PublishDraftStore store;
  final ClipGroupDraftStore groupStore;
  final AuthSessionBinding session;
  final captions = <String, TextEditingController>{};
  final platformCaptions = <String, TextEditingController>{};
  final settings = <String, PlatformPublishSettings>{};
  final custom = <String>{};
  final platformOverrides = <(String, SocialPlatform)>{};
  final reviewController = ClipGroupReviewController();
  final VoidCallback _onChanged;

  /// Parts whose kept upload PostDee said it never posted, so they may take
  /// a new time (uploader_clip_group_retime.dart). Ends with this composer.
  final retimeVerified = <String>{};

  /// Each part's opening line by draft id (uploader_clip_part_openings.dart).
  /// The lines have no fields since 2026-12-11; with separate captions they
  /// are on the first line of each part's text, after "EP 2".
  final openings = <String, TextEditingController>{};

  /// Whether AI wrote opening lines for the set's parts. Only then does
  /// each part's separate caption start with EP and its line.
  bool get hasPartLines => openings.values
      .any((field) => normalizeClipPartOpening(field.text).isNotEmpty);

  /// Whether the parts start with "EP 2": the account's memory, read when
  /// the set opens (caption_episode_memory_store.dart), on until the seller
  /// deletes EP from every part.
  bool episodes = true;

  /// The set's channel captions before an AI caption for the whole set
  /// turned separate captions on, for undoing that caption; null otherwise.
  Map<SocialPlatform, String>? captionsBeforePartCaptions;

  /// [text] as [item]'s separate caption on [platform] starts: "EP 2" and
  /// the part's line on the first line, once AI has written lines.
  String partText(ClipGroupItem item, SocialPlatform platform, String text) =>
      hasPartLines
          ? ClipPartNumbering.forItem(group, item,
                  enabled: true, openings: openingTexts)
              .withOpening(platform, text, episode: episodes)
          : text;

  /// The lines before the last accepted AI caption, for undoing it.
  Map<String, String>? openingsBeforeAi;
  TextEditingController opening(String draftId) => openings.putIfAbsent(
      draftId, () => TextEditingController()..addListener(_onChanged));
  Map<String, String> get openingTexts =>
      {for (final entry in openings.entries) entry.key: entry.value.text};

  /// The filled lines only, in a fixed order, so building an empty field
  /// does not read as an edit (the set is not saved when the app leaves).
  Map<String, String> get _openingSnapshot => {
        for (final id in openings.keys.toList()..sort())
          if (normalizeClipPartOpening(openings[id]!.text) case final text
              when text.isNotEmpty)
            id: text,
      };
  bool legacyCaptions = false;
  bool savingReview = false;
  bool submittingReview = false;
  String? selectedDraftId;
  SocialPlatform? selectedPlatform;
  bool get owned => session.isCurrent && session.userId == group.ownerUserId;
  bool get sharedLocked =>
      !owned ||
      group.items.any((item) =>
          item.isAccepted || drafts[item.draftId]?.uploadedMedia != null);
  bool editable(ClipGroupItem item) =>
      owned &&
      !item.isAccepted &&
      drafts[item.draftId] != null &&
      drafts[item.draftId]!.uploadedMedia == null;
  bool get separate => settings.values.any((s) => s.usePlatformCaptions);
  Set<SocialPlatform> targets([String? id]) => {
        for (final item
            in group.items.where((item) => id == null || item.draftId == id))
          for (final p in SocialPlatform.values)
            if (item.platformApiValues.contains(p.apiValue)) p,
      };
  String caption(String id, String shared) =>
      custom.contains(id) ? captions[id]?.text ?? '' : shared;
  String get snapshot => jsonEncode([
        group.id,
        group.revision,
        reviewController.hasUnsavedChanges,
        _openingSnapshot,
        [
          for (final (id, platform) in platformOverrides)
            [id, platform.apiValue]
        ],
        for (final item in group.items)
          [
            item.draftId,
            custom.contains(item.draftId),
            captions[item.draftId]?.text,
            settings[item.draftId]?.toChangeCheckJson()
          ],
      ]);
  void dispose() {
    reviewController.dispose();
    for (final c in [
      ...captions.values,
      ...platformCaptions.values,
      ...openings.values
    ]) {
      c.dispose();
    }
  }
}

extension _UploaderClipCaptionComposer on _UploaderScreenState {
  void _composerInputChanged() {
    if (mounted) {
      _updateClipGroupState(() {
        _successMessage = null;
      });
    }
  }

  Future<void> _adoptClipGroupComposer(String groupId,
      {bool? openedSavedDraft}) async {
    if (_isOpeningClipGroup || widget.clipGroupEditor) return;
    final session = PostDeeAuthSessionStore.instance.captureSession();
    final owner = session.userId;
    if (owner == null) return;
    final generation = ++_clipGroupRouteGeneration;
    _isOpeningClipGroup = true;
    try {
      final resolved = await _resolveDraftStore();
      _guardClipGroup(session, owner);
      if (resolved is! ClipGroupDraftStore) {
        throw const ClipGroupDraftException('เปิดพื้นที่เก็บชุดคลิปไม่ได้ กรุณาลองใหม่');
      }
      final store = resolved as PublishDraftStore;
      final groupStore = resolved as ClipGroupDraftStore;
      final group = await groupStore.loadClipGroup(groupId);
      _guardClipGroup(session, owner);
      if (group == null || group.ownerUserId != owner) {
        throw const ClipGroupDraftException(
            'ไม่พบข้อมูลชุดคลิป กรุณาตรวจรายการฉบับร่าง');
      }
      if (group.isComplete) {
        _isOpeningClipGroup = false;
        await _openSavedClipGroup(groupId, reviewOnly: true);
        return;
      }
      final records = await store.listDrafts();
      _guardClipGroup(session, owner);
      final drafts = {
        for (final d in records.where((d) => d.ownerUserId == owner)) d.id: d
      };
      final source = drafts[group.sourceDraftId];
      if (source == null ||
          source.uploadedMedia != null ||
          (source.clipGroupId != null && source.clipGroupId != group.id)) {
        throw const ClipGroupDraftException(
            'เปิดคลิปต้นฉบับไม่ได้ ข้อความเดิมยังอยู่ กรุณาเปิดชุดคลิปใหม่');
      }
      final sourceFile = File(source.videoPath);
      if (!sourceFile.existsSync() || sourceFile.lengthSync() <= 0) {
        throw const ClipGroupDraftException(
            'ไม่พบวิดีโอของฉบับร่างนี้ในเครื่อง');
      }
      _clipCaptionComposer?.dispose();
      _clipCaptionComposer = null;
      final wasOpenedSavedDraft = openedSavedDraft ?? _openedSavedDraft;
      await _restoreDraft(source);
      _guardClipGroup(session, owner);
      if (_activeDraftId != source.id ||
          _localFilePathController.text != source.videoPath) {
        throw const ClipGroupDraftException(
            'เปิดคลิปต้นฉบับไม่ได้ ข้อความเดิมยังอยู่ กรุณาเปิดชุดคลิปใหม่');
      }
      final episodes = await _loadClipPartEpisodes(owner);
      _guardClipGroup(session, owner);
      final composer = _ClipCaptionComposer(
          group: group,
          source: source,
          drafts: drafts,
          store: store,
          groupStore: groupStore,
          session: session,
          onChanged: _composerInputChanged)
        ..episodes = episodes;
      final sharedSettings = _composerInitialSettings(composer);
      for (final item in group.items) {
        for (final entry
            in composer.settings[item.draftId]?.platformCaptions.entries ??
                <MapEntry<SocialPlatform, String>>[]) {
          final shared = sharedSettings.platformCaptions[entry.key];
          // A part's text that is the channel's caption under its EP and
          // opening line, exactly as the app writes it, is not the seller's
          // own (uploader_clip_part_numbers.dart).
          if ((shared != entry.value &&
                  (shared == null ||
                      composer.partText(item, entry.key, shared) !=
                          entry.value)) ||
              composer.custom.contains(item.draftId)) {
            composer.platformOverrides.add((item.draftId, entry.key));
          }
        }
      }
      composer.reviewController.addListener(_composerInputChanged);
      _updateClipGroupState(() {
        _clipCaptionComposer = composer;
        _openedSavedDraft = wasOpenedSavedDraft;
        // Before the channels below: they are the clip set's account set's.
        _adoptClipGroupAccountSet(group);
        _captionController.text = group.sharedCaption;
        _aiGuidanceController.text =
            group.captionContext?.aiGuidance ?? source.aiGuidance;
        _captionLanguage = readCaptionOutputLanguage(
            group.captionContext?.captionLanguage ?? source.captionLanguage);
        _platformSettings = sharedSettings;
        _selectedPlatforms
          ..clear()
          ..addAll(_composerSelectedPlatforms(composer));
        _clipGroupRecords = {..._clipGroupRecords, group.id: group};
        _currentStep = 1;
        _errorMessage = null;
        _successMessage = null;
        _savedFormSnapshot = _formSnapshot;
      });
      if (_formScrollController.hasClients) _formScrollController.jumpTo(0);
      // The set lands on the caption step without _goToStep, so the AI
      // caption's local preparation starts here, as it does there.
      if (!composer.sharedLocked) _requestCaptionPreparation();
    } catch (error) {
      if (mounted && session.isCurrent) {
        _updateClipGroupState(() {
          _errorMessage = clipGroupErrorText(context, error);
        });
      }
    } finally {
      if (generation == _clipGroupRouteGeneration) _isOpeningClipGroup = false;
    }
  }

  Future<bool> _validateComposerCaptionContext(
      bool Function() stillCurrent) async {
    final c = _clipCaptionComposer;
    if (c == null) return true;
    try {
      _guardClipGroup(c.session, c.group.ownerUserId);
      if (!stillCurrent() || c.sharedLocked) return false;
      final group = await c.groupStore.loadClipGroup(c.group.id);
      final source = await c.store.loadDraft(c.source.id);
      _guardClipGroup(c.session, c.group.ownerUserId);
      if (!identical(c, _clipCaptionComposer) ||
          !stillCurrent() ||
          group == null ||
          group.revision != c.group.revision ||
          source == null ||
          source.uploadedMedia != null ||
          source.videoPath != c.source.videoPath ||
          source.mediaContentFingerprint != c.source.mediaContentFingerprint ||
          source.submissionRequestId != c.source.submissionRequestId ||
          _activeDraftId != c.source.id ||
          _localFilePathController.text != c.source.videoPath ||
          !File(c.source.videoPath).existsSync()) {
        return false;
      }
      for (final item in group.items) {
        final draft = await c.store.loadDraft(item.draftId);
        _guardClipGroup(c.session, c.group.ownerUserId);
        if (item.isAccepted ||
            draft == null ||
            draft.uploadedMedia != null ||
            draft.clipGroupId != group.id ||
            draft.isClipGroupSource) {
          return false;
        }
      }
      return identical(c, _clipCaptionComposer) && stillCurrent();
    } catch (_) {
      return false;
    }
  }

  /// [quiet]: the background save (uploader_autosave.dart), which changes
  /// nothing the seller sees: no message, and the drafts list is read again
  /// without starting another draft-list generation. It never runs on the
  /// review step, whose own state was saved on the way there.
  Future<PublishDraft?> _persistCaptionComposer(
      {required bool showSavedMessage, bool quiet = false}) async {
    final c = _clipCaptionComposer;
    if (c == null || _isSavingDraft || _isGeneratingCaption || _isSubmitting) {
      return null;
    }
    if (quiet && _currentStep == UploaderStep.review) return null;
    if (_currentStep == 3 && !c.savingReview) {
      if (!await c.reviewController.save() || !mounted || !c.owned) return null;
      _updateClipGroupState(() {
        _savedFormSnapshot = _formSnapshot;
        _successMessage = showSavedMessage
            ? 'บันทึกร่างในเครื่องแล้ว ยังไม่โพสต์และไม่ใช้เครดิตโพสต์'
            : null;
      });
      return c.source;
    }
    _updateClipGroupState(() {
      _isSavingDraft = true;
      if (!quiet) _errorMessage = null;
    });
    try {
      _guardClipGroup(c.session, c.group.ownerUserId);
      if (!c.sharedLocked) {
        if (!c.legacyCaptions) c.custom.clear();
        for (final item in c.group.items.where(c.editable)) {
          c.settings[item.draftId] = c.settings[item.draftId]!.copyWith(
              usePlatformCaptions: _platformSettings.usePlatformCaptions,
              platformCaptions: _composerPlatformValues(c, item),
              aiCaptionPlatforms: Set.of(_platformSettings.aiCaptionPlatforms),
              youtubeAiTitle: _composerYoutubeAiTitle(c, item),
              // One first comment and note for the whole set: each part's
              // reminder post carries them (reminder channels, 2026-12-17),
              // and an automatic Instagram or Facebook post the comment
              // when its connection takes it (round 2).
              firstComment: _platformSettings.firstComment,
              reminderNote: _platformSettings.reminderNote);
        }
      }
      final proposed = c.group.copyWith(
          // Once a part may have been sent, the rest follow its set.
          accountSet: c.sharedLocked ? c.group.accountSet : _accountSetForDraft,
          // This build adds no numbers (clip_group_part_numbers.dart); a set
          // a part may have been sent from keeps what that send used.
          numberPartsInCaptions:
              c.sharedLocked && c.group.numberPartsInCaptions,
          partOpenings:
              c.sharedLocked ? c.group.partOpenings : _composerPartOpenings(c),
          sharedCaption:
              c.sharedLocked ? c.group.sharedCaption : _captionController.text,
          captionContext: c.sharedLocked
              ? c.group.captionContext
              : ClipGroupCaptionContext(
                  aiGuidance: _aiGuidanceController.text,
                  captionLanguage: _captionLanguage),
          items: [
            for (final item in c.group.items)
              c.editable(item)
                  ? item.copyWith(
                      usesSharedCaption: !c.custom.contains(item.draftId))
                  : item
          ]);
      c.group = await _persistClipGroupEdits(
          c.store, c.groupStore, proposed, c.session);
      for (final item in c.group.items.where(c.editable)) {
        final draft = await c.store.loadDraft(item.draftId);
        _guardClipGroup(c.session, c.group.ownerUserId);
        if (draft == null || draft.uploadedMedia != null) {
          throw const ClipGroupDraftException(
              'คลิปนี้เคยเริ่มส่งแล้ว ดูผลในรายการโพสต์ก่อนแก้ไข');
        }
        final caption = c.caption(item.draftId, c.group.sharedCaption);
        final settings = c.settings[item.draftId] ?? draft.platformSettings;
        if (caption == draft.caption &&
            jsonEncode(settings.toDraftJson()) ==
                jsonEncode(draft.platformSettings.toDraftJson())) {
          c.drafts[item.draftId] = draft;
          continue;
        }
        c.drafts[item.draftId] = await c.store.saveDraft(
            clipGroupMemberSaveRequest(draft,
                caption: caption,
                platformSettings: settings,
                now: widget.now()));
        _guardClipGroup(c.session, c.group.ownerUserId);
      }
      if (!mounted || !identical(c, _clipCaptionComposer)) return null;
      _updateClipGroupState(() {
        _clipGroupRecords = {..._clipGroupRecords, c.group.id: c.group};
        _savedFormSnapshot = _formSnapshot;
        if (!quiet) {
          _successMessage = showSavedMessage
              ? 'บันทึกร่างในเครื่องแล้ว ยังไม่โพสต์และไม่ใช้เครดิตโพสต์'
              : null;
        }
      });
      if (quiet) {
        final drafts = await c.store.listDrafts();
        _guardClipGroup(c.session, c.group.ownerUserId);
        _updateClipGroupState(() => _drafts =
            projectClipGroupDrafts(drafts, _clipGroupRecords.values));
      } else {
        await _loadDrafts();
      }
      if (!mounted || !c.owned || !identical(c, _clipCaptionComposer)) {
        return null;
      }
      return c.source;
    } catch (error) {
      if (mounted && c.owned && identical(c, _clipCaptionComposer)) {
        final saved = await c.groupStore.loadClipGroup(c.group.id);
        final drafts = await c.store.listDrafts();
        if (saved != null && c.owned && identical(c, _clipCaptionComposer)) {
          c.group = saved;
          c.drafts
            ..clear()
            ..addEntries(drafts
                .where((d) => d.ownerUserId == c.group.ownerUserId)
                .map((d) => MapEntry(d.id, d)));
        }
        if (mounted && !quiet) {
          _updateClipGroupState(
              () => _errorMessage = clipGroupErrorText(context, error));
          _revealFormError();
        }
      }
      return null;
    } finally {
      if (mounted) {
        _updateClipGroupState(() => _isSavingDraft = false);
      }
    }
  }

  /// From the caption step the next step is review, whose checks
  /// [_composerGoToStep] runs (the caption, then the set's channels).
  Future<void> _composerNext() async {
    final next = UploaderStepOrder.next(_currentStep);
    if (next == null) {
      await _clipCaptionComposer?.reviewController.submit();
      return;
    }
    await _composerGoToStep(next);
  }

  bool get _composerReviewBusy =>
      _clipCaptionComposer?.reviewController.busy == true ||
      _clipCaptionComposer?.submittingReview == true;

  bool get _composerHasCaption {
    final c = _clipCaptionComposer;
    if (c == null) return false;
    return c.group.items.any((item) => c.targets(item.draftId).any((platform) {
          final caption = _platformSettings.usePlatformCaptions
              ? _composerPlatformText(c, item, platform)
              : c.caption(item.draftId, _captionController.text);
          return caption.trim().isNotEmpty ||
              (platform == SocialPlatform.youtubeShorts &&
                  c.settings[item.draftId]?.youtubeTitle.trim().isNotEmpty ==
                      true);
        }));
  }

  /// The channels step's check mark: the set's channels pass the check
  /// that leaving that step runs ([_composerChannelsRefused]). Each part's
  /// channel settings and length are checked on review, as for a single
  /// post, so a fresh set does not show its chosen channels as unfinished.
  bool get _composerDestinationsReady {
    final c = _clipCaptionComposer;
    if (c == null ||
        !c.owned ||
        _isLoadingConnections ||
        _connectionsErrorMessage != null ||
        _selectedReadinessIssue != null ||
        _selectedPlatformWithoutIdentity != null) {
      return false;
    }
    final selected = _composerSelectedPlatforms(c);
    return selected.isNotEmpty &&
        selected.difference(_connectedPlatforms).isEmpty;
  }

  /// The set's channels problems, which the channels step owns: true when
  /// one was found, and then the seller is on the channels step, where the
  /// unconnected channels' own notice turns into the error and the rest
  /// use the top box.
  Future<bool> _composerChannelsRefused(_ClipCaptionComposer c) async {
    final selected = _composerSelectedPlatforms(c);
    final unavailable = selected.difference(_connectedPlatforms);
    if (selected.isNotEmpty &&
        unavailable.isEmpty &&
        _selectedPlatformWithoutIdentity == null &&
        _selectedReadinessIssue == null) {
      return false;
    }
    // The composer keeps unconnected channels in _selectedPlatforms, so
    // name them before their readiness issue would.
    final draftUnavailable = unavailable.isNotEmpty &&
        !_isLoadingConnections &&
        _connectionsErrorMessage == null;
    final message = draftUnavailable
        ? null
        : _selectedReadinessIssue ?? 'เชื่อมและเลือกอย่างน้อย 1 ช่องทางก่อน';
    if (_currentStep != UploaderStep.channels &&
        !await _composerMoveTo(c, UploaderStep.channels)) {
      return true;
    }
    _updateClipGroupState(() {
      _errorMessage = message;
      _draftUnavailableBlockedPlatforms = draftUnavailable ? unavailable : null;
    });
    if (draftUnavailable) _revealDraftUnavailableNotice();
    return true;
  }

  Future<void> _composerGoToStep(int step) async {
    final c = _clipCaptionComposer;
    if (c == null || _formBusy || _isGeneratingCaption) return;
    step = step.clamp(0, 3);
    // The channels cannot be skipped (owner decision 2026-12-10): leaving
    // them for any later step needs the set's channels to be ready.
    if (UploaderStepOrder.channelsCannotBeSkipped &&
        _currentStep == UploaderStep.channels &&
        UploaderStepOrder.isAfter(step, UploaderStep.channels) &&
        !c.sharedLocked &&
        await _composerChannelsRefused(c)) {
      return;
    }
    // Only a step after the caption needs a caption; earlier ones stay free.
    final pastCaption = UploaderStepOrder.isAfter(step, UploaderStep.caption);
    if (pastCaption &&
        c.legacyCaptions &&
        !c.sharedLocked &&
        !_platformSettings.usePlatformCaptions) {
      _updateClipGroupState(() => _errorMessage = uploaderText(
          context,
          'ตรวจข้อความเดิมและเลือกใช้แคปชั่นเดียวกันทุกตอนก่อนไปต่อ',
          'Review the original captions and choose to use one caption for every part before continuing.'));
      _revealFormError();
      return;
    }
    if (pastCaption && !c.sharedLocked && !_composerHasCaption) {
      _updateClipGroupState(() => _errorMessage = 'เพิ่มแคปชั่นก่อนโพสต์');
      _revealFormError();
      return;
    }
    if (step == 3 && !c.sharedLocked) {
      if (await _composerChannelsRefused(c)) return;
      final textIssue = _platformSettings.usePlatformCaptions
          ? _composerPlatformTextError(c) ?? _firstCommentTooLongError
          : _postTextValidationError();
      if (textIssue != null) {
        // Next runs from the caption step, where the seller may be scrolled
        // down to a part's fields; bring the top error box into view.
        _updateClipGroupState(() => _errorMessage = textIssue);
        _revealFormError();
        return;
      }
    }
    await _composerMoveTo(c, step);
  }

  /// Saves the set and shows [step]; false when the save failed or the set
  /// was replaced meanwhile, and the seller stays where they are.
  Future<bool> _composerMoveTo(_ClipCaptionComposer c, int step) async {
    if (await _persistCaptionComposer(showSavedMessage: false) == null ||
        !mounted ||
        !c.owned ||
        !identical(c, _clipCaptionComposer)) {
      return false;
    }
    _updateClipGroupState(() {
      _currentStep = step;
      _errorMessage = null;
      _draftUnavailableBlockedPlatforms = null;
    });
    FocusManager.instance.primaryFocus?.unfocus();
    _rememberCaptionOnReview(step);
    _rememberClipPartEpisodes(c, step);
    if (_formScrollController.hasClients) _formScrollController.jumpTo(0);
    return true;
  }

  PlatformPublishSettings _composerInitialSettings(_ClipCaptionComposer c) {
    var settings = c.source.platformSettings;
    final values = <SocialPlatform, String>{};
    for (final platform in c.targets()) {
      final members = c.group.items
          .where((item) => item.platformApiValues.contains(platform.apiValue))
          .toList();
      final savedValues = <String?>{};
      for (final item in members) {
        final draft = c.drafts[item.draftId];
        if (draft == null) continue;
        // A part's separate caption may start with its opening line.
        final saved = draft.platformSettings.platformCaptions[platform];
        savedValues.add(saved == null
            ? null
            : ClipPartNumbering.forItem(c.group, item, enabled: true)
                .withoutOpening(platform, saved));
      }
      if (savedValues.length == 1 && savedValues.single != null) {
        values[platform] = savedValues.single!;
      }
      final first = members
          .map((item) => c.drafts[item.draftId])
          .whereType<PublishDraft>()
          .firstOrNull;
      if (first != null) {
        final prefix = switch (platform) {
          SocialPlatform.tiktok => 'tiktok',
          SocialPlatform.youtubeShorts => 'youtube',
          SocialPlatform.instagramReels => 'instagram',
          SocialPlatform.facebookReels => 'facebook',
          SocialPlatform.threads => 'threads',
          _ => '',
        };
        final merged = settings.toDraftJson();
        for (final entry in first.platformSettings.toDraftJson().entries) {
          if (prefix.isNotEmpty && entry.key.startsWith(prefix)) {
            merged[entry.key] = entry.value;
          }
        }
        settings = PlatformPublishSettings.fromDraftJson(merged);
      }
    }
    // The AI YouTube title is saved on the parts that use the shared caption;
    // the source clip's copy may be older than the last AI caption.
    final aiTitleHolder = c.group.items
        .where((item) =>
            !c.custom.contains(item.draftId) &&
            item.platformApiValues.contains(SocialPlatform.youtubeShorts.apiValue))
        .map((item) => c.drafts[item.draftId])
        .whereType<PublishDraft>()
        .firstOrNull;
    if (aiTitleHolder != null) {
      settings = settings.copyWith(
          youtubeAiTitle: aiTitleHolder.platformSettings.youtubeAiTitle);
    }
    // The set's first comment and note: every part that can still change
    // was saved with the same pair, so the first of them holds it; else the
    // first part, else the source clip's draft.
    final reminderHolder = [...c.group.items.where(c.editable), ...c.group.items]
        .map((item) => c.drafts[item.draftId])
        .whereType<PublishDraft>()
        .firstOrNull;
    if (reminderHolder != null) {
      settings = settings.copyWith(
          firstComment: reminderHolder.platformSettings.firstComment,
          reminderNote: reminderHolder.platformSettings.reminderNote);
    }
    c.legacyCaptions = c.legacyCaptions ||
        c.group.items.any((item) =>
            !item.usesSharedCaption &&
            c.drafts[item.draftId]?.caption != c.group.sharedCaption);
    return settings.copyWith(
        usePlatformCaptions: c.separate,
        platformCaptions: values,
        aiCaptionPlatforms: c.settings.values
                .where((value) => value.aiCaptionPlatforms.isNotEmpty)
                .firstOrNull
                ?.aiCaptionPlatforms ??
            settings.aiCaptionPlatforms);
  }

  Widget _buildComposerCaption(BuildContext context) {
    final c = _clipCaptionComposer!;
    if (!c.owned) {
      return PostDeeNotice(
          message: uploaderText(
              context,
              'บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดชุดคลิปอีกครั้ง',
              'You switched PostDee accounts. Please reopen this set.'));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (c.sharedLocked) ...[
        _composerLockedNotice(context),
        const SizedBox(height: AppTheme.spaceMd),
      ],
      if (c.legacyCaptions && !_platformSettings.usePlatformCaptions) ...[
        PostDeeNotice(
            message: uploaderText(
                context,
                'บางตอนในร่างนี้มีแคปชั่นไม่เหมือนกัน ข้อความเดิมยังอยู่ ตรวจก่อนใช้แคปชั่นเดียวทั้งชุด',
                'Some parts of this saved set have different captions. They are kept. Check them before using one caption for the whole set.')),
        ExpansionTile(
          key: const ValueKey('clip-group-legacy-captions'),
          title: PostDeeBalancedWrap(child: Text(
              uploaderText(context, 'ดูข้อความเดิม', 'View original captions'))),
          children: [
            for (final item in c.group.items)
              ListTile(
                  title: PostDeeBalancedWrap(child: Text(clipGroupPartLabel(context, c.group, item))),
                  subtitle: PostDeeBalancedWrap(child: Text([
                    c.drafts[item.draftId]?.caption ?? '',
                    for (final entry
                        in c.settings[item.draftId]?.platformCaptions.entries ??
                            <MapEntry<SocialPlatform, String>>[])
                      '${entry.key.localizedLabel(postDeeLanguageCode(context))}: ${entry.value}',
                  ].join('\n')))),
          ],
        ),
        PostDeePressFeedback(child: OutlinedButton(
          key: const ValueKey('clip-group-unify-captions'),
          onPressed: c.sharedLocked || _formBusy
              ? null
              : () {
                  _updateClipGroupState(() {
                    c.legacyCaptions = false;
                    c.custom.clear();
                    c.platformOverrides.clear();
                    _successMessage = null;
                  });
                },
          child: PostDeeBalancedWrap(child: Text(uploaderText(context, 'ใช้แคปชั่นหน้านี้กับทุกตอน',
              'Use the captions on this page for every part'))),
        )),
        const SizedBox(height: AppTheme.spaceMd),
      ],
      AbsorbPointer(
          absorbing: c.sharedLocked, child: _buildCaptionCard(context)),
    ]);
  }

  /// [item]'s text for each channel: the seller's own, or the channel's
  /// caption, which with separate captions starts with the part's EP and
  /// opening line ([_composerPartText]).
  Map<SocialPlatform, String> _composerPlatformValues(
          _ClipCaptionComposer c, ClipGroupItem item) =>
      {
        for (final entry in _platformSettings.platformCaptions.entries)
          entry.key: _composerPartText(c, item, entry.key, entry.value),
        if (c.custom.contains(item.draftId))
          for (final platform in c.targets(item.draftId))
            platform: c.caption(item.draftId, _captionController.text),
        for (final entry
            in c.settings[item.draftId]?.platformCaptions.entries ??
                <MapEntry<SocialPlatform, String>>[])
          if (c.platformOverrides.contains((item.draftId, entry.key)))
            entry.key: entry.value,
      };

  /// The AI YouTube title belongs to the shared caption AI wrote, so only
  /// parts that use the shared caption carry it.
  String _composerYoutubeAiTitle(_ClipCaptionComposer c, ClipGroupItem item) =>
      c.custom.contains(item.draftId) ? '' : _platformSettings.youtubeAiTitle;

  Set<SocialPlatform> _composerItemPlatforms(
          _ClipCaptionComposer c, ClipGroupItem item) =>
      {
        for (final platform in SocialPlatform.values)
          if (c.group
              .effectivePlatformApiValues(item)
              .contains(platform.apiValue))
            platform,
      };

  String _composerPlatformText(_ClipCaptionComposer c, ClipGroupItem item,
          SocialPlatform platform) =>
      _composerPlatformValues(c, item)[platform] ??
      _composerPartText(
          c, item, platform, c.caption(item.draftId, _captionController.text));

  String? _composerPlatformTextError(_ClipCaptionComposer c) {
    for (final item in c.group.activeItems.where(c.editable)) {
      final platforms = _composerItemPlatforms(c, item);
      for (final platform in platforms) {
        if (_composerPlatformText(c, item, platform).trim().isEmpty &&
            !(platform == SocialPlatform.youtubeShorts &&
                c.settings[item.draftId]!.youtubeTitle.trim().isNotEmpty)) {
          return uploaderText(
              context,
              'เพิ่มแคปชั่น ${thaiChannelLabel(platform)} ก่อนโพสต์',
              'Add a ${platform.localizedLabel(postDeeLanguageCode(context))} caption before posting');
        }
      }
      final issue = validatePlatformPublishPreflight(
          selectedPlatforms: platforms,
          caption: c.caption(item.draftId, _captionController.text),
          platformCaptions: _composerPlatformValues(c, item));
      if (issue != null) return localizeCaptionMessage(context, issue.message);
    }
    return null;
  }

  /// The channel whose part boxes the separate captions show: the one
  /// picked, else the first the set posts to, or null when it posts to none.
  SocialPlatform? _composerShownCaptionPlatform(_ClipCaptionComposer c) {
    final targets = captionPlatforms.where(c.targets().contains).toList();
    if (targets.isEmpty) return null;
    return targets.contains(c.selectedPlatform)
        ? c.selectedPlatform!
        : targets.first;
  }

  /// Whether AI's answer replaces [item]'s [platform] box: AI writes that
  /// channel, the part can still change, and the seller did not write the
  /// box themself (their own text wins over AI's).
  bool _composerBoxAwaitsAi(
          _ClipCaptionComposer c, ClipGroupItem item, SocialPlatform platform) =>
      _platformSettings.aiCaptionPlatforms.contains(platform) &&
      c.editable(item) &&
      !c.platformOverrides.contains((item.draftId, platform));

  /// Whether a part box on screen shows the AI wait art now.
  bool _composerWaitArtShown(_ClipCaptionComposer c) {
    final platform = _composerShownCaptionPlatform(c);
    return platform != null &&
        c.group.items.any((item) =>
            item.platformApiValues.contains(platform.apiValue) &&
            _composerBoxAwaitsAi(c, item, platform));
  }

  Widget _buildComposerPlatformCaptions(BuildContext context) {
    final c = _clipCaptionComposer!;
    final platform = _composerShownCaptionPlatform(c);
    if (platform == null) return const SizedBox.shrink();
    final targets = captionPlatforms.where(c.targets().contains).toList();
    final members = c.group.items
        .where((item) => item.platformApiValues.contains(platform.apiValue))
        .toList();
    // The boxes AI writes start their wait art one after another.
    final waitOrder = [
      for (final item in members)
        if (_composerBoxAwaitsAi(c, item, platform)) item.draftId,
    ];
    final waitStage = _aiCaptionChannelWaitStage;
    final busy = _captionControlsBusy;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CaptionPlatformCategoryDropdown(
          fieldKey: const ValueKey('clip-group-caption-platform'),
          value: platform,
          platforms: targets,
          label: uploaderText(context, 'ช่องทาง', 'Channel'),
          onChanged: busy
              ? null
              : (value) {
                  if (value == null ||
                      !c.owned ||
                      !identical(c, _clipCaptionComposer) ||
                      _captionControlsBusy) {
                    return;
                  }
                  FocusManager.instance.primaryFocus?.unfocus();
                  _updateClipGroupState(() => c.selectedPlatform = value);
                }),
      const SizedBox(height: AppTheme.spaceMd),
      for (final item in members) ...[
        if (members.length > 1) ...[
          PostDeeBalancedWrap(child: Text(clipGroupPartLabel(context, c.group, item),
              style: Theme.of(context).textTheme.titleSmall)),
          const SizedBox(height: AppTheme.spaceSm),
        ],
        PlatformCaptionFields(
            key: ValueKey(
                'clip-group-platform-editor-${item.draftId}-${platform.apiValue}'),
            fieldKeyPrefix: members.length == 1
                ? 'uploader-caption'
                : 'clip-group-platform-caption-${item.draftId}',
            visiblePlatforms: [platform],
            captions: {platform: _composerPlatformText(c, item, platform)},
            // Typing while AI writes would throw its result away.
            readOnly: _formBusy ||
                _isGeneratingCaption ||
                c.sharedLocked ||
                !c.editable(item),
            aiWaitStage: waitOrder.contains(item.draftId) ? waitStage : null,
            aiWaitPlatforms: {platform},
            aiWaitDelay: waitOrder.contains(item.draftId)
                ? AiCaptionWaitArt.partStagger * waitOrder.indexOf(item.draftId)
                : Duration.zero,
            animateAiWait: _appIsResumed,
            onChanged: (target, value) {
              if (!c.owned ||
                  !identical(c, _clipCaptionComposer) ||
                  c.sharedLocked ||
                  !c.editable(item) ||
                  _formBusy) {
                return;
              }
              _updateClipGroupState(() {
                c.platformOverrides.add((item.draftId, target));
                c.settings[item.draftId] =
                    c.settings[item.draftId]!.copyWith(platformCaptions: {
                  ...c.settings[item.draftId]!.platformCaptions,
                  target: value,
                });
                _clearCaptionLearningBaseline();
                _clearCaptionValidation();
                _clearDraftSavedFeedback();
                _errorMessage = null;
              });
            },
            validationMessage: (target) => validatePlatformPublishPreflight(
                    selectedPlatforms: {target},
                    caption: _composerPlatformText(c, item, target))
                ?.message),
        if (c.platformOverrides.contains((item.draftId, platform)))
          Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                  key: ValueKey(
                      'clip-group-platform-custom-${item.draftId}-${platform.apiValue}'),
                  onPressed: busy
                      ? null
                      : () => _resetComposerPlatformCaption(c, item, platform),
                  child: PostDeeBalancedWrap(child: Text(uploaderText(
                      context, 'ใช้แคปชั่นร่วม', 'Use shared caption'))))),
      ],
    ]);
  }

  void _resetComposerPlatformCaption(
      _ClipCaptionComposer c, ClipGroupItem item, SocialPlatform platform) {
    if (!c.owned ||
        !identical(c, _clipCaptionComposer) ||
        c.sharedLocked ||
        !c.editable(item) ||
        _captionControlsBusy) {
      return;
    }
    _updateClipGroupState(() {
      c.platformOverrides.remove((item.draftId, platform));
      final values = Map<SocialPlatform, String>.of(
          c.settings[item.draftId]!.platformCaptions)
        ..remove(platform);
      c.settings[item.draftId] =
          c.settings[item.draftId]!.copyWith(platformCaptions: values);
      _clearCaptionLearningBaseline();
      _clearDraftSavedFeedback();
      _clearCaptionValidation();
    });
  }

  Future<ClipGroupDraft> _reloadComposerGroup(_ClipCaptionComposer c) async {
    _guardClipGroup(c.session, c.group.ownerUserId);
    final group = await c.groupStore.loadClipGroup(c.group.id);
    final drafts = await c.store.listDrafts();
    _guardClipGroup(c.session, c.group.ownerUserId);
    if (group == null) {
      throw const ClipGroupDraftException('เปิดชุดคลิปนี้ไม่ได้ กรุณาเปิดจากหน้าฉบับร่างอีกครั้ง');
    }
    c.group = group;
    _dropMovedComposerOpenings(c);
    c.drafts
      ..clear()
      ..addEntries(drafts
          .where((draft) => draft.ownerUserId == group.ownerUserId)
          .map((draft) => MapEntry(draft.id, draft)));
    _clipGroupRecords = {..._clipGroupRecords, group.id: group};
    return group;
  }

  Widget _buildComposerReview(BuildContext context) {
    final c = _clipCaptionComposer!;
    return ClipGroupReviewScreen(
      key: ValueKey('uploader-clip-group-review-${c.group.id}'),
      embeddedInWizard: true,
      controller: c.reviewController,
      initialGroup: c.group,
      draftsById: c.drafts,
      ownerSession: c.session,
      connectionDisplayNames: _reviewIdentities,
      tiktokDraftCaptionIncluded: _tikTokDraftCaptionIncluded,
      reminderPlatforms: _reminderChannelPlatforms,
      // Each part's own settings decide the rest (review applies them).
      automaticFirstCommentPlatforms:
          _firstCommentConnectionsOf(automaticFirstCommentBrands),
      onEditPlatforms: () => _composerGoToStep(2),
      // The set is sent on the app's send page; this review stays as it is.
      showsSendProgress: false,
      now: widget.now,
      loadSubscription: _loadSubscription,
      loadPostQuota: widget.loadPostQuota ??
          PostDeeApiClient(
                  authHeaders: PostDeeApiAuthHeaders(sessionBinding: c.session))
              .loadCurrentSubscription,
      onOpenPlans: _openPaywallForPlanLockedChannel,
      onOpenPost: _openOriginalPost,
      onReloadGroup: () => _reloadComposerGroup(c),
      onCheckPartNotSent: (item) => _checkClipGroupPartNotSent(
          store: c.store,
          groupStore: c.groupStore,
          groupId: c.group.id,
          session: c.session,
          item: item,
          verified: c.retimeVerified),
      onSaveCaption: (draft, _) async => draft,
      onEditClip: (draft, section) => _composerEditCover(c, draft, section),
      onSaveGroup: (proposed) async {
        c.savingReview = true;
        try {
          c.group = await _persistClipGroupEdits(
              c.store, c.groupStore, proposed, c.session,
              retimeVerified: c.retimeVerified);
          await _reloadComposerGroup(c);
          return c.group;
        } finally {
          c.savingReview = false;
        }
      },
      onSubmit: (confirmed, onProgress) async {
        final settings = _platformSettings;
        final context = ClipGroupCaptionContext(
            aiGuidance: _aiGuidanceController.text,
            captionLanguage: _captionLanguage);
        final bindings = {
          for (final platform in _composerSelectedPlatforms(c))
            platform: _connectionBinding(platform)
        };
        c.submittingReview = true;
        var finished = false;
        var saved = false;
        try {
          final result = await _sendClipGroupOnPublishScreen(
            group: confirmed,
            onProgress: onProgress,
            onFinished: () => finished = true,
            attempt: (group, onSetProgress,
                {onPublishProgress, onAccepted, cancellation}) async {
              var target = group;
              if (!saved) {
                target = await _persistClipGroupEdits(
                    c.store, c.groupStore, group, c.session,
                    captionsReviewed: true,
                    retimeVerified: c.retimeVerified);
                saved = true;
                c.group = target;
              }
              final result = await _submitSavedClipGroup(target, c.store,
                  c.groupStore, c.session, bindings, onSetProgress,
                  onPublishProgress: onPublishProgress,
                  onAccepted: onAccepted,
                  cancellation: cancellation);
              c.group = result.group;
              return result;
            },
          );
          if (c.owned) await _reloadComposerGroup(c);
          return result;
        } finally {
          if (mounted && c.owned && identical(c, _clipCaptionComposer)) {
            await _restoreDraft(c.source);
            if (mounted && c.owned && identical(c, _clipCaptionComposer)) {
              _updateClipGroupState(() {
                _captionController.text = c.group.sharedCaption;
                _platformSettings = settings;
                _aiGuidanceController.text = context.aiGuidance;
                _captionLanguage = context.captionLanguage;
                _selectedPlatforms
                  ..clear()
                  ..addAll(_composerSelectedPlatforms(c));
                _currentStep = 3;
                _errorMessage = null;
                _successMessage = null;
                _savedFormSnapshot = _formSnapshot;
              });
            }
          }
          c.submittingReview = false;
          if (finished) _finishAfterClipGroupSend();
        }
      },
    );
  }

  Future<PublishDraft?> _composerEditCover(_ClipCaptionComposer c,
      PublishDraft draft, ClipGroupEditSection section) async {
    _guardClipGroup(c.session, c.group.ownerUserId);
    if (section != ClipGroupEditSection.cover) return null;
    final item = c.group.activeItems
        .where((item) => item.draftId == draft.id)
        .firstOrNull;
    final latest = await c.store.loadDraft(draft.id);
    _guardClipGroup(c.session, c.group.ownerUserId);
    if (!mounted || !c.owned || !identical(c, _clipCaptionComposer)) {
      return null;
    }
    if (item == null ||
        item.isAccepted ||
        latest == null ||
        latest.uploadedMedia != null) {
      throw const ClipGroupDraftException(
          'คลิปนี้เคยเริ่มส่งแล้ว ดูผลในรายการโพสต์ก่อนแก้ไข');
    }
    final request = CoverEditorRequest(
        videoFile: File(latest.videoPath),
        videoName: latest.videoName,
        platforms: SocialPlatform.values
            .where((p) =>
                c.group.effectivePlatformApiValues(item).contains(p.apiValue))
            .toList(),
        initialResult: latest.cover?.toEditorResult());
    final result = widget.openCoverEditor != null
        ? await widget.openCoverEditor!(context, request)
        : await Navigator.of(context).push<CoverEditorResult>(MaterialPageRoute(
            builder: (_) => CoverEditorScreen(
                videoFile: request.videoFile,
                videoName: request.videoName,
                platforms: request.platforms,
                initialResult: request.initialResult,
                processCover: widget.coverImageProcessor)));
    if (result == null) return latest;
    try {
      _guardClipGroup(c.session, c.group.ownerUserId);
      if (!mounted || !identical(c, _clipCaptionComposer)) return null;
      final current = await c.store.loadDraft(draft.id);
      _guardClipGroup(c.session, c.group.ownerUserId);
      if (current == null ||
          current.submissionRequestId != latest.submissionRequestId ||
          current.updatedAt != latest.updatedAt) {
        throw const ClipGroupDraftException('รายการคลิปเปลี่ยนแล้ว กรุณาเปิดชุดคลิปอีกครั้ง');
      }
      final saved = await c.store.saveDraft(clipGroupMemberSaveRequest(current,
          now: widget.now(), coverResult: result));
      _guardClipGroup(c.session, c.group.ownerUserId);
      await _reloadComposerGroup(c);
      return saved;
    } finally {
      await result.cleanupTemporaryFiles();
    }
  }

  Set<SocialPlatform> _composerSelectedPlatforms(_ClipCaptionComposer c) => {
        for (final p in SocialPlatform.values)
          if (c.group.selectedPlatforms.contains(p.apiValue)) p,
      };

  Future<void> _composerSelectPlatform(
      SocialPlatform platform, bool selected) async {
    final c = _clipCaptionComposer;
    if (c == null ||
        c.sharedLocked ||
        _formBusy ||
        !c.targets().contains(platform)) {
      return;
    }
    _updateClipGroupState(() {
      final targets = Set<String>.of(c.group.selectedPlatforms);
      selected
          ? targets.add(platform.apiValue)
          : targets.remove(platform.apiValue);
      c.group = c.group.copyWith(selectedPlatformApiValues: targets);
      _selectedPlatforms
        ..clear()
        ..addAll(_composerSelectedPlatforms(c));
    });
  }

  // Same bookkeeping as unticking each unconnected channel in the composer.
  void _composerRemoveUnavailablePlatforms() {
    final c = _clipCaptionComposer;
    if (c == null || c.sharedLocked || _formBusy) return;
    final unavailable =
        _composerSelectedPlatforms(c).difference(_connectedPlatforms);
    if (unavailable.isEmpty) return;
    _updateClipGroupState(() {
      final targets = Set<String>.of(c.group.selectedPlatforms)
        ..removeAll(unavailable.map((platform) => platform.apiValue));
      c.group = c.group.copyWith(selectedPlatformApiValues: targets);
      _selectedPlatforms
        ..clear()
        ..addAll(_composerSelectedPlatforms(c));
      _errorMessage = null;
    });
  }

  Future<void> _composerOpenPlatformSettings(SocialPlatform platform) async {
    final c = _clipCaptionComposer;
    if (c == null || c.sharedLocked || _formBusy) return;
    final previousSettings = _platformSettings.toDraftJson();
    final saved = await _openPlatformSettings(platform);
    if (!saved || !mounted || !identical(c, _clipCaptionComposer) || !c.owned) {
      return;
    }
    final prefix = switch (platform) {
      SocialPlatform.tiktok => 'tiktok',
      SocialPlatform.youtubeShorts => 'youtube',
      SocialPlatform.instagramReels => 'instagram',
      SocialPlatform.facebookReels => 'facebook',
      SocialPlatform.threads => 'threads',
      _ => '',
    };
    if (prefix.isEmpty) return;
    final values = _platformSettings.toDraftJson();
    final changed = values.entries.where((e) => e.key.startsWith(prefix)).any(
        (entry) =>
            jsonEncode(previousSettings[entry.key]) != jsonEncode(entry.value));
    if (!changed) return;
    _updateClipGroupState(() {
      for (final item in c.group.items.where(c.editable)) {
        if (!item.platformApiValues.contains(platform.apiValue)) continue;
        final previous = c.settings[item.draftId]!.toDraftJson();
        for (final entry
            in values.entries.where((e) => e.key.startsWith(prefix))) {
          previous[entry.key] = entry.value;
        }
        c.settings[item.draftId] =
            PlatformPublishSettings.fromDraftJson(previous);
      }
    });
  }

  Widget _buildComposerChannels(BuildContext context) {
    final c = _clipCaptionComposer!;
    final allowed = c.targets();
    final unavailable =
        _composerSelectedPlatforms(c).difference(_connectedPlatforms);
    final warnings = <SocialPlatform, String>{
      for (final p in _connectedPlatforms)
        if (!allowed.contains(p))
          p: uploaderText(
              context,
              'ช่องทางนี้ยังไม่มีคลิปที่เตรียมไว้ เลือกช่องทางนี้ในขั้นแบ่งคลิป',
              'No prepared clip for this channel. Add it in the clip splitting step.'),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (c.sharedLocked) ...[
        _composerLockedNotice(context),
        const SizedBox(height: AppTheme.spaceMd),
      ],
      Opacity(
          opacity: c.sharedLocked ? 0.6 : 1,
          child: AbsorbPointer(
            absorbing: c.sharedLocked,
            child: _PlatformSelectorSection(
              selectedPlatforms: _composerSelectedPlatforms(c),
              connectedPlatforms: _connectedPlatforms,
              channelTotal: _channelStatusTotal,
              unavailableDraftPlatforms: unavailable,
              isLoadingConnections: _isLoadingConnections,
              connectionsErrorMessage: _connectionsErrorMessage,
              connectionDisplayNames: _reviewIdentities,
              accountSetSelector: _buildAccountSetSelector(context),
              accountSetHints: _accountSetUnavailableHints(context),
              // A channel that is ready says nothing; only one that needs
              // attention gets a line, as in the single-post composer
              // (owner decision 2026-12-01; launch audit C4).
              readinessLabels: {
                for (final platform in _checkedConnectedPlatforms)
                  if (_channelReadinessError != null ||
                      _channelReadiness[platform]?.state !=
                          SocialPublishingState.ready)
                    platform: _channelReadinessError ??
                        _channelReadinessLabel(_channelReadiness[platform],
                            legacy: !_channelReadinessSupported),
              },
              platformSettings: _resolvedPlatformSettings,
              blockedReasons: warnings,
              notes: _tikTokDirectPostNotes,
              animate: _uploaderMotionAllowed(context, _appIsResumed),
              onPlatformChanged: _composerSelectPlatform,
              onOpenPlatformSettings: _composerOpenPlatformSettings,
              onSelectAll: () {
                for (final platform
                    in allowed.intersection(_connectedPlatforms)) {
                  _composerSelectPlatform(platform, true);
                }
              },
              onClearAll: () {
                for (final platform in _composerSelectedPlatforms(c)) {
                  _composerSelectPlatform(platform, false);
                }
              },
              onRemoveUnavailable: _composerRemoveUnavailablePlatforms,
              planLockedPlatforms: _planLockedPlatformList,
              reconnectPlatforms: _channelsToConnectAgain,
              onOpenPlans: _formBusy ? null : _openPaywallForPlanLockedChannel,
              unavailableDraftBlocked: _draftUnavailableBlockedFor(unavailable),
              unavailableNoticeAnchor: _draftUnavailableNoticeAnchor,
              onOpenConnections: _openConnections,
              onRetryConnections: _loadConnections,
            ),
          )),
    ]);
  }

  Widget _composerLockedNotice(BuildContext context) => PostDeeNotice(
      message: uploaderText(
          context,
          'ชุดคลิปนี้เริ่มส่งแล้ว จึงแก้แคปชั่นและช่องทางไม่ได้ ไปขั้นตรวจทานเพื่อส่งส่วนที่เหลือ',
          'This set is already being sent, so captions and channels are locked. Go to Review to send the rest.'));
}
