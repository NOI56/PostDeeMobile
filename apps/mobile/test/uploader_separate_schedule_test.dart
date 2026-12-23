import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/shared/postdee_date_format.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/platform_schedule_plan.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_draft_store.dart';
import 'package:postdee_mobile/features/uploader/publish_flow_localizations.dart';
import 'package:postdee_mobile/features/uploader/publish_schedule_panel.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';
import 'package:postdee_mobile/features/uploader/uploader_localizations.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/test_publish_media_identity.dart';
import 'support/test_tiktok_video_preparer.dart';
import 'support/uploader_wizard_test_navigation.dart';

const _owner = 'separate-seller';
const _draftId = 'separate-draft';
const _caption = 'แคปชั่นตั้งเวลาแยกช่องทาง';
const _revision =
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
// The seeded draft was saved by an earlier build with a Facebook Page draft.
const _settings =
    PlatformPublishSettings(facebookPublishMode: FacebookPublishMode.pageDraft);
// What the composer sends for it: every post goes out public, so Facebook
// publishes on the Page (owner decision 2026-12-15).
final _sentSettings =
    _settings.copyWith(facebookPublishMode: FacebookPublishMode.publish);
const _three = {'TIKTOK', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'};
const _tiktok = SocialPlatform.tiktok;
const _instagram = SocialPlatform.instagramReels;
const _facebook = SocialPlatform.facebookReels;
const _switchKey = ValueKey('uploader-separate-schedule-switch');

// Local wall clock of the test; every time below is chosen from it.
final _now = DateTime(2026, 11, 14, 10);
final _noon = DateTime(2026, 11, 15, 12);
final _evening = DateTime(2026, 11, 15, 18, 30);

SubscriptionStatusResult _subscription(String plan, {int units = 250}) =>
    SubscriptionStatusResult(
      userId: _owner,
      plan: plan,
      status: plan == 'BASIC' ? 'INACTIVE' : 'ACTIVE',
      monthlyPostLimit: 250,
      usedPostsThisMonth: 250 - units,
      remainingPostsThisMonth: units,
      availablePostUnits: units,
      canSchedule: plan != 'BASIC',
      canUseAiCaptions: false,
      canUseAnalytics: false,
      phoneVerified: true,
      requiresPhoneVerification: false,
    );

String _planEvent(String kind, PlatformSchedulePlan? plan) {
  final accepted = plan == null
      ? ''
      : (plan.acceptedPostIds.keys.map((p) => p.apiValue).toList()..sort())
          .join(',');
  return '$kind:${plan?.submissionStarted}:$accepted';
}

/// Records full saves ("save") and in-place plan updates ("plan") in the
/// order they happen, next to the post requests.
class _RecordingStore extends TestPublishDraftStore {
  _RecordingStore(this.events) : super(ownerUserId: _owner);
  final List<String> events;
  bool Function(PublishDraftSaveRequest request)? failSave;
  bool Function(PlatformSchedulePlan plan)? failPlanUpdate;

  /// Answers every in-place update with null, like a legacy manifest.
  bool cannotUpdateInPlace = false;

  @override
  Future<PublishDraft> saveDraft(PublishDraftSaveRequest request) async {
    if (failSave?.call(request) == true) {
      throw const FileSystemException('disk full');
    }
    events.add(_planEvent('save', request.platformSchedulePlan));
    return super.saveDraft(request);
  }

  @override
  Future<PublishDraft?> updatePlatformSchedulePlan(String draftId,
      {required PlatformSchedulePlan plan,
      required DateTime updatedAt}) async {
    if (failPlanUpdate?.call(plan) == true) {
      throw const FileSystemException('disk full');
    }
    if (cannotUpdateInPlace) return null;
    events.add(_planEvent('plan', plan));
    return super
        .updatePlatformSchedulePlan(draftId, plan: plan, updatedAt: updatedAt);
  }
}

/// A store without the in-place plan update: every checkpoint is a full save.
class _FullSaveOnlyStore implements PublishDraftStore {
  _FullSaveOnlyStore(this.inner);
  final TestPublishDraftStore inner;

  @override
  Future<PublishDraft> saveDraft(PublishDraftSaveRequest request) =>
      inner.saveDraft(request);
  @override
  Future<PublishDraft?> loadDraft(String draftId) => inner.loadDraft(draftId);
  @override
  Future<List<PublishDraft>> listDrafts() => inner.listDrafts();
  @override
  Future<void> deleteDraft(String draftId) => inner.deleteDraft(draftId);
  @override
  Future<void> deleteAllDrafts() => inner.deleteAllDrafts();
}

class _Harness {
  _Harness(this.root);

  final Directory root;
  final events = <String>[];
  late final store = _RecordingStore(events);
  late final File video = File('${root.path}/clip.mp4')
    ..writeAsBytesSync(List<int>.filled(512, 1));
  String plan = 'PRO';
  int units = 250;

  /// Instagram is a reminder channel (reminder channels, 2026-12-16).
  bool reminderInstagram = false;
  int optionLoads = 0;
  bool tikTokDirect = false;
  bool fullSavesOnly = false;
  String? draftId = _draftId;
  final uploads = <CreateUploadRequest>[];
  final posts = <CreatePostRequest>[];
  final recoveries = <CreatePostRequest>[];
  final acceptedPosts = <String>[];
  final scheduledPosts = <String>[];
  Future<QueuedPostResult> Function(CreatePostRequest request)? onPost;
  Future<QueuedPostResult?> Function(CreatePostRequest request)? onRecover;
  final dailyChecks = <List<PlatformDailyLimitCheckPost>>[];
  Future<bool> Function(List<PlatformDailyLimitCheckPost> posts)? onDailyCheck;

  String get baseRequestId => store.drafts[_draftId]!.submissionRequestId;

  PublishDraftSaveRequest _request({
    required String id,
    required Set<String> platforms,
    PlatformSchedulePlan? plan,
    DateTime? scheduledAt,
    PublishDraftUploadedMedia? uploadedMedia,
    File? file,
    String? clipGroupId,
    bool isClipGroupSource = false,
  }) =>
      PublishDraftSaveRequest(
        id: id,
        createdAt: _now.toUtc(),
        updatedAt: _now.toUtc(),
        videoFile: file ?? video,
        videoName: 'clip.mp4',
        videoSizeBytes: 512,
        videoWidth: 1080,
        videoHeight: 1920,
        caption: _caption,
        aiGuidance: '',
        watermarkEnabled: false,
        platformApiValues: platforms,
        platformSettings: _settings,
        scheduledAt: scheduledAt?.toUtc(),
        platformSchedulePlan: plan,
        uploadedMedia: uploadedMedia,
        clipGroupId: clipGroupId,
        isClipGroupSource: isClipGroupSource,
      );

  /// Saves the draft the screen opens. Returns its base request id.
  Future<String> seed({
    Set<String> platforms = _three,
    PlatformSchedulePlan? plan,
    DateTime? scheduledAt,
    bool receipt = false,
  }) async {
    var request = _request(
        id: _draftId,
        platforms: platforms,
        plan: plan,
        scheduledAt: scheduledAt);
    if (receipt) {
      request = _request(
        id: _draftId,
        platforms: platforms,
        plan: plan,
        scheduledAt: scheduledAt,
        uploadedMedia: PublishDraftUploadedMedia(
          mediaContentFingerprint: testPublishMediaFingerprint(request),
          videoS3Key: 'uploads/earlier.mp4',
          videoPreparationPolicy: tikTokVideoPreparationPolicy,
          videoDurationSeconds: 10,
          videoMetadata: await probeValidPublishMedia(video),
        ),
      );
    }
    await store.saveDraft(request);
    store.savedRequests.clear();
    events.clear();
    return baseRequestId;
  }

  Future<void> seedClipGroup(
      {Set<String> platforms = const {'TIKTOK', 'INSTAGRAM_REELS'}}) async {
    const parts = ['clip-part-0', 'clip-part-1'];
    for (final id in ['clip-source', ...parts]) {
      final file = File('${root.path}/$id.mp4')
        ..writeAsBytesSync(List<int>.filled(512, id.length));
      await store.saveDraft(_request(
          id: id,
          platforms: platforms,
          file: file,
          clipGroupId: 'clip-group',
          isClipGroupSource: id == 'clip-source'));
    }
    await store.saveClipGroup(
        ClipGroupDraft(
          id: 'clip-group',
          ownerUserId: _owner,
          sourceDraftId: 'clip-source',
          title: 'Clip set',
          sharedCaption: _caption,
          deliveryMode: ClipGroupDeliveryMode.immediate,
          items: [
            for (var i = 0; i < parts.length; i++)
              ClipGroupItem(
                draftId: parts[i],
                index: i,
                sourceStartSeconds: i * 10.0,
                sourceEndSeconds: (i + 1) * 10.0,
                platformApiValues: platforms,
              ),
          ],
          createdAt: _now.toUtc(),
          updatedAt: _now.toUtc(),
        ),
        expectedRevision: null);
    draftId = 'clip-source';
  }

  Widget app() => MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            draftStore: fullSavesOnly ? _FullSaveOnlyStore(store) : store,
            initialDraftId: draftId,
            enableRevenueCatBilling: false,
            now: () => _now,
            probePublishMedia: probeValidPublishMedia,
            prepareTikTokVideo: testPrepareTikTokVideo,
            readVideoMetadata: (_) async => const VideoDimensions(
                width: 1080, height: 1920, durationSeconds: 10),
            loadSubscription: () async => _subscription(plan, units: units),
            loadPostQuota: () async => _subscription(plan, units: units),
            loadSocialConnections: () async => [
              SocialConnectionResult(
                platform: 'TIKTOK',
                connected: true,
                displayName: 'TikTok shop',
                externalAccountId: 'tiktok-seller',
                directPostEnabled: tikTokDirect,
                connectionId: tikTokDirect ? 'local-tiktok' : null,
                connectionRevision: tikTokDirect ? _revision : null,
              ),
              SocialConnectionResult(
                  // A reminder channel is a kind of its own (2026-12-17).
                  platform: reminderInstagram
                      ? 'INSTAGRAM_PERSONAL'
                      : 'INSTAGRAM_REELS',
                  connected: true,
                  displayName: 'IG shop',
                  externalAccountId: reminderInstagram ? null : 'ig-seller',
                  connectionId: reminderInstagram ? 'reminder-ig' : null,
                  deliveryMode:
                      reminderInstagram ? reminderDeliveryMode : null,
                  accountKind: reminderInstagram
                      ? ReminderAccountKind.personal
                      : null),
              const SocialConnectionResult(
                  platform: 'FACEBOOK_REELS',
                  connected: true,
                  displayName: 'FB page',
                  externalAccountId: 'fb-page'),
            ],
            loadSocialPublishingReadiness: tikTokDirect
                ? () async => const [
                      SocialPublishingConnectionReadiness(
                          platform: 'TIKTOK',
                          state: SocialPublishingState.connected,
                          connectionId: 'local-tiktok',
                          connectionRevision: _revision),
                      SocialPublishingConnectionReadiness(
                          platform: 'INSTAGRAM_REELS',
                          state: SocialPublishingState.connected),
                      SocialPublishingConnectionReadiness(
                          platform: 'FACEBOOK_REELS',
                          state: SocialPublishingState.connected),
                    ]
                : connectedPublishingReadinessForTests,
            loadTikTokDurationOptions: () async =>
                throw const ApiException('unavailable'),
            loadTikTokPublishingOptions: () async {
              optionLoads++;
              return const TikTokPublishingOptionsResult(
                    connectionId: 'local-tiktok',
                    creatorInfoRevision: _revision,
                    creatorInfo: TikTokCreatorInfo(
                        creatorAvatarUrl: '',
                        creatorUsername: 'seller',
                        creatorNickname: 'คนขายทดสอบ',
                        privacyLevelOptions: [
                          TikTokPrivacyLevel.publicToEveryone,
                          TikTokPrivacyLevel.selfOnly
                        ],
                        commentDisabled: false,
                        duetDisabled: true,
                        stitchDisabled: false,
                        maxVideoPostDurationSec: 3600));
            },
            checkPublishingReadiness: () async {},
            createUpload: (request) async {
              uploads.add(request);
              events.add('upload');
              return UploadResult(
                  id: 'upload-${uploads.length}',
                  videoS3Key: 'uploads/separate-${uploads.length}.mp4',
                  storageProvider: 'mock');
            },
            uploadVideoFile: (_, __) async {},
            createPost: (request) async {
              posts.add(request);
              events.add('post:${request.platforms.join(',')}');
              return (onPost ?? _accept)(request);
            },
            checkPlatformDailyLimits: (posts) async {
              dailyChecks.add(posts);
              events.add('daily-check:${posts.length}');
              return onDailyCheck?.call(posts) ?? true;
            },
            recoverPostSubmission: (request) async {
              recoveries.add(request);
              return onRecover?.call(request);
            },
            onPostAccepted: (post) => acceptedPosts.add(post.id),
            onScheduledPostCreated: (post) => scheduledPosts.add(post.id),
          ),
        ),
      );

  /// A fresh screen state every time, like reopening the draft later.
  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
  }
}

Future<QueuedPostResult> _accept(CreatePostRequest request) async =>
    QueuedPostResult(
      id: 'post-${request.platforms.join('-')}',
      videoS3Key: request.videoS3Key,
      platforms: request.platforms,
      status: request.scheduledAt == null ? 'PUBLISHING' : 'QUEUED',
    );

Future<_Harness> _harness(WidgetTester tester) async {
  final root = Directory.systemTemp.createTempSync('separate-schedule-');
  addTearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  return _Harness(root);
}

/// Every drawn text, without the line breaker's word joiners.
List<String> _plainTexts(WidgetTester tester) => [
      for (final widget in tester.widgetList<RichText>(find.byType(RichText)))
        widget.text.toPlainText().replaceAll(postDeeWordJoiner, ''),
    ];

String _texts(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((widget) => widget.data)
    .whereType<String>()
    .join(' | ');

Future<Finder> _reveal(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.scrollUntilVisible(finder, 200, scrollable: uploaderMainScroll);
  await tester.pumpAndSettle();
  return finder;
}

Future<void> _openReview(WidgetTester tester) async {
  await goToUploaderStep(tester, 3);
  await tester.pumpAndSettle();
}

SwitchListTile _switch(WidgetTester tester) =>
    tester.widget<SwitchListTile>(find.byKey(_switchKey));

Future<void> _tapSwitch(WidgetTester tester) async {
  await tester.tap(await _reveal(tester, 'uploader-separate-schedule-switch'));
  await tester.pumpAndSettle();
}

Future<void> _editRow(
    WidgetTester tester, SocialPlatform platform, List<String> choices) async {
  await tester.tap(await _reveal(
      tester, 'uploader-separate-schedule-row-${platform.apiValue}'));
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('platform-schedule-sheet')), findsOneWidget);
  for (final choice in [...choices, 'confirm']) {
    final control = find.byKey(ValueKey('platform-schedule-sheet-$choice'));
    await tester.ensureVisible(control);
    await tester.pumpAndSettle();
    await tester.tap(control);
    await tester.pumpAndSettle();
  }
  expect(find.byKey(const ValueKey('platform-schedule-sheet')), findsNothing);
}

Future<String> _rowValue(WidgetTester tester, SocialPlatform platform) async {
  final key = 'uploader-separate-schedule-row-${platform.apiValue}-value';
  return tester.widget<Text>(await _reveal(tester, key)).data!;
}

String _at(DateTime value) =>
    postDeeDateTime(value.toUtc(), languageCode: 'th', now: _now);

Future<String> _outcome(WidgetTester tester, SocialPlatform platform) async {
  final row = await _reveal(tester, 'publish-review-outcome-${platform.apiValue}');
  return tester
      .widget<Text>(find.descendant(of: row, matching: find.byType(Text)))
      .data!;
}

String _stickySummary(WidgetTester tester) => tester
    .widget<Text>(find.descendant(
        of: find.byKey(const ValueKey('uploader-sticky-summary')),
        matching: find.byType(Text)))
    .data!;

FilledButton _confirmButton(WidgetTester tester) => tester
    .widget<FilledButton>(find.byKey(const ValueKey('publish-review-confirm')));

Future<void> _confirm(WidgetTester tester) async {
  expect(_confirmButton(tester).onPressed, isNotNull, reason: _texts(tester));
  await tester.tap(find.byKey(const ValueKey('publish-review-confirm')));
  await tester.pumpAndSettle();
}

/// Leaves the publishing screen and returns the status sheet's text.
Future<String> _leaveFlowAndReadStatus(WidgetTester tester) async {
  final back = find.byKey(const ValueKey('publish-flow-back-after-error'));
  if (back.evaluate().isNotEmpty) {
    await tester.tap(back);
    await tester.pumpAndSettle();
  }
  final sheet = find.byKey(const ValueKey('postdee-system-status-sheet'));
  expect(sheet, findsOneWidget, reason: _texts(tester));
  final text = tester
      .widgetList<Text>(find.descendant(of: sheet, matching: find.byType(Text)))
      .map((widget) => widget.data)
      .whereType<String>()
      .join(' | ');
  await tester.tap(
      find.descendant(of: sheet, matching: find.byType(FilledButton)));
  await tester.pumpAndSettle();
  return text;
}

/// Answers TikTok Direct Post with fresh consent, then opens review. With
/// Direct Post open the sheet opens in Direct Post.
Future<void> _consentTikTokDirect(WidgetTester tester) async {
  await goToUploaderStep(tester, 2);
  final settings =
      find.byKey(const ValueKey('uploader-platform-settings-TIKTOK'));
  await tester.ensureVisible(settings);
  await tester.tap(settings);
  await tester.pumpAndSettle();
  final privacy = find.byKey(const ValueKey('uploader-tiktok-privacy'));
  await tester.ensureVisible(privacy);
  await tester.tap(privacy);
  await tester.pumpAndSettle();
  await tester.tap(find.text('เฉพาะฉัน').last);
  await tester.pumpAndSettle();
  for (final key in [
    'uploader-tiktok-music-consent',
    'uploader-platform-settings-save'
  ]) {
    final control = find.byKey(ValueKey(key));
    await tester.ensureVisible(control);
    await tester.tap(control);
    await tester.pumpAndSettle();
  }
  await _openReview(tester);
}

PlatformSchedulePlan _threeTimes({
  Map<SocialPlatform, String> accepted = const {},
  bool started = false,
}) =>
    PlatformSchedulePlan(
      times: {
        _tiktok: null,
        _instagram: _noon.toUtc(),
        _facebook: _evening.toUtc(),
      },
      acceptedPostIds: accepted,
      submissionStarted: started,
    );

Map<String, Object?> _apiSettings(Set<SocialPlatform> platforms) =>
    _sentSettings
        .resolvedForCaption(_caption)
        .toApiJson(selectedPlatforms: platforms);

Future<BuildContext> _languageContext(
    WidgetTester tester, String language) async {
  late BuildContext result;
  await tester.pumpWidget(MaterialApp(
    locale: Locale(language),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Builder(builder: (context) {
      result = context;
      return const SizedBox();
    }),
  ));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(
        AuthSession.authenticated(userId: _owner, idToken: 'separate-token'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  });

  testWidgets('the switch needs two channels and never shows in a clip set',
      (tester) async {
    final harness = await _harness(tester);
    await harness.seed(platforms: {'TIKTOK'});
    await harness.mount(tester);
    await _openReview(tester);
    await _reveal(tester, 'uploader-schedule-later');
    expect(find.byKey(_switchKey), findsNothing);

    await harness.seed(platforms: {'TIKTOK', 'INSTAGRAM_REELS'});
    await harness.mount(tester);
    await _openReview(tester);
    await _reveal(tester, 'uploader-separate-schedule-switch');
    expect(_switch(tester).value, isFalse);
    expect(_switch(tester).onChanged, isNotNull);
    expect(find.byKey(const ValueKey('uploader-separate-schedule-rows')),
        findsNothing);
    await _reveal(tester, 'uploader-schedule-later');

    await harness.seedClipGroup();
    await harness.mount(tester);
    for (var step = 0; step < 3; step++) {
      expect(find.byKey(_switchKey, skipOffstage: false), findsNothing);
      final next = find.byKey(const ValueKey('uploader-wizard-next'));
      if (next.evaluate().isEmpty) break;
      await tester.tap(next);
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const ValueKey('clip-group-embedded-review')),
        findsOneWidget,
        reason: _texts(tester));
    expect(find.byKey(_switchKey, skipOffstage: false), findsNothing);
    expect(harness.posts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  group('reminder channels with automatic ones', () {
    // The server takes them only as separate posts
    // (REMINDER_CHANNEL_SEPARATE_POST). Where create post cannot split them,
    // the channels step refuses the mix instead of sending one post.

    testWidgets('a clip set refuses the mix on the channels step',
        (tester) async {
      final harness = await _harness(tester)..reminderInstagram = true;
      await harness.seedClipGroup(
          platforms: const {'TIKTOK', 'INSTAGRAM_PERSONAL'});
      await harness.mount(tester);
      // The set opens on its caption; going on to review runs the channels
      // step's check, which takes the seller back there with the reason.
      expect(find.byKey(const ValueKey('uploader-step-caption')),
          findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('uploader-wizard-next')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('clip-group-embedded-review')),
          findsNothing);
      expect(find.byKey(const ValueKey('uploader-step-platforms')),
          findsOneWidget);
      expect(_plainTexts(tester), contains(reminderMixedSendMessage),
          reason: _texts(tester));
      expect(harness.uploads, isEmpty);
      expect(harness.posts, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the same clip set with automatic channels only goes on',
        (tester) async {
      final harness = await _harness(tester);
      await harness.seedClipGroup();
      await harness.mount(tester);
      for (var step = 0; step < 3; step++) {
        final next = find.byKey(const ValueKey('uploader-wizard-next'));
        if (next.evaluate().isEmpty) break;
        await tester.tap(next);
        await tester.pumpAndSettle();
      }
      expect(find.byKey(const ValueKey('clip-group-embedded-review')),
          findsOneWidget);
      expect(_plainTexts(tester), isNot(contains(reminderMixedSendMessage)));
    });

    testWidgets(
        'a draft uploaded for one combined post refuses the mix, '
        'a fresh one splits it', (tester) async {
      final harness = await _harness(tester)..reminderInstagram = true;
      await harness.seed(
          platforms: {'TIKTOK', 'INSTAGRAM_PERSONAL'}, receipt: true);
      await harness.mount(tester);
      await goToUploaderStep(tester, 2);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('uploader-wizard-next')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('uploader-step-platforms')),
          findsOneWidget);
      expect(_plainTexts(tester), contains(reminderMixedSendMessage),
          reason: _texts(tester));
      expect(harness.posts, isEmpty);

      final base =
          await harness.seed(platforms: {'TIKTOK', 'INSTAGRAM_PERSONAL'});
      await harness.mount(tester);
      await goToUploaderStep(tester, 2);
      await tester.pumpAndSettle();
      expect(_plainTexts(tester), isNot(contains(reminderMixedSendMessage)));
      await _openReview(tester);
      await _confirm(tester);
      expect(harness.posts.map((request) => request.clientRequestId).toSet(),
          {'$base:TIKTOK', '$base:INSTAGRAM_PERSONAL'});
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a plan without scheduling keeps the switch off',
      (tester) async {
    final harness = await _harness(tester)..plan = 'BASIC';
    await harness.seed();
    await harness.mount(tester);
    await _openReview(tester);
    await _tapSwitch(tester);
    expect(find.text(schedulePaidPlanMessage), findsOneWidget);
    expect(_switch(tester).value, isFalse);
    expect(find.byKey(const ValueKey('uploader-separate-schedule-rows')),
        findsNothing);
    expect(harness.store.savedRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('turning on seeds the shared time and rows edit one channel',
      (tester) async {
    final harness = await _harness(tester);
    await harness.seed();
    await harness.mount(tester);
    await _openReview(tester);
    await tester.tap(await _reveal(tester, 'uploader-schedule-later'));
    await tester.pumpAndSettle();
    await _tapSwitch(tester);
    expect(_switch(tester).value, isTrue);
    for (final platform in [_tiktok, _instagram, _facebook]) {
      expect(await _rowValue(tester, platform), _at(_evening));
    }
    // The rows replace the shared controls inside the same card.
    expect(find.byKey(const ValueKey('uploader-schedule-later')), findsNothing);

    await _editRow(tester, _tiktok, ['schedule-now']);
    await _editRow(tester, _instagram, ['schedule-time-1200']);
    expect(await _rowValue(tester, _tiktok), 'โพสต์เลย');
    expect(await _rowValue(tester, _instagram), _at(_noon));
    expect(await _rowValue(tester, _facebook), _at(_evening));

    expect(await _outcome(tester, _tiktok),
        'ส่งเป็นร่างเข้า TikTok ส่งไปจริงและใช้เครดิตโพสต์');
    expect(await _outcome(tester, _facebook), 'เผยแพร่บนเพจ');
    expect(_stickySummary(tester), 'ตั้งเวลาแยก 3 ช่องทาง');
    expect(harness.store.savedRequests, isEmpty);
    expect(harness.uploads, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a saved draft reopens with the switch and each channel time',
      (tester) async {
    final harness = await _harness(tester);
    await harness.seed();
    await harness.mount(tester);
    await _openReview(tester);
    await _tapSwitch(tester);
    await _editRow(tester, _facebook, ['schedule-later']);
    await tester.tap(find.byKey(const ValueKey('uploader-save-draft-button')));
    await tester.pumpAndSettle();
    expect(
        harness.store.savedRequests.last.platformSchedulePlan,
        PlatformSchedulePlan(times: {
          _tiktok: null,
          _instagram: null,
          _facebook: _evening.toUtc(),
        }));

    await harness.mount(tester);
    await _openReview(tester);
    await _reveal(tester, 'uploader-separate-schedule-switch');
    expect(_switch(tester).value, isTrue);
    expect(await _rowValue(tester, _facebook), _at(_evening));
    expect(await _rowValue(tester, _tiktok), 'โพสต์เลย');

    // A draft saved before this feature has no plan.
    await harness.seed(scheduledAt: _evening);
    await harness.mount(tester);
    await _openReview(tester);
    await _reveal(tester, 'uploader-separate-schedule-switch');
    expect(_switch(tester).value, isFalse);
    expect(find.byKey(const ValueKey('uploader-separate-schedule-rows')),
        findsNothing);
    expect(harness.uploads, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('three channels upload once and become three posts in plan order',
      (tester) async {
    final harness = await _harness(tester);
    final base = await harness.seed(plan: _threeTimes());
    await harness.mount(tester);
    await _openReview(tester);
    expect(_stickySummary(tester), 'ตั้งเวลาแยก 3 ช่องทาง');
    await _confirm(tester);

    expect(harness.uploads, hasLength(1));
    expect(harness.posts.map((request) => request.platforms.single),
        ['TIKTOK', 'INSTAGRAM_REELS', 'FACEBOOK_REELS']);
    final times = [null, _noon.toUtc(), _evening.toUtc()];
    final platforms = [_tiktok, _instagram, _facebook];
    for (var i = 0; i < 3; i++) {
      final request = harness.posts[i];
      expect(request.clientRequestId, '$base:${platforms[i].apiValue}');
      // One send: every channel carries the same group for post lists.
      expect(request.sendGroupId, base);
      expect(request.toJson()['sendGroupId'], base);
      expect(request.scheduledAt, times[i]);
      expect(request.platformSettings, _apiSettings({platforms[i]}));
      expect(request.caption, _caption);
      expect(request.videoS3Key, 'uploads/separate-1.mp4');
      expect(request.mediaContentFingerprint, isNotNull);
      expect(request.mediaContentFingerprint,
          harness.posts.first.mediaContentFingerprint);
      expect(request.coverImageS3Key, isNull);
      expect(request.coverFrameTimeMs, isNull);
    }
    // Started is on disk before the first request, and each accepted channel
    // before the next one, each written in place: the loop adds no full
    // save, so the video is never copied again while sending.
    expect(harness.events.skipWhile((event) => event != 'upload').toList(), [
      'upload',
      'save:false:',
      'plan:true:',
      'post:TIKTOK',
      'plan:true:TIKTOK',
      'post:INSTAGRAM_REELS',
      'plan:true:INSTAGRAM_REELS,TIKTOK',
      'post:FACEBOOK_REELS',
    ]);
    // The draft before preparing, and the upload receipt.
    expect(harness.store.savedRequests, hasLength(2));
    expect(harness.acceptedPosts, [
      'post-TIKTOK',
      'post-INSTAGRAM_REELS',
      'post-FACEBOOK_REELS',
    ]);
    expect(harness.scheduledPosts,
        ['post-INSTAGRAM_REELS', 'post-FACEBOOK_REELS']);
    expect(harness.store.drafts, isEmpty);
    expect(find.byKey(const ValueKey('publish-flow-separate-rows')),
        findsOneWidget);
    for (final platform in platforms) {
      expect(
          find.byKey(ValueKey('publish-flow-separate-row-${platform.apiValue}')),
          findsOneWidget);
    }
    expect(find.byKey(const ValueKey('publish-flow-view-post')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a retryable failure keeps accepted channels and retries only the rest',
      (tester) async {
    final harness = await _harness(tester);
    final base = await harness.seed(plan: _threeTimes());
    var failInstagram = true;
    harness.onPost = (request) async {
      if (failInstagram && request.platforms.single == 'INSTAGRAM_REELS') {
        failInstagram = false;
        throw const ApiException('Response lost', statusCode: 503);
      }
      return _accept(request);
    };
    await harness.mount(tester);
    await _openReview(tester);
    await _confirm(tester);
    expect(find.byKey(const ValueKey('publish-flow-error')), findsOneWidget);
    // Next to Retry, the seller sees what already went out.
    expect(
        tester
            .widget<Text>(find.descendant(
                of: find.byKey(const ValueKey('publish-flow-error-note')),
                matching: find.byType(Text)))
            .data,
        'PostDee รับแล้ว 1 จาก 3 ช่องทาง ลองอีกครั้งจะส่งเฉพาะช่องทางที่เหลือ');
    final stored = harness.store.drafts[_draftId]!.platformSchedulePlan!;
    expect(stored.submissionStarted, isTrue);
    expect(stored.acceptedPostIds, {_tiktok: 'post-TIKTOK'});

    final status = await _leaveFlowAndReadStatus(tester);
    expect(
        status,
        contains('PostDee รับแล้ว 1 จาก 3 ช่องทาง ช่องทางที่เหลือยังไม่ได้ส่ง\n'
            'ระบบ PostDee ไม่พร้อมใช้งานชั่วคราว กรุณาลองใหม่ภายหลัง'));
    expect(
        find.textContaining('PostDee รับแล้ว 1 จาก 3 ช่องทาง'), findsOneWidget);

    // Reopen the draft later: TikTok stays sent and the mode stays locked.
    await harness.mount(tester);
    await _openReview(tester);
    expect(await _rowValue(tester, _tiktok), 'PostDee รับแล้ว');
    expect(_switch(tester).onChanged, isNull);
    await _confirm(tester);
    expect(harness.uploads, hasLength(1));
    expect(harness.posts.map((request) => request.clientRequestId), [
      '$base:TIKTOK',
      '$base:INSTAGRAM_REELS',
      '$base:INSTAGRAM_REELS',
      '$base:FACEBOOK_REELS',
    ]);
    expect(harness.store.drafts, isEmpty);
    expect(find.byKey(const ValueKey('publish-flow-separate-rows')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // Package rules 2026-11-24: per-channel posts are separate requests, so
  // their platforms' daily limits are checked together before any upload.
  testWidgets('the daily-limit check lists every channel before the upload',
      (tester) async {
    final harness = await _harness(tester);
    await harness.seed(plan: _threeTimes());
    await harness.mount(tester);
    await _openReview(tester);
    await _confirm(tester);
    expect(harness.dailyChecks, hasLength(1));
    final checked = harness.dailyChecks.single;
    expect(checked.map((post) => post.platforms), [
      ['TIKTOK'],
      ['INSTAGRAM_REELS'],
      ['FACEBOOK_REELS'],
    ]);
    expect(checked.map((post) => post.scheduledAt),
        [null, _noon.toUtc(), _evening.toUtc()]);
    expect(harness.events.indexOf('daily-check:3'),
        lessThan(harness.events.indexOf('upload')));
    expect(harness.posts, hasLength(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a daily-limit refusal creates nothing and names the platform',
      (tester) async {
    final harness = await _harness(tester);
    await harness.seed(plan: _threeTimes());
    harness.onDailyCheck = (_) async => throw const ApiException(
        'TikTok allows 15 posts per account in 24 hours',
        statusCode: 409,
        code: platformDailyLimitReachedCode,
        platformDailyLimit: PlatformDailyLimitDetails(
            platform: 'TIKTOK', limit: 15, accountSet: 1));
    await harness.mount(tester);
    await _openReview(tester);
    await _confirm(tester);
    expect(harness.uploads, isEmpty);
    expect(harness.posts, isEmpty);
    final status = await _leaveFlowAndReadStatus(tester);
    expect(
        status,
        contains('TikTok โพสต์ได้วันละไม่เกิน 15 โพสต์ต่อบัญชี '
            'ตามที่ TikTok กำหนด ลองเลือกเวลาอื่น'));
    expect(status, isNot(contains('รับรายการแล้ว')));
    final stored = harness.store.drafts[_draftId]!.platformSchedulePlan!;
    expect(stored.submissionStarted, isFalse);
    expect(stored.acceptedPostIds, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a server without the daily-limit check still posts',
      (tester) async {
    final harness = await _harness(tester);
    await harness.seed(plan: _threeTimes());
    harness.onDailyCheck = (_) async => false;
    await harness.mount(tester);
    await _openReview(tester);
    await _confirm(tester);
    expect(harness.dailyChecks, hasLength(1));
    expect(harness.posts, hasLength(3));
    expect(harness.store.drafts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a later channel refused by its daily limit keeps the accepted ones',
      (tester) async {
    final harness = await _harness(tester);
    final base = await harness.seed(plan: _threeTimes());
    harness.onPost = (request) async {
      if (request.platforms.single == 'INSTAGRAM_REELS') {
        throw const ApiException('Instagram daily limit',
            statusCode: 409,
            code: platformDailyLimitReachedCode,
            platformDailyLimit: PlatformDailyLimitDetails(
                platform: 'INSTAGRAM_REELS', limit: 50, accountSet: 1));
      }
      return _accept(request);
    };
    await harness.mount(tester);
    await _openReview(tester);
    await _confirm(tester);
    expect(harness.posts.map((request) => request.clientRequestId),
        ['$base:TIKTOK', '$base:INSTAGRAM_REELS']);
    expect(harness.acceptedPosts, ['post-TIKTOK']);
    final stored = harness.store.drafts[_draftId]!.platformSchedulePlan!;
    expect(stored.acceptedPostIds, {_tiktok: 'post-TIKTOK'});
    final status = await _leaveFlowAndReadStatus(tester);
    expect(
        status,
        contains('PostDee รับแล้ว 1 จาก 3 ช่องทาง ช่องทางที่เหลือยังไม่ได้ส่ง\n'
            'Instagram Reels โพสต์ได้วันละไม่เกิน 50 โพสต์ต่อบัญชี '
            'ตามที่ Instagram กำหนด ลองเลือกเวลาอื่น'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed checkpoint save stops sending until it can be saved',
      (tester) async {
    final harness = await _harness(tester);
    final base = await harness.seed(plan: _threeTimes());
    // Without a durable started flag nothing is sent at all.
    harness.store.failPlanUpdate = (plan) => plan.submissionStarted;
    await harness.mount(tester);
    await _openReview(tester);
    await _confirm(tester);
    expect(harness.uploads, hasLength(1));
    expect(harness.posts, isEmpty);
    await _leaveFlowAndReadStatus(tester);

    harness.store.failPlanUpdate = (plan) => plan.hasAccepted;
    await _confirm(tester);
    expect(harness.posts.map((request) => request.clientRequestId),
        ['$base:TIKTOK']);
    final status = await _leaveFlowAndReadStatus(tester);
    expect(status, contains('PostDee รับแล้ว 1 จาก 3 ช่องทาง'));

    harness.store.failPlanUpdate = null;
    await _confirm(tester);
    expect(harness.uploads, hasLength(1));
    expect(harness.posts.map((request) => request.clientRequestId), [
      '$base:TIKTOK',
      '$base:INSTAGRAM_REELS',
      '$base:FACEBOOK_REELS',
    ]);
    expect(harness.store.drafts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final store in ['lacks the in-place update', 'cannot update in place']) {
    testWidgets('a store that $store checkpoints through full saves',
        (tester) async {
      final harness = await _harness(tester);
      final base = await harness.seed(plan: _threeTimes());
      harness.fullSavesOnly = store == 'lacks the in-place update';
      harness.store.cannotUpdateInPlace = !harness.fullSavesOnly;
      await harness.mount(tester);
      await _openReview(tester);
      await _confirm(tester);
      expect(harness.uploads, hasLength(1));
      expect(harness.posts.map((request) => request.clientRequestId), [
        '$base:TIKTOK',
        '$base:INSTAGRAM_REELS',
        '$base:FACEBOOK_REELS',
      ]);
      expect(harness.events.skipWhile((event) => event != 'upload').toList(), [
        'upload',
        'save:false:',
        'save:true:',
        'post:TIKTOK',
        'save:true:TIKTOK',
        'post:INSTAGRAM_REELS',
        'save:true:INSTAGRAM_REELS,TIKTOK',
        'post:FACEBOOK_REELS',
      ]);
      expect(harness.store.planUpdates, isEmpty);
      expect(harness.store.drafts, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'a reused request id blocks the draft and a new attempt drops sent channels',
      (tester) async {
    final harness = await _harness(tester);
    final base = await harness.seed(plan: _threeTimes());
    harness.onPost = (request) async {
      if (request.clientRequestId == '$base:INSTAGRAM_REELS') {
        throw const ApiException('reused',
            statusCode: 409, code: idempotencyKeyReusedCode);
      }
      return _accept(request);
    };
    await harness.mount(tester);
    await _openReview(tester);
    await _confirm(tester);
    final status = await _leaveFlowAndReadStatus(tester);
    expect(
        status,
        contains('PostDee รับแล้ว 1 จาก 3 ช่องทาง ช่องทางที่เหลือยังไม่ได้ส่ง\n'
            'ร่างนี้เปลี่ยนไปจากที่เคยส่ง'));
    expect(harness.posts, hasLength(2));
    expect(_confirmButton(tester).onPressed, isNull);

    final newAttempt =
        find.byKey(const ValueKey('uploader-start-new-publish-attempt'));
    expect(newAttempt, findsOneWidget);
    await tester.tap(newAttempt);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('publish-new-attempt-confirm')));
    await tester.pumpAndSettle();
    final fresh = harness.store.drafts.values
        .singleWhere((draft) => draft.id != _draftId);
    expect(fresh.platformApiValues, {'INSTAGRAM_REELS', 'FACEBOOK_REELS'});
    expect(fresh.uploadedMedia, isNull);
    expect(
        fresh.platformSchedulePlan,
        PlatformSchedulePlan(times: {
          _instagram: _noon.toUtc(),
          _facebook: _evening.toUtc(),
        }));

    harness.onPost = null;
    await _openReview(tester);
    await _confirm(tester);
    final retried = harness.posts.skip(2).toList();
    expect(retried.map((request) => request.clientRequestId), [
      '${fresh.submissionRequestId}:INSTAGRAM_REELS',
      '${fresh.submissionRequestId}:FACEBOOK_REELS',
    ]);
    expect(
        harness.posts.where((request) => request.platforms.contains('TIKTOK')),
        hasLength(1));
    expect(tester.takeException(), isNull);
  });

  group('with one channel left', () {
    Future<void> tapChannel(WidgetTester tester, SocialPlatform platform) async {
      final tile =
          find.byKey(ValueKey('uploader-platform-${platform.apiValue}'));
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();
    }

    PlatformSchedulePlan times(DateTime? instagram, DateTime? facebook) =>
        PlatformSchedulePlan(times: {
          _instagram: instagram?.toUtc(),
          _facebook: facebook?.toUtc(),
        });
    const two = {'INSTAGRAM_REELS', 'FACEBOOK_REELS'};

    testWidgets('the post goes out at that channel\'s own time',
        (tester) async {
      final harness = await _harness(tester);
      // The shared time is still "post now", as when each time was picked
      // on the channels' own rows.
      final base =
          await harness.seed(platforms: two, plan: times(_noon, _evening));
      await harness.mount(tester);
      await goToUploaderStep(tester, 2);
      await tapChannel(tester, _facebook);
      await _openReview(tester);
      // The one time shows on the ordinary schedule controls.
      expect(find.byKey(_switchKey), findsNothing);
      expect(_stickySummary(tester), 'ตั้งเวลา 1 ช่องทาง');
      final panel = tester
          .widget<PublishSchedulePanel>(find.byType(PublishSchedulePanel));
      expect(panel.selectedDate, DateTime(_noon.year, _noon.month, _noon.day));
      expect(panel.selectedTime, const TimeOfDay(hour: 12, minute: 0));

      await _confirm(tester);
      expect(harness.posts, hasLength(1));
      expect(harness.posts.single.platforms, ['INSTAGRAM_REELS']);
      expect(harness.posts.single.scheduledAt?.toUtc(), _noon.toUtc());
      expect(harness.posts.single.clientRequestId, base);
      expect(harness.scheduledPosts, ['post-INSTAGRAM_REELS']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a channel that posts now is not held to the shared time',
        (tester) async {
      final harness = await _harness(tester);
      await harness.seed(
          platforms: two,
          plan: times(null, _evening),
          scheduledAt: _evening);
      await harness.mount(tester);
      await goToUploaderStep(tester, 2);
      await tapChannel(tester, _facebook);
      await _openReview(tester);
      expect(find.text('ยืนยันส่ง 1 ช่องทาง'), findsOneWidget);
      await _confirm(tester);
      expect(harness.posts.single.scheduledAt, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a channel ticked again right away keeps its own time',
        (tester) async {
      final harness = await _harness(tester);
      await harness.seed(platforms: two, plan: times(_noon, _evening));
      await harness.mount(tester);
      await goToUploaderStep(tester, 2);
      await tapChannel(tester, _facebook);
      await tapChannel(tester, _facebook);
      await _openReview(tester);
      expect(await _rowValue(tester, _instagram), _at(_noon));
      expect(await _rowValue(tester, _facebook), _at(_evening));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a draft closed with one channel left keeps its time',
        (tester) async {
      final harness = await _harness(tester);
      await harness.seed(
          platforms: {'INSTAGRAM_REELS'}, plan: times(_noon, null));
      await harness.mount(tester);
      await _openReview(tester);
      expect(_stickySummary(tester), 'ตั้งเวลา 1 ช่องทาง');
      await _confirm(tester);
      expect(harness.posts.single.scheduledAt?.toUtc(), _noon.toUtc());
      expect(tester.takeException(), isNull);
    });

    testWidgets('a channel already sent keeps the rest on their own ids',
        (tester) async {
      final harness = await _harness(tester);
      final base = await harness.seed(
          platforms: two,
          plan: PlatformSchedulePlan(
              times: {_instagram: null, _facebook: _evening.toUtc()},
              acceptedPostIds: const {_instagram: 'post-1'},
              submissionStarted: true));
      await harness.mount(tester);
      await _openReview(tester);
      expect(_switch(tester).value, isTrue);
      await _confirm(tester);
      expect(harness.posts.single.clientRequestId, '$base:FACEBOOK_REELS');
      expect(harness.posts.single.scheduledAt?.toUtc(), _evening.toUtc());
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('the switch is locked once sending started or a receipt exists',
      (tester) async {
    final harness = await _harness(tester);
    await harness.seed(
        platforms: {'TIKTOK', 'INSTAGRAM_REELS'},
        plan: PlatformSchedulePlan(
            times: {_tiktok: null, _instagram: _noon.toUtc()},
            submissionStarted: true));
    await harness.mount(tester);
    await _openReview(tester);
    await _reveal(tester, 'uploader-separate-schedule-switch');
    expect(_switch(tester).value, isTrue);
    expect(_switch(tester).onChanged, isNull);
    expect(find.byKey(const ValueKey('uploader-separate-schedule-locked-hint')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-separate-schedule-rows')),
        findsOneWidget);

    await harness.seed(platforms: {'TIKTOK', 'INSTAGRAM_REELS'}, receipt: true);
    await harness.mount(tester);
    await _openReview(tester);
    await _reveal(tester, 'uploader-separate-schedule-switch');
    expect(_switch(tester).value, isFalse);
    expect(_switch(tester).onChanged, isNull);
    expect(find.byKey(const ValueKey('uploader-separate-schedule-locked-hint')),
        findsOneWidget);
    expect(harness.uploads, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a pending past time blocks and names the channel',
      (tester) async {
    final harness = await _harness(tester);
    final past = _now.subtract(const Duration(hours: 1));
    final base = await harness.seed(
      receipt: true,
      plan: PlatformSchedulePlan(
        times: {
          _tiktok: _now.subtract(const Duration(hours: 2)).toUtc(),
          _instagram: past.toUtc(),
          _facebook: _evening.toUtc(),
        },
        acceptedPostIds: const {_tiktok: 'post-earlier-tiktok'},
        submissionStarted: true,
      ),
    );
    await harness.mount(tester);
    await _openReview(tester);
    const message =
        'เวลาของ Instagram Reels ผ่านไปแล้ว เลือกเวลาใหม่หรือเลือกโพสต์เลย';
    expect(find.text(message), findsOneWidget);
    expect(find.textContaining('เวลาของ TikTok'), findsNothing);
    expect(await _rowValue(tester, _tiktok), 'PostDee รับแล้ว');
    await _confirm(tester);
    expect(find.text(message), findsOneWidget);
    expect(find.byKey(const ValueKey('publish-flow-posting')), findsNothing);
    expect(harness.posts, isEmpty);

    await _editRow(tester, _instagram, ['schedule-now']);
    await _confirm(tester);
    expect(harness.uploads, isEmpty);
    expect(harness.posts.map((request) => request.clientRequestId),
        ['$base:INSTAGRAM_REELS', '$base:FACEBOOK_REELS']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('recover records found channels and never sends',
      (tester) async {
    final harness = await _harness(tester);
    final base = await harness.seed(
      platforms: {'TIKTOK', 'INSTAGRAM_REELS'},
      receipt: true,
      plan: PlatformSchedulePlan(
          times: {_tiktok: null, _instagram: _noon.toUtc()},
          submissionStarted: true),
    );
    harness.onRecover = (request) async => request.clientRequestId ==
            '$base:TIKTOK'
        ? QueuedPostResult(
            id: 'found-tiktok',
            videoS3Key: request.videoS3Key,
            platforms: request.platforms,
            status: 'PUBLISHED',
            idempotentReplay: true)
        : null;
    await harness.mount(tester);
    final recover = find.byKey(const ValueKey('uploader-recover-submission'));
    await tester.ensureVisible(recover);
    await tester.tap(recover);
    await tester.pumpAndSettle();

    expect(harness.recoveries.map((request) => request.clientRequestId),
        ['$base:TIKTOK', '$base:INSTAGRAM_REELS']);
    expect(harness.recoveries.last.platforms, ['INSTAGRAM_REELS']);
    expect(harness.recoveries.last.scheduledAt, _noon.toUtc());
    expect(harness.recoveries.last.videoS3Key, 'uploads/earlier.mp4');
    expect(harness.posts, isEmpty);
    expect(harness.uploads, isEmpty);
    final plan = harness.store.drafts[_draftId]!.platformSchedulePlan!;
    expect(plan.acceptedPostIds, {_tiktok: 'found-tiktok'});
    expect(
        find.text('ส่งไปก่อนแล้ว 1 จาก 2 ช่องทาง จึงไม่ส่งซ้ำ ร่างยังอยู่ในเครื่อง'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-start-new-publish-attempt')),
        findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('switch off sends one combined post exactly as before',
      (tester) async {
    final harness = await _harness(tester);
    final base = await harness.seed(scheduledAt: _evening);
    await harness.mount(tester);
    await _openReview(tester);
    await _reveal(tester, 'uploader-separate-schedule-switch');
    expect(_switch(tester).value, isFalse);
    expect(_stickySummary(tester), 'ตั้งเวลา 3 ช่องทาง');
    await _confirm(tester);
    expect(harness.uploads, hasLength(1));
    expect(harness.posts, hasLength(1));
    final request = harness.posts.single;
    expect(request.clientRequestId, base);
    // One combined post needs no group.
    expect(request.sendGroupId, isNull);
    expect(request.toJson().containsKey('sendGroupId'), isFalse);
    expect(request.platforms.toSet(), _three);
    expect(request.scheduledAt, _evening.toUtc());
    expect(request.platformSettings, _apiSettings({_tiktok, _instagram, _facebook}));
    expect(harness.store.savedRequests.map((r) => r.platformSchedulePlan),
        everyElement(isNull));
    expect(find.byKey(const ValueKey('publish-flow-view-post')), findsOneWidget);
    expect(find.byKey(const ValueKey('publish-flow-separate-rows')),
        findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the credit check counts only channels still to be sent',
      (tester) async {
    final harness = await _harness(tester)..units = 2;
    final base = await harness.seed(
        plan: _threeTimes(
            accepted: const {_tiktok: 'post-earlier-tiktok'}, started: true));
    await harness.mount(tester);
    await _openReview(tester);
    expect(_stickySummary(tester), 'ตั้งเวลาแยก 2 ช่องทาง');
    // Review names the credits of the two channels still to be sent, on a
    // line of its own under a schedule's summary (2026-12-21).
    expect(
        tester
            .widget<Text>(find.descendant(
                of: find.byKey(const ValueKey('uploader-review-credit-line')),
                matching: find.byType(Text)))
            .data,
        'ครั้งนี้ใช้ 2 จาก 2 เครดิตโพสต์');
    await _confirm(tester);
    expect(harness.uploads, hasLength(1));
    expect(harness.posts.map((request) => request.clientRequestId),
        ['$base:INSTAGRAM_REELS', '$base:FACEBOOK_REELS']);

    final short = await _harness(tester)..units = 1;
    await short.seed(
        plan: _threeTimes(
            accepted: const {_tiktok: 'post-earlier-tiktok'}, started: true));
    await short.mount(tester);
    await _openReview(tester);
    await _confirm(tester);
    expect(find.text(postCreditShortageMessage), findsOneWidget);
    expect(short.uploads, isEmpty);
    expect(short.posts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an accepted TikTok part skips TikTok checks on retry',
      (tester) async {
    final harness = await _harness(tester)..tikTokDirect = true;
    final base = await harness.seed(platforms: {'TIKTOK', 'INSTAGRAM_REELS'});
    var failInstagram = true;
    harness.onPost = (request) async {
      if (failInstagram && request.platforms.single == 'INSTAGRAM_REELS') {
        failInstagram = false;
        throw const ApiException('Response lost', statusCode: 503);
      }
      return _accept(request);
    };
    await harness.mount(tester);
    await _consentTikTokDirect(tester);
    await _tapSwitch(tester);
    await _confirm(tester);
    expect(find.byKey(const ValueKey('publish-flow-error')), findsOneWidget);
    expect(harness.posts.first.platformSettings.keys, ['TIKTOK']);
    final loadsBeforeRetry = harness.optionLoads;
    await tester.tap(find.byKey(const ValueKey('publish-flow-retry')));
    await tester.pumpAndSettle();
    expect(harness.optionLoads, loadsBeforeRetry);
    expect(harness.uploads, hasLength(1));
    expect(harness.posts.map((request) => request.clientRequestId), [
      '$base:TIKTOK',
      '$base:INSTAGRAM_REELS',
      '$base:INSTAGRAM_REELS',
    ]);
    expect(find.byKey(const ValueKey('publish-flow-separate-rows')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TikTok consent stays when any channel\'s time changes',
      (tester) async {
    final harness = await _harness(tester)..tikTokDirect = true;
    await harness.seed(platforms: {'TIKTOK', 'INSTAGRAM_REELS'});
    await harness.mount(tester);
    await _consentTikTokDirect(tester);
    expect(_confirmButton(tester).onPressed, isNotNull, reason: _texts(tester));

    await _tapSwitch(tester);
    expect(_switch(tester).value, isTrue);
    expect(_confirmButton(tester).onPressed, isNotNull);
    await _editRow(tester, _instagram, ['schedule-later']);
    expect(_confirmButton(tester).onPressed, isNotNull);
    // TikTok's settings were finished on the channels step: a new TikTok
    // time does not ask for them again (owner decision 2026-12-16).
    await _editRow(tester, _tiktok, ['schedule-later']);
    expect(_confirmButton(tester).onPressed, isNotNull);
    expect(harness.posts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  group('copy in every interface language', () {
    const cause =
        'ร่างนี้เปลี่ยนไปจากที่เคยส่ง ร่างยังอยู่ในเครื่อง ตรวจช่องทางก่อนส่งอีกครั้ง';
    const causeEnglish =
        'This draft changed since the earlier send. The draft is still on this device. Check your channels before sending again.';
    const thai = [
      'เวลาของ Instagram Reels ผ่านไปแล้ว เลือกเวลาใหม่หรือเลือกโพสต์เลย',
      'PostDee รับแล้ว 1 จาก 3 ช่องทาง ช่องทางที่เหลือยังไม่ได้ส่ง\n$cause',
      'ตั้งเวลาแยก 3 ช่องทาง',
      'ส่งไปก่อนแล้ว 1 จาก 2 ช่องทาง จึงไม่ส่งซ้ำ ร่างยังอยู่ในเครื่อง',
    ];
    final expected = <String, List<String>>{
      'th': thai,
      'en': [
        'The time for Instagram Reels has passed. Choose a new time or Post now.',
        'Received by PostDee: 1 of 3 channels. The other channels were not sent.\n$causeEnglish',
        'Schedule 3 channels separately',
        'Already sent earlier for 1 of 2 channels, so it was not sent again. The draft is still on this device.',
      ],
      'vi': [
        'Thời gian của Instagram Reels đã qua. Chọn giờ mới hoặc Đăng ngay.',
        ('PostDee đã nhận 1/3 kênh. Các kênh còn lại chưa được gửi.\n'
            '${translatePostDeeEnglish('vi', causeEnglish)}'),
        'Lên lịch riêng cho 3 kênh',
        'Đã gửi trước đó cho 1/2 kênh nên không gửi lại. Bản nháp vẫn trên thiết bị này.',
      ],
      'tl': [
        'Lumipas na ang oras ng Instagram Reels. Pumili ng bagong oras o I-post ngayon.',
        ('Natanggap ng PostDee ang 1 sa 3 channel. Hindi pa naipapadala ang iba.\n'
            '${translatePostDeeEnglish('tl', causeEnglish)}'),
        'I-iskedyul nang hiwalay ang 3 channel',
        'Naipadala na dati sa 1 sa 2 channel kaya hindi na ipinadala ulit. Nasa device pa ang draft.',
      ],
    };
    for (final entry in expected.entries) {
      testWidgets('${entry.key} renders the separate-schedule messages',
          (tester) async {
        final context = await _languageContext(tester, entry.key);
        for (var i = 0; i < thai.length; i++) {
          expect(localizeUploaderMessage(context, thai[i]), entry.value[i]);
        }
      });
    }

    for (final entry in const {
      'th': 'PostDee รับแล้ว 2 จาก 3 ช่องทาง ลองอีกครั้งจะส่งเฉพาะช่องทางที่เหลือ',
      'en':
          'Received by PostDee: 2 of 3 channels. Trying again sends only the remaining channels.',
      'vi': 'PostDee đã nhận 2/3 kênh. Thử lại sẽ chỉ gửi các kênh còn lại.',
      'tl':
          'Natanggap ng PostDee ang 2 sa 3 channel. Sa muling pagsubok, ang natitirang mga channel lang ang ipapadala.',
    }.entries) {
      testWidgets('${entry.key} renders the publishing screen retry note',
          (tester) async {
        final context = await _languageContext(tester, entry.key);
        expect(localizePublishFlowMessage(context, publishSeparateRetryNote(2, 3)),
            entry.value);
      });
    }

    testWidgets('an unknown cause after the prefix is never shown raw',
        (tester) async {
      final context = await _languageContext(tester, 'en');
      expect(
          localizeUploaderMessage(context,
              'PostDee รับแล้ว 1 จาก 2 ช่องทาง ช่องทางที่เหลือยังไม่ได้ส่ง\nข้อความดิบจากระบบ'),
          'Received by PostDee: 1 of 2 channels. The other channels were not sent.\n'
          'Something went wrong while sending your post. Check your internet and try again.');
      // A channel name outside the known list is not app copy.
      const unknown = 'เวลาของ ร้านฉัน ผ่านไปแล้ว เลือกเวลาใหม่หรือเลือกโพสต์เลย';
      expect(localizeUploaderMessage(context, unknown), unknown);
    });
  });
}
