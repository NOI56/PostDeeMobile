import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/platforms/social_platform_kinds.dart';
import 'package:postdee_mobile/features/uploader/platform_caption_fields.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/caption_test_navigation.dart';
import 'support/line_break_expectations.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_caption_english_test.dart';

Finder _control(String key) => find.byKey(ValueKey(key));
Finder get _picker => _control('uploader-caption-platform');
Finder _field(SocialPlatform platform) =>
    _control('uploader-caption-${platform.apiValue}');

Future<CaptionEnglishFixture> _mount(
  WidgetTester tester, {
  Locale locale = const Locale('en'),
  bool dark = false,
  double scale = 1,
  Size size = const Size(430, 1100),
  bool instagramConnected = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final fixture =
      CaptionEnglishFixture(locale: locale, dark: dark, scale: scale);
  if (instagramConnected) {
    // TikTok too, so a post to both has a second channel to switch to: the
    // channel menu holds only the post's channels.
    fixture.socialConnections = const [
      SocialConnectionResult(
          platform: 'TIKTOK',
          connected: true,
          displayName: 'Connected TikTok',
          externalAccountId: 'tiktok',
          connectionId: 'tiktok-connection',
          connectionRevision: 'revision'),
      SocialConnectionResult(
          platform: 'INSTAGRAM_REELS',
          connected: true,
          displayName: 'Connected Instagram',
          externalAccountId: 'instagram',
          connectionId: 'instagram-connection',
          connectionRevision: 'revision'),
    ];
    fixture.publishingReadiness = const [
      SocialPublishingConnectionReadiness(
          platform: 'TIKTOK',
          state: SocialPublishingState.ready,
          connectionId: 'tiktok-connection',
          connectionRevision: 'revision'),
      SocialPublishingConnectionReadiness(
          platform: 'INSTAGRAM_REELS',
          state: SocialPublishingState.ready,
          connectionId: 'instagram-connection',
          connectionRevision: 'revision'),
    ];
  }
  addTearDown(fixture.dispose);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
  await fixture.mount(tester, expandAi: false);
  return fixture;
}

Future<void> _select(WidgetTester tester, SocialPlatform platform) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await revealCaptionControl(tester, _picker);
  await tester.tap(_picker);
  await tester.pumpAndSettle();
  await tester.tap(find.text(platform.label).last);
  await tester.pumpAndSettle();
  expect(tester.state<FormFieldState<SocialPlatform>>(_picker).value, platform);
}

/// The caption channels offered with no channel connected: a reminder kind
/// (2026-12-17) is offered only once it is added.
final _offered =
    captionPlatforms.where((platform) => !platform.isReminder).toList();

void _expectOnlyField(WidgetTester tester, SocialPlatform selected) {
  for (final platform in captionPlatforms) {
    expect(
        _field(platform), platform == selected ? findsOneWidget : findsNothing,
        reason: 'Only the selected channel editor belongs on this page');
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(
        userId: captionEnglishOwner, idToken: 'caption-category-test'));
  });
  tearDown(() => PostDeeAuthSessionStore.instance.clear());

  testWidgets('shared caption hides the counter list but still blocks overflow',
      (tester) async {
    final fixture = await _mount(tester, instagramConnected: true);
    await goToUploaderStep(tester, 2);
    await tapCaptionEnglishControl(tester, 'uploader-platform-INSTAGRAM_REELS');
    await goToUploaderStep(tester, 1);
    final main = _control('uploader-caption-field');
    await revealCaptionControl(tester, main);
    await tester.enterText(main, 'A valid shared caption');
    await tester.pumpAndSettle();
    expect(_control('uploader-caption-limits'), findsNothing,
        reason: 'The main caption must not show a list of platform counters');

    await tester.enterText(main, 'x' * 2201);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(main).decoration!.error, isNotNull);
    await tapCaptionEnglishControl(tester, 'uploader-wizard-next');
    expect(_control('uploader-step-body-1'), findsOneWidget);
    expect(_control('uploader-step-body-2'), findsNothing);
    expect(_control('uploader-caption-limits'), findsNothing);
    expect(tester.widget<TextField>(main).controller!.text, 'x' * 2201);

    await revealCaptionControl(tester, main);
    await tester.enterText(main, 'A corrected shared caption');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(main).decoration!.error, isNull);
    // The caption is the last step before review, so Next now reaches it.
    await tapCaptionEnglishControl(tester, 'uploader-wizard-next');
    expect(_control('uploader-step-body-3'), findsOneWidget);
    expect(fixture.requests, isEmpty);
    expect(fixture.uploadRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Instagram shared caption warns above 5 hashtags without blocking Next',
      (tester) async {
    await _mount(tester, instagramConnected: true);
    final main = _control('uploader-caption-field');
    const warning = ValueKey('uploader-instagram-hashtag-warning');
    await goToUploaderStep(tester, 1);
    await revealCaptionControl(tester, main);
    await tester.enterText(main, 'Fresh stock #a #b #c #d #e #f');
    await tester.pumpAndSettle();
    expect(_control('uploader-instagram-hashtag-warning'), findsNothing,
        reason: 'No warning until Instagram is one of the chosen channels');

    await goToUploaderStep(tester, 2);
    await tapCaptionEnglishControl(tester, 'uploader-platform-INSTAGRAM_REELS');
    await goToUploaderStep(tester, 1);
    await revealCaptionControl(tester, main);
    expect(
        find.descendant(
            of: find.byKey(warning),
            matching: findDisplayText(
                'Instagram allows up to 5 hashtags per post. '
                    'This caption has 6. Keep 5 or fewer.')),
        findsOneWidget);
    expect(tester.widget<TextField>(main).decoration!.error, isNull,
        reason: 'A warning is not a caption error');
    await tapCaptionEnglishControl(tester, 'uploader-wizard-next');
    expect(_control('uploader-step-body-3'), findsOneWidget);
    // Review repeats it with a way back to the caption, since Instagram may
    // have been chosen after the caption step.
    await goToUploaderStep(tester, 3);
    final review = _control('uploader-review-instagram-hashtag-warning');
    await tester.scrollUntilVisible(review, 200, scrollable: uploaderMainScroll);
    expect(
        find.descendant(
            of: review,
            matching: findDisplayText(
                'Instagram allows up to 5 hashtags per post. '
                    'This caption has 6. Keep 5 or fewer.')),
        findsOneWidget);
    await tester.tap(find.descendant(of: review, matching: find.byType(TextButton)));
    await tester.pumpAndSettle();
    expect(_control('uploader-step-body-1'), findsOneWidget);

    await revealCaptionControl(tester, main);
    await tester.enterText(main, 'Fresh stock #a #b #c #d #e');
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byKey(warning),
            matching: find.byIcon(Icons.warning_amber_rounded)),
        findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('normal separate captions show a channel picker and one editor',
      (tester) async {
    final fixture = await _mount(tester);
    expect(_picker, findsNothing);
    await tapCaptionEnglishControl(tester, 'uploader-platform-captions-toggle');
    expect(_picker, findsOneWidget);
    expect(_control('clip-group-caption-platform'), findsNothing);
    expect(_control('uploader-caption-field'), findsNothing);
    final picker = tester.widget<DropdownButton<SocialPlatform>>(
        find.descendant(
            of: _picker,
            matching: find.byType(DropdownButton<SocialPlatform>)));
    expect(picker.items!.map((item) => item.value), _offered);
    expect(tester.state<FormFieldState<SocialPlatform>>(_picker).value,
        SocialPlatform.tiktok);
    _expectOnlyField(tester, SocialPlatform.tiktok);
    await _select(tester, SocialPlatform.facebookReels);
    _expectOnlyField(tester, SocialPlatform.facebookReels);
    expect(_control('uploader-ai-target-sheet'), findsNothing);
    expect(fixture.requests, isEmpty);
    expect(fixture.uploadRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('switching caption categories preserves every edit and a blank',
      (tester) async {
    final fixture = await _mount(tester);
    await tester.enterText(
        _control('uploader-caption-field'), 'Shared original');
    await tapCaptionEnglishControl(tester, 'uploader-platform-captions-toggle');
    expect(_picker, findsOneWidget);
    const values = {
      SocialPlatform.tiktok: 'TikTok written by the seller',
      SocialPlatform.youtubeShorts: '',
      SocialPlatform.instagramReels: 'ข้อความ Instagram ของร้าน',
      SocialPlatform.facebookReels: 'Facebook caption #product',
    };
    for (final entry in values.entries) {
      await _select(tester, entry.key);
      await revealCaptionControl(tester, _field(entry.key));
      await tester.enterText(_field(entry.key), entry.value);
      await tester.pumpAndSettle();
    }
    await tapCaptionEnglishControl(tester, 'uploader-platform-captions-toggle');
    expect(_picker, findsNothing);
    expect(
        tester
            .widget<TextField>(_control('uploader-caption-field'))
            .controller!
            .text,
        'Shared original');
    await tapCaptionEnglishControl(tester, 'uploader-platform-captions-toggle');
    for (final entry in values.entries.toList().reversed) {
      await _select(tester, entry.key);
      _expectOnlyField(tester, entry.key);
      expect(tester.widget<TextField>(_field(entry.key)).controller!.text,
          entry.value,
          reason: 'An empty channel must not regain the shared text');
    }
    expect(fixture.requests, isEmpty);
    expect(fixture.uploadRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final fromChannels in [false, true]) {
    testWidgets(
        'invalid hidden caption selects its category from '
        '${fromChannels ? 'Channels' : 'Caption'}', (tester) async {
      final fixture = await _mount(tester, instagramConnected: true);
      await goToUploaderStep(tester, 2);
      await tapCaptionEnglishControl(tester, 'uploader-platform-TIKTOK');
      await tapCaptionEnglishControl(
          tester, 'uploader-platform-INSTAGRAM_REELS');
      await goToUploaderStep(tester, 1);
      await tapCaptionEnglishControl(
          tester, 'uploader-platform-captions-toggle');
      await _select(tester, SocialPlatform.instagramReels);
      await revealCaptionControl(tester, _field(SocialPlatform.instagramReels));
      await tester.enterText(_field(SocialPlatform.instagramReels), 'x' * 2201);
      await tester.pumpAndSettle();
      await _select(tester, SocialPlatform.tiktok);
      expect(_control('uploader-caption-field'), findsNothing);
      if (fromChannels) {
        // Channels come before the caption and their Next checks only the
        // channels; asking for review from there runs the caption checks.
        await goToUploaderStep(tester, 2);
        await tapCaptionEnglishControl(tester, 'uploader-progress-3');
      } else {
        await tapCaptionEnglishControl(tester, 'uploader-wizard-next');
      }
      expect(_control('uploader-step-body-1'), findsOneWidget);
      expect(tester.state<FormFieldState<SocialPlatform>>(_picker).value,
          SocialPlatform.instagramReels);
      _expectOnlyField(tester, SocialPlatform.instagramReels);
      final field =
          tester.widget<TextField>(_field(SocialPlatform.instagramReels));
      expect(field.controller!.text, 'x' * 2201);
      expect(field.decoration!.error, isNotNull);
      expect(_picker.hitTestable(), findsOneWidget,
          reason: 'The failing channel must be revealed to the seller');
      expect(fixture.requests, isEmpty);
      expect(fixture.uploadRequests, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  for (final keepShared in [false, true]) {
    testWidgets(
        'missing selected caption shows an inline error from Channels '
        '(shared=$keepShared)', (tester) async {
      final fixture = await _mount(tester, instagramConnected: true);
      await goToUploaderStep(tester, 2);
      await tapCaptionEnglishControl(tester, 'uploader-platform-TIKTOK');
      await tapCaptionEnglishControl(
          tester, 'uploader-platform-INSTAGRAM_REELS');
      await goToUploaderStep(tester, 1);
      if (keepShared) {
        await revealCaptionControl(tester, _control('uploader-caption-field'));
        await tester.enterText(
            _control('uploader-caption-field'), 'Shared caption kept');
      }
      await tapCaptionEnglishControl(
          tester, 'uploader-platform-captions-toggle');
      await _select(tester, SocialPlatform.instagramReels);
      await revealCaptionControl(tester, _field(SocialPlatform.instagramReels));
      await tester.enterText(_field(SocialPlatform.instagramReels), '');
      await revealCaptionControl(tester, _field(SocialPlatform.tiktok));
      await tester.enterText(
          _field(SocialPlatform.tiktok), 'Only TikTok has a caption');
      await tester.pumpAndSettle();
      // Separate captions replace the main caption on screen, even one with
      // text (owner 2026-12-11).
      expect(_control('uploader-caption-field'), findsNothing);

      // From Channels, review's check finds the empty channel caption and
      // takes the seller to it.
      await goToUploaderStep(tester, 2);
      await tapCaptionEnglishControl(tester, 'uploader-progress-3');

      expect(_control('uploader-step-body-1'), findsOneWidget);
      expect(tester.state<FormFieldState<SocialPlatform>>(_picker).value,
          SocialPlatform.instagramReels);
      _expectOnlyField(tester, SocialPlatform.instagramReels);
      final field =
          tester.widget<TextField>(_field(SocialPlatform.instagramReels));
      expect(field.controller!.text, isEmpty);
      expect(field.decoration!.error, isNotNull,
          reason: 'The revealed empty channel must explain what needs fixing');
      // A kept main caption does not fill the empty channel, and stays
      // hidden while the channel is fixed.
      expect(_control('uploader-caption-field'), findsNothing);
      expect(_picker.hitTestable(), findsOneWidget);
      expect(
          _field(SocialPlatform.instagramReels).hitTestable(), findsOneWidget);
      expect(fixture.requests, isEmpty);
      expect(fixture.uploadRequests, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  for (final locale in ['th', 'en']) {
    for (final dark in [false, true]) {
      testWidgets('caption categories fit a small $locale phone dark=$dark',
          (tester) async {
        final fixture = await _mount(tester,
            locale: Locale(locale),
            dark: dark,
            scale: 1.7,
            size: const Size(320, 900));
        await tapCaptionEnglishControl(
            tester, 'uploader-platform-captions-toggle');
        expect(_picker, findsOneWidget);
        for (final platform in _offered) {
          await _select(tester, platform);
          _expectOnlyField(tester, platform);
          final label = find
              .descendant(of: _picker, matching: find.text(platform.label))
              .hitTestable();
          expect(label, findsOneWidget);
          final bounds = tester.getRect(label);
          expect(bounds.left, greaterThanOrEqualTo(0));
          expect(bounds.right, lessThanOrEqualTo(320));
          expect(tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
              isFalse);
          expect(tester.takeException(), isNull);
        }
        expect(fixture.requests, isEmpty);
        expect(fixture.uploadRequests, isEmpty);
      });
    }
  }
}
