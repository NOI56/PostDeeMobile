part of 'connections_screen.dart';

/// Reminder channels on the channels page (reminder channels, 2026-12-16).
///
/// An Instagram personal account or a Facebook profile or group cannot be
/// posted to automatically. While the server offers reminder channels the
/// account type sheet lets the seller add one by name only
/// ([_addReminderChannel]); its row in the brand's group
/// (connections_kind_groups.dart) then says PostDee reminds them to post
/// instead of "connected", and offers rename and remove instead of
/// disconnect. Reminder channels already saved keep their row while the
/// switch is off.
///
/// Since 2026-12-18 each kind is a platform of its own
/// ([SocialPlatformKinds.isReminder]): every call here names the kind's
/// platform (`INSTAGRAM_PERSONAL`, `FACEBOOK_PROFILE`, `FACEBOOK_GROUP`),
/// never its brand, and a set holds one of each kind.
extension _ConnectionsReminderChannels on _ConnectedPlatformsCardState {
  /// Names and saves a reminder channel of [kind] (a reminder platform) into
  /// the selected account set.
  Future<void> _addReminderChannel(SocialPlatform kind) async {
    final accountKind = kind.reminderKind;
    if (_actionsLocked || accountKind == null) return;
    final generation = ++_operationGeneration;
    final owner = _ownerUserId;
    final setNumber = _selectedSet?.setNumber;
    // No busy mark while the sheet waits for the seller: the sheet shows
    // its own progress while it saves.
    try {
      final saved = await showReminderChannelNameSheet(
        context: context,
        kind: accountKind,
        save: (name) async {
          try {
            final result = await _apiClient.createReminderChannel(
                kind.apiValue,
                displayName: name,
                setNumber: setNumber);
            if (!_operationIsCurrent(generation, owner)) return;
            _updateState(() => _applyConnections(result.connections));
            widget.onConnectionsChanged?.call(_reportedConnectedCount);
          } on ApiException catch (error) {
            // The set already has this kind (added on another device
            // meanwhile): the sheet says so and the list shows it.
            if (error.code == socialSlotOccupiedCode &&
                _operationIsCurrent(generation, owner)) {
              unawaited(_loadConnections());
            }
            rethrow;
          }
        },
      );
      if (saved && _operationIsCurrent(generation, owner)) {
        _showMessage(
            _text('เพิ่มช่องทางแจ้งเตือนแล้ว PostDee จะเตือนเมื่อถึงเวลาโพสต์',
                'Reminder channel added. PostDee will remind you when it is time to post.'),
            about: kind,
            tone: PostDeeToastTone.success);
      }
    } finally {
      if (_operationIsCurrent(generation, owner)) _drainOAuthRefresh();
    }
  }

  /// Renames the reminder channel of [kind] in the selected set.
  Future<void> _renameReminderChannel(
      SocialPlatform kind, SocialConnectionResult status) async {
    final accountKind = kind.reminderKind;
    if (_actionsLocked || accountKind == null) return;
    final generation = ++_operationGeneration;
    final owner = _ownerUserId;
    final setNumber = _selectedSet?.setNumber;
    try {
      await showReminderChannelNameSheet(
        context: context,
        kind: accountKind,
        initialName: status.displayName ?? '',
        save: (name) async {
          final result = await _apiClient.updateReminderChannel(kind.apiValue,
              displayName: name, setNumber: setNumber);
          if (!_operationIsCurrent(generation, owner)) return;
          _updateState(() => _applyConnections(result.connections));
        },
      );
    } finally {
      if (_operationIsCurrent(generation, owner)) _drainOAuthRefresh();
    }
  }

  /// The name a reminder channel goes by in a sentence: the member's name
  /// for it, else its kind.
  String _reminderChannelName(
          SocialPlatform kind, SocialConnectionResult status) =>
      status.displayName ?? kind.localizedLabel(postDeeLanguageCode(context));

  /// Removes the reminder channel of [kind] after the seller agrees. Posts
  /// still waiting for its reminder then are not sent, and their credit
  /// comes back (API: `REMINDER_CHANNEL_REMOVED`).
  Future<void> _removeReminderChannel(
      SocialPlatform kind, SocialConnectionResult status) async {
    if (_actionsLocked) return;
    final generation = ++_operationGeneration;
    final owner = _ownerUserId;
    final connectionId = _selectedSet != null ? status.connectionId : null;
    final name = _reminderChannelName(kind, status);
    _updateState(() {
      _busyPlatform = kind.apiValue;
      _isDisconnectConfirmationOpen = true;
    });
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: PostDeeBalancedWrap(
              child: Text(keepWordsTogether(_connectionsText(
                  dialogContext,
                  'ลบช่องทางแจ้งเตือน $name?',
                  'Remove reminder channel $name?')))),
          content: PostDeeBalancedWrap(
              child: Text(keepWordsTogether(_connectionsText(
                  dialogContext,
                  'โพสต์ที่ยังรอเวลาเตือนในช่องทางนี้จะไม่ถูกเตือน และได้เครดิตคืน โพสต์ที่โพสต์ไปแล้วไม่เปลี่ยน',
                  'Posts still waiting for a reminder on this channel will not be reminded, and their credit comes back. Posts you already made stay as they are.')))),
          actions: [
            TextButton(
                key: const ValueKey('reminder-channel-remove-cancel'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: PostDeeBalancedWrap(
                    child: Text(
                        _connectionsText(dialogContext, 'กลับไป', 'Back')))),
            PostDeePressFeedback(
                child: FilledButton(
                    key: const ValueKey('reminder-channel-remove-confirm'),
                    style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        backgroundColor: AppTheme.dangerFill,
                        foregroundColor: Colors.white),
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    child: PostDeeBalancedWrap(
                        child: Text(
                            _connectionsText(dialogContext, 'ลบ', 'Remove'))))),
          ],
        ),
      );
      if (confirmed != true || !_operationIsCurrent(generation, owner)) return;
      _updateState(() => _isDisconnectConfirmationOpen = false);
      if (connectionId == null) {
        await _apiClient.disconnectSocialConnection(kind.apiValue);
      } else {
        await _apiClient.disconnectSocialConnection(kind.apiValue,
            connectionId: connectionId);
      }
      if (!_operationIsCurrent(generation, owner)) return;
      await _loadConnections();
    } catch (_) {
      if (!_operationIsCurrent(generation, owner)) return;
      _showMessage(_text('ลบช่องทางไม่สำเร็จ ลองใหม่อีกครั้ง',
          'Could not remove the channel. Please try again.'),
          about: kind);
    } finally {
      if (_operationIsCurrent(generation, owner)) {
        _updateState(() {
          _busyPlatform = null;
          _isDisconnectConfirmationOpen = false;
        });
        _drainOAuthRefresh();
      }
    }
  }

  /// What PostDee does for a reminder channel, under its name.
  String get _reminderDoesText =>
      _text('แจ้งเตือนให้โพสต์เอง', 'Reminds you to post');

  TextStyle get _reminderDetailStyle => TextStyle(
      fontSize: AppTheme.fontCaption,
      fontWeight: FontWeight.w600,
      color: AppTheme.accentCyanInk);

  /// A line while notifications are blocked: the reminder is a
  /// notification, so without it nothing reaches the seller.
  Widget _reminderNotificationsNote(SocialPlatform kind) => ListenableBuilder(
        listenable: PostDeeNotificationPermission.instance,
        builder: (context, _) {
          if (!PostDeeNotificationPermission.instance.isBlocked) {
            return const SizedBox.shrink();
          }
          return PostDeeBalancedWrap(
              child: Text(
                  key: ValueKey(
                      'reminder-channel-notifications-off-${kind.apiValue}'),
                  keepWordsTogether(_text(
                      'การแจ้งเตือนปิดอยู่ เปิดในตั้งค่าของมือถือเพื่อรับการเตือน',
                      'Notifications are off. Turn them on in phone settings to get reminders.')),
                  style: TextStyle(
                      fontSize: AppTheme.fontCaption,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.statusWaitingInk)));
        },
      );

  /// Rename and remove of [kind]'s reminder channel, side by side; a
  /// spinner while one runs.
  Widget _reminderActions(SocialPlatform kind, SocialConnectionResult status,
      {ButtonStyle? style}) {
    if (_busyPlatform == kind.apiValue && !_isDisconnectConfirmationOpen) {
      return const SizedBox(
        height: 40,
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          widthFactor: 1,
          child: SizedBox.square(
              dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    }
    final name = _reminderChannelName(kind, status);
    final renameLabel = _text('เปลี่ยนชื่อ', 'Rename');
    final removeLabel = _text('ลบ', 'Remove');
    return Wrap(
      spacing: AppTheme.spaceSm,
      runSpacing: AppTheme.spaceXs,
      alignment: WrapAlignment.end,
      children: [
        PostDeePressFeedback(
            child: OutlinedButton(
          key: ValueKey('reminder-channel-rename-${kind.apiValue}'),
          onPressed: _actionsLocked
              ? null
              : () => _renameReminderChannel(kind, status),
          style: style ?? _actionStyle,
          child: PostDeeBalancedWrap(
              child: Text(renameLabel, semanticsLabel: '$renameLabel $name')),
        )),
        PostDeePressFeedback(
            child: OutlinedButton(
          key: ValueKey('reminder-channel-remove-${kind.apiValue}'),
          onPressed: _actionsLocked
              ? null
              : () => _removeReminderChannel(kind, status),
          style: (style ?? _actionStyle).merge(OutlinedButton.styleFrom(
            foregroundColor: AppTheme.danger,
            side: BorderSide(color: AppTheme.danger.withValues(alpha: 0.35)),
          )),
          child: PostDeeBalancedWrap(
              child: Text(removeLabel, semanticsLabel: '$removeLabel $name')),
        )),
      ],
    );
  }
}
