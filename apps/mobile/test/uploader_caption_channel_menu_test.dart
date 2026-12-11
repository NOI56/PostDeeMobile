import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/captions/caption_writing_style_store.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/caption_test_navigation.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

const _tiktok = SocialPlatform.tiktok;
const _youtube = SocialPlatform.youtubeShorts;
const _instagram = SocialPlatform.instagramReels;

Finder _key(String key) => find.byKey(ValueKey(key));
Finder _field(SocialPlatform platform) =>
    _key('uploader-caption-${platform.apiValue}');
Finder get _menu => _key('uploader-caption-platform');

/// Every channel the separate captions' channel menu holds.
Set<SocialPlatform?> _menuChannels(WidgetTester tester) => tester
    .widgetList<DropdownMenuItem<SocialPlatform>>(find.descendant(
        of: _menu,
        matching: find.byType(DropdownMenuItem<SocialPlatform>,
            skipOffstage: false),
        skipOffstage: false))
    .map((item) => item.value)
    .toSet();

SocialPlatform? _menuValue(WidgetTester tester) =>
    tester.state<FormFieldState<SocialPlatform>>(_menu).value;

RealClipCaptionResult _result(List<String> platforms) =>
    RealClipCaptionResult.fromJson({
      'caption': 'ข้อความกลางจาก AI',
      'captionOptions': <String>[],
      'hooks': <String>[],
      'hashtags': <String>[],
      'seoKeywords': <String>[],
      'searchTitle': 'รีวิวคลิป',
      'source': <String, Object?>{
        'videoS3Key': 'uploads/owner-a/clip.mp4',
        'mode': 'AUDIO_ONLY',
        'selectedFrameCount': 0,
      },
      'quota': <String, Object?>{
        'limit': 50,
        'usedThisMonth': 1,
        'remainingThisMonth': 49,
      },
      'platformCaptions': <String, Object?>{
        for (final platform in platforms)
          platform: <String, Object?>{
            'caption': 'AI สำหรับ $platform',
            'hashtags': <String>['#รีวิว'],
          },
      },
    });

class _Fixture {
  _Fixture() {
    file = File('${Directory.systemTemp.path}/postdee-caption-menu-'
        '${DateTime.now().microsecondsSinceEpoch}.mp4')
      ..writeAsBytesSync(List.filled(512, 1));
    addTearDown(() {
      if (file.existsSync()) file.deleteSync();
    });
  }

  late final File file;
  final requests = <GenerateRealClipCaptionRequest>[];
  Completer<RealClipCaptionResult>? gate;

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
            // Three connected; Facebook Reels and Threads are not.
            loadSocialConnections: () async => const [
              SocialConnectionResult(platform: 'TIKTOK', connected: true),
              SocialConnectionResult(
                  platform: 'YOUTUBE_SHORTS', connected: true),
              SocialConnectionResult(
                  platform: 'INSTAGRAM_REELS', connected: true),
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
            generateRealClipCaption: (request) async {
              requests.add(request);
              return gate?.future ?? _result(request.platforms);
            },
            captionWritingStyleStore:
                const SharedPreferencesCaptionWritingStyleStore(),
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

/// Chooses [channels] on the channels step, then turns separate captions
/// on at the caption step.
Future<void> _separateCaptions(WidgetTester tester, _Fixture fixture,
    List<SocialPlatform> channels) async {
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(fixture.app());
  await tester.pumpAndSettle();
  await goToUploaderStep(tester, 2);
  for (final platform in channels) {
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
  await revealCaptionControl(tester, _menu);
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

  testWidgets('the channel menu holds only the post\'s channels',
      (tester) async {
    await _separateCaptions(tester, _Fixture(), const [_tiktok, _youtube]);
    expect(_menuChannels(tester), {_tiktok, _youtube});
    expect(_menuValue(tester), _tiktok);

    await selectCaptionPlatform(tester, _youtube);
    expect(_field(_youtube), findsOneWidget);
    expect(_field(_tiktok), findsNothing);
  });

  testWidgets('a post without TikTok opens on its first channel',
      (tester) async {
    await _separateCaptions(tester, _Fixture(), const [_youtube, _instagram]);
    expect(_menuChannels(tester), {_youtube, _instagram});
    expect(_menuValue(tester), _youtube);
    expect(_field(_youtube), findsOneWidget);
    expect(_field(_tiktok), findsNothing);
  });

  testWidgets(
      'before any channel is chosen, the menu and AI hold the connected ones',
      (tester) async {
    await _separateCaptions(tester, _Fixture(), const []);
    expect(_menuChannels(tester), {_tiktok, _youtube, _instagram});

    final generate = _key('uploader-ai-generate-button');
    await revealCaptionControl(tester, generate);
    await tester.tap(generate);
    await tester.pumpAndSettle();
    for (final platform in const [_tiktok, _youtube, _instagram]) {
      expect(_key('ai-caption-target-${platform.apiValue}'), findsOneWidget);
    }
    for (final platform in const [
      SocialPlatform.facebookReels,
      SocialPlatform.threads
    ]) {
      expect(_key('ai-caption-target-${platform.apiValue}'), findsNothing);
    }
    await closeCaptionSheet(tester);
  });

  testWidgets('caption boxes cannot be typed in while AI writes',
      (tester) async {
    final fixture = _Fixture()..gate = Completer<RealClipCaptionResult>();
    await _separateCaptions(tester, fixture, const [_tiktok, _youtube]);
    expect(tester.widget<TextField>(_field(_tiktok)).readOnly, isFalse);

    final generate = _key('uploader-ai-generate-button');
    await revealCaptionControl(tester, generate);
    await tester.tap(generate);
    await tester.pumpAndSettle();
    await _tap(tester, _key('ai-caption-target-select-all'));
    await tester.tap(_key('uploader-ai-target-confirm'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(fixture.requests.single.platforms, ['TIKTOK', 'YOUTUBE_SHORTS']);
    expect(_key('uploader-ai-cancel-button'), findsOneWidget);

    // Every channel's box waits, not only the one on screen.
    for (final platform in const [_tiktok, _youtube]) {
      await revealCaptionControl(tester, _field(platform));
      expect(tester.widget<TextField>(_field(platform)).readOnly, isTrue,
          reason: '${platform.apiValue} is locked while AI writes');
    }

    fixture.gate!.complete(_result(const ['TIKTOK', 'YOUTUBE_SHORTS']));
    await tester.pumpAndSettle();
    // Nothing was typed over it, so the AI's result arrives.
    expect(_key('uploader-platform-ai-preview'), findsOneWidget);
    await tester.tap(_key('uploader-platform-ai-apply'));
    await tester.pumpAndSettle();
    await revealCaptionControl(tester, _field(_tiktok));
    expect(tester.widget<TextField>(_field(_tiktok)).readOnly, isFalse);
    expect(tester.widget<TextField>(_field(_tiktok)).controller!.text,
        'AI สำหรับ TIKTOK\n\n#รีวิว');
  });
}
