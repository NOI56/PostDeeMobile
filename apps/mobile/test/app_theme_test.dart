import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';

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

  test('uses the Claude quiet dark surfaces', () {
    expect(
      AppTheme.panelGradient.colors,
      const [
        Color(0xFF19221D),
        Color(0xFF212C25),
      ],
    );
  });

  test('switches shared theme colors to the Claude mint palette', () {
    AppTheme.applyThemeMode(ThemeMode.light);

    expect(AppTheme.isLightMode, isTrue);
    expect(AppTheme.light.brightness, Brightness.light);
    expect(AppTheme.pitchBlack, const Color(0xFFF2F5F2));
    expect(AppTheme.textPrimary, const Color(0xFF15211A));
    expect(AppTheme.navActive, const Color(0xFF0E9F6E));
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

  test('bundles the Thai mark-safe subtitle fonts and licenses', () {
    final manifest = File('pubspec.yaml').readAsStringSync();

    expect(manifest, contains('family: Bai Jamjuree'));
    expect(manifest, contains('family: PostDee Subtitle Thai'));
    expect(manifest, contains('family: PostDee Subtitle Anuphan'));
    expect(manifest, contains('family: PostDee Subtitle Prompt'));
    expect(
      File('assets/fonts/baijamjuree/BaiJamjuree-Bold.ttf').existsSync(),
      isTrue,
    );
    expect(File('assets/fonts/baijamjuree/OFL.txt').existsSync(), isTrue);
    expect(
      File(
        'assets/fonts/postdee_subtitle/'
        'PostDeeSubtitleAnuphan-Regular.ttf',
      ).existsSync(),
      isTrue,
    );
    expect(
      File(
        'assets/fonts/postdee_subtitle/'
        'PostDeeSubtitlePrompt-Black.ttf',
      ).existsSync(),
      isTrue,
    );
    expect(
      File(
        'assets/fonts/postdee_subtitle/'
        'PostDeeSubtitleThai-Bold.ttf',
      ).existsSync(),
      isTrue,
    );
    expect(File('assets/fonts/postdee_subtitle/OFL.txt').existsSync(), isTrue);
  });
}
