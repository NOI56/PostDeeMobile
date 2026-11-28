import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_draft_store.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_success_mark.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'link_in_bio_test_navigation.dart';

const _published = 'เผยแพร่หน้าเว็บแล้ว คัดลอกลิงก์ส่งให้ลูกค้าได้';
const _markKey = ValueKey('link-in-bio-publish-success-mark');
final _mark = find.byKey(_markKey);

const _draft = LinkInBioDraft(
    storeName: 'ร้านมินา',
    slug: 'mina-shop',
    autoUpdateFromScheduledPosts: false,
    enabledLinkIds: {'shop'},
    customLinks: [
      LinkInBioCustomLink(
          id: 'shop', title: 'ร้านค้า', url: 'https://example.com/shop')
    ]);

LinkInBioProfileResult _profile() => LinkInBioProfileResult(
      storeName: 'ร้านมินา',
      slug: 'mina-shop',
      links: const [
        LinkInBioLinkResult(
            id: 'shop', title: 'ร้านค้า', url: 'https://example.com/shop')
      ],
      isPublished: true,
      publishedAt: DateTime.utc(2026, 10, 5),
      updatedAt: DateTime.utc(2026, 10, 5),
      publicPath: '/p/mina-shop',
      publicUrl: Uri.parse('https://api.example.com/p/mina-shop'),
    );

double _scale(WidgetTester tester) => tester
    .widget<Transform>(
        find.descendant(of: _mark, matching: find.byType(Transform)).first)
    .transform
    .entry(0, 0);

double _drawn(WidgetTester tester) => tester
    .widget<Align>(find.descendant(
        of: _mark,
        matching: find.byWidgetPredicate(
            (widget) =>
                    widget is Align &&
                    widget.alignment == Alignment.centerLeft &&
                    widget.widthFactor != null)))
    .widthFactor!;

Widget _app({
  required Future<LinkInBioProfileResult> Function() publish,
  Future<void> Function(String url)? copyLink,
  bool reduceMotion = false,
}) =>
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data:
            MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
      home: LinkInBioScreen(
        loadSubscription: loadBioProSubscription,
        loadProfile: () async => null,
        publishProfile: (
                {required storeName,
                required slug,
                required links,
                appearance}) =>
            publish(),
        copyLink: copyLink,
      ),
    );

/// Taps publish on the review step and pumps without moving the clock until
/// the result has reached the screen.
Future<void> _publish(WidgetTester tester) async {
  await showBioStep(tester, 'review');
  final button = find.byKey(const ValueKey('link-in-bio-publish'));
  await showBioControl(tester, button);
  await tester.tap(button);
  for (var i = 0; i < 40; i++) {
    await tester.pump();
    if (find.text(_published).evaluate().isNotEmpty ||
        find.textContaining('ยังไม่ทราบผล').evaluate().isNotEmpty ||
        find.textContaining('ชื่อ URL นี้มีคนใช้แล้ว').evaluate().isNotEmpty) {
      break;
    }
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'seller-a', idToken: 'token'));
    await const SharedPreferencesLinkInBioDraftStore(ownerUserId: 'seller-a')
        .saveDraft(_draft);
  });
  tearDown(PostDeeAuthSessionStore.instance.clear);

  testWidgets(
      'a confirmed publish leads its notice with the mark and keeps copy reachable',
      (tester) async {
    String? copied;
    await tester.pumpWidget(_app(
        publish: () async => _profile(),
        copyLink: (url) async => copied = url));
    await tester.pumpAndSettle();
    await _publish(tester);

    expect(find.text(_published), findsOneWidget);
    expect(_mark, findsOneWidget);
    expect(_scale(tester), lessThan(1));
    expect(tester.getSize(_mark), const Size.square(24));
    final rect = tester.getRect(_mark);
    // The mark and the message share one centred row.
    final text = tester.getRect(find.text(_published));
    expect(rect.right, lessThanOrEqualTo(text.left));
    expect(rect.center.dy, closeTo(text.center.dy, 1));

    await tester.pump(const Duration(milliseconds: 260));
    expect(_drawn(tester), greaterThan(0));
    expect(_drawn(tester), lessThan(1));
    expect(tester.getRect(_mark), rect);
    final copy = find.byKey(const ValueKey('link-in-bio-copy'));
    expect(copy.hitTestable(), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    expect(_scale(tester), 1);
    expect(_drawn(tester), 1);
    expect(tester.getRect(_mark), rect);
    expect(find.text(_published), findsOneWidget);

    // Copying replaces the notice with a plain line.
    await tester.tap(copy);
    await tester.pump();
    expect(copied, 'https://api.example.com/p/mina-shop');
    expect(find.text('คัดลอกลิงก์แล้ว วางในแชตหรือโปรไฟล์โซเชียลได้เลย'),
        findsOneWidget);
    expect(_mark, findsNothing);
    await tester.pumpAndSettle();
    expect(find.byType(PostDeeSuccessMark), findsNothing);
  });

  testWidgets('the mark leaves with the notice after four seconds',
      (tester) async {
    await tester.pumpWidget(_app(publish: () async => _profile()));
    await tester.pumpAndSettle();
    await _publish(tester);
    expect(_mark, findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(_mark, findsOneWidget);
    await tester.pump(const Duration(seconds: 1, milliseconds: 100));
    await tester.pump();
    expect(find.text(_published), findsNothing);
    expect(_mark, findsNothing);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('an uncertain publish shows no mark', (tester) async {
    await tester.pumpWidget(
        _app(publish: () async => throw TimeoutException('slow')));
    await tester.pumpAndSettle();
    await _publish(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('ยังไม่ทราบผล'), findsWidgets);
    expect(find.byType(PostDeeSuccessMark), findsNothing);
  });

  testWidgets('a second publish that stays unknown drops the earlier mark',
      (tester) async {
    var publishes = 0;
    await tester.pumpWidget(_app(publish: () async {
      if (++publishes == 1) return _profile();
      throw TimeoutException('slow');
    }));
    await tester.pumpAndSettle();
    await _publish(tester);
    expect(_mark, findsOneWidget);
    // The earlier success line may still be on screen, so wait for the
    // second result itself.
    await _publish(tester);
    for (var i = 0;
        i < 40 && find.textContaining('ยังไม่ทราบผล').evaluate().isEmpty;
        i++) {
      await tester.pump();
    }
    expect(publishes, 2);
    expect(find.textContaining('ยังไม่ทราบผล'), findsWidgets);
    expect(find.byType(PostDeeSuccessMark), findsNothing);
  });

  testWidgets('a refused publish shows no mark', (tester) async {
    await tester.pumpWidget(_app(
        publish: () async => throw const ApiException('taken',
            statusCode: 409, code: 'LINK_IN_BIO_SLUG_TAKEN')));
    await tester.pumpAndSettle();
    await _publish(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('ชื่อ URL นี้มีคนใช้แล้ว'), findsOneWidget);
    expect(find.byType(PostDeeSuccessMark), findsNothing);
  });

  testWidgets('a saved draft notice stays plain text', (tester) async {
    await tester.pumpWidget(_app(publish: () async => _profile()));
    await tester.pumpAndSettle();
    await tapBioControl(tester, 'link-in-bio-save-draft');
    expect(find.text('บันทึกร่างในเครื่องแล้ว ยังไม่ได้อัปเดตหน้าเว็บ'),
        findsOneWidget);
    expect(find.byType(PostDeeSuccessMark), findsNothing);
  });

  testWidgets('reduced motion shows the settled mark at once',
      (tester) async {
    await tester.pumpWidget(
        _app(publish: () async => _profile(), reduceMotion: true));
    await tester.pumpAndSettle();
    await _publish(tester);
    expect(_mark, findsOneWidget);
    expect(_scale(tester), 1);
    expect(_drawn(tester), 1);
  });
}
