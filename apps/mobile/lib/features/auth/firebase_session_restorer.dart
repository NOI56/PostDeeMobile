import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:flutter/foundation.dart';

import '../../core/auth/auth_session.dart';

/// How long startup waits for a saved sign-in. The app is already painted, so
/// this only bounds how long the splash holds. A first launch after an update
/// can take well over 5 seconds on a slow phone; a shorter bound sent signed-in
/// sellers to the login screen even though their sign-in was still saved.
const startupSessionRestoreTimeout = Duration(seconds: 30);

/// True while startup is restoring a saved sign-in. The splash holds while it
/// is true so a signed-in seller never sees the login screen first.
final sessionRestorePending = ValueNotifier<bool>(false);

/// Restores a previously signed-in Firebase user into the app session at
/// startup. Firebase persists the signed-in user across app restarts, but the
/// in-app [PostDeeAuthSessionStore] starts empty — without this the user is sent
/// to the login gate on every launch. Call after Firebase is initialized.
Future<void> restoreFirebaseSession({
  PostDeeAuthSessionStore? sessionStore,
  Future<AuthSession?> Function()? readSession,
  bool Function()? hasSavedSession,
  ValueNotifier<bool>? pending,
  Duration timeout = startupSessionRestoreTimeout,
}) async {
  final store = sessionStore ?? PostDeeAuthSessionStore.instance;
  final restoring = pending ?? sessionRestorePending;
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
  try {
    final session =
        await (readSession ?? _readFirebaseSession)().timeout(timeout);
    if (!changed && session != null) store.signIn(session);
  } catch (_) {
    // Offline, expired, or unavailable credentials must not block app startup.
    // The login screen remains usable and a late timed-out read has no effect.
  } finally {
    store.removeListener(onChanged);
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
