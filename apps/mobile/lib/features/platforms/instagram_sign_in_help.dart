import 'package:flutter/widgets.dart';

import '../../core/config/app_config.dart';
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
// password. Threads has its own first line: its page was not seen to offer
// Facebook. Both say that the Instagram password is not the Facebook one and
// that a seller who signed up for Instagram with Facebook may have none yet
// (owner, 2026-12-14).

/// How to sign in on Instagram's page for [platform], one sentence per line:
/// which username and password, and what to do without a password.
String _signIn(BuildContext context, SocialPlatform platform) {
  final credentials = platform == SocialPlatform.threads
      ? postDeeText(
          context,
          'เข้าสู่ระบบด้วยชื่อผู้ใช้และรหัสผ่าน Instagram ซึ่งเป็นคนละรหัสกับ Facebook',
          'Sign in with your Instagram username and password, which is not your Facebook password.')
      : postDeeText(
          context,
          'เข้าสู่ระบบด้วยชื่อผู้ใช้และรหัสผ่าน Instagram ซึ่งเป็นคนละรหัสกับ Facebook อย่ากดปุ่ม Facebook เพราะหน้าอาจค้าง',
          "Sign in with your Instagram username and password, which is not your Facebook password. Don't use the Facebook button: the page can get stuck there.");
  final noPassword = postDeeText(
      context,
      'ถ้าเคยสมัคร Instagram ด้วย Facebook หรือจำรหัสไม่ได้ ให้กด "ลืมรหัสผ่าน" ในหน้านั้นเพื่อตั้งรหัสก่อน',
      'If you signed up for Instagram with Facebook or forgot the password, tap "Forgot password" on that page to set one first.');
  return '$credentials\n$noPassword';
}

/// The connect guide's note for [platform]: what the account needs and how
/// to sign in, one sentence per line. Null for channels that do not sign in
/// with Instagram.
String? instagramSignInGuideNote(BuildContext context, SocialPlatform platform) {
  if (!signsInWithInstagram(platform)) return null;
  return '${_accountNeed(context, platform)}\n${_signIn(context, platform)}';
}

// The hint after an attempt is short (owner, 2026-12-21: its five long
// sentences took fifteen lines on a phone). The buttons under it already
// show how to switch to a professional account and offer the other ways in,
// so each line only names what to check, on one line at 393 dp where it can:
// the account, the Instagram password (not the Facebook one, owner
// 2026-12-14) and "Forgot password" for a seller without one. The connect
// guide keeps its fuller sentences.

/// What Connect channels says after an attempt on [platform] ended without
/// an account: it is not connected, what the account needs, and how to sign
/// in on the next try, one short line each. Only for [signsInWithInstagram]
/// channels.
String instagramSignInHint(BuildContext context, SocialPlatform platform) {
  final threads = platform == SocialPlatform.threads;
  return [
    threads
        ? postDeeText(context, 'ยังเชื่อม Threads ไม่สำเร็จ',
            'Threads is not connected yet.')
        : postDeeText(context, 'ยังเชื่อม Instagram ไม่สำเร็จ',
            'Instagram is not connected yet.'),
    threads
        ? postDeeText(context, 'Instagram ต้องมีโปรไฟล์ Threads',
            'Your Instagram account must have a Threads profile.')
        : postDeeText(context, 'ต้องเป็นบัญชีมืออาชีพ เปลี่ยนได้ฟรี',
            'Professional accounts only, free to switch.'),
    postDeeText(context, 'ใช้รหัส Instagram ไม่ใช่ Facebook',
        'Use your Instagram password, not your Facebook one.'),
    postDeeText(context, 'ไม่มีหรือลืมรหัส ให้กด "ลืมรหัสผ่าน"',
        'No password, or forgot it? Tap "Forgot password" there.'),
  ].join('\n');
}

// Signing in through Facebook (2026-12-16). On a phone Instagram's own
// sign-in page can hand the seller to the Instagram app, which never returns
// to the connection page (POCO M6 Pro, 2026-12-16). Competitors also offer
// connecting through a Facebook Page and connecting on a computer, so the
// account type sheet offers Facebook where the server allows it, and an
// attempt that ends without an account points to the website on a computer.

String instagramFacebookLoginLabel(BuildContext context) => postDeeText(
    context, 'เชื่อมผ่าน Facebook', 'Connect through Facebook');

/// The button that goes back to Instagram's own sign-in after a Facebook
/// attempt.
String instagramOwnLoginLabel(BuildContext context) => postDeeText(
    context, 'เชื่อมผ่าน Instagram', 'Connect through Instagram');

/// What Connect channels says after an Instagram attempt through Facebook
/// ended without an account.
String instagramFacebookSignInHint(BuildContext context) => [
      postDeeText(context, 'ยังเชื่อมผ่าน Facebook ไม่สำเร็จ',
          'Instagram did not connect through Facebook yet.'),
      postDeeText(context, 'บัญชีมืออาชีพต้องผูกกับเพจ Facebook',
          'It must be a professional account linked to your Facebook Page.'),
      postDeeText(context, 'ยังไม่ผูก ให้เชื่อมผ่าน Instagram',
          'If it is not linked, connect through Instagram instead.'),
    ].join('\n');

/// The website this build signs in to: Staging builds use the Staging
/// accounts, so they name the Staging site.
String get postDeeWebsiteHost =>
    AppConfig.isStagingBuild ? 'staging.postdee.link' : 'postdee.app';

/// The phone app's line under an Instagram or Threads attempt that ended
/// without an account: connect on a computer with the same PostDee account
/// instead. The website does not show it.
String connectOnComputerHint(BuildContext context) => postDeeText(
        context,
        'ยังไม่ได้ ลองเชื่อมบนคอมพิวเตอร์ที่ {site} ด้วยบัญชีเดียวกัน',
        'Still not working? Connect on a computer at {site} with the same account.')
    .replaceAll('{site}', postDeeWebsiteHost);
