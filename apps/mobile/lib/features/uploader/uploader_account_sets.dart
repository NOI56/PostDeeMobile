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

    final connected = results
        .where((result) => result.connected)
        .map((result) => _platformFromApiValue(result.platform))
        .whereType<SocialPlatform>()
        .toSet();
    final connectionDetails = <SocialPlatform, SocialConnectionResult>{};
    for (final result in results.where((result) => result.connected)) {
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
  /// lacks, shown only while the set picker is.
  List<String> _accountSetUnavailableHints(BuildContext context) {
    final set = _postAccountSet;
    if (!_showsAccountSetSelector ||
        set == null ||
        _isLoadingConnections ||
        _connectionsErrorMessage != null) {
      return const [];
    }
    final name = socialAccountSetLabel(context, set);
    return [
      for (final platform in connectablePlatforms)
        if (!_connectedPlatforms.contains(platform))
          uploaderText(context, '$name ยังไม่ได้เชื่อม ${platform.label}',
              '$name is not connected to ${platform.label}'),
    ];
  }
}

/// Chooses the account set one post goes to, in the style of the caption
/// mode controls: a flat card with a labelled dropdown and one quiet line.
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

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    return PostDeeCard(
      key: const ValueKey('uploader-account-set-card'),
      padding: const EdgeInsets.all(AppTheme.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<int>(
            key: ValueKey('uploader-account-set-selector-$value'),
            initialValue: value,
            isExpanded: true,
            decoration: InputDecoration(
                labelText: uploaderText(
                    context, 'โพสต์ลงบัญชีไหน', 'Post to which account')),
            items: [
              for (final set in sets)
                DropdownMenuItem(
                  key: ValueKey('uploader-account-set-option-${set.setNumber}'),
                  value: set.setNumber,
                  child: Text(socialAccountSetLabel(context, set),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: onChanged == null
                ? null
                : (setNumber) {
                    if (setNumber != null) onChanged(setNumber);
                  },
          ),
          const SizedBox(height: AppTheme.spaceSm),
          Text(
              uploaderText(context, 'โพสต์หนึ่งลงได้บัญชีเดียว',
                  'Each post goes to one account.'),
              style: AppTheme.captionText),
        ],
      ),
    );
  }
}
