import 'package:flutter/widgets.dart';

import '../../core/localization/postdee_text.dart';
import 'social_platform.dart';

// Instagram and Threads (which signs in with Instagram) are the channels
// sellers most often fail to connect (owner question 2026-12-13): on
// Production every Instagram and Threads attempt from 2026-12-10 to
// 2026-12-13 stopped on Instagram's own pages and never came back. Those
// pages open in a browser, where most sellers are not signed in to
// Instagram, and Instagram connects only a professional account; Threads
// also needs a Threads profile. The connect guide says so before the page
// opens, and Connect channels says it again after an attempt that ended
// without an account.

/// Whether connecting [platform] goes through Instagram's sign-in pages.
bool signsInWithInstagram(SocialPlatform platform) =>
    platform == SocialPlatform.instagramReels ||
    platform == SocialPlatform.threads;

/// What [platform]'s account needs before Instagram's pages let it connect,
/// one sentence. Only for [signsInWithInstagram] channels.
String _accountNeed(BuildContext context, SocialPlatform platform) =>
    platform == SocialPlatform.threads
        ? postDeeText(
            context,
            'บัญชี Instagram ต้องมีโปรไฟล์ Threads ถ้ายังไม่มี ให้เปิดแอป Threads เพื่อสร้างก่อน',
            'Your Instagram account needs a Threads profile. If it has none, open the Threads app to create one first.')
        : postDeeText(
            context,
            'บัญชีส่วนตัวเชื่อมไม่ได้ เปลี่ยนเป็นบัญชีมืออาชีพได้ฟรีในการตั้งค่าของแอป Instagram',
            "A personal account cannot connect. You can switch to a professional account for free in the Instagram app's settings.");

// Instagram's sign-in page also offers to sign in through Facebook. On
// 2026-12-14 a tester did that on Production and the page stayed on
// Instagram's "redirecting you" spinner, so the attempt never came back.
// Instagram's lines therefore say to use the Instagram username and
// password. Threads keeps its own lines: its page was not seen to offer
// Facebook.

/// The connect guide's note for [platform]: what the account needs and how
/// to sign in, one sentence per line. Null for channels that do not sign in
/// with Instagram.
String? instagramSignInGuideNote(BuildContext context, SocialPlatform platform) {
  if (!signsInWithInstagram(platform)) return null;
  final signIn = platform == SocialPlatform.threads
      ? postDeeText(
          context,
          'เตรียมรหัสผ่าน Instagram ไว้ หน้าเชื่อมอาจให้เข้าสู่ระบบอีกครั้ง',
          'Have your Instagram password ready. The page may ask you to sign in again.')
      : postDeeText(
          context,
          'เข้าสู่ระบบด้วยชื่อผู้ใช้และรหัสผ่าน Instagram อย่าเข้าผ่าน Facebook เพราะหน้าอาจค้าง',
          'Sign in with your Instagram username and password, not through Facebook, where the page can get stuck.');
  return '${_accountNeed(context, platform)}\n$signIn';
}

/// What Connect channels says after an attempt on [platform] ended without
/// an account: it is not connected, what the account needs, and how to sign
/// in on the next try. Only for [signsInWithInstagram] channels.
String instagramSignInHint(BuildContext context, SocialPlatform platform) {
  final threads = platform == SocialPlatform.threads;
  final notConnected = threads
      ? postDeeText(context, 'ยังเชื่อม Threads ไม่สำเร็จ',
          'Threads is not connected yet.')
      : postDeeText(context, 'ยังเชื่อม Instagram ไม่สำเร็จ',
          'Instagram is not connected yet.');
  final nextTry = threads
      ? postDeeText(
          context,
          'ถ้าเข้าสู่ระบบไม่ผ่าน ให้กดลืมรหัสผ่านในหน้านั้น แล้วกดเชื่อมต่ออีกครั้ง',
          'If signing in fails, tap Forgot password on that page, then connect again.')
      : postDeeText(
          context,
          'เชื่อมอีกครั้งด้วยชื่อผู้ใช้และรหัสผ่าน Instagram ไม่ใช่ผ่าน Facebook ถ้าจำรหัสไม่ได้ ให้กดลืมรหัสผ่านในหน้านั้น',
          'Connect again with your Instagram username and password, not through Facebook. If you forgot the password, tap Forgot password on that page.');
  return '$notConnected\n${_accountNeed(context, platform)}\n$nextTry';
}
