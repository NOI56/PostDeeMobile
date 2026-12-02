import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart'
    show VideoEnglishFixture, tapVideoEnglishControl, videoEnglishOwner;

// Audit 2026-12-03 (finding 1): a saved draft posts to the account set
// ("Account N") it was saved with. Before, a reopened draft went to the
// primary set, so a post meant for Account 2 reached Account 1's channels.
// A remembered set that can no longer post blocks sending until the member
// chooses again; it never falls back to the primary set. While account sets
// are off nothing changes.

final _revA = 'a' * 64;
final _revB = 'b' * 64;
final _revC = 'c' * 64;
const _platforms = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS'
];
const _draftId = 'account-set-draft';

SocialConnectionResult _account(
        String platform, String id, String revision, String name) =>
    SocialConnectionResult(
      platform: platform,
      connected: true,
      connectionId: id,
      connectionRevision: revision,
      displayName: name,
      externalAccountId: 'ext-$id',
      connectedAt: DateTime.utc(2026, 11, 1),
      directPostEnabled: platform == 'TIKTOK',
    );

SocialAccountSet _set(int number, List<SocialConnectionResult> accounts,
        {String? name, bool locked = false, bool primary = false}) =>
    SocialAccountSet(
      setNumber: number,
      name: name,
      locked: locked,
      primary: primary,
      connections: [
        for (final platform in _platforms)
          accounts.where((a) => a.platform == platform).firstOrNull ??
              SocialConnectionResult(platform: platform, connected: false),
      ],
    );

SocialConnectionList _sets(List<SocialAccountSet> sets) => SocialConnectionList(
      sets.firstWhere((s) => s.primary).connections,
      multiAccountEnabled: true,
      accountSetLimit: 2,
      accountSetMax: 3,
      accountSets: sets,
    );

SocialPublishingConnectionReadiness _ready(SocialConnectionResult account) =>
    SocialPublishingConnectionReadiness(
        platform: account.platform,
        state: SocialPublishingState.connected,
        connectionId: account.connectionId,
        connectionRevision: account.connectionRevision);

SocialPublishingReadinessList _readiness(List<SocialAccountSet> sets) =>
    SocialPublishingReadinessList(
      [
        for (final c in sets.firstWhere((s) => s.primary).connections)
          if (c.connected) _ready(c)
      ],
      accountSets: [
        for (final set in sets)
          SocialAccountSetReadiness(
              setNumber: set.setNumber,
              locked: set.locked,
              connections: [
                for (final c in set.connections)
                  if (c.connected) _ready(c)
              ]),
      ],
    );

final _tikTokA = _account('TIKTOK', 'c1', _revA, '@shop_a');
final _youtubeA = _account('YOUTUBE_SHORTS', 'yt1', _revA, 'Channel A');
final _instagramA = _account('INSTAGRAM_REELS', 'ig1', _revA, '@insta_a');
final _instagramB = _account('INSTAGRAM_REELS', 'ig2', _revB, '@insta_b');
final _instagramC = _account('INSTAGRAM_REELS', 'ig3', _revC, '@insta_c');

/// Account 1 ("Shop A", primary) has every channel used here, Account 2 only
/// Instagram, and Account 3 is beyond the plan.
List<SocialAccountSet> _threeSets() => [
      _set(1, [_tikTokA, _youtubeA, _instagramA],
          name: 'Shop A', primary: true),
      _set(2, [_instagramB]),
      _set(3, [_instagramC], locked: true),
    ];

class _Fixture extends VideoEnglishFixture {
  _Fixture(this.connections, this.readiness) {
    initialVideo = makeVideo('account-set-draft.mp4');
  }

  final List<SocialConnectionResult> connections;
  final List<SocialPublishingConnectionReadiness> readiness;
  final posts = <CreatePostRequest>[];

  /// A draft saved earlier on this phone, remembering [accountSet].
  void seedDraft(
      {int? accountSet, Set<String> platforms = const {'INSTAGRAM_REELS'}}) {
    final video = initialVideo!;
    store.drafts[_draftId] = PublishDraft(
      version: publishDraftManifestVersion,
      id: _draftId,
      ownerUserId: videoEnglishOwner,
      submissionRequestId: 'submit_${'d' * 64}',
      createdAt: DateTime.utc(2026, 12, 2),
      updatedAt: DateTime.utc(2026, 12, 2),
      videoPath: video.path,
      videoName: video.name,
      videoSizeBytes: video.sizeBytes,
      videoWidth: video.width,
      videoHeight: video.height,
      caption: 'Saved caption',
      aiGuidance: '',
      watermarkEnabled: false,
      platformApiValues: platforms,
      accountSet: accountSet,
    );
    initialDraftId = _draftId;
  }

  TikTokPublishingOptionsResult _tikTokOptions(String id, String revision) =>
      TikTokPublishingOptionsResult(
          connectionId: id,
          creatorInfoRevision: revision,
          creatorInfo: const TikTokCreatorInfo(
              creatorAvatarUrl: 'https://example.test/a.png',
              creatorUsername: 'shop',
              creatorNickname: 'Shop',
              privacyLevelOptions: [TikTokPrivacyLevel.selfOnly],
              commentDisabled: false,
              duetDisabled: false,
              stitchDisabled: false,
              maxVideoPostDurationSec: 600));

  @override
  UploaderScreen screen() {
    final fresh = initialDraftId == null;
    return UploaderScreen(
        fullScreen: true,
        draftStore: store,
        enableRevenueCatBilling: false,
        initialDraftId: initialDraftId,
        initialVideoPath: fresh ? initialVideo!.path : null,
        initialVideoName: fresh ? initialVideo!.name : null,
        initialVideoSizeBytes: fresh ? initialVideo!.sizeBytes : null,
        initialVideoWidth: fresh ? initialVideo!.width : null,
        initialVideoHeight: fresh ? initialVideo!.height : null,
        initialVideoDurationSeconds:
            fresh ? initialVideo!.durationSeconds : null,
        probePublishMedia: probeValidPublishMedia,
        loadSubscription: () async => quota,
        loadPostQuota: () async => quota,
        loadCaptionQuota: () async => const CaptionQuotaResult(
            plan: 'PRO',
            quota: RealClipCaptionQuota(
                limit: 120, usedThisMonth: 0, remainingThisMonth: 120)),
        loadSocialConnections: () async => connections,
        loadSocialPublishingReadiness: () async => readiness,
        loadTikTokDurationOptions: () async => _tikTokOptions('c1', _revA),
        loadTikTokAccountOptions: (id) async => _tikTokOptions(id, _revB),
        checkPublishingReadiness: () async {},
        createUpload: (_) async => const UploadResult(
            id: 'upload',
            videoS3Key: 'uploads/account-set-draft/video.mp4',
            storageProvider: 'mock'),
        uploadVideoFile: (_, __) async {},
        createPost: (request) async {
          posts.add(request);
          return QueuedPostResult(
              id: 'post',
              videoS3Key: request.videoS3Key,
              platforms: request.platforms,
              status: 'QUEUED');
        });
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _mount(WidgetTester tester, _Fixture fixture) async {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  await fixture.mount(tester);
}

/// Opens the channels step; a new clip gets a caption on the way.
Future<void> _openChannels(WidgetTester tester, _Fixture fixture) async {
  await goToUploaderStep(tester, 1);
  if (fixture.initialDraftId == null) {
    await tester.enterText(_key('uploader-caption-field'), 'caption');
  }
  await goToUploaderStep(tester, 2);
}

/// Confirms the Instagram settings and sends the post from the review.
Future<void> _postInstagram(WidgetTester tester) async {
  await _tap(tester, _key('uploader-platform-settings-INSTAGRAM_REELS'));
  await _tap(tester, _key('uploader-platform-settings-save'));
  await goToUploaderStep(tester, 3);
  await _tap(tester, _key('publish-review-confirm'));
}

/// The review cannot be reached: Next and the step bar stay on channels.
/// The step title may be scrolled just out of view by a revealed notice.
Future<void> _expectSendBlocked(WidgetTester tester, _Fixture fixture) async {
  final channels =
      find.byKey(const ValueKey('uploader-step-platforms'), skipOffstage: false);
  final review =
      find.byKey(const ValueKey('uploader-step-review'), skipOffstage: false);
  await tapVideoEnglishControl(tester, 'uploader-wizard-next');
  expect(channels, findsOneWidget);
  expect(review, findsNothing);
  await tapVideoEnglishControl(tester, 'uploader-progress-3');
  expect(channels, findsOneWidget);
  expect(review, findsNothing);
  expect(find.byKey(const ValueKey('publish-review-confirm'),
          skipOffstage: false),
      findsNothing);
  expect(fixture.posts, isEmpty);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance.signIn(
        const AuthSession(userId: videoEnglishOwner, idToken: 'fake-token'));
  });
  tearDown(() {
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.light);
  });

  testWidgets('a draft saved on Account 2 reopens and posts to Account 2',
      (tester) async {
    final sets = _threeSets();
    final fixture = _Fixture(_sets(sets), _readiness(sets));
    addTearDown(fixture.dispose);
    await _mount(tester, fixture);
    await _openChannels(tester, fixture);
    await _tap(tester, _key('uploader-account-set-selector-1'));
    await _tap(
        tester,
        find.descendant(
            of: _key('uploader-account-set-option-sheet'),
            matching: find.text('Account 2')));
    await _tap(tester, _key('uploader-platform-INSTAGRAM_REELS'));
    await tapVideoEnglishControl(tester, 'uploader-save-draft-button');
    final saved = fixture.store.savedRequests.last;
    expect(saved.accountSet, 2);
    expect(saved.platformApiValues, {'INSTAGRAM_REELS'});

    // Reopen the saved draft as from Drafts: it starts on Account 2.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    fixture.initialDraftId = saved.id;
    await fixture.mount(tester);
    expect(fixture.store.drafts[saved.id]!.accountSet, 2);
    await _openChannels(tester, fixture);
    expect(_key('uploader-account-set-selector-2'), findsOneWidget);
    expect(_key('uploader-account-set-unavailable'), findsNothing);
    expect(
        tester
            .widget<Text>(_key('uploader-platform-account-INSTAGRAM_REELS'))
            .data,
        '@insta_b');
    await _postInstagram(tester);
    expect(fixture.posts, hasLength(1));
    expect(fixture.posts.single.accountSet, 2);
    expect(fixture.posts.single.toJson()['accountSet'], 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a seeded draft remembering Account 2 posts there, not to '
      'the primary account', (tester) async {
    final sets = _threeSets();
    final fixture = _Fixture(_sets(sets), _readiness(sets))
      ..seedDraft(accountSet: 2);
    addTearDown(fixture.dispose);
    await _mount(tester, fixture);
    await _openChannels(tester, fixture);
    expect(_key('uploader-account-set-selector-2'), findsOneWidget);
    await _postInstagram(tester);
    expect(fixture.posts.single.accountSet, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a draft saved before sets were remembered posts as before',
      (tester) async {
    final sets = _threeSets();
    final fixture = _Fixture(_sets(sets), _readiness(sets))..seedDraft();
    addTearDown(fixture.dispose);
    await _mount(tester, fixture);
    await _openChannels(tester, fixture);
    // No remembered set: the current choice, the primary account.
    expect(_key('uploader-account-set-selector-1'), findsOneWidget);
    expect(_key('uploader-account-set-unavailable'), findsNothing);
    await _postInstagram(tester);
    expect(fixture.posts.single.accountSet, 1);
    expect(tester.takeException(), isNull);
  });

  for (final gone in [
    (number: 3, why: 'beyond the plan'),
    (number: 4, why: 'removed'),
  ]) {
    testWidgets(
        'a remembered account ${gone.why} blocks sending until the member '
        'chooses again', (tester) async {
      final sets = _threeSets();
      final fixture = _Fixture(_sets(sets), _readiness(sets))
        ..seedDraft(accountSet: gone.number);
      addTearDown(fixture.dispose);
      await _mount(tester, fixture);
      await _openChannels(tester, fixture);

      final notice = _key('uploader-account-set-unavailable');
      expect(notice, findsOneWidget);
      expect(
          find.descendant(
              of: notice,
              matching: find.text(
                  'Account ${gone.number}, saved with this post, can no '
                  'longer be used to post. Choose the account to post to.')),
          findsOneWidget);
      // The primary account is not shown as the post's account.
      expect(_key('uploader-account-set-selector-1'), findsNothing);
      await _expectSendBlocked(tester, fixture);
      expect(find.text(accountSetInvalidEnglishMessage), findsWidgets);

      // Choosing on purpose clears the block, and the post goes there.
      await _tap(tester,
          find.descendant(of: notice, matching: find.byType(TextButton)));
      final sheet = _key('uploader-account-set-option-sheet');
      expect(sheet, findsOneWidget);
      // Locked sets are not offered.
      expect(_key('uploader-account-set-option-3'), findsNothing);
      await _tap(tester,
          find.descendant(of: sheet, matching: find.text('Shop A')));
      expect(notice, findsNothing);
      expect(_key('uploader-account-set-selector-1'), findsOneWidget);
      await _postInstagram(tester);
      expect(fixture.posts.single.accountSet, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'a remembered account without the post\'s channel keeps that account '
      'and blocks sending', (tester) async {
    final sets = _threeSets();
    // Account 2 has no YouTube; the primary account has.
    final fixture = _Fixture(_sets(sets), _readiness(sets))
      ..seedDraft(accountSet: 2, platforms: const {'YOUTUBE_SHORTS'});
    addTearDown(fixture.dispose);
    await _mount(tester, fixture);
    await _openChannels(tester, fixture);
    expect(_key('uploader-account-set-selector-2'), findsOneWidget);
    expect(find.text('Account 2 is not connected to YouTube Shorts'),
        findsOneWidget);
    await _expectSendBlocked(tester, fixture);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with account sets off, a draft posts without a set',
      (tester) async {
    // A plain list: the server keeps one set per member.
    final fixture = _Fixture([_tikTokA, _instagramA],
        [_ready(_tikTokA), _ready(_instagramA)])
      ..seedDraft(accountSet: 2);
    addTearDown(fixture.dispose);
    await _mount(tester, fixture);
    await _openChannels(tester, fixture);
    expect(_key('uploader-account-set-card'), findsNothing);
    expect(_key('uploader-account-set-unavailable'), findsNothing);
    await _postInstagram(tester);
    expect(fixture.posts.single.accountSet, isNull);
    expect(fixture.posts.single.toJson().containsKey('accountSet'), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with account sets off, a new draft stores no set',
      (tester) async {
    final fixture = _Fixture([_tikTokA, _instagramA],
        [_ready(_tikTokA), _ready(_instagramA)]);
    addTearDown(fixture.dispose);
    await _mount(tester, fixture);
    await _openChannels(tester, fixture);
    await _tap(tester, _key('uploader-platform-INSTAGRAM_REELS'));
    await tapVideoEnglishControl(tester, 'uploader-save-draft-button');
    expect(fixture.store.savedRequests.last.accountSet, isNull);
    expect(tester.takeException(), isNull);
  });
}
