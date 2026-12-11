part of 'uploader_screen.dart';

/// "คลิปที่แบ่งไว้" on the clip step of a split clip set. Each part has
/// scissors (owner request 2026-12-11) that open the clip editor the
/// preview's scissors open, on that part's own file. The editor keeps to the
/// lengths the part's channels take, and its new file replaces the part's
/// video as soon as the seller taps Next there; the other parts, the
/// original clip and the set's captions stay as they are.
extension _UploaderClipGroupPartEdit on _UploaderScreenState {
  Widget _buildPreparedClips(BuildContext context) {
    final composer = _clipCaptionComposer!;
    return PostDeeCard(
      key: const ValueKey('uploader-prepared-clips'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PostDeeBalancedWrap(child: Text(uploaderText(context, 'คลิปที่แบ่งไว้', 'Split parts'),
              style: Theme.of(context).textTheme.titleSmall)),
          const SizedBox(height: AppTheme.spaceSm),
          for (final item
              in clipGroupDisplayOrder(composer.group, composer.group.items))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: PostDeeBalancedWrap(child: Text(clipGroupPartLabel(context, composer.group, item))),
              subtitle: PostDeeBalancedWrap(child: Text(captionPlatforms
                  .where((platform) => item.platformApiValues.contains(platform.apiValue))
                  .map((platform) => platform.label).join(' · '))),
              trailing: _preparedClipEditButton(context, composer, item),
            ),
          PostDeeBalancedWrap(child: Text(uploaderText(context,
              'ชุดคลิปนี้แบ่งคลิปไว้แล้ว หากต้องการเปลี่ยนต้นฉบับ ให้สร้างโพสต์ใหม่',
              'This set is already split into parts. To use a different original video, create a new post.'),
              style: Theme.of(context).textTheme.bodySmall)),
        ],
      ),
    );
  }

  /// Parts are edited in the phone's clip editor only; the website has none.
  bool get _preparedClipEditorAvailable =>
      widget.enableClipEditor && !widget.clipGroupEditor;

  bool get _preparedClipEditBlocked =>
      _formBusy ||
      _isGeneratingCaption ||
      _isOpeningClipEditor ||
      _preparingClip != null;

  /// The part's scissors, a spinner while its new file is saved, or nothing
  /// for a part that may have been sent.
  Widget? _preparedClipEditButton(
      BuildContext context, _ClipCaptionComposer c, ClipGroupItem item) {
    if (!_preparedClipEditorAvailable || !c.editable(item)) return null;
    if (c.savingPartId == item.draftId) {
      return SizedBox.square(
        key: ValueKey('uploader-prepared-clip-saving-${item.draftId}'),
        dimension: 48,
        child: const Center(
          child: SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ),
      );
    }
    return IconButton(
      key: ValueKey('uploader-prepared-clip-edit-${item.draftId}'),
      tooltip: uploaderText(context, 'ตัดต่อตอนนี้', 'Edit this part'),
      icon: const Icon(Icons.content_cut_rounded),
      onPressed: _preparedClipEditBlocked
          ? null
          : () => unawaited(_composerEditPart(item)),
    );
  }

  /// The lengths every channel of [item] takes, the way trim to fit keeps
  /// a part to its channels; null when none of them has a limit.
  ClipEditorLengthLimit? _preparedClipLengthLimit(ClipGroupItem item) {
    final platforms = SocialPlatform.values
        .where((platform) => item.platformApiValues.contains(platform.apiValue))
        .toList();
    final rules = [
      for (final platform in platforms)
        if (_channelTrimRule(platform) case final rule?) rule,
    ];
    if (rules.isEmpty) return null;
    return ClipEditorLengthLimit(
      channels: [for (final platform in platforms) platform.label],
      minimumSeconds: rules
          .map(channelTrimMinimumSeconds)
          .reduce((a, b) => a > b ? a : b),
      maximumSeconds: rules
          .map(channelTrimMaximumSeconds)
          .reduce((a, b) => a < b ? a : b),
    );
  }

  /// Opens the editor on [item]'s file and puts its new file in the part.
  Future<void> _composerEditPart(ClipGroupItem item) async {
    final c = _clipCaptionComposer;
    final draft = c?.drafts[item.draftId];
    if (c == null ||
        draft == null ||
        !_preparedClipEditorAvailable ||
        !c.editable(item) ||
        _preparedClipEditBlocked) {
      return;
    }
    _isOpeningClipEditor = true;
    ClipEditorResult? result;
    try {
      result = await (widget.openClipEditor ?? showClipEditor)(
        context,
        ClipEditorRequest(
          video: PickedVideoFile(
            name: draft.videoName,
            path: draft.videoPath,
            sizeBytes: draft.videoSizeBytes,
            width: draft.videoWidth,
            height: draft.videoHeight,
          ),
          pickVideo: _pickClipForEditor,
          readVideoMetadata: widget.readVideoMetadata,
          frameSource: widget.trimFrameSource,
          ownerSession: c.session,
          lengthLimit: _preparedClipLengthLimit(item),
        ),
      );
      if (result == null || !result.edited) return;
      // The member, the set or the screen changed while the editor was open.
      if (!mounted || !identical(c, _clipCaptionComposer) || !c.owned) return;
      await _composerUseEditedPart(c, item, draft, result.video);
    } finally {
      _isOpeningClipEditor = false;
      if (result != null && result.edited) {
        unawaited(_cleanUpClipEdit(result.cleanup));
      }
    }
  }

  /// Saves [video] as [item]'s clip. [opened] is the part as the editor
  /// opened it: a part whose clip changed meanwhile, or that may have been
  /// sent, keeps its clip.
  Future<void> _composerUseEditedPart(_ClipCaptionComposer c,
      ClipGroupItem item, PublishDraft opened, PickedVideoFile video) async {
    // A quiet save started while the app was away writes the set first.
    final running = _autosave.inFlight;
    if (running != null) await running;
    if (!mounted || !identical(c, _clipCaptionComposer) || !c.owned) return;
    if (_isSavingDraft) {
      _updateClipGroupState(() => _errorMessage = uploaderText(
          context,
          'บันทึกคลิปที่ตัดต่อไม่สำเร็จ ตอนนี้ยังใช้คลิปเดิม',
          'Could not save the edited clip. This part keeps its earlier clip.'));
      return;
    }
    final hadCover = opened.cover != null;
    final wasSaved = _formSnapshot == _savedFormSnapshot;
    _updateClipGroupState(() {
      _isSavingDraft = true;
      c.savingPartId = item.draftId;
      _errorMessage = null;
      _successMessage = null;
    });
    var saved = false;
    try {
      _guardClipGroup(c.session, c.group.ownerUserId);
      final current = await c.store.loadDraft(item.draftId);
      final group = await c.groupStore.loadClipGroup(c.group.id);
      _guardClipGroup(c.session, c.group.ownerUserId);
      final latest =
          group?.items.where((i) => i.draftId == item.draftId).firstOrNull;
      if (current == null ||
          latest == null ||
          latest.isAccepted ||
          current.uploadedMedia != null) {
        throw const ClipGroupDraftException(
            'คลิปนี้เคยเริ่มส่งแล้ว ดูผลในรายการโพสต์ก่อนแก้ไข');
      }
      // Captions may have been saved meanwhile; only the clip must match.
      if (current.videoPath != opened.videoPath ||
          current.mediaContentFingerprint != opened.mediaContentFingerprint) {
        throw const ClipGroupDraftException(
            'รายการคลิปเปลี่ยนแล้ว กรุณาเปิดชุดคลิปอีกครั้ง');
      }
      final part = await c.store.saveDraft(clipGroupMemberVideoSaveRequest(
          current,
          videoFile: File(video.path),
          videoName: video.name,
          videoSizeBytes: video.sizeBytes,
          videoWidth: video.width,
          videoHeight: video.height,
          now: widget.now()));
      _guardClipGroup(c.session, c.group.ownerUserId);
      saved = true;
      c.drafts[item.draftId] = part;
      try {
        await _reloadComposerGroup(c);
      } catch (_) {
        // The part itself is saved and already current above.
      }
    } catch (error) {
      if (mounted && identical(c, _clipCaptionComposer)) {
        _updateClipGroupState(() => _errorMessage = error
                is ClipGroupDraftException ||
            error is AuthSessionChangedException
            ? clipGroupErrorText(context, error)
            : isDeviceStorageFull(error)
                ? deviceStorageFullMessage
                : uploaderText(
                    context,
                    'บันทึกคลิปที่ตัดต่อไม่สำเร็จ ตอนนี้ยังใช้คลิปเดิม',
                    'Could not save the edited clip. This part keeps its earlier clip.'));
      }
    } finally {
      if (mounted) {
        _updateClipGroupState(() {
          _isSavingDraft = false;
          if (c.savingPartId == item.draftId) c.savingPartId = null;
          if (saved && identical(c, _clipCaptionComposer)) {
            // The checks made of the old file do not carry over.
            if (c.settings[item.draftId] case final settings?) {
              c.settings[item.draftId] =
                  clipGroupMemberSettingsForNewVideo(settings);
            }
            if (item.platformApiValues
                .contains(SocialPlatform.tiktok.apiValue)) {
              _clearTikTokFreshness();
            }
            if (wasSaved) _savedFormSnapshot = _formSnapshot;
          }
        });
      }
    }
    if (!saved || !mounted || !identical(c, _clipCaptionComposer)) return;
    ScaffoldMessenger.of(context).showSnackBar(postDeeToast(
      key: const ValueKey('uploader-prepared-clip-saved'),
      tone: PostDeeToastTone.success,
      margin: postDeeToastAboveButtonsMargin,
      Text(keepWordsTogether(hadCover
          ? uploaderText(
              context,
              'บันทึกคลิปที่ตัดต่อแล้ว เลือกหน้าปกของตอนนี้ใหม่ในขั้นตรวจทาน',
              "Edited clip saved. Choose this part's cover again on the review step.")
          : uploaderText(
              context, 'บันทึกคลิปที่ตัดต่อแล้ว', 'Edited clip saved'))),
    ));
  }
}
