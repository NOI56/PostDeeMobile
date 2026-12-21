import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_motion.dart';
import 'package:postdee_mobile/features/uploader/long_clip_actions.dart';
import 'package:postdee_mobile/features/uploader/long_clip_guide_layer.dart';

import 'support/line_break_expectations.dart';

Color get _scrim => AppTheme.sheetScrim;

/// Kept between a revealed box and the bottom edge of the list.
const _revealGap = AppTheme.spaceMd;

Finder _key(String key) => find.byKey(ValueKey<String>(key));
Finder get _barrier => _key('long-clip-guide-barrier');
Finder get _bubble => _key('long-clip-guide-bubble');
Finder get _copy => _key('long-clip-guide-actions');
Finder get _dismiss => _key('long-clip-guide-dismiss');
Finder get _real => _key('uploader-long-clip-actions');

Finder get _bubbleFade => find
    .ancestor(of: _bubble, matching: find.byType(PostDeeFade))
    .first;

Color? _barrierColor(WidgetTester tester) =>
    tester.widget<ModalBarrier>(_barrier).color;

double _bubbleOpacity(WidgetTester tester) =>
    tester.widget<PostDeeFade>(_bubbleFade).opacity;

double _bubbleLift(WidgetTester tester) => tester
    .widget<Transform>(
        find.ancestor(of: _bubbleFade, matching: find.byType(Transform)).first)
    .transform
    .getTranslation()
    .y;

class _Taps {
  int trim = 0;
  int split = 0;
  int dismiss = 0;
  int realTrim = 0;
}

/// A scrolling clip step with the real box and the guide over it, without
/// the whole create-post screen.
class _Harness extends StatefulWidget {
  const _Harness({
    required this.taps,
    this.english = false,
    this.reduceMotion = false,
    this.showTarget = true,
    this.showGuide = true,
    this.spaceAbove = 120,
    this.spaceBelow = 900,
    this.textScale = 1,
  });

  final _Taps taps;
  final bool english;
  final bool reduceMotion;
  final bool showTarget;
  final bool showGuide;
  final double spaceAbove;
  final double spaceBelow;
  final double textScale;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  final _link = LayerLink();
  final _target = GlobalKey();

  @override
  Widget build(BuildContext context) {
    AppTheme.applyThemeMode(ThemeMode.light);
    final taps = widget.taps;
    return MaterialApp(
      locale: Locale(widget.english ? 'en' : 'th'),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              disableAnimations: widget.reduceMotion,
              textScaler: TextScaler.linear(widget.textScale)),
          child: child!),
      home: Scaffold(
        body: Stack(children: [
          SingleChildScrollView(
            child: Padding(
              padding: AppTheme.screenPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: widget.spaceAbove),
                  if (widget.showTarget)
                    CompositedTransformTarget(
                      link: _link,
                      child: KeyedSubtree(
                        key: _target,
                        child: LongClipActions(
                          overLengthCount: 2,
                          onTrimToFit: () => taps.realTrim++,
                          showSplit: true,
                          onSplit: () {},
                        ),
                      ),
                    ),
                  SizedBox(height: widget.spaceBelow),
                ],
              ),
            ),
          ),
          if (widget.showGuide)
            Positioned.fill(
              child: LongClipGuideLayer(
                key: const ValueKey('long-clip-guide'),
                link: _link,
                targetKey: _target,
                actions: LongClipActions(
                  overLengthCount: 2,
                  onTrimToFit: () => taps.trim++,
                  showSplit: true,
                  onSplit: () => taps.split++,
                  guideCopy: true,
                ),
                onDismiss: () => taps.dismiss++,
              ),
            ),
        ]),
      ),
    );
  }
}

/// Pumps single frames until the guide has measured the box and shows.
Future<void> _pumpUntilReady(WidgetTester tester) async {
  for (var i = 0; i < 120; i++) {
    if (_key('long-clip-guide-trim').hitTestable().evaluate().isNotEmpty) {
      return;
    }
    await tester.pump(const Duration(milliseconds: 16));
  }
  fail('the guide never became ready');
}

void _setSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('the copy sits exactly over the real box and takes the first tap',
      (tester) async {
    _setSize(tester, const Size(360, 740));
    final taps = _Taps();
    await tester.pumpWidget(_Harness(taps: taps));
    await _pumpUntilReady(tester);

    expect(tester.getRect(_copy), tester.getRect(_real));
    // The copy and the real box never share keys.
    expect(_key('video-duration-trim-to-fit'), findsOneWidget);
    expect(_key('long-clip-guide-trim'), findsOneWidget);

    // First ready frame: still clear, but the copy already answers.
    expect(_barrierColor(tester)!.a, lessThan(.05));
    expect(_bubbleOpacity(tester), lessThan(.05));
    expect(_bubbleLift(tester), closeTo(8, .5));
    await tester.tap(_key('long-clip-guide-trim'));
    expect(taps.trim, 1);
    await tester.tap(_key('long-clip-guide-split'));
    expect(taps.split, 1);
    expect(taps.realTrim, 0);

    await tester.pump(PostDeeMotion.stateChange ~/ 2);
    expect(_barrierColor(tester)!.a, inExclusiveRange(.05, _scrim.a));
    expect(_bubbleOpacity(tester), inExclusiveRange(.05, 1));
    expect(_bubbleLift(tester), inExclusiveRange(0, 8));

    await tester.pumpAndSettle();
    expect(_barrierColor(tester), _scrim);
    expect(_bubbleOpacity(tester), 1);
    expect(_bubbleLift(tester), 0);
    // No loop: once settled nothing keeps the screen busy.
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Got it dismisses, and the dim takes every other tap',
      (tester) async {
    _setSize(tester, const Size(360, 740));
    final taps = _Taps();
    await tester.pumpWidget(_Harness(taps: taps));
    await _pumpUntilReady(tester);
    await tester.pumpAndSettle();

    final barrier = tester.widget<ModalBarrier>(_barrier);
    expect(barrier.dismissible, isFalse);
    await tester.tapAt(const Offset(180, 20));
    expect(taps.dismiss, 0);

    expect(_dismiss, findsOneWidget);
    expect(find.descendant(of: _dismiss, matching: find.text('เข้าใจแล้ว')),
        findsOneWidget);
    await tester.tap(_dismiss);
    expect(taps.dismiss, 1);
  });

  testWidgets('once the guide is gone the real box takes taps again',
      (tester) async {
    _setSize(tester, const Size(360, 740));
    final taps = _Taps();
    await tester.pumpWidget(_Harness(taps: taps));
    await _pumpUntilReady(tester);
    await tester.pumpAndSettle();
    await tester.pumpWidget(_Harness(taps: taps, showGuide: false));
    await tester.pumpAndSettle();
    expect(_barrier, findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.tap(_key('video-duration-trim-to-fit'));
    expect(taps.realTrim, 1);
    expect(taps.trim, 0);
  });

  testWidgets('the bubble sits under the box at its width when it fits',
      (tester) async {
    _setSize(tester, const Size(360, 740));
    await tester.pumpWidget(_Harness(taps: _Taps()));
    await _pumpUntilReady(tester);
    await tester.pumpAndSettle();
    final box = tester.getRect(_copy);
    final bubble = tester.getRect(_bubble);
    expect(bubble.width, closeTo(box.width, .5));
    expect(bubble.left, closeTo(box.left, .5));
    expect(bubble.top, closeTo(box.bottom + AppTheme.spaceSm, .5));
  });

  testWidgets('the bubble goes above the box when there is no room under it',
      (tester) async {
    _setSize(tester, const Size(360, 740));
    // The box sits at the very end of the list, so the list cannot scroll
    // it up and the room is above it.
    await tester.pumpWidget(
        _Harness(taps: _Taps(), spaceAbove: 900, spaceBelow: 0));
    await _pumpUntilReady(tester);
    await tester.pumpAndSettle();
    final box = tester.getRect(_copy);
    final bubble = tester.getRect(_bubble);
    expect(bubble.bottom, closeTo(box.top - AppTheme.spaceSm, .5));
    expect(bubble.bottom, lessThanOrEqualTo(box.top));
    expect(bubble.top, greaterThanOrEqualTo(0));
    expect(tester.getRect(_copy), tester.getRect(_real));
    expect(tester.takeException(), isNull);
  });

  for (final english in [false, true]) {
    testWidgets(
        '${english ? 'English' : 'Thai'} a tall bubble scrolls inside the '
        'free space at 2.0x text', (tester) async {
      _setSize(tester, const Size(360, 640));
      final taps = _Taps();
      await tester.pumpWidget(_Harness(
          taps: taps,
          english: english,
          textScale: 2,
          spaceAbove: 900,
          spaceBelow: 0));
      await _pumpUntilReady(tester);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final box = tester.getRect(_copy);
      final bubble = tester.getRect(_bubble);
      // Never over the copy, never off the screen.
      final overlapsCopy = bubble.overlaps(box);
      expect(overlapsCopy, isFalse);
      expect(bubble.top, greaterThanOrEqualTo(0));
      expect(bubble.bottom, lessThanOrEqualTo(640));
      // "Got it" is reachable by scrolling the bubble.
      await tester.dragUntilVisible(
          _dismiss,
          find.descendant(
              of: _bubble, matching: find.byType(SingleChildScrollView)),
          const Offset(0, -80));
      await tester.pumpAndSettle();
      await tester.tap(_dismiss);
      expect(taps.dismiss, 1);
    });
  }

  for (final (english, title, trimLine, splitLine, original, gotIt) in const [
    (
      false,
      'คลิปยาวเกิน มี 2 ทางให้เลือก',
      'ตัดคลิปให้พอดี ตัดเหลือช่วงเดียวที่ยาวพอดีกับช่องทาง',
      'แบ่งเป็นหลายตอน แบ่งคลิปเป็นหลายคลิป แล้วตั้งโพสต์ครบทุกตอนในรอบเดียว',
      'ต้นฉบับยังอยู่เหมือนเดิม',
      'เข้าใจแล้ว',
    ),
    (
      true,
      'Video too long? You have two options',
      'Trim video to fit Keeps one section that fits the channel.',
      'Split into parts Cuts the video into parts and sets up a post for '
          'every part in one go.',
      'Your original video stays as it is.',
      'Got it',
    ),
  ]) {
    testWidgets('the bubble speaks ${english ? 'English' : 'Thai'}',
        (tester) async {
      _setSize(tester, const Size(360, 740));
      await tester.pumpWidget(_Harness(taps: _Taps(), english: english));
      await _pumpUntilReady(tester);
      await tester.pumpAndSettle();
      expect(findDisplayText(title), findsOneWidget);
      expect(
          tester.widget<Text>(_key('long-clip-guide-title')).style,
          AppTheme.bodyStrong);
      expect(findDisplayText(trimLine), findsOneWidget);
      expect(findDisplayText(splitLine), findsOneWidget);
      expect(findDisplayText(original), findsOneWidget);
      expect(find.descendant(of: _dismiss, matching: find.text(gotIt)),
          findsOneWidget);
      // The option name is the strong part of its line.
      final rich = tester.widget<Text>(findDisplayText(trimLine));
      final name = (rich.textSpan! as TextSpan).children!.first as TextSpan;
      expect(name.style?.fontWeight, FontWeight.w600);
      expect(name.style?.color, AppTheme.textPrimary);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('reduced motion shows the settled guide at once',
      (tester) async {
    _setSize(tester, const Size(360, 740));
    final taps = _Taps();
    await tester.pumpWidget(_Harness(taps: taps, reduceMotion: true));
    await _pumpUntilReady(tester);
    expect(_barrierColor(tester), _scrim);
    expect(_bubbleOpacity(tester), 1);
    expect(_bubbleLift(tester), 0);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.tap(_key('long-clip-guide-split'));
    expect(taps.split, 1);
  });

  testWidgets('without the real box nothing is drawn, blocked or moving',
      (tester) async {
    _setSize(tester, const Size(360, 740));
    await tester.pumpWidget(_Harness(taps: _Taps(), showTarget: false));
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(_barrier.hitTestable(), findsNothing);
    expect(_dismiss.hitTestable(), findsNothing);
    expect(_key('long-clip-guide-trim').hitTestable(), findsNothing);
  });

  testWidgets('the guide brings a box below the fold into view',
      (tester) async {
    _setSize(tester, const Size(360, 640));
    await tester.pumpWidget(
        _Harness(taps: _Taps(), spaceAbove: 1200, spaceBelow: 1200));
    await _pumpUntilReady(tester);
    await tester.pumpAndSettle();
    final box = tester.getRect(_real);
    expect(box.top, greaterThanOrEqualTo(0));
    expect(box.bottom, lessThanOrEqualTo(640 - _revealGap + .5));
    expect(tester.getRect(_copy), box);
  });

  group('longClipRevealOffset', () {
    ScrollPosition position(WidgetTester tester) =>
        Scrollable.of(tester.element(_real)).position;

    Future<void> reveal(WidgetTester tester) async {
      final offset = longClipRevealOffset(tester.element(_real));
      expect(offset, isNotNull);
      position(tester).jumpTo(offset!);
      await tester.pump();
    }

    testWidgets('leaves the gap between the box and the bottom edge',
        (tester) async {
      _setSize(tester, const Size(360, 640));
      await tester.pumpWidget(_Harness(
          taps: _Taps(), showGuide: false, spaceAbove: 1200, spaceBelow: 1200));
      await reveal(tester);
      expect(tester.getRect(_real).bottom, closeTo(640 - _revealGap, .5));
      expect(longClipRevealOffset(tester.element(_real)), isNull);

      // More room than the gap needs no scroll; less brings it back.
      final settled = position(tester).pixels;
      position(tester).jumpTo(settled + 6);
      await tester.pump();
      expect(longClipRevealOffset(tester.element(_real)), isNull);
      position(tester).jumpTo(settled - 6);
      await tester.pump();
      expect(longClipRevealOffset(tester.element(_real)),
          closeTo(settled, .5));
    });

    testWidgets('a box taller than the list keeps its top in view',
        (tester) async {
      _setSize(tester, const Size(360, 120));
      await tester.pumpWidget(_Harness(
          taps: _Taps(), showGuide: false, spaceAbove: 600, spaceBelow: 600));
      expect(tester.getRect(_real).height, greaterThan(120));
      await reveal(tester);
      expect(tester.getRect(_real).top, closeTo(0, .5));
      expect(longClipRevealOffset(tester.element(_real)), isNull);
    });
  });

  // 2026-12-06: content above the box grew after the guide had brought it
  // into view (the post credits arriving), and the box slid under the
  // Back/Next bar while the barrier kept the seller from scrolling.
  testWidgets('the box stays in view when the layout above it grows',
      (tester) async {
    _setSize(tester, const Size(360, 640));
    final taps = _Taps();
    await tester.pumpWidget(
        _Harness(taps: taps, spaceAbove: 1200, spaceBelow: 1200));
    await _pumpUntilReady(tester);
    await tester.pumpAndSettle();
    expect(tester.getRect(_real).bottom,
        lessThanOrEqualTo(640 - _revealGap + .5));

    await tester.pumpWidget(
        _Harness(taps: taps, spaceAbove: 1240, spaceBelow: 1200));
    await tester.pumpAndSettle();
    final box = tester.getRect(_real);
    expect(box.top, greaterThanOrEqualTo(0));
    expect(box.bottom, lessThanOrEqualTo(640 - _revealGap + .5));
    expect(tester.getRect(_copy), box);
    // Settled: nothing keeps scrolling or checking.
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });
}
