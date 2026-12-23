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
      openSend: _openSend ?? _earlierSend,
    );
  }

  /// Brings back the caption and channels an earlier visit left unfinished
  /// (a tab closed by accident), unless the member already started or the
  /// page has its own ("post again", no [bringBack]). Only then it asks about
  /// a send that visit had no answer to: the answer can take its time.
  Future<void> _restoreForm({required bool bringBack}) async {
    final WebComposerSavedForm? saved;
    try {
      saved = await _formMemory.read();
    } catch (_) {
      return;
    }
    if (saved == null || !mounted) return;
    final send = _earlierSend = saved.openSend;
    if (bringBack &&
        saved.caption.trim().isNotEmpty &&
        !_busy &&
        _file == null &&
        _caption.text.isEmpty &&
        _selected.isEmpty) {
      // The same words as were sent: this form is that send.
      if (send != null && send.caption == saved.caption) {
        _resume(send);
        _bringBackTime(send.scheduledAt);
      }
      // Before the caption, so the save it triggers keeps the channels.
      _pendingRestore = saved;
      _caption.text = saved.caption;
      _update(() {
        _restoredWithChannels = false;
        if (_connections != null) _applyConnections();
        // Known without asking, so no channel is ticked and sent twice.
        if ((_openSend?.acceptedParts ?? 0) > 0) _sayHalfSent(true);
      });
    }
    if (send != null) await _askAboutEarlierSend();
  }

  // ------------------------------------------------- a send without an answer

  bool _says(String caption) => _caption.text.trim() == caption.trim();

  /// The form is [send] again and keeps its name, which the server takes only
  /// once, so nothing goes out twice.
  void _resume(WebComposerOpenSend send) {
    _requestId = send.requestId;
    _openSend = send;
  }

  /// The rest of a scheduled post must not go out at once. A time that has
  /// passed is not brought back.
  void _bringBackTime(DateTime? at) {
    if (at == null || !at.isAfter(widget.now())) return;
    _scheduled = true;
    _scheduleDate = DateTime(at.year, at.month, at.day);
    _scheduleTime = TimeOfDay.fromDateTime(at);
  }

  /// Whether the post about to leave is an earlier visit's send that arrived;
  /// the page then says so and sends nothing. PostDee is asked again when it
  /// could not say before. While it cannot, the post leaves as that send.
  Future<bool> _earlierSendArrived() async {
    final open = _openSend;
    // Other words since it was brought back, or since its automatic channels
    // were sent: a post of its own.
    if (open != null &&
        !_says(open.caption) &&
        (open.earlierVisit || (open.acceptedParts > 0 && open.onlyReminders))) {
      _startNewSend();
    }
    final send = _earlierSend;
    if (send == null || !_says(send.caption)) return false;
    if (await _askAboutEarlierSend()) return true;
    if (identical(_earlierSend, send)) _resume(send);
    return false;
  }

  /// Asks PostDee, once at a time, what became of [_earlierSend] and takes
  /// what arrived off the page. True when some of it did.
  Future<bool> _askAboutEarlierSend() =>
      _asking ??= _settleEarlierSend().whenComplete(() {
        _asking = null;
      });

  Future<bool> _settleEarlierSend() async {
    final send = _earlierSend;
    if (send == null) return false;
    final reached = await _reachedPosts(send);
    if (!mounted || reached == null || !identical(_earlierSend, send)) {
      return false;
    }
    _takeOff(send, reached);
    return reached.isNotEmpty;
  }

  /// The posts of [send] PostDee has; null while it cannot say.
  Future<List<WebComposerPostGroup>?> _reachedPosts(
      WebComposerOpenSend send) async {
    final Object gateway = widget.gateway;
    if (gateway is! WebComposerSendLookup) return null;
    try {
      final found = await Future.wait([
        for (final post in send.posts) gateway.hasPost(post.requestId),
      ]).timeout(const Duration(seconds: 10));
      return [
        for (final (index, post) in send.posts.indexed)
          if (found[index]) post,
      ];
    } catch (_) {
      return null;
    }
  }

  /// PostDee has [reached] of [send] and not the rest. A form that is still
  /// that send keeps what is left of it, or channels ticked since, and is
  /// emptied when nothing is. Any other form is a post of its own: the page
  /// only says what became of the send.
  void _takeOff(WebComposerOpenSend send, List<WebComposerPostGroup> reached) {
    _earlierSend = null;
    final left = send.without(reached);
    final sent = {for (final post in reached) ...post.platforms};
    if (sent.isNotEmpty) _postedSomething = true;
    final resumed = _requestId == send.requestId && _says(send.caption);
    final halfSent =
        resumed && left.posts.isNotEmpty && left.acceptedParts > 0;
    _update(() {
      if (sent.isNotEmpty && !halfSent) {
        _lastPostMissing = [for (final post in left.posts) ...post.platforms];
      }
      if (!resumed) return;
      _openSend = left;
      if (sent.isEmpty) return;
      _selected.removeAll(sent);
      _pendingRestore = _pendingRestore
          ?.without({for (final platform in sent) platform.apiValue});
      _sayHalfSent(halfSent);
    });
    if (resumed &&
        left.posts.isEmpty &&
        _selected.isEmpty &&
        (_pendingRestore?.platforms.isEmpty ?? true)) {
      _clearForm();
    } else if (!resumed || left.posts.isEmpty) {
      _startNewSend();
    }
    _rememberForm();
  }

  void _sayHalfSent(bool halfSent) {
    _submitError = halfSent ? _halfSentText() : null;
    _submitErrorOffersCalendar = halfSent;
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

  /// "ล้าง": an empty caption and no channels, and nothing kept but a send
  /// PostDee has not told about yet.
  void _clearRestoredForm() {
    if (_busy) return;
    _clearForm();
    _rememberForm();
  }

  void _clearForm() {
    final timeCameBack =
        _openSend?.earlierVisit == true && _openSend?.scheduledAt != null;
    _pendingRestore = null;
    _startNewSend();
    // Set outside setState: the caption listener rebuilds by itself.
    _caption.text = '';
    _update(() {
      _restoredWithChannels = null;
      _selected.clear();
      _channelSetNotice = null;
      _submitError = null;
      _submitErrorOffersCalendar = false;
      if (!timeCameBack) return;
      _scheduled = false;
      _scheduleDate = _requestedDay();
      _scheduleTime = null;
      _scheduleError = null;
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
