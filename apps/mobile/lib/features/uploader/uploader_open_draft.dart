part of 'uploader_screen.dart';

/// The answers to "เก็บโพสต์นี้ไว้ไหม?" ([_UploaderOpenDraft._askKeepCurrentPost]).
enum _KeepPostChoice { keepEditing, discard, save }

/// Opening a draft or clip set over the post on screen (2026-12-10 review).
extension _UploaderOpenDraft on _UploaderScreenState {
  /// "เก็บโพสต์นี้ไว้ไหม?" for a post with unsaved changes, asked before the
  /// composer closes and before another draft or clip set replaces the
  /// form. Null when the dialog was dismissed.
  Future<_KeepPostChoice?> _askKeepCurrentPost() =>
      showDialog<_KeepPostChoice>(
          context: context,
          builder: (dialogContext) => AlertDialog(
                key: const ValueKey('uploader-exit-dialog'),
                scrollable:
                    MediaQuery.textScalerOf(dialogContext).scale(14) > 20,
                title: const UploaderText('เก็บโพสต์นี้ไว้ไหม?'),
                content: const UploaderText(
                    'เก็บเป็นฉบับร่างไว้ในเครื่องเพื่อกลับมาแก้ต่อ ยังไม่ส่งไปโซเชียลและไม่ใช้เครดิตโพสต์'),
                actions: [
                  TextButton(
                      key: const ValueKey('uploader-exit-keep-editing'),
                      onPressed: () => Navigator.pop(
                          dialogContext, _KeepPostChoice.keepEditing),
                      child: const UploaderText('แก้ไขต่อ')),
                  TextButton(
                      key: const ValueKey('uploader-exit-discard'),
                      onPressed: () =>
                          Navigator.pop(dialogContext, _KeepPostChoice.discard),
                      child: const UploaderText('ออกโดยไม่บันทึก')),
                  PostDeePressFeedback(
                      child: FilledButton(
                          key: const ValueKey('uploader-exit-save'),
                          onPressed: !_draftStoreAvailable ||
                                  _localFilePathController.text
                                      .trim()
                                      .isEmpty ||
                                  _isGeneratingCaption
                              ? null
                              : () => Navigator.pop(
                                  dialogContext, _KeepPostChoice.save),
                          child: const UploaderText('บันทึกและออก'))),
                ],
              ));

  /// Opening a draft or clip set from the drafts grid replaces the form. A
  /// running AI caption is confirmed first, as it was from the drafts sheet.
  /// A post with unsaved changes then asks "เก็บโพสต์นี้ไว้ไหม?" as closing
  /// the composer does: keep editing stays, save keeps this post as a draft
  /// before the chosen one opens, and leaving without saving drops a draft
  /// that only the background save made, unless it is the one being opened.
  /// The same draft opened again follows the same rule.
  Future<void> _openDraftEntry(ClipGroupDraftListEntry entry) async {
    if (_isAskingToExit) return;
    _isAskingToExit = true;
    var draft = entry.primaryDraft;
    try {
      if (!await _confirmDiscardRunningCaption() || !mounted) return;
      if (_formSnapshot != _savedFormSnapshot) {
        final action = await _askKeepCurrentPost();
        if (!mounted ||
            action == null ||
            action == _KeepPostChoice.keepEditing) {
          return;
        }
        if (action == _KeepPostChoice.discard) {
          await _dropQuietDraftBeforeOpening(entry);
        } else {
          final saved = await _persistCurrentDraft(showSavedMessage: true);
          if (!mounted || saved == null) return;
          // The post just saved, opened again, opens as it was saved now.
          if (!entry.isGroup && saved.id == draft.id) draft = saved;
        }
      }
    } finally {
      _isAskingToExit = false;
    }
    if (!mounted) return;
    if (entry.isGroup) {
      await _openSavedClipGroup(entry.groupId!);
    } else {
      await _restoreDraft(draft);
    }
  }

  /// "ออกโดยไม่บันทึก" before [entry] opens: as when the composer closes
  /// ([_UploaderAutosaveFlow._dropQuietDraftOnLeave]), a draft that exists
  /// only because the app went to the background goes too. The draft being
  /// opened stays, because the seller chose it.
  Future<void> _dropQuietDraftBeforeOpening(
      ClipGroupDraftListEntry entry) async {
    // A quiet save still writing may be the one that creates the draft.
    final running = _autosave.inFlight;
    if (running != null) await running;
    final quiet = _autosave.quietDraft;
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    if (!mounted ||
        quiet == null ||
        quiet.owner != owner ||
        (!entry.isGroup && entry.primaryDraft.id == quiet.id)) {
      return;
    }
    _autosave.quietDraft = null;
    try {
      final store = await _resolveDraftStore();
      await store?.deleteDraft(quiet.id);
      if (!mounted) return;
      setState(() => _drafts =
          _drafts.where((draft) => draft.id != quiet.id).toList());
    } catch (_) {
      // The draft stays in the list, where the seller can delete it.
    }
  }

  /// A clip still being copied in belongs to the post that was on screen, so
  /// it stops instead of landing in the draft or clip set that replaces it.
  void _dropPreparingClip() {
    final pending = _preparingClip;
    if (pending == null) return;
    _preparingClip = null;
    _preparingThumbnailPath = null;
    pending.cancel();
  }
}
