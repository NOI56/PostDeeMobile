part of 'web_composer_screen.dart';

/// What PostDee told about the sends without an answer: some of them did
/// arrive, or it cannot say about one this form may repeat.
typedef _OpenSendsAnswer = ({bool arrived, bool unsure});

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
      openSends: _openSends,
      clipBytes: _clipBytes,
    );
  }

  /// Brings back the caption and channels an earlier visit left unfinished
  /// (a tab closed by accident), unless the member already started or the
  /// page has its own ("post again", no [bringBack]). Only then it asks about
  /// the sends that visit had no answer to: the answer can take its time.
  Future<void> _restoreForm({required bool bringBack}) async {
    final WebComposerSavedForm? saved;
    try {
      saved = await _formMemory.read();
    } catch (_) {
      return;
    }
    if (saved == null || !mounted) return;
    _openSends = saved.openSends;
    if (bringBack &&
        saved.caption.trim().isNotEmpty &&
        !_busy &&
        _file == null &&
        _caption.text.isEmpty &&
        _selected.isEmpty) {
      // Before the caption, so the save it triggers keeps everything.
      _pendingRestore = saved;
      _restoredWithChannels = false;
      _restoredClipBytes = saved.clipBytes;
      _caption.text = saved.caption;
      _update(() {
        if (_openSends.where(_isAgain).firstOrNull case final send?) {
          _bringBackTime(send.scheduledAt);
          // Known without asking, so no channel is ticked and sent twice.
          if (send.isReminderHalf) _sayWhatIsLeft(send);
        }
        if (_connections != null) _applyConnections();
      });
    }
    await _askAboutOpenSends();
  }

  // ------------------------------------------------- sends without an answer

  // PostDee is asked about each of them when the page opens and, unless Post
  // only tries the same again, before anything leaves:
  // - it has the post: the page says so, and nothing leaves in that press;
  // - it does not: the post goes out;
  // - it cannot say: what may be the same post waits, and any other one goes
  //   out while the send stays known.

  /// The size of this form's clip. Until one is chosen, a form that came back
  /// still stands for the clip it had.
  int? get _clipBytes =>
      _fileSize ?? (_restoredWithChannels == null ? null : _restoredClipBytes);

  /// Whether the form is [send] once more: the same clip for the same
  /// accounts, whatever the words are now.
  bool _isAgain(WebComposerOpenSend send) =>
      send.accountSet == _formAccountSet && send.clipBytes == _clipBytes;

  bool _hasWordsOf(WebComposerOpenSend send) =>
      _caption.text.trim() == send.caption.trim();

  bool _sharesChannel(WebComposerOpenSend send) =>
      send.posts.any((post) => post.platforms.any(_isTicked));

  /// Whether this form puts the clip of [send] on one of its channels again.
  bool _wouldRepeat(WebComposerOpenSend send) =>
      _isAgain(send) && _sharesChannel(send);

  /// The same words count here too: a phone's browser may convert a video
  /// anew each time it is chosen, and then its size differs.
  bool _mayRepeat(WebComposerOpenSend send) =>
      _wouldRepeat(send) ||
      (send.accountSet == _formAccountSet &&
          _sharesChannel(send) &&
          send.caption.trim().isNotEmpty &&
          _hasWordsOf(send));

  /// Whether Post only tries [send] again, perhaps with a channel of the
  /// other kind added. The server answers what it has of it once more.
  bool _isUnchanged(WebComposerOpenSend send) {
    if (!_isAgain(send) ||
        !_hasWordsOf(send) ||
        _scheduledAt != send.scheduledAt) {
      return false;
    }
    final posts = {
      for (final post in _postsNamed(send.requestId, send.acceptedParts))
        post.requestId: post.platforms,
    };
    return send.posts
        .every((post) => listEquals(posts[post.requestId], post.platforms));
  }

  /// This form's posts under one name. Reminder channels chosen with
  /// automatic ones go as two posts.
  List<WebComposerPostGroup> _postsNamed(String requestId, int acceptedParts) =>
      webComposerPostGroups(
          requestId: requestId,
          platforms: _chosenPlatforms,
          isReminder: (platform) => platform.isReminder,
          acceptedParts: acceptedParts);

  /// The account set this form posts to, also while its channels wait for
  /// the channel list.
  int? get _formAccountSet {
    final pending = _pendingRestore;
    return pending == null ? _accountSetForRequest : pending.accountSet;
  }

  /// The rest of a scheduled post must not go out at once. A time that has
  /// passed is not brought back.
  void _bringBackTime(DateTime? at) {
    if (at == null || !at.isAfter(widget.now())) return;
    _timeCameBack = true;
    _scheduled = true;
    _scheduleDate = DateTime(at.year, at.month, at.day);
    _scheduleTime = TimeOfDay.fromDateTime(at);
  }

  /// Asks PostDee, once at a time, what became of the sends without an answer
  /// and takes what arrived off the page.
  Future<_OpenSendsAnswer> _askAboutOpenSends() =>
      _asking ??= _settleOpenSends().whenComplete(() {
        _asking = null;
      });

  Future<_OpenSendsAnswer> _settleOpenSends() async {
    final sends = [
      for (final send in _openSends)
        if (send.earlierVisit || !_isUnchanged(send)) send,
    ];
    final answers = await Future.wait(sends.map(_reachedPosts));
    var arrived = false;
    var unsure = false;
    for (final (index, send) in sends.indexed) {
      if (!mounted) break;
      final reached = answers[index];
      if (reached == null) {
        unsure = unsure || _mayRepeat(send);
      } else if (reached.isNotEmpty) {
        arrived = true;
        _takeOff(send, reached);
      } else if (_phase != _SubmitPhase.idle && !_wouldRepeat(send)) {
        // It never arrived, and another post is about to leave.
        _replaceOpenSend(send, null);
      }
    }
    return (arrived: arrived, unsure: unsure);
  }

  /// The posts of [send] PostDee has; null while it cannot say.
  Future<List<WebComposerPostGroup>?> _reachedPosts(
      WebComposerOpenSend send) async {
    final Object gateway = widget.gateway;
    // Nothing to wait for: the server still takes a name only once.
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
      return null;
    }
  }

  /// The posts PostDee already had when it refused the one after [accepted]
  /// as sent before. It has them as they were sent then, by [before].
  Future<List<WebComposerPostGroup>> _postsSentBefore(
      List<WebComposerPostGroup> accepted,
      {required WebComposerOpenSend send,
      required WebComposerOpenSend? before}) async {
    final names = {
      send.posts[accepted.length].requestId,
      for (final post in await _reachedPosts(send) ?? const []) post.requestId,
    }..removeAll([for (final post in accepted) post.requestId]);
    return [
      for (final post in [...?before?.posts, ...send.posts])
        if (names.remove(post.requestId)) post,
    ];
  }

  void _replaceOpenSend(WebComposerOpenSend send, WebComposerOpenSend? next) {
    _openSends = [
      for (final other in _openSends)
        if (!identical(other, send)) other else if (next != null) next,
    ];
  }

  /// PostDee has [reached] of [send] and not the rest. A form that is that
  /// send once more loses those channels, and is emptied when it came back for
  /// nothing else. The reminder half keeps the name, so both show as one post;
  /// anything else that is left gets a new one, since the server takes the
  /// name of a reminder post only once. Any other form stays as it is, and the
  /// page says what became of the send.
  void _takeOff(
      WebComposerOpenSend send, Iterable<WebComposerPostGroup> reached) {
    final left = send.without(reached);
    final again = _isAgain(send);
    final keepsName = again && left.isReminderHalf && _sharesChannel(left);
    _postedSomething = true;
    _replaceOpenSend(send, keepsName ? left : null);
    _update(() {
      if (again) {
        final sent = {for (final post in reached) ...post.platforms};
        _selected.removeAll(sent);
        _pendingRestore = _pendingRestore
            ?.without({for (final platform in sent) platform.apiValue});
        _submitError = null;
        _submitErrorOffersCalendar = false;
      }
      _sayWhatIsLeft(left);
    });
    if (again && _ticked.isEmpty) {
      if (_restoredWithChannels != null && _hasWordsOf(send)) {
        _clearForm(withTime: true);
      } else if (_timeCameBack) {
        _update(_clearTime);
      }
    }
    _rememberForm();
  }

  Iterable<SocialPlatform> get _ticked =>
      composerChannelOrder.where(_isTicked);

  bool _isTicked(SocialPlatform platform) =>
      _selected.contains(platform) ||
      (_pendingRestore?.platforms.contains(platform.apiValue) ?? false);

  /// Inside setState: PostDee has what is not in [left] of an earlier send.
  /// Says how to send the reminder half when only that is ticked, else names
  /// the channels it did not reach above the caption.
  void _sayWhatIsLeft(WebComposerOpenSend left) {
    _arrivedSends = {..._arrivedSends}..remove(left.requestId);
    if (_isRestOf(left)) {
      _submitError = _halfSentText();
      _submitErrorOffersCalendar = true;
    } else {
      _arrivedSends[left.requestId] = {
        for (final post in left.posts) ...post.platforms,
      };
    }
  }

  /// Whether the form is the reminder half of [send] and nothing else.
  bool _isRestOf(WebComposerOpenSend send) =>
      send.isReminderHalf &&
      _wouldRepeat(send) &&
      _ticked.every((platform) =>
          send.posts.any((post) => post.platforms.contains(platform)));

  /// Why nothing left although Post was pressed: an earlier send turned out
  /// to be there. Said before anything else goes out, so the member never
  /// makes that post a second time.
  String _arrivedText() {
    if (_selected.isEmpty) return _alreadySentText();
    return _openSends.any(_isRestOf)
        ? _halfSentText()
        : _t(
            'โพสต์ครั้งก่อนส่งถึง PostDee แล้ว โพสต์นี้ยังไม่ได้ส่ง กดปุ่มเดิมอีกครั้งเพื่อส่ง',
            'Your last post reached PostDee. This one has not been sent yet. Press the same button again to send it.');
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

  /// "ล้าง": an empty caption and no channels, and nothing kept but the
  /// sends PostDee has not told about yet.
  void _clearRestoredForm() {
    if (_busy) return;
    _clearForm(withTime: _timeCameBack);
    _rememberForm();
  }

  void _clearForm({required bool withTime}) {
    _pendingRestore = null;
    // Set outside setState: the caption listener rebuilds by itself.
    _caption.text = '';
    _update(() {
      _restoredWithChannels = null;
      _selected.clear();
      _channelSetNotice = null;
      _submitError = null;
      _submitErrorOffersCalendar = false;
      if (withTime) _clearTime();
    });
  }

  void _clearTime() {
    _timeCameBack = false;
    _scheduled = false;
    _scheduleDate = _requestedDay();
    _scheduleTime = null;
    _scheduleError = null;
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
