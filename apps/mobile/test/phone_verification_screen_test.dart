import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/features/auth/auth_controller.dart';
import 'package:postdee_mobile/features/auth/phone_verification_countries.dart';
import 'package:postdee_mobile/features/auth/phone_verification_screen.dart';
import 'package:postdee_mobile/features/auth/phone_verification_service.dart';

const _sessionA = AuthSession(userId: 'account-a', idToken: 'token-a');
const _sessionB = AuthSession(userId: 'account-b', idToken: 'token-b');

Future<void> _requestCode(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(const ValueKey('phone-verification-phone-field')),
    '+66812345678',
  );
  await tester.tap(find.byKey(const ValueKey('phone-verification-send-code')));
  await tester.pump();
}

Future<void> _confirmCode(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(const ValueKey('phone-verification-code-field')),
    '123456',
  );
  await tester
      .tap(find.byKey(const ValueKey('phone-verification-confirm-code')));
  await tester.pump();
}

void main() {
  testWidgets('a slow send locks the number and keyboard until failure',
      (tester) async {
    final field = find.byKey(const ValueKey('phone-verification-phone-field'));
    final send = find.byKey(const ValueKey('phone-verification-send-code'));
    final pending = Completer<PhoneVerificationStartResult>();
    final sent = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: PhoneVerificationScreen(
        sessionStore: PostDeeAuthSessionStore(initialSession: _sessionA),
        sendCode: (phone) async {
          sent.add(phone);
          if (sent.length == 1) return pending.future;
          return const PhoneVerificationStartResult.codeSent(
              verificationId: 'retry');
        },
      ),
    ));
    await tester.enterText(field, '0812345678');
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.tap(send);
    await tester.pump();
    await tester.pump(const Duration(seconds: 8));
    expect(tester.widget<TextField>(field).enabled, isFalse);
    expect(find.textContaining('แตะรหัสประเทศเพื่อเปลี่ยน'), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(field, warnIfMissed: false);
    await tester.tap(send);
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse);
    expect(sent, ['+66812345678']);
    expect(tester.widget<TextField>(field).controller!.text, sent.single);
    pending.completeError(const AuthUnavailableException('ส่งรหัส OTP ไม่สำเร็จ'));
    await tester.pumpAndSettle();
    expect(find.text('ส่งรหัส OTP ไม่สำเร็จ'), findsOneWidget);
    expect(find.textContaining('แตะรหัสประเทศเพื่อเปลี่ยน'), findsOneWidget);
    await tester.enterText(field, '0891234567');
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(sent, ['+66812345678', '+66891234567']);
    expect(find.text('ส่งรหัส 6 หลักไปที่ +66891234567'), findsOneWidget);
  });

  testWidgets('limits digits without truncating a paste into another number',
      (tester) async {
    final field = find.byKey(const ValueKey('phone-verification-phone-field'));
    await tester.pumpWidget(MaterialApp(
      home: PhoneVerificationScreen(
        sessionStore: PostDeeAuthSessionStore(initialSession: _sessionA),
      ),
    ));
    String text() => tester.widget<TextField>(field).controller!.text;
    await tester.enterText(field, '08123456789');
    expect(text(), isEmpty);
    for (final number in [
      '081-234 5678',
      '812345678',
      '+66 81-234 5678',
      '+65 8123 4567',
      '+62 812345678901',
      '+1 242 3591234',
      '+1 809 2345678',
    ]) {
      await tester.enterText(field, number);
      expect(text(), number);
      await tester.enterText(field, '${number}9');
      expect(text(), number);
    }
  });

  testWidgets('an over-long paste says why it stays out, and deleting works',
      (tester) async {
    final field = find.byKey(const ValueKey('phone-verification-phone-field'));
    await tester.pumpWidget(MaterialApp(
      home: PhoneVerificationScreen(
        sessionStore: PostDeeAuthSessionStore(initialSession: _sessionA),
      ),
    ));
    String text() => tester.widget<TextField>(field).controller!.text;
    // The country code without its +: too long for a Thai number.
    await tester.enterText(field, '66812345678');
    await tester.pump();
    expect(text(), isEmpty);
    expect(find.text(phoneVerificationTooLongMessage), findsOneWidget);

    await tester.enterText(field, '0812345678');
    await tester.pump();
    expect(text(), '0812345678');
    expect(find.text(phoneVerificationTooLongMessage), findsNothing);

    // Deleting the + of a full number leaves more digits than a local
    // number has; deleting still goes through.
    await tester.enterText(field, '+66812345678');
    await tester.enterText(field, '66812345678');
    await tester.pump();
    expect(text(), '66812345678');
    expect(find.text(phoneVerificationTooLongMessage), findsNothing);
  });

  testWidgets('locks the OTP during confirmation and allows a correction',
      (tester) async {
    final pending = Completer<AuthSession>();
    final code = find.byKey(const ValueKey('phone-verification-code-field'));
    await tester.pumpWidget(MaterialApp(
      home: PhoneVerificationScreen(
        sessionStore: PostDeeAuthSessionStore(initialSession: _sessionA),
        sendCode: (_) async => const PhoneVerificationStartResult.codeSent(
            verificationId: 'first'),
        confirmCode: ({required verificationId, required smsCode}) =>
            pending.future,
      ),
    ));
    await _requestCode(tester);
    await _confirmCode(tester);
    await tester.pump();
    expect(tester.widget<TextField>(code).enabled, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    pending.completeError(const AuthUnavailableException('ยืนยันรหัสไม่สำเร็จ'));
    await tester.pumpAndSettle();
    await tester.enterText(code, '654321');
    expect(tester.widget<TextField>(code).controller!.text, '654321');
  });

  for (final entry in {
    '081-234 5678': '+66812345678',
    '  +66 81-234-5678  ': '+66812345678',
    '+60 12-345 6789': '+60123456789',
    '+65 8123 4567': '+6581234567',
  }.entries) {
    testWidgets('normalizes ${entry.key} before requesting SMS',
        (tester) async {
      final sentTo = <String>[];
      await tester.pumpWidget(MaterialApp(
          home: PhoneVerificationScreen(
        sessionStore: PostDeeAuthSessionStore(initialSession: _sessionA),
        sendCode: (phone) async {
          sentTo.add(phone);
          return const PhoneVerificationStartResult.codeSent(
              verificationId: 'normalized');
        },
      )));
      await tester.enterText(
          find.byKey(const ValueKey('phone-verification-phone-field')),
          entry.key);
      await tester
          .tap(find.byKey(const ValueKey('phone-verification-send-code')));
      await tester.pumpAndSettle();
      expect(sentTo, [entry.value]);
      expect(find.text('ส่งรหัส 6 หลักไปที่ ${entry.value}'), findsOneWidget);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    });
  }

  for (final phone in [
    '081234567',
    '08123456789',
    '+660812345678',
    '081+2345678',
    '+000123456789',
    '+1234567890123456',
    '081abc2345678',
    '+1 415-555-2671',
    '+44 7700-900123',
  ]) {
    testWidgets('does not dispatch malformed phone $phone', (tester) async {
      var calls = 0;
      await tester.pumpWidget(MaterialApp(
          home: PhoneVerificationScreen(
        sessionStore: PostDeeAuthSessionStore(initialSession: _sessionA),
        sendCode: (_) async {
          calls++;
          return const PhoneVerificationStartResult.codeSent(
              verificationId: 'unexpected');
        },
      )));
      await tester.enterText(
          find.byKey(const ValueKey('phone-verification-phone-field')), phone);
      await tester
          .tap(find.byKey(const ValueKey('phone-verification-send-code')));
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(find.textContaining('เบอร์โทร'), findsWidgets);
    });
  }

  for (final phone in ['+1 415-555-2671', '+44 7700-900123']) {
    testWidgets('names a country that is not open yet: $phone',
        (tester) async {
      var calls = 0;
      await tester.pumpWidget(MaterialApp(
          home: PhoneVerificationScreen(
        sessionStore: PostDeeAuthSessionStore(initialSession: _sessionA),
        sendCode: (_) async {
          calls++;
          return const PhoneVerificationStartResult.codeSent(
              verificationId: 'unexpected');
        },
      )));
      await tester.enterText(
          find.byKey(const ValueKey('phone-verification-phone-field')), phone);
      await tester
          .tap(find.byKey(const ValueKey('phone-verification-send-code')));
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(find.text(phoneVerificationUnsupportedCountryMessage),
          findsOneWidget);
    });
  }

  testWidgets('a picked country turns its local number into E.164',
      (tester) async {
    final sentTo = <String>[];
    await tester.pumpWidget(MaterialApp(
        home: PhoneVerificationScreen(
      sessionStore: PostDeeAuthSessionStore(initialSession: _sessionA),
      sendCode: (phone) async {
        sentTo.add(phone);
        return const PhoneVerificationStartResult.codeSent(
            verificationId: 'malaysia');
      },
    )));
    final field = find.byKey(const ValueKey('phone-verification-phone-field'));
    expect(find.text('+66'), findsOneWidget);
    expect(find.text('ไทย แตะรหัสประเทศเพื่อเปลี่ยน'), findsOneWidget);
    expect(tester.widget<TextField>(field).decoration!.hintText, '0812345678');

    await tester.tap(find.byKey(const ValueKey('phone-verification-country')));
    await tester.pumpAndSettle();
    expect(find.text('เลือกประเทศ'), findsOneWidget);
    final list = find.descendant(
        of: find.byKey(const ValueKey('phone-verification-country-sheet')),
        matching: find.byType(Scrollable));
    for (final country in phoneVerificationCountries) {
      final row =
          find.byKey(ValueKey('phone-verification-country-${country.isoCode}'));
      await tester.scrollUntilVisible(row, 40, scrollable: list);
      expect(row, findsOneWidget);
    }
    final malaysia = find.byKey(const ValueKey('phone-verification-country-MY'));
    // Bigger steps back up: 50 steps of 40 px no longer reach the top of the
    // list since the Latin American countries were added.
    await tester.scrollUntilVisible(malaysia, -200, scrollable: list);
    // The list is long enough that scrolling back up can stop with the row
    // at the very top edge; bring it fully into view before tapping.
    await tester.ensureVisible(malaysia);
    await tester.pumpAndSettle();
    await tester.tap(malaysia);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('phone-verification-country-sheet')),
        findsNothing);
    expect(find.text('+60'), findsOneWidget);
    expect(find.text('มาเลเซีย แตะรหัสประเทศเพื่อเปลี่ยน'), findsOneWidget);
    expect(tester.widget<TextField>(field).decoration!.hintText, '0123456789');

    await tester.enterText(field, '012-345 6789');
    await tester
        .tap(find.byKey(const ValueKey('phone-verification-send-code')));
    await tester.pumpAndSettle();
    expect(sentTo, ['+60123456789']);
    expect(find.text('ส่งรหัส 6 หลักไปที่ +60123456789'), findsOneWidget);
  });

  testWidgets('a typed + code moves the picker and closing keeps the choice',
      (tester) async {
    final sentTo = <String>[];
    await tester.pumpWidget(MaterialApp(
        home: PhoneVerificationScreen(
      sessionStore: PostDeeAuthSessionStore(initialSession: _sessionA),
      sendCode: (phone) async {
        sentTo.add(phone);
        throw const AuthUnavailableException(phoneVerificationNumberMessage);
      },
    )));
    final field = find.byKey(const ValueKey('phone-verification-phone-field'));
    await tester.enterText(field, '+84 91 234 5678');
    await tester
        .tap(find.byKey(const ValueKey('phone-verification-send-code')));
    await tester.pumpAndSettle();
    expect(sentTo, ['+84912345678']);
    expect(find.text('+84'), findsOneWidget);
    expect(find.text(phoneVerificationNumberMessage), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('phone-verification-country')));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey('phone-verification-country-close')));
    await tester.pumpAndSettle();
    expect(find.text('+84'), findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, '+84912345678');

    await tester.tap(find.byKey(const ValueKey('phone-verification-country')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('phone-verification-country-TH')));
    await tester.pumpAndSettle();
    expect(find.text('+66'), findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    expect(find.text(phoneVerificationNumberMessage), findsNothing);
  });

  testWidgets(
      'resend sends again after cooldown and uses the new verification ID',
      (tester) async {
    final sends = <String>[];
    final confirmationIds = <String>[];
    final second = Completer<PhoneVerificationStartResult>();
    await tester.pumpWidget(MaterialApp(
        home: PhoneVerificationScreen(
      sessionStore: PostDeeAuthSessionStore(initialSession: _sessionA),
      sendCode: (phone) async {
        sends.add(phone);
        return sends.length == 1
            ? const PhoneVerificationStartResult.codeSent(
                verificationId: 'first')
            : second.future;
      },
      confirmCode: ({required verificationId, required smsCode}) async {
        confirmationIds.add(verificationId);
        return _sessionA;
      },
    )));
    await _requestCode(tester);
    await tester.pumpAndSettle();
    final resend = find.byKey(const ValueKey('phone-verification-resend-code'));
    expect(tester.widget<TextButton>(resend).onPressed, isNull);
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    await tester.enterText(
        find.byKey(const ValueKey('phone-verification-code-field')), '111111');
    await tester.ensureVisible(resend);
    await tester.tap(resend);
    await tester.pump();
    expect(sends, ['+66812345678', '+66812345678']);
    expect(tester.widget<TextButton>(resend).onPressed, isNull);
    final code = find.byKey(const ValueKey('phone-verification-code-field'));
    expect(tester.widget<TextField>(code).enabled, isFalse);
    second.complete(
        const PhoneVerificationStartResult.codeSent(verificationId: 'second'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<TextField>(
                find.byKey(const ValueKey('phone-verification-code-field')))
            .controller!
            .text,
        isEmpty);
    await _confirmCode(tester);
    await tester.pumpAndSettle();
    expect(confirmationIds, ['second']);
  });

  testWidgets('changing the phone does not resend or bypass the send cooldown',
      (tester) async {
    var sends = 0;
    await tester.pumpWidget(MaterialApp(
        home: PhoneVerificationScreen(
      sessionStore: PostDeeAuthSessionStore(initialSession: _sessionA),
      sendCode: (_) async {
        sends++;
        return const PhoneVerificationStartResult.codeSent(verificationId: 'a');
      },
    )));
    await _requestCode(tester);
    await tester.pumpAndSettle();
    final change =
        find.byKey(const ValueKey('phone-verification-change-phone'));
    await tester.ensureVisible(change);
    await tester.tap(change);
    await tester.pumpAndSettle();
    expect(sends, 1);
    expect(find.byKey(const ValueKey('phone-verification-code-field')),
        findsNothing);
    final phone = find.byKey(const ValueKey('phone-verification-phone-field'));
    await tester.enterText(phone, '0891234567');
    await tester
        .tap(find.byKey(const ValueKey('phone-verification-send-code')));
    await tester.pump();
    expect(sends, 1);
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pump(const Duration(seconds: 31));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'verified credentials refresh keeps the phone success screen and binding',
      (tester) async {
    final store = PostDeeAuthSessionStore(initialSession: _sessionA);
    final binding = store.captureSession();
    await tester.pumpWidget(MaterialApp(
        home: PhoneVerificationScreen(
      sessionStore: store,
      sendCode: (_) async =>
          const PhoneVerificationStartResult.codeSent(verificationId: 'a'),
      confirmCode: ({required verificationId, required smsCode}) async =>
          const AuthSession(userId: 'account-a', idToken: 'fresh-a'),
      onVerified: store.updateCredentials,
    )));
    await _requestCode(tester);
    await tester.pumpAndSettle();
    await _confirmCode(tester);
    await tester.pumpAndSettle();
    expect(binding.isCurrent, isTrue);
    expect(store.session.idToken, 'fresh-a');
    expect(find.text('ยืนยันเบอร์เรียบร้อย'), findsOneWidget);
  });

  testWidgets('late phone verification cannot finish for a switched account',
      (tester) async {
    final store = PostDeeAuthSessionStore.instance;
    store.signIn(const AuthSession(userId: 'owner', idToken: 'token'));
    addTearDown(store.clear);
    final pending = Completer<PhoneVerificationStartResult>();
    AuthSession? verified;
    await tester.pumpWidget(MaterialApp(
        home: PhoneVerificationScreen(
      sendCode: (_) => pending.future,
      onVerified: (session) => verified = session,
    )));
    await tester.enterText(
        find.byKey(const ValueKey('phone-verification-phone-field')),
        '+66812345678');
    await tester
        .tap(find.byKey(const ValueKey('phone-verification-send-code')));
    await tester.pump();
    store.signIn(const AuthSession(userId: 'other', idToken: 'other-token'));
    pending.complete(const PhoneVerificationStartResult.autoVerified(
      session: AuthSession(userId: 'owner', idToken: 'fresh-token'),
    ));
    await tester.pumpAndSettle();
    expect(verified, isNull);
    expect(find.text('ยืนยันเบอร์เรียบร้อย'), findsNothing);
    expect(find.textContaining('บัญชีที่เข้าสู่ระบบเปลี่ยน'), findsOneWidget);
  });
  test('local mock verification returns a stable demo user id', () async {
    final session = await DevMockPhoneVerification.confirmCode(
      verificationId: 'dev-mock-verification-id',
      smsCode: DevMockPhoneVerification.demoCode,
    );

    expect(session.userId, 'local-mock-user');
  });
  testWidgets(
      'does not expose demo OTP when local mock verification is disabled',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PhoneVerificationScreen(
            enableFirebaseAuth: false,
            allowLocalMockVerification: false,
          ),
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const ValueKey('phone-verification-phone-field')),
      '+66812345678',
    );
    await tester
        .tap(find.byKey(const ValueKey('phone-verification-send-code')));
    await tester.pumpAndSettle();

    expect(find.text('123456'), findsNothing);
    expect(find.textContaining('Firebase Auth'), findsOneWidget);
  });

  testWidgets('late automatic result cannot update a new account',
      (tester) async {
    final store = PostDeeAuthSessionStore(initialSession: _sessionA);
    final sent = Completer<PhoneVerificationStartResult>();
    final verified = <AuthSession>[];
    await tester.pumpWidget(MaterialApp(
      home: PhoneVerificationScreen(
        sessionStore: store,
        sendCode: (_) => sent.future,
        onVerified: verified.add,
      ),
    ));
    await _requestCode(tester);
    expect(
      tester
          .widget<TextField>(
              find.byKey(const ValueKey('phone-verification-phone-field')))
          .controller!
          .text,
      '+66812345678',
    );
    store.clear();
    store.signIn(_sessionB);
    sent.complete(const PhoneVerificationStartResult.autoVerified(
      session: _sessionA,
    ));
    await tester.pumpAndSettle();

    expect(verified, isEmpty);
    expect(find.text('ยืนยันเบอร์เรียบร้อย'), findsNothing);
    expect(
      tester
          .widget<TextField>(
              find.byKey(const ValueKey('phone-verification-phone-field')))
          .controller!
          .text,
      isEmpty,
    );
  });

  testWidgets('switching account invalidates the SMS screen before dispatch',
      (tester) async {
    final store = PostDeeAuthSessionStore(initialSession: _sessionA);
    var confirmCalls = 0;
    await tester.pumpWidget(MaterialApp(
      home: PhoneVerificationScreen(
        sessionStore: store,
        sendCode: (_) async => const PhoneVerificationStartResult.codeSent(
          verificationId: 'verification-a',
        ),
        confirmCode: ({required verificationId, required smsCode}) async {
          confirmCalls += 1;
          return _sessionA;
        },
      ),
    ));
    await _requestCode(tester);
    await tester.pumpAndSettle();
    store.clear();
    store.signIn(_sessionB);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('phone-verification-code-field')),
        findsNothing);
    await tester
        .tap(find.byKey(const ValueKey('phone-verification-send-code')));
    await tester.pumpAndSettle();
    expect(confirmCalls, 0);
    expect(find.text('ยืนยันเบอร์เรียบร้อย'), findsNothing);
  });

  testWidgets('a pending manual result cannot update a new account',
      (tester) async {
    final store = PostDeeAuthSessionStore(initialSession: _sessionA);
    final confirmed = Completer<AuthSession>();
    final verified = <AuthSession>[];
    await tester.pumpWidget(MaterialApp(
      home: PhoneVerificationScreen(
        sessionStore: store,
        sendCode: (_) async => const PhoneVerificationStartResult.codeSent(
          verificationId: 'verification-a',
        ),
        confirmCode: ({required verificationId, required smsCode}) =>
            confirmed.future,
        onVerified: verified.add,
      ),
    ));
    await _requestCode(tester);
    await tester.pumpAndSettle();
    await _confirmCode(tester);
    store.clear();
    store.signIn(_sessionB);
    confirmed.complete(_sessionA);
    await tester.pumpAndSettle();

    expect(verified, isEmpty);
    expect(find.text('ยืนยันเบอร์เรียบร้อย'), findsNothing);
  });

  testWidgets('disposed screen ignores an automatic completion',
      (tester) async {
    final store = PostDeeAuthSessionStore(initialSession: _sessionA);
    final sent = Completer<PhoneVerificationStartResult>();
    final verified = <AuthSession>[];
    await tester.pumpWidget(MaterialApp(
      home: PhoneVerificationScreen(
        sessionStore: store,
        sendCode: (_) => sent.future,
        onVerified: verified.add,
      ),
    ));
    await _requestCode(tester);
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    sent.complete(const PhoneVerificationStartResult.autoVerified(
      session: _sessionA,
    ));
    await tester.pumpAndSettle();

    expect(verified, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('same account SMS completion still reaches the callback',
      (tester) async {
    final store = PostDeeAuthSessionStore(initialSession: _sessionA);
    final verified = <AuthSession>[];
    await tester.pumpWidget(MaterialApp(
      home: PhoneVerificationScreen(
        sessionStore: store,
        sendCode: (_) async => const PhoneVerificationStartResult.codeSent(
          verificationId: 'verification-a',
        ),
        confirmCode: ({required verificationId, required smsCode}) async =>
            _sessionA,
        onVerified: verified.add,
      ),
    ));
    await _requestCode(tester);
    await tester.pumpAndSettle();
    await _confirmCode(tester);
    await tester.pumpAndSettle();

    expect(verified, [_sessionA]);
    expect(find.text('ยืนยันเบอร์เรียบร้อย'), findsOneWidget);
  });

  testWidgets(
      'a sale-only number offers the plans instead of an SMS (owner 2026-12-10)',
      (tester) async {
    var sends = 0;
    var plansOpened = 0;
    await tester.pumpWidget(MaterialApp(
        home: PhoneVerificationScreen(
      sessionStore: PostDeeAuthSessionStore(initialSession: _sessionA),
      sendCode: (_) async {
        sends++;
        return const PhoneVerificationStartResult.codeSent(
            verificationId: 'unexpected');
      },
      openPlans: (_) async => plansOpened++,
    )));
    expect(find.byKey(const ValueKey('phone-verification-sale-only')),
        findsNothing);

    await tester.enterText(
        find.byKey(const ValueKey('phone-verification-phone-field')),
        '+679 912 3456');
    await tester.tap(find.byKey(const ValueKey('phone-verification-send-code')));
    await tester.pumpAndSettle();

    expect(sends, 0);
    expect(find.text(phoneVerificationSaleOnlyMessage), findsOneWidget);
    expect(find.text(phoneVerificationUnsupportedCountryMessage), findsNothing);
    await tester.tap(find.byKey(const ValueKey('phone-verification-see-plans')));
    await tester.pumpAndSettle();
    expect(plansOpened, 1);

    // A number from an open country goes out and the notice leaves.
    await tester.enterText(
        find.byKey(const ValueKey('phone-verification-phone-field')),
        '+66812345678');
    await tester.tap(find.byKey(const ValueKey('phone-verification-send-code')));
    await tester.pumpAndSettle();
    expect(sends, 1);
    expect(find.byKey(const ValueKey('phone-verification-sale-only')),
        findsNothing);
  });

  testWidgets('a sale-only device region shows the notice before any number',
      (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'FJ')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    var plansOpened = 0;
    await tester.pumpWidget(MaterialApp(
        home: PhoneVerificationScreen(
      sessionStore: PostDeeAuthSessionStore(initialSession: _sessionA),
      openPlans: (_) async => plansOpened++,
    )));

    expect(find.text(phoneVerificationSaleOnlyMessage), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('phone-verification-see-plans')));
    await tester.pumpAndSettle();
    expect(plansOpened, 1);
  });

  testWidgets(
      'the picker lists the sale-only countries and choosing one offers the '
      'plans without an SMS (release review 2026-12-10)', (tester) async {
    final sentTo = <String>[];
    var plansOpened = 0;
    await tester.pumpWidget(MaterialApp(
        home: PhoneVerificationScreen(
      sessionStore: PostDeeAuthSessionStore(initialSession: _sessionA),
      sendCode: (phone) async {
        sentTo.add(phone);
        return const PhoneVerificationStartResult.codeSent(
            verificationId: 'after-sale-only');
      },
      openPlans: (_) async => plansOpened++,
    )));
    final field = find.byKey(const ValueKey('phone-verification-phone-field'));
    final send = find.byKey(const ValueKey('phone-verification-send-code'));
    final notice = find.byKey(const ValueKey('phone-verification-sale-only'));
    expect(notice, findsNothing);

    await tester.tap(find.byKey(const ValueKey('phone-verification-country')));
    await tester.pumpAndSettle();
    final list = find.descendant(
        of: find.byKey(const ValueKey('phone-verification-country-sheet')),
        matching: find.byType(Scrollable));
    final heading =
        find.byKey(const ValueKey('phone-verification-sale-only-heading'));
    await tester.scrollUntilVisible(heading, 200, scrollable: list);
    expect(find.text('สมัครแพ็กเกจได้ ไม่มีเครดิตฟรี'), findsOneWidget);
    // The group comes after every open country.
    expect(
        tester.getTopLeft(heading).dy,
        greaterThan(tester
            .getTopLeft(find.byKey(const ValueKey('phone-verification-country-BR')))
            .dy));
    for (final country in phoneSaleOnlyCountries) {
      final row =
          find.byKey(ValueKey('phone-verification-country-${country.isoCode}'));
      await tester.scrollUntilVisible(row, 40, scrollable: list);
      expect(row, findsOneWidget);
      expect(
          find.descendant(of: row, matching: find.text(country.thaiName)),
          findsOneWidget);
    }
    final fiji = find.byKey(const ValueKey('phone-verification-country-FJ'));
    await tester.scrollUntilVisible(fiji, -200, scrollable: list);
    await tester.ensureVisible(fiji);
    await tester.pumpAndSettle();
    await tester.tap(fiji);
    await tester.pumpAndSettle();

    expect(find.text('+679'), findsOneWidget);
    expect(find.text('ฟิจิ แตะรหัสประเทศเพื่อเปลี่ยน'), findsOneWidget);
    expect(notice, findsOneWidget);
    expect(find.text(phoneVerificationSaleOnlyMessage), findsOneWidget);

    // A local number is never texted to a sale-only country.
    await tester.enterText(field, '912 3456');
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(sentTo, isEmpty);
    expect(notice, findsOneWidget);
    expect(find.text(phoneVerificationNumberMessage), findsNothing);
    expect(find.text(phoneVerificationUnsupportedCountryMessage), findsNothing);
    await tester.tap(find.byKey(const ValueKey('phone-verification-see-plans')));
    await tester.pumpAndSettle();
    expect(plansOpened, 1);

    // Open countries are unchanged: picking one hides the notice and texts.
    await tester.tap(find.byKey(const ValueKey('phone-verification-country')));
    await tester.pumpAndSettle();
    final thailand =
        find.byKey(const ValueKey('phone-verification-country-TH'));
    await tester.scrollUntilVisible(thailand, -400, scrollable: list);
    await tester.ensureVisible(thailand);
    await tester.pumpAndSettle();
    await tester.tap(thailand);
    await tester.pumpAndSettle();
    expect(notice, findsNothing);
    await tester.enterText(field, '081-234 5678');
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(sentTo, ['+66812345678']);
  });
}
