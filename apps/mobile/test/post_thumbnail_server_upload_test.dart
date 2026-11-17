import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/shared/post_thumbnail_server_upload.dart';
import 'package:postdee_mobile/features/shared/post_thumbnail_store.dart';

import 'support/post_thumbnail_fakes.dart';

const _video = 'uploads/owner-a/clip/video.mp4';
const _cover = 'uploads/owner-a/cover/postdee-cover.jpg';
const _thumbnail = 'uploads/owner-a/thumb/postdee-thumbnail.jpg';

CreatePostRequest _request({String id = 'base:TIKTOK', String? thumbnail}) =>
    CreatePostRequest(
      clientRequestId: id,
      caption: 'Clip',
      videoS3Key: _video,
      platforms: const ['TIKTOK'],
      coverImageS3Key: _cover,
      coverFrameTimeMs: 1200,
      thumbnailS3Key: thumbnail,
    );

Map<String, Object?> _post({String id = 'post-1'}) => {
      'id': id,
      'videoS3Key': _video,
      'platforms': ['TIKTOK'],
      'status': 'QUEUED',
    };

Future<Map<String, Object?>> _readJson(HttpRequest request) async =>
    jsonDecode(await utf8.decoder.bind(request).join()) as Map<String, Object?>;

void _writeJson(HttpResponse response, Map<String, Object?> body,
    {int status = 200}) {
  response
    ..statusCode = status
    ..headers.contentType = ContentType.json
    ..write(jsonEncode(body));
}

/// Answers each POST /posts in turn and records every body it received.
Future<(HttpServer, List<Map<String, Object?>>)> _postsServer(
    List<(int, Map<String, Object?>)> answers) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final bodies = <Map<String, Object?>>[];
  var next = 0;
  server.listen((request) async {
    bodies.add(await _readJson(request));
    final (status, body) = answers[next++];
    _writeJson(request.response, body, status: status);
    await request.response.close();
  });
  return (server, bodies);
}

PostDeeApiClient _clientFor(HttpServer server) =>
    PostDeeApiClient(baseUrl: 'http://${server.address.address}:${server.port}');

void main() {
  group('PostThumbnailStore server thumbnails', () {
    test('uploads a sent post\'s still once and gives every channel its key',
        () async {
      final uploads = <Uint8List>[];
      final store = PostThumbnailStore(
        storage: MemoryPostThumbnailStorage(),
        maker: FakePostThumbnailMaker(),
        currentOwner: () => 'owner-a',
        enabled: true,
        uploader: (jpeg) async {
          uploads.add(jpeg);
          return _thumbnail;
        },
      );

      store.rememberSentPost(
        video: File('clip.mp4'),
        videoS3Key: _video,
        coverImageS3Key: _cover,
        frameTimeMs: 1200,
      );
      final first = await store.serverThumbnailKeyFor(
          videoS3Key: _video, coverImageS3Key: _cover, frameTimeMs: 1200);
      final second = await store.serverThumbnailKeyFor(
          videoS3Key: _video, coverImageS3Key: _cover, frameTimeMs: 1200);

      expect(first, _thumbnail);
      expect(second, _thumbnail);
      expect(uploads, [tinyStill]);
    });

    test('without an uploader nothing is uploaded and no key is given',
        () async {
      final store = enabledThumbnailStore();
      store.rememberSentPost(video: File('clip.mp4'), videoS3Key: _video);

      expect(await store.serverThumbnailKeyFor(videoS3Key: _video), isNull);
    });

    test('a failed upload gives no key and is tried again on the next send',
        () async {
      var attempts = 0;
      final store = PostThumbnailStore(
        storage: MemoryPostThumbnailStorage(),
        maker: FakePostThumbnailMaker(),
        currentOwner: () => 'owner-a',
        enabled: true,
        uploader: (jpeg) async {
          attempts++;
          if (attempts == 1) throw const SocketException('offline');
          return _thumbnail;
        },
      );

      store.rememberSentPost(video: File('clip.mp4'), videoS3Key: _video);
      expect(await store.serverThumbnailKeyFor(videoS3Key: _video), isNull);
      await Future<void>.delayed(Duration.zero);

      store.rememberSentPost(video: File('clip.mp4'), videoS3Key: _video);
      expect(await store.serverThumbnailKeyFor(videoS3Key: _video), _thumbnail);
      expect(attempts, 2);
    });

    test('a still larger than the server accepts is never uploaded', () async {
      var attempts = 0;
      final store = PostThumbnailStore(
        storage: MemoryPostThumbnailStorage(),
        maker: FakePostThumbnailMaker(
            result: Uint8List(PostThumbnailStore.maxServerBytes + 1)),
        currentOwner: () => 'owner-a',
        enabled: true,
        uploader: (jpeg) async {
          attempts++;
          return _thumbnail;
        },
      );

      store.rememberSentPost(video: File('clip.mp4'), videoS3Key: _video);

      expect(await store.serverThumbnailKeyFor(videoS3Key: _video), isNull);
      expect(attempts, 0);
    });

    test('a key uploaded after the account changed is dropped', () async {
      var owner = 'owner-a';
      final release = Completer<void>();
      final store = PostThumbnailStore(
        storage: MemoryPostThumbnailStorage(),
        maker: FakePostThumbnailMaker(),
        currentOwner: () => owner,
        enabled: true,
        uploader: (jpeg) async {
          await release.future;
          return _thumbnail;
        },
      );

      store.rememberSentPost(video: File('clip.mp4'), videoS3Key: _video);
      final key = store.serverThumbnailKeyFor(videoS3Key: _video);
      await Future<void>.delayed(Duration.zero);
      owner = 'owner-b';
      release.complete();

      expect(await key, isNull);
    });

    test('a post sent again later uploads the still saved on the phone',
        () async {
      final storage = MemoryPostThumbnailStorage();
      final stillKey = PostThumbnailKeys.forPost(videoS3Key: _video)!;
      await storage.write('owner-a', stillKey, tinyStill);
      final uploads = <Uint8List>[];
      final store = PostThumbnailStore(
        storage: storage,
        maker: FakePostThumbnailMaker(),
        currentOwner: () => 'owner-a',
        enabled: true,
        uploader: (jpeg) async {
          uploads.add(jpeg);
          return _thumbnail;
        },
      );

      expect(await store.serverThumbnailKeyFor(videoS3Key: _video), _thumbnail);
      expect(uploads, [tinyStill]);
    });

    test('a deleted account forgets its uploaded keys', () async {
      var attempts = 0;
      final store = PostThumbnailStore(
        storage: MemoryPostThumbnailStorage(),
        maker: FakePostThumbnailMaker(),
        currentOwner: () => 'owner-a',
        enabled: true,
        uploader: (jpeg) async => '${_thumbnail}_${++attempts}',
      );
      store.rememberSentPost(video: File('clip.mp4'), videoS3Key: _video);
      expect(await store.serverThumbnailKeyFor(videoS3Key: _video),
          '${_thumbnail}_1');

      await store.clearForDeletedAccount('owner-a');

      // The phone's still is gone too, so nothing is left to upload.
      expect(await store.serverThumbnailKeyFor(videoS3Key: _video), isNull);
      expect(attempts, 1);
    });
  });

  group('uploadPostThumbnail', () {
    test('sends the still as its own small JPEG upload', () async {
      final requests = <CreateUploadRequest>[];
      final sent = <Uint8List>[];
      final temporary = await Directory.systemTemp.createTemp('thumb-test-');
      addTearDown(() => temporary.delete(recursive: true));

      final key = await uploadPostThumbnail(
        tinyStill,
        temporaryDirectory: () async => temporary,
        createUpload: (request) async {
          requests.add(request);
          return const UploadResult(
              id: 'upload-1', videoS3Key: _thumbnail, storageProvider: 'private');
        },
        uploadFile: (upload, file) async => sent.add(await file.readAsBytes()),
      );

      expect(key, _thumbnail);
      expect(requests.single.toJson(), {
        'fileName': 'postdee-thumbnail.jpg',
        'contentType': 'image/jpeg',
        'sizeBytes': tinyStill.length,
        'uploadProtocol': 'multipart-v1',
        'purpose': 'post-thumbnail',
      });
      expect(sent, [tinyStill]);
      // The temporary copy is removed.
      expect(temporary.listSync(), isEmpty);
    });

    test('never sends a still the server would refuse', () async {
      var created = 0;
      for (final jpeg in [
        Uint8List(0),
        Uint8List(PostThumbnailStore.maxServerBytes + 1),
      ]) {
        expect(
          await uploadPostThumbnail(
            jpeg,
            createUpload: (request) async {
              created++;
              throw StateError('not expected');
            },
            uploadFile: (upload, file) async {},
          ),
          isNull,
        );
      }
      expect(created, 0);
    });
  });

  group('createPost with a thumbnail', () {
    tearDown(() => PostDeeApiClient.postThumbnailKeyResolver = null);

    test('sends no thumbnail field without a resolver or key', () async {
      expect(_request().toJson(), isNot(contains('thumbnailS3Key')));
      expect(_request(thumbnail: _thumbnail).toJson(),
          containsPair('thumbnailS3Key', _thumbnail));
      final (server, bodies) = await _postsServer([
        (201, {'status': 'ok', 'post': _post()}),
      ]);
      addTearDown(() => server.close(force: true));

      await _clientFor(server).createPost(_request());

      expect(bodies.single, isNot(contains('thumbnailS3Key')));
    });

    test('adds the resolved key for the post\'s clip, cover and frame',
        () async {
      final asked = <CreatePostRequest>[];
      PostDeeApiClient.postThumbnailKeyResolver = (request) async {
        asked.add(request);
        return _thumbnail;
      };
      final (server, bodies) = await _postsServer([
        (201, {'status': 'ok', 'post': _post()}),
      ]);
      addTearDown(() => server.close(force: true));

      await _clientFor(server).createPost(_request());

      expect(bodies.single, containsPair('thumbnailS3Key', _thumbnail));
      expect(bodies.single, containsPair('coverImageS3Key', _cover));
      expect(asked.single.videoS3Key, _video);
      expect(asked.single.coverFrameTimeMs, 1200);
    });

    test('a failing resolver never stops the post', () async {
      PostDeeApiClient.postThumbnailKeyResolver =
          (request) async => throw StateError('still failed');
      final (server, bodies) = await _postsServer([
        (201, {'status': 'ok', 'post': _post()}),
      ]);
      addTearDown(() => server.close(force: true));

      final post = await _clientFor(server).createPost(_request());

      expect(post.id, 'post-1');
      expect(bodies.single, isNot(contains('thumbnailS3Key')));
    });

    test('a refused thumbnail is dropped and the same post is sent again',
        () async {
      PostDeeApiClient.postThumbnailKeyResolver = (request) async => _thumbnail;
      final (server, bodies) = await _postsServer([
        (
          409,
          {
            'status': 'error',
            'code': 'POST_THUMBNAIL_INVALID',
            'message': 'The thumbnail must be a finished JPEG upload',
          }
        ),
        (201, {'status': 'ok', 'post': _post()}),
      ]);
      addTearDown(() => server.close(force: true));

      final post = await _clientFor(server).createPost(_request());

      expect(post.id, 'post-1');
      expect(bodies, hasLength(2));
      expect(bodies.first, containsPair('thumbnailS3Key', _thumbnail));
      expect(bodies.last, isNot(contains('thumbnailS3Key')));
      expect(bodies.last['clientRequestId'], bodies.first['clientRequestId']);
    });

    test('other refusals are reported without a second request', () async {
      PostDeeApiClient.postThumbnailKeyResolver = (request) async => _thumbnail;
      final (server, bodies) = await _postsServer([
        (
          402,
          {
            'status': 'error',
            'code': 'POST_LIMIT_REACHED',
            'message': 'Limit reached',
          }
        ),
      ]);
      addTearDown(() => server.close(force: true));

      await expectLater(
        _clientFor(server).createPost(_request()),
        throwsA(isA<ApiException>()
            .having((error) => error.code, 'code', 'POST_LIMIT_REACHED')),
      );
      expect(bodies, hasLength(1));
    });
  });

  group('PostSummaryResult thumbnails', () {
    test('reads the server still and when the media was deleted', () {
      final post = PostSummaryResult.fromJson({
        'id': 'post-1',
        'createdAt': '2026-10-20T03:00:00.000Z',
        'mediaDeletedAt': '2026-11-17T15:00:00.000Z',
        'thumbnailUrl': 'https://media.example.test/$_thumbnail?signature=x',
      });

      expect(post.thumbnailUrl,
          Uri.parse('https://media.example.test/$_thumbnail?signature=x'));
      expect(post.mediaDeletedAt, DateTime.utc(2026, 11, 17, 15));
      expect(post.coverImageUrl, isNull);
      expect(post.videoUrl, isNull);
    });

    test('ignores an unsafe link and keeps older answers unchanged', () {
      final post = PostSummaryResult.fromJson({
        'id': 'post-1',
        'createdAt': '2026-10-20T03:00:00.000Z',
        'thumbnailUrl': 'javascript:alert(1)',
      });
      final older = PostSummaryResult.fromJson({
        'id': 'post-2',
        'createdAt': '2026-10-20T03:00:00.000Z',
      });

      expect(post.thumbnailUrl, isNull);
      expect(older.thumbnailUrl, isNull);
      expect(older.mediaDeletedAt, isNull);
    });

    test('Calendar rows keep the thumbnail and the deletion time', () {
      final post = CalendarPostResult.fromJson({
        'id': 'post-1',
        'createdAt': '2026-10-20T03:00:00.000Z',
        'mediaDeletedAt': '2026-11-17T15:00:00.000Z',
        'thumbnailUrl': 'https://media.example.test/$_thumbnail',
      });

      expect(post.thumbnailUrl, isNotNull);
      expect(post.mediaDeletedAt, isNotNull);
    });
  });
}
