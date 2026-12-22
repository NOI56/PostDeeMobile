import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/publish_schedule_panel.dart';

void main() {
  setUp(() {
    AppTheme.applyThemeMode(ThemeMode.dark);
  });

  tearDown(() {
    AppTheme.applyThemeMode(ThemeMode.dark);
  });

  test('uses a Thai-friendly font stack', () {
    final theme = AppTheme.dark;
    final bodyStyle = theme.textTheme.bodyMedium;

    // Anuphan is the handoff design font; Prompt stays bundled as fallback.
    expect(bodyStyle?.fontFamily, 'Anuphan');
    expect(bodyStyle?.fontFamilyFallback, contains('Prompt'));
    expect(bodyStyle?.fontFamilyFallback, contains('Noto Sans Thai'));
  });

  test('uiFont carries the same font stack as the theme text', () {
    // Button and DefaultTextStyle styles replace the theme style, so they
    // must bring the app font with them.
    final bodyStyle = AppTheme.light.textTheme.bodyMedium!;
    final style =
        AppTheme.uiFont(fontSize: AppTheme.fontBody, fontWeight: FontWeight.w700);

    expect(style.fontFamily, bodyStyle.fontFamily);
    expect(style.fontFamilyFallback, bodyStyle.fontFamilyFallback);
    expect(style.fontSize, AppTheme.fontBody);
    expect(style.fontWeight, FontWeight.w700);
  });

  testWidgets('a button using uiFont renders its label in the app font',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: FilledButton(
          onPressed: () {},
          style: FilledButton.styleFrom(
            textStyle: AppTheme.uiFont(
                fontSize: AppTheme.fontBody, fontWeight: FontWeight.w700),
          ),
          child: const Text('Save'),
        ),
      ),
    ));

    final label = tester.widget<RichText>(
        find.descendant(of: find.text('Save'), matching: find.byType(RichText)));
    expect(label.text.style?.fontFamily, 'Anuphan');
  });

  test('dark surfaces are near-black, cards one step lighter', () {
    // Owner 2026-12-22: the green-tinted dark mode looked odd.
    expect(AppTheme.pitchBlack, const Color(0xFF0A0A0A));
    expect(AppTheme.navSurface, const Color(0xFF121212));
    expect(AppTheme.glass, const Color(0xFF181818));
    expect(AppTheme.sheetScrim, const Color(0x80000000));
    expect(
      AppTheme.panelGradient.colors,
      const [
        Color(0xFF181818),
        Color(0xFF212121),
      ],
    );
    // One flat page colour: the old gradient had a greener middle band.
    expect(AppTheme.screenGradient.colors.toSet(), {AppTheme.pitchBlack});
  });

  test('dark neutrals carry no colour tint', () {
    final scheme = AppTheme.dark.colorScheme;
    final neutrals = <String, Color>{
      'pitchBlack': AppTheme.pitchBlack,
      'ink': AppTheme.ink,
      'midnight': AppTheme.midnight,
      'charcoal': AppTheme.charcoal,
      'glass': AppTheme.glass,
      'glassDeep': AppTheme.glassDeep,
      'border': AppTheme.border,
      'borderSoft': AppTheme.borderSoft,
      'textPrimary': AppTheme.textPrimary,
      'textSecondary': AppTheme.textSecondary,
      'textMuted': AppTheme.textMuted,
      'navSurface': AppTheme.navSurface,
      'navBorder': AppTheme.navBorder,
      'navInactive': AppTheme.navInactive,
      'track': AppTheme.track,
      'statusNeutralBackground': AppTheme.statusNeutralBackground,
      'statusNeutralInk': AppTheme.statusNeutralInk,
      'noticeCard': AppTheme.noticeCard,
      'sheetScrim': AppTheme.sheetScrim,
      'videoStage': AppTheme.videoStage,
      'videoStageLoading': AppTheme.videoStageLoading,
      // Material draws dialogs, menus, switches and list subtitles from these.
      'scheme.surface': scheme.surface,
      'scheme.onSurface': scheme.onSurface,
      'scheme.onSurfaceVariant': scheme.onSurfaceVariant,
      'scheme.outline': scheme.outline,
      'scheme.outlineVariant': scheme.outlineVariant,
      'scheme.surfaceDim': scheme.surfaceDim,
      'scheme.surfaceBright': scheme.surfaceBright,
      'scheme.surfaceContainerLowest': scheme.surfaceContainerLowest,
      'scheme.surfaceContainerLow': scheme.surfaceContainerLow,
      'scheme.surfaceContainer': scheme.surfaceContainer,
      'scheme.surfaceContainerHigh': scheme.surfaceContainerHigh,
      'scheme.surfaceContainerHighest': scheme.surfaceContainerHighest,
      'scheme.inverseSurface': scheme.inverseSurface,
      'scheme.onInverseSurface': scheme.onInverseSurface,
    };
    for (final entry in neutrals.entries) {
      final color = entry.value;
      expect(color.r == color.g && color.g == color.b, isTrue,
          reason: '${entry.key} is $color');
    }
  });

  test('dark text reads on every dark surface', () {
    for (final surface in [
      AppTheme.pitchBlack,
      AppTheme.navSurface,
      AppTheme.glass,
      AppTheme.glassDeep,
    ]) {
      for (final text in [
        AppTheme.textPrimary,
        AppTheme.textSecondary,
        AppTheme.textMuted,
        AppTheme.accentCyanInk,
      ]) {
        expect(_contrast(text, surface), greaterThanOrEqualTo(4.5),
            reason: '$text on $surface');
      }
    }
  });

  test('a floating notice stands out from the dark cards and reads', () {
    expect(AppTheme.noticeCard.computeLuminance(),
        greaterThan(AppTheme.glass.computeLuminance()));
    for (final text in [
      AppTheme.textPrimary,
      AppTheme.textSecondary,
      AppTheme.accentCyanInk,
    ]) {
      expect(_contrast(text, AppTheme.noticeCard), greaterThanOrEqualTo(4.5),
          reason: '$text on the notice card');
    }
  });

  test('light mode keeps its scrim and video stage', () {
    AppTheme.applyThemeMode(ThemeMode.light);

    expect(AppTheme.sheetScrim, const Color(0x800A120E));
    expect(AppTheme.videoStage, const Color(0xFF07120D));
    expect(AppTheme.videoStageLoading, const Color(0xFF27483A));
  });

  test('switches shared theme colors to the Claude mint palette', () {
    AppTheme.applyThemeMode(ThemeMode.light);

    expect(AppTheme.isLightMode, isTrue);
    expect(AppTheme.light.brightness, Brightness.light);
    expect(AppTheme.pitchBlack, const Color(0xFFF2F5F2));
    expect(AppTheme.textPrimary, const Color(0xFF15211A));
    // The selected tab label uses the ink green; the brand green read 3.39:1.
    expect(AppTheme.navActive, const Color(0xFF076749));
    expect(
      AppTheme.panelGradient.colors,
      const [
        Color(0xFFFFFFFF),
        Color(0xFFF2F7F3),
      ],
    );
  });

  test('bundles Anuphan font assets for consistent Thai rendering', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();

    expect(pubspec, contains('family: Anuphan'));
    expect(
      File('assets/fonts/anuphan/Anuphan-Regular.ttf').existsSync(),
      isTrue,
    );
    expect(File('assets/fonts/anuphan/Anuphan-Bold.ttf').existsSync(), isTrue);
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    final name = mode.name;

    test('$name outlined buttons fill with the card surface', () {
      AppTheme.applyThemeMode(mode);
      final theme = mode == ThemeMode.light ? AppTheme.light : AppTheme.dark;
      final style = theme.outlinedButtonTheme.style!;

      // Without a fill the light border all but vanished on the page
      // background, so a secondary button reads as a small card instead.
      expect(style.backgroundColor!.resolve(const <WidgetState>{}),
          theme.cardTheme.color);
      expect(style.backgroundColor!.resolve(const <WidgetState>{}),
          AppTheme.glass);
      expect(style.side!.resolve(const <WidgetState>{})!.color,
          AppTheme.border);
    });

    test('$name selected chips pair mint with the selected outline', () {
      AppTheme.applyThemeMode(mode);
      final theme = mode == ThemeMode.light ? AppTheme.light : AppTheme.dark;
      final chip = theme.chipTheme;
      final side = chip.side! as WidgetStateBorderSide;

      expect(chip.selectedColor, AppTheme.mint);
      expect(side.resolve(const {WidgetState.selected})!.color,
          AppTheme.selectedOutline);
      expect(side.resolve(const <WidgetState>{})!.color, AppTheme.border);
    });

    testWidgets('$name schedule picker chip uses the shared selected look',
        (tester) async {
      AppTheme.applyThemeMode(mode);
      Future<BoxDecoration> decorationOf({required bool selected}) async {
        await tester.pumpWidget(MaterialApp(
          theme: mode == ThemeMode.light ? AppTheme.light : AppTheme.dark,
          home: Scaffold(
            body: Center(
              child: PublishSchedulePickerChip(
                key: const ValueKey('picker'),
                label: 'Today',
                isSelected: selected,
                onPressed: () {},
              ),
            ),
          ),
        ));
        return tester
            .widget<DecoratedBox>(find
                .descendant(
                    of: find.byKey(const ValueKey('picker')),
                    matching: find.byType(DecoratedBox))
                .first)
            .decoration as BoxDecoration;
      }

      final selected = await decorationOf(selected: true);
      expect(selected.color, AppTheme.mint);
      expect((selected.border! as Border).top.color, AppTheme.selectedOutline);
      final unselected = await decorationOf(selected: false);
      expect(unselected.color, AppTheme.glassDeep);
      expect((unselected.border! as Border).top.color, AppTheme.border);
    });

    test('$name danger and warning read on app surfaces', () {
      AppTheme.applyThemeMode(mode);

      for (final surface in [AppTheme.glass, AppTheme.pitchBlack]) {
        expect(_contrast(AppTheme.danger, surface),
            greaterThanOrEqualTo(4.5),
            reason: 'danger on $surface');
        expect(_contrast(AppTheme.warning, surface),
            greaterThanOrEqualTo(4.5),
            reason: 'warning on $surface');
      }
      final problemTint =
          Color.alphaBlend(AppTheme.statusProblemBackground, AppTheme.glass);
      final waitingTint =
          Color.alphaBlend(AppTheme.statusWaitingBackground, AppTheme.glass);
      expect(_contrast(AppTheme.danger, problemTint),
          greaterThanOrEqualTo(4.5));
      expect(_contrast(AppTheme.warning, waitingTint),
          greaterThanOrEqualTo(4.5));
      expect(_contrast(Colors.white, AppTheme.dangerFill),
          greaterThanOrEqualTo(4.5));
      // Status pills keep their ink, which is now the shared red and amber.
      expect(AppTheme.statusProblemInk, AppTheme.danger);
      expect(AppTheme.statusWaitingInk, AppTheme.warning);
    });

    test('$name colorScheme.error is the app danger red', () {
      AppTheme.applyThemeMode(mode);
      final theme = mode == ThemeMode.light ? AppTheme.light : AppTheme.dark;

      expect(theme.colorScheme.error, AppTheme.danger);
    });

    test('$name selected bottom-nav label reads on the nav surface', () {
      AppTheme.applyThemeMode(mode);

      expect(_contrast(AppTheme.navActive, AppTheme.navSurface),
          greaterThanOrEqualTo(4.5));
    });

    test('$name focused input border stands out from the field fill', () {
      AppTheme.applyThemeMode(mode);
      final theme = mode == ThemeMode.light ? AppTheme.light : AppTheme.dark;
      final input = theme.inputDecorationTheme;

      expect(
          _contrast(input.focusedBorder!.borderSide.color, AppTheme.glassDeep),
          greaterThanOrEqualTo(3.0));
      expect(input.fillColor, AppTheme.glassDeep);
    });

    test('$name focused floating label is readable and others keep defaults',
        () {
      AppTheme.applyThemeMode(mode);
      final theme = mode == ThemeMode.light ? AppTheme.light : AppTheme.dark;
      final style = theme.inputDecorationTheme.floatingLabelStyle!;
      TextStyle resolve(Set<WidgetState> states) =>
          WidgetStateProperty.resolveAs<TextStyle>(style, states);

      final focused = resolve(const {WidgetState.focused});
      expect(focused.color, isNotNull);
      expect(_contrast(focused.color!, AppTheme.glassDeep),
          greaterThanOrEqualTo(4.5));
      expect(resolve(const <WidgetState>{}).color, isNull);
      expect(
          resolve(const {WidgetState.focused, WidgetState.error}).color, isNull);
    });

    test('$name picker selections carry white labels on a deep green', () {
      AppTheme.applyThemeMode(mode);
      final theme = mode == ThemeMode.light ? AppTheme.light : AppTheme.dark;
      const selected = {WidgetState.selected};
      final time = theme.timePickerTheme;
      final date = theme.datePickerTheme;

      final fills = <String, Color>{
        'hourMinuteColor':
            WidgetStateProperty.resolveAs<Color>(time.hourMinuteColor!, selected),
        'dayPeriodColor':
            WidgetStateProperty.resolveAs<Color>(time.dayPeriodColor!, selected),
        'dialHandColor': time.dialHandColor!,
        'dayBackgroundColor': date.dayBackgroundColor!.resolve(selected)!,
        'todayBackgroundColor': date.todayBackgroundColor!.resolve(selected)!,
        'yearBackgroundColor': date.yearBackgroundColor!.resolve(selected)!,
      };
      for (final entry in fills.entries) {
        expect(_contrast(Colors.white, entry.value), greaterThanOrEqualTo(4.5),
            reason: entry.key);
      }

      final todayText = date.todayForegroundColor!.resolve(const {})!;
      expect(_contrast(todayText, AppTheme.charcoal), greaterThanOrEqualTo(4.5));
      final confirm =
          date.confirmButtonStyle!.foregroundColor!.resolve(const {})!;
      expect(_contrast(confirm, AppTheme.charcoal), greaterThanOrEqualTo(4.5));
    });
  }
}

/// WCAG 2 contrast ratio between two opaque colours.
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}
