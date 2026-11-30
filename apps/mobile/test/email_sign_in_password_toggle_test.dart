import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/auth/auth_controller.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_publish_draft_store.dart';

/// The email sign-in password can be shown while typing (tester feedback
/// 2026-11-30), so a seller can check it before signing in.
class _Email implements EmailAuthGateway, EmailAccountRecoveryGateway {
  final signIns = <String>[];

  @override
  Future<AuthSession> signIn(
      {required String email,
      required String password,
      required bool createAccount}) async {
    signIns.add(password);
    throw const AuthUnavailableException('Fake sign-in was declined.');
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {}
  @override
  Future<void> sendEmailVerification() async {}
  @override
  Future<AuthSession> reloadSession() async =>
      throw StateError('Unexpected account reload');
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance.clear();
  });

  final dialog = find.byKey(const ValueKey('email-sign-in-form'));
  final toggle = find.byKey(const ValueKey('email-password-visibility'));
  Finder passwordField() =>
      find.descendant(of: dialog, matching: find.byType(TextField)).last;

  Future<_Email> openEmailSignIn(WidgetTester tester,
      {Locale locale = const Locale('en'), bool dark = false}) async {
    final email = _Email();
    final language = PostDeeLanguageController(initialLocale: locale);
    addTearDown(language.dispose);
    AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
    addTearDown(() => AppTheme.applyThemeMode(ThemeMode.light));
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      locale: locale,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: PostDeeShell(
        languageController: language,
        emailAuthGateway: email,
        uploaderDraftStore: TestPublishDraftStore(ownerUserId: 'nobody'),
      ),
    ));
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('login-email-sign-in'));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(dialog, findsOneWidget);
    return email;
  }

  bool obscured(WidgetTester tester) =>
      tester.widget<TextField>(passwordField()).obscureText;

  testWidgets('the password starts hidden and the eye shows and hides it',
      (tester) async {
    final email = await openEmailSignIn(tester);
    await tester.enterText(passwordField(), 'secret-123');
    await tester.pump();

    expect(obscured(tester), isTrue);
    expect(find.byTooltip('Show password'), findsOneWidget);
    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);

    await tester.tap(toggle);
    await tester.pump();
    expect(obscured(tester), isFalse);
    expect(find.byTooltip('Hide password'), findsOneWidget);
    expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
    expect(find.text('secret-123'), findsOneWidget);

    await tester.tap(toggle);
    await tester.pump();
    expect(obscured(tester), isTrue);

    // The typed password is kept and still sent as typed.
    await tester.enterText(
        find.descendant(of: dialog, matching: find.byType(TextField)).first,
        'seller@example.com');
    await tester.tap(
        find.descendant(of: dialog, matching: find.byType(FilledButton)));
    await tester.pumpAndSettle();
    expect(email.signIns, ['secret-123']);
  });

  testWidgets('a shown password never learns into keyboard suggestions',
      (tester) async {
    await openEmailSignIn(tester);
    await tester.tap(toggle);
    await tester.pump();
    final field = tester.widget<TextField>(passwordField());
    expect(field.obscureText, isFalse);
    expect(field.autocorrect, isFalse);
    expect(field.enableSuggestions, isFalse);
  });

  testWidgets('the eye button is a full-size tap target in dark mode',
      (tester) async {
    await openEmailSignIn(tester, dark: true);
    final size = tester.getSize(toggle);
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
  });

  for (final (code, show, hide) in const [
    ('th', 'แสดงรหัสผ่าน', 'ซ่อนรหัสผ่าน'),
    ('vi', 'Hiện mật khẩu', 'Ẩn mật khẩu'),
    ('tl', 'Ipakita ang password', 'Itago ang password'),
  ]) {
    testWidgets('the eye button is named in $code', (tester) async {
      await openEmailSignIn(tester, locale: Locale(code));
      expect(find.byTooltip(show), findsOneWidget);
      await tester.tap(toggle);
      await tester.pump();
      expect(find.byTooltip(hide), findsOneWidget);
    });
  }
}
