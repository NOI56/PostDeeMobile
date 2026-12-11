import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_notice.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/caption_test_navigation.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

// Owner report 2026-12-11 (Pixel_8, build 12324): with the red "add an
// Instagram Reels caption before posting" notice on screen, typing the first
// letter removed the notice and the caption box lost its keyboard, so only
// one letter went in.

const _youtube = SocialPlatform.youtubeShorts;
const _instagram = SocialPlatform.instagramReels;

Finder _key(String key) => find.byKey(ValueKey(key));
Finder _field(SocialPlatform platform) =>
    _key('uploader-caption-${platform.apiValue}');

/// The red notice above the step that names Instagram Reels.
Finder get _instagramNotice => find.descendant(
    of: find.byType(PostDeeNotice),
    matching: find.textContaining('Instagram Reels'));

EditableText _editable(WidgetTester tester, Finder field) =>
    tester.widget<EditableText>(
        find.descendant(of: field, matching: find.byType(EditableText)));

class _Fixture {
  _Fixture() {
    file = File('${Directory.systemTemp.path}/postdee-notice-focus-'
        '${DateTime.now().microsecondsSinceEpoch}.mp4')
      ..writeAsBytesSync(List.filled(512, 1));
    addTearDown(() {
      if (file.existsSync()) file.deleteSync();
    });
  }

  late final File file;

  Widget app() => MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: UploaderScreen(
            draftStore: TestPublishDraftStore(ownerUserId: 'owner-a'),
            initialVideoPath: file.path,
            initialVideoName: 'clip.mp4',
            initialVideoSizeBytes: 512,
            initialVideoWidth: 1080,
            initialVideoHeight: 1920,
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            // Named accounts, so the channels are ready and Next checks
            // the captions.
            loadSocialConnections: () async => const [
              SocialConnectionResult(
                platform: 'YOUTUBE_SHORTS',
                connected: true,
                externalAccountId: 'youtube-owner-a',
                displayName: 'Shop channel',
              ),
              SocialConnectionResult(
                platform: 'INSTAGRAM_REELS',
                connected: true,
                externalAccountId: 'instagram-owner-a',
                displayName: 'Shop account',
              ),
            ],
            loadCaptionQuota: () async => const CaptionQuotaResult(
              plan: 'STARTER',
              quota: RealClipCaptionQuota(
                  limit: 50, usedThisMonth: 0, remainingThisMonth: 50),
            ),
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'owner-a',
              plan: 'STARTER',
              status: 'ACTIVE',
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: false,
            ),
            createUpload: (request) async => UploadResult(
                id: 'upload',
                videoS3Key: 'uploads/owner-a/${request.fileName}',
                storageProvider: 's3'),
            uploadVideoFile: (_, __) async {},
          ),
        ),
      );
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppTheme.applyThemeMode(ThemeMode.light);
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
    sessions.signIn(
        AuthSession.authenticated(userId: 'owner-a', idToken: 'token-a'));
  });

  testWidgets(
      'typing the missing channel caption keeps the keyboard when the notice goes',
      (tester) async {
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_Fixture().app());
    await tester.pumpAndSettle();

    await goToUploaderStep(tester, 2);
    for (final platform in const [_youtube, _instagram]) {
      final channel = _key('uploader-platform-${platform.apiValue}');
      await tester.scrollUntilVisible(channel, 180,
          scrollable: uploaderMainScroll);
      await _tap(tester, channel);
    }
    await goToUploaderStep(tester, 1);
    final mode = _key('uploader-platform-captions-toggle');
    await revealCaptionControl(tester, mode);
    await tester.tap(mode);
    await tester.pumpAndSettle();

    // YouTube Shorts gets its caption; Instagram Reels is left empty.
    await revealCaptionControl(tester, _key('uploader-caption-platform'));
    await selectCaptionPlatform(tester, _youtube);
    await revealCaptionControl(tester, _field(_youtube));
    await tester.enterText(_field(_youtube), 'YouTube caption');
    await tester.pump();
    tester.testTextInput.hide();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    await _tap(tester, _key('uploader-wizard-next'));
    expect(_key('uploader-step-body-1'), findsOneWidget,
        reason: 'the empty Instagram Reels caption keeps the caption step');
    expect(_instagramNotice, findsOneWidget);

    await revealCaptionControl(tester, _key('uploader-caption-platform'));
    await selectCaptionPlatform(tester, _instagram);
    final field = _field(_instagram);
    await revealCaptionControl(tester, field);
    await tester.showKeyboard(field);
    await tester.pump();
    expect(_editable(tester, field).focusNode.hasFocus, isTrue);

    // The first letter fixes the problem, so the notice goes.
    tester.testTextInput.enterText('A');
    await tester.pumpAndSettle();
    expect(_instagramNotice, findsNothing);
    expect(_editable(tester, field).focusNode.hasFocus, isTrue,
        reason: 'the box keeps its keyboard when the notice above it goes');
    expect(tester.testTextInput.isVisible, isTrue);

    // The next letters land in the same box.
    tester.testTextInput.enterText('AB');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, 'AB');
    expect(tester.takeException(), isNull);
  });
}
