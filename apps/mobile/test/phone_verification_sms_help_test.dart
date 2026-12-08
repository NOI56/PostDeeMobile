import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/auth/phone_verification_screen.dart';
import 'package:postdee_mobile/features/auth/phone_verification_service.dart';

import 'support/line_break_expectations.dart';

// Launch audit 2026-12-08, B23: when the SMS never came, the code step only
// offered resend and change number. A "Didn't get the SMS?" entry now opens
// a short sheet with what to check and how to reach the team.

const _owner = 'sms-help-owner';

Finder _key(String value) => find.byKey(ValueKey(value));

Future<void> _openCodeStep(WidgetTester tester,
    {Locale locale = const Locale('th'), double scale = 1}) async {
  final sessions = PostDeeAuthSessionStore(
      initialSession: const AuthSession(userId: _owner, idToken: 'token'));
  addTearDown(sessions.dispose);
  AppTheme.applyThemeMode(ThemeMode.light);
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: AppTheme.light,
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            disableAnimations: true, textScaler: TextScaler.linear(scale)),
        child: child!),
    home: PhoneVerificationScreen(
      sessionStore: sessions,
      enableFirebaseAuth: false,
      allowLocalMockVerification: false,
      sendCode: (_) async => const PhoneVerificationStartResult.codeSent(
          verificationId: 'sms-help-request'),
      confirmCode: ({required verificationId, required smsCode}) async =>
          const AuthSession(userId: _owner, idToken: 'verified'),
    ),
  ));
  await tester.pumpAndSettle();
  await tester.enterText(_key('phone-verification-phone-field'), '0812345678');
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  final send = _key('phone-verification-send-code');
  await tester.ensureVisible(send);
  await tester.pumpAndSettle();
  await tester.tap(send);
  await tester.pumpAndSettle();
}

Future<void> _openHelp(WidgetTester tester) async {
  final help = _key('phone-verification-sms-help');
  await tester.ensureVisible(help);
  await tester.pumpAndSettle();
  await tester.tap(help);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the code step offers help when the SMS does not come (Thai)',
      (tester) async {
    await _openCodeStep(tester);
    expect(findDisplayText('ไม่ได้รับ SMS?'), findsOneWidget);

    await _openHelp(tester);
    expect(_key('phone-verification-sms-help-sheet'), findsOneWidget);
    for (final (index, step) in [
      'ตรวจเบอร์โทรและรหัสประเทศให้ถูกต้อง',
      'รอ 1–2 นาที บางครั้ง SMS มาช้า',
      'ดูว่าเครื่องไม่ได้บล็อก SMS หรือกรองไว้เป็นสแปม',
      'ถ้ายังไม่ได้ ลองใหม่ภายหลัง',
      'ติดต่อทีมงานที่ postdee.support@gmail.com',
    ].indexed) {
      final line = _key('phone-verification-sms-help-step-${index + 1}');
      expect(line, findsOneWidget);
      expect(
          tester
              .widget<Text>(line)
              .data!
              .replaceAll(String.fromCharCode(0x2060), '')
              .replaceAll(String.fromCharCode(0xA0), ' '),
          '${index + 1}. $step');
    }

    await tester.tap(_key('phone-verification-sms-help-close'));
    await tester.pumpAndSettle();
    expect(_key('phone-verification-sms-help-sheet'), findsNothing);
    // The code step is still there to type the code.
    expect(_key('phone-verification-confirm-code'), findsOneWidget);
  });

  testWidgets('English copy, and it fits large text', (tester) async {
    await _openCodeStep(tester, locale: const Locale('en'), scale: 2);
    expect(findDisplayText("Didn't get the SMS?"), findsOneWidget);
    await _openHelp(tester);
    expect(tester.takeException(), isNull);
    expect(findDisplayText("Didn't get the SMS?"), findsWidgets);
    expect(
        find.textContaining('Contact us at postdee.support@gmail.com'),
        findsOneWidget);
    expect(find.textContaining('Check the phone number and the country code'),
        findsOneWidget);
  });
}
