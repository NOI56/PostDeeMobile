import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/shared/postdee_motion.dart';
import 'package:postdee_mobile/features/uploader/clip_split_screen.dart';

import 'support/line_break_expectations.dart';

const _directory = String.fromEnvironment('POSTDEE_UI_CAPTURE_DIR');
const _captureKey = ValueKey('clip-split-part-motion-capture');

// Facebook Reels splits a 4:30 clip into three 1:30 parts.
const _part2 = '1:30–3:00 · ยาว 1:30 นาที';
const _part3 = '3:00–4:30 · ยาว 1:30 นาที';

Finder _key(String value) => find.byKey(ValueKey(value));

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

Future<void> _openParts(WidgetTester tester,
    {bool reducedMotion = false, bool dark = false}) async {
  tester.view.physicalSize = const Size(360, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final previous = AppTheme.isLightMode ? ThemeMode.light : ThemeMode.dark;
  addTearDown(() => AppTheme.applyThemeMode(previous));
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  await tester.pumpWidget(RepaintBoundary(
    key: _captureKey,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('th'),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
        child: child!,
      ),
      home: const ClipSplitScreen(
        sourceDurationSeconds: 270,
        videoName: 'clip.mp4',
        initialPlatforms: {SocialPlatform.facebookReels},
      ),
    ),
  ));
  await tester.pumpAndSettle();
  final row = _key('clip-split-channel-row-FACEBOOK_REELS');
  await tester.scrollUntilVisible(row, 200,
      scrollable: find
          .descendant(
              of: _key('clip-split-scroll'), matching: find.byType(Scrollable))
          .first);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
  expect(_key('clip-split-parts-sheet'), findsOneWidget);
  expect(tester.binding.hasScheduledFrame, isFalse,
      reason: 'nothing plays when the parts first show');
}

/// The painted height of the row that shows [range].
double _rowHeight(WidgetTester tester, String range) => tester
    .getSize(find
        .ancestor(
            of: findDisplayText(range),
            matching: find.byType(PostDeeRowPresence))
        .first)
    .height;

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
}

void main() {
  setUp(() {
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(AuthSession.authenticated(
        userId: 'split-motion-owner', idToken: 'split-motion-token'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  });

  testWidgets('a removed part collapses and undo opens it again',
      (tester) async {
    await _openParts(tester);
    final full = _rowHeight(tester, _part2);
    final part3Top = tester.getTopLeft(findDisplayText(_part3)).dy;

    await _tapKey(tester, 'clip-split-remove-1');
    await tester.pump();
    // The data changes at once: two parts, renumbered.
    expect(find.text('Facebook Reels · 2 ตอน'), findsOneWidget);
    expect(_key('clip-split-remove-1'), findsOneWidget,
        reason: 'the part that was third is now the second');
    expect(_key('clip-split-remove-2'), findsNothing);

    await tester.pump(PostDeeMotion.stateChange ~/ 2);
    expect(findDisplayText(_part2), findsOneWidget, reason: 'still closing');
    expect(_rowHeight(tester, _part2), inExclusiveRange(0, full));
    expect(find.ancestor(
            of: findDisplayText(_part2), matching: find.byType(IgnorePointer))
        .evaluate()
        .map((element) => element.widget as IgnorePointer)
        .any((widget) => widget.ignoring), isTrue,
        reason: 'a closing row takes no taps');

    await tester.pumpAndSettle();
    expect(findDisplayText(_part2), findsNothing);
    expect(tester.getTopLeft(findDisplayText(_part3)).dy, lessThan(part3Top));
    expect(tester.binding.hasScheduledFrame, isFalse);

    await _tapKey(tester, 'clip-split-undo-remove');
    await tester.pump();
    expect(find.text('Facebook Reels · 3 ตอน'), findsOneWidget);
    await tester.pump(PostDeeMotion.stateChange ~/ 2);
    expect(_rowHeight(tester, _part2), inExclusiveRange(0, full));
    await tester.pumpAndSettle();
    expect(_rowHeight(tester, _part2), full);
    expect(tester.getTopLeft(findDisplayText(_part3)).dy, part3Top);
    expect(_key('clip-split-remove-2'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reset to automatic brings parts back without motion',
      (tester) async {
    await _openParts(tester);
    final full = _rowHeight(tester, _part2);
    await _tapKey(tester, 'clip-split-remove-1');
    await tester.pumpAndSettle();
    expect(findDisplayText(_part2), findsNothing);

    await _tapKey(tester, 'clip-split-reset-ranges');
    await tester.pump();
    expect(findDisplayText(_part2), findsOneWidget);
    expect(_rowHeight(tester, _part2), full);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('reduced motion removes and restores the row at once',
      (tester) async {
    await _openParts(tester, reducedMotion: true);
    final full = _rowHeight(tester, _part2);
    await _tapKey(tester, 'clip-split-remove-1');
    await tester.pump();
    expect(findDisplayText(_part2), findsNothing);
    await tester.pumpAndSettle();
    await _tapKey(tester, 'clip-split-undo-remove');
    await tester.pump();
    expect(_rowHeight(tester, _part2), full);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  for (final dark in [false, true]) {
    testWidgets('capture removing a part (${dark ? 'dark' : 'light'})',
        (tester) async {
      await _fonts(tester);
      await _openParts(tester, dark: dark);
      final name = dark ? 'a-dark' : 'a-light';
      await _capture(tester, '$name-1-before');
      await _tapKey(tester, 'clip-split-remove-1');
      await tester.pump();
      await tester.pump(PostDeeMotion.stateChange ~/ 2);
      await _capture(tester, '$name-2-half');
      await tester.pumpAndSettle();
      await _capture(tester, '$name-3-settled');
      await _tapKey(tester, 'clip-split-undo-remove');
      await tester.pump();
      await tester.pump(PostDeeMotion.stateChange ~/ 2);
      await _capture(tester, '$name-4-undo-half');
      await tester.pumpAndSettle();
      await _capture(tester, '$name-5-undo-settled');
    });
  }
}
