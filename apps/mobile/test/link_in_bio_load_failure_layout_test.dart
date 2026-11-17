import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_draft_store.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'link_in_bio_test_navigation.dart';

const _owner = 'load-failure-owner';
const _profileFailure = 'โหลดสถานะหน้าโปรไฟล์ไม่สำเร็จ กรุณาลองใหม่';
const _allowanceFailure =
    'ยังตรวจสอบสิทธิ์ลิงก์ไม่ได้ กรุณาลองใหม่ คุณยังแก้ไขฉบับร่างเดิมได้';

class _DraftStore implements LinkInBioDraftStore {
  LinkInBioDraft draft = const LinkInBioDraft(
    storeName: 'ร้านทดสอบ',
    slug: 'failure-shop',
    autoUpdateFromScheduledPosts: false,
    enabledLinkIds: {'link-0'},
    customLinks: [
      LinkInBioCustomLink(
          id: 'link-0', title: 'ลิงก์เดิม', url: 'https://example.com/0')
    ],
  );
  @override
  Future<LinkInBioDraft?> loadDraft() async => draft;
  @override
  Future<void> saveDraft(LinkInBioDraft value) async => draft = value;
}

SubscriptionStatusResult _subscription() => SubscriptionStatusResult(
    userId: _owner,
    plan: 'BASIC',
    status: 'ACTIVE',
    canSchedule: false,
    canUseAiCaptions: false,
    canUseAnalytics: false);

Future<void> _mount(
  WidgetTester tester, {
  required Future<LinkInBioProfileResult?> Function() loadProfile,
  required Future<SubscriptionStatusResult> Function() loadSubscription,
  Size size = const Size(393, 1200),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(textScale)),
        child: child!),
    home: LinkInBioScreen(
        draftStore: _DraftStore(),
        loadProfile: loadProfile,
        loadSubscription: loadSubscription,
        protectDraftImages: (
            {required draftId, required keys, required mode}) async {},
        publishProfile: (
                {required storeName,
                required slug,
                required links,
                appearance}) async =>
            throw StateError('Unexpected publication')),
  ));
  await tester.pumpAndSettle();
}

/// Distinct line tops of a rendered text: one entry means one line.
Set<double> _lineTops(WidgetTester tester, Finder text) {
  final paragraph = tester.renderObject<RenderParagraph>(text);
  final length = paragraph.text.toPlainText().length;
  return paragraph
      .getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: length),
          boxHeightStyle: ui.BoxHeightStyle.max)
      .map((box) => box.top)
      .toSet();
}

void main() {
  setUpAll(() async {
    final fonts = FontLoader('Anuphan');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      fonts
          .addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
    }
    await fonts.load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: _owner, idToken: 'fixture-token'));
  });
  tearDown(PostDeeAuthSessionStore.instance.clear);

  testWidgets(
      'profile and allowance failures share one explanation per subject and '
      'one retry that reloads both', (tester) async {
    var profileReads = 0;
    var allowanceReads = 0;
    await _mount(tester, loadProfile: () async {
      profileReads++;
      throw StateError('profile unavailable');
    }, loadSubscription: () async {
      allowanceReads++;
      throw StateError('allowance unavailable');
    });

    // The compact status line already says the status could not be checked.
    expect(find.text('ยังตรวจสถานะเว็บไซต์ไม่ได้'), findsOneWidget);
    expect(find.text(_profileFailure), findsNothing);
    // The links section keeps its own sentence (drafts stay editable) ...
    expect(find.text(_allowanceFailure), findsOneWidget);
    // ... but only one retry is offered while the status retry is on screen.
    expect(find.byKey(const ValueKey('link-in-bio-retry')), findsOneWidget);
    expect(find.byKey(const ValueKey('link-in-bio-retry-subscription')),
        findsNothing);
    expect(find.text('ลองตรวจสอบสิทธิ์อีกครั้ง'), findsNothing);

    final profileBefore = profileReads;
    final allowanceBefore = allowanceReads;
    await tapBioControl(tester, 'link-in-bio-retry');
    expect(profileReads, profileBefore + 1);
    expect(allowanceReads, greaterThan(allowanceBefore));
    expect(find.byKey(const ValueKey('link-in-bio-retry')), findsOneWidget);
    expect(find.text(_profileFailure), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an allowance failure alone keeps its own retry button',
      (tester) async {
    var fails = true;
    await _mount(tester, loadProfile: () async => null,
        loadSubscription: () async {
      if (fails) throw StateError('allowance unavailable');
      return _subscription();
    });

    expect(find.byKey(const ValueKey('link-in-bio-retry')), findsNothing);
    expect(find.text(_allowanceFailure), findsOneWidget);
    expect(find.byKey(const ValueKey('link-in-bio-retry-subscription')),
        findsOneWidget);
    fails = false;
    await tapBioControl(tester, 'link-in-bio-retry-subscription');
    expect(find.byKey(const ValueKey('link-in-bio-retry-subscription')),
        findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'bottom bar keeps both labels on one line at 320 dp with large text',
      (tester) async {
    await _mount(tester,
        loadProfile: () async => null,
        loadSubscription: () async => _subscription(),
        size: const Size(320, 640),
        textScale: 1.3);
    expect(tester.takeException(), isNull);

    final save = find.byKey(const ValueKey('link-in-bio-save'));
    final review = find.byKey(const ValueKey('link-in-bio-review'));
    final saveLabel = find.descendant(of: save, matching: find.text('บันทึกร่าง'));
    final reviewLabel =
        find.descendant(of: review, matching: find.text('ตรวจและเผยแพร่'));
    expect(saveLabel, findsOneWidget);
    expect(reviewLabel, findsOneWidget);
    expect(_lineTops(tester, saveLabel), hasLength(1));
    expect(_lineTops(tester, reviewLabel), hasLength(1),
        reason: 'the primary label must not wrap at 320 dp / 1.3x');
    // Same row, same height.
    expect(tester.getRect(save).top, tester.getRect(review).top);
    expect(tester.getRect(save).height, tester.getRect(review).height);

    // The review step reuses the bar with equal halves, so its secondary
    // label keeps the room it had.
    await showBioStep(tester, 'review');
    final back = find.byKey(const ValueKey('link-in-bio-back-to-links'));
    final publish = find.byKey(const ValueKey('link-in-bio-publish'));
    final backLabel =
        find.descendant(of: back, matching: find.text('กลับไปที่ลิงก์'));
    expect(_lineTops(tester, backLabel), hasLength(1));
    expect(tester.getRect(back).width,
        closeTo(tester.getRect(publish).width, 0.1));
    expect(tester.takeException(), isNull);
  });
}
