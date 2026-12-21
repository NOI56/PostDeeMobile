part of 'connections_screen.dart';

/// A request from another page to start connecting [platform] as soon as
/// Connect channels knows its channels (the website's Home, competitor study
/// 2026-12-22): its "เชื่อมต่อ" or "เชื่อมต่อใหม่" on a channel row, and the
/// needs-attention strip when it names one channel.
///
/// Each request is its own object and is carried out at most once, so the
/// same channel asked for again later is a new request.
class ConnectionsConnectRequest {
  ConnectionsConnectRequest(this.platform);

  /// The brand the member asked to connect, as the channel rows list it
  /// ([connectablePlatforms]).
  final SocialPlatform platform;
}

/// [ConnectionsScreen.connectRequest]: the request waits for the channels to
/// be read (the screen's first read, or a fresh read when the screen was
/// already open, so a channel connected or dropped since then shows as it is
/// now), then does what pressing that channel's own button would: connect,
/// reconnect, or the plans for a channel the plan locks. A channel that can
/// post already, a disabled button and a failed read start nothing.
extension _ConnectionsInitialConnect on _ConnectedPlatformsCardState {
  /// Takes [request] unless it is the one already taken. [initial] is the
  /// screen's first build, whose first read is already on its way.
  void _takeConnectRequest(ConnectionsConnectRequest? request,
      {required bool initial}) {
    if (request == null || identical(request, _takenConnectRequest)) return;
    _takenConnectRequest = request;
    _requestedConnect = request.platform;
    if (initial) return;
    // Called while the page builds; the read starts after it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _requestedConnect == null) return;
      // A read on its way settles the request when it ends.
      if (_loading) return;
      // The channel's button is disabled while another connect runs.
      if (_busyPlatform != null || _finishingConnection) {
        _requestedConnect = null;
        return;
      }
      unawaited(_loadConnections());
    });
  }

  /// A read of the channels ended: when it [loaded] them, carry out the
  /// waiting request after the page shows them; otherwise drop it, so a
  /// later read never starts a connect on its own.
  void _settleConnectRequest({required bool loaded}) {
    final platform = _requestedConnect;
    if (platform == null) return;
    _requestedConnect = null;
    if (!loaded) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _startRequestedConnect(platform);
    });
  }

  /// What [platform]'s own button on this screen would do now.
  void _startRequestedConnect(SocialPlatform platform) {
    if (!_statusKnown ||
        _actionsLocked ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    // The member left the website's Channels page before it was ready.
    final scope = context.getInheritedWidgetOfExactType<WebShellScope>();
    if (scope != null && !scope.isActive(WebDestination.channels)) return;
    // Home's rows are the primary account's; this page may still show
    // another account from an earlier visit.
    final primary = _accountSets?.primarySet;
    if (primary != null) _selectSetTab(primary.setNumber);
    // "Not available yet" is a disabled button.
    if (_platformUnavailable(platform)) return;
    // Its card already waits for the connection tab opened for it.
    if (_webAwaitingReturn && _pendingConnectPlatform == platform) return;
    final status = _statusFor(platform);
    if (status?.connected ?? false) {
      // Only "Reconnect" connects a connected channel; one that can post,
      // or one its plan or account locks, keeps its card as it is.
      if (_offersReconnect(status)) unawaited(_connect(platform));
      return;
    }
    // A set beyond the plan takes no new account; its notice says why.
    if (_selectedSet?.locked == true) return;
    if (_showsPlansInsteadOfConnect(status)) {
      unawaited(_openPlans());
      return;
    }
    unawaited(_connect(platform));
  }
}
