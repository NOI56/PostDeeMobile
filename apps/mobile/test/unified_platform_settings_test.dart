import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/tiktok_publishing_settings_sheet.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

const _revision =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _saveKey = ValueKey('uploader-platform-settings-save');
const _cancelKey = ValueKey('uploader-platform-settings-cancel');
// The draft/Direct chooser was removed (owner decision 2026-12-15); these
// keys are only checked to be absent.
const _inboxKey = ValueKey('uploader-tiktok-mode-inbox');
const _directKey = ValueKey('uploader-tiktok-mode-direct');
const _pro = SubscriptionStatusResult(
  userId: 'test-user',
  plan: 'PRO',
  status: 'ACTIVE',
  phoneVerified: true,
  requiresPhoneVerification: false,
  canSchedule: true,
  canUseAiCaptions: true,
  canUseAnalytics: true,
);

TikTokPublishingOptionsResult _options({String nickname = 'บัญชีล่าสุด'}) =>
    TikTokPublishingOptionsResult(
      connectionId: 'local-tiktok',
      creatorInfoRevision: _revision,
      creatorInfo: TikTokCreatorInfo(
        creatorAvatarUrl: '',
        creatorUsername: 'seller',
        creatorNickname: nickname,
        privacyLevelOptions: const [TikTokPrivacyLevel.selfOnly],
        commentDisabled: false,
        duetDisabled: false,
        stitchDisabled: false,
        maxVideoPostDurationSec: 600,
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final previewDirectory = Platform.environment['POSTDEE_SETTINGS_PREVIEW_DIR'];
  late Directory directory;
  late File video;
  late TestPublishDraftStore store;
  late AuthSession previous;
  late ThemeMode previousTheme;
  late List<CreatePostRequest> requests;

  setUpAll(() async {
    // Use the app's Thai metrics for layout checks instead of the square test
    // font, whose fixed-width Thai glyphs exaggerate line wrapping.
    final fonts = FontLoader('Anuphan');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      fonts
          .addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
    }
    await fonts.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    previousTheme = AppTheme.isLightMode ? ThemeMode.light : ThemeMode.dark;
    AppTheme.applyThemeMode(ThemeMode.light);
    previous = PostDeeAuthSessionStore.instance.session;
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'test-user'));
    directory = Directory.systemTemp.createTempSync('unified-settings-');
    video = File('${directory.path}/video.mp4')..writeAsBytesSync([1, 2, 3]);
    store = TestPublishDraftStore();
    requests = [];
  });

  tearDown(() {
    PostDeeAuthSessionStore.instance.signIn(previous);
    AppTheme.applyThemeMode(previousTheme);
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });

  Widget uploader({
    String? initialDraftId,
    GlobalKey? boundaryKey,
    double keyboard = 0,
    double textScale = 1,
  }) =>
      RepaintBoundary(
          key: boundaryKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                viewInsets: EdgeInsets.only(bottom: keyboard),
                textScaler: TextScaler.linear(textScale),
              ),
              child: child!,
            ),
            home: Scaffold(
              body: UploaderScreen(
                draftStore: store,
                initialDraftId: initialDraftId,
                initialVideoPath: initialDraftId == null ? video.path : null,
                initialVideoName: 'video.mp4',
                initialVideoSizeBytes: 3,
                initialVideoWidth: 720,
                initialVideoHeight: 1280,
                loadSubscription: () async => _pro,
                loadTikTokPublishingOptions: () async => _options(),
                loadSocialConnections: () async => const [
                  SocialConnectionResult(
                    platform: 'TIKTOK',
                    directPostEnabled: true,
                    connected: true,
                    connectionId: 'local-tiktok',
                    connectionRevision: _revision,
                    externalAccountId: 'tiktok-seller',
                    displayName: 'ร้าน TikTok ทดสอบ',
                  ),
                  SocialConnectionResult(
                    platform: 'YOUTUBE_SHORTS',
                    connected: true,
                    connectionId: 'local-youtube',
                    externalAccountId: 'youtube-seller',
                    displayName: 'ร้าน YouTube ทดสอบ',
                  ),
                  SocialConnectionResult(
                    platform: 'INSTAGRAM_REELS',
                    connected: true,
                    connectionId: 'local-instagram',
                    externalAccountId: 'instagram-seller',
                    displayName: 'ร้าน Instagram ทดสอบ',
                  ),
                  SocialConnectionResult(
                    platform: 'FACEBOOK_REELS',
                    connected: true,
                    connectionId: 'local-facebook',
                    externalAccountId: 'facebook-page',
                    displayName: 'เพจ Facebook ทดสอบ',
                  ),
                ],
                loadSocialPublishingReadiness: () async => const [
                  SocialPublishingConnectionReadiness(
                      platform: 'TIKTOK',
                      state: SocialPublishingState.connected,
                      connectionId: 'local-tiktok',
                      connectionRevision: _revision),
                  SocialPublishingConnectionReadiness(
                      platform: 'YOUTUBE_SHORTS',
                      state: SocialPublishingState.connected,
                      connectionId: 'local-youtube'),
                  SocialPublishingConnectionReadiness(
                      platform: 'INSTAGRAM_REELS',
                      state: SocialPublishingState.connected,
                      connectionId: 'local-instagram'),
                  SocialPublishingConnectionReadiness(
                      platform: 'FACEBOOK_REELS',
                      state: SocialPublishingState.connected,
                      connectionId: 'local-facebook'),
                ],
                probePublishMedia: probeValidPublishMedia,
                checkPublishingReadiness: () async {},
                createUpload: (_) async => const UploadResult(
                  id: 'upload',
                  videoS3Key: 'uploads/video.mp4',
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
          ));

  Future<void> tapKey(WidgetTester tester, Key key) async {
    final control = find.byKey(key);
    await tester.ensureVisible(control);
    await tester.pumpAndSettle();
    await tester.tap(control);
    await tester.pumpAndSettle();
  }

  void usePhoneSize(WidgetTester tester, {Size size = const Size(393, 852)}) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> selectPlatform(WidgetTester tester, String platform,
      {String caption = 'คลิปสินค้าทดสอบ'}) async {
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 1);
    await tester.enterText(
      find.byKey(const ValueKey('uploader-caption-field')),
      caption,
    );
    await goToUploaderStep(tester, 2);
    await tapKey(tester, ValueKey('uploader-platform-$platform'));
  }

  Future<void> openSettings(WidgetTester tester, String platform) => tapKey(
        tester,
        ValueKey('uploader-platform-settings-$platform'),
      );

  Future<void> submit(WidgetTester tester) async {
    await goToUploaderStep(tester, 3);
    await tapKey(tester, const ValueKey('publish-review-confirm'));
  }

  Future<void> answerYouTube(WidgetTester tester) async {
    for (final key in [
      'uploader-youtube-made-for-kids-no',
      'uploader-youtube-synthetic-no',
    ]) {
      await tapKey(tester, ValueKey(key));
    }
  }

  Future<void> editYouTubeTitle(WidgetTester tester, String title) async {
    final edit = find.byKey(const ValueKey('uploader-youtube-title-edit'));
    if (edit.evaluate().isNotEmpty) {
      await tapKey(tester, const ValueKey('uploader-youtube-title-edit'));
    }
    final field = find.byKey(const ValueKey('uploader-youtube-title'));
    await tester.ensureVisible(field);
    await tester.enterText(field, title);
    await tester.pumpAndSettle();
  }

  bool settingSelected(String key) => find
      .descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byIcon(Icons.radio_button_checked_rounded),
      )
      .evaluate()
      .isNotEmpty;

  testWidgets('YouTube derives a live title without requiring another entry',
      (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'YOUTUBE_SHORTS',
        caption: 'รีวิวสินค้าใหม่! รายละเอียดเพิ่มเติม\n#รีวิว');
    await openSettings(tester, 'YOUTUBE_SHORTS');
    expect(find.text('รีวิวสินค้าใหม่!'), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-youtube-title')), findsNothing);
    await answerYouTube(tester);
    await tapKey(tester, _saveKey);
    await goToUploaderStep(tester, 1);
    await tester.enterText(find.byKey(const ValueKey('uploader-caption-field')),
        'เปลี่ยนแคปชั่นแล้ว! รายละเอียดใหม่\n#ใหม่');
    await goToUploaderStep(tester, 2);
    await openSettings(tester, 'YOUTUBE_SHORTS');
    expect(find.text('เปลี่ยนแคปชั่นแล้ว!'), findsOneWidget);
    await tapKey(tester, _saveKey);
    await goToUploaderStep(tester, 3);
    expect(
        find.textContaining('ชื่อวิดีโอ: เปลี่ยนแคปชั่นแล้ว!'), findsOneWidget);
    await tapKey(tester, const ValueKey('publish-review-confirm'));
    expect(requests.single.caption, 'เปลี่ยนแคปชั่นแล้ว! รายละเอียดใหม่\n#ใหม่');
    expect((requests.single.platformSettings['YOUTUBE_SHORTS'] as Map)['title'],
        'เปลี่ยนแคปชั่นแล้ว!');
    expect(store.savedRequests.last.platformSettings.youtubeTitle, isEmpty);
  });

  testWidgets('YouTube custom title persists and reset returns to automatic',
      (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'YOUTUBE_SHORTS', caption: 'ชื่อจากแคปชั่น');
    await openSettings(tester, 'YOUTUBE_SHORTS');
    await tapKey(tester, const ValueKey('uploader-youtube-title-edit'));
    expect(
        tester
            .widget<TextField>(
                find.byKey(const ValueKey('uploader-youtube-title')))
            .controller!
            .text,
        'ชื่อจากแคปชั่น');
    await editYouTubeTitle(tester, 'ชื่อที่ตั้งเอง');
    await answerYouTube(tester);
    await tapKey(tester, _saveKey);
    await goToUploaderStep(tester, 1);
    await tester.enterText(find.byKey(const ValueKey('uploader-caption-field')),
        'ชื่อจากแคปชั่นใหม่! รายละเอียด');
    await goToUploaderStep(tester, 2);
    await openSettings(tester, 'YOUTUBE_SHORTS');
    expect(
        tester
            .widget<TextField>(
                find.byKey(const ValueKey('uploader-youtube-title')))
            .controller!
            .text,
        'ชื่อที่ตั้งเอง');
    await tapKey(tester, const ValueKey('uploader-youtube-title-reset'));
    expect(find.text('ชื่อจากแคปชั่นใหม่!'), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-youtube-title')), findsNothing);
    await tapKey(tester, _saveKey);
    await submit(tester);
    expect((requests.single.platformSettings['YOUTUBE_SHORTS'] as Map)['title'],
        'ชื่อจากแคปชั่นใหม่!');
  });

  testWidgets('YouTube-only can use an explicit title without a caption',
      (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(uploader());
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 1);
    await tapKey(tester, const ValueKey('uploader-wizard-next'));
    expect(
        find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
    await tapKey(tester, const ValueKey('uploader-platform-YOUTUBE_SHORTS'));
    await openSettings(tester, 'YOUTUBE_SHORTS');
    expect(tester.widget<FilledButton>(find.byKey(_saveKey)).onPressed, isNull);
    await editYouTubeTitle(tester, 'คลิปไม่มีคำอธิบาย');
    await answerYouTube(tester);
    await tapKey(tester, _saveKey);
    await submit(tester);
    expect(requests.single.caption, isEmpty);
    expect(requests.single.platforms, ['YOUTUBE_SHORTS']);
    expect((requests.single.platformSettings['YOUTUBE_SHORTS'] as Map)['title'],
        'คลิปไม่มีคำอธิบาย');
  });

  testWidgets(
      'a blank caption cannot publish YouTube alongside another platform',
      (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'YOUTUBE_SHORTS', caption: '');
    await openSettings(tester, 'YOUTUBE_SHORTS');
    await editYouTubeTitle(tester, 'ชื่อสำหรับ YouTube เท่านั้น');
    await answerYouTube(tester);
    await tapKey(tester, _saveKey);
    await tapKey(tester, const ValueKey('uploader-platform-INSTAGRAM_REELS'));
    // The channels decide nothing about the text: their Next goes on.
    await tapKey(tester, const ValueKey('uploader-wizard-next'));
    expect(find.byKey(const ValueKey('uploader-step-body-0')), findsOneWidget);
    expect(find.text('เพิ่มแคปชั่นก่อนโพสต์'), findsNothing);
    // Entering review checks the whole post's text and stops on the caption.
    await tapKey(tester, const ValueKey('uploader-progress-3'));
    expect(find.byKey(const ValueKey('uploader-step-body-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-step-review')), findsNothing);
    expect(find.byKey(const ValueKey('publish-review-confirm')), findsNothing);
    // The caption step names a missing caption on its field, not again in
    // the top box.
    await tester.scrollUntilVisible(find.text('เพิ่มแคปชั่นก่อนไปต่อ'), -300,
        scrollable: uploaderMainScroll);
    expect(find.text('เพิ่มแคปชั่นก่อนไปต่อ'), findsOneWidget);
    expect(find.text('เพิ่มแคปชั่นก่อนโพสต์', skipOffstage: false), findsNothing);
    // So does the caption step's own Next, which leads to review.
    await tapKey(tester, const ValueKey('uploader-wizard-next'));
    expect(find.byKey(const ValueKey('uploader-step-body-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-step-review')), findsNothing);
    // The caption step names a missing caption on its field, not again in
    // the top box.
    await tester.scrollUntilVisible(find.text('เพิ่มแคปชั่นก่อนไปต่อ'), -300,
        scrollable: uploaderMainScroll);
    expect(find.text('เพิ่มแคปชั่นก่อนไปต่อ'), findsOneWidget);
    expect(find.text('เพิ่มแคปชั่นก่อนโพสต์', skipOffstage: false), findsNothing);
    expect(requests, isEmpty);
  });

  testWidgets('YouTube rejects invalid custom titles and clearing uses caption',
      (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'YOUTUBE_SHORTS', caption: 'ชื่ออัตโนมัติ');
    await openSettings(tester, 'YOUTUBE_SHORTS');
    await answerYouTube(tester);
    await editYouTubeTitle(tester, '<ชื่อไม่ถูกต้อง>');
    expect(tester.widget<FilledButton>(find.byKey(_saveKey)).onPressed, isNull);
    await editYouTubeTitle(tester, '😀' * 101);
    expect(tester.widget<FilledButton>(find.byKey(_saveKey)).onPressed, isNull);
    await editYouTubeTitle(tester, '');
    expect(find.text('ชื่ออัตโนมัติ'), findsOneWidget);
    await tapKey(tester, _saveKey);
    await submit(tester);
    expect((requests.single.platformSettings['YOUTUBE_SHORTS'] as Map)['title'],
        'ชื่ออัตโนมัติ');
  });

  testWidgets(
    'YouTube answers survive later title changes, with no tick and a public audience',
    (tester) async {
      usePhoneSize(tester);
      await tester.pumpWidget(uploader());
      await selectPlatform(tester, 'YOUTUBE_SHORTS');
      await openSettings(tester, 'YOUTUBE_SHORTS');
      // The community-guidelines tick was removed (owner decision 2026-11-15).
      expect(find.byKey(const ValueKey('uploader-youtube-guidelines-certified')),
          findsNothing);
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(find.textContaining('กฎชุมชน'), findsNothing);
      // Every post goes out public (owner decision 2026-12-15): the audience
      // is shown, not chosen.
      expect(find.byKey(const ValueKey('uploader-youtube-visibility')),
          findsNothing);
      expect(find.byKey(const ValueKey('uploader-youtube-visibility-public')),
          findsOneWidget);
      expect(find.text('สาธารณะ (Public)'), findsOneWidget);
      // Both questions were answered "no" when YouTube was chosen (owner
      // decision 2026-12-17), so Save is ready before either is touched.
      expect(settingSelected('uploader-youtube-made-for-kids-no'), isTrue);
      expect(settingSelected('uploader-youtube-synthetic-no'), isTrue);
      expect(
        tester.widget<FilledButton>(find.byKey(_saveKey)).onPressed,
        isNotNull,
      );
      await tapKey(
        tester,
        const ValueKey('uploader-youtube-made-for-kids-yes'),
      );
      expect(settingSelected('uploader-youtube-synthetic-no'), isTrue,
          reason: 'changing one answer keeps the other');
      await tapKey(tester, const ValueKey('uploader-youtube-synthetic-yes'));
      expect(
        tester.widget<FilledButton>(find.byKey(_saveKey)).onPressed,
        isNotNull,
      );

      await editYouTubeTitle(tester, 'ชื่อที่แก้หลังตอบแล้ว');
      expect(settingSelected('uploader-youtube-made-for-kids-yes'), isTrue);
      expect(settingSelected('uploader-youtube-synthetic-yes'), isTrue);
      expect(
        tester.widget<FilledButton>(find.byKey(_saveKey)).onPressed,
        isNotNull,
      );
      await tapKey(tester, _saveKey);

      await openSettings(tester, 'YOUTUBE_SHORTS');
      expect(settingSelected('uploader-youtube-made-for-kids-yes'), isTrue);
      expect(settingSelected('uploader-youtube-synthetic-yes'), isTrue);
      expect(find.byKey(const ValueKey('uploader-youtube-visibility-public')),
          findsOneWidget);
      await tapKey(tester, _saveKey);
      await submit(tester);
      expect(requests.single.platformSettings['YOUTUBE_SHORTS'], {
        'title': 'ชื่อที่แก้หลังตอบแล้ว',
        'visibility': 'public',
        'madeForKids': true,
        'containsSyntheticMedia': true,
      });
    },
  );

  for (final aiGenerated in [true, false]) {
    testWidgets(
      'Instagram retains explicit AI $aiGenerated while toggling feed sharing',
      (tester) async {
        usePhoneSize(tester);
        await tester.pumpWidget(uploader());
        await selectPlatform(tester, 'INSTAGRAM_REELS');
        await openSettings(tester, 'INSTAGRAM_REELS');
        final aiKey = aiGenerated
            ? 'uploader-instagram-ai-yes'
            : 'uploader-instagram-ai-no';
        await tapKey(tester, ValueKey(aiKey));
        for (final shareToFeed in [false, true]) {
          await tapKey(
            tester,
            const ValueKey('uploader-instagram-share-to-feed'),
          );
          expect(
            tester
                .widget<SwitchListTile>(
                  find.byKey(
                    const ValueKey('uploader-instagram-share-to-feed'),
                  ),
                )
                .value,
            shareToFeed,
          );
          expect(settingSelected(aiKey), isTrue);
        }
        await tapKey(tester, _saveKey);
        await openSettings(tester, 'INSTAGRAM_REELS');
        expect(settingSelected(aiKey), isTrue);
        await tapKey(tester, _saveKey);
        await submit(tester);
        expect(requests.single.platformSettings['INSTAGRAM_REELS'], {
          'shareToFeed': true,
          'isAiGenerated': aiGenerated,
        });
      },
    );

    testWidgets(
      'Facebook retains explicit AI $aiGenerated and always publishes on the Page',
      (tester) async {
        usePhoneSize(tester);
        await tester.pumpWidget(uploader());
        await selectPlatform(tester, 'FACEBOOK_REELS');
        await openSettings(tester, 'FACEBOOK_REELS');
        // Every post goes out public (owner decision 2026-12-15): there is no
        // choice between publishing and a Page draft.
        for (final removed in [
          'uploader-facebook-publish',
          'uploader-facebook-page-draft',
          'uploader-facebook-page-draft-closed',
        ]) {
          expect(find.byKey(ValueKey(removed)), findsNothing);
        }
        expect(find.byKey(const ValueKey('uploader-facebook-publish-now')),
            findsOneWidget);
        final aiKey = aiGenerated
            ? 'uploader-facebook-ai-yes'
            : 'uploader-facebook-ai-no';
        await tapKey(tester, ValueKey(aiKey));
        expect(settingSelected(aiKey), isTrue);
        await tapKey(tester, _saveKey);
        await openSettings(tester, 'FACEBOOK_REELS');
        expect(settingSelected(aiKey), isTrue);
        expect(find.byKey(const ValueKey('uploader-facebook-publish-now')),
            findsOneWidget);
        await tapKey(tester, _saveKey);
        await submit(tester);
        expect(requests.single.platformSettings['FACEBOOK_REELS'], {
          'publishMode': 'PUBLISH',
          'isAiGenerated': aiGenerated,
        });
      },
    );
  }

  testWidgets(
    'saving or cancelling another platform preserves current clip settings',
    (tester) async {
      usePhoneSize(tester);
      await tester.pumpWidget(uploader());
      await selectPlatform(tester, 'YOUTUBE_SHORTS');
      await openSettings(tester, 'YOUTUBE_SHORTS');
      await editYouTubeTitle(tester, 'ชื่อเฉพาะ YouTube');
      await answerYouTube(tester);
      await tapKey(tester, _saveKey);

      await tapKey(tester, const ValueKey('uploader-platform-INSTAGRAM_REELS'));
      await openSettings(tester, 'INSTAGRAM_REELS');
      await tapKey(tester, const ValueKey('uploader-instagram-ai-yes'));
      await tapKey(tester, const ValueKey('uploader-instagram-share-to-feed'));
      await tapKey(tester, _saveKey);

      await tapKey(tester, const ValueKey('uploader-platform-FACEBOOK_REELS'));
      await openSettings(tester, 'FACEBOOK_REELS');
      await tapKey(tester, const ValueKey('uploader-facebook-ai-yes'));
      await tapKey(tester, _cancelKey);

      await openSettings(tester, 'YOUTUBE_SHORTS');
      expect(settingSelected('uploader-youtube-made-for-kids-no'), isTrue);
      expect(settingSelected('uploader-youtube-synthetic-no'), isTrue);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('uploader-youtube-title')),
            )
            .controller!
            .text,
        'ชื่อเฉพาะ YouTube',
      );
      await tapKey(tester, _saveKey);

      await openSettings(tester, 'INSTAGRAM_REELS');
      expect(settingSelected('uploader-instagram-ai-yes'), isTrue);
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const ValueKey('uploader-instagram-share-to-feed')),
            )
            .value,
        isFalse,
      );
      await tapKey(tester, _cancelKey);

      await openSettings(tester, 'FACEBOOK_REELS');
      expect(settingSelected('uploader-facebook-ai-yes'), isFalse);
      // The Page always publishes, so no choice holds Save back.
      expect(
        tester.widget<FilledButton>(find.byKey(_saveKey)).onPressed,
        isNotNull,
      );
      await tapKey(tester, const ValueKey('uploader-facebook-ai-no'));
      await tapKey(tester, _saveKey);
      await submit(tester);
      expect(requests.single.platformSettings, {
        'YOUTUBE_SHORTS': {
          'title': 'ชื่อเฉพาะ YouTube',
          'visibility': 'public',
          'madeForKids': false,
          'containsSyntheticMedia': false,
        },
        'INSTAGRAM_REELS': {'shareToFeed': false, 'isAiGenerated': true},
        'FACEBOOK_REELS': {'publishMode': 'PUBLISH', 'isAiGenerated': false},
      });
    },
  );

  testWidgets('Instagram Cancel discards changes and Save sends AI choice',
      (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'INSTAGRAM_REELS');
    await openSettings(tester, 'INSTAGRAM_REELS');
    expect(find.text('ร้าน Instagram ทดสอบ'), findsWidgets);
    await tapKey(tester, const ValueKey('uploader-instagram-share-to-feed'));
    await tapKey(tester, const ValueKey('uploader-instagram-ai-yes'));
    await tapKey(tester, _cancelKey);

    await openSettings(tester, 'INSTAGRAM_REELS');
    expect(
      tester
          .widget<SwitchListTile>(
              find.byKey(const ValueKey('uploader-instagram-share-to-feed')))
          .value,
      isTrue,
      reason: 'Cancel must leave the saved share-to-feed value intact',
    );
    await tapKey(tester, _saveKey);
    await tapKey(tester, const ValueKey('uploader-save-draft-button'));
    expect(
        store.savedRequests.last.platformSettings
            .toDraftJson()['instagramIsAiGenerated'],
        isNull);

    await openSettings(tester, 'INSTAGRAM_REELS');
    await tapKey(tester, const ValueKey('uploader-instagram-share-to-feed'));
    await tapKey(tester, const ValueKey('uploader-instagram-ai-yes'));
    await tapKey(tester, _saveKey);
    await goToUploaderStep(tester, 3);
    expect(find.textContaining('สร้างโดย AI: ใช่'), findsWidgets);
    await tapKey(tester, const ValueKey('publish-review-confirm'));
    expect(requests.single.platformSettings['INSTAGRAM_REELS'], {
      'shareToFeed': false,
      'isAiGenerated': true,
    });
    expect(
        store.savedRequests.last.platformSettings
            .toDraftJson()['instagramIsAiGenerated'],
        isTrue);
  });

  testWidgets('Facebook Cancel discards the AI answer and Save preserves explicit No',
      (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'FACEBOOK_REELS');
    await openSettings(tester, 'FACEBOOK_REELS');
    expect(find.text('เพจ Facebook ทดสอบ'), findsWidgets);
    await tapKey(tester, const ValueKey('uploader-facebook-ai-yes'));
    await tapKey(tester, _cancelKey);

    await openSettings(tester, 'FACEBOOK_REELS');
    expect(settingSelected('uploader-facebook-ai-yes'), isFalse,
        reason: 'Cancel must not keep the AI answer');
    // Every post is published on the Page (owner decision 2026-12-15), so
    // there is no Page choice to make before saving.
    expect(find.byKey(const ValueKey('uploader-facebook-page-draft')),
        findsNothing);
    expect(
        tester.widget<FilledButton>(find.byKey(_saveKey)).onPressed, isNotNull);
    await tapKey(tester, const ValueKey('uploader-facebook-ai-no'));
    await tapKey(tester, _saveKey);
    await goToUploaderStep(tester, 3);
    expect(find.textContaining('สร้างโดย AI: ไม่ใช่'), findsWidgets);
    expect(find.textContaining('เผยแพร่บนเพจ'), findsWidgets);
    expect(find.textContaining('ร่างบนเพจ'), findsNothing);
    await tapKey(tester, const ValueKey('publish-review-confirm'));
    expect(requests.single.platformSettings['FACEBOOK_REELS'], {
      'publishMode': 'PUBLISH',
      'isAiGenerated': false,
    });
    expect(
        store.savedRequests.last.platformSettings
            .toDraftJson()['facebookIsAiGenerated'],
        isFalse);
  });

  testWidgets(
      'saving historical Meta settings leaves optional AI unanswered and publishes on the Page',
      (tester) async {
    usePhoneSize(tester);
    final saved = await store.saveDraft(PublishDraftSaveRequest(
      id: 'historical-meta',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
      videoFile: video,
      videoName: 'video.mp4',
      videoSizeBytes: 3,
      videoWidth: 720,
      videoHeight: 1280,
      caption: 'ร่างเดิม',
      aiGuidance: '',
      watermarkEnabled: false,
      platformApiValues: {'INSTAGRAM_REELS', 'FACEBOOK_REELS'},
      platformSettings: const PlatformPublishSettings(
        instagramShareToFeed: false,
        facebookPublishMode: FacebookPublishMode.pageDraft,
      ),
    ));
    await tester.pumpWidget(uploader(initialDraftId: saved.id));
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 2);
    for (final platform in ['INSTAGRAM_REELS', 'FACEBOOK_REELS']) {
      await openSettings(tester, platform);
      expect(tester.widget<FilledButton>(find.byKey(_saveKey)).onPressed,
          isNotNull,
          reason: 'Optional AI answers must not invalidate historical drafts');
      await tapKey(tester, _saveKey);
    }
    await submit(tester);
    // A Page draft saved before every post went out public (owner decision
    // 2026-12-15) is now published on the Page.
    expect(requests.single.platformSettings, {
      'INSTAGRAM_REELS': {'shareToFeed': false},
      'FACEBOOK_REELS': {'publishMode': 'PUBLISH'},
    });
  });

  for (final platform in [
    'YOUTUBE_SHORTS',
    'INSTAGRAM_REELS',
    'FACEBOOK_REELS',
  ]) {
    testWidgets('$platform settings remain usable above a short phone keyboard',
        (tester) async {
      usePhoneSize(tester);
      await tester.pumpWidget(uploader());
      await selectPlatform(tester, platform);
      await openSettings(tester, platform);
      // Apply the smaller available area after opening, as a real keyboard
      // does, so the uploader's own progress controls are outside this check.
      tester.view.physicalSize = const Size(360, 640);
      await tester.pumpWidget(uploader(keyboard: 220, textScale: 1.5));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final save = find.byKey(_saveKey);
      expect(save.hitTestable(), findsOneWidget);
      expect(tester.getRect(save).bottom, lessThanOrEqualTo(420));
      final lastControlKey = switch (platform) {
        'YOUTUBE_SHORTS' => 'uploader-youtube-synthetic-no',
        'INSTAGRAM_REELS' => 'uploader-instagram-ai-no',
        _ => 'uploader-facebook-ai-no',
      };
      final lastControl = find.byKey(ValueKey(lastControlKey));
      await tester.ensureVisible(lastControl);
      await tester.pumpAndSettle();
      expect(lastControl.hitTestable(), findsOneWidget,
          reason: 'control ${tester.getRect(lastControl)}, '
              'scroll ${tester.getRect(find.byKey(const ValueKey('platform-settings-scroll')))}, '
              'save ${tester.getRect(save)}');
      expect(save.hitTestable(), findsOneWidget);
      expect(tester.getRect(lastControl).bottom,
          lessThanOrEqualTo(tester.getRect(save).top));
      expect(tester.takeException(), isNull);
      await tapKey(tester, _cancelKey);
    });
  }

  Future<void> openTikTok(
    WidgetTester tester, {
    required Future<TikTokPublishingOptionsResult> Function() loadOptions,
    PlatformPublishSettings initialSettings = const PlatformPublishSettings(),
    // The sheet posts directly while Direct Post is open, and sends the
    // draft only while it is closed (owner decision 2026-12-15).
    bool directPostAvailable = true,
    ValueChanged<TikTokSettingsSelection?>? onClosed,
    double keyboard = 0,
    double textScale = 1,
  }) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          viewInsets: EdgeInsets.only(bottom: keyboard),
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              final result =
                  await showModalBottomSheet<TikTokSettingsSelection>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => TikTokPublishingSettingsSheet(
                  directPostAvailable: directPostAvailable,
                  initialSettings: initialSettings,
                  loadOptions: loadOptions,
                  isCurrent: () => true,
                ),
              );
              onClosed?.call(result);
            },
            child: const Text('เปิด TikTok'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('เปิด TikTok'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
  }

  testWidgets(
      'TikTok draft opens compactly without loading Direct options while Direct Post is closed',
      (tester) async {
    var loads = 0;
    TikTokSettingsSelection? selection;
    await openTikTok(tester,
        directPostAvailable: false,
        loadOptions: () async {
          loads++;
          return _options();
        },
        onClosed: (value) => selection = value);
    expect(loads, 0);
    expect(find.byKey(_inboxKey), findsNothing);
    expect(find.byKey(_directKey), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.byKey(const ValueKey('uploader-tiktok-privacy')), findsNothing);
    final sheet = tester.getRect(
        find.byKey(const ValueKey('uploader-platform-settings-sheet')));
    expect(sheet.height, lessThan(tester.view.physicalSize.height * .7));
    expect(
        tester.widget<FilledButton>(find.byKey(_saveKey)).onPressed, isNotNull);
    await tapKey(tester, _saveKey);
    expect(selection!.settings.tiktokPublishMode, TikTokPublishMode.inboxDraft);
    expect(selection!.options, isNull);
  });

  for (final throws in [false, true]) {
    testWidgets('TikTok policy ${throws ? 'exception' : 'false'} shows recovery without consent',
        (tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/url_launcher'), (_) async {
        if (throws) throw PlatformException(code: 'unavailable');
        return false;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(
              const MethodChannel('plugins.flutter.io/url_launcher'), null));
      // Direct Post is open, so the sheet opens in it and loads its options.
      await openTikTok(tester, loadOptions: () async => _options());
      await tester.pumpAndSettle();
      final policy = find.text('อ่านเงื่อนไขการใช้เพลง');
      await tester.ensureVisible(policy);
      await tester.tap(policy);
      await tester.pumpAndSettle();
      expect(find.textContaining('เปิดเงื่อนไข TikTok ไม่สำเร็จ'), findsOneWidget);
      expect(tester.widget<CheckboxListTile>(find.byKey(
          const ValueKey('uploader-tiktok-music-consent'))).value, isFalse);
      expect(tester.takeException(), isNull);
      await tapKey(tester, _cancelKey);
    });
  }

  testWidgets('TikTok loading and failures block Direct Save until a retry loads',
      (tester) async {
    var loads = 0;
    final pending = Completer<TikTokPublishingOptionsResult>();
    await openTikTok(tester, loadOptions: () {
      loads++;
      return loads == 1 ? pending.future : Future.value(_options());
    });
    // Direct Post is open, so the sheet loads its options at once.
    expect(loads, 1);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(_saveKey)).onPressed, isNull);
    pending.completeError(const ApiException('Unavailable', statusCode: 503));
    await tester.pumpAndSettle();
    expect(find.textContaining('โหลดตัวเลือก TikTok ล่าสุดไม่สำเร็จ'),
        findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(_saveKey)).onPressed, isNull);
    // There is no draft to fall back on while Direct Post is open; a retry
    // is the way on.
    expect(find.byKey(_inboxKey), findsNothing);
    await tapKey(tester, const ValueKey('uploader-tiktok-options-retry'));
    expect(loads, 2);
    expect(find.textContaining('โหลดตัวเลือก TikTok ล่าสุดไม่สำเร็จ'),
        findsNothing);
    expect(
        find.byKey(const ValueKey('uploader-tiktok-privacy')), findsOneWidget);
    await tapKey(tester, _cancelKey);
  });

  testWidgets('reopening TikTok settings ignores an obsolete creator response',
      (tester) async {
    var loads = 0;
    final obsolete = Completer<TikTokPublishingOptionsResult>();
    await openTikTok(tester, loadOptions: () {
      loads++;
      return loads == 1 ? obsolete.future : Future.value(_options());
    });
    expect(loads, 1);
    // Closing is the only way to leave Direct Post while it loads.
    await tester.tap(find.byKey(_cancelKey));
    await tester.pumpAndSettle();
    obsolete.complete(_options(nickname: 'บัญชีเก่าที่ไม่ควรแสดง'));
    await tester.pumpAndSettle();
    expect(find.text('บัญชีเก่าที่ไม่ควรแสดง'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('เปิด TikTok'));
    await tester.pumpAndSettle();
    expect(loads, 2, reason: 'Reopening must fetch current options');
    expect(find.text('บัญชีล่าสุด'), findsOneWidget);
    expect(find.text('บัญชีเก่าที่ไม่ควรแสดง'), findsNothing);
    expect(
        find.byKey(const ValueKey('uploader-tiktok-privacy')), findsOneWidget);
    await tapKey(tester, _cancelKey);
  });

  testWidgets('Direct controls scroll above Save on a short keyboard phone',
      (tester) async {
    usePhoneSize(tester, size: const Size(360, 640));
    await openTikTok(
      tester,
      loadOptions: () async => _options(),
      initialSettings: const PlatformPublishSettings(
        tiktokPublishMode: TikTokPublishMode.directPost,
      ),
      keyboard: 220,
      textScale: 1.5,
    );
    expect(tester.takeException(), isNull);
    final save = find.byKey(_saveKey);
    expect(save.hitTestable(), findsOneWidget);
    expect(tester.getRect(save).bottom, lessThanOrEqualTo(420));
    final consent = find.descendant(
        of: find.byKey(const ValueKey('uploader-tiktok-music-consent')),
        matching: find.byType(Checkbox));
    await tester.ensureVisible(consent);
    await tester.pumpAndSettle();
    expect(consent.hitTestable(), findsOneWidget);
    expect(save.hitTestable(), findsOneWidget);
    expect(tester.getRect(consent).bottom,
        lessThanOrEqualTo(tester.getRect(save).top));
    expect(tester.takeException(), isNull);
    await tapKey(tester, _cancelKey);
  });

  testWidgets('captures the real platform sheets with bundled Thai fonts',
      (tester) async {
    usePhoneSize(tester, size: const Size(390, 844));
    final boundaryKey = GlobalKey();
    await tester.pumpWidget(uploader(boundaryKey: boundaryKey));

    Future<void> capture(String name) async {
      final context = tester.element(
          find.byKey(const ValueKey('uploader-platform-settings-sheet')));
      await tester.runAsync(() async {
        for (final name in [
          'tiktok',
          'youtube_shorts',
          'instagram_reels',
          'facebook_reels',
        ]) {
          await precacheImage(
              AssetImage('assets/images/platforms/$name.png'), context);
        }
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final boundary = boundaryKey.currentContext!.findRenderObject()!
          as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        try {
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          final directory = Directory(previewDirectory!);
          await directory.create(recursive: true);
          await File('${directory.path}/$name.png')
              .writeAsBytes(data!.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      });
    }

    for (final platform in [
      'TIKTOK',
      'YOUTUBE_SHORTS',
      'INSTAGRAM_REELS',
      'FACEBOOK_REELS',
    ]) {
      await selectPlatform(tester, platform);
      await openSettings(tester, platform);
      if (platform == 'TIKTOK') {
        // This account has Direct Post open, so its sheet opens in it.
        await capture('tiktok-direct');
      } else {
        await capture(platform.toLowerCase());
      }
      await tapKey(tester, _cancelKey);
    }
    expect(requests, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: previewDirectory == null || previewDirectory.isEmpty);
}
