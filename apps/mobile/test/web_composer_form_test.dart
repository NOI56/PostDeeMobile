import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_screen.dart';

import 'support/line_break_expectations.dart';
import 'support/web_composer_fakes.dart';

void main() {
  late FakeWebComposerGateway gateway;
  late FakeWebVideoPicker picker;
  late WebComposerHarness harness;

  setUp(() {
    gateway = FakeWebComposerGateway();
    picker = FakeWebVideoPicker();
    harness = WebComposerHarness(gateway, picker);
  });

  group('choosing the video', () {
    testWidgets('a picked MP4 shows its name, size and length', (tester) async {
      useWebLayout();
      setWebScreen(tester, const Size(1280, 2600));
      await harness.pump(tester);

      expect(
          find.text('Drag a video here or choose a file from your computer'),
          findsOneWidget);
      await pickWebVideo(tester, picker, webVideo());

      expect(find.byKey(const ValueKey('web-composer-video-name')),
          findsOneWidget);
      expect(find.text('clip.mp4'), findsOneWidget);
      expect(find.text('12.0 MB · 0:45'), findsOneWidget);
      expect(
          find.byKey(const ValueKey('web-composer-video-error')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a WebM file is refused with the reason', (tester) async {
      useWebLayout();
      setWebScreen(tester, const Size(1280, 2600));
      await harness.pump(tester);

      await pickWebVideo(
          tester, picker, webVideo(name: 'clip.webm', mimeType: 'video/webm'));

      expect(
          findDisplayText(
              'Only MP4 or MOV files can be posted. Choose another file.'),
          findsOneWidget);
      expect(
          find.byKey(const ValueKey('web-composer-video-name')), findsNothing);
    });

    testWidgets('a file over 500 MB is refused with the reason',
        (tester) async {
      useWebLayout();
      setWebScreen(tester, const Size(1280, 2600));
      await harness.pump(tester);

      await pickWebVideo(
          tester, picker, webVideo(bytes: 500 * 1024 * 1024 + 1));

      expect(
          findDisplayText(
              'This file is larger than 500 MB. Choose a smaller file.'),
          findsOneWidget);
      expect(
          find.byKey(const ValueKey('web-composer-video-name')), findsNothing);
    });

    testWidgets('a MOV without a MIME type is read from its name',
        (tester) async {
      useWebLayout();
      setWebScreen(tester, const Size(1280, 2600));
      await harness.pump(tester);

      await pickWebVideo(
          tester, picker, webVideo(name: 'IMG_0001.MOV', mimeType: null));

      expect(find.text('IMG_0001.MOV'), findsOneWidget);
      expect(
          find.byKey(const ValueKey('web-composer-video-error')), findsNothing);
    });
  });

  group('channels', () {
    testWidgets('a clip longer than a channel allows disables that channel',
        (tester) async {
      useWebLayout();
      setWebScreen(tester, const Size(1280, 2600));
      await harness.pump(tester,
          probe: fakeProbe(duration: const Duration(seconds: 120)));
      await toggleChannel(tester, 'FACEBOOK_REELS');
      expect(
          tester
              .widget<SwitchListTile>(find
                  .byKey(const ValueKey('web-composer-channel-FACEBOOK_REELS')))
              .value,
          isTrue);

      await pickWebVideo(tester, picker, webVideo());

      final facebook = tester.widget<SwitchListTile>(
          find.byKey(const ValueKey('web-composer-channel-FACEBOOK_REELS')));
      expect(facebook.value, isFalse, reason: 'taken off the post');
      expect(facebook.onChanged, isNull);
      final reason = tester
          .widget<Text>(find.byKey(
              const ValueKey('web-composer-channel-reason-FACEBOOK_REELS')))
          .data!;
      expect(reason, contains('Facebook Reels'));
      expect(reason, contains('You can trim it in the mobile app.'));
      // YouTube Shorts takes up to 3 minutes.
      expect(
          tester
              .widget<SwitchListTile>(find
                  .byKey(const ValueKey('web-composer-channel-YOUTUBE_SHORTS')))
              .onChanged,
          isNotNull);
    });

    testWidgets('a channel that is not connected offers Connect',
        (tester) async {
      useWebLayout();
      setWebScreen(tester, const Size(1280, 2600));
      gateway.connections = [
        webConnection('TIKTOK'),
        webConnection('YOUTUBE_SHORTS', connected: false),
      ];
      await harness.pump(tester);
      expect(gateway.connectionLoads, 1);

      await tapKey(tester, 'web-composer-connect-YOUTUBE_SHORTS');

      expect(harness.connectionsOpened, 1);
      expect(gateway.connectionLoads, 2, reason: 'reloaded after Connect');
    });

    testWidgets('TikTok blocks posting until its settings are saved',
        (tester) async {
      useWebLayout();
      setWebScreen(tester, const Size(1280, 2600));
      await harness.pump(tester, initialCaption: 'Mango sticky rice');
      await pickWebVideo(tester, picker, webVideo());
      await toggleChannel(tester, 'TIKTOK');

      expect(submitEnabled(tester), isFalse);
      expect(find.text('Set up TikTok before posting.'), findsOneWidget);
      expect(find.text('Needs setup before posting'), findsOneWidget);

      // Closing the sheet without saving keeps TikTok blocked.
      await tapKey(tester, 'web-composer-settings-TIKTOK');
      await tester
          .tap(find.byKey(const ValueKey('uploader-platform-settings-cancel')));
      await tester.pumpAndSettle();
      expect(submitEnabled(tester), isFalse);

      await saveTikTokDirectPost(tester);

      expect(submitEnabled(tester), isTrue);
      expect(find.text('Ready · Direct post'), findsOneWidget);
      // Each opening reads the account's options: TikTok posts directly
      // whenever it can (owner decision 2026-12-15).
      expect(gateway.tikTokOptionRequests, [null, null]);
    });

    testWidgets('a new video asks for TikTok confirmations again',
        (tester) async {
      useWebLayout();
      setWebScreen(tester, const Size(1280, 2600));
      await harness.pump(tester, initialCaption: 'Mango sticky rice');
      await pickWebVideo(tester, picker, webVideo());
      await toggleChannel(tester, 'TIKTOK');
      await saveTikTokDirectPost(tester);
      expect(submitEnabled(tester), isTrue);

      await pickWebVideo(tester, picker, webVideo(name: 'other.mp4'));

      expect(submitEnabled(tester), isFalse);
      expect(find.text('Set up TikTok before posting.'), findsOneWidget);
    });

    testWidgets('YouTube prefills its title from the caption, at most 100',
        (tester) async {
      useWebLayout();
      setWebScreen(tester, const Size(1280, 2600));
      final firstLine = 'ข' * 120;
      await harness.pump(tester, initialCaption: '$firstLine\nmore text');
      await toggleChannel(tester, 'YOUTUBE_SHORTS');

      await tapKey(tester, 'web-composer-settings-YOUTUBE_SHORTS');
      final title = find.byKey(const ValueKey('web-composer-youtube-title'));
      expect(tester.widget<TextField>(title).controller!.text, 'ข' * 100);
      expect(find.text('100/100'), findsOneWidget);

      await tester.enterText(title, 'a' * 101);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('web-composer-youtube-title-error')),
          findsOneWidget);
      expect(
          tester
              .widget<FilledButton>(
                  find.byKey(const ValueKey('uploader-platform-settings-save')))
              .onPressed,
          isNull);

      await tester.enterText(title, 'Mango sticky rice');
      await tapKey(tester, 'web-composer-youtube-made-for-kids-no');
      await tapKey(tester, 'web-composer-youtube-synthetic-no');
      await tester
          .tap(find.byKey(const ValueKey('uploader-platform-settings-save')));
      await tester.pumpAndSettle();
      expect(find.text('Ready'), findsOneWidget);
    });

    testWidgets('Facebook offers no Page draft on the website', (tester) async {
      useWebLayout();
      setWebScreen(tester, const Size(1280, 2600));
      await harness.pump(tester);
      await toggleChannel(tester, 'FACEBOOK_REELS');

      await tapKey(tester, 'web-composer-settings-FACEBOOK_REELS');

      expect(find.byKey(const ValueKey('web-composer-facebook-publish')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('uploader-facebook-page-draft')),
          findsNothing);
    });

    testWidgets('more than one account set shows the account picker',
        (tester) async {
      useWebLayout();
      setWebScreen(tester, const Size(1280, 2600));
      gateway.connections = twoAccountSets();
      await harness.pump(tester);

      expect(find.byKey(const ValueKey('web-composer-account-set')),
          findsOneWidget);
      expect(find.text('Shop TIKTOK 1'), findsOneWidget);

      await tapKey(tester, 'web-composer-account-set');
      await tapKey(tester, 'web-composer-account-set-option-2');

      expect(find.text('Shop TIKTOK 2'), findsOneWidget);
      expect(find.text('Shop TIKTOK 1'), findsNothing);
    });
  });

  group('layout', () {
    testWidgets('a wide window shows two columns', (tester) async {
      useWebLayout();
      setWebScreen(tester, const Size(1280, 800));
      await harness.pump(tester);

      final left = find.byKey(const ValueKey('web-composer-left-column'));
      final right = find.byKey(const ValueKey('web-composer-right-column'));
      expect(left, findsOneWidget);
      expect(right, findsOneWidget);
      expect(find.byKey(const ValueKey('web-composer-single-column')),
          findsNothing);
      expect(tester.getRect(left).right,
          lessThanOrEqualTo(tester.getRect(right).left));
      expect(
          tester.getSize(left).width, greaterThan(tester.getSize(right).width));
      expect(
          find.descendant(of: right, matching: submitButton()), findsOneWidget);
      expect(
          find.descendant(
              of: right,
              matching: find.byKey(const ValueKey('web-composer-preview'))),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a phone-sized window shows one column', (tester) async {
      useWebLayout();
      setWebScreen(tester, const Size(390, 844));
      await harness.pump(tester);

      expect(find.byKey(const ValueKey('web-composer-single-column')),
          findsOneWidget);
      expect(
          find.byKey(const ValueKey('web-composer-left-column')), findsNothing);
      // The preview follows the video section; the button comes last.
      final preview =
          tester.getRect(find.byKey(const ValueKey('web-composer-preview')));
      final pick =
          tester.getRect(find.byKey(const ValueKey('web-composer-pick-video')));
      expect(preview.top, greaterThan(pick.bottom));
      await tester.ensureVisible(submitButton());
      await tester.pumpAndSettle();
      expect(
          tester.getRect(submitButton()).top,
          greaterThan(tester
              .getRect(find.byKey(const ValueKey('web-composer-schedule-now')))
              .bottom));
      expect(tester.takeException(), isNull);
    });
  });

  for (final (language, scale) in [
    ('th', 2.0),
    ('en', 1.3),
    ('vi', 2.0),
    ('tl', 1.3),
  ]) {
    testWidgets('$language at ${scale}x text fits a 360 px window',
        (tester) async {
      useWebLayout();
      setWebScreen(tester, const Size(360, 800));
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      gateway.connections = twoAccountSets();
      await harness.pump(tester,
          language: language,
          initialCaption: 'Mango sticky rice',
          probe: fakeProbe(duration: const Duration(seconds: 120)));
      await pickWebVideo(tester, picker, webVideo());
      for (final code in ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS']) {
        await toggleChannel(tester, code);
      }
      await tapKey(tester, 'web-composer-schedule-later');
      await saveTikTokDirectPost(tester);
      await saveYouTubeAnswers(tester);
      await tapKey(tester, 'web-composer-ai-caption');
      // The caption already has text, so the AI answer opens as a choice
      // (review 2026-12-10); its sheet must fit the narrow window too.
      await tapKey(tester, 'uploader-shared-ai-apply');
      expect(
          tester
              .widget<TextField>(
                  find.byKey(const ValueKey('web-composer-caption')))
              .controller!
              .text,
          startsWith('Fresh mango sticky rice'));
      await tester.ensureVisible(submitButton());
      await tester.pumpAndSettle();
      await tester.tap(submitButton());
      await tester.pumpAndSettle();

      expect(
          find.byKey(const ValueKey('web-composer-success')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  group('leaving', () {
    testWidgets('an empty page closes at once', (tester) async {
      useWebLayout();
      setWebScreen(tester, const Size(1280, 2600));
      await harness.pump(tester);

      await tapKey(tester, 'web-composer-close');

      expect(find.byType(WebComposerScreen), findsNothing);
      expect(harness.popped, isFalse);
    });

    testWidgets('a typed caption asks before leaving', (tester) async {
      useWebLayout();
      setWebScreen(tester, const Size(1280, 2600));
      await harness.pump(tester);
      await tester.enterText(
          find.byKey(const ValueKey('web-composer-caption')), 'Draft text');
      await tester.pumpAndSettle();

      await tapKey(tester, 'web-composer-close');
      expect(find.text('Leave this page?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.byType(WebComposerScreen), findsOneWidget);

      await tapKey(tester, 'web-composer-close');
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(find.byType(WebComposerScreen), findsNothing);
      expect(harness.popped, isFalse);
    });
  });
}
