import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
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

  testWidgets('a long hold says sign-in is still running, then offers a way on',
      (tester) async {
    final restoring = ValueNotifier<bool>(true);
    final overdue = ValueNotifier<bool>(false);
    var stops = 0;
    await tester.pumpWidget(MaterialApp(
      home: PostDeeSplashGate(
        minimumDuration: const Duration(milliseconds: 100),
        holdWhile: restoring,
        holdOverdue: overdue,
        onStopWaiting: () {
          stops++;
          restoring.value = false;
        },
        child: app,
      ),
    ));
    await tester.pump(const Duration(seconds: 4));
    expect(find.byKey(const ValueKey('postdee-splash-status')), findsNothing);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text('กำลังเข้าสู่ระบบ อินเทอร์เน็ตอาจช้า'), findsOneWidget);
    expect(find.byKey(const ValueKey('postdee-splash-action')), findsNothing);
    // The mark stays centred when the line appears.
    expect(tester.getCenter(find.byKey(const ValueKey('postdee-splash-mark'))),
        tester.getCenter(find.byType(PostDeeSplashScreen)));

    overdue.value = true;
    await tester.pump();
    expect(find.text('ยังเข้าสู่ระบบไม่เสร็จ รอต่อได้ หรือไปหน้าเข้าสู่ระบบ'),
        findsOneWidget);
    expect(find.text('signed-in shell'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('postdee-splash-action')));
    await tester.pumpAndSettle();
    expect(stops, 1);
    expect(find.byKey(const ValueKey('postdee-splash')), findsNothing);
    expect(find.text('signed-in shell'), findsOneWidget);
  });

  testWidgets('a restore that finishes during the notice opens the app',
      (tester) async {
    final restoring = ValueNotifier<bool>(true);
    await tester.pumpWidget(MaterialApp(
      home: PostDeeSplashGate(
        minimumDuration: const Duration(milliseconds: 100),
        holdWhile: restoring,
        holdOverdue: ValueNotifier<bool>(true),
        onStopWaiting: () {},
        child: app,
      ),
    ));
    await tester.pump(const Duration(seconds: 6));
    expect(find.byKey(const ValueKey('postdee-splash-action')), findsOneWidget);
    restoring.value = false;
    await tester.pumpAndSettle();
    expect(find.text('signed-in shell'), findsOneWidget);
  });

  testWidgets('English splash notice and the plain splash without a hold',
      (tester) async {
    final restoring = ValueNotifier<bool>(true);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: PostDeeSplashGate(
        minimumDuration: const Duration(milliseconds: 100),
        holdWhile: restoring,
        holdOverdue: ValueNotifier<bool>(true),
        onStopWaiting: () {},
        child: app,
      ),
    ));
    await tester.pump(const Duration(seconds: 6));
    expect(
        find.text(
            'Still signing in. You can keep waiting or go to the sign-in screen.'),
        findsOneWidget);
    expect(find.text('Go to sign-in'), findsOneWidget);
    restoring.value = false;
    await tester.pumpAndSettle();

    // Other waits (such as age confirmation) keep the plain splash.
    await tester.pumpWidget(const MaterialApp(home: PostDeeSplashScreen()));
    await tester.pump(const Duration(seconds: 10));
    expect(find.byKey(const ValueKey('postdee-splash-status')), findsNothing);
  });
}
