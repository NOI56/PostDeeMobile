import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

Map<String, Object?> _post(String id, String scheduledAt,
        {String status = 'QUEUED'}) =>
    {
      'id': id,
      'userId': 'seller',
      'caption': 'caption $id',
      'videoS3Key': 'uploads/seller/$id.mp4',
      'platforms': ['TIKTOK', 'YOUTUBE_SHORTS'],
      'scheduledAt': scheduledAt,
      'status': status,
      'createdAt': '2026-11-27T00:00:00.000Z',
      'platformResults': [],
    };

Future<void> _withServer(
  Map<String, Object?> body,
  Future<void> Function(PostDeeApiClient client, List<Uri> requested) run, {
  int statusCode = HttpStatus.ok,
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final requested = <Uri>[];
  final serverTask = () async {
    await for (final request in server) {
      requested.add(request.uri);
      await request.drain<void>();
      request.response
        ..statusCode = statusCode
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(body));
      await request.response.close();
    }
  }();
  try {
    await run(
      PostDeeApiClient(
          baseUrl: 'http://${server.address.address}:${server.port}'),
      requested,
    );
  } finally {
    await server.close(force: true);
    await serverTask;
  }
}

void main() {
  test('listUpcomingScheduledPosts asks for the bounded upcoming list',
      () async {
    await _withServer({
      'status': 'ok',
      'posts': [
        _post('first', '2026-11-28T10:30:00.000Z'),
        _post('second', '2026-11-28T11:00:00.000Z'),
      ],
    }, (client, requested) async {
      final posts = await client.listUpcomingScheduledPosts();

      expect(requested, hasLength(1));
      expect(requested.single.path, '/posts');
      // No limit: an older server would apply it to the newest-created posts.
      expect(requested.single.queryParameters,
          {'scheduled': 'true', 'upcoming': 'true'});
      expect(posts.map((post) => post.id), ['first', 'second']);
      expect(posts.first.userId, 'seller');
      expect(posts.first.status, 'QUEUED');
      expect(posts.first.scheduledAt,
          DateTime.parse('2026-11-28T10:30:00.000Z'));
      expect(posts.first.platforms, ['TIKTOK', 'YOUTUBE_SHORTS']);
      expect(posts.first.platformResults, isEmpty);
    });
  });

  test('listUpcomingScheduledPosts reads an older server\'s full list as is',
      () async {
    await _withServer({
      'status': 'ok',
      'posts': [
        _post('old', '2026-11-01T10:00:00.000Z', status: 'PUBLISHED'),
        _post('next', '2026-11-28T10:30:00.000Z'),
      ],
    }, (client, _) async {
      final posts = await client.listUpcomingScheduledPosts();

      expect(posts.map((post) => (post.id, post.status)),
          [('old', 'PUBLISHED'), ('next', 'QUEUED')]);
    });
  });

  test('listUpcomingScheduledPosts rejects a response without posts',
      () async {
    await _withServer({'status': 'ok'}, (client, _) async {
      await expectLater(
          client.listUpcomingScheduledPosts(), throwsA(isA<ApiException>()));
    });
  });
}
