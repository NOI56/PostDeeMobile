import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/motion/postdee_motion_tokens.dart';
import 'package:postdee_mobile/features/shared/postdee_rolling_count.dart';

const _key = ValueKey('rolling-count-text');

String _thai(int n) => 'เหลือ $n เครดิตโพสต์';

Widget _host(
  int value, {
  String Function(int)? text,
  bool reducedMotion = false,
  bool tickerEnabled = true,
  bool animate = true,
  double width = 300,
}) =>
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(disableAnimations: reducedMotion),
        child: TickerMode(
          enabled: tickerEnabled,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: Align(
                alignment: Alignment.topLeft,
                child: PostDeeRollingCount(
                  value: value,
                  text: text ?? _thai,
                  textKey: _key,
                  animate: animate,
                  style: const TextStyle(fontSize: 16, fontFamily: 'Anuphan'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

Opacity _textOpacity(WidgetTester tester) => tester.widget<Opacity>(
      find.descendant(
        of: find.byType(PostDeeRollingCount),
        matching: find.byType(Opacity),
      ),
    );

bool _rolling(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    find.descendant(
      of: find.byType(PostDeeRollingCount),
      matching: find.byType(CustomPaint),
    ),
  );
  return paint.foregroundPainter != null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final fonts = FontLoader('Anuphan')
      ..addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-SemiBold.ttf'));
    await fonts.load();
  });

  group('digit plan', () {
    test('only the digits that differ move, matched from the right', () {
      final plan = postDeeRollDigits(800, 799);
      expect(plan.wholeNumber, isFalse);
      expect(plan.changed, [0, 1, 2]);
      expect(plan.wentDown, isTrue);

      final one = postDeeRollDigits(406, 405);
      expect(one.wholeNumber, isFalse);
      expect(one.changed, [2]);
      expect(one.wentDown, isTrue);

      final up = postDeeRollDigits(405, 415);
      expect(up.changed, [1]);
      expect(up.wentDown, isFalse);
    });

    test('a different count of digits rolls the whole number', () {
      expect(postDeeRollDigits(1000, 999).wholeNumber, isTrue);
      expect(postDeeRollDigits(9, 10).wholeNumber, isTrue);
      expect(postDeeRollDigits(9, 10).wentDown, isFalse);
    });

    test('the number is found only once and only as a whole number', () {
      expect(postDeeFindNumber('เหลือ 800 เครดิตโพสต์', 800), 6);
      expect(postDeeFindNumber('เหลือ 1 จาก 120', 1), 6);
      expect(postDeeFindNumber('เหลือ 12 จาก 12', 12), -1);
      expect(postDeeFindNumber('ไม่มีตัวเลข', 3), -1);
      expect(postDeeFindNumber('ยอด 1,000', 1000), -1);
    });
  });

  testWidgets('does not move on first build', (tester) async {
    await tester.pumpWidget(_host(800));
    expect(find.text(_thai(800)), findsOneWidget);
    expect(_rolling(tester), isFalse);
    expect(_textOpacity(tester).opacity, 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a change rolls once with the final text in the tree',
      (tester) async {
    await tester.pumpWidget(_host(800));
    await tester.pumpWidget(_host(799));

    // The first frame after the change already holds only the new sentence.
    expect(find.text(_thai(799)), findsOneWidget);
    expect(find.text(_thai(800)), findsNothing);
    expect(_rolling(tester), isTrue);
    expect(_textOpacity(tester).opacity, 0);
    expect(tester.binding.hasScheduledFrame, isTrue);

    await tester.pump(PostDeeMotion.countRoll ~/ 2);
    expect(find.text(_thai(799)), findsOneWidget);
    expect(find.text(_thai(800)), findsNothing);
    expect(_rolling(tester), isTrue);

    await tester.pump(PostDeeMotion.countRoll);
    await tester.pump();
    expect(_rolling(tester), isFalse);
    expect(_textOpacity(tester).opacity, 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a rebuild with the same value does nothing', (tester) async {
    await tester.pumpWidget(_host(800));
    await tester.pumpWidget(_host(800));
    expect(_rolling(tester), isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);

    // New words for the same number (a language change) do not roll either.
    await tester.pumpWidget(_host(800, text: (n) => '$n post units left'));
    expect(find.text('800 post units left'), findsOneWidget);
    expect(_rolling(tester), isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  for (final (from, to) in const [(800, 799), (1000, 999), (9, 10), (406, 405)]) {
    testWidgets('size stays the final size while $from rolls to $to',
        (tester) async {
      await tester.pumpWidget(_host(from));
      await tester.pumpWidget(_host(to));
      final first = tester.getRect(find.byType(PostDeeRollingCount));
      expect(first.size, tester.getSize(find.byKey(_key)));
      await tester.pump(PostDeeMotion.countRoll ~/ 2);
      final middle = tester.getRect(find.byType(PostDeeRollingCount));
      await tester.pump(PostDeeMotion.countRoll);
      await tester.pump();
      final settled = tester.getRect(find.byType(PostDeeRollingCount));
      expect(middle, first);
      expect(settled, first);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('reduced motion, a muted ticker and animate: false jump',
      (tester) async {
    for (final host in [
      (int v) => _host(v, reducedMotion: true),
      (int v) => _host(v, tickerEnabled: false),
      (int v) => _host(v, animate: false),
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(host(800));
      await tester.pumpWidget(host(799));
      expect(find.text(_thai(799)), findsOneWidget);
      expect(_rolling(tester), isFalse);
      expect(_textOpacity(tester).opacity, 1);
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
  });

  testWidgets('reduced motion arriving mid-roll stops it', (tester) async {
    await tester.pumpWidget(_host(800));
    await tester.pumpWidget(_host(799));
    await tester.pump(const Duration(milliseconds: 60));
    expect(_rolling(tester), isTrue);
    await tester.pumpWidget(_host(799, reducedMotion: true));
    expect(_rolling(tester), isFalse);
    expect(find.text(_thai(799)), findsOneWidget);
    // The frame the running roll had already asked for is the last one.
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('screen readers hear only the final sentence during a roll',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_host(800));
    await tester.pumpWidget(_host(799));
    await tester.pump(const Duration(milliseconds: 90));
    expect(find.bySemanticsLabel(_thai(799)), findsOneWidget);
    expect(find.bySemanticsLabel(_thai(800)), findsNothing);
    await tester.pump(PostDeeMotion.countRoll);
    expect(find.bySemanticsLabel(_thai(799)), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a change mid-roll restarts from the previous target',
      (tester) async {
    await tester.pumpWidget(_host(800));
    await tester.pumpWidget(_host(799));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpWidget(_host(798));
    expect(find.text(_thai(798)), findsOneWidget);
    expect(find.text(_thai(799)), findsNothing);
    expect(_rolling(tester), isTrue);

    // The new roll runs its full length from the restart.
    await tester.pump(PostDeeMotion.countRoll - const Duration(milliseconds: 20));
    expect(_rolling(tester), isTrue);
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pump();
    expect(_rolling(tester), isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('removal mid-roll leaves nothing running', (tester) async {
    await tester.pumpWidget(_host(800));
    await tester.pumpWidget(_host(799));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a sentence without findable digits swaps plainly',
      (tester) async {
    String words(int n) => n > 5 ? 'มีเครดิต' : 'ใกล้หมด';
    await tester.pumpWidget(_host(8, text: words));
    await tester.pumpWidget(_host(4, text: words));
    expect(find.text('ใกล้หมด'), findsOneWidget);
    expect(_rolling(tester), isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);

    // The same digits twice in one sentence cannot be placed either.
    String twice(int n) => 'เหลือ $n จาก $n';
    await tester.pumpWidget(_host(12, text: twice));
    await tester.pumpWidget(_host(11, text: twice));
    expect(_rolling(tester), isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('the style carries tabular figures', (tester) async {
    await tester.pumpWidget(_host(800));
    final text = tester.widget<Text>(find.byKey(_key));
    expect(text.style?.fontFeatures, contains(const FontFeature.tabularFigures()));
    expect(text.style?.fontSize, 16);
  });
}
