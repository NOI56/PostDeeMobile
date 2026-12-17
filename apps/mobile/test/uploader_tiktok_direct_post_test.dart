import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'support/channel_ready_test_actions.dart';

const _revision =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _pro = SubscriptionStatusResult(
    userId: 'test-user',
    plan: 'PRO',
    status: 'ACTIVE',
    phoneVerified: true,
    requiresPhoneVerification: false,
    canUseFreePostQuota: false,
    canSchedule: true,
    canUseAiCaptions: true,
    canUseAnalytics: true);

TikTokPublishingOptionsResult _options({
  List<TikTokPrivacyLevel> privacy = const [
    TikTokPrivacyLevel.publicToEveryone,
    TikTokPrivacyLevel.mutualFollowFriends,
    TikTokPrivacyLevel.selfOnly
  ],
  String revision = _revision,
  bool duetDisabled = true,
}) =>
    TikTokPublishingOptionsResult(
        connectionId: 'local-tiktok',
        creatorInfoRevision: revision,
        creatorInfo: TikTokCreatorInfo(
            creatorAvatarUrl: '',
            creatorUsername: 'seller',
            creatorNickname: 'คนขายทดสอบ',
            privacyLevelOptions: privacy,
            commentDisabled: false,
            duetDisabled: duetDisabled,
            stitchDisabled: false,
            maxVideoPostDurationSec: 3600));

void main() {
  late Directory root;
  late File source;
  late File prepared;
  late AuthSession previous;
  late TestPublishDraftStore store;
  late List<String> events;
  late List<CreatePostRequest> requests;
  var optionLoads = 0;
  var connectionLoads = 0;
  var durationLoads = 0;
  var directPostEnabled = true;
  // The server's TikTok accounts post publicly and send drafts without the
  // caption (directPostPublicOnly / inboxDraftCaptionIncluded).
  var publicOnly = false;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    previous = PostDeeAuthSessionStore.instance.session;
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'test-user'));
    root = Directory.systemTemp.createTempSync('direct-post-widget-');
    source = File('${root.path}/source.mp4')..writeAsBytesSync([1, 2, 3]);
    prepared = File('${root.path}/prepared.mp4')
      ..writeAsBytesSync([4, 5, 6, 7]);
    store = TestPublishDraftStore();
    events = [];
    requests = [];
    optionLoads = 0;
    connectionLoads = 0;
    durationLoads = 0;
    directPostEnabled = true;
    publicOnly = false;
  });
  tearDown(() {
    PostDeeAuthSessionStore.instance.signIn(previous);
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  Widget app(
          {Future<TikTokPublishingOptionsResult> Function()? options,
          Future<TikTokPublishingOptionsResult> Function()? durationOptions,
          DateTime Function()? now,
          UploaderPostCreator? post,
          double? duration = 1.25,
          String? initialDraftId,
          Locale? locale,
          PlatformPublishSettings? postAgainSettings}) =>
      MaterialApp(
          locale: locale,
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: locale == null
              ? null
              : const [
                  PostDeeLocalizations.delegate,
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
          home: Scaffold(
              body: UploaderScreen(
        initialCaption: postAgainSettings == null ? null : 'Post again clip',
        initialPlatformSettings: postAgainSettings,
        initialPlatformApiValues:
            postAgainSettings == null ? const {} : const {'TIKTOK'},
        probePublishMedia: probeValidPublishMedia,
        loadSocialPublishingReadiness: () async => const [
          SocialPublishingConnectionReadiness(
              platform: 'TIKTOK',
              state: SocialPublishingState.connected,
              connectionId: 'local-tiktok',
              connectionRevision: _revision),
        ],
        draftStore: store,
        initialDraftId: initialDraftId,
        initialVideoPath: initialDraftId == null ? source.path : null,
        initialVideoName: initialDraftId == null ? 'source.mp4' : null,
        initialVideoSizeBytes: 3,
        initialVideoWidth: 720,
        initialVideoHeight: 1280,
        loadSubscription: () async => _pro,
        loadSocialConnections: () async {
          connectionLoads++;
          return [
            SocialConnectionResult(
                platform: 'TIKTOK',
                directPostEnabled: directPostEnabled,
                directPostPublicOnly: publicOnly,
                inboxDraftCaptionIncluded: !publicOnly,
                connected: true,
                connectionId: 'local-tiktok',
                connectionRevision: _revision,
                externalAccountId: 'seller',
                displayName: 'ชื่อบัญชีจากรายการเดิม')
          ];
        },
        now: now ?? DateTime.now,
        // Like the default client in tests, the account limit is unavailable
        // unless a test supplies the background account details.
        loadTikTokDurationOptions: () async {
          durationLoads++;
          if (durationOptions != null) return durationOptions();
          throw const ApiException('unavailable');
        },
        loadTikTokPublishingOptions: () async {
          optionLoads++;
          return await (options?.call() ?? Future.value(_options()));
        },
        checkPublishingReadiness: () async {},
        prepareTikTokVideo: (request) async {
          events.add('prepare');
          expect(request.maxDurationSeconds, 600);
          return TikTokPreparedVideoResult(
              file: prepared,
              fileName: 'ready.mp4',
              sizeBytes: 4,
              width: 720,
              height: 1280,
              durationSeconds: duration);
        },
        createUpload: (_) async {
          events.add('upload');
          return const UploadResult(
              id: 'upload',
              videoS3Key: 'uploads/ready.mp4',
              storageProvider: 'mock');
        },
        uploadVideoFile: (_, __) async {
          events.add('file');
        },
        createPost: post ??
            (request) async {
              requests.add(request);
              events.add('post');
              return QueuedPostResult(
                  id: 'post',
                  videoS3Key: request.videoS3Key,
                  platforms: request.platforms,
                  status: 'PUBLISHING');
            },
      )));

  /// Opens TikTok's settings. While Direct Post is open the sheet starts in
  /// Direct Post and loads the account details at once (owner decision
  /// 2026-12-15: every post goes out public, there is no draft to choose).
  /// [settleSheet] false leaves a running progress bar unsettled.
  Future<void> openSettings(WidgetTester tester,
      {String captionText = 'Direct clip', bool settleSheet = true}) async {
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 1);
    final caption = find.byKey(const ValueKey('uploader-caption-field'));
    await tester.ensureVisible(caption);
    await tester.enterText(caption, captionText);
    await goToUploaderStep(tester, 2);
    final platform = find.byKey(const ValueKey('uploader-platform-TIKTOK'));
    await tester.ensureVisible(platform);
    await tester.tap(platform);
    await tester.pumpAndSettle();
    // These tests go through TikTok's full settings, not the one question
    // asked when TikTok is chosen (owner decision 2026-12-17).
    await closeTikTokAudienceQuestion(tester);
    await waitForChannelReadyToast(tester);
    final settings =
        find.byKey(const ValueKey('uploader-platform-settings-TIKTOK'));
    await tester.ensureVisible(settings);
    await tester.tap(settings);
    if (settleSheet) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> choosePrivacy(WidgetTester tester, String privacy) async {
    final dropdown = find.byKey(const ValueKey('uploader-tiktok-privacy'));
    await tester.ensureVisible(dropdown);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text(privacy).last);
    await tester.pumpAndSettle();
  }

  /// Answers the Direct Post choices the sheet opened with: who can view and
  /// the music confirmation.
  Future<void> chooseDirect(WidgetTester tester,
      {String privacy = 'เฉพาะฉัน'}) async {
    await choosePrivacy(tester, privacy);
    final music = find.byKey(const ValueKey('uploader-tiktok-music-consent'));
    await tester.ensureVisible(music);
    await tester.tap(music);
    await tester.pumpAndSettle();
  }

  Future<void> saveSettings(WidgetTester tester) async {
    final save = find.byKey(const ValueKey('uploader-platform-settings-save'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
  }

  Future<void> tapSetting(WidgetTester tester, String suffix) async {
    final control = find.byKey(ValueKey('uploader-tiktok-$suffix'));
    await tester.ensureVisible(control);
    await tester.tap(control);
    await tester.pumpAndSettle();
  }

  bool settingChecked(WidgetTester tester, String suffix) => tester
      .widget<CheckboxListTile>(find.byKey(ValueKey('uploader-tiktok-$suffix')))
      .value!;

  Future<void> submit(WidgetTester tester) async {
    await goToUploaderStep(tester, 3);
    final confirm = find.byKey(const ValueKey('publish-review-confirm'));
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
  }

  Future<void> requestReview(WidgetTester tester) async {
    final progress = find.byKey(const ValueKey('uploader-progress-3'));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(progress);
    await tester.tap(progress);
    await tester.pumpAndSettle();
  }

  /// Review opens TikTok's settings in place without the old consent; the
  /// sheet is left open.
  Future<void> expectFreshConsentRequired(WidgetTester tester) async {
    await requestReview(tester);
    expect(find.byKey(const ValueKey('publish-review-confirm')), findsNothing);
    expect(find.byKey(const ValueKey('uploader-platform-settings-sheet')),
        findsOneWidget);
    expect(settingChecked(tester, 'music-consent'), isFalse);
    expect(
        tester
            .widget<FilledButton>(find.byKey(
                const ValueKey('uploader-platform-settings-save')))
            .onPressed,
        isNull);
  }

  testWidgets('Direct starts without privacy, interactions or consent selected',
      (tester) async {
    await tester.pumpWidget(app());
    await openSettings(tester);
    // Every post goes out public: with Direct Post open the sheet starts in
    // it, with no draft to choose instead.
    expect(find.byKey(const ValueKey('uploader-tiktok-mode-direct')),
        findsNothing);
    expect(find.byKey(const ValueKey('uploader-tiktok-mode-inbox')),
        findsNothing);
    expect(find.text('ตั้งค่าต่อใน TikTok'), findsNothing);
    // Direct names the account from TikTok's latest creator info.
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('uploader-platform-settings-sheet')),
            matching: find.text('ชื่อบัญชีจากรายการเดิม')),
        findsNothing);
    final privacy = tester.widget<DropdownButtonFormField<TikTokPrivacyLevel>>(
        find.byKey(const ValueKey('uploader-tiktok-privacy')));
    expect(privacy.initialValue, isNull);
    for (final name in ['comment', 'duet', 'stitch']) {
      final control = tester.widget<CheckboxListTile>(
          find.byKey(ValueKey('uploader-tiktok-allow-$name')));
      expect(control.value, isFalse);
      expect(control.onChanged == null, name == 'duet');
    }
    expect(
        tester
            .widget<CheckboxListTile>(
                find.byKey(const ValueKey('uploader-tiktok-music-consent')))
            .value,
        isFalse);
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const ValueKey('uploader-platform-settings-save')))
            .onPressed,
        isNull);
    expect(find.text('คนขายทดสอบ'), findsWidgets);
    // One read when TikTok is chosen (owner decision 2026-12-17), one when
    // the sheet opens.
    expect(optionLoads, 2, reason: 'opening Direct reads creator info once');
  });

  testWidgets(
    'music confirmation before choosing viewers survives and submits final privacy',
    (tester) async {
      await tester.pumpWidget(app());
      await openSettings(tester);
      await tapSetting(tester, 'music-consent');
      expect(settingChecked(tester, 'music-consent'), isTrue);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('uploader-platform-settings-save')),
            )
            .onPressed,
        isNull,
        reason: 'Explicit music consent cannot supply a missing viewer choice',
      );

      await choosePrivacy(tester, 'เฉพาะฉัน');
      expect(settingChecked(tester, 'music-consent'), isTrue);
      await choosePrivacy(tester, 'ทุกคน');
      expect(settingChecked(tester, 'music-consent'), isTrue);
      await choosePrivacy(tester, 'ทุกคน');
      expect(settingChecked(tester, 'music-consent'), isTrue);
      await saveSettings(tester);
      await submit(tester);
      expect(
        requests.single.platformSettings['TIKTOK'],
        containsPair('privacyLevel', 'PUBLIC_TO_EVERYONE'),
      );
      expect(
        requests.single.platformSettings['TIKTOK'],
        containsPair('musicUsageConfirmed', true),
      );
      expect(events, ['prepare', 'upload', 'file', 'post']);
    },
  );

  for (final field in {
    'allow-comment': 'disableComment',
    'allow-duet': 'disableDuet',
    'allow-stitch': 'disableStitch',
    'aigc': 'isAigc',
  }.entries) {
    testWidgets('${field.key} edits preserve explicit music confirmation', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(options: () async => _options(duetDisabled: false)),
      );
      await openSettings(tester);
      await chooseDirect(tester);
      await tapSetting(tester, field.key);
      expect(settingChecked(tester, 'music-consent'), isTrue);
      expect(settingChecked(tester, field.key), isTrue);
      await saveSettings(tester);
      await submit(tester);
      expect(
        requests.single.platformSettings['TIKTOK'],
        containsPair(field.value, field.key == 'aigc'),
      );
      expect(
        requests.single.platformSettings['TIKTOK'],
        containsPair('musicUsageConfirmed', true),
      );
    });
  }

  testWidgets(
    'viewer and interaction edits preserve both branded confirmations',
    (tester) async {
      await tester.pumpWidget(app());
      await openSettings(tester);
      await chooseDirect(tester, privacy: 'ทุกคน');
      await tapSetting(tester, 'commercial');
      await tapSetting(tester, 'third-party');
      await tapSetting(tester, 'music-consent');
      await tapSetting(tester, 'brand-consent');
      await choosePrivacy(tester, 'เพื่อนที่ติดตามกัน');
      await tapSetting(tester, 'allow-comment');
      expect(settingChecked(tester, 'music-consent'), isTrue);
      expect(settingChecked(tester, 'brand-consent'), isTrue);
      final privacy = tester.widget<DropdownButton<TikTokPrivacyLevel>>(
        find.byType(DropdownButton<TikTokPrivacyLevel>),
      );
      expect(
        privacy.items!
            .singleWhere((item) => item.value == TikTokPrivacyLevel.selfOnly)
            .enabled,
        isFalse,
      );
      await saveSettings(tester);
      await submit(tester);
      expect(
        requests.single.platformSettings['TIKTOK'],
        containsPair('privacyLevel', 'MUTUAL_FOLLOW_FRIENDS'),
      );
      expect(
        requests.single.platformSettings['TIKTOK'],
        containsPair('brandedContentPolicyConfirmed', true),
      );
    },
  );

  for (final disclosure in ['commercial', 'own-brand', 'third-party']) {
    testWidgets(
      '$disclosure edits still require fresh music and policy consent',
      (tester) async {
        await tester.pumpWidget(app());
        await openSettings(tester);
        await chooseDirect(tester, privacy: 'ทุกคน');
        await tapSetting(tester, 'commercial');
        await tapSetting(tester, 'third-party');
        await tapSetting(tester, 'music-consent');
        await tapSetting(tester, 'brand-consent');
        await tapSetting(tester, disclosure);
        expect(settingChecked(tester, 'music-consent'), isFalse);
        if (disclosure == 'own-brand') {
          expect(settingChecked(tester, 'brand-consent'), isFalse);
        }
        expect(
          tester
              .widget<FilledButton>(
                find.byKey(const ValueKey('uploader-platform-settings-save')),
              )
              .onPressed,
          isNull,
        );
        expect(events, isEmpty);
        expect(requests, isEmpty);
      },
    );
  }

  testWidgets(
    'reopening the saved settings keeps viewers and the agreement',
    (tester) async {
      await tester.pumpWidget(app());
      await openSettings(tester);
      await chooseDirect(tester, privacy: 'ทุกคน');
      await tapSetting(tester, 'music-consent');
      await tapSetting(tester, 'allow-comment');
      await tapSetting(tester, 'music-consent');
      await saveSettings(tester);
      final settings = find.byKey(
        const ValueKey('uploader-platform-settings-TIKTOK'),
      );
      await tester.ensureVisible(settings);
      await tester.tap(settings);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DropdownButtonFormField<TikTokPrivacyLevel>>(
              find.byKey(const ValueKey('uploader-tiktok-privacy')),
            )
            .initialValue,
        TikTokPrivacyLevel.publicToEveryone,
      );
      expect(settingChecked(tester, 'allow-comment'), isTrue);
      // The account's details are the same, so the agreement given on the
      // channels step stays (owner decision 2026-12-16).
      expect(settingChecked(tester, 'music-consent'), isTrue);
      expect(events, isEmpty);
      expect(requests, isEmpty);
    },
  );

  testWidgets(
      'sends exact Direct settings with verified duration and fresh info',
      (tester) async {
    await tester.pumpWidget(app());
    await openSettings(tester);
    await chooseDirect(tester);
    await saveSettings(tester);
    await submit(tester);
    expect(events, ['prepare', 'upload', 'file', 'post']);
    // The first read is the one when TikTok is chosen.
    expect(optionLoads, 5);
    expect(requests.single.platformSettings['TIKTOK'], {
      'publishMode': 'DIRECT_POST',
      'privacyLevel': 'SELF_ONLY',
      'disableComment': true,
      'disableDuet': true,
      'disableStitch': true,
      'brandContentToggle': false,
      'brandOrganicToggle': false,
      'isAigc': false,
      'videoDurationSeconds': 1.25,
      'musicUsageConfirmed': true,
      'brandedContentPolicyConfirmed': false,
      'creatorInfoRevision': _revision,
    });
    expect(store.savedRequests.last.uploadedMedia!.videoDurationSeconds, 1.25);
    expect(find.text('กำลังส่ง'), findsWidgets);
  });

  testWidgets(
      'public-only TikTok accounts send a public Direct Post without a music tick',
      (tester) async {
    publicOnly = true;
    await tester.pumpWidget(app(
        options: () async =>
            _options(privacy: const [TikTokPrivacyLevel.publicToEveryone],
                duetDisabled: false)));
    await openSettings(tester);
    // The sheet opens in Direct Post, so the draft's caption notice is not
    // shown (the closed Direct Post group covers it).
    expect(find.byKey(const ValueKey('uploader-tiktok-inbox-no-caption')),
        findsNothing);
    expect(find.byKey(const ValueKey('uploader-tiktok-privacy')), findsNothing);
    expect(find.byKey(const ValueKey('uploader-tiktok-privacy-public')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-tiktok-music-consent')),
        findsNothing);
    await tapSetting(tester, 'allow-comment');
    await saveSettings(tester);
    await submit(tester);
    expect(events, ['prepare', 'upload', 'file', 'post']);
    expect(requests.single.platformSettings['TIKTOK'], {
      'publishMode': 'DIRECT_POST',
      'privacyLevel': 'PUBLIC_TO_EVERYONE',
      'disableComment': false,
      'disableDuet': true,
      'disableStitch': true,
      'brandContentToggle': false,
      'brandOrganicToggle': false,
      'isAigc': false,
      'videoDurationSeconds': 1.25,
      'musicUsageConfirmed': true,
      'brandedContentPolicyConfirmed': false,
      'creatorInfoRevision': _revision,
    });
  });

  for (final caption in ['a' * 2201, '😀' * 1101]) {
    testWidgets(
        'Direct caption ${caption.length} UTF16 units stops before submission effects',
        (tester) async {
      await tester.pumpWidget(app());
      await openSettings(tester, captionText: caption);
      await chooseDirect(tester);
      await saveSettings(tester);
      // Once when TikTok is chosen and once in its sheet.
      expect(optionLoads, 2,
          reason: 'choosing Direct reads creator info exactly once');
      await requestReview(tester);
      expect(find.byKey(const ValueKey('publish-review-confirm')), findsNothing);
      final captionField =
          find.byKey(const ValueKey('uploader-caption-field'));
      await tester.scrollUntilVisible(captionField, 260,
          scrollable: uploaderMainScroll);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(captionField).controller!.text, caption);
      expect(optionLoads, 2,
          reason: 'blocked review must not request creator info');
      expect(events, isEmpty);
      expect(requests, isEmpty);
      expect(store.savedRequests, isEmpty);
      expect(
          find.text('แคปชั่น TikTok ต้องไม่เกิน 2,200 ตัวอักษร'), findsWidgets);
    });
  }

  testWidgets('Direct accepts a caption of exactly 2200 UTF16 units',
      (tester) async {
    final caption = 'a' * 2200;
    await tester.pumpWidget(app());
    await openSettings(tester, captionText: caption);
    await chooseDirect(tester);
    await saveSettings(tester);
    await submit(tester);
    expect(requests.single.caption, caption);
    expect(events, ['prepare', 'upload', 'file', 'post']);
    // The first read is the one when TikTok is chosen.
    expect(optionLoads, 5);
  });

  testWidgets('latest privacy restrictions stop before preparation and upload',
      (tester) async {
    // Reads 1 (TikTok chosen) and 2 (its sheet) still offer everyone.
    await tester.pumpWidget(app(
        options: () async => optionLoads <= 2
            ? _options()
            : _options(privacy: const [TikTokPrivacyLevel.selfOnly])));
    await openSettings(tester);
    await chooseDirect(tester, privacy: 'ทุกคน');
    await saveSettings(tester);
    await submit(tester);
    expect(optionLoads, 3);
    expect(events, isEmpty);
    expect(requests, isEmpty);
    expect(store.drafts, hasLength(1));
  });

  testWidgets('review uses the latest creator nickname and selected audience',
      (tester) async {
    await tester.pumpWidget(app());
    await openSettings(tester);
    await chooseDirect(tester);
    await saveSettings(tester);
    await goToUploaderStep(tester, 3);
    expect(find.text('คนขายทดสอบ'), findsWidgets);
    expect(find.text('ชื่อบัญชีจากรายการเดิม'), findsNothing);
    // The review line reads "โพสต์ตรง (เฉพาะฉัน) …", without a "·" chain
    // (owner decision 2026-12-01).
    expect(find.textContaining('โพสต์ตรง (เฉพาะฉัน)'), findsOneWidget);
    expect(requests, isEmpty);
  });

  group('account details read in the background', () {
    final sheet = find.byKey(const ValueKey('uploader-platform-settings-sheet'));
    final save = find.byKey(const ValueKey('uploader-platform-settings-save'));
    // The background lookup runs only for a signed-in member with a token.
    setUp(() => PostDeeAuthSessionStore.instance.signIn(
        const AuthSession(userId: 'test-user', idToken: 'fixture-token')));

    testWidgets('open Direct choices at once and Save waits for the latest',
        (tester) async {
      final latest = Completer<TikTokPublishingOptionsResult>();
      await tester.pumpWidget(app(
          durationOptions: () async => _options(),
          options: () => latest.future));
      await openSettings(tester);
      expect(durationLoads, 1);

      // The read when TikTok was chosen is still waiting too, so no
      // question opened; the sheet makes the second read.
      expect(optionLoads, 2);
      expect(find.byKey(const ValueKey('uploader-tiktok-privacy')),
          findsOneWidget);
      expect(
          find.descendant(
              of: sheet, matching: find.byType(LinearProgressIndicator)),
          findsNothing);
      await choosePrivacy(tester, 'เฉพาะฉัน');
      await tapSetting(tester, 'music-consent');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);

      latest.complete(_options());
      await tester.pumpAndSettle();
      expect(settingChecked(tester, 'music-consent'), isTrue);
      await saveSettings(tester);
      await submit(tester);
      expect(
          requests.single.platformSettings['TIKTOK'],
          allOf(containsPair('privacyLevel', 'SELF_ONLY'),
              containsPair('musicUsageConfirmed', true)));
      expect(events, ['prepare', 'upload', 'file', 'post']);
    });

    testWidgets('are not shown once they are too old', (tester) async {
      var current = DateTime(2026, 11, 22, 10);
      final latest = Completer<TikTokPublishingOptionsResult>();
      await tester.pumpWidget(app(
          now: () => current,
          durationOptions: () async => _options(),
          options: () => latest.future));
      await tester.pumpAndSettle();
      expect(durationLoads, 1);
      current = current.add(const Duration(minutes: 31));
      // The latest load is still running, so its progress bar never settles.
      await openSettings(tester, settleSheet: false);

      // The read when TikTok was chosen is still waiting too, so no
      // question opened; the sheet makes the second read.
      expect(optionLoads, 2);
      expect(find.byKey(const ValueKey('uploader-tiktok-privacy')),
          findsNothing);
      expect(find.text('รอข้อมูลบัญชี TikTok ล่าสุดก่อนตั้งค่าโพสต์ตรง'),
          findsOneWidget);
      latest.complete(_options());
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('uploader-tiktok-privacy')),
          findsOneWidget);
    });
  });

  testWidgets('old prepared receipt without duration is preserved before save',
      (tester) async {
    const receipt = PublishDraftUploadedMedia(
        mediaContentFingerprint: 'old-prepared-fingerprint',
        videoS3Key: 'uploads/old-prepared.mp4',
        videoPreparationPolicy: tikTokVideoPreparationPolicy);
    final draft = PublishDraft(
        version: publishDraftManifestVersion,
        id: 'old-prepared',
        ownerUserId: 'test-user',
        submissionRequestId: 'submit_${'c' * 64}',
        createdAt: DateTime.utc(2026, 10, 1),
        updatedAt: DateTime.utc(2026, 10, 1),
        videoPath: source.path,
        videoName: 'source.mp4',
        videoSizeBytes: 3,
        videoWidth: 720,
        videoHeight: 1280,
        caption: 'Old prepared clip',
        aiGuidance: '',
        watermarkEnabled: false,
        platformApiValues: const {'TIKTOK'},
        uploadedMedia: receipt);
    store.drafts[draft.id] = draft;
    await tester.pumpWidget(app(initialDraftId: draft.id));
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 2);
    final settings =
        find.byKey(const ValueKey('uploader-platform-settings-TIKTOK'));
    await Scrollable.ensureVisible(tester.element(settings), alignment: .3);
    await tester.pumpAndSettle();
    await tester.tap(settings);
    await tester.pumpAndSettle();
    await chooseDirect(tester);
    await saveSettings(tester);
    await submit(tester);
    expect(events, isEmpty);
    expect(requests, isEmpty);
    expect(store.savedRequests, isEmpty);
    expect(store.drafts[draft.id], same(draft));
    expect(store.drafts[draft.id]!.uploadedMedia, same(receipt));
    expect(
        store.drafts[draft.id]!.submissionRequestId, draft.submissionRequestId);
    expect(find.textContaining('ยังไม่พร้อมสำหรับ TikTok'), findsWidgets);
  });

  testWidgets('a Direct render without duration proof cannot upload',
      (tester) async {
    await tester.pumpWidget(app(duration: null));
    await openSettings(tester);
    await chooseDirect(tester);
    await saveSettings(tester);
    await submit(tester);
    expect(events, ['prepare']);
    expect(requests, isEmpty);
  });

  testWidgets(
      'commercial choices and privacy exclusions require explicit consent',
      (tester) async {
    await tester.pumpWidget(app());
    await openSettings(tester);
    await chooseDirect(tester);
    final commercial = find.byKey(const ValueKey('uploader-tiktok-commercial'));
    await tester.ensureVisible(commercial);
    await tester.tap(commercial);
    await tester.pumpAndSettle();
    final thirdParty =
        find.byKey(const ValueKey('uploader-tiktok-third-party'));
    expect(tester.widget<CheckboxListTile>(thirdParty).onChanged, isNull);
    expect(find.textContaining('ตั้งเป็นเฉพาะฉันไม่ได้'), findsOneWidget);
    final ownBrand = find.byKey(const ValueKey('uploader-tiktok-own-brand'));
    await tester.ensureVisible(ownBrand);
    await tester.tap(ownBrand);
    await tester.pumpAndSettle();
    expect(find.textContaining('ป้ายเนื้อหาโปรโมต'), findsOneWidget);
    await choosePrivacy(tester, 'ทุกคน');
    await tester.ensureVisible(thirdParty);
    await tester.tap(thirdParty);
    await tester.pumpAndSettle();
    final privacy = tester.widget<DropdownButton<TikTokPrivacyLevel>>(
        find.byType(DropdownButton<TikTokPrivacyLevel>));
    expect(
        privacy.items!
            .singleWhere((item) => item.value == TikTokPrivacyLevel.selfOnly)
            .enabled,
        isFalse);
    expect(find.textContaining('Paid partnership'), findsOneWidget);
    expect(
        tester
            .widget<CheckboxListTile>(
                find.byKey(const ValueKey('uploader-tiktok-brand-consent')))
            .value,
        isFalse);
    expect(
        tester
            .widget<CheckboxListTile>(
                find.byKey(const ValueKey('uploader-tiktok-music-consent')))
            .value,
        isFalse);
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const ValueKey('uploader-platform-settings-save')))
            .onPressed,
        isNull);
  });

  testWidgets('a caption edit keeps the settings, so review asks nothing again',
      (tester) async {
    await tester.pumpWidget(app());
    await openSettings(tester);
    await chooseDirect(tester);
    await saveSettings(tester);
    await goToUploaderStep(tester, 1);
    final caption = find.byKey(const ValueKey('uploader-caption-field'));
    await tester.ensureVisible(caption);
    await tester.enterText(caption, 'A changed caption');
    await requestReview(tester);
    // Owner decision 2026-12-16: TikTok's settings are finished on the
    // channels step and stay; the account is read again when it is sent.
    expect(find.byKey(const ValueKey('uploader-platform-settings-sheet')),
        findsNothing);
    expect(find.byKey(const ValueKey('publish-review-confirm')),
        findsOneWidget);
    expect(events, isEmpty);
    expect(requests, isEmpty);
  });

  for (final gate in [3, 4]) {
    testWidgets('connection revision change at gate $gate cannot create a post',
        (tester) async {
      // Gates count from the sheet's read; the read when TikTok is chosen
      // (owner decision 2026-12-17) comes first.
      await tester.pumpWidget(app(
          options: () async => optionLoads == gate + 1
              ? _options(
                  revision:
                      'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb')
              : _options()));
      await openSettings(tester);
      await chooseDirect(tester);
      await saveSettings(tester);
      await submit(tester);
      expect(requests, isEmpty);
      expect(events, gate == 3 ? ['prepare'] : ['prepare', 'upload', 'file']);
      final draft = store.drafts.values.single;
      expect(draft.uploadedMedia != null, gate == 4);
      if (gate == 4) expect(draft.uploadedMedia!.videoDurationSeconds, 1.25);
    });
  }

  testWidgets('owner change during fresh options prevents all remote effects',
      (tester) async {
    // Read 3 is the first one of the submission: 1 is when TikTok is chosen
    // and 2 is its sheet.
    await tester.pumpWidget(app(options: () async {
      if (optionLoads == 3) {
        PostDeeAuthSessionStore.instance
            .signIn(const AuthSession(userId: 'other-owner'));
      }
      return _options();
    }));
    await openSettings(tester);
    await chooseDirect(tester);
    await saveSettings(tester);
    await submit(tester);
    expect(events, isEmpty);
    expect(requests, isEmpty);
  });

  testWidgets(
      'retry reuses verified duration and the same request without upload',
      (tester) async {
    await tester.pumpWidget(app(post: (request) async {
      requests.add(request);
      throw const SocketException('response lost');
    }));
    await openSettings(tester);
    await chooseDirect(tester);
    await saveSettings(tester);
    await submit(tester);
    await tester.tap(find.byKey(const ValueKey('publish-flow-retry')));
    await tester.pumpAndSettle();
    expect(requests, hasLength(2));
    expect(requests.last.clientRequestId, requests.first.clientRequestId);
    expect(requests.last.platformSettings, requests.first.platformSettings);
    expect(events.where((event) => event == 'prepare'), hasLength(1));
    expect(events.where((event) => event == 'upload'), hasLength(1));
    // The first read is the one when TikTok is chosen.
    expect(optionLoads, 7);
    final saved = store.drafts.values.single;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(app(initialDraftId: saved.id));
    await tester.pumpAndSettle();
    // A post already uploaded and sent keeps the settings it was sent
    // with: opening it sets nothing up (owner decision 2026-12-17), so
    // review asks TikTok's agreements again.
    await expectFreshConsentRequired(tester);
    expect(requests, hasLength(2), reason: 'restoring cannot restore consent');
    expect(store.drafts[saved.id]!.uploadedMedia!.videoDurationSeconds, 1.25);
    expect(
        store.drafts[saved.id]!.submissionRequestId, saved.submissionRequestId);
  });

  group('TikTok Direct Post closed by the server', () {
    const switchedThai =
        'การโพสต์ตรงไป TikTok ยังไม่เปิดให้ใช้ คลิปนี้จะส่งเป็นร่างเข้า TikTok';
    const switchedEnglish =
        'Direct Post to TikTok is not available yet. This video will be sent to TikTok as a draft.';
    const refusedThai =
        'การโพสต์ตรงไป TikTok ยังไม่เปิดให้ใช้ จึงยังไม่ได้ส่งโพสต์นี้ '
        'ส่งเป็นร่างเข้า TikTok แทนแล้วลองอีกครั้ง';
    const refusedEnglish =
        'Direct Post to TikTok is not available yet, so this post was not sent. '
        'Send it to TikTok as a draft instead and try again.';
    const directPostSettings = PlatformPublishSettings(
        tiktokPublishMode: TikTokPublishMode.directPost,
        tiktokPrivacyLevel: TikTokPrivacyLevel.selfOnly);

    Future<void> openChannels(WidgetTester tester) async {
      await tester.pumpAndSettle();
      await goToUploaderStep(tester, 2);
    }

    testWidgets('the uploader sheet offers only the TikTok draft',
        (tester) async {
      directPostEnabled = false;
      await tester.pumpWidget(app());
      await openSettings(tester);
      expect(find.byKey(const ValueKey('uploader-tiktok-mode-direct')),
          findsNothing);
      expect(find.byKey(const ValueKey('uploader-tiktok-mode-inbox')),
          findsNothing,
          reason: 'one way to send needs no chooser');
      expect(find.text('ตั้งค่าต่อใน TikTok'), findsOneWidget);
      expect(find.byKey(const ValueKey('uploader-tiktok-inbox-no-caption')),
          findsNothing);
      // The draft uses the connected identity without Direct options.
      expect(
          find.descendant(
              of: find
                  .byKey(const ValueKey('uploader-platform-settings-sheet')),
              matching: find.text('ชื่อบัญชีจากรายการเดิม')),
          findsOneWidget);
      await saveSettings(tester);
      await submit(tester);
      expect(optionLoads, 0);
      expect(durationLoads, 0,
          reason: 'the Direct Post account limit is not requested');
      expect(requests.single.platformSettings['TIKTOK'],
          containsPair('publishMode', 'INBOX_DRAFT'));
    });

    testWidgets('a draft that leaves the caption behind says so',
        (tester) async {
      directPostEnabled = false;
      publicOnly = true;
      await tester.pumpWidget(app());
      await openSettings(tester);
      expect(find.text('ตั้งค่าต่อใน TikTok'), findsOneWidget);
      expect(find.byKey(const ValueKey('uploader-tiktok-inbox-no-caption')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('uploader-tiktok-privacy-public')),
          findsNothing);
      expect(optionLoads, 0);
    });

    for (final english in [false, true]) {
      testWidgets(
          '${english ? 'English' : 'Thai'} post again with Direct Post '
          'switches to the draft and says so once', (tester) async {
        directPostEnabled = false;
        await tester.pumpWidget(app(
            postAgainSettings: directPostSettings,
            locale: english ? const Locale('en') : null));
        await openChannels(tester);
        final note = find.byKey(const ValueKey('uploader-platform-note-TIKTOK'));
        expect(note, findsOneWidget);
        expect(find.text(english ? switchedEnglish : switchedThai),
            findsOneWidget);
        expect(find.text(english ? 'TikTok draft' : 'ร่างใน TikTok'),
            findsOneWidget);
        expect(optionLoads, 0);
        // Saving the TikTok settings is the member's own choice; the note goes.
        final settings =
            find.byKey(const ValueKey('uploader-platform-settings-TIKTOK'));
        await Scrollable.ensureVisible(tester.element(settings), alignment: .3);
        await tester.pumpAndSettle();
        await tester.tap(settings);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('uploader-platform-settings-sheet')),
            findsOneWidget);
        expect(find.byKey(const ValueKey('uploader-tiktok-mode-direct')),
            findsNothing);
        await saveSettings(tester);
        expect(note, findsNothing);
        expect(optionLoads, 0);
      });
    }

    testWidgets('Direct Post still works when the server has opened it',
        (tester) async {
      await tester.pumpWidget(app(postAgainSettings: directPostSettings));
      await openChannels(tester);
      expect(find.byKey(const ValueKey('uploader-platform-note-TIKTOK')),
          findsNothing);
      // "Post again" carries who can view, which the account still offers,
      // so TikTok is set up as soon as the connections load, without a
      // question (owner decision 2026-12-17); its music declaration is
      // shown on review instead of a tick.
      expect(find.text('ต้องตั้งค่าโพสต์ตรง'), findsNothing);
      expect(find.text('โพสต์ตรง · เฉพาะฉัน'), findsOneWidget);
      expect(tikTokAudienceQuestion, findsNothing);
      expect(optionLoads, 1);
    });

    for (final (code, switched, draftLabel) in const [
      ('vi',
        'Chưa mở tính năng đăng trực tiếp lên TikTok. Video này sẽ được gửi vào bản nháp TikTok.',
        'Bản nháp TikTok'),
      ('tl',
        'Hindi pa available ang direktang pag-post sa TikTok. Ipapadala ang video bilang draft sa TikTok.',
        'Draft sa TikTok'),
    ]) {
      testWidgets('$code preserves the closed Direct Post guard and caption',
          (tester) async {
        directPostEnabled = false;
        await tester.pumpWidget(app(
            postAgainSettings: directPostSettings, locale: Locale(code)));
        await openChannels(tester);
        final note = find.byKey(const ValueKey('uploader-platform-note-TIKTOK'));
        expect(note, findsOneWidget);
        expect(find.text(switched), findsOneWidget);
        expect(find.text(draftLabel), findsOneWidget);
        expect(optionLoads, 0);
        expect(durationLoads, 0);
        final settings = find.byKey(
            const ValueKey('uploader-platform-settings-TIKTOK'));
        await Scrollable.ensureVisible(tester.element(settings), alignment: .3);
        await tester.pumpAndSettle();
        await tester.tap(settings);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('uploader-tiktok-mode-direct')),
            findsNothing);
        expect(find.byKey(const ValueKey('uploader-tiktok-mode-inbox')),
            findsNothing);
        await saveSettings(tester);
        expect(note, findsNothing);
        expect(optionLoads, 0);
        expect(durationLoads, 0);
        expect(events, isEmpty);
        expect(requests, isEmpty);
        await goToUploaderStep(tester, 1);
        final caption = find.byKey(const ValueKey('uploader-caption-field'));
        expect(tester.widget<TextField>(caption).controller!.text,
            'Post again clip');
        expect(tester.takeException(), isNull);
      });
    }

    for (final english in [false, true]) {
      testWidgets(
          '${english ? 'English' : 'Thai'} options refused in the sheet '
          'leave the draft without a retry', (tester) async {
        await tester.pumpWidget(app(
            locale: english ? const Locale('en') : null,
            options: () async {
              // Direct Post is still open when TikTok is chosen (owner
              // decision 2026-12-17: its options are read then) and closes
              // before the sheet reads them.
              if (optionLoads == 1) return _options();
              directPostEnabled = false;
              throw const ApiException('server text',
                  statusCode: 403, code: 'TIKTOK_DIRECT_POST_DISABLED');
            }));
        // The sheet opens in Direct Post and its first load finds it closed.
        await openSettings(tester);
        expect(optionLoads, 2);
        expect(find.byKey(const ValueKey('uploader-tiktok-privacy')),
            findsNothing);
        expect(find.byKey(const ValueKey('uploader-tiktok-direct-closed')),
            findsOneWidget);
        expect(
            find.text(english
                ? 'Direct Post to TikTok is not available yet. Send this video to TikTok as a draft instead.'
                : 'การโพสต์ตรงไป TikTok ยังไม่เปิดให้ใช้ ส่งคลิปนี้เป็นร่างเข้า TikTok แทน'),
            findsOneWidget);
        expect(find.byKey(const ValueKey('uploader-tiktok-options-retry')),
            findsNothing);
        expect(find.byKey(const ValueKey('uploader-tiktok-mode-direct')),
            findsNothing);
        expect(find.textContaining('server text'), findsNothing);
        expect(
            find.text(english
                ? 'Could not load the latest TikTok options. Please try again.'
                : 'โหลดตัวเลือก TikTok ล่าสุดไม่สำเร็จ กรุณาลองใหม่'),
            findsNothing);
        expect(connectionLoads, 1,
            reason: 'connections refresh after the sheet closes');
        await saveSettings(tester);
        expect(connectionLoads, 2);
        await submit(tester);
        expect(requests.single.platformSettings['TIKTOK'],
            containsPair('publishMode', 'INBOX_DRAFT'));
      });
    }

    for (final english in [false, true]) {
      testWidgets(
          '${english ? 'English' : 'Thai'} a refused Direct Post submission '
          'explains itself and moves TikTok to the draft', (tester) async {
        await tester.pumpWidget(app(
            locale: english ? const Locale('en') : null,
            post: (request) async {
              requests.add(request);
              directPostEnabled = false;
              throw const ApiException('server text',
                  statusCode: 403, code: 'TIKTOK_DIRECT_POST_DISABLED');
            }));
        await openSettings(tester);
        await chooseDirect(tester, privacy: english ? 'Only me' : 'เฉพาะฉัน');
        await saveSettings(tester);
        await submit(tester);
        expect(requests.single.platformSettings['TIKTOK'],
            containsPair('publishMode', 'DIRECT_POST'));
        expect(find.byKey(const ValueKey('postdee-system-status-sheet')),
            findsOneWidget);
        expect(find.text(english ? refusedEnglish : refusedThai),
            findsOneWidget);
        expect(find.textContaining('server text'), findsNothing);
        expect(find.byKey(const ValueKey('publish-flow-retry')), findsNothing);
        await tester.tap(
            find.text(english ? 'Go back and check' : 'กลับไปตรวจสอบ'));
        await tester.pumpAndSettle();
        expect(connectionLoads, 2);
        await goToUploaderStep(tester, 2);
        expect(find.text(english ? switchedEnglish : switchedThai),
            findsOneWidget);
        expect(find.text(english ? 'TikTok draft' : 'ร่างใน TikTok'),
            findsOneWidget);
      });
    }

    testWidgets('options refused before upload stop the submission',
        (tester) async {
      // Reads 1 (TikTok chosen) and 2 (its sheet) still find Direct Post.
      await tester.pumpWidget(app(options: () async {
        if (optionLoads <= 2) return _options();
        directPostEnabled = false;
        throw const ApiException('server text',
            statusCode: 403, code: 'TIKTOK_DIRECT_POST_DISABLED');
      }));
      await openSettings(tester);
      await chooseDirect(tester);
      await saveSettings(tester);
      await submit(tester);
      expect(events, isEmpty);
      expect(requests, isEmpty);
      expect(find.text(refusedThai), findsOneWidget);
      expect(connectionLoads, 2);
    });
  });
}
