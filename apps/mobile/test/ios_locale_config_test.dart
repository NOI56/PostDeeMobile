import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('iOS advertises the five interface languages to the system', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    final bundleLanguages =
        RegExp(r'<key>CFBundleLocalizations</key>\s*<array>([\s\S]*?)</array>')
            .firstMatch(plist)!
            .group(1)!;
    expect(
        RegExp(r'<string>([^<]+)</string>')
            .allMatches(bundleLanguages)
            .map((match) => match.group(1)),
        unorderedEquals(['en', 'th', 'vi', 'fil', 'ja']));
  });

  test(
      'Vietnamese, Filipino and Japanese photo permission copy is packaged '
      'in Xcode', () {
    final project =
        File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    final regions = RegExp(r'knownRegions = \(([\s\S]*?)\);')
        .firstMatch(project)!
        .group(1)!;
    for (final (code, permission) in const [
      (
        'vi',
        'PostDee cần quyền truy cập thư viện ảnh để bạn chọn video đăng bài.'
      ),
      (
        'fil',
        'Kailangan ng PostDee ng access sa iyong photo library para makapili ka ng mga video na ipo-post.'
      ),
      ('ja', '投稿する動画を選べるように、PostDee は写真ライブラリへのアクセスを必要とします。'),
    ]) {
      final file = File('ios/Runner/$code.lproj/InfoPlist.strings');
      expect(file.existsSync(), isTrue, reason: code);
      final text = file.readAsStringSync();
      // Camera and microphone strings live in the same file; see
      // ios_store_submission_config_test.dart.
      expect(text,
          contains('"NSPhotoLibraryUsageDescription" = "$permission";'));
      expect(regions, matches(RegExp('\\b$code,')));
      final reference = RegExp(
              '([A-F0-9]{24}) /\\* $code \\*/ = \\{isa = PBXFileReference;[^\\n]+path = $code\\.lproj/InfoPlist\\.strings;')
          .firstMatch(project);
      expect(reference, isNotNull, reason: '$code resource reference');
      final variant = RegExp(
              r'9A7B6C5D4E3F201122334402 /\* InfoPlist\.strings \*/ = \{([\s\S]*?)\n\s*\};')
          .firstMatch(project)!
          .group(1)!;
      expect(variant, contains(reference!.group(1)!));
    }
  });
}
