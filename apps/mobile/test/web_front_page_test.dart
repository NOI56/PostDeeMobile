import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The website's front page is plain HTML in web/ (index.html with site/),
/// not Flutter code, so these checks read the files: every message in seven
/// languages (Spanish and Portuguese on every site since 2026-12-09), the Thai
/// copy matching the page, the app still starting at /app/, and only files the web build really ships.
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

  test('every message in Thai, English, Vietnamese, Filipino, Japanese, '
      'Spanish and Portuguese', () {
    final copy = readCopy();
    expect(copy.keys.toSet(), {'th', 'en', 'vi', 'tl', 'ja', 'es', 'pt'});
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

  test('Spanish and Portuguese are offered on every site', () {
    // Like the app, the front page offers them on every host since
    // 2026-12-09 (owner); before that only the Staging site had them.
    expect(indexHtml, contains("ja: 'ja', es: 'es', pt: 'pt'"));
    for (final (code, name) in const [
      ('es', 'Español'),
      ('pt', 'Português (Brasil)'),
    ]) {
      expect(indexHtml, contains('<option value="$code">$name</option>'));
      expect(indexHtml, contains('data-set-lang="$code">$name</button>'));
    }
    // No host check or picker removal is left behind.
    expect(indexHtml, isNot(contains('stagingLanguages')));
    expect(indexHtml, isNot(contains('data-staging-language')));
    expect(siteJs, isNot(contains('data-staging-language')));
    expect(siteJs, isNot(contains('STAGING_ONLY')));
    // The page language tells browsers and screen readers the variant.
    expect(indexHtml, contains("es: 'es-419', pt: 'pt-BR'"));
    expect(siteJs, contains("es: 'es-419', pt: 'pt-BR'"));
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

  test('the Basic plan offers the one-time welcome credits (2026-12-08)', () {
    // The free plan has no monthly posts: phone verification gives 5 posts
    // and 5 AI captions once, for 30 days, on TikTok and YouTube Shorts.
    final copy = readCopy();
    final loneThree = RegExp(r'(?<![0-9])3(?![0-9])');
    const basicKeys = [
      'plan.basic.1',
      'plan.basic.2',
      'plan.basic.3',
      'plan.basic.4',
      'faq.a4',
    ];
    for (final lang in copy.keys) {
      final table = copy[lang]!;
      for (final key in basicKeys) {
        expect(loneThree.hasMatch(table[key]!), isFalse,
            reason: '$lang $key still promises 3 free posts');
      }
      for (final name in ['Instagram', 'Facebook']) {
        expect(table['plan.basic.2']!.contains(name), isFalse,
            reason: '$lang plan.basic.2 lists $name');
      }
      expect(table['plan.basic.2'], contains('TikTok'), reason: lang);
      expect(table['plan.basic.2'], contains('YouTube Shorts'), reason: lang);
    }
    final thai = copy['th']!;
    expect(thai['plan.basic.1'], contains('5 โพสต์'));
    expect(thai['plan.basic.1'], contains('5 แคปชั่น AI'));
    expect(thai['plan.basic.1'], contains('30 วัน'));
    expect(thai['plan.basic.4']!.contains('แคปชั่น AI'), isFalse);
    final english = copy['en']!;
    expect(english['plan.basic.1'], contains('5 posts'));
    expect(english['plan.basic.1'], contains('5 AI captions'));
    expect(english['plan.basic.1'], contains('30 days'));
    expect(english['plan.basic.1']!.contains('a month'), isFalse);
    expect(english['plan.basic.4']!.contains('AI'), isFalse);
  });

  test('Pro and Business name the extra accounts and what each holds '
      '(2026-12-13)', () {
    // Pro can buy 1 more account and Business 5 (owner, 2026-12-09); each
    // account has its own channels, post calendar and post stats. Starter
    // cannot buy, so its card says nothing about accounts.
    final copy = readCopy();
    final used = keysUsedBy('data-i18n');
    expect(used, containsAll(['plan.pro.6', 'plan.business.6']));
    expect(used.where((key) => key.startsWith('plan.starter.')),
        isNot(contains('plan.starter.6')));
    for (final lang in copy.keys) {
      final table = copy[lang]!;
      expect(table['plan.pro.6'], contains('1'), reason: lang);
      expect(table['plan.business.6'], contains('5'), reason: lang);
    }
    final thai = copy['th']!;
    expect(thai['plan.pro.6'], startsWith('ซื้อบัญชีเพิ่มได้ 1 บัญชี'));
    expect(thai['plan.business.6'], startsWith('ซื้อบัญชีเพิ่มได้ 5 บัญชี'));
    for (final key in ['plan.pro.6', 'plan.business.6']) {
      expect(thai[key], contains('ปฏิทินโพสต์'));
      expect(thai[key], contains('สถิติโพสต์'));
    }
    final english = copy['en']!;
    expect(english['plan.pro.6'], startsWith('Buy up to 1 more account'));
    expect(english['plan.business.6'], startsWith('Buy up to 5 more accounts'));
    // The new line closes each card, after "everything in …".
    final pro = indexHtml.indexOf('data-i18n="plan.pro.6"');
    expect(pro, greaterThan(indexHtml.indexOf('data-i18n="plan.pro.5"')));
    final business = indexHtml.indexOf('data-i18n="plan.business.6"');
    expect(business,
        greaterThan(indexHtml.indexOf('data-i18n="plan.business.5"')));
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

  group('head and loading line (2026-12-04)', () {
    const description =
        'โพสต์คลิปสั้นไป TikTok, YouTube Shorts, Instagram Reels, Facebook '
        'Reels และ Threads พร้อมกันจากที่เดียว | Post one short video to all '
        'your channels from one place.';

    test('the head has a Thai-first description and share tags', () {
      expect(indexHtml,
          contains('<meta name="description" content="$description">'));
      expect(indexHtml, isNot(contains('Upload one video, then post')));
      expect(indexHtml,
          contains('<meta property="og:description" content="$description">'));
      expect(indexHtml, contains('<meta property="og:type" content="website">'));
      expect(indexHtml,
          contains('<meta property="og:site_name" content="PostDee">'));
      expect(
          indexHtml,
          contains('<meta property="og:title" content="PostDee: ลงครั้งเดียว '
              'ขายได้ทุกที่ | Post once. Sell everywhere.">'));
      expect(
          indexHtml,
          contains('<meta property="og:image" '
              'content="https://postdee.app/icons/Icon-512.png">'));
      expect(File('web/icons/Icon-512.png').existsSync(), isTrue);
      expect(indexHtml, contains('<meta name="twitter:card" content="summary">'));
      // The loading page and the front page script still set the title.
      expect(indexHtml, contains('<title>PostDee</title>'));
    });

    test('site.description exists in every language and the page uses it', () {
      final copy = readCopy();
      for (final lang in ['th', 'en', 'vi', 'tl', 'ja', 'es', 'pt']) {
        final text = copy[lang]!['site.description'];
        expect(text, isNotNull, reason: lang);
        expect(text, contains('Threads'), reason: lang);
        // One language each, not the head's bilingual sentence.
        expect(text, isNot(contains(' | ')), reason: lang);
      }
      expect(copy['th']!['site.description'],
          description.substring(0, description.indexOf(' | ')));
      expect(siteJs, contains('meta[name="description"]'));
      expect(siteJs, contains("table['site.description']"));
    });

    test('the loading line is a status with both lines in every language', () {
      expect(indexHtml, contains('<div id="postdee-loading" role="status">'));
      expect(indexHtml, isNot(contains('id="postdee-loading" aria-hidden')));
      expect(indexHtml,
          contains('<div class="postdee-loading-bar" aria-hidden="true">'));
      const lines = {
        'th': ['กำลังโหลด…', 'อินเทอร์เน็ตช้า อาจใช้เวลาอีกสักครู่'],
        'en': ['Loading…', 'Slow connection. This may take a little longer.'],
        'vi': ['Đang tải…', 'Mạng chậm. Có thể mất thêm chút thời gian.'],
        'tl': [
          'Naglo-load…',
          'Mabagal ang koneksyon. Maaaring tumagal pa nang kaunti.'
        ],
        'ja': ['読み込み中…', '通信が遅いため、もう少し時間がかかる場合があります。'],
        'es': [
          'Cargando…',
          'La conexión está lenta. Esto puede tardar un poco más.'
        ],
        'pt': [
          'Carregando…',
          'A conexão está lenta. Isso pode demorar um pouco mais.'
        ],
      };
      for (final entry in lines.entries) {
        expect(
            indexHtml,
            contains("${entry.key}: ['${entry.value[0]}', "
                "'${entry.value[1]}']"),
            reason: entry.key);
      }
      expect(indexHtml, contains('}, 10000);'));
      expect(indexHtml, contains('clearTimeout(window.postdeeLoadingSlowTimer)'));
      expect(indexHtml, contains('prefers-reduced-motion: reduce'));
    });

    test('both modes get the language; the front page rule is unchanged', () {
      final head = indexHtml.substring(0, indexHtml.indexOf('</head>'));
      final language = head.indexOf("localStorage.getItem('flutter.postdee_language')");
      final appReturn = head.indexOf('if (isApp) return;');
      expect(language, isNonNegative);
      expect(appReturn, greaterThan(language),
          reason: 'the app mode leaves only after choosing the language');
      expect(head.indexOf("root.setAttribute('data-lang', lang);"),
          lessThan(appReturn));
      // Front page only, as before: the Thai-flash guard and the viewport.
      expect(head.indexOf("root.setAttribute('data-copy-pending', '');"),
          greaterThan(appReturn));
      expect(head.indexOf("viewport.name = 'viewport';"), greaterThan(appReturn));
      expect(head, contains("lang = lang || 'en';"));
    });

    // 2026-12-08 audit: the mark went away when the app's view joined the
    // page, seconds before the app painted, leaving an empty page. The see-
    // through view sits above the mark, so the mark stays until the first
    // frame.
    test('the loading mark stays until the app paints its first frame', () {
      expect(indexHtml,
          contains("window.addEventListener('flutter-first-frame', hideLoading);"));
      expect(indexHtml, isNot(contains("querySelector('flutter-view')")));
      final body = indexHtml.substring(indexHtml.indexOf('<body>'));
      expect(body.indexOf('<div id="postdee-loading"'),
          lessThan(body.indexOf("load('flutter_bootstrap.js')")),
          reason: 'the app view is added after the mark, so it covers it');
    });
  });

  // One name for the feature (2026-12-08): ลิงก์ร้าน in Thai, Store link in
  // every other language on this page; the website writes แชท, not แชต.
  test('the store link feature has one name per language', () {
    final copy = readCopy();
    for (final key in ['menu.storeLink', 'mock.storeLink', 'f3.eyebrow']) {
      expect(copy['th']![key], 'ลิงก์ร้าน', reason: key);
      for (final lang in copy.keys.where((lang) => lang != 'th')) {
        expect(copy[lang]![key], 'Store link', reason: '$lang $key');
      }
    }
    for (final text in copy['th']!.values) {
      expect(text, isNot(matches(RegExp('Store link|แชต|หน้าลิงก์ร้าน'))),
          reason: text);
    }
    for (final entry in copy.entries) {
      for (final text in entry.value.values) {
        expect(text.toLowerCase(), isNot(contains('shop link')),
            reason: '${entry.key}: $text');
      }
    }
  });

  // Launch audit 2026-12-08, B24: the page sends visitors to the mobile app
  // in several places, so "get the app" links wait hidden for the Google
  // Play address, kept in one place, empty until the listing is public.
  test('the Google Play links wait hidden for one Play address', () {
    final constant = RegExp(r"var PLAY_STORE_URL = '([^']*)';")
        .allMatches(siteJs)
        .toList();
    expect(constant, hasLength(1), reason: 'one place holds the address');
    final address = constant.single.group(1)!;
    expect(address.isEmpty || address.startsWith('https://play.google.com/'),
        isTrue,
        reason: address);
    final links = RegExp(r'<a [^>]*js-get-app[^>]*>')
        .allMatches(indexHtml)
        .map((match) => match.group(0)!)
        .toList();
    expect(links.length, greaterThanOrEqualTo(2));
    for (final link in links) {
      expect(link, contains(' hidden>'), reason: link);
      expect(link, contains('data-i18n="getApp"'), reason: link);
      expect(link, isNot(contains('href=')),
          reason: 'site.js sets the address with the link');
    }
    // `.btn` sets a display, so the page needs its own hidden rule.
    expect(siteCss, contains('#site [hidden] { display: none !important; }'));
    // Only a Google Play address shows the links.
    expect(siteJs,
        contains(r"if (/^https:\/\/play\.google\.com\//.test(PLAY_STORE_URL))"));
    expect(siteJs, contains("link.setAttribute('href', PLAY_STORE_URL);"));
    expect(siteJs, contains("link.removeAttribute('hidden');"));
    final copy = readCopy();
    for (final entry in copy.entries) {
      expect(entry.value['getApp'], contains('Google Play'), reason: entry.key);
    }
    expect(copy['th']!['getApp'], startsWith('ดาวน์โหลดแอป'));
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
