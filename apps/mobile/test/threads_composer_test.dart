import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/caption_test_navigation.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_caption_english_test.dart';

// Threads in the create-post composer (2026-12-01).

Finder _control(String key) => find.byKey(ValueKey(key));

Future<CaptionEnglishFixture> _mount(WidgetTester tester,
    {bool threadsListed = true}) async {
  tester.view.physicalSize = const Size(430, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final fixture = CaptionEnglishFixture()
    ..socialConnections = [
      const SocialConnectionResult(
          platform: 'INSTAGRAM_REELS',
          connected: true,
          displayName: 'Connected Instagram',
          externalAccountId: 'instagram',
          connectionId: 'instagram-connection',
          connectionRevision: 'revision'),
      if (threadsListed)
        const SocialConnectionResult(
            platform: 'THREADS',
            connected: true,
            displayName: 'Connected Threads',
            externalAccountId: 'threads',
            connectionId: 'threads-connection',
            connectionRevision: 'revision'),
    ]
    ..publishingReadiness = [
      const SocialPublishingConnectionReadiness(
          platform: 'INSTAGRAM_REELS',
          state: SocialPublishingState.ready,
          connectionId: 'instagram-connection',
          connectionRevision: 'revision'),
      if (threadsListed)
        const SocialPublishingConnectionReadiness(
            platform: 'THREADS',
            state: SocialPublishingState.ready,
            connectionId: 'threads-connection',
            connectionRevision: 'revision'),
    ];
  addTearDown(fixture.dispose);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
  await fixture.mount(tester, expandAi: false);
  return fixture;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(
        userId: captionEnglishOwner, idToken: 'threads-composer-test'));
  });
  tearDown(() => PostDeeAuthSessionStore.instance.clear());

  testWidgets('a connected Threads account is a channel to choose',
      (tester) async {
    await _mount(tester);
    await goToUploaderStep(tester, 2);
    expect(_control('uploader-platform-THREADS'), findsOneWidget);
    await tapCaptionEnglishControl(tester, 'uploader-platform-THREADS');
    expect(find.text('Connected Threads'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no Threads channel where the API leaves it out',
      (tester) async {
    await _mount(tester, threadsListed: false);
    await goToUploaderStep(tester, 2);
    expect(_control('uploader-platform-INSTAGRAM_REELS'), findsOneWidget);
    expect(_control('uploader-platform-THREADS'), findsNothing);
  });

  testWidgets('a shared caption over 500 characters stops Threads',
      (tester) async {
    final fixture = await _mount(tester);
    await goToUploaderStep(tester, 2);
    await tapCaptionEnglishControl(tester, 'uploader-platform-THREADS');
    await goToUploaderStep(tester, 1);
    final main = _control('uploader-caption-field');
    await revealCaptionControl(tester, main);
    await tester.enterText(main, 'x' * 501);
    await tester.pumpAndSettle();
    expect(find.text('The Threads caption must be no longer than 500 characters.'),
        findsWidgets);
    // The caption step's Next leads to review; the limit keeps the seller
    // on the caption.
    await tapCaptionEnglishControl(tester, 'uploader-wizard-next');
    expect(_control('uploader-step-body-1'), findsOneWidget);
    expect(_control('uploader-step-body-3'), findsNothing);

    await revealCaptionControl(tester, main);
    await tester.enterText(main, '${'x' * 400} #shop');
    await tester.pumpAndSettle();
    await tapCaptionEnglishControl(tester, 'uploader-wizard-next');
    expect(_control('uploader-step-body-1'), findsNothing);
    expect(_control('uploader-step-body-3'), findsOneWidget);
    expect(fixture.uploadRequests, isEmpty);
  });

  testWidgets('Threads settings offer the caption hashtag as the topic',
      (tester) async {
    await _mount(tester);
    await goToUploaderStep(tester, 1);
    final main = _control('uploader-caption-field');
    await revealCaptionControl(tester, main);
    await tester.enterText(main, 'New stock #summer_sale #more');
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 2);
    await tapCaptionEnglishControl(tester, 'uploader-platform-THREADS');
    expect(find.text('Topic: #summer_sale'), findsOneWidget);
    await tapCaptionEnglishControl(
        tester, 'uploader-platform-settings-THREADS');
    final topic = _control('uploader-threads-topic');
    expect(topic, findsOneWidget);
    expect(tester.widget<TextField>(topic).controller!.text, 'summer_sale');
    expect(find.text('Threads picks the cover from the video'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
