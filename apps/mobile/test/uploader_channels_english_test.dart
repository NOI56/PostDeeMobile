import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/channel_ready_test_actions.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart'
    show
        VideoEnglishFixture,
        videoEnglishOwner,
        tapVideoEnglishControl,
        revealVideoEnglishControl,
        expectVideoEnglishReadable;

const channelEnglishConnections = [
  SocialConnectionResult(
      platform: 'TIKTOK',
      connected: true,
      connectionId: 'tiktok-local',
      externalAccountId: 'tiktok-owner',
      displayName: 'ร้าน TikTok ของฉัน'),
  SocialConnectionResult(
      platform: 'YOUTUBE_SHORTS',
      connected: true,
      connectionId: 'youtube-local',
      externalAccountId: 'youtube-owner',
      displayName: 'ช่องวิดีโอภาษาไทย'),
  SocialConnectionResult(
      platform: 'INSTAGRAM_REELS',
      connected: true,
      connectionId: 'instagram-local',
      externalAccountId: 'instagram-owner',
      displayName: 'ชื่อร้าน Instagram'),
  SocialConnectionResult(
      platform: 'FACEBOOK_REELS',
      connected: true,
      connectionId: 'facebook-local',
      externalAccountId: 'facebook-page',
      displayName: 'เพจร้านค้าภาษาไทย'),
];

class ChannelsEnglishFixture extends VideoEnglishFixture {
  ChannelsEnglishFixture({super.locale, super.dark, super.scale}) {
    initialVideo = makeVideo('คลิปเลือกช่องทาง.mp4');
  }

  List<SocialConnectionResult> connections = List.of(channelEnglishConnections);
  List<SocialPublishingConnectionReadiness> readiness = [
    for (final connection in channelEnglishConnections)
      SocialPublishingConnectionReadiness(
          platform: connection.platform, state: SocialPublishingState.connected)
  ];
  Object? connectionError;
  Object? readinessError;
  Future<List<SocialConnectionResult>>? connectionGate;
  Future<List<SocialPublishingConnectionReadiness>>? readinessGate;
  Future<List<SocialConnectionResult>> Function()? respondConnections;
  int readinessReads = 0;

  /// TikTok's account options, for a test whose TikTok posts directly;
  /// null keeps the app's own loader, as before.
  TikTokPublishingOptionsResult? tikTokOptions;

  @override
  UploaderScreen screen() => UploaderScreen(
      fullScreen: true,
      draftStore: store,
      enableRevenueCatBilling: false,
      initialDraftId: initialDraftId,
      initialVideoPath: initialVideo?.path,
      initialVideoName: initialVideo?.name,
      initialVideoSizeBytes: initialVideo?.sizeBytes,
      initialVideoWidth: initialVideo?.width,
      initialVideoHeight: initialVideo?.height,
      initialVideoDurationSeconds: initialVideo?.durationSeconds,
      pickVideo: () async {
        picks++;
        return picked;
      },
      readVideoMetadata: (path) async {
        metadataReads.add(path);
        return VideoDimensions(
            width: initialVideo?.width ?? 1080,
            height: initialVideo?.height ?? 1920,
            durationSeconds: initialVideo?.durationSeconds);
      },
      probePublishMedia: probeValidPublishMedia,
      loadSubscription: () async => quota,
      loadPostQuota: () async {
        quotaReads++;
        return quota;
      },
      loadCaptionQuota: () async {
        captionQuotaReads++;
        return const CaptionQuotaResult(
            plan: 'PRO',
            quota: RealClipCaptionQuota(
                limit: 120, usedThisMonth: 0, remainingThisMonth: 120));
      },
      loadSocialConnections: () async {
        connectionReads++;
        if (connectionError != null) throw connectionError!;
        if (respondConnections != null) return respondConnections!();
        return connectionGate == null
            ? List.of(connections)
            : await connectionGate!;
      },
      loadSocialPublishingReadiness: () async {
        readinessReads++;
        if (readinessError != null) throw readinessError!;
        return readinessGate == null
            ? List.of(readiness)
            : await readinessGate!;
      },
      loadTikTokPublishingOptions:
          tikTokOptions == null ? null : () async => tikTokOptions!,
      loadTikTokDurationOptions:
          tikTokOptions == null ? null : () async => tikTokOptions!,
      createUpload: (_) async {
        apiWrites++;
        throw StateError('Unexpected upload');
      },
      uploadVideoFile: (_, __) async {
        apiWrites++;
      },
      createPost: (_) async {
        apiWrites++;
        throw StateError('Unexpected publish');
      },
      generateRealClipCaption: (_) async {
        apiWrites++;
        throw StateError('Unexpected AI');
      });

  @override
  Future<void> mount(WidgetTester tester, {bool settle = true}) async {
    await super.mount(tester, settle: settle);
    await openChannels(tester);
  }

  Future<void> openChannels(WidgetTester tester) async {
    await tapVideoEnglishControl(tester, 'uploader-progress-1');
    final caption = find.byKey(const ValueKey('uploader-caption-field'));
    await revealVideoEnglishControl(tester, caption);
    await tester.enterText(caption, 'แคปชั่นลูกค้าต้องคงเดิม #สินค้า');
    tester.testTextInput.hide();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    // Channels come before the caption, so the seller goes back to them from
    // the header; the caption's Next would run the review checks instead.
    await tapVideoEnglishControl(tester, 'uploader-progress-2');
    expect(
        find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
  }
}

Future<void> channelEnglishTap(WidgetTester tester, Finder finder) async {
  await revealVideoEnglishControl(tester, finder);
  expect(finder.hitTestable(), findsOneWidget);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> channelEnglishExpectReadable(
    WidgetTester tester, String value) async {
  final text = find.text(value);
  await revealVideoEnglishControl(tester, text);
  expectVideoEnglishReadable(tester, text);
}

Finder channelEnglishRow(String apiValue) =>
    find.byKey(ValueKey('uploader-platform-$apiValue'));

bool channelEnglishIsSelected(WidgetTester tester, String apiValue) => tester
    .widget<Semantics>(find
        .ancestor(
            of: channelEnglishRow(apiValue), matching: find.byType(Semantics))
        .first)
    .properties
    .selected!;

void main() {
  late AuthSession previous;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    previous = PostDeeAuthSessionStore.instance.session;
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: videoEnglishOwner));
  });
  tearDown(() => PostDeeAuthSessionStore.instance.signIn(previous));

  testWidgets(
      'English channels identify all connected destinations without rewriting names',
      (tester) async {
    final fixture = ChannelsEnglishFixture();
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('uploader-step-platforms')),
            matching: find.text('Choose channels')),
        findsOneWidget);
    expect(find.text('Connected 4/4 channels'), findsOneWidget);
    // The gray line under the count repeated the step title (owner decision
    // 2026-12-01).
    expect(find.text('Choose only the channels for this post.'), findsNothing);
    expect(find.text('Check again'), findsOneWidget);
    for (final connection in channelEnglishConnections) {
      expect(channelEnglishRow(connection.platform), findsOneWidget);
      expect(find.text(connection.displayName!), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('uploader-platform-SHOPEE_VIDEO')),
        findsNothing);
    expect(find.byKey(const ValueKey('uploader-platform-LAZADA_VIDEO')),
        findsNothing);
    expect(fixture.connectionReads, 1);
    expect(fixture.readinessReads, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'stored channel load failure changes language without another request',
      (tester) async {
    final fixture = ChannelsEnglishFixture(locale: const Locale('th'))
      ..connectionError = StateError('local fake offline');
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    expect(find.text('ตรวจสอบช่องทางที่เชื่อมต่อไม่สำเร็จ ลองใหม่อีกครั้ง'),
        findsOneWidget);
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(find.text('Could not check connected channels. Please try again.'),
        findsOneWidget);
    expect(
        find.text("Couldn't check your connected accounts yet. Try again before posting."),
        findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    // The failed read was retried once automatically; the language change
    // sends nothing more.
    expect(fixture.connectionReads, 2);
    expect(fixture.readinessReads, 0);
    expect(fixture.store.savedRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'English select all and clear all change only the chosen channels',
      (tester) async {
    final fixture = ChannelsEnglishFixture();
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    expect(find.text('Select all'), findsOneWidget);
    expect(find.text('Clear all'), findsOneWidget);
    await tapVideoEnglishControl(tester, 'uploader-select-all-platforms');
    for (final connection in channelEnglishConnections) {
      expect(channelEnglishIsSelected(tester, connection.platform), isTrue);
    }
    expect(find.text('Channel settings'), findsNWidgets(4));
    await tapVideoEnglishControl(tester, 'uploader-clear-all-platforms');
    for (final connection in channelEnglishConnections) {
      expect(channelEnglishIsSelected(tester, connection.platform), isFalse);
    }
    expect(find.text('Channel settings'), findsNothing);
    expect(fixture.connectionReads, 1);
    expect(fixture.store.savedRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'English loading keeps the request pending and accepts its result once',
      (tester) async {
    final pending = Completer<List<SocialConnectionResult>>();
    final fixture = ChannelsEnglishFixture()..connectionGate = pending.future;
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    expect(find.text('Checking channels...'), findsOneWidget);
    expect(find.text('Please wait'),
        findsOneWidget);
    expect(channelEnglishRow('TIKTOK'), findsNothing);
    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    expect(
        find.text('Checking connected channels. Please wait.'), findsOneWidget);
    fixture.language.value = const Locale('th');
    await tester.pumpAndSettle();
    expect(find.text('กำลังตรวจสอบช่องทาง...'), findsOneWidget);
    expect(fixture.connectionReads, 1);
    fixture.language.value = const Locale('en');
    pending.complete(channelEnglishConnections);
    await tester.pumpAndSettle();
    expect(find.text('Connected 4/4 channels'), findsOneWidget);
    expect(fixture.connectionReads, 1);
    expect(fixture.readinessReads, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'empty channels explain connection requirements without future providers',
      (tester) async {
    final fixture = ChannelsEnglishFixture()..connections = [];
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    expect(find.text('No channels connected'), findsOneWidget);
    expect(find.text('Connect your social accounts before posting.'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-select-all-platforms')),
        findsNothing);
    for (final connection in channelEnglishConnections) {
      expect(channelEnglishRow(connection.platform), findsNothing);
    }
    expect(find.text('Shopee Video'), findsNothing);
    expect(find.text('Lazada Video'), findsNothing);
    expect(fixture.connectionReads, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'English retry replaces a failed read without selecting or sending',
      (tester) async {
    final fixture = ChannelsEnglishFixture()
      ..connectionError = StateError('offline');
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    fixture.connectionError = null;
    await tapVideoEnglishControl(tester, 'uploader-retry-connections');
    expect(find.text('Could not check connected channels. Please try again.'),
        findsNothing);
    expect(find.text('Connected 4/4 channels'), findsOneWidget);
    for (final connection in channelEnglishConnections) {
      expect(channelEnglishIsSelected(tester, connection.platform), isFalse);
    }
    // Two failed reads (one automatic retry), then the member's retry.
    expect(fixture.connectionReads, 3);
    expect(fixture.readinessReads, 1);
    expect(fixture.store.savedRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'no selection remains on channels and stored validation follows locale',
      (tester) async {
    final fixture = ChannelsEnglishFixture(locale: const Locale('th'));
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    expect(find.text('เชื่อมและเลือกอย่างน้อย 1 ช่องทางก่อน'), findsOneWidget);
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(find.text('Connect and select at least 1 channel first.'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-step-review')), findsNothing);
    expect(fixture.connectionReads, 1);
    expect(fixture.store.savedRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'one connected channel is counted out of the listed channels and ignores disconnected entries',
      (tester) async {
    final fixture = ChannelsEnglishFixture()
      ..connections = [
        channelEnglishConnections.first,
        const SocialConnectionResult(
            platform: 'YOUTUBE_SHORTS', connected: false),
        const SocialConnectionResult(
            platform: 'FUTURE_PROVIDER', connected: true),
      ];
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    expect(find.text('Connected 1/4 channels'), findsOneWidget);
    expect(channelEnglishRow('TIKTOK'), findsOneWidget);
    expect(channelEnglishRow('YOUTUBE_SHORTS'), findsNothing);
    expect(find.text('Connected 4/4 channels'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('account names matching app copy and external identity stay raw',
      (tester) async {
    final fixture = ChannelsEnglishFixture()
      ..connections = const [
        SocialConnectionResult(
            platform: 'TIKTOK',
            connected: true,
            displayName: 'ยังยืนยันบัญชีไม่ได้',
            externalAccountId: 'tiktok-owner'),
        SocialConnectionResult(
            platform: 'YOUTUBE_SHORTS',
            connected: true,
            displayName: '  ',
            externalAccountId: 'บัญชี-ต้องตั้งค่า'),
      ];
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    expect(find.text('ยังยืนยันบัญชีไม่ได้'), findsOneWidget);
    expect(find.text('บัญชี-ต้องตั้งค่า'), findsOneWidget);
    expect(find.text("Couldn't read the account name yet"), findsNothing);
    fixture.language.value = const Locale('th');
    await tester.pumpAndSettle();
    expect(find.text('ยังยืนยันบัญชีไม่ได้'), findsOneWidget);
    expect(find.text('บัญชี-ต้องตั้งค่า'), findsOneWidget);
    expect(fixture.connectionReads, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'missing destination identity blocks Next with localized guidance',
      (tester) async {
    final fixture = ChannelsEnglishFixture()
      ..connections = const [
        SocialConnectionResult(platform: 'TIKTOK', connected: true)
      ];
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    expect(find.text("Couldn't read the account name yet"), findsOneWidget);
    await channelEnglishTap(tester, channelEnglishRow('TIKTOK'));
    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    expect(
        find.text(
            "Couldn't check which account or Page this goes to. Tap “Check again” or connect it again."),
        findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-step-review')), findsNothing);
    expect(fixture.connectionReads, 1);
    expect(fixture.store.savedRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final status in const {
    SocialPublishingState.ready: 'Ready to post · checked',
    SocialPublishingState.connected:
        "Connected, but can't confirm posting yet",
    SocialPublishingState.reconnectRequired:
        'Reconnect this account before posting',
    SocialPublishingState.permissionMissing:
        "This account hasn't allowed PostDee to post. Connect it again.",
    SocialPublishingState.notConnected:
        'This channel is not connected. Reconnect it.',
    SocialPublishingState.unavailable:
        "Couldn't check whether posting is allowed. Please try again.",
  }.entries) {
    testWidgets(
        'English ${status.key.name} readiness preserves its publishing distinction',
        (tester) async {
      final fixture = ChannelsEnglishFixture()
        ..connections = [channelEnglishConnections.first]
        ..readiness = [
          SocialPublishingConnectionReadiness(
              platform: 'TIKTOK', state: status.key)
        ];
      addTearDown(fixture.dispose);
      await fixture.mount(tester);
      // A ready channel shows no readiness line; only a channel that needs
      // attention says so (owner decision 2026-12-01). An account that must
      // be connected again is not offered at all: the status card asks for
      // it instead (owner request 2026-12-13).
      final ready = status.key == SocialPublishingState.ready;
      final connectAgain = const {
        SocialPublishingState.reconnectRequired,
        SocialPublishingState.permissionMissing,
        SocialPublishingState.notConnected,
      }.contains(status.key);
      expect(find.text(status.value),
          ready || connectAgain ? findsNothing : findsOneWidget);
      expect(
          find.byKey(const ValueKey('uploader-channel-readiness-TIKTOK')),
          ready || connectAgain ? findsNothing : findsOneWidget);
      if (connectAgain) {
        expect(channelEnglishRow('TIKTOK'), findsNothing);
        expect(find.text('Tap to connect TikTok again before posting.'),
            findsOneWidget);
      } else if (status.key != SocialPublishingState.ready &&
          status.key != SocialPublishingState.connected) {
        await channelEnglishTap(tester, channelEnglishRow('TIKTOK'));
        await tapVideoEnglishControl(tester, 'uploader-wizard-next');
        expect(find.text('TikTok: ${status.value}'), findsOneWidget);
        expect(
            find.byKey(const ValueKey('uploader-step-review')), findsNothing);
      }
      expect(fixture.readinessReads, 1);
      expect(fixture.store.savedRequests, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'legacy readiness route remains unverified rather than claiming permission',
      (tester) async {
    final fixture = ChannelsEnglishFixture()
      ..connections = [channelEnglishConnections.first]
      ..readinessError = const ApiException('old route', statusCode: 404);
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    expect(find.text("Connected, but can't confirm posting yet"),
        findsOneWidget);
    expect(find.text('Ready to post · checked'), findsNothing);
    expect(fixture.connectionReads, 1);
    expect(fixture.readinessReads, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'unknown readiness errors use safe English copy and still block Next',
      (tester) async {
    const raw = 'ข้อมูลผู้ให้บริการจำลองที่ไม่อยู่ในแค็ตตาล็อก provider-17';
    final fixture = ChannelsEnglishFixture()
      ..connections = [channelEnglishConnections.first]
      ..readinessError = const ApiException(raw, statusCode: 400);
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    expect(
        find.text(
            "Couldn't check whether posting is allowed. Tap “Check again” before posting."),
        findsOneWidget);
    expect(find.text(raw), findsNothing);
    await channelEnglishTap(tester, channelEnglishRow('TIKTOK'));
    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    expect(
        find.text(
            "Couldn't check whether posting is allowed. Tap “Check again” before posting."),
        findsNWidgets(2));
    fixture.language.value = const Locale('th');
    await tester.pumpAndSettle();
    expect(find.text(raw), findsNWidgets(2));
    expect(fixture.readinessReads, 1);
    expect(find.byKey(const ValueKey('uploader-step-review')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stored readiness fallback changes locale without checking again',
      (tester) async {
    final fixture = ChannelsEnglishFixture(locale: const Locale('th'))
      ..connections = [channelEnglishConnections.first]
      ..readinessError = StateError('fake offline');
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    expect(find.text('ยังตรวจไม่ได้ว่าโพสต์ได้ไหม กด “ตรวจอีกครั้ง” ก่อนโพสต์'),
        findsOneWidget);
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(
        find.text(
            "Couldn't check whether posting is allowed. Tap “Check again” before posting."),
        findsOneWidget);
    expect(fixture.readinessReads, 1);
    expect(fixture.connectionReads, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'provider HTML remains sanitized by the existing readiness error policy',
      (tester) async {
    const raw = '<html>ข้อมูลผู้ให้บริการที่ไม่ควรแสดง</html>';
    final fixture = ChannelsEnglishFixture()
      ..connections = [channelEnglishConnections.first]
      ..readinessError = const ApiException(raw, statusCode: 400);
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    expect(find.text(raw), findsNothing);
    expect(
        find.text(
            "Couldn't check whether posting is allowed. Tap “Check again” before posting."),
        findsOneWidget);
    expect(fixture.readinessReads, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stored timeout readiness follows locale without checking again',
      (tester) async {
    final fixture = ChannelsEnglishFixture(locale: const Locale('th'))
      ..connections = [channelEnglishConnections.first]
      ..readinessError = TimeoutException('local fake timeout');
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    expect(
        find.text('ระบบตอบกลับช้าเกินไป กรุณาลองใหม่อีกครั้ง'), findsOneWidget);
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(find.text('The request took too long. Please try again.'),
        findsOneWidget);
    expect(fixture.readinessReads, 1);
    expect(fixture.connectionReads, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('changed channel binding stays blocked after changing language',
      (tester) async {
    final fixture = ChannelsEnglishFixture(locale: const Locale('th'))
      ..connections = [channelEnglishConnections.first]
      ..readiness = const [
        SocialPublishingConnectionReadiness(
            platform: 'TIKTOK',
            connectionId: 'different-tiktok-account',
            state: SocialPublishingState.ready)
      ];
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    await channelEnglishTap(tester, channelEnglishRow('TIKTOK'));
    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(
        find.text(
            'The TikTok account has changed. Refresh channels and review your settings again.'),
        findsNWidgets(2));
    expect(find.byKey(const ValueKey('uploader-step-review')), findsNothing);
    expect(fixture.connectionReads, 1);
    expect(fixture.readinessReads, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Select all chooses every channel; the clip step names the ones the '
      'video is too long for', (tester) async {
    // The channels step says nothing about length (owner decision
    // 2026-12-07); the clip step does.
    final fixture = ChannelsEnglishFixture();
    fixture.initialVideo = fixture.makeVideo('คลิปยาว.mp4', duration: 200);
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    expect(find.text('Select all'), findsOneWidget);
    expect(find.text('Select all that fit this clip'), findsNothing);
    expect(find.textContaining('This video cannot be posted to this channel'),
        findsNothing);
    for (final platform in ['YOUTUBE_SHORTS', 'FACEBOOK_REELS']) {
      expect(find.byKey(ValueKey('uploader-platform-duration-$platform')),
          findsNothing);
      expect(find.byKey(ValueKey('uploader-platform-trim-hint-$platform')),
          findsNothing);
    }
    expect(find.text('Tap to trim to fit'), findsNothing);
    await tapVideoEnglishControl(tester, 'uploader-select-all-platforms');
    for (final platform in [
      'TIKTOK',
      'YOUTUBE_SHORTS',
      'INSTAGRAM_REELS',
      'FACEBOOK_REELS',
    ]) {
      expect(channelEnglishIsSelected(tester, platform), isTrue,
          reason: platform);
    }
    expect(find.byKey(const ValueKey('video-trim-choice-sheet')), findsNothing);
    // Next asks the chosen channels' own settings, then goes on to the clip
    // step, whose Next names the first channel the video is too long for
    // and the long-clip box below.
    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    await answerChannelSettingsSheets(tester);
    expect(find.byKey(const ValueKey('uploader-step-body-0')), findsOneWidget);
    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    expect(find.byKey(const ValueKey('uploader-step-body-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-step-body-1')), findsNothing);
    expect(
        find.textContaining(RegExp(
            r'^YouTube Shorts requires a video no longer than 3 minutes\. '
            r'Choose “.+” below, or choose another video\.$')),
        findsOneWidget);
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'refresh preserves an unavailable draft selection until the user clears it',
      (tester) async {
    final fixture = ChannelsEnglishFixture();
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    await channelEnglishTap(tester, channelEnglishRow('TIKTOK'));
    fixture.connections = channelEnglishConnections.skip(1).toList();
    await tapVideoEnglishControl(
        tester, 'uploader-refresh-publishing-readiness');
    expect(find.text('Selected in this draft but not connected: TikTok'),
        findsOneWidget);
    expect(channelEnglishRow('TIKTOK'), findsNothing);
    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    expect(
        find.text('This draft includes channels that are not connected: '
            'TikTok. Connect them or remove them from this post.'),
        findsOneWidget);
    expect(find.text('Connect and select at least 1 channel first.'),
        findsNothing);
    await tapVideoEnglishControl(tester, 'uploader-select-all-platforms');
    await tapVideoEnglishControl(tester, 'uploader-clear-all-platforms');
    expect(find.text('Selected in this draft but not connected: TikTok'),
        findsNothing);
    expect(fixture.connectionReads, 2);
    expect(fixture.store.savedRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'selected API values and raw caption survive locale changes and draft saving',
      (tester) async {
    final fixture = ChannelsEnglishFixture();
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    await tapVideoEnglishControl(tester, 'uploader-select-all-platforms');
    fixture.language.value = const Locale('th');
    await tester.pumpAndSettle();
    for (final connection in channelEnglishConnections) {
      expect(channelEnglishIsSelected(tester, connection.platform), isTrue);
      expect(find.text(connection.displayName!), findsOneWidget);
    }
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    await tapVideoEnglishControl(tester, 'uploader-save-draft-button');
    final saved = fixture.store.savedRequests.single;
    expect(saved.caption, 'แคปชั่นลูกค้าต้องคงเดิม #สินค้า');
    expect(saved.platformApiValues,
        {'TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'});
    expect(
        saved.platformSettings.tiktokPublishMode, TikTokPublishMode.inboxDraft);
    // Every post goes out public (owner decision 2026-12-15).
    expect(saved.platformSettings.youtubeVisibility, YouTubeVisibility.public);
    expect(saved.platformSettings.instagramShareToFeed, isTrue);
    expect(saved.platformSettings.facebookPublishMode,
        FacebookPublishMode.publish);
    expect(fixture.connectionReads, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'late connection results cannot populate channels after an owner change',
      (tester) async {
    final pending = Completer<List<SocialConnectionResult>>();
    final fixture = ChannelsEnglishFixture()..connectionGate = pending.future;
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'different-owner'));
    pending.complete(channelEnglishConnections);
    await tester.pumpAndSettle();
    for (final connection in channelEnglishConnections) {
      expect(find.text(connection.displayName!), findsNothing);
    }
    expect(fixture.connectionReads, 1);
    expect(fixture.readinessReads, 0);
    expect(fixture.store.savedRequests, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('plain MaterialApp retains the Thai channels fallback',
      (tester) async {
    final fixture = ChannelsEnglishFixture();
    addTearDown(fixture.dispose);
    await tester
        .pumpWidget(MaterialApp(home: Scaffold(body: fixture.screen())));
    await tester.pumpAndSettle();
    await fixture.openChannels(tester);
    expect(find.text('เชื่อมต่อแล้ว 4/4 ช่องทาง'), findsOneWidget);
    expect(find.text('เลือกทั้งหมด'), findsOneWidget);
    expect(find.text('ล้างทั้งหมด'), findsOneWidget);
    expect(find.text('Choose only the channels for this post.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    testWidgets(
        'narrow 2x channels keep destinations and validation controls readable ${dark ? 'dark' : 'light'}',
        (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fixture = ChannelsEnglishFixture(dark: dark, scale: 2);
      // TikTok posts directly on an account that lets the seller pick who
      // can view, the one answer a channel cannot be set up with when chosen
      // (owner decision 2026-12-17), so it gives a validation to read.
      final revision = 'a' * 64;
      bool tikTok(SocialConnectionResult connection) =>
          connection.platform == 'TIKTOK';
      fixture.connections = [
        for (final connection in channelEnglishConnections)
          SocialConnectionResult(
              platform: connection.platform,
              connected: true,
              connectionId: connection.connectionId,
              connectionRevision: tikTok(connection) ? revision : null,
              directPostEnabled: tikTok(connection),
              externalAccountId: connection.externalAccountId,
              displayName:
                  '${connection.displayName} ชื่อบัญชีลูกค้ายาวที่ต้องอ่านได้ครบ')
      ];
      fixture.readiness = [
        for (final connection in fixture.connections)
          SocialPublishingConnectionReadiness(
              platform: connection.platform,
              state: SocialPublishingState.connected,
              connectionId: tikTok(connection) ? connection.connectionId : null,
              connectionRevision: connection.connectionRevision)
      ];
      fixture.tikTokOptions = TikTokPublishingOptionsResult(
        connectionId: 'tiktok-local',
        creatorInfoRevision: revision,
        creatorInfo: const TikTokCreatorInfo(
          creatorAvatarUrl: '',
          creatorUsername: 'tiktok-owner',
          creatorNickname: 'ร้าน TikTok ของฉัน',
          privacyLevelOptions: [TikTokPrivacyLevel.selfOnly],
          commentDisabled: false,
          duetDisabled: false,
          stitchDisabled: false,
          maxVideoPostDurationSec: 600,
        ),
      );
      addTearDown(fixture.dispose);
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
      await fixture.mount(tester);
      await channelEnglishExpectReadable(tester, 'Connected 4/4 channels');
      await channelEnglishExpectReadable(
          tester, 'Check again');
      await channelEnglishExpectReadable(tester, 'Select all');
      for (final connection in fixture.connections) {
        await channelEnglishExpectReadable(tester, connection.displayName!);
        final readiness = find.byKey(
            ValueKey('uploader-channel-readiness-${connection.platform}'));
        await revealVideoEnglishControl(tester, readiness);
        expectVideoEnglishReadable(
            tester,
            find
                    .descendant(of: readiness, matching: find.byType(Text))
                    .evaluate()
                    .isEmpty
                ? readiness
                : find.descendant(of: readiness, matching: find.byType(Text)));
      }
      await tapVideoEnglishControl(tester, 'uploader-select-all-platforms');
      // Every chosen channel is set up at once; TikTok asks who can view,
      // closed unanswered here.
      expect(tikTokAudienceQuestion, findsOneWidget);
      await closeTikTokAudienceQuestion(tester);
      for (final platform
          in channelEnglishConnections.map((value) => value.platform)) {
        final settings =
            find.byKey(ValueKey('uploader-platform-settings-$platform'));
        await revealVideoEnglishControl(tester, settings);
        expect(settings.hitTestable(), findsOneWidget);
        expectVideoEnglishReadable(
            tester,
            find.descendant(
                of: settings, matching: find.text('Channel settings')));
      }
      expect(channelEnglishIsSelected(tester, 'TIKTOK'), isTrue);
      expect(channelEnglishIsSelected(tester, 'YOUTUBE_SHORTS'), isTrue);
      expect(channelEnglishIsSelected(tester, 'FACEBOOK_REELS'), isTrue);
      // YouTube was set up with its two answers when chosen, so nothing
      // marks it.
      expect(
          find.byKey(
              const ValueKey('uploader-platform-validation-YOUTUBE_SHORTS')),
          findsNothing);
      // Channels' own Next opens TikTok's missing answer, and closing it
      // unsaved keeps the seller here with that answer revealed.
      await tapVideoEnglishControl(tester, 'uploader-wizard-next');
      expect(find.byKey(const ValueKey('uploader-platform-settings-sheet')),
          findsOneWidget);
      await channelEnglishTap(tester,
          find.byKey(const ValueKey('uploader-platform-settings-cancel')));
      expect(find.byKey(const ValueKey('uploader-step-body-2')),
          findsOneWidget);
      final validation =
          find.byKey(const ValueKey('uploader-platform-validation-TIKTOK'));
      expect(
          tester.widget<Semantics>(validation).properties.liveRegion, isTrue);
      await channelEnglishExpectReadable(
          tester, 'Choose who can view this TikTok video.');
      await channelEnglishTap(tester,
          find.byKey(const ValueKey('uploader-platform-settings-TIKTOK')));
      expect(find.byKey(const ValueKey('uploader-platform-settings-sheet')),
          findsOneWidget);
      await channelEnglishTap(tester,
          find.byKey(const ValueKey('uploader-platform-settings-cancel')));
      expect(channelEnglishIsSelected(tester, 'TIKTOK'), isTrue);
      await tapVideoEnglishControl(tester, 'uploader-clear-all-platforms');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'narrow 2x loading failure and retry remain readable ${dark ? 'dark' : 'light'}',
        (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final pending = Completer<List<SocialConnectionResult>>();
      final fixture = ChannelsEnglishFixture(dark: dark, scale: 2)
        ..connectionGate = pending.future;
      addTearDown(fixture.dispose);
      await fixture.mount(tester);
      await channelEnglishExpectReadable(tester, 'Checking channels...');
      await channelEnglishExpectReadable(
          tester, 'Please wait');
      await tapVideoEnglishControl(tester, 'uploader-wizard-next');
      await channelEnglishExpectReadable(
          tester, 'Checking connected channels. Please wait.');
      pending.completeError(StateError('local fake offline'));
      await tester.pumpAndSettle();
      await channelEnglishExpectReadable(
          tester, 'Could not check connected channels. Please try again.');
      await channelEnglishExpectReadable(
          tester, "Couldn't check your connected accounts yet. Try again before posting.");
      await channelEnglishExpectReadable(tester, 'Try again');
      fixture.connectionGate = null;
      fixture.connections = [];
      await tapVideoEnglishControl(tester, 'uploader-retry-connections');
      await channelEnglishExpectReadable(tester, 'No channels connected');
      await channelEnglishExpectReadable(
          tester, 'Connect your social accounts before posting.');
      // Two failed reads (one automatic retry), then the member's retry.
      expect(fixture.connectionReads, 3);
      expect(tester.takeException(), isNull);
    });
  }
}
