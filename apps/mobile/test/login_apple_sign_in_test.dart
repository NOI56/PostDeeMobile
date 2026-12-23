import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/auth/auth_controller.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_publish_draft_store.dart';

class _RecordingAppleGateway implements AppleAuthGateway {
  int signIns = 0;

  @override
  Future<AuthSession> signIn() async {
    signIns += 1;
    throw const AuthUnavailableException('Apple Sign-In is not configured yet');
  }

  @override
  Future<void> signOut() async {}
}

Widget _app(PostDeeShell shell, {required String languageCode}) => MaterialApp(
      theme: AppTheme.light,
      locale: Locale(languageCode),
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: shell,
    );

Future<_RecordingAppleGateway> _pumpLogin(WidgetTester tester,
    {String languageCode = 'en'}) async {
  SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
  PostDeeAuthSessionStore.instance.clear();
  addTearDown(PostDeeAuthSessionStore.instance.clear);
  final language =
      PostDeeLanguageController(initialLocale: Locale(languageCode));
  addTearDown(language.dispose);
  final gateway = _RecordingAppleGateway();
  await tester.pumpWidget(_app(
    PostDeeShell(
      uploaderDraftStore: TestPublishDraftStore(),
      languageController: language,
      appleAuthGateway: gateway,
    ),
    languageCode: languageCode,
  ));
  await tester.pumpAndSettle();
  return gateway;
}

final _apple = find.byKey(const ValueKey('login-apple-sign-in'));
final _google = find.ancestor(
  of: find.byKey(const ValueKey('google-sign-in-logo')),
  matching: find.byType(FilledButton),
);

void main() {
  testWidgets(
    'iPhone login offers Sign in with Apple first, as large as Google',
    (tester) async {
      final gateway = await _pumpLogin(tester);

      expect(_apple, findsOneWidget);
      expect(find.text('Sign in with Apple'), findsOneWidget);
      expect(tester.getTopLeft(_apple).dy,
          lessThan(tester.getTopLeft(_google).dy));
      expect(tester.getSize(_apple).height,
          greaterThanOrEqualTo(tester.getSize(_google).height));
      expect(tester.getSize(_apple).width, tester.getSize(_google).width);

      await tester.tap(_apple);
      await tester.pumpAndSettle();
      expect(gateway.signIns, 1);
      expect(PostDeeAuthSessionStore.instance.session.isSignedIn, isFalse);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Thai iPhone login labels the Apple button in Thai',
    (tester) async {
      await _pumpLogin(tester, languageCode: 'th');

      expect(find.text('เข้าสู่ระบบด้วย Apple'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  // Sign in with Apple is not on the website, and a browser on an iPhone
  // reports the iPhone as its platform: the button failed on every tap.
  testWidgets(
    'the website on an iPhone or iPad offers Google and email only',
    (tester) async {
      PostDeeLayout.debugIsWebOverride = true;
      addTearDown(() => PostDeeLayout.debugIsWebOverride = null);
      await _pumpLogin(tester);

      expect(_apple, findsNothing);
      expect(find.text('Sign in with Apple'), findsNothing);
      expect(_google, findsOneWidget);
      expect(find.text('Sign in with email'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Android login keeps Google and email only',
    (tester) async {
      await _pumpLogin(tester);

      expect(_apple, findsNothing);
      expect(find.text('Sign in with Apple'), findsNothing);
      expect(_google, findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
