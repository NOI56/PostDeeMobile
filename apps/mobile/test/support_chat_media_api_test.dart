import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

typedef _Handler = Future<void> Function(HttpRequest request, List<int> body);

Future<void> _withServer(_Handler handler,
    Future<void> Function(PostDeeApiClient client) body) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final serverTask = () async {
    await for (final request in server) {
      final bytes = await request.fold<List<int>>(<int>[], (all, chunk) => all..addAll(chunk));
      await handler(request, bytes);
      await request.response.close();
    }
  }();
  try {
    await body(PostDeeApiClient(
        baseUrl: 'http://${server.address.address}:${server.port}'));
  } finally {
    await server.close(force: true);
    await serverTask;
  }
}

void _json(HttpRequest request, Object body, [int status = HttpStatus.ok]) {
  request.response
    ..statusCode = status
    ..headers.contentType = ContentType.json
    ..write(jsonEncode(body));
}

void main() {
  test('reads stickers, pictures and the team typing from the chat', () async {
    await _withServer((request, _) async {
      _json(request, {
        'status': 'ok',
        'thread': {'status': 'WAITING_MEMBER', 'botEnabled': true, 'teamTyping': true},
        'bot': {'available': false},
        'messages': [
          {'id': 'a', 'sender': 'MEMBER', 'body': '', 'kind': 'STICKER', 'sticker': 'thanks',
            'createdAt': '2026-12-03T03:00:00.000Z'},
          {'id': 'b', 'sender': 'MEMBER', 'body': '', 'kind': 'IMAGE',
            'image': {'id': 'picture-1', 'width': 1200, 'height': 1600, 'expired': false},
            'createdAt': '2026-12-03T03:00:01.000Z'},
          {'id': 'c', 'sender': 'MEMBER', 'body': '', 'kind': 'IMAGE',
            'image': {'id': 'picture-2', 'width': 10, 'height': 10, 'expired': true},
            'createdAt': '2026-12-03T03:00:02.000Z'},
          {'id': 'd', 'sender': 'TEAM', 'body': 'Hello', 'createdAt': '2026-12-03T03:00:03.000Z'},
          {'id': 'e', 'sender': 'MEMBER', 'body': '', 'kind': 'IMAGE', 'createdAt': '2026-12-03T03:00:04.000Z'},
        ],
      });
    }, (client) async {
      final chat = await client.loadSupportChat();
      expect(chat.teamTyping, isTrue);
      // A server from before 2026-12-09 says nothing about access: the chat stays open.
      expect(chat.canSend, isTrue);
      expect(chat.supportEmail, supportChatFallbackEmail);
      final [sticker, picture, expired, text, broken] = chat.messages;
      expect(sticker.isSticker, isTrue);
      expect(sticker.stickerId, 'thanks');
      expect(picture.isImage, isTrue);
      expect(picture.image!.id, 'picture-1');
      expect(picture.image!.width, 1200);
      expect(picture.image!.height, 1600);
      expect(picture.image!.expired, isFalse);
      expect(expired.image!.expired, isTrue);
      expect(text.kind, 'TEXT');
      expect(text.body, 'Hello');
      // A picture message without its picture details shows as plain text.
      expect(broken.kind, 'TEXT');
    });
  });

  test('reads a read-only chat for a plan without it, with the team email', () async {
    for (final (access, canSend, email) in [
      ({'canSend': false, 'supportEmail': 'help@example.com', 'reason': 'PAID_PLAN_REQUIRED'}, false, 'help@example.com'),
      ({'canSend': true, 'supportEmail': 'help@example.com'}, true, 'help@example.com'),
      // A broken address falls back to the built-in one.
      ({'canSend': false, 'supportEmail': 'no-at-sign'}, false, supportChatFallbackEmail),
    ]) {
      await _withServer((request, _) async {
        _json(request, {'status': 'ok', 'thread': null, 'bot': {'available': false}, 'access': access, 'messages': []});
      }, (client) async {
        final chat = await client.loadSupportChat();
        expect(chat.canSend, canSend);
        expect(chat.supportEmail, email);
      });
    }
  });

  test('sends a sticker, a picture and the typing signal', () async {
    final seen = <String>[];
    final pictureBytes = Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3, 0xff, 0xd9]);
    await _withServer((request, body) async {
      seen.add('${request.method} ${request.uri} ${request.headers.contentType?.mimeType}');
      if (request.uri.path == '/support/chat/typing') {
        request.response.statusCode = HttpStatus.noContent;
      } else if (request.uri.path == '/support/chat/messages') {
        final sent = jsonDecode(utf8.decode(body)) as Map<String, Object?>;
        expect(sent, {'id': 'sticker-id', 'sticker': 'yay'});
        _json(request, {'status': 'ok', 'message': {'id': 'sticker-id', 'sender': 'MEMBER', 'body': '',
          'kind': 'STICKER', 'sticker': 'yay', 'createdAt': '2026-12-03T03:00:00.000Z'}}, HttpStatus.created);
      } else {
        expect(body, pictureBytes);
        _json(request, {'status': 'ok', 'message': {'id': 'picture-id', 'sender': 'MEMBER', 'body': '',
          'kind': 'IMAGE', 'image': {'id': 'p1', 'width': 1, 'height': 1, 'expired': false},
          'createdAt': '2026-12-03T03:00:00.000Z'}}, HttpStatus.created);
      }
    }, (client) async {
      await client.sendSupportTyping();
      final sticker = await client.sendSupportSticker(id: 'sticker-id', sticker: 'yay');
      expect(sticker.stickerId, 'yay');
      final picture = await client.sendSupportImage(
          id: 'picture-id', bytes: pictureBytes, contentType: 'image/jpeg');
      expect(picture.image!.id, 'p1');
    });
    expect(seen, [
      'POST /support/chat/typing application/json',
      'POST /support/chat/messages application/json',
      'POST /support/chat/images?id=picture-id image/jpeg',
    ]);
  });

  test('loads a picture and reports an expired one', () async {
    final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');
    await _withServer((request, _) async {
      if (request.uri.path.endsWith('/gone')) {
        _json(request, {'status': 'error', 'code': 'SUPPORT_IMAGE_EXPIRED', 'message': 'expired'}, HttpStatus.gone);
      } else if (request.uri.path.endsWith('/html')) {
        request.response
          ..headers.contentType = ContentType.html
          ..write('<html></html>');
      } else {
        request.response
          ..headers.contentType = ContentType('image', 'png')
          ..add(png);
      }
    }, (client) async {
      expect(await client.loadSupportImage('ok'), png);
      await expectLater(client.loadSupportImage('gone'),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', 'SUPPORT_IMAGE_EXPIRED')));
      await expectLater(client.loadSupportImage('html'), throwsA(isA<ApiException>()));
      await expectLater(client.loadSupportImage('../x'), throwsA(isA<ApiException>()));
    });
  });
}
