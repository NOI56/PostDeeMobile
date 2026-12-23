part of 'uploader_screen.dart';

class _ClipGroupRuntimeReview {
  _ClipGroupRuntimeReview({
    required this.form,
    required this.settings,
    required this.bindings,
    required this.tikTokBinding,
    required this.tikTokIntent,
    required this.tikTokOptions,
  });
  final String form;
  final PlatformPublishSettings settings;
  final Map<SocialPlatform, String> bindings;
  final String tikTokBinding;
  final String? tikTokIntent;
  final TikTokPublishingOptionsResult? tikTokOptions;
}

extension _UploaderClipGroups on _UploaderScreenState {
  String? _groupIdForDraft(PublishDraft draft) {
    for (final group in _clipGroupRecords.values) {
      if (group.ownerUserId == draft.ownerUserId &&
          (group.sourceDraftId == draft.id ||
              group.items.any((item) => item.draftId == draft.id))) {
        return group.id;
      }
    }
    return null;
  }

  void _guardClipGroup(AuthSessionBinding session, String owner) {
    if (!mounted ||
        !session.isCurrent ||
        session.userId != owner ||
        PostDeeAuthSessionStore.instance.session.stableUserId != owner ||
        !PostDeeAuthSessionStore.instance.session.isSignedIn) {
      throw const ClipGroupDraftException(
          'บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดชุดคลิปอีกครั้ง');
    }
  }

  Future<void> _openSavedClipGroup(String groupId, {bool reviewOnly=false}) async {
    if (!reviewOnly) {
      await _adoptClipGroupComposer(groupId, openedSavedDraft: true);
      return;
    }
    if (_isOpeningClipGroup || widget.clipGroupEditor) return;
    final session = PostDeeAuthSessionStore.instance.captureSession();
    final owner = session.userId;
    if (owner == null) return;
    final navigator = Navigator.of(context);
    final openingGeneration = ++_clipGroupRouteGeneration;
    _isOpeningClipGroup = true;
    try {
      final resolved = await _resolveDraftStore();
      _guardClipGroup(session, owner);
      if (resolved == null || resolved is! ClipGroupDraftStore) {
        throw const ClipGroupDraftException('เปิดพื้นที่เก็บชุดคลิปไม่ได้ กรุณาลองใหม่');
      }
      final PublishDraftStore store = resolved;
      final groupStore = resolved as ClipGroupDraftStore;
      var working = await groupStore.loadClipGroup(groupId);
      _guardClipGroup(session, owner);
      if (working == null || working.ownerUserId != owner) {
        throw const ClipGroupDraftException(
            'ไม่พบข้อมูลชุดคลิป กรุณาตรวจรายการฉบับร่าง');
      }
      final drafts = <String, PublishDraft>{};
      Future<ClipGroupDraft> reload() async {
        _guardClipGroup(session, owner);
        final current = await groupStore.loadClipGroup(groupId);
        _guardClipGroup(session, owner);
        if (current == null || current.ownerUserId != owner) {
          throw const ClipGroupDraftException('เปิดชุดคลิปนี้ไม่ได้ กรุณาเปิดจากหน้าฉบับร่างอีกครั้ง');
        }
        final saved = await store.listDrafts();
        _guardClipGroup(session, owner);
        drafts
          ..clear()
          ..addEntries(saved
              .where((d) => d.ownerUserId == owner)
              .map((d) => MapEntry(d.id, d)));
        working = current;
        _clipGroupRecords = {..._clipGroupRecords, current.id: current};
        return current;
      }

      await reload();
      final source = drafts[working!.sourceDraftId];
      var sharedCaptionContext = working!.captionContext ??
          (source == null
              ? null
              : ClipGroupCaptionContext(
                  aiGuidance: source.aiGuidance,
                  captionLanguage: source.captionLanguage));
      var sharedCaptionEditorUsed = false;
      bool hasUnresolvedCaptionIntent(ClipGroupDraft current) =>
          current.items.any((item) =>
              !item.isAccepted && drafts[item.draftId]?.uploadedMedia != null);
      Future<bool> validateSharedCaptionContext() async {
        try {
          _guardClipGroup(session, owner);
          final current = await groupStore.loadClipGroup(groupId);
          _guardClipGroup(session, owner);
          if (source == null ||
              current == null ||
              current.isComplete ||
              current.ownerUserId != owner ||
              current.revision != working!.revision ||
              current.sourceDraftId != source.id) {
            return false;
          }
          final original = await store.loadDraft(source.id);
          _guardClipGroup(session, owner);
          if (original == null ||
              original.ownerUserId != owner ||
              (original.clipGroupId != null &&
                  original.clipGroupId != groupId) ||
              original.uploadedMedia != null ||
              original.videoPath != source.videoPath ||
              original.videoSizeBytes != source.videoSizeBytes ||
              original.mediaContentFingerprint !=
                  source.mediaContentFingerprint ||
              original.submissionRequestId != source.submissionRequestId) {
            return false;
          }
          for (final item in current.items.where((item) => !item.isAccepted)) {
            final member = await store.loadDraft(item.draftId);
            _guardClipGroup(session, owner);
            if (member == null ||
                member.ownerUserId != owner ||
                member.clipGroupId != groupId ||
                member.isClipGroupSource ||
                member.uploadedMedia != null) {
              return false;
            }
          }
          return true;
        } catch (_) {
          return false;
        }
      }

      await _loadConnections();
      _guardClipGroup(session, owner);
      final reviewBindings = {
        for (final p in working!.items
            .expand((item) => item.platformApiValues)
            .map(_platformFromApiValue)
            .whereType<SocialPlatform>())
          p: _connectionBinding(p),
      };
      // Parts PostDee said it never posted; this route's session only.
      final retimeVerified = <String>{};
      Future<ClipGroupDraft> saveGroup(ClipGroupDraft proposed) async {
        try {
          final saved = await _persistClipGroupEdits(
              store,
              groupStore,
              sharedCaptionEditorUsed &&
                      !working!.isComplete &&
                      !hasUnresolvedCaptionIntent(working!)
                  ? proposed.copyWith(captionContext: sharedCaptionContext)
                  : proposed,
              session,
              retimeVerified: retimeVerified);
          working = saved;
          await reload();
          return working!;
        } catch (_) {
          if (session.isCurrent) await reload();
          rethrow;
        }
      }

      Future<PublishDraft> saveCaption(
          PublishDraft draft, String caption) async {
        _guardClipGroup(session, owner);
        final current = working!;
        final item =
            current.items.where((item) => item.draftId == draft.id).firstOrNull;
        final actual = await store.loadDraft(draft.id);
        _guardClipGroup(session, owner);
        if (item == null ||
            item.isAccepted ||
            actual == null ||
            actual.uploadedMedia != null ||
            actual.ownerUserId != owner) {
          throw const ClipGroupDraftException(
              'คลิปนี้เคยเริ่มส่งแล้ว ดูผลในรายการโพสต์ก่อนแก้ไข');
        }
        working = await _persistClipGroupEdits(
            store,
            groupStore,
            current.copyWith(items: [
              for (final member in current.items)
                member.draftId == draft.id
                    ? member.copyWith(usesSharedCaption: false)
                    : member,
            ]),
            session);
        _guardClipGroup(session, owner);
        final saved = await store.saveDraft(clipGroupMemberSaveRequest(actual,
            caption: caption, captionNeedsReview: false, now: widget.now()));
        _guardClipGroup(session, owner);
        drafts[saved.id] = saved;
        return saved;
      }

      Future<void> beforeMemberSave(String id, String caption) async {
        _guardClipGroup(session, owner);
        final current = await groupStore.loadClipGroup(groupId);
        _guardClipGroup(session, owner);
        if (current == null || current.revision != working!.revision) {
          throw const ClipGroupDraftConflictException();
        }
        final member =
            current.items.where((item) => item.draftId == id).firstOrNull;
        if (member == null || member.isAccepted) {
          throw const ClipGroupDraftException('รายการคลิปเปลี่ยนแล้ว กรุณาเปิดชุดคลิปอีกครั้ง');
        }
        working = await groupStore.saveClipGroup(
            current.copyWith(
              updatedAt: current.savedAt(widget.now()),
              items: [
                for (final item in current.items)
                  item.draftId == id && caption != current.sharedCaption
                      ? item.copyWith(usesSharedCaption: false)
                      : item,
              ],
            ),
            expectedRevision: current.revision);
        _guardClipGroup(session, owner);
      }

      final reviewRoute = MaterialPageRoute<void>(
        builder: (_) => ClipGroupReviewScreen(
          initialStage: 1,
          initialGroup: working!,
          draftsById: drafts,
          ownerSession: session,
          connectionDisplayNames: Map.of(_reviewIdentities),
          tiktokDraftCaptionIncluded: _tikTokDraftCaptionIncluded,
          reminderPlatforms: Set.of(_reminderChannelPlatforms),
          // Each part's own settings decide the rest (review applies them).
          automaticFirstCommentPlatforms:
              _firstCommentConnectionsOf(automaticFirstCommentBrands),
          onOpenPost: (postId) {
            if (mounted && session.isCurrent) _openOriginalPost(postId);
          },
          now: widget.now,
          loadSubscription: _loadSubscription,
          loadPostQuota: widget.loadPostQuota ??
              PostDeeApiClient(
                      authHeaders:
                          PostDeeApiAuthHeaders(sessionBinding: session))
                  .loadCurrentSubscription,
          onOpenPlans: _openPaywallForPlanLockedChannel,
          onSaveGroup: saveGroup,
          onSaveCaption: saveCaption,
          onReloadGroup: reload,
          onCheckPartNotSent: (item) => _checkClipGroupPartNotSent(
              store: store,
              groupStore: groupStore,
              groupId: groupId,
              session: session,
              item: item,
              verified: retimeVerified),
          sharedCaptionEditorBuilder:
              (context, controller, onBusyChanged, enabled, onContextChanged) {
            if (source == null ||
                source.ownerUserId != owner ||
                source.uploadedMedia != null ||
                (source.clipGroupId != null && source.clipGroupId != groupId) ||
                hasUnresolvedCaptionIntent(working!)) {
              return TextField(
                key: const ValueKey('clip-group-shared-caption'),
                controller: controller,
                minLines: 3,
                maxLines: 8,
                enabled: enabled,
                decoration: InputDecoration(
                    labelText: clipGroupText(
                        context, 'แคปชั่นหลัก', 'Shared caption')),
              );
            }
            sharedCaptionEditorUsed = true;
            return _clipGroupMemberEditor(source, ClipGroupEditSection.caption,
                store, session, (_, __) async {},
                sharedCaptionController: controller,
                captionContext: sharedCaptionContext,
                onCaptionContextChanged: (value) {
              if (session.isCurrent && value != sharedCaptionContext) {
                sharedCaptionContext = value;
                onContextChanged();
              }
            },
                onCaptionBusyChanged: onBusyChanged,
                captionEnabled: enabled,
                validateCaptionContext: validateSharedCaptionContext);
          },
          onEditClip: (draft, section) async {
            _guardClipGroup(session, owner);
            final member = working!.items
                .where((item) => item.draftId == draft.id)
                .firstOrNull;
            final latest = await store.loadDraft(draft.id);
            _guardClipGroup(session, owner);
            if (member == null ||
                member.isAccepted ||
                latest == null ||
                latest.uploadedMedia != null) {
              throw const ClipGroupDraftException(
                  'คลิปนี้เคยเริ่มส่งแล้ว ดูผลในรายการโพสต์ก่อนแก้ไข');
            }
            if (section == ClipGroupEditSection.cover) {
              await _restoreDraft(latest);
              await _openCoverEditor();
              _guardClipGroup(session, owner);
              await beforeMemberSave(latest.id, _captionController.text);
              final saved = await _persistCurrentDraft(showSavedMessage: false);
              if (saved == null) {
                throw const ClipGroupDraftException('บันทึกหน้าปกไม่สำเร็จ กรุณาลองใหม่');
              }
            } else {
              // The same editor is also embedded inline; this pushed route
              // supplies its own Material surface and default text style.
              await navigator.push<PublishDraft>(MaterialPageRoute(
                builder: (_) => DecoratedBox(
                  decoration: AppTheme.screenBackground,
                  child: Scaffold(
                    backgroundColor: Colors.transparent,
                    body: SafeArea(
                      child: _clipGroupMemberEditor(
                          latest, section, store, session, beforeMemberSave),
                    ),
                  ),
                ),
              ));
              _guardClipGroup(session, owner);
            }
            await reload();
            return drafts[draft.id];
          },
          // The set is sent on the app's send page; this review stays as
          // it is.
          showsSendProgress: false,
          onSubmit: (confirmed, onProgress) async {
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
                        store, groupStore, group, session,
                        captionsReviewed: true,
                        retimeVerified: retimeVerified);
                    saved = true;
                    working = target;
                  }
                  final result = await _submitSavedClipGroup(target, store,
                      groupStore, session, reviewBindings, onSetProgress,
                      onPublishProgress: onPublishProgress,
                      onAccepted: onAccepted,
                      cancellation: cancellation);
                  working = result.group;
                  return result;
                },
              );
              if (session.isCurrent) await reload();
              return result;
            } finally {
              if (finished) _finishAfterClipGroupSend();
            }
          },
        ),
      );
      // The existing per-member pipeline temporarily restores each delivery
      // draft into this uploader. Never route its saves to the source composer.
      final captionComposerAtReview = _clipCaptionComposer;
      _clipCaptionComposer = null;
      await navigator.push<void>(reviewRoute);
      if (mounted && session.isCurrent) {
        if (captionComposerAtReview?.group.id == groupId && !working!.isComplete) {
          captionComposerAtReview?.dispose();
          _isOpeningClipGroup=false;
          await _adoptClipGroupComposer(groupId);
          return;
        }
        captionComposerAtReview?.dispose();
        FocusManager.instance.primaryFocus?.unfocus();
        final cover = _clearActiveDraftFormState();
        if (cover != null) await cover.cleanupTemporaryFiles();
        _updateClipGroupState(() {
          _currentStep = UploaderStepOrder.first;
          _successMessage = working!.isComplete
              ? uploaderText(
                  context,
                  'PostDee รับครบทั้งชุดแล้ว ดูผลการส่งได้ในรายการโพสต์',
                  'PostDee has the whole set. See how each one went in Posts.')
              : uploaderText(
                  context,
                  'เก็บชุดคลิปไว้แล้ว เปิดทำต่อได้จากฉบับร่าง',
                  'The clip set is saved. Continue from Drafts.');
        });
        await _loadDrafts();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              session.isCurrent &&
              _currentStep == UploaderStepOrder.first &&
              _activeDraftId == null &&
              _localFilePathController.text.isEmpty &&
              _formScrollController.hasClients) {
            _formScrollController.jumpTo(0);
          }
        });
        WidgetsBinding.instance.ensureVisualUpdate();
      }
    } catch (error) {
      if (mounted && session.isCurrent) {
        _updateClipGroupState(
            () => _errorMessage = clipGroupErrorText(context, error));
      }
    } finally {
      if (openingGeneration == _clipGroupRouteGeneration) {
        _isOpeningClipGroup = false;
      }
    }
  }

  /// [retimeVerified]: parts of this clip-set session whose kept upload the
  /// server said it never posted ([_checkClipGroupPartNotSent]); only they
  /// may take a new time, and each answer is used once.
  Future<ClipGroupDraft> _persistClipGroupEdits(
    PublishDraftStore store,
    ClipGroupDraftStore groupStore,
    ClipGroupDraft proposed,
    AuthSessionBinding session, {
    bool captionsReviewed = false,
    Set<String>? retimeVerified,
  }) async {
    _guardClipGroup(session, proposed.ownerUserId);
    final current = await groupStore.loadClipGroup(proposed.id);
    _guardClipGroup(session, proposed.ownerUserId);
    if (current == null ||
        current.revision != proposed.revision ||
        current.ownerUserId != proposed.ownerUserId) {
      throw const ClipGroupDraftConflictException();
    }
    final requests = <PublishDraftSaveRequest>[];
    final retimed = <String>[];
    final contextChanged = current.captionContext != proposed.captionContext;
    for (final item in proposed.activeItems.where((item) => !item.isAccepted)) {
      _guardClipGroup(session, proposed.ownerUserId);
      final draft = await store.loadDraft(item.draftId);
      _guardClipGroup(session, proposed.ownerUserId);
      if (draft == null ||
          draft.clipGroupId != proposed.id ||
          draft.ownerUserId != proposed.ownerUserId ||
          draft.isClipGroupSource) {
        throw const ClipGroupDraftException(
            'ไม่พบคลิปบางรายการ ร่างที่เหลือยังอยู่ กรุณาตรวจชุดคลิป');
      }
      if (draft.uploadedMedia != null && contextChanged) {
        throw const ClipGroupDraftException(
            'คลิปนี้เคยเริ่มส่งแล้ว ดูผลในรายการโพสต์ก่อนแก้ไข');
      }
      final caption =
          item.usesSharedCaption ? proposed.sharedCaption : draft.caption;
      final schedule = proposed.deliveryMode == ClipGroupDeliveryMode.scheduled
          ? item.scheduledAt
          : null;
      final reviewed = captionsReviewed ? false : draft.captionNeedsReview;
      final targets = proposed.effectivePlatformApiValues(item);
      final sameTargets = targets.length == draft.platformApiValues.length &&
          targets.every(draft.platformApiValues.contains);
      // clipGroupMemberSaveRequest still refuses anything but a new future
      // time over a passed one.
      final retime = draft.uploadedMedia != null &&
          schedule != draft.scheduledAt &&
          (retimeVerified?.contains(draft.id) ?? false);
      if (caption != draft.caption ||
          schedule != draft.scheduledAt ||
          reviewed != draft.captionNeedsReview || !sameTargets) {
        requests.add(clipGroupMemberSaveRequest(draft,
            caption: caption,
            captionNeedsReview: reviewed,
            scheduledAt: schedule,
            replaceSchedule: true,
            allowRetimeAfterUpload: retime,
            platformApiValues: targets,
            now: widget.now()));
        if (retime) retimed.add(draft.id);
      }
    }
    // Desired form values are durable before applying the per-member edits.
    // A failed local copy is reconciled on reopening, never sent half prepared.
    final saved = await groupStore.saveClipGroup(
        proposed.copyWith(updatedAt: current.savedAt(widget.now())),
        expectedRevision: current.revision);
    _guardClipGroup(session, proposed.ownerUserId);
    for (final request in requests) {
      _guardClipGroup(session, proposed.ownerUserId);
      await store.saveDraft(request);
      _guardClipGroup(session, proposed.ownerUserId);
    }
    // Saved with its new time; a time that passes again is checked again.
    retimeVerified?.removeAll(retimed);
    return saved;
  }

  Future<ClipGroupSubmissionResult> _submitSavedClipGroup(
    ClipGroupDraft group,
    PublishDraftStore store,
    ClipGroupDraftStore groupStore,
    AuthSessionBinding session,
    Map<SocialPlatform, String> reviewedBindings,
    void Function(ClipGroupSubmissionProgress) onProgress, {
    // Each part's own send progress, as a single post reports it.
    void Function(ClipGroupItem item, PublishFlowProgress progress)?
        onPublishProgress,
    // Each post PostDee accepted for a part, new or recovered.
    void Function(ClipGroupItem item, QueuedPostResult post)? onAccepted,
    // The send page's Cancel; null where the set cannot be cancelled.
    PublishCancellation? cancellation,
  }) async {
    void guard() {
      _guardClipGroup(session, group.ownerUserId);
      for (final entry in reviewedBindings.entries) {
        if (_connectionBinding(entry.key) != entry.value) {
          throw const ClipGroupDraftException(
              'บัญชีของช่องทางเปลี่ยนแล้ว กรุณาตรวจช่องทางของชุดคลิปอีกครั้ง');
        }
      }
    }

    final runtimeReviews = <String, _ClipGroupRuntimeReview>{};
    // Set once the set stops, however it stops: nothing is made ahead after.
    var setStopped = false;
    var completed = group.activeItems.where((item) => item.isAccepted).length;
    void report(ClipGroupSubmissionProgress progress) {
      guard();
      completed = progress.completed;
      onProgress(progress);
      guard();
    }

    void activity(ClipGroupItem item, ClipGroupSubmissionActivity value,
        {double? fraction}) {
      report(ClipGroupSubmissionProgress(
          itemIndex: item.index,
          completed: completed,
          total: group.activeItems.length,
          stage: ClipGroupSubmissionStage.submitting,
          itemDraftId: item.draftId,
          activity: value,
          fraction: fraction));
    }

    try {
      guard();
      // The saved clip set decides the set, also when it is resumed later.
      if (group.accountSet != null) {
        _updateClipGroupState(() => _adoptClipGroupAccountSet(group));
      }
      await _loadConnections();
      guard();
      _requireClipGroupAccountSet();
      final subscription = await _loadSubscription();
      guard();
      final pending = group.activeItems.where((item) => !item.isAccepted).toList();
      // A part with reminder channels and automatic ones would go as one
      // post the server refuses; the channels step already refuses that.
      if (pending.any((item) => _platformValuesMixReminderChannels(
          group.effectivePlatformApiValues(item)))) {
        throw const ClipGroupDraftException(reminderMixedSendMessage);
      }
      final freshChannels = <String>[];
      var hasReceipt = false;
      for (final item in pending) {
        final draft = await store.loadDraft(item.draftId);
        guard();
        if (draft == null ||
            !File(draft.videoPath).existsSync() ||
            File(draft.videoPath).lengthSync() <= 0) {
          if (draft?.uploadedMedia == null) {
            throw const ClipGroupDraftException(
                'ไม่พบไฟล์คลิปบางรายการ กรุณาตรวจชุดคลิปก่อนส่ง');
          }
        }
        if (draft!.uploadedMedia == null) {
          freshChannels.addAll(group.effectivePlatformApiValues(item));
        } else {
          hasReceipt = true;
        }
      }
      if (!hasReceipt && freshChannels.isNotEmpty) {
        await _requireClipGroupQuota(freshChannels, session);
        guard();
      }
      for (final item in pending) {
        final draft = await store.loadDraft(item.draftId);
        guard();
        if (draft == null) {
          throw const ClipGroupDraftException('ไม่พบคลิปบางรายการในชุด กรุณาตรวจในหน้าฉบับร่าง');
        }
        if (draft.uploadedMedia != null) continue;
        if (subscription.requiresPhoneVerification) {
          throw const ClipGroupDraftException('ยืนยันเบอร์โทรก่อนส่งชุดคลิป');
        }
        if (group.deliveryMode == ClipGroupDeliveryMode.scheduled) {
          // Each cause by its name: a passed time is not a plan limit.
          final at = item.scheduledAt;
          if (!subscription.canSchedule) {
            throw ClipGroupDraftException(subscription.scheduleLimitMessage());
          }
          if (at == null) {
            throw const ClipGroupDraftException(
                'เลือกวันและเวลาของทุกคลิปให้ครบ');
          }
          if (!at.isAfter(widget.now())) {
            throw const ClipGroupDraftException(
                'เวลาโพสต์ของบางคลิปผ่านไปแล้ว เลือกเวลาใหม่แล้วส่งอีกครั้ง');
          }
          if (!subscription.allowsScheduleAt(at, now: widget.now())) {
            throw ClipGroupDraftException(subscription.scheduleLimitMessage());
          }
        }
        report(ClipGroupSubmissionProgress(
            itemIndex: item.index,
            completed: group.activeItems.where((item) => item.isAccepted).length,
            total: group.activeItems.length,
            stage: ClipGroupSubmissionStage.checking,
            itemDraftId: item.draftId,
            activity: ClipGroupSubmissionActivity.checking));
        runtimeReviews[draft.id] = await _reviewClipGroupMember(
            draft, item, group, guard,
            onActivity: (value) => activity(item, value));
      }
      guard();
      // Every part still to be created, checked together before the first
      // one is sent. Parts with a saved upload may already exist on the
      // server, so they are left to their own replay.
      final freshPosts = <PlatformDailyLimitCheckPost>[];
      for (final item in pending) {
        final draft = await store.loadDraft(item.draftId);
        guard();
        if (draft == null || draft.uploadedMedia != null) continue;
        final platforms = group.effectivePlatformApiValues(item).toList();
        final settings = runtimeReviews[draft.id]?.settings ??
            draft.platformSettings;
        freshPosts.add(PlatformDailyLimitCheckPost(
          platforms: platforms,
          scheduledAt: group.deliveryMode == ClipGroupDeliveryMode.scheduled
              ? item.scheduledAt
              : null,
          accountSet: _accountSetForRequest,
          tikTokInboxDraft: platforms.contains(SocialPlatform.tiktok.apiValue) &&
              settings.tiktokPublishMode == TikTokPublishMode.inboxDraft,
        ));
      }
      await _checkPlatformDailyLimits(freshPosts);
      guard();
      return await ClipGroupSubmission(
        groupStore: groupStore,
        draftStore: store,
        now: widget.now,
        submitOne: (draft, item, checkpoint) async {
          guard();
          if (draft.uploadedMedia != null) {
            activity(item, ClipGroupSubmissionActivity.recovering);
            final recovered = await _recoverClipGroupMember(
                draft, ClipPartNumbering.forItem(group, item));
            guard();
            if (recovered != null) {
              if (recovered.videoS3Key != draft.uploadedMedia!.videoS3Key) {
                throw const ClipGroupDraftException(
                    'ยังยืนยันผลการส่งครั้งก่อนไม่ได้ ดูในรายการโพสต์ก่อนลองใหม่ จะได้ไม่โพสต์ซ้ำ');
              }
              if (!const {
                'QUEUED',
                'PUBLISHING',
                'PUBLISHED',
                'PARTIAL_PUBLISHED'
              }.contains(recovered.status.toUpperCase())) {
                throw const ClipGroupDraftException(
                    'การส่งครั้งก่อนยังไม่เสร็จ ดูรายละเอียดในรายการโพสต์');
              }
              await checkpoint(recovered);
              guard();
              widget.onPostAccepted?.call(recovered);
              onAccepted?.call(item, recovered);
              await _deleteDraftAndConfirmAbsent(store, draft.id);
              return recovered;
            }
            // The server refuses a passed time, so the part waits for a new
            // one (uploader_clip_group_retime.dart) and keeps its upload.
            if (draft.scheduledAt != null &&
                !draft.scheduledAt!.isAfter(widget.now())) {
              throw const ClipGroupDraftException(
                  'เวลาโพสต์ของคลิปนี้ผ่านไปแล้ว เลือกเวลาใหม่แล้วส่งต่อได้เลย ไม่ต้องอัปโหลดซ้ำ');
            }
            // An explicit Not Found may retry the exact stable request ID and
            // existing upload. Network/recovery errors never enter this path.
            runtimeReviews[draft.id] = await _reviewClipGroupMember(
                draft, item, group, guard,
                onActivity: (value) => activity(item, value));
          }
          await _restoreDraft(draft);
          await _readSelectedVideoDuration();
          guard();
          final proof = runtimeReviews[draft.id];
          if (proof == null ||
              proof.tikTokBinding != _tikTokConnectionBinding()) {
            throw const ClipGroupDraftException(
                'ข้อมูลการตรวจคลิปเปลี่ยนแล้ว กรุณาตรวจชุดคลิปอีกครั้ง');
          }
          _updateClipGroupState(() {
            _platformSettings = proof.settings;
            _savedPlatformSettingsBindings
              ..clear()
              ..addAll(proof.bindings);
            _tikTokPublishingOptions = proof.tikTokOptions;
            _tikTokConsentedIntent = proof.tikTokIntent;
          });
          if (_formSnapshot != proof.form ||
              (proof.tikTokIntent != null &&
                  proof.tikTokIntent != _tikTokConsentIntent)) {
            throw const ClipGroupDraftException(
                'คลิปหรือเวลาส่งเปลี่ยนแล้ว กรุณาตรวจชุดคลิปอีกครั้ง');
          }
          await _requireClipGroupQuota(
              group.effectivePlatformApiValues(item), session);
          guard();
          _clipGroupAcceptedCheckpoint = checkpoint;
          // Once this clip's files are made and its upload starts, the next
          // clip's files are made beside it (see _ClipPrefetch).
          var prefetchStarted = false;
          void prefetchNextClip() {
            if (prefetchStarted) return;
            prefetchStarted = true;
            ClipGroupItem? next;
            var passedThis = false;
            for (final candidate in group.activeItems) {
              if (passedThis && !candidate.isAccepted) {
                next = candidate;
                break;
              }
              if (candidate.draftId == item.draftId) passedThis = true;
            }
            final nextItem = next;
            final review =
                nextItem == null ? null : runtimeReviews[nextItem.draftId];
            if (nextItem == null || review == null) return;
            final apiValues = group.effectivePlatformApiValues(nextItem);
            final platforms = {
              for (final platform in SocialPlatform.values)
                if (apiValues.contains(platform.apiValue)) platform
            };
            bool stillCurrent() => !setStopped && session.isCurrent;
            unawaited(() async {
              final nextDraft = await store.loadDraft(nextItem.draftId);
              // The set may have stopped while the draft was read.
              if (nextDraft == null || !mounted || !stillCurrent()) return;
              _startClipPrefetch(
                draft: nextDraft,
                platforms: platforms,
                settings: review.settings,
                tikTokOptions: review.tikTokOptions,
                stillCurrent: stillCurrent,
              );
            }()
                .catchError((Object _) {}));
          }

          try {
            final post = await _createPost((progress) {
              if (progress.stage == PublishFlowStage.uploadingVideo) {
                prefetchNextClip();
              }
              final value = switch (progress.stage) {
                PublishFlowStage.preparing =>
                  ClipGroupSubmissionActivity.preparingMedia,
                PublishFlowStage.checkingAvailability ||
                PublishFlowStage.checkingPlan =>
                  ClipGroupSubmissionActivity.checking,
                PublishFlowStage.uploadingVideo ||
                PublishFlowStage.retryingUpload =>
                  ClipGroupSubmissionActivity.uploadingVideo,
                PublishFlowStage.uploadingCover =>
                  ClipGroupSubmissionActivity.uploadingCover,
                PublishFlowStage.creatingPost =>
                  ClipGroupSubmissionActivity.creatingPost,
                PublishFlowStage.finalizing =>
                  ClipGroupSubmissionActivity.finalizing,
              };
              activity(item, value, fraction: progress.fraction);
              onPublishProgress?.call(item, progress);
            }, cancellation);
            guard();
            if (post == null) {
              // A credit or plan refusal has no line of its own, only the
              // card it opens.
              throw ClipGroupDraftException(_errorMessage ??
                  _pendingInlineError ??
                  _pendingStatusSheet?.body ??
                  _submissionInlineError ??
                  'ส่งคลิปนี้ไม่สำเร็จ คลิปที่เหลือยังอยู่ในชุด');
            }
            onAccepted?.call(item, post);
            return post;
          } finally {
            _clipGroupAcceptedCheckpoint = null;
            // This part's post request is over; Cancel may stop the next.
            cancellation?.reopen();
          }
        },
      )(group,
          session: session,
          onProgress: report,
          isCancelled: () => cancellation?.isRequested ?? false);
    } catch (error) {
      final completed = group.activeItems.where((item) => item.isAccepted).length;
      return ClipGroupSubmissionResult(
          group: group,
          completed: completed,
          remaining: group.activeItems.length - completed,
          error: error,
          cancelled:
              !session.isCurrent || (cancellation?.isRequested ?? false));
    } finally {
      // Files made ahead for a clip that was not sent are deleted.
      setStopped = true;
      _dropClipPrefetch();
    }
  }

  Future<_ClipGroupRuntimeReview> _reviewClipGroupMember(PublishDraft draft,
      ClipGroupItem item, ClipGroupDraft group, void Function() guard,
      {ValueChanged<ClipGroupSubmissionActivity>? onActivity}) async {
    guard();
    final clipLabels = {
      for (final platform in group.effectivePlatformApiValues(item))
        platform: clipGroupConsentLabel(context, group, item, platform),
    };
    if (!File(draft.videoPath).existsSync() ||
        File(draft.videoPath).lengthSync() <= 0) {
      throw const ClipGroupDraftException('ไม่พบไฟล์วิดีโอของคลิปนี้ในเครื่อง');
    }
    await _restoreDraft(draft);
    await _readSelectedVideoDuration();
    guard();
    if (_activeDraftId != draft.id ||
        _draftUnavailablePlatforms.isNotEmpty ||
        _selectedPlatformWithoutIdentity != null ||
        _selectedPlatforms.length != group.effectivePlatformApiValues(item).length) {
      throw const ClipGroupDraftException(
          'บางช่องทางในชุดคลิปยังไม่พร้อม กรุณาตรวจว่ายังเชื่อมช่องทางอยู่');
    }
    for (final platform in _selectedPlatforms.toList()) {
      final direct = platform == SocialPlatform.tiktok &&
          _platformSettings.tiktokPublishMode == TikTokPublishMode.directPost;
      if (direct || !_resolvedPlatformSettings.canSubmit(platform)) {
        onActivity?.call(ClipGroupSubmissionActivity.confirmingSettings);
        guard();
        await _openPlatformSettings(platform,
            clipContextLabel: clipLabels[platform.apiValue]);
        guard();
        if (!_resolvedPlatformSettings.canSubmit(platform) ||
            (direct && _tikTokConsentedIntent != _tikTokConsentIntent)) {
          throw const ClipGroupDraftException(
              'ยังไม่ได้ยืนยันการตั้งค่าบางคลิป ชุดคลิปยังอยู่ในฉบับร่าง');
        }
      }
    }
    final textError = _postTextValidationError();
    if (textError != null) throw ClipGroupDraftException(textError);
    if (_selectedDurationProblem case final problem?) {
      throw ClipGroupDraftException(problem.message);
    }
    final saved = await _persistCurrentDraft(showSavedMessage: false);
    guard();
    if (saved == null) {
      throw const ClipGroupDraftException('บันทึกการตรวจคลิปไม่สำเร็จ กรุณาลองใหม่');
    }
    return _ClipGroupRuntimeReview(
      form: _formSnapshot,
      settings: _platformSettings,
      bindings: Map.of(_savedPlatformSettingsBindings),
      tikTokBinding: _tikTokConnectionBinding(),
      tikTokIntent: _tikTokConsentedIntent,
      tikTokOptions: _tikTokPublishingOptions,
    );
  }

  /// Stops the set unless the member's credits cover posts to [channels]
  /// (API values, one entry per part and channel).
  Future<void> _requireClipGroupQuota(
      Iterable<String> channels, AuthSessionBinding session) async {
    _guardClipGroup(session, session.userId!);
    final value = await (widget.loadPostQuota ??
        PostDeeApiClient(
                authHeaders: PostDeeApiAuthHeaders(sessionBinding: session))
            .loadCurrentSubscription)();
    _guardClipGroup(session, session.userId!);
    if (value.userId != session.userId) {
      throw const ClipGroupDraftException('ตรวจเครดิตโพสต์ไม่สำเร็จ กรุณาลองใหม่');
    }
    // Business has no monthly post limit, so nothing to check.
    if (value.unlimitedPosts) return;
    final available = value.availablePostUnits ??
        (value.remainingPostsThisMonth == null
            ? null
            : value.remainingPostsThisMonth! +
                (value.isPaid ? value.addonPostUnits : 0));
    if (value.userId != session.userId || available == null || available < 0) {
      throw const ClipGroupDraftException('ตรวจเครดิตโพสต์ไม่สำเร็จ กรุณาลองใหม่');
    }
    if (available < postCreditsCharged(value.plan, channels)) {
      throw const ClipGroupDraftException(
          'เครดิตโพสต์ไม่พอสำหรับคลิปที่เหลือ');
    }
  }

  /// Looks up a part whose upload was saved. [numbering] is the part's
  /// numbers, which its post carried when this build sent it. A part an
  /// earlier build sent carried none, so a mismatch is asked once more
  /// without them; the lookup never creates a post.
  /// Finds the post a part may already have made. This build sends a part
  /// as it is; builds from 2026-12-10 to 2026-12-11 added its number
  /// ([legacyNumbers], clip_group_part_numbers.dart), so a request the
  /// server reads as changed is looked up once more as they sent it.
  Future<QueuedPostResult?> _recoverClipGroupMember(
      PublishDraft draft, ClipPartNumbering legacyNumbers) async {
    try {
      return await _recoverClipGroupMemberWith(draft, ClipPartNumbering.none);
    } on ApiException catch (error) {
      if (legacyNumbers.isEmpty || error.code != 'IDEMPOTENCY_KEY_REUSED') {
        rethrow;
      }
      return _recoverClipGroupMemberWith(draft, legacyNumbers);
    }
  }

  Future<QueuedPostResult?> _recoverClipGroupMemberWith(
      PublishDraft draft, ClipPartNumbering numbering) async {
    final receipt = draft.uploadedMedia!;
    final platforms = draft.platformApiValues
        .map(_platformFromApiValue)
        .whereType<SocialPlatform>()
        .toSet();
    var settings = draft.platformSettings;
    if (settings.youtubeMadeForKids != null &&
        settings.youtubeContainsSyntheticMedia != null) {
      settings = settings.resolvedForCaption(draft.caption);
    }
    if (platforms.contains(SocialPlatform.tiktok) &&
        settings.tiktokPublishMode == TikTokPublishMode.directPost) {
      settings = settings.copyWith(
          tiktokVideoDurationSeconds: receipt.videoDurationSeconds);
    }
    settings = numbering.apply(settings,
        caption: draft.caption, platforms: platforms);
    return (widget.recoverPostSubmission ??
        _apiClient.recoverPostSubmission)(CreatePostRequest(
      clientRequestId: draft.submissionRequestId,
      caption: _requestCaption(draft.caption, settings, platforms),
      videoS3Key: receipt.videoS3Key,
      platformVideoS3Keys: receipt.platformVideoS3Keys,
      mediaContentFingerprint: receipt.mediaContentFingerprint,
      platforms: draft.platformApiValues.toList(),
      platformSettings:
          settings.toRecoveryApiJson(
              selectedPlatforms: platforms, caption: draft.caption),
      scheduledAt: draft.scheduledAt,
      coverImageS3Key: receipt.coverImageS3Key,
      coverFrameTimeMs: draft.cover?.design.coverFrameTimeMs,
      accountSet: _accountSetForRequest,
    ));
  }

  UploaderScreen _clipGroupMemberEditor(
          PublishDraft draft,
          ClipGroupEditSection section,
          PublishDraftStore store,
          AuthSessionBinding session,
          Future<void> Function(String, String) beforeSave,
          {TextEditingController? sharedCaptionController,
          ClipGroupCaptionContext? captionContext,
          ValueChanged<ClipGroupCaptionContext>? onCaptionContextChanged,
          ValueChanged<bool>? onCaptionBusyChanged,
          bool captionEnabled = true,
          Future<bool> Function()? validateCaptionContext}) =>
      UploaderScreen(
        fullScreen: true,
        initialDraftId: draft.id,
        draftStore: store,
        clipGroupEditor: true,
        clipGroupOwnerSession: session,
        clipGroupSharedCaptionController: sharedCaptionController,
        clipGroupCaptionContext: captionContext,
        onClipGroupCaptionContextChanged: onCaptionContextChanged,
        onClipGroupCaptionBusyChanged: onCaptionBusyChanged,
        clipGroupCaptionEnabled: captionEnabled,
        validateClipGroupCaptionContext: validateCaptionContext,
        clipGroupEditorStep: section == ClipGroupEditSection.channels ? 2 : 1,
        beforeClipGroupMemberSave: beforeSave,
        now: widget.now,
        loadSubscription: widget.loadSubscription,
        loadCaptionQuota: widget.loadCaptionQuota,
        loadPostQuota: widget.loadPostQuota,
        resyncRevenueCatSubscription: widget.resyncRevenueCatSubscription,
        generateCaption: widget.generateCaption,
        generateRealClipCaption: widget.generateRealClipCaption,
        createUpload: widget.createUpload,
        uploadVideoFile: widget.uploadVideoFile,
        enableRevenueCatBilling: widget.enableRevenueCatBilling,
        captionWritingStyleStore: widget.captionWritingStyleStore,
        platformPublishDefaultsStore: widget.platformPublishDefaultsStore,
        loadSocialConnections: widget.loadSocialConnections,
        loadSocialPublishingReadiness: widget.loadSocialPublishingReadiness,
        probePublishMedia: widget.probePublishMedia,
        readVideoMetadata: widget.readVideoMetadata,
        loadTikTokPublishingOptions: widget.loadTikTokPublishingOptions,
        loadTikTokDurationOptions: widget.loadTikTokDurationOptions,
        loadTikTokAccountOptions: widget.loadTikTokAccountOptions,
        clipGroupAccountSet: _accountSetForRequest,
        openCoverEditor: widget.openCoverEditor,
        coverImageProcessor: widget.coverImageProcessor,
        extractFrames: widget.extractFrames,
        extractCaptionAudio: widget.extractCaptionAudio,
        extractCaptionVisualProxy: widget.extractCaptionVisualProxy,
        analytics: widget.analytics,
      );

  Future<void> _saveClipGroupMemberAndClose() async {
    if (_formBusy || _isGeneratingCaption || !widget.clipGroupEditor) return;
    final saved = await _persistCurrentDraft(showSavedMessage: false);
    if (saved != null && mounted) {
      _allowExit = true;
      Navigator.of(context).pop(saved);
    }
  }

  Widget _buildClipGroupEditorToolbar(BuildContext context) => Padding(
        padding: AppTheme.screenPadding,
        child: Row(children: [
          Expanded(
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PostDeeBalancedWrap(child: Text(uploaderText(context, 'แก้คลิปในชุด', 'Edit clip in set'),
                  style: Theme.of(context).textTheme.titleLarge)),
              if (_selectedVideoName != null)
                Text(_selectedVideoName!,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              PostDeeBalancedWrap(child: Text(
                  uploaderText(context, 'ช่องทางตามที่เลือกตอนแบ่งคลิป',
                      'Channels were set when splitting'),
                  style: Theme.of(context).textTheme.bodySmall)),
            ],
          )),
          IconButton(
              onPressed: _formBusy ? null : _requestExit,
              icon: const Icon(Icons.close),
              tooltip:
                  uploaderText(context, 'กลับไปที่ชุดคลิป', 'Back to set')),
        ]),
      );

  Widget _buildClipGroupEditorActionBar(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spaceMd),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            PostDeePressFeedback(child: FilledButton(
              key: const ValueKey('clip-group-member-save'),
              onPressed: _formBusy || _isGeneratingCaption
                  ? null
                  : _saveClipGroupMemberAndClose,
              child: PostDeeBalancedWrap(child: Text(uploaderText(
                  context, 'บันทึกกลับเข้าชุด', 'Save and return to set'))),
            )),
            const SizedBox(height: AppTheme.spaceSm),
            PostDeeBalancedWrap(child: Text(uploaderText(context, 'บันทึกการแก้ไข ยังไม่ส่งโพสต์',
                'Save changes without submitting'))),
          ]),
        ),
      );

  /// Deletes a clip set without asking; callers confirm first. A batch
  /// delete passes [reload] false and reloads once at the end, because a
  /// reload starts a new draft generation that would stop the batch.
  Future<void> _removeClipGroupEntryWhileOwned(
      ClipGroupDraftListEntry entry, AuthSessionBinding session,
      {bool reload = true}) async {
    final owner = session.userId;
    if (owner == null || entry.primaryDraft.ownerUserId != owner) return;
    final store = await _resolveDraftStore();
    _guardClipGroup(session, owner);
    if (store == null || store is! ClipGroupDraftStore) return;
    final groupStore = store as ClipGroupDraftStore;
    final group = await groupStore.loadClipGroup(entry.groupId!);
    _guardClipGroup(session, owner);
    if (group == null || group.ownerUserId != owner) return;
    // Removing the journal first leaves interrupted local cleanup reachable
    // as ordinary drafts. Never follow a path supplied by another owner.
    await groupStore.deleteClipGroup(group.id);
    _guardClipGroup(session, owner);
    for (final id in [
      group.sourceDraftId,
      ...group.items.map((item) => item.draftId)
    ]) {
      final draft = await store.loadDraft(id);
      _guardClipGroup(session, owner);
      if (draft != null &&
          draft.ownerUserId == owner &&
          (draft.clipGroupId == group.id ||
              (id == group.sourceDraftId && draft.clipGroupId == null))) {
        await store.deleteDraft(id);
        _guardClipGroup(session, owner);
      }
    }
    if (reload) await _loadDrafts();
  }
}
