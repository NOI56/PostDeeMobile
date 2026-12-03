import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_copy_es.dart';
import 'package:postdee_mobile/core/localization/postdee_copy_pt.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/onboarding/onboarding_flow.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'onboarding_english_test.dart';

/// Widget checks for Latin-American Spanish and Brazilian Portuguese. Their
/// words run longer than English, so the onboarding is read at the narrowest
/// supported width with large text.
void main() {
  final catalogs = {'es': spanishUiTranslations, 'pt': portugueseUiTranslations};

  setUp(
      () => SharedPreferences.setMockInitialValues({'other_setting': 'keep'}));
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.dark));

  for (final MapEntry(key: code, value: catalog) in catalogs.entries) {
    for (final dark in [false, true]) {
      testWidgets(
          '$code onboarding steps are readable at 320dp 2x, dark=$dark',
          (tester) async {
        tester.view.physicalSize = const Size(320, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final fixture = OnboardingEnglishFixture(
            locale: Locale(code), dark: dark, scale: 2);
        await fixture.mount(tester);
        expect(find.text(catalog['Skip']!), findsOneWidget);
        for (var step = 0; step < 3; step++) {
          expect(tester.takeException(), isNull);
          final title = find.text(catalog[onboardingEnglishTitles[step]]!);
          final description =
              find.text(catalog[onboardingEnglishDescriptions[step]]!);
          await revealOnboardingEnglish(tester, title);
          expectOnboardingEnglishReadable(tester, title);
          await revealOnboardingEnglish(tester, description);
          expectOnboardingEnglishReadable(tester, description);
          expectOnboardingEnglishAction(
              tester, find.byKey(const ValueKey('onboarding-next')));
          if (step < 2) await nextOnboardingEnglish(tester);
        }
        expect(fixture.finished, 0);
        expect(find.byType(OnboardingFlow), findsOneWidget);
        expect(tester.takeException(), isNull);
        await fixture.close(tester);
      });
    }
  }

  testWidgets('native Material dialogs support Spanish and Portuguese',
      (tester) async {
    for (final code in ['es', 'pt']) {
      await tester.pumpWidget(MaterialApp(
          locale: Locale(code),
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate
          ],
          home: Builder(builder: (context) {
            final material = MaterialLocalizations.of(context);
            return Column(children: [
              Text(postDeeText(context, 'ภาษา', 'Language')),
              Text(material.cancelButtonLabel),
            ]);
          })));
      await tester.pumpAndSettle();
      expect(find.text('Idioma'), findsOneWidget);
      expect(find.text('Cancelar'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  test('API notices are worded in Spanish and Portuguese', () {
    for (final MapEntry(key: code, value: catalog) in catalogs.entries) {
      expect(localizeApiErrorMessage(apiTimeoutMessage, code),
          catalog['The request took too long. Please try again.']);
      expect(localizeApiErrorMessage(apiTimeoutMessage, code),
          isNot('The request took too long. Please try again.'));
      expect(localizeApiErrorMessage('Home', code), 'Home');
    }
  });
}
