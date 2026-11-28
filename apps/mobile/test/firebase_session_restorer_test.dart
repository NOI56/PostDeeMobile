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

  testWidgets('stopping the wait ignores a late restore', (tester) async {
    final store = PostDeeAuthSessionStore();
    final pending = Completer<AuthSession?>();
    final restoring = ValueNotifier<bool>(false);
    final overdue = ValueNotifier<bool>(false);
    final restore = restoreFirebaseSession(
      sessionStore: store,
      readSession: () => pending.future,
      pending: restoring,
      overdue: overdue,
      timeout: const Duration(seconds: 2),
    );
    await tester.pump(const Duration(seconds: 3));
    expect(overdue.value, isTrue);
    expect(restoring.value, isTrue);
    stopWaitingForSessionRestore();
    await restore;
    expect(restoring.value, isFalse);
    expect(overdue.value, isFalse);
    pending.complete(restored);
    await tester.pump();
    expect(store.session.isSignedIn, isFalse);
    // A second stop after the restore ended does nothing.
    stopWaitingForSessionRestore();
  });

  // Ending the wait at the deadline used to show the sign-in screen to a
  // seller who was still signed in on the phone, and threw the result away.
  testWidgets('a restore past the deadline still signs the seller in',
      (tester) async {
    final store = PostDeeAuthSessionStore();
    final read = Completer<AuthSession?>();
    final restoring = ValueNotifier<bool>(false);
    final overdue = ValueNotifier<bool>(false);
    final restore = restoreFirebaseSession(
      sessionStore: store,
      readSession: () => read.future,
      pending: restoring,
      overdue: overdue,
    );
    await tester.pump(startupSessionRestoreTimeout + const Duration(seconds: 5));
    expect(restoring.value, isTrue);
    expect(overdue.value, isTrue);
    expect(store.session.isSignedIn, isFalse);
    read.complete(restored);
    await restore;
    expect(store.session.userId, 'old-user');
    expect(restoring.value, isFalse);
    expect(overdue.value, isFalse);
  });

  testWidgets('a restore past the deadline cannot replace a newer sign-in',
      (tester) async {
    final store = PostDeeAuthSessionStore();
    final read = Completer<AuthSession?>();
    final restore = restoreFirebaseSession(
      sessionStore: store,
      readSession: () => read.future,
      pending: ValueNotifier<bool>(false),
      overdue: ValueNotifier<bool>(false),
    );
    await tester.pump(startupSessionRestoreTimeout + const Duration(seconds: 1));
    store.signIn(const AuthSession(userId: 'new-user', idToken: 'new-token'));
    read.complete(restored);
    await restore;
    expect(store.session.userId, 'new-user');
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

  testWidgets('a stuck restore holds until the seller stops waiting',
      (tester) async {
    final store = PostDeeAuthSessionStore();
    final pending = ValueNotifier<bool>(false);
    final overdue = ValueNotifier<bool>(false);
    var finished = false;
    final restore = restoreFirebaseSession(
      sessionStore: store,
      readSession: () => Completer<AuthSession?>().future,
      pending: pending,
      overdue: overdue,
    ).whenComplete(() => finished = true);
    expect(pending.value, isTrue);
    expect(overdue.value, isFalse);
    await tester.pump(startupSessionRestoreTimeout + const Duration(seconds: 1));
    expect(overdue.value, isTrue);
    expect(pending.value, isTrue);
    expect(finished, isFalse);
    stopWaitingForSessionRestore();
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
