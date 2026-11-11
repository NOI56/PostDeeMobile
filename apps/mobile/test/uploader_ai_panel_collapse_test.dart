import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/caption_language_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/caption_test_navigation.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_caption_english_test.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _mount(WidgetTester tester, CaptionEnglishFixture fixture) async {
  addTearDown(fixture.dispose);
  tester.view.physicalSize = const Size(430, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await fixture.mount(tester, expandAi: false);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(AuthSession.authenticated(
        userId: captionEnglishOwner, idToken: 'ai-settings-test'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  });

  testWidgets('settings start closed and the generation action is available',
      (tester) async {
    final fixture = CaptionEnglishFixture();
    await _mount(tester, fixture);
    expect(_key('uploader-ai-settings-button'), findsOneWidget);
    expect(_key('uploader-ai-generate-button'), findsOneWidget);
    expect(_key('uploader-caption-language'), findsNothing);
    expect(_key('uploader-ai-settings-sheet'), findsNothing);
    expect(find.text('Let AI write the caption'), findsNothing);
    expect(fixture.requests, isEmpty);
    expect(fixture.uploadRequests, isEmpty);
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing settings preserves the selected language and guidance',
      (tester) async {
    final fixture = CaptionEnglishFixture();
    await _mount(tester, fixture);
    await openCaptionSettings(tester);
    await revealCaptionControl(tester, _key('uploader-ai-guidance-field'));
    await tester.enterText(
        _key('uploader-ai-guidance-field'), 'Keep this writing guidance');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tapCaptionEnglishControl(tester, 'uploader-caption-language');
    await tester.enterText(_key('caption-language-search'), 'Thai');
    await tester.pumpAndSettle();
    await tester.tap(_key('caption-language-option-th'));
    await tester.pumpAndSettle();
    await closeCaptionSheet(tester);
    expect(_key('uploader-caption-language'), findsNothing);
    await openCaptionSettings(tester);
    expect(
        tester
            .widget<CaptionLanguagePicker>(_key('uploader-caption-language'))
            .value,
        'th');
    expect(
        tester
            .widget<TextField>(_key('uploader-ai-guidance-field'))
            .controller!
            .text,
        'Keep this writing guidance');
    expect(fixture.requests, isEmpty);
    expect(fixture.uploadRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings survive leaving and returning to the caption step',
      (tester) async {
    final fixture = CaptionEnglishFixture();
    await _mount(tester, fixture);
    await openCaptionSettings(tester);
    await revealCaptionControl(tester, _key('uploader-ai-guidance-field'));
    await tester.enterText(
        _key('uploader-ai-guidance-field'), 'Keep draft notes');
    await closeCaptionSheet(tester);
    await goToUploaderStep(tester, 0);
    await goToUploaderStep(tester, 1);
    expect(_key('uploader-ai-generate-button'), findsOneWidget);
    await openCaptionSettings(tester);
    expect(
        tester
            .widget<TextField>(_key('uploader-ai-guidance-field'))
            .controller!
            .text,
        'Keep draft notes');
    expect(fixture.requests, isEmpty);
    expect(fixture.uploadRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('busy generation keeps one request and exposes the saved result',
      (tester) async {
    final gate = Completer<RealClipCaptionResult>();
    final fixture = CaptionEnglishFixture()..aiGate = gate.future;
    await _mount(tester, fixture);
    await revealCaptionEnglishControl(
        tester, _key('uploader-ai-generate-button'));
    await tester.tap(_key('uploader-ai-generate-button'));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pump();
    expect(fixture.requests, hasLength(1));
    expect(_key('uploader-ai-waiting-indicator'), findsOneWidget);
    await tester.tap(_key('uploader-ai-generate-button'));
    await tester.pump(const Duration(milliseconds: 80));
    expect(fixture.requests, hasLength(1));
    gate.complete(captionEnglishResult());
    await tester.pumpAndSettle();
    expect(_key('uploader-ai-reopen-result'), findsOneWidget);
    expect(fixture.requests, hasLength(1));
    expect(fixture.uploadRequests, hasLength(1));
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Thai dark large text settings remain scrollable and close safely',
      (tester) async {
    final fixture =
        CaptionEnglishFixture(locale: const Locale('th'), dark: true, scale: 2);
    await _mount(tester, fixture);
    tester.view.physicalSize = const Size(320, 1100);
    await tester.pumpAndSettle();
    await openCaptionSettings(tester);
    await revealCaptionControl(tester, _key('uploader-ai-guidance-field'));
    expect(_key('uploader-ai-guidance-field').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await closeCaptionSheet(tester);
    expect(_key('uploader-caption-language'), findsNothing);
    expect(fixture.requests, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
