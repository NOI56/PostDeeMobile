import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_status_sheet.dart';

// A POCO M6 Pro: 1080x2400 at 2.75, with 3-button system navigation
// (about 47 logical pixels tall) drawn over the app on edge-to-edge Android.
const _pocoSize = Size(1080, 2400);
const _pocoRatio = 2.75;
const _threeButtonInset = FakeViewPadding(top: 110, bottom: 130);

const _primaryKey = ValueKey('status-sheet-primary');
const _secondaryKey = ValueKey('status-sheet-secondary');

void _usePoco(WidgetTester tester, {FakeViewPadding? inset}) {
  tester.view.physicalSize = _pocoSize;
  tester.view.devicePixelRatio = _pocoRatio;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  if (inset != null) {
    tester.view.padding = inset;
    tester.view.viewPadding = inset;
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
  }
}

Future<void> _open(
  WidgetTester tester, {
  required String primary,
  String? secondary,
}) async {
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    locale: const Locale('th'),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showPostDeeStatusSheet(
            context,
            data: PostDeeStatusSheetData(
              icon: Icons.content_cut_rounded,
              iconColor: AppTheme.accentCyanInk,
              iconTint: AppTheme.mint,
              title: 'Title',
              body: 'Body',
              primaryLabel: primary,
              secondaryLabel: secondary,
              primaryKey: _primaryKey,
              secondaryKey: _secondaryKey,
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('short labels keep the two buttons side by side',
      (tester) async {
    _usePoco(tester);
    await _open(tester, primary: 'Go', secondary: 'Back');

    final primary = tester.getRect(find.byKey(_primaryKey));
    final secondary = tester.getRect(find.byKey(_secondaryKey));
    expect(primary.top, moreOrLessEquals(secondary.top, epsilon: 0.5));
    expect(secondary.right, lessThan(primary.left));
  });

  testWidgets(
      'a label that would break in two puts the buttons one above the other',
      (tester) async {
    _usePoco(tester);
    // The owner's POCO, 2026-12-16: "ใช้กับทุกช่องทาง" broke into two lines
    // in its half-width button beside "แก้ไขต่อ".
    await _open(tester,
        primary: 'Use everywhere', secondary: 'Back');

    final primary = tester.getRect(find.byKey(_primaryKey));
    final secondary = tester.getRect(find.byKey(_secondaryKey));
    expect(secondary.bottom, lessThan(primary.top));
    expect(primary.width, moreOrLessEquals(secondary.width, epsilon: 0.5));
    expect(primary.left, moreOrLessEquals(secondary.left, epsilon: 0.5));

    // Full width, the label stays on one line.
    final label = tester.renderObject<RenderParagraph>(
        find.text('Use everywhere'));
    final lineHeight =
        label.getFullHeightForCaret(const TextPosition(offset: 0));
    expect(label.size.height, lessThan(lineHeight * 1.5));
  });

  testWidgets('button labels are centred, also when they wrap',
      (tester) async {
    _usePoco(tester);
    await _open(tester, primary: 'Use on every channel', secondary: 'Back');

    for (final label in ['Use on every channel', 'Back']) {
      expect(tester.widget<Text>(find.text(label)).textAlign, TextAlign.center,
          reason: label);
    }
  });

  testWidgets('the card stays above the phone\'s own navigation buttons',
      (tester) async {
    _usePoco(tester, inset: _threeButtonInset);
    await _open(tester, primary: 'Go', secondary: 'Back');

    final screenHeight = _pocoSize.height / _pocoRatio;
    final navTop = screenHeight - _threeButtonInset.bottom / _pocoRatio;
    final card =
        tester.getRect(find.byKey(const ValueKey('postdee-system-status-sheet')));
    expect(card.bottom, lessThanOrEqualTo(navTop - 18 + 0.5));
  });
}
