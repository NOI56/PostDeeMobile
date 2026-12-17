part of 'uploader_screen.dart';

// First comment and note to self on the caption step (reminder channels,
// 2026-12-17; reminder_post_texts_card.dart). They are one pair per post,
// kept in the post's PlatformPublishSettings, so a draft saves them, every
// reminder post the draft makes (one post, the per-channel split of a mixed
// choice, each part of a clip set) carries them. Since round 2 the first
// comment also goes to a chosen automatic Instagram or Facebook channel
// whose connection says `firstCommentEnabled`, and since round 3 to TikTok
// (a Direct Post that allows comments), YouTube Shorts (not made for kids)
// and Threads (first_comment_targets.dart); the note stays with reminder
// channels. TikTok and Threads take shorter comments, so a comment longer
// than a chosen channel takes stops the send with that channel's limit. The
// saved-set editor, which edits one part at a time, does not show them: the
// set's caption step writes them to every part at once.

extension _UploaderReminderPostTexts on _UploaderScreenState {
  /// The automatic channels among [platforms] whose connection in the
  /// post's account set says PostDee posts the first comment, before the
  /// post's settings are looked at. A clip set's review applies each part's
  /// own settings to it.
  Set<SocialPlatform> _firstCommentConnectionsOf(
          Iterable<SocialPlatform> platforms) =>
      firstCommentEnabledConnections(
          platforms, (platform) => _connectionDetails[platform]);

  /// The automatic channels among [platforms] that take the first comment:
  /// their connection says PostDee posts it and the post's settings (the
  /// ones the send saves and uses) allow it. Older servers never say so, so
  /// they are never sent one.
  Set<SocialPlatform> _automaticFirstCommentPlatformsOf(
          Iterable<SocialPlatform> platforms) =>
      automaticFirstCommentPlatforms(
          platforms, (platform) => _connectionDetails[platform],
          settings: _platformSettings);

  /// The post's caption checks, then whether the first comment fits the
  /// chosen channels that take it.
  String? _postTextValidationError() =>
      _captionTextValidationError() ?? _firstCommentTooLongError;

  /// The Thai message that stops the send while the first comment is longer
  /// than a chosen channel that takes it allows (TikTok 150, Threads 500);
  /// null while it fits, and in the saved-set editor, which does not show
  /// the comment.
  String? get _firstCommentTooLongError => widget.clipGroupEditor
      ? null
      : firstCommentTooLongMessage(_platformSettings.firstComment,
          _automaticFirstCommentPlatformsOf(_selectedPlatforms));

  /// Records, as a send starts and just before the draft is saved for it,
  /// which chosen automatic channels the send gives the first comment
  /// ([PlatformPublishSettings.firstCommentAutomaticPlatforms]).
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
        automaticPlatforms:
            _automaticFirstCommentPlatformsOf(_selectedPlatforms),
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
      // A shortened comment answers the error that said it was too long.
      if ((_errorMessage == tikTokFirstCommentTooLongMessage ||
              _errorMessage == threadsFirstCommentTooLongMessage) &&
          _firstCommentTooLongError == null) {
        _errorMessage = null;
      }
    });
  }
}
