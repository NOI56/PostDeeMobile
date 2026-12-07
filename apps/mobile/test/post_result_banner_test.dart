import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/notifications/firebase_push_messaging_gateway.dart';
import 'package:postdee_mobile/features/notifications/post_result_banner.dart';

// A post result that arrives while the app is open drops down from the top
// of the screen, like the phone's own notification would when the app is
// closed (owner request 2026-12-06: a quiet status on the post page is easy
// to miss after the member has moved on).

final _navigatorKey = GlobalKey<NavigatorState>();

Widget _app({bool disableAnimations = false}) {
  AppTheme.applyThemeMode(ThemeMode.light);
  return MediaQuery(
    data: MediaQueryData(
      size: const Size(412, 915),
      padding: const EdgeInsets.only(top: 24),
      viewPadding: const EdgeInsets.only(top: 24),
      disableAnimations: disableAnimations,
    ),
    child: MaterialApp(
      navigatorKey: _navigatorKey,
      theme: AppTheme.light,
      home: const Scaffold(body: SizedBox.expand()),
    ),
  );
}

void _phone(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(412, 915)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

OverlayState _overlay() => _navigatorKey.currentState!.overlay!;

PushNotificationMessage _result(String? outcome,
        {String? postId = 'post-1',
        String title = 'ส่งคลิปสำเร็จบางช่องทาง',
        String body = 'บางช่องทางส่งคลิปไม่สำเร็จ แตะเพื่อดูรายละเอียด'}) =>
    PushNotificationMessage(
      title: title,
      body: body,
      postId: postId,
      userId: 'owner',
      type: 'publish_result',
      outcome: outcome,
    );

final _banner = find.byKey(const ValueKey('post-result-banner'));

void main() {
  group('tone', () {
    for (final (outcome, tone) in [
      ('PUBLISHED', PostResultBannerTone.success),
      ('published', PostResultBannerTone.success),
      ('PARTIAL_PUBLISHED', PostResultBannerTone.partial),
      (' FAILED ', PostResultBannerTone.failed),
      (null, PostResultBannerTone.info),
      ('', PostResultBannerTone.info),
      ('SOMETHING_NEW', PostResultBannerTone.info),
    ]) {
      test('outcome "$outcome" reads as ${tone.name}', () {
        expect(postResultBannerToneFor(outcome), tone);
      });
    }
  });

  testWidgets('drops down at the top with the push text and its tone icon',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);

    presenter.showMessage(_overlay(), _result('PARTIAL_PUBLISHED'),
        onOpenPost: (_) {});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(_banner, findsOneWidget);
    expect(find.text('ส่งคลิปสำเร็จบางช่องทาง'), findsOneWidget);
    expect(find.text('บางช่องทางส่งคลิปไม่สำเร็จ แตะเพื่อดูรายละเอียด'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('post-result-banner-icon-partial')),
        findsOneWidget);
    final rect = tester.getRect(_banner);
    // Below the status bar, in the top part of the screen, inset from the
    // sides like a notification card.
    expect(rect.top, greaterThanOrEqualTo(24));
    expect(rect.bottom, lessThan(915 / 3));
    expect(rect.left, greaterThan(0));
    expect(rect.right, lessThan(412));
  });

  for (final (outcome, tone) in [
    ('PUBLISHED', 'success'),
    ('FAILED', 'failed'),
    (null, 'info'),
  ]) {
    testWidgets('a $outcome result uses the $tone look', (tester) async {
      _phone(tester);
      await tester.pumpWidget(_app());
      final presenter = PostResultBannerPresenter();
      addTearDown(presenter.dispose);

      presenter.showMessage(_overlay(), _result(outcome), onOpenPost: (_) {});
      await tester.pumpAndSettle();

      expect(find.byKey(ValueKey('post-result-banner-icon-$tone')),
          findsOneWidget);
    });
  }

  testWidgets('a tap opens that post and closes the banner', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);
    final opened = <String>[];

    presenter.showMessage(_overlay(), _result('FAILED', postId: ' post-9 '),
        onOpenPost: opened.add);
    await tester.pumpAndSettle();
    await tester.tap(_banner);
    await tester.pumpAndSettle();

    expect(opened, ['post-9']);
    expect(_banner, findsNothing);
    expect(presenter.isShowing, isFalse);
  });

  testWidgets('a result without a post only closes on a tap', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);
    final opened = <String>[];

    presenter.showMessage(_overlay(), _result('FAILED', postId: '  '),
        onOpenPost: opened.add);
    await tester.pumpAndSettle();
    await tester.tap(_banner);
    await tester.pumpAndSettle();

    expect(opened, isEmpty);
    expect(_banner, findsNothing);
  });

  testWidgets('leaves by itself after a few seconds', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);

    presenter.showMessage(_overlay(), _result('PUBLISHED'), onOpenPost: (_) {});
    await tester.pumpAndSettle();
    await tester.pump(postResultBannerVisibleFor - const Duration(seconds: 1));
    expect(_banner, findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(_banner, findsNothing);
    expect(presenter.isShowing, isFalse);
  });

  testWidgets('a swipe up puts it away', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);
    final opened = <String>[];

    presenter.showMessage(_overlay(), _result('PUBLISHED'),
        onOpenPost: opened.add);
    await tester.pumpAndSettle();
    await tester.fling(_banner, const Offset(0, -200), 1000);
    await tester.pumpAndSettle();

    expect(_banner, findsNothing);
    expect(presenter.isShowing, isFalse);
    expect(opened, isEmpty);
  });

  testWidgets('a newer result replaces the one on screen', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);

    presenter.showMessage(_overlay(), _result('FAILED', title: 'first'),
        onOpenPost: (_) {});
    await tester.pumpAndSettle();
    presenter.showMessage(_overlay(), _result('PUBLISHED', title: 'second'),
        onOpenPost: (_) {});
    await tester.pumpAndSettle();

    expect(_banner, findsOneWidget);
    expect(find.text('first'), findsNothing);
    expect(find.text('second'), findsOneWidget);
  });

  testWidgets('hide removes it at once (sign-out, account change)',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);

    presenter.showMessage(_overlay(), _result('FAILED'), onOpenPost: (_) {});
    await tester.pumpAndSettle();
    presenter.hide();
    await tester.pump();

    expect(_banner, findsNothing);
    expect(presenter.isShowing, isFalse);
  });

  testWidgets('stays above a page opened after it', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);

    presenter.showMessage(_overlay(), _result('FAILED'), onOpenPost: (_) {});
    await tester.pumpAndSettle();
    unawaited(_navigatorKey.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: SizedBox.expand()))));
    await tester.pumpAndSettle();

    expect(_banner.hitTestable(), findsOneWidget);
  });

  testWidgets('the rest of the screen stays touchable', (tester) async {
    _phone(tester);
    var taps = 0;
    AppTheme.applyThemeMode(ThemeMode.light);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: _navigatorKey,
      theme: AppTheme.light,
      home: Scaffold(
        body: Center(
          child: TextButton(
              onPressed: () => taps += 1, child: const Text('under')),
        ),
      ),
    ));
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);

    presenter.showMessage(_overlay(), _result('FAILED'), onOpenPost: (_) {});
    await tester.pumpAndSettle();
    await tester.tap(find.text('under'));

    expect(taps, 1);
    expect(_banner, findsOneWidget);
  });

  testWidgets('with animations off it appears without sliding',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app(disableAnimations: true));
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);

    presenter.showMessage(_overlay(), _result('PUBLISHED'), onOpenPost: (_) {});
    await tester.pump();
    await tester.pump();

    expect(tester.getRect(_banner).top, greaterThanOrEqualTo(24));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('is read out and offered as a button to screen readers',
      (tester) async {
    _phone(tester);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app());
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);

    presenter.showMessage(_overlay(), _result('FAILED'), onOpenPost: (_) {});
    await tester.pumpAndSettle();

    final node = tester.getSemantics(_banner);
    expect(node.flagsCollection.isLiveRegion, isTrue);
    expect(node.flagsCollection.isButton, isTrue);
    expect(node.getSemanticsData().label, contains('ส่งคลิปสำเร็จบางช่องทาง'));
    semantics.dispose();
  });
}
