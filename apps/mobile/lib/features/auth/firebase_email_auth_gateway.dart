import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;

import '../../core/auth/auth_session.dart';
import '../../core/auth/firebase_bootstrap.dart';
import '../../core/config/app_config.dart';
import 'auth_controller.dart';

class FirebaseEmailAuthGateway
    implements EmailAuthGateway, EmailAccountRecoveryGateway {
  FirebaseEmailAuthGateway({
    firebase_auth.FirebaseAuth? firebaseAuth,
  }) : _firebaseAuth = firebaseAuth ?? firebase_auth.FirebaseAuth.instance;

  final firebase_auth.FirebaseAuth _firebaseAuth;

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _firebaseAuth.sendPasswordResetEmail(email: email);
    } on firebase_auth.FirebaseAuthException catch (error) {
      // Keep the same success message when Firebase uses an older setup that
      // reports unknown emails; do not reveal whether an account exists.
      if (error.code == 'user-not-found') return;
      throw const AuthUnavailableException(
          'ส่งอีเมลตั้งรหัสผ่านไม่สำเร็จ กรุณาลองใหม่');
    }
  }

  @override
  Future<void> sendEmailVerification() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) {
      throw const AuthUnavailableException('กรุณาเข้าสู่ระบบก่อน');
    }
    if (user.emailVerified) return;
    try {
      await user.sendEmailVerification();
    } on firebase_auth.FirebaseAuthException {
      throw const AuthUnavailableException(
          'ส่งอีเมลยืนยันไม่สำเร็จ กรุณาลองใหม่');
    }
  }

  @override
  Future<AuthSession> reloadSession() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) throw const AuthSessionChangedException();
    await user.reload();
    final refreshed = _firebaseAuth.currentUser;
    if (refreshed == null || refreshed.uid != user.uid) {
      throw const AuthSessionChangedException();
    }
    final token = (await refreshed.getIdToken(true))?.trim();
    if (token == null ||
        token.isEmpty ||
        _firebaseAuth.currentUser?.uid != user.uid) {
      throw const AuthSessionChangedException();
    }
    return AuthSession.authenticated(
        userId: refreshed.uid,
        idToken: token,
        email: refreshed.email,
        displayName: refreshed.displayName,
        emailVerified: refreshed.emailVerified);
  }

  @override
  Future<AuthSession> signIn({
    required String email,
    required String password,
    required bool createAccount,
  }) async {
    try {
      final credential = createAccount
          ? await _firebaseAuth.createUserWithEmailAndPassword(
              email: email,
              password: password,
            )
          : await _firebaseAuth.signInWithEmailAndPassword(
              email: email,
              password: password,
            );
      final user = credential.user ?? _firebaseAuth.currentUser;

      if (user == null) {
        throw const AuthUnavailableException(
          'Firebase Auth did not return a signed-in user',
        );
      }

      final idToken = (await user.getIdToken())?.trim();

      if (idToken == null || idToken.isEmpty) {
        throw const AuthUnavailableException(
          'Firebase Auth did not return an ID token',
        );
      }

      return AuthSession.authenticated(
        userId: user.uid,
        idToken: idToken,
        email: user.email,
        displayName: user.displayName,
        emailVerified: user.emailVerified,
      );
    } on firebase_auth.FirebaseAuthException catch (error) {
      throw AuthUnavailableException(emailSignInFailureMessage(error.code));
    }
  }
}

/// App-owned copy for Firebase email errors. Firebase's own text is English
/// and technical, so it never reaches the seller. With email enumeration
/// protection, a wrong password and an unknown email share one code.
String emailSignInFailureMessage(String code) => switch (code) {
      'invalid-credential' ||
      'wrong-password' ||
      'user-not-found' ||
      'INVALID_LOGIN_CREDENTIALS' =>
        'อีเมลหรือรหัสผ่านไม่ถูกต้อง หากยังไม่มีบัญชี กดสร้างบัญชีใหม่ด้านล่าง',
      'email-already-in-use' =>
        'อีเมลนี้มีบัญชีแล้ว กรุณาเข้าสู่ระบบแทน หากจำรหัสผ่านไม่ได้ กดลืมรหัสผ่าน',
      'invalid-email' => 'กรอกอีเมลให้ถูกต้อง',
      'weak-password' => 'รหัสผ่านนี้ยังไม่ปลอดภัยพอ กรุณาตั้งรหัสผ่านที่ยาวขึ้น',
      'user-disabled' => 'บัญชีนี้ถูกระงับ กรุณาติดต่อทีมงาน',
      'too-many-requests' => 'ลองหลายครั้งเกินไป กรุณารอสักครู่แล้วลองใหม่',
      'network-request-failed' =>
        'ดำเนินการไม่สำเร็จ กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่',
      'operation-not-allowed' => 'Email sign-in is not configured yet',
      _ => 'เข้าสู่ระบบไม่สำเร็จ กรุณาลองใหม่อีกครั้ง',
    };

EmailAuthGateway createEmailAuthGatewayFromConfig({
  bool enableFirebaseAuth = AppConfig.enableFirebaseAuth,
  FirebaseBootstrapResult? firebaseBootstrapResult,
}) {
  if (!enableFirebaseAuth) {
    return const UnavailableEmailAuthGateway(
      message: 'Firebase Auth is disabled. Enable Firebase Auth for sign-in.',
    );
  }

  final bootstrap =
      firebaseBootstrapResult ?? FirebaseBootstrapResult.initialized;

  if (!bootstrap.isInitialized) {
    return UnavailableEmailAuthGateway(
      message: bootstrap.errorMessage ?? 'Firebase Auth is not initialized',
    );
  }

  return FirebaseEmailAuthGateway();
}
