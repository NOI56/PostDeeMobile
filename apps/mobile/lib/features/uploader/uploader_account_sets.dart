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

  /// The set this post goes to: the chosen active set, else the primary set.
  /// Null while account sets are off.
  SocialAccountSet? get _postAccountSet =>
      _activeAccountSetIn(_accountSets, _chosenAccountSet);

  /// The post's `accountSet` field. Null while account sets are off, so the
  /// request stays exactly as before.
  int? get _accountSetForRequest => _postAccountSet?.setNumber;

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
    final postSet = _activeAccountSetIn(sets, _chosenAccountSet);
    // A chosen set that is gone or locked falls back to the primary set.
    _chosenAccountSet = postSet != null &&
            postSet.setNumber != sets?.primarySet?.setNumber
        ? postSet.setNumber
        : null;
    final List<SocialConnectionResult> results =
        postSet?.connections ?? _loadedConnections;

    // A platform the plan does not include is never offered, even when an
    // account is still connected (see uploader_plan_lock.dart).
    bool offered(SocialConnectionResult result) =>
        result.connected && !result.planLocked;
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

    final loadedReadiness = _loadedReadiness;
    final readiness =
        loadedReadiness == null ? null : _readinessForPostSet(loadedReadiness);
    var readinessError = _readinessLoadError;
    for (final value in readiness ?? <SocialPublishingConnectionReadiness>[]) {
      final platform = _platformFromApiValue(value.platform);
      final connection = connectionDetails[platform];
      if (connection == null) continue;
      if ((value.connectionId != null &&
              connection.connectionId != null &&
              value.connectionId != connection.connectionId) ||
          (connection.connectionRevision != null &&
              value.connectionRevision != connection.connectionRevision)) {
        readinessError =
            'บัญชี ${publishReviewPlatformLabel(platform!)} เปลี่ยนแล้ว '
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
    final available = {
      for (final connection in next.connections)
        if (connection.connected) _platformFromApiValue(connection.platform),
    };
    _updateAccountSetState(() {
      _chosenAccountSet =
          setNumber == sets.primarySet?.setNumber ? null : setNumber;
      _selectedPlatforms.removeWhere((platform) => !available.contains(platform));
      _applyLoadedConnections();
      _clearTikTokFreshness();
      _clearTikTokDurationLimit();
    });
    if (_clipCaptionComposer != null) _composerRemoveUnavailablePlatforms();
    unawaited(_loadTikTokDurationLimit());
  }

  /// The "post to which account" control for the channels step, or null
  /// when only one set may post.
  Widget? _buildAccountSetSelector(BuildContext context) {
    if (!_showsAccountSetSelector) return null;
    return UploaderAccountSetSelector(
      sets: _activeAccountSets,
      value: _accountSetForRequest,
      onChanged: _accountSetChoiceEnabled ? _chooseAccountSet : null,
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
    return [
      // Threads only where the API lists it (accountSetPlatforms).
      for (final platform in accountSetPlatforms(set))
        if (!_connectedPlatforms.contains(platform))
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
class UploaderAccountSetSelector extends StatelessWidget {
  const UploaderAccountSetSelector({
    super.key,
    required this.sets,
    required this.value,
    required this.onChanged,
  });

  final List<SocialAccountSet> sets;
  final int? value;

  /// Null disables the control.
  final ValueChanged<int>? onChanged;

  SocialAccountSet? get _selected {
    for (final set in sets) {
      if (set.setNumber == value) return set;
    }
    return sets.firstOrNull;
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
    return PostDeeCard(
      key: const ValueKey('uploader-account-set-card'),
      padding: const EdgeInsets.all(AppTheme.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(uploaderText(context, 'โพสต์ลงบัญชีไหน', 'Post to which account'),
              style: AppTheme.bodyStrong),
          const SizedBox(height: AppTheme.spaceXs),
          if (selected != null)
            AccountSetSelectorTile(
              key: ValueKey('uploader-account-set-selector-$value'),
              set: selected,
              padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceSm),
              onTap: onChanged == null ? null : () => _open(context, onChanged),
            ),
          const SizedBox(height: AppTheme.spaceXs),
          Text(
              uploaderText(context, 'โพสต์หนึ่งส่งไปได้ 1 บัญชี พร้อมทุกช่องทางในบัญชีนั้น',
                  'Each post goes to one account and all the channels in it.'),
              style: AppTheme.captionText),
        ],
      ),
    );
  }
}
