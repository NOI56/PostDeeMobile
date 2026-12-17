part of 'uploader_screen.dart';

// First comment and note to self on the caption step (reminder channels,
// 2026-12-17; reminder_post_texts_card.dart). They are one pair per post,
// kept in the post's PlatformPublishSettings, so a draft saves them, every
// reminder post the draft makes (one post, the per-channel split of a mixed
// choice, each part of a clip set) carries them. Since round 2 the first
// comment also goes to a chosen automatic Instagram or Facebook channel
// whose connection says `firstCommentEnabled` (first_comment_targets.dart);
// the note stays with reminder channels. The saved-set editor, which edits
// one part at a time, does not show them: the set's caption step writes
// them to every part at once.

extension _UploaderReminderPostTexts on _UploaderScreenState {
  /// The automatic Instagram and Facebook channels among [platforms] whose
  /// connection in the post's account set says PostDee posts the first
  /// comment. Older servers never say so, so they are never sent one.
  Set<SocialPlatform> _automaticFirstCommentPlatformsOf(
          Iterable<SocialPlatform> platforms) =>
      automaticFirstCommentPlatforms(
          platforms, (platform) => _connectionDetails[platform]);

  /// Records, as a send starts and just before the draft is saved for it,
  /// which chosen automatic Instagram and Facebook channels the send gives
  /// the first comment ([PlatformPublishSettings.firstCommentAutomaticPlatforms]).
  /// The send builds its requests from that saved draft, and a later
  /// look-up of the same request (submission recovery, often before the
  /// connections load, or after the account stopped taking comments) reads
  /// the same record, so both carry exactly the same settings. Every send
  /// records again from the connections it was checked with; a request the
  /// server already has replays only when nothing about it changed.
  void _recordFirstCommentPlatformsForSend() {
    _platformSettings = _platformSettings.copyWith(
        firstCommentAutomaticPlatforms:
            _automaticFirstCommentPlatformsOf(_selectedPlatforms));
  }

  /// Which chosen channels take the first comment; null while none does
  /// (and in the saved-set editor). Unticking the last one hides the fields
  /// but keeps what was typed.
  FirstCommentTargets? get _firstCommentTargets => widget.clipGroupEditor
      ? null
      : FirstCommentTargets.of(_selectedPlatforms,
          automatic: _automaticFirstCommentPlatformsOf(_selectedPlatforms));

  Widget _buildReminderPostTexts(BuildContext context) {
    final targets = _firstCommentTargets;
    if (targets == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.spaceMd),
      child: ReminderPostTextsCard(
        key: const ValueKey('uploader-reminder-post-texts'),
        keyPrefix: 'uploader-reminder',
        targets: targets,
        firstComment: _platformSettings.firstComment,
        note: _platformSettings.reminderNote,
        readOnly: _formBusy || _clipCaptionComposer?.sharedLocked == true,
        onFirstCommentChanged: (text) =>
            _editReminderPostTexts(firstComment: text),
        onNoteChanged: (text) => _editReminderPostTexts(note: text),
      ),
    );
  }

  void _editReminderPostTexts({String? firstComment, String? note}) {
    if (_formBusy || _clipCaptionComposer?.sharedLocked == true) return;
    _updateCaptionState(() {
      _clearDraftSavedFeedback();
      _platformSettings = _platformSettings.copyWith(
          firstComment: firstComment, reminderNote: note);
    });
  }
}
