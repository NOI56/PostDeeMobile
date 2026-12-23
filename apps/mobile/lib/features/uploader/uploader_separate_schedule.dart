part of 'uploader_screen.dart';

// A combined post and every separate per-channel post count as accepted on
// these statuses; anything else stops sending.
const _acceptedPostStatuses = {
  'QUEUED',
  'PUBLISHING',
  'PUBLISHED',
  'PARTIAL_PUBLISHED',
};

/// True when [plan] sends each channel of [selection] as its own post. Once a
/// per-channel request may have reached the server (started or accepted) the
/// draft keeps per-channel request ids, even with fewer than two channels
/// left, so a retry can never reach the server under the combined id.
bool _separatePlanSends(
        PlatformSchedulePlan? plan, Iterable<SocialPlatform> selection) =>
    plan != null &&
    (plan.submissionStarted ||
        plan.hasAccepted ||
        plan.pendingParts(selection).length >= 2);

String _separatePastTimeMessage(SocialPlatform platform) =>
    'เวลาของ ${thaiChannelLabel(platform)} ผ่านไปแล้ว เลือกเวลาใหม่หรือเลือกโพสต์เลย';

String _separatePartialPrefix(int done, int total) =>
    'PostDee รับแล้ว $done จาก $total ช่องทาง ช่องทางที่เหลือยังไม่ได้ส่ง';

/// "Schedule each channel separately" for the single-clip flow: one post per
/// channel, sharing one upload. Clip sets schedule per clip elsewhere and
/// never take this path.
extension _UploaderSeparateSchedule on _UploaderScreenState {
  bool get _separateScheduleAvailable =>
      !widget.clipGroupEditor &&
      !_isClipGroupSharedCaption &&
      _clipCaptionComposer == null &&
      !_activeIsClipGroupSource;

  Set<SocialPlatform> get _scheduleSelection =>
      {..._selectedPlatforms, ..._draftUnavailablePlatforms};

  /// Read through here only: it follows the current selection, and a newly
  /// selected channel starts at the shared time. A send split only for
  /// trimmed channels, or for reminder channels chosen with automatic ones
  /// (uploader_reminder_channels.dart), keeps every channel at the shared
  /// time.
  PlatformSchedulePlan get _effectiveSchedulePlan => _trimSplitActive
      ? _trimSplitPlan
      : _reminderSplitActive
          ? _reminderSplitPlan
          : _schedulePlan.normalizedFor(_scheduleSelection,
              fallback: _readScheduledAt());

  bool get _separateScheduleActive =>
      _separateScheduleAvailable &&
      _separateSchedule &&
      _separatePlanSends(_effectiveSchedulePlan, _scheduleSelection);

  /// The plan to send with, or null for the one combined post. Trimmed
  /// channels, and reminder channels chosen with automatic ones, also send
  /// one post per channel, at the shared time.
  PlatformSchedulePlan? get _separateSendPlan => _separateScheduleActive
      ? _effectiveSchedulePlan
      : _trimSplitActive
          ? _trimSplitPlan
          : _reminderSplitActive
              ? _reminderSplitPlan
              : null;

  bool get _separateScheduleShown =>
      _separateScheduleAvailable &&
      (_scheduleSelection.length >= 2 || _separateScheduleActive);

  /// The combined post uses the base request id and separate posts use
  /// per-channel ids; switching after a request may have been sent would let
  /// a retry create a post the server cannot match.
  bool get _separateScheduleLocked {
    final plan = _effectiveSchedulePlan;
    return plan.submissionStarted ||
        plan.hasAccepted ||
        _activeDraftUploadedMedia != null;
  }

  PlatformSchedulePlan? get _schedulePlanForDraft => _separateSchedule
      ? _effectiveSchedulePlan
      : _trimSplitActive
          ? _trimSplitPlan
          : _reminderSplitActive
              ? _reminderSplitPlan
              : null;

  /// Every selected channel's own time while separate posts are sent.
  Map<SocialPlatform, DateTime?>? get _separateScheduledAt =>
      _separateScheduleActive ? _effectiveSchedulePlan.times : null;

  bool get _separateHasChannelToSend =>
      _separateSendPlan?.pendingParts(_selectedPlatforms).isNotEmpty ?? true;

  Object? get _separateScheduleSnapshot => _schedulePlanForDraft?.toJson();

  void _resetSeparateSchedule() {
    _separateSchedule = false;
    _schedulePlan = const PlatformSchedulePlan();
  }

  void _restoreSeparateSchedule(PublishDraft draft) {
    final plan = draft.platformSchedulePlan;
    // A plan kept only for trimmed channels or reminder channels is not the
    // seller's own per-channel times, so the switch stays off.
    _separateSchedule =
        plan != null && !plan.splitForTrim && !plan.splitForReminder;
    _schedulePlan = plan ?? const PlatformSchedulePlan();
  }

  /// One channel left of separate times is one post at that channel's own
  /// time, so that becomes the post's time: the shared one behind the rows
  /// may still say "post now". Done when a step is left, not while channels
  /// are ticked, so ticking one off and on again keeps both times. A channel
  /// that may already have been sent keeps the per-channel request ids.
  void _keepLastChannelTime() {
    if (!_separateScheduleAvailable || !_separateSchedule) return;
    final plan = _effectiveSchedulePlan;
    if (plan.submissionStarted ||
        plan.hasAccepted ||
        _scheduleSelection.length != 1) {
      return;
    }
    _setSharedTime(plan.timeFor(_scheduleSelection.single));
    _resetSeparateSchedule();
  }

  void _setSharedTime(DateTime? time) {
    final local = time?.toLocal();
    _selectedScheduleDate =
        local == null ? null : DateTime(local.year, local.month, local.day);
    _selectedScheduleTime = local == null
        ? null
        : TimeOfDay(hour: local.hour, minute: local.minute);
    _syncScheduledAt();
  }

  void _updateSchedulePlan(VoidCallback update) =>
      _updateSeparateScheduleState(() {
        update();
      });

  Future<void> _setSeparateSchedule(bool value) async {
    if (!_separateScheduleAvailable ||
        _separateScheduleLocked ||
        _formBusy ||
        value == _separateSchedule) {
      return;
    }
    if (value) {
      final session = PostDeeAuthSessionStore.instance.captureSession();
      final generation = _draftLoadGeneration;
      final draftId = _activeDraftId;
      // Own times per channel are scheduling; a plan without it keeps one
      // shared time and sees the existing paid-plan message.
      if (await _loadSchedulePolicy() == null) return;
      if (!mounted ||
          !session.isCurrent ||
          generation != _draftLoadGeneration ||
          draftId != _activeDraftId ||
          _separateScheduleLocked) {
        return;
      }
    }
    _updateSchedulePlan(() {
      _separateSchedule = value;
      _schedulePlan = value
          ? const PlatformSchedulePlan()
              .normalizedFor(_scheduleSelection, fallback: _readScheduledAt())
          : const PlatformSchedulePlan();
    });
  }

  Future<void> _editPlatformSchedule(SocialPlatform platform) async {
    if (_formBusy ||
        !_separateScheduleActive ||
        _effectiveSchedulePlan.isAccepted(platform)) {
      return;
    }
    final session = PostDeeAuthSessionStore.instance.captureSession();
    final generation = _draftLoadGeneration;
    final draftId = _activeDraftId;
    bool stillCurrent() =>
        mounted &&
        session.isCurrent &&
        generation == _draftLoadGeneration &&
        draftId == _activeDraftId &&
        _separateScheduleActive &&
        !_effectiveSchedulePlan.isAccepted(platform);
    // The sheet refuses a time for a plan it does not know; post now stays
    // available either way.
    if (_scheduleSubscription == null) await _loadSchedulePolicy();
    if (!mounted || !stillCurrent()) return;
    final result = await showPlatformScheduleSheet(
      context: context,
      platform: platform,
      scheduledAt: _effectiveSchedulePlan.timeFor(platform),
      now: widget.now,
      schedulePlan: _scheduleSubscription?.plan,
      scheduleMaxAheadDays: _scheduleSubscription?.maxScheduleAheadDays,
      scheduleAvailable: _postQuota?.canSchedule,
    );
    if (result == null || !stillCurrent()) return;
    _updateSchedulePlan(() => _schedulePlan =
        _effectiveSchedulePlan.withTime(platform, result.scheduledAt));
  }

  Widget? _buildSeparateScheduleSwitch() {
    if (!_separateScheduleShown) return null;
    final locked = _separateScheduleLocked;
    return PublishSeparateScheduleSwitch(
      value: _separateSchedule,
      onChanged: locked || _formBusy
          ? null
          : (value) => unawaited(_setSeparateSchedule(value)),
      lockedHint: locked ? publishSeparateScheduleLockedMessage : null,
    );
  }

  Widget? _buildSeparateScheduleRows() {
    if (!_separateScheduleActive) return null;
    final plan = _effectiveSchedulePlan;
    // Channel order, not send order, so a row does not jump while editing.
    return PublishSeparateScheduleRows(
      rows: [
        for (final platform
            in SocialPlatform.values.where(_scheduleSelection.contains))
          PublishSeparateScheduleRow(
            platform: platform,
            scheduledAt: plan.timeFor(platform),
            accepted: plan.isAccepted(platform),
          ),
      ],
      now: widget.now,
      onEdit: _formBusy
          ? null
          : (platform) => unawaited(_editPlatformSchedule(platform)),
    );
  }

  /// Names the first channel still to be sent whose own time has passed.
  String? get _separatePastTimeError {
    final now = widget.now();
    for (final part in _effectiveSchedulePlan.pendingParts(_scheduleSelection)) {
      final at = part.scheduledAt;
      if (at != null && !at.isAfter(now)) {
        return _separatePastTimeMessage(part.platform);
      }
    }
    return null;
  }

  String? get _pastScheduleNotice {
    if (_separateScheduleActive) return _separatePastTimeError;
    final schedule = _readScheduledAt();
    return schedule != null && !schedule.isAfter(widget.now())
        ? 'เวลาเดิมผ่านไปแล้ว เลือกเวลาใหม่หรือเลือกโพสต์เลยก่อนยืนยัน'
        : null;
  }

  /// Checked before anything is saved or sent.
  String? _separateSendProblem(PlatformSchedulePlan plan) {
    final parts = plan.pendingParts(_selectedPlatforms);
    if (parts.isEmpty) return 'เลือกอย่างน้อย 1 ช่องทางก่อนเริ่มโพสต์';
    final now = widget.now();
    for (final part in parts) {
      final at = part.scheduledAt;
      if (at != null && !at.isAfter(now)) {
        return _separatePastTimeMessage(part.platform);
      }
    }
    return null;
  }

  /// The shared-time plan checks, applied to every channel still to be sent.
  String? _separatePlanProblem(
      PlatformSchedulePlan plan, SubscriptionStatusResult subscription) {
    final scheduled = plan
        .pendingParts(_selectedPlatforms)
        .where((part) => part.scheduledAt != null)
        .toList();
    if (scheduled.isEmpty) return null;
    if (!subscription.canSchedule || subscription.scheduleAheadLimit == null) {
      return schedulePaidPlanMessage;
    }
    final now = widget.now();
    for (final part in scheduled) {
      if (!part.scheduledAt!.isAfter(now)) {
        return _separatePastTimeMessage(part.platform);
      }
      if (!subscription.allowsScheduleAt(part.scheduledAt!, now: now)) {
        return '${subscription.scheduleLimitMessage()} '
            'หากเคยกดยืนยันแล้ว ให้ตรวจปฏิทินก่อนเริ่มโพสต์ใหม่';
      }
    }
    return null;
  }

  bool _separateSchedulesLater(PlatformSchedulePlan? plan) =>
      plan != null &&
      plan
          .pendingParts(_selectedPlatforms)
          .any((part) => part.scheduledAt != null);

  /// Readiness, credits and media checks cover what is about to be sent.
  Set<SocialPlatform> _platformsToSend(PlatformSchedulePlan? plan) =>
      plan == null
          ? Set<SocialPlatform>.of(_selectedPlatforms)
          : {
              for (final part in plan.pendingParts(_selectedPlatforms))
                part.platform
            };

  List<SocialPlatform> _separateFlowPlatforms(PlatformSchedulePlan plan) => [
        for (final part in plan.allParts(_selectedPlatforms)) part.platform
      ];

  Map<SocialPlatform, DateTime?> _separateFlowTimes(PlatformSchedulePlan plan) =>
      {
        for (final part in plan.allParts(_selectedPlatforms))
          part.platform: part.scheduledAt
      };

  List<QueuedPostResult> _readSeparatePosts() =>
      List.unmodifiable(_separatePostsThisFlow);

  String get _reviewConfirmLabel {
    final plan = _separateSendPlan;
    if (plan == null || plan.splitForTrim || plan.splitForReminder) {
      // Trimmed channels and reminder splits still share one time.
      final count = plan == null
          ? _selectedPlatforms.length
          : plan.pendingParts(_selectedPlatforms).length;
      return _readScheduledAt() == null
          ? 'ยืนยันส่ง $count ช่องทาง'
          : 'ยืนยันตั้งเวลา';
    }
    final parts = plan.pendingParts(_selectedPlatforms);
    return parts.any((part) => part.scheduledAt != null)
        ? 'ยืนยันตั้งเวลา'
        : 'ยืนยันส่ง ${parts.length} ช่องทาง';
  }

  String get _reviewSummaryLabel {
    final plan = _separateSendPlan;
    if (plan == null || plan.splitForTrim || plan.splitForReminder) {
      final count = plan == null
          ? _selectedPlatforms.length
          : plan.pendingParts(_selectedPlatforms).length;
      return '${_readScheduledAt() == null ? 'ส่ง' : 'ตั้งเวลา'} '
          '$count ช่องทาง';
    }
    final parts = plan.pendingParts(_selectedPlatforms);
    return '${parts.any((part) => part.scheduledAt != null) ? 'ตั้งเวลาแยก' : 'ส่ง'} '
        '${parts.length} ช่องทาง';
  }

  /// Prefixes a failure with what the server already accepted, so the seller
  /// knows which channels are done and which were not sent.
  String _withSeparatePartialPrefix(String message) {
    final counts = _separateAcceptedCounts;
    return counts == null
        ? message
        : '${_separatePartialPrefix(counts.done, counts.total)}\n$message';
  }

  /// The publishing screen's note next to Retry, which sends only the rest.
  String? _readSeparateRetryNote() {
    final counts = _separateAcceptedCounts;
    return counts == null
        ? null
        : publishSeparateRetryNote(counts.done, counts.total);
  }

  /// Null unless separate posts left accepted channels behind.
  ({int done, int total})? get _separateAcceptedCounts {
    if (!_separateScheduleActive &&
        !_trimSplitActive &&
        !_reminderSplitActive) {
      return null;
    }
    final plan = _effectiveSchedulePlan;
    final selection = _scheduleSelection;
    final done = selection.where(plan.isAccepted).length;
    return done == 0 ? null : (done: done, total: selection.length);
  }

  /// One channel's own post. Sending and recovery build it the same way, so a
  /// recovery looks up exactly the request a send makes.
  CreatePostRequest _separatePartRequest({
    required String baseRequestId,
    required PlatformSchedulePart part,
    required String caption,
    required PlatformPublishSettings settings,
    required String videoS3Key,
    required Map<String, String> platformVideoS3Keys,
    required String? mediaContentFingerprint,
    required String? coverImageS3Key,
    required int? coverFrameTimeMs,
    bool recovery = false,
  }) {
    final platforms = {part.platform};
    return CreatePostRequest(
      clientRequestId: separateScheduleRequestId(baseRequestId, part.platform),
      caption: _requestCaption(caption, settings, platforms),
      videoS3Key: videoS3Key,
      // Only this channel's own copy, if it has one.
      platformVideoS3Keys: {
        if (platformVideoS3Keys[part.platform.apiValue] case final key?)
          part.platform.apiValue: key,
      },
      mediaContentFingerprint: mediaContentFingerprint,
      platforms: [part.platform.apiValue],
      platformSettings: recovery
          ? settings.toRecoveryApiJson(
              selectedPlatforms: platforms, caption: caption)
          : settings.toApiJson(selectedPlatforms: platforms),
      scheduledAt: part.scheduledAt,
      coverImageS3Key: coverImageS3Key,
      coverFrameTimeMs: coverFrameTimeMs,
      accountSet: _accountSetForRequest,
      sendGroupId: separateSendGroupId(baseRequestId),
    );
  }

  /// Shared by the combined post and every separate part. False when [post]
  /// was not accepted: the seller's message is set, and the caller returns
  /// [post] for a FAILED replay or null for an unconfirmed status.
  bool _acceptPublishedPost(
    QueuedPostResult post, {
    required String draftId,
    required AuthSessionBinding session,
  }) {
    final postStatus = post.status.toUpperCase();
    if (postStatus == 'FAILED') {
      // A replay can resolve to an existing failed post. Keep its original
      // draft/receipt and require an explicit new intent before sending again.
      _updateSeparateScheduleState(() {
        _blockedSubmissionDraftIds.add(draftId);
        _recoveredPost = (postId: post.id, draftId: draftId, session: session);
        _successMessage = null;
        _errorMessage = _withSeparatePartialPrefix('โพสต์ที่เคยส่งไม่สำเร็จ '
            'เปิดรายละเอียดเพื่อดูสิ่งที่ต้องแก้ ร่างและข้อมูลอัปโหลดยังอยู่');
      });
      return false;
    }
    if (!_acceptedPostStatuses.contains(postStatus)) {
      _setUploadStatus(
        'ยังไม่แน่ใจว่าโพสต์นี้ส่งไปแล้วหรือยัง ดูรายการโพสต์ก่อนลองใหม่ จะได้ไม่โพสต์ซ้ำ',
      );
      return false;
    }
    return true;
  }

  /// Saves [_schedulePlan] for [draft]. A store that can write only the plan
  /// does so, so a checkpoint between two posts never copies or re-hashes the
  /// video; otherwise, or when it cannot update in place, a full save.
  Future<PublishDraft?> _checkpointSchedulePlan({
    required PublishDraftStore store,
    required PublishDraft draft,
    required void Function() ensureOwned,
  }) async {
    if (store is PublishDraftSchedulePlanStore) {
      final now = widget.now().toUtc();
      ensureOwned();
      final updated =
          await (store as PublishDraftSchedulePlanStore).updatePlatformSchedulePlan(
        draft.id,
        plan: _effectiveSchedulePlan,
        updatedAt: now.isBefore(draft.createdAt) ? draft.createdAt : now,
      );
      ensureOwned();
      if (updated != null) {
        // What a full save would refresh here: the draft the drafts sheet
        // reopens, and the saved-form baseline. Media and settings are as
        // they were.
        _updateSeparateScheduleState(() {
          _drafts = projectClipGroupDrafts(
              [for (final item in _drafts) item.id == updated.id ? updated : item],
              _clipGroupRecords.values);
          _savedFormSnapshot = _formSnapshot;
        });
        return updated;
      }
    }
    ensureOwned();
    final saved =
        await _persistCurrentDraftWhileLocked(showSavedMessage: false);
    ensureOwned();
    return saved;
  }

  /// Sends every channel not accepted yet as its own post, in plan order.
  /// Exceptions propagate to the caller's handling of the combined post.
  Future<({QueuedPostResult? post, bool accepted})> _sendSeparateParts({
    required PlatformSchedulePlan plan,
    required PublishDraft draft,
    required PublishDraftStore store,
    required PlatformPublishSettings settings,
    required _PostMedia Function(SocialPlatform platform) mediaFor,
    required String? coverImageS3Key,
    required bool tikTokDirect,
    required UploaderPostCreator createPost,
    required AuthSessionBinding viewSession,
    required void Function() ensureOwned,
  }) async {
    var current = plan;
    final parts = current.pendingParts(_selectedPlatforms);
    if (parts.isEmpty) return (post: null, accepted: false);
    if (!current.submissionStarted) {
      // From the first request on, this draft must keep per-channel request
      // ids. Without a durable record of that, nothing is sent.
      ensureOwned();
      final started = current.markStarted();
      _updateSeparateScheduleState(() => _schedulePlan = current = started);
      final saved = await _checkpointSchedulePlan(
          store: store, draft: draft, ensureOwned: ensureOwned);
      if (saved?.platformSchedulePlan?.submissionStarted != true) {
        throw const PublishDraftValidationException(
            'บันทึกร่างไม่สำเร็จ กรุณาลองใหม่');
      }
    }
    QueuedPostResult? last;
    for (var index = 0; index < parts.length; index++) {
      final part = parts[index];
      if (tikTokDirect && part.platform == SocialPlatform.tiktok) {
        ensureOwned();
        await _revalidateTikTokDirect(settings, validateDuration: true);
        ensureOwned();
      }
      ensureOwned();
      // A trimmed channel's part carries its own file and fingerprint; every
      // channel carries its own copy of that file, if it has one.
      final media = mediaFor(part.platform);
      final post = await createPost(_separatePartRequest(
        baseRequestId: draft.submissionRequestId,
        part: part,
        caption: draft.caption,
        settings: settings,
        videoS3Key: media.videoS3Key,
        platformVideoS3Keys: media.platformVideoS3Keys,
        mediaContentFingerprint: media.mediaContentFingerprint,
        coverImageS3Key: coverImageS3Key,
        coverFrameTimeMs: media.coverFrameTimeMs,
      ));
      ensureOwned();
      if (!_acceptPublishedPost(post,
          draftId: draft.id, session: viewSession)) {
        return (
          post: post.status.toUpperCase() == 'FAILED' ? post : null,
          accepted: false
        );
      }
      widget.onPostAccepted?.call(post);
      if (part.scheduledAt != null && post.status.toUpperCase() == 'QUEUED') {
        widget.onScheduledPostCreated?.call(post);
      }
      _separatePostsThisFlow.add(post);
      last = post;
      // The last part is followed by deleting the draft; a lost delete is
      // answered by the server's replay of the same request id.
      if (index == parts.length - 1) break;
      // Recorded in memory first, so a retry in this session skips the part
      // even when the save below fails. Nothing more is sent until the save
      // succeeds; after a restart the server's replay is the backstop.
      final accepted = current.withAccepted(part.platform, post.id);
      _updateSeparateScheduleState(() => _schedulePlan = current = accepted);
      final saved = await _checkpointSchedulePlan(
          store: store, draft: draft, ensureOwned: ensureOwned);
      if (saved?.platformSchedulePlan?.isAccepted(part.platform) != true) {
        throw const PublishDraftValidationException(
            'บันทึกร่างไม่สำเร็จ กรุณาลองใหม่');
      }
    }
    return (post: last, accepted: true);
  }

  /// Looks up each pending channel's own request. Never creates, uploads or
  /// sends anything.
  Future<void> _recoverSeparateParts({
    required PublishDraft draft,
    required PublishDraftUploadedMedia receipt,
    required PlatformPublishSettings settings,
    required Set<SocialPlatform> platforms,
    required UploaderPostRecovery recover,
    required bool Function() isCurrent,
    required AuthSessionBinding session,
    _PostMedia? Function(SocialPlatform platform)? mediaFor,
  }) async {
    final parts = draft.platformSchedulePlan!.pendingParts(platforms);
    final accepted = <SocialPlatform, String>{};
    QueuedPostResult? lastFound;
    var found = 0;
    var unaccepted = false;
    for (final part in parts) {
      // Trimmed drafts look each channel up with its own file; a channel
      // without an uploaded file was never sent.
      final media = mediaFor == null
          ? (
              videoS3Key: receipt.videoS3Key,
              mediaContentFingerprint: receipt.mediaContentFingerprint,
              coverFrameTimeMs: draft.cover?.design.coverFrameTimeMs,
              platformVideoS3Keys: receipt.platformVideoS3Keys,
            )
          : mediaFor(part.platform);
      if (media == null) continue;
      final post = await recover(_separatePartRequest(
        baseRequestId: draft.submissionRequestId,
        part: part,
        caption: draft.caption,
        settings: settings,
        videoS3Key: media.videoS3Key,
        platformVideoS3Keys: media.platformVideoS3Keys,
        mediaContentFingerprint: media.mediaContentFingerprint,
        coverImageS3Key: receipt.coverImageS3Key,
        coverFrameTimeMs: media.coverFrameTimeMs,
        recovery: true,
      ));
      if (!isCurrent()) return;
      if (post == null) continue;
      found++;
      lastFound = post;
      if (_acceptedPostStatuses.contains(post.status.toUpperCase())) {
        accepted[part.platform] = post.id;
      } else {
        unaccepted = true;
      }
    }
    if (lastFound == null) {
      _updateSeparateScheduleState(
          () => _errorMessage = earlierSendNotFoundMessage);
      return;
    }
    if (accepted.isNotEmpty) {
      _updateSeparateScheduleState(() {
        // A split kept for trimmed channels or reminder channels stays one:
        // the switch stays off.
        final trimSplit = draft.platformSchedulePlan!.splitForTrim ||
            draft.platformSchedulePlan!.splitForReminder;
        var next = trimSplit
            ? draft.platformSchedulePlan!.normalizedFor(_scheduleSelection,
                fallback: _readScheduledAt())
            : _effectiveSchedulePlan;
        for (final entry in accepted.entries) {
          next = next.withAccepted(entry.key, entry.value);
        }
        _separateSchedule = !trimSplit;
        _schedulePlan = next;
      });
      await _persistCurrentDraft(showSavedMessage: false);
      if (!isCurrent()) return;
    }
    final recovered = lastFound;
    _updateSeparateScheduleState(() {
      // A failed or unconfirmed part needs an explicit new attempt, as a
      // recovered combined post does. Accepted parts are never sent again.
      if (unaccepted) _blockedSubmissionDraftIds.add(draft.id);
      _recoveredPost =
          (postId: recovered.id, draftId: draft.id, session: session);
      _successMessage = 'ส่งไปก่อนแล้ว $found จาก ${parts.length} ช่องทาง '
          'จึงไม่ส่งซ้ำ ร่างยังอยู่ในเครื่อง';
    });
  }

  /// "Start a new post request" keeps only channels the server has not
  /// accepted, so an accepted channel is never sent again under a new id.
  /// Returns what restores the previous state if the new draft is not saved.
  VoidCallback _beginSeparateNewAttempt() {
    final separate = _separateSchedule;
    final plan = _schedulePlan;
    final selected = Set<SocialPlatform>.of(_selectedPlatforms);
    final unavailable = Set<SocialPlatform>.of(_draftUnavailablePlatforms);
    final date = _selectedScheduleDate;
    final time = _selectedScheduleTime;
    final scheduledText = _scheduledAtController.text;
    void restore() {
      _separateSchedule = separate;
      _schedulePlan = plan;
      _selectedPlatforms
        ..clear()
        ..addAll(selected);
      _draftUnavailablePlatforms
        ..clear()
        ..addAll(unavailable);
      _selectedScheduleDate = date;
      _selectedScheduleTime = time;
      _scheduledAtController.text = scheduledText;
    }

    // A send split for trimmed channels or reminder channels also has
    // accepted channels to drop.
    final trimSplit =
        !_separateSchedule && (_trimSplitActive || _reminderSplitActive);
    if (!_separateSchedule && !trimSplit) return restore;
    final effective = _effectiveSchedulePlan;
    _selectedPlatforms.removeWhere(effective.isAccepted);
    _draftUnavailablePlatforms.removeWhere(effective.isAccepted);
    final remaining = _scheduleSelection;
    final next = effective.forNewAttempt(remaining);
    if (trimSplit) {
      // Every channel kept the shared time; the next attempt decides afresh.
      _resetSeparateSchedule();
    } else if (remaining.length >= 2) {
      _schedulePlan = next;
    } else {
      // One channel left is one post at that channel's own time.
      if (remaining.length == 1) _setSharedTime(next.timeFor(remaining.single));
      _resetSeparateSchedule();
    }
    return restore;
  }
}
