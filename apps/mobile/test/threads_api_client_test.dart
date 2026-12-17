import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';

// Threads (2026-12-01) in the API client. Plain tests: a widget test binding
// would answer every HTTP request with 400.

/// Answers every request with [body] and records each request's headers.
Future<(HttpServer, List<HttpHeaders>)> _server(Map<String, Object?> body,
    {int status = 200}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final headers = <HttpHeaders>[];
  server.listen((request) async {
    headers.add(request.headers);
    await request.drain<void>();
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    await request.response.close();
  });
  return (server, headers);
}

PostDeeApiClient _client(HttpServer server) => PostDeeApiClient(
      baseUrl: 'http://${server.address.address}:${server.port}',
      authTokenProvider: () async => 'test-token',
    );

Map<String, Object?> _entry(String platform, {bool connected = false}) => {
      'platform': platform,
      'connected': connected,
      if (connected) 'connectionId': 'conn-$platform',
    };

const _fourPlatforms = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS'
];

void main() {
  group('API client', () {
    test('every API request names Threads in the platforms header', () async {
      final (server, headers) = await _server({
        'status': 'ok',
        'connections': [
          for (final platform in [..._fourPlatforms, 'THREADS'])
            _entry(platform, connected: platform == 'THREADS'),
        ],
      });
      addTearDown(() => server.close(force: true));
      final connections = await _client(server).listSocialConnections();
      expect(headers.single.value(postDeePlatformsHeader),
          'THREADS,INSTAGRAM_PERSONAL,FACEBOOK_PROFILE,FACEBOOK_GROUP');
      expect(postDeePlatformsHeader, 'X-PostDee-Platforms');
      expect(connections.map((c) => c.platform),
          [..._fourPlatforms, 'THREADS']);
      expect(connections.last.connected, isTrue);
      expect(listedConnectablePlatforms(connections), connectablePlatforms);
    });

    test('readiness takes five platforms with Threads last', () async {
      final (server, headers) = await _server({
        'status': 'ok',
        'connections': [
          for (final platform in [..._fourPlatforms, 'THREADS'])
            {'platform': platform, 'state': 'ready'},
        ],
        'accountSets': [
          {
            'setNumber': 1,
            'connections': [
              for (final platform in [..._fourPlatforms, 'THREADS'])
                {'platform': platform, 'state': 'ready'},
            ],
          },
        ],
      });
      addTearDown(() => server.close(force: true));
      final readiness = await _client(server).loadSocialPublishingReadiness();
      expect(headers.single.value(postDeePlatformsHeader),
          'THREADS,INSTAGRAM_PERSONAL,FACEBOOK_PROFILE,FACEBOOK_GROUP');
      expect(readiness.map((entry) => entry.platform).last, 'THREADS');
      expect(
          (readiness as SocialPublishingReadinessList)
              .forSet(1)!
              .map((entry) => entry.platform)
              .last,
          'THREADS');
    });

    test('readiness still refuses a sixth or unknown platform', () async {
      final (server, _) = await _server({
        'status': 'ok',
        'connections': [
          for (final platform in [..._fourPlatforms, 'THREADS', 'SHOPEE_VIDEO'])
            {'platform': platform, 'state': 'ready'},
        ],
      });
      addTearDown(() => server.close(force: true));
      await expectLater(_client(server).loadSocialPublishingReadiness(),
          throwsA(isA<ApiException>()));
    });

    test('a too-long Threads caption gets its own message', () async {
      final (server, _) = await _server({
        'status': 'error',
        'code': 'PLATFORM_CAPTION_INVALID',
        'platform': 'THREADS',
        'reason': 'THREADS_CAPTION_TOO_LONG',
        'maxLength': 500,
      }, status: 400);
      addTearDown(() => server.close(force: true));
      await expectLater(
          _client(server).listSocialConnections(),
          throwsA(isA<ApiException>().having((error) => error.message,
              'message', 'แคปชั่น Threads ต้องไม่เกิน 500 ตัวอักษร')));
    });

    test('PLATFORM_NOT_AVAILABLE says Threads is not available yet', () {
      const error = ApiException('Threads is not available yet',
          statusCode: 409, code: 'PLATFORM_NOT_AVAILABLE');
      expect(apiErrorMessage(error, languageCode: 'th'), 'Threads ยังใช้ไม่ได้');
      expect(apiErrorMessage(error, languageCode: 'en'),
          'Threads is not available yet');
      for (final language in ['vi', 'tl', 'ja']) {
        final text = apiErrorMessage(error, languageCode: language);
        expect(text, isNot('Threads is not available yet'), reason: language);
        expect(text, contains('Threads'), reason: language);
      }
      expect(localizeApiErrorMessage('Threads ยังใช้ไม่ได้', 'en'),
          'Threads is not available yet');
    });

    test('the daily limit names Threads', () {
      expect(
          platformDailyLimitMessage(
              PlatformDailyLimitDetails.fromJson(
                  {'platform': 'THREADS', 'limit': 15}),
              languageCode: 'en'),
          'Threads allows up to 15 posts per account each day. Choose another time.');
    });
  });

}
