import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_press_feedback.dart';
import 'package:postdee_mobile/features/uploader/long_clip_actions.dart';

import 'support/line_break_expectations.dart';

Finder _key(String key) => find.byKey(ValueKey<String>(key));

Widget _app(Widget child,
    {bool english = false, double textScale = 1, bool dark = false}) {
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  return MaterialApp(
    locale: Locale(english ? 'en' : 'th'),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: dark ? AppTheme.dark : AppTheme.light,
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!),
    home: Scaffold(
      body: SingleChildScrollView(
        child: Padding(padding: AppTheme.screenPadding, child: child),
      ),
    ),
  );
}

void _setWidth(WidgetTester tester, double width) {
  tester.view.physicalSize = Size(width, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  group('heading', () {
    for (final (english, count, text) in const [
      (false, 1, 'คลิปนี้ยาวเกินที่ 1 ช่องทางรับได้'),
      (false, 3, 'คลิปนี้ยาวเกินที่ 3 ช่องทางรับได้'),
      (true, 1, 'This video is too long for 1 channel'),
      (true, 2, 'This video is too long for 2 channels'),
    ]) {
      testWidgets('${english ? 'English' : 'Thai'} count $count',
          (tester) async {
        await tester.pumpWidget(_app(
            LongClipActions(overLengthCount: count, onTrimToFit: () {}),
            english: english));
        final heading = _key('uploader-long-clip-heading');
        expect(heading, findsOneWidget);
        expect(findDisplayText(text), findsOneWidget);
        expect(tester.widget<Text>(heading).style?.color, AppTheme.danger);
        // Text only: no icon anywhere in the box.
        expect(
            find.descendant(
                of: _key('uploader-long-clip-actions'),
                matching: find.byType(Icon)),
            findsNothing);
      });
    }
  });

  testWidgets('the real box keeps the legacy action keys', (tester) async {
    var trims = 0;
    var splits = 0;
    await tester.pumpWidget(_app(LongClipActions(
      overLengthCount: 2,
      onTrimToFit: () => trims++,
      showSplit: true,
      onSplit: () => splits++,
    )));
    expect(_key('uploader-long-clip-actions'), findsOneWidget);
    expect(_key('video-duration-trim-to-fit'), findsOneWidget);
    expect(_key('uploader-clip-split-prompt'), findsOneWidget);
    expect(_key('uploader-clip-split-open'), findsOneWidget);
    expect(tester.widget(_key('video-duration-trim-to-fit')), isA<InkWell>());
    expect(tester.widget(_key('uploader-clip-split-open')), isA<InkWell>());
    expect(tester.widget(_key('uploader-clip-split-prompt')),
        isA<PostDeePressFeedback>());
    for (final copyKey in const [
      'long-clip-guide-actions',
      'long-clip-guide-heading',
      'long-clip-guide-trim',
      'long-clip-guide-split-tile',
      'long-clip-guide-split',
    ]) {
      expect(_key(copyKey), findsNothing);
    }
    expect(findDisplayText('ตัดคลิปให้พอดี'), findsOneWidget);
    expect(findDisplayText('โพสต์ช่วงเดียว'), findsOneWidget);
    expect(findDisplayText('แบ่งเป็นหลายตอน'), findsOneWidget);
    expect(findDisplayText('โพสต์ครบทั้งคลิป'), findsOneWidget);
    await tester.tap(_key('video-duration-trim-to-fit'));
    await tester.tap(_key('uploader-clip-split-open'));
    expect((trims, splits), (1, 1));
  });

  testWidgets('the guide copy uses only its own keys and a 2 px outline',
      (tester) async {
    var trims = 0;
    var splits = 0;
    await tester.pumpWidget(_app(LongClipActions(
      overLengthCount: 2,
      onTrimToFit: () => trims++,
      showSplit: true,
      onSplit: () => splits++,
      splitNeedsSubmissionRecovery: true,
      guideCopy: true,
    )));
    for (final realKey in const [
      'uploader-long-clip-actions',
      'uploader-long-clip-heading',
      'video-duration-trim-to-fit',
      'uploader-clip-split-prompt',
      'uploader-clip-split-open',
      'uploader-long-clip-split-recovery',
    ]) {
      expect(_key(realKey), findsNothing);
    }
    expect(_key('long-clip-guide-actions'), findsOneWidget);
    expect(_key('long-clip-guide-heading'), findsOneWidget);
    expect(_key('long-clip-guide-split-tile'), findsOneWidget);
    expect(_key('long-clip-guide-split-recovery'), findsOneWidget);
    final outline = tester.widget<DecoratedBox>(find
        .ancestor(
            of: _key('long-clip-guide-actions'),
            matching: find.byType(DecoratedBox))
        .first);
    final border =
        (outline.decoration as BoxDecoration).border! as Border;
    expect(border.top.width, 2);
    expect(border.top.color, AppTheme.selectedOutline);
    await tester.tap(_key('long-clip-guide-trim'));
    await tester.tap(_key('long-clip-guide-split'));
    expect((trims, splits), (1, 1));
  });

  testWidgets('the copy is exactly the size of the real box', (tester) async {
    _setWidth(tester, 360);
    Widget box({required bool copy}) => Center(
          child: SizedBox(
            width: 300,
            child: LongClipActions(
              overLengthCount: 1,
              onTrimToFit: () {},
              showSplit: true,
              onSplit: () {},
              guideCopy: copy,
            ),
          ),
        );
    await tester.pumpWidget(_app(box(copy: false)));
    final real = tester.getSize(_key('uploader-long-clip-actions'));
    await tester.pumpWidget(_app(box(copy: true)));
    expect(tester.getSize(_key('long-clip-guide-actions')), real);
  });

  testWidgets('only the actions given are drawn', (tester) async {
    await tester.pumpWidget(
        _app(const LongClipActions(overLengthCount: 1, showSplit: true)));
    expect(_key('video-duration-trim-to-fit'), findsNothing);
    expect(_key('uploader-clip-split-prompt'), findsOneWidget);

    await tester.pumpWidget(_app(LongClipActions(
        overLengthCount: 1, onTrimToFit: () {}, onSplit: () {})));
    expect(_key('video-duration-trim-to-fit'), findsOneWidget);
    // showSplit false hides the split tile even with a callback.
    expect(_key('uploader-clip-split-prompt'), findsNothing);
  });

  testWidgets('a single tile takes the full width', (tester) async {
    _setWidth(tester, 800);
    await tester.pumpWidget(
        _app(LongClipActions(overLengthCount: 1, onTrimToFit: () {})));
    final card = tester.getRect(_key('uploader-long-clip-actions'));
    final tile = tester.getRect(_key('video-duration-trim-to-fit'));
    expect(tile.width, closeTo(card.width - AppTheme.spaceLg * 2, .5));
  });

  testWidgets('a disabled split tile is dimmed and says so', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app(LongClipActions(
        overLengthCount: 1, onTrimToFit: () {}, showSplit: true)));
    final split = _key('uploader-clip-split-prompt');
    expect(
        tester
            .widget<Opacity>(
                find.descendant(of: split, matching: find.byType(Opacity)))
            .opacity,
        .55);
    expect(
        tester.getSemantics(_key('uploader-clip-split-open')),
        isSemantics(
            isButton: true, hasEnabledState: true, isEnabled: false));
    expect(tester.widget<InkWell>(_key('uploader-clip-split-open')).onTap,
        isNull);
    // The trim tile stays fully drawn.
    expect(
        find.descendant(
            of: _key('video-duration-trim-to-fit'),
            matching: find.byType(Opacity)),
        findsNothing);
    semantics.dispose();
  });

  testWidgets('the recovery line sits under the tiles', (tester) async {
    await tester.pumpWidget(_app(LongClipActions(
      overLengthCount: 1,
      onTrimToFit: () {},
      showSplit: true,
      onSplit: () {},
      splitNeedsSubmissionRecovery: true,
    )));
    final line = _key('uploader-long-clip-split-recovery');
    expect(line, findsOneWidget);
    expect(
        findDisplayText('เคยเริ่มส่งคลิปนี้แล้ว ดูรายการโพสต์ก่อนแบ่ง '
            'จะได้ไม่โพสต์ซ้ำ'),
        findsOneWidget);
    expect(tester.getTopLeft(line).dy,
        greaterThan(tester.getBottomLeft(_key('uploader-clip-split-prompt')).dy));
    // The tile keeps its own description.
    expect(findDisplayText('โพสต์ครบทั้งคลิป'), findsOneWidget);
  });

  testWidgets('tiles side by side have equal width and height',
      (tester) async {
    _setWidth(tester, 800);
    await tester.pumpWidget(_app(
        LongClipActions(
            overLengthCount: 2,
            onTrimToFit: () {},
            showSplit: true,
            onSplit: () {}),
        english: true));
    final trim = tester.getRect(_key('video-duration-trim-to-fit'));
    final split = tester.getRect(_key('uploader-clip-split-open'));
    expect(trim.top, split.top);
    expect(trim.height, split.height);
    expect(trim.width, closeTo(split.width, .5));
    expect(split.left - trim.right, closeTo(AppTheme.spaceSm, .5));
    expect(trim.height, greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
  });

  for (final english in [false, true]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      for (final recovery in [false, true]) {
        testWidgets(
            '${english ? 'English' : 'Thai'} fits 360 dp at ${scale}x text'
            '${recovery ? ' with the recovery line' : ''}', (tester) async {
          _setWidth(tester, 360);
          await tester.pumpWidget(_app(
              LongClipActions(
                overLengthCount: 4,
                onTrimToFit: () {},
                showSplit: true,
                onSplit: () {},
                splitNeedsSubmissionRecovery: recovery,
              ),
              english: english,
              textScale: scale));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final trim = tester.getRect(_key('video-duration-trim-to-fit'));
          final split = tester.getRect(_key('uploader-clip-split-open'));
          expect(trim.height, greaterThanOrEqualTo(48));
          expect(split.height, greaterThanOrEqualTo(48));
          if (trim.top == split.top) {
            expect(trim.height, split.height);
            // Side by side only when neither title has to shrink.
            for (final ink in const [
              'video-duration-trim-to-fit',
              'uploader-clip-split-open'
            ]) {
              final fitted = tester.renderObject<RenderFittedBox>(
                  find.descendant(
                      of: _key(ink), matching: find.byType(FittedBox)));
              expect(fitted.size.width,
                  greaterThanOrEqualTo(fitted.child!.size.width - .5));
            }
          } else {
            // Stacked: each tile takes the whole width.
            expect(trim.width, split.width);
            expect(split.top, greaterThan(trim.bottom));
          }
        });
      }
    }
  }

  testWidgets('dark theme has no layout errors', (tester) async {
    _setWidth(tester, 360);
    await tester.pumpWidget(_app(
        LongClipActions(
            overLengthCount: 1,
            onTrimToFit: () {},
            showSplit: true,
            onSplit: () {}),
        dark: true));
    expect(tester.takeException(), isNull);
  });
}
