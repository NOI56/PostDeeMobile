import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_notice_card.dart';
import 'package:postdee_mobile/features/shared/postdee_toast.dart';
import 'package:postdee_mobile/features/shared/postdee_undo_toast.dart';

final _messengerKey = GlobalKey<ScaffoldMessengerState>();

Widget _app(ThemeMode mode, {double bottomInset = 0}) {
  AppTheme.applyThemeMode(mode);
  return MediaQuery(
    data: MediaQueryData(
      size: const Size(412, 915),
      padding: EdgeInsets.only(top: 24, bottom: bottomInset),
      viewPadding: EdgeInsets.only(top: 24, bottom: bottomInset),
    ),
    child: MaterialApp(
      scaffoldMessengerKey: _messengerKey,
      theme: mode == ThemeMode.dark ? AppTheme.dark : AppTheme.light,
      home: Builder(
        builder: (context) => const Scaffold(body: SizedBox.expand()),
      ),
    ),
  );
}

/// A 412 x 915 phone, the size of the owner's screenshot.
void _phone(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(412, 915)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Rect _card(WidgetTester tester) => tester.getRect(find
    .descendant(of: find.byType(SnackBar), matching: find.byType(Material))
    .first);

Future<void> _show(WidgetTester tester, SnackBar toast) async {
  _messengerKey.currentState!.showSnackBar(toast);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 750));
}

TextStyle _textStyle(WidgetTester tester, String text) => tester
    .widget<RichText>(
        find.descendant(of: find.text(text), matching: find.byType(RichText)))
    .text
    .style!;

void main() {
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.light));

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    final modeName = mode.name;
    for (final tone in PostDeeToastTone.values) {
      testWidgets(
          '$modeName ${tone.name} toast is the notice card with its picture '
          'and mark', (tester) async {
        _phone(tester);
        await tester.pumpWidget(_app(mode));
        await _show(
            tester,
            postDeeToast(const Text('message'),
                icon: Icons.link_rounded, tone: tone));

        final toast = tester.widget<SnackBar>(find.byType(SnackBar));
        expect(toast.behavior, SnackBarBehavior.floating);
        expect(toast.margin, AppTheme.toastMargin);
        // The card draws its own surface, the same for every tone.
        expect(toast.backgroundColor, Colors.transparent);
        final surface = tester.widget<Material>(find.descendant(
            of: find.byKey(const ValueKey('postdee-toast-card')),
            matching: find.byType(Material)));
        expect(surface.color, AppTheme.noticeCard);
        expect(surface.color!.a, 1, reason: 'A toast floats over cards.');
        expect(surface.borderRadius,
            BorderRadius.circular(AppTheme.cardRadius));

        expect(find.byIcon(Icons.link_rounded), findsOneWidget);
        final mark = find.byKey(ValueKey('postdee-toast-icon-${tone.name}'));
        final (icon, fill) = switch (tone) {
          PostDeeToastTone.error => (Icons.close_rounded, AppTheme.dangerFill),
          PostDeeToastTone.success => (
              Icons.check_rounded,
              AppTheme.actionBackground
            ),
          PostDeeToastTone.info => (null, null),
        };
        if (icon == null) {
          expect(find.byType(PostDeeNoticeBadge), findsNothing,
              reason: 'A plain hint is neither good nor bad news.');
        } else {
          final badge = tester.widget<PostDeeNoticeBadge>(mark);
          expect(badge.mark.icon, icon);
          expect(badge.mark.fill, fill);
        }

        final style = _textStyle(tester, 'message');
        expect(style.fontFamily, AppTheme.fontFamily);
        expect(style.fontSize, AppTheme.fontButton);
        expect(style.color, AppTheme.textPrimary);
      });

      testWidgets('$modeName ${tone.name} toast without a picture shows its '
          'tone', (tester) async {
        _phone(tester);
        await tester.pumpWidget(_app(mode));
        await _show(tester, postDeeToast(const Text('message'), tone: tone));
        final mark = find.byKey(ValueKey('postdee-toast-icon-${tone.name}'));
        expect(mark, findsOneWidget);
        expect(find.byType(PostDeeNoticeBadge), findsNothing);
      });
    }
  }

  testWidgets('a picture replaces the tile and keeps the mark',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app(ThemeMode.light));
    await _show(
        tester,
        postDeeToast(const Text('message'),
            picture: const ColoredBox(
                key: ValueKey('clip'),
                color: Colors.black,
                child: SizedBox.square(dimension: 40)),
            tone: PostDeeToastTone.success));
    expect(tester.getSize(find.byKey(const ValueKey('clip'))),
        const Size.square(40));
    expect(find.byType(PostDeeNoticeTile), findsNothing);
    expect(find.byKey(const ValueKey('postdee-toast-icon-success')),
        findsOneWidget);
  });

  testWidgets('the card rises into place and stays there', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app(ThemeMode.light));
    final card = find.byKey(const ValueKey('postdee-toast-card'));
    _messengerKey.currentState!.showSnackBar(postDeeToast(const Text('up')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final start = tester.getRect(card).bottom;
    await tester.pumpAndSettle();
    final rest = tester.getRect(card).bottom;
    expect(start, greaterThan(rest + 10));
    expect(rest, moreOrLessEquals(915 - AppTheme.spaceMd, epsilon: .5));
  });

  testWidgets('with animations off the card is in place at once',
      (tester) async {
    _phone(tester);
    AppTheme.applyThemeMode(ThemeMode.light);
    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: _messengerKey,
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!),
      home: const Scaffold(body: SizedBox.expand()),
    ));
    _messengerKey.currentState!.showSnackBar(postDeeToast(const Text('still'),
        icon: Icons.link_rounded, tone: PostDeeToastTone.success));
    await tester.pump();
    final card = find.byKey(const ValueKey('postdee-toast-card'));
    final first = tester.getRect(card);
    await tester.pumpAndSettle();
    expect(tester.getRect(card), first);
  });

  testWidgets('on a wide window the card stays a card in the middle',
      (tester) async {
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AppTheme.applyThemeMode(ThemeMode.light);
    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: _messengerKey,
      theme: AppTheme.light,
      home: const Scaffold(body: SizedBox.expand()),
    ));
    await _show(tester, postDeeToast(const Text('message')));
    final card =
        tester.getRect(find.byKey(const ValueKey('postdee-toast-card')));
    expect(card.width, postDeeToastMaxWidth);
    expect(card.center.dx, 720);
  });

  testWidgets('on a wide window the page beside the card takes clicks',
      (tester) async {
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AppTheme.applyThemeMode(ThemeMode.light);
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: _messengerKey,
      theme: AppTheme.light,
      home: Scaffold(
          body: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
              child: const SizedBox.expand())),
    ));
    for (final (margin, bottom) in [
      (AppTheme.toastMargin, 12.0),
      (postDeeToastAboveButtonsMargin, 90.0),
    ]) {
      await _show(tester, postDeeToast(const Text('wide'), margin: margin));
      final card =
          tester.getRect(find.byKey(const ValueKey('postdee-toast-card')));
      expect(900 - card.bottom, moreOrLessEquals(bottom, epsilon: .5));
      taps = 0;
      await tester.tapAt(card.centerLeft - const Offset(60, 0));
      await tester.tapAt(card.centerRight + const Offset(60, 0));
      expect(taps, 2);
      _messengerKey.currentState!.hideCurrentSnackBar();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a long button label goes under the message', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app(ThemeMode.light));
    for (final (label, below) in [
      ('เลิกทำ', false),
      ('Tingnan ang lahat ng plano', true),
    ]) {
      await _show(
          tester,
          postDeeToast(const Text('ช่องทางนี้ใช้ได้เมื่อสมัครแพ็กเกจ'),
              actionLabel: label, onAction: () {}));
      final message = tester
          .getRect(find.text('ช่องทางนี้ใช้ได้เมื่อสมัครแพ็กเกจ'));
      final button = tester.getRect(find.text(label));
      expect(button.top >= message.bottom, below, reason: label);
      expect(tester.takeException(), isNull);
      _messengerKey.currentState!.hideCurrentSnackBar();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('every action label is the app green', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app(ThemeMode.light));
    for (final tone in PostDeeToastTone.values) {
      var taps = 0;
      _messengerKey.currentState!.hideCurrentSnackBar();
      await _show(
          tester,
          postDeeToast(const Text('message'),
              tone: tone, actionLabel: 'ดูแพ็กเกจ', onAction: () => taps++));
      final action = tester.widget<SnackBarAction>(find.byType(SnackBarAction));
      expect(action.textColor, AppTheme.accentCyanInk, reason: tone.name);
      await tester.tap(find.text('ดูแพ็กเกจ'));
      await tester.pump();
      expect(taps, 1);
      await tester.pumpAndSettle();
      expect(find.text('message'), findsNothing,
          reason: 'Using the button puts the toast away.');
    }
  });

  testWidgets(
      'a toast with an action stays longer than a plain one, then leaves '
      'by itself', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app(ThemeMode.light));
    await _show(
        tester,
        postDeeToast(const Text('message'),
            actionLabel: 'ดูแพ็กเกจ', onAction: () {}));
    final toast = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(toast.persist, isFalse);
    expect(toast.duration, postDeeActionToastDuration);
    await tester.pump(const Duration(seconds: 9));
    expect(find.text('message'), findsOneWidget,
        reason: 'There is time to read it and reach the button.');
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('message'), findsNothing);

    await _show(tester, postDeeToast(const Text('plain')));
    expect(tester.widget<SnackBar>(find.byType(SnackBar)).duration,
        const Duration(milliseconds: 4000));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('plain'), findsNothing);
  });

  testWidgets('a caller can still keep a toast until it is used',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app(ThemeMode.light));
    await _show(
        tester,
        postDeeToast(const Text('kept'),
            actionLabel: 'ดูแพ็กเกจ', onAction: () {}, persist: true));
    await tester.pump(const Duration(seconds: 30));
    expect(find.text('kept'), findsOneWidget);
    _messengerKey.currentState!.hideCurrentSnackBar();
    await tester.pumpAndSettle();
  });

  testWidgets('the toast floats above the system navigation buttons',
      (tester) async {
    // 48 dp is the 3-button navigation bar the old full-width bar covered.
    _phone(tester);
    await tester.pumpWidget(_app(ThemeMode.light, bottomInset: 48));
    await _show(
        tester,
        postDeeToast(const Text('ยังโหลดราคาแพ็กเกจนี้ไม่ได้ กรุณาลองใหม่'),
            tone: PostDeeToastTone.error));

    final card = _card(tester);
    expect(card.left, AppTheme.spaceLg);
    expect(card.right, 412 - AppTheme.spaceLg);
    expect(card.bottom, lessThanOrEqualTo(915 - 48 - AppTheme.spaceMd));
  });

  testWidgets('a bare SnackBar takes the plain notice card look',
      (tester) async {
    _phone(tester);
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      await tester.pumpWidget(_app(mode));
      _messengerKey.currentState!.hideCurrentSnackBar();
      await _show(tester, const SnackBar(content: Text('bare')));
      final theme = Theme.of(tester.element(find.text('bare')));
      expect(theme.snackBarTheme.behavior, SnackBarBehavior.floating);
      expect(theme.snackBarTheme.backgroundColor, AppTheme.noticeCard);
      expect(theme.snackBarTheme.insetPadding, AppTheme.toastMargin);
      expect(_textStyle(tester, 'bare').color, AppTheme.textPrimary);
      final card = _card(tester);
      expect(card.left, AppTheme.spaceLg, reason: mode.name);
      _messengerKey.currentState!.hideCurrentSnackBar();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('the undo toast is a success toast with its Undo button',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app(ThemeMode.light));
    var undone = 0;
    showPostDeeUndoToast(
      tester.element(find.byType(Scaffold)),
      message: 'ลบแล้ว',
      onUndo: () => undone++,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));

    final toast = tester.widget<SnackBar>(
        find.byKey(const ValueKey('postdee-undo-toast')));
    expect(toast.duration, const Duration(milliseconds: 4500));
    expect(toast.persist, isFalse);
    expect(toast.margin, const EdgeInsets.fromLTRB(16, 0, 16, 90));
    expect(find.byKey(const ValueKey('postdee-toast-icon-success')),
        findsOneWidget);
    await tester.tap(find.text('เลิกทำ'));
    await tester.pump();
    expect(undone, 1);
  });

  test('screens build bottom toasts with postDeeToast only', () {
    // A hand-made SnackBar skips the card, picture and mark the owner chose
    // (2026-12-22). Use postDeeToast(...) or showPostDeeUndoToast(...).
    final construction = RegExp(r'(?<![A-Za-z_])(?:const\s+)?SnackBar\(');
    final offenders = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final path = entity.path.replaceAll(r'\', '/');
      if (path.endsWith('lib/features/shared/postdee_toast.dart')) continue;
      final source = entity.readAsStringSync();
      for (final match in construction.allMatches(source)) {
        final line = '\n'.allMatches(source.substring(0, match.start)).length;
        offenders.add('$path:${line + 1}');
      }
    }
    expect(offenders, isEmpty,
        reason: 'Build bottom toasts with postDeeToast from '
            'lib/features/shared/postdee_toast.dart.');
  });

  test('every toast says what it is about', () {
    // The picture is the point of the card (owner's pick 2026-12-22): give
    // each toast an `icon:` or, better, the `picture:` of the thing itself.
    final call = RegExp(r'\b(?:postDeeToast|showPostDeeUndoToast)\(');
    final offenders = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final path = entity.path.replaceAll(r'\', '/');
      if (path.endsWith('lib/features/shared/postdee_toast.dart') ||
          path.endsWith('lib/features/shared/postdee_undo_toast.dart')) {
        continue;
      }
      final source = entity.readAsStringSync();
      final starts = [for (final match in call.allMatches(source)) match.start];
      for (final (index, start) in starts.indexed) {
        // Every argument sits within a few lines of the call.
        final next =
            index + 1 < starts.length ? starts[index + 1] : source.length;
        final end = [next, start + 1200, source.length]
            .reduce((a, b) => a < b ? a : b);
        final text = source.substring(start, end);
        if (text.contains('icon:') || text.contains('picture:')) continue;
        final line = '\n'.allMatches(source.substring(0, start)).length;
        offenders.add('$path:${line + 1}');
      }
    }
    expect(offenders, isEmpty);
  });
}
