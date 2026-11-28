import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/notifications/notifications_screen.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';
import 'package:postdee_mobile/features/shared/postdee_motion.dart';

const _directory = String.fromEnvironment('POSTDEE_UI_CAPTURE_DIR');
const _captureKey = ValueKey('notifications-read-capture');
const _marker = ValueKey('notifications-unread-marker');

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

PostDeeNotification _notice(String title, {String? postId}) =>
    PostDeeNotification(
        title: title,
        body: 'Tap to view the result.',
        receivedAt: DateTime.now(),
        postId: postId);

Future<void> _mount(
  WidgetTester tester, {
  PostDeeNotificationCenter? center,
  List<NotificationItem>? items,
  bool reducedMotion = false,
  bool dark = false,
}) async {
  tester.view.physicalSize = const Size(360, 640);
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
            theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
        child: child!,
      ),
      home: NotificationsScreen(
          center: center, items: items, onOpenPost: (_) {}),
    ),
  ));
  await tester.pumpAndSettle();
}

double _markerOpacity(WidgetTester tester, {int at = 0}) =>
    tester.widgetList<PostDeeFade>(find.byKey(_marker)).elementAt(at).opacity;

final _markAllRead = find.descendant(
    of: find.byType(AppBar), matching: find.byType(TextButton));

Color? _titleColor(WidgetTester tester, String title) =>
    tester.widget<Text>(find.text(title)).style?.color;

void main() {
  testWidgets('a row read on screen eases its marker out and its title in',
      (tester) async {
    final first = _notice('First result', postId: 'first');
    final second = _notice('Second result', postId: 'second');
    final center = PostDeeNotificationCenter()
      ..add(first)
      ..add(second);
    await _mount(tester, center: center);

    // First build: no motion, nothing scheduled.
    expect(find.byKey(_marker), findsNWidgets(2));
    expect(_markerOpacity(tester), 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(_titleColor(tester, 'First result'), AppTheme.textPrimary);

    await tester.tap(find.text('First result'));
    await tester.pump();
    expect(center.isUnread(first), isFalse, reason: 'read at once');
    expect(find.byKey(_marker), findsNWidgets(2));

    await tester.pump(PostDeeMotion.stateChange ~/ 2);
    // The list is newest first, so "First result" is the second row.
    final half = _markerOpacity(tester, at: 1);
    expect(half, greaterThan(0));
    expect(half, lessThan(1));
    expect(_markerOpacity(tester), 1, reason: 'the other row stays unread');
    final color = _titleColor(tester, 'First result')!;
    expect(color, isNot(AppTheme.textPrimary));
    expect(color, isNot(AppTheme.textSecondary));

    await tester.pumpAndSettle();
    expect(find.byKey(_marker), findsOneWidget);
    expect(_titleColor(tester, 'First result'), AppTheme.textSecondary);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mark all as read eases every visible row', (tester) async {
    final center = PostDeeNotificationCenter()
      ..add(_notice('First result'))
      ..add(_notice('Second result'));
    await _mount(tester, center: center);
    await tester.tap(_markAllRead);
    await tester.pump();
    await tester.pump(PostDeeMotion.stateChange ~/ 2);
    expect(find.byKey(_marker), findsNWidgets(2));
    for (var at = 0; at < 2; at++) {
      expect(_markerOpacity(tester, at: at), inExclusiveRange(0, 1));
    }
    await tester.pumpAndSettle();
    expect(find.byKey(_marker), findsNothing);
    expect(_markAllRead, findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('reduced motion shows the read look at once', (tester) async {
    final first = _notice('First result', postId: 'first');
    final center = PostDeeNotificationCenter()..add(first);
    await _mount(tester, center: center, reducedMotion: true);
    expect(find.byKey(_marker), findsOneWidget);
    await tester.tap(find.text('First result'));
    await tester.pump();
    expect(find.byKey(_marker), findsNothing);
    expect(_titleColor(tester, 'First result'), AppTheme.textSecondary);
    // Only the tap's own ink is left to finish.
    await tester.pumpAndSettle();
    expect(find.byKey(_marker), findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a reload with other rows plays nothing', (tester) async {
    final center = PostDeeNotificationCenter()..add(_notice('Older'));
    await _mount(tester, center: center);
    center.markAllRead();
    await tester.pumpAndSettle();
    expect(find.byKey(_marker), findsNothing);

    // A new unread row takes the top slot: it shows unread at once and the
    // read row below it does not animate.
    center.add(_notice('Newer'));
    await tester.pump();
    expect(find.byKey(_marker), findsOneWidget);
    expect(_markerOpacity(tester), 1);
    expect(tester.binding.hasScheduledFrame, isFalse);

    // Test lists: another, already read row in the same slot plays nothing.
    await _mount(tester, items: const [
      NotificationItem(
          icon: Icons.notifications_none,
          color: Colors.teal,
          title: 'Unread fixture',
          body: 'Body',
          time: 'Just now',
          isUnread: true),
    ]);
    expect(find.byKey(_marker), findsOneWidget);
    await _mount(tester, items: const [
      NotificationItem(
          icon: Icons.notifications_none,
          color: Colors.teal,
          title: 'Read fixture',
          body: 'Body',
          time: '1 day ago'),
    ]);
    expect(find.byKey(_marker), findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  for (final dark in [false, true]) {
    testWidgets('capture reading a row (${dark ? 'dark' : 'light'})',
        (tester) async {
      await _fonts(tester);
      final center = PostDeeNotificationCenter()
        ..add(_notice('Video partially delivered', postId: 'a'))
        ..add(_notice('Video delivered', postId: 'b'));
      await _mount(tester, center: center, dark: dark);
      final name = dark ? 'c-dark' : 'c-light';
      await _capture(tester, '$name-1-before');
      await tester.tap(find.text('Video delivered'));
      await tester.pump();
      await tester.pump(PostDeeMotion.stateChange ~/ 2);
      await _capture(tester, '$name-2-half');
      await tester.pumpAndSettle();
      await _capture(tester, '$name-3-settled');
    });
  }
}
