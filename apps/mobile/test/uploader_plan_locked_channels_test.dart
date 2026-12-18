import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/uploader/channel_presets.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart'
    show VideoEnglishFixture, videoEnglishOwner;

// Free plan on its own posting service (2026-12-01): a Basic member's
// Instagram and Facebook read `planLocked`. The channels step never offers
// them; it lists them as locked rows that open the plans, presets skip them
// with a short notice, and a post refused with PLAN_PLATFORM_NOT_INCLUDED
// offers the plans. Without the field the step is unchanged.

final _rev = 'a' * 64;

SocialConnectionResult _account(String platform, String id,
        {bool planLocked = false}) =>
    SocialConnectionResult(
      platform: platform,
      connected: true,
      connectionId: id,
      connectionRevision: _rev,
      displayName: '@$id',
      externalAccountId: 'ext-$id',
      planLocked: planLocked,
    );

SocialPublishingConnectionReadiness _ready(SocialConnectionResult account) =>
    SocialPublishingConnectionReadiness(
      platform: account.platform,
      state: SocialPublishingState.connected,
      connectionId: account.connectionId,
      connectionRevision: account.connectionRevision,
    );

/// YouTube can post; Instagram still holds an account but is locked;
/// Facebook is locked and not connected.
List<SocialConnectionResult> _lockedMember() => [
      _account('YOUTUBE_SHORTS', 'yt1'),
      _account('INSTAGRAM_REELS', 'ig1', planLocked: true),
      const SocialConnectionResult(
          platform: 'FACEBOOK_REELS', connected: false, planLocked: true),
    ];

/// The same accounts while the server sends no lock (the switch off).
List<SocialConnectionResult> _unlockedMember() => [
      _account('YOUTUBE_SHORTS', 'yt1'),
      _account('INSTAGRAM_REELS', 'ig1'),
      const SocialConnectionResult(platform: 'FACEBOOK_REELS', connected: false),
    ];

class _PresetApi implements ChannelPresetApi {
  _PresetApi(this.presets);

  final List<ChannelPresetResult> presets;

  @override
  Future<ChannelPresetListResult> list() async =>
      ChannelPresetListResult(presets: presets, limit: 3);

  @override
  Future<ChannelPresetResult> create(
          {required String name,
          required List<ChannelPresetChannel> channels}) =>
      throw UnimplementedError();

  @override
  Future<ChannelPresetResult> update(String presetId,
          {required String name,
          required List<ChannelPresetChannel> channels}) =>
      throw UnimplementedError();

  @override
  Future<void> delete(String presetId) => throw UnimplementedError();
}

class _Fixture extends VideoEnglishFixture {
  _Fixture({List<ChannelPresetResult> presets = const []})
      : presetApi = _PresetApi(presets),
        super(locale: const Locale('th')) {
    initialVideo = makeVideo('locked.mp4');
  }

  final _PresetApi presetApi;
  List<SocialConnectionResult> connections = _lockedMember();
  int paywallOpens = 0;
  Object? postError;
  final posts = <CreatePostRequest>[];

  @override
  UploaderScreen screen() => UploaderScreen(
      fullScreen: true,
      draftStore: store,
      enableRevenueCatBilling: false,
      channelPresetApi: presetApi,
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
      loadSocialConnections: () async {
        connectionReads++;
        return connections;
      },
      loadSocialPublishingReadiness: () async => [
            for (final account in connections)
              if (account.connected) _ready(account),
          ],
      checkPublishingReadiness: () async {},
      openPaywall: (_) async => paywallOpens += 1,
      createUpload: (_) async => const UploadResult(
          id: 'upload',
          videoS3Key: 'uploads/locked/video.mp4',
          storageProvider: 'mock'),
      uploadVideoFile: (_, __) async {},
      createPost: (request) async {
        posts.add(request);
        final error = postError;
        if (error != null) throw error;
        return QueuedPostResult(
            id: 'post',
            videoS3Key: request.videoS3Key,
            platforms: request.platforms,
            status: 'QUEUED');
      });
}

Finder _key(String key) => find.byKey(ValueKey(key));

String _plain(String text) =>
    text.replaceAll(postDeeWordJoiner, '').replaceAll(' ', ' ');

Finder _text(String value) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        _plain(widget.data ?? widget.textSpan?.toPlainText() ?? '') == value,
    description: 'text "$value"');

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

  testWidgets('locked channels cannot be chosen and open the plans',
      (tester) async {
    final fixture = _Fixture();
    await _openChannels(tester, fixture);

    // Only YouTube is a choice; Instagram's account is not offered.
    expect(_key('uploader-platform-row-YOUTUBE_SHORTS'), findsOneWidget);
    expect(_key('uploader-platform-row-INSTAGRAM_REELS'), findsNothing);
    expect(_key('uploader-platform-INSTAGRAM_REELS'), findsNothing);
    expect(_text('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);

    expect(_key('uploader-plan-locked-channels'), findsOneWidget);
    for (final platform in ['INSTAGRAM_REELS', 'FACEBOOK_REELS']) {
      expect(_key('uploader-platform-locked-row-$platform'), findsOneWidget);
      expect(
          find.descendant(
              of: _key('uploader-platform-locked-note-$platform'),
              matching: find.byType(RichText)),
          findsOneWidget);
    }
    expect(_text('ใช้ได้เมื่อสมัครแพ็กเกจ'), findsNWidgets(2));
    expect(_key('uploader-platform-locked-row-YOUTUBE_SHORTS'), findsNothing);

    // "Select all" takes only what can post.
    await _tap(tester, _key('uploader-select-all-platforms'));
    expect(_key('uploader-platform-locked-row-INSTAGRAM_REELS'), findsOneWidget);

    final reads = fixture.connectionReads;
    await _tap(tester, _key('uploader-platform-locked-row-INSTAGRAM_REELS'));
    expect(fixture.paywallOpens, 1);
    // What the plan allows is read again after the plans close.
    expect(fixture.connectionReads, greaterThan(reads));
    expect(tester.takeException(), isNull);
  });

  testWidgets('without planLocked the step is unchanged', (tester) async {
    final fixture = _Fixture()..connections = _unlockedMember();
    await _openChannels(tester, fixture);

    expect(_key('uploader-platform-row-INSTAGRAM_REELS'), findsOneWidget);
    expect(_key('uploader-plan-locked-channels'), findsNothing);
    expect(find.byKey(const ValueKey('uploader-platform-locked-row-FACEBOOK_REELS')),
        findsNothing);
    expect(_text('เชื่อมต่อแล้ว 2/4 ช่องทาง'), findsOneWidget);
  });

  testWidgets('a channel set skips a locked channel with a short notice',
      (tester) async {
    final fixture = _Fixture(presets: const [
      ChannelPresetResult(id: 'p1', name: 'ทุกช่องทาง', channels: [
        ChannelPresetChannel(
            platform: 'YOUTUBE_SHORTS',
            connectionId: 'yt1',
            settings: {'visibility': 'public', 'madeForKids': false}),
        ChannelPresetChannel(
            platform: 'INSTAGRAM_REELS',
            connectionId: 'ig1',
            settings: {'shareToFeed': true}),
      ]),
    ]);
    await _openChannels(tester, fixture);

    await _tap(tester, _key('uploader-channel-preset-p1'));
    expect(
        find.text('ใช้ชุดช่องทาง “ทุกช่องทาง” แล้ว · '
            'ใช้ได้เมื่อสมัครแพ็กเกจ: Instagram Reels'),
        findsOneWidget);
    expect(_key('uploader-platform-INSTAGRAM_REELS'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a post refused for the plan offers the plans', (tester) async {
    // The app still thinks Instagram can post; the server says otherwise.
    final fixture = _Fixture()
      ..connections = _unlockedMember()
      ..postError = const ApiException('This platform needs a paid plan',
          statusCode: 403, code: planPlatformNotIncludedCode);
    await _openChannels(tester, fixture);
    await _tap(tester, _key('uploader-platform-INSTAGRAM_REELS'));
    fixture.connections = _lockedMember();

    await goToUploaderStep(tester, 3);
    await _tap(tester, _key('publish-review-confirm'));
    expect(fixture.posts, hasLength(1));

    expect(find.text(planPlatformNotIncludedMessage), findsWidgets);
    final plans = find.text('ดูแพ็กเกจ');
    expect(plans, findsOneWidget);
    expect(find.text('กลับไปตรวจสอบ'), findsOneWidget);
    await _tap(tester, plans);
    expect(fixture.paywallOpens, 1);
    // The channels were read again, so Instagram now shows as locked.
    await goToUploaderStep(tester, 2);
    await tester.pumpAndSettle();
    expect(_key('uploader-platform-locked-row-INSTAGRAM_REELS'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
