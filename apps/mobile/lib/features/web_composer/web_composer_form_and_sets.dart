part of 'web_composer_screen.dart';

/// The create-post page's batch 2 of the competitor study (2026-12-22): the
/// caption and channels kept on this device for a tab closed by accident
/// ([WebComposerFormMemory]), and the account's saved channel sets
/// ([WebComposerChannelSetsRow]).
extension _WebComposerFormAndSets on _WebComposerScreenState {
  // ------------------------------------------------------------ form memory

  /// Keeps the caption and channels on this device. Channels brought back
  /// but not yet shown keep their saved value until the list arrives.
  void _rememberForm() {
    if (_result != null) return;
    final pending = _pendingRestore;
    _formMemory.save(
      caption: _caption.text,
      platforms: pending?.platforms ??
          [
            for (final platform in composerChannelOrder)
              if (_selected.contains(platform)) platform.apiValue,
          ],
      accountSet: pending != null
          ? pending.accountSet
          : _sets == null
              ? null
              : _postSet?.setNumber,
      openSend: _openSend,
    );
  }

  /// Brings back the caption and channels an earlier visit left unfinished
  /// (a tab closed by accident), unless the member already started. Without
  /// [bringBack] ("post again") it only asks about a send that visit had no
  /// answer to.
  Future<void> _restoreForm({required bool bringBack}) async {
    final WebComposerSavedForm? saved;
    try {
      saved = await _formMemory.read();
    } catch (_) {
      return;
    }
    if (saved == null || !mounted) return;
    var form = saved;
    var halfSent = false;
    if (saved.openSend case final send?) {
      final reached = await _reachedPosts(send, resume: bringBack);
      if (!mounted || _phase != _SubmitPhase.idle) return;
      if (reached.isNotEmpty) {
        halfSent = bringBack && reached.length < send.posts.length;
        form = _afterReaching(saved, send, reached, halfSent: halfSent);
      }
    }
    if (!bringBack ||
        _busy ||
        _file != null ||
        _caption.text.isNotEmpty ||
        _selected.isNotEmpty) {
      return;
    }
    if (form.caption.trim().isEmpty) return;
    // Before the caption, so the save it triggers keeps the channels.
    _pendingRestore = form;
    _caption.text = form.caption;
    _update(() {
      _restoredWithChannels = false;
      if (_connections != null) _applyConnections();
      if (!halfSent) return;
      _submitError = _halfSentText();
      _submitErrorOffersCalendar = true;
    });
  }

  // ------------------------------------------------- a send without an answer

  /// The posts of [send] PostDee has; none while it cannot be asked. To
  /// [resume] the send, this page takes over its names first, so even then
  /// nothing goes out twice: the server refuses a second post under them.
  Future<List<WebComposerPostGroup>> _reachedPosts(WebComposerOpenSend send,
      {required bool resume}) async {
    if (resume && _phase == _SubmitPhase.idle) {
      _requestId = send.requestId;
      _openSend = send;
    }
    final Object gateway = widget.gateway;
    if (gateway is! WebComposerSendLookup) return const [];
    try {
      final found = await Future.wait([
        for (final post in send.posts) gateway.hasPost(post.requestId),
      ]).timeout(const Duration(seconds: 10));
      return [
        for (final (index, post) in send.posts.indexed)
          if (found[index]) post,
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Says that [reached] arrived and returns what of [saved] is still to be
  /// sent: the reminder channels of a [halfSent] send, or a caption changed
  /// since. Nothing else of it is brought back.
  WebComposerSavedForm _afterReaching(WebComposerSavedForm saved,
      WebComposerOpenSend send, List<WebComposerPostGroup> reached,
      {required bool halfSent}) {
    _postedSomething = true;
    _update(() {
      if (halfSent) {
        _openSend = send.withoutAutomatic();
        return;
      }
      _lastPostReached = true;
      _startNewSend();
    });
    _rememberForm();
    final sent = {
      for (final post in reached)
        for (final platform in post.platforms) platform.apiValue,
    };
    return WebComposerSavedForm(
      caption: halfSent || saved.caption != send.caption ? saved.caption : '',
      platforms: [
        for (final platform in saved.platforms)
          if (!halfSent || !sent.contains(platform)) platform,
      ],
      accountSet: saved.accountSet,
    );
  }

  /// What is written from now on is a post of its own.
  void _startNewSend() {
    _requestId = _WebComposerScreenState._newRequestId();
    _openSend = null;
  }

  /// Inside setState, once the channel list is known: the saved account set
  /// when the page was not opened for one, then each saved channel that can
  /// post there. A channel no longer connected stays off.
  void _restoreChannels(WebComposerSavedForm saved) {
    final sets = _sets;
    final number = saved.accountSet;
    if (sets != null &&
        number != null &&
        widget.initialAccountSet == null &&
        number != _postSet?.setNumber) {
      for (final set in sets.activeSets) {
        if (set.setNumber == number && set.hasAccounts) {
          _chosenAccountSet =
              number == sets.primarySet?.setNumber ? null : number;
        }
      }
    }
    if ((sets == null ? null : _postSet?.setNumber) != number) return;
    for (final platform in composerChannelOrder) {
      if (saved.platforms.contains(platform.apiValue) &&
          _connectionFor(platform)?.usable == true) {
        _selected.add(platform);
      }
    }
    if (_selected.isNotEmpty && _restoredWithChannels != null) {
      _restoredWithChannels = true;
    }
  }

  /// "ล้าง": an empty caption and no channels, and nothing kept.
  void _clearRestoredForm() {
    if (_busy) return;
    _pendingRestore = null;
    _startNewSend();
    _formMemory.clear();
    // Set outside setState: the caption listener rebuilds by itself.
    _caption.text = '';
    _update(() {
      _restoredWithChannels = null;
      _selected.clear();
      _channelSetNotice = null;
      _submitError = null;
      _submitErrorOffersCalendar = false;
    });
  }

  // ------------------------------------------------------ saved channel sets

  /// Reads the account's saved channel sets once. A gateway that cannot, or
  /// a failed read, shows no row; the channel list works without it.
  Future<void> _loadChannelPresets() async {
    final Object gateway = widget.gateway;
    if (gateway is! WebComposerChannelPresetSource) return;
    final session = PostDeeAuthSessionStore.instance.captureSession();
    try {
      final result = await gateway.loadChannelPresets();
      if (!mounted || !session.isCurrent) return;
      _update(() => _channelPresets = result.presets);
    } catch (_) {
      // No row.
    }
  }

  /// What [preset] chooses now, by the phone's rules: the account set that
  /// holds its saved accounts, and its channels that can post there.
  ChannelPresetPlan _channelSetPlan(ChannelPresetResult preset) {
    final sets = _sets;
    return planChannelPreset(
      preset,
      current: webComposerPresetAccounts(
          sets == null ? null : _postSet?.setNumber, _postConnections),
      activeSets: [
        if (sets != null)
          for (final set in sets.activeSets)
            if (set.hasAccounts)
              webComposerPresetAccounts(set.setNumber, set.connections),
      ],
      planLocked: {
        for (final platform in channelPresetPlatforms)
          if (_planLocked(platform)) platform,
      },
    );
  }

  bool _channelChoosable(SocialPlatform platform) =>
      _connectionFor(platform)?.usable == true &&
      _durationProblem(platform) == null;

  /// The set whose channels are exactly the ones chosen now, drawn as chosen.
  String? get _matchingChannelSetId {
    if (_selected.isEmpty) return null;
    final setNumber = _sets == null ? null : _postSet?.setNumber;
    for (final preset in _channelPresets) {
      final plan = _channelSetPlan(preset);
      if (plan.setNumber == setNumber &&
          webComposerChannelSetMatches(plan, _selected,
              choosable: _channelChoosable)) {
        return preset.id;
      }
    }
    return null;
  }

  /// Chooses exactly [preset]'s channels, in the account set its saved
  /// accounts belong to (the member's tap replaces "post again"'s set, as
  /// choosing an account does). A channel the clip does not fit stays off
  /// and its row says why; one that cannot be chosen is named once, quietly.
  void _applyChannelSet(ChannelPresetResult preset) {
    if (_busy || _unavailableRequiredAccountSet != null) return;
    final plan = _channelSetPlan(preset);
    final sets = _sets;
    final number = plan.setNumber;
    _update(() {
      if (sets != null && number != null && number != _postSet?.setNumber) {
        _requiredAccountSet = null;
        _chosenAccountSet =
            number == sets.primarySet?.setNumber ? null : number;
        _tikTokSavedBinding = null;
      }
      _selected
        ..clear()
        ..addAll(plan.platforms
            .where((platform) => _connectionFor(platform)?.usable == true));
      _applyConnections();
      _submitError = null;
      _submitErrorOffersCalendar = false;
      _channelSetNotice =
          webComposerChannelSetSkippedText(context, preset.name, plan);
      _channelSetNoticeSelection = {..._selected};
    });
    _rememberForm();
  }

  /// The line about [_applyChannelSet]'s left-out channels, while the post
  /// still has the channels that set chose.
  String? get _visibleChannelSetNotice {
    final notice = _channelSetNotice;
    if (notice == null ||
        _channelSetNoticeSelection.length != _selected.length ||
        !_channelSetNoticeSelection.containsAll(_selected)) {
      return null;
    }
    return notice;
  }
}
