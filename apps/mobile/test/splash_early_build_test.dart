import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/splash/postdee_splash_screen.dart';

// The app under the splash starts building (and loading its screens) as soon
// as the sign-in state is settled, while the splash still covers it. It stays
// inert until the reveal and is never built twice.

final _splash = find.byKey(const ValueKey('postdee-splash'));
final _action = find.text('Probe action');

class _Probe extends StatefulWidget {
  const _Probe({required this.log, this.focusNode, this.onPressed});

  final List<String> log;
  final FocusNode? focusNode;
  final VoidCallback? onPressed;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.log.add('init');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          TextButton(
            onPressed: widget.onPressed ?? () {},
            child: const Text('Probe action'),
          ),
          TextField(autofocus: true, focusNode: widget.focusNode),
        ],
      ),
    );
  }
}

// Multiplies every fade above [finder], so 0 means not drawn at all.
double _opacityOf(WidgetTester tester, Finder finder) {
  var opacity = 1.0;
  for (final element in find
      .ancestor(of: finder, matching: find.byType(FadeTransition))
      .evaluate()) {
    opacity *= (element.widget as FadeTransition).opacity.value;
  }
  for (final element in find
      .ancestor(of: finder, matching: find.byType(Opacity))
      .evaluate()) {
    opacity *= (element.widget as Opacity).opacity;
  }
  return opacity;
}

void main() {
  test('the default minimum is one second', () {
    expect(const PostDeeSplashGate(child: SizedBox()).minimumDuration,
        const Duration(milliseconds: 1000));
  });

  testWidgets('without a hold the app is built at once under the splash',
      (tester) async {
    final log = <String>[];
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: PostDeeSplashGate(
        child: _Probe(log: log, onPressed: () => taps++),
      ),
    ));

    expect(log, ['init']);
    expect(_splash.hitTestable(), findsOneWidget);
    expect(_action, findsOneWidget);
    expect(_action.hitTestable(), findsNothing);
    expect(_opacityOf(tester, _action), 0);
    expect(_opacityOf(tester, _splash), 1);

    await tester.pump(const Duration(milliseconds: 999));
    expect(_splash.hitTestable(), findsOneWidget);
    expect(_opacityOf(tester, _action), 0);
    await tester.tap(_action, warnIfMissed: false);
    expect(taps, 0);

    // The default minimum ends: the reveal starts and the app takes input.
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_splash, findsOneWidget);
    await tester.tap(_action);
    expect(taps, 1);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(_splash, findsNothing);
    expect(_opacityOf(tester, _action), 1);
    expect(log, ['init']);
  });

  testWidgets('the hidden app takes no taps, focus or screen reader',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final log = <String>[];
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: PostDeeSplashGate(
        minimumDuration: const Duration(milliseconds: 500),
        child: _Probe(
            log: log, focusNode: focusNode, onPressed: () => taps++),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(log, ['init']);
    await tester.tap(_action, warnIfMissed: false);
    expect(taps, 0);
    // The autofocus field never takes focus, so no keyboard opens.
    expect(focusNode.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(find.bySemanticsLabel('Probe action'), findsNothing);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(_splash, findsNothing);

    await tester.tap(_action);
    expect(taps, 1);
    expect(find.bySemanticsLabel('Probe action'), findsOneWidget);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(focusNode.hasFocus, isTrue);
    expect(log, ['init']);
    semantics.dispose();
  });

  testWidgets('a hold that ends early builds the app then, reveals at minimum',
      (tester) async {
    final restoring = ValueNotifier<bool>(true);
    final log = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: PostDeeSplashGate(
        holdWhile: restoring,
        child: _Probe(log: log),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    expect(log, isEmpty);
    expect(_action, findsNothing);

    restoring.value = false;
    await tester.pump();
    expect(log, ['init']);
    expect(_splash.hitTestable(), findsOneWidget);
    expect(_action.hitTestable(), findsNothing);
    expect(_opacityOf(tester, _action), 0);

    await tester.pump(const Duration(milliseconds: 500));
    expect(_opacityOf(tester, _action), 0);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(_splash, findsNothing);
    expect(_action.hitTestable(), findsOneWidget);
    expect(log, ['init']);
  });

  testWidgets('a hold that ends after the minimum builds and reveals then',
      (tester) async {
    final restoring = ValueNotifier<bool>(true);
    final log = <String>[];
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: PostDeeSplashGate(
        holdWhile: restoring,
        child: _Probe(log: log, onPressed: () => taps++),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 1500));
    expect(log, isEmpty);
    expect(_splash, findsOneWidget);

    restoring.value = false;
    await tester.pump();
    expect(log, ['init']);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(_action);
    expect(taps, 1);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(_splash, findsNothing);
    expect(log, ['init']);
  });

  testWidgets('a hold that returns after the app was built keeps the splash',
      (tester) async {
    final restoring = ValueNotifier<bool>(false);
    final log = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: PostDeeSplashGate(
        minimumDuration: const Duration(milliseconds: 300),
        holdWhile: restoring,
        child: _Probe(log: log),
      ),
    ));
    expect(log, ['init']);
    restoring.value = true;
    await tester.pump(const Duration(seconds: 2));
    expect(_splash.hitTestable(), findsOneWidget);
    expect(_opacityOf(tester, _action), 0);

    restoring.value = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(_splash, findsNothing);
    expect(log, ['init']);

    // Once the app is shown the splash never returns.
    restoring.value = true;
    await tester.pump(const Duration(seconds: 1));
    expect(_splash, findsNothing);
  });

  testWidgets('the splash keeps its system bars until the app is revealed',
      (tester) async {
    const sentinel = SystemUiOverlayStyle(
      statusBarColor: Color(0xFF123456),
      systemNavigationBarColor: Color(0xFF654321),
    );
    await tester.pumpWidget(const AnnotatedRegion<SystemUiOverlayStyle>(
      value: sentinel,
      child: SizedBox.expand(),
    ));
    await tester.pump();
    expect(SystemChrome.latestStyle?.systemNavigationBarColor,
        sentinel.systemNavigationBarColor);

    const appStyle = SystemUiOverlayStyle(
      statusBarColor: Color(0xFF0A0A0A),
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF101010),
      systemNavigationBarIconBrightness: Brightness.light,
    );
    await tester.pumpWidget(const MaterialApp(
      home: PostDeeSplashGate(
        minimumDuration: Duration(milliseconds: 500),
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: appStyle,
          child: SizedBox.expand(key: ValueKey('probe-app')),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.byKey(const ValueKey('probe-app')), findsOneWidget);
    var style = SystemChrome.latestStyle!;
    expect(style.systemNavigationBarColor, Colors.white);
    expect(style.systemNavigationBarIconBrightness, Brightness.dark);
    expect(style.statusBarIconBrightness, Brightness.dark);

    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(_splash, findsNothing);
    style = SystemChrome.latestStyle!;
    expect(style.systemNavigationBarColor, appStyle.systemNavigationBarColor);
    expect(style.statusBarIconBrightness, Brightness.light);
  });

  testWidgets('a screen the hidden app opens leaves no splash behind it',
      (tester) async {
    final log = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: PostDeeSplashGate(
        child: _Opener(log: log),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('notification target'), findsOneWidget);
    expect(find.byKey(const ValueKey('postdee-splash'), skipOffstage: false),
        findsOneWidget);

    // The minimum ends while the app is covered: no fade is left waiting.
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.byKey(const ValueKey('postdee-splash'), skipOffstage: false),
        findsNothing);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    expect(_splash, findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('app home').hitTestable(), findsOneWidget);
    expect(log, ['init']);
  });
}

class _Opener extends StatefulWidget {
  const _Opener({required this.log});

  final List<String> log;

  @override
  State<_Opener> createState() => _OpenerState();
}

class _OpenerState extends State<_Opener> {
  @override
  void initState() {
    super.initState();
    widget.log.add('init');
    // Like a tapped notification at cold start opening its post.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('notification target')),
      ));
    });
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: Text('app home')));
}
