import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// YouTube's own "create a channel" page. A signed-out visitor goes through
/// Google's sign-in first and comes back to it (checked 2026-12-06).
final youTubeCreateChannelUri =
    Uri.parse('https://www.youtube.com/create_channel');

/// Opens [youTubeCreateChannelUri] for a seller whose Google account has no
/// YouTube channel yet, which YouTube needs before PostDee can connect it.
/// The phone opens it in an in-app browser view, so the seller comes back
/// with Back; the website opens a new tab. Returns false when it could not
/// open.
Future<bool> launchYouTubeChannelCreation() async {
  try {
    return await launchUrl(
      youTubeCreateChannelUri,
      mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.inAppBrowserView,
      webOnlyWindowName: '_blank',
    );
  } catch (_) {
    return false;
  }
}
