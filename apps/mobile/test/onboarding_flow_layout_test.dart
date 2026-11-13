import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/onboarding/onboarding_flow.dart';
import 'package:postdee_mobile/features/onboarding/onboarding_step_art.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'onboarding_english_test.dart';

final _content = find.byKey(const ValueKey('onboarding-content'));
final _next = find.byKey(const ValueKey('onboarding-next'));
final _back = find.byKey(const ValueKey('onboarding-back'));
final _progress = find.byKey(const ValueKey('onboarding-progress'));
final _cue = find.byKey(const ValueKey('onboarding-scroll-cue'));

double _contrast(Color a, Color b) {
  final first = a.computeLuminance();
  final second = b.computeLuminance();
  return first > second
      ? (first + .05) / (second + .05)
      : (second + .05) / (first + .05);
}

void _useSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _swipe(WidgetTester tester, double dx) async {
  await tester.fling(find.byType(PageView), Offset(dx, 0), 1200);
  await tester.pumpAndSettle();
}

String _progressLabel(WidgetTester tester) =>
    tester.getSemantics(_progress).label;

double _cueOpacity(WidgetTester tester) =>
    tester.widget<AnimatedOpacity>(_cue).opacity;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.light));

  testWidgets('swiping moves between steps without finishing', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      _useSize(tester, const Size(412, 915));
      final fixture = OnboardingEnglishFixture();
      await fixture.mount(tester);
      expect(_progressLabel(tester), 'Step 1 of 3');
      await _swipe(tester, -300);
      expect(find.text(onboardingEnglishTitles[1]), findsOneWidget);
      expect(_progressLabel(tester), 'Step 2 of 3');
      expect(_back, findsOneWidget);
      await _swipe(tester, -300);
      expect(find.text(onboardingEnglishTitles[2]), findsOneWidget);
      expect(_progressLabel(tester), 'Step 3 of 3');
      expect(find.text('Get started'), findsOneWidget);
      await _swipe(tester, -300);
      expect(find.text(onboardingEnglishTitles[2]), findsOneWidget);
      expect(fixture.finished, 0);
      await _swipe(tester, 300);
      expect(find.text(onboardingEnglishTitles[1]), findsOneWidget);
      expect(_progressLabel(tester), 'Step 2 of 3');
      expect(find.text('Next'), findsOneWidget);
      expect(_content, findsOneWidget);
      expect(fixture.finished, 0);
      await fixture.close(tester);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('system back returns to the previous step, not on step 1',
      (tester) async {
    final platformCalls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform, (call) async {
      platformCalls.add(call.method);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    final fixture = OnboardingEnglishFixture();
    await fixture.mount(tester);
    await nextOnboardingEnglish(tester);
    expect(find.text(onboardingEnglishTitles[1]), findsOneWidget);
    platformCalls.clear();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(onboardingEnglishTitles[0]), findsOneWidget);
    expect(_back, findsNothing);
    expect(fixture.finished, 0);
    expect(platformCalls, isNot(contains('SystemNavigator.pop')));
    final popScope = tester.widget<PopScope>(find.descendant(
        of: find.byType(OnboardingFlow),
        matching: find.byWidgetPredicate((widget) => widget is PopScope)));
    expect(popScope.canPop, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(platformCalls, contains('SystemNavigator.pop'));
    expect(find.text(onboardingEnglishTitles[0]), findsOneWidget);
    expect(fixture.finished, 0);
    await fixture.close(tester);
  });

  for (final locale in const [Locale('th'), Locale('en')]) {
    testWidgets(
        'art and title stay at the same height on every step '
        '(${locale.languageCode})', (tester) async {
      _useSize(tester, const Size(412, 915));
      final fixture = OnboardingEnglishFixture(locale: locale);
      await fixture.mount(tester);
      final titles = locale.languageCode == 'th'
          ? onboardingThaiTitles
          : onboardingEnglishTitles;
      double? artTop;
      double? titleTop;
      for (var step = 0; step < 3; step++) {
        final position = tester.state<ScrollableState>(find.descendant(
            of: _content, matching: find.byType(Scrollable))).position;
        expect(position.maxScrollExtent, 0,
            reason: 'step ${step + 1} should fit without scrolling');
        final art = tester.getTopLeft(find.byType(OnboardingStepArt)).dy;
        final title = tester.getTopLeft(find.text(titles[step])).dy;
        artTop ??= art;
        titleTop ??= title;
        expect(art, closeTo(artTop, .5), reason: 'art on step ${step + 1}');
        expect(title, closeTo(titleTop, .5),
            reason: 'title on step ${step + 1}');
        if (step < 2) await nextOnboardingEnglish(tester);
      }
      await fixture.close(tester);
    });
  }

  testWidgets('scroll cue shows only while the content can scroll further',
      (tester) async {
    _useSize(tester, const Size(320, 568));
    final fixture =
        OnboardingEnglishFixture(locale: const Locale('th'), scale: 1.3);
    await fixture.mount(tester);
    expect(_cueOpacity(tester), 1);
    final scroll = find.descendant(of: _content, matching: find.byType(Scrollable));
    await tester.drag(scroll, const Offset(0, -2000));
    await tester.pumpAndSettle();
    final position = tester.state<ScrollableState>(scroll).position;
    expect(position.extentAfter, 0);
    expect(_cueOpacity(tester), 0);
    await fixture.close(tester);
  });

  testWidgets('scroll cue stays hidden when the content fits', (tester) async {
    _useSize(tester, const Size(412, 915));
    final fixture = OnboardingEnglishFixture(locale: const Locale('th'));
    await fixture.mount(tester);
    for (var step = 0; step < 3; step++) {
      expect(_cueOpacity(tester), 0, reason: 'step ${step + 1}');
      if (step < 2) await nextOnboardingEnglish(tester);
    }
    await fixture.close(tester);
  });

  for (final dark in [false, true]) {
    testWidgets(
        'inactive progress dots reach 3:1 on the page '
        '(${dark ? 'dark' : 'light'})', (tester) async {
      final fixture = OnboardingEnglishFixture(dark: dark);
      await fixture.mount(tester);
      final dots = tester
          .widgetList<AnimatedContainer>(find.descendant(
              of: _progress, matching: find.byType(AnimatedContainer)))
          .map((dot) => (dot.decoration! as BoxDecoration).color!)
          .toList();
      expect(dots, hasLength(3));
      final active = dots.first;
      final inactive = dots.skip(1).toSet();
      expect(inactive, hasLength(1));
      expect(inactive.single, isNot(active));
      for (final stop in AppTheme.screenGradient.colors) {
        expect(_contrast(inactive.single, stop), greaterThanOrEqualTo(3),
            reason: 'against $stop');
      }
      await fixture.close(tester);
    });
  }

  testWidgets('Next is a text-only button and both actions are 48dp or more',
      (tester) async {
    final fixture = OnboardingEnglishFixture();
    await fixture.mount(tester);
    expect(find.descendant(of: _next, matching: find.byType(Icon)),
        findsNothing);
    await nextOnboardingEnglish(tester);
    for (final action in [_next, _back]) {
      final size = tester.getSize(action);
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }
    await fixture.close(tester);
  });

  testWidgets('with animations disabled Next jumps within one pump',
      (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      final fixture = OnboardingEnglishFixture();
      await fixture.mount(tester);
      await tester.tap(_next);
      await tester.pump();
      expect(find.text(onboardingEnglishTitles[1]), findsOneWidget);
      expect(_progressLabel(tester), 'Step 2 of 3');
      await tester.tap(_back);
      await tester.pump();
      expect(find.text(onboardingEnglishTitles[0]), findsOneWidget);
      expect(_progressLabel(tester), 'Step 1 of 3');
      await fixture.close(tester);
    } finally {
      semantics.dispose();
    }
  });
}
