import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/app.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/profile/profile_screen.dart';

// A POCO M6 Pro: 1080x2400 at 2.75, with 3-button system navigation
// (about 47 logical pixels tall) under the app.
const _pocoSize = Size(1080, 2400);
const _pocoRatio = 2.75;
const _threeButtonInset = FakeViewPadding(top: 110, bottom: 130);
const _gestureInset = FakeViewPadding(top: 110, bottom: 66);

Finder _navSurface() => find.byKey(const ValueKey('postdee-nav-surface'));

Finder _navButton(String label) => find.descendant(
      of: find.byKey(const ValueKey('postdee-reference-bottom-nav')),
      matching: find.bySemanticsLabel(label),
    );

Future<double> _clearanceFor(
    WidgetTester tester, EdgeInsets padding) async {
  late double clearance;
  await tester.pumpWidget(MediaQuery(
    data: MediaQueryData(padding: padding),
    child: Builder(builder: (context) {
      clearance = AppTheme.navClearance(context);
      return const SizedBox.shrink();
    }),
  ));
  return clearance;
}

Future<void> _scrollToEnd(WidgetTester tester, Finder scrollable) async {
  for (var i = 0; i < 6; i++) {
    await tester.drag(scrollable, const Offset(0, -1200));
    await tester.pumpAndSettle();
  }
}

void _usePoco(WidgetTester tester, FakeViewPadding inset) {
  tester.view.physicalSize = _pocoSize;
  tester.view.devicePixelRatio = _pocoRatio;
  tester.view.padding = inset;
  tester.view.viewPadding = inset;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPadding);
  addTearDown(tester.view.resetViewPadding);
}

void main() {
  testWidgets('nav clearance keeps gesture phones and grows for 3 buttons',
      (tester) async {
    // Inside the shell body, bottom padding is the nav: 84 + system inset.
    expect(await _clearanceFor(tester, EdgeInsets.zero), AppTheme.navOverlap);
    expect(
        await _clearanceFor(
            tester, const EdgeInsets.only(bottom: AppTheme.navBarHeight + 24)),
        AppTheme.navOverlap);
    expect(
        await _clearanceFor(
            tester, const EdgeInsets.only(bottom: AppTheme.navBarHeight + 48)),
        AppTheme.navBarHeight + 48 + AppTheme.navClearanceGap);
  });

  for (final inset in [_threeButtonInset, _gestureInset]) {
    final label = identical(inset, _threeButtonInset) ? '3-button' : 'gesture';
    testWidgets('Home and Account end above the nav with $label navigation',
        (tester) async {
      _usePoco(tester, inset);
      final languageController =
          PostDeeLanguageController(initialLocale: const Locale('en'));
      final sessionStore = PostDeeAuthSessionStore.instance;
      sessionStore.signIn(const AuthSession(
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ));
      addTearDown(() {
        sessionStore.clear();
        languageController.dispose();
      });

      await tester.pumpWidget(
          PostDeeApp(languageController: languageController));
      await tester.pumpAndSettle();

      final homeLastCard =
          find.byKey(const ValueKey('home-link-in-bio-shortcut'));
      await _scrollToEnd(
          tester,
          find
              .ancestor(of: homeLastCard, matching: find.byType(Scrollable))
              .first);
      expect(tester.getBottomLeft(homeLastCard).dy,
          lessThanOrEqualTo(tester.getTopLeft(_navSurface()).dy));

      await tester.tap(_navButton('Account'));
      await tester.pumpAndSettle();
      final deleteAccount =
          find.widgetWithText(OutlinedButton, 'Delete account');
      await _scrollToEnd(
          tester,
          find
              .descendant(
                  of: find.byType(ProfileScreen),
                  matching: find.byType(Scrollable))
              .first);
      expect(tester.getBottomLeft(deleteAccount).dy,
          lessThanOrEqualTo(tester.getTopLeft(_navSurface()).dy));
      expect(tester.takeException(), isNull);
    });
  }
}
