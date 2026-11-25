import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import 'firebase_web_options.dart';
import 'postdee_app_check.dart';

typedef FirebaseInitializedAppsChecker = bool Function();
typedef FirebaseAppInitializer = Future<void> Function();

class FirebaseBootstrapResult {
  const FirebaseBootstrapResult._({
    required this.isEnabled,
    required this.isInitialized,
    this.errorMessage,
  });

  const FirebaseBootstrapResult.setupError(String message)
      : this._(
          isEnabled: true,
          isInitialized: false,
          errorMessage: message,
        );

  static const disabled = FirebaseBootstrapResult._(
    isEnabled: false,
    isInitialized: false,
  );

  static const initialized = FirebaseBootstrapResult._(
    isEnabled: true,
    isInitialized: true,
  );

  final bool isEnabled;
  final bool isInitialized;
  final String? errorMessage;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FirebaseBootstrapResult &&
          isEnabled == other.isEnabled &&
          isInitialized == other.isInitialized &&
          errorMessage == other.errorMessage;

  @override
  int get hashCode => Object.hash(isEnabled, isInitialized, errorMessage);
}

String? describeFirebaseAuthSetup({
  bool enableFirebaseAuth = AppConfig.enableFirebaseAuth,
  bool allowLocalMockAuth = AppConfig.allowLocalMockAuth,
  FirebaseBootstrapResult? firebaseBootstrapResult,
}) {
  if (!enableFirebaseAuth) {
    return allowLocalMockAuth
        ? 'Local mock auth is active. Enable Firebase Auth after project files are ready.'
        : 'Firebase Auth is disabled. Enable Firebase Auth for sign-in.';
  }

  final result = firebaseBootstrapResult ?? FirebaseBootstrapResult.initialized;

  if (!result.isInitialized) {
    return result.errorMessage ??
        'Firebase Auth is enabled but not initialized.';
  }

  return null;
}

/// The longest app start waits for App Check to switch on.
const appCheckActivationTimeout = Duration(seconds: 3);

Future<FirebaseBootstrapResult> initializeFirebaseForPostDee({
  bool enableFirebaseAuth = AppConfig.enableFirebaseAuth,
  FirebaseInitializedAppsChecker? hasInitializedApps,
  FirebaseAppInitializer? initializeApp,
  PostDeeAppCheckActivator? activateAppCheck,
  TargetPlatform? targetPlatform,
  bool isWeb = kIsWeb,
  bool isReleaseBuild = AppConfig.isReleaseBuild,
  Duration appCheckTimeout = appCheckActivationTimeout,
}) async {
  if (!enableFirebaseAuth) {
    return FirebaseBootstrapResult.disabled;
  }

  final hasApps = hasInitializedApps ?? () => Firebase.apps.isNotEmpty;

  if (hasApps()) {
    return FirebaseBootstrapResult.initialized;
  }

  try {
    await (initializeApp ?? _initializeFirebaseApp)();
  } catch (error) {
    if (kDebugMode) {
      debugPrint('Firebase initialization failed: $error');
    }
    return const FirebaseBootstrapResult.setupError(
      'ระบบเข้าสู่ระบบยังไม่พร้อม กรุณาลองใหม่ภายหลัง',
    );
  }

  await _activateAppCheck(
    provider: selectPostDeeAppCheckProvider(
      platform: targetPlatform ?? defaultTargetPlatform,
      isWeb: isWeb,
      isReleaseBuild: isReleaseBuild,
    ),
    activate: activateAppCheck ?? activatePostDeeAppCheck,
    timeout: appCheckTimeout,
  );
  return FirebaseBootstrapResult.initialized;
}

// App Check never blocks app start: a failed or slow activation only means
// requests go out without a token, and the server decides what to do.
Future<void> _activateAppCheck({
  required PostDeeAppCheckProvider? provider,
  required PostDeeAppCheckActivator activate,
  required Duration timeout,
}) async {
  if (provider == null) return;
  try {
    await Future<void>.sync(() => activate(provider)).timeout(timeout);
  } catch (error) {
    if (kDebugMode) {
      debugPrint('App Check activation failed: $error');
    }
  }
}

Future<void> _initializeFirebaseApp() async {
  await Firebase.initializeApp(
    options: kIsWeb ? PostDeeFirebaseWebOptions.currentPlatform : null,
  );
}
