import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'uploader_caption_english_test.dart';

Finder _control(String key) => find.byKey(ValueKey(key));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(
        userId: captionEnglishOwner, idToken: 'caption-controls-owner'));
  });
  tearDown(() => PostDeeAuthSessionStore.instance.clear());

  for (final nested in ['language', 'style']) {
    testWidgets('owner change closes settings and its nested $nested sheet',
        (tester) async {
      tester.view.physicalSize = const Size(430, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fixture = CaptionEnglishFixture(locale: const Locale('en'));
      addTearDown(fixture.dispose);
      await fixture.mount(tester, expandAi: false);
      await tapCaptionEnglishControl(tester, 'uploader-ai-settings-button');
      await tapCaptionEnglishControl(
          tester,
          nested == 'language'
              ? 'uploader-caption-language'
              : 'uploader-ai-style-button');
      expect(
          _control(nested == 'language'
              ? 'caption-language-close'
              : 'uploader-ai-style-sheet'),
          findsOneWidget);

      PostDeeAuthSessionStore.instance.signIn(const AuthSession(
          userId: 'replacement-owner', idToken: 'replacement-token'));
      await tester.pumpAndSettle();

      expect(
          find.byKey(const ValueKey('uploader-ai-settings-sheet'),
              skipOffstage: false),
          findsNothing);
      expect(
          find.byKey(const ValueKey('uploader-ai-style-sheet'),
              skipOffstage: false),
          findsNothing);
      expect(_control('caption-language-close'), findsNothing);
      expect(tester.takeException(), isNull);
      expect(fixture.requests, isEmpty);
      expect(fixture.styles.saves, isEmpty);
    });
  }
}
