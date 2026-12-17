import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_defaults_store.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/channel_ready_test_actions.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

const _saveKey = ValueKey('uploader-platform-settings-save');
const _cancelKey = ValueKey('uploader-platform-settings-cancel');
const _revision =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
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
const _connections = [
  SocialConnectionResult(
    platform: 'YOUTUBE_SHORTS',
    connected: true,
    connectionId: 'local-youtube',
    connectionRevision: _revision,
    externalAccountId: 'youtube-seller',
    displayName: 'ร้าน YouTube ทดสอบ',
  ),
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
    platform: 'INSTAGRAM_REELS',
    connected: true,
    connectionId: 'local-instagram',
    connectionRevision: _revision,
    externalAccountId: 'instagram-seller',
    displayName: 'ร้าน Instagram ทดสอบ',
  ),
  SocialConnectionResult(
    platform: 'FACEBOOK_REELS',
    connected: true,
    connectionId: 'local-facebook',
    connectionRevision: _revision,
    externalAccountId: 'facebook-page',
    displayName: 'เพจ Facebook ทดสอบ',
  ),
];

class _DefaultsStore implements PlatformPublishDefaultsStore {
  PlatformPublishDefaults? value;
  bool useScopedValues = false;
  final values = <String, PlatformPublishDefaults>{};
  Future<PlatformPublishDefaults?> Function(PlatformPublishDefaultsScope scope)?
      onLoad;
  Future<void>? saveGate;
  Completer<void>? saveStarted;
  Object? saveError;
  final loads = <PlatformPublishDefaultsScope>[];
  final saves =
      <({PlatformPublishDefaultsScope scope, PlatformPublishDefaults value})>[];

  @override
  Future<PlatformPublishDefaults?> load(PlatformPublishDefaultsScope scope) {
    loads.add(scope);
    return onLoad?.call(scope) ??
        Future.value(useScopedValues ? values[scope.storageKey] : value);
  }

  @override
  Future<void> save(
    PlatformPublishDefaultsScope scope,
    PlatformPublishDefaults defaults, {
    bool Function()? isCurrent,
  }) async {
    if (isCurrent != null && !isCurrent()) return;
    saveStarted?.complete();
    if (saveGate != null) await saveGate;
    if (isCurrent != null && !isCurrent()) return;
    if (saveError != null) throw saveError!;
    saves.add((scope: scope, value: defaults));
    value = defaults;
    values[scope.storageKey] = defaults;
  }

  @override
  Future<void> clearForDeletedAccount(String ownerUserId) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late File video;
  late File replacement;
  late TestPublishDraftStore drafts;
  late _DefaultsStore defaults;
  late AuthSession previous;
  late ThemeMode previousTheme;
  late int creatorLoads;
  late List<SocialConnectionResult> connections;

  setUpAll(() async {
    final fonts = FontLoader('Anuphan');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      fonts
          .addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
    }
    await fonts.load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    previous = PostDeeAuthSessionStore.instance.session;
    PostDeeAuthSessionStore.instance.signIn(AuthSession.authenticated(
      userId: 'test-user',
      idToken: 'test-token',
    ));
    previousTheme = AppTheme.isLightMode ? ThemeMode.light : ThemeMode.dark;
    AppTheme.applyThemeMode(ThemeMode.light);
    directory = Directory.systemTemp.createTempSync('remember-settings-');
    video = File('${directory.path}/first.mp4')..writeAsBytesSync([1, 2, 3]);
    replacement = File('${directory.path}/second.mp4')
      ..writeAsBytesSync([4, 5, 6]);
    drafts = TestPublishDraftStore();
    defaults = _DefaultsStore();
    creatorLoads = 0;
    connections = _connections;
  });

  tearDown(() {
    PostDeeAuthSessionStore.instance.signIn(previous);
    AppTheme.applyThemeMode(previousTheme);
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });

  Widget uploader({String? initialDraftId}) => MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: UploaderScreen(
            draftStore: drafts,
            platformPublishDefaultsStore: defaults,
            initialDraftId: initialDraftId,
            initialVideoPath: initialDraftId == null ? video.path : null,
            initialVideoName: 'first.mp4',
            initialVideoSizeBytes: 3,
            initialVideoWidth: 720,
            initialVideoHeight: 1280,
            loadSubscription: () async => _pro,
            loadSocialConnections: () async => connections,
            loadSocialPublishingReadiness: () async => [
              for (final connection in connections)
                SocialPublishingConnectionReadiness(
                  platform: connection.platform,
                  state: SocialPublishingState.connected,
                  connectionId: connection.connectionId,
                  connectionRevision: connection.connectionRevision,
                ),
            ],
            loadTikTokPublishingOptions: () async {
              creatorLoads += 1;
              return const TikTokPublishingOptionsResult(
                connectionId: 'local-tiktok',
                creatorInfoRevision: _revision,
                creatorInfo: TikTokCreatorInfo(
                  creatorAvatarUrl: '',
                  creatorUsername: 'seller',
                  creatorNickname: 'ร้าน TikTok ล่าสุด',
                  privacyLevelOptions: [TikTokPrivacyLevel.selfOnly],
                  commentDisabled: false,
                  duetDisabled: false,
                  stitchDisabled: false,
                  maxVideoPostDurationSec: 600,
                ),
              );
            },
            pickVideo: () async => PickedVideoFile(
              name: 'second.mp4',
              path: replacement.path,
              sizeBytes: 3,
              width: 720,
              height: 1280,
              durationSeconds: 10,
            ),
            probePublishMedia: probeValidPublishMedia,
          ),
        ),
      );

  void phoneSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> tapKey(WidgetTester tester, Key key) async {
    final finder = find.byKey(key);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> selectPlatform(WidgetTester tester, String platform,
      {String caption = 'คลิปใหม่ของร้าน'}) async {
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 1);
    await tester.enterText(
        find.byKey(const ValueKey('uploader-caption-field')), caption);
    await goToUploaderStep(tester, 2);
    await tapKey(tester, ValueKey('uploader-platform-$platform'));
  }

  Future<void> openSettings(WidgetTester tester,
          [String platform = 'YOUTUBE_SHORTS']) =>
      tapKey(tester, ValueKey('uploader-platform-settings-$platform'));

  Future<void> freshUploader(WidgetTester tester,
      {String platform = 'YOUTUBE_SHORTS',
      String caption = 'ชื่อคลิปถัดไป'}) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, platform, caption: caption);
    await openSettings(tester, platform);
  }

  bool selected(WidgetTester tester, String key) => find
      .descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byIcon(Icons.radio_button_checked_rounded),
      )
      .evaluate()
      .isNotEmpty;

  /// Every post goes out public (owner decision 2026-12-15): the YouTube
  /// settings show the audience instead of offering a choice, whatever a
  /// remembered value, older build or restored draft asked for.
  void expectPublicYouTube(WidgetTester tester) {
    expect(find.byKey(const ValueKey('uploader-youtube-visibility-public')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-youtube-visibility')),
        findsNothing);
  }

  Future<void> completeYouTube(WidgetTester tester,
      {bool synthetic = false}) async {
    await tapKey(tester, const ValueKey('uploader-youtube-made-for-kids-no'));
    await tapKey(
        tester,
        ValueKey(synthetic
            ? 'uploader-youtube-synthetic-yes'
            : 'uploader-youtube-synthetic-no'));
  }

  /// The title always follows the new clip's caption.
  void expectFreshYouTubeTitle(WidgetTester tester, String title) {
    expect(find.text(title), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-youtube-title')), findsNothing);
    expect(find.byKey(const ValueKey('uploader-youtube-guidelines-certified')),
        findsNothing);
  }

  /// Nothing about the content carried over: the AI question was answered
  /// "no" when YouTube was chosen, as every unanswered YouTube question is
  /// (owner decision 2026-12-17), so Save is ready.
  void expectFreshYouTubeContent(WidgetTester tester, String title) {
    expectFreshYouTubeTitle(tester, title);
    expect(selected(tester, 'uploader-youtube-synthetic-yes'), isFalse);
    expect(selected(tester, 'uploader-youtube-synthetic-no'), isTrue);
    expect(tester.widget<FilledButton>(find.byKey(_saveKey)).onPressed,
        isNotNull);
  }

  testWidgets(
      'new composer remembers the YouTube audience and AI answers, not the title, and stays public',
      (tester) async {
    phoneSize(tester);
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'YOUTUBE_SHORTS');
    await openSettings(tester);
    expect(
        find.text('บันทึกแล้วเครื่องนี้จะจำคำตอบเรื่องเนื้อหาสำหรับเด็ก '
            'และคำตอบเรื่อง AI ของช่องนี้ แต่ต้องเช็กคำตอบเรื่อง AI ทุกคลิป'),
        findsOneWidget);
    expectPublicYouTube(tester);
    await tapKey(tester, const ValueKey('uploader-youtube-title-edit'));
    await tester.enterText(find.byKey(const ValueKey('uploader-youtube-title')),
        'ชื่อเฉพาะของคลิปแรก');
    await completeYouTube(tester, synthetic: true);
    await tapKey(tester, _saveKey);
    expect(defaults.saves, hasLength(1));
    // The stored shape keeps its visibility key; it is always public now.
    expect(defaults.saves.single.value.toJson()['values'], {
      'visibility': 'public',
      'madeForKids': false,
      'containsSyntheticMedia': true,
    });

    await freshUploader(tester);
    expectPublicYouTube(tester);
    expect(selected(tester, 'uploader-youtube-made-for-kids-no'), isTrue);
    // The remembered AI answer is shown and can still be changed.
    expect(selected(tester, 'uploader-youtube-synthetic-yes'), isTrue);
    expectFreshYouTubeTitle(tester, 'ชื่อคลิปถัดไป');
    await tapKey(tester, const ValueKey('uploader-youtube-synthetic-no'));
    expect(selected(tester, 'uploader-youtube-synthetic-no'), isTrue);
    await tapKey(tester, const ValueKey('uploader-youtube-synthetic-yes'));
    expect(tester.widget<FilledButton>(find.byKey(_saveKey)).onPressed,
        isNotNull);
  });

  testWidgets('the remembered AI answer is shown in the review before posting',
      (tester) async {
    phoneSize(tester);
    defaults.value = PlatformPublishDefaults.fromSettings(
        SocialPlatform.youtubeShorts,
        const PlatformPublishSettings(
            youtubeVisibility: YouTubeVisibility.unlisted,
            youtubeMadeForKids: false,
            youtubeContainsSyntheticMedia: true));
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'YOUTUBE_SHORTS');
    // The YouTube settings were never opened for this clip.
    await goToUploaderStep(tester, 3);
    expect(find.byKey(const ValueKey('uploader-step-review')), findsOneWidget);
    expect(find.text('ภาพหรือเสียงจาก AI ที่ดูเหมือนจริง: มี'), findsOneWidget);
    expect(find.text('สำหรับเด็ก: ไม่ใช่'), findsOneWidget);
    expect(find.textContaining('กฎชุมชน YouTube:'), findsNothing);
    // The remembered unlisted choice goes out public (2026-12-15).
    expect(find.text('สาธารณะ (Public)'), findsWidgets);
    expect(find.text('ไม่เป็นสาธารณะ (Unlisted)'), findsNothing);
    expect(defaults.saves, isEmpty);
  });

  testWidgets('YouTube values remembered by an older build still load',
      (tester) async {
    phoneSize(tester);
    defaults.value = PlatformPublishDefaults.fromJson(const {
      'version': 1,
      'platform': 'YOUTUBE_SHORTS',
      'values': {'visibility': 'private', 'madeForKids': true},
    });
    expect(defaults.value, isNotNull);
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'YOUTUBE_SHORTS');
    await openSettings(tester);
    // The older private choice comes out public; the audience answer stays,
    // ahead of the "no" given to unanswered questions when YouTube is chosen
    // (owner decision 2026-12-17).
    expectPublicYouTube(tester);
    expect(selected(tester, 'uploader-youtube-made-for-kids-yes'), isTrue);
    expect(selected(tester, 'uploader-youtube-made-for-kids-no'), isFalse);
    // No AI answer was stored then, so it starts as "no" for this clip.
    expectFreshYouTubeContent(tester, 'คลิปใหม่ของร้าน');
    await tapKey(tester, _saveKey);
    expect(defaults.saves.single.value.toJson()['values'], {
      'visibility': 'public',
      'madeForKids': true,
      'containsSyntheticMedia': false,
    });
  });

  testWidgets('Cancel never writes changed platform defaults', (tester) async {
    phoneSize(tester);
    defaults.value = PlatformPublishDefaults.fromSettings(
        SocialPlatform.youtubeShorts,
        const PlatformPublishSettings(
            youtubeVisibility: YouTubeVisibility.unlisted,
            youtubeMadeForKids: false));
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'YOUTUBE_SHORTS');
    await openSettings(tester);
    expectPublicYouTube(tester);
    await tapKey(tester, const ValueKey('uploader-youtube-made-for-kids-yes'));
    await tapKey(tester, _cancelKey);
    expect(defaults.saves, isEmpty);

    await freshUploader(tester);
    expectPublicYouTube(tester);
    expect(selected(tester, 'uploader-youtube-made-for-kids-no'), isTrue);
    expect(defaults.saves, isEmpty);
  });

  testWidgets('closing the settings sheet never writes edited defaults',
      (tester) async {
    phoneSize(tester);
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'YOUTUBE_SHORTS');
    await openSettings(tester);
    // Both questions start as "no" when YouTube is chosen (owner decision
    // 2026-12-17); both are changed, then the sheet is closed.
    await tapKey(tester, const ValueKey('uploader-youtube-made-for-kids-yes'));
    await tapKey(tester, const ValueKey('uploader-youtube-synthetic-yes'));
    await tester.tap(find.byTooltip('ปิด').last);
    await tester.pumpAndSettle();
    expect(defaults.saves, isEmpty);
    await freshUploader(tester);
    expectPublicYouTube(tester);
    // Nothing was remembered: the next clip starts from "no" again.
    expect(selected(tester, 'uploader-youtube-made-for-kids-yes'), isFalse);
    expect(selected(tester, 'uploader-youtube-synthetic-yes'), isFalse);
    expect(selected(tester, 'uploader-youtube-made-for-kids-no'), isTrue);
  });

  for (final platform in ['INSTAGRAM_REELS', 'FACEBOOK_REELS']) {
    final instagram = platform == 'INSTAGRAM_REELS';
    final prefix = instagram ? 'instagram' : 'facebook';

    void expectDelivery(WidgetTester tester) {
      if (instagram) {
        expect(
            tester
                .widget<SwitchListTile>(find
                    .byKey(const ValueKey('uploader-instagram-share-to-feed')))
                .value,
            isFalse);
      } else {
        // Every post is published on the Page (owner decision 2026-12-15),
        // so there is no Page-draft choice to remember.
        expect(find.byKey(const ValueKey('uploader-facebook-publish-now')),
            findsOneWidget);
        expect(find.byKey(const ValueKey('uploader-facebook-publish')),
            findsNothing);
        expect(find.byKey(const ValueKey('uploader-facebook-page-draft')),
            findsNothing);
      }
    }

    // The AI label is remembered with the delivery choice since 2026-11-15;
    // Facebook's delivery is always publishing on the Page since 2026-12-15.
    testWidgets('$platform remembers delivery options and the AI label',
        (tester) async {
      phoneSize(tester);
      await tester.pumpWidget(uploader());
      await selectPlatform(tester, platform);
      await openSettings(tester, platform);
      expect(
          find.text(instagram
              ? 'บันทึกแล้วเครื่องนี้จะจำการแชร์ไปยังฟีดและคำตอบเรื่อง AI '
                  'ของบัญชีนี้ แต่ต้องเช็กคำตอบเรื่อง AI ทุกคลิป'
              : 'บันทึกแล้วเครื่องนี้จะจำคำตอบเรื่อง AI '
                  'ของเพจนี้ แต่ต้องเช็กคำตอบเรื่อง AI ทุกคลิป'),
          findsOneWidget);
      if (instagram) {
        await tapKey(
            tester, const ValueKey('uploader-instagram-share-to-feed'));
      }
      await tapKey(tester, ValueKey('uploader-$prefix-ai-yes'));
      await tapKey(tester, _saveKey);
      expect(defaults.saves, hasLength(1));
      expect(
          defaults.saves.single.value.toJson()['values'],
          instagram
              ? {'shareToFeed': false, 'isAiGenerated': true}
              : {'mode': 'publish', 'isAiGenerated': true});

      await freshUploader(tester, platform: platform);
      expectDelivery(tester);
      // The remembered label is shown and can still be changed or cleared.
      expect(selected(tester, 'uploader-$prefix-ai-yes'), isTrue);
      await tapKey(tester, ValueKey('uploader-$prefix-ai-clear'));
      expect(selected(tester, 'uploader-$prefix-ai-yes'), isFalse);
      expect(selected(tester, 'uploader-$prefix-ai-no'), isFalse);
      await tapKey(tester, _saveKey);
      expect(defaults.saves.last.value.toJson()['values'],
          containsPair('isAiGenerated', null));
    });

    testWidgets('$platform values remembered by an older build still load',
        (tester) async {
      phoneSize(tester);
      defaults.value = PlatformPublishDefaults.fromJson({
        'version': 1,
        'platform': platform,
        'values': instagram ? {'shareToFeed': false} : {'mode': 'pageDraft'},
      });
      expect(defaults.value, isNotNull);
      await tester.pumpWidget(uploader());
      await selectPlatform(tester, platform);
      await openSettings(tester, platform);
      expectDelivery(tester);
      // No label was stored then, so the member answers it for this clip.
      expect(selected(tester, 'uploader-$prefix-ai-yes'), isFalse);
      expect(selected(tester, 'uploader-$prefix-ai-no'), isFalse);
      if (!instagram) {
        // The older Page draft comes out published on the Page.
        await tapKey(tester, _saveKey);
        expect(defaults.saves.single.value.toJson()['values'],
            {'mode': 'publish', 'isAiGenerated': null});
      }
    });

    testWidgets('$platform remembered label is shown in the review',
        (tester) async {
      phoneSize(tester);
      defaults.value = PlatformPublishDefaults.fromSettings(
          SocialPlatform.values.firstWhere((p) => p.apiValue == platform),
          const PlatformPublishSettings(
            instagramShareToFeed: false,
            instagramIsAiGenerated: true,
            facebookPublishMode: FacebookPublishMode.pageDraft,
            facebookIsAiGenerated: true,
          ));
      await tester.pumpWidget(uploader());
      await selectPlatform(tester, platform);
      // The settings were never opened for this clip.
      await goToUploaderStep(tester, 3);
      expect(
          find.byKey(const ValueKey('uploader-step-review')), findsOneWidget);
      expect(find.text('สร้างโดย AI: ใช่'), findsOneWidget);
      if (!instagram) {
        // The remembered Page draft goes out published on the Page.
        expect(find.text('เผยแพร่บนเพจ'), findsWidgets);
        expect(find.textContaining('เก็บเป็นร่างบนเพจ'), findsNothing);
      }
      expect(defaults.saves, isEmpty);
    });

    testWidgets('replacing the clip keeps the $platform AI label',
        (tester) async {
      phoneSize(tester);
      await tester.pumpWidget(uploader());
      await selectPlatform(tester, platform);
      await openSettings(tester, platform);
      await tapKey(tester, ValueKey('uploader-$prefix-ai-no'));
      await tapKey(tester, _saveKey);
      await goToUploaderStep(tester, 0);
      await tapKey(tester, const ValueKey('uploader-video-preview-picker'));
      await goToUploaderStep(tester, 2);
      await openSettings(tester, platform);
      // Reusable like the delivery choice, and in sight to check for the new
      // clip.
      expect(selected(tester, 'uploader-$prefix-ai-no'), isTrue);
    });
  }

  for (final jumpToReview in [false, true]) {
    testWidgets(
        'remembered Instagram feed choice applies without opening settings via ${jumpToReview ? 'progress' : 'Next'}',
        (tester) async {
      phoneSize(tester);
      defaults.value = PlatformPublishDefaults.fromSettings(
          SocialPlatform.instagramReels,
          const PlatformPublishSettings(instagramShareToFeed: false));
      await tester.pumpWidget(uploader());
      await selectPlatform(tester, 'INSTAGRAM_REELS');
      if (jumpToReview) {
        await goToUploaderStep(tester, 3);
      } else {
        // Channels, clip and caption: the caption step's Next enters review,
        // which applies the remembered choice first.
        for (var step = 0; step < 3; step++) {
          await tapKey(tester, const ValueKey('uploader-wizard-next'));
        }
      }
      expect(
          find.byKey(const ValueKey('uploader-step-review')), findsOneWidget);
      expect(find.textContaining('Reels อย่างเดียว'), findsWidgets);
      expect(find.textContaining('Reels + ฟีด'), findsNothing);
      expect(defaults.loads, hasLength(1));
      expect(defaults.saves, isEmpty);
    });
  }

  testWidgets('saving a new draft still loads preferences in optional settings',
      (tester) async {
    phoneSize(tester);
    defaults.value = PlatformPublishDefaults.fromSettings(
        SocialPlatform.instagramReels,
        const PlatformPublishSettings(instagramShareToFeed: false));
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'INSTAGRAM_REELS');
    await tapKey(tester, const ValueKey('uploader-save-draft-button'));
    expect(drafts.savedRequests, hasLength(1));
    await openSettings(tester, 'INSTAGRAM_REELS');
    expect(
        tester
            .widget<SwitchListTile>(
                find.byKey(const ValueKey('uploader-instagram-share-to-feed')))
            .value,
        isFalse);
    await tapKey(tester, _cancelKey);
    await goToUploaderStep(tester, 3);
    expect(find.textContaining('Reels อย่างเดียว'), findsWidgets);
    expect(defaults.saves, isEmpty);
  });

  testWidgets('a new draft saved before channel selection still loads defaults',
      (tester) async {
    phoneSize(tester);
    defaults.value = PlatformPublishDefaults.fromSettings(
        SocialPlatform.instagramReels,
        const PlatformPublishSettings(instagramShareToFeed: false));
    await tester.pumpWidget(uploader());
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 1);
    await tester.enterText(find.byKey(const ValueKey('uploader-caption-field')),
        'คลิปใหม่ของร้าน');
    await tapKey(tester, const ValueKey('uploader-save-draft-button'));
    expect(drafts.savedRequests, hasLength(1));
    await goToUploaderStep(tester, 2);
    await tapKey(tester, const ValueKey('uploader-platform-INSTAGRAM_REELS'));
    await goToUploaderStep(tester, 3);
    expect(find.textContaining('Reels อย่างเดียว'), findsWidgets);
    expect(defaults.loads, hasLength(1));
    expect(defaults.saves, isEmpty);
  });

  testWidgets('remembered TikTok Direct cannot silently fall back to Inbox',
      (tester) async {
    phoneSize(tester);
    defaults.value = PlatformPublishDefaults.fromSettings(
        SocialPlatform.tiktok,
        const PlatformPublishSettings(
            tiktokPublishMode: TikTokPublishMode.directPost));
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'TIKTOK');
    // Choosing TikTok asks who can view (owner decision 2026-12-17); closed
    // unanswered, TikTok stays unfinished.
    expect(tikTokAudienceQuestion, findsOneWidget);
    await closeTikTokAudienceQuestion(tester);
    // Review opens TikTok's settings in place, still in Direct Post, with no
    // way to send a draft instead (owner decision 2026-12-15).
    await tapKey(tester, const ValueKey('uploader-progress-3'));
    expect(find.byKey(const ValueKey('uploader-platform-settings-sheet')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-tiktok-mode-direct')),
        findsNothing);
    expect(find.byKey(const ValueKey('uploader-tiktok-mode-inbox')),
        findsNothing);
    expect(
        tester
            .state<FormFieldState<TikTokPrivacyLevel>>(
                find.byKey(const ValueKey('uploader-tiktok-privacy')))
            .value,
        isNull);
    expect(
        tester
            .widget<CheckboxListTile>(
                find.byKey(const ValueKey('uploader-tiktok-music-consent')))
            .value,
        isFalse);
    expect(tester.widget<FilledButton>(find.byKey(_saveKey)).onPressed, isNull);
    await tapKey(tester, _cancelKey);
    // Closed unsaved: the TikTok row says what is missing.
    expect(find.byKey(const ValueKey('uploader-step-body-2')), findsOneWidget);
    expect(find.text('ต้องตั้งค่าโพสต์ตรง'), findsOneWidget);
    expect(find.text('ร่างใน TikTok'), findsNothing);
    expect(find.byKey(const ValueKey('publish-review-confirm')), findsNothing);
    expect(
        find.byKey(const ValueKey('uploader-platform-validation-TIKTOK')),
        findsOneWidget);
    await tapKey(tester, const ValueKey('uploader-save-draft-button'));
    final settings = drafts.savedRequests.single.platformSettings;
    expect(settings.tiktokPublishMode, TikTokPublishMode.directPost);
    expect(settings.canSubmit(SocialPlatform.tiktok), isFalse);
    expect(defaults.saves, isEmpty);
  });

  testWidgets(
      'unfinished TikTok settings are flagged inside the TikTok row on its own '
      'settings button', (tester) async {
    phoneSize(tester);
    defaults.value = PlatformPublishDefaults.fromSettings(
        SocialPlatform.tiktok,
        const PlatformPublishSettings(
            tiktokPublishMode: TikTokPublishMode.directPost));
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'TIKTOK');
    // Who can view, asked when TikTok is chosen (owner decision 2026-12-17),
    // is left unanswered.
    await closeTikTokAudienceQuestion(tester);
    // A second, ready channel must keep its normal settings button.
    await tapKey(tester, const ValueKey('uploader-platform-INSTAGRAM_REELS'));
    await tapKey(tester, const ValueKey('uploader-progress-3'));
    // Review asks for TikTok's settings in place; closed unsaved, the row
    // shows what is missing.
    await tapKey(tester, _cancelKey);

    final row = find.byKey(const ValueKey('uploader-platform-row-TIKTOK'));
    final validation =
        find.byKey(const ValueKey('uploader-platform-validation-TIKTOK'));
    final settingsButton =
        find.byKey(const ValueKey('uploader-platform-settings-TIKTOK'));
    expect(validation, findsOneWidget);
    expect(find.text('เลือกผู้ที่สามารถดูวิดีโอ TikTok'), findsOneWidget);
    // The message sits in the selected row's tinted area, not on the list's
    // plain card surface between two rows.
    expect(find.descendant(of: row, matching: validation), findsOneWidget);
    // It reads as the settings button's error: directly under the button.
    expect(tester.getRect(validation).top,
        greaterThanOrEqualTo(tester.getRect(settingsButton).bottom));
    expect(tester.getRect(validation).left,
        tester.getRect(settingsButton).left);
    expect(
        tester.getRect(validation).bottom,
        lessThanOrEqualTo(tester
            .getRect(
                find.byKey(const ValueKey('uploader-platform-row-YOUTUBE_SHORTS')))
            .top));
    // One way to fix it: the row's own settings button, outlined in red.
    expect(
        find.byKey(const ValueKey('uploader-platform-validation-edit-TIKTOK')),
        findsNothing);
    expect(find.text('แก้การตั้งค่าช่องทางนี้'), findsNothing);
    final style = tester.widget<OutlinedButton>(settingsButton).style;
    expect(style?.side?.resolve(<WidgetState>{})?.color, AppTheme.danger);
    expect(
        tester
            .widget<OutlinedButton>(
                find.byKey(const ValueKey('uploader-platform-settings-INSTAGRAM_REELS')))
            .style
            ?.side
            ?.resolve(<WidgetState>{})
            ?.color,
        isNot(AppTheme.danger));
    await tapKey(tester, const ValueKey('uploader-platform-settings-TIKTOK'));
    expect(find.byKey(const ValueKey('uploader-platform-settings-sheet')),
        findsOneWidget);
  });

  testWidgets('a timed-out defaults read unlocks review controls safely',
      (tester) async {
    phoneSize(tester);
    final pending = Completer<PlatformPublishDefaults?>();
    defaults.onLoad = (_) => pending.future;
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'INSTAGRAM_REELS');
    // Remembered settings are read on the way into review: from the caption
    // step's Next. A read that times out stops the seller on channels.
    await goToUploaderStep(tester, 1);
    final next = find.byKey(const ValueKey('uploader-wizard-next'));
    final scroll = tester.state<ScrollableState>(uploaderMainScroll);
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('uploader-step-body-2')), findsOneWidget);
    final notice = find.text(
        'โหลดค่าที่จำไว้ไม่สำเร็จ กรุณาเปิดตั้งค่าช่องทางเพื่อตรวจสอบก่อน');
    expect(notice.hitTestable(), findsOneWidget);
    expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
    pending.complete(PlatformPublishDefaults.fromSettings(
        SocialPlatform.instagramReels,
        const PlatformPublishSettings(instagramShareToFeed: false)));
    await tester.pumpAndSettle();
    expect(find.text('แชร์ในฟีด'), findsOneWidget);
    expect(find.text('ไม่แชร์ในฟีด'), findsNothing);
    expect(defaults.saves, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('saved choices for this clip win over a later defaults read',
      (tester) async {
    phoneSize(tester);
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'YOUTUBE_SHORTS');
    await openSettings(tester);
    await completeYouTube(tester, synthetic: true);
    await tapKey(tester, _saveKey);
    final loadsAfterSave = defaults.loads.length;
    defaults.value = PlatformPublishDefaults.fromSettings(
        SocialPlatform.youtubeShorts,
        const PlatformPublishSettings(
            youtubeVisibility: YouTubeVisibility.public,
            youtubeMadeForKids: true));

    await openSettings(tester);
    expect(defaults.loads, hasLength(loadsAfterSave));
    expectPublicYouTube(tester);
    expect(selected(tester, 'uploader-youtube-made-for-kids-no'), isTrue);
    expect(selected(tester, 'uploader-youtube-synthetic-yes'), isTrue);
  });

  testWidgets('a failed defaults read leaves the clip settings usable',
      (tester) async {
    phoneSize(tester);
    defaults.onLoad = (_) async => throw StateError('private-storage-error');
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'YOUTUBE_SHORTS');
    await openSettings(tester);
    expect(find.text('โหลดค่าที่จำไว้ไม่สำเร็จ ตั้งค่าสำหรับคลิปนี้ได้ตามปกติ'),
        findsOneWidget);
    expect(find.textContaining('private-storage-error'), findsNothing);
    await completeYouTube(tester);
    await tapKey(tester, _saveKey);
    expect(defaults.saves, hasLength(1));
    await openSettings(tester);
    expect(selected(tester, 'uploader-youtube-made-for-kids-no'), isTrue);
    expect(selected(tester, 'uploader-youtube-synthetic-no'), isTrue);
    expect(tester.widget<FilledButton>(find.byKey(_saveKey)).onPressed,
        isNotNull);
  });

  testWidgets('a failed defaults write keeps the applied current-clip choices',
      (tester) async {
    phoneSize(tester);
    defaults.saveError = StateError('private-storage-error');
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'YOUTUBE_SHORTS');
    await openSettings(tester);
    await completeYouTube(tester, synthetic: true);
    await tapKey(tester, _saveKey);
    expect(
        find.text('ใช้การตั้งค่ากับคลิปนี้แล้ว แต่จำค่าไว้ใช้ครั้งถัดไปไม่สำเร็จ'),
        findsOneWidget);
    expect(find.textContaining('private-storage-error'), findsNothing);
    await openSettings(tester);
    expectPublicYouTube(tester);
    expect(selected(tester, 'uploader-youtube-made-for-kids-no'), isTrue);
    expect(selected(tester, 'uploader-youtube-synthetic-yes'), isTrue);
    expect(defaults.saves, isEmpty);
  });

  testWidgets('cancelled pending defaults never reopen or mutate the sheet',
      (tester) async {
    phoneSize(tester);
    final pending = Completer<PlatformPublishDefaults?>();
    defaults.onLoad = (_) => pending.future;
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'YOUTUBE_SHORTS');
    final settings =
        find.byKey(const ValueKey('uploader-platform-settings-YOUTUBE_SHORTS'));
    await tester.ensureVisible(settings);
    await tester.tap(settings);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('uploader-platform-defaults-loading')),
        findsOneWidget);
    await tester.tap(find.byKey(_cancelKey));
    await tester.pump(const Duration(milliseconds: 400));
    pending.complete(PlatformPublishDefaults.fromSettings(
        SocialPlatform.youtubeShorts,
        const PlatformPublishSettings(
            youtubeVisibility: YouTubeVisibility.public,
            youtubeMadeForKids: true)));
    await tester.pumpAndSettle();
    expect(find.byKey(_saveKey), findsNothing);
    expect(defaults.saves, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an old defaults response is discarded across sign-in lifecycles',
      (tester) async {
    phoneSize(tester);
    final pending = Completer<PlatformPublishDefaults?>();
    defaults.onLoad = (_) => pending.future;
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'YOUTUBE_SHORTS');
    final settings =
        find.byKey(const ValueKey('uploader-platform-settings-YOUTUBE_SHORTS'));
    await tester.ensureVisible(settings);
    await tester.tap(settings);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('uploader-platform-defaults-loading')),
        findsOneWidget);
    PostDeeAuthSessionStore.instance.signIn(AuthSession.authenticated(
        userId: 'another-owner', idToken: 'another-token'));
    await tester.pump();
    PostDeeAuthSessionStore.instance.signIn(AuthSession.authenticated(
        userId: 'test-user', idToken: 'new-sign-in-token'));
    pending.complete(PlatformPublishDefaults.fromSettings(
        SocialPlatform.youtubeShorts,
        const PlatformPublishSettings(
            youtubeVisibility: YouTubeVisibility.public,
            youtubeMadeForKids: true)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('uploader-youtube-visibility-public')),
        findsNothing);
    final save = find.byKey(_saveKey);
    if (save.evaluate().isNotEmpty) {
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
    }
    expect(defaults.saves, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a pending defaults write cannot survive a new sign-in lifecycle',
      (tester) async {
    phoneSize(tester);
    final pending = Completer<void>();
    final started = Completer<void>();
    defaults.saveGate = pending.future;
    defaults.saveStarted = started;
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'YOUTUBE_SHORTS');
    await openSettings(tester);
    await completeYouTube(tester);
    await tester.tap(find.byKey(_saveKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(started.isCompleted, isTrue);
    PostDeeAuthSessionStore.instance.signIn(AuthSession.authenticated(
        userId: 'another-owner', idToken: 'another-token'));
    await tester.pump();
    PostDeeAuthSessionStore.instance.signIn(AuthSession.authenticated(
        userId: 'test-user', idToken: 'new-sign-in-token'));
    pending.complete();
    await tester.pumpAndSettle();
    expect(defaults.saves, isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final failSave in [false, true]) {
    testWidgets(
        'an explicit defaults save ${failSave ? 'can fail safely' : 'finishes'} after closing the composer',
        (tester) async {
      phoneSize(tester);
      final pending = Completer<void>();
      final started = Completer<void>();
      defaults.saveGate = pending.future;
      defaults.saveStarted = started;
      defaults.saveError =
          failSave ? StateError('private-storage-error') : null;
      await tester.pumpWidget(uploader());
      await selectPlatform(tester, 'YOUTUBE_SHORTS');
      await openSettings(tester);
      await completeYouTube(tester);
      await tester.tap(find.byKey(_saveKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(started.isCompleted, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      pending.complete();
      await tester.pumpAndSettle();
      expect(defaults.saves, hasLength(failSave ? 0 : 1));
      if (!failSave) {
        expect(defaults.saves.single.scope.ownerUserId, 'test-user');
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('restored drafts keep their settings ahead of reusable defaults',
      (tester) async {
    phoneSize(tester);
    defaults.value = PlatformPublishDefaults.fromSettings(
        SocialPlatform.youtubeShorts,
        const PlatformPublishSettings(
            youtubeVisibility: YouTubeVisibility.public,
            youtubeMadeForKids: true));
    final saved = await drafts.saveDraft(PublishDraftSaveRequest(
      id: 'youtube-draft',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
      videoFile: video,
      videoName: 'first.mp4',
      videoSizeBytes: 3,
      videoWidth: 720,
      videoHeight: 1280,
      caption: 'แคปชั่นของร่างเดิม',
      aiGuidance: '',
      watermarkEnabled: false,
      platformApiValues: {'YOUTUBE_SHORTS'},
      platformSettings: const PlatformPublishSettings(
        youtubeTitle: 'ชื่อที่ตั้งในร่างเดิม',
        youtubeVisibility: YouTubeVisibility.unlisted,
        youtubeMadeForKids: false,
        youtubeContainsSyntheticMedia: true,
      ),
    ));
    await tester.pumpWidget(uploader(initialDraftId: saved.id));
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 2);
    await openSettings(tester);
    expect(defaults.loads, isEmpty);
    // The draft's unlisted choice goes out public (2026-12-15); its own
    // answers still win over the remembered ones.
    expectPublicYouTube(tester);
    expect(selected(tester, 'uploader-youtube-made-for-kids-no'), isTrue);
    expect(selected(tester, 'uploader-youtube-synthetic-yes'), isTrue);
    // The draft's answers are complete; no tick has to be given again.
    expect(tester.widget<FilledButton>(find.byKey(_saveKey)).onPressed,
        isNotNull);
    expect(
        tester
            .widget<TextField>(
                find.byKey(const ValueKey('uploader-youtube-title')))
            .controller!
            .text,
        'ชื่อที่ตั้งในร่างเดิม');
    await tapKey(tester, _cancelKey);
    await tapKey(tester, const ValueKey('uploader-save-draft-button'));
    expect(drafts.savedRequests, hasLength(2));
    final resaved = drafts.savedRequests.last.platformSettings;
    expect(resaved.youtubeVisibility, YouTubeVisibility.public);
    expect(resaved.youtubeMadeForKids, isFalse);
    expect(resaved.youtubeTitle, 'ชื่อที่ตั้งในร่างเดิม');
  });

  testWidgets(
      'remembered TikTok Direct still requests fresh publishing choices',
      (tester) async {
    phoneSize(tester);
    defaults.value = PlatformPublishDefaults.fromSettings(
        SocialPlatform.tiktok,
        const PlatformPublishSettings(
          tiktokPublishMode: TikTokPublishMode.directPost,
          tiktokPrivacyLevel: TikTokPrivacyLevel.selfOnly,
          tiktokCreatorInfoRevision: _revision,
          tiktokAllowComment: true,
          tiktokAllowDuet: true,
          tiktokAllowStitch: true,
          tiktokIsAigc: true,
          tiktokMusicUsageConfirmed: true,
          tiktokVideoDurationSeconds: 10,
        ));
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'TIKTOK');
    // Choosing TikTok asks only who can view (owner decision 2026-12-17);
    // it is closed unanswered, so the settings below still ask everything.
    expect(tikTokAudienceQuestion, findsOneWidget);
    await closeTikTokAudienceQuestion(tester);
    await openSettings(tester, 'TIKTOK');
    // Direct Post, the only way while TikTok offers it (2026-12-15).
    expect(find.byKey(const ValueKey('uploader-tiktok-mode-direct')),
        findsNothing);
    expect(find.byKey(const ValueKey('uploader-tiktok-mode-inbox')),
        findsNothing);
    // Read once when TikTok was chosen (for its question) and again for
    // these settings.
    expect(creatorLoads, 2);
    expect(
        tester
            .state<FormFieldState<TikTokPrivacyLevel>>(
                find.byKey(const ValueKey('uploader-tiktok-privacy')))
            .value,
        isNull);
    for (final key in [
      'uploader-tiktok-allow-comment',
      'uploader-tiktok-allow-duet',
      'uploader-tiktok-allow-stitch',
      'uploader-tiktok-aigc',
      'uploader-tiktok-music-consent',
    ]) {
      expect(tester.widget<CheckboxListTile>(find.byKey(ValueKey(key))).value,
          isFalse);
    }
    expect(tester.widget<FilledButton>(find.byKey(_saveKey)).onPressed, isNull);
  });

  List<SocialConnectionResult> directPostClosed() => [
        for (final connection in _connections)
          connection.platform == 'TIKTOK'
              ? SocialConnectionResult(
                  platform: connection.platform,
                  connected: true,
                  connectionId: connection.connectionId,
                  connectionRevision: connection.connectionRevision,
                  externalAccountId: connection.externalAccountId,
                  displayName: connection.displayName)
              : connection,
      ];

  const rememberedDirect = PlatformPublishSettings(
    tiktokPublishMode: TikTokPublishMode.directPost,
    tiktokPrivacyLevel: TikTokPrivacyLevel.selfOnly,
    tiktokCreatorInfoRevision: _revision,
    tiktokMusicUsageConfirmed: true,
  );

  testWidgets(
      'remembered TikTok Direct opens as a draft while Direct Post is closed',
      (tester) async {
    phoneSize(tester);
    connections = directPostClosed();
    defaults.value = PlatformPublishDefaults.fromSettings(
        SocialPlatform.tiktok, rememberedDirect);
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'TIKTOK');
    await openSettings(tester, 'TIKTOK');
    expect(find.byKey(const ValueKey('uploader-platform-settings-sheet')),
        findsOneWidget);
    // The draft: no Direct Post audience to choose.
    expect(find.byKey(const ValueKey('uploader-tiktok-privacy')), findsNothing);
    expect(creatorLoads, 0);
    await tapKey(tester, _cancelKey);
    expect(defaults.saves, isEmpty,
        reason: 'the closed switch never rewrites the remembered choice');
  });

  testWidgets(
      'choosing TikTok switches remembered TikTok Direct to the draft without '
      'saving it',
      (tester) async {
    phoneSize(tester);
    connections = directPostClosed();
    defaults.value = PlatformPublishDefaults.fromSettings(
        SocialPlatform.tiktok, rememberedDirect);
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'TIKTOK');
    // Remembered choices are applied when the channel is chosen (owner
    // decision 2026-12-17), so the switch to the draft shows at once.
    expect(defaults.loads, isNotEmpty);
    expect(find.byKey(const ValueKey('uploader-platform-note-TIKTOK')),
        findsOneWidget);
    expect(tikTokAudienceQuestion, findsNothing);
    await goToUploaderStep(tester, 3);
    expect(find.byKey(const ValueKey('publish-review-confirm')), findsOneWidget);
    await goToUploaderStep(tester, 2);
    expect(find.byKey(const ValueKey('uploader-platform-note-TIKTOK')),
        findsOneWidget);
    expect(find.text('ร่างใน TikTok'), findsOneWidget);
    expect(creatorLoads, 0);
    expect(defaults.saves, isEmpty);
    expect(defaults.value!.applyTo(const PlatformPublishSettings())
            .tiktokPublishMode,
        TikTokPublishMode.directPost);
  });

  testWidgets(
      'replacing the clip keeps the YouTube answers but not the title',
      (tester) async {
    phoneSize(tester);
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'YOUTUBE_SHORTS');
    await openSettings(tester);
    await tapKey(tester, const ValueKey('uploader-youtube-title-edit'));
    await tester.enterText(find.byKey(const ValueKey('uploader-youtube-title')),
        'ชื่อเฉพาะของคลิปแรก');
    await completeYouTube(tester, synthetic: true);
    await tapKey(tester, _saveKey);
    await goToUploaderStep(tester, 0);
    await tapKey(tester, const ValueKey('uploader-video-preview-picker'));
    await goToUploaderStep(tester, 2);
    await openSettings(tester);
    expectPublicYouTube(tester);
    expect(selected(tester, 'uploader-youtube-made-for-kids-no'), isTrue);
    // The AI answer is reusable like the audience (2026-11-15) and stays
    // visible for the member to check against the new clip.
    expect(selected(tester, 'uploader-youtube-synthetic-yes'), isTrue);
    expectFreshYouTubeTitle(tester, 'คลิปใหม่ของร้าน');
  });

  testWidgets('replacing a clip cannot carry settings into a different channel',
      (tester) async {
    phoneSize(tester);
    defaults.useScopedValues = true;
    await tester.pumpWidget(uploader());
    await selectPlatform(tester, 'YOUTUBE_SHORTS');
    await openSettings(tester);
    // "Yes" to both, so they cannot be mistaken for the "no" every
    // unanswered YouTube question gets when chosen (owner decision
    // 2026-12-17).
    await tapKey(tester, const ValueKey('uploader-youtube-made-for-kids-yes'));
    await tapKey(tester, const ValueKey('uploader-youtube-synthetic-yes'));
    await tapKey(tester, _saveKey);
    final originalScope = defaults.saves.single.scope;
    connections = [
      for (final connection in _connections)
        if (connection.platform != 'YOUTUBE_SHORTS') connection,
      const SocialConnectionResult(
        platform: 'YOUTUBE_SHORTS',
        connected: true,
        connectionId: 'another-youtube-connection',
        connectionRevision: _revision,
        externalAccountId: 'another-youtube-seller',
        displayName: 'อีกช่อง YouTube',
      ),
    ];
    await tapKey(
        tester, const ValueKey('uploader-refresh-publishing-readiness'));
    await goToUploaderStep(tester, 0);
    await tapKey(tester, const ValueKey('uploader-video-preview-picker'));
    await goToUploaderStep(tester, 2);
    await openSettings(tester);
    expect(defaults.loads.last, isNot(originalScope));
    expectPublicYouTube(tester);
    // The other channel starts again from "no".
    expect(selected(tester, 'uploader-youtube-made-for-kids-yes'), isFalse);
    expect(selected(tester, 'uploader-youtube-made-for-kids-no'), isTrue);
    expectFreshYouTubeContent(tester, 'คลิปใหม่ของร้าน');
    expect(defaults.saves, hasLength(1));
  });
}
