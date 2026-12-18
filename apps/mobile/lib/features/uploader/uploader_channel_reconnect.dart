part of 'uploader_screen.dart';

/// Accounts that are still saved but must be connected again before they can
/// post (owner request 2026-12-13): an account saved through the other plan's
/// posting service (`reconnectRequired`, for example right after buying a
/// plan) or one the posting check says must be connected again. The channels
/// step treats them like channels that are not connected, so a seller never
/// takes them for connected: no row to tick, no count in "เชื่อมต่อแล้ว", and
/// the status card asks for them by name. Connect channels still lists them
/// with its "เชื่อมต่อใหม่" button.

/// Posting-check answers that mean the account has to be connected again.
const _connectAgainStates = {
  SocialPublishingState.reconnectRequired,
  SocialPublishingState.permissionMissing,
  SocialPublishingState.notConnected,
};

/// The line a channel shows for its posting check, and the error that names
/// it when sending stops.
String _channelReadinessLabel(SocialPublishingConnectionReadiness? readiness,
        {bool legacy = false}) =>
    switch (readiness?.state) {
      SocialPublishingState.ready => 'พร้อมโพสต์ · ตรวจแล้ว',
      SocialPublishingState.connected =>
        'เชื่อมต่อแล้ว แต่ยังตรวจไม่ได้ว่าโพสต์ได้',
      SocialPublishingState.reconnectRequired => 'ต้องเชื่อมบัญชีนี้อีกครั้งก่อนโพสต์',
      SocialPublishingState.permissionMissing =>
        'บัญชีนี้ยังไม่อนุญาตให้ PostDee โพสต์ กรุณาเชื่อมบัญชีนี้อีกครั้ง',
      SocialPublishingState.notConnected =>
        'ช่องทางนี้ไม่ได้เชื่อมต่อ กรุณาเชื่อมอีกครั้ง',
      SocialPublishingState.unavailable => 'ยังตรวจไม่ได้ว่าโพสต์ได้ไหม กรุณาลองใหม่',
      null => legacy
          ? 'เชื่อมต่อแล้ว แต่ยังตรวจไม่ได้ว่าโพสต์ได้'
          : 'ยังตรวจไม่ได้ว่าโพสต์ได้ไหม กด “ตรวจอีกครั้ง”',
    };

extension _UploaderChannelReconnect on _UploaderScreenState {
  /// The connected platforms of [connections] that must be connected again,
  /// judged by each account itself and by [readiness] for the same account
  /// set. A platform the plan does not include is left out: it is never
  /// offered anyway (uploader_plan_lock.dart).
  Set<SocialPlatform> _platformsToConnectAgainIn(
      List<SocialConnectionResult> connections,
      List<SocialPublishingConnectionReadiness>? readiness) {
    final checks = {
      for (final value in readiness ?? <SocialPublishingConnectionReadiness>[])
        value.platform: value.state,
    };
    final platforms = <SocialPlatform>{};
    for (final connection in connections) {
      final platform = _platformFromApiValue(connection.platform);
      if (platform != null &&
          connection.connected &&
          !connection.planLocked &&
          (connection.needsReconnect ||
              _connectAgainStates.contains(checks[connection.platform]))) {
        platforms.add(platform);
      }
    }
    return platforms;
  }

  /// The platforms of account set [set] that must be connected again, read
  /// with that set's own posting checks.
  Set<SocialPlatform> _platformsToConnectAgainInSet(SocialAccountSet set) {
    final loaded = _loadedReadiness;
    return _platformsToConnectAgainIn(
        set.connections,
        loaded is SocialPublishingReadinessList
            ? loaded.forSet(set.setNumber) ?? loaded
            : loaded);
  }

  /// The channels the status card asks the seller to connect again: the
  /// post's set's accounts that must be connected again and that the
  /// channel list does not offer. Empty while the channels are being read or
  /// could not be read.
  Set<SocialPlatform> get _channelsToConnectAgain {
    if (_isLoadingConnections || _connectionsErrorMessage != null) return {};
    final loaded = _loadedReadiness;
    return _platformsToConnectAgainIn(
            _postAccountSet?.connections ?? _loadedConnections,
            loaded == null ? null : _readinessForPostSet(loaded))
        .difference(_connectedPlatforms);
  }

  /// What the status card's "เชื่อมต่อแล้ว x/y" is out of: the channels the
  /// post's set lists, as Home, Account and Connect channels count them.
  int get _channelStatusTotal => listedConnectablePlatforms(
          _postAccountSet?.connections ?? _loadedConnections)
      .length;
}

/// The status card's bold line once the channels are known, as Thai source
/// text for [ChannelText] and [localizeChannelMessage]. The count is by
/// brand out of [total], the same "เชื่อมต่อแล้ว 2/5 ช่องทาง" Home shows
/// (2026-12-18): an Instagram personal account counts with Instagram, so
/// adding a reminder channel never makes the two screens disagree.
String _channelStatusTitle(Set<SocialPlatform> connected,
    Set<SocialPlatform> connectAgain, int total) {
  if (connected.isEmpty) {
    return connectAgain.isNotEmpty
        ? 'เชื่อมช่องทางอีกครั้ง'
        : 'ยังไม่ได้เชื่อมต่อช่องทาง';
  }
  final count = brandsOf(connected).length;
  return 'เชื่อมต่อแล้ว $count/${count > total ? count : total} ช่องทาง';
}

/// The status card's line naming the accounts to connect again, already in
/// the seller's language; null when there are none.
String? _connectAgainLine(
    BuildContext context, Set<SocialPlatform> connectAgain) {
  if (connectAgain.isEmpty) return null;
  final names = SocialPlatform.values
      .where(connectAgain.contains)
      .map((platform) => platform.label)
      .join(', ');
  return channelText(context, 'แตะเพื่อเชื่อมต่อ $names อีกครั้งก่อนโพสต์',
      'Tap to connect $names again before posting.');
}
