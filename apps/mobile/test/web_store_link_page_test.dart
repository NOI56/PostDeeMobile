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
import 'package:shared_preferences/shared_preferences.dart';

import 'link_in_bio_test_navigation.dart';

// The website's Store link page is the phone editor's web layout: the same
// state and handlers, arranged as a header, an editor card with tabs and a
// live phone-framed preview.

const _owner = 'web-store-owner';
const _shop = LinkInBioCustomLink(
    id: 'shop', title: 'ร้านบน Shopee', url: 'https://shopee.co.th/minashop');
const _line = LinkInBioCustomLink(
    id: 'line', title: 'สั่งผ่าน LINE', url: 'https://line.me/R/ti/p/@minashop');
const _promo = LinkInBioCustomLink(
    id: 'promo', title: 'โปรเดือนนี้', url: 'https://minashop.com/promo');
const _draft = LinkInBioDraft(
    storeName: 'ร้านมินา',
    slug: 'mina-shop',
    autoUpdateFromScheduledPosts: false,
    enabledLinkIds: {'shop', 'line'},
    customLinks: [_shop, _line, _promo]);

LinkInBioProfileResult _published({String storeName = 'ร้านมินา'}) =>
    LinkInBioProfileResult(
        storeName: storeName,
        slug: 'mina-shop',
        links: const [
          LinkInBioLinkResult(
              id: 'shop',
              title: 'ร้านบน Shopee',
              url: 'https://shopee.co.th/minashop'),
          LinkInBioLinkResult(
              id: 'line',
              title: 'สั่งผ่าน LINE',
              url: 'https://line.me/R/ti/p/@minashop'),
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

class _Fakes {
  final drafts = _MemoryDraftStore(_draft);
  final published = <List<String>>[];
  final copied = <String>[];
  final opened = <Uri>[];

  LinkInBioScreen screen({bool webLayout = true}) => LinkInBioScreen(
        draftStore: drafts,
        embeddedInTab: true,
        webLayout: webLayout,
        loadSubscription: loadBioProSubscription,
        loadProfile: () async => _published(),
        publishProfile: (
            {required storeName, required slug, required links, appearance}) async {
          published.add([for (final link in links) link.id]);
          return _published(storeName: storeName);
        },
        copyLink: (url) async => copied.add(url),
        openLink: (url) async {
          opened.add(url);
          return true;
        },
        loadImage: (_) async => throw StateError('No images in this test'),
        protectDraftImages: ({required draftId, required keys, required mode}) async {},
      );
}

void _setScreen(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// Hosts [screen] where the wide shell puts it: beside a 248 px sidebar.
Widget _app(Widget screen, {String language = 'th', bool sidebar = true}) {
  AppTheme.applyThemeMode(ThemeMode.light);
  return MaterialApp(
    theme: AppTheme.light,
    locale: Locale(language),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: sidebar
        ? Scaffold(
            body: Row(children: [
              const SizedBox(width: PostDeeWebMetrics.sidebarWidth),
              Expanded(child: screen),
            ]),
          )
        : screen,
  );
}

Finder _key(String key) => find.byKey(ValueKey(key));
final _preview = _key('link-in-bio-web-preview');

Future<void> _pump(WidgetTester tester, Widget screen,
    {Size size = const Size(1440, 900),
    String language = 'th',
    bool sidebar = true}) async {
  _setScreen(tester, size);
  await tester.pumpWidget(_app(screen, language: language, sidebar: sidebar));
  await tester.pumpAndSettle();
}

List<String> _rowOrder(WidgetTester tester) {
  final rows = find.byWidgetPredicate((widget) =>
      widget.key is ValueKey<String> &&
      (widget.key! as ValueKey<String>).value.startsWith('link-in-bio-card-'));
  final found = rows.evaluate().map((element) {
    final key = element.widget.key! as ValueKey<String>;
    return (
      key.value.substring('link-in-bio-card-'.length),
      tester.getTopLeft(find.byKey(key)).dy
    );
  }).toList()
    ..sort((a, b) => a.$2.compareTo(b.$2));
  return [for (final row in found) row.$1];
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

  testWidgets('shows the header, the tabs and every link beside the preview',
      (tester) async {
    final fakes = _Fakes();
    await _pump(tester, fakes.screen());

    expect(_key('link-in-bio-web-header'), findsOneWidget);
    expect(find.text('ลิงก์ร้าน'), findsOneWidget);
    expect(find.descendant(
            of: _key('link-in-bio-web-status'), matching: find.text('เผยแพร่แล้ว')),
        findsOneWidget);
    expect(find.text('postdee.link/mina-shop'), findsOneWidget);
    expect(find.text('คัดลอกลิงก์'), findsOneWidget);
    expect(find.text('เผยแพร่การแก้ไข'), findsOneWidget);

    expect(find.text('ข้อมูลร้าน'), findsOneWidget);
    expect(find.text('ลิงก์ (3/20)'), findsOneWidget);
    expect(find.text('ธีมและการตกแต่ง'), findsOneWidget);
    expect(find.text('ลากเพื่อเรียงลำดับ ลิงก์ที่ปิดจะไม่แสดงหน้าร้าน'),
        findsOneWidget);
    expect(_rowOrder(tester), ['shop', 'line', 'promo']);
    for (final id in ['shop', 'line', 'promo']) {
      expect(_key('link-in-bio-drag-$id'), findsOneWidget);
      expect(_key('link-in-bio-edit-$id'), findsOneWidget);
      expect(_key('link-in-bio-toggle-$id'), findsOneWidget);
    }
    expect(tester.widget<Switch>(_key('link-in-bio-toggle-promo')).value,
        isFalse);
    expect(find.text('https://shopee.co.th/minashop'), findsOneWidget);

    // The preview sits to the right of the editor, inside its phone frame,
    // and shows only the links that are switched on.
    expect(_preview, findsOneWidget);
    expect(tester.getTopLeft(_preview).dx,
        greaterThan(tester.getTopRight(_key('link-in-bio-web-editor')).dx));
    expect(find.descendant(of: _preview, matching: find.text('ร้านบน Shopee')),
        findsOneWidget);
    expect(find.descendant(of: _preview, matching: find.text('โปรเดือนนี้')),
        findsNothing);
    // No phone-only chrome: the review step and the bottom footer stay away.
    expect(_key('link-in-bio-review'), findsNothing);
    expect(_key('link-in-bio-save'), findsNothing);
    expect(_key('link-in-bio-web-preview-button'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('editing a link updates the live preview', (tester) async {
    final fakes = _Fakes();
    await _pump(tester, fakes.screen());

    await tester.tap(_key('link-in-bio-edit-shop'));
    await tester.pumpAndSettle();
    expect(_key('link-in-bio-link-sheet'), findsOneWidget);
    await tester.enterText(_key('link-in-bio-link-title'), 'Shopee ร้านใหม่');
    await tester.tap(_key('link-in-bio-link-save'));
    await tester.pumpAndSettle();

    expect(find.descendant(of: _preview, matching: find.text('Shopee ร้านใหม่')),
        findsOneWidget);
    expect(find.descendant(of: _preview, matching: find.text('ร้านบน Shopee')),
        findsNothing);
    expect(fakes.drafts.saved!.customLinks.first.title, 'Shopee ร้านใหม่');
    // The phone's unpublished-changes line still tells the seller.
    expect(find.text('มีการแก้ไขที่ยังไม่เผยแพร่ ลูกค้ายังเห็นหน้าเดิม'),
        findsOneWidget);
  });

  testWidgets('the switch and the drag handle change the same draft',
      (tester) async {
    final fakes = _Fakes();
    await _pump(tester, fakes.screen());

    await tester.tap(_key('link-in-bio-toggle-promo'));
    await tester.pumpAndSettle();
    expect(fakes.drafts.saved!.enabledLinkIds, containsAll(['promo']));
    expect(find.descendant(of: _preview, matching: find.text('โปรเดือนนี้')),
        findsOneWidget);

    await tester.tap(_key('link-in-bio-toggle-shop'));
    await tester.pumpAndSettle();
    expect(fakes.drafts.saved!.enabledLinkIds, isNot(contains('shop')));
    expect(find.descendant(of: _preview, matching: find.text('ร้านบน Shopee')),
        findsNothing);

    // Drag the last link above the first, as a mouse would.
    final handle = _key('link-in-bio-drag-promo');
    final distance = tester.getCenter(_key('link-in-bio-card-promo')).dy -
        tester.getCenter(_key('link-in-bio-card-shop')).dy;
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.moveBy(const Offset(0, -20));
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(Offset(0, -distance / 10));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(_rowOrder(tester), ['promo', 'shop', 'line']);
    expect([for (final link in fakes.drafts.saved!.customLinks) link.id],
        ['promo', 'shop', 'line']);

    // The phone's keyboard-friendly menu is still there.
    await tester.tap(_key('link-in-bio-link-menu-promo'));
    await tester.pumpAndSettle();
    await tester.tap(_key('link-in-bio-move-down-promo'));
    await tester.pumpAndSettle();
    expect(_rowOrder(tester), ['shop', 'promo', 'line']);
  });

  testWidgets('publish and copy use the phone handlers', (tester) async {
    final fakes = _Fakes();
    await _pump(tester, fakes.screen());

    await tester.tap(_key('link-in-bio-copy'));
    await tester.pump();
    expect(fakes.copied, ['https://postdee.link/mina-shop']);
    expect(find.text('คัดลอกแล้ว'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
    expect(find.text('คัดลอกลิงก์'), findsOneWidget);

    await tester.tap(_key('link-in-bio-open'));
    await tester.pumpAndSettle();
    expect(fakes.opened, [Uri.parse('https://postdee.link/mina-shop')]);

    await tester.tap(_key('link-in-bio-toggle-promo'));
    await tester.pumpAndSettle();
    await tester.tap(_key('link-in-bio-publish'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(_key('link-in-bio-publish-success-mark'), findsOneWidget);
    expect(find.text('เผยแพร่หน้าเว็บแล้ว คัดลอกลิงก์ส่งให้ลูกค้าได้'),
        findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
    expect(fakes.published, [
      ['shop', 'line', 'promo']
    ]);
  });

  testWidgets('a validation error from publishing shows above the editor',
      (tester) async {
    final fakes = _Fakes()
      ..drafts.saved = LinkInBioDraft(
          storeName: 'ร้านมินา',
          slug: 'mina-shop',
          autoUpdateFromScheduledPosts: false,
          enabledLinkIds: const {},
          customLinks: const [_shop],
          basedOn: LinkInBioDraftBase(
              updatedAt: _published().updatedAt, content: 'before the edits'));
    await _pump(tester, fakes.screen());

    await tester.tap(_key('link-in-bio-publish'));
    await tester.pumpAndSettle();
    expect(find.text('เพิ่มลิงก์และแสดงอย่างน้อย 1 ลิงก์ก่อนเผยแพร่'),
        findsOneWidget);
    expect(fakes.published, isEmpty);
  });

  testWidgets('the tabs open store info and the theme gallery in the card',
      (tester) async {
    final fakes = _Fakes();
    await _pump(tester, fakes.screen());

    await tester.tap(_key('link-in-bio-web-tab-info'));
    await tester.pumpAndSettle();
    expect(_key('link-in-bio-store-name'), findsOneWidget);
    await tester.enterText(_key('link-in-bio-store-name'), 'ร้านมินาใหม่');
    await tester.pumpAndSettle();
    expect(find.descendant(of: _preview, matching: find.text('ร้านมินาใหม่')),
        findsWidgets);
    expect(_key('link-in-bio-done'), findsNothing);

    await tester.tap(_key('link-in-bio-web-tab-theme'));
    await tester.pumpAndSettle();
    expect(_key('link-in-bio-template-grid'), findsOneWidget);
    expect(_key('link-in-bio-decorate'), findsOneWidget);
    // The small phone preview above the gallery is not repeated here.
    expect(find.text('ตัวอย่างหน้าเว็บ เลื่อนเพื่อดูส่วนอื่น'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a 1024 px window moves the live preview under the editor',
      (tester) async {
    final fakes = _Fakes();
    await _pump(tester, fakes.screen(), size: const Size(1024, 768));

    expect(_rowOrder(tester), ['shop', 'line', 'promo']);
    // One column: the preview follows the editor card instead of sitting
    // beside it, and stays live.
    expect(tester.getRect(_key('link-in-bio-web-editor')).width,
        closeTo(1024 - 248 - 64, 1));
    await tester.tap(_key('link-in-bio-toggle-promo'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(_preview, 200,
        scrollable: find
            .descendant(
                of: _key('link-in-bio-content'),
                matching: find.byType(Scrollable))
            .first);
    expect(tester.getTopLeft(_preview).dy,
        greaterThan(tester.getRect(_key('link-in-bio-web-editor')).bottom));
    expect(find.descendant(of: _preview, matching: find.text('โปรเดือนนี้')),
        findsOneWidget);
    // Copy link keeps its feedback as an icon button with a tooltip.
    expect(find.byTooltip('คัดลอกลิงก์'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final language in ['en', 'vi', 'tl']) {
    testWidgets('the page fits a 1024 px window in $language', (tester) async {
      final fakes = _Fakes();
      await _pump(tester, fakes.screen(),
          size: const Size(1024, 768), language: language);
      expect(tester.takeException(), isNull);
      final english = language == 'en';
      if (english) {
        expect(find.text('Links (3/20)'), findsOneWidget);
        expect(find.text('Theme and decoration'), findsOneWidget);
        expect(find.text('Publish changes'), findsOneWidget);
      } else {
        expect(find.text('Links (3/20)'), findsNothing);
        expect(find.text('Publish changes'), findsNothing);
      }
    });
  }

  testWidgets('the phone layout stays the phone screen', (tester) async {
    PostDeeLayout.debugIsWebOverride = false;
    final fakes = _Fakes();
    await _pump(tester, fakes.screen(webLayout: false),
        size: const Size(400, 800), sidebar: false);
    expect(_key('link-in-bio-web-header'), findsNothing);
    expect(_preview, findsNothing);
    expect(_key('link-in-bio-review'), findsOneWidget);
    expect(_key('link-in-bio-card-shop'), findsOneWidget);
  });
}
