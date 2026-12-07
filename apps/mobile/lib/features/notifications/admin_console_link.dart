import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';

/// Opens [uri] with [mode]; swapped out by tests.
typedef AdminConsoleLauncher = Future<bool> Function(Uri uri, LaunchMode mode);

/// The admin console, a web page the API serves at `<API base URL>/admin`.
/// Null when [apiBaseUrl] is not an http(s) address.
Uri? adminConsoleUri([String apiBaseUrl = AppConfig.apiBaseUrl]) {
  final base = Uri.tryParse(apiBaseUrl.trim());
  if (base == null ||
      (base.scheme != 'https' && base.scheme != 'http') ||
      base.host.isEmpty) {
    return null;
  }
  final segments = [
    ...base.pathSegments.where((segment) => segment.isNotEmpty),
    'admin',
  ];
  return Uri(
    scheme: base.scheme,
    userInfo: base.userInfo.isEmpty ? null : base.userInfo,
    host: base.host,
    port: base.hasPort ? base.port : null,
    pathSegments: segments,
  );
}

/// Opens the admin console in the phone's browser, outside the app, from a
/// capacity alert sent to administrators. Returns false, without telling the
/// user, when it could not open.
Future<bool> openAdminConsole({
  String apiBaseUrl = AppConfig.apiBaseUrl,
  AdminConsoleLauncher? launch,
}) async {
  final uri = adminConsoleUri(apiBaseUrl);
  if (uri == null) return false;
  try {
    return await (launch ?? _launch)(uri, LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

Future<bool> _launch(Uri uri, LaunchMode mode) =>
    launchUrl(uri, mode: mode, webOnlyWindowName: '_blank');
