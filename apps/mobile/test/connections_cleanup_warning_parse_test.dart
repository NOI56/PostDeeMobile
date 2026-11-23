import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

// GET /social-connections cleanupWarnings (automatic account-set cleanup).
// A plain test: a widget-test binding would answer every request with 400.
final _deleteAfter = DateTime.utc(2026, 11, 26, 12);

void main() {
  test('reads cleanupWarnings from the connections answer and skips bad entries',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final task = () async {
      final request = await server.first;
      await request.drain<void>();
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({
          'status': 'ok',
          'connections': [
            {'platform': 'TIKTOK', 'connected': false}
          ],
          'cleanupWarnings': [
            {
              'setNumber': 2,
              'reason': 'set_locked',
              'deleteAfter': '2026-11-26T12:00:00.000Z'
            },
            {
              'setNumber': 1,
              'reason': 'connections_unhealthy',
              'deleteAfter': '2026-11-27T12:00:00.000Z'
            },
            {
              'setNumber': 5,
              'reason': 'extra_set_ended',
              'deleteAfter': '2026-11-28T12:00:00.000Z'
            },
            {'setNumber': 3, 'reason': 'surprise', 'deleteAfter': '2026-11-26T12:00:00.000Z'},
            {'setNumber': 4, 'reason': 'inactive', 'deleteAfter': 'soon'},
          ],
        }));
      await request.response.close();
    }();
    try {
      final client = PostDeeApiClient(
          baseUrl: 'http://${server.address.address}:${server.port}');
      final result =
          await client.listSocialConnections() as SocialConnectionList;
      expect(
          result.cleanupWarnings
              .map((warning) => (warning.setNumber, warning.reason)),
          [
            (1, SocialAccountSetCleanupReason.connectionsUnhealthy),
            (2, SocialAccountSetCleanupReason.setLocked),
            (5, SocialAccountSetCleanupReason.extraSetEnded),
          ]);
      expect(result.cleanupWarnings[1].deleteAfter, _deleteAfter);
      await task;
    } finally {
      await server.close(force: true);
    }
  });
}
