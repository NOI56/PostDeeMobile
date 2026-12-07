import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuthException;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:postdee_mobile/features/auth/account_deletion_reauthenticator.dart';

/// Launch audit B5: `DELETE /account` needs a sign-in from the last five
/// minutes, so the app signs Google and email members in again first.
class _FakeClient implements FirebaseReauthenticationClient {
  _FakeClient({
    this.facts,
    this.readError,
    this.supportsAppleTokenRevocation = false,
    this.googleError,
    this.passwordError,
  });

  FirebaseSignInFacts? facts;
  Object? readError;
  Object? googleError;
  Object? passwordError;

  @override
  bool supportsAppleTokenRevocation;

  final calls = <String>[];

  @override
  Future<FirebaseSignInFacts?> readSignInFacts() async {
    calls.add('read');
    final error = readError;
    if (error != null) throw error;
    return facts;
  }

  @override
  Future<void> reauthenticateWithGoogle() async {
    calls.add('google');
    final error = googleError;
    if (error != null) throw error;
  }

  @override
  Future<void> reauthenticateWithPassword(String password) async {
    calls.add('password:$password');
    final error = passwordError;
    if (error != null) throw error;
  }

  @override
  Future<void> refreshIdToken() async => calls.add('refresh');
}

final _signedIn = DateTime.utc(2026, 12, 1, 9);

FirebaseSignInFacts _facts(
  String? provider, {
  Set<String>? linked,
  String? email = 'seller@example.com',
  Duration sinceSignIn = const Duration(days: 3),
}) =>
    FirebaseSignInFacts(
      signInProvider: provider,
      linkedProviders: linked ?? {if (provider != null) provider},
      email: email,
      authTime: _signedIn,
      issuedAtTime: _signedIn.add(sinceSignIn),
    );

Future<AccountReauthenticationFailure?> _failureOf(Future<void> future) async {
  try {
    await future;
    return null;
  } on AccountReauthenticationException catch (error) {
    return error.failure;
  }
}

void main() {
  group('plan', () {
    test('a Google member who signed in days ago chooses Google again',
        () async {
      final client = _FakeClient(facts: _facts('google.com'));
      final plan = await FirebaseAccountDeletionReauthenticator(client).plan();

      expect(plan.method, AccountDeletionReauthMethod.google);
      expect(plan.email, 'seller@example.com');
      expect(client.calls, ['read']);
    });

    test('an email member types the password again', () async {
      final client = _FakeClient(facts: _facts('password'));
      final plan = await FirebaseAccountDeletionReauthenticator(client).plan();

      expect(plan.method, AccountDeletionReauthMethod.password);
      expect(plan.email, 'seller@example.com');
    });

    test('a sign-in from moments ago needs no prompt', () async {
      final client = _FakeClient(
          facts: _facts('google.com', sinceSignIn: const Duration(minutes: 2)));
      final plan = await FirebaseAccountDeletionReauthenticator(client).plan();

      expect(plan.method, AccountDeletionReauthMethod.none);
    });

    test('a sign-in older than the allowance asks again', () async {
      final client = _FakeClient(
          facts: _facts('password', sinceSignIn: const Duration(minutes: 4)));
      final plan = await FirebaseAccountDeletionReauthenticator(client).plan();

      expect(plan.method, AccountDeletionReauthMethod.password);
    });

    test('an unknown sign-in time asks again', () async {
      final client = _FakeClient(
          facts: const FirebaseSignInFacts(
              signInProvider: 'google.com', linkedProviders: {'google.com'}));
      final plan = await FirebaseAccountDeletionReauthenticator(client).plan();

      expect(plan.method, AccountDeletionReauthMethod.google);
    });

    test('Apple accounts on Apple devices keep the revoker step unchanged',
        () async {
      final client = _FakeClient(
        facts: _facts('google.com', linked: {'google.com', 'apple.com'}),
        supportsAppleTokenRevocation: true,
      );
      final plan = await FirebaseAccountDeletionReauthenticator(client).plan();

      expect(plan.method, AccountDeletionReauthMethod.none);
      expect(client.calls, ['read']);
    });

    test('a linked phone number asks with the account sign-in method',
        () async {
      final google = _FakeClient(
          facts: _facts('phone', linked: {'phone', 'google.com'}));
      final email = _FakeClient(
          facts: _facts('phone', linked: {'phone', 'password'}));

      expect((await FirebaseAccountDeletionReauthenticator(google).plan()).method,
          AccountDeletionReauthMethod.google);
      expect((await FirebaseAccountDeletionReauthenticator(email).plan()).method,
          AccountDeletionReauthMethod.password);
    });

    test('a password account without an email cannot be asked here',
        () async {
      final client = _FakeClient(facts: _facts('password', email: null));
      final plan = await FirebaseAccountDeletionReauthenticator(client).plan();

      expect(plan.method, AccountDeletionReauthMethod.none);
    });

    test('nobody signed in leaves the decision to the session checks',
        () async {
      final plan =
          await FirebaseAccountDeletionReauthenticator(_FakeClient()).plan();

      expect(plan.method, AccountDeletionReauthMethod.none);
    });

    test('a sign-in the server already removed goes on without a prompt',
        () async {
      for (final code in ['user-not-found', 'user-token-expired']) {
        final client =
            _FakeClient(readError: FirebaseAuthException(code: code));
        final plan =
            await FirebaseAccountDeletionReauthenticator(client).plan();
        expect(plan.method, AccountDeletionReauthMethod.none, reason: code);
      }
    });

    test('no connection stops before anything is deleted', () async {
      final client = _FakeClient(
          readError: FirebaseAuthException(code: 'network-request-failed'));

      expect(await _failureOf(FirebaseAccountDeletionReauthenticator(client).plan()),
          AccountReauthenticationFailure.network);
    });
  });

  group('re-sign-in', () {
    test('Google signs in again, then forces a fresh ID token', () async {
      final client = _FakeClient(facts: _facts('google.com'));

      await FirebaseAccountDeletionReauthenticator(client)
          .reauthenticateWithGoogle();

      expect(client.calls, ['google', 'refresh']);
    });

    test('the password signs in again, then forces a fresh ID token',
        () async {
      final client = _FakeClient(facts: _facts('password'));

      await FirebaseAccountDeletionReauthenticator(client)
          .reauthenticateWithPassword('secret pass');

      expect(client.calls, ['password:secret pass', 'refresh']);
    });

    test('a closed Google sheet is a cancel and refreshes nothing', () async {
      final client = _FakeClient(
          googleError: const GoogleSignInException(
              code: GoogleSignInExceptionCode.canceled));

      expect(
          await _failureOf(FirebaseAccountDeletionReauthenticator(client)
              .reauthenticateWithGoogle()),
          AccountReauthenticationFailure.canceled);
      expect(client.calls, ['google']);
    });

    test('a closed website pop-up is a cancel', () async {
      final client = _FakeClient(
          googleError: FirebaseAuthException(code: 'popup-closed-by-user'));

      expect(
          await _failureOf(FirebaseAccountDeletionReauthenticator(client)
              .reauthenticateWithGoogle()),
          AccountReauthenticationFailure.canceled);
    });

    test('another Google account is refused and never refreshed', () async {
      for (final code in ['user-mismatch', 'user-not-found']) {
        final client =
            _FakeClient(googleError: FirebaseAuthException(code: code));

        expect(
            await _failureOf(FirebaseAccountDeletionReauthenticator(client)
                .reauthenticateWithGoogle()),
            AccountReauthenticationFailure.wrongAccount,
            reason: code);
        expect(client.calls, ['google'], reason: code);
      }
    });

    test('a wrong password is explained and never refreshed', () async {
      for (final code in [
        'wrong-password',
        'invalid-credential',
        'INVALID_LOGIN_CREDENTIALS',
      ]) {
        final client =
            _FakeClient(passwordError: FirebaseAuthException(code: code));

        expect(
            await _failureOf(FirebaseAccountDeletionReauthenticator(client)
                .reauthenticateWithPassword('nope')),
            AccountReauthenticationFailure.wrongPassword,
            reason: code);
        expect(client.calls, ['password:nope'], reason: code);
      }
    });

    test('too many tries, no connection and anything else are told apart',
        () async {
      Future<AccountReauthenticationFailure?> failureFor(Object error) =>
          _failureOf(FirebaseAccountDeletionReauthenticator(
                  _FakeClient(passwordError: error))
              .reauthenticateWithPassword('x'));

      expect(await failureFor(FirebaseAuthException(code: 'too-many-requests')),
          AccountReauthenticationFailure.tooManyAttempts);
      expect(
          await failureFor(
              FirebaseAuthException(code: 'network-request-failed')),
          AccountReauthenticationFailure.network);
      expect(await failureFor(StateError('unexpected')),
          AccountReauthenticationFailure.unavailable);
    });
  });

  test('mock sign-in and Firebase off ask for nothing', () async {
    final off = createAccountDeletionReauthenticatorFromConfig(
        enableFirebaseAuth: false);
    final notStarted = createAccountDeletionReauthenticatorFromConfig(
        enableFirebaseAuth: true, firebaseInitialized: () => false);

    expect(off, isA<NoopAccountDeletionReauthenticator>());
    expect(notStarted, isA<NoopAccountDeletionReauthenticator>());
    expect((await off.plan()).method, AccountDeletionReauthMethod.none);
  });
}
