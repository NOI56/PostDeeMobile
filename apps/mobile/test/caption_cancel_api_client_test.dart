import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

GenerateRealClipCaptionRequest _request(Future<void> cancelSignal) =>
    GenerateRealClipCaptionRequest(
      videoS3Key: 'uploads/owner-a/clip.mp4',
      deleteAfterUse: true,
      expectedCredits: 1,
      pricingModel: captionPricingPerGeneration,
      cancelSignal: cancelSignal,
    );

void main() {
  test('the cancel signal is never sent to the server', () {
    final json = _request(Completer<void>().future).toJson();
    expect(json.containsKey('cancelSignal'), isFalse);
    expect(json.keys, isNot(contains('clientTimeout')));
  });

  test('the generation id is sent only when the app chose one', () {
    expect(_request(Completer<void>().future).toJson(),
        isNot(contains('clientRequestId')));
    final json = GenerateRealClipCaptionRequest(
      videoS3Key: 'uploads/owner-a/clip.mp4',
      clientRequestId: '0123456789abcdef0123456789abcdef',
    ).toJson();
    expect(json['clientRequestId'], '0123456789abcdef0123456789abcdef');
  });

  group('cancelCaptionGeneration', () {
    late HttpServer server;
    late HttpClient http;
    late List<(String, String, Map<String, Object?>)> received;
    late Object? Function() answer;
    late StreamSubscription<HttpRequest> handler;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      http = HttpClient();
      received = [];
      handler = server.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        received.add((
          request.method,
          request.uri.path,
          jsonDecode(body) as Map<String, Object?>
        ));
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode(answer()));
        await request.response.close();
      });
    });

    tearDown(() async {
      http.close(force: true);
      await handler.cancel();
      await server.close(force: true);
    });

    PostDeeApiClient client() => PostDeeApiClient(
        baseUrl: 'http://127.0.0.1:${server.port}', httpClient: http);

    test('posts the id with the price and reads a charged cancel', () async {
      answer = () => {
            'status': 'ok',
            'cancelled': true,
            'quota': {
              'requestedCredits': 2,
              'chargedCredits': 2,
              'charged': true
            },
          };
      final result = await client().cancelCaptionGeneration(
          '0123456789abcdef0123456789abcdef',
          requestSent: true,
          captionTier: captionTierSmart,
          expectedCredits: 2);
      expect(received, hasLength(1));
      expect(received.single.$1, 'POST');
      expect(received.single.$2, '/captions/generate-from-clip/cancel');
      expect(received.single.$3, {
        'clientRequestId': '0123456789abcdef0123456789abcdef',
        'requestSent': true,
        'captionTier': 'smart',
        'expectedCredits': 2,
        'pricingModel': 'per_generation',
      });
      expect(result.cancelled, isTrue);
      expect(result.chargedCredits, 2);
    });

    test('a cancel before the paid request names Standard explicitly',
        () async {
      answer = () => {
            'status': 'ok',
            'cancelled': true,
            'quota': {
              'requestedCredits': 1,
              'chargedCredits': 1,
              'charged': true
            },
          };
      final result = await client().cancelCaptionGeneration(
          '0123456789abcdef0123456789abcdef',
          requestSent: false,
          captionTier: captionTierStandard,
          expectedCredits: 1);
      expect(received.single.$3, {
        'clientRequestId': '0123456789abcdef0123456789abcdef',
        'requestSent': false,
        'captionTier': 'standard',
        'expectedCredits': 1,
        'pricingModel': 'per_generation',
      });
      expect(result.chargedCredits, 1);
    });

    test('nothing to cancel reads as not cancelled with no charge', () async {
      answer = () => {'status': 'ok', 'cancelled': false};
      final result = await client().cancelCaptionGeneration(
          '0123456789abcdef0123456789abcdef',
          requestSent: true,
          captionTier: captionTierStandard,
          expectedCredits: 1);
      expect(result.cancelled, isFalse);
      expect(result.chargedCredits, 0);
    });

    test('a cancel without quota counts as nothing charged', () async {
      answer = () => {'status': 'ok', 'cancelled': true};
      final result = await client().cancelCaptionGeneration(
          '0123456789abcdef0123456789abcdef',
          requestSent: true,
          captionTier: captionTierStandard,
          expectedCredits: 1);
      expect(result.cancelled, isTrue);
      expect(result.chargedCredits, 0);
    });
  });

  test('cancelling a waiting caption request closes its connection at once',
      () async {
    // A raw socket shows what the server sees: the connection closing is
    // what makes the API release the reserved credits.
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final http = HttpClient();
    final requestArrived = Completer<void>();
    final connectionClosed = Completer<void>();
    final sockets = <Socket>[];
    final listener = server.listen((socket) {
      sockets.add(socket);
      final received = StringBuffer();
      socket.listen((data) {
        received.write(latin1.decode(data));
        if (!requestArrived.isCompleted &&
            received.toString().contains('generate-from-clip')) {
          requestArrived.complete();
        }
      }, onDone: () {
        if (!connectionClosed.isCompleted) connectionClosed.complete();
      }, onError: (Object _) {
        if (!connectionClosed.isCompleted) connectionClosed.complete();
      });
    });
    try {
      final client = PostDeeApiClient(
        baseUrl: 'http://127.0.0.1:${server.port}',
        httpClient: http,
        aiRequestTimeout: const Duration(seconds: 30),
      );
      final cancel = Completer<void>();
      final stopwatch = Stopwatch()..start();
      final result = client.generateCaptionFromClip(_request(cancel.future));
      final expectation = expectLater(
          result, throwsA(isA<ApiRequestCancelledException>()));
      await requestArrived.future.timeout(const Duration(seconds: 5));

      cancel.complete();
      await expectation;
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 5)),
          reason: 'Cancel must not wait for the 30-second AI deadline');
      await connectionClosed.future.timeout(const Duration(seconds: 5));
    } finally {
      http.close(force: true);
      for (final socket in sockets) {
        socket.destroy();
      }
      await listener.cancel();
      await server.close();
    }
  });

  test('a caption request cancelled before it opens is never sent', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final http = HttpClient();
    final token = Completer<String?>();
    var sentRequests = 0;
    final handler = server.listen((request) async {
      sentRequests++;
      await request.drain<void>();
      request.response.write('{}');
      await request.response.close();
    });
    try {
      final client = PostDeeApiClient(
        baseUrl: 'http://127.0.0.1:${server.port}',
        httpClient: http,
        authTokenProvider: () => token.future,
        aiRequestTimeout: const Duration(seconds: 30),
      );
      final cancel = Completer<void>();
      final result = client.generateCaptionFromClip(_request(cancel.future));
      final expectation = expectLater(
          result.timeout(const Duration(seconds: 5)),
          throwsA(isA<ApiRequestCancelledException>()));
      cancel.complete();
      await expectation;
      token.complete('test-token');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(sentRequests, 0);
    } finally {
      http.close(force: true);
      await handler.cancel();
      await server.close(force: true);
    }
  });

  test('a signal after the answer arrived changes nothing', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final http = HttpClient();
    final handler = server.listen((request) async {
      await request.drain<void>();
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({
        'caption': 'แคปชั่นจาก AI',
        'captionOptions': <String>[],
        'hooks': <String>[],
        'hashtags': <String>[],
        'seoKeywords': <String>[],
        'searchTitle': 'แคปชั่นจาก AI',
        'source': {
          'videoS3Key': 'uploads/owner-a/clip.mp4',
          'mode': 'AUDIO_WITH_FRAMES',
          'selectedFrameCount': 0
        },
        'quota': {
          'limit': 50,
          'usedThisMonth': 13,
          'remainingThisMonth': 37,
          'requestedCredits': 1,
          'chargedCredits': 1
        },
      }));
      await request.response.close();
    });
    try {
      final client = PostDeeApiClient(
        baseUrl: 'http://127.0.0.1:${server.port}',
        httpClient: http,
      );
      final cancel = Completer<void>();
      final caption =
          await client.generateCaptionFromClip(_request(cancel.future));
      cancel.complete();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(caption.caption, 'แคปชั่นจาก AI');
    } finally {
      http.close(force: true);
      await handler.cancel();
      await server.close(force: true);
    }
  });
}
