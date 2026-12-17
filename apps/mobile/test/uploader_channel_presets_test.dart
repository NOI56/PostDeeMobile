import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OffsetLayer;
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_notice.dart';
import 'package:postdee_mobile/features/uploader/channel_presets.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'onboarding_english_test.dart' show loadOnboardingEnglishFonts;
import 'support/channel_ready_test_actions.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart'
    show VideoEnglishFixture, videoEnglishOwner;

// Saved channel presets ("ชุดช่องทาง 1", "ชุดช่องทาง 2") on the channels step
// (2026-11-14): save, apply, skip what cannot be used, manage.
final _revA = 'a' * 64;
final _revB = 'b' * 64;
final _revC = 'c' * 64;

const _platforms = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS',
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
    );

SocialPublishingConnectionReadiness _ready(SocialConnectionResult account) =>
    SocialPublishingConnectionReadiness(
      platform: account.platform,
      state: SocialPublishingState.connected,
      connectionId: account.connectionId,
      connectionRevision: account.connectionRevision,
    );

final _instagramA = _account('INSTAGRAM_REELS', 'ig1', _revA, '@insta_a');
final _instagramB = _account('INSTAGRAM_REELS', 'ig2', _revB, '@insta_b');
final _instagramC = _account('INSTAGRAM_REELS', 'ig3', _revC, '@insta_c');
final _facebookA = _account('FACEBOOK_REELS', 'fb1', _revC, 'Shop Page');
final _facebookB = _account('FACEBOOK_REELS', 'fb2', _revA, 'Second Page');
final _youtubeA = _account('YOUTUBE_SHORTS', 'yt1', _revC, 'My channel');

SocialConnectionResult _tiktok({bool directPost = true}) =>
    SocialConnectionResult(
      platform: 'TIKTOK',
      connected: true,
      connectionId: 'tt1',
      connectionRevision: _revA,
      displayName: '@tiktok_a',
      externalAccountId: 'ext-tt1',
      directPostEnabled: directPost,
    );

final _tiktokOptions = TikTokPublishingOptionsResult(
  connectionId: 'tt1',
  creatorInfoRevision: _revA,
  creatorInfo: const TikTokCreatorInfo(
    creatorAvatarUrl: '',
    creatorUsername: 'tiktok_a',
    creatorNickname: '@tiktok_a',
    privacyLevelOptions: [TikTokPrivacyLevel.selfOnly],
    commentDisabled: false,
    duetDisabled: false,
    stitchDisabled: false,
    maxVideoPostDurationSec: 600,
  ),
);

/// The single accounts plus a TikTok account, for TikTok presets.
List<SocialConnectionResult> _withTikTok({bool directPost = true}) =>
    [_tiktok(directPost: directPost), ..._singleAccounts];

/// TikTok's per-clip line after a Direct Post preset (2026-11-15).
const _tiktokLineTh =
    'TikTok: เลือกว่าใครดูได้และการโต้ตอบเองทุกคลิป ตามกฎของ TikTok';

/// One account per channel: account sets off, as before sets existed.
final _singleAccounts = [_instagramA, _facebookA, _youtubeA];

/// All four channels of one account set; [accounts] fills the connected ones.
SocialAccountSet _set(int number, List<SocialConnectionResult> accounts,
        {bool locked = false, bool primary = false}) =>
    SocialAccountSet(
      setNumber: number,
      locked: locked,
      primary: primary,
      connections: [
        for (final platform in _platforms)
          accounts.where((a) => a.platform == platform).firstOrNull ??
              SocialConnectionResult(platform: platform, connected: false),
      ],
    );

/// Account 1 (primary) and Account 2 may post; Account 3 is beyond the plan.
List<SocialAccountSet> _accountSets() => [
      _set(1, [_instagramA, _facebookA, _youtubeA], primary: true),
      _set(2, [_instagramB, _facebookB]),
      _set(3, [_instagramC], locked: true),
    ];

SocialConnectionList _setConnections(List<SocialAccountSet> sets,
        {bool enabled = true}) =>
    SocialConnectionList(
      sets.firstWhere((set) => set.primary).connections,
      multiAccountEnabled: enabled,
      accountSetLimit: 2,
      accountSetMax: 3,
      accountSets: sets,
    );

SocialPublishingReadinessList _setReadiness(List<SocialAccountSet> sets) =>
    SocialPublishingReadinessList(
      [
        for (final connection in sets.firstWhere((set) => set.primary).connections)
          if (connection.connected) _ready(connection),
      ],
      accountSets: [
        for (final set in sets)
          SocialAccountSetReadiness(
            setNumber: set.setNumber,
            locked: set.locked,
            connections: [
              for (final connection in set.connections)
                if (connection.connected) _ready(connection),
            ],
          ),
      ],
    );

class _PresetApi implements ChannelPresetApi {
  _PresetApi(this.presets);

  List<ChannelPresetResult> presets;
  // Every plan keeps up to 3 sets (owner decision 2026-11-15).
  int limit = 3;
  Object? listError;
  int lists = 0;
  final created = <(String, List<ChannelPresetChannel>)>[];
  final updated = <(String, String, List<ChannelPresetChannel>)>[];
  final deleted = <String>[];

  @override
  Future<ChannelPresetListResult> list() async {
    lists++;
    if (listError != null) throw listError!;
    return ChannelPresetListResult(presets: presets, limit: limit);
  }

  @override
  Future<ChannelPresetResult> create(
      {required String name,
      required List<ChannelPresetChannel> channels}) async {
    created.add((name, channels));
    final preset = ChannelPresetResult(
        id: 'new-${created.length}', name: name, channels: channels);
    presets = [...presets, preset];
    return preset;
  }

  @override
  Future<ChannelPresetResult> update(String presetId,
      {required String name,
      required List<ChannelPresetChannel> channels}) async {
    updated.add((presetId, name, channels));
    final preset =
        ChannelPresetResult(id: presetId, name: name, channels: channels);
    presets = [
      for (final existing in presets) existing.id == presetId ? preset : existing
    ];
    return preset;
  }

  @override
  Future<void> delete(String presetId) async {
    deleted.add(presetId);
    presets = presets.where((preset) => preset.id != presetId).toList();
  }
}

class _Fixture extends VideoEnglishFixture {
  _Fixture(this.api,
      {super.locale = const Locale('th'), super.dark, super.scale}) {
    initialVideo = makeVideo('presets.mp4');
  }

  final _PresetApi api;
  final posts = <CreatePostRequest>[];
  List<SocialConnectionResult> connections = _singleAccounts;
  List<SocialPublishingConnectionReadiness> readiness = [
    for (final account in _singleAccounts) _ready(account),
  ];

  /// Connects [accounts], each ready to post.
  void connect(List<SocialConnectionResult> accounts) {
    connections = accounts;
    readiness = [for (final account in accounts) _ready(account)];
  }

  @override
  UploaderScreen screen() => UploaderScreen(
      fullScreen: true,
      draftStore: store,
      enableRevenueCatBilling: false,
      channelPresetApi: api,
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
      loadTikTokPublishingOptions: () async => _tiktokOptions,
      loadTikTokDurationOptions: () async => _tiktokOptions,
      checkPublishingReadiness: () async {},
      createUpload: (_) async => const UploadResult(
          id: 'upload',
          videoS3Key: 'uploads/presets/video.mp4',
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

Future<void> _capture(WidgetTester tester, String name) async {
  final output = Platform.environment['POSTDEE_CHANNEL_PRESET_PREVIEW_DIR'];
  if (output == null || output.isEmpty) return;
  final view = tester.binding.renderViews.first;
  final layer = view.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(view.paintBounds);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      await Directory(output).create(recursive: true);
      await File('$output/$name.png').writeAsBytes(data!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _openChannels(WidgetTester tester, _Fixture fixture) async {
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
  await tester.pumpAndSettle();
}

/// Applies the set [id] whose TikTok goes out as a Direct Post. Applying a
/// set sets up its channels (owner decision 2026-12-17): the test TikTok
/// account lets the seller pick who can view, so TikTok asks only that,
/// answered here with its one level, "only me".
Future<void> _applyTikTokDirectSet(WidgetTester tester, String id) async {
  await _tap(tester, _key('uploader-channel-preset-$id'));
  expect(tikTokAudienceQuestion, findsOneWidget);
  await answerTikTokAudienceQuestion(tester, 'SELF_ONLY');
  expect(tikTokAudienceQuestion, findsNothing);
}

bool _chipSelected(WidgetTester tester, String id) =>
    tester.widget<ChoiceChip>(_key('uploader-channel-preset-$id')).selected;

PostDeeNotice _notice(WidgetTester tester) =>
    tester.widget<PostDeeNotice>(_key('uploader-channel-preset-notice'));

/// Saves the post's channels as a new set under the suggested name.
Future<void> _saveSuggested(WidgetTester tester) async {
  await _tap(tester, _key('uploader-channel-preset-save'));
  await _tap(tester, _key('channel-preset-name-save'));
}

String? _accountName(WidgetTester tester, String platform) =>
    tester.widget<Text>(_key('uploader-platform-account-$platform')).data;

/// Picks another account set in the "post to which account" control.
/// The control opens the account sheet; [label] is the account's name there.
Future<void> _chooseSet(WidgetTester tester, int current, String label) async {
  expect(_key('uploader-account-set-selector-$current'), findsOneWidget);
  await _tap(tester, _key('uploader-account-set-selector-$current'));
  await _tap(
      tester,
      find.descendant(
          of: _key('uploader-account-set-option-sheet'),
          matching: find.text(label)));
}

ChannelPresetChannel _channel(String platform, Map<String, Object?> settings,
        {String? connectionId}) =>
    ChannelPresetChannel(
        platform: platform, connectionId: connectionId, settings: settings);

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

  testWidgets(
      'saves the chosen channels, account and reusable settings as a set',
      (tester) async {
    final api = _PresetApi([]);
    final sets = _accountSets();
    final fixture = _Fixture(api)
      ..connections = _setConnections(sets)
      ..readiness = _setReadiness(sets);
    await _openChannels(tester, fixture);

    expect(find.text('ชุดช่องทางที่บันทึกไว้'), findsOneWidget);
    expect(
        find.text(
            'บันทึกช่องทาง บัญชี และการตั้งค่าที่ใช้บ่อยไว้ แล้วกดเลือกครั้งเดียวในโพสต์ถัดไป'),
        findsOneWidget);
    // Nothing chosen yet: saving says what to do first.
    await _tap(tester, _key('uploader-channel-preset-save'));
    expect(find.text('เลือกช่องทางก่อน แล้วค่อยบันทึกชุดนี้'), findsOneWidget);
    expect(api.created, isEmpty);

    // The set's own account of each channel is what gets saved.
    await _chooseSet(tester, 1, 'บัญชี 2');
    await _tap(tester, _key('uploader-platform-INSTAGRAM_REELS'));
    await _tap(tester, _key('uploader-platform-FACEBOOK_REELS'));

    await _tap(tester, _key('uploader-channel-preset-save'));
    expect(find.text('ตั้งชื่อชุด'), findsOneWidget);
    expect(
        tester
            .widget<TextField>(_key('channel-preset-name-field'))
            .controller!
            .text,
        'ชุดช่องทาง 1');
    await tester.enterText(_key('channel-preset-name-field'), '  ร้านหลัก  ');
    await _tap(tester, _key('channel-preset-name-save'));

    expect(api.created, hasLength(1));
    final (name, channels) = api.created.single;
    expect(name, 'ร้านหลัก');
    expect([for (final channel in channels) channel.toJson()], [
      {
        'platform': 'INSTAGRAM_REELS',
        'connectionId': 'ig2',
        'settings': {'shareToFeed': true, 'isAiGenerated': null},
      },
      {
        'platform': 'FACEBOOK_REELS',
        'connectionId': 'fb2',
        // Every post publishes on the Page (2026-12-15), even when the
        // Facebook settings were never opened.
        'settings': {'mode': 'publish', 'isAiGenerated': null},
      },
    ]);
    expect(find.text('บันทึกชุดช่องทาง “ร้านหลัก” แล้ว'), findsOneWidget);
    expect(_chipSelected(tester, 'new-1'), isTrue);

    // Changing the post afterwards no longer shows the set as chosen.
    await _tap(tester, _key('uploader-platform-FACEBOOK_REELS'));
    expect(_chipSelected(tester, 'new-1'), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'applies a set: channels, account and settings, and says what it left out',
      (tester) async {
    final api = _PresetApi([
      ChannelPresetResult(id: 'p1', name: 'ร้านหลัก', channels: [
        _channel('TIKTOK', {'mode': 'inboxDraft'}, connectionId: 'tt1'),
        _channel('YOUTUBE_SHORTS', {'visibility': 'public', 'madeForKids': false},
            connectionId: 'yt-old'),
        _channel('INSTAGRAM_REELS', {'shareToFeed': false},
            connectionId: 'ig1'),
        _channel('FACEBOOK_REELS', {'mode': 'publish'}, connectionId: 'fb1'),
      ]),
    ]);
    final fixture = _Fixture(api);
    await _openChannels(tester, fixture);
    // A channel chosen before is replaced by the set's channels.
    await _tap(tester, _key('uploader-platform-YOUTUBE_SHORTS'));

    await _tap(tester, _key('uploader-channel-preset-p1'));

    expect(_accountName(tester, 'INSTAGRAM_REELS'), '@insta_a');
    expect(
        find.text('ใช้ชุดช่องทาง “ร้านหลัก” แล้ว · ยังไม่ได้เชื่อม: TikTok · '
            'บัญชีที่บันทึกไว้ใช้ไม่ได้แล้ว: YouTube Shorts'),
        findsOneWidget);
    // Some channels were left out, so it is not shown as the exact set.
    expect(_chipSelected(tester, 'p1'), isFalse);

    await goToUploaderStep(tester, 3);
    await _tap(tester, _key('publish-review-confirm'));
    expect(fixture.posts, hasLength(1));
    final post = fixture.posts.single;
    expect(post.platforms.toSet(), {'INSTAGRAM_REELS', 'FACEBOOK_REELS'});
    // Account sets are off: the request carries nothing about them.
    expect(post.accountSet, isNull);
    expect(post.toJson().containsKey('accountSet'), isFalse);
    final settings = post.platformSettings;
    expect((settings['INSTAGRAM_REELS'] as Map)['shareToFeed'], isFalse);
    expect((settings['FACEBOOK_REELS'] as Map)['publishMode'], 'PUBLISH');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a set whose channels all apply shows as chosen',
      (tester) async {
    final api = _PresetApi([
      ChannelPresetResult(id: 'p1', name: 'Reels', channels: [
        _channel('INSTAGRAM_REELS', {'shareToFeed': false},
            connectionId: 'ig1'),
      ]),
    ]);
    final fixture = _Fixture(api);
    await _openChannels(tester, fixture);
    await _tap(tester, _key('uploader-channel-preset-p1'));
    expect(_chipSelected(tester, 'p1'), isTrue);
    expect(find.text('ใช้ชุดช่องทาง “Reels” แล้ว'), findsOneWidget);
    expect(_accountName(tester, 'INSTAGRAM_REELS'), '@insta_a');
  });

  group('the YouTube AI answer (2026-11-15)', () {
    bool answered(String key) => find
        .descendant(
            of: _key(key),
            matching: find.byIcon(Icons.radio_button_checked_rounded))
        .evaluate()
        .isNotEmpty;

    testWidgets('a set saves the answer with visibility and audience',
        (tester) async {
      final api = _PresetApi([]);
      final fixture = _Fixture(api);
      await _openChannels(tester, fixture);
      await _tap(tester, _key('uploader-platform-YOUTUBE_SHORTS'));
      await _tap(tester, _key('uploader-platform-settings-YOUTUBE_SHORTS'));
      await _tap(tester, _key('uploader-youtube-made-for-kids-no'));
      await _tap(tester, _key('uploader-youtube-synthetic-yes'));
      await _tap(tester, _key('uploader-platform-settings-save'));

      await _tap(tester, _key('uploader-channel-preset-save'));
      await _tap(tester, _key('channel-preset-name-save'));
      expect(api.created, hasLength(1));
      expect([for (final channel in api.created.single.$2) channel.toJson()], [
        {
          'platform': 'YOUTUBE_SHORTS',
          'connectionId': 'yt1',
          'settings': {
            // Every YouTube post is public (2026-12-15).
            'visibility': 'public',
            'madeForKids': false,
            'containsSyntheticMedia': true,
          },
        },
      ]);
      expect(_chipSelected(tester, 'new-1'), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('applying a set fills the answer, shown before posting',
        (tester) async {
      final api = _PresetApi([
        ChannelPresetResult(id: 'yt', name: 'YouTube', channels: [
          _channel('YOUTUBE_SHORTS', {
            'visibility': 'public',
            'madeForKids': false,
            'containsSyntheticMedia': true,
          }, connectionId: 'yt1'),
        ]),
      ]);
      final fixture = _Fixture(api);
      await _openChannels(tester, fixture);
      await _tap(tester, _key('uploader-channel-preset-yt'));
      expect(_chipSelected(tester, 'yt'), isTrue);

      // The answer stays visible and editable in the YouTube settings.
      await _tap(tester, _key('uploader-platform-settings-YOUTUBE_SHORTS'));
      expect(answered('uploader-youtube-made-for-kids-no'), isTrue);
      expect(answered('uploader-youtube-synthetic-yes'), isTrue);
      expect(_key('uploader-youtube-guidelines-certified'), findsNothing);
      await _tap(tester, _key('uploader-platform-settings-cancel'));

      await goToUploaderStep(tester, 3);
      expect(find.text('ภาพหรือเสียงจาก AI ที่ดูเหมือนจริง: มี'), findsOneWidget);
      await _tap(tester, _key('publish-review-confirm'));
      expect(fixture.posts, hasLength(1));
      expect(fixture.posts.single.platformSettings['YOUTUBE_SHORTS'], {
        'title': 'caption',
        'visibility': 'public',
        'madeForKids': false,
        'containsSyntheticMedia': true,
      });
      expect(tester.takeException(), isNull);
    });

    testWidgets('an older set without the answer still applies and matches',
        (tester) async {
      final api = _PresetApi([
        ChannelPresetResult(id: 'old', name: 'เก่า', channels: [
          _channel('YOUTUBE_SHORTS', {'visibility': 'public', 'madeForKids': false},
              connectionId: 'yt1'),
        ]),
      ]);
      final fixture = _Fixture(api);
      await _openChannels(tester, fixture);
      await _tap(tester, _key('uploader-channel-preset-old'));
      expect(find.text('ใช้ชุดช่องทาง “เก่า” แล้ว'), findsOneWidget);
      expect(_chipSelected(tester, 'old'), isTrue);

      await _tap(tester, _key('uploader-platform-settings-YOUTUBE_SHORTS'));
      expect(answered('uploader-youtube-made-for-kids-no'), isTrue);
      // The old set holds no answer, so YouTube is set up with "no" when the
      // set is applied (owner decision 2026-12-17); the member may change it
      // for this clip.
      expect(answered('uploader-youtube-synthetic-yes'), isFalse);
      expect(answered('uploader-youtube-synthetic-no'), isTrue);
      await _tap(tester, _key('uploader-youtube-synthetic-yes'));
      await _tap(tester, _key('uploader-platform-settings-save'));
      // Changing the answer does not make the older set look different.
      expect(_chipSelected(tester, 'old'), isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('the Instagram and Facebook AI labels (2026-11-15)', () {
    bool answered(String key) => find
        .descendant(
            of: _key(key),
            matching: find.byIcon(Icons.radio_button_checked_rounded))
        .evaluate()
        .isNotEmpty;

    testWidgets('a set saves each label with the delivery choice',
        (tester) async {
      final api = _PresetApi([]);
      final fixture = _Fixture(api);
      await _openChannels(tester, fixture);
      await _tap(tester, _key('uploader-platform-INSTAGRAM_REELS'));
      await _tap(tester, _key('uploader-platform-settings-INSTAGRAM_REELS'));
      await _tap(tester, _key('uploader-instagram-ai-yes'));
      await _tap(tester, _key('uploader-platform-settings-save'));
      await _tap(tester, _key('uploader-platform-FACEBOOK_REELS'));
      await _tap(tester, _key('uploader-platform-settings-FACEBOOK_REELS'));
      // No Page draft to choose any more (2026-12-15): it publishes.
      await _tap(tester, _key('uploader-facebook-ai-no'));
      await _tap(tester, _key('uploader-platform-settings-save'));

      await _saveSuggested(tester);
      expect([for (final channel in api.created.single.$2) channel.toJson()], [
        {
          'platform': 'INSTAGRAM_REELS',
          'connectionId': 'ig1',
          'settings': {'shareToFeed': true, 'isAiGenerated': true},
        },
        {
          'platform': 'FACEBOOK_REELS',
          'connectionId': 'fb1',
          'settings': {'mode': 'publish', 'isAiGenerated': false},
        },
      ]);
      expect(_chipSelected(tester, 'new-1'), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('applying a set fills the labels, shown before posting',
        (tester) async {
      final api = _PresetApi([
        ChannelPresetResult(id: 'reels', name: 'Reels', channels: [
          _channel('INSTAGRAM_REELS', {'shareToFeed': false, 'isAiGenerated': true},
              connectionId: 'ig1'),
          _channel('FACEBOOK_REELS', {'mode': 'publish', 'isAiGenerated': false},
              connectionId: 'fb1'),
        ]),
      ]);
      final fixture = _Fixture(api);
      await _openChannels(tester, fixture);
      await _tap(tester, _key('uploader-channel-preset-reels'));
      expect(_chipSelected(tester, 'reels'), isTrue);

      // The labels stay visible and editable in each channel's settings.
      await _tap(tester, _key('uploader-platform-settings-INSTAGRAM_REELS'));
      expect(answered('uploader-instagram-ai-yes'), isTrue);
      await _tap(tester, _key('uploader-platform-settings-cancel'));
      await _tap(tester, _key('uploader-platform-settings-FACEBOOK_REELS'));
      expect(answered('uploader-facebook-ai-no'), isTrue);
      await _tap(tester, _key('uploader-platform-settings-cancel'));

      await goToUploaderStep(tester, 3);
      expect(find.text('สร้างโดย AI: ใช่'), findsOneWidget);
      expect(find.text('สร้างโดย AI: ไม่ใช่'), findsOneWidget);
      await _tap(tester, _key('publish-review-confirm'));
      expect(fixture.posts, hasLength(1));
      final settings = fixture.posts.single.platformSettings;
      expect(settings['INSTAGRAM_REELS'],
          {'shareToFeed': false, 'isAiGenerated': true});
      expect(settings['FACEBOOK_REELS'],
          {'publishMode': 'PUBLISH', 'isAiGenerated': false});
      expect(tester.takeException(), isNull);
    });

    testWidgets('an older set without the labels still applies and matches',
        (tester) async {
      final api = _PresetApi([
        ChannelPresetResult(id: 'old', name: 'เก่า', channels: [
          _channel('INSTAGRAM_REELS', {'shareToFeed': false},
              connectionId: 'ig1'),
        ]),
      ]);
      final fixture = _Fixture(api);
      await _openChannels(tester, fixture);
      await _tap(tester, _key('uploader-channel-preset-old'));
      expect(find.text('ใช้ชุดช่องทาง “เก่า” แล้ว'), findsOneWidget);
      expect(_chipSelected(tester, 'old'), isTrue);

      await _tap(tester, _key('uploader-platform-settings-INSTAGRAM_REELS'));
      // The old set holds no label: the post's own answer is untouched.
      expect(answered('uploader-instagram-ai-yes'), isFalse);
      expect(answered('uploader-instagram-ai-no'), isFalse);
      await _tap(tester, _key('uploader-instagram-ai-no'));
      await _tap(tester, _key('uploader-platform-settings-save'));
      // Answering does not make the older set look different.
      expect(_chipSelected(tester, 'old'), isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('account sets', () {
    testWidgets('a set saved on Account 2 moves the post to Account 2',
        (tester) async {
      final api = _PresetApi([
        ChannelPresetResult(id: 'p2', name: 'ร้านสอง', channels: [
          _channel('INSTAGRAM_REELS', {'shareToFeed': false},
              connectionId: 'ig2'),
          _channel('FACEBOOK_REELS', {'mode': 'publish'}, connectionId: 'fb2'),
        ]),
      ]);
      final sets = _accountSets();
      final fixture = _Fixture(api)
        ..connections = _setConnections(sets)
        ..readiness = _setReadiness(sets);
      await _openChannels(tester, fixture);
      expect(_key('uploader-account-set-selector-1'), findsOneWidget);
      // Account 1's channel leaves the post with Account 1.
      await _tap(tester, _key('uploader-platform-YOUTUBE_SHORTS'));

      await _tap(tester, _key('uploader-channel-preset-p2'));

      expect(_key('uploader-account-set-selector-2'), findsOneWidget);
      expect(_accountName(tester, 'INSTAGRAM_REELS'), '@insta_b');
      expect(_accountName(tester, 'FACEBOOK_REELS'), 'Second Page');
      expect(find.text('ใช้ชุดช่องทาง “ร้านสอง” แล้ว'), findsOneWidget);
      expect(_chipSelected(tester, 'p2'), isTrue);

      await goToUploaderStep(tester, 3);
      await _tap(tester, _key('publish-review-confirm'));
      expect(fixture.posts, hasLength(1));
      final post = fixture.posts.single;
      expect(post.platforms.toSet(), {'INSTAGRAM_REELS', 'FACEBOOK_REELS'});
      expect(post.accountSet, 2);
      expect(post.toJson()['accountSet'], 2);
      expect((post.platformSettings['INSTAGRAM_REELS'] as Map)['shareToFeed'],
          isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a set spread over two account sets keeps the first one',
        (tester) async {
      // Only older data can hold accounts of two sets in one saved set.
      final api = _PresetApi([
        ChannelPresetResult(id: 'p1', name: 'เก่า', channels: [
          _channel('INSTAGRAM_REELS', {'shareToFeed': false},
              connectionId: 'ig1'),
          _channel('FACEBOOK_REELS', {'mode': 'publish'}, connectionId: 'fb2'),
        ]),
      ]);
      final sets = _accountSets();
      final fixture = _Fixture(api)
        ..connections = _setConnections(sets)
        ..readiness = _setReadiness(sets);
      await _openChannels(tester, fixture);
      await _chooseSet(tester, 1, 'บัญชี 2');

      await _tap(tester, _key('uploader-channel-preset-p1'));

      expect(_key('uploader-account-set-selector-1'), findsOneWidget);
      expect(_accountName(tester, 'INSTAGRAM_REELS'), '@insta_a');
      expect(
          find.text('ใช้ชุดช่องทาง “เก่า” แล้ว · '
              'บัญชีที่บันทึกไว้ใช้ไม่ได้แล้ว: Facebook Reels'),
          findsOneWidget);

      await goToUploaderStep(tester, 3);
      await _tap(tester, _key('publish-review-confirm'));
      final post = fixture.posts.single;
      expect(post.platforms, ['INSTAGRAM_REELS']);
      expect(post.accountSet, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a set saved on a locked account set leaves its channels out',
        (tester) async {
      final api = _PresetApi([
        ChannelPresetResult(id: 'p3', name: 'ร้านสาม', channels: [
          _channel('INSTAGRAM_REELS', {'shareToFeed': false},
              connectionId: 'ig3'),
        ]),
      ]);
      final sets = _accountSets();
      final fixture = _Fixture(api)
        ..connections = _setConnections(sets)
        ..readiness = _setReadiness(sets);
      await _openChannels(tester, fixture);
      await _tap(tester, _key('uploader-platform-YOUTUBE_SHORTS'));

      await _tap(tester, _key('uploader-channel-preset-p3'));

      expect(_key('uploader-account-set-selector-1'), findsOneWidget);
      expect(
          find.text('ยังใช้ช่องทางในชุด “ร้านสาม” ไม่ได้ตอนนี้ · '
              'บัญชีที่บันทึกไว้ใช้ไม่ได้แล้ว: Instagram Reels'),
          findsOneWidget);
      // Nothing is chosen, so there is nothing to save yet.
      await _tap(tester, _key('uploader-channel-preset-save'));
      expect(
          find.text('เลือกช่องทางก่อน แล้วค่อยบันทึกชุดนี้'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('with account sets off the post names no set',
        (tester) async {
      final api = _PresetApi([
        ChannelPresetResult(id: 'p1', name: 'ร้านหลัก', channels: [
          _channel('INSTAGRAM_REELS', {'shareToFeed': false},
              connectionId: 'ig1'),
          _channel('FACEBOOK_REELS', {'mode': 'publish'}, connectionId: 'fb2'),
        ]),
      ]);
      // The server switch is off: sets it still lists are ignored.
      final sets = _accountSets();
      final fixture = _Fixture(api)
        ..connections = _setConnections(sets, enabled: false)
        ..readiness = _setReadiness(sets);
      await _openChannels(tester, fixture);
      expect(_key('uploader-account-set-card'), findsNothing);

      await _tap(tester, _key('uploader-channel-preset-p1'));
      expect(_key('uploader-account-set-card'), findsNothing);
      expect(
          find.text('ใช้ชุดช่องทาง “ร้านหลัก” แล้ว · '
              'บัญชีที่บันทึกไว้ใช้ไม่ได้แล้ว: Facebook Reels'),
          findsOneWidget);

      await goToUploaderStep(tester, 3);
      await _tap(tester, _key('publish-review-confirm'));
      final post = fixture.posts.single;
      expect(post.platforms, ['INSTAGRAM_REELS']);
      expect(post.accountSet, isNull);
      expect(post.toJson().containsKey('accountSet'), isFalse);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('manage renames, replaces and deletes a set', (tester) async {
    final api = _PresetApi([
      ChannelPresetResult(id: 'p1', name: 'ร้านหลัก', channels: [
        _channel('INSTAGRAM_REELS', {'shareToFeed': true}, connectionId: 'ig1'),
      ]),
    ]);
    final fixture = _Fixture(api);
    await _openChannels(tester, fixture);

    await _tap(tester, _key('uploader-channel-presets-manage'));
    expect(find.text('1 จาก 3 ชุด'), findsOneWidget);
    await _tap(tester, _key('channel-preset-actions-p1'));
    await _tap(tester, _key('channel-preset-action-rename'));
    await tester.enterText(_key('channel-preset-name-field'), 'ร้านใหม่');
    await _tap(tester, _key('channel-preset-name-save'));
    expect(api.updated.single.$2, 'ร้านใหม่');
    expect(api.updated.single.$3.single.connectionId, 'ig1');
    expect(find.text('ร้านใหม่'), findsOneWidget);

    await _tap(tester, _key('uploader-platform-FACEBOOK_REELS'));
    await _tap(tester, _key('uploader-channel-presets-manage'));
    await _tap(tester, _key('channel-preset-actions-p1'));
    await _tap(tester, _key('channel-preset-action-replace'));
    expect(api.updated.last.$3.map((channel) => channel.platform),
        ['FACEBOOK_REELS']);
    expect(_chipSelected(tester, 'p1'), isTrue);

    await _tap(tester, _key('uploader-channel-presets-manage'));
    await _tap(tester, _key('channel-preset-actions-p1'));
    await _tap(tester, _key('channel-preset-action-delete'));
    expect(find.text('ลบชุดช่องทาง “ร้านใหม่” ไหม'), findsOneWidget);
    await tester.tap(find.text('ลบ').last);
    await tester.pumpAndSettle();
    expect(api.deleted, ['p1']);
    expect(_key('uploader-channel-preset-p1'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renaming or deleting the applied set clears its notice',
      (tester) async {
    final api = _PresetApi([
      ChannelPresetResult(id: 'p1', name: 'Reels', channels: [
        _channel('INSTAGRAM_REELS', {'shareToFeed': true}),
      ]),
      ChannelPresetResult(id: 'p2', name: 'Other', channels: [
        _channel('FACEBOOK_REELS', {'mode': 'publish'}),
      ]),
    ]);
    final fixture = _Fixture(api);
    await _openChannels(tester, fixture);

    await _tap(tester, _key('uploader-channel-preset-p1'));
    expect(find.text('ใช้ชุดช่องทาง “Reels” แล้ว'), findsOneWidget);

    // Renaming another set keeps the notice.
    await _tap(tester, _key('uploader-channel-presets-manage'));
    await _tap(tester, _key('channel-preset-actions-p2'));
    await _tap(tester, _key('channel-preset-action-rename'));
    await tester.enterText(_key('channel-preset-name-field'), 'Pages');
    await _tap(tester, _key('channel-preset-name-save'));
    expect(find.text('ใช้ชุดช่องทาง “Reels” แล้ว'), findsOneWidget);

    // Renaming the applied set drops the notice with the old name.
    await _tap(tester, _key('uploader-channel-presets-manage'));
    await _tap(tester, _key('channel-preset-actions-p1'));
    await _tap(tester, _key('channel-preset-action-rename'));
    await tester.enterText(_key('channel-preset-name-field'), 'Reels 2');
    await _tap(tester, _key('channel-preset-name-save'));
    expect(_key('uploader-channel-preset-notice'), findsNothing);

    // Applying again, then deleting it, drops the notice too.
    await _tap(tester, _key('uploader-channel-preset-p1'));
    expect(find.text('ใช้ชุดช่องทาง “Reels 2” แล้ว'), findsOneWidget);
    await _tap(tester, _key('uploader-channel-presets-manage'));
    await _tap(tester, _key('channel-preset-actions-p1'));
    await _tap(tester, _key('channel-preset-action-delete'));
    await tester.tap(find.text('ลบ').last);
    await tester.pumpAndSettle();
    expect(api.deleted, ['p1']);
    expect(_key('uploader-channel-preset-notice'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a full list hides the save chip and explains the limit',
      (tester) async {
    final api = _PresetApi([
      for (var i = 1; i <= 3; i++)
        ChannelPresetResult(id: 'p$i', name: 'ชุด $i', channels: [
          _channel('INSTAGRAM_REELS', {'shareToFeed': true}),
        ]),
    ]);
    final fixture = _Fixture(api);
    await _openChannels(tester, fixture);
    expect(_key('uploader-channel-preset-save'), findsNothing);
    expect(
        find.text(
            'บันทึกได้สูงสุด 3 ชุด ลบหรือบันทึกทับชุดเดิมได้ที่ปุ่ม "จัดการ"'),
        findsOneWidget);
    await _tap(tester, _key('uploader-channel-presets-manage'));
    expect(find.text('3 จาก 3 ชุด'), findsOneWidget);
  });

  testWidgets('an account that kept 5 sets from before still uses them all',
      (tester) async {
    // Saved while the limit was 5; the limit is 3 since 2026-11-15.
    final instagram = [
      for (final feed in [true, false])
        _channel('INSTAGRAM_REELS', {'shareToFeed': feed}, connectionId: 'ig1'),
    ];
    final facebook = [
      for (final mode in ['publish', 'pageDraft'])
        _channel('FACEBOOK_REELS', {'mode': mode}, connectionId: 'fb1'),
    ];
    final api = _PresetApi([
      for (final (i, channels) in [
        (1, [instagram[0]]),
        (2, [instagram[1]]),
        (3, [facebook[0]]),
        (4, [facebook[1]]),
        (5, [instagram[1], facebook[0]]),
      ])
        ChannelPresetResult(id: 'p$i', name: 'ชุด $i', channels: channels),
    ]);
    final fixture = _Fixture(api);
    await _openChannels(tester, fixture);
    for (var i = 1; i <= 5; i++) {
      expect(_key('uploader-channel-preset-p$i'), findsOneWidget);
    }
    expect(_key('uploader-channel-preset-save'), findsNothing);
    const fullLine = 'บันทึกได้สูงสุด 3 ชุด ลบหรือบันทึกทับชุดเดิมได้ที่ปุ่ม "จัดการ"';
    expect(find.text(fullLine), findsOneWidget);

    // The fifth set still applies.
    await _tap(tester, _key('uploader-channel-preset-p5'));
    expect(find.text('ใช้ชุดช่องทาง “ชุด 5” แล้ว'), findsOneWidget);
    expect(_chipSelected(tester, 'p5'), isTrue);

    // The manager lists every set without "5 of 3".
    await _tap(tester, _key('uploader-channel-presets-manage'));
    expect(find.text('5 ชุด'), findsOneWidget);
    expect(find.textContaining('จาก 3'), findsNothing);
    for (var i = 1; i <= 5; i++) {
      expect(_key('channel-preset-row-p$i'), findsOneWidget);
    }
    await _tap(tester, _key('channel-preset-actions-p4'));
    await _tap(tester, _key('channel-preset-action-rename'));
    await tester.enterText(_key('channel-preset-name-field'), 'ชุดสี่');
    await _tap(tester, _key('channel-preset-name-save'));
    expect(api.updated.single.$1, 'p4');
    expect(find.text('ชุดสี่'), findsOneWidget);

    await _tap(tester, _key('uploader-channel-presets-manage'));
    await _tap(tester, _key('channel-preset-actions-p5'));
    await _tap(tester, _key('channel-preset-action-replace'));
    expect(api.updated.last.$1, 'p5');

    await _tap(tester, _key('uploader-channel-presets-manage'));
    await _tap(tester, _key('channel-preset-actions-p1'));
    await _tap(tester, _key('channel-preset-action-delete'));
    await tester.tap(find.text('ลบ').last);
    await tester.pumpAndSettle();
    expect(api.deleted, ['p1']);
    expect(_key('uploader-channel-preset-p1'), findsNothing);
    // Four sets are still more than 3: no new set until two more go.
    expect(_key('uploader-channel-preset-save'), findsNothing);
    expect(find.text(fullLine), findsOneWidget);
    await _tap(tester, _key('uploader-channel-presets-manage'));
    expect(find.text('4 ชุด'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (code, count, full) in [
    ('th', '4 ชุด', 'บันทึกได้สูงสุด 3 ชุด ลบหรือบันทึกทับชุดเดิมได้ที่ปุ่ม "จัดการ"'),
    (
      'en',
      '4 channel sets',
      'You can keep up to 3 sets. Delete one or replace one in Manage.'
    ),
    (
      'vi',
      '4 bộ kênh',
      'Bạn có thể lưu tối đa 3 bộ. Hãy xóa hoặc thay một bộ trong Quản lý.'
    ),
    (
      'tl',
      '4 set ng channel',
      'Hanggang 3 set lang ang puwedeng i-save. Magbura o magpalit ng isa sa "I-manage".'
    ),
  ]) {
    testWidgets('more sets than the limit read in $code', (tester) async {
      final api = _PresetApi([
        for (var i = 1; i <= 4; i++)
          ChannelPresetResult(id: 'p$i', name: 'Set $i', channels: [
            _channel('INSTAGRAM_REELS', {'shareToFeed': true}),
          ]),
      ]);
      final fixture = _Fixture(api, locale: Locale(code));
      await _openChannels(tester, fixture);
      expect(find.text(full), findsOneWidget);
      await _tap(tester, _key('uploader-channel-presets-manage'));
      expect(find.text(count), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  group('TikTok Direct Post sets (2026-11-15)', () {
    testWidgets(
        'applying and saving one says TikTok choices are made for every clip',
        (tester) async {
      final api = _PresetApi([
        ChannelPresetResult(id: 'tt', name: 'TikTok ตรง', channels: [
          _channel('TIKTOK', {'mode': 'directPost'}, connectionId: 'tt1'),
          _channel('INSTAGRAM_REELS', {'shareToFeed': true},
              connectionId: 'ig1'),
        ]),
      ]);
      final fixture = _Fixture(api)..connect(_withTikTok());
      await _openChannels(tester, fixture);

      await _applyTikTokDirectSet(tester, 'tt');
      expect(find.text('ใช้ชุดช่องทาง “TikTok ตรง” แล้ว · $_tiktokLineTh'),
          findsOneWidget);
      // Information only: one quiet line, not a warning box.
      expect(_notice(tester).subtle, isTrue);
      expect(_key('uploader-channel-preset-notice'), findsOneWidget);

      await _saveSuggested(tester);
      expect(api.created.single.$2.first.toJson(), {
        'platform': 'TIKTOK',
        'connectionId': 'tt1',
        'settings': {'mode': 'directPost'},
      });
      expect(find.text('บันทึกชุดช่องทาง “ชุดช่องทาง 1” แล้ว\n$_tiktokLineTh'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('replacing a set with Direct Post TikTok says so too',
        (tester) async {
      final api = _PresetApi([
        ChannelPresetResult(id: 'tt', name: 'TikTok ตรง', channels: [
          _channel('TIKTOK', {'mode': 'directPost'}, connectionId: 'tt1'),
        ]),
        ChannelPresetResult(id: 'ig', name: 'Reels', channels: [
          _channel('INSTAGRAM_REELS', {'shareToFeed': true}),
        ]),
      ]);
      final fixture = _Fixture(api)..connect(_withTikTok());
      await _openChannels(tester, fixture);
      await _applyTikTokDirectSet(tester, 'tt');
      await _tap(tester, _key('uploader-channel-presets-manage'));
      await _tap(tester, _key('channel-preset-actions-ig'));
      await _tap(tester, _key('channel-preset-action-replace'));
      expect(api.updated.single.$3.single.settings, {'mode': 'directPost'});
      expect(find.text('อัปเดตชุดช่องทาง “Reels” แล้ว\n$_tiktokLineTh'),
          findsOneWidget);

      // Renaming keeps the channels as they were: nothing new to say.
      await _tap(tester, _key('uploader-channel-presets-manage'));
      await _tap(tester, _key('channel-preset-actions-tt'));
      await _tap(tester, _key('channel-preset-action-rename'));
      await tester.enterText(_key('channel-preset-name-field'), 'TikTok');
      await _tap(tester, _key('channel-preset-name-save'));
      expect(find.text('อัปเดตชุดช่องทาง “TikTok” แล้ว'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a channel left out keeps the warning and adds the TikTok part',
        (tester) async {
      final api = _PresetApi([
        ChannelPresetResult(id: 'tt', name: 'ร้านหลัก', channels: [
          _channel('TIKTOK', {'mode': 'directPost'}, connectionId: 'tt1'),
          _channel('FACEBOOK_REELS', {'mode': 'publish'},
              connectionId: 'fb-old'),
        ]),
      ]);
      final fixture = _Fixture(api)..connect(_withTikTok());
      await _openChannels(tester, fixture);
      await _tap(tester, _key('uploader-channel-preset-tt'));
      expect(
          find.text('ใช้ชุดช่องทาง “ร้านหลัก” แล้ว · '
              'บัญชีที่บันทึกไว้ใช้ไม่ได้แล้ว: Facebook Reels · $_tiktokLineTh'),
          findsOneWidget);
      expect(_notice(tester).subtle, isFalse);
      expect(_key('uploader-channel-preset-notice'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'an inbox TikTok set goes out directly while Direct Post is open',
        (tester) async {
      // Every post goes out public (2026-12-15): a set saved with a TikTok
      // draft is sent as a Direct Post, so TikTok's per-clip line shows.
      final api = _PresetApi([
        ChannelPresetResult(id: 'tt', name: 'ร่าง TikTok', channels: [
          _channel('TIKTOK', {'mode': 'inboxDraft'}, connectionId: 'tt1'),
        ]),
      ]);
      final fixture = _Fixture(api)..connect(_withTikTok());
      await _openChannels(tester, fixture);
      await _applyTikTokDirectSet(tester, 'tt');
      expect(find.text('ใช้ชุดช่องทาง “ร่าง TikTok” แล้ว · $_tiktokLineTh'),
          findsOneWidget);
      expect(_notice(tester).subtle, isTrue);
      await _saveSuggested(tester);
      expect(api.created.single.$2.single.settings, {'mode': 'directPost'});
      expect(find.text('บันทึกชุดช่องทาง “ชุดช่องทาง 1” แล้ว\n$_tiktokLineTh'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an inbox TikTok set adds nothing while Direct Post is closed',
        (tester) async {
      final api = _PresetApi([
        ChannelPresetResult(id: 'tt', name: 'ร่าง TikTok', channels: [
          _channel('TIKTOK', {'mode': 'inboxDraft'}, connectionId: 'tt1'),
        ]),
      ]);
      final fixture = _Fixture(api)..connect(_withTikTok(directPost: false));
      await _openChannels(tester, fixture);
      await _tap(tester, _key('uploader-channel-preset-tt'));
      expect(find.text('ใช้ชุดช่องทาง “ร่าง TikTok” แล้ว'), findsOneWidget);
      expect(_notice(tester).subtle, isTrue);
      await _saveSuggested(tester);
      expect(api.created.single.$2.single.settings, {'mode': 'inboxDraft'});
      expect(find.text('บันทึกชุดช่องทาง “ชุดช่องทาง 1” แล้ว'), findsOneWidget);
      expect(find.textContaining('ตามกฎของ TikTok'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('while Direct Post is closed the set sends a draft instead',
        (tester) async {
      final api = _PresetApi([
        ChannelPresetResult(id: 'tt', name: 'TikTok ตรง', channels: [
          _channel('TIKTOK', {'mode': 'directPost'}, connectionId: 'tt1'),
        ]),
      ]);
      final fixture = _Fixture(api)..connect(_withTikTok(directPost: false));
      await _openChannels(tester, fixture);
      await _tap(tester, _key('uploader-channel-preset-tt'));
      // The post goes to TikTok as a draft: nothing to choose in PostDee.
      expect(find.text('ใช้ชุดช่องทาง “TikTok ตรง” แล้ว'), findsOneWidget);
      expect(find.textContaining('ตามกฎของ TikTok'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('an older server hides the row', (tester) async {
    final api = _PresetApi([])
      ..listError = const ApiException('not found', statusCode: 404);
    final fixture = _Fixture(api);
    await _openChannels(tester, fixture);
    expect(_key('uploader-channel-presets'), findsNothing);
    expect(_key('uploader-platform-INSTAGRAM_REELS'), findsOneWidget);
  });

  testWidgets('a failed load offers reload', (tester) async {
    final api = _PresetApi([])
      ..listError = const ApiException('down', statusCode: 503);
    final fixture = _Fixture(api);
    await _openChannels(tester, fixture);
    expect(find.text('โหลดชุดช่องทางที่บันทึกไว้ไม่สำเร็จ'), findsOneWidget);
    api.listError = null;
    api.presets = [
      ChannelPresetResult(id: 'p1', name: 'ร้านหลัก', channels: [
        _channel('INSTAGRAM_REELS', {'shareToFeed': true}),
      ]),
    ];
    await _tap(tester, _key('uploader-channel-presets-retry'));
    expect(_key('uploader-channel-preset-p1'), findsOneWidget);
  });

  // Set POSTDEE_CHANNEL_PRESET_PREVIEW_DIR to write PNGs of the channels step
  // for a visual check (light, dark, long names, large text).
  for (final (name, dark, scale, locale) in [
    ('light-th', false, 1.0, 'th'),
    ('dark-th', true, 1.0, 'th'),
    ('light-th-large-text', false, 1.3, 'th'),
    ('light-en', false, 1.0, 'en'),
  ]) {
    testWidgets('preview $name', (tester) async {
      await tester.runAsync(loadOnboardingEnglishFonts);
      final api = _PresetApi([
        ChannelPresetResult(id: 'p1', name: 'ร้านหลัก', channels: [
          _channel('TIKTOK', {'mode': 'inboxDraft'}),
          _channel('INSTAGRAM_REELS', {'shareToFeed': false},
              connectionId: 'ig1'),
          _channel('FACEBOOK_REELS', {'mode': 'publish'}),
        ]),
        ChannelPresetResult(id: 'p2', name: 'ร้านสำรอง', channels: [
          _channel('YOUTUBE_SHORTS', {'visibility': 'public', 'madeForKids': false}),
        ]),
        ChannelPresetResult(
            id: 'p3',
            name: 'ชุดโปรโมชันลดราคาสุดคุ้มประจำเดือนพฤศจิกายน',
            channels: [
              _channel('INSTAGRAM_REELS', {'shareToFeed': true}),
            ]),
      ]);
      final fixture =
          _Fixture(api, locale: Locale(locale), dark: dark, scale: scale);
      await _openChannels(tester, fixture);
      await _tap(tester, _key('uploader-channel-preset-p1'));
      await tester.ensureVisible(_key('uploader-channel-presets'));
      await tester.pumpAndSettle();
      await _capture(tester, name);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (code, title, applied, appliedTikTok, saved, tiktokLine) in [
    (
      'en',
      'Saved channel sets',
      'Channel set “Reels” applied',
      'Channel set “TikTok” applied',
      'Channel set “Channel set 1” saved',
      "TikTok: choose who can view and interactions for every clip (TikTok's rules)",
    ),
    (
      'vi',
      'Bộ kênh đã lưu',
      'Đã áp dụng bộ kênh “Reels”',
      'Đã áp dụng bộ kênh “TikTok”',
      'Đã lưu bộ kênh “Bộ kênh 1”',
      'TikTok: chọn ai có thể xem và tương tác cho mỗi video (quy định của TikTok)',
    ),
    (
      'tl',
      'Mga naka-save na set ng channel',
      'Nailapat ang set ng channel na “Reels”',
      'Nailapat ang set ng channel na “TikTok”',
      'Na-save ang set ng channel na “Set ng channel 1”',
      'TikTok: piliin kung sino ang makakapanood at interactions sa bawat clip (patakaran ng TikTok)',
    ),
  ]) {
    testWidgets('copy in $code', (tester) async {
      final api = _PresetApi([
        ChannelPresetResult(id: 'p1', name: 'Reels', channels: [
          _channel('INSTAGRAM_REELS', {'shareToFeed': true}),
        ]),
        ChannelPresetResult(id: 'p2', name: 'TikTok', channels: [
          _channel('TIKTOK', {'mode': 'directPost'}, connectionId: 'tt1'),
        ]),
      ]);
      final fixture = _Fixture(api, locale: Locale(code))
        ..connect(_withTikTok());
      await _openChannels(tester, fixture);
      expect(find.text(title), findsOneWidget);
      await _tap(tester, _key('uploader-channel-preset-p1'));
      expect(find.text(applied), findsOneWidget);
      await _applyTikTokDirectSet(tester, 'p2');
      expect(find.text('$appliedTikTok · $tiktokLine'), findsOneWidget);
      await _saveSuggested(tester);
      expect(find.text('$saved\n$tiktokLine'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
