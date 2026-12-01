import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

const _healthBody = '{"status":"ok","service":"postdee-api"}';

Matcher get _timeoutError => isA<ApiException>()
    .having((e) => e.statusCode, 'status', HttpStatus.requestTimeout)
    .having((e) => e.code, 'code', apiRequestTimeoutCode);

// A server whose handlers run side by side, so one stalled request never
// holds back the next. [release] lets stalled handlers finish at the end.
class _TestServer {
  _TestServer._(this._server, this._handle);

  static Future<_TestServer> start(
      Future<void> Function(HttpRequest request, Future<void> release) handle) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return _TestServer._(server, handle).._listen();
  }

  final HttpServer _server;
  final Future<void> Function(HttpRequest, Future<void>) _handle;
  final _release = Completer<void>();
  late final StreamSubscription<HttpRequest> _subscription;
  final requests = <String>[];

  String get base => 'http://127.0.0.1:${_server.port}';

  void _listen() {
    _subscription = _server.listen((request) async {
      requests.add('${request.method} ${request.uri.path}');
      try {
        await _handle(request, _release.future);
        await request.response.close();
      } catch (_) {/* The client may have closed this request. */}
    });
  }

  Future<void> close() async {
    if (!_release.isCompleted) _release.complete();
    await _subscription.cancel();
    await _server.close(force: true);
  }
}

void main() {
  group('a sleeping server', () {
    test('a read that timed out tries once more and returns the data',
        () async {
      var calls = 0;
      final server = await _TestServer.start((request, release) async {
        await request.drain<void>();
        calls++;
        if (calls == 1) {
          await release; // Still waking up: no answer before the deadline.
          return;
        }
        request.response.write(_healthBody);
      });
      try {
        final client = PostDeeApiClient(
          baseUrl: server.base,
          requestTimeout: const Duration(milliseconds: 150),
          coldStartReadRetryDelay: const Duration(milliseconds: 50),
        );
        final health =
            await client.checkHealth().timeout(const Duration(seconds: 3));
        expect(health.isOk, isTrue);
        expect(calls, 2);
      } finally {
        await server.close();
      }
    });

    test('a read whose connection dropped tries once more', () async {
      var calls = 0;
      final server = await _TestServer.start((request, release) async {
        await request.drain<void>();
        calls++;
        if (calls == 1) {
          final socket = await request.response.detachSocket();
          socket.destroy();
          return;
        }
        request.response.write(_healthBody);
      });
      try {
        final client = PostDeeApiClient(
          baseUrl: server.base,
          requestTimeout: const Duration(seconds: 2),
          coldStartReadRetryDelay: const Duration(milliseconds: 50),
        );
        expect((await client.checkHealth()).isOk, isTrue);
        expect(calls, 2);
      } finally {
        await server.close();
      }
    });

    test('the default retry pause is short and bounded', () {
      final client = PostDeeApiClient(baseUrl: 'http://127.0.0.1:9');
      expect(client.coldStartReadRetryDelay, defaultColdStartReadRetryDelay);
      expect(defaultColdStartReadRetryDelay, const Duration(seconds: 2));
    });

    test('a request that changes something is never sent twice', () async {
      var calls = 0;
      final server = await _TestServer.start((request, release) async {
        await request.drain<void>();
        calls++;
        await release;
      });
      try {
        final client = PostDeeApiClient(
          baseUrl: server.base,
          requestTimeout: const Duration(milliseconds: 150),
          coldStartReadRetryDelay: const Duration(milliseconds: 50),
        );
        await expectLater(
            client.confirmAge().timeout(const Duration(seconds: 3)),
            throwsA(_timeoutError));
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect(calls, 1);
        expect(server.requests, ['POST /account/age-confirmation']);
      } finally {
        await server.close();
      }
    });

    test('an answer from the server, even 503, is not retried', () async {
      var calls = 0;
      final server = await _TestServer.start((request, release) async {
        await request.drain<void>();
        calls++;
        request.response
          ..statusCode = HttpStatus.serviceUnavailable
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({'status': 'error', 'message': 'waking'}));
      });
      try {
        final client = PostDeeApiClient(
          baseUrl: server.base,
          coldStartReadRetryDelay: const Duration(milliseconds: 50),
        );
        await expectLater(
            client.checkHealth(),
            throwsA(isA<ApiException>().having((e) => e.statusCode, 'status',
                HttpStatus.serviceUnavailable)));
        await Future<void>.delayed(const Duration(milliseconds: 200));
        expect(calls, 1);
      } finally {
        await server.close();
      }
    });

    test('a billing read is not retried', () async {
      var calls = 0;
      final server = await _TestServer.start((request, release) async {
        await request.drain<void>();
        calls++;
        await release;
      });
      try {
        final client = PostDeeApiClient(
          baseUrl: server.base,
          requestTimeout: const Duration(milliseconds: 150),
          coldStartReadRetryDelay: const Duration(milliseconds: 50),
        );
        await expectLater(
            client
                .loadCurrentSubscription()
                .timeout(const Duration(seconds: 3)),
            throwsA(_timeoutError));
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect(calls, 1);
      } finally {
        await server.close();
      }
    });

    test('a sign-in change between the tries stops the retry', () async {
      final store = PostDeeAuthSessionStore();
      final binding = store.captureSession();
      var calls = 0;
      final server = await _TestServer.start((request, release) async {
        await request.drain<void>();
        calls++;
        store.clear(); // Another account signs in while this one waits.
        await release;
      });
      try {
        final client = PostDeeApiClient(
          baseUrl: server.base,
          sessionBinding: binding,
          authTokenProvider: () async => 'test-token',
          requestTimeout: const Duration(milliseconds: 150),
          coldStartReadRetryDelay: const Duration(milliseconds: 50),
        );
        await expectLater(
            client.checkHealth().timeout(const Duration(seconds: 3)),
            throwsA(isA<AuthSessionChangedException>()));
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect(calls, 1);
      } finally {
        await server.close();
      }
    });
  });

  test('account deletion has its own longer deadline', () {
    expect(accountDeletionRequestTimeout, const Duration(seconds: 120));
    expect(accountDeletionRequestTimeout > PostDeeApiClient().requestTimeout,
        isTrue);
  });

  test('account deletion waits past the ordinary deadline', () async {
    final server = await _TestServer.start((request, release) async {
      await request.drain<void>();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      request.response
        ..headers.contentType = ContentType.json
        ..write('{"status":"ok"}');
    });
    try {
      final client = PostDeeApiClient(
        baseUrl: server.base,
        requestTimeout: const Duration(milliseconds: 100),
      );
      await client.deleteAccount();
      expect(server.requests, ['DELETE /account']);
    } finally {
      await server.close();
    }
  });

  group('Cancel during an upload', () {
    late Directory directory;
    late File file;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('postdee-cancel-');
      file = File('${directory.path}/clip.mp4');
      await file.writeAsBytes(const <int>[1, 2, 3, 4, 5, 6]);
    });

    tearDown(() async {
      await directory.delete(recursive: true);
    });

    UploadResult multipart(String id) => UploadResult(
          id: id,
          videoS3Key: 'uploads/$id/clip.mp4',
          storageProvider: 'private',
          uploadProtocol: 'multipart-v1',
          partSizeBytes: 3,
          partCount: 2,
          sessionExpiresAt: DateTime.utc(2099),
        );

    Map<String, Object?> partJson(String base, int partNumber) => {
          'status': 'ok',
          'part': {
            'partNumber': partNumber,
            'sizeBytes': 3,
            'uploadUrl': '$base/objects/part-$partNumber',
            'uploadMethod': 'PUT',
            'uploadHeaders': <String, String>{},
            'uploadExpiresAt': '2099-01-01T00:00:00.000Z',
          },
        };

    test('closes the part on its way and aborts without a retry', () async {
      var cancelled = false;
      late _TestServer server;
      server = await _TestServer.start((request, release) async {
        await request.drain<void>();
        final path = request.uri.path;
        final partMatch =
            RegExp(r'^/uploads/slow/parts/([0-9]+)$').firstMatch(path);
        if (partMatch != null) {
          request.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode(
                partJson(server.base, int.parse(partMatch.group(1)!))));
        } else if (path.startsWith('/objects/')) {
          // A slow network: the part never finishes on its own.
          Timer(const Duration(milliseconds: 100), () => cancelled = true);
          await release;
        } else if (path == '/uploads/slow' && request.method == 'DELETE') {
          request.response
            ..headers.contentType = ContentType.json
            ..write('{"status":"ok"}');
        } else {
          request.response.statusCode = HttpStatus.notFound;
        }
      });
      try {
        final client = PostDeeApiClient(baseUrl: server.base);
        final stopwatch = Stopwatch()..start();
        await expectLater(
            client
                .uploadVideoFile(multipart('slow'), file,
                    isCancelled: () => cancelled)
                .timeout(const Duration(seconds: 5)),
            throwsA(isA<UploadCancelledException>()));
        stopwatch.stop();
        expect(stopwatch.elapsed, lessThan(const Duration(seconds: 1)));
        await Future<void>.delayed(const Duration(milliseconds: 300));
        // Both parts travel side by side; each is sent once, never retried,
        // and the server upload is aborted.
        expect(
            server.requests,
            unorderedEquals([
              'POST /uploads/slow/parts/1',
              'PUT /objects/part-1',
              'POST /uploads/slow/parts/2',
              'PUT /objects/part-2',
              'DELETE /uploads/slow',
            ]));
        expect(server.requests.last, 'DELETE /uploads/slow');
      } finally {
        await server.close();
      }
    });

    test('a cancel after the last part leaves the completion to finish',
        () async {
      var cancelled = false;
      late _TestServer server;
      server = await _TestServer.start((request, release) async {
        await request.drain<void>();
        final path = request.uri.path;
        final partMatch =
            RegExp(r'^/uploads/late/parts/([0-9]+)$').firstMatch(path);
        if (partMatch != null) {
          request.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode(
                partJson(server.base, int.parse(partMatch.group(1)!))));
        } else if (path.startsWith('/objects/')) {
          request.response.headers.set(HttpHeaders.etagHeader, '"etag"');
        } else if (path == '/uploads/late/complete') {
          cancelled = true;
          // Longer than the cancel check, so a watch would have seen it.
          await Future<void>.delayed(const Duration(milliseconds: 500));
          request.response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'status': 'ok',
              'upload': {
                'id': 'late',
                'videoS3Key': 'uploads/late/clip.mp4',
                'storageProvider': 'private',
              },
            }));
        } else {
          request.response.statusCode = HttpStatus.notFound;
        }
      });
      try {
        final client = PostDeeApiClient(baseUrl: server.base);
        await client.uploadVideoFile(multipart('late'), file,
            isCancelled: () => cancelled);
        // The parts travel side by side; the completion comes after both.
        expect(server.requests, hasLength(5));
        expect(
            server.requests.take(4),
            unorderedEquals([
              'POST /uploads/late/parts/1',
              'PUT /objects/part-1',
              'POST /uploads/late/parts/2',
              'PUT /objects/part-2',
            ]));
        expect(server.requests.last, 'POST /uploads/late/complete');
      } finally {
        await server.close();
      }
    });

    test('closes a legacy single upload on its way', () async {
      var cancelled = false;
      final server = await _TestServer.start((request, release) async {
        await request.drain<void>();
        Timer(const Duration(milliseconds: 100), () => cancelled = true);
        await release;
      });
      try {
        final client = PostDeeApiClient(baseUrl: server.base);
        final stopwatch = Stopwatch()..start();
        await expectLater(
            client
                .uploadVideoFile(
                    UploadResult(
                      id: 'legacy',
                      videoS3Key: 'uploads/legacy/clip.mp4',
                      storageProvider: 'private',
                      uploadUrl: '${server.base}/object',
                      uploadMethod: 'PUT',
                    ),
                    file,
                    isCancelled: () => cancelled)
                .timeout(const Duration(seconds: 5)),
            throwsA(isA<UploadCancelledException>()));
        stopwatch.stop();
        expect(stopwatch.elapsed, lessThan(const Duration(seconds: 1)));
        expect(server.requests, ['PUT /object']);
      } finally {
        await server.close();
      }
    });
  });
}
