import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/features/auth/firebase_session_restorer.dart';

void main() {
  const restored = AuthSession(userId: 'old-user', idToken: 'old-token');

  test('startup survives a failed persisted token refresh', () async {
    final store = PostDeeAuthSessionStore();
    await restoreFirebaseSession(
      sessionStore: store,
      readSession: () async => throw StateError('offline'),
    );
    expect(store.session.isSignedIn, isFalse);
  });

  testWidgets('startup stops waiting and ignores a late restore',
      (tester) async {
    final store = PostDeeAuthSessionStore();
    final pending = Completer<AuthSession?>();
    final restore = restoreFirebaseSession(
      sessionStore: store,
      readSession: () => pending.future,
      timeout: const Duration(seconds: 2),
    );
    await tester.pump(const Duration(seconds: 3));
    await restore;
    pending.complete(restored);
    await tester.pump();
    expect(store.session.isSignedIn, isFalse);
  });

  // A first launch after an update can be slow on a phone: the saved sign-in
  // must survive a restore that takes longer than a few seconds.
  testWidgets('slow first launch still restores the saved sign-in',
      (tester) async {
    final store = PostDeeAuthSessionStore();
    final pending = ValueNotifier<bool>(false);
    final read = Completer<AuthSession?>();
    final restore = restoreFirebaseSession(
      sessionStore: store,
      readSession: () => read.future,
      pending: pending,
    );
    expect(pending.value, isTrue);
    await tester.pump(const Duration(seconds: 12));
    read.complete(restored);
    await restore;
    expect(store.session.userId, 'old-user');
    expect(pending.value, isFalse);
  });

  testWidgets('restore pending ends when the bounded wait runs out',
      (tester) async {
    final store = PostDeeAuthSessionStore();
    final pending = ValueNotifier<bool>(false);
    final restore = restoreFirebaseSession(
      sessionStore: store,
      readSession: () => Completer<AuthSession?>().future,
      pending: pending,
    );
    expect(pending.value, isTrue);
    await tester.pump(startupSessionRestoreTimeout + const Duration(seconds: 1));
    await restore;
    expect(pending.value, isFalse);
    expect(store.session.isSignedIn, isFalse);
  });

  test('restore pending ends after a failed restore', () async {
    final pending = ValueNotifier<bool>(false);
    await restoreFirebaseSession(
      sessionStore: PostDeeAuthSessionStore(),
      readSession: () async => throw StateError('offline'),
      pending: pending,
    );
    expect(pending.value, isFalse);
  });

  test('no saved sign-in: nothing is pending and nothing is read', () async {
    final pending = ValueNotifier<bool>(false);
    var reads = 0;
    final seen = <bool>[];
    pending.addListener(() => seen.add(pending.value));
    await restoreFirebaseSession(
      sessionStore: PostDeeAuthSessionStore(),
      hasSavedSession: () => false,
      readSession: () async {
        reads++;
        return restored;
      },
      pending: pending,
    );
    expect(reads, 0);
    expect(seen, isEmpty);
    expect(pending.value, isFalse);
  });

  test('restore cannot replace a newer sign-in or logout', () async {
    final store = PostDeeAuthSessionStore();
    final pending = Completer<AuthSession?>();
    final restore = restoreFirebaseSession(
      sessionStore: store,
      readSession: () => pending.future,
    );
    store.signIn(const AuthSession(userId: 'new-user', idToken: 'new-token'));
    store.clear();
    pending.complete(restored);
    await restore;
    expect(store.session.isSignedIn, isFalse);
  });
}
