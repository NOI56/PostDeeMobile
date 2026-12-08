import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/theme/app_theme.dart';

/// The installed app's version name and build number.
typedef InstalledAppVersion = ({String version, String buildNumber});

/// Reads the installed version on this device. Null when it cannot be read,
/// as in widget tests or on a website served without its version file.
Future<InstalledAppVersion?> readInstalledAppVersion() async {
  try {
    final info = await PackageInfo.fromPlatform();
    return (version: info.version, buildNumber: info.buildNumber);
  } catch (_) {
    return null;
  }
}

/// "PostDee 1.0.0 (2018)" on phones. The website leaves the build number
/// out, because web builds never get the store's build number. Null when
/// there is no version to show.
String? appVersionLineText(InstalledAppVersion? installed,
    {required bool web}) {
  final version = installed?.version.trim() ?? '';
  if (version.isEmpty) return null;
  final build = installed!.buildNumber.trim();
  if (web || build.isEmpty) return 'PostDee $version';
  return 'PostDee $version ($build)';
}

/// The small muted version line at the bottom of the Account screen, so a
/// member can tell the team which version they run.
class AppVersionLine extends StatelessWidget {
  const AppVersionLine({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      key: const ValueKey('profile-app-version'),
      textAlign: TextAlign.center,
      style: AppTheme.captionText,
    );
  }
}
