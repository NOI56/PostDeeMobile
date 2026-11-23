import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

// `reconnectRequired` on a connected platform status (2026-11-24): an account
// saved through the earlier publishing service must be connected again
// before it can post. Missing, and any value other than exactly `true`,
// means false. A plain test: a widget-test binding would answer every
// request with 400.

const _nonce = 'abcdefghijklmnopqrstuvwxyz0123456789_-ABCDE';

Map<String, Object?> _answer() => {
      'status': 'ok',
      'connections': [
        {
          'platform': 'TIKTOK',
          'connected': true,
          'displayName': '@legacy',
          'connectionId': 'tt-old',
          'reconnectRequired': true,
        },
        {
          'platform': 'YOUTUBE_SHORTS',
          'connected': true,
          'displayName': 'Shop TV',
          'connectionId': 'yt-new',
        },
        {'platform': 'INSTAGRAM_REELS', 'connected': false},
        {
          'platform': 'FACEBOOK_REELS',
          'connected': true,
          'reconnectRequired': 'true',
        },
      ],
      'connectAttemptConsumed': true,
      'multiAccountEnabled': true,
      'accountSetLimit': 2,
      'accountSetMax': 3,
      'accountSets': [
        {
          'setNumber': 1,
          'primary': true,
          'connections': [
            {
              'platform': 'TIKTOK',
              'connected': true,
              'connectionId': 'tt-old',
              'reconnectRequired': true,
            },
            {
              'platform': 'YOUTUBE_SHORTS',
              'connected': true,
              'connectionId': 'yt-new',
            },
          ],
        },
        {
          'setNumber': 2,
          'connections': [
            {
              'platform': 'TIKTOK',
              'connected': true,
              'connectionId': 'tt-2',
            },
            {
              'platform': 'INSTAGRAM_REELS',
              'connected': true,
              'connectionId': 'ig-2-old',
              'reconnectRequired': true,
            },
          ],
        },
      ],
    };

Future<T> _withServer<T>(
    Future<T> Function(PostDeeApiClient client) body) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    await request.drain<void>();
    request.response
      ..statusCode = HttpStatus.ok
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(_answer()));
    await request.response.close();
  });
  try {
    return await body(PostDeeApiClient(
        baseUrl: 'http://${server.address.address}:${server.port}'));
  } finally {
    await server.close(force: true);
  }
}

void _expectParsed(List<SocialConnectionResult> result) {
  final byPlatform = {for (final item in result) item.platform: item};
  expect(byPlatform['TIKTOK']!.connected, isTrue);
  expect(byPlatform['TIKTOK']!.reconnectRequired, isTrue);
  expect(byPlatform['TIKTOK']!.needsReconnect, isTrue);
  expect(byPlatform['TIKTOK']!.usable, isFalse);
  // The saved account stays as it is; only its state changes.
  expect(byPlatform['TIKTOK']!.displayName, '@legacy');
  expect(byPlatform['TIKTOK']!.connectionId, 'tt-old');
  expect(byPlatform['YOUTUBE_SHORTS']!.reconnectRequired, isFalse);
  expect(byPlatform['YOUTUBE_SHORTS']!.usable, isTrue);
  expect(byPlatform['INSTAGRAM_REELS']!.reconnectRequired, isFalse);
  expect(byPlatform['INSTAGRAM_REELS']!.usable, isFalse);
  // Only exactly `true` counts.
  expect(byPlatform['FACEBOOK_REELS']!.reconnectRequired, isFalse);
  expect(byPlatform['FACEBOOK_REELS']!.usable, isTrue);

  final sets = result as SocialConnectionList;
  final first = sets.setNumbered(1)!;
  expect(first.connectionFor('TIKTOK')!.reconnectRequired, isTrue);
  expect(first.connectionFor('YOUTUBE_SHORTS')!.reconnectRequired, isFalse);
  final second = sets.setNumbered(2)!;
  expect(second.connectionFor('TIKTOK')!.reconnectRequired, isFalse);
  expect(second.connectionFor('INSTAGRAM_REELS')!.reconnectRequired, isTrue);
  expect(second.connectionFor('INSTAGRAM_REELS')!.connectionId, 'ig-2-old');
  // An account that must be connected again still holds its slot.
  expect(second.hasAccounts, isTrue);
}

void main() {
  test('a status without reconnectRequired reads as false, as before', () {
    final status = SocialConnectionResult.fromJson(const {
      'platform': 'TIKTOK',
      'connected': true,
      'displayName': '@shop',
    });
    expect(status.reconnectRequired, isFalse);
    expect(status.needsReconnect, isFalse);
    expect(status.usable, isTrue);
    const offline = SocialConnectionResult(platform: 'TIKTOK', connected: false);
    expect(offline.reconnectRequired, isFalse);
    expect(offline.usable, isFalse);
  });

  test('a disconnected platform never needs reconnecting', () {
    final status = SocialConnectionResult.fromJson(const {
      'platform': 'TIKTOK',
      'connected': false,
      'reconnectRequired': true,
    });
    expect(status.needsReconnect, isFalse);
    expect(status.usable, isFalse);
  });

  test('GET /social-connections reads reconnectRequired for the list and sets',
      () async {
    await _withServer((client) async =>
        _expectParsed(await client.listSocialConnections()));
  });

  test('POST /social-connections/refresh reads reconnectRequired', () async {
    await _withServer((client) async {
      _expectParsed(await client.refreshSocialConnections());
      final attempt =
          await client.refreshSocialConnectionsWithAttempt(nonce: _nonce);
      _expectParsed(attempt.connections);
    });
  });

  test('POST /social-connections/transfer reads reconnectRequired', () async {
    await _withServer((client) async => _expectParsed(
        (await client.transferSocialConnection(nonce: _nonce)).connections));
  });
}
