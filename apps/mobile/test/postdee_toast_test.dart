import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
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
      testWidgets('$modeName ${tone.name} toast is a tinted floating card',
          (tester) async {
        _phone(tester);
        await tester.pumpWidget(_app(mode));
        await _show(tester, postDeeToast(const Text('message'), tone: tone));

        final (icon, ink, background, border) = switch (tone) {
          PostDeeToastTone.error => (
              Icons.error_rounded,
              AppTheme.danger,
              AppTheme.toastErrorBackground,
              AppTheme.toastErrorBorder,
            ),
          PostDeeToastTone.success => (
              Icons.check_circle_rounded,
              AppTheme.statusDoneInk,
              AppTheme.toastSuccessBackground,
              AppTheme.toastSuccessBorder,
            ),
          PostDeeToastTone.info => (
              Icons.info_rounded,
              AppTheme.statusNeutralInk,
              AppTheme.toastInfoBackground,
              AppTheme.toastInfoBorder,
            ),
        };
        final toast = tester.widget<SnackBar>(find.byType(SnackBar));
        expect(toast.behavior, SnackBarBehavior.floating);
        expect(toast.margin, AppTheme.toastMargin);
        expect(toast.backgroundColor, background);
        expect(toast.backgroundColor!.a, 1,
            reason: 'A toast floats over cards, so its tint is opaque.');
        final shape = toast.shape! as RoundedRectangleBorder;
        expect(shape.side.color, border);
        expect(shape.borderRadius,
            BorderRadius.circular(AppTheme.radiusMd));

        final iconWidget = tester.widget<Icon>(
            find.byKey(ValueKey('postdee-toast-icon-${tone.name}')));
        expect(iconWidget.icon, icon);
        expect(iconWidget.color, ink);

        final style = _textStyle(tester, 'message');
        expect(style.fontFamily, AppTheme.fontFamily);
        expect(style.fontSize, AppTheme.fontButton);
        expect(style.color, AppTheme.textPrimary);
      });
    }
  }

  testWidgets('action labels use the tone ink, or green on a neutral toast',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app(ThemeMode.light));
    for (final (tone, ink) in [
      (PostDeeToastTone.error, AppTheme.danger),
      (PostDeeToastTone.success, AppTheme.statusDoneInk),
      (PostDeeToastTone.info, AppTheme.accentCyanInk),
    ]) {
      var taps = 0;
      _messengerKey.currentState!.hideCurrentSnackBar();
      await _show(
          tester,
          postDeeToast(const Text('message'),
              tone: tone, actionLabel: 'ดูแพ็กเกจ', onAction: () => taps++));
      final action = tester.widget<SnackBarAction>(find.byType(SnackBarAction));
      expect(action.textColor, ink, reason: tone.name);
      await tester.tap(find.text('ดูแพ็กเกจ'));
      await tester.pump();
      expect(taps, 1);
      await tester.pumpAndSettle();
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

  testWidgets('a bare SnackBar takes the neutral floating toast look',
      (tester) async {
    _phone(tester);
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      await tester.pumpWidget(_app(mode));
      _messengerKey.currentState!.hideCurrentSnackBar();
      await _show(tester, const SnackBar(content: Text('bare')));
      final theme = Theme.of(tester.element(find.text('bare')));
      expect(theme.snackBarTheme.behavior, SnackBarBehavior.floating);
      expect(theme.snackBarTheme.backgroundColor, AppTheme.toastInfoBackground);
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
    expect(toast.backgroundColor, AppTheme.toastSuccessBackground);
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
    // A hand-made SnackBar skips the tone icon and tint the owner chose
    // (2026-12-01). Use postDeeToast(...) or showPostDeeUndoToast(...).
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
}
