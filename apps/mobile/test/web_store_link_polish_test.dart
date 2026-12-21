import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_draft_store.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'link_in_bio_test_navigation.dart';

// The website's Store link page after the competitor study (2026-12-22):
// the live preview stays beside the editor on 1280 and 1366 px laptops,
// "เผยแพร่" is the page's one filled button, and an empty links tab says how
// to start.

const _owner = 'web-store-polish-owner';
const _shop = LinkInBioCustomLink(
    id: 'shop', title: 'ร้านบน Shopee', url: 'https://shopee.co.th/minashop');
const _line = LinkInBioCustomLink(
    id: 'line', title: 'สั่งผ่าน LINE', url: 'https://line.me/R/ti/p/@minashop');

LinkInBioDraft _draft({bool links = true}) => LinkInBioDraft(
    storeName: 'ร้านมินา',
    slug: 'mina-shop',
    autoUpdateFromScheduledPosts: false,
    enabledLinkIds: links ? const {'shop', 'line'} : const {},
    customLinks: links ? const [_shop, _line] : const []);

LinkInBioProfileResult _published() => LinkInBioProfileResult(
    storeName: 'ร้านมินา',
    slug: 'mina-shop',
    links: const [
      LinkInBioLinkResult(
          id: 'shop', title: 'ร้านบน Shopee', url: 'https://shopee.co.th/minashop'),
    ],
    isPublished: true,
    updatedAt: DateTime.utc(2026, 11, 20),
    publishedAt: DateTime.utc(2026, 11, 20),
    publicPath: '/p/mina-shop',
    publicUrl: Uri.parse('https://postdee.link/mina-shop'));

class _MemoryDraftStore implements LinkInBioDraftStore {
  _MemoryDraftStore(this.saved);
  LinkInBioDraft? saved;
  @override
  Future<LinkInBioDraft?> loadDraft() async => saved;
  @override
  Future<void> saveDraft(LinkInBioDraft draft) async => saved = draft;
}

LinkInBioScreen _screen({bool links = true}) => LinkInBioScreen(
      draftStore: _MemoryDraftStore(_draft(links: links)),
      embeddedInTab: true,
      webLayout: true,
      loadSubscription: loadBioProSubscription,
      loadProfile: () async => _published(),
      publishProfile: (
              {required storeName, required slug, required links, appearance}) async =>
          _published(),
      copyLink: (url) async {},
      openLink: (url) async => true,
      loadImage: (_) async => throw StateError('No images in this test'),
      protectDraftImages: ({required draftId, required keys, required mode}) async {},
    );

Future<void> _pump(WidgetTester tester, Widget screen,
    {Size size = const Size(1440, 900), String language = 'th'}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  AppTheme.applyThemeMode(ThemeMode.light);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    locale: Locale(language),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Scaffold(
      body: Row(children: [
        const SizedBox(width: PostDeeWebMetrics.sidebarWidth),
        Expanded(child: screen),
      ]),
    ),
  ));
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey(key));
final _preview = _key('link-in-bio-web-preview');
final _editor = _key('link-in-bio-web-editor');

String _plain(String text) =>
    text
        .replaceAll(postDeeWordJoiner, '')
        .replaceAll('\u00A0', ' ')
        .replaceAll('\u202F', ' ');

Future<void> _openLinksTab(WidgetTester tester) async {
  await tester.tap(_key('link-in-bio-web-tab-links'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: _owner, idToken: 'token'));
    PostDeeLayout.debugIsWebOverride = true;
  });
  tearDown(() {
    PostDeeLayout.debugIsWebOverride = null;
    PostDeeAuthSessionStore.instance.clear();
  });

  for (final size in const [Size(1280, 800), Size(1366, 768), Size(1440, 900)]) {
    testWidgets(
        'a ${size.width.toInt()} px window keeps the preview beside the editor',
        (tester) async {
      await _pump(tester, _screen(), size: size);
      expect(_preview, findsOneWidget);
      final editor = tester.getRect(_editor);
      final preview = tester.getRect(_preview);
      expect(preview.left, greaterThan(editor.right));
      // Side by side: the preview starts at the editor's height, not under it.
      expect(preview.top, lessThan(editor.bottom));
      // The frame keeps its full phone size and fits the window.
      expect(preview.width, 320);
      expect(preview.right, lessThanOrEqualTo(size.width));
      expect(tester.takeException(), isNull);
      // Every tab fits the narrower editor.
      for (final tab in ['info', 'theme', 'links']) {
        await tester.tap(_key('link-in-bio-web-tab-$tab'));
        await tester.pumpAndSettle();
        expect(tester.getRect(_preview).left,
            greaterThan(tester.getRect(_editor).right),
            reason: tab);
        expect(tester.takeException(), isNull, reason: tab);
      }
    });
  }

  testWidgets('a 1024 px window keeps one column without overflow',
      (tester) async {
    await _pump(tester, _screen(), size: const Size(1024, 768));
    expect(tester.getRect(_editor).width, closeTo(1024 - 248 - 64, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('"เพิ่มลิงก์" is outlined; "เผยแพร่" is the one filled button',
      (tester) async {
    await _pump(tester, _screen());
    await _openLinksTab(tester);
    expect(tester.widget(_key('link-in-bio-add')), isA<OutlinedButton>());
    expect(find.byType(FilledButton), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(FilledButton),
            matching: find.byKey(const ValueKey('link-in-bio-publish')),
            matchRoot: true),
        findsOneWidget);
  });

  testWidgets('an empty links tab shows one tip',
      (tester) async {
    await _pump(tester, _screen(links: false));
    await _openLinksTab(tester);
    final tip = _key('link-in-bio-web-links-tip');
    expect(tip, findsOneWidget);
    expect(_plain(tester.widget<Text>(tip).data!),
        'เริ่มที่ 3–5 ลิงก์ ลิงก์ที่อยากให้กดที่สุดไว้บนสุด');
  });

  testWidgets('a links tab with links has no tip', (tester) async {
    await _pump(tester, _screen());
    await _openLinksTab(tester);
    expect(_key('link-in-bio-card-shop'), findsOneWidget);
    expect(_key('link-in-bio-web-links-tip'), findsNothing);
  });

  testWidgets('the tip is in English too', (tester) async {
    await _pump(tester, _screen(links: false), language: 'en');
    await _openLinksTab(tester);
    expect(
        _plain(tester.widget<Text>(_key('link-in-bio-web-links-tip')).data!),
        'Start with 3–5 links. Put the one you most want tapped at the top.');
    expect(tester.takeException(), isNull);
  });
}
