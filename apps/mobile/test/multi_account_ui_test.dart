import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/billing/paywall_screen.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/connect_guide.dart';
import 'support/line_break_expectations.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart'
    show VideoEnglishFixture, videoEnglishOwner;

// Numbered account sets (2026-11-14): the connections screen's set tabs,
// rename and swap, the composer's set picker, post result text, the plans
// benefit and copy.
final _revA = 'a' * 64;
final _revB = 'b' * 64;
final _revC = 'c' * 64;

const _platforms = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS'
];

SocialConnectionResult _account(String platform, String id, String revision,
        String name) =>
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

/// All four channels of one set; [accounts] fills the connected ones.
List<SocialConnectionResult> _channels(List<SocialConnectionResult> accounts) => [
      for (final platform in _platforms)
        accounts.where((a) => a.platform == platform).firstOrNull ??
            SocialConnectionResult(platform: platform, connected: false),
    ];

SocialAccountSet _set(int number, List<SocialConnectionResult> accounts,
        {String? name, bool locked = false, bool primary = false}) =>
    SocialAccountSet(
        setNumber: number,
        name: name,
        locked: locked,
        primary: primary,
        connections: _channels(accounts));

SocialConnectionList _sets(List<SocialAccountSet> sets, {int limit = 2}) =>
    SocialConnectionList(
      (sets.where((s) => s.primary).firstOrNull ?? sets.first).connections,
      multiAccountEnabled: true,
      accountSetLimit: limit,
      accountSetMax: 3,
      accountSets: sets,
    );

final _shopA = _account('TIKTOK', 'c1', _revA, '@shop_a');
final _shopB = _account('TIKTOK', 'c2', _revB, '@shop_b');
final _shopC = _account('TIKTOK', 'c3', _revC, '@shop_c');

class _ConnectionsApi extends PostDeeApiClient {
  _ConnectionsApi(this.connections);

  List<SocialConnectionResult> connections;
  List<SocialConnectionResult>? afterChange;
  Object? connectError;
  Map<String, int>? setsByPlan;
  final activeCalls = <List<int>>[];
  final renameCalls = <(int, String?)>[];
  final disconnectCalls = <(String, String?)>[];
  final connectSets = <int?>[];

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async =>
      connections;

  @override
  Future<List<SocialConnectionResult>> refreshSocialConnections() async =>
      connections;

  @override
  Future<SocialConnectionsRefreshResult> refreshSocialConnectionsWithAttempt(
          {required String nonce}) async =>
      SocialConnectionsRefreshResult(
          connections: connections, connectAttemptConsumed: true);

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async {
    final byPlan = setsByPlan;
    if (byPlan == null) throw const ApiException('offline');
    return SubscriptionStatusResult(
        userId: videoEnglishOwner,
        plan: 'PRO',
        status: 'ACTIVE',
        canSchedule: true,
        canUseAiCaptions: true,
        canUseAnalytics: false,
        socialAccountSets: 2,
        socialAccountSetsByPlan: byPlan);
  }

  @override
  Future<List<SocialConnectionResult>> setActiveSocialAccountSets(
      List<int> setNumbers) async {
    activeCalls.add(setNumbers);
    connections = afterChange ?? connections;
    return connections;
  }

  @override
  Future<List<SocialConnectionResult>> renameSocialAccountSet(
      int setNumber, String? name) async {
    renameCalls.add((setNumber, name));
    connections = afterChange ?? connections;
    return connections;
  }

  @override
  Future<void> disconnectSocialConnection(String platform,
      {String? connectionId}) async {
    disconnectCalls.add((platform, connectionId));
  }

  @override
  Future<SocialConnectLinkResult> createSocialConnectionLink(String platform,
      {String? returnTarget, int? setNumber}) async {
    connectSets.add(setNumber);
    if (connectError != null) throw connectError!;
    return SocialConnectLinkResult(
        connectUrl: 'https://accounts.google.com/o/oauth2/auth',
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

/// Taps a channel's Connect or Reconnect button and continues past the guide
/// that opens first, then settles like [_tap].
Future<void> _tapConnect(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await continueConnectGuide(tester);
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _showConnections(WidgetTester tester, _ConnectionsApi api,
    {Locale locale = const Locale('th'),
    ConnectionsPlansOpener? openPlans}) async {
  tester.view.physicalSize = const Size(393, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_localized(
      ConnectionsScreen(
          apiClient: api,
          launchConnectUrl: (_) async => true,
          openPlans: openPlans),
      locale: locale));
  await tester.pumpAndSettle();
}

/// Lets any showing snackbar go so the next tap lands.
Future<void> _clearSnackBar(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 10));
  await tester.pumpAndSettle();
}

class _ComposerFixture extends VideoEnglishFixture {
  _ComposerFixture(this.connections, this.readiness) {
    initialVideo = makeVideo('account-sets.mp4');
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
      loadSubscription: () async => quota,
      loadPostQuota: () async => quota,
      loadCaptionQuota: () async => const CaptionQuotaResult(
          plan: 'PRO',
          quota: RealClipCaptionQuota(
              limit: 120, usedThisMonth: 0, remainingThisMonth: 120)),
      loadSocialConnections: () async => connections,
      loadSocialPublishingReadiness: () async => readiness,
      loadTikTokDurationOptions: () async {
        primaryTikTokReads.add('c1');
        return _tikTokOptions('c1', _revA);
      },
      loadTikTokAccountOptions: (id) async {
        accountTikTokReads.add(id);
        return _tikTokOptions(id, id == 'c2' ? _revB : _revC);
      },
      checkPublishingReadiness: () async {},
      createUpload: (_) async => const UploadResult(
          id: 'upload',
          videoS3Key: 'uploads/account-sets/video.mp4',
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

final _instagramA = _account('INSTAGRAM_REELS', 'ig1', _revA, '@insta_a');
final _instagramB = _account('INSTAGRAM_REELS', 'ig2', _revB, '@insta_b');
final _youtubeA = _account('YOUTUBE_SHORTS', 'yt1', _revA, 'Channel A');

List<SocialAccountSet> _twoActiveSets() => [
      _set(1, [_shopA, _youtubeA], name: 'Shop A', primary: true),
      _set(2, [_shopB, _instagramB]),
      _set(3, [], locked: true),
    ];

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

/// Opens the composer's account sheet from the selector showing [current]
/// and picks the account named [label].
Future<void> _chooseSet(WidgetTester tester, int current, String label) async {
  expect(_key('uploader-account-set-selector-$current'), findsOneWidget);
  await _tap(tester, _key('uploader-account-set-selector-$current'));
  await _tap(
      tester,
      find.descendant(
          of: _key('uploader-account-set-option-sheet'),
          matching: find.text(label)));
}

/// Opens the Connect channels account sheet and picks set [number].
Future<void> _pickConnectionsSet(WidgetTester tester, int number) async {
  await _tap(tester, _key('profile-account-set-selector'));
  await _tap(tester, _key('profile-account-set-$number'));
}

Future<void> _postNow(WidgetTester tester, String platform) async {
  await _tap(tester, _key('uploader-platform-settings-$platform'));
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

  group('connections screen', () {
    testWidgets('without account sets the screen and requests are as before',
        (tester) async {
      for (final connections in <List<SocialConnectionResult>>[
        [_shopA, const SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: false)],
        SocialConnectionList(
          [_shopA, const SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: false)],
          accountSets: _twoActiveSets(),
        ),
      ]) {
        final api = _ConnectionsApi(connections);
        await _showConnections(tester, api);
        expect(_key('profile-account-set-1'), findsNothing);
        expect(_key('profile-account-set-rename'), findsNothing);
        expect(find.text('@shop_a'), findsOneWidget);
        await _tapConnect(tester, _key('profile-platform-connect-YOUTUBE_SHORTS'));
        expect(api.connectSets, [null]);
        await _clearSnackBar(tester);
        await _tap(tester, _key('profile-platform-disconnect-TIKTOK'));
        await _tap(tester, _key('disconnect-confirm'));
        expect(api.disconnectCalls, [('TIKTOK', null)]);
        await tester.pumpWidget(const SizedBox.shrink());
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('set tabs switch the accounts; connect and disconnect use the set',
        (tester) async {
      final api = _ConnectionsApi(_sets(_twoActiveSets()));
      await _showConnections(tester, api);

      expect(find.text('Shop A'), findsOneWidget);
      expect(find.text('@shop_a'), findsOneWidget);
      expect(find.text('Channel A'), findsOneWidget);

      // Every set is listed in the account sheet, a locked one with a lock.
      await _tap(tester, _key('profile-account-set-selector'));
      expect(find.text('บัญชี 2'), findsOneWidget);
      expect(find.text('บัญชี 3'), findsOneWidget);
      expect(_key('profile-account-set-locked-3'), findsOneWidget);
      expect(_key('profile-account-set-locked-2'), findsNothing);

      await _tap(tester, _key('profile-account-set-2'));
      expect(find.text('@shop_a'), findsNothing);
      expect(find.text('@shop_b'), findsOneWidget);
      expect(find.text('@insta_b'), findsOneWidget);
      expect(_key('profile-account-set-locked-notice-2'), findsNothing);

      await _tapConnect(tester, _key('profile-platform-connect-YOUTUBE_SHORTS'));
      expect(api.connectSets, [2]);
      await _clearSnackBar(tester);
      await _tap(tester, _key('profile-platform-disconnect-TIKTOK'));
      await _tap(tester, _key('disconnect-confirm'));
      expect(api.disconnectCalls, [('TIKTOK', 'c2')]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a locked set with accounts can be used instead of another',
        (tester) async {
      final api = _ConnectionsApi(_sets([
        _set(1, [_shopA], primary: true),
        _set(2, [_shopB]),
        _set(3, [_shopC], locked: true),
      ]));
      api.afterChange = _sets([
        _set(1, [_shopA], locked: true),
        _set(2, [_shopB], primary: true),
        _set(3, [_shopC]),
      ]);
      await _showConnections(tester, api);
      await _pickConnectionsSet(tester, 3);

      expect(findDisplayText('บัญชีนี้ล็อกอยู่ เพราะเกินจำนวนในแพ็กเกจ'), findsOneWidget);
      expect(find.text('@shop_c'), findsOneWidget);
      // A locked set that still holds accounts can still be told apart.
      expect(_key('profile-account-set-rename'), findsOneWidget);
      expect(
          tester.widget(_key('profile-account-set-plans')), isA<TextButton>());
      // A set beyond the plan takes no new account.
      expect(_key('profile-platform-connect-YOUTUBE_SHORTS'), findsNothing);
      expect(_key('profile-platform-disconnect-TIKTOK'), findsOneWidget);

      await _tap(tester, _key('profile-account-set-use'));
      expect(find.text('เลือกบัญชีที่จะพักไว้'), findsOneWidget);
      expect(_key('profile-account-set-swap-option-1'), findsOneWidget);
      expect(_key('profile-account-set-swap-option-2'), findsOneWidget);
      expect(_key('profile-account-set-swap-option-3'), findsNothing);
      await _tap(tester, _key('profile-account-set-swap-option-1'));
      expect(api.activeCalls, [
        [2, 3]
      ]);
      expect(find.text('ตอนนี้ บัญชี 3 โพสต์ได้แล้ว'), findsOneWidget);
      await _tap(tester, _key('profile-account-set-selector'));
      expect(_key('profile-account-set-locked-3'), findsNothing);
      expect(_key('profile-account-set-locked-1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a one-set plan swaps straight away; closing the sheet does not',
        (tester) async {
      final api = _ConnectionsApi(_sets([
        _set(1, [_shopA], primary: true),
        _set(2, [_shopB], locked: true),
      ], limit: 1));
      await _showConnections(tester, api);
      await _pickConnectionsSet(tester, 2);
      await _tap(tester, _key('profile-account-set-use'));
      expect(api.activeCalls, [
        [2]
      ]);

      final full = _ConnectionsApi(_sets([
        _set(1, [_shopA], primary: true),
        _set(2, [_shopB]),
        _set(3, [_shopC], locked: true),
      ]));
      await tester.pumpWidget(const SizedBox.shrink());
      await _showConnections(tester, full);
      await _pickConnectionsSet(tester, 3);
      await _tap(tester, _key('profile-account-set-use'));
      await _tap(tester, _key('profile-account-set-swap-close'));
      expect(full.activeCalls, isEmpty);
      expect(_key('profile-account-set-use'), findsOneWidget);
    });

    testWidgets('an empty set beyond the plan names no plan, only the plans',
        (tester) async {
      // Plans no longer include more than one account, so even with the
      // plan list the notice names no plan.
      final api = _ConnectionsApi(_sets(_twoActiveSets()))
        ..setsByPlan = const {'BASIC': 1, 'STARTER': 1, 'PRO': 1, 'BUSINESS': 1};
      var plansOpened = 0;
      await _showConnections(tester, api, openPlans: (_) async => plansOpened++);
      await _pickConnectionsSet(tester, 3);
      expect(find.textContaining('ใช้ได้ในแพ็กเกจ'), findsNothing);
      expect(findDisplayText('บัญชีนี้ยังใช้ไม่ได้'), findsOneWidget);
      expect(_key('profile-account-set-use'), findsNothing);
      // Nothing can be connected or posted here, so there is nothing to name.
      expect(_key('profile-account-set-rename'), findsNothing);
      // The only action is the card's own button, not a loose text link.
      expect(tester.widget(_key('profile-account-set-plans')),
          isA<OutlinedButton>());
      for (final platform in _platforms) {
        expect(_key('profile-platform-connect-$platform'), findsNothing);
      }
      await _tap(tester, _key('profile-account-set-plans'));
      expect(plansOpened, 1);
    });

    testWidgets('a set is renamed, and a renamed set returns to its default',
        (tester) async {
      final api = _ConnectionsApi(_sets(_twoActiveSets()));
      api.afterChange = _sets([
        _set(1, [_shopA, _youtubeA], name: 'Shop A', primary: true),
        _set(2, [_shopB, _instagramB], name: 'ร้าน B'),
        _set(3, [], locked: true),
      ]);
      await _showConnections(tester, api);
      await _pickConnectionsSet(tester, 2);
      await _tap(tester, _key('profile-account-set-rename'));
      expect(find.text('เปลี่ยนชื่อบัญชี'), findsWidgets);
      // A default name has nothing to reset.
      expect(_key('account-set-rename-reset'), findsNothing);
      await tester.enterText(_key('account-set-rename-field'), '  ร้าน B ');
      await _tap(tester, _key('account-set-rename-save'));
      expect(api.renameCalls, [(2, 'ร้าน B')]);
      expect(find.text('ร้าน B'), findsOneWidget);

      await _pickConnectionsSet(tester, 1);
      await _tap(tester, _key('profile-account-set-rename'));
      await _tap(tester, _key('account-set-rename-reset'));
      expect(api.renameCalls.last, (1, null));
      expect(tester.takeException(), isNull);
    });

    testWidgets('set refusals are explained in plain words', (tester) async {
      final api = _ConnectionsApi(_sets(_twoActiveSets()))
        ..connectError = const ApiException('locked',
            statusCode: 409, code: 'SOCIAL_ACCOUNT_SET_LOCKED');
      await _showConnections(tester, api);
      await _tapConnect(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      expect(
          find.text(
              'บัญชีนี้ล็อกอยู่ จึงเชื่อมช่องทางเพิ่มไม่ได้ เลือกใช้บัญชีนี้แทนบัญชีอื่นก่อน'),
          findsOneWidget);
    });

    testWidgets('English copy for account sets', (tester) async {
      final api = _ConnectionsApi(_sets([
        _set(1, [_shopA], primary: true),
        _set(2, [_shopB], locked: true),
      ], limit: 1));
      await _showConnections(tester, api, locale: const Locale('en'));
      await _tap(tester, _key('profile-account-set-selector'));
      expect(find.text('Choose account'), findsOneWidget);
      expect(find.text('Account 2'), findsOneWidget);
      await _tap(tester, _key('profile-account-set-2'));
      expect(findDisplayText('This account is locked: your plan covers fewer accounts'), findsOneWidget);
      expect(find.text('Use this account instead'), findsOneWidget);
      expect(find.text('See plans'), findsOneWidget);
    });
  });

  group('composer account set picker', () {
    testWidgets('no picker without account sets or with one usable set',
        (tester) async {
      final fixture = _ComposerFixture([_shopA], [_ready(_shopA)]);
      await _openChannels(tester, fixture);
      expect(_key('uploader-account-set-card'), findsNothing);
      await _tap(tester, _key('uploader-platform-TIKTOK'));
      expect(find.textContaining('is not connected to'), findsNothing);
    });

    testWidgets('one usable set shows no picker but names the set in the post',
        (tester) async {
      final sets = [
        _set(1, [_instagramA], primary: true),
        _set(2, [_youtubeA], locked: true),
      ];
      final fixture = _ComposerFixture(_sets(sets, limit: 1), _readiness(sets));
      await _openChannels(tester, fixture);
      expect(_key('uploader-account-set-card'), findsNothing);
      expect(_key('uploader-platform-YOUTUBE_SHORTS'), findsNothing);
      expect(find.textContaining('is not connected to'), findsNothing);
      await _tap(tester, _key('uploader-platform-INSTAGRAM_REELS'));
      await _postNow(tester, 'INSTAGRAM_REELS');
      expect(fixture.posts.single.accountSet, 1);
    });

    testWidgets('switching sets changes the channels and is sent with the post',
        (tester) async {
      final sets = _twoActiveSets();
      final fixture = _ComposerFixture(_sets(sets), _readiness(sets));
      await _openChannels(tester, fixture);

      expect(_key('uploader-account-set-card'), findsOneWidget);
      expect(find.text('Post to which account'), findsOneWidget);
      expect(find.text('Each post goes to one account and all the channels in it.'), findsOneWidget);
      expect(_key('uploader-platform-YOUTUBE_SHORTS'), findsOneWidget);
      expect(_key('uploader-platform-INSTAGRAM_REELS'), findsNothing);
      expect(find.text('Shop A is not connected to Instagram Reels'),
          findsOneWidget);
      expect(
          tester.widget<Text>(_key('uploader-platform-account-TIKTOK')).data,
          '@shop_a');

      await _tap(tester, _key('uploader-platform-YOUTUBE_SHORTS'));
      await _chooseSet(tester, 1, 'Account 2');

      // YouTube is not connected in Account 2, so it left the post.
      expect(_key('uploader-platform-YOUTUBE_SHORTS'), findsNothing);
      expect(find.text('Account 2 is not connected to YouTube Shorts'),
          findsOneWidget);
      expect(
          tester.widget<Text>(_key('uploader-platform-account-TIKTOK')).data,
          '@shop_b');
      expect(
          tester
              .widget<Text>(_key('uploader-platform-account-INSTAGRAM_REELS'))
              .data,
          '@insta_b');

      await _tap(tester, _key('uploader-platform-INSTAGRAM_REELS'));
      await _postNow(tester, 'INSTAGRAM_REELS');
      expect(fixture.posts, hasLength(1));
      expect(fixture.posts.single.platforms, ['INSTAGRAM_REELS']);
      expect(fixture.posts.single.accountSet, 2);
      expect(fixture.posts.single.toJson()['accountSet'], 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the picker is a selector card that opens the account sheet',
        (tester) async {
      final sets = _twoActiveSets();
      final fixture = _ComposerFixture(_sets(sets), _readiness(sets));
      await _openChannels(tester, fixture);

      expect(find.byType(DropdownButtonFormField<int>), findsNothing);
      expect(find.byType(ChoiceChip), findsNothing);
      // The card names the chosen set and how many channels it has.
      final card = _key('uploader-account-set-selector-1');
      expect(find.descendant(of: card, matching: find.text('Shop A')),
          findsOneWidget);
      expect(
          find.descendant(
              of: card, matching: findDisplayText('Connected 2 of 4 channels')),
          findsOneWidget);

      await _tap(tester, card);
      final sheet = _key('uploader-account-set-option-sheet');
      expect(find.descendant(of: sheet, matching: find.text('Choose account')),
          findsOneWidget);
      expect(_key('uploader-account-set-option-1'), findsOneWidget);
      expect(_key('uploader-account-set-option-2'), findsOneWidget);
      // A locked set is not offered, and nothing can be bought here.
      expect(_key('uploader-account-set-option-3'), findsNothing);
      expect(tester.getSemantics(_key('uploader-account-set-option-1')),
          isSemantics(isSelected: true));

      // Choosing the chosen set again changes nothing.
      await _tap(tester, _key('uploader-account-set-option-1'));
      expect(sheet, findsNothing);
      expect(_key('uploader-account-set-selector-1'), findsOneWidget);

      await _chooseSet(tester, 1, 'Account 2');
      expect(_key('uploader-account-set-selector-2'), findsOneWidget);
      expect(
          find.descendant(
              of: _key('uploader-account-set-selector-2'),
              matching: find.text('Account 2')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a set with no channels cannot be picked for a post',
        (tester) async {
      final sets = [
        _set(1, [_shopA, _youtubeA], name: 'Shop A', primary: true),
        _set(2, []),
        _set(3, [], locked: true),
      ];
      final fixture = _ComposerFixture(_sets(sets), _readiness(sets));
      await _openChannels(tester, fixture);
      await _tap(tester, _key('uploader-account-set-selector-1'));
      expect(
          findDisplayText(
              'Only accounts with a connected channel can be chosen.'),
          findsOneWidget);
      final row = _key('uploader-account-set-option-2');
      expect(
          tester
              .widget<InkWell>(
                  find.descendant(of: row, matching: find.byType(InkWell)))
              .onTap,
          isNull);
      await tester.tap(row, warnIfMissed: false);
      await tester.pumpAndSettle();
      // The sheet stays open and the post keeps its set.
      expect(_key('uploader-account-set-option-sheet'), findsOneWidget);
      await _tap(tester, _key('uploader-account-set-option-sheet-close'));
      expect(_key('uploader-account-set-selector-1'), findsOneWidget);
      expect(fixture.accountTikTokReads, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an account with no channels is named once, in the status card',
        (tester) async {
      // The primary account has no channel yet, so the post starts there.
      final sets = [
        _set(1, [], primary: true),
        _set(2, [_shopB, _instagramB], name: 'Shop B'),
        _set(3, [], locked: true),
      ];
      final fixture = _ComposerFixture(_sets(sets), _readiness(sets));
      await _openChannels(tester, fixture);

      expect(find.text('No channels connected'), findsOneWidget);
      expect(
          find.text('Account 1 has no channels connected yet. Tap to connect.'),
          findsOneWidget);
      // Not again per channel, nor in the general "supports" paragraph.
      expect(find.textContaining('is not connected to'), findsNothing);
      expect(find.textContaining('Supports TikTok'), findsNothing);
      expect(find.text('Connect your social accounts before posting.'),
          findsNothing);

      // On an account with channels, the card reads as before.
      await _chooseSet(tester, 1, 'Shop B');
      expect(find.text('Account 1 has no channels connected yet. Tap to connect.'),
          findsNothing);
      expect(find.text('Shop B is not connected to YouTube Shorts'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('TikTok options are read again for the chosen set',
        (tester) async {
      final sets = _twoActiveSets();
      final fixture = _ComposerFixture(_sets(sets), _readiness(sets));
      await _openChannels(tester, fixture);
      expect(fixture.primaryTikTokReads, isNotEmpty);
      expect(fixture.accountTikTokReads, isEmpty);

      await _chooseSet(tester, 1, 'Account 2');
      expect(fixture.accountTikTokReads, ['c2']);

      // The primary set goes back to the original request.
      final primaryReads = fixture.primaryTikTokReads.length;
      await _chooseSet(tester, 2, 'Shop A');
      expect(fixture.primaryTikTokReads.length, primaryReads + 1);
      expect(fixture.accountTikTokReads, ['c2']);
      expect(tester.takeException(), isNull);
    });

    test('post refusals for account sets have plain text in every language',
        () {
      for (final code in [
        socialAccountLockedCode,
        accountSetInvalidCode,
        platformTargetUnavailableCode,
      ]) {
        final error = ApiException('raw', statusCode: 409, code: code);
        final thai = apiErrorMessage(error, languageCode: 'th');
        final english = apiErrorMessage(error, languageCode: 'en');
        expect(thai, isNot('raw'));
        expect(english, isNot('raw'));
        for (final language in ['vi', 'tl']) {
          expect(apiErrorMessage(error, languageCode: language),
              isNot(english), reason: '$language $code');
        }
        // Messages stored in Thai are shown in the member's language.
        expect(localizeApiErrorMessage(thai, 'en'), english);
      }
    });
  });

  group('post results', () {
    testWidgets('a locked account set failure is explained with the account name',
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
              'สาเหตุ: ไม่ได้ส่ง: แพ็กเกจของคุณใช้บัญชีนี้ไม่ได้ อัปเกรด หรือสลับมาใช้บัญชีนี้ในหน้า "เชื่อมต่อช่องทาง" แล้วส่งใหม่'),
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
              socialAccountSetsByPlan: byPlan))));
      await tester.pumpAndSettle();
    }

    // Every plan includes one account since 2026-11-24 and more are bought
    // separately, so the plan cards no longer list account sets.
    testWidgets('plan cards never list account sets per plan',
        (tester) async {
      await show(
          tester, const {'BASIC': 1, 'STARTER': 1, 'PRO': 1, 'BUSINESS': 1});
      expect(find.textContaining('ชุดบัญชี'), findsNothing);
      expect(find.textContaining('เชื่อมได้'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await show(tester, null);
      expect(find.textContaining('ชุดบัญชี'), findsNothing);
    });
  });

  group('copy', () {
    const phrases = <(String, String)>[
      ('เปลี่ยนชื่อบัญชี', 'Rename account'),
      (
        'ตั้งชื่อให้จำง่าย เช่น ชื่อร้านหรือแบรนด์',
        'Pick a name that is easy to recognise, such as a shop or brand name.'
      ),
      ('ชื่อบัญชี', 'Account name'),
      ('ใช้ชื่อเริ่มต้น', 'Use the default name'),
      (
        'ใช้ชื่อนี้ไม่ได้ ใช้ข้อความธรรมดาไม่เกิน 40 ตัวอักษร',
        'This name cannot be used. Use plain text up to 40 characters.'
      ),
      ('เปลี่ยนชื่อไม่สำเร็จ ลองใหม่อีกครั้ง', 'Could not rename. Please try again.'),
      ('ชุดนี้เกินแพ็กเกจ', 'This set is over your plan'),
      (
        'บัญชีในชุดนี้ยังเชื่อมอยู่ แต่โพสต์ไม่ได้จนกว่าจะอัปเกรด หรือเลือกใช้ชุดนี้แทนชุดอื่น',
        'Its accounts stay connected but cannot post until you upgrade or use this set instead of another.'
      ),
      ('ใช้ชุดนี้แทน', 'Use this set instead'),
      ('ดูแพ็กเกจ', 'See plans'),
      ('ใช้ได้ในแพ็กเกจ Business', 'Available on the Business plan'),
      (
        'อัปเกรดแพ็กเกจเพื่อใช้บัญชีนี้',
        'Upgrade your plan to use this account'
      ),
      (
        'อัปเกรดเพื่อเชื่อมอีกชุด ทั้ง TikTok, YouTube, Instagram และ Facebook',
        'Upgrade to connect another set of TikTok, YouTube, Instagram and Facebook.'
      ),
      ('เลือกชุดที่จะสลับออก', 'Choose which set to swap out'),
      (
        'ชุดที่สลับออกยังเชื่อมอยู่ แต่จะโพสต์ไม่ได้จนกว่าจะเลือกกลับมาใช้',
        'The swapped-out set stays connected but cannot post until you choose it again.'
      ),
      ('ตอนนี้ ร้าน B โพสต์ได้แล้ว', 'ร้าน B can post now.'),
      (
        'เปลี่ยนชุดบัญชีไม่สำเร็จ ลองใหม่อีกครั้ง',
        'Could not change the account set. Please try again.'
      ),
      ('ล็อกอยู่', 'Locked'),
      (
        'ชุดนี้เกินแพ็กเกจ จึงเชื่อมบัญชีเพิ่มไม่ได้ ใช้ชุดนี้แทน หรืออัปเกรดแพ็กเกจก่อน',
        'This set is over your plan, so you cannot connect accounts to it. Use this set instead or upgrade first.'
      ),
      (
        'ข้อมูลชุดบัญชีเปลี่ยนไปแล้ว กรุณารีเฟรชแล้วลองอีกครั้ง',
        'Your account sets have changed. Refresh and try again.'
      ),
      ('โพสต์ลงบัญชีไหน', 'Post to which account'),
      ('โพสต์หนึ่งส่งไปได้ 1 บัญชี พร้อมทุกช่องทางในบัญชีนั้น', 'Each post goes to one account and all the channels in it.'),
      (
        'บัญชี 2 ยังไม่ได้เชื่อม TikTok',
        'Account 2 is not connected to TikTok'
      ),
      (
        'บัญชี 2 ยังไม่ได้เชื่อมช่องทางไหน แตะเพื่อเชื่อมต่อ',
        'Account 2 has no channels connected yet. Tap to connect.'
      ),
      (
        'ไม่ได้ส่ง: แพ็กเกจของคุณใช้บัญชีนี้ไม่ได้ อัปเกรด หรือสลับมาใช้บัญชีนี้ในหน้า "เชื่อมต่อช่องทาง" แล้วส่งใหม่',
        'Not sent: your plan does not cover this account. Upgrade, or switch to this account on the Connect channels screen, then post again.'
      ),
      (
        'เชื่อมได้ 1 ชุดบัญชี (TikTok, YouTube, Instagram, Facebook)',
        'Connect 1 account set (TikTok, YouTube, Instagram and Facebook)'
      ),
      (
        'เชื่อมได้ 3 ชุดบัญชี (แต่ละชุดมี TikTok, YouTube, Instagram, Facebook)',
        'Connect 3 account sets (each with TikTok, YouTube, Instagram and Facebook)'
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
      // The default set label is "Account N" in Filipino too, so check the
      // catalog itself and the Vietnamese wording.
      expect(postDeeUiTranslations.containsKey('Account {number}'), isTrue);
      expect(postDeeTextForLocale('vi', 'บัญชี 2', 'Account 2'), 'Tài khoản 2');
      // Numbers and the member's own set names are kept verbatim.
      expect(postDeeTextForLocale('vi', '', 'Available on the Business plan'),
          contains('Business'));
      expect(postDeeTextForLocale('tl', '', 'ร้าน B can post now.'),
          contains('ร้าน B'));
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
