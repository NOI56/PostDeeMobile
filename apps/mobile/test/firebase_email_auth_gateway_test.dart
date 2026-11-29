import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/features/auth/auth_controller.dart';
import 'package:postdee_mobile/features/auth/auth_message_localization.dart';
import 'package:postdee_mobile/features/auth/firebase_email_auth_gateway.dart';

/// Only the two email calls are used; anything else fails the test loudly.
class _FailingFirebaseAuth implements firebase_auth.FirebaseAuth {
  _FailingFirebaseAuth(this.error);

  final firebase_auth.FirebaseAuthException error;
  final calls = <String>[];

  @override
  Future<firebase_auth.UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    calls.add('signIn');
    throw error;
  }

  @override
  Future<firebase_auth.UserCredential> createUserWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    calls.add('create');
    throw error;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

Future<String> _failureMessage(String code,
    {bool createAccount = false}) async {
  final auth = _FailingFirebaseAuth(firebase_auth.FirebaseAuthException(
    code: code,
    // Firebase's own English text must never reach the seller.
    message:
        'The supplied auth credential is incorrect, malformed or has expired.',
  ));
  try {
    await FirebaseEmailAuthGateway(firebaseAuth: auth).signIn(
      email: 'seller@example.com',
      password: 'secret123',
      createAccount: createAccount,
    );
  } on AuthUnavailableException catch (error) {
    expect(auth.calls, [createAccount ? 'create' : 'signIn']);
    return error.message;
  }
  fail('Email sign-in should have failed for $code');
}

Future<BuildContext> _context(WidgetTester tester, String language) async {
  late BuildContext context;
  await tester.pumpWidget(MaterialApp(
    locale: Locale(language),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Builder(builder: (value) {
      context = value;
      return const SizedBox();
    }),
  ));
  await tester.pumpAndSettle();
  return context;
}

const _wrongCredentials =
    'อีเมลหรือรหัสผ่านไม่ถูกต้อง หากยังไม่มีบัญชี กดสร้างบัญชีใหม่ด้านล่าง';
const _emailInUse =
    'อีเมลนี้มีบัญชีแล้ว กรุณาเข้าสู่ระบบแทน หากจำรหัสผ่านไม่ได้ กดลืมรหัสผ่าน';

void main() {
  test('wrong email or password explains what to do in Thai', () async {
    for (final code in [
      'invalid-credential',
      'wrong-password',
      'user-not-found',
      'INVALID_LOGIN_CREDENTIALS',
    ]) {
      expect(await _failureMessage(code), _wrongCredentials, reason: code);
    }
  });

  test('known account problems use app-owned Thai copy', () async {
    expect(await _failureMessage('email-already-in-use', createAccount: true),
        _emailInUse);
    expect(await _failureMessage('invalid-email'), 'กรอกอีเมลให้ถูกต้อง');
    expect(await _failureMessage('weak-password', createAccount: true),
        'รหัสผ่านนี้ยังไม่ปลอดภัยพอ กรุณาตั้งรหัสผ่านที่ยาวขึ้น');
    expect(await _failureMessage('user-disabled'),
        'บัญชีนี้ถูกระงับ กรุณาติดต่อทีมงาน');
    expect(await _failureMessage('too-many-requests'),
        'ลองหลายครั้งเกินไป กรุณารอสักครู่แล้วลองใหม่');
    expect(await _failureMessage('network-request-failed'),
        'ดำเนินการไม่สำเร็จ กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่');
    expect(await _failureMessage('operation-not-allowed'),
        'Email sign-in is not configured yet');
  });

  test('unknown Firebase errors never show Firebase text', () async {
    final message = await _failureMessage('internal-error');
    expect(message, 'เข้าสู่ระบบไม่สำเร็จ กรุณาลองใหม่อีกครั้ง');
    expect(message, isNot(contains('credential')));
  });

  testWidgets('every email failure message has Thai and English copy',
      (tester) async {
    const english = <String, String>{
      _wrongCredentials:
          'Incorrect email or password. New to PostDee? Tap Create an account below.',
      _emailInUse:
          'This email already has an account. Sign in instead, or tap Forgot password if you do not remember it.',
      'รหัสผ่านนี้ยังไม่ปลอดภัยพอ กรุณาตั้งรหัสผ่านที่ยาวขึ้น':
          'This password is too weak. Choose a longer password.',
      'บัญชีนี้ถูกระงับ กรุณาติดต่อทีมงาน':
          'This account has been disabled. Please contact support.',
      'ลองหลายครั้งเกินไป กรุณารอสักครู่แล้วลองใหม่':
          'Too many attempts. Wait a moment and try again.',
      'Email sign-in is not configured yet':
          'Email sign-in is not available right now. Please try again later.',
    };
    final thai = await _context(tester, 'th');
    for (final entry in english.entries) {
      expect(
          localizeAuthMessage(thai, entry.key),
          entry.key.startsWith('Email')
              ? 'ยังเข้าสู่ระบบด้วยอีเมลไม่ได้ กรุณาลองใหม่ภายหลัง'
              : entry.key);
    }
    final en = await _context(tester, 'en');
    for (final entry in english.entries) {
      expect(localizeAuthMessage(en, entry.key), entry.value);
    }
  });
}
