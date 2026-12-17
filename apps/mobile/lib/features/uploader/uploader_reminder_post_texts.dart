part of 'uploader_screen.dart';

// First comment and note to self on the caption step (reminder channels,
// 2026-12-17; reminder_post_texts_card.dart). They are one pair per post,
// kept in the post's PlatformPublishSettings, so a draft saves them, every
// reminder post the draft makes (one post, the per-channel split of a mixed
// choice, each part of a clip set) carries them, and automatic channels
// never do. The saved-set editor, which edits one part at a time, does not
// show them: the set's caption step writes them to every part at once.

extension _UploaderReminderPostTexts on _UploaderScreenState {
  /// While the choice holds a reminder channel. Unticking the last one
  /// hides the fields but keeps what was typed.
  bool get _showsReminderPostTexts =>
      !widget.clipGroupEditor &&
      _selectedPlatforms.any((platform) => platform.isReminder);

  Widget _buildReminderPostTexts(BuildContext context) {
    if (!_showsReminderPostTexts) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.spaceMd),
      child: ReminderPostTextsCard(
        key: const ValueKey('uploader-reminder-post-texts'),
        keyPrefix: 'uploader-reminder',
        firstComment: _platformSettings.reminderFirstComment,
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
          reminderFirstComment: firstComment, reminderNote: note);
    });
  }
}
