import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'uploader_video_english_test.dart'
    show VideoEnglishFixture, videoEnglishOwner;

// Audit 2026-12-03 (finding 1): every part of a clip set posts to the
// account set the clip set was saved with, also when it is reopened or
// resumed after some parts were sent. Before, a resumed set sent its
// remaining parts through whatever set the composer showed, normally the
// primary one. A remembered set that can no longer post stops the set
// before anything is uploaded. While account sets are off nothing changes.

final _now = DateTime(2026, 12, 3, 10);
const _groupId = 'set-group';
const _sourceId = 'set-source';
const _partIds = ['set-part-0', 'set-part-1'];
const _platform = 'INSTAGRAM_REELS';
final _revA = 'a' * 64;
final _revB = 'b' * 64;
final _revC = 'c' * 64;

SocialConnectionResult _instagram(String id, String revision, String name) =>
    SocialConnectionResult(
      platform: _platform,
      connected: true,
      connectionId: id,
      connectionRevision: revision,
      displayName: name,
      externalAccountId: 'ext-$id',
      connectedAt: DateTime.utc(2026, 11, 1),
    );

final _instagramA = _instagram('ig1', _revA, '@insta_a');
final _instagramB = _instagram('ig2', _revB, '@insta_b');
final _instagramC = _instagram('ig3', _revC, '@insta_c');

SocialAccountSet _set(int number, SocialConnectionResult instagram,
        {String? name, bool locked = false, bool primary = false}) =>
    SocialAccountSet(
      setNumber: number,
      name: name,
      locked: locked,
      primary: primary,
      connections: [
        for (final platform in const [
          'TIKTOK',
          'YOUTUBE_SHORTS',
          _platform,
          'FACEBOOK_REELS'
        ])
          platform == _platform
              ? instagram
              : SocialConnectionResult(platform: platform, connected: false),
      ],
    );

/// "Shop A" (primary) and Account 2 can post; Account 3 is beyond the plan.
List<SocialAccountSet> _threeSets() => [
      _set(1, _instagramA, name: 'Shop A', primary: true),
      _set(2, _instagramB),
      _set(3, _instagramC, locked: true),
    ];

SocialPublishingConnectionReadiness _ready(SocialConnectionResult account) =>
    SocialPublishingConnectionReadiness(
        platform: account.platform,
        state: SocialPublishingState.ready,
        connectionId: account.connectionId,
        connectionRevision: account.connectionRevision);

const _dailyLimit = ApiException('Instagram daily limit',
    statusCode: 409,
    code: platformDailyLimitReachedCode,
    platformDailyLimit: PlatformDailyLimitDetails(
        platform: _platform, limit: 50, accountSet: 2));

class _Fixture extends VideoEnglishFixture {
  _Fixture({this.sets}) {
    initialDraftId = _sourceId;
    quota = const SubscriptionStatusResult(
      userId: videoEnglishOwner,
      plan: 'PRO',
      status: 'ACTIVE',
      monthlyPostLimit: 250,
      usedPostsThisMonth: 0,
      remainingPostsThisMonth: 250,
      availablePostUnits: 250,
      canSchedule: true,
      canUseAiCaptions: true,
      canUseAnalytics: false,
      phoneVerified: true,
      requiresPhoneVerification: false,
    );
  }

  /// Null: account sets are off and only the primary Instagram is listed.
  final List<SocialAccountSet>? sets;
  final postRequests = <CreatePostRequest>[];
  final uploadRequests = <CreateUploadRequest>[];
  final dailyChecks = <List<PlatformDailyLimitCheckPost>>[];
  bool refuseSecondByDailyLimit = false;

  /// The source and its two parts, with the clip set remembering
  /// [accountSet]. With [firstAccepted] the first part already reached
  /// PostDee and its draft is gone, as after a send that stopped halfway.
  Future<void> seed({int? accountSet, bool firstAccepted = false}) async {
    for (final id in [_sourceId, ..._partIds]) {
      final video = makeVideo('$id.mp4', duration: 10);
      await store.saveDraft(PublishDraftSaveRequest(
        id: id,
        createdAt: _now,
        updatedAt: _now,
        videoFile: File(video.path),
        videoName: video.name,
        videoSizeBytes: video.sizeBytes,
        videoWidth: video.width,
        videoHeight: video.height,
        caption: 'Caption for the set',
        aiGuidance: '',
        watermarkEnabled: false,
        platformApiValues: const {_platform},
        clipGroupId: _groupId,
        isClipGroupSource: id == _sourceId,
      ));
    }
    if (firstAccepted) store.drafts.remove(_partIds.first);
    await store.saveClipGroup(
        ClipGroupDraft(
          id: _groupId,
          ownerUserId: videoEnglishOwner,
          sourceDraftId: _sourceId,
          title: 'Account set clip',
          sharedCaption: 'Caption for the set',
          deliveryMode: ClipGroupDeliveryMode.immediate,
          accountSet: accountSet,
          items: [
            for (var i = 0; i < _partIds.length; i++)
              ClipGroupItem(
                draftId: _partIds[i],
                index: i,
                sourceStartSeconds: i * 10.0,
                sourceEndSeconds: (i + 1) * 10.0,
                platformApiValues: const {_platform},
                acceptedPostId:
                    firstAccepted && i == 0 ? 'accepted-${_partIds[0]}' : null,
              ),
          ],
          createdAt: _now,
          updatedAt: _now,
        ),
        expectedRevision: null);
  }

  @override
  UploaderScreen screen() {
    final sets = this.sets;
    final List<SocialConnectionResult> connections = sets == null
        ? [_instagramA]
        : SocialConnectionList(
            sets.firstWhere((s) => s.primary).connections,
            multiAccountEnabled: true,
            accountSetLimit: 2,
            accountSetMax: 3,
            accountSets: sets,
          );
    final List<SocialPublishingConnectionReadiness> readiness = sets == null
        ? [_ready(_instagramA)]
        : SocialPublishingReadinessList([
            _ready(_instagramA)
          ], accountSets: [
            for (final set in sets)
              SocialAccountSetReadiness(
                  setNumber: set.setNumber,
                  locked: set.locked,
                  connections: [
                    for (final c in set.connections)
                      if (c.connected) _ready(c)
                  ]),
          ]);
    return UploaderScreen(
      fullScreen: true,
      initialDraftId: initialDraftId,
      draftStore: store,
      enableRevenueCatBilling: false,
      now: () => _now,
      readVideoMetadata: (_) async =>
          const VideoDimensions(width: 1080, height: 1920, durationSeconds: 10),
      probePublishMedia: probeValidPublishMedia,
      loadSubscription: () async => quota,
      loadPostQuota: () async => quota,
      loadCaptionQuota: () async => const CaptionQuotaResult(
          plan: 'PRO',
          quota: RealClipCaptionQuota(
              limit: 120, usedThisMonth: 0, remainingThisMonth: 120)),
      loadSocialConnections: () async => connections,
      loadSocialPublishingReadiness: () async => readiness,
      checkPublishingReadiness: () async {},
      checkPlatformDailyLimits: (posts) async {
        dailyChecks.add(posts);
        return true;
      },
      createUpload: (request) async {
        uploadRequests.add(request);
        return UploadResult(
            id: 'upload-${uploadRequests.length}',
            videoS3Key: 'uploads/set-${uploadRequests.length}.mp4',
            storageProvider: 'mock');
      },
      uploadVideoFile: (_, __) async {},
      createPost: (request) async {
        postRequests.add(request);
        final draft = store.drafts.values.singleWhere(
            (draft) => draft.submissionRequestId == request.clientRequestId);
        if (refuseSecondByDailyLimit && draft.id == _partIds[1]) {
          throw _dailyLimit;
        }
        return QueuedPostResult(
            id: 'accepted-${draft.id}',
            videoS3Key: request.videoS3Key,
            platforms: request.platforms,
            status: 'QUEUED');
      },
      recoverPostSubmission: (_) async => null,
    );
  }

  @override
  Future<void> mount(WidgetTester tester, {bool settle = true}) async {
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
    await tester.binding.setSurfaceSize(const Size(430, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await super.mount(tester, settle: settle);
    await _settle(tester);
    expect(_key('uploader-step-caption'), findsOneWidget);
  }
}

Finder _key(String value) => find.byKey(ValueKey(value));

Future<void> _settle(WidgetTester tester) async {
  // Media fingerprinting uses real temporary files; let those OS futures run.
  for (var i = 0; i < 20; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await _settle(tester);
}

/// A set opens on its caption step; its channels step comes first in the
/// order and is reached from the header.
Future<void> _toChannels(WidgetTester tester) async {
  await _tap(tester, _key('uploader-progress-2'));
  expect(_key('uploader-step-platforms'), findsOneWidget);
}

/// From the channels step, Next walks the prepared clips and the caption
/// to review.
Future<void> _toReviewAndSend(WidgetTester tester) async {
  await _tap(tester, _key('uploader-wizard-next'));
  expect(_key('uploader-step-video'), findsOneWidget);
  await _tap(tester, _key('uploader-wizard-next'));
  expect(_key('uploader-step-caption'), findsOneWidget);
  await _tap(tester, _key('uploader-wizard-next'));
  expect(_key('uploader-step-review'), findsOneWidget);
  await _tap(tester, _key('publish-review-confirm'));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(AuthSession.authenticated(
        userId: videoEnglishOwner, idToken: 'group-account-set-test'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  });

  testWidgets(
      'a clip set sent to Account 2 sends its remaining part there after '
      'it is reopened', (tester) async {
    final fixture = _Fixture(sets: _threeSets())
      ..refuseSecondByDailyLimit = true;
    addTearDown(fixture.dispose);
    await fixture.seed();
    await fixture.mount(tester);
    await _toChannels(tester);
    await _tap(tester, _key('uploader-account-set-selector-1'));
    await _tap(
        tester,
        find.descendant(
            of: _key('uploader-account-set-option-sheet'),
            matching: find.text('Account 2')));
    expect(_key('uploader-account-set-selector-2'), findsOneWidget);
    await _toReviewAndSend(tester);
    // The clip set remembers the choice before anything is sent.
    expect(fixture.store.groups[_groupId]!.accountSet, 2);
    expect(fixture.postRequests.map((r) => r.accountSet), [2, 2]);
    expect(fixture.dailyChecks, isNotEmpty);
    for (final check in fixture.dailyChecks) {
      expect(check.map((p) => p.accountSet), everyElement(2));
    }
    final halfway = fixture.store.groups[_groupId]!;
    expect(halfway.items.first.isAccepted, isTrue);
    expect(halfway.items.last.isAccepted, isFalse);

    // Reopened later: the composer would start on the primary account, but
    // the saved clip set decides.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    fixture.refuseSecondByDailyLimit = false;
    await fixture.mount(tester);
    await _toChannels(tester);
    expect(_key('uploader-account-set-selector-2'), findsOneWidget);
    expect(_key('uploader-account-set-selector-1'), findsNothing);
    await _toReviewAndSend(tester);
    expect(fixture.postRequests, hasLength(3));
    expect(fixture.postRequests.last.accountSet, 2);
    expect(fixture.postRequests.last.toJson()['accountSet'], 2);
    for (final check in fixture.dailyChecks) {
      expect(check.map((p) => p.accountSet), everyElement(2));
    }
    expect(fixture.store.groups[_groupId]!.isComplete, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a clip set resumed after one accepted part sends the rest to its '
      'remembered set', (tester) async {
    final fixture = _Fixture(sets: _threeSets());
    addTearDown(fixture.dispose);
    await fixture.seed(accountSet: 2, firstAccepted: true);
    await fixture.mount(tester);
    await _toChannels(tester);
    await _toReviewAndSend(tester);
    expect(fixture.postRequests, hasLength(1));
    expect(fixture.postRequests.single.accountSet, 2);
    expect(fixture.store.groups[_groupId]!.accountSet, 2);
    expect(fixture.store.groups[_groupId]!.isComplete, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a partly sent clip set whose account is beyond the plan stops before '
      'anything is uploaded', (tester) async {
    final fixture = _Fixture(sets: _threeSets());
    addTearDown(fixture.dispose);
    await fixture.seed(accountSet: 3, firstAccepted: true);
    await fixture.mount(tester);
    await _toChannels(tester);
    const explanation = 'Account 3 can no longer be used to post. This clip '
        'set goes to that account as a whole, so check it in Connect '
        'channels before sending.';
    final notice = _key('uploader-account-set-unavailable');
    expect(notice, findsOneWidget);
    expect(find.descendant(of: notice, matching: find.text(explanation)),
        findsOneWidget);
    // The parts must follow the part already sent: no other account offered.
    expect(find.descendant(of: notice, matching: find.byType(TextButton)),
        findsNothing);

    await _toReviewAndSend(tester);
    // The send page explains why, naming the account.
    expect(find.text('Could not send post'), findsOneWidget);
    expect(fixture.uploadRequests, isEmpty);
    expect(fixture.postRequests, isEmpty);
    expect(find.textContaining('Account 3 can no longer be used to post'),
        findsWidgets);
    final group = fixture.store.groups[_groupId]!;
    expect(group.accountSet, 3);
    expect(group.items.last.isAccepted, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a clip set saved before sets were remembered resumes as before',
      (tester) async {
    final fixture = _Fixture(sets: _threeSets());
    addTearDown(fixture.dispose);
    await fixture.seed(firstAccepted: true);
    await fixture.mount(tester);
    await _toChannels(tester);
    expect(_key('uploader-account-set-unavailable'), findsNothing);
    await _toReviewAndSend(tester);
    // The composer's current choice: the primary account.
    expect(fixture.postRequests.single.accountSet, 1);
    expect(fixture.store.groups[_groupId]!.accountSet, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with account sets off, a clip set sends without a set',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await fixture.seed(accountSet: 2);
    await fixture.mount(tester);
    await _toChannels(tester);
    expect(_key('uploader-account-set-card'), findsNothing);
    await _toReviewAndSend(tester);
    expect(fixture.postRequests, hasLength(2));
    for (final request in fixture.postRequests) {
      expect(request.accountSet, isNull);
      expect(request.toJson().containsKey('accountSet'), isFalse);
    }
    expect(fixture.dailyChecks.single.map((p) => p.accountSet),
        [isNull, isNull]);
    expect(tester.takeException(), isNull);
  });
}
