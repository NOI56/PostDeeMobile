import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the iOS project settings App Store review and upload depend on.
void main() {
  String read(String path) => File(path).readAsStringSync();

  test('Info.plist answers the export compliance question up front', () {
    final plist = read('ios/Runner/Info.plist');
    expect(
      plist,
      matches(RegExp(r'<key>ITSAppUsesNonExemptEncryption</key>\s*<false/>')),
    );
  });

  test('Runner entitlements enable Sign in with Apple and push', () {
    final entitlements = read('ios/Runner/Runner.entitlements');
    expect(
      entitlements,
      matches(RegExp(
          r'<key>com\.apple\.developer\.applesignin</key>\s*<array>\s*<string>Default</string>\s*</array>')),
    );
    expect(entitlements, matches(RegExp(r'<key>aps-environment</key>')));

    final project = read('ios/Runner.xcodeproj/project.pbxproj');
    expect(
      RegExp(r'CODE_SIGN_ENTITLEMENTS = Runner/Runner\.entitlements;')
          .allMatches(project)
          .length,
      3,
      reason: 'Debug, Release and Profile of the Runner target',
    );
  });

  test('the app privacy manifest is bundled and declares no tracking', () {
    final manifest = read('ios/Runner/PrivacyInfo.xcprivacy');
    expect(
        manifest, matches(RegExp(r'<key>NSPrivacyTracking</key>\s*<false/>')));
    for (final reason in const ['CA92.1', 'C617.1', '35F9.1']) {
      expect(manifest, contains('<string>$reason</string>'), reason: reason);
    }

    final project = read('ios/Runner.xcodeproj/project.pbxproj');
    final resources = RegExp(
            r'97C146EC1CF9000F007C117D /\* Resources \*/ = \{([\s\S]*?)\n\s*\};')
        .firstMatch(project)!
        .group(1)!;
    expect(resources, contains('PrivacyInfo.xcprivacy in Resources'));
  });

  // FFmpeg's device library and image_picker link camera and microphone APIs
  // even though PostDee only picks videos from the library, and App Store
  // Connect refuses a build that links them without purpose strings.
  test('every language explains the camera, microphone and photo access', () {
    const keys = [
      'NSCameraUsageDescription',
      'NSMicrophoneUsageDescription',
      'NSPhotoLibraryUsageDescription',
    ];
    final plist = read('ios/Runner/Info.plist');
    for (final key in keys) {
      expect(plist, matches(RegExp('<key>$key</key>\\s*<string>[^<]{20,}</string>')),
          reason: key);
    }
    for (final language in const ['en', 'th', 'vi', 'fil', 'ja']) {
      final strings = read('ios/Runner/$language.lproj/InfoPlist.strings');
      for (final key in keys) {
        expect(strings, matches(RegExp('"$key" = "[^"]{10,}";')),
            reason: '$language: $key');
      }
    }
  });

  test('iPhone screens stay in portrait', () {
    final plist = read('ios/Runner/Info.plist');
    final orientations = RegExp(
            r'<key>UISupportedInterfaceOrientations</key>\s*<array>([\s\S]*?)</array>')
        .firstMatch(plist)!
        .group(1)!;
    expect(
      RegExp(r'<string>([^<]+)</string>')
          .allMatches(orientations)
          .map((match) => match.group(1))
          .toList(),
      ['UIInterfaceOrientationPortrait'],
    );
  });

  test('the app ships for iPhone only until iPad layouts are tested', () {
    final project = read('ios/Runner.xcodeproj/project.pbxproj');
    final families = RegExp(r'TARGETED_DEVICE_FAMILY = ([^;]+);')
        .allMatches(project)
        .map((match) => match.group(1))
        .toSet();
    expect(families, {'1'});
  });
}
