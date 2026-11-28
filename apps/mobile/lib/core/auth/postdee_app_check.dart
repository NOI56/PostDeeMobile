import 'dart:async';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

import '../config/app_config.dart';

/// The attestation provider App Check uses on this build.
enum PostDeeAppCheckProvider {
  /// Android release builds (Production, installed from Google Play).
  playIntegrity,

  /// iOS release builds. App Attest is a later step: it needs the App Attest
  /// entitlement and a provisioning-profile capability that CI signing does
  /// not have yet.
  deviceCheck,

  /// Android debug and profile builds (Staging) and iOS debug builds. The
  /// debug token must be registered in the Staging Firebase project only.
  debug,
}

typedef PostDeeAppCheckActivator = Future<void> Function(
    PostDeeAppCheckProvider provider);

/// Switches the App Check SDK on with the given providers.
typedef PostDeeAppCheckSdkActivator = Future<void> Function({
  required AndroidAppCheckProvider providerAndroid,
  required AppleAppCheckProvider providerApple,
});

/// Picks the provider for [platform] and build mode, or null where the app
/// does not use App Check (web and desktop).
PostDeeAppCheckProvider? selectPostDeeAppCheckProvider({
  required TargetPlatform platform,
  required bool isWeb,
  required bool isReleaseBuild,
}) {
  if (isWeb) return null;
  switch (platform) {
    case TargetPlatform.android:
      return isReleaseBuild
          ? PostDeeAppCheckProvider.playIntegrity
          : PostDeeAppCheckProvider.debug;
    case TargetPlatform.iOS:
      return isReleaseBuild
          ? PostDeeAppCheckProvider.deviceCheck
          : PostDeeAppCheckProvider.debug;
    case TargetPlatform.fuchsia:
    case TargetPlatform.linux:
    case TargetPlatform.macOS:
    case TargetPlatform.windows:
      return null;
  }
}

/// Holds whether App Check was switched on for this run of the app.
class PostDeeAppCheck {
  const PostDeeAppCheck._();

  static bool _isActive = false;
  static Future<String?>? _inFlight;
  static DateTime? _pausedUntil;
  static int _failures = 0;

  /// How long one caller waits for a token before its request goes out
  /// without one. The lookup itself keeps running for later requests.
  static const callerWait = Duration(seconds: 3);

  /// A lookup that has not answered after this long counts as failed.
  static const lookupLimit = Duration(seconds: 20);

  /// The first pause after a failed lookup; it doubles per failure in a row,
  /// up to [maxPause]. Each lookup on Android costs a Play Integrity request,
  /// which has a daily quota, so a phone that cannot get a token (App Check
  /// not set up yet, a modified phone, no Play services) must not ask again
  /// on every API request.
  static const firstPause = Duration(minutes: 1);
  static const maxPause = Duration(minutes: 30);

  @visibleForTesting
  static Future<String?> Function() readToken =
      () => FirebaseAppCheck.instance.getToken();

  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  @visibleForTesting
  static PostDeeAppCheckSdkActivator activateSdk = _activateSdk;

  static Future<void> _activateSdk({
    required AndroidAppCheckProvider providerAndroid,
    required AppleAppCheckProvider providerApple,
  }) =>
      FirebaseAppCheck.instance.activate(
        providerAndroid: providerAndroid,
        providerApple: providerApple,
      );

  /// True once [activatePostDeeAppCheck] succeeded; until then no token is
  /// requested, so builds without Firebase never touch App Check.
  static bool get isActive => _isActive;

  /// The token the PostDee API checks, or null when App Check is off, the
  /// lookup failed recently, or no token arrived within [wait]. The SDK caches
  /// the token and refreshes it before it expires; requests made at the same
  /// time share one lookup. Only the PostDee API header loader sends it;
  /// signed storage upload URLs never get it.
  static Future<String?> currentToken({Duration wait = callerWait}) async {
    if (!_isActive) return null;
    final pausedUntil = _pausedUntil;
    if (pausedUntil != null && clock().isBefore(pausedUntil)) return null;
    final lookup = _inFlight ??= _lookUp();
    try {
      return await lookup.timeout(wait);
    } on TimeoutException {
      return null;
    }
  }

  /// Starts the shared token lookup in the background so the first API
  /// requests find it running (or answered) instead of starting it. Never
  /// waits and never throws: a failed lookup only starts the usual pause. Does
  /// nothing while App Check is off or paused.
  static void warmUp() {
    if (!_isActive) return;
    final pausedUntil = _pausedUntil;
    if (pausedUntil != null && clock().isBefore(pausedUntil)) return;
    unawaited(_inFlight ??= _lookUp());
  }

  static Future<String?> _lookUp() async {
    try {
      final token = (await readToken().timeout(lookupLimit))?.trim();
      if (token == null || token.isEmpty) {
        _pause();
        return null;
      }
      _failures = 0;
      _pausedUntil = null;
      return token;
    } catch (_) {
      _pause();
      return null;
    } finally {
      _inFlight = null;
    }
  }

  static void _pause() {
    _failures += 1;
    final factor = 1 << (_failures - 1).clamp(0, 5);
    final pause = firstPause * factor;
    _pausedUntil = clock().add(pause > maxPause ? maxPause : pause);
  }

  @visibleForTesting
  static void resetForTest({bool active = false}) {
    _isActive = active;
    _inFlight = null;
    _pausedUntil = null;
    _failures = 0;
    readToken = () => FirebaseAppCheck.instance.getToken();
    clock = DateTime.now;
    activateSdk = _activateSdk;
  }
}

/// The SDK providers for [provider]. Only the debug provider carries
/// [debugToken]; an empty one lets the SDK generate a token, which it prints
/// to the device log for registration.
({AndroidAppCheckProvider android, AppleAppCheckProvider apple})
    postDeeAppCheckSdkProviders(
  PostDeeAppCheckProvider provider, {
  String debugToken = '',
}) {
  switch (provider) {
    case PostDeeAppCheckProvider.debug:
      final trimmed = debugToken.trim();
      final token = trimmed.isEmpty ? null : trimmed;
      return (
        android: AndroidDebugProvider(debugToken: token),
        apple: AppleDebugProvider(debugToken: token),
      );
    case PostDeeAppCheckProvider.playIntegrity:
    case PostDeeAppCheckProvider.deviceCheck:
      return (
        android: const AndroidPlayIntegrityProvider(),
        apple: const AppleDeviceCheckProvider(),
      );
  }
}

/// Switches App Check on with [provider], then starts the first token lookup
/// in the background so it overlaps the splash screen instead of holding up
/// the first API requests.
Future<void> activatePostDeeAppCheck(
  PostDeeAppCheckProvider provider, {
  String debugToken = AppConfig.appCheckDebugToken,
}) async {
  final providers =
      postDeeAppCheckSdkProviders(provider, debugToken: debugToken);
  await PostDeeAppCheck.activateSdk(
    providerAndroid: providers.android,
    providerApple: providers.apple,
  );
  PostDeeAppCheck._isActive = true;
  PostDeeAppCheck.warmUp();
}
