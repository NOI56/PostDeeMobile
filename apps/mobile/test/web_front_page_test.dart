import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The website's front page is plain HTML in web/ (index.html with site/),
/// not Flutter code, so these checks read the files: every message in five
/// languages, the Thai copy matching the page, the app still starting at
/// /app/, and only files the web build really ships.
void main() {
  final indexHtml = File('web/index.html').readAsStringSync();
  final siteJs = File('web/site/site.js').readAsStringSync();
  final siteCss = File('web/site/site.css').readAsStringSync();

  Map<String, Map<String, String>> readCopy() {
    final source = File('web/site/copy.js').readAsStringSync();
    const marker = 'window.PostDeeSiteCopy = ';
    final start = source.indexOf(marker);
    expect(start, isNonNegative, reason: 'copy.js defines PostDeeSiteCopy');
    final json = source.substring(start + marker.length).trim();
    final decoded = jsonDecode(json.substring(0, json.length - 1))
        as Map<String, dynamic>;
    return decoded.map((lang, table) => MapEntry(
        lang, (table as Map<String, dynamic>).cast<String, String>()));
  }

  Set<String> keysUsedBy(String attribute) => RegExp('$attribute="([^"]+)"')
      .allMatches(indexHtml)
      .map((match) => match.group(1)!)
      .toSet();

  test('every message in Thai, English, Vietnamese, Filipino and Japanese', () {
    final copy = readCopy();
    expect(copy.keys.toSet(), {'th', 'en', 'vi', 'tl', 'ja'});
    final thaiKeys = copy['th']!.keys.toSet();
    for (final lang in copy.keys) {
      expect(copy[lang]!.keys.toSet(), thaiKeys, reason: lang);
      for (final entry in copy[lang]!.entries) {
        expect(entry.value.trim(), isNotEmpty,
            reason: '$lang ${entry.key} is empty');
      }
    }
  });

  test('the footer links to the Japanese seller notice in every language', () {
    final copy = readCopy();
    expect(copy['ja']!['foot.japanSeller'], '特定商取引法に基づく表記');
    for (final lang in copy.keys) {
      expect(copy[lang]!['foot.japanSellerUrl'], '/tokushoho', reason: lang);
    }
    expect(indexHtml, contains('data-i18n-href="foot.japanSellerUrl"'));
  });

  test('a saved or browser Japanese choice opens the page in Japanese', () {
    expect(indexHtml, contains("ja: 'ja'"));
    expect(indexHtml, contains('<option value="ja">日本語</option>'));
    expect(indexHtml, contains('data-set-lang="ja">日本語</button>'));
  });

  test('every key on the page has copy and every copy key is used', () {
    final copy = readCopy();
    final used = {
      ...keysUsedBy('data-i18n'),
      ...keysUsedBy('data-i18n-aria'),
      ...keysUsedBy('data-i18n-href'),
    };
    final known = copy['th']!.keys.toSet();
    expect(used.difference(known), isEmpty);
    final unused = known
        .difference(used)
        .where((key) => !siteJs.contains("'$key'"))
        .toSet();
    expect(unused, isEmpty);
  });

  test('the Thai copy is the text the page shows before the script runs', () {
    final thai = readCopy()['th']!;
    final plainElements =
        RegExp(r'data-i18n="([^"]+)"[^>]*>([^<]*)<').allMatches(indexHtml);
    expect(plainElements, isNotEmpty);
    for (final match in plainElements) {
      expect(thai[match.group(1)!], match.group(2),
          reason: 'Thai text of ${match.group(1)}');
    }
  });

  test('every visitor sees the same sign-in buttons', () {
    // Owner, 2026-12-03: "open the app" read like the phone app; websites
    // say "sign in", and a browser that is still signed in goes straight to
    // Home at /app/ anyway.
    expect(indexHtml.contains('data-auth'), isFalse);
    expect(siteJs.contains('signed-in'), isFalse);
    final thai = readCopy()['th']!;
    expect(thai['nav.signIn'], 'เข้าสู่ระบบ');
    expect(thai.values.any((text) => text.contains('เปิดแอป')), isFalse);
    expect(RegExp(r'data-i18n="nav.signIn"').allMatches(indexHtml), isNotEmpty);
  });

  test('customer text names no outside provider', () {
    const internalNames = [
      'PostProxy',
      'PostPeer',
      'Gemini',
      'ElevenLabs',
      'OpenAI',
      'RevenueCat',
      'Cloudflare',
      'Firebase',
      'Render',
    ];
    final copyText = File('web/site/copy.js').readAsStringSync();
    final visibleHtml = indexHtml.replaceAll(
        RegExp(r'<script[\s\S]*?</script>|<!--[\s\S]*?-->'), '');
    for (final name in internalNames) {
      expect(copyText.contains(name), isFalse, reason: name);
      expect(visibleHtml.contains(name), isFalse, reason: name);
    }
  });

  test('the app still starts at /app/ and the page is a Flutter template', () {
    expect(indexHtml, contains(r'<base href="$FLUTTER_BASE_HREF">'));
    expect(indexHtml, contains("load('flutter_bootstrap.js')"));
    expect(indexHtml, contains(r'/^\/app(\/|$)/'));
    expect(indexHtml, contains("location.replace('/app/' + location.hash)"));
    // Flutter fills {{...}} placeholders in index.html; the page must not
    // contain any by accident.
    expect(indexHtml.contains('{{'), isFalse);
    final manifest =
        jsonDecode(File('web/manifest.json').readAsStringSync()) as Map;
    expect(manifest['start_url'], '/app/');
  });

  test('the page only uses images and fonts the web build ships', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final paths = {
      ...RegExp(r'"assets/(assets/[^"]+)"')
          .allMatches(indexHtml)
          .map((m) => m.group(1)!),
      ...RegExp(r"url\('\.\./assets/(assets/[^']+)'\)")
          .allMatches(siteCss)
          .map((m) => m.group(1)!),
    };
    expect(paths, isNotEmpty);
    for (final path in paths) {
      expect(File(path).existsSync(), isTrue, reason: path);
      final folder = path.substring(0, path.lastIndexOf('/') + 1);
      expect(pubspec.contains(path) || pubspec.contains('- $folder'),
          isTrue,
          reason: '$path is not listed in pubspec.yaml');
    }
  });
}
