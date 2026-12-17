part of 'uploader_screen.dart';

/// Account sets ("บัญชี 1", "บัญชี 2" ...): each set holds at most one account
/// per channel, and one post goes to exactly one set. While the API sends no
/// sets, or keeps one set per member, everything here is inert and the
/// channel step behaves as it did before account sets existed.
extension _UploaderAccountSets on _UploaderScreenState {
  SocialConnectionList? get _accountSets =>
      socialAccountSetsOf(_loadedConnections);

  /// Sets this member may post to now, the primary first; empty while account
  /// sets are off.
  List<SocialAccountSet> get _activeAccountSets =>
      _accountSets?.activeSets ?? const [];

  /// The set this post goes to. A reopened draft or clip set goes only to
  /// the set it was saved with ([_requiredAccountSet]), and to none while
  /// that set cannot post; otherwise the chosen active set, else the primary
  /// set. Null while account sets are off.
  SocialAccountSet? get _postAccountSet {
    final required = _requiredAccountSet;
    if (required == null) {
      return _activeAccountSetIn(_accountSets, _chosenAccountSet);
    }
    return _activeAccountSets
        .where((set) => set.setNumber == required)
        .firstOrNull;
  }

  /// The post's `accountSet` field. Null while account sets are off, so the
  /// request stays exactly as before. A remembered set that cannot post is
  /// still sent, so the server refuses it instead of using the primary set.
  int? get _accountSetForRequest => _accountSets == null
      ? null
      : _requiredAccountSet ?? _postAccountSet?.setNumber;

  /// The set a saved draft or clip set remembers; null when nothing was
  /// chosen while account sets are off.
  int? get _accountSetForDraft =>
      _requiredAccountSet ?? _postAccountSet?.setNumber ?? _chosenAccountSet;

  /// The member editor of a clip set part posts to its set's account set.
  int? get _initialRequiredAccountSet =>
      widget.clipGroupEditor ? widget.clipGroupAccountSet : null;

  /// "Post again" goes to the earlier post's set, remembered like a draft's:
  /// while that set cannot post, sending waits for the member to choose
  /// again instead of reaching the primary set's channels (review
  /// 2026-12-10). Runs once from initState, before connections load.
  void _rememberPostAgainAccountSet() {
    if (!widget.initialAccountSetRequired) return;
    _requiredAccountSet = widget.initialAccountSet;
  }

  /// After the PostDee account changed: no draft is open any more.
  void _resetAccountSetChoice() {
    _chosenAccountSet = widget.clipGroupAccountSet;
    _requiredAccountSet = _initialRequiredAccountSet;
  }

  /// A single draft posts to the set it was saved with. Clip set parts
  /// follow their clip set instead ([_adoptClipGroupAccountSet]), and older
  /// drafts without a set post through the current choice, as before. Call
  /// inside setState, before the draft's channels are read from
  /// [_connectedPlatforms].
  void _restoreDraftAccountSet(PublishDraft draft) {
    if (widget.clipGroupEditor || draft.clipGroupId != null) return;
    _requiredAccountSet = draft.accountSet;
    _applyLoadedConnections();
  }

  /// Every part of [group] posts to the set the clip set was saved with,
  /// also after it is reopened or resumed. Clip sets saved before sets were
  /// remembered post through the current choice. Call inside setState.
  void _adoptClipGroupAccountSet(ClipGroupDraft group) {
    _requiredAccountSet = group.accountSet;
    _applyLoadedConnections();
  }

  /// Whether this post's set is fixed: a clip set part, or a clip set that
  /// already started sending.
  bool get _accountSetLocked =>
      widget.clipGroupEditor || _clipCaptionComposer?.sharedLocked == true;

  /// The remembered set's number while it cannot post: removed, beyond the
  /// plan, or not active. Null while account sets are off.
  int? get _unavailableRequiredAccountSet =>
      _accountSets != null && _postAccountSet == null
          ? _requiredAccountSet
          : null;

  /// Why this post cannot be sent while its remembered set cannot post. The
  /// text never names the set, so it reads the same in every language; the
  /// account card names it ([_accountSetUnavailableMessage]).
  String? get _accountSetIssue => _unavailableRequiredAccountSet == null
      ? null
      : _accountSetLocked
          ? clipGroupAccountSetIssueMessage
          : accountSetInvalidMessage;

  /// The account card's line naming the remembered set that cannot post.
  String? _accountSetUnavailableMessage(BuildContext context) {
    final number = _unavailableRequiredAccountSet;
    if (number == null) return null;
    final set = _accountSets?.setNumbered(number);
    return accountSetUnavailableText(
        context,
        set == null
            ? socialAccountSetDefaultLabel(context, number)
            : socialAccountSetLabel(context, set),
        canChoose: !_accountSetLocked);
  }

  /// Stops a clip set before anything is sent while its set cannot post.
  /// Call after [_loadConnections].
  void _requireClipGroupAccountSet() {
    final number = _unavailableRequiredAccountSet;
    if (number == null) return;
    throw ClipGroupAccountSetUnavailableException(number,
        setName: _accountSets?.setNumbered(number)?.name);
  }

  /// The first reason the selected channels cannot be posted to now.
  String? get _selectedReadinessIssue {
    // First: a remembered set that cannot post may leave no channel chosen.
    if (_accountSetIssue case final issue?) return issue;
    if (_selectedPlatforms.isEmpty) return null;
    // Reminder channels with automatic ones that cannot be split here.
    if (_reminderMixBlocked) return reminderMixedSendMessage;
    if (_channelReadinessError != null) return _channelReadinessError;
    if (!_channelReadinessSupported) return null;
    // A reminder kind has no posting check: the member posts it by hand.
    for (final platform in _selectedPlatforms.where((p) => !p.isReminder)) {
      final readiness = _channelReadiness[platform];
      if (readiness == null || readiness.blocksPublishing) {
        return '${publishReviewPlatformLabel(platform)}: '
            '${_channelReadinessLabel(readiness)}';
      }
    }
    return null;
  }

  bool get _postsToNonPrimaryAccountSet {
    final set = _postAccountSet;
    return set != null && set.setNumber != _accountSets?.primarySet?.setNumber;
  }

  /// The TikTok account to read publishing options for, when the post goes
  /// to a set other than the primary one; null keeps the original request.
  String? get _tikTokAccountSetConnectionId => _postsToNonPrimaryAccountSet
      ? _connectionDetails[SocialPlatform.tiktok]?.connectionId
      : null;

  /// The picker appears only when more than one set may post.
  bool get _showsAccountSetSelector => _activeAccountSets.length > 1;

  bool get _accountSetChoiceEnabled =>
      !widget.clipGroupEditor &&
      !_formBusy &&
      !_isLoadingConnections &&
      _clipCaptionComposer?.sharedLocked != true;

  static SocialAccountSet? _activeAccountSetIn(
      SocialConnectionList? sets, int? chosen) {
    if (sets == null) return null;
    if (chosen != null) {
      for (final set in sets.activeSets) {
        if (set.setNumber == chosen) return set;
      }
    }
    return sets.primarySet;
  }

  /// The readiness entries of the set this post goes to. An answer without
  /// sets keeps its legacy (primary set) entries, so a changed account is
  /// still caught by the connection checks.
  List<SocialPublishingConnectionReadiness> _readinessForPostSet(
      List<SocialPublishingConnectionReadiness> raw) {
    final set = _postAccountSet;
    if (set == null || raw is! SocialPublishingReadinessList) return raw;
    return raw.forSet(set.setNumber) ?? raw;
  }

  /// Rebuilds the channel state from the last connections and readiness
  /// answers for the set this post goes to. Call inside setState.
  void _applyLoadedConnections() {
    final sets = _accountSets;
    final chosen = _activeAccountSetIn(sets, _chosenAccountSet);
    // A chosen set that is gone or locked falls back to the primary set. A
    // remembered set never does: _postAccountSet is then null, the channels
    // below are the primary set's and sending waits for a new choice.
    _chosenAccountSet = chosen != null &&
            chosen.setNumber != sets?.primarySet?.setNumber
        ? chosen.setNumber
        : null;
    final postSet = _postAccountSet;
    final List<SocialConnectionResult> results =
        postSet?.connections ?? _loadedConnections;
    final loadedReadiness = _loadedReadiness;
    final readiness =
        loadedReadiness == null ? null : _readinessForPostSet(loadedReadiness);
    final connectAgain = _platformsToConnectAgainIn(results, readiness);

    // A platform the plan does not include is never offered, even when an
    // account is still connected (see uploader_plan_lock.dart), and neither
    // is an account that must be connected again (uploader_channel_reconnect).
    bool offered(SocialConnectionResult result) =>
        result.connected &&
        !result.planLocked &&
        !connectAgain.contains(_platformFromApiValue(result.platform));
    final connected = results
        .where(offered)
        .map((result) => _platformFromApiValue(result.platform))
        .whereType<SocialPlatform>()
        .toSet();
    final connectionDetails = <SocialPlatform, SocialConnectionResult>{};
    for (final result in results.where(offered)) {
      final platform = _platformFromApiValue(result.platform);
      if (platform != null) connectionDetails[platform] = result;
    }

    var readinessError = _readinessLoadError;
    for (final value in readiness ?? <SocialPublishingConnectionReadiness>[]) {
      final platform = _platformFromApiValue(value.platform);
      final connection = connectionDetails[platform];
      // A reminder kind has no posting check (the member posts it by hand),
      // as in the check before sending.
      if (connection == null || platform!.isReminder) continue;
      if ((value.connectionId != null &&
              connection.connectionId != null &&
              value.connectionId != connection.connectionId) ||
          (connection.connectionRevision != null &&
              value.connectionRevision != connection.connectionRevision)) {
        readinessError =
            'บัญชี ${publishReviewPlatformLabel(platform)} เปลี่ยนแล้ว '
            'กรุณารีเฟรชช่องทางและตรวจทานใหม่';
        break;
      }
    }

    final previousTikTokBinding = _tikTokConnectionBinding();
    final desiredPlatforms = {
      ..._selectedPlatforms,
      ..._draftUnavailablePlatforms,
    };
    _connectedPlatforms
      ..clear()
      ..addAll(connected);
    _connectionDetails
      ..clear()
      ..addAll(connectionDetails);
    _channelReadinessSupported = readiness != null;
    _channelReadinessError = readinessError;
    _channelReadiness.clear();
    for (final value in readiness ?? <SocialPublishingConnectionReadiness>[]) {
      final platform = _platformFromApiValue(value.platform);
      if (platform != null) _channelReadiness[platform] = value;
    }
    _selectedPlatforms
      ..clear()
      ..addAll(desiredPlatforms.where(_connectedPlatforms.contains));
    _draftUnavailablePlatforms
      ..clear()
      ..addAll(
        desiredPlatforms.where(
          (platform) => !_connectedPlatforms.contains(platform),
        ),
      );
    if (previousTikTokBinding != _tikTokConnectionBinding()) {
      _clearTikTokFreshness();
    }
  }

  /// Sends this post to account set [setNumber] instead. Channels that set has
  /// not connected are taken off the post, and TikTok's options are read
  /// again for that set's TikTok account.
  void _chooseAccountSet(int setNumber) {
    if (!_accountSetChoiceEnabled) return;
    final sets = _accountSets;
    final next = _activeAccountSetIn(sets, setNumber);
    if (sets == null ||
        next == null ||
        next.setNumber != setNumber ||
        setNumber == _accountSetForRequest) {
      return;
    }
    final connectAgain = _platformsToConnectAgainInSet(next);
    final available = {
      for (final connection in next.connections)
        if (connection.connected) _platformFromApiValue(connection.platform),
    }.difference(connectAgain);
    _updateAccountSetState(() {
      // The member's own choice replaces a remembered set.
      _requiredAccountSet = null;
      _chosenAccountSet =
          setNumber == sets.primarySet?.setNumber ? null : setNumber;
      _selectedPlatforms.removeWhere((platform) => !available.contains(platform));
      _applyLoadedConnections();
      _clearTikTokFreshness();
      _clearTikTokDurationLimit();
    });
    if (_clipCaptionComposer != null) _composerRemoveUnavailablePlatforms();
    unawaited(_loadTikTokDurationLimit());
    // The chosen channels now post from this set's accounts.
    _readyChosenChannels(_selectedPlatforms.toList(), tell: false);
  }

  /// The "post to which account" control for the channels step, or null
  /// when only one set may post and no remembered set needs a new choice.
  Widget? _buildAccountSetSelector(BuildContext context) {
    final unavailable = _accountSetUnavailableMessage(context);
    if (!_showsAccountSetSelector && unavailable == null) return null;
    return UploaderAccountSetSelector(
      sets: _activeAccountSets,
      value: _accountSetForRequest,
      unavailableMessage: unavailable,
      onChanged: _accountSetChoiceEnabled && _activeAccountSets.isNotEmpty
          ? _chooseAccountSet
          : null,
    );
  }

  /// "Account 2 is not connected to TikTok" for each channel the chosen set
  /// lacks, shown only while the set picker is. A set with no channel at all
  /// gets [_accountSetEmptyMessage] in the status card instead.
  List<String> _accountSetUnavailableHints(BuildContext context) {
    final set = _postAccountSet;
    if (!_showsAccountSetSelector ||
        set == null ||
        _isLoadingConnections ||
        _connectionsErrorMessage != null ||
        _connectedPlatforms.isEmpty) {
      return const [];
    }
    final name = socialAccountSetLabel(context, set);
    // The status card already names the accounts to connect again.
    final connectAgain = _channelsToConnectAgain;
    return [
      // Threads only where the API lists it (accountSetPlatforms).
      for (final platform in accountSetPlatforms(set))
        if (!_connectedPlatforms.contains(platform) &&
            !connectAgain.contains(platform))
          uploaderText(context, '$name ยังไม่ได้เชื่อม ${platform.label}',
              '$name is not connected to ${platform.label}'),
    ];
  }

  /// The status card's line when the chosen set has no channel connected:
  /// one sentence naming the set, instead of a line per channel.
  String? _accountSetEmptyMessage(BuildContext context) {
    final set = _postAccountSet;
    if (!_showsAccountSetSelector ||
        set == null ||
        _isLoadingConnections ||
        _connectionsErrorMessage != null ||
        _connectedPlatforms.isNotEmpty) {
      return null;
    }
    final name = socialAccountSetLabel(context, set);
    return uploaderText(context, '$name ยังไม่ได้เชื่อมช่องทางไหน แตะเพื่อเชื่อมต่อ',
        '$name has no channels connected yet. Tap to connect.');
  }
}

/// Chooses the account set one post goes to: a flat card with a label, the
/// shared account selector (the same one as Connect channels) and one quiet
/// line. A member may hold up to ten accounts, so the selector opens the
/// "เลือกบัญชี" sheet instead of listing them. A set with no channel connected
/// cannot be picked for a post.
///
/// With [unavailableMessage] the post's remembered set cannot post: the card
/// shows that message instead, with "เลือกบัญชี" while a choice is allowed,
/// and the sheet opens with no set selected.
class UploaderAccountSetSelector extends StatelessWidget {
  const UploaderAccountSetSelector({
    super.key,
    required this.sets,
    required this.value,
    required this.onChanged,
    this.unavailableMessage,
  });

  final List<SocialAccountSet> sets;
  final int? value;

  /// Null disables the control.
  final ValueChanged<int>? onChanged;
  final String? unavailableMessage;

  SocialAccountSet? get _selected {
    for (final set in sets) {
      if (set.setNumber == value) return set;
    }
    return unavailableMessage == null ? sets.firstOrNull : null;
  }

  bool _canChoose(SocialAccountSet set) =>
      set.hasAccounts || set.setNumber == value;

  Future<void> _open(BuildContext context, ValueChanged<int> onChanged) async {
    final choice = await showAccountSetPickerSheet(
      context: context,
      sets: sets,
      selectedSetNumber: _selected?.setNumber,
      keyPrefix: 'uploader-account-set-option',
      canChoose: _canChoose,
      subtitle: sets.every(_canChoose)
          ? null
          : uploaderText(context, 'เลือกได้เฉพาะบัญชีที่เชื่อมช่องทางแล้ว',
              'Only accounts with a connected channel can be chosen.'),
    );
    final setNumber = choice?.setNumber;
    if (setNumber == null || setNumber == value || !context.mounted) return;
    onChanged(setNumber);
  }

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    final selected = _selected;
    final unavailable = unavailableMessage;
    return PostDeeCard(
      key: const ValueKey('uploader-account-set-card'),
      padding: const EdgeInsets.all(AppTheme.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PostDeeBalancedWrap(child: Text(uploaderText(context, 'โพสต์ลงบัญชีไหน', 'Post to which account'),
              style: AppTheme.bodyStrong)),
          const SizedBox(height: AppTheme.spaceXs),
          if (unavailable != null)
            PostDeeNotice(
              key: const ValueKey('uploader-account-set-unavailable'),
              message: unavailable,
              icon: Icons.link_off_outlined,
              actionLabel: onChanged == null
                  ? null
                  : uploaderText(context, 'เลือกบัญชี', 'Choose account'),
              onAction:
                  onChanged == null ? null : () => _open(context, onChanged),
            )
          else if (selected != null)
            AccountSetSelectorTile(
              key: ValueKey('uploader-account-set-selector-$value'),
              set: selected,
              padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceSm),
              onTap: onChanged == null ? null : () => _open(context, onChanged),
            ),
          if (unavailable == null) ...[
            const SizedBox(height: AppTheme.spaceXs),
            PostDeeBalancedWrap(child: Text(
                uploaderText(context, 'โพสต์หนึ่งส่งไปได้ 1 บัญชี พร้อมทุกช่องทางในบัญชีนั้น',
                    'Each post goes to one account and all the channels in it.'),
                style: AppTheme.captionText)),
          ],
        ],
      ),
    );
  }
}
