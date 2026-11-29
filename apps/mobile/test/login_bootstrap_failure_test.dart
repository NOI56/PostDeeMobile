import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/auth/firebase_bootstrap.dart';
import 'package:postdee_mobile/core/config/app_config.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Exercise the real Firebase-enabled login gate without initializing a native
// SDK: flutter test --dart-define=ENABLE_FIREBASE_AUTH=true test/login_bootstrap_failure_test.dart
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
    PostDeeAuthSessionStore.instance.clear();
  });
  tearDown(PostDeeAuthSessionStore.instance.clear);

  for (final language in ['th', 'en']) {
    for (final legacy in [false, true]) {
      testWidgets(
          '$language login gate hides ${legacy ? 'legacy' : 'current'} bootstrap details',
          (tester) async {
        final failure = legacy
            ? const FirebaseBootstrapResult.setupError(
                'Firebase Auth is enabled but Firebase is not configured. Original error: PlatformException(private configuration path)')
            : await initializeFirebaseForPostDee(
                enableFirebaseAuth: true,
                hasInitializedApps: () => false,
                initializeApp: () async => throw StateError(
                    'Original error: private configuration path'),
              );
        final controller =
            PostDeeLanguageController(initialLocale: Locale(language));
        addTearDown(controller.dispose);
        await tester.pumpWidget(MaterialApp(
          locale: Locale(language),
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: PostDeeShell(
              languageController: controller, firebaseBootstrapResult: failure),
        ));
        await tester.pumpAndSettle();
        expect(
            find.text(language == 'th'
                ? 'ยังเข้าสู่ระบบไม่ได้ กรุณาลองใหม่ภายหลัง'
                : 'Sign-in is not available right now. Please try again later.'),
            findsOneWidget);
        expect(find.textContaining('Original error'), findsNothing);
        expect(find.textContaining('PlatformException'), findsNothing);
        expect(find.textContaining('private configuration'), findsNothing);
        expect(tester.takeException(), isNull);
      }, skip: !AppConfig.enableFirebaseAuth);
    }
  }
}
