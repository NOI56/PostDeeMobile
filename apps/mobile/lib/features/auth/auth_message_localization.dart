import 'package:flutter/widgets.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/api_error_message.dart';

/// Translate app-owned messages at presentation time so pending auth work and
/// stored errors follow the current locale. Keep unknown provider text intact.
String localizeAuthMessage(BuildContext context, String message) {
  if (message.startsWith(
      'Firebase Auth is enabled but Firebase is not configured.')) {
    return postDeeText(context,
        'ยังเข้าสู่ระบบไม่ได้ กรุณาลองใหม่ภายหลัง',
        'Sign-in is not available right now. Please try again later.');
  }
  final apiMessage = localizeApiErrorMessage(message, postDeeLanguageCode(context));
  final translated = _authMessages[apiMessage];
  return translated == null
      ? apiMessage
      : postDeeText(context, translated.$1, translated.$2);
}

const _authMessages = <String, (String, String)>{
  // One wording for "sign-in does not work right now"; the keys are the
  // messages the setup code and sign-in services produce.
  'ระบบเข้าสู่ระบบยังไม่พร้อม กรุณาลองใหม่ภายหลัง': (
    'ยังเข้าสู่ระบบไม่ได้ กรุณาลองใหม่ภายหลัง',
    'Sign-in is not available right now. Please try again later.',
  ),
  'Apple Sign-In is not configured yet': (
    'ยังเข้าสู่ระบบด้วย Apple ไม่ได้ กรุณาลองใหม่ภายหลัง',
    'Apple sign-in is not available right now. Please try again later.',
  ),
  'Firebase Auth is enabled but not initialized.': (
    'ยังเข้าสู่ระบบไม่ได้ กรุณาลองใหม่ภายหลัง',
    'Sign-in is not available right now. Please try again later.',
  ),
  'Google Sign-In authenticate is not supported on this platform': (
    'เข้าสู่ระบบด้วย Google บนอุปกรณ์นี้ไม่ได้ กรุณาเข้าสู่ระบบด้วยอีเมล',
    'Google sign-in is not supported on this device. Please sign in with email.',
  ),
  'กรอกอีเมลให้ถูกต้อง': (
    'กรอกอีเมลให้ถูกต้อง',
    'Enter a valid email address.'
  ),
  'รหัสผ่านต้องมีอย่างน้อย 6 ตัวอักษร': (
    'รหัสผ่านต้องมีอย่างน้อย 6 ตัวอักษร',
    'Your password must have at least 6 characters.',
  ),
  'ดำเนินการใช้เวลานานเกินไป กรุณาลองใหม่': (
    'ดำเนินการใช้เวลานานเกินไป กรุณาลองใหม่',
    'This is taking too long. Please try again.',
  ),
  'ดำเนินการไม่สำเร็จ กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่': (
    'ดำเนินการไม่สำเร็จ กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่',
    'Could not complete the request. Check your internet connection and try again.',
  ),
  'Google ตอบกลับช้าเกินไป กรุณาลองใหม่ หรือเข้าสู่ระบบด้วยอีเมล': (
    'Google ตอบกลับช้าเกินไป กรุณาลองใหม่ หรือเข้าสู่ระบบด้วยอีเมล',
    'Google is taking too long to respond. Please try again or sign in with email.',
  ),
  'เข้าสู่ระบบใช้เวลานานเกินไป กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่': (
    'เข้าสู่ระบบใช้เวลานานเกินไป กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่',
    'Sign-in is taking too long. Check your internet connection and try again.',
  ),
  'เข้าสู่ระบบไม่สำเร็จ กรุณาลองใหม่อีกครั้ง': (
    'เข้าสู่ระบบไม่สำเร็จ กรุณาลองใหม่อีกครั้ง',
    'Could not sign in. Please try again.',
  ),
  'อีเมลหรือรหัสผ่านไม่ถูกต้อง หากยังไม่มีบัญชี กดสร้างบัญชีใหม่ด้านล่าง': (
    'อีเมลหรือรหัสผ่านไม่ถูกต้อง หากยังไม่มีบัญชี กดสร้างบัญชีใหม่ด้านล่าง',
    'Incorrect email or password. New to PostDee? Tap Create an account below.',
  ),
  'อีเมลนี้มีบัญชีแล้ว กรุณาเข้าสู่ระบบแทน หากจำรหัสผ่านไม่ได้ กดลืมรหัสผ่าน': (
    'อีเมลนี้มีบัญชีแล้ว กรุณาเข้าสู่ระบบแทน หากจำรหัสผ่านไม่ได้ กดลืมรหัสผ่าน',
    'This email already has an account. Sign in instead, or tap Forgot password if you do not remember it.',
  ),
  'รหัสผ่านนี้ยังไม่ปลอดภัยพอ กรุณาตั้งรหัสผ่านที่ยาวขึ้น': (
    'รหัสผ่านนี้ยังไม่ปลอดภัยพอ กรุณาตั้งรหัสผ่านที่ยาวขึ้น',
    'This password is too weak. Choose a longer password.',
  ),
  'บัญชีนี้ถูกระงับ กรุณาติดต่อทีมงาน': (
    'บัญชีนี้ถูกระงับ กรุณาติดต่อทีมงาน',
    'This account has been disabled. Please contact support.',
  ),
  'ลองหลายครั้งเกินไป กรุณารอสักครู่แล้วลองใหม่': (
    'ลองหลายครั้งเกินไป กรุณารอสักครู่แล้วลองใหม่',
    'Too many attempts. Wait a moment and try again.',
  ),
  'ส่งอีเมลตั้งรหัสผ่านไม่สำเร็จ กรุณาลองใหม่': (
    'ส่งอีเมลตั้งรหัสผ่านไม่สำเร็จ กรุณาลองใหม่',
    'Could not send the password reset email. Please try again.',
  ),
  'หากอีเมลนี้มีบัญชี คุณจะได้รับลิงก์ตั้งรหัสผ่าน กรุณาตรวจสอบกล่องอีเมลและจดหมายขยะ':
      (
    'หากอีเมลนี้มีบัญชี คุณจะได้รับลิงก์ตั้งรหัสผ่าน กรุณาตรวจสอบกล่องอีเมลและจดหมายขยะ',
    'If an account exists for this email, you will receive a password reset link. Check your inbox and spam folder.',
  ),
  'Google sign-in did not work on this device. Please try again, check your Google account in Android Settings, or sign in with email.':
      (
    'เข้าสู่ระบบด้วย Google บนเครื่องนี้ไม่สำเร็จ กรุณาลองใหม่ ตรวจสอบบัญชี Google ในการตั้งค่า Android หรือเข้าสู่ระบบด้วยอีเมล',
    'Google sign-in did not work on this device. Please try again, check your Google account in Android Settings, or sign in with email.',
  ),
  'This device needs you to sign in to your Google account again. Open Google Play or Android Settings, check the Google account, then try again.':
      (
    'อุปกรณ์นี้ต้องยืนยันบัญชี Google อีกครั้ง กรุณาเปิด Google Play หรือการตั้งค่า Android ตรวจสอบบัญชี Google แล้วลองใหม่',
    'This device needs you to sign in to your Google account again. Open Google Play or Android Settings, check the Google account, then try again.',
  ),
  'Google sign-in was canceled.': (
    'ยกเลิกการเข้าสู่ระบบด้วย Google แล้ว',
    'Google sign-in was canceled.',
  ),
  'Google sign-in is not working yet. Sign in with email or contact support.': (
    'เข้าสู่ระบบด้วย Google ยังใช้ไม่ได้ กรุณาเข้าสู่ระบบด้วยอีเมล หรือติดต่อทีมงาน',
    'Google sign-in is not working yet. Sign in with email or contact support.',
  ),
  'Google sign-in is not available right now. Please try again.': (
    'ยังเข้าสู่ระบบด้วย Google ไม่ได้ กรุณาลองใหม่',
    'Google sign-in is not available right now. Please try again.',
  ),
  // The sign-in finished without an answer the app can use; the member can
  // only sign in again, so all three say so.
  'Google Sign-In did not return an ID token': (
    'เข้าสู่ระบบไม่สำเร็จ กรุณาลองใหม่อีกครั้ง',
    'Could not sign in. Please try again.',
  ),
  'Firebase Auth did not return a signed-in user': (
    'เข้าสู่ระบบไม่สำเร็จ กรุณาลองใหม่อีกครั้ง',
    'Could not sign in. Please try again.',
  ),
  'Firebase Auth did not return an ID token': (
    'เข้าสู่ระบบไม่สำเร็จ กรุณาลองใหม่อีกครั้ง',
    'Could not sign in. Please try again.',
  ),
  'Email sign-in is not configured yet': (
    'ยังเข้าสู่ระบบด้วยอีเมลไม่ได้ กรุณาลองใหม่ภายหลัง',
    'Email sign-in is not available right now. Please try again later.',
  ),
  'Firebase Google Sign-In is not configured yet': (
    'ยังเข้าสู่ระบบด้วย Google ไม่ได้ กรุณาลองใหม่',
    'Google sign-in is not available right now. Please try again.',
  ),
  'Firebase Auth is disabled. Enable Firebase Auth for sign-in.': (
    'ยังเข้าสู่ระบบไม่ได้ กรุณาลองใหม่ภายหลัง',
    'Sign-in is not available right now. Please try again later.',
  ),
  'Firebase Auth is not initialized': (
    'ยังเข้าสู่ระบบไม่ได้ กรุณาลองใหม่ภายหลัง',
    'Sign-in is not available right now. Please try again later.',
  ),
};
