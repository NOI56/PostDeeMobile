import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/models/link_in_bio_appearance.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_draft_store.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'link_in_bio_test_navigation.dart';

// One store page, edited on several devices (full check 2026-12-23): every
// device keeps its own copy, and publishing an old copy put the old page back
// over the newer one that another device or the website had published.

const _owner = 'two-devices-owner';
const _draftKey = 'postdee_link_in_bio.user.$_owner';
const _shop = LinkInBioLinkResult(
    id: 'shop', title: 'สินค้า', url: 'https://example.com/shop');
const _promo = LinkInBioLinkResult(
    id: 'promo', title: 'โปรใหม่', url: 'https://example.com/promo');

/// The account's one page, kept by the server's own rules.
class _Account {
  LinkInBioProfileResult? page;
  final madeFrom = <({DateTime? updatedAt})?>[];
  bool loseNextAnswer = false;
  bool offline = false;

  /// Holds every read of the page back until completed.
  Completer<void>? readGate;
  var _clock = DateTime.utc(2026, 12, 1);

  /// A publish by another device, or the website, unless [published] is
  /// false: that hides the page.
  LinkInBioProfileResult save(String storeName, List<LinkInBioLinkResult> links,
      {LinkInBioAppearance appearance = const LinkInBioAppearance(),
      String slug = 'mina-shop',
      bool published = true}) {
    _clock = _clock.add(const Duration(minutes: 1));
    return page = LinkInBioProfileResult(
        storeName: storeName,
        slug: slug,
        links: links,
        appearance: appearance,
        isPublished: published,
        updatedAt: _clock,
        publishedAt: published ? _clock : null,
        publicPath: published ? '/p/$slug' : null,
        publicUrl:
            published ? Uri.parse('https://example.com/p/$slug') : null);
  }

  void hide() => save(page!.storeName, page!.links,
      appearance: page!.appearance, published: false);

  List<String> get linkIds => [for (final link in page!.links) link.id];
}

class _Api extends PostDeeApiClient {
  _Api(this.account);
  final _Account account;

  @override
  Future<LinkInBioProfileResult?> loadLinkInBioProfile() async {
    await account.readGate?.future;
    if (account.offline) throw const ApiException('offline');
    return account.page;
  }

  @override
  Future<LinkInBioProfileResult> publishLinkInBioProfile({
    required String storeName,
    required String slug,
    required List<LinkInBioLinkResult> links,
    LinkInBioAppearance? appearance,
    ({DateTime? updatedAt})? madeFrom,
  }) async {
    account.madeFrom.add(madeFrom);
    final page = account.page;
    String content(String name, List<LinkInBioLinkResult> links) =>
        jsonEncode([name, for (final link in links) link.toJson()]);
    if (page != null &&
        page.isPublished &&
        content(storeName, links) == content(page.storeName, page.links)) {
      return page;
    }
    if (madeFrom != null && page?.updatedAt != madeFrom.updatedAt) {
      throw const ApiException('changed elsewhere',
          statusCode: 409, code: 'LINK_IN_BIO_CHANGED_ELSEWHERE');
    }
    final saved = account.save(storeName, links, appearance: appearance!);
    if (account.loseNextAnswer) {
      account.loseNextAnswer = false;
      throw TimeoutException('no answer');
    }
    return saved;
  }

  @override
  Future<LinkInBioProfileResult> unpublishLinkInBioProfile() async {
    account.hide();
    return account.page!;
  }
}

Finder _key(String name) => find.byKey(ValueKey(name));
final _choice = _key('link-in-bio-copy-choice');

LinkInBioCustomLink _custom(LinkInBioLinkResult link, {String? title}) =>
    LinkInBioCustomLink(id: link.id, title: title ?? link.title, url: link.url);

LinkInBioDraft _copy(String storeName, List<LinkInBioCustomLink> links,
        {Set<String>? shown, LinkInBioDraftBase? basedOn}) =>
    LinkInBioDraft(
        storeName: storeName,
        slug: 'mina-shop',
        autoUpdateFromScheduledPosts: false,
        enabledLinkIds: shown ?? {for (final link in links) link.id},
        customLinks: links,
        basedOn: basedOn);

void main() {
  late _Account account;
  late PostDeeAuthSessionStore sessions;
  const store = SharedPreferencesLinkInBioDraftStore(ownerUserId: _owner);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    account = _Account();
    sessions = PostDeeAuthSessionStore(
        initialSession: const AuthSession(userId: _owner, idToken: 'token'));
  });
  tearDown(() => sessions.dispose());

  // Whether the Store link is the tab on screen.
  final active = ValueNotifier(true);

  /// Opens the Store link page as a freshly started app does.
  Future<void> open(WidgetTester tester,
      {bool web = false, String language = 'th'}) async {
    active.value = true;
    PostDeeLayout.debugIsWebOverride = web;
    addTearDown(() => PostDeeLayout.debugIsWebOverride = null);
    tester.view.physicalSize = web ? const Size(1280, 900) : const Size(393, 873);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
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
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!),
        home: ValueListenableBuilder(
            valueListenable: active,
            builder: (_, isActive, __) => LinkInBioScreen(
            webLayout: web,
            isActive: isActive,
            sessionStore: sessions,
            apiClient: _Api(account),
            loadSubscription: () async => const SubscriptionStatusResult(
                userId: _owner,
                plan: 'PRO',
                status: 'ACTIVE',
                canUsePremiumProfileThemes: true,
                maxProfileLinks: 20,
                canSchedule: true,
                canUseAiCaptions: true,
                canUseAnalytics: false),
            protectDraftImages: (
                {required draftId, required keys, required mode}) async {}))));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.ensureVisible(_key(key));
    await tester.pumpAndSettle();
    await tester.tap(_key(key));
    await tester.pumpAndSettle();
  }

  Future<void> publish(WidgetTester tester) async {
    await showBioStep(tester, 'review');
    await tap(tester, 'link-in-bio-publish');
  }

  Future<String> storeName(WidgetTester tester) async {
    await showBioStep(tester, 'info');
    return tester
        .widget<TextField>(_key('link-in-bio-store-name'))
        .controller!
        .text;
  }

  Future<void> rename(WidgetTester tester, String name) async {
    await showBioStep(tester, 'info');
    await tester.enterText(_key('link-in-bio-store-name'), name);
    await tester.pumpAndSettle();
  }

  testWidgets('a copy without edits follows the page published elsewhere',
      (tester) async {
    account.save('ร้านมินา', const [_shop]);
    await open(tester);
    await rename(tester, 'ร้านมินาสาขาแรก');
    await publish(tester);
    expect(account.page!.storeName, 'ร้านมินาสาขาแรก');

    account.save('ร้านใหม่จากเว็บ', const [_shop, _promo]);
    await open(tester);
    expect(_choice, findsNothing);
    expect(find.textContaining('มีการแก้ไขที่ยังไม่เผยแพร่'), findsNothing);
    expect(await storeName(tester), 'ร้านใหม่จากเว็บ');
    // The copy on this device is the newer page too, for a visit offline.
    expect((await store.loadDraft())!.storeName, 'ร้านใหม่จากเว็บ');

    await rename(tester, 'ร้านใหม่');
    await publish(tester);
    expect(account.page!.storeName, 'ร้านใหม่');
    expect(account.linkIds, ['shop', 'promo']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hidden links of this device stay when the newer page comes in',
      (tester) async {
    final page = account.save('ร้านมินา', const [_shop]);
    final hidden = _custom(const LinkInBioLinkResult(
        id: 'old', title: 'โปรเก่า', url: 'https://example.com/old'));
    final copy = _copy('ร้านมินา', [_custom(_shop), hidden], shown: {'shop'});
    await store.saveDraft(_copy(copy.storeName, copy.customLinks,
        shown: {'shop'},
        basedOn: LinkInBioDraftBase(
            updatedAt: page.updatedAt, content: linkInBioDraftContent(copy))));
    account.save('ร้านมินา', const [_promo, _shop]);
    await open(tester);
    expect(_choice, findsNothing);
    final saved = (await store.loadDraft())!;
    expect(saved.customLinks.map((link) => link.id), ['promo', 'shop', 'old']);
    expect(saved.enabledLinkIds, {'promo', 'shop'});
  });

  group('edits on both sides', () {
    Future<void> bothEdited(WidgetTester tester, {bool web = false}) async {
      account.save('ร้านมินา', const [_shop]);
      await open(tester, web: web);
      if (web) {
        await tap(tester, 'link-in-bio-web-tab-info');
        await tester.enterText(
            _key('link-in-bio-store-name'), 'ชื่อในเครื่องนี้');
        await tester.pumpAndSettle();
      } else {
        await rename(tester, 'ชื่อในเครื่องนี้');
      }
      account.save('ชื่อจากเครื่องอื่น', const [_shop, _promo]);
      await open(tester, web: web);
      expect(_choice, findsOneWidget);
      // "Customers still see the old page" would be wrong here.
      expect(find.textContaining('มีการแก้ไขที่ยังไม่เผยแพร่'), findsNothing);
    }

    testWidgets('nothing is published before the seller chose', (tester) async {
      await bothEdited(tester);
      await publish(tester);
      expect(account.madeFrom, isEmpty);
      expect(account.page!.storeName, 'ชื่อจากเครื่องอื่น');
      expect(find.text('เลือกก่อนว่าจะใช้หน้าร้านฉบับไหน แล้วค่อยเผยแพร่'),
          findsOneWidget);
      expect(_choice, findsOneWidget);
      // Asked again after a restart, as nothing was chosen.
      await open(tester);
      expect(_choice, findsOneWidget);
    });

    testWidgets('the published page can be used', (tester) async {
      await bothEdited(tester);
      await tap(tester, 'link-in-bio-use-page');
      expect(_choice, findsNothing);
      expect(await storeName(tester), 'ชื่อจากเครื่องอื่น');
      expect((await store.loadDraft())!.customLinks.map((link) => link.id),
          ['shop', 'promo']);
      await open(tester);
      expect(_choice, findsNothing);
      expect(await storeName(tester), 'ชื่อจากเครื่องอื่น');
    });

    testWidgets('this device\'s copy can be kept and published',
        (tester) async {
      await bothEdited(tester);
      final newest = account.page!.updatedAt;
      await tap(tester, 'link-in-bio-keep-copy');
      expect(_choice, findsNothing);
      expect(find.textContaining('มีการแก้ไขที่ยังไม่เผยแพร่'), findsOneWidget);
      expect(account.page!.storeName, 'ชื่อจากเครื่องอื่น');
      // The answer is remembered.
      await open(tester);
      expect(_choice, findsNothing);
      await publish(tester);
      expect(account.madeFrom, [(updatedAt: newest)]);
      expect(account.page!.storeName, 'ชื่อในเครื่องนี้');
      expect(account.linkIds, ['shop']);
    });

    testWidgets('the website asks the same', (tester) async {
      await bothEdited(tester, web: true);
      await tap(tester, 'link-in-bio-publish');
      expect(account.madeFrom, isEmpty);
      await tap(tester, 'link-in-bio-use-page');
      expect(_choice, findsNothing);
      await tap(tester, 'link-in-bio-web-tab-info');
      expect(
          tester
              .widget<TextField>(_key('link-in-bio-store-name'))
              .controller!
              .text,
          'ชื่อจากเครื่องอื่น');
      expect(tester.takeException(), isNull);
    });

    for (final (language, use, keep) in const [
      ('en', 'Use the published page', 'Use the copy on this device'),
      ('ja', '公開済みのページを使う', 'この端末のコピーを使う'),
    ]) {
      testWidgets('the question is in the app language ($language)',
          (tester) async {
        account.save('ร้านมินา', const [_shop]);
        await store.saveDraft(_copy('ชื่อในเครื่องนี้', [_custom(_shop)]));
        await open(tester, language: language);
        expect(find.descendant(of: _choice, matching: find.text(use)),
            findsOneWidget);
        expect(find.descendant(of: _choice, matching: find.text(keep)),
            findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('a page changed while this device was open is not overwritten',
      (tester) async {
    account.save('ร้านมินา', const [_shop]);
    await open(tester);
    await rename(tester, 'ชื่อในเครื่องนี้');
    account.save('ชื่อจากเครื่องอื่น', const [_shop, _promo]);
    await publish(tester);
    expect(account.madeFrom, hasLength(1));
    expect(account.page!.storeName, 'ชื่อจากเครื่องอื่น');
    expect(_choice, findsOneWidget);

    await tap(tester, 'link-in-bio-keep-copy');
    await publish(tester);
    expect(account.page!.storeName, 'ชื่อในเครื่องนี้');
  });

  // Review of this fix, 2026-12-23: the same page, read again behind an open
  // sheet, was taken for another one.
  for (final changed in [false, true]) {
    testWidgets(
        'coming back to the tab with a sheet open '
        '${changed ? 'asks about a newer page' : 'asks nothing about the same page'}',
        (tester) async {
      account.save('ร้านมินา', const [_shop]);
      await open(tester);
      await showBioStep(tester, 'links');
      active.value = false;
      await tester.pumpAndSettle();
      if (changed) account.save('ร้านใหม่จากเว็บ', const [_shop, _promo]);
      account.readGate = Completer<void>();
      active.value = true;
      await tester.pumpAndSettle();
      await tester.tap(_key('link-in-bio-add'));
      await tester.pumpAndSettle();
      account.readGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('link-in-bio-copy-choice'),
          skipOffstage: false), changed ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('hiding the page elsewhere is no reason to ask', (tester) async {
    account.save('ร้านมินา', const [_shop]);
    await open(tester);
    await rename(tester, 'ชื่อในเครื่องนี้');
    account.hide();
    await publish(tester);
    // Refused once, so the seller sees that the page is hidden now.
    expect(account.page!.isPublished, isFalse);
    expect(_choice, findsNothing);
    expect(
        find.text(
            'หน้าร้านถูกเปลี่ยนจากเครื่องอื่นหรือบนเว็บ ตรวจดูแล้วกดเผยแพร่อีกครั้ง'),
        findsOneWidget);
    await publish(tester);
    expect(account.page!.isPublished, isTrue);
    expect(account.page!.storeName, 'ชื่อในเครื่องนี้');
  });

  testWidgets('hiding it on this device keeps the edits without a question',
      (tester) async {
    account.save('ร้านมินา', const [_shop]);
    await open(tester);
    await rename(tester, 'ชื่อในเครื่องนี้');
    await showBioStep(tester, 'links');
    await tap(tester, 'link-in-bio-more');
    await tap(tester, 'link-in-bio-unpublish');
    await tap(tester, 'link-in-bio-confirm-unpublish');
    expect(account.page!.isPublished, isFalse);
    expect(_choice, findsNothing);
    await open(tester);
    expect(_choice, findsNothing);
    expect(await storeName(tester), 'ชื่อในเครื่องนี้');
    await publish(tester);
    expect(account.page!.storeName, 'ชื่อในเครื่องนี้');
  });

  testWidgets('a lost answer to the own publish is recognised', (tester) async {
    account.save('ร้านมินา', const [_shop]);
    await open(tester);
    await rename(tester, 'ชื่อในเครื่องนี้');
    account.loseNextAnswer = true;
    await publish(tester);
    expect(account.page!.storeName, 'ชื่อในเครื่องนี้');
    await tap(tester, 'link-in-bio-retry');
    expect(_choice, findsNothing);
    await rename(tester, 'ชื่อถัดไป');
    await publish(tester);
    expect(account.page!.storeName, 'ชื่อถัดไป');
  });

  testWidgets('two devices making the first page do not overwrite each other',
      (tester) async {
    await store.saveDraft(_copy('ชื่อในเครื่องนี้', [_custom(_shop)],
        basedOn: const LinkInBioDraftBase.noPage()));
    await open(tester);
    account.save('ชื่อจากเครื่องอื่น', const [_promo]);
    await publish(tester);
    expect(account.madeFrom, [(updatedAt: null)]);
    expect(account.page!.storeName, 'ชื่อจากเครื่องอื่น');
    expect(_choice, findsOneWidget);
  });

  group('a copy saved by an earlier app version', () {
    testWidgets('that says the same is kept, and follows later changes',
        (tester) async {
      account.save('ร้านมินา', const [_shop]);
      await store.saveDraft(_copy('ร้านมินา', [_custom(_shop)]));
      expect(
          jsonDecode((await SharedPreferences.getInstance())
              .getString(_draftKey)!) as Map,
          isNot(contains('basedOn')));
      await open(tester);
      expect(_choice, findsNothing);
      account.save('ร้านใหม่จากเว็บ', const [_shop, _promo]);
      await open(tester);
      expect(_choice, findsNothing);
      expect(await storeName(tester), 'ร้านใหม่จากเว็บ');
    });

    testWidgets('that differs asks once', (tester) async {
      account.save('ร้านใหม่จากเว็บ', const [_shop, _promo]);
      await store.saveDraft(_copy('ร้านมินา', [_custom(_shop)]));
      await open(tester);
      expect(_choice, findsOneWidget);
      await tap(tester, 'link-in-bio-use-page');
      await open(tester);
      expect(_choice, findsNothing);
      expect(await storeName(tester), 'ร้านใหม่จากเว็บ');
    });

    testWidgets('is compared before publishing when the first read failed',
        (tester) async {
      account.save('ร้านใหม่จากเว็บ', const [_shop, _promo]);
      await store.saveDraft(_copy('ร้านมินา', [_custom(_shop)]));
      account.offline = true;
      await open(tester);
      await publish(tester);
      expect(account.madeFrom, isEmpty);
      account.offline = false;
      await publish(tester);
      expect(account.madeFrom, isEmpty);
      expect(_choice, findsOneWidget);
      expect(account.page!.storeName, 'ร้านใหม่จากเว็บ');
    });
  });

  test('the copy is compared with what it was made from', () {
    final then = DateTime.utc(2026, 12, 1);
    final now = DateTime.utc(2026, 12, 2);
    LinkInBioCopyChoice choice(LinkInBioDraftBase? base, String copy,
            {DateTime? at}) =>
        linkInBioCopyChoice(
            base: base, copy: copy, page: 'page', pageUpdatedAt: at ?? now);
    final old = LinkInBioDraftBase(updatedAt: then, content: 'old');
    expect(choice(null, 'page'), LinkInBioCopyChoice.keep);
    expect(choice(old, 'page'), LinkInBioCopyChoice.keep);
    expect(choice(old, 'edited', at: then.toLocal()), LinkInBioCopyChoice.keep);
    expect(
        choice(LinkInBioDraftBase(updatedAt: then, content: 'page'), 'edited'),
        LinkInBioCopyChoice.keep);
    expect(choice(old, 'old'), LinkInBioCopyChoice.usePage);
    expect(choice(old, 'edited'), LinkInBioCopyChoice.ask);
    expect(choice(null, 'edited'), LinkInBioCopyChoice.ask);
    expect(choice(const LinkInBioDraftBase.noPage(), 'edited'),
        LinkInBioCopyChoice.ask);
  });

  test('a saved copy keeps what it was made from', () async {
    final base = LinkInBioDraftBase(
        updatedAt: DateTime.utc(2026, 12, 1, 1, 2, 3, 456), content: 'abc');
    await store.saveDraft(_copy('ร้านมินา', [_custom(_shop)], basedOn: base));
    final saved = (await store.loadDraft())!.basedOn!;
    expect(saved.updatedAt, base.updatedAt);
    expect(saved.content, 'abc');
    await store.saveDraft(_copy('ร้านมินา', [_custom(_shop)],
        basedOn: const LinkInBioDraftBase.noPage()));
    final none = (await store.loadDraft())!.basedOn!;
    expect((none.updatedAt, none.content), (null, null));
    for (final broken in [
      'x',
      {'updatedAt': 'x', 'content': 'abc'},
      {'updatedAt': '2026-12-01T00:00:00.000Z'},
    ]) {
      expect(LinkInBioDraftBase.fromJson(broken), isNull);
    }
  });

  test('hidden links and their order are not part of the page', () {
    final hidden = _custom(_promo);
    final base = linkInBioDraftContent(_copy('ร้าน', [_custom(_shop)]));
    expect(
        linkInBioDraftContent(
            _copy('ร้าน', [hidden, _custom(_shop)], shown: {'shop'})),
        base);
    expect(linkInBioDraftContent(_copy('ร้าน', [_custom(_shop), hidden])),
        isNot(base));
    expect(
        linkInBioDraftContent(_copy('ร้าน', [_custom(_shop, title: 'ใหม่')])),
        isNot(base));
  });
}
