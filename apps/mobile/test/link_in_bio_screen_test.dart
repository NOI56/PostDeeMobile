import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_draft_store.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'link_in_bio_test_navigation.dart';

Widget _app() => MaterialApp(
    theme: AppTheme.dark, home: LinkInBioScreen(loadSubscription: loadBioProSubscription, loadProfile: () async => null));
Future<void> _show(WidgetTester tester, Finder finder, {double delta = 250}) =>
    showBioControl(tester, finder, delta: delta);

Future<void> _tap(WidgetTester tester, String key) =>
    tapBioControl(tester, key);

Future<void> _add(WidgetTester tester,
    {String title = 'คูปอง Shopee',
    String url = 'https://shopee.co.th/shop'}) async {
  await _tap(tester, 'link-in-bio-add');
  await tester.enterText(
      find.byKey(const ValueKey('link-in-bio-link-title')), title);
  await tester.enterText(
      find.byKey(const ValueKey('link-in-bio-link-url')), url);
  await tester.tap(find.text('บันทึกลิงก์'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('account transition closes an owned link editor', (tester) async {
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(userId: 'seller-a', idToken: 'a'));
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await _tap(tester, 'link-in-bio-add');
    await tester.enterText(find.byKey(const ValueKey('link-in-bio-link-title')), 'private A');
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(userId: 'seller-b', idToken: 'b'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('link-in-bio-link-title')), findsNothing);
    expect(find.text('private A'), findsNothing);
  });

  testWidgets('same-owner new login cannot accept a pending old profile', (tester) async {
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(userId: 'seller-a', idToken: 'a'));
    final profile = Completer<LinkInBioProfileResult?>();
    await tester.pumpWidget(MaterialApp(home: LinkInBioScreen(loadSubscription: loadBioProSubscription, loadProfile: () => profile.future)));
    await tester.pump();
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(userId: 'seller-a', idToken: 'new-a'));
    profile.complete(null);
    await tester.pumpAndSettle();
    expect(find.text('คุณสลับบัญชี PostDee แล้ว กรุณาเปิดหน้าลิงก์ร้านอีกครั้ง'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('account transition closes a nested platform picker and editor', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await _tap(tester, 'link-in-bio-add');
    await _tap(tester, 'link-in-bio-link-advanced');
    await _tap(tester, 'link-in-bio-link-icon');
    expect(find.text('เลือกโลโก้'), findsOneWidget);
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(userId: 'b', idToken: 'b'));
    await tester.pumpAndSettle();
    expect(find.text('เลือกโลโก้'), findsNothing);
    expect(find.byKey(const ValueKey('link-in-bio-link-title')), findsNothing);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'seller-a', idToken: 'token'));
  });
  tearDown(PostDeeAuthSessionStore.instance.clear);
  const store = SharedPreferencesLinkInBioDraftStore(ownerUserId: 'seller-a');

  testWidgets('saves and reloads a local draft without claiming it is public',
      (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await showBioStep(tester, 'info');
    await tester.enterText(
        find.byKey(const ValueKey('link-in-bio-store-name')), 'ร้านมินา');
    await showBioUrlSettings(tester);
    await tester.enterText(
        find.byKey(const ValueKey('link-in-bio-slug')), 'mina-shop');
    await _tap(tester, 'link-in-bio-save-draft');
    expect((await store.loadDraft())!.slug, 'mina-shop');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await showBioStep(tester, 'info');
    expect(
        tester
            .widget<TextField>(
                find.byKey(const ValueKey('link-in-bio-store-name')))
            .controller!
            .text,
        'ร้านมินา');
    expect(find.byKey(const ValueKey('link-in-bio-public-url')), findsNothing);
  });

  testWidgets('adds a real link, previews it and reloads it from owner draft',
      (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await _add(tester);
    await _tap(tester, 'link-in-bio-save-draft');
    expect((await store.loadDraft())!.customLinks.single.url,
        'https://shopee.co.th/shop');
    await _tap(tester, 'link-in-bio-preview');
    expect(find.byKey(const ValueKey('link-in-bio-full-preview')), findsOneWidget);
    await tester.tap(find.byTooltip('ปิดตัวอย่าง'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await showBioStep(tester, 'links');
    await _show(tester, find.byTooltip('แก้ไขลิงก์'));
    expect(find.text('https://shopee.co.th/shop'), findsOneWidget);
  });

  testWidgets(
      'editing a custom link preserves its identity and saved replacement',
      (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await _add(tester);
    await _tap(tester, 'link-in-bio-save-draft');
    final id = (await store.loadDraft())!.customLinks.single.id;
    await showBioStep(tester, 'links');
    await _show(tester, find.byTooltip('แก้ไขลิงก์'), delta: -200);
    await tester.tap(find.byTooltip('แก้ไขลิงก์'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('link-in-bio-link-title')), 'คูปอง Lazada');
    await tester.enterText(find.byKey(const ValueKey('link-in-bio-link-url')),
        'https://lazada.co.th/shop');
    await tester.tap(find.text('บันทึกลิงก์'));
    await tester.pumpAndSettle();
    await _tap(tester, 'link-in-bio-save-draft');
    final link = (await store.loadDraft())!.customLinks.single;
    expect(link.id, id);
    expect(link.title, 'คูปอง Lazada');
    expect(link.url, 'https://lazada.co.th/shop');
  });

  testWidgets('deletes only the selected custom link from the saved draft',
      (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await _add(tester);
    final menu = find.byWidgetPredicate((widget) =>
        widget.key is ValueKey<String> &&
        (widget.key! as ValueKey<String>)
            .value
            .startsWith('link-in-bio-link-menu-'));
    await _show(tester, menu);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('ลบลิงก์'));
    await tester.pumpAndSettle();
    await _tap(tester, 'link-in-bio-save-draft');
    expect((await store.loadDraft())!.customLinks, isEmpty);
  });

  for (final url in [
    'javascript:alert(1)',
    'example.com',
    'https://user:pass@example.com',
    'https://example.com/a b'
  ]) {
    testWidgets('rejects unsafe link $url before adding', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      await _add(tester, url: url);
      expect(find.textContaining('https:// หรือ http://'), findsOneWidget);
      expect(find.text('บันทึกลิงก์'), findsOneWidget);
    });
  }

  testWidgets('initial offline load does not invent unpublished status',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark,
        home: LinkInBioScreen(loadSubscription: loadBioProSubscription,
            loadProfile: () async => throw const SocketException('offline'))));
    await tester.pumpAndSettle();
    expect(find.text('ยังไม่ได้เผยแพร่'), findsNothing);
    expect(find.text('ยังตรวจสถานะหน้าเว็บไม่ได้'), findsOneWidget);
    expect(find.textContaining('ตรวจสอบอินเทอร์เน็ต'), findsOneWidget);
  });
}
