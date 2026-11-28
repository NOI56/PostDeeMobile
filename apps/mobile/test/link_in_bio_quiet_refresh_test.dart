import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/models/link_in_bio_appearance.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_draft_store.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_preview.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'link_in_bio_test_navigation.dart';

const _owner = 'quiet-refresh-owner';
const _premium = 'dimensional-clay-mint';
const _link = LinkInBioCustomLink(
    id: 'shop', title: 'สินค้า', url: 'https://example.com/shop');

class _Drafts implements LinkInBioDraftStore {
  _Drafts([this.value]);
  LinkInBioDraft? value;
  @override
  Future<LinkInBioDraft?> loadDraft() async => value;
  @override
  Future<void> saveDraft(LinkInBioDraft draft) async => value = draft;
}

LinkInBioDraft _draft(
        {String storeName = 'ร้านเดิม',
        LinkInBioAppearance appearance = const LinkInBioAppearance()}) =>
    LinkInBioDraft(
        storeName: storeName,
        slug: 'quiet-shop',
        autoUpdateFromScheduledPosts: false,
        customLinks: const [_link],
        enabledLinkIds: {'shop'},
        appearance: appearance);

LinkInBioProfileResult _profile(String storeName,
        {LinkInBioAppearance appearance = const LinkInBioAppearance()}) =>
    LinkInBioProfileResult(
        storeName: storeName,
        slug: 'quiet-shop',
        links: const [
          LinkInBioLinkResult(
              id: 'shop', title: 'สินค้า', url: 'https://example.com/shop')
        ],
        appearance: appearance,
        isPublished: true,
        updatedAt: DateTime.utc(2026, 11, 28),
        publicPath: '/p/quiet-shop',
        publicUrl: Uri.parse('https://example.com/p/quiet-shop'));

class _Fixture {
  _Fixture({LinkInBioDraft? draft}) : drafts = _Drafts(draft);
  final _Drafts drafts;
  final sessions = PostDeeAuthSessionStore(
      initialSession: const AuthSession(userId: _owner, idToken: 'fixture'));
  LinkInBioProfileResult? profile;
  Completer<LinkInBioProfileResult?>? profileGate;
  Object? profileError;
  int profileLoads = 0;
  bool member = true;
  Completer<SubscriptionStatusResult>? subscriptionGate;
  bool subscriptionFails = false;
  int subscriptionReads = 0;
  int publications = 0;
  Object? publishError;

  SubscriptionStatusResult subscription() => SubscriptionStatusResult(
      userId: _owner,
      plan: member ? 'PRO' : 'BASIC',
      status: 'ACTIVE',
      canUsePremiumProfileThemes: member,
      maxProfileLinks: 20,
      canSchedule: member,
      canUseAiCaptions: member,
      canUseAnalytics: false);

  Widget app({bool active = true}) => MaterialApp(
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!),
      home: LinkInBioScreen(
          isActive: active,
          sessionStore: sessions,
          draftStore: drafts,
          loadProfile: () async {
            profileLoads++;
            final gate = profileGate;
            if (gate != null) return gate.future;
            if (profileError != null) throw profileError!;
            return profile;
          },
          loadSubscription: () async {
            subscriptionReads++;
            final gate = subscriptionGate;
            if (gate != null) return gate.future;
            if (subscriptionFails) throw const SocketException('offline');
            return subscription();
          },
          protectDraftImages: (
              {required draftId, required keys, required mode}) async {},
          publishProfile: (
              {required storeName,
              required slug,
              required links,
              appearance}) async {
            publications++;
            if (publishError != null) throw publishError!;
            return _profile(storeName, appearance: appearance!);
          }));

  /// Leaves the Store link tab and comes back, as the shell's IndexedStack
  /// does, without recreating the screen state.
  Future<void> revisit(WidgetTester tester) async {
    await tester.pumpWidget(app(active: false));
    await tester.pump();
    await tester.pumpWidget(app());
    await tester.pump();
  }

  void dispose() => sessions.dispose();
}

Finder _key(String name) => find.byKey(ValueKey(name));

bool _reviewEnabled(WidgetTester tester) =>
    tester.widget<FilledButton>(_key('link-in-bio-review')).onPressed != null;

String _storeName(WidgetTester tester) => tester
    .widget<TextField>(_key('link-in-bio-store-name'))
    .controller!
    .text;

LinkInBioAppearance _preview(WidgetTester tester) => tester
    .widget<LinkInBioPreview>(find.byType(LinkInBioPreview).first)
    .appearance;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
      'a revisit keeps the editor usable and applies an unedited refresh',
      (tester) async {
    final fixture = _Fixture()..profile = _profile('ร้านเดิม');
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    expect(find.text('เผยแพร่แล้ว'), findsOneWidget);

    final gate = Completer<LinkInBioProfileResult?>();
    fixture.profileGate = gate;
    await fixture.revisit(tester);
    expect(fixture.profileLoads, 2);
    expect(find.text('กำลังตรวจสถานะ...'), findsNothing);
    expect(find.text('เผยแพร่แล้ว'), findsOneWidget);
    expect(_reviewEnabled(tester), isTrue);

    gate.complete(_profile('ร้านใหม่'));
    fixture.profileGate = null;
    await tester.pumpAndSettle();
    await showBioStep(tester, 'info');
    expect(_storeName(tester), 'ร้านใหม่');
  });

  testWidgets('an edit made during a quiet refresh survives its answer',
      (tester) async {
    final fixture = _Fixture()..profile = _profile('ร้านเดิม');
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();

    final gate = Completer<LinkInBioProfileResult?>();
    fixture.profileGate = gate;
    await fixture.revisit(tester);
    await showBioStep(tester, 'info');
    await tester.enterText(_key('link-in-bio-store-name'), 'ร้านที่แก้');
    await tester.pump();

    gate.complete(_profile('ร้านจากเซิร์ฟเวอร์'));
    fixture.profileGate = null;
    await tester.pumpAndSettle();
    expect(_storeName(tester), 'ร้านที่แก้');
    expect(fixture.drafts.value!.storeName, 'ร้านที่แก้');
  });

  testWidgets(
      'premium access stays on during a quiet refresh and locks on a downgrade',
      (tester) async {
    final fixture = _Fixture(
        draft: _draft(appearance: LinkInBioAppearance.forTemplate(_premium)));
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await showBioStep(tester, 'theme');
    expect(_preview(tester).templateId, _premium);

    final plan = Completer<SubscriptionStatusResult>();
    fixture.subscriptionGate = plan;
    await fixture.revisit(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_preview(tester).templateId, _premium);

    fixture.member = false;
    plan.complete(fixture.subscription());
    fixture.subscriptionGate = null;
    await tester.pumpAndSettle();
    expect(_preview(tester).templateId, isNull);
    expect(fixture.drafts.value!.appearance.templateId, _premium);
  });

  testWidgets('the first load still holds the editor until it answers',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    final gate = Completer<LinkInBioProfileResult?>();
    fixture.profileGate = gate;
    await tester.pumpWidget(fixture.app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('กำลังตรวจสถานะ...'), findsOneWidget);
    expect(_reviewEnabled(tester), isFalse);

    gate.complete(_profile('ร้านเดิม'));
    fixture.profileGate = null;
    await tester.pumpAndSettle();
    expect(_reviewEnabled(tester), isTrue);
  });

  testWidgets('a revisit after a failed load still holds the editor',
      (tester) async {
    final fixture = _Fixture()
      ..profileError = const SocketException('offline');
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    expect(find.text('ยังตรวจสถานะเว็บไซต์ไม่ได้'), findsOneWidget);

    fixture.profileError = null;
    final gate = Completer<LinkInBioProfileResult?>();
    fixture.profileGate = gate;
    await fixture.revisit(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('กำลังตรวจสถานะ...'), findsOneWidget);
    expect(_reviewEnabled(tester), isFalse);

    gate.complete(_profile('ร้านเดิม'));
    fixture.profileGate = null;
    await tester.pumpAndSettle();
    expect(find.text('เผยแพร่แล้ว'), findsOneWidget);
    expect(_reviewEnabled(tester), isTrue);
  });

  testWidgets('a revisit while publication is uncertain still holds the editor',
      (tester) async {
    final fixture = _Fixture(draft: _draft())..profile = null;
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    fixture.publishError = const SocketException('offline');
    await tapBioControl(tester, 'link-in-bio-publish');
    expect(find.text('ยังไม่ทราบผล กรุณาตรวจสถานะ'), findsOneWidget);
    await showBioStep(tester, 'links');

    final gate = Completer<LinkInBioProfileResult?>();
    fixture.profileGate = gate;
    await fixture.revisit(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_reviewEnabled(tester), isFalse);

    gate.complete(_profile('ร้านเดิม'));
    fixture.profileGate = null;
    await tester.pumpAndSettle();
    expect(find.text('เผยแพร่แล้ว'), findsOneWidget);
  });

  testWidgets('a failed quiet refresh keeps the content and controls usable',
      (tester) async {
    final fixture = _Fixture()..profile = _profile('ร้านเดิม');
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();

    fixture
      ..profileError = const SocketException('offline')
      ..subscriptionFails = true;
    await fixture.revisit(tester);
    await tester.pumpAndSettle();
    expect(fixture.profileLoads, 2);
    expect(find.text('เผยแพร่แล้ว'), findsOneWidget);
    expect(find.text('ยังตรวจสถานะเว็บไซต์ไม่ได้'), findsNothing);
    expect(find.textContaining('ตรวจสอบอินเทอร์เน็ต'), findsNothing);
    expect(find.textContaining('ยังตรวจสอบสิทธิ์ลิงก์ไม่ได้'), findsNothing);
    expect(_key('link-in-bio-retry'), findsNothing);
    expect(_reviewEnabled(tester), isTrue);

    // The screen still counts as loaded, so the next visit is quiet too.
    final gate = Completer<LinkInBioProfileResult?>();
    fixture
      ..profileError = null
      ..subscriptionFails = false
      ..profileGate = gate;
    await fixture.revisit(tester);
    expect(_reviewEnabled(tester), isTrue);
    gate.complete(_profile('ร้านเดิม'));
    fixture.profileGate = null;
    await tester.pumpAndSettle();
    await showBioStep(tester, 'info');
    expect(_storeName(tester), 'ร้านเดิม');
  });

  testWidgets(
      'publishing during a quiet refresh is not undone by its late answer',
      (tester) async {
    final fixture = _Fixture()..profile = _profile('ร้านเดิม');
    addTearDown(fixture.dispose);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await showBioStep(tester, 'info');
    await tester.enterText(_key('link-in-bio-store-name'), 'ร้านใหม่');
    await tester.pumpAndSettle();
    await showBioStep(tester, 'links');
    expect(find.text('มีการแก้ไขที่ยังไม่ได้เผยแพร่ เว็บไซต์ยังใช้ข้อมูลที่เผยแพร่ครั้งล่าสุด'),
        findsOneWidget);

    final gate = Completer<LinkInBioProfileResult?>();
    fixture.profileGate = gate;
    await fixture.revisit(tester);
    await tapBioControl(tester, 'link-in-bio-publish');
    expect(fixture.publications, 1);
    await showBioStep(tester, 'links');
    expect(find.text('มีการแก้ไขที่ยังไม่ได้เผยแพร่ เว็บไซต์ยังใช้ข้อมูลที่เผยแพร่ครั้งล่าสุด'),
        findsNothing);

    // The answer was read before the publish finished; it must not bring
    // the old published state back.
    gate.complete(_profile('ร้านเดิม'));
    fixture.profileGate = null;
    await tester.pumpAndSettle();
    expect(find.text('มีการแก้ไขที่ยังไม่ได้เผยแพร่ เว็บไซต์ยังใช้ข้อมูลที่เผยแพร่ครั้งล่าสุด'),
        findsNothing);
    expect(find.text('เผยแพร่แล้ว'), findsOneWidget);
    await showBioStep(tester, 'info');
    expect(_storeName(tester), 'ร้านใหม่');
  });
}
