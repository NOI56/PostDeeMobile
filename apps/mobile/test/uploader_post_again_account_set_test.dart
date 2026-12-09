import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart'
    show VideoEnglishFixture, tapVideoEnglishControl, videoEnglishOwner;

// Review 2026-12-10 (finding 1): "Post again to failed channels" posts to the
// account set ("Account N") of the earlier post, like a saved draft. Before,
// the composer opened on the primary set, so a retry of one shop's failed
// post reached another shop's channels. An earlier set that can no longer
// post blocks sending until the member chooses; it never falls back.

final _revA = 'a' * 64;
final _revB = 'b' * 64;
final _revC = 'c' * 64;
const _platforms = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS'
];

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

SocialPublishingConnectionReadiness _ready(SocialConnectionResult account) =>
    SocialPublishingConnectionReadiness(
        platform: account.platform,
        state: SocialPublishingState.connected,
        connectionId: account.connectionId,
        connectionRevision: account.connectionRevision);

final _instagramA = _account('INSTAGRAM_REELS', 'ig1', _revA, '@seafood_shop');
final _instagramB = _account('INSTAGRAM_REELS', 'ig2', _revB, '@veggie_shop');
final _instagramC = _account('INSTAGRAM_REELS', 'ig3', _revC, '@third_shop');

/// Account 1 is the seafood shop (primary), Account 2 the vegetable shop,
/// and Account 3 is beyond the plan.
final _sets = [
  _set(1, [_instagramA], name: 'Seafood shop', primary: true),
  _set(2, [_instagramB], name: 'Veggie shop'),
  _set(3, [_instagramC], locked: true),
];

class _Fixture extends VideoEnglishFixture {
  _Fixture(this.accountSet) {
    initialVideo = makeVideo('post-again.mp4');
  }

  final int accountSet;
  final posts = <CreatePostRequest>[];

  @override
  UploaderScreen screen() => UploaderScreen(
      fullScreen: true,
      draftStore: store,
      enableRevenueCatBilling: false,
      initialAccountSet: accountSet,
      initialAccountSetRequired: true,
      initialCaption: 'Fresh vegetables today',
      initialPlatformApiValues: const {'INSTAGRAM_REELS'},
      initialVideoPath: initialVideo!.path,
      initialVideoName: initialVideo!.name,
      initialVideoSizeBytes: initialVideo!.sizeBytes,
      initialVideoWidth: initialVideo!.width,
      initialVideoHeight: initialVideo!.height,
      initialVideoDurationSeconds: initialVideo!.durationSeconds,
      probePublishMedia: probeValidPublishMedia,
      loadSubscription: () async => quota,
      loadPostQuota: () async => quota,
      loadCaptionQuota: () async => const CaptionQuotaResult(
          plan: 'PRO',
          quota: RealClipCaptionQuota(
              limit: 120, usedThisMonth: 0, remainingThisMonth: 120)),
      loadSocialConnections: () async => SocialConnectionList(
            _sets.first.connections,
            multiAccountEnabled: true,
            accountSetLimit: 2,
            accountSetMax: 3,
            accountSets: _sets,
          ),
      loadSocialPublishingReadiness: () async => SocialPublishingReadinessList(
            [_ready(_instagramA)],
            accountSets: [
              for (final set in _sets)
                SocialAccountSetReadiness(
                    setNumber: set.setNumber,
                    locked: set.locked,
                    connections: [
                      for (final c in set.connections)
                        if (c.connected) _ready(c)
                    ]),
            ],
          ),
      checkPublishingReadiness: () async {},
      createUpload: (_) async => const UploadResult(
          id: 'upload',
          videoS3Key: 'uploads/post-again/video.mp4',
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
  await goToUploaderStep(tester, 2);
}

/// Confirms the Instagram settings and sends the post from the review.
Future<void> _postInstagram(WidgetTester tester) async {
  await _tap(tester, _key('uploader-platform-settings-INSTAGRAM_REELS'));
  await _tap(tester, _key('uploader-platform-settings-save'));
  await goToUploaderStep(tester, 3);
  await _tap(tester, _key('publish-review-confirm'));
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

  testWidgets('post again from the vegetable shop posts to its account',
      (tester) async {
    final fixture = _Fixture(2);
    addTearDown(fixture.dispose);
    await _mount(tester, fixture);

    expect(_key('uploader-account-set-selector-2'), findsOneWidget);
    expect(_key('uploader-account-set-unavailable'), findsNothing);
    expect(
        tester
            .widget<Text>(_key('uploader-platform-account-INSTAGRAM_REELS'))
            .data,
        '@veggie_shop');
    await _postInstagram(tester);
    expect(fixture.posts, hasLength(1));
    expect(fixture.posts.single.accountSet, 2);
    expect(fixture.posts.single.platforms, ['INSTAGRAM_REELS']);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'an earlier account beyond the plan blocks sending until the member '
      'chooses again', (tester) async {
    final fixture = _Fixture(3);
    addTearDown(fixture.dispose);
    await _mount(tester, fixture);

    final notice = _key('uploader-account-set-unavailable');
    expect(notice, findsOneWidget);
    expect(_key('uploader-account-set-selector-1'), findsNothing);
    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    expect(find.byKey(const ValueKey('uploader-step-review'),
            skipOffstage: false),
        findsNothing);
    expect(find.text(accountSetInvalidEnglishMessage), findsWidgets);
    expect(fixture.posts, isEmpty);

    await _tap(tester,
        find.descendant(of: notice, matching: find.byType(TextButton)));
    await _tap(
        tester,
        find.descendant(
            of: _key('uploader-account-set-option-sheet'),
            matching: find.text('Veggie shop')));
    expect(notice, findsNothing);
    expect(_key('uploader-account-set-selector-2'), findsOneWidget);
    await _postInstagram(tester);
    expect(fixture.posts.single.accountSet, 2);
    expect(tester.takeException(), isNull);
  });
}
