part of 'connections_screen.dart';

/// Reminder channels on the channels page (reminder channels, 2026-12-16).
///
/// An Instagram personal account or a Facebook profile or group cannot be
/// posted to automatically. While the server offers reminder channels the
/// account type sheet lets the seller add one by name only
/// ([_addReminderChannel]); its row then says PostDee reminds them to post
/// instead of "connected", and offers rename and remove instead of
/// disconnect. Reminder channels already saved keep their row while the
/// switch is off.
/// The status a brand's row shows: its automatic account, else the first
/// reminder kind the set has added (each kind is a platform of its own since
/// 2026-12-17), else its own entry. One row per brand, as before.
SocialConnectionResult? _brandRowStatus(SocialPlatform platform,
    SocialConnectionResult? Function(String platform) read) {
  final own = read(platform.apiValue);
  if (own?.connected ?? false) return own;
  for (final kind in kindsOf(platform).where((kind) => kind.isReminder)) {
    final status = read(kind.apiValue);
    if (status != null && status.connected) return status;
  }
  return own;
}

extension _ConnectionsReminderChannels on _ConnectedPlatformsCardState {
  /// Names and saves a reminder channel of [kind] into the selected
  /// account set.
  Future<void> _addReminderChannel(
      SocialPlatform platform, ReminderAccountKind kind) async {
    if (_actionsLocked) return;
    final generation = ++_operationGeneration;
    final owner = _ownerUserId;
    final setNumber = _selectedSet?.setNumber;
    // No busy mark while the sheet waits for the seller: the sheet shows
    // its own progress while it saves.
    try {
      final saved = await showReminderChannelNameSheet(
        context: context,
        kind: kind,
        save: (name) async {
          final result = await _apiClient.createReminderChannel(
              platform.apiValue,
              displayName: name,
              accountKind: kind,
              setNumber: setNumber);
          if (!_operationIsCurrent(generation, owner)) return;
          _updateState(() => _applyConnections(result.connections));
          widget.onConnectionsChanged?.call(_reportedConnectedCount);
        },
      );
      if (saved && _operationIsCurrent(generation, owner)) {
        _showMessage(
            _text('เพิ่มช่องทางแจ้งเตือนแล้ว PostDee จะเตือนเมื่อถึงเวลาโพสต์',
                'Reminder channel added. PostDee will remind you when it is time to post.'),
            tone: PostDeeToastTone.success);
      }
    } finally {
      if (_operationIsCurrent(generation, owner)) _drainOAuthRefresh();
    }
  }

  /// Renames the reminder channel of [platform] in the selected set.
  Future<void> _renameReminderChannel(
      SocialPlatform platform, SocialConnectionResult status) async {
    if (_actionsLocked) return;
    final generation = ++_operationGeneration;
    final owner = _ownerUserId;
    final setNumber = _selectedSet?.setNumber;
    try {
      await showReminderChannelNameSheet(
        context: context,
        kind: status.accountKind ??
            (platform == SocialPlatform.instagramReels
                ? ReminderAccountKind.personal
                : ReminderAccountKind.profile),
        initialName: status.displayName ?? '',
        save: (name) async {
          final result = await _apiClient.updateReminderChannel(
              status.platform,
              displayName: name,
              setNumber: setNumber);
          if (!_operationIsCurrent(generation, owner)) return;
          _updateState(() => _applyConnections(result.connections));
        },
      );
    } finally {
      if (_operationIsCurrent(generation, owner)) _drainOAuthRefresh();
    }
  }

  /// Removes the reminder channel of [platform] after the seller agrees.
  /// Posts still waiting for its reminder then are not sent, and their
  /// credit comes back (API: `REMINDER_CHANNEL_REMOVED`).
  Future<void> _removeReminderChannel(
      SocialPlatform platform, SocialConnectionResult status) async {
    if (_actionsLocked) return;
    final generation = ++_operationGeneration;
    final owner = _ownerUserId;
    final connectionId = _selectedSet != null ? status.connectionId : null;
    final name = status.displayName ?? platform.label;
    _updateState(() {
      _busyPlatform = platform.apiValue;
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
      // The kind's own platform: since 2026-12-17 it is not the brand's.
      if (connectionId == null) {
        await _apiClient.disconnectSocialConnection(status.platform);
      } else {
        await _apiClient.disconnectSocialConnection(status.platform,
            connectionId: connectionId);
      }
      if (!_operationIsCurrent(generation, owner)) return;
      await _loadConnections();
    } catch (_) {
      if (!_operationIsCurrent(generation, owner)) return;
      _showMessage(_text('ลบช่องทางไม่สำเร็จ ลองใหม่อีกครั้ง',
          'Could not remove the channel. Please try again.'));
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

  /// The kind and what PostDee does for a reminder channel, for example
  /// "Instagram ส่วนตัว · แจ้งเตือนให้โพสต์เอง". A name that only repeats the
  /// kind (the default name) is already shown above, so the kind is left out.
  String _reminderChannelDetail(SocialConnectionResult status) {
    final kind = reminderKindLabel(
        postDeeLanguageCode(context), status.accountKind,
        platform: status.platform);
    final does = _text('แจ้งเตือนให้โพสต์เอง', 'Reminds you to post');
    return reminderNameRepeats(status.displayName, kind)
        ? does
        : '$kind · $does';
  }

  TextStyle get _reminderDetailStyle => TextStyle(
      fontSize: AppTheme.fontCaption,
      fontWeight: FontWeight.w600,
      color: AppTheme.accentCyanInk);

  /// A line while notifications are blocked: the reminder is a
  /// notification, so without it nothing reaches the seller.
  Widget _reminderNotificationsNote(SocialPlatform platform) =>
      ListenableBuilder(
        listenable: PostDeeNotificationPermission.instance,
        builder: (context, _) {
          if (!PostDeeNotificationPermission.instance.isBlocked) {
            return const SizedBox.shrink();
          }
          return PostDeeBalancedWrap(
              child: Text(
                  key: ValueKey(
                      'reminder-channel-notifications-off-${platform.apiValue}'),
                  keepWordsTogether(_text(
                      'การแจ้งเตือนปิดอยู่ เปิดในตั้งค่าของมือถือเพื่อรับการเตือน',
                      'Notifications are off. Turn them on in phone settings to get reminders.')),
                  style: TextStyle(
                      fontSize: AppTheme.fontCaption,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.statusWaitingInk)));
        },
      );

  /// Rename and remove, side by side; a spinner while one runs.
  Widget _reminderActions(SocialPlatform platform, SocialConnectionResult status,
      {ButtonStyle? style}) {
    if (_busyPlatform == platform.apiValue && !_isDisconnectConfirmationOpen) {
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
    final name = status.displayName ?? platform.label;
    final renameLabel = _text('เปลี่ยนชื่อ', 'Rename');
    final removeLabel = _text('ลบ', 'Remove');
    return Wrap(
      spacing: AppTheme.spaceSm,
      runSpacing: AppTheme.spaceXs,
      alignment: WrapAlignment.end,
      children: [
        PostDeePressFeedback(
            child: OutlinedButton(
          key: ValueKey('reminder-channel-rename-${platform.apiValue}'),
          onPressed: _actionsLocked
              ? null
              : () => _renameReminderChannel(platform, status),
          style: style ?? _actionStyle,
          child: PostDeeBalancedWrap(
              child: Text(renameLabel, semanticsLabel: '$renameLabel $name')),
        )),
        PostDeePressFeedback(
            child: OutlinedButton(
          key: ValueKey('reminder-channel-remove-${platform.apiValue}'),
          onPressed: _actionsLocked
              ? null
              : () => _removeReminderChannel(platform, status),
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

  /// The phone row of a reminder channel: its name, what PostDee does for
  /// it, and rename / remove under them.
  Widget _buildReminderRow(
      SocialPlatform platform, SocialConnectionResult status) {
    final name = status.displayName;
    return Padding(
      key: ValueKey('reminder-channel-row-${platform.apiValue}'),
      padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            SocialPlatformLogo(platform: platform, size: 30),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PostDeeBalancedWrap(
                    child: Text(
                        name == null || name.isEmpty ? platform.label : name,
                        style: TextStyle(
                            fontSize: AppTheme.fontLabel,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary))),
                PostDeeBalancedWrap(
                    child: Text(
                        key: ValueKey(
                            'reminder-channel-detail-${platform.apiValue}'),
                        keepWordsTogether(_reminderChannelDetail(status)),
                        style: _reminderDetailStyle)),
                _reminderNotificationsNote(platform),
              ],
            )),
          ]),
          const SizedBox(height: 10),
          Align(
              alignment: AlignmentDirectional.centerEnd,
              child: _reminderActions(platform, status)),
        ],
      ),
    );
  }
}
