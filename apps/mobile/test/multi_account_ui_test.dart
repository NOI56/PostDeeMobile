import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/billing/paywall_screen.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart'
    show VideoEnglishFixture, videoEnglishOwner;

// Several social accounts per channel (2026-11-14): connections screen,
// composer account picker, post result text, plans benefit and copy.
final _revA = 'a' * 64;
final _revB = 'b' * 64;
final _revC = 'c' * 64;

SocialConnectionAccount _account(String id, String revision, String name,
        {bool locked = false}) =>
    SocialConnectionAccount(
        connectionId: id,
        connectionRevision: revision,
        displayName: name,
        externalAccountId: 'ext-$id',
        locked: locked);

SocialConnectionResult _platform(
  String platform,
  List<SocialConnectionAccount> accounts, {
  bool canAdd = false,
  int limit = 1,
}) =>
    SocialConnectionResult(
      platform: platform,
      connected: true,
      connectionId: accounts.first.connectionId,
      connectionRevision: accounts.first.connectionRevision,
      displayName: accounts.first.displayName,
      externalAccountId: accounts.first.externalAccountId,
      accounts: accounts,
      canAddAccount: canAdd,
      accountLimit: limit,
      multiAccountEnabled: true,
    );

class _ConnectionsApi extends PostDeeApiClient {
  _ConnectionsApi(this.connections);

  List<SocialConnectionResult> connections;
  List<SocialConnectionResult>? afterSetActive;
  Object? connectError;
  final activeCalls = <(String, List<String>)>[];
  final disconnectCalls = <(String, String?)>[];
  int connectCalls = 0;
  final reconnectIds = <String?>[];
  Object? attemptRefreshError;
  int listCalls = 0;

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async {
    listCalls++;
    return connections;
  }

  @override
  Future<SocialConnectionsRefreshResult> refreshSocialConnectionsWithAttempt(
      {required String nonce}) async {
    if (attemptRefreshError != null) throw attemptRefreshError!;
    return SocialConnectionsRefreshResult(
        connections: connections, connectAttemptConsumed: true);
  }

  @override
  Future<List<SocialConnectionResult>> refreshSocialConnections() async =>
      connections;

  @override
  Future<List<SocialConnectionResult>> setActiveSocialAccounts(
      String platform, List<String> connectionIds) async {
    activeCalls.add((platform, connectionIds));
    connections = afterSetActive ?? connections;
    return connections;
  }

  @override
  Future<void> disconnectSocialConnection(String platform,
      {String? connectionId}) async {
    disconnectCalls.add((platform, connectionId));
  }

  @override
  Future<SocialConnectLinkResult> createSocialConnectionLink(String platform,
      {String? returnTarget, String? reconnectConnectionId}) async {
    connectCalls++;
    reconnectIds.add(reconnectConnectionId);
    if (connectError != null) throw connectError!;
    return SocialConnectLinkResult(
        connectUrl: 'https://www.tiktok.com/v2/auth/authorize',
        nonce: 'abcdefghijklmnopqrstuvwxyz0123456789_-ABCDE',
        expiresAt: DateTime.now().add(const Duration(minutes: 10)));
  }
}

Widget _localized(Widget home, {Locale locale = const Locale('th')}) {
  AppTheme.applyThemeMode(ThemeMode.light);
  return MaterialApp(
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: AppTheme.light,
    home: home,
  );
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey(key));

class _ComposerFixture extends VideoEnglishFixture {
  _ComposerFixture(this.connections, this.readiness) {
    initialVideo = makeVideo('multi-account.mp4');
  }

  final List<SocialConnectionResult> connections;
  final List<SocialPublishingConnectionReadiness> readiness;
  final posts = <CreatePostRequest>[];
  final primaryTikTokReads = <String>[];
  final accountTikTokReads = <String>[];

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
  UploaderScreen screen() => UploaderScreen(
      fullScreen: true,
      draftStore: store,
      enableRevenueCatBilling: false,
      initialVideoPath: initialVideo!.path,
      initialVideoName: initialVideo!.name,
      initialVideoSizeBytes: initialVideo!.sizeBytes,
      initialVideoWidth: initialVideo!.width,
      initialVideoHeight: initialVideo!.height,
      initialVideoDurationSeconds: initialVideo!.durationSeconds,
      probePublishMedia: probeValidPublishMedia,
      loadTemplates: () async => const [],
      loadSubscription: () async => quota,
      loadPostQuota: () async => quota,
      loadCaptionQuota: () async => const CaptionQuotaResult(
          plan: 'PRO',
          quota: RealClipCaptionQuota(
              limit: 120, usedThisMonth: 0, remainingThisMonth: 120)),
      loadSocialConnections: () async => connections,
      loadSocialPublishingReadiness: () async => readiness,
      loadTikTokDurationOptions: () async {
        primaryTikTokReads.add('tt1');
        return _tikTokOptions('tt1', _revA);
      },
      loadTikTokAccountOptions: (id) async {
        accountTikTokReads.add(id);
        return _tikTokOptions(id, id == 'tt2' ? _revB : _revA);
      },
      checkPublishingReadiness: () async {},
      createUpload: (_) async => const UploadResult(
          id: 'upload',
          videoS3Key: 'uploads/multi-account/video.mp4',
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

final _instagramTwo = _platform('INSTAGRAM_REELS', [
  _account('ig1', _revA, '@insta_a'),
  _account('ig2', _revB, '@insta_b'),
], limit: 2);

final _instagramReadiness = SocialPublishingConnectionReadiness(
  platform: 'INSTAGRAM_REELS',
  state: SocialPublishingState.connected,
  connectionId: 'ig1',
  connectionRevision: _revA,
  accounts: [
    SocialPublishingAccountReadiness(
        connectionId: 'ig1',
        connectionRevision: _revA,
        state: SocialPublishingState.connected),
    SocialPublishingAccountReadiness(
        connectionId: 'ig2',
        connectionRevision: _revB,
        state: SocialPublishingState.connected),
  ],
);

final _youtubeOne = _platform('YOUTUBE_SHORTS', [
  _account('yt1', _revC, 'My channel'),
]);

Future<void> _openChannels(WidgetTester tester, _ComposerFixture fixture) async {
  addTearDown(fixture.dispose);
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  await fixture.mount(tester);
  await goToUploaderStep(tester, 1);
  await tester.enterText(_key('uploader-caption-field'), 'caption');
  await goToUploaderStep(tester, 2);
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

  group('connections screen', () {
    testWidgets('lists every account with a locked badge and swaps it in',
        (tester) async {
      final api = _ConnectionsApi([
        _platform('TIKTOK', [
          _account('c1', _revA, '@shop_a'),
          _account('c2', _revB, '@shop_b', locked: true),
        ]),
      ]);
      api.afterSetActive = [
        _platform('TIKTOK', [
          _account('c2', _revB, '@shop_b'),
          _account('c1', _revA, '@shop_a', locked: true),
        ]),
      ];
      await tester.pumpWidget(_localized(ConnectionsScreen(
          apiClient: api, launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();

      expect(find.text('@shop_a'), findsOneWidget);
      expect(find.text('@shop_b'), findsOneWidget);
      expect(_key('profile-platform-account-locked-c2'), findsOneWidget);
      expect(_key('profile-platform-account-locked-c1'), findsNothing);
      expect(find.text('เกินแพ็กเกจ'), findsOneWidget);
      expect(
          find.text(
              'บัญชีนี้เกินแพ็กเกจ จึงยังโพสต์ไม่ได้ อัปเกรดแพ็กเกจ หรือเลือกใช้บัญชีนี้แทนบัญชีอื่น'),
          findsOneWidget);
      expect(_key('profile-platform-use-account-c2'), findsOneWidget);
      expect(_key('profile-platform-use-account-c1'), findsNothing);
      // The plan is full, so there is no add button.
      expect(_key('profile-platform-add-account-TIKTOK'), findsNothing);

      // A one-account plan swaps straight away.
      await _tap(tester, _key('profile-platform-use-account-c2'));
      expect(api.activeCalls.single.$1, 'TIKTOK');
      expect(api.activeCalls.single.$2, ['c2']);
      expect(find.text('ตอนนี้ @shop_b โพสต์ได้แล้ว'), findsOneWidget);
      expect(_key('profile-platform-account-locked-c1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a larger plan asks which active account to swap out',
        (tester) async {
      final api = _ConnectionsApi([
        _platform('TIKTOK', [
          _account('c1', _revA, '@shop_a'),
          _account('c2', _revB, '@shop_b'),
          _account('c3', _revC, '@shop_c', locked: true),
        ], limit: 2),
      ]);
      await tester.pumpWidget(_localized(ConnectionsScreen(
          apiClient: api, launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();

      await _tap(tester, _key('profile-platform-use-account-c3'));
      expect(find.text('เลือกบัญชีที่จะสลับออก'), findsOneWidget);
      expect(_key('profile-platform-swap-option-c1'), findsOneWidget);
      expect(_key('profile-platform-swap-option-c2'), findsOneWidget);
      expect(_key('profile-platform-swap-option-c3'), findsNothing);
      await _tap(tester, _key('profile-platform-swap-option-c1'));
      expect(api.activeCalls.single.$1, 'TIKTOK');
      expect(api.activeCalls.single.$2, ['c2', 'c3']);
    });

    testWidgets('closing the swap sheet changes nothing', (tester) async {
      final api = _ConnectionsApi([
        _platform('TIKTOK', [
          _account('c1', _revA, '@shop_a'),
          _account('c2', _revB, '@shop_b'),
          _account('c3', _revC, '@shop_c', locked: true),
        ], limit: 2),
      ]);
      await tester.pumpWidget(_localized(ConnectionsScreen(
          apiClient: api, launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      await _tap(tester, _key('profile-platform-use-account-c3'));
      await _tap(tester, _key('profile-platform-swap-close'));
      expect(api.activeCalls, isEmpty);
      expect(_key('profile-platform-use-account-c3'), findsOneWidget);
    });

    testWidgets('each account disconnects on its own', (tester) async {
      final api = _ConnectionsApi([
        _platform('TIKTOK', [
          _account('c1', _revA, '@shop_a'),
          _account('c2', _revB, '@shop_b'),
        ], limit: 2),
      ]);
      await tester.pumpWidget(_localized(ConnectionsScreen(
          apiClient: api, launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      await _tap(tester, _key('profile-platform-disconnect-TIKTOK-c2'));
      expect(find.textContaining('@shop_b'), findsWidgets);
      await _tap(tester, _key('disconnect-confirm'));
      expect(api.disconnectCalls, [('TIKTOK', 'c2')]);
    });

    testWidgets('one account keeps the original row and request',
        (tester) async {
      final api = _ConnectionsApi([
        _platform('TIKTOK', [_account('c1', _revA, '@shop_a')]),
      ]);
      await tester.pumpWidget(_localized(ConnectionsScreen(
          apiClient: api, launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      expect(_key('profile-platform-add-account-TIKTOK'), findsNothing);
      expect(_key('profile-platform-account-TIKTOK-c1'), findsNothing);
      await _tap(tester, _key('profile-platform-disconnect-TIKTOK'));
      await _tap(tester, _key('disconnect-confirm'));
      expect(api.disconnectCalls, [('TIKTOK', null)]);
    });

    testWidgets(
        'add another account shows only when allowed and explains the limit',
        (tester) async {
      final api = _ConnectionsApi([
        _platform('TIKTOK', [_account('c1', _revA, '@shop_a')],
            canAdd: true, limit: 2),
      ])
        ..connectError = const ApiException('limit',
            statusCode: 409,
            code: 'SOCIAL_ACCOUNT_LIMIT_REACHED',
            accountLimit: 2);
      var plansOpened = 0;
      await tester.pumpWidget(_localized(ConnectionsScreen(
          apiClient: api,
          launchConnectUrl: (_) async => true,
          openPlans: (_) async => plansOpened++)));
      await tester.pumpAndSettle();

      expect(find.text('เพิ่มบัญชีอื่น'), findsOneWidget);
      await _tap(tester, _key('profile-platform-add-account-TIKTOK'));
      expect(api.connectCalls, 1);
      expect(
          find.text(
              'แพ็กเกจของคุณเชื่อมได้ช่องทางละ 2 บัญชี อัปเกรดหรือตัดการเชื่อมต่อบัญชีเดิมก่อน'),
          findsOneWidget);
      await tester.tap(find.text('ดูแพ็กเกจ'));
      await tester.pumpAndSettle();
      expect(plansOpened, 1);
    });

    testWidgets('reconnect names the saved account; adding does not',
        (tester) async {
      final api = _ConnectionsApi([
        _platform('TIKTOK', [
          _account('c1', _revA, '@shop_a'),
          _account('c2', _revB, '@shop_b'),
        ], limit: 2),
        _platform('YOUTUBE_SHORTS', [_account('y1', _revC, 'Channel')],
            canAdd: true, limit: 2),
      ]);
      await tester.pumpWidget(_localized(ConnectionsScreen(
          apiClient: api, launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      await _tap(tester, _key('profile-platform-reconnect-c2'));
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      await _tap(tester, _key('profile-platform-add-account-YOUTUBE_SHORTS'));
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      await _tap(tester, _key('profile-platform-reconnect-y1'));
      expect(api.reconnectIds, ['c2', null, 'y1']);
    });

    testWidgets('a reconnect that lands on a new account over the limit',
        (tester) async {
      final api = _ConnectionsApi([
        _platform('TIKTOK', [
          _account('c1', _revA, '@shop_a'),
          _account('c2', _revB, '@shop_b'),
        ], limit: 2),
      ])
        ..attemptRefreshError = const ApiException('limit',
            statusCode: 409,
            code: 'SOCIAL_ACCOUNT_LIMIT_REACHED',
            accountLimit: 2);
      await tester.pumpWidget(_localized(ConnectionsScreen(
          apiClient: api, launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      await _tap(tester, _key('profile-platform-reconnect-c1'));
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      final reads = api.listCalls;
      await _tap(tester, _key('profile-platforms-refresh'));
      for (var i = 0; i < 20; i++) {
        if (find
            .text(
                'แพ็กเกจของคุณเชื่อมได้ช่องทางละ 2 บัญชี อัปเกรดหรือตัดการเชื่อมต่อบัญชีเดิมก่อน')
            .evaluate()
            .isNotEmpty) {
          break;
        }
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(
          find.text(
              'แพ็กเกจของคุณเชื่อมได้ช่องทางละ 2 บัญชี อัปเกรดหรือตัดการเชื่อมต่อบัญชีเดิมก่อน'),
          findsOneWidget);
      expect(api.listCalls, reads + 1);
      // The list is still shown; the attempt was dropped, so a second refresh
      // does not reuse the nonce.
      expect(find.text('@shop_a'), findsOneWidget);
      api.attemptRefreshError = StateError('nonce must not be reused');
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      await _tap(tester, _key('profile-platforms-refresh'));
      expect(find.text('@shop_a'), findsOneWidget);
    });

    testWidgets('English copy for accounts', (tester) async {
      final api = _ConnectionsApi([
        _platform('TIKTOK', [
          _account('c1', _revA, '@shop_a'),
          const SocialConnectionAccount(connectionId: 'c2', locked: true),
        ], canAdd: false),
      ]);
      await tester.pumpWidget(_localized(
          ConnectionsScreen(apiClient: api, launchConnectUrl: (_) async => true),
          locale: const Locale('en')));
      await tester.pumpAndSettle();
      expect(find.text('Over your plan'), findsOneWidget);
      expect(find.text('Use this account'), findsOneWidget);
      expect(find.text('Unnamed account'), findsOneWidget);
    });
  });

  group('composer account picker', () {
    testWidgets('shows only for a channel with several usable accounts',
        (tester) async {
      final fixture = _ComposerFixture([
        _instagramTwo,
        _youtubeOne,
        _platform('FACEBOOK_REELS', [
          _account('fb1', _revA, 'Page A'),
          _account('fb2', _revB, 'Page B', locked: true),
        ], limit: 1),
      ], [
        _instagramReadiness,
        SocialPublishingConnectionReadiness(
            platform: 'YOUTUBE_SHORTS',
            state: SocialPublishingState.connected,
            connectionId: 'yt1',
            connectionRevision: _revC),
        SocialPublishingConnectionReadiness(
            platform: 'FACEBOOK_REELS',
            state: SocialPublishingState.connected,
            connectionId: 'fb1',
            connectionRevision: _revA),
      ]);
      await _openChannels(tester, fixture);
      for (final platform in ['INSTAGRAM_REELS', 'YOUTUBE_SHORTS', 'FACEBOOK_REELS']) {
        await _tap(tester, _key('uploader-platform-$platform'));
      }
      expect(_key('uploader-platform-account-picker-INSTAGRAM_REELS'),
          findsOneWidget);
      expect(_key('uploader-platform-account-picker-YOUTUBE_SHORTS'),
          findsNothing);
      // The second Facebook Page is locked, so there is nothing to pick.
      expect(_key('uploader-platform-account-picker-FACEBOOK_REELS'),
          findsNothing);
      expect(
          tester
              .widget<Text>(
                  _key('uploader-platform-account-picker-name-INSTAGRAM_REELS'))
              .data,
          '@insta_a');
      expect(tester.takeException(), isNull);
    });

    testWidgets('the chosen account is shown and sent with the post',
        (tester) async {
      final fixture = _ComposerFixture([_instagramTwo], [_instagramReadiness]);
      await _openChannels(tester, fixture);
      await _tap(tester, _key('uploader-platform-INSTAGRAM_REELS'));
      await _tap(
          tester, _key('uploader-platform-account-picker-INSTAGRAM_REELS'));
      expect(find.text('Post to which account'), findsWidgets);
      expect(find.text('Each post goes to one account per channel.'),
          findsOneWidget);
      await _tap(tester,
          _key('uploader-account-choice-INSTAGRAM_REELS-option-ig2'));
      expect(
          tester
              .widget<Text>(
                  _key('uploader-platform-account-picker-name-INSTAGRAM_REELS'))
              .data,
          '@insta_b');
      expect(
          tester
              .widget<Text>(_key('uploader-platform-account-INSTAGRAM_REELS'))
              .data,
          '@insta_b');

      await _tap(tester, _key('uploader-platform-settings-INSTAGRAM_REELS'));
      await _tap(tester, _key('uploader-platform-settings-save'));
      await goToUploaderStep(tester, 3);
      await _tap(tester, _key('publish-review-confirm'));
      expect(fixture.posts, hasLength(1));
      expect(fixture.posts.single.platformAccounts,
          {'INSTAGRAM_REELS': 'ig2'});
      expect(tester.takeException(), isNull);
    });

    testWidgets('TikTok options are read again for the chosen account',
        (tester) async {
      final tikTok = SocialConnectionResult(
        platform: 'TIKTOK',
        connected: true,
        connectionId: 'tt1',
        connectionRevision: _revA,
        displayName: '@tt_a',
        directPostEnabled: true,
        accounts: [
          _account('tt1', _revA, '@tt_a'),
          _account('tt2', _revB, '@tt_b'),
        ],
        accountLimit: 2,
        multiAccountEnabled: true,
      );
      final fixture = _ComposerFixture([tikTok], [
        SocialPublishingConnectionReadiness(
          platform: 'TIKTOK',
          state: SocialPublishingState.connected,
          connectionId: 'tt1',
          connectionRevision: _revA,
          accounts: [
            SocialPublishingAccountReadiness(
                connectionId: 'tt1',
                connectionRevision: _revA,
                state: SocialPublishingState.connected),
            SocialPublishingAccountReadiness(
                connectionId: 'tt2',
                connectionRevision: _revB,
                state: SocialPublishingState.connected),
          ],
        ),
      ]);
      await _openChannels(tester, fixture);
      expect(fixture.primaryTikTokReads, isNotEmpty);
      expect(fixture.accountTikTokReads, isEmpty);
      await _tap(tester, _key('uploader-platform-TIKTOK'));
      await _tap(tester, _key('uploader-platform-account-picker-TIKTOK'));
      await _tap(tester, _key('uploader-account-choice-TIKTOK-option-tt2'));
      expect(fixture.accountTikTokReads, ['tt2']);
      // Choosing the primary again goes back to the primary request.
      final primaryReads = fixture.primaryTikTokReads.length;
      await _tap(tester, _key('uploader-platform-account-picker-TIKTOK'));
      await _tap(tester, _key('uploader-account-choice-TIKTOK-option-tt1'));
      expect(fixture.primaryTikTokReads.length, primaryReads + 1);
      expect(fixture.accountTikTokReads, ['tt2']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a channel with one account keeps the original request',
        (tester) async {
      final fixture = _ComposerFixture([
        _platform('INSTAGRAM_REELS', [_account('ig1', _revA, '@insta_a')]),
      ], [
        SocialPublishingConnectionReadiness(
            platform: 'INSTAGRAM_REELS',
            state: SocialPublishingState.connected,
            connectionId: 'ig1',
            connectionRevision: _revA),
      ]);
      await _openChannels(tester, fixture);
      await _tap(tester, _key('uploader-platform-INSTAGRAM_REELS'));
      expect(_key('uploader-platform-account-picker-INSTAGRAM_REELS'),
          findsNothing);
      await _tap(tester, _key('uploader-platform-settings-INSTAGRAM_REELS'));
      await _tap(tester, _key('uploader-platform-settings-save'));
      await goToUploaderStep(tester, 3);
      await _tap(tester, _key('publish-review-confirm'));
      expect(fixture.posts.single.platformAccounts, isEmpty);
      expect(fixture.posts.single.toJson().containsKey('platformAccounts'),
          isFalse);
    });
  });

  group('post results', () {
    testWidgets('a locked account failure is explained with the account name',
        (tester) async {
      await tester.pumpWidget(_localized(PostDetailScreen(
        refreshOnOpen: false,
        post: PostSummaryResult(
          id: 'post-locked',
          caption: 'caption',
          videoS3Key: 'uploads/clip.mp4',
          platforms: const ['TIKTOK'],
          status: 'FAILED',
          createdAt: DateTime(2026, 11, 1, 10),
          scheduledAt: DateTime(2026, 11, 20, 9),
          platformAccountNames: const {'TIKTOK': '@shop_b'},
          platformResults: const [
            PostPlatformResult(
                postId: 'post-locked',
                platform: 'TIKTOK',
                status: 'FAILED',
                errorMessage: 'SOCIAL_ACCOUNT_LOCKED'),
          ],
        ),
      )));
      await tester.pumpAndSettle();
      expect(
          find.text(
              'สาเหตุ: ยังไม่ได้ส่ง: บัญชีนี้เกินแพ็กเกจ อัปเกรดหรือเลือกเป็นบัญชีที่ใช้งาน แล้วโพสต์อีกครั้ง'),
          findsOneWidget);
      expect(find.textContaining('SOCIAL_ACCOUNT_LOCKED'), findsNothing);
      expect(
          tester.widget<Text>(_key('post-detail-account-TIKTOK')).data,
          '@shop_b');
    });
  });

  group('plans screen', () {
    Future<void> show(WidgetTester tester, Map<String, int>? byPlan) async {
      tester.view.physicalSize = const Size(393, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_localized(PaywallScreen(
          service:
              StoreSubscriptionService(gateway: _Store(), useRevenueCat: false),
          loadSubscription: () async => SubscriptionStatusResult(
              userId: videoEnglishOwner,
              plan: 'BASIC',
              status: 'ACTIVE',
              canSchedule: false,
              canUseAiCaptions: false,
              canUseAnalytics: false,
              socialAccountsPerPlatformByPlan: byPlan))));
      await tester.pumpAndSettle();
    }

    testWidgets('lists accounts per channel only when the server sends them',
        (tester) async {
      await show(tester, const {'BASIC': 1, 'STARTER': 1, 'PRO': 2, 'BUSINESS': 3});
      expect(find.text('เชื่อมได้ช่องทางละ 1 บัญชี'), findsNWidgets(2));
      expect(find.text('เชื่อมได้สูงสุดช่องทางละ 2 บัญชี'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await show(tester, null);
      expect(find.textContaining('ช่องทางละ'), findsNothing);
    });
  });

  group('copy', () {
    const phrases = <(String, String)>[
      ('เพิ่มบัญชีอื่น', 'Add another account'),
      ('เกินแพ็กเกจ', 'Over your plan'),
      (
        'บัญชีนี้เกินแพ็กเกจ จึงยังโพสต์ไม่ได้ อัปเกรดแพ็กเกจ หรือเลือกใช้บัญชีนี้แทนบัญชีอื่น',
        "This account is over your plan. It can't post until you upgrade or choose it instead of another account."
      ),
      ('ใช้บัญชีนี้', 'Use this account'),
      ('เลือกบัญชีที่จะสลับออก', 'Choose which account to swap out'),
      (
        'บัญชีที่สลับออกยังเชื่อมอยู่ แต่จะโพสต์ไม่ได้จนกว่าจะเลือกกลับมาใช้',
        'The swapped-out account stays connected but cannot post until you choose it again.'
      ),
      (
        'แพ็กเกจของคุณเชื่อมได้ช่องทางละ 3 บัญชี อัปเกรดหรือตัดการเชื่อมต่อบัญชีเดิมก่อน',
        'Your plan connects up to 3 accounts per channel. Upgrade or disconnect one first.'
      ),
      ('ดูแพ็กเกจ', 'See plans'),
      ('ตอนนี้ @shop โพสต์ได้แล้ว', '@shop can post now.'),
      (
        'เปลี่ยนบัญชีไม่สำเร็จ ลองใหม่อีกครั้ง',
        'Could not change the account. Please try again.'
      ),
      ('บัญชีที่ไม่มีชื่อ', 'Unnamed account'),
      ('โพสต์ลงบัญชีไหน', 'Post to which account'),
      (
        'โพสต์หนึ่งลงได้ช่องทางละ 1 บัญชี',
        'Each post goes to one account per channel.'
      ),
      (
        'บัญชีนี้เกินแพ็กเกจ เลือกบัญชีอื่นหรืออัปเกรดแพ็กเกจ',
        'This account is over your plan. Choose another account or upgrade.'
      ),
      (
        'บัญชีที่เลือกเกินแพ็กเกจ จึงยังโพสต์ไม่ได้ เลือกบัญชีอื่นหรืออัปเกรดแพ็กเกจ',
        'The chosen account is over your plan, so it cannot post. Choose another account or upgrade.'
      ),
      (
        'บัญชีที่เลือกเปลี่ยนไปแล้ว กรุณารีเฟรชช่องทางแล้วเลือกบัญชีใหม่',
        'The chosen account has changed. Refresh your channels and choose the account again.'
      ),
      (
        'ยังไม่ได้ส่ง: บัญชีนี้เกินแพ็กเกจ อัปเกรดหรือเลือกเป็นบัญชีที่ใช้งาน แล้วโพสต์อีกครั้ง',
        'Not sent: this account is over your plan. Upgrade or choose it as an active account, then post again.'
      ),
      ('เชื่อมได้ช่องทางละ 1 บัญชี', 'Connect 1 account per channel'),
      (
        'เชื่อมได้สูงสุดช่องทางละ 4 บัญชี',
        'Connect up to 4 accounts per channel'
      ),
    ];

    test('every new phrase exists in Thai, English, Vietnamese and Filipino',
        () {
      for (final (thai, english) in phrases) {
        expect(postDeeTextForLocale('th', thai, english), thai);
        expect(postDeeTextForLocale('en', thai, english), english);
        for (final code in ['vi', 'tl', 'fil']) {
          final translated = postDeeTextForLocale(code, thai, english);
          expect(translated, isNot(english), reason: '$code: $english');
          expect(translated, isNotEmpty);
        }
      }
      // Numbers and account names are kept verbatim.
      expect(
          postDeeTextForLocale('vi', '',
              'Your plan connects up to 3 accounts per channel. Upgrade or disconnect one first.'),
          contains('3'));
      expect(postDeeTextForLocale('tl', '', '@shop can post now.'),
          contains('@shop'));
    });
  });
}

class _Store implements StoreBillingGateway {
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> ids) async => [];
  @override
  Future<StorePurchasePayload> buySubscription(String id) async =>
      throw StateError('Unexpected purchase');
  @override
  Future<StorePurchasePayload> restoreSubscription(String id) async =>
      throw StateError('Unexpected restore');
}
