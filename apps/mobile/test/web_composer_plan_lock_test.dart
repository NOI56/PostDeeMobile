import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

import 'support/web_composer_fakes.dart';

// The website's create-post page (2026-12-01): a channel the member's plan
// does not include (`planLocked`) shows "Available with a paid plan" and the
// plans instead of a switch or Connect. Without the field nothing changes.
void main() {
  late FakeWebComposerGateway gateway;
  late WebComposerHarness harness;

  setUp(() {
    gateway = FakeWebComposerGateway();
    harness = WebComposerHarness(gateway, FakeWebVideoPicker());
  });

  testWidgets('a locked channel cannot be switched on and offers the plans',
      (tester) async {
    useWebLayout();
    setWebScreen(tester, const Size(1280, 2600));
    gateway.connections = [
      webConnection('TIKTOK'),
      webConnection('YOUTUBE_SHORTS'),
      const SocialConnectionResult(
          platform: 'INSTAGRAM_REELS',
          connected: true,
          displayName: 'Shop IG',
          planLocked: true),
      const SocialConnectionResult(
          platform: 'FACEBOOK_REELS', connected: false, planLocked: true),
    ];
    await harness.pump(tester,
        initialPlatformApiValues: const {'INSTAGRAM_REELS', 'YOUTUBE_SHORTS'});

    for (final platform in ['INSTAGRAM_REELS', 'FACEBOOK_REELS']) {
      final row = find.byKey(ValueKey('web-composer-channel-$platform'));
      expect(row, findsOneWidget);
      expect(find.descendant(of: row, matching: find.byType(Switch)),
          findsNothing);
      expect(find.byKey(ValueKey('web-composer-plan-locked-$platform')),
          findsOneWidget);
      expect(find.byKey(ValueKey('web-composer-plans-$platform')),
          findsOneWidget);
      expect(find.byKey(ValueKey('web-composer-connect-$platform')),
          findsNothing);
    }
    expect(find.text('Available with a paid plan'), findsNWidgets(2));
    expect(find.text('See plans'), findsNWidgets(2));
    // TikTok and YouTube keep their switches.
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('web-composer-channel-TIKTOK')),
            matching: find.byType(Switch)),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without planLocked every connected channel keeps its switch',
      (tester) async {
    useWebLayout();
    setWebScreen(tester, const Size(1280, 2600));
    await harness.pump(tester);
    for (final platform in webPlatformCodes) {
      expect(find.byKey(ValueKey('web-composer-plan-locked-$platform')),
          findsNothing);
      expect(
          find.descendant(
              of: find.byKey(ValueKey('web-composer-channel-$platform')),
              matching: find.byType(Switch)),
          findsOneWidget);
    }
  });
}
