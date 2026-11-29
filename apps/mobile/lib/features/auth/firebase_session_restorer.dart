import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:flutter/foundation.dart';

import '../../core/auth/auth_session.dart';

/// How long startup waits for a saved sign-in before the splash offers a way
/// on to the sign-in screen. A first launch after an update can take well over
/// 5 seconds on a slow phone or network. The restore keeps going after this:
/// ending it here showed the sign-in screen to sellers who were still signed
/// in on the phone, and a late result was then thrown away, so they had to
/// sign in again.
const startupSessionRestoreTimeout = Duration(seconds: 30);

/// True while startup is restoring a saved sign-in. The splash holds while it
/// is true so a signed-in seller never sees the login screen first.
final sessionRestorePending = ValueNotifier<bool>(false);

/// True once a restore still running has passed
/// [startupSessionRestoreTimeout]. The splash then shows a button that calls
/// [stopWaitingForSessionRestore].
final sessionRestoreOverdue = ValueNotifier<bool>(false);

void Function()? _stopCurrentRestore;

/// Stops waiting for the saved sign-in that is still restoring: the splash
/// lets the app through to the sign-in screen and a late result is ignored.
/// Never signs anyone out; Firebase keeps its saved user. Does nothing when no
/// restore is running.
void stopWaitingForSessionRestore() => _stopCurrentRestore?.call();

/// Restores a previously signed-in Firebase user into the app session at
/// startup. Firebase persists the signed-in user across app restarts, but the
/// in-app [PostDeeAuthSessionStore] starts empty — without this the user is sent
/// to the login gate on every launch. Call after Firebase is initialized.
Future<void> restoreFirebaseSession({
  PostDeeAuthSessionStore? sessionStore,
  Future<AuthSession?> Function()? readSession,
  bool Function()? hasSavedSession,
  ValueNotifier<bool>? pending,
  ValueNotifier<bool>? overdue,
  Duration timeout = startupSessionRestoreTimeout,
}) async {
  final store = sessionStore ?? PostDeeAuthSessionStore.instance;
  final restoring = pending ?? sessionRestorePending;
  final overdueNotice = overdue ?? sessionRestoreOverdue;
  // An injected reader stands for a saved session; only the real reader asks
  // Firebase whether one exists.
  final hasSaved = hasSavedSession ??
      (readSession == null ? _hasSavedFirebaseUser : () => true);
  if (!hasSaved()) return;
  // Set before the first await so the splash sees it on its first frame.
  restoring.value = true;
  // A session can return to unauthenticated while restore is pending, so use
  // a change counter rather than comparing only the current UID.
  var changed = false;
  void onChanged() => changed = true;
  store.addListener(onChanged);
  // Completes with the read, or with null when the seller stops waiting.
  final outcome = Completer<AuthSession?>();
  void stop() {
    if (!outcome.isCompleted) outcome.complete(null);
  }
  _stopCurrentRestore = stop;
  final overdueTimer = Timer(timeout, () {
    if (!outcome.isCompleted) overdueNotice.value = true;
  });
  try {
    // The read may outlive a stopped wait; its answer is forwarded only
    // while the outcome is still open.
    unawaited((readSession ?? _readFirebaseSession)().then(
      (session) {
        if (!outcome.isCompleted) outcome.complete(session);
      },
      onError: (Object error, StackTrace stack) {
        if (!outcome.isCompleted) outcome.completeError(error, stack);
      },
    ));
    final session = await outcome.future;
    if (!changed && session != null) store.signIn(session);
  } catch (_) {
    // Offline, expired, or unavailable credentials must not block app startup.
    // The login screen remains usable and a read after a stop has no effect.
  } finally {
    overdueTimer.cancel();
    if (identical(_stopCurrentRestore, stop)) _stopCurrentRestore = null;
    store.removeListener(onChanged);
    overdueNotice.value = false;
    restoring.value = false;
  }
}

bool _hasSavedFirebaseUser() {
  try {
    return firebase_auth.FirebaseAuth.instance.currentUser != null;
  } catch (_) {
    return false;
  }
}

Future<AuthSession?> _readFirebaseSession() async {
  final auth = firebase_auth.FirebaseAuth.instance;
  final user = auth.currentUser;

  if (user == null) {
    return null;
  }

  final token = (await user.getIdToken())?.trim();

  if (token == null || token.isEmpty || auth.currentUser?.uid != user.uid) {
    return null;
  }

  return AuthSession.authenticated(
    userId: user.uid,
    idToken: token,
    email: user.email,
    displayName: user.displayName,
    emailVerified: user.emailVerified,
  );
}
