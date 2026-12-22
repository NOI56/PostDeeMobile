import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';

import '../../core/auth/auth_session.dart';
import '../../core/auth/firebase_bootstrap.dart';
import '../../core/config/app_config.dart';
import '../shared/postdee_sounds.dart';
import 'notification_permission_state.dart';
import 'push_messaging_gateway.dart';
import 'push_notification.dart';

/// A plain push message, decoupled from the firebase_messaging SDK so the
/// gateway logic can be unit-tested with a fake client.
class PushNotificationMessage {
  const PushNotificationMessage({
    required this.title,
    required this.body,
    this.postId,
    this.userId,
    this.type,
    this.outcome,
    this.messageId,
  });

  final String title;
  final String body;
  final String? postId;
  final String? userId;

  /// The data `type`, such as `publish_result` or [supportReplyPushType].
  final String? type;

  /// A `publish_result` push's data `outcome`: `PUBLISHED`,
  /// `PARTIAL_PUBLISHED` or `FAILED`. Older servers do not send it.
  final String? outcome;

  /// The push service's message id, used to keep one list entry per push.
  final String? messageId;
}

/// The data `type` of a finished post's push.
const publishResultPushType = 'publish_result';

/// Maps an FCM message to the app's plain push message.
PushNotificationMessage pushNotificationMessageFromRemote(
    RemoteMessage message) {
  String? text(String key) {
    final value = message.data[key];
    return value is String ? value : null;
  }

  return PushNotificationMessage(
    title: message.notification?.title ?? '',
    body: message.notification?.body ?? '',
    postId: text('postId'),
    userId: text('userId'),
    type: text('type'),
    outcome: text('outcome'),
    messageId: message.messageId,
  );
}

/// Thin, testable wrapper over the parts of firebase_messaging we use.
abstract class FirebaseMessagingClient {
  Future<bool> hasPermission();
  Future<bool> requestPermission();

  Future<String?> getToken();
  Future<void> deleteToken();
  Future<PushNotificationMessage?> getInitialMessage();
  Stream<String> get onTokenRefresh;

  /// Messages received while the app is in the foreground.
  Stream<PushNotificationMessage> get onForegroundMessage;

  /// Messages tapped by the user to open the app from background.
  Stream<PushNotificationMessage> get onMessageOpenedApp;
}

/// Real Apple/Google push gateway backed by FCM. The platform calls are hidden
/// behind [FirebaseMessagingClient] so the mapping logic stays unit-testable.
///
/// Requires configured Firebase Cloud Messaging and, on iOS, an APNs key and
/// push capability. Account changes rotate the SDK token before registering it
/// to the new owner; SDK/network failures must be retried on the next bell tap.
class FirebasePushMessagingGateway
    implements PushMessagingGateway, PushMessagingLifecycle, PushMessagingLanguageSync {
  FirebasePushMessagingGateway({
    required FirebaseMessagingClient client,
    PostDeeNotificationCenter? center,
    void Function(String token)? onToken,
    PostDeeAuthSessionStore? sessionStore,
    Future<void> Function(String token, AuthSession session)? registerToken,
    Future<void> Function(String token, AuthSessionBinding binding)? registerBoundToken,
    Future<void> Function(String token, AuthSession session)? unregisterToken,
    void Function(String postId)? onOpenPost,
    void Function(String postId)? onOpenReminder,
    void Function()? onOpenSupportChat,
    void Function()? onOpenConnectChannels,
    void Function()? onOpenAdminConsole,
    void Function(PushNotificationMessage message)? onForegroundPostResult,
    void Function()? playSuccessSound,
    void Function()? playFailureSound,
    PostDeeNotificationPermission? permission,
    Duration operationTimeout = const Duration(seconds: 5),
    Duration initializeTimeout = const Duration(seconds: 10),
    Duration permissionPromptTimeout = const Duration(minutes: 2),
    DateTime Function() now = DateTime.now,
  })  : assert(operationTimeout > Duration.zero),
        assert(initializeTimeout > Duration.zero),
        assert(permissionPromptTimeout > Duration.zero),
        _client = client,
        _center = center ?? PostDeeNotificationCenter.instance,
        _sessionStore = sessionStore ?? PostDeeAuthSessionStore.instance,
        _onToken = onToken,
        _registerToken = registerToken,
        _registerBoundToken = registerBoundToken,
        _unregisterToken = unregisterToken,
        _onOpenPost = onOpenPost,
        _onOpenReminder = onOpenReminder,
        _onOpenSupportChat = onOpenSupportChat,
        _onOpenConnectChannels = onOpenConnectChannels,
        _onOpenAdminConsole = onOpenAdminConsole,
        _onForegroundPostResult = onForegroundPostResult,
        _playSuccessSound = playSuccessSound ?? PostDeeSounds.success,
        _playFailureSound = playFailureSound ?? PostDeeSounds.failure,
        _permission = permission ?? PostDeeNotificationPermission.instance,
        _operationTimeout = operationTimeout,
        _initializeTimeout = initializeTimeout,
        _permissionPromptTimeout = permissionPromptTimeout,
        _now = now {
    _sessionBinding = _sessionStore.captureSession();
  }

  final FirebaseMessagingClient _client;
  final PostDeeNotificationCenter _center;
  final PostDeeAuthSessionStore _sessionStore;
  final void Function(String token)? _onToken;
  final DateTime Function() _now;
  final Future<void> Function(String token, AuthSession session)?
      _registerToken;
  final Future<void> Function(String token, AuthSessionBinding binding)? _registerBoundToken;
  final Future<void> Function(String token, AuthSession session)?
      _unregisterToken;
  final void Function(String postId)? _onOpenPost;

  /// A reminder post that is due opens where the member finishes it
  /// ([postReminderPushType]); without it the post's details open.
  final void Function(String postId)? _onOpenReminder;
  final void Function()? _onOpenSupportChat;
  final void Function()? _onOpenConnectChannels;
  final void Function()? _onOpenAdminConsole;

  /// A post result received while the app is open: the shell drops down a
  /// banner at the top, because Android shows nothing for it then. A due
  /// reminder ([postReminderPushType]) and a first comment that did not go
  /// up or was not found ([PostDeeNotification.isFirstCommentResult]) drop
  /// down the same way.
  final void Function(PushNotificationMessage message)? _onForegroundPostResult;
  final void Function() _playSuccessSound;
  final void Function() _playFailureSound;

  /// Where the Notifications screen reads whether notifications are blocked.
  final PostDeeNotificationPermission _permission;
  final Duration _operationTimeout;
  final Duration _initializeTimeout;
  final Duration _permissionPromptTimeout;

  bool _started = false;
  late AuthSessionBinding _sessionBinding;
  bool _disposed = false;
  bool _permissionGranted = false;
  int _accountGeneration = 0;
  int _tokenRevision = 0;
  bool _needsTokenRotation = false;
  Future<void>? _rotationFuture;
  String? _ownerUserId;
  String? _latestToken;
  String? _registeredToken;
  AuthSession? _registeredSession;
  AuthSessionBinding? _registeredBinding;
  int _languageRevision = 0;
  int _registeredLanguageRevision = 0;
  PushNotificationMessage? _pendingInitialMessage;
  Future<void> _syncFuture = Future<void>.value();
  Future<void>? _startFuture;
  StreamSubscription<String>? _tokenSubscription;
  StreamSubscription<PushNotificationMessage>? _foregroundSubscription;
  StreamSubscription<PushNotificationMessage>? _openedSubscription;

  @override
  Future<void> initialize() async {
    final binding = _sessionStore.captureSession();
    // The bell waits for this call. Bound the app's own work, but not the time
    // the user spends reading a first-time system permission prompt.
    final work = Stopwatch()..start();
    Duration remaining() {
      final left = _initializeTimeout - work.elapsed;
      return left > Duration.zero ? left : Duration.zero;
    }

    try {
      await start().timeout(remaining());
      if (_disposed || !binding.isCurrent || !_sessionStore.session.isSignedIn) return;
      // Recheck permission on an explicit bell tap, including a previously
      // denied permission that the user later enabled in system settings.
      work.stop();
      // The Notifications screen keeps its "blocked" card hidden while the
      // prompt is open, and shows it if the member says no.
      bool? granted;
      _permission.promptStarted();
      try {
        granted =
            await _client.requestPermission().timeout(_permissionPromptTimeout);
      } finally {
        _permission.promptFinished(granted);
      }
      work.start();
      if (_disposed || !binding.isCurrent) return;
      _permissionGranted = granted;
      await _scheduleSync(reportErrors: true).timeout(remaining());
    } catch (_) {
      // An explicit bell tap reports failures only to the sign-in that began it.
      if (_disposed || !binding.isCurrent) return;
      rethrow;
    }
  }

  @override
  Future<void> start() => _startFuture ??= _start();

  Future<void> _start() async {
    if (_disposed) return;
    _started = true;
    _sessionBinding = _sessionStore.captureSession();
    _ownerUserId = _sessionStore.session.stableUserId;
    _sessionStore.addListener(_handleSessionChanged);
    _foregroundSubscription = _client.onForegroundMessage.listen(
      (message) => _handleMessage(message),
    );
    _openedSubscription = _client.onMessageOpenedApp.listen(
      (message) => _handleMessage(message, opened: true),
    );
    _permission.attach(
        read: _readPermission, onAllowedOnRecheck: _handleAllowedOnRecheck);
    _tokenSubscription = _client.onTokenRefresh.listen((_) {
      // A refresh event may have been queued before a logout or rotation. Read
      // the SDK's current token rather than trusting that event's old value.
      _latestToken = null;
      _tokenRevision += 1;
      unawaited(_scheduleSync());
    });
    try {
      _permissionGranted =
          await _client.hasPermission().timeout(_operationTimeout);
      _permission.report(_permissionGranted);
      final initial =
          await _client.getInitialMessage().timeout(_operationTimeout);
      if (!_disposed && initial != null) {
        _pendingInitialMessage = initial;
        _consumeInitialMessage();
      }
    } catch (_) {
      // Push is optional; unavailable platform services do not block the shell.
    }
    await _scheduleSync();
  }

  Future<bool> _readPermission() =>
      _client.hasPermission().timeout(_operationTimeout);

  /// The member turned notifications on in Settings and came back: register
  /// this device now instead of waiting for the next bell tap.
  void _handleAllowedOnRecheck() {
    if (_disposed || _permissionGranted) return;
    _permissionGranted = true;
    unawaited(_scheduleSync());
  }

  void _handleSessionChanged() {
    final session = _sessionStore.session;
    final owner = session.isSignedIn ? session.stableUserId : null;
    if (owner != _ownerUserId || !_sessionBinding.isCurrent) {
      if (_ownerUserId != null) {
        _needsTokenRotation = true;
        _latestToken = null;
        _tokenRevision += 1;
      }
      _ownerUserId = owner;
      _sessionBinding = _sessionStore.captureSession();
      _accountGeneration += 1;
      _center.clear();
      unawaited(_scheduleSync());
    }
    _consumeInitialMessage();
  }

  void _consumeInitialMessage() {
    final message = _pendingInitialMessage;
    final session = _sessionStore.session;
    if (message == null || !session.isSignedIn) return;
    _pendingInitialMessage = null;
    _handleMessage(message, opened: true);
  }

  @override
  Future<void> refreshRegisteredToken() {
    _languageRevision += 1;
    final binding = _registeredBinding;
    if (_disposed || !_started || _registeredToken == null ||
        binding == null || !binding.isCurrent ||
        !_sessionStore.session.isSignedIn) {
      return Future<void>.value();
    }
    return _scheduleSync(registeredBinding: binding);
  }

  Future<void> _scheduleSync({bool reportErrors = false,
      AuthSessionBinding? registeredBinding}) {
    final pending = _syncFuture.then((_) async {
      if (registeredBinding != null &&
          (!registeredBinding.isCurrent || _registeredToken == null)) {
        return;
      }
      await _syncAccount();
    });
    // Keep background delivery best-effort and the queue usable after failure.
    // An explicit request still receives its own failure for the shell's toast.
    _syncFuture = pending.catchError((_) {});
    return reportErrors ? pending : _syncFuture;
  }

  Future<void> _syncAccount() async {
    if (!_started || _disposed) return;
    final generation = _accountGeneration;
    final revision = _tokenRevision;
    final languageRevision = _languageRevision;
    final binding = _sessionStore.captureSession();
    final session = _sessionStore.session;
    final owner = session.isSignedIn ? session.stableUserId : null;
    final oldToken = _registeredToken;
    final oldSession = _registeredSession;
    if (oldToken != null &&
        (oldSession?.stableUserId != owner ||
            (_latestToken != null && oldToken != _latestToken))) {
      _registeredToken = null;
      _registeredSession = null;
      _registeredBinding = null;
      try {
        await _unregisterToken
            ?.call(oldToken, oldSession!)
            .timeout(_operationTimeout);
      } catch (_) {
        // The caller-scoped API and payload UID check remain safe on a retry.
      }
    }
    if (_needsTokenRotation) {
      await _rotateToken();
    }
    if (_disposed ||
        !binding.isCurrent ||
        generation != _accountGeneration ||
        revision != _tokenRevision ||
        owner == null ||
        !_permissionGranted) {
      return;
    }
    final token =
        (_latestToken ?? await _client.getToken().timeout(_operationTimeout))
            ?.trim();
    if (_disposed ||
        !binding.isCurrent ||
        generation != _accountGeneration ||
        revision != _tokenRevision ||
        token == null ||
        token.isEmpty) {
      return;
    }
    if (_registeredToken == token &&
        _registeredSession?.stableUserId == owner &&
        _registeredLanguageRevision == languageRevision) {
      return;
    }
    _latestToken = token;
    _registeredToken = token;
    _registeredSession = session;
    _registeredBinding = binding;
    _registeredLanguageRevision = languageRevision;
    _onToken?.call(token);
    final register = _registerToken;
    final boundRegister = _registerBoundToken;
    if (register == null && boundRegister == null) return;
    binding.ensureCurrent();
    final pending = boundRegister != null ? boundRegister(token, binding) : register!(token, session);
    // A timed-out request can still complete at the server. Clean up with its
    // original credentials, then reassert the current owner after completion.
    unawaited(pending.then((_) async {
      if (_disposed) return;
      if (generation == _accountGeneration) {
        // A timed-out metadata request can finish after a newer language was
        // saved. Reassert the latest language only for a current registration.
        if (languageRevision != _languageRevision &&
            _registeredToken != null && _registeredBinding?.isCurrent == true) {
          _registeredLanguageRevision = -1;
          await _scheduleSync();
        }
        return;
      }
      try {
        await _unregisterToken?.call(token, session).timeout(_operationTimeout);
      } catch (_) {}
      _registeredToken = null;
      _registeredSession = null;
      _registeredBinding = null;
      await _scheduleSync();
    }).catchError((_) {}));
    try {
      await pending.timeout(_operationTimeout);
    } catch (_) {
      if (_registeredToken == token &&
          _registeredSession?.stableUserId == owner) {
        _registeredToken = null;
        _registeredSession = null;
        _registeredBinding = null;
      }
      rethrow;
    }
  }

  Future<void> _rotateToken() async {
    var rotation = _rotationFuture;
    if (rotation == null) {
      rotation = _client.deleteToken();
      _rotationFuture = rotation;
      final currentRotation = rotation;
      unawaited(rotation.then<void>((_) {
        if (!identical(_rotationFuture, currentRotation)) return;
        _rotationFuture = null;
        _needsTokenRotation = false;
        _latestToken = null;
        if (!_disposed) unawaited(_scheduleSync());
      }, onError: (Object _, StackTrace __) {
        if (identical(_rotationFuture, currentRotation)) _rotationFuture = null;
      }));
    }
    // Keep sharing an unfinished SDK delete after the UI deadline. Registering
    // a new owner is blocked until token rotation succeeds.
    await rotation.timeout(_operationTimeout);
  }

  void _handleMessage(PushNotificationMessage message, {bool opened = false}) {
    final session = _sessionStore.session;
    final owner = session.userId;
    final recipient = message.userId;
    // UID is required: unscoped legacy payloads cannot safely identify the
    // owner of a message delayed across logout or an account switch.
    if (_disposed ||
        !session.isSignedIn ||
        owner == null || owner.trim().isEmpty ||
        recipient == null || recipient.trim().isEmpty || recipient != owner ||
        (!opened && !_permissionGranted)) {
      return;
    }
    final title = message.title.trim();
    final body = message.body.trim();

    if (title.isEmpty && body.isEmpty) {
      return;
    }

    final notification = PostDeeNotification(
      title: title,
      body: body,
      receivedAt: _now(),
      postId: message.postId,
      type: message.type,
      messageId: message.messageId,
    );
    if (opened) {
      // Opened from the notification shade: the member has seen it.
      _center.addOpened(notification);
    } else {
      _center.add(notification);
    }
    if (!opened) {
      _playResultSound(message);
      if (message.type == publishResultPushType ||
          notification.opensReminder ||
          notification.isFirstCommentResult) {
        _onForegroundPostResult?.call(PushNotificationMessage(
          title: title,
          body: body,
          postId: message.postId,
          userId: recipient,
          type: message.type,
          outcome: message.outcome,
          messageId: message.messageId,
        ));
      }
      return;
    }
    final postId = message.postId?.trim();
    // A due reminder opens where the member finishes it, before the
    // ordinary post branch would open its details.
    if (notification.opensReminder) {
      (_onOpenReminder ?? _onOpenPost)?.call(postId!);
    } else if (postId != null && postId.isNotEmpty) {
      _onOpenPost?.call(postId);
    } else if (notification.opensSupportChat) {
      _onOpenSupportChat?.call();
    } else if (notification.opensConnectChannels) {
      _onOpenConnectChannels?.call();
    } else if (notification.opensAdminConsole) {
      _onOpenAdminConsole?.call();
    }
  }

  /// A delivery result that arrives while the app is open sounds once; a tap
  /// that opened the app already got the phone's own notification sound.
  void _playResultSound(PushNotificationMessage message) {
    if (message.type != publishResultPushType) return;
    switch (message.outcome?.trim().toUpperCase()) {
      case 'PUBLISHED':
        _playSuccessSound();
      case 'PARTIAL_PUBLISHED' || 'FAILED':
        _playFailureSound();
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _center.clear();
    _sessionStore.removeListener(_handleSessionChanged);
    _permission.detach(_readPermission);
    await _foregroundSubscription?.cancel();
    await _openedSubscription?.cancel();
    await _tokenSubscription?.cancel();
    _foregroundSubscription = null;
    _openedSubscription = null;
  }
}

/// Real client wired to `FirebaseMessaging.instance`.
class FirebaseMessagingPackageClient implements FirebaseMessagingClient {
  FirebaseMessagingPackageClient({FirebaseMessaging? messaging})
      : _messaging = messaging ?? FirebaseMessaging.instance;

  final FirebaseMessaging _messaging;

  @override
  Future<bool> hasPermission() async {
    final status =
        (await _messaging.getNotificationSettings()).authorizationStatus;
    return status == AuthorizationStatus.authorized ||
        status == AuthorizationStatus.provisional;
  }

  @override
  Future<void> deleteToken() => _messaging.deleteToken();

  @override
  Future<PushNotificationMessage?> getInitialMessage() async {
    final message = await _messaging.getInitialMessage();
    return message == null ? null : pushNotificationMessageFromRemote(message);
  }

  @override
  Stream<String> get onTokenRefresh => _messaging.onTokenRefresh;

  @override
  Future<bool> requestPermission() async {
    final settings = await _messaging.requestPermission();
    final status = settings.authorizationStatus;

    return status == AuthorizationStatus.authorized ||
        status == AuthorizationStatus.provisional;
  }

  @override
  Future<String?> getToken() => _messaging.getToken();

  @override
  Stream<PushNotificationMessage> get onForegroundMessage =>
      FirebaseMessaging.onMessage.map(pushNotificationMessageFromRemote);

  @override
  Stream<PushNotificationMessage> get onMessageOpenedApp =>
      FirebaseMessaging.onMessageOpenedApp
          .map(pushNotificationMessageFromRemote);
}

/// Builds the push messaging gateway for the current configuration. Returns the
/// real FCM gateway only when Firebase Auth is enabled and initialized;
/// otherwise a no-op gateway so local dev and tests are unaffected.
PushMessagingGateway createPushMessagingGatewayFromConfig({
  bool enableFirebaseAuth = AppConfig.enableFirebaseAuth,
  FirebaseBootstrapResult? firebaseBootstrapResult,
  PostDeeNotificationCenter? center,
  void Function(String token)? onToken,
  Future<void> Function(String token, AuthSession session)? registerToken,
  Future<void> Function(String token, AuthSessionBinding binding)? registerBoundToken,
  Future<void> Function(String token, AuthSession session)? unregisterToken,
  void Function(String postId)? onOpenPost,
  void Function(String postId)? onOpenReminder,
  void Function()? onOpenSupportChat,
  void Function()? onOpenConnectChannels,
  void Function()? onOpenAdminConsole,
  void Function(PushNotificationMessage message)? onForegroundPostResult,
  PostDeeAuthSessionStore? sessionStore,
}) {
  if (!enableFirebaseAuth) {
    return const DisabledPushMessagingGateway();
  }

  final bootstrap =
      firebaseBootstrapResult ?? FirebaseBootstrapResult.initialized;

  if (!bootstrap.isInitialized) {
    return const DisabledPushMessagingGateway();
  }

  return FirebasePushMessagingGateway(
    client: FirebaseMessagingPackageClient(),
    center: center,
    sessionStore: sessionStore,
    onToken: onToken,
    registerToken: registerToken,
    registerBoundToken: registerBoundToken,
    unregisterToken: unregisterToken,
    onOpenPost: onOpenPost,
    onOpenReminder: onOpenReminder,
    onOpenSupportChat: onOpenSupportChat,
    onOpenConnectChannels: onOpenConnectChannels,
    onOpenAdminConsole: onOpenAdminConsole,
    onForegroundPostResult: onForegroundPostResult,
  );
}
