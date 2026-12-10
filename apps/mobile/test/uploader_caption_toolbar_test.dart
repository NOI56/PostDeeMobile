import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/models/caption_writing_style.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'uploader_caption_english_test.dart';

Future<void> _openTargets(WidgetTester tester) async {
  final generate = _control('uploader-ai-generate-button');
  await revealCaptionEnglishControl(tester, generate);
  await tester.tap(generate);
  await tester.pumpAndSettle();
}

Finder _control(String key) => find.byKey(ValueKey(key));

Future<CaptionEnglishFixture> _mount(WidgetTester tester,
    {Locale locale = const Locale('en')}) async {
  tester.view.physicalSize = const Size(430, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final fixture = CaptionEnglishFixture(locale: locale);
  addTearDown(fixture.dispose);
  await fixture.mount(tester, expandAi: false);
  return fixture;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(
        userId: captionEnglishOwner, idToken: 'caption-toolbar-test'));
  });
  tearDown(() => PostDeeAuthSessionStore.instance.clear());

  testWidgets('generation and settings precede the caption and its one switch',
      (tester) async {
    final fixture = await _mount(tester);
    final generate = _control('uploader-ai-generate-button');
    final settings = _control('uploader-ai-settings-button');
    final caption = _control('uploader-caption-field');
    final toggle = _control('uploader-platform-captions-toggle');
    expect(generate.hitTestable(), findsOneWidget);
    expect(settings.hitTestable(), findsOneWidget);
    expect(toggle, findsOneWidget);
    expect(tester.getTopLeft(generate).dy,
        lessThan(tester.getTopLeft(caption).dy));
    expect(
        tester.getTopLeft(caption).dy, lessThan(tester.getTopLeft(toggle).dy));
    expect(_control('uploader-ai-card-toggle'), findsNothing);
    expect(_control('uploader-ai-open-shortcut'), findsNothing);
    expect(_control('uploader-caption-language'), findsNothing);
    expect(fixture.requests, isEmpty);
    expect(fixture.uploadRequests, isEmpty);
  });

  testWidgets(
      'separate mode hides the main caption and preserves its text',
      (tester) async {
    final fixture = await _mount(tester, locale: const Locale('th'));
    await tapCaptionEnglishControl(tester, 'uploader-platform-captions-toggle');
    expect(_control('uploader-caption-field'), findsNothing);
    await tapCaptionEnglishControl(tester, 'uploader-platform-captions-toggle');
    await tester.enterText(
        _control('uploader-caption-field'), 'ข้อความหลักเดิม');
    // Owner 2026-12-11: separate captions replace the main caption on
    // screen even when it has text, as before 2026-11-11.
    await tapCaptionEnglishControl(tester, 'uploader-platform-captions-toggle');
    expect(_control('uploader-caption-field'), findsNothing);
    await tapCaptionEnglishControl(tester, 'uploader-platform-captions-toggle');
    expect(_control('uploader-caption-field'), findsOneWidget);
    expect(
        tester
            .widget<TextField>(_control('uploader-caption-field'))
            .controller!
            .text,
        'ข้อความหลักเดิม');
    expect(fixture.requests, isEmpty);
  });

  testWidgets('settings remember guidance after closing without generating',
      (tester) async {
    final fixture = await _mount(tester);
    await tapCaptionEnglishControl(tester, 'uploader-ai-settings-button');
    expect(_control('uploader-ai-settings-sheet'), findsOneWidget);
    expect(_control('uploader-caption-language'), findsOneWidget);
    final guidance = _control('uploader-ai-guidance-field');
    await tester.ensureVisible(guidance);
    await tester.enterText(guidance, 'Keep this writing guidance');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_control('uploader-ai-settings-sheet'), findsNothing);
    await tapCaptionEnglishControl(tester, 'uploader-ai-settings-button');
    expect(tester.widget<TextField>(guidance).controller!.text,
        'Keep this writing guidance');
    expect(fixture.requests, isEmpty);
    expect(fixture.uploadRequests, isEmpty);
  });

  testWidgets('late settings load cannot open over a later wizard step',
      (tester) async {
    tester.view.physicalSize = const Size(430, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final loaded = Completer<CaptionWritingStyleProfile>();
    final fixture = CaptionEnglishFixture()
      ..styles.loadGate = loaded.future;
    addTearDown(fixture.dispose);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
    await fixture.mount(tester, expandAi: false);
    await tester.enterText(_control('uploader-caption-field'), 'Keep my caption');
    await tapCaptionEnglishControl(tester, 'uploader-ai-settings-button');
    expect(_control('uploader-ai-settings-sheet'), findsNothing);

    // The caption's Next asks for review, whose first check (no channel
    // chosen) takes the seller to Channels.
    await tapCaptionEnglishControl(tester, 'uploader-wizard-next');
    expect(_control('uploader-step-platforms'), findsOneWidget);
    expect(find.text('Connect and select at least 1 channel first.'),
        findsOneWidget);
    loaded.complete(const CaptionWritingStyleProfile());
    await tester.pumpAndSettle();
    expect(_control('uploader-ai-settings-sheet'), findsNothing,
        reason: 'A late preferences read must not open settings on Channels');

    // Channels are the first step and have no Back; the header goes back.
    expect(_control('uploader-wizard-back'), findsNothing);
    await tapCaptionEnglishControl(tester, 'uploader-progress-1');
    expect(_control('uploader-step-caption'), findsOneWidget);
    expect(tester.widget<TextField>(_control('uploader-caption-field'))
        .controller!.text, 'Keep my caption');
    expect(tester.widget<IconButton>(_control('uploader-ai-settings-button'))
        .onPressed, isNotNull, reason: 'The late read must release the busy state');
    await tapCaptionEnglishControl(tester, 'uploader-ai-settings-button');
    expect(_control('uploader-ai-settings-sheet'), findsOneWidget);
    expect(fixture.requests, isEmpty);
    expect(fixture.uploadRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('target selection cancels without upload and confirms one batch',
      (tester) async {
    final fixture = await _mount(tester);
    fixture.generate = (request) async =>
        captionEnglishResult(platformCaptions: {
          for (final platform in request.platforms)
            platform:
                CaptionResult(caption: 'Caption $platform', hashtags: const []),
        });
    await tapCaptionEnglishControl(tester, 'uploader-platform-captions-toggle');
    await _openTargets(tester);
    expect(_control('uploader-ai-target-sheet'), findsOneWidget);
    expect(fixture.requests, isEmpty);
    expect(fixture.uploadRequests, isEmpty);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(fixture.requests, isEmpty);
    await _openTargets(tester);
    for (final platform in [
      'TIKTOK',
      'YOUTUBE_SHORTS',
      'INSTAGRAM_REELS',
      'FACEBOOK_REELS'
    ]) {
      final chip = _control('ai-caption-target-$platform');
      if (!tester.widget<FilterChip>(chip).selected) {
        await tester.tap(chip);
        await tester.pumpAndSettle();
      }
    }
    await tester.tap(_control('uploader-ai-target-confirm'));
    await tester.pumpAndSettle();
    expect(fixture.requests, hasLength(1));
    expect(fixture.requests.single.platforms, hasLength(4));
    expect(fixture.requests.single.expectedCredits, 1);
    expect(fixture.apiWrites, 0);
  });
}
