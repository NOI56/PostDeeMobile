import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Facebook's own "create a Page" page.
final facebookCreatePageUri = Uri.parse('https://www.facebook.com/pages/create');

/// Opens [facebookCreatePageUri] for a seller with no Facebook Page, which
/// PostDee needs before it can post to Facebook (owner request 2026-12-15).
/// The phone hands the link to the system, which opens the Facebook app when
/// it takes the link, where the seller is usually signed in, and the
/// browser otherwise (not yet checked on a phone); the website opens a new
/// tab. Returns false when it could not open.
Future<bool> launchFacebookPageCreation() async {
  try {
    return await launchUrl(
      facebookCreatePageUri,
      mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
      webOnlyWindowName: '_blank',
    );
  } catch (_) {
    return false;
  }
}
