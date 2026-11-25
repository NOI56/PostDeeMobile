import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/auth/postdee_app_check.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

const _shortWait = Duration(milliseconds: 50);

PostDeeApiAuthHeaders _headers(AppCheckTokenProvider? appCheckTokenProvider,
        {Duration appCheckTokenTimeout = appCheckTokenWait}) =>
    PostDeeApiAuthHeaders(
      authTokenProvider: () async => 'firebase-id-token',
      mockUserId: '',
      mockSubscriptionPlan: '',
      appCheckTokenProvider: appCheckTokenProvider,
      appCheckTokenTimeout: appCheckTokenTimeout,
    );

void _writeJson(HttpResponse response, Map<String, Object?> body,
    {int statusCode = HttpStatus.ok}) {
  response
    ..statusCode = statusCode
    ..headers.contentType = ContentType.json
    ..write(jsonEncode(body));
}

/// Sends one API call through a local server and returns the App Check
/// header it carried, or null when it had none.
Future<String?> _appCheckHeaderOfOneRequest(
    PostDeeApiAuthHeaders authHeaders) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  try {
    final client = PostDeeApiClient(
      baseUrl: 'http://${server.address.address}:${server.port}',
      authHeaders: authHeaders,
    );
    final result = client.deleteTemplate('template-1');
    final request = await server.first;
    final header = request.headers.value(appCheckTokenHeader);
    expect(request.headers.value(HttpHeaders.authorizationHeader),
        'Bearer firebase-id-token');
    await request.drain<void>();
    _writeJson(request.response, {'status': 'ok'});
    await request.response.close();
    await result;
    return header;
  } finally {
    await server.close(force: true);
  }
}

void main() {
  test('App Check stays off until Firebase switches it on', () async {
    expect(PostDeeAppCheck.isActive, isFalse);
    expect(await PostDeeAppCheck.currentToken(), isNull);
    final headers = await _headers(null).load();
    expect(headers.containsKey(appCheckTokenHeader), isFalse);
  });

  test('the loader adds the App Check header when a token exists', () async {
    final headers = await _headers(() async => ' app-check-token ').load();

    expect(headers, {
      'Accept': 'application/json',
      appCheckTokenHeader: 'app-check-token',
      'Authorization': 'Bearer firebase-id-token',
    });
    expect(appCheckTokenHeader, 'X-Firebase-AppCheck');
    expect(appCheckTokenWait, const Duration(seconds: 3));
  });

  test('a signed-out request still carries the App Check token', () async {
    final headers = await PostDeeApiAuthHeaders(
      authTokenProvider: () async => null,
      mockUserId: '',
      mockSubscriptionPlan: '',
      appCheckTokenProvider: () async => 'app-check-token',
    ).load();

    expect(headers, {
      'Accept': 'application/json',
      appCheckTokenHeader: 'app-check-token',
    });
  });

  test('an API request sends the App Check token to the PostDee API',
      () async {
    expect(
        await _appCheckHeaderOfOneRequest(
            _headers(() async => 'app-check-token')),
        'app-check-token');
  });

  test('a token timeout sends the request without the header', () async {
    final never = Completer<String?>();
    final stopwatch = Stopwatch()..start();

    final header = await _appCheckHeaderOfOneRequest(_headers(
        () => never.future,
        appCheckTokenTimeout: _shortWait));

    expect(header, isNull);
    expect(stopwatch.elapsed, lessThan(const Duration(seconds: 2)));
  });

  test('a token error or an empty token sends the request without the header',
      () async {
    for (final provider in <AppCheckTokenProvider>[
      () => throw StateError('private attestation failure'),
      () async => throw StateError('private attestation failure'),
      () async => null,
      () async => '   ',
    ]) {
      expect(await _appCheckHeaderOfOneRequest(_headers(provider)), isNull);
    }
  });

  test('signed multipart upload URLs never get the App Check header',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('postdee-app-check-upload-');
    final file = File('${directory.path}/clip.mp4');
    await file.writeAsBytes(const <int>[0, 1, 2, 3, 4, 5, 6]);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final baseUrl = 'http://${server.address.address}:${server.port}';
    const uploadId = 'upload-app-check';
    final headersByPath = <String, String?>{};

    final serverTask = () async {
      await for (final request in server) {
        headersByPath['${request.method} ${request.uri.path}'] =
            request.headers.value(appCheckTokenHeader);
        final partMatch =
            RegExp('^/uploads/$uploadId/parts/([0-9]+)\$')
                .firstMatch(request.uri.path);
        final objectMatch = RegExp('^/objects/$uploadId/([0-9]+)\$')
            .firstMatch(request.uri.path);
        await request.drain<void>();
        if (partMatch != null) {
          final partNumber = int.parse(partMatch.group(1)!);
          _writeJson(request.response, {
            'status': 'ok',
            'part': {
              'partNumber': partNumber,
              'sizeBytes': partNumber == 1 ? 4 : 3,
              'uploadUrl': '$baseUrl/objects/$uploadId/$partNumber',
              'uploadMethod': 'PUT',
              'uploadHeaders': {'x-postdee-part': '$partNumber'},
              'uploadExpiresAt': '2099-01-01T00:00:00.000Z',
            },
          });
        } else if (objectMatch != null) {
          request.response
            ..statusCode = HttpStatus.ok
            ..headers.set(
                HttpHeaders.etagHeader, '"etag-${objectMatch.group(1)}"');
        } else if (request.uri.path == '/uploads/$uploadId/complete') {
          _writeJson(request.response, {
            'status': 'ok',
            'upload': {
              'id': uploadId,
              'videoS3Key': 'uploads/seller/$uploadId/clip.mp4',
              'storageProvider': 'private',
              'uploadProtocol': 'multipart-v1',
              'partSizeBytes': 4,
              'partCount': 2,
              'sessionExpiresAt': '2099-01-01T00:00:00.000Z',
            },
          });
        } else {
          request.response.statusCode = HttpStatus.notFound;
        }
        await request.response.close();
      }
    }();

    try {
      final client = PostDeeApiClient(
        baseUrl: baseUrl,
        authHeaders: _headers(() async => 'app-check-token'),
      );
      await client.uploadVideoFile(
        UploadResult(
          id: uploadId,
          videoS3Key: 'uploads/seller/$uploadId/clip.mp4',
          storageProvider: 'private',
          uploadProtocol: 'multipart-v1',
          partSizeBytes: 4,
          partCount: 2,
          sessionExpiresAt: DateTime.utc(2099),
        ),
        file,
      );

      expect(headersByPath, {
        'POST /uploads/$uploadId/parts/1': 'app-check-token',
        'PUT /objects/$uploadId/1': null,
        'POST /uploads/$uploadId/parts/2': 'app-check-token',
        'PUT /objects/$uploadId/2': null,
        'POST /uploads/$uploadId/complete': 'app-check-token',
      });
    } finally {
      await server.close(force: true);
      await serverTask;
      await directory.delete(recursive: true);
    }
  });

  test('a legacy signed upload URL never gets the App Check header', () async {
    final directory =
        await Directory.systemTemp.createTemp('postdee-app-check-legacy-');
    final file = File('${directory.path}/clip.mp4');
    await file.writeAsBytes(const <int>[4, 5, 6]);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);

    try {
      final client = PostDeeApiClient(
        authHeaders: _headers(() async => 'app-check-token'),
      );
      final upload = client.uploadVideoFile(
        UploadResult(
          id: 'legacy-upload',
          videoS3Key: 'uploads/legacy-upload/clip.mp4',
          storageProvider: 'private',
          uploadUrl:
              'http://${server.address.address}:${server.port}/legacy-upload',
          uploadMethod: 'PUT',
          uploadHeaders: const {'Content-Type': 'video/mp4'},
        ),
        file,
      );
      final request = await server.first;
      final header = request.headers.value(appCheckTokenHeader);
      final authorization =
          request.headers.value(HttpHeaders.authorizationHeader);
      await request.drain<void>();
      request.response.statusCode = HttpStatus.ok;
      await request.response.close();
      await upload;

      expect(request.method, 'PUT');
      expect(header, isNull);
      expect(authorization, isNull);
    } finally {
      await server.close(force: true);
      await directory.delete(recursive: true);
    }
  });

  test('403 APP_NOT_VERIFIED shows the install copy and keeps the sign-in',
      () async {
    final sessionStore = PostDeeAuthSessionStore(
      initialSession: AuthSession.authenticated(
          userId: 'seller-1', idToken: 'firebase-id-token'),
    );
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final serverTask = () async {
      await for (final request in server) {
        await request.drain<void>();
        _writeJson(request.response,
            {'message': 'App could not be verified', 'code': 'APP_NOT_VERIFIED'},
            statusCode: HttpStatus.forbidden);
        await request.response.close();
      }
    }();

    try {
      final client = PostDeeApiClient(
        baseUrl: 'http://${server.address.address}:${server.port}',
        sessionBinding: sessionStore.captureSession(),
        authHeaders: PostDeeApiAuthHeaders(
          sessionBinding: sessionStore.captureSession(),
          mockUserId: '',
          mockSubscriptionPlan: '',
          appCheckTokenProvider: () async => null,
        ),
      );

      final error = await client
          .deleteTemplate('template-1')
          .then<Object?>((_) => null, onError: (Object error) => error);

      expect(
          error,
          isA<ApiException>()
              .having((error) => error.statusCode, 'status', 403)
              .having((error) => error.code, 'code', appNotVerifiedCode));
      expect(apiErrorMessage(error!, languageCode: 'th'),
          'ยืนยันแอป PostDee นี้ไม่ได้ กรุณาติดตั้งจาก Google Play หรือ App Store');
      expect(apiErrorMessage(error, languageCode: 'en'),
          "This copy of PostDee can't be verified. Install it from Google Play or the App Store.");
      expect(sessionStore.session.isSignedIn, isTrue);
      expect(sessionStore.session.stableUserId, 'seller-1');
      expect(sessionStore.captureSession().userId, 'seller-1');
    } finally {
      await server.close(force: true);
      await serverTask;
      sessionStore.dispose();
    }
  });
}
