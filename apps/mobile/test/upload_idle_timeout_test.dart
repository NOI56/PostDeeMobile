import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:postdee_mobile/core/network/browser_http_client.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

// Upload deadlines follow progress, not the whole request (audit run 4, ก1):
// a part that keeps moving never fails because it took long, a stalled one
// still times out and is sent again, and Cancel still closes it at once.

Matcher get _timeoutError => isA<ApiException>()
    .having((e) => e.statusCode, 'status', 408)
    .having((e) => e.code, 'code', 'API_REQUEST_TIMEOUT');

/// [chunkCount] chunks of [chunkBytes] bytes, each after [gap]: a slow
/// uplink as the upload sees it, since a chunk is read only once the last
/// one was taken by the connection.
class _TricklingSource implements UploadSource {
  _TricklingSource(
      {required this.chunkCount, required this.chunkBytes, required this.gap});

  final int chunkCount;
  final int chunkBytes;
  final Duration gap;

  int get total => chunkCount * chunkBytes;

  @override
  String get name => 'clip.mp4';

  @override
  Future<int> length() async => total;

  @override
  Stream<List<int>> openRange(int start, int end) async* {
    var offset = start;
    while (offset < end) {
      await Future<void>.delayed(gap);
      final size = end - offset < chunkBytes ? end - offset : chunkBytes;
      yield Uint8List(size)..fillRange(0, size, 7);
      offset += size;
    }
  }
}

/// [total] bytes handed out as fast as the connection takes them, read
/// lazily so a stalled connection stops the reading.
class _LargeSource implements UploadSource {
  _LargeSource(this.total);

  final int total;
  static final _chunk = Uint8List(64 * 1024);

  @override
  String get name => 'clip.mp4';

  @override
  Future<int> length() async => total;

  @override
  Stream<List<int>> openRange(int start, int end) =>
      Stream.fromIterable(_chunks(start, end));

  Iterable<List<int>> _chunks(int start, int end) sync* {
    var offset = start;
    while (offset < end) {
      final size =
          end - offset < _chunk.length ? end - offset : _chunk.length;
      yield size == _chunk.length ? _chunk : Uint8List(size);
      offset += size;
    }
  }
}

UploadResult _multipart(int sizeBytes) => UploadResult(
      id: 'managed',
      videoS3Key: 'uploads/test.mp4',
      storageProvider: 'private',
      uploadProtocol: 'multipart-v1',
      partSizeBytes: sizeBytes,
      partCount: 1,
    );

/// A local API plus storage target for one single-part upload. [onPut]
/// answers the part PUT; it may hold the request without reading it.
class _UploadServer {
  _UploadServer._(this._server, this.onPut);

  static Future<_UploadServer> start(
      Future<void> Function(HttpRequest request) onPut,
      {required int partBytes}) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final upload = _UploadServer._(server, onPut);
    upload._handler = server.listen((request) async {
      if (request.method == 'PUT') {
        upload.puts++;
        try {
          await onPut(request);
        } on IOException {
          // The client closed the connection, as a cancel or deadline does.
        }
        return;
      }
      await request.drain<void>();
      if (request.method == 'DELETE') {
        upload.aborts++;
        request.response.write('{}');
      } else if (request.uri.path.endsWith('/complete')) {
        upload.completions++;
        request.response.write(jsonEncode({
          'upload': {
            'id': 'managed',
            'videoS3Key': 'uploads/test.mp4',
            'storageProvider': 'private',
          }
        }));
      } else {
        request.response.write(jsonEncode({
          'part': {
            'partNumber': 1,
            'sizeBytes': partBytes,
            'uploadUrl': '${upload.base}/object/${upload.puts + 1}',
            'uploadMethod': 'PUT',
            'uploadHeaders': {},
          }
        }));
      }
      await request.response.close();
    });
    return upload;
  }

  final HttpServer _server;
  final Future<void> Function(HttpRequest request) onPut;
  late final StreamSubscription<HttpRequest> _handler;
  var puts = 0;
  var aborts = 0;
  var completions = 0;

  String get base => 'http://127.0.0.1:${_server.port}';

  Future<void> close() async {
    await _handler.cancel();
    await _server.close(force: true);
  }
}

Future<void> _storePart(HttpRequest request, {List<int>? received}) async {
  await for (final chunk in request) {
    received?.addAll(chunk);
  }
  request.response.headers.set(HttpHeaders.etagHeader, '"etag-one"');
  await request.response.close();
}

void main() {
  test('a part that keeps moving outlasts the old whole-request deadline',
      () async {
    final source = _TricklingSource(
        chunkCount: 10,
        chunkBytes: 4096,
        gap: const Duration(milliseconds: 100));
    final received = <int>[];
    final server = await _UploadServer.start(
        (request) => _storePart(request, received: received),
        partBytes: source.total);
    final http = HttpClient();
    final retries = <int>[];
    try {
      final client = PostDeeApiClient(
        baseUrl: server.base,
        httpClient: http,
        requestTimeout: const Duration(seconds: 2),
        // About 1 s of body, more than three times either window.
        uploadRequestTimeout: const Duration(milliseconds: 300),
        uploadIdleTimeout: const Duration(milliseconds: 300),
      );
      await client
          .uploadVideoSource(_multipart(source.total), source,
              onRetry: (part, attempt, max) => retries.add(attempt))
          .timeout(const Duration(seconds: 10));
      expect(received, hasLength(source.total));
      expect(server.puts, 1);
      expect(retries, isEmpty);
      expect(server.completions, 1);
      expect(server.aborts, 0);
    } finally {
      http.close(force: true);
      await server.close();
    }
  });

  test('a legacy single PUT that keeps moving is not cut off either',
      () async {
    final source = _TricklingSource(
        chunkCount: 8,
        chunkBytes: 4096,
        gap: const Duration(milliseconds: 100));
    final received = <int>[];
    final server = await _UploadServer.start(
        (request) => _storePart(request, received: received),
        partBytes: source.total);
    final http = HttpClient();
    try {
      final client = PostDeeApiClient(
        httpClient: http,
        uploadRequestTimeout: const Duration(milliseconds: 300),
        uploadIdleTimeout: const Duration(milliseconds: 300),
      );
      await client
          .uploadVideoSource(
              UploadResult(
                id: 'legacy',
                videoS3Key: 'uploads/test.mp4',
                storageProvider: 'private',
                uploadUrl: '${server.base}/object',
                uploadMethod: 'PUT',
              ),
              source)
          .timeout(const Duration(seconds: 10));
      expect(received, hasLength(source.total));
    } finally {
      http.close(force: true);
      await server.close();
    }
  });

  test('a connection that stops taking bytes times out and the part is sent '
      'again', () async {
    // Far more than the loopback buffers hold, so the client must stall.
    final source = _LargeSource(256 * 1024 * 1024);
    final held = <HttpRequest>[];
    final server = await _UploadServer.start((request) async {
      // Never read: the connection's window fills and stops the sender.
      held.add(request);
    }, partBytes: source.total);
    final http = HttpClient();
    var handedOver = 0;
    final retries = <int>[];
    final stopwatch = Stopwatch()..start();
    try {
      final client = PostDeeApiClient(
        baseUrl: server.base,
        httpClient: http,
        requestTimeout: const Duration(seconds: 2),
        // A long answer window proves the idle rule ended each attempt.
        uploadRequestTimeout: const Duration(seconds: 30),
        uploadIdleTimeout: const Duration(milliseconds: 400),
      );
      await expectLater(
          client
              .uploadVideoSource(_multipart(source.total), source,
                  onProgress: (sent, total) {
                    if (sent > handedOver) handedOver = sent;
                  },
                  onRetry: (part, attempt, max) => retries.add(attempt))
              .timeout(const Duration(seconds: 20)),
          throwsA(_timeoutError));
      stopwatch.stop();
      expect(server.puts, 3);
      expect(retries, [2, 3]);
      expect(server.aborts, 1);
      expect(server.completions, 0);
      expect(handedOver, lessThan(source.total));
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 15)));
    } finally {
      http.close(force: true);
      await server.close();
    }
  });

  test('Cancel during a slow part still closes it at once', () async {
    final source = _TricklingSource(
        chunkCount: 100,
        chunkBytes: 4096,
        gap: const Duration(milliseconds: 100));
    final server = await _UploadServer.start((request) => _storePart(request),
        partBytes: source.total);
    final http = HttpClient();
    var cancelled = false;
    final retries = <int>[];
    try {
      final client = PostDeeApiClient(
        baseUrl: server.base,
        httpClient: http,
        requestTimeout: const Duration(seconds: 2),
        uploadRequestTimeout: const Duration(seconds: 30),
        uploadIdleTimeout: const Duration(seconds: 30),
      );
      final upload = client.uploadVideoSource(_multipart(source.total), source,
          isCancelled: () => cancelled,
          onRetry: (part, attempt, max) => retries.add(attempt));
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final stopwatch = Stopwatch()..start();
      cancelled = true;
      await expectLater(upload.timeout(const Duration(seconds: 5)),
          throwsA(isA<UploadCancelledException>()));
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 2)));
      expect(server.puts, 1);
      expect(retries, isEmpty);
      expect(server.aborts, 1);
      expect(server.completions, 0);
    } finally {
      http.close(force: true);
      await server.close();
    }
  });

  group('a browser upload, whose body cannot be watched', () {
    // The browser hands the whole part to fetch at once, so only the answer
    // can be timed; each part's window covers the parts beside it.
    PostDeeApiClient browserClient(
            Future<http.Response> Function(http.Request request) handler) =>
        PostDeeApiClient(
          baseUrl: 'https://api.example.test',
          httpClient: BrowserHttpClient(MockClient(handler)),
          requestTimeout: const Duration(seconds: 2),
          uploadRequestTimeout: const Duration(milliseconds: 200),
          uploadIdleTimeout: const Duration(milliseconds: 50),
        );

    Future<http.Response> api(http.Request request) async {
      if (request.method == 'DELETE') return http.Response('{}', 200);
      if (request.url.path.endsWith('/complete')) {
        return http.Response(
            jsonEncode({
              'upload': {
                'id': 'managed',
                'videoS3Key': 'uploads/test.mp4',
                'storageProvider': 'private',
              }
            }),
            200);
      }
      return http.Response(
          jsonEncode({
            'part': {
              'partNumber': 1,
              'sizeBytes': 3,
              'uploadUrl': 'https://storage.example.test/object',
              'uploadMethod': 'PUT',
              'uploadHeaders': {},
            }
          }),
          200);
    }

    test('gets more than one answer window while parts share the uplink',
        () async {
      var puts = 0;
      final client = browserClient((request) async {
        if (request.method != 'PUT') return api(request);
        puts++;
        // Longer than one answer window, shorter than one per lane.
        await Future<void>.delayed(const Duration(milliseconds: 400));
        return http.Response('', 200, headers: {'etag': '"etag-one"'});
      });
      await client
          .uploadVideoSource(_multipart(3), _LargeSource(3))
          .timeout(const Duration(seconds: 5));
      expect(puts, 1);
    });

    test('still times out when no answer comes', () async {
      var puts = 0;
      final client = browserClient((request) async {
        if (request.method != 'PUT') return api(request);
        puts++;
        await Completer<void>().future;
        throw StateError('unreachable');
      });
      await expectLater(
          client
              .uploadVideoSource(_multipart(3), _LargeSource(3))
              .timeout(const Duration(seconds: 10)),
          throwsA(_timeoutError));
      expect(puts, 3);
    });
  });
}
