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

  /// Keeps the caption, channels and time on this device. Channels brought
  /// back but not yet shown keep their saved value until the list arrives.
  void _rememberForm() {
    if (_result != null || _left) return;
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
      scheduledAt: _scheduledAt,
      openSends: _openSends,
      clipBytes: _clipBytes,
    );
  }

  /// Brings back the caption, channels and time an earlier visit left
  /// unfinished (a tab closed by accident), unless the member already started
  /// or the page has its own ("post again", no [bringBack]). Only then it asks
  /// about the sends that visit had no answer to: the answer can take its time.
  Future<void> _restoreForm({required bool bringBack}) async {
    final WebComposerSavedForm? saved;
    try {
      saved = await _formMemory.read();
    } catch (_) {
      return;
    }
    if (saved == null || !mounted) return;
    _openSends = [..._openSends, ...saved.openSends];
    if (bringBack &&
        saved.caption.trim().isNotEmpty &&
        !_busy &&
        _file == null &&
        _caption.text.isEmpty &&
        _selected.isEmpty) {
      // Before the caption, so the save it triggers keeps everything.
      _pendingRestore = saved;
      _restoredWithChannels = false;
      _formerClipBytes = saved.clipBytes;
      _bringBackTime(saved.scheduledAt);
      _caption.text = saved.caption;
      _update(() {
        // Known without asking, so no channel is ticked and sent twice.
        if (_openSends.where(_isAgain).firstOrNull case final send?
            when send.isReminderHalf) {
          _sayArrived(send);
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

  /// The size of this form's clip. While none is chosen, the form still stands
  /// for the clip it had.
  int? get _clipBytes => _fileSize ?? _formerClipBytes;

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
    if (_pressed case final pressed?) return pressed.accountSet;
    final pending = _pendingRestore;
    return pending == null ? _accountSetForRequest : pending.accountSet;
  }

  /// What was to go out later must not go out at once. It moves to the day
  /// the page was opened for, unless that time has passed there. A time that
  /// has passed altogether is not brought back.
  void _bringBackTime(DateTime? at) {
    if (at == null) return;
    final time = [
      if (_requestedDay() case final day?)
        DateTime(day.year, day.month, day.day, at.hour, at.minute),
      at,
    ].where((time) => time.isAfter(widget.now())).firstOrNull;
    if (time == null) return;
    _broughtBackTime = time;
    _scheduled = true;
    _scheduleDate = DateTime(time.year, time.month, time.day);
    _scheduleTime = TimeOfDay.fromDateTime(time);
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
      // An answer nobody can see any more is for the next visit.
      if (!mounted || _left) break;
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

  /// PostDee has [reached] of [send] and not the rest; the page says so above
  /// the caption. A form that is that send once more loses those channels, and
  /// is emptied when it came back for nothing else: not with a time the member
  /// chose since, nor with an AI caption, which costs a credit. The reminder
  /// half keeps the name, so both show as one post; anything else that is left
  /// gets a new one, since the server takes the name of a reminder post only
  /// once.
  void _takeOff(WebComposerOpenSend send, Iterable<WebComposerPostGroup> reached,
      {bool failed = false}) {
    final left = send.without(reached);
    final again = _isAgain(send);
    // Nothing leaves in this press any more.
    _pressed = null;
    _postedSomething = true;
    _update(() {
      _sayArrived(left);
      if (!again) return;
      final sent = {for (final post in reached) ...post.platforms};
      _selected.removeAll(sent);
      _pendingRestore = _pendingRestore
          ?.without({for (final platform in sent) platform.apiValue});
      if (_restoredWithChannels == true) {
        _restoredWithChannels = composerChannelOrder.any(_isTicked);
      }
    });
    _replaceOpenSend(send,
        again && left.isReminderHalf && _sharesChannel(left) ? left : null);
    final at = _scheduledAt;
    if (again &&
        !failed &&
        !_generatingCaption &&
        _aiResult == null &&
        _restoredWithChannels != null &&
        _hasWordsOf(send) &&
        (at == null || at == send.scheduledAt || at == _broughtBackTime) &&
        !composerChannelOrder.any(_isTicked)) {
      _startNewPost();
      _update(_clearTime);
    }
    _rememberForm();
  }

  bool _isTicked(SocialPlatform platform) =>
      (_pressed?.platforms ?? _selected).contains(platform) ||
      (_pendingRestore?.platforms.contains(platform.apiValue) ?? false);

  /// Inside setState: PostDee has what is not in [left] of an earlier send.
  void _sayArrived(WebComposerOpenSend left) => _arrivedSends = {
        ..._arrivedSends,
        left.requestId: {for (final post in left.posts) ...post.platforms},
      };

  /// Why nothing left although Post was pressed: an earlier send turned out
  /// to be there. Said before anything else goes out, so the member never
  /// makes that post a second time.
  String _arrivedText() => _selected.isEmpty
      ? _alreadySentText()
      : _t(
          'โพสต์ครั้งก่อนส่งถึง PostDee แล้ว โพสต์นี้ยังไม่ได้ส่ง กดปุ่มเดิมอีกครั้งเพื่อส่ง',
          'Your last post reached PostDee. This one has not been sent yet. Press the same button again to send it.');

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
  /// sends PostDee has not told about yet. A time the member chose stays.
  void _clearRestoredForm() {
    if (_busy) return;
    _pendingRestore = null;
    _formerClipBytes = null;
    // Set outside setState: the caption listener rebuilds by itself.
    _caption.text = '';
    _update(() {
      _restoredWithChannels = null;
      _selected.clear();
      _channelSetNotice = null;
      _submitError = null;
      _submitErrorOffersCalendar = false;
      if (_broughtBackTime != null && _scheduledAt == _broughtBackTime) {
        _clearTime();
      }
    });
    _rememberForm();
  }

  void _clearTime() {
    _broughtBackTime = null;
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
