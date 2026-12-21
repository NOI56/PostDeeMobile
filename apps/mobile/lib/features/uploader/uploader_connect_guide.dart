part of 'uploader_screen.dart';

/// Whether the signed-in account has seen the channels step's "start here"
/// bubble. [seen] is null while the answer is loading; a failed read counts
/// as seen.
class _ConnectGuideState {
  String? owner;
  bool? seen;
}

/// The channels step's first-time bubble for a seller with nothing connected
/// yet (owner's pick 2026-12-21, option C): it shows under the status card's
/// Connect button once per account on this device, and "Got it" or opening
/// Connect channels from the card ends it.
extension _UploaderConnectGuide on _UploaderScreenState {
  Future<void> _loadConnectGuide() async {
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    if (owner == null || widget.clipGroupEditor) return;
    _connectGuide.owner = owner;
    var seen = true;
    try {
      seen = await resolveConnectFirstGuideStore().hasSeen(owner);
    } catch (_) {
      // A broken preference never covers the channels step.
    }
    if (!mounted || _connectGuide.owner != owner) return;
    _updateChannelTrimState(() => _connectGuide.seen = seen);
  }

  /// Ends the guide for good on this device.
  void _dismissConnectGuide() {
    final owner = _connectGuide.owner;
    if (owner == null || _connectGuide.seen != false) return;
    _updateChannelTrimState(() => _connectGuide.seen = true);
    unawaited(() async {
      try {
        await resolveConnectFirstGuideStore().markSeen(owner);
      } catch (_) {
        // The guide is closed for this visit; it may return next time.
      }
    }());
  }

  /// The status card's own way to Connect channels: whoever goes there has
  /// found the start, so the bubble has done its job.
  void _openConnectionsFromStatus() {
    _dismissConnectGuide();
    unawaited(_openConnections());
  }

  /// The bubble, while the single post's channels step shows nothing
  /// connected, nothing to connect again and no account set of its own.
  Widget? _buildConnectGuide(BuildContext context) {
    final owner = _connectGuide.owner;
    if (_connectGuide.seen != false ||
        owner == null ||
        owner != PostDeeAuthSessionStore.instance.session.stableUserId ||
        widget.clipGroupEditor ||
        _isLoadingConnections ||
        _connectionsErrorMessage != null ||
        _connectedPlatforms.isNotEmpty ||
        _channelsToConnectAgain.isNotEmpty ||
        _accountSetEmptyMessage(context) != null) {
      return null;
    }
    return UploaderConnectFirstGuide(onDismiss: _dismissConnectGuide);
  }
}
