import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/auth/firebase_bootstrap.dart';
import 'package:postdee_mobile/features/notifications/firebase_push_messaging_gateway.dart';
import 'package:postdee_mobile/features/notifications/push_messaging_gateway.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';

class FakeFirebaseMessagingClient implements FirebaseMessagingClient {
  FakeFirebaseMessagingClient({
    this.permissionGranted = true,
    this.token = 'device-token',
    this.initialMessage,
  });

  bool permissionGranted;
  String? token;
  final PushNotificationMessage? initialMessage;
  Future<bool> Function()? permissionHandler;
  Future<String?> Function()? tokenHandler;
  // In-memory streams of a fake that lives for one test; the gateway under
  // test cancels its listeners, and nothing is left open across tests.
  // ignore: close_sinks
  final foreground = StreamController<PushNotificationMessage>.broadcast();
  // ignore: close_sinks
  final opened = StreamController<PushNotificationMessage>.broadcast();
  // ignore: close_sinks
  final refreshed = StreamController<String>.broadcast();
  var permissionRequests = 0;
  var tokenDeletes = 0;

  @override
  Future<bool> hasPermission() async => permissionGranted;

  @override
  Future<PushNotificationMessage?> getInitialMessage() async => initialMessage;

  @override
  Stream<String> get onTokenRefresh => refreshed.stream;

  @override
  Future<void> deleteToken() async {
    tokenDeletes += 1;
    token = 'rotated-device-token-$tokenDeletes';
  }

  @override
  Future<bool> requestPermission() async {
    permissionRequests += 1;
    return permissionHandler == null
        ? permissionGranted
        : await permissionHandler!();
  }

  @override
  Future<String?> getToken() async =>
      tokenHandler == null ? token : await tokenHandler!();

  @override
  Stream<PushNotificationMessage> get onForegroundMessage => foreground.stream;

  @override
  Stream<PushNotificationMessage> get onMessageOpenedApp => opened.stream;
}

class _RetryRotationClient extends FakeFirebaseMessagingClient {
  var attempts = 0;
  @override
  Future<void> deleteToken() async {
    attempts += 1;
    if (attempts == 1) throw StateError('SDK offline');
    await super.deleteToken();
  }
}

void main() {
  test('push without title stores an empty title for presentation localization',
      () async {
    final sessions = PostDeeAuthSessionStore(
        initialSession: const AuthSession(userId: 'owner', idToken: 'token'));
    final client = FakeFirebaseMessagingClient();
    final center = PostDeeNotificationCenter();
    final gateway = FirebasePushMessagingGateway(
        client: client,
        center: center,
        sessionStore: sessions,
        registerToken: (_, __) async {});
    addTearDown(gateway.dispose);
    await gateway.start();
    client.foreground.add(const PushNotificationMessage(
        title: '', body: 'Body', userId: 'owner', postId: 'post'));
    await Future<void>.delayed(Duration.zero);
    expect(center.items.single.title, isEmpty);
    expect(center.items.single.body, 'Body');
    expect(center.items.single.postId, 'post');
  });

  test('language refresh only re-registers a token in its current signed-in session', () async {
    final sessions = PostDeeAuthSessionStore();
    final client = FakeFirebaseMessagingClient();
    final registrations = <({String token, String language, AuthSessionBinding binding})>[];
    var language = 'th';
    final gateway = FirebasePushMessagingGateway(
      client: client, sessionStore: sessions,
      registerBoundToken: (token, binding) async {
        registrations.add((token: token, language: language, binding: binding));
      },
    );
    addTearDown(gateway.dispose);
    await gateway.refreshRegisteredToken();
    await gateway.start();
    await gateway.refreshRegisteredToken();
    expect(registrations, isEmpty);
    sessions.signIn(const AuthSession(userId: 'owner', idToken: 'token'));
    await gateway.initialize();
    expect(registrations.map((item) => item.language), ['th']);
    language = 'en';
    await gateway.refreshRegisteredToken();
    expect(registrations.map((item) => item.language), ['th', 'en']);
    expect(registrations.last.token, registrations.first.token);
    expect(registrations.last.binding.isCurrent, isTrue);
    expect(client.tokenDeletes, 0);
    sessions.clear();
    await gateway.refreshRegisteredToken();
    expect(registrations, hasLength(2));
    expect(registrations.last.binding.isCurrent, isFalse);
  });

  test('language refresh does not initialize a denied or failed registration', () async {
    final client = FakeFirebaseMessagingClient(permissionGranted: false);
    final sessions = PostDeeAuthSessionStore(initialSession:
        const AuthSession(userId: 'owner', idToken: 'token'));
    var registrations = 0;
    final gateway = FirebasePushMessagingGateway(client: client, sessionStore: sessions,
      registerBoundToken: (_, __) async {
        registrations++;
        throw StateError('fixture unavailable');
      });
    addTearDown(gateway.dispose);
    await gateway.start();
    await gateway.refreshRegisteredToken();
    expect(registrations, 0);
    expect(client.permissionRequests, 0);
    client.permissionGranted = true;
    await expectLater(gateway.initialize(), throwsStateError);
    await gateway.refreshRegisteredToken();
    expect(registrations, 1);
  });

  test('queued language refresh cannot rebind an old same-UID sign-in', () async {
    final sessions = PostDeeAuthSessionStore(initialSession:
        const AuthSession(userId: 'owner', idToken: 'token'));
    final client = FakeFirebaseMessagingClient();
    final bindings = <AuthSessionBinding>[];
    final gateway = FirebasePushMessagingGateway(client: client, sessionStore: sessions,
      registerBoundToken: (_, binding) async => bindings.add(binding));
    addTearDown(gateway.dispose);
    await gateway.start();
    final refresh = gateway.refreshRegisteredToken();
    sessions.signIn(const AuthSession(userId: 'owner', idToken: 'new-token'));
    await refresh;
    await gateway.initialize();
    expect(bindings, hasLength(2));
    expect(bindings.first.isCurrent, isFalse);
    expect(bindings.last.isCurrent, isTrue);
    expect(client.tokenDeletes, 1);
  });

  test('late language registration reasserts the latest registered language', () async {
    final sessions = PostDeeAuthSessionStore(initialSession:
        const AuthSession(userId: 'owner', idToken: 'token'));
    final late = Completer<void>();
    var language = 'th';
    String? storedLanguage;
    final registrations = <String>[];
    final gateway = FirebasePushMessagingGateway(
      client: FakeFirebaseMessagingClient(), sessionStore: sessions,
      operationTimeout: const Duration(milliseconds: 10),
      registerBoundToken: (_, __) async {
        final sentLanguage = language;
        registrations.add(sentLanguage);
        if (registrations.length == 2) await late.future;
        storedLanguage = sentLanguage;
      },
    );
    addTearDown(gateway.dispose);
    await gateway.start();
    language = 'en';
    await gateway.refreshRegisteredToken();
    language = 'th';
    await gateway.refreshRegisteredToken();
    await gateway.initialize();
    expect(storedLanguage, 'th');
    late.complete();
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(storedLanguage, 'th');
    expect(registrations, ['th', 'en', 'th', 'th']);
  });

  test('recipientless push cannot belong to a session without a stable UID', () async {
    final sessions = PostDeeAuthSessionStore(initialSession: const AuthSession(idToken: 'token'));
    final client = FakeFirebaseMessagingClient();
    final center = PostDeeNotificationCenter();
    final gateway = FirebasePushMessagingGateway(client: client, center: center, sessionStore: sessions);
    await gateway.start();
    client.foreground.add(const PushNotificationMessage(title: 'legacy', body: 'unscoped'));
    await Future<void>.delayed(Duration.zero);
    expect(center.items, isEmpty);
    await gateway.dispose();
  });

  test('a failed SDK rotation blocks new ownership until a retry succeeds',
      () async {
    final client = _RetryRotationClient();
    final session = PostDeeAuthSessionStore(
        initialSession: const AuthSession(userId: 'owner', idToken: 'token'));
    final registrations = <String>[];
    final gateway = FirebasePushMessagingGateway(
      client: client,
      sessionStore: session,
      center: PostDeeNotificationCenter(),
      registerToken: (token, owner) async =>
          registrations.add('${owner.userId}:$token'),
    );
    await gateway.start();
    session.signIn(const AuthSession(userId: 'other', idToken: 'other-token'));
    await Future<void>.delayed(Duration.zero);
    expect(registrations, ['owner:device-token']);
    await gateway.initialize();
    expect(client.attempts, 2);
    expect(registrations.last, 'other:rotated-device-token-1');
    await gateway.dispose();
  });
  test('fast logout and switch rotates the OS token even if unregister fails',
      () async {
    final client = FakeFirebaseMessagingClient();
    final session = PostDeeAuthSessionStore(
        initialSession: const AuthSession(userId: 'owner', idToken: 'token'));
    final registrations = <String>[];
    final gateway = FirebasePushMessagingGateway(
      client: client,
      sessionStore: session,
      center: PostDeeNotificationCenter(),
      registerToken: (token, owner) async =>
          registrations.add('${owner.userId}:$token'),
      unregisterToken: (_, __) async => throw StateError('offline'),
    );
    await gateway.start();
    session.clear();
    session.signIn(const AuthSession(userId: 'other', idToken: 'other-token'));
    await Future<void>.delayed(Duration.zero);
    expect(client.tokenDeletes, 1);
    expect(registrations.last, 'other:rotated-device-token-1');
    client.refreshed.add('stale-owner-token');
    await Future<void>.delayed(Duration.zero);
    expect(registrations.last, 'other:rotated-device-token-1');
    expect(registrations.any((value) => value.contains('stale-owner-token')),
        isFalse);
    await gateway.dispose();
  });
  test('a late timed-out registration reasserts the current account', () async {
    const ownerSession = AuthSession(userId: 'owner', idToken: 'owner-token');
    final store = PostDeeAuthSessionStore(initialSession: ownerSession);
    final pending = Completer<void>();
    final registrations = <String>[];
    final removals = <String>[];
    final gateway = FirebasePushMessagingGateway(
      client: FakeFirebaseMessagingClient(),
      center: PostDeeNotificationCenter(),
      sessionStore: store,
      operationTimeout: const Duration(milliseconds: 10),
      registerToken: (token, session) {
        registrations.add(session.userId!);
        return session.userId == 'owner'
            ? pending.future
            : Future<void>.value();
      },
      unregisterToken: (token, session) async => removals.add(session.userId!),
    );
    await gateway.start();
    store.signIn(const AuthSession(userId: 'other', idToken: 'other-token'));
    await Future<void>.delayed(Duration.zero);
    expect(registrations.last, 'other');
    pending.complete();
    await Future<void>.delayed(Duration.zero);
    expect(removals, contains('owner'));
    expect(registrations, ['owner', 'other', 'other']);
    await gateway.dispose();
  });
  test('a failed device registration can retry on the next bell tap', () async {
    var registrations = 0;
    final gateway = FirebasePushMessagingGateway(
      client: FakeFirebaseMessagingClient(),
      sessionStore: PostDeeAuthSessionStore(
          initialSession:
              const AuthSession(userId: 'owner', idToken: 'owner-token')),
      center: PostDeeNotificationCenter(),
      registerToken: (_, __) async {
        registrations += 1;
        if (registrations == 1) throw StateError('offline');
      },
    );
    await gateway.start();
    await gateway.initialize();
    expect(registrations, 2);
    await gateway.dispose();
  });
  test('explicit initialization reports registration failure and can retry',
      () async {
    final failure = StateError('registration unavailable');
    var unavailable = true;
    var registrations = 0;
    final gateway = FirebasePushMessagingGateway(
      client: FakeFirebaseMessagingClient(),
      sessionStore: PostDeeAuthSessionStore(
          initialSession:
              const AuthSession(userId: 'owner', idToken: 'owner-token')),
      center: PostDeeNotificationCenter(),
      registerToken: (_, __) async {
        registrations += 1;
        if (unavailable) throw failure;
      },
    );
    addTearDown(gateway.dispose);

    // Starting authorized delivery in the background must remain best-effort.
    await gateway.start();
    await expectLater(gateway.initialize(), throwsA(same(failure)));
    expect(registrations, 2);

    unavailable = false;
    await gateway.initialize();
    expect(registrations, 3);
  });
  test('a token refresh failure stays best-effort and permits a bell retry',
      () async {
    final client = FakeFirebaseMessagingClient();
    var unavailable = false;
    final registrations = <String>[];
    final gateway = FirebasePushMessagingGateway(
      client: client,
      sessionStore: PostDeeAuthSessionStore(
          initialSession:
              const AuthSession(userId: 'owner', idToken: 'owner-token')),
      center: PostDeeNotificationCenter(),
      registerToken: (token, _) async {
        registrations.add(token);
        if (unavailable) throw StateError('registration unavailable');
      },
    );
    addTearDown(gateway.dispose);
    await gateway.start();

    unavailable = true;
    client.token = 'refreshed-token';
    client.refreshed.add('refreshed-token');
    await Future<void>.delayed(Duration.zero);
    expect(registrations, ['device-token', 'refreshed-token']);

    unavailable = false;
    await gateway.initialize();
    expect(registrations,
        ['device-token', 'refreshed-token', 'refreshed-token']);
  });
  test('an old sign-in registration failure cannot reject a later session',
      () async {
    final sessions = PostDeeAuthSessionStore(
        initialSession:
            const AuthSession(userId: 'owner', idToken: 'owner-token'));
    final client = FakeFirebaseMessagingClient(permissionGranted: false);
    final pending = Completer<void>();
    final entered = Completer<void>();
    final registrations = <String>[];
    final gateway = FirebasePushMessagingGateway(
      client: client,
      sessionStore: sessions,
      center: PostDeeNotificationCenter(),
      registerToken: (_, session) {
        registrations.add(session.userId!);
        if (session.userId == 'owner') {
          entered.complete();
          return pending.future;
        }
        return Future<void>.value();
      },
    );
    addTearDown(gateway.dispose);
    await gateway.start();
    client.permissionGranted = true;
    final initializing = gateway.initialize();
    await entered.future;

    sessions.signIn(const AuthSession(userId: 'next', idToken: 'next-token'));
    pending.completeError(StateError('old account registration unavailable'));
    await initializing;
    await Future<void>.delayed(Duration.zero);
    expect(registrations, ['owner', 'next']);
  });
  test('explicit registration timeout is surfaced and the next bell can retry',
      () async {
    final client = FakeFirebaseMessagingClient(permissionGranted: false);
    final pending = Completer<void>();
    var registrations = 0;
    final gateway = FirebasePushMessagingGateway(
      client: client,
      sessionStore: PostDeeAuthSessionStore(
          initialSession:
              const AuthSession(userId: 'owner', idToken: 'owner-token')),
      center: PostDeeNotificationCenter(),
      operationTimeout: const Duration(milliseconds: 10),
      registerToken: (_, __) {
        registrations += 1;
        return registrations == 1 ? pending.future : Future<void>.value();
      },
    );
    addTearDown(gateway.dispose);
    await gateway.start();
    client.permissionGranted = true;

    await expectLater(gateway.initialize(), throwsA(isA<TimeoutException>()));
    pending.complete();
    await gateway.initialize();
    expect(registrations, 2);
  });
  test('concurrent initialization registers a successful device only once',
      () async {
    final client = FakeFirebaseMessagingClient(permissionGranted: false);
    final pending = Completer<void>();
    final entered = Completer<void>();
    var registrations = 0;
    final gateway = FirebasePushMessagingGateway(
      client: client,
      sessionStore: PostDeeAuthSessionStore(
          initialSession:
              const AuthSession(userId: 'owner', idToken: 'owner-token')),
      center: PostDeeNotificationCenter(),
      registerToken: (_, __) {
        registrations += 1;
        entered.complete();
        return pending.future;
      },
    );
    addTearDown(gateway.dispose);
    await gateway.start();
    client.permissionGranted = true;

    final first = gateway.initialize();
    final second = gateway.initialize();
    await entered.future;
    expect(registrations, 1);
    pending.complete();
    await Future.wait([first, second]);
    expect(registrations, 1);
  });
  test('a slow permission answer does not spend the explicit work budget',
      () async {
    final answer = Completer<bool>();
    final client = FakeFirebaseMessagingClient(permissionGranted: false)
      ..permissionHandler = () => answer.future;
    var registrations = 0;
    final gateway = FirebasePushMessagingGateway(
      client: client,
      sessionStore: PostDeeAuthSessionStore(
          initialSession:
              const AuthSession(userId: 'owner', idToken: 'owner-token')),
      center: PostDeeNotificationCenter(),
      initializeTimeout: const Duration(milliseconds: 20),
      registerToken: (_, __) async => registrations += 1,
    );
    addTearDown(gateway.dispose);
    await gateway.start();

    final initializing = gateway.initialize();
    // The user reads the system prompt for longer than the app's own budget.
    await Future<void>.delayed(const Duration(milliseconds: 60));
    answer.complete(true);
    await initializing;
    expect(registrations, 1);
  });
  test('explicit initialization still bounds work after the permission answer',
      () async {
    final client = FakeFirebaseMessagingClient(permissionGranted: false);
    final pending = Completer<void>();
    final gateway = FirebasePushMessagingGateway(
      client: client,
      sessionStore: PostDeeAuthSessionStore(
          initialSession:
              const AuthSession(userId: 'owner', idToken: 'owner-token')),
      center: PostDeeNotificationCenter(),
      initializeTimeout: const Duration(milliseconds: 20),
      registerToken: (_, __) => pending.future,
    );
    addTearDown(gateway.dispose);
    await gateway.start();
    client.permissionGranted = true;

    await expectLater(gateway.initialize(), throwsA(isA<TimeoutException>()));
    pending.complete();
  });
  test('an unanswered permission prompt is eventually reported', () async {
    final client = FakeFirebaseMessagingClient(permissionGranted: false)
      ..permissionHandler = () => Completer<bool>().future;
    var registrations = 0;
    final gateway = FirebasePushMessagingGateway(
      client: client,
      sessionStore: PostDeeAuthSessionStore(
          initialSession:
              const AuthSession(userId: 'owner', idToken: 'owner-token')),
      center: PostDeeNotificationCenter(),
      permissionPromptTimeout: const Duration(milliseconds: 20),
      registerToken: (_, __) async => registrations += 1,
    );
    addTearDown(gateway.dispose);
    await gateway.start();

    await expectLater(gateway.initialize(), throwsA(isA<TimeoutException>()));
    expect(registrations, 0);
  });
  const owner = AuthSession(userId: 'owner', idToken: 'owner-token');
  test('push rebinds refreshed tokens and isolates account changes', () async {
    final store = PostDeeAuthSessionStore(initialSession: owner);
    final center = PostDeeNotificationCenter();
    final client = FakeFirebaseMessagingClient();
    final bindings = <String>[];
    final removals = <String>[];
    final gateway = FirebasePushMessagingGateway(
      client: client,
      center: center,
      sessionStore: store,
      registerToken: (token, session) async =>
          bindings.add('${session.userId}:$token'),
      unregisterToken: (token, session) async =>
          removals.add('${session.userId}:$token'),
    );
    await gateway.start();
    expect(client.permissionRequests, 0);
    expect(bindings, ['owner:device-token']);
    client.token = 'new-token';
    client.refreshed.add('new-token');
    await Future<void>.delayed(Duration.zero);
    expect(bindings.last, 'owner:new-token');
    client.foreground.add(const PushNotificationMessage(
        title: 'owner', body: '', userId: 'owner', postId: 'post-1'));
    await Future<void>.delayed(Duration.zero);
    expect(center.items.single.postId, 'post-1');
    store.signIn(const AuthSession(userId: 'other', idToken: 'other-token'));
    expect(center.items, isEmpty);
    await Future<void>.delayed(Duration.zero);
    client.foreground.add(const PushNotificationMessage(
        title: 'old owner', body: '', userId: 'owner'));
    await Future<void>.delayed(Duration.zero);
    expect(center.items, isEmpty);
    expect(bindings.last, startsWith('other:'));
    expect(removals, contains('owner:new-token'));
    store.clear();
    await Future<void>.delayed(Duration.zero);
    expect(client.tokenDeletes, 2);
    await gateway.dispose();
  });

  test('cold-start tap keeps post identity and opens once for matching account',
      () async {
    final store = PostDeeAuthSessionStore();
    final openedPosts = <String>[];
    final gateway = FirebasePushMessagingGateway(
      client: FakeFirebaseMessagingClient(
          initialMessage: const PushNotificationMessage(
        title: 'published',
        body: 'done',
        postId: 'post-1',
        userId: 'owner',
      )),
      center: PostDeeNotificationCenter(),
      sessionStore: store,
      onOpenPost: openedPosts.add,
    );
    await gateway.start();
    expect(openedPosts, isEmpty);
    store.signIn(owner);
    await Future<void>.delayed(Duration.zero);
    expect(openedPosts, ['post-1']);
    store.updateDisplayName('Name');
    expect(openedPosts, ['post-1']);
    await gateway.dispose();
  });

  test('cold-start tap is discarded for the first mismatched signed-in owner',
      () async {
    final store = PostDeeAuthSessionStore();
    final center = PostDeeNotificationCenter();
    final openedPosts = <String>[];
    final gateway = FirebasePushMessagingGateway(
      client: FakeFirebaseMessagingClient(
          initialMessage: const PushNotificationMessage(
        title: 'published',
        body: 'done',
        postId: 'owner-post',
        userId: 'owner',
      )),
      center: center,
      sessionStore: store,
      onOpenPost: openedPosts.add,
    );
    await gateway.start();
    store.signIn(const AuthSession(userId: 'other', idToken: 'other-token'));
    await Future<void>.delayed(Duration.zero);
    expect(openedPosts, isEmpty);
    expect(center.items, isEmpty);
    store.clear();
    store.signIn(owner);
    await Future<void>.delayed(Duration.zero);
    expect(openedPosts, isEmpty);
    expect(center.items, isEmpty);
    await gateway.dispose();
  });

  test('messages received after logout are discarded rather than deferred',
      () async {
    final store = PostDeeAuthSessionStore(initialSession: owner);
    final center = PostDeeNotificationCenter();
    final client = FakeFirebaseMessagingClient();
    final openedPosts = <String>[];
    final gateway = FirebasePushMessagingGateway(
      client: client,
      center: center,
      sessionStore: store,
      onOpenPost: openedPosts.add,
    );
    await gateway.start();
    store.clear();
    const message = PushNotificationMessage(
        title: 'published',
        body: 'done',
        postId: 'owner-post',
        userId: 'owner');
    client.foreground.add(message);
    client.opened.add(message);
    await Future<void>.delayed(Duration.zero);
    store.signIn(owner);
    await Future<void>.delayed(Duration.zero);
    expect(openedPosts, isEmpty);
    expect(center.items, isEmpty);
    await gateway.dispose();
  });

  test('tapping a team reply push opens the support chat, not a post',
      () async {
    final store = PostDeeAuthSessionStore(initialSession: owner);
    final center = PostDeeNotificationCenter();
    final client = FakeFirebaseMessagingClient();
    final openedPosts = <String>[];
    var chatOpens = 0;
    final gateway = FirebasePushMessagingGateway(
      client: client,
      center: center,
      sessionStore: store,
      onOpenPost: openedPosts.add,
      onOpenSupportChat: () => chatOpens += 1,
    );
    await gateway.start();
    const reply = PushNotificationMessage(
        title: 'The PostDee team replied',
        body: 'Tap to read the reply in your support chat.',
        userId: 'owner',
        type: supportReplyPushType);

    client.opened.add(reply);
    await Future<void>.delayed(Duration.zero);
    expect(chatOpens, 1);
    expect(openedPosts, isEmpty);
    expect(center.items.single.type, supportReplyPushType);
    expect(center.items.single.opensSupportChat, isTrue);

    // A reply that arrives while the app is open is listed, not opened.
    client.foreground.add(reply);
    await Future<void>.delayed(Duration.zero);
    expect(chatOpens, 1);
    expect(center.items, hasLength(2));

    // A delivery result still opens its post and never the chat.
    client.opened.add(const PushNotificationMessage(
        title: 'Video delivered',
        body: 'done',
        postId: 'post-1',
        userId: 'owner',
        type: 'publish_result'));
    await Future<void>.delayed(Duration.zero);
    expect(openedPosts, ['post-1']);
    expect(chatOpens, 1);
    expect(center.items.first.opensSupportChat, isFalse);

    // Another account's reply cannot open this account's chat.
    client.opened.add(const PushNotificationMessage(
        title: 'The PostDee team replied',
        body: 'Tap to read the reply in your support chat.',
        userId: 'someone-else',
        type: supportReplyPushType));
    await Future<void>.delayed(Duration.zero);
    expect(chatOpens, 1);
    await gateway.dispose();
  });

  test('tapping an account-set cleanup push opens Connect channels for its owner',
      () async {
    final store = PostDeeAuthSessionStore(initialSession: owner);
    final center = PostDeeNotificationCenter();
    final client = FakeFirebaseMessagingClient();
    final openedPosts = <String>[];
    var chatOpens = 0;
    var connectionOpens = 0;
    final gateway = FirebasePushMessagingGateway(
      client: client,
      center: center,
      sessionStore: store,
      onOpenPost: openedPosts.add,
      onOpenSupportChat: () => chatOpens += 1,
      onOpenConnectChannels: () => connectionOpens += 1,
    );
    await gateway.start();
    const warning = PushNotificationMessage(
        title: 'Account 2 will be disconnected soon',
        body: 'Open PostDee to keep it.',
        userId: 'owner',
        type: socialAccountSetCleanupPushType);

    client.opened.add(warning);
    await Future<void>.delayed(Duration.zero);
    expect(connectionOpens, 1);
    expect(chatOpens, 0);
    expect(openedPosts, isEmpty);
    expect(center.items.single.opensConnectChannels, isTrue);
    expect(center.items.single.opensSupportChat, isFalse);

    // A notice that arrives while the app is open is listed, not opened.
    client.foreground.add(warning);
    await Future<void>.delayed(Duration.zero);
    expect(connectionOpens, 1);
    expect(center.items, hasLength(2));

    // Another account's notice never opens this account's connections.
    client.opened.add(const PushNotificationMessage(
        title: 'Account 2 was disconnected',
        body: 'You can connect again any time.',
        userId: 'someone-else',
        type: socialAccountSetCleanupPushType));
    await Future<void>.delayed(Duration.zero);
    expect(connectionOpens, 1);
    expect(center.items, hasLength(2));
    await gateway.dispose();
  });

  test('tapping a channel-moved push opens Connect channels for its owner',
      () async {
    final center = PostDeeNotificationCenter();
    final client = FakeFirebaseMessagingClient();
    final openedPosts = <String>[];
    var connectionOpens = 0;
    final gateway = FirebasePushMessagingGateway(
      client: client,
      center: center,
      sessionStore: PostDeeAuthSessionStore(initialSession: owner),
      onOpenPost: openedPosts.add,
      onOpenSupportChat: () {},
      onOpenConnectChannels: () => connectionOpens += 1,
    );
    await gateway.start();
    // The server's type (socialMovedNotice in apps/api).
    expect(socialConnectionMovedPushType, 'social_connection_moved');
    client.opened.add(const PushNotificationMessage(
        title: 'TikTok moved',
        body: 'This account is now connected to another PostDee account.',
        userId: 'owner',
        type: socialConnectionMovedPushType));
    await Future<void>.delayed(Duration.zero);
    expect(connectionOpens, 1);
    expect(openedPosts, isEmpty);
    expect(center.items.single.opensConnectChannels, isTrue);
    await gateway.dispose();
  });

  test('tapping a channel-disconnected push opens Connect channels for its owner',
      () async {
    final store = PostDeeAuthSessionStore(initialSession: owner);
    final center = PostDeeNotificationCenter();
    final client = FakeFirebaseMessagingClient();
    final openedPosts = <String>[];
    var chatOpens = 0;
    var connectionOpens = 0;
    final gateway = FirebasePushMessagingGateway(
      client: client,
      center: center,
      sessionStore: store,
      onOpenPost: openedPosts.add,
      onOpenSupportChat: () => chatOpens += 1,
      onOpenConnectChannels: () => connectionOpens += 1,
    );
    await gateway.start();
    expect(socialConnectionDisconnectedPushType, 'social_connection_disconnected');
    const disconnected = PushNotificationMessage(
        title: 'Instagram disconnected',
        body: 'Your Instagram account lost its connection. Tap to reconnect it '
            'so your scheduled posts go out on time.',
        userId: 'owner',
        type: socialConnectionDisconnectedPushType);

    client.opened.add(disconnected);
    await Future<void>.delayed(Duration.zero);
    expect(connectionOpens, 1);
    expect(chatOpens, 0);
    expect(openedPosts, isEmpty);
    expect(center.items.single.opensConnectChannels, isTrue);
    expect(center.items.single.opensSupportChat, isFalse);
    expect(center.items.single.opensAdminConsole, isFalse);

    // Another account's notice never opens this account's connections.
    client.opened.add(const PushNotificationMessage(
        title: 'TikTok disconnected',
        body: 'Tap to reconnect it.',
        userId: 'someone-else',
        type: socialConnectionDisconnectedPushType));
    await Future<void>.delayed(Duration.zero);
    expect(connectionOpens, 1);
    expect(center.items, hasLength(1));
    await gateway.dispose();
  });

  test('tapping a capacity alert push opens the admin console for its owner',
      () async {
    final store = PostDeeAuthSessionStore(initialSession: owner);
    final center = PostDeeNotificationCenter();
    final client = FakeFirebaseMessagingClient();
    final openedPosts = <String>[];
    var chatOpens = 0;
    var connectionOpens = 0;
    var adminOpens = 0;
    final gateway = FirebasePushMessagingGateway(
      client: client,
      center: center,
      sessionStore: store,
      onOpenPost: openedPosts.add,
      onOpenSupportChat: () => chatOpens += 1,
      onOpenConnectChannels: () => connectionOpens += 1,
      onOpenAdminConsole: () => adminOpens += 1,
    );
    await gateway.start();
    const alert = PushNotificationMessage(
        title: 'Starter sales near the limit',
        body: '45 of 50 sold',
        userId: 'owner',
        type: teamCapacityAlertPushType);

    client.opened.add(alert);
    await Future<void>.delayed(Duration.zero);
    expect(adminOpens, 1);
    expect(connectionOpens, 0);
    expect(chatOpens, 0);
    expect(openedPosts, isEmpty);
    expect(center.items.single.opensAdminConsole, isTrue);
    expect(center.items.single.opensConnectChannels, isFalse);
    expect(center.items.single.opensSupportChat, isFalse);

    // An alert that arrives while the app is open is listed, not opened.
    client.foreground.add(alert);
    await Future<void>.delayed(Duration.zero);
    expect(adminOpens, 1);
    expect(center.items, hasLength(2));

    // Another account's alert never opens anything on this phone.
    client.opened.add(const PushNotificationMessage(
        title: 'Starter sales near the limit',
        body: '45 of 50 sold',
        userId: 'someone-else',
        type: teamCapacityAlertPushType));
    await Future<void>.delayed(Duration.zero);
    expect(adminOpens, 1);
    expect(center.items, hasLength(2));
    await gateway.dispose();
  });

  // Outside review 2026-12-10: a push opened from the phone's notification
  // shade left the bell showing it unread.
  test('a push opened from the notification shade is already read', () async {
    final store = PostDeeAuthSessionStore(initialSession: owner);
    final center = PostDeeNotificationCenter();
    final client = FakeFirebaseMessagingClient();
    final openedPosts = <String>[];
    final gateway = FirebasePushMessagingGateway(
      client: client,
      center: center,
      sessionStore: store,
      onOpenPost: openedPosts.add,
    );
    await gateway.start();

    client.opened.add(const PushNotificationMessage(
        title: 'Video delivered',
        body: 'done',
        postId: 'post-1',
        userId: 'owner',
        type: 'publish_result',
        messageId: 'm-opened'));
    await Future<void>.delayed(Duration.zero);
    expect(openedPosts, ['post-1']);
    expect(center.items, hasLength(1));
    expect(center.hasUnread, isFalse);

    // One that arrives while the app is open still waits in the bell.
    client.foreground.add(const PushNotificationMessage(
        title: 'Video delivered',
        body: 'done',
        postId: 'post-2',
        userId: 'owner',
        type: 'publish_result',
        messageId: 'm-foreground'));
    await Future<void>.delayed(Duration.zero);
    expect(center.items, hasLength(2));
    expect(center.hasUnread, isTrue);
    expect(center.isUnread(center.items.last), isFalse);
    await gateway.dispose();
  });

  test('opening a push already listed marks that entry read, once', () {
    final center = PostDeeNotificationCenter();
    final saved = PostDeeNotification(
        title: 'Video delivered',
        body: 'done',
        receivedAt: DateTime.utc(2026, 12, 10, 3),
        postId: 'post-1',
        messageId: 'm-1');
    center.add(saved);
    expect(center.hasUnread, isTrue);

    center.addOpened(PostDeeNotification(
        title: 'Video delivered',
        body: 'done',
        receivedAt: DateTime.utc(2026, 12, 10, 3, 5),
        postId: 'post-1',
        messageId: 'm-1'));
    expect(center.items, [saved]);
    expect(center.hasUnread, isFalse);

    // Opening it again changes nothing.
    var changes = 0;
    center.addListener(() => changes += 1);
    center.addOpened(saved);
    expect(changes, 0);
    expect(center.items, hasLength(1));
  });

  test('only a capacity alert opens the admin console', () {
    PostDeeNotification notice(String? type) => PostDeeNotification(
        title: 't', body: 'b', receivedAt: DateTime(2026, 12, 7), type: type);
    expect(teamCapacityAlertPushType, 'team_capacity_alert');
    expect(notice(teamCapacityAlertPushType).opensAdminConsole, isTrue);
    for (final type in [null, 'publish_result', supportReplyPushType, socialAccountSetCleanupPushType,
        socialConnectionDisconnectedPushType]) {
      expect(notice(type).opensAdminConsole, isFalse, reason: '$type');
    }
  });

  test('cold-start team reply tap opens the chat once the owner signs in',
      () async {
    final store = PostDeeAuthSessionStore();
    var chatOpens = 0;
    final gateway = FirebasePushMessagingGateway(
      client: FakeFirebaseMessagingClient(
          initialMessage: const PushNotificationMessage(
        title: 'The PostDee team replied',
        body: 'Tap to read the reply in your support chat.',
        userId: 'owner',
        type: supportReplyPushType,
      )),
      center: PostDeeNotificationCenter(),
      sessionStore: store,
      onOpenSupportChat: () => chatOpens += 1,
    );
    await gateway.start();
    expect(chatOpens, 0);
    store.signIn(owner);
    await Future<void>.delayed(Duration.zero);
    expect(chatOpens, 1);
    store.updateDisplayName('Name');
    expect(chatOpens, 1);
    await gateway.dispose();
  });

  test('an FCM message keeps its type, owner and post from the data payload',
      () {
    final reply = pushNotificationMessageFromRemote(const RemoteMessage(
      notification: RemoteNotification(
          title: 'The PostDee team replied', body: 'Tap to read'),
      data: {'userId': 'owner', 'type': 'support_reply'},
    ));
    expect(reply.title, 'The PostDee team replied');
    expect(reply.body, 'Tap to read');
    expect(reply.userId, 'owner');
    expect(reply.type, supportReplyPushType);
    expect(reply.postId, isNull);

    final untyped = pushNotificationMessageFromRemote(const RemoteMessage(
      data: {'userId': 'owner', 'postId': 'post-1'},
    ));
    expect(untyped.title, isEmpty);
    expect(untyped.postId, 'post-1');
    expect(untyped.type, isNull);
  });

  test('notification center stores newest first and notifies listeners', () {
    final center = PostDeeNotificationCenter();
    var notifyCount = 0;
    center.addListener(() => notifyCount += 1);

    center.add(PostDeeNotification(
      title: 'a',
      body: '1',
      receivedAt: DateTime(2026, 1, 1),
    ));
    center.add(PostDeeNotification(
      title: 'b',
      body: '2',
      receivedAt: DateTime(2026, 1, 2),
    ));

    expect(center.items, hasLength(2));
    expect(center.items.first.title, 'b');
    expect(notifyCount, 2);

    center.clear();
    expect(center.items, isEmpty);
    expect(notifyCount, 3);
  });

  test(
      'FirebasePushMessagingGateway forwards the token and foreground messages',
      () async {
    final center = PostDeeNotificationCenter();
    final client = FakeFirebaseMessagingClient();
    String? receivedToken;
    final gateway = FirebasePushMessagingGateway(
      client: client,
      center: center,
      sessionStore: PostDeeAuthSessionStore(initialSession: owner),
      onToken: (token) => receivedToken = token,
      now: () => DateTime(2026, 6, 24),
    );

    await gateway.initialize();

    expect(client.permissionRequests, 1);
    expect(receivedToken, 'device-token');

    client.foreground.add(
      const PushNotificationMessage(
          title: 'โพสต์เผยแพร่แล้ว', body: 'TikTok', userId: 'owner'),
    );
    await Future<void>.delayed(Duration.zero);

    expect(center.items, hasLength(1));
    expect(center.items.first.title, 'โพสต์เผยแพร่แล้ว');
    expect(center.items.first.body, 'TikTok');

    await gateway.dispose();
  });

  test('FirebasePushMessagingGateway does nothing when permission is denied',
      () async {
    final center = PostDeeNotificationCenter();
    final client = FakeFirebaseMessagingClient(permissionGranted: false);
    final gateway = FirebasePushMessagingGateway(
        client: client,
        center: center,
        sessionStore: PostDeeAuthSessionStore(initialSession: owner));

    await gateway.initialize();
    client.foreground.add(
      const PushNotificationMessage(title: 'x', body: 'y'),
    );
    await Future<void>.delayed(Duration.zero);

    expect(center.items, isEmpty);

    await gateway.dispose();
  });

  test('same-UID new sign-in invalidates registration binding and clears history', () async {
    final sessions = PostDeeAuthSessionStore(initialSession: const AuthSession(userId: 'owner', idToken: 'token'));
    final client = FakeFirebaseMessagingClient();
    final center = PostDeeNotificationCenter();
    final bindings = <AuthSessionBinding>[];
    final gateway = FirebasePushMessagingGateway(client: client, center: center, sessionStore: sessions,
      registerBoundToken: (token, binding) async { bindings.add(binding); });
    await gateway.start();
    center.add(PostDeeNotification(title: 'private', body: 'old', receivedAt: DateTime(2026)));
    sessions.signIn(const AuthSession(userId: 'owner', idToken: 'new-token'));
    expect(center.items, isEmpty);
    expect(bindings.first.isCurrent, isFalse);
    await gateway.initialize();
    expect(bindings.last.isCurrent, isTrue);
    expect(client.tokenDeletes, 1);
    await gateway.dispose();
  });

  test('bound registration keeps its original lifecycle while cleanup reasserts a new owner', () async {
    final sessions = PostDeeAuthSessionStore(initialSession: const AuthSession(userId: 'owner', idToken: 'token'));
    final client = FakeFirebaseMessagingClient();
    final registered = Completer<void>();
    final started = Completer<void>();
    final bindings = <AuthSessionBinding>[];
    final gateway = FirebasePushMessagingGateway(client: client, sessionStore: sessions,
      registerBoundToken: (token, binding) {
        bindings.add(binding);
        if (bindings.length == 1) { started.complete(); return registered.future; }
        return Future<void>.value();
      }, unregisterToken: (_, __) async {});
    final starting = gateway.start();
    await started.future;
    sessions.signIn(const AuthSession(userId: 'next', idToken: 'next-token'));
    expect(bindings.first.isCurrent, isFalse);
    registered.complete();
    await starting;
    await gateway.initialize();
    expect(bindings.last.isCurrent, isTrue);
    await gateway.dispose();
  });

  test('a delayed explicit permission response cannot initialize a later sign-in', () async {
    final permission = Completer<bool>();
    final sessions = PostDeeAuthSessionStore(initialSession: const AuthSession(userId: 'owner', idToken: 'token'));
    final client = FakeFirebaseMessagingClient(permissionGranted: false)..permissionHandler = () => permission.future;
    var registrations = 0;
    final gateway = FirebasePushMessagingGateway(client: client, sessionStore: sessions,
      registerBoundToken: (_, __) async { registrations++; });
    await gateway.start();
    final initialize = gateway.initialize();
    await Future<void>.delayed(Duration.zero);
    sessions.signIn(const AuthSession(userId: 'next', idToken: 'next-token'));
    permission.complete(true);
    await initialize;
    expect(registrations, 0);
    await gateway.dispose();
  });

  test('createPushMessagingGatewayFromConfig is disabled without Firebase', () {
    expect(
      createPushMessagingGatewayFromConfig(enableFirebaseAuth: false),
      isA<DisabledPushMessagingGateway>(),
    );
  });

  test('createPushMessagingGatewayFromConfig is disabled when bootstrap fails',
      () {
    expect(
      createPushMessagingGatewayFromConfig(
        enableFirebaseAuth: true,
        firebaseBootstrapResult: const FirebaseBootstrapResult.setupError(
          'Firebase Auth is enabled but Firebase is not configured.',
        ),
      ),
      isA<DisabledPushMessagingGateway>(),
    );
  });

  group('result sounds', () {
    const signedIn = AuthSession(userId: 'owner', idToken: 'owner-token');

    Future<({FakeFirebaseMessagingClient client, List<String> sounds,
            PostDeeNotificationCenter center})>
        start({bool permissionGranted = true}) async {
      final client =
          FakeFirebaseMessagingClient(permissionGranted: permissionGranted);
      final center = PostDeeNotificationCenter();
      final sounds = <String>[];
      final gateway = FirebasePushMessagingGateway(
        client: client,
        center: center,
        sessionStore: PostDeeAuthSessionStore(initialSession: signedIn),
        playSuccessSound: () => sounds.add('success'),
        playFailureSound: () => sounds.add('failure'),
      );
      addTearDown(gateway.dispose);
      await gateway.start();
      return (client: client, sounds: sounds, center: center);
    }

    PushNotificationMessage result(String? outcome,
            {String userId = 'owner',
            String? type = 'publish_result',
            String title = 'Your post went out'}) =>
        PushNotificationMessage(
            title: title,
            body: 'TikTok',
            postId: 'post-1',
            userId: userId,
            type: type,
            outcome: outcome);

    for (final (outcome, sound) in [
      ('PUBLISHED', 'success'),
      ('PARTIAL_PUBLISHED', 'failure'),
      ('FAILED', 'failure'),
    ]) {
      test('a $outcome result received while open plays $sound', () async {
        final s = await start();
        s.client.foreground.add(result(outcome));
        await Future<void>.delayed(Duration.zero);
        expect(s.sounds, [sound]);
        expect(s.center.items, hasLength(1));
      });
    }

    for (final outcome in [null, '', 'QUEUED', 'SOMETHING_NEW']) {
      test('a result with outcome "$outcome" plays nothing', () async {
        final s = await start();
        s.client.foreground.add(result(outcome));
        await Future<void>.delayed(Duration.zero);
        expect(s.sounds, isEmpty);
        expect(s.center.items, hasLength(1));
      });
    }

    test('a result tapped to open the app plays nothing', () async {
      final s = await start();
      s.client.opened.add(result('PUBLISHED'));
      s.client.opened.add(result('FAILED'));
      await Future<void>.delayed(Duration.zero);
      expect(s.sounds, isEmpty);
      expect(s.center.items, hasLength(2));
    });

    test('any other push type plays nothing', () async {
      final s = await start();
      s.client.foreground.add(result('PUBLISHED', type: supportReplyPushType));
      s.client.foreground.add(result('FAILED', type: null));
      await Future<void>.delayed(Duration.zero);
      expect(s.sounds, isEmpty);
      expect(s.center.items, hasLength(2));
    });

    test("another account's push plays nothing", () async {
      final s = await start();
      s.client.foreground.add(result('PUBLISHED', userId: 'someone-else'));
      await Future<void>.delayed(Duration.zero);
      expect(s.sounds, isEmpty);
      expect(s.center.items, isEmpty);
    });

    test('no notification permission plays nothing', () async {
      final s = await start(permissionGranted: false);
      s.client.foreground.add(result('PUBLISHED'));
      await Future<void>.delayed(Duration.zero);
      expect(s.sounds, isEmpty);
      expect(s.center.items, isEmpty);
    });

    test('an empty push that is not listed plays nothing', () async {
      final s = await start();
      s.client.foreground.add(const PushNotificationMessage(
          title: ' ',
          body: '',
          userId: 'owner',
          type: 'publish_result',
          outcome: 'PUBLISHED'));
      await Future<void>.delayed(Duration.zero);
      expect(s.sounds, isEmpty);
      expect(s.center.items, isEmpty);
    });

    test('an FCM publish result keeps its outcome from the data payload', () {
      final message = pushNotificationMessageFromRemote(const RemoteMessage(
        notification: RemoteNotification(title: 'Done', body: 'TikTok'),
        data: {
          'userId': 'owner',
          'postId': 'post-1',
          'type': 'publish_result',
          'outcome': 'PARTIAL_PUBLISHED',
        },
      ));
      expect(message.outcome, 'PARTIAL_PUBLISHED');
      expect(message.type, 'publish_result');
      expect(
          pushNotificationMessageFromRemote(
                  const RemoteMessage(data: {'type': 'publish_result'}))
              .outcome,
          isNull);
    });
  });

  // A result that arrives while the app is open also drops down a banner at
  // the top (post_result_banner.dart), since Android shows nothing itself.
  group('in-app post result banner', () {
    const signedIn = AuthSession(userId: 'owner', idToken: 'owner-token');

    Future<({FakeFirebaseMessagingClient client,
            List<PushNotificationMessage> banners})>
        start({bool permissionGranted = true}) async {
      final client =
          FakeFirebaseMessagingClient(permissionGranted: permissionGranted);
      final banners = <PushNotificationMessage>[];
      final gateway = FirebasePushMessagingGateway(
        client: client,
        center: PostDeeNotificationCenter(),
        sessionStore: PostDeeAuthSessionStore(initialSession: signedIn),
        playSuccessSound: () {},
        playFailureSound: () {},
        onForegroundPostResult: banners.add,
      );
      addTearDown(gateway.dispose);
      await gateway.start();
      return (client: client, banners: banners);
    }

    PushNotificationMessage result(String? outcome,
            {String userId = 'owner', String? type = 'publish_result'}) =>
        PushNotificationMessage(
            title: '  ส่งคลิปไม่สำเร็จ ',
            body: ' แตะเพื่อดูรายละเอียด ',
            postId: 'post-1',
            userId: userId,
            type: type,
            outcome: outcome);

    for (final outcome in ['PUBLISHED', 'PARTIAL_PUBLISHED', 'FAILED', null]) {
      test('a $outcome result received while open shows a banner', () async {
        final s = await start();
        s.client.foreground.add(result(outcome));
        await Future<void>.delayed(Duration.zero);
        expect(s.banners, hasLength(1));
        expect(s.banners.single.title, 'ส่งคลิปไม่สำเร็จ');
        expect(s.banners.single.body, 'แตะเพื่อดูรายละเอียด');
        expect(s.banners.single.postId, 'post-1');
        expect(s.banners.single.outcome, outcome);
      });
    }

    test('a result tapped to open the app shows no banner', () async {
      final s = await start();
      s.client.opened.add(result('FAILED'));
      await Future<void>.delayed(Duration.zero);
      expect(s.banners, isEmpty);
    });

    test('other push types show no banner', () async {
      final s = await start();
      s.client.foreground.add(result('FAILED', type: supportReplyPushType));
      s.client.foreground.add(result('FAILED', type: null));
      await Future<void>.delayed(Duration.zero);
      expect(s.banners, isEmpty);
    });

    test("another account's result shows no banner", () async {
      final s = await start();
      s.client.foreground.add(result('FAILED', userId: 'someone-else'));
      await Future<void>.delayed(Duration.zero);
      expect(s.banners, isEmpty);
    });

    test('no notification permission shows no banner', () async {
      final s = await start(permissionGranted: false);
      s.client.foreground.add(result('FAILED'));
      await Future<void>.delayed(Duration.zero);
      expect(s.banners, isEmpty);
    });
  });
}
