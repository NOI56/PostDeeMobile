import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:postdee_mobile/core/network/browser_http_client.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

final apiUri = Uri.parse('https://api.example.test/support/status');

http.StreamedResponse streamedJson(Object body,
        {int statusCode = 200, Map<String, String> headers = const {}}) =>
    http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      statusCode,
      reasonPhrase: statusCode == 200 ? 'OK' : 'Service Unavailable',
      headers: {'content-type': 'application/json; charset=utf-8', ...headers},
    );

// Holds every request until the test answers it, so aborts can be observed.
class HoldingClient extends http.BaseClient {
  final requests = <http.BaseRequest>[];
  final answer = Completer<http.StreamedResponse>();
  var closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    requests.add(request);
    return answer.future;
  }

  @override
  void close() => closed = true;
}

Future<bool> abortTriggerFired(http.BaseRequest request) async {
  final trigger = (request as http.Abortable).abortTrigger!;
  var fired = false;
  unawaited(trigger.then((_) => fired = true));
  await pumpEventQueue();
  return fired;
}

void main() {
  test('GET reads status, headers, and a UTF-8 JSON body', () async {
    late http.Request sent;
    final client = BrowserHttpClient(MockClient((request) async {
      sent = request;
      return http.Response(
        jsonEncode({'message': 'สวัสดี'}),
        200,
        reasonPhrase: 'OK',
        headers: {
          'content-type': 'application/json; charset=utf-8',
          'x-request-id': 'req-1',
        },
      );
    }));

    final request = await client.getUrl(apiUri);
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer token-1');
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final response = await request.close();

    expect(sent.method, 'GET');
    expect(sent.url, apiUri);
    expect(sent.headers['authorization'], 'Bearer token-1');
    expect(sent.headers['accept'], 'application/json');
    expect(response.statusCode, 200);
    expect(response.reasonPhrase, 'OK');
    expect(response.contentLength, greaterThan(0));
    expect(response.headers.value('X-Request-Id'), 'req-1');
    expect(response.headers['x-request-id'], ['req-1']);
    expect(response.headers.contentType?.mimeType, 'application/json');
    final names = <String>[];
    response.headers.forEach((name, _) => names.add(name));
    expect(names, containsAll(['content-type', 'x-request-id']));
    expect(() => response.headers.set('x-other', 'value'),
        throwsA(isA<HttpException>()));
    expect(jsonDecode(await response.transform(utf8.decoder).join()),
        {'message': 'สวัสดี'});
  });

  test('POST sends a JSON body written through write, add, and addStream',
      () async {
    late http.Request sent;
    final client = BrowserHttpClient(MockClient((request) async {
      sent = request;
      return http.Response('{}', 201);
    }));

    final request = await client.postUrl(apiUri);
    request.headers.contentType = ContentType.json;
    request.headers.set('X-Firebase-AppCheck', 'app-check-1');
    request.write('{"name":"ร้าน",');
    request.add(utf8.encode('"count":'));
    await request.addStream(Stream.fromIterable([utf8.encode('2}')]));
    final response = await request.close();
    await response.drain<void>();

    expect(sent.method, 'POST');
    expect(sent.headers['content-type'], 'application/json; charset=utf-8');
    expect(sent.headers['x-firebase-appcheck'], 'app-check-1');
    expect(jsonDecode(utf8.decode(sent.bodyBytes)), {'name': 'ร้าน', 'count': 2});
    expect(response.statusCode, 201);
    expect(() => request.add([1]), throwsStateError);
  });

  test('PATCH, PUT, and DELETE keep their methods', () async {
    final methods = <String>[];
    final client = BrowserHttpClient(MockClient((request) async {
      methods.add(request.method);
      return http.Response('', 204);
    }));

    for (final open in [
      () => client.patchUrl(apiUri),
      () => client.putUrl(apiUri),
      () => client.deleteUrl(apiUri),
      () => client.openUrl('patch', apiUri),
    ]) {
      final response = await (await open()).close();
      await response.drain<void>();
    }

    expect(methods, ['PATCH', 'PUT', 'DELETE', 'PATCH']);
  });

  test('passes a non-2xx status and its body through unchanged', () async {
    final client = BrowserHttpClient(MockClient.streaming((_, __) async =>
        streamedJson({'code': 'DOWN'}, statusCode: 503)));

    final response = await (await client.getUrl(apiUri)).close();

    expect(response.statusCode, 503);
    expect(response.reasonPhrase, 'Service Unavailable');
    expect(jsonDecode(await utf8.decoder.bind(response).join()),
        {'code': 'DOWN'});
  });

  test('drops headers a browser forbids instead of failing', () async {
    late http.Request sent;
    final client = BrowserHttpClient(MockClient((request) async {
      sent = request;
      return http.Response('{}', 200);
    }));

    final request = await client.putUrl(apiUri);
    request.contentLength = 2;
    request.headers
      ..set(HttpHeaders.hostHeader, 'evil.example')
      ..set(HttpHeaders.userAgentHeader, 'PostDee')
      ..set(HttpHeaders.acceptEncodingHeader, 'gzip')
      ..set(HttpHeaders.connectionHeader, 'keep-alive')
      ..set(HttpHeaders.cookieHeader, 'session=1')
      ..set('Sec-Fetch-Mode', 'cors')
      ..set('Proxy-Authorization', 'secret')
      ..set(HttpHeaders.authorizationHeader, 'Bearer kept');
    request.add([123, 125]);
    await (await request.close()).drain<void>();

    expect(request.contentLength, 2);
    expect(sent.headers.keys.map((name) => name.toLowerCase()), [
      'authorization',
    ]);
    expect(sent.bodyBytes, [123, 125]);
  });

  test('maps a connection failure to SocketException without the URL',
      () async {
    final client = BrowserHttpClient(MockClient((_) async =>
        throw http.ClientException('Failed to fetch', apiUri)));

    final request = await client.getUrl(apiUri);

    await expectLater(
        request.close(),
        throwsA(isA<SocketException>()
            .having((error) => error.message, 'message', 'Failed to fetch')
            .having((error) => '$error', 'text',
                isNot(contains(apiUri.host)))));
  });

  test('maps a failure while reading the body to HttpException', () async {
    final client = BrowserHttpClient(MockClient.streaming((_, __) async =>
        http.StreamedResponse(
          Stream<List<int>>.error(
              http.ClientException('network error', apiUri)),
          200,
        )));

    final response = await (await client.getUrl(apiUri)).close();

    await expectLater(response.transform(utf8.decoder).join(),
        throwsA(isA<HttpException>()));
  });

  test('abort before the answer fails close with the given error and '
      'cancels the browser request', () async {
    final inner = HoldingClient();
    final client = BrowserHttpClient(inner);
    final request = await client.getUrl(apiUri);
    final response = request.close();
    final doneError = request.done.then<Object?>((_) => null,
        onError: (Object error) => error);
    await pumpEventQueue();

    const reason = ApiRequestCancelledException();
    request.abort(reason);

    await expectLater(response, throwsA(same(reason)));
    expect(await doneError, same(reason));
    expect(await abortTriggerFired(inner.requests.single), isTrue);

    // A late answer is released and never reaches the caller.
    var cancelled = false;
    final lateBody =
        StreamController<List<int>>(onCancel: () => cancelled = true);
    inner.answer.complete(http.StreamedResponse(lateBody.stream, 200));
    await pumpEventQueue();
    expect(cancelled, isTrue);
    await lateBody.close();
  });

  test('abort before close never sends, and an unawaited abort is not '
      'an uncaught error', () async {
    final inner = HoldingClient();
    final client = BrowserHttpClient(inner);
    final request = await client.getUrl(apiUri);

    request.abort();
    await pumpEventQueue();

    await expectLater(request.close(), throwsA(isA<HttpException>()));
    expect(inner.requests, isEmpty);
  });

  test('abort after the response headers has no effect', () async {
    final client = BrowserHttpClient(MockClient((_) async =>
        http.Response('{"status":"ok"}', 200)));
    final request = await client.getUrl(apiUri);
    final response = await request.close();

    request.abort(StateError('late'));

    expect(await utf8.decoder.bind(response).join(), '{"status":"ok"}');
  });

  test('close(force: true) aborts requests in flight and refuses new ones',
      () async {
    final inner = HoldingClient();
    final client = BrowserHttpClient(inner);
    final request = await client.getUrl(apiUri);
    final response = request.close();
    await pumpEventQueue();

    client.close(force: true);

    await expectLater(response, throwsA(isA<HttpException>()));
    expect(await abortTriggerFired(inner.requests.single), isTrue);
    expect(inner.closed, isTrue);
    expect(() => client.getUrl(apiUri), throwsStateError);
  });

  test('close() waits for requests in flight before closing the browser '
      'client', () async {
    final inner = HoldingClient();
    final client = BrowserHttpClient(inner);
    final response = (await client.getUrl(apiUri)).close();
    await pumpEventQueue();

    client.close();
    expect(inner.closed, isFalse);
    inner.answer.complete(streamedJson({'status': 'ok'}));
    await (await response).drain<void>();

    expect(inner.closed, isTrue);
  });

  test('accepts the dart:io client settings a browser ignores', () {
    final client = BrowserHttpClient(MockClient((_) async => http.Response('', 200)))
      ..connectionTimeout = const Duration(seconds: 20)
      ..idleTimeout = const Duration(seconds: 5)
      ..maxConnectionsPerHost = 3
      ..autoUncompress = false
      ..userAgent = 'PostDee';

    expect(client.connectionTimeout, const Duration(seconds: 20));
  });

  group('through PostDeeApiClient', () {
    PostDeeApiClient apiClient(http.Client inner,
            {Duration timeout = const Duration(seconds: 2)}) =>
        PostDeeApiClient(
          httpClient: BrowserHttpClient(inner),
          baseUrl: 'https://api.example.test',
          authTokenProvider: () async => 'firebase-token',
          requestTimeout: timeout,
          coldStartReadRetryDelay: null,
        );

    test('loads JSON with the Bearer header', () async {
      late http.Request sent;
      final client = apiClient(MockClient((request) async {
        sent = request;
        return http.Response('{"status":"ok","incidents":[]}', 200,
            headers: {'content-type': 'application/json'});
      }));

      expect(await client.loadServiceStatus(), isEmpty);
      expect(sent.method, 'GET');
      expect(sent.url.path, '/support/status');
      expect(sent.headers['authorization'], 'Bearer firebase-token');
    });

    test('sends a JSON body and reads an API error', () async {
      late http.Request sent;
      final client = apiClient(MockClient((request) async {
        sent = request;
        return http.Response(
            '{"status":"error","code":"NOPE","message":"Not allowed"}', 403);
      }));

      await expectLater(
          client.protectLinkInBioDraftImages(
              draftId: 'device-one', keys: const {}, mode: 'add'),
          throwsA(isA<ApiException>()
              .having((error) => error.statusCode, 'statusCode', 403)
              .having((error) => error.code, 'code', 'NOPE')));
      expect(sent.method, 'PUT');
      expect(sent.headers['content-type'], 'application/json; charset=utf-8');
      expect(jsonDecode(sent.body),
          {'draftId': 'device-one', 'keys': [], 'mode': 'add'});
    });

    test('a connection failure keeps the existing "cannot connect" type',
        () async {
      final client = apiClient(MockClient(
          (_) async => throw http.ClientException('Failed to fetch')));

      await expectLater(
          client.loadServiceStatus(), throwsA(isA<SocketException>()));
    });

    test('the request deadline aborts the browser request', () async {
      final inner = HoldingClient();
      final client =
          apiClient(inner, timeout: const Duration(milliseconds: 50));

      await expectLater(
          client.loadServiceStatus(),
          throwsA(isA<ApiException>().having(
              (error) => error.code, 'code', apiRequestTimeoutCode)));
      expect(await abortTriggerFired(inner.requests.single), isTrue);
    });
  });
}
