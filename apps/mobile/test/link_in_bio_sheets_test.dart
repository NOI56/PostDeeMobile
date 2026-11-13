import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/models/link_in_bio_appearance.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_draft_store.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_platform_picker.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_screen.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_theme_picker.dart';
import 'package:postdee_mobile/features/shared/postdee_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'link_in_bio_test_navigation.dart';

const _store = SharedPreferencesLinkInBioDraftStore(ownerUserId: 'seller-a');
const _draft = LinkInBioDraft(
    storeName: 'ร้านมินา',
    slug: 'mina-shop',
    autoUpdateFromScheduledPosts: false,
    enabledLinkIds: {'shop'},
    customLinks: [
      LinkInBioCustomLink(
          id: 'shop', title: 'ร้าน Shopee', url: 'https://shopee.co.th/mina')
    ]);

Finder _key(String key) => find.byKey(ValueKey(key));

/// The open sheet uses the shared look: app surface and a drag handle.
void _expectStandardSheet(WidgetTester tester) {
  final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
  expect(sheet.showDragHandle, isTrue);
  expect(sheet.backgroundColor, AppTheme.glass);
}

Future<void> _mountScreen(WidgetTester tester) async {
  tester.view.physicalSize = const Size(393, 873);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!),
      home: LinkInBioScreen(
          loadSubscription: loadBioProSubscription,
          loadProfile: () async => null)));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'seller-a', idToken: 'token'));
  });
  tearDown(PostDeeAuthSessionStore.instance.clear);

  testWidgets('logo picker opens on the standard sheet and returns the choice',
      (tester) async {
    final results = <String?>[];
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                    onPressed: () async =>
                        results.add(await showBioPlatformPicker(context, 'auto')),
                    child: const Text('open'))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    _expectStandardSheet(tester);
    expect(
        find.widgetWithText(PostDeeSheetHeader, 'เลือกโลโก้'), findsOneWidget);

    await tester.tap(find.byTooltip('ปิด'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(results, [null]);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(_key('bio-platform-option-email'));
    await tester.pumpAndSettle();
    expect(results, [null, 'email']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('template preview opens on the standard sheet and closes',
      (tester) async {
    final results = <LinkInBioAppearance>[];
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!),
        home: Scaffold(
            body: SingleChildScrollView(
                child: BioThemePicker(
                    appearance: const LinkInBioAppearance(),
                    onChanged: results.add)))));
    await tester.pumpAndSettle();
    final tile = find.byType(BioTemplateSample).first;
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
    _expectStandardSheet(tester);
    expect(_key('link-in-bio-template-preview'), findsOneWidget);

    await tester.tap(_key('link-in-bio-template-preview-close'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(results, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('add-link sheet opens on the standard sheet and closes empty',
      (tester) async {
    await _mountScreen(tester);
    await tapBioControl(tester, 'link-in-bio-add');
    expect(_key('link-in-bio-link-sheet'), findsOneWidget);
    _expectStandardSheet(tester);

    await tester.tap(find.descendant(
        of: _key('link-in-bio-link-sheet'), matching: find.byTooltip('ปิด')));
    await tester.pumpAndSettle();
    expect(_key('link-in-bio-link-sheet'), findsNothing);
    expect(await _store.loadDraft(), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('decoration sheet opens on the standard sheet and closes',
      (tester) async {
    await _store.saveDraft(_draft);
    await _mountScreen(tester);
    await showBioStep(tester, 'theme');
    final decorate = _key('link-in-bio-decorate');
    await showBioControl(tester, decorate);
    await tester.tap(decorate);
    await tester.pumpAndSettle();
    expect(_key('link-in-bio-decoration-scroll'), findsOneWidget);
    _expectStandardSheet(tester);

    await tester.tap(find.byTooltip('ปิด').last);
    await tester.pumpAndSettle();
    expect(_key('link-in-bio-decoration-scroll'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
