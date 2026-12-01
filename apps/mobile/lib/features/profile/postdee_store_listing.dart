import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_text.dart';
import '../shared/postdee_toast.dart';

/// PostDee's Google Play page, where a seller rates the app (tester feedback
/// 2026-11-30). It always names the store app's package: Staging builds
/// (`com.postdee.postdee_mobile.staging`) are not on Google Play.
final postDeePlayStoreListing = Uri.parse(
    'https://play.google.com/store/apps/details?id=com.postdee.postdee_mobile');

/// Account shows "Rate PostDee" only in the Android app. iPhone waits for
/// PostDee's App Store page, and the website has no store to rate in.
bool postDeeShowsRateRow(BuildContext context) =>
    !PostDeeLayout.isWeb &&
    Theme.of(context).platform == TargetPlatform.android;

/// Opens [postDeePlayStoreListing] in the Google Play app (or the browser
/// when Google Play is missing). [launch] replaces the real launcher in
/// tests. A page that cannot open says so instead of doing nothing.
Future<void> openPostDeeStoreListing(BuildContext context,
    {Future<bool> Function(Uri uri)? launch}) async {
  var opened = false;
  try {
    opened = await (launch?.call(postDeePlayStoreListing) ??
        launchUrl(postDeePlayStoreListing,
            mode: LaunchMode.externalApplication));
  } catch (_) {
    opened = false;
  }
  if (opened || !context.mounted) return;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(postDeeToast(
    Text(postDeeText(context, 'เปิด Google Play ไม่ได้ กรุณาลองอีกครั้ง',
        'Could not open Google Play. Please try again.')),
    tone: PostDeeToastTone.error,
  ));
}
