import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'uploader_channels_english_test.dart'
    show ChannelsEnglishFixture, channelEnglishConnections, channelEnglishRow;
import 'uploader_video_english_test.dart'
    show videoEnglishOwner, tapVideoEnglishControl;

/// Opens straight on the channels step, the first step of Create post, so
/// nothing is typed or chosen before the channels are read.
class _ConnectAgainFixture extends ChannelsEnglishFixture {
  _ConnectAgainFixture({super.locale});

  @override
  Future<void> openChannels(WidgetTester tester) async {
    expect(
        find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
  }
}

/// [connection] as the server lists it once the plan moved the member to
/// another posting service.
SocialConnectionResult _planChanged(SocialConnectionResult connection) =>
    SocialConnectionResult(
        platform: connection.platform,
        connected: true,
        connectionId: connection.connectionId,
        externalAccountId: connection.externalAccountId,
        displayName: connection.displayName,
        reconnectRequired: true,
        reconnectReason: socialReconnectReasonPlanChanged);

SocialPublishingConnectionReadiness _readiness(
        SocialConnectionResult connection, SocialPublishingState state) =>
    SocialPublishingConnectionReadiness(
        platform: connection.platform, state: state);

final _tikTok = channelEnglishConnections[0];
final _youTube = channelEnglishConnections[1];

Finder get _status => find.byKey(const ValueKey('uploader-channel-status'));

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
      'accounts to connect again after a plan change look like no channel '
      'is connected (owner request 2026-12-13)', (tester) async {
    final fixture = _ConnectAgainFixture()
      ..connections = [_planChanged(_tikTok), _planChanged(_youTube)]
      ..readiness = [
        _readiness(_tikTok, SocialPublishingState.reconnectRequired),
        _readiness(_youTube, SocialPublishingState.reconnectRequired),
      ];
    addTearDown(fixture.dispose);
    await fixture.mount(tester);

    // No row to tick and nothing counted as connected.
    expect(channelEnglishRow('TIKTOK'), findsNothing);
    expect(channelEnglishRow('YOUTUBE_SHORTS'), findsNothing);
    expect(find.textContaining(RegExp(r'Connected \d+/\d+ channels')), findsNothing);
    expect(find.byKey(const ValueKey('uploader-select-all-platforms')),
        findsNothing);
    expect(find.text('ร้าน TikTok ของฉัน'), findsNothing);
    // The status card asks for the accounts again and names them.
    expect(
        find.descendant(
            of: _status, matching: find.text('Connect your channels again')),
        findsOneWidget);
    expect(
        find.descendant(
            of: _status,
            matching: find.text(
                'Tap to connect TikTok, YouTube Shorts again before posting.')),
        findsOneWidget);

    // Next cannot go on without a channel.
    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    expect(
        find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'an account to connect again leaves the usable ones as they are',
      (tester) async {
    final fixture = _ConnectAgainFixture()
      ..connections = [_tikTok, _planChanged(_youTube)]
      ..readiness = [
        _readiness(_tikTok, SocialPublishingState.ready),
        _readiness(_youTube, SocialPublishingState.reconnectRequired),
      ];
    addTearDown(fixture.dispose);
    await fixture.mount(tester);

    expect(channelEnglishRow('TIKTOK'), findsOneWidget);
    expect(channelEnglishRow('YOUTUBE_SHORTS'), findsNothing);
    expect(
        find.descendant(of: _status, matching: find.text('Connected 1/4 channels')),
        findsOneWidget);
    expect(
        find.descendant(
            of: _status,
            matching: find
                .text('Tap to connect YouTube Shorts again before posting.')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final state in const [
    SocialPublishingState.reconnectRequired,
    SocialPublishingState.permissionMissing,
    SocialPublishingState.notConnected,
  ]) {
    testWidgets(
        'a ${state.name} posting check also hides the account until it is '
        'connected again', (tester) async {
      final fixture = _ConnectAgainFixture()
        ..connections = [_tikTok]
        ..readiness = [_readiness(_tikTok, state)];
      addTearDown(fixture.dispose);
      await fixture.mount(tester);

      expect(channelEnglishRow('TIKTOK'), findsNothing);
      expect(
          find.descendant(
              of: _status,
              matching:
                  find.text('Tap to connect TikTok again before posting.')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Thai sellers read the same request in Thai', (tester) async {
    final fixture = _ConnectAgainFixture(locale: const Locale('th'))
      ..connections = [_planChanged(_tikTok), _planChanged(_youTube)]
      ..readiness = [
        _readiness(_tikTok, SocialPublishingState.reconnectRequired),
        _readiness(_youTube, SocialPublishingState.reconnectRequired),
      ];
    addTearDown(fixture.dispose);
    await fixture.mount(tester);

    expect(find.textContaining('เชื่อมต่อแล้ว'), findsNothing);
    expect(
        find.descendant(
            of: _status, matching: find.text('เชื่อมช่องทางอีกครั้ง')),
        findsOneWidget);
    expect(
        find.descendant(
            of: _status,
            matching: find.text(
                'แตะเพื่อเชื่อมต่อ TikTok, YouTube Shorts อีกครั้งก่อนโพสต์')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (locale, title, line) in const [
    (
      Locale('vi'),
      'Kết nối lại các kênh của bạn',
      'Chạm để kết nối lại TikTok trước khi đăng.'
    ),
    (
      Locale('ja'),
      'チャンネルを再連携してください',
      '投稿する前に、タップしてTikTokを再連携してください。'
    ),
  ]) {
    testWidgets('${locale.languageCode} sellers get the request translated',
        (tester) async {
      final fixture = _ConnectAgainFixture(locale: locale)
        ..connections = [_planChanged(_tikTok)]
        ..readiness = [
          _readiness(_tikTok, SocialPublishingState.reconnectRequired)
        ];
      addTearDown(fixture.dispose);
      await fixture.mount(tester);

      expect(find.descendant(of: _status, matching: find.text(title)),
          findsOneWidget);
      expect(find.descendant(of: _status, matching: find.text(line)),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
