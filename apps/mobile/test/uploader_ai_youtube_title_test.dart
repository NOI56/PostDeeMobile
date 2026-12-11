import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/caption_test_navigation.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

// AI writes a separate YouTube Shorts title (owner request 2026-11-27).
const _aiTitle = 'รีวิวกระเป๋าผ้าใบใหม่ใส่ของได้เยอะ';
const _aiCaption =
    'กระเป๋าผ้าใบนี้ใส่ของได้เยอะมากแถมน้ำหนักเบาพกไปทำงานหรือเที่ยวก็สะดวก';
const _saveKey = ValueKey('uploader-platform-settings-save');
const _captionField = ValueKey('uploader-caption-field');
const _aiNote = 'AI ตั้งชื่อนี้จากคลิป';

RealClipCaptionResult _result({
  String caption = _aiCaption,
  String? youtubeTitle = _aiTitle,
  List<String> platforms = const [],
}) =>
    RealClipCaptionResult.fromJson({
      'caption': caption,
      'captionOptions': <String>[],
      'hooks': <String>[],
      'hashtags': <String>[],
      'seoKeywords': <String>[],
      'searchTitle': caption,
      if (youtubeTitle != null) 'youtubeTitle': youtubeTitle,
      'source': <String, Object?>{
        'videoS3Key': 'uploads/test-user/video.mp4',
        'mode': 'AUDIO_ONLY',
        'selectedFrameCount': 0,
      },
      'quota': <String, Object?>{
        'limit': 50,
        'usedThisMonth': 1,
        'remainingThisMonth': 49,
      },
      if (platforms.isNotEmpty)
        'platformCaptions': <String, Object?>{
          for (final platform in platforms)
            platform: <String, Object?>{
              'caption': 'AI สำหรับ $platform',
              'hashtags': <String>[],
            },
        },
    });

void main() {
  late Directory directory;
  late File video;
  late File other;
  late TestPublishDraftStore store;
  late AuthSession previous;
  late List<CreatePostRequest> requests;
  late List<RealClipCaptionResult> responses;
  var pickerOpens = 0;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppTheme.applyThemeMode(ThemeMode.light);
    previous = PostDeeAuthSessionStore.instance.session;
    PostDeeAuthSessionStore.instance.signIn(
        AuthSession.authenticated(userId: 'test-user', idToken: 'token'));
    directory = Directory.systemTemp.createTempSync('ai-youtube-title-');
    video = File('${directory.path}/video.mp4')
      ..writeAsBytesSync(List.filled(512, 1));
    other = File('${directory.path}/other.mp4')
      ..writeAsBytesSync(List.filled(512, 2));
    store = TestPublishDraftStore();
    requests = [];
    responses = [];
    pickerOpens = 0;
  });

  tearDown(() {
    PostDeeAuthSessionStore.instance.signIn(previous);
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });

  Widget uploader({String? initialDraftId}) => MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: UploaderScreen(
            draftStore: store,
            initialDraftId: initialDraftId,
            initialVideoPath: initialDraftId == null ? video.path : null,
            initialVideoName: initialDraftId == null ? 'video.mp4' : null,
            initialVideoSizeBytes: initialDraftId == null ? 512 : null,
            initialVideoWidth: initialDraftId == null ? 720 : null,
            initialVideoHeight: initialDraftId == null ? 1280 : null,
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'test-user',
              plan: 'STARTER',
              status: 'ACTIVE',
              phoneVerified: true,
              requiresPhoneVerification: false,
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: false,
            ),
            loadCaptionQuota: () async => const CaptionQuotaResult(
              plan: 'STARTER',
              quota: RealClipCaptionQuota(
                limit: 50,
                usedThisMonth: 0,
                remainingThisMonth: 50,
              ),
            ),
            generateRealClipCaption: (_) async => responses.removeAt(0),
            pickVideo: () async {
              pickerOpens++;
              return PickedVideoFile(
                  name: 'other.mp4',
                  path: other.path,
                  sizeBytes: 512,
                  width: 720,
                  height: 1280);
            },
            loadSocialConnections: () async => const [
              SocialConnectionResult(
                platform: 'YOUTUBE_SHORTS',
                connected: true,
                connectionId: 'local-youtube',
                externalAccountId: 'youtube-seller',
                displayName: 'ร้าน YouTube ทดสอบ',
              ),
            ],
            loadSocialPublishingReadiness: () async => const [
              SocialPublishingConnectionReadiness(
                  platform: 'YOUTUBE_SHORTS',
                  state: SocialPublishingState.connected,
                  connectionId: 'local-youtube'),
            ],
            probePublishMedia: probeValidPublishMedia,
            checkPublishingReadiness: () async {},
            createUpload: (request) async => UploadResult(
              id: 'upload',
              videoS3Key: 'uploads/test-user/${request.fileName}',
              storageProvider: 'mock',
            ),
            uploadVideoFile: (_, __) async {},
            createPost: (request) async {
              requests.add(request);
              return QueuedPostResult(
                id: 'post',
                videoS3Key: request.videoS3Key,
                platforms: request.platforms,
                status: 'QUEUED',
              );
            },
          ),
        ),
      );

  Future<void> tapKey(WidgetTester tester, Key key) async {
    final control = find.byKey(key);
    await tester.ensureVisible(control);
    await tester.pumpAndSettle();
    await tester.tap(control);
    await tester.pumpAndSettle();
  }

  void usePhoneSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> start(WidgetTester tester, {String? initialDraftId}) async {
    usePhoneSize(tester);
    await tester.pumpWidget(uploader(initialDraftId: initialDraftId));
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 1);
  }

  Future<void> generate(WidgetTester tester, RealClipCaptionResult result,
      {bool preview = false}) async {
    responses.add(result);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await generateCaption(tester);
    await tester.pumpAndSettle();
    if (preview) {
      await tapKey(tester, const ValueKey('uploader-shared-ai-apply'));
    }
    expect(responses, isEmpty);
  }

  Future<void> openYouTubeSettings(WidgetTester tester) async {
    await goToUploaderStep(tester, 2);
    final row = find.byKey(const ValueKey('uploader-platform-YOUTUBE_SHORTS'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    final settings =
        find.byKey(const ValueKey('uploader-platform-settings-YOUTUBE_SHORTS'));
    if (settings.evaluate().isEmpty) {
      await tester.tap(row);
      await tester.pumpAndSettle();
    }
    await tapKey(
        tester, const ValueKey('uploader-platform-settings-YOUTUBE_SHORTS'));
  }

  String titlePreview(WidgetTester tester) => tester
      .widget<Text>(find.byKey(const ValueKey('uploader-youtube-title-preview')))
      .data!;

  Future<void> answerAndSave(WidgetTester tester) async {
    for (final key in [
      'uploader-youtube-made-for-kids-no',
      'uploader-youtube-synthetic-no',
    ]) {
      await tapKey(tester, ValueKey(key));
    }
    await tapKey(tester, _saveKey);
  }

  testWidgets('the AI title is shown, noted, saved and sent as the title',
      (tester) async {
    await start(tester);
    await generate(tester, _result());
    expect(
        tester
            .widget<TextField>(find.byKey(_captionField))
            .controller!
            .text,
        _aiCaption);
    await openYouTubeSettings(tester);
    expect(titlePreview(tester), _aiTitle);
    expect(find.text(_aiNote), findsOneWidget);
    await tapKey(tester, const ValueKey('uploader-youtube-title-edit'));
    expect(find.text('เว้นว่างเพื่อใช้ชื่อที่ AI ตั้ง'), findsOneWidget);
    expect(find.text('เว้นว่างเพื่อใช้ชื่อจากแคปชั่น'), findsNothing);
    expect(find.text('ใช้ชื่อที่ AI ตั้ง'), findsOneWidget);
    await tapKey(tester, const ValueKey('uploader-youtube-title-reset'));
    await answerAndSave(tester);
    await goToUploaderStep(tester, 3);
    expect(find.textContaining('ชื่อวิดีโอ: $_aiTitle'), findsOneWidget);
    await tapKey(tester, const ValueKey('publish-review-confirm'));
    expect((requests.single.platformSettings['YOUTUBE_SHORTS'] as Map)['title'],
        _aiTitle);
    expect(requests.single.caption, _aiCaption);
    final saved = store.savedRequests.last.platformSettings;
    expect(saved.youtubeTitle, isEmpty);
    expect(saved.youtubeAiTitle, _aiTitle);
  });

  testWidgets('a title the seller typed is never replaced by a new AI result',
      (tester) async {
    await start(tester);
    await generate(tester, _result());
    await openYouTubeSettings(tester);
    await tapKey(tester, const ValueKey('uploader-youtube-title-edit'));
    await tester.enterText(
        find.byKey(const ValueKey('uploader-youtube-title')), 'ชื่อที่ตั้งเอง');
    await tester.pumpAndSettle();
    expect(find.text(_aiNote), findsNothing);
    expect(find.text('เว้นว่างเพื่อใช้ชื่อที่ AI ตั้ง'), findsOneWidget);
    await answerAndSave(tester);
    await goToUploaderStep(tester, 1);
    await generate(tester,
        _result(caption: 'แคปชั่นรอบใหม่', youtubeTitle: 'ชื่อ AI รอบใหม่'),
        preview: true);
    await openYouTubeSettings(tester);
    expect(
        tester
            .widget<TextField>(
                find.byKey(const ValueKey('uploader-youtube-title')))
            .controller!
            .text,
        'ชื่อที่ตั้งเอง');
    expect(find.text(_aiNote), findsNothing);
    await tapKey(tester, _saveKey);
    await goToUploaderStep(tester, 3);
    await tapKey(tester, const ValueKey('publish-review-confirm'));
    expect((requests.single.platformSettings['YOUTUBE_SHORTS'] as Map)['title'],
        'ชื่อที่ตั้งเอง');
  });

  testWidgets('a newer AI result without a title drops the older AI title',
      (tester) async {
    await start(tester);
    await generate(tester, _result());
    await generate(
        tester,
        _result(
            caption: 'ชื่อจากบรรทัดแรก! รายละเอียดเพิ่ม', youtubeTitle: null),
        preview: true);
    await openYouTubeSettings(tester);
    expect(titlePreview(tester), 'ชื่อจากบรรทัดแรก!');
    expect(find.text(_aiNote), findsNothing);
    await tapKey(tester, const ValueKey('uploader-youtube-title-edit'));
    expect(find.text('เว้นว่างเพื่อใช้ชื่อจากแคปชั่น'), findsOneWidget);
    expect(find.text('ใช้ชื่อจากแคปชั่น'), findsOneWidget);
  });

  testWidgets('undo puts back the earlier caption and its title',
      (tester) async {
    await start(tester);
    await tester.enterText(
        find.byKey(_captionField), 'แคปชั่นที่เขียนเอง! รายละเอียด');
    await generate(tester, _result(), preview: true);
    await tapKey(tester, const ValueKey('uploader-shared-ai-undo'));
    expect(
        tester
            .widget<TextField>(find.byKey(_captionField))
            .controller!
            .text,
        'แคปชั่นที่เขียนเอง! รายละเอียด');
    await openYouTubeSettings(tester);
    expect(titlePreview(tester), 'แคปชั่นที่เขียนเอง!');
    expect(find.text(_aiNote), findsNothing);
  });

  testWidgets('an empty caption after AI falls back to no automatic title',
      (tester) async {
    await start(tester);
    await generate(tester, _result());
    await tester.enterText(find.byKey(_captionField), '');
    await tester.pumpAndSettle();
    await openYouTubeSettings(tester);
    expect(find.text(_aiNote), findsNothing);
    expect(titlePreview(tester), isNot(_aiTitle));
  });

  testWidgets('per-channel AI captions also set the AI title',
      (tester) async {
    await start(tester);
    final toggle = find.byKey(const ValueKey('uploader-platform-captions-toggle'));
    await revealCaptionControl(tester, toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    final target =
        find.byKey(const ValueKey('ai-caption-target-YOUTUBE_SHORTS'));
    await revealCaptionControl(tester, target);
    // YouTube is the only connected channel, so it opens ticked.
    if (!tester.widget<FilterChip>(target).selected) {
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    expect(tester.widget<FilterChip>(target).selected, isTrue);
    responses.add(_result(platforms: ['YOUTUBE_SHORTS']));
    await generateCaption(tester);
    await tester.pumpAndSettle();
    await tapKey(tester, const ValueKey('uploader-platform-ai-apply'));
    expect(responses, isEmpty);
    await openYouTubeSettings(tester);
    expect(titlePreview(tester), _aiTitle);
    expect(find.text(_aiNote), findsOneWidget);
  });

  testWidgets('a saved draft restores its AI title', (tester) async {
    final draft = await store.saveDraft(PublishDraftSaveRequest(
      id: 'ai-title-draft',
      createdAt: DateTime.utc(2026, 11, 27),
      updatedAt: DateTime.utc(2026, 11, 27),
      videoFile: video,
      videoName: 'video.mp4',
      videoSizeBytes: 512,
      videoWidth: 720,
      videoHeight: 1280,
      caption: _aiCaption,
      captionNeedsReview: false,
      aiGuidance: '',
      watermarkEnabled: false,
      platformApiValues: const {'YOUTUBE_SHORTS'},
      platformSettings: const PlatformPublishSettings(youtubeAiTitle: _aiTitle),
    ));
    await start(tester, initialDraftId: draft.id);
    await openYouTubeSettings(tester);
    expect(titlePreview(tester), _aiTitle);
    expect(find.text(_aiNote), findsOneWidget);
  });

  testWidgets('choosing another clip drops the AI title', (tester) async {
    await start(tester);
    await generate(tester, _result());
    await goToUploaderStep(tester, 0);
    final change = find.byKey(const ValueKey('uploader-video-preview-picker'));
    await tester.ensureVisible(change);
    await tester.pumpAndSettle();
    await tester.tap(change);
    await tester.pumpAndSettle();
    expect(pickerOpens, 1);
    await goToUploaderStep(tester, 1);
    expect(
        tester
            .widget<TextField>(find.byKey(_captionField))
            .controller!
            .text,
        _aiCaption);
    await openYouTubeSettings(tester);
    expect(find.text(_aiNote), findsNothing);
    expect(titlePreview(tester), isNot(_aiTitle));
  });
}
