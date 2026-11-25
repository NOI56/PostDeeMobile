import 'dart:async';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/firebase_bootstrap.dart';
import 'package:postdee_mobile/core/auth/postdee_app_check.dart';

void main() {
  test('describes local mock auth mode when Firebase auth is disabled', () {
    expect(
      describeFirebaseAuthSetup(
        enableFirebaseAuth: false,
        allowLocalMockAuth: true,
      ),
      'Local mock auth is active. Enable Firebase Auth after project files are ready.',
    );
  });

  test('describes disabled Firebase auth when local mock auth is blocked', () {
    expect(
      describeFirebaseAuthSetup(
        enableFirebaseAuth: false,
        allowLocalMockAuth: false,
      ),
      'Firebase Auth is disabled. Enable Firebase Auth for sign-in.',
    );
  });

  test('describes Firebase setup errors when Firebase auth is enabled', () {
    expect(
      describeFirebaseAuthSetup(
        enableFirebaseAuth: true,
        firebaseBootstrapResult: const FirebaseBootstrapResult.setupError(
          'Missing Firebase project files',
        ),
      ),
      'Missing Firebase project files',
    );
  });

  test('skips Firebase initialization when Firebase auth is disabled',
      () async {
    var initializeCalls = 0;
    final activated = <PostDeeAppCheckProvider>[];

    final result = await initializeFirebaseForPostDee(
      enableFirebaseAuth: false,
      hasInitializedApps: () => false,
      initializeApp: () async {
        initializeCalls += 1;
      },
      activateAppCheck: (provider) async => activated.add(provider),
    );

    expect(initializeCalls, 0);
    expect(activated, isEmpty);
    expect(result, FirebaseBootstrapResult.disabled);
  });

  test('initializes Firebase when Firebase auth is enabled and no app exists',
      () async {
    var initializeCalls = 0;
    final activated = <PostDeeAppCheckProvider>[];

    final result = await initializeFirebaseForPostDee(
      enableFirebaseAuth: true,
      hasInitializedApps: () => false,
      initializeApp: () async {
        initializeCalls += 1;
      },
      activateAppCheck: (provider) async => activated.add(provider),
      targetPlatform: TargetPlatform.android,
      isWeb: false,
      isReleaseBuild: false,
    );

    expect(initializeCalls, 1);
    expect(activated, [PostDeeAppCheckProvider.debug]);
    expect(result, FirebaseBootstrapResult.initialized);
  });

  test(
      'returns a setup error instead of throwing when Firebase initialization fails',
      () async {
    final activated = <PostDeeAppCheckProvider>[];
    final result = await initializeFirebaseForPostDee(
      enableFirebaseAuth: true,
      hasInitializedApps: () => false,
      initializeApp: () async {
        throw Exception('missing google-services.json');
      },
      activateAppCheck: (provider) async => activated.add(provider),
    );

    expect(activated, isEmpty);

    expect(result.isEnabled, isTrue);
    expect(result.isInitialized, isFalse);
    expect(
        result.errorMessage, 'ระบบเข้าสู่ระบบยังไม่พร้อม กรุณาลองใหม่ภายหลัง');
    expect(result.errorMessage, isNot(contains('Exception')));
    expect(result.errorMessage, isNot(contains('google-services.json')));
  });

  group('App Check', () {
    test('chooses the provider for each platform and build mode', () {
      PostDeeAppCheckProvider? select(TargetPlatform platform,
              {bool isWeb = false, required bool release}) =>
          selectPostDeeAppCheckProvider(
              platform: platform, isWeb: isWeb, isReleaseBuild: release);

      expect(select(TargetPlatform.android, release: true),
          PostDeeAppCheckProvider.playIntegrity);
      expect(select(TargetPlatform.android, release: false),
          PostDeeAppCheckProvider.debug);
      expect(select(TargetPlatform.iOS, release: true),
          PostDeeAppCheckProvider.deviceCheck);
      expect(select(TargetPlatform.iOS, release: false),
          PostDeeAppCheckProvider.debug);
      for (final release in [true, false]) {
        expect(select(TargetPlatform.android, isWeb: true, release: release),
            isNull);
        for (final platform in [
          TargetPlatform.macOS,
          TargetPlatform.windows,
          TargetPlatform.linux,
          TargetPlatform.fuchsia,
        ]) {
          expect(select(platform, release: release), isNull);
        }
      }
    });

    test('release providers never use the debug provider or its token', () {
      final playIntegrity = postDeeAppCheckSdkProviders(
          PostDeeAppCheckProvider.playIntegrity,
          debugToken: 'staging-debug-token');
      expect(playIntegrity.android, isA<AndroidPlayIntegrityProvider>());
      expect(playIntegrity.apple, isA<AppleDeviceCheckProvider>());

      final deviceCheck = postDeeAppCheckSdkProviders(
          PostDeeAppCheckProvider.deviceCheck,
          debugToken: 'staging-debug-token');
      expect(deviceCheck.android, isA<AndroidPlayIntegrityProvider>());
      expect(deviceCheck.apple, isA<AppleDeviceCheckProvider>());
    });

    test('the debug provider passes a set debug token and leaves an empty one',
        () {
      final configured = postDeeAppCheckSdkProviders(
          PostDeeAppCheckProvider.debug,
          debugToken: ' staging-debug-token ');
      expect(
          configured.android,
          isA<AndroidDebugProvider>().having((provider) => provider.debugToken,
              'debug token', 'staging-debug-token'));
      expect(
          configured.apple,
          isA<AppleDebugProvider>().having((provider) => provider.debugToken,
              'debug token', 'staging-debug-token'));

      final generated = postDeeAppCheckSdkProviders(
          PostDeeAppCheckProvider.debug,
          debugToken: '  ');
      expect(
          generated.android,
          isA<AndroidDebugProvider>().having(
              (provider) => provider.debugToken, 'debug token', isNull));
      expect(
          generated.apple,
          isA<AppleDebugProvider>().having(
              (provider) => provider.debugToken, 'debug token', isNull));
    });

    for (final buildCase in [
      (
        platform: TargetPlatform.android,
        release: true,
        expected: PostDeeAppCheckProvider.playIntegrity
      ),
      (
        platform: TargetPlatform.android,
        release: false,
        expected: PostDeeAppCheckProvider.debug
      ),
      (
        platform: TargetPlatform.iOS,
        release: true,
        expected: PostDeeAppCheckProvider.deviceCheck
      ),
      (
        platform: TargetPlatform.iOS,
        release: false,
        expected: PostDeeAppCheckProvider.debug
      ),
    ]) {
      test(
          'activates ${buildCase.expected.name} on ${buildCase.platform.name} '
          '${buildCase.release ? 'release' : 'debug'} after Firebase starts',
          () async {
        final steps = <String>[];

        final result = await initializeFirebaseForPostDee(
          enableFirebaseAuth: true,
          hasInitializedApps: () => false,
          initializeApp: () async => steps.add('firebase'),
          activateAppCheck: (provider) async =>
              steps.add('app-check:${provider.name}'),
          targetPlatform: buildCase.platform,
          isWeb: false,
          isReleaseBuild: buildCase.release,
        );

        expect(steps, ['firebase', 'app-check:${buildCase.expected.name}']);
        expect(result, FirebaseBootstrapResult.initialized);
      });
    }

    test('skips App Check on web and desktop builds', () async {
      for (final target in [
        (platform: TargetPlatform.android, isWeb: true),
        (platform: TargetPlatform.macOS, isWeb: false),
        (platform: TargetPlatform.windows, isWeb: false),
      ]) {
        final activated = <PostDeeAppCheckProvider>[];
        final result = await initializeFirebaseForPostDee(
          enableFirebaseAuth: true,
          hasInitializedApps: () => false,
          initializeApp: () async {},
          activateAppCheck: (provider) async => activated.add(provider),
          targetPlatform: target.platform,
          isWeb: target.isWeb,
          isReleaseBuild: true,
        );

        expect(activated, isEmpty);
        expect(result, FirebaseBootstrapResult.initialized);
      }
    });

    test('an App Check activation failure never blocks app start', () async {
      for (final activate in <PostDeeAppCheckActivator>[
        (_) => throw StateError('private provider failure'),
        (_) async => throw StateError('private provider failure'),
      ]) {
        final result = await initializeFirebaseForPostDee(
          enableFirebaseAuth: true,
          hasInitializedApps: () => false,
          initializeApp: () async {},
          activateAppCheck: activate,
          targetPlatform: TargetPlatform.android,
          isWeb: false,
          isReleaseBuild: true,
        );

        expect(result, FirebaseBootstrapResult.initialized);
      }
    });

    test('a slow App Check activation stops waiting at the time limit',
        () async {
      final never = Completer<void>();
      final stopwatch = Stopwatch()..start();

      final result = await initializeFirebaseForPostDee(
        enableFirebaseAuth: true,
        hasInitializedApps: () => false,
        initializeApp: () async {},
        activateAppCheck: (_) => never.future,
        targetPlatform: TargetPlatform.iOS,
        isWeb: false,
        isReleaseBuild: true,
        appCheckTimeout: const Duration(milliseconds: 50),
      );

      expect(result, FirebaseBootstrapResult.initialized);
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 2)));
      expect(appCheckActivationTimeout, const Duration(seconds: 3));
    });
  });
}
