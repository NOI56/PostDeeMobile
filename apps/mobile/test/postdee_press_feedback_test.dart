import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_motion.dart';
import 'package:postdee_mobile/features/shared/postdee_press_feedback.dart';

/// The shared press sink: one constant set, applied once per control.
///
/// [_themed] hosts use the real app theme, whose button themes sink
/// borderless buttons on their own and tell wrappers about disabled ones.
Widget _themed(Widget child, {bool reduceMotion = false}) => MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(disableAnimations: reduceMotion),
          child: Center(child: child),
        ),
      ),
    );

const _wrapperKey = ValueKey('postdee-press-transform');
const _contentKey = ValueKey('postdee-press-content-transform');

/// Every press transform on screen, wrapper and theme-level alike.
Iterable<Transform> _transforms(WidgetTester tester) => [
      ...tester.widgetList<Transform>(find.byKey(_wrapperKey)),
      ...tester.widgetList<Transform>(find.byKey(_contentKey)),
    ];

/// The product of every press transform: what the user actually sees.
double _visibleScale(WidgetTester tester) => _transforms(tester)
    .fold(1.0, (scale, transform) => scale * transform.transform.entry(0, 0));

double _scaleOf(WidgetTester tester, Key key) =>
    tester.widget<Transform>(find.byKey(key)).transform.entry(0, 0);

Future<TestGesture> _hold(WidgetTester tester, Finder target,
    {Duration duration = const Duration(milliseconds: 120)}) async {
  final gesture = await tester.startGesture(tester.getCenter(target));
  await tester.pump();
  await tester.pump(duration);
  return gesture;
}

void main() {
  setUp(() => AppTheme.applyThemeMode(ThemeMode.light));
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.light));

  test('press constants live next to the other motion tokens', () {
    expect(PostDeeMotion.pressScale, .97);
    expect(PostDeeMotion.pressDown, const Duration(milliseconds: 110));
    expect(PostDeeMotion.pressUp, const Duration(milliseconds: 160));
    expect(PostDeeMotion.press, Curves.easeOutCubic);
  });

  group('theme-level buttons', () {
    for (final entry in <String, Widget Function(VoidCallback?)>{
      'TextButton': (onPressed) =>
          TextButton(onPressed: onPressed, child: const Text('ดูทั้งหมด')),
      'TextButton.icon': (onPressed) => TextButton.icon(
          onPressed: onPressed,
          icon: const Icon(Icons.add),
          label: const Text('เพิ่ม')),
      'IconButton': (onPressed) => IconButton(
          onPressed: onPressed,
          tooltip: 'ปิด',
          icon: const Icon(Icons.close)),
    }.entries) {
      testWidgets('${entry.key} sinks with no wrapper at the call site',
          (tester) async {
        var taps = 0;
        await tester.pumpWidget(_themed(entry.value(() => taps++)));
        final button = find.byWidgetPredicate((w) => w is ButtonStyleButton);
        final bounds = tester.getRect(button);
        final gesture = await _hold(tester, button);
        expect(_scaleOf(tester, _contentKey), closeTo(.97, .001));
        expect(_visibleScale(tester), closeTo(.97, .001));
        expect(tester.getRect(button), bounds,
            reason: 'The sink is paint-only; layout is unchanged.');
        await gesture.up();
        await tester.pumpAndSettle();
        expect(taps, 1);
        expect(_visibleScale(tester), 1);
        expect(tester.binding.hasScheduledFrame, isFalse);
      });

      testWidgets('disabled ${entry.key} does not sink', (tester) async {
        await tester.pumpWidget(_themed(entry.value(null)));
        final gesture = await _hold(
            tester, find.byWidgetPredicate((w) => w is ButtonStyleButton));
        expect(_visibleScale(tester), 1);
        await gesture.up();
        await tester.pumpAndSettle();
      });
    }

    testWidgets('buttons the framework builds sink too', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    content: const Text('ลบไหม'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('ยกเลิก'),
                      ),
                    ],
                  ),
                ),
                child: const Text('เปิด'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('เปิด'));
      await tester.pumpAndSettle();
      final gesture = await _hold(tester, find.text('ยกเลิก'));
      expect(
          tester
              .widget<Transform>(find.descendant(
                  of: find.byType(AlertDialog), matching: find.byKey(_contentKey)))
              .transform
              .entry(0, 0),
          closeTo(.97, .001));
      await gesture.up();
      await tester.pumpAndSettle();

      // The app bar back button is an IconButton created by the framework.
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(MaterialPageRoute<void>(
          builder: (_) => Scaffold(appBar: AppBar(title: const Text('รายละเอียด')))));
      await tester.pumpAndSettle();
      final back = find.byType(BackButton);
      final backGesture = await _hold(tester, back);
      expect(
          tester
              .widget<Transform>(find.descendant(
                  of: back, matching: find.byKey(_contentKey)))
              .transform
              .entry(0, 0),
          closeTo(.97, .001));
      await backGesture.up();
      await tester.pumpAndSettle();
      expect(find.text('รายละเอียด'), findsNothing);
    });

    testWidgets('a filled button does not shrink its label inside the fill',
        (tester) async {
      await tester.pumpWidget(_themed(
          FilledButton(onPressed: () {}, child: const Text('โพสต์เลย'))));
      final gesture = await _hold(tester, find.byType(FilledButton));
      expect(_visibleScale(tester), 1,
          reason: 'Fill buttons sink as a whole through the wrapper only.');
      await gesture.up();
      await tester.pumpAndSettle();
    });
  });

  group('wrapper', () {
    testWidgets('a wrapped filled button sinks as a whole', (tester) async {
      var taps = 0;
      await tester.pumpWidget(_themed(PostDeePressFeedback(
          child: FilledButton(
              key: const ValueKey('post-now'),
              onPressed: () => taps++,
              child: const Text('โพสต์เลย')))));
      final button = find.byKey(const ValueKey('post-now'));
      final size = tester.getSize(button);
      final hitBounds = tester.getRect(find.byType(PostDeePressFeedback));
      final gesture = await _hold(tester, button);
      expect(_scaleOf(tester, _wrapperKey), closeTo(.97, .001));
      expect(tester.getSize(button), size, reason: 'Layout is unchanged.');
      expect(tester.getRect(find.byType(PostDeePressFeedback)), hitBounds,
          reason: 'The hit target keeps its full size while it sinks.');
      // Finders by type and key still reach the real button.
      expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(taps, 1);
    });

    for (final entry in <String, Widget Function()>{
      'FilledButton': () =>
          const FilledButton(onPressed: null, child: Text('โพสต์')),
      'FilledButton.icon': () => FilledButton.icon(
          onPressed: null, icon: const Icon(Icons.send), label: const Text('ส่ง')),
      'OutlinedButton': () =>
          const OutlinedButton(onPressed: null, child: Text('ยกเลิก')),
      'IconButton.filled': () =>
          IconButton.filled(onPressed: null, icon: const Icon(Icons.play_arrow)),
      'ChoiceChip': () => const ChoiceChip(
          label: Text('ทั้งหมด'), selected: false, onSelected: null),
      'InkWell': () => const InkWell(
          onTap: null, child: SizedBox(width: 120, height: 60)),
      'PopupMenuButton': () => PopupMenuButton<String>(
          enabled: false,
          itemBuilder: (_) => const [],
          child: const SizedBox(width: 120, height: 48)),
    }.entries) {
      testWidgets('a wrapped disabled ${entry.key} does not sink, no flag',
          (tester) async {
        await tester.pumpWidget(
            _themed(PostDeePressFeedback(child: entry.value())));
        final gesture =
            await _hold(tester, find.byType(PostDeePressFeedback));
        expect(_visibleScale(tester), 1);
        await gesture.up();
        await tester.pumpAndSettle();
      });
    }

    testWidgets('a disabled button deeper inside the wrapper does not sink',
        (tester) async {
      await tester.pumpWidget(_themed(PostDeePressFeedback(
          child: Padding(
              padding: const EdgeInsets.all(4),
              child: SizedBox(
                  width: 200,
                  child: FilledButton(
                      onPressed: null, child: const Text('ยืนยัน')))))));
      final gesture = await _hold(tester, find.byType(FilledButton));
      expect(_visibleScale(tester), 1,
          reason: 'The button tells its wrapper it is disabled.');
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('a button that becomes enabled sinks again', (tester) async {
      Widget host(bool enabled) => _themed(PostDeePressFeedback(
          child: FilledButton(
              onPressed: enabled ? () {} : null, child: const Text('ต่อไป'))));
      await tester.pumpWidget(host(false));
      var gesture = await _hold(tester, find.byType(FilledButton));
      expect(_visibleScale(tester), 1);
      await gesture.up();
      await tester.pumpAndSettle();
      await tester.pumpWidget(host(true));
      gesture = await _hold(tester, find.byType(FilledButton));
      expect(_visibleScale(tester), closeTo(.97, .001));
      await gesture.up();
      await tester.pumpAndSettle();
    });
  });

  group('never double', () {
    testWidgets('a wrapped themed TextButton sinks exactly once',
        (tester) async {
      await tester.pumpWidget(_themed(PostDeePressFeedback(
          child: TextButton(onPressed: () {}, child: const Text('ดูทั้งหมด')))));
      final gesture = await _hold(tester, find.byType(TextButton));
      expect(_visibleScale(tester), closeTo(.97, .001),
          reason: 'Not .97 x .97: the outermost feedback wins.');
      expect(_scaleOf(tester, _wrapperKey), closeTo(.97, .001));
      expect(_scaleOf(tester, _contentKey), 1);
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('nested wrappers sink once', (tester) async {
      await tester.pumpWidget(_themed(PostDeePressFeedback(
          key: const ValueKey('outer'),
          child: Padding(
              padding: const EdgeInsets.all(12),
              child: PostDeePressFeedback(
                  key: const ValueKey('inner'),
                  child: OutlinedButton(
                      onPressed: () {}, child: const Text('แก้ไข')))))));
      final gesture = await _hold(tester, find.byType(OutlinedButton));
      expect(_visibleScale(tester), closeTo(.97, .001));
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('a card with buttons inside sinks once as a card',
        (tester) async {
      await tester.pumpWidget(_themed(PostDeePressFeedback(
          child: Material(
              child: InkWell(
                  onTap: () {},
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Text('การ์ด'),
                        TextButton(onPressed: () {}, child: const Text('ลบ')),
                        IconButton(
                            onPressed: () {}, icon: const Icon(Icons.more_vert)),
                      ])))))));
      for (final target in [find.text('การ์ด'), find.text('ลบ'), find.byType(IconButton)]) {
        final gesture = await _hold(tester, target);
        expect(_visibleScale(tester), closeTo(.97, .001));
        await gesture.up();
        await tester.pumpAndSettle();
      }
    });
  });

  group('pointer timing', () {
    testWidgets('the press starts on the first frames after pointer down',
        (tester) async {
      await tester.pumpWidget(_themed(PostDeePressFeedback(
          child: FilledButton(onPressed: () {}, child: const Text('ส่ง')))));
      final gesture =
          await tester.startGesture(tester.getCenter(find.byType(FilledButton)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(_visibleScale(tester), lessThan(.995),
          reason: 'No tap delay: the sink follows the raw pointer.');
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('a quick tap still reaches the full dip before it rises',
        (tester) async {
      await tester.pumpWidget(_themed(PostDeePressFeedback(
          child: FilledButton(onPressed: () {}, child: const Text('ส่ง')))));
      final gesture =
          await tester.startGesture(tester.getCenter(find.byType(FilledButton)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      await gesture.up();
      var deepest = 1.0;
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 10));
        final scale = _visibleScale(tester);
        if (scale < deepest) deepest = scale;
      }
      expect(deepest, closeTo(.97, .002),
          reason: 'A tap shorter than the press-in still shows the dip.');
      await tester.pumpAndSettle();
      expect(_visibleScale(tester), 1);
    });

    for (final themed in [false, true]) {
      testWidgets(
          'dragging past touch slop lets go (${themed ? 'theme' : 'wrapper'})',
          (tester) async {
        await tester.pumpWidget(_themed(SizedBox(
          height: 400,
          child: ListView(children: [
            const SizedBox(height: 100),
            if (themed)
              TextButton(onPressed: () {}, child: const Text('ปุ่มในลิสต์'))
            else
              PostDeePressFeedback(
                  child: OutlinedButton(
                      onPressed: () {}, child: const Text('ปุ่มในลิสต์'))),
            const SizedBox(height: 800),
          ]),
        )));
        final gesture = await _hold(tester, find.text('ปุ่มในลิสต์'));
        expect(_visibleScale(tester), closeTo(.97, .001));
        await gesture.moveBy(const Offset(0, -8));
        await tester.pump(const Duration(milliseconds: 40));
        expect(_visibleScale(tester), closeTo(.97, .001),
            reason: 'Small finger movement inside slop keeps the press.');
        await gesture.moveBy(const Offset(0, -30));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(_visibleScale(tester), 1,
            reason: 'Scrolling with a finger on a button releases it.');
        await gesture.up();
        await tester.pumpAndSettle();
        expect(_visibleScale(tester), 1);
      });
    }
  });

  testWidgets('reduced motion keeps every press static', (tester) async {
    for (final child in <Widget>[
      TextButton(onPressed: () {}, child: const Text('ข้อความ')),
      PostDeePressFeedback(
          child: FilledButton(onPressed: () {}, child: const Text('ข้อความ'))),
    ]) {
      await tester.pumpWidget(_themed(child, reduceMotion: true));
      final gesture = await _hold(tester, find.text('ข้อความ'));
      expect(_visibleScale(tester), 1);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
  });

  testWidgets('semantics and focus of a themed button are unchanged',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(_themed(TextButton(
        focusNode: focus, onPressed: () {}, child: const Text('บันทึก'))));
    expect(
        tester.getSemantics(find.byType(TextButton)),
        matchesSemantics(
            label: 'บันทึก',
            isButton: true,
            isEnabled: true,
            hasEnabledState: true,
            isFocusable: true,
            hasFocusAction: true,
            hasTapAction: true));
    focus.requestFocus();
    await tester.pump();
    expect(focus.hasFocus, isTrue);
    semantics.dispose();
  });
}
