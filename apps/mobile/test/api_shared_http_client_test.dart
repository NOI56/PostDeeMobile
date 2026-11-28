import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

// Records every HttpClient made while it is the current HttpOverrides.
class _CountingHttpOverrides extends HttpOverrides {
  final created = <HttpClient>[];

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    created.add(client);
    return client;
  }
}

class _LoopbackServer {
  _LoopbackServer._(this._server);

  final HttpServer _server;
  final remotePorts = <int>[];
  final userAgents = <String?>[];

  String get baseUrl => 'http://${_server.address.address}:${_server.port}';

  static Future<_LoopbackServer> start() async {
    final server = _LoopbackServer._(
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    server._server.listen((request) async {
      server.remotePorts.add(request.connectionInfo!.remotePort);
      server.userAgents.add(request.headers.value(HttpHeaders.userAgentHeader));
      await request.drain<void>();
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'status': 'ok', 'posts': <Object?>[]}));
      await request.response.close();
    });
    return server;
  }

  Future<void> close() => _server.close(force: true);
}

void main() {
  late _LoopbackServer server;

  setUp(() async {
    PostDeeApiClient.resetSharedHttpClientsForTesting();
    server = await _LoopbackServer.start();
  });

  tearDown(() async {
    PostDeeApiClient.resetSharedHttpClientsForTesting();
    await server.close();
  });

  Future<void> request(PostDeeApiClient client) =>
      client.listUpcomingScheduledPosts();

  test('default clients share one HttpClient between instances', () async {
    final overrides = _CountingHttpOverrides();
    await HttpOverrides.runWithHttpOverrides(() async {
      await request(PostDeeApiClient(baseUrl: server.baseUrl));
      await request(PostDeeApiClient(baseUrl: server.baseUrl));
    }, overrides);

    expect(overrides.created, hasLength(1));
    expect(overrides.created.single.connectionTimeout,
        const Duration(seconds: 20));
    expect(server.remotePorts, hasLength(2));
  });

  test('an injected HttpClient is used as is and creates none', () async {
    final injected = HttpClient()..userAgent = 'injected-client';
    addTearDown(() => injected.close(force: true));
    final overrides = _CountingHttpOverrides();
    await HttpOverrides.runWithHttpOverrides(() async {
      await request(
          PostDeeApiClient(baseUrl: server.baseUrl, httpClient: injected));
    }, overrides);

    expect(overrides.created, isEmpty);
    expect(server.userAgents, ['injected-client']);
  });

  test('a different requestTimeout never changes the default connect timeout',
      () async {
    final overrides = _CountingHttpOverrides();
    await HttpOverrides.runWithHttpOverrides(() async {
      await request(PostDeeApiClient(baseUrl: server.baseUrl));
      await request(PostDeeApiClient(
          baseUrl: server.baseUrl,
          requestTimeout: const Duration(seconds: 7)));
      await request(PostDeeApiClient(baseUrl: server.baseUrl));
      await request(PostDeeApiClient(
          baseUrl: server.baseUrl,
          requestTimeout: const Duration(seconds: 7)));
    }, overrides);

    expect(overrides.created.map((client) => client.connectionTimeout),
        [const Duration(seconds: 20), const Duration(seconds: 7)]);
    expect(overrides.created.first.connectionTimeout,
        const Duration(seconds: 20));
  });

  test('a different HttpOverrides gets a fresh HttpClient', () async {
    final first = _CountingHttpOverrides();
    final second = _CountingHttpOverrides();
    await HttpOverrides.runWithHttpOverrides(
        () => request(PostDeeApiClient(baseUrl: server.baseUrl)), first);
    await HttpOverrides.runWithHttpOverrides(
        () => request(PostDeeApiClient(baseUrl: server.baseUrl)), second);

    expect(first.created, hasLength(1));
    expect(second.created, hasLength(1));
    expect(identical(first.created.single, second.created.single), isFalse);
  });

  test('the test reset makes the next request create a new HttpClient',
      () async {
    final overrides = _CountingHttpOverrides();
    await HttpOverrides.runWithHttpOverrides(() async {
      final client = PostDeeApiClient(baseUrl: server.baseUrl);
      await request(client);
      PostDeeApiClient.resetSharedHttpClientsForTesting();
      await request(client);
    }, overrides);

    expect(overrides.created, hasLength(2));
  });

  test('two instances reuse one warm connection for sequential requests',
      () async {
    await request(PostDeeApiClient(baseUrl: server.baseUrl));
    await request(PostDeeApiClient(baseUrl: server.baseUrl));

    expect(server.remotePorts, hasLength(2));
    expect(server.remotePorts.toSet(), hasLength(1));
  });
}
