part of 'postdee_shell.dart';

/// Where a push notification takes the member: the gateway's callbacks, the
/// foreground banner and the screens a notification opens. Moved out of
/// `postdee_shell.dart` for reminder channels (2026-12-16), which add the
/// reminder screen a `post_reminder` push opens.
extension _ShellPushWiring on _PostDeeShellState {
  /// The push gateway: a no-op gateway unless Firebase is enabled and
  /// initialized, so this is harmless in dev and tests.
  PushMessagingGateway _createPushGateway() =>
      createPushMessagingGatewayFromConfig(
        firebaseBootstrapResult: widget.firebaseBootstrapResult,
        // Only the Android app can show the reminder screen
        // ([reminderDeviceCapabilities]); other devices get the push that
        // asks the member to update.
        registerBoundToken: (token, binding) =>
            PostDeeApiClient(sessionBinding: binding).registerDeviceToken(token,
                language:
                    widget.languageController.locale?.languageCode ?? 'en',
                capabilities: reminderDeviceCapabilities()),
        unregisterToken: (token, session) =>
            PostDeeApiClient(authTokenProvider: () async => session.idToken)
                .unregisterDeviceToken(token),
        onOpenPost: (postId) => _whenStillSignedIn((owner) {
          // Home, All posts and Calendar read the post's status again.
          PostResultSignal.instance.notify(postId, ownerUserId: owner);
          unawaited(_openNotificationPost(postId));
        }),
        onOpenReminder: (postId) => _whenStillSignedIn((owner) {
          PostResultSignal.instance.notify(postId, ownerUserId: owner);
          unawaited(_openReminderPost(postId));
        }),
        onOpenSupportChat: () => _whenStillSignedIn((_) {
          // A chat already on screen refreshes itself on resume.
          if (!SupportChatScreen.isOpen) unawaited(_openSupportChat());
        }),
        // An account-set cleanup notice opens Connect channels, where the
        // member can renew, reconnect or connect again.
        onOpenConnectChannels: () =>
            _whenStillSignedIn((_) => unawaited(_openHomeConnections())),
        onOpenAdminConsole: () => unawaited(openAdminConsole()),
        onForegroundPostResult: _showPostResultBanner,
      );

  /// Runs [open] after this frame while the same account is signed in.
  void _whenStillSignedIn(void Function(String? owner) open) {
    final binding = PostDeeAuthSessionStore.instance.captureSession();
    final owner = _authController.session.stableUserId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          binding.isCurrent &&
          owner == _authController.session.stableUserId) {
        open(owner);
      }
    });
  }

  // Called from the push stream, never during a build, so the banner goes on
  // screen at once; the gateway has already checked the push's account.
  void _showPostResultBanner(PushNotificationMessage message) {
    if (!mounted || !_authController.session.isSignedIn) return;
    // The screens that show the post's status read it again quietly, so
    // they agree with the banner without a pull to refresh.
    final postId = message.postId;
    if (postId != null) {
      PostResultSignal.instance.notify(postId,
          ownerUserId: _authController.session.stableUserId);
    }
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final reminder = message.type == postReminderPushType;
    final api = PostDeeApiClient(
        sessionBinding: PostDeeAuthSessionStore.instance.captureSession());
    _postResultBanner.showMessage(overlay, message,
        // The clip's picture and how each channel went.
        loadPost: (postId) => api.getPostById(postId, includeMedia: true),
        onOpenPost: (postId) => unawaited(reminder
            ? _openReminderPost(postId)
            : _openNotificationPost(postId)));
  }

  Future<void> _openNotificationPost(String postId) => _pushNotificationRoute(
      (_) => PostDetailLoaderScreen(postId: postId, onPostAgain: _postAgain),
      // The wide website opens it as All posts' side panel.
      panel: _isWideWebShell
          ? () => WebPostPanelRoute.forPostId(_pageNavigator,
              postId: postId, onPostAgain: _postAgain)
          : null);

  /// Where the member finishes a due reminder post.
  Future<void> _openReminderPost(String postId) =>
      _pushNotificationRoute((_) => ReminderFinishScreen(postId: postId));

  /// Opens [builder] over the shell, or the route [panel] makes; it closes
  /// when the signed-in account changes ([_handleNotificationSessionChanged]).
  Future<void> _pushNotificationRoute(WidgetBuilder builder,
      {Route<void> Function()? panel}) async {
    if (!mounted ||
        !_authController.session.isSignedIn ||
        _authController.session.stableUserId == null) {
      return;
    }
    final route = panel?.call() ?? MaterialPageRoute<void>(builder: builder);
    _notificationRoutes.add(route);
    await _pageNavigator.push<void>(route);
    _notificationRoutes.remove(route);
  }
}
