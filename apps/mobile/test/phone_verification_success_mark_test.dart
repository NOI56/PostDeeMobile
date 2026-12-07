import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/features/auth/phone_verification_screen.dart';
import 'package:postdee_mobile/features/auth/phone_verification_service.dart';

const _session = AuthSession(userId: 'account-a', idToken: 'token-a');
const _markKey = ValueKey('phone-verification-success-mark');
final _mark = find.byKey(_markKey);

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

Widget _app(PostDeeAuthSessionStore store, {bool reduceMotion = false}) =>
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data:
            MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
      home: PhoneVerificationScreen(
        sessionStore: store,
        sendCode: (_) async => const PhoneVerificationStartResult.codeSent(
            verificationId: 'verification-a'),
        confirmCode: ({required verificationId, required smsCode}) async =>
            _session,
      ),
    );

/// Requests a code, types it and confirms, then returns as soon as the done
/// step is on screen, before its mark settles.
Future<void> _verify(WidgetTester tester) async {
  await tester.enterText(
      find.byKey(const ValueKey('phone-verification-phone-field')),
      '+66812345678');
  await tester.tap(find.byKey(const ValueKey('phone-verification-send-code')));
  await tester.pumpAndSettle();
  expect(_mark, findsNothing);
  await tester.enterText(
      find.byKey(const ValueKey('phone-verification-code-field')), '123456');
  await tester
      .tap(find.byKey(const ValueKey('phone-verification-confirm-code')));
  for (var i = 0; i < 10 && _mark.evaluate().isEmpty; i++) {
    await tester.pump();
  }
  expect(find.text('ยืนยันเบอร์เรียบร้อย'), findsOneWidget);
}

void main() {
  testWidgets('the done step lands its mark once after a real verification',
      (tester) async {
    final store = PostDeeAuthSessionStore(initialSession: _session);
    await tester.pumpWidget(_app(store));
    await _verify(tester);
    expect(_mark, findsOneWidget);
    expect(tester.getSize(_mark), const Size.square(84));
    expect(_scale(tester), lessThan(1));
    expect(_drawn(tester), 0);
    final rect = tester.getRect(_mark);

    await tester.pump(const Duration(milliseconds: 260));
    expect(_drawn(tester), greaterThan(0));
    expect(_drawn(tester), lessThan(1));
    expect(tester.getRect(_mark), rect);

    await tester.pump(const Duration(seconds: 2));
    expect(_scale(tester), 1);
    expect(_drawn(tester), 1);
    expect(tester.getRect(_mark), rect);
    // The old static circle is gone; the step keeps its title and finish
    // button. Without a plan loader it names no welcome credits.
    expect(find.byIcon(Icons.check), findsNothing);
    expect(find.text('ยืนยันเบอร์เรียบร้อย'), findsOneWidget);
    expect(find.byKey(const ValueKey('phone-verification-welcome-result')),
        findsNothing);
    expect(find.text('เสร็จสิ้น'), findsOneWidget);

    // A rebuild of the same step does not replay it.
    await tester.pumpWidget(_app(store));
    expect(_scale(tester), 1);
    expect(_drawn(tester), 1);
  });

  testWidgets('reduced motion shows the settled mark at once', (tester) async {
    await tester.pumpWidget(_app(
        PostDeeAuthSessionStore(initialSession: _session),
        reduceMotion: true));
    await _verify(tester);
    expect(_mark, findsOneWidget);
    expect(_scale(tester), 1);
    expect(_drawn(tester), 1);
  });

  testWidgets('leaving mid-landing leaves nothing running', (tester) async {
    await tester
        .pumpWidget(_app(PostDeeAuthSessionStore(initialSession: _session)));
    await _verify(tester);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pump(const Duration(seconds: 31));
    expect(tester.takeException(), isNull);
  });
}
