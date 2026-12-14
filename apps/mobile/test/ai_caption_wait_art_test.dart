import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_clip_art.dart';
import 'package:postdee_mobile/features/uploader/ai_caption_wait_art.dart';

const _lineHeight = 21.0;
const _width = 300.0;

Widget _host(Widget? art, {bool reduced = false}) => MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: child!,
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: _width, child: art ?? const SizedBox()),
        ),
      ),
    );

Widget _art(AiCaptionWaitStage stage, {bool animate = true}) =>
    AiCaptionWaitArt(stage: stage, lineHeight: _lineHeight, animate: animate);

Future<void> _mount(WidgetTester tester, AiCaptionWaitStage stage,
    {bool animate = true, bool reduced = false}) async {
  await tester.pumpWidget(_host(_art(stage, animate: animate), reduced: reduced));
  // The loop's clock starts at this frame.
  await tester.pump();
}

AiCaptionWaitFrame _frame(WidgetTester tester) => (tester
        .widget<CustomPaint>(find.byKey(AiCaptionWaitArt.linesKey))
        .painter! as AiCaptionWaitPainter)
    .frame;

Finder get _clip => find.byKey(AiCaptionWaitArt.clipKey);

double _played(WidgetTester tester) =>
    tester.widget<PostDeeArtClip>(_clip).played;

const _ms = Duration(milliseconds: 1);

void main() {
  setUp(() => AppTheme.applyThemeMode(ThemeMode.light));

  testWidgets('preparing shows the clip, no lines, and loops its scrubber',
      (tester) async {
    await _mount(tester, AiCaptionWaitStage.preparing);
    await tester.pump(const Duration(milliseconds: 250));
    expect(_clip, findsOneWidget);
    expect(_frame(tester).lines, everyElement(0));
    expect(_frame(tester).showsCaret, isFalse);

    // Elapsed: 250 ms. Half way through the first fill.
    final fillStart = AiCaptionWaitArt.fillStart;
    final fill = AiCaptionWaitArt.fillDuration;
    await tester.pump(fillStart + fill ~/ 2 - _ms * 250);
    expect(_played(tester), closeTo(0.5, 0.05));

    // Held full just after the fill.
    await tester.pump(fill ~/ 2 + _ms * 100);
    expect(_played(tester), 1);
    expect(_frame(tester).playScale, 1, reason: 'The play mark popped once');

    // Then it runs back to empty and fills again.
    final cycle = AiCaptionWaitArt.preparingCycle;
    await tester.pump(cycle - fill - _ms * 100);
    expect(_played(tester), lessThan(0.05));
    await tester.pump(fill ~/ 2);
    expect(_played(tester), closeTo(0.5, 0.05));
    expect(_frame(tester).lines, everyElement(0));
    expect(tester.binding.hasScheduledFrame, isTrue);
  });

  testWidgets(
      'writing writes the lines in order with the caret on the line being '
      'written, sweeps once, then starts again', (tester) async {
    await _mount(tester, AiCaptionWaitStage.writing);
    expect(_clip, findsNothing,
        reason: 'Starting in writing has no clip to let go');
    final exit = AiCaptionWaitArt.clipExit;
    final starts = AiCaptionWaitArt.lineStarts;

    await tester.pump(exit + _ms * 100);
    var frame = _frame(tester);
    expect(frame.lines[0], greaterThan(0));
    expect(frame.lines.skip(1), everyElement(0));
    expect(frame.caretLine, 0);

    await tester.pump(starts[1] - _ms * 100 + _ms * 50);
    frame = _frame(tester);
    expect(frame.lines[0], greaterThan(0.9));
    expect(frame.lines[1], greaterThan(0));
    expect(frame.lines.skip(2), everyElement(0));
    expect(frame.caretLine, 1, reason: 'Only the line being written');

    await tester.pump(starts[3] - starts[1]);
    frame = _frame(tester);
    expect(frame.lines[3], greaterThan(0));
    expect(frame.caretLine, 3);

    // All four written: the caret goes and one shimmer crosses the lines.
    final written = AiCaptionWaitArt.linesWritten;
    await tester.pump(written - starts[3] + _ms * 150);
    frame = _frame(tester);
    expect(frame.lines, everyElement(1));
    expect(frame.showsCaret, isFalse);
    expect(frame.caretLine, isNull);
    expect(frame.shimmer, isNotNull);
    final firstSweep = frame.shimmer!;
    await tester.pump(const Duration(milliseconds: 300));
    expect(_frame(tester).shimmer, greaterThan(firstSweep));

    // The lines dim, then the loop writes again from the first line.
    final cycle = AiCaptionWaitArt.writingCycle;
    await tester.pump(cycle - written - _ms * 450 - _ms * 100);
    frame = _frame(tester);
    expect(frame.shimmer, isNull);
    expect(frame.barOpacity, lessThan(1));
    expect(frame.barOpacity, greaterThanOrEqualTo(0.4));
    await tester.pump(const Duration(milliseconds: 150));
    frame = _frame(tester);
    expect(frame.barOpacity, 1);
    expect(frame.lines[0], greaterThan(0));
    expect(frame.lines[0], lessThan(1));
    expect(frame.lines.skip(1), everyElement(0));
    expect(frame.caretLine, 0);
  });

  testWidgets('switching from preparing to writing lets the clip go',
      (tester) async {
    await _mount(tester, AiCaptionWaitStage.preparing);
    await tester.pump(const Duration(milliseconds: 600));
    expect(_clip, findsOneWidget);

    await tester.pumpWidget(_host(_art(AiCaptionWaitStage.writing)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 75));
    expect(_clip, findsOneWidget, reason: 'The clip shrinks and fades out');
    expect(_frame(tester).clipScale, lessThan(1));
    expect(_frame(tester).clipOpacity, lessThan(1));

    await tester.pump(AiCaptionWaitArt.clipExit);
    expect(_clip, findsNothing);
    await tester.pump(const Duration(milliseconds: 100));
    expect(_frame(tester).lines[0], greaterThan(0));
  });

  for (final stage in AiCaptionWaitStage.values) {
    testWidgets('${stage.name} without motion shows four still lines',
        (tester) async {
      await _mount(tester, stage, reduced: true);
      expect(_frame(tester), AiCaptionWaitFrame.still);
      expect(_frame(tester).lines, everyElement(1));
      expect(_clip, findsNothing);
      expect(_frame(tester).showsCaret, isFalse);
      expect(_frame(tester).shimmer, isNull);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pump(const Duration(seconds: 2));
      expect(_frame(tester), AiCaptionWaitFrame.still);
    });
  }

  testWidgets('the size never changes across either loop', (tester) async {
    const expected = Size(_width, 84);
    expect(AiCaptionWaitArt.heightFor(_lineHeight), expected.height);
    await _mount(tester, AiCaptionWaitStage.preparing);
    final art = find.byType(AiCaptionWaitArt);
    for (var i = 0; i < 40; i++) {
      expect(tester.getSize(art), expected);
      await tester.pump(const Duration(milliseconds: 90));
    }
    await tester.pumpWidget(_host(_art(AiCaptionWaitStage.writing)));
    for (var i = 0; i < 80; i++) {
      expect(tester.getSize(art), expected);
      await tester.pump(const Duration(milliseconds: 90));
    }
    await tester.pumpWidget(
        _host(_art(AiCaptionWaitStage.writing, animate: false)));
    expect(tester.getSize(art), expected);
  });

  testWidgets('screen readers find nothing in the art', (tester) async {
    final semantics = tester.ensureSemantics();
    List<String> tree() {
      final nodes = <String>[];
      void visit(SemanticsNode node) {
        final data = node.getSemanticsData();
        nodes.add('${data.label}|${data.value}|${data.hint}|${data.actions}');
        node.visitChildren((child) {
          visit(child);
          return true;
        });
      }

      visit(tester.binding.renderViews.first.owner!.semanticsOwner!
          .rootSemanticsNode!);
      return nodes;
    }

    await tester.pumpWidget(_host(null));
    final without = tree();
    for (final stage in AiCaptionWaitStage.values) {
      await _mount(tester, stage);
      await tester.pump(const Duration(milliseconds: 600));
      expect(tree(), without);
    }
    semantics.dispose();
  });

  testWidgets('no ticker or frame survives disposal', (tester) async {
    await _mount(tester, AiCaptionWaitStage.writing);
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpWidget(_host(null));
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('it stops ticking while animate is false and starts again',
      (tester) async {
    await _mount(tester, AiCaptionWaitStage.preparing);
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.binding.hasScheduledFrame, isTrue);

    await tester.pumpWidget(
        _host(_art(AiCaptionWaitStage.preparing, animate: false)));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.binding.transientCallbackCount, 0);
    expect(_frame(tester), AiCaptionWaitFrame.still);
    expect(_clip, findsNothing);

    await tester.pumpWidget(_host(_art(AiCaptionWaitStage.preparing)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(_clip, findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isTrue);
  });

  test('the timeline matches the approved sample', () {
    expect(AiCaptionWaitArt.lineWidths, [0.92, 1.0, 0.78, 0.46]);
    expect(AiCaptionWaitArt.lineStarts.map((d) => d.inMilliseconds),
        [0, 442, 884, 1326]);
    expect(AiCaptionWaitArt.linesWritten.inMilliseconds, 1846);
    expect(AiCaptionWaitArt.writingCycle.inMilliseconds, 3046);
    expect(AiCaptionWaitArt.preparingCycle.inMilliseconds, 1750);
    final caret = AiCaptionWaitPainter.caretRect(
        AiCaptionWaitArt.frameAt(
            AiCaptionWaitStage.writing, const Duration(milliseconds: 400)),
        _width,
        _lineHeight)!;
    expect(caret.width, 2);
    expect(caret.height, 16);
    final line = AiCaptionWaitPainter.lineRect(
        AiCaptionWaitFrame.still, 1, _width, _lineHeight)!;
    expect(line.height, 10);
    expect(line.top, _lineHeight + (_lineHeight - 10) / 2);
    expect(line.width, _width);
  });

  group('a field with fewer text rows', () {
    Widget threeRows(AiCaptionWaitStage stage, {Duration delay = Duration.zero}) =>
        AiCaptionWaitArt(
            stage: stage, lineHeight: _lineHeight, lineCount: 3, delay: delay);

    testWidgets('three rows draw three lines and keep to those rows',
        (tester) async {
      expect(AiCaptionWaitArt.heightFor(_lineHeight, lineCount: 3),
          3 * _lineHeight);
      await tester.pumpWidget(_host(threeRows(AiCaptionWaitStage.preparing)));
      await tester.pump();
      final art = find.byType(AiCaptionWaitArt);
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.getSize(art), const Size(_width, 3 * _lineHeight));
      expect(tester.getSize(_clip).height, lessThanOrEqualTo(3 * _lineHeight),
          reason: 'The clip fits the rows it sits on');
      expect(_frame(tester).lines, [0, 0, 0]);

      await tester.pumpWidget(_host(threeRows(AiCaptionWaitStage.writing)));
      await tester.pump(AiCaptionWaitArt.clipExit + const Duration(seconds: 1));
      expect(_frame(tester).lines, hasLength(3));
      // The third line is the last one written before the sweep.
      final written = AiCaptionWaitArt.lineStarts[2] +
          AiCaptionWaitArt.linesWritten -
          AiCaptionWaitArt.lineStarts[3];
      await tester.pump(written - const Duration(seconds: 1) + _ms * 150);
      expect(_frame(tester).lines, everyElement(1));
      expect(_frame(tester).shimmer, isNotNull);
      expect(tester.getSize(art), const Size(_width, 3 * _lineHeight));
      final third = AiCaptionWaitPainter.lineRect(
          _frame(tester), 2, _width, _lineHeight)!;
      expect(third.bottom, lessThanOrEqualTo(3 * _lineHeight));
    });

    testWidgets('without motion three rows show three still lines',
        (tester) async {
      await tester.pumpWidget(
          _host(threeRows(AiCaptionWaitStage.writing), reduced: true));
      await tester.pump();
      expect(_frame(tester).lines, [1, 1, 1]);
      expect(_clip, findsNothing);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('a delay holds the art back by that much', (tester) async {
      const delay = Duration(milliseconds: 250);
      await tester.pumpWidget(
          _host(threeRows(AiCaptionWaitStage.preparing, delay: delay)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(_clip, findsNothing, reason: 'Its clip has not risen in yet');
      await tester.pump(const Duration(milliseconds: 300));
      expect(_clip, findsOneWidget);

      await tester.pumpWidget(
          _host(threeRows(AiCaptionWaitStage.writing, delay: delay)));
      await tester.pump(AiCaptionWaitArt.clipExit + _ms * 100);
      expect(_frame(tester).lines, everyElement(0),
          reason: 'A box without the delay would be writing by now');
      await tester.pump(delay);
      expect(_frame(tester).lines[0], greaterThan(0));
    });
  });
}
