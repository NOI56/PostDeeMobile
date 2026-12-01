import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

/// An in-memory [UploadSource] that, like a browser Blob slice, yields each
/// requested range as one chunk and records which ranges were read.
class _MemoryUploadSource implements UploadSource {
  _MemoryUploadSource(this.bytes);

  final List<int> bytes;
  final List<(int, int)> ranges = [];

  @override
  String get name => 'memory.mp4';

  @override
  Future<int> length() async => bytes.length;

  @override
  Stream<List<int>> openRange(int start, int end) async* {
    if (start < 0 || end > bytes.length || start > end) {
      throw RangeError('Bad range $start-$end of ${bytes.length}');
    }
    ranges.add((start, end));
    yield bytes.sublist(start, end);
  }
}

Future<List<int>> _readRequestBytes(HttpRequest request) => request.fold(
      <int>[],
      (bytes, chunk) => bytes..addAll(chunk),
    );

Future<Map<String, Object?>> _readJsonRequest(HttpRequest request) async {
  final body = utf8.decode(await _readRequestBytes(request));
  return body.isEmpty
      ? <String, Object?>{}
      : jsonDecode(body) as Map<String, Object?>;
}

void _writeJsonResponse(HttpResponse response, Map<String, Object?> body) {
  response
    ..statusCode = HttpStatus.ok
    ..headers.contentType = ContentType.json
    ..write(jsonEncode(body));
}

/// A local stand-in for the API and R2: part URLs, part PUTs, complete and
/// abort. [onPut] decides each PUT's ETag (null leaves the header out).
/// Requests are answered side by side, as the real services do.
class _MultipartServer {
  _MultipartServer._(this._server, this.uploadId, this.partSizes, this.onPut) {
    _task = _server.forEach((request) {
      // A request the client closed on purpose cannot be answered.
      unawaited(_handle(request).catchError((Object _) {}));
    });
  }

  /// Holds a PUT, after its body arrived, until the returned future ends
  /// (or the server closes).
  Future<void> Function(int partNumber)? holdPut;

  /// The status a PUT is answered with; null answers 200.
  int? Function(int partNumber)? putStatus;

  /// PUTs being answered now, and the most there ever were at once.
  int putsInFlight = 0;
  int maxPutsInFlight = 0;
  final _closing = Completer<void>();

  static Future<_MultipartServer> start({
    required String uploadId,
    required List<int> partSizes,
    String? Function(int partNumber)? onPut,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return _MultipartServer._(
        server, uploadId, partSizes, onPut ?? (n) => '"etag-$n"');
  }

  final HttpServer _server;
  final String uploadId;
  final List<int> partSizes;
  final String? Function(int partNumber) onPut;
  late final Future<void> _task;

  /// Server-side events in arrival order, shared with test-side events.
  final List<String> log = [];
  final Map<int, List<int>> putBodies = {};
  Map<String, Object?>? completeBody;
  var abortCount = 0;

  String get baseUrl => 'http://${_server.address.address}:${_server.port}';

  Future<void> _handle(HttpRequest request) async {
    final partMatch = RegExp('^/uploads/$uploadId/parts/([0-9]+)\$')
        .firstMatch(request.uri.path);
    final objectMatch =
        RegExp('^/objects/([0-9]+)\$').firstMatch(request.uri.path);

    if (partMatch != null) {
      final partNumber = int.parse(partMatch.group(1)!);
      log.add('part-url $partNumber');
      await _readJsonRequest(request);
      _writeJsonResponse(request.response, {
        'status': 'ok',
        'part': {
          'partNumber': partNumber,
          'sizeBytes': partSizes[partNumber - 1],
          'uploadUrl': '$baseUrl/objects/$partNumber',
          'uploadMethod': 'PUT',
          'uploadHeaders': <String, String>{},
          'uploadExpiresAt': '2099-01-01T00:00:00.000Z',
        },
      });
    } else if (objectMatch != null && request.method == 'PUT') {
      final partNumber = int.parse(objectMatch.group(1)!);
      putsInFlight += 1;
      if (putsInFlight > maxPutsInFlight) maxPutsInFlight = putsInFlight;
      try {
        putBodies[partNumber] = await _readRequestBytes(request);
        log.add('put $partNumber');
        final hold = holdPut;
        if (hold != null) {
          await Future.any([hold(partNumber), _closing.future]);
        }
      } finally {
        putsInFlight -= 1;
      }
      final status = putStatus?.call(partNumber) ?? HttpStatus.ok;
      request.response.statusCode = status;
      final etag = status == HttpStatus.ok ? onPut(partNumber) : null;
      if (etag != null) {
        request.response.headers.set(HttpHeaders.etagHeader, etag);
      }
    } else if (request.uri.path == '/uploads/$uploadId/complete') {
      completeBody = await _readJsonRequest(request);
      log.add('complete');
      _writeJsonResponse(request.response, {
        'status': 'ok',
        'upload': {
          'id': uploadId,
          'videoS3Key': 'uploads/seller/$uploadId/clip.mp4',
          'storageProvider': 'private',
        },
      });
    } else if (request.uri.path == '/uploads/$uploadId' &&
        request.method == 'DELETE') {
      abortCount += 1;
      log.add('abort');
      await request.drain<void>();
      request.response.statusCode = HttpStatus.noContent;
    } else {
      await request.drain<void>();
      request.response.statusCode = HttpStatus.notFound;
    }

    await request.response.close();
  }

  UploadResult upload({required int partSizeBytes}) => UploadResult(
        id: uploadId,
        videoS3Key: 'uploads/seller/$uploadId/clip.mp4',
        storageProvider: 'private',
        uploadProtocol: 'multipart-v1',
        partSizeBytes: partSizeBytes,
        partCount: partSizes.length,
        sessionExpiresAt: DateTime.utc(2099),
      );

  Future<void> close() async {
    if (!_closing.isCompleted) _closing.complete();
    await _server.close(force: true);
    await _task;
  }
}

void main() {
  test('uploadVideoSource sends every part range and completes in part order',
      () async {
    final bytes = List<int>.generate(10, (index) => 100 + index);
    final source = _MemoryUploadSource(bytes);
    final server = await _MultipartServer.start(
      uploadId: 'source-upload',
      partSizes: const [4, 4, 2],
    );

    try {
      final client = PostDeeApiClient(baseUrl: server.baseUrl);
      final progress = <(int, int)>[];
      await client.uploadVideoSource(
        server.upload(partSizeBytes: 4),
        source,
        onProgress: (sent, total) {
          progress.add((sent, total));
          server.log.add('progress $sent');
        },
      );

      // Parts travel side by side, so their ranges may be read in any order.
      expect(source.ranges, unorderedEquals([(0, 4), (4, 8), (8, 10)]));
      expect(server.putBodies, {
        1: bytes.sublist(0, 4),
        2: bytes.sublist(4, 8),
        3: bytes.sublist(8, 10),
      });
      expect(server.completeBody, {
        'parts': [
          {'partNumber': 1, 'etag': '"etag-1"'},
          {'partNumber': 2, 'etag': '"etag-2"'},
          {'partNumber': 3, 'etag': '"etag-3"'},
        ],
      });
      expect(server.abortCount, 0);

      // Progress starts at zero, climbs, and reaches every part's end.
      expect(progress.first, (0, 10));
      expect(progress.last, (10, 10));
      expect(progress.every((entry) => entry.$2 == 10), isTrue);
      for (var i = 1; i < progress.length; i++) {
        expect(progress[i].$1, greaterThanOrEqualTo(progress[i - 1].$1));
      }
      final partUrls =
          server.log.where((event) => event.startsWith('part-url')).toList();
      expect(partUrls,
          unorderedEquals(['part-url 1', 'part-url 2', 'part-url 3']));
      // Every byte is counted before the upload is completed.
      expect(server.log.indexOf('progress 10'),
          lessThan(server.log.indexOf('complete')));
    } finally {
      await server.close();
    }
  });

  test('uploadVideoSource fails and aborts when a part has no ETag', () async {
    final source = _MemoryUploadSource(List<int>.generate(6, (i) => i));
    final server = await _MultipartServer.start(
      uploadId: 'no-etag-upload',
      partSizes: const [3, 3],
      onPut: (partNumber) => partNumber == 2 ? null : '"etag-$partNumber"',
    );

    try {
      final client = PostDeeApiClient(baseUrl: server.baseUrl);
      await expectLater(
        client.uploadVideoSource(server.upload(partSizeBytes: 3), source),
        throwsA(isA<ApiException>()
            .having((error) => error.message, 'message', contains('ETag'))),
      );

      expect(server.completeBody, isNull);
      expect(server.abortCount, 1);
    } finally {
      await server.close();
    }
  });

  test('uploadVideoSource starts no part after a cancel and aborts', () async {
    final source = _MemoryUploadSource(List<int>.generate(15, (i) => i));
    var cancelled = false;
    final server = await _MultipartServer.start(
      uploadId: 'cancel-source-upload',
      partSizes: const [3, 3, 3, 3, 3],
      onPut: (partNumber) {
        // The seller cancels while the first parts are on their way.
        cancelled = true;
        return '"etag-$partNumber"';
      },
    );

    try {
      final client = PostDeeApiClient(baseUrl: server.baseUrl);
      await expectLater(
        client.uploadVideoSource(
          server.upload(partSizeBytes: 3),
          source,
          isCancelled: () => cancelled,
        ),
        throwsA(isA<UploadCancelledException>()),
      );

      final partUrls =
          server.log.where((event) => event.startsWith('part-url')).toList();
      expect(partUrls, hasLength(lessThanOrEqualTo(multipartPartConcurrency)),
          reason: 'only the parts already on their way were requested');
      expect(partUrls, isNot(contains('part-url 4')));
      expect(partUrls, isNot(contains('part-url 5')));
      expect(server.completeBody, isNull);
      expect(server.abortCount, 1);
    } finally {
      await server.close();
    }
  });

  test('uploadVideoSource sends up to three parts at once', () async {
    final bytes = List<int>.generate(14, (i) => i);
    final source = _MemoryUploadSource(bytes);
    final server = await _MultipartServer.start(
      uploadId: 'parallel-upload',
      partSizes: const [2, 2, 2, 2, 2, 2, 2],
    );
    // The first PUTs wait until three are on their way together (or a
    // moment passes, so a slower client still finishes and fails below).
    final gate = Completer<void>();
    Timer(const Duration(seconds: 2), () {
      if (!gate.isCompleted) gate.complete();
    });
    server.holdPut = (_) {
      if (server.putsInFlight >= multipartPartConcurrency &&
          !gate.isCompleted) {
        gate.complete();
      }
      return gate.future;
    };

    try {
      final client = PostDeeApiClient(baseUrl: server.baseUrl);
      await client.uploadVideoSource(server.upload(partSizeBytes: 2), source);

      expect(multipartPartConcurrency, 3);
      expect(server.maxPutsInFlight, multipartPartConcurrency);
      expect(server.putBodies, {
        for (var part = 1; part <= 7; part += 1)
          part: bytes.sublist((part - 1) * 2, part * 2),
      });
      expect(server.completeBody, {
        'parts': [
          for (var part = 1; part <= 7; part += 1)
            {'partNumber': part, 'etag': '"etag-$part"'},
        ],
      });
      expect(server.abortCount, 0);
    } finally {
      await server.close();
    }
  });

  test(
      'uploadVideoSource stops the parts beside a failed one and reports its '
      'own error', () async {
    final source = _MemoryUploadSource(List<int>.generate(12, (i) => i));
    final server = await _MultipartServer.start(
      uploadId: 'failed-part-upload',
      partSizes: const [2, 2, 2, 2, 2, 2],
    );
    // Part 1 is refused for good; the parts beside it would wait forever.
    server.putStatus =
        (partNumber) => partNumber == 1 ? HttpStatus.badRequest : null;
    server.holdPut = (partNumber) =>
        partNumber == 1 ? Future<void>.value() : Completer<void>().future;

    try {
      final client = PostDeeApiClient(baseUrl: server.baseUrl);
      await expectLater(
        client.uploadVideoSource(server.upload(partSizeBytes: 2), source),
        throwsA(isA<ApiException>().having(
            (error) => error.statusCode, 'status', HttpStatus.badRequest)),
      );

      final partUrls =
          server.log.where((event) => event.startsWith('part-url')).toList();
      for (final later in [4, 5, 6]) {
        expect(partUrls, isNot(contains('part-url $later')));
      }
      expect(server.completeBody, isNull);
      expect(server.abortCount, 1);
    } finally {
      await server.close();
    }
  });

  test('uploadVideoSource sends a legacy signed PUT with the whole source',
      () async {
    final source = _MemoryUploadSource(const [4, 5, 6]);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);

    try {
      final client = PostDeeApiClient();
      final progress = <(int, int)>[];
      final uploadFuture = client.uploadVideoSource(
        UploadResult(
          id: 'legacy-source',
          videoS3Key: 'uploads/legacy-source/clip.mp4',
          storageProvider: 'private',
          uploadUrl:
              'http://${server.address.address}:${server.port}/legacy-source',
          uploadMethod: 'PUT',
        ),
        source,
        onProgress: (sent, total) => progress.add((sent, total)),
      );
      final request = await server.first;
      final body = await _readRequestBytes(request);
      request.response.statusCode = HttpStatus.ok;
      await request.response.close();
      await uploadFuture;

      expect(request.method, 'PUT');
      expect(body, const [4, 5, 6]);
      expect(source.ranges, [(0, 3)]);
      expect(progress, [(0, 3), (3, 3)]);
    } finally {
      await server.close(force: true);
    }
  });

  test('createAndUploadSourceWithRetry requests one fresh URL after expiry',
      () async {
    final source = _MemoryUploadSource(const [1, 2, 3]);
    var createCalls = 0;
    final sentSources = <UploadSource>[];

    final result = await createAndUploadSourceWithRetry(
      request: const CreateUploadRequest(
        fileName: 'memory.mp4',
        contentType: 'video/mp4',
        sizeBytes: 3,
      ),
      source: source,
      createUpload: (_) async {
        createCalls += 1;
        return UploadResult(
          id: 'upload-$createCalls',
          videoS3Key: 'uploads/seller/upload-$createCalls/memory.mp4',
          storageProvider: 'private',
        );
      },
      uploadSource: (upload, sent) async {
        sentSources.add(sent);
        if (sentSources.length == 1) {
          throw const ApiException(
            'Upload URL expired',
            statusCode: HttpStatus.forbidden,
            code: 'UPLOAD_URL_EXPIRED',
          );
        }
      },
    );

    expect(createCalls, 2);
    expect(sentSources, [same(source), same(source)]);
    expect(result.id, 'upload-2');
  });

  test('createAndUploadSourceWithRetry leaves multipart retries to the session',
      () async {
    var createCalls = 0;

    await expectLater(
      createAndUploadSourceWithRetry(
        request: const CreateUploadRequest(
          fileName: 'memory.mp4',
          contentType: 'video/mp4',
          sizeBytes: 3,
        ),
        source: _MemoryUploadSource(const [1, 2, 3]),
        createUpload: (_) async {
          createCalls += 1;
          return const UploadResult(
            id: 'managed-upload',
            videoS3Key: 'uploads/managed-upload/memory.mp4',
            storageProvider: 'private',
            uploadProtocol: 'multipart-v1',
            partSizeBytes: 3,
            partCount: 1,
          );
        },
        uploadSource: (_, __) async {
          throw const ApiException(
            'Part URL expired after retry limit',
            statusCode: HttpStatus.forbidden,
            code: 'UPLOAD_URL_EXPIRED',
          );
        },
      ),
      throwsA(isA<ApiException>()),
    );

    expect(createCalls, 1);
  });
}
