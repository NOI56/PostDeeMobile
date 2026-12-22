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

/// Whether [postDeePlayStoreListing] is open to everyone; true since the app
/// went public on Google Play (set 2026-12-22). The website's sign-in then
/// offers "Get the app" to visitors on Android phones.
const postDeePlayListingIsPublic = true;

/// Switches for the website's "Get the app" offer.
abstract final class PostDeeGetTheApp {
  /// Replaces [postDeePlayListingIsPublic] in widget tests. Reset it to null
  /// in a tear-down.
  @visibleForTesting
  static bool? debugListingOfferedOverride;

  static bool get listingOffered =>
      debugListingOfferedOverride ?? postDeePlayListingIsPublic;
}

/// The website's sign-in offers the mobile app only to visitors on an
/// Android phone, and only once the Google Play page can be offered
/// ([PostDeeGetTheApp.listingOffered]). An iPhone gets
/// [postDeeSaysIphoneAppIsComing] instead.
bool postDeeShowsGetTheApp(BuildContext context) =>
    PostDeeLayout.isWeb &&
    Theme.of(context).platform == TargetPlatform.android &&
    PostDeeGetTheApp.listingOffered;

/// The website's sign-in tells visitors on an iPhone that the app for iPhone
/// is coming soon (owner, 2026-12-22). Remove it when PostDee's App Store page
/// opens and offer that page instead.
bool postDeeSaysIphoneAppIsComing(BuildContext context) =>
    PostDeeLayout.isWeb &&
    Theme.of(context).platform == TargetPlatform.iOS;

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
    icon: Icons.open_in_new_rounded,
    tone: PostDeeToastTone.error,
  ));
}
