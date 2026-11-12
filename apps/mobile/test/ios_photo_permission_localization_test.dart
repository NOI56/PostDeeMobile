import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('iOS photo permission descriptions are bundled in Thai and English', () {
    for (final language in ['th', 'en']) {
      final strings = File('ios/Runner/$language.lproj/InfoPlist.strings');
      expect(strings.existsSync(), isTrue, reason: language);
      final text = strings.readAsStringSync();
      expect(text, contains('"NSPhotoLibraryUsageDescription" = "'));
      expect(RegExp(r'[\u0E00-\u0E7F]').hasMatch(text), language == 'th');
    }
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(plist, contains('<key>CFBundleLocalizations</key>'));
    expect(plist, contains('<string>th</string>'));
    expect(plist, contains('<string>en</string>'));
    final project =
        File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    expect(project, contains('InfoPlist.strings in Resources'));
    expect(project, contains('path = en.lproj/InfoPlist.strings'));
    expect(project, contains('path = th.lproj/InfoPlist.strings'));
    expect(project, matches(RegExp(r'knownRegions = \([\s\S]*?\bth,')));
  });
}
