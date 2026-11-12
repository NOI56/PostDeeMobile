import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/splash/postdee_splash_screen.dart';

void main() {
  const app = Text('signed-in shell');

  testWidgets('splash waits for a saved sign-in instead of showing login',
      (tester) async {
    final restoring = ValueNotifier<bool>(true);
    await tester.pumpWidget(MaterialApp(
      home: PostDeeSplashGate(
        minimumDuration: const Duration(milliseconds: 100),
        holdWhile: restoring,
        child: app,
      ),
    ));
    await tester.pump(const Duration(seconds: 5));
    expect(find.byKey(const ValueKey('postdee-splash')), findsOneWidget);
    expect(find.text('signed-in shell'), findsNothing);

    restoring.value = false;
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('postdee-splash')), findsNothing);
    expect(find.text('signed-in shell'), findsOneWidget);
  });

  testWidgets('splash keeps its minimum time when the restore ends early',
      (tester) async {
    final restoring = ValueNotifier<bool>(true);
    await tester.pumpWidget(MaterialApp(
      home: PostDeeSplashGate(
        minimumDuration: const Duration(seconds: 2),
        holdWhile: restoring,
        child: app,
      ),
    ));
    restoring.value = false;
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('postdee-splash')), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('signed-in shell'), findsOneWidget);
  });

  testWidgets('without a pending restore the splash behaves as before',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: PostDeeSplashGate(
        minimumDuration: Duration(milliseconds: 300),
        child: app,
      ),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('signed-in shell'), findsOneWidget);
  });
}
