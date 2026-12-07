import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../core/config/app_config.dart';
import '../../core/platform/host_platform.dart';
import 'firebase_google_auth_gateway.dart'
    show GoogleIdentityClient, GoogleSignInPackageClient;

/// How the member proves it is them before `DELETE /account`.
///
/// The server deletes a Firebase account only within five minutes of a
/// sign-in (`auth_time`), so a member who signed in days ago signs in again
/// here first (launch audit B5, 2026-12-08).
enum AccountDeletionReauthMethod {
  /// Nothing to ask: mock sign-in, a sign-in moments ago, an Apple account on
  /// an Apple device (the account access revoker signs in with Apple again),
  /// an identity the server already removed, or no way to ask in this app.
  none,

  /// Choose the Google account again (native sheet, or a pop-up on the web).
  google,

  /// Type the account's password again.
  password,
}

class AccountDeletionReauthPlan {
  const AccountDeletionReauthPlan(this.method, {this.email});

  static const none = AccountDeletionReauthPlan(AccountDeletionReauthMethod.none);

  final AccountDeletionReauthMethod method;

  /// The signed-in email, shown so the member picks the right account.
  final String? email;
}

enum AccountReauthenticationFailure {
  /// The member closed the Google sheet or pop-up.
  canceled,

  /// A different Google account than the signed-in one.
  wrongAccount,
  wrongPassword,
  tooManyAttempts,
  network,
  unavailable,
}

class AccountReauthenticationException implements Exception {
  const AccountReauthenticationException(this.failure);

  final AccountReauthenticationFailure failure;

  @override
  String toString() => 'AccountReauthenticationException(${failure.name})';
}

abstract class AccountDeletionReauthenticator {
  /// What the member must do before the deletion. Throws
  /// [AccountReauthenticationException] when that cannot be found out.
  Future<AccountDeletionReauthPlan> plan();

  /// Call straight from the member's tap: a browser blocks a sign-in pop-up
  /// that opens after a wait. Ends with a fresh ID token.
  Future<void> reauthenticateWithGoogle();

  /// Ends with a fresh ID token.
  Future<void> reauthenticateWithPassword(String password);
}

/// Mock or local sign-in, or Firebase off: the server asks for nothing.
class NoopAccountDeletionReauthenticator
    implements AccountDeletionReauthenticator {
  const NoopAccountDeletionReauthenticator();

  @override
  Future<AccountDeletionReauthPlan> plan() async =>
      AccountDeletionReauthPlan.none;

  @override
  Future<void> reauthenticateWithGoogle() async {}

  @override
  Future<void> reauthenticateWithPassword(String password) async {}
}

/// What a freshly issued ID token says about the current sign-in.
class FirebaseSignInFacts {
  const FirebaseSignInFacts({
    required this.signInProvider,
    required this.linkedProviders,
    this.email,
    this.authTime,
    this.issuedAtTime,
  });

  /// `firebase.sign_in_provider`: `google.com`, `password`, `apple.com`...
  final String? signInProvider;
  final Set<String> linkedProviders;
  final String? email;
  final DateTime? authTime;
  final DateTime? issuedAtTime;
}

/// The Firebase calls the re-sign-in needs, so tests use a fake.
abstract class FirebaseReauthenticationClient {
  /// The Apple account access revoker re-authenticates Apple accounts here.
  bool get supportsAppleTokenRevocation;

  /// Null when nobody is signed in. Forces a fresh token, so its issue time
  /// is the server's clock now.
  Future<FirebaseSignInFacts?> readSignInFacts();

  Future<void> reauthenticateWithGoogle();

  Future<void> reauthenticateWithPassword(String password);

  /// `getIdToken(true)`, so the server sees the new `auth_time`.
  Future<void> refreshIdToken();
}

class FirebaseAccountDeletionReauthenticator
    implements AccountDeletionReauthenticator {
  const FirebaseAccountDeletionReauthenticator(
    this._client, {
    this.recentSignInAllowance = const Duration(minutes: 3),
  });

  final FirebaseReauthenticationClient _client;

  /// A sign-in this recent needs no prompt. The server allows five minutes;
  /// the rest covers the deletion request itself.
  final Duration recentSignInAllowance;

  @override
  Future<AccountDeletionReauthPlan> plan() async {
    final FirebaseSignInFacts? facts;
    try {
      facts = await _client.readSignInFacts();
    } on firebase_auth.FirebaseAuthException catch (error) {
      // The server already removed this sign-in during an earlier attempt and
      // stored the member's consent; the deletion goes on without a prompt.
      if (_identityGoneCodes.contains(error.code)) {
        return AccountDeletionReauthPlan.none;
      }
      throw AccountReauthenticationException(_sharedFailure(error.code));
    } on TimeoutException {
      throw const AccountReauthenticationException(
          AccountReauthenticationFailure.network);
    } catch (_) {
      throw const AccountReauthenticationException(
          AccountReauthenticationFailure.unavailable);
    }

    if (facts == null) return AccountDeletionReauthPlan.none;
    final linked = facts.linkedProviders;
    if (linked.contains('apple.com') && _client.supportsAppleTokenRevocation) {
      return AccountDeletionReauthPlan.none;
    }
    if (_signedInRecently(facts)) return AccountDeletionReauthPlan.none;

    final email = facts.email?.trim();
    final method = switch (facts.signInProvider) {
      'google.com' => AccountDeletionReauthMethod.google,
      'password' => AccountDeletionReauthMethod.password,
      // A linked phone number or anything else: ask with a sign-in method
      // the account has.
      _ => linked.contains('google.com')
          ? AccountDeletionReauthMethod.google
          : linked.contains('password')
              ? AccountDeletionReauthMethod.password
              : AccountDeletionReauthMethod.none,
    };
    if (method == AccountDeletionReauthMethod.password &&
        (email == null || email.isEmpty)) {
      return AccountDeletionReauthPlan.none;
    }
    return AccountDeletionReauthPlan(method,
        email: email == null || email.isEmpty ? null : email);
  }

  bool _signedInRecently(FirebaseSignInFacts facts) {
    final authTime = facts.authTime;
    final issuedAt = facts.issuedAtTime;
    if (authTime == null || issuedAt == null || issuedAt.isBefore(authTime)) {
      return false;
    }
    return issuedAt.difference(authTime) <= recentSignInAllowance;
  }

  @override
  Future<void> reauthenticateWithGoogle() =>
      _reauthenticate(_client.reauthenticateWithGoogle, _googleFailure);

  @override
  Future<void> reauthenticateWithPassword(String password) => _reauthenticate(
      () => _client.reauthenticateWithPassword(password), _passwordFailure);

  // The sign-in starts before the first await, inside the member's tap.
  Future<void> _reauthenticate(
    Future<void> Function() reauthenticate,
    AccountReauthenticationFailure Function(String code) failureFor,
  ) async {
    try {
      await reauthenticate();
      await _client.refreshIdToken();
    } on AccountReauthenticationException {
      rethrow;
    } on GoogleSignInException catch (error) {
      throw AccountReauthenticationException(
          error.code == GoogleSignInExceptionCode.canceled
              ? AccountReauthenticationFailure.canceled
              : AccountReauthenticationFailure.unavailable);
    } on firebase_auth.FirebaseAuthException catch (error) {
      throw AccountReauthenticationException(failureFor(error.code));
    } on TimeoutException {
      throw const AccountReauthenticationException(
          AccountReauthenticationFailure.network);
    } catch (_) {
      throw const AccountReauthenticationException(
          AccountReauthenticationFailure.unavailable);
    }
  }
}

const _identityGoneCodes = {'user-not-found', 'user-token-expired'};

AccountReauthenticationFailure _googleFailure(String code) => switch (code) {
      'user-mismatch' ||
      'user-not-found' =>
        AccountReauthenticationFailure.wrongAccount,
      _ => _sharedFailure(code),
    };

AccountReauthenticationFailure _passwordFailure(String code) => switch (code) {
      'wrong-password' ||
      'invalid-credential' ||
      'INVALID_LOGIN_CREDENTIALS' ||
      'invalid-login-credentials' ||
      'user-mismatch' ||
      'user-not-found' =>
        AccountReauthenticationFailure.wrongPassword,
      _ => _sharedFailure(code),
    };

AccountReauthenticationFailure _sharedFailure(String code) => switch (code) {
      'too-many-requests' => AccountReauthenticationFailure.tooManyAttempts,
      'network-request-failed' ||
      'timeout' =>
        AccountReauthenticationFailure.network,
      'popup-closed-by-user' ||
      'cancelled-popup-request' ||
      'web-context-canceled' ||
      'web-context-cancelled' =>
        AccountReauthenticationFailure.canceled,
      _ => AccountReauthenticationFailure.unavailable,
    };

/// One Google client for every re-sign-in, so this code initializes the
/// Google sign-in package at most once (it uses the sign-in screen's
/// settings).
final GoogleIdentityClient _googleReauthClient = GoogleSignInPackageClient(
  clientId: AppConfig.googleClientId,
  serverClientId: AppConfig.googleServerClientId,
);

class FirebaseReauthenticationPackageClient
    implements FirebaseReauthenticationClient {
  FirebaseReauthenticationPackageClient({
    firebase_auth.FirebaseAuth? firebaseAuth,
    GoogleIdentityClient? googleClient,
    bool isWeb = kIsWeb,
    this.firebaseTimeout = const Duration(seconds: 30),
  })  : _firebaseAuth = firebaseAuth,
        _googleClient = googleClient,
        _isWeb = isWeb;

  firebase_auth.FirebaseAuth? _firebaseAuth;
  final GoogleIdentityClient? _googleClient;
  final bool _isWeb;
  final Duration firebaseTimeout;

  firebase_auth.FirebaseAuth get _auth =>
      _firebaseAuth ??= firebase_auth.FirebaseAuth.instance;

  @override
  bool get supportsAppleTokenRevocation => runsOnAppleDevice();

  @override
  Future<FirebaseSignInFacts?> readSignInFacts() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    final token = await user.getIdTokenResult(true).timeout(firebaseTimeout);
    return FirebaseSignInFacts(
      signInProvider: token.signInProvider,
      linkedProviders: {
        for (final provider in user.providerData) provider.providerId,
      },
      email: user.email,
      authTime: token.authTime,
      issuedAtTime: token.issuedAtTime,
    );
  }

  @override
  Future<void> reauthenticateWithGoogle() async {
    final user = _requireUser();
    if (_isWeb) {
      // The same pop-up as the website's sign-in, opened inside the tap.
      await user.reauthenticateWithPopup(firebase_auth.GoogleAuthProvider());
    } else {
      // The same native account sheet as the app's sign-in.
      final account = await (_googleClient ?? _googleReauthClient).signIn();
      final idToken = account.idToken?.trim();
      if (idToken == null || idToken.isEmpty) {
        throw const AccountReauthenticationException(
            AccountReauthenticationFailure.unavailable);
      }
      await user
          .reauthenticateWithCredential(
              firebase_auth.GoogleAuthProvider.credential(idToken: idToken))
          .timeout(firebaseTimeout);
    }
    _ensureSameUser(user);
  }

  @override
  Future<void> reauthenticateWithPassword(String password) async {
    final user = _requireUser();
    final email = user.email?.trim();
    if (email == null || email.isEmpty) {
      throw const AccountReauthenticationException(
          AccountReauthenticationFailure.unavailable);
    }
    await user
        .reauthenticateWithCredential(firebase_auth.EmailAuthProvider.credential(
            email: email, password: password))
        .timeout(firebaseTimeout);
    _ensureSameUser(user);
  }

  @override
  Future<void> refreshIdToken() async {
    final user = _requireUser();
    await user.getIdToken(true).timeout(firebaseTimeout);
  }

  firebase_auth.User _requireUser() {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AccountReauthenticationException(
          AccountReauthenticationFailure.unavailable);
    }
    return user;
  }

  // Firebase refuses another account's credential (`user-mismatch`); this
  // also stops the deletion if the signed-in account changed meanwhile.
  void _ensureSameUser(firebase_auth.User user) {
    if (_auth.currentUser?.uid != user.uid) {
      throw const AccountReauthenticationException(
          AccountReauthenticationFailure.wrongAccount);
    }
  }
}

/// Firebase sign-in needs the re-sign-in; mock sign-in and a Firebase that
/// did not start do not (the server does not ask for it there).
AccountDeletionReauthenticator createAccountDeletionReauthenticatorFromConfig({
  bool enableFirebaseAuth = AppConfig.enableFirebaseAuth,
  bool Function()? firebaseInitialized,
}) {
  if (!enableFirebaseAuth) {
    return const NoopAccountDeletionReauthenticator();
  }
  final initialized =
      (firebaseInitialized ?? () => Firebase.apps.isNotEmpty)();
  if (!initialized) {
    return const NoopAccountDeletionReauthenticator();
  }
  return FirebaseAccountDeletionReauthenticator(
    FirebaseReauthenticationPackageClient(),
  );
}
