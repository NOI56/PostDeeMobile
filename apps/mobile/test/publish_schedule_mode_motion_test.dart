import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_motion.dart';
import 'package:postdee_mobile/features/uploader/publish_schedule_panel.dart';

const _directory = String.fromEnvironment('POSTDEE_UI_CAPTURE_DIR');
const _captureKey = ValueKey('schedule-mode-capture');
const _now = ValueKey('uploader-schedule-now');
const _later = ValueKey('uploader-schedule-later');
const _below = ValueKey('schedule-mode-content-below');
const _today = ValueKey('uploader-schedule-day-today');

Future<void> _fonts(WidgetTester tester) => tester.runAsync(() async {
      final anuphan = FontLoader('Anuphan');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        anuphan.addFont(
            rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
      }
      await anuphan.load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });

Future<void> _capture(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  if (_directory.isEmpty) return;
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(_captureKey));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final output = Directory(_directory);
      await output.create(recursive: true);
      await File('${output.path}/$name.png')
          .writeAsBytes(data!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

/// Hosts the panel the way the composer does: the mode flips in setState
/// the moment a mode button is pressed.
Future<void> _pump(WidgetTester tester,
    {bool scheduled = false,
    bool reducedMotion = false,
    bool dark = false,
    List<String>? taps}) async {
  tester.view.physicalSize = const Size(360, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final previousMode = AppTheme.isLightMode ? ThemeMode.light : ThemeMode.dark;
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  addTearDown(() => AppTheme.applyThemeMode(previousMode));
  var isScheduled = scheduled;
  final date = DateTime(2026, 11, 28);
  await tester.pumpWidget(RepaintBoundary(
    key: _captureKey,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reducedMotion),
          child: child!),
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => SingleChildScrollView(
            padding: AppTheme.screenPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PublishSchedulePanel(
                  now: () => DateTime(2026, 11, 28, 8),
                  scheduled: isScheduled,
                  selectedDate: date,
                  selectedTime: const TimeOfDay(hour: 12, minute: 0),
                  onPostNow: () {
                    taps?.add('now');
                    setState(() => isScheduled = false);
                  },
                  onSchedule: () {
                    taps?.add('later');
                    setState(() => isScheduled = true);
                  },
                  onQuickDaySelected: (_) => taps?.add('day'),
                  onTimeSelected: (_) => taps?.add('time'),
                  onPickCustomTime: () {},
                  onPickCustomDate: () {},
                ),
                const SizedBox(key: _below, height: 48),
              ],
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

double _top(WidgetTester tester) => tester.getTopLeft(find.byKey(_below)).dy;

Color? _fill(WidgetTester tester, Key key) {
  final button = tester.widget<ButtonStyleButton>(find.descendant(
      of: find.byKey(key), matching: find.bySubtype<ButtonStyleButton>()));
  return button.style?.backgroundColor?.resolve({});
}

void main() {
  testWidgets('choosing schedule opens the body smoothly, at once in state',
      (tester) async {
    final taps = <String>[];
    await _pump(tester, taps: taps);
    expect(tester.binding.hasScheduledFrame, isFalse,
        reason: 'nothing plays on first build');
    expect(find.byKey(_today), findsNothing);
    final closedTop = _top(tester);

    await tester.tap(find.byKey(_later));
    await tester.pump();
    expect(taps, ['later'], reason: 'the mode changes at once');
    expect(find.byKey(_today), findsOneWidget,
        reason: 'the body is there to tap at once');
    await tester.pump(PostDeeMotion.stateChange ~/ 2);
    final halfTop = _top(tester);
    final fillHalf = _fill(tester, _later);
    await tester.pumpAndSettle();
    final openTop = _top(tester);
    expect(halfTop, greaterThan(closedTop), reason: 'content slides down');
    expect(halfTop, lessThan(openTop), reason: 'it has not jumped');
    expect(fillHalf, isNotNull);
    expect(fillHalf!.a, lessThan(AppTheme.mint.a),
        reason: 'the fill cross-fades in');
    expect(_fill(tester, _later), AppTheme.mint);
    expect(_fill(tester, _now), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);

    // A field in the opening body takes a tap straight away.
    await tester.tap(find.byKey(_later));
    await tester.pump();
    await tester.tap(find.byKey(_now));
    await tester.pump();
    expect(taps.last, 'now');
    await tester.pump(PostDeeMotion.stateChange ~/ 2);
    final closingTop = _top(tester);
    expect(closingTop, lessThan(openTop));
    expect(closingTop, greaterThan(closedTop));
    await tester.pumpAndSettle();
    expect(_top(tester), closedTop);
    expect(find.byKey(_today), findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('the opening body takes taps at once', (tester) async {
    final taps = <String>[];
    await _pump(tester, taps: taps);
    await tester.tap(find.byKey(_later));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tap(find.byKey(_today), warnIfMissed: false);
    expect(taps, ['later', 'day']);
    await tester.pumpAndSettle();
  });

  testWidgets('a panel built in schedule mode (a restored draft) is still',
      (tester) async {
    await _pump(tester, scheduled: true);
    expect(find.byKey(_today), findsOneWidget);
    expect(_fill(tester, _later), AppTheme.mint);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('reduced motion switches modes with no motion', (tester) async {
    await _pump(tester, reducedMotion: true);
    final closedTop = _top(tester);
    await tester.tap(find.byKey(_later));
    await tester.pump();
    expect(find.byKey(_today), findsOneWidget);
    expect(_fill(tester, _later), AppTheme.mint);
    final openTop = _top(tester);
    expect(openTop, greaterThan(closedTop));
    await tester.pump(const Duration(milliseconds: 16));
    expect(_top(tester), openTop, reason: 'already settled');
    await tester.tap(find.byKey(_now));
    await tester.pump();
    expect(find.byKey(_today), findsNothing);
    expect(_top(tester), closedTop);
  });

  testWidgets('captures: post now to schedule, light and dark',
      (tester) async {
    for (final dark in [false, true]) {
      await _fonts(tester);
      await _pump(tester, dark: dark);
      final theme = dark ? 'dark' : 'light';
      await _capture(tester, 'b-schedule-$theme-0-before');
      await tester.tap(find.byKey(_later));
      await tester.pump();
      await tester.pump(PostDeeMotion.stateChange ~/ 2);
      await _capture(tester, 'b-schedule-$theme-1-half');
      await tester.pumpAndSettle();
      await _capture(tester, 'b-schedule-$theme-2-settled');
      await tester.pumpWidget(const SizedBox());
    }
  });
}
