import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

// Reminder channels (API 2026-12-16) in the API client: the models read the
// new fields and still read older answers, and every call goes to the
// contract's path with the contract's body. Since 2026-12-17 each reminder
// kind is a platform of its own (INSTAGRAM_PERSONAL, FACEBOOK_PROFILE,
// FACEBOOK_GROUP); an older server's entry under INSTAGRAM_REELS or
// FACEBOOK_REELS with deliveryMode REMINDER reads as its kind. Plain tests:
// a widget test binding would answer every HTTP request with 400.

class _Request {
  _Request(this.method, this.path, this.headers, this.body);
  final String method;
  final String path;
  final HttpHeaders headers;
  final Object? body;
}

/// Answers every request with [body] and records it.
Future<(HttpServer, List<_Request>)> _server(Map<String, Object?> body,
    {int status = 200}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final requests = <_Request>[];
  server.listen((request) async {
    final text = await utf8.decoder.bind(request).join();
    requests.add(_Request(request.method, request.uri.path, request.headers,
        text.isEmpty ? null : jsonDecode(text)));
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    await request.response.close();
  });
  return (server, requests);
}

PostDeeApiClient _client(HttpServer server) => PostDeeApiClient(
      baseUrl: 'http://${server.address.address}:${server.port}',
      authTokenProvider: () async => 'test-token',
    );

Map<String, Object?> _connectionsPayload({bool enabled = true}) => {
      'status': 'ok',
      'reminderChannelsEnabled': enabled,
      'connections': [
        {'platform': 'TIKTOK', 'connected': false},
        {
          'platform': 'INSTAGRAM_REELS',
          'connected': true,
          'connectionId': 'rem-1',
          'displayName': 'ร้านของฉัน',
          'deliveryMode': 'REMINDER',
          'accountKind': 'PERSONAL',
        },
      ],
    };

void main() {
  group('models', () {
    test('a reminder kind reads its own platform, mode and kind', () {
      for (final (platform, kind) in const [
        ('INSTAGRAM_PERSONAL', ReminderAccountKind.personal),
        ('FACEBOOK_PROFILE', ReminderAccountKind.profile),
        ('FACEBOOK_GROUP', ReminderAccountKind.group),
      ]) {
        final channel = SocialConnectionResult.fromJson({
          'platform': platform,
          'connected': true,
          'displayName': 'กลุ่มแม่ค้า',
          'deliveryMode': 'REMINDER',
          'accountKind': kind.apiValue,
        });
        expect(channel.platform, platform);
        expect(channel.isReminder, isTrue, reason: platform);
        expect(channel.deliveryMode, reminderDeliveryMode);
        expect(channel.accountKind, kind);
        expect(kind.platform, platform);
        expect(ReminderAccountKind.fromPlatform(platform), kind);
      }
      // The platform alone makes it a reminder channel.
      final bare = SocialConnectionResult.fromJson(const {
        'platform': 'FACEBOOK_GROUP',
        'connected': true,
      });
      expect(bare.isReminder, isTrue);
      expect(bare.accountKind, ReminderAccountKind.group);
      expect(ReminderAccountKind.group.brandPlatform, 'FACEBOOK_REELS');
      expect(ReminderAccountKind.personal.brandPlatform, 'INSTAGRAM_REELS');
    });

    test("an older server's reminder channel reads as its kind", () {
      SocialConnectionResult read(String platform, String? kind) =>
          SocialConnectionResult.fromJson({
            'platform': platform,
            'connected': true,
            'displayName': 'กลุ่มแม่ค้า',
            'deliveryMode': 'REMINDER',
            if (kind != null) 'accountKind': kind,
          });
      final group = read('FACEBOOK_REELS', 'GROUP');
      expect(group.platform, 'FACEBOOK_GROUP');
      expect(group.isReminder, isTrue);
      expect(group.deliveryMode, reminderDeliveryMode);
      expect(group.accountKind, ReminderAccountKind.group);
      expect(read('FACEBOOK_REELS', 'PROFILE').platform, 'FACEBOOK_PROFILE');
      expect(read('INSTAGRAM_REELS', 'PERSONAL').platform,
          'INSTAGRAM_PERSONAL');
      // No kind, or a kind of the other brand: the brand's first kind.
      expect(read('FACEBOOK_REELS', null).platform, 'FACEBOOK_PROFILE');
      expect(read('INSTAGRAM_REELS', 'GROUP').platform, 'INSTAGRAM_PERSONAL');
      expect(read('INSTAGRAM_REELS', 'GROUP').accountKind,
          ReminderAccountKind.personal);
      // Other platforms are never moved.
      expect(read('TIKTOK', 'PERSONAL').platform, 'TIKTOK');
    });

    test('readiness of an older reminder channel reads as its kind', () {
      final readiness = SocialPublishingConnectionReadiness.fromJson(const {
        'platform': 'INSTAGRAM_REELS',
        'state': 'ready',
        'deliveryMode': 'REMINDER',
        'accountKind': 'PERSONAL',
      });
      expect(readiness.platform, 'INSTAGRAM_PERSONAL');
      expect(
          SocialPublishingConnectionReadiness.fromJson(const {
            'platform': 'FACEBOOK_GROUP',
            'state': 'ready',
          }).platform,
          'FACEBOOK_GROUP');
    });

    test('a daily-limit check leaves reminder kinds out', () {
      const mixed = PlatformDailyLimitCheckPost(
          platforms: ['TIKTOK', 'INSTAGRAM_PERSONAL'], accountSet: 2);
      expect(mixed.automaticOnly!.platforms, ['TIKTOK']);
      expect(mixed.automaticOnly!.accountSet, 2);
      const reminders = PlatformDailyLimitCheckPost(
          platforms: ['FACEBOOK_PROFILE', 'FACEBOOK_GROUP']);
      expect(reminders.automaticOnly, isNull);
      const automatic = PlatformDailyLimitCheckPost(platforms: ['TIKTOK']);
      expect(identical(automatic.automaticOnly, automatic), isTrue);
    });

    test('reminder platform codes name their brand', () {
      expect(reminderPlatformCodes,
          ['INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP']);
      expect(platformBrandCode('INSTAGRAM_PERSONAL'), 'INSTAGRAM_REELS');
      expect(platformBrandCode('FACEBOOK_PROFILE'), 'FACEBOOK_REELS');
      expect(platformBrandCode('FACEBOOK_GROUP'), 'FACEBOOK_REELS');
      expect(platformBrandCode('THREADS'), 'THREADS');
      expect(isReminderPlatformCode('FACEBOOK_GROUP'), isTrue);
      expect(isReminderPlatformCode('FACEBOOK_REELS'), isFalse);
    });

    test('an automatic or older connection is not a reminder channel', () {
      final older = SocialConnectionResult.fromJson(const {
        'platform': 'INSTAGRAM_REELS',
        'connected': true,
        'displayName': 'shop',
      });
      expect(older.isReminder, isFalse);
      expect(older.deliveryMode, isNull);
      expect(older.accountKind, isNull);
      // A kind without the reminder mode is ignored.
      final odd = SocialConnectionResult.fromJson(const {
        'platform': 'INSTAGRAM_REELS',
        'connected': true,
        'accountKind': 'PERSONAL',
      });
      expect(odd.isReminder, isFalse);
      expect(odd.accountKind, isNull);
      // A reminder entry that is not connected is not a usable reminder.
      final gone = SocialConnectionResult.fromJson(const {
        'platform': 'INSTAGRAM_REELS',
        'connected': false,
        'deliveryMode': 'REMINDER',
      });
      expect(gone.isReminder, isFalse);
      expect(gone.platform, 'INSTAGRAM_PERSONAL');
    });

    test('a reminder kind row is a reminder row by its platform', () {
      final row = PostPlatformResult.fromJson(const {
        'postId': 'p1',
        'platform': 'FACEBOOK_GROUP',
        'status': 'PENDING',
        'memberAction': 'WAITING',
      });
      expect(row.isReminder, isTrue);
      expect(row.reminderState, ReminderState.waiting);
    });

    test('a reminder platform result reads the member step', () {
      final row = PostPlatformResult.fromJson(const {
        'postId': 'p1',
        'platform': 'INSTAGRAM_REELS',
        'status': 'PENDING',
        'deliveryMode': 'REMINDER',
        'memberAction': 'DUE',
        'memberNotifiedAt': '2026-12-16T03:00:00.000Z',
      });
      expect(row.isReminder, isTrue);
      expect(row.memberAction, ReminderState.due);
      expect(row.reminderState, ReminderState.due);
      expect(row.memberNotifiedAt, DateTime.utc(2026, 12, 16, 3));
      expect(row.memberConfirmedAt, isNull);

      final notSent = PostPlatformResult.fromJson(const {
        'postId': 'p1',
        'platform': 'FACEBOOK_REELS',
        'status': 'FAILED',
        'deliveryMode': 'REMINDER',
        'errorMessage': 'REMINDER_NOT_SENT',
        'refunded': true,
      });
      expect(notSent.memberAction, isNull);
      expect(notSent.reminderState, ReminderState.notSent);
    });

    test('an older platform result has no reminder state', () {
      final row = PostPlatformResult.fromJson(const {
        'postId': 'p1',
        'platform': 'TIKTOK',
        'status': 'PUBLISHED',
      });
      expect(row.isReminder, isFalse);
      expect(row.reminderState, isNull);
      expect(row.memberAction, isNull);
    });

    test('reminders answer parses and skips entries it cannot read', () {
      final reminders = PostReminders.fromJson(const {
        'status': 'ok',
        'postId': 'p1',
        'postStatus': 'PUBLISHING',
        'reminders': [
          {
            'platform': 'INSTAGRAM_REELS',
            'displayName': 'ร้านของฉัน',
            'accountKind': 'PERSONAL',
            'caption': 'สวัสดี #ขายของ',
            'videoDownloadUrl': 'https://media.example/clip.mp4?sig=1',
            'state': 'DUE',
            'notifiedAt': '2026-12-16T03:00:00.000Z',
            'expiresAt': '2026-12-23T03:00:00.000Z',
          },
          {'platform': 'FACEBOOK_REELS', 'state': 'SOMETHING_NEW'},
          {
            'platform': 'FACEBOOK_REELS',
            'caption': 'x',
            'state': 'POSTED',
            'videoDownloadUrl': 'http://insecure.example/clip.mp4',
            'confirmedAt': '2026-12-16T04:00:00.000Z',
          },
        ],
      });
      expect(reminders.postId, 'p1');
      expect(reminders.postStatus, 'PUBLISHING');
      expect(reminders.reminders, hasLength(2));
      final due = reminders.reminders.first;
      expect(due.state, ReminderState.due);
      expect(due.state.isFinal, isFalse);
      expect(due.accountKind, ReminderAccountKind.personal);
      expect(due.videoDownloadUrl.toString(),
          'https://media.example/clip.mp4?sig=1');
      expect(due.expiresAt, DateTime.utc(2026, 12, 23, 3));
      final posted = reminders.reminders.last;
      expect(posted.state, ReminderState.posted);
      expect(posted.state.isFinal, isTrue);
      // Only an https link is kept.
      expect(posted.videoDownloadUrl, isNull);
    });

    test('a connections answer reads the reminder switch', () {
      expect(SocialConnectionList(const []).reminderChannelsEnabled, isFalse);
    });

    test('channel names follow the API rule', () {
      expect(readReminderChannelName('  ร้านของฉัน  '), 'ร้านของฉัน');
      expect(readReminderChannelName('   '), isNull);
      expect(readReminderChannelName('a' * 60), 'a' * 60);
      expect(readReminderChannelName('a' * 61), isNull);
      expect(readReminderChannelName('bad\nname'), isNull);
    });

    test('only the Android app sends the reminder platforms capability', () {
      // The `reminders` of 2026-12-16 builds no longer counts (API.md,
      // "Reminder channels", Push).
      expect(reminderDeviceCapabilities(isWeb: false, isAndroid: () => true),
          ['reminder_platforms']);
      expect(
          reminderDeviceCapabilities(isWeb: false, isAndroid: () => false),
          isNull);
      expect(reminderDeviceCapabilities(isWeb: true, isAndroid: () => true),
          isNull);
    });
  });

  group('API client', () {
    test('every request names Threads and each reminder kind in the '
        'platforms header', () async {
      final (server, requests) = await _server(_connectionsPayload());
      addTearDown(() => server.close(force: true));
      final connections = await _client(server).listSocialConnections();
      expect(requests.single.headers.value(postDeePlatformsHeader),
          'THREADS,INSTAGRAM_PERSONAL,FACEBOOK_PROFILE,FACEBOOK_GROUP');
      // The header names exactly the kinds the app knows, and never the
      // retired REMINDER token.
      expect(postDeeListedPlatforms,
          ['THREADS', ...reminderPlatformCodes].join(','));
      expect(postDeeListedPlatforms.split(','), isNot(contains('REMINDER')));
      expect(connections, isA<SocialConnectionList>());
      expect((connections as SocialConnectionList).reminderChannelsEnabled,
          isTrue);
      // The older server's INSTAGRAM_REELS reminder entry reads as the
      // personal kind.
      expect(connections.map((c) => c.platform),
          ['TIKTOK', 'INSTAGRAM_PERSONAL']);
      final instagram =
          connections.firstWhere((c) => c.platform == 'INSTAGRAM_PERSONAL');
      expect(instagram.isReminder, isTrue);
      expect(instagram.accountKind, ReminderAccountKind.personal);
    });

    test('kinds of one brand sit side by side in an account set', () async {
      Map<String, Object?> reminder(String platform, String kind) => {
            'platform': platform,
            'connected': true,
            'displayName': 'me',
            'deliveryMode': 'REMINDER',
            'accountKind': kind,
          };
      final (server, _) = await _server({
        ..._connectionsPayload(),
        'multiAccountEnabled': true,
        'accountSets': [
          {
            'setNumber': 1,
            'primary': true,
            'connections': [
              {'platform': 'TIKTOK', 'connected': false},
              {'platform': 'YOUTUBE_SHORTS', 'connected': false},
              {
                'platform': 'INSTAGRAM_REELS',
                'connected': true,
                'displayName': '@shop',
              },
              {'platform': 'FACEBOOK_REELS', 'connected': false},
              {'platform': 'THREADS', 'connected': false},
              reminder('INSTAGRAM_PERSONAL', 'PERSONAL'),
              reminder('FACEBOOK_PROFILE', 'PROFILE'),
              reminder('FACEBOOK_GROUP', 'GROUP'),
            ],
          },
          {
            // An older server: the reminder entry sits in the brand's slot.
            'setNumber': 2,
            'connections': [reminder('FACEBOOK_REELS', 'GROUP')],
          },
        ],
      });
      addTearDown(() => server.close(force: true));
      final list =
          await _client(server).listSocialConnections() as SocialConnectionList;
      final first = list.accountSets.first;
      expect(first.connections, hasLength(8));
      expect(first.connectionFor('INSTAGRAM_REELS')!.isReminder, isFalse);
      expect(first.connectionFor('INSTAGRAM_PERSONAL')!.isReminder, isTrue);
      expect(first.connectionFor('FACEBOOK_PROFILE')!.accountKind,
          ReminderAccountKind.profile);
      expect(first.connectionFor('FACEBOOK_GROUP')!.accountKind,
          ReminderAccountKind.group);
      final second = list.accountSets.last;
      expect(second.connectionFor('FACEBOOK_REELS'), isNull);
      expect(second.connectionFor('FACEBOOK_GROUP')!.isReminder, isTrue);
    });

    test('creating a reminder channel posts its name and set to the kind',
        () async {
      final (server, requests) = await _server({
        ..._connectionsPayload(),
        'reminderChannel': {
          'platform': 'INSTAGRAM_PERSONAL',
          'connected': true,
          'displayName': 'ร้านของฉัน',
          'deliveryMode': 'REMINDER',
          'accountKind': 'PERSONAL',
          'setNumber': 2,
        },
      }, status: 201);
      addTearDown(() => server.close(force: true));
      final saved = await _client(server).createReminderChannel(
          'INSTAGRAM_PERSONAL',
          displayName: '  ร้านของฉัน ',
          setNumber: 2);
      final request = requests.single;
      expect(request.method, 'POST');
      // The kind's own platform says the kind (API 2026-12-18).
      expect(request.path, '/social-connections/INSTAGRAM_PERSONAL/reminder');
      expect(request.body, {'displayName': 'ร้านของฉัน', 'setNumber': 2});
      expect(saved.channel?.platform, 'INSTAGRAM_PERSONAL');
      expect(saved.channel?.isReminder, isTrue);
      expect(saved.setNumber, 2);
      expect(saved.connections, hasLength(2));
    });

    test('a kind already in the set answers SOCIAL_SLOT_OCCUPIED', () async {
      final (server, _) = await _server(
          {'error': 'occupied', 'code': 'SOCIAL_SLOT_OCCUPIED'},
          status: 409);
      addTearDown(() => server.close(force: true));
      Object? error;
      try {
        await _client(server)
            .createReminderChannel('FACEBOOK_GROUP', displayName: 'กลุ่ม');
      } catch (caught) {
        error = caught;
      }
      expect(error, isA<ApiException>());
      expect((error! as ApiException).code, socialSlotOccupiedCode);
      expect(apiErrorMessage(error, languageCode: 'en'),
          'This account already has this kind of channel. Remove it first, or add it to another account.');
    });

    test('renaming sends the new name to the kind', () async {
      final (server, requests) = await _server(_connectionsPayload());
      addTearDown(() => server.close(force: true));
      await _client(server)
          .updateReminderChannel('FACEBOOK_GROUP', displayName: 'กลุ่มใหม่');
      final request = requests.single;
      expect(request.method, 'PATCH');
      expect(request.path, '/social-connections/FACEBOOK_GROUP/reminder');
      expect(request.body, {'displayName': 'กลุ่มใหม่'});
    });

    test('a post reminders read and the answer use the contract paths',
        () async {
      final (server, requests) = await _server({
        'status': 'ok',
        'postId': 'post 1',
        'postStatus': 'PUBLISHED',
        'reminders': const [],
        'reminder': {
          'platform': 'INSTAGRAM_REELS',
          'caption': 'x',
          'state': 'POSTED',
        },
      });
      addTearDown(() => server.close(force: true));
      final client = _client(server);
      await client.loadPostReminders('post 1');
      final answer = await client.sendReminderResult(
          'post 1', 'INSTAGRAM_REELS', ReminderResult.posted);
      expect(requests[0].method, 'GET');
      expect(requests[0].path, '/posts/post%201/reminders');
      expect(requests[1].method, 'POST');
      expect(requests[1].path,
          '/posts/post%201/reminders/INSTAGRAM_REELS/result');
      expect(requests[1].body, {'result': 'POSTED'});
      expect(answer.reminder?.state, ReminderState.posted);
      expect(answer.postStatus, 'PUBLISHED');
    });

    test('device registration sends capabilities only when given', () async {
      final (server, requests) = await _server({'status': 'ok'});
      addTearDown(() => server.close(force: true));
      final client = _client(server);
      await client.registerDeviceToken('tok', language: 'th');
      await client.registerDeviceToken('tok',
          language: 'th', capabilities: reminderDeviceCapabilities(
              isWeb: false, isAndroid: () => true));
      expect(requests[0].path, '/devices');
      expect(requests[0].body, {'token': 'tok', 'language': 'th'});
      expect(requests[1].body, {
        'token': 'tok',
        'language': 'th',
        'capabilities': ['reminder_platforms'],
      });
    });

    test('reminder error codes read as the app own words', () async {
      final (server, _) = await _server({
        'error': 'mixed',
        'code': 'REMINDER_CHANNEL_SEPARATE_POST',
      }, status: 409);
      addTearDown(() => server.close(force: true));
      Object? error;
      try {
        await _client(server).createPost(const CreatePostRequest(
            clientRequestId: 'r1',
            caption: 'x',
            videoS3Key: 'k',
            platforms: ['TIKTOK', 'INSTAGRAM_REELS']));
      } catch (caught) {
        error = caught;
      }
      expect(error, isA<ApiException>());
      expect((error! as ApiException).code, reminderChannelSeparatePostCode);
      expect(apiErrorMessage(error, languageCode: 'th'),
          reminderMixedSendMessage);
      expect(apiErrorMessage(error, languageCode: 'en'),
          reminderMixedSendEnglishMessage);
      for (final language in ['vi', 'tl', 'ja', 'es', 'pt']) {
        expect(apiErrorMessage(error, languageCode: language),
            isNot(startsWith('Reminder channels')),
            reason: language);
      }
      for (final code in [
        reminderChannelsDisabledCode,
        reminderChannelAppUpdateRequiredCode,
        socialSlotOccupiedCode,
        reminderChannelNameInvalidCode,
        reminderNotDueCode,
        reminderAlreadyFinishedCode,
      ]) {
        expect(reminderApiErrorMessage(code, isThai: true), isNotNull,
            reason: code);
        expect(
            localizeApiErrorMessage(
                reminderApiErrorMessage(code, isThai: true)!, 'en'),
            reminderApiErrorMessage(code, isThai: false),
            reason: code);
      }
    });
  });
}
