import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

// Numbered account sets (2026-11-14): each set holds at most one account per
// channel and a post goes to one set. Every new field is additive: an older
// API payload must read exactly as before.
final _revA = 'a' * 64;
final _revB = 'b' * 64;

Map<String, Object?> _tikTok(String id, String revision, String name) => {
      'platform': 'TIKTOK',
      'connected': true,
      'connectionId': id,
      'connectionRevision': revision,
      'displayName': name,
      'externalAccountId': 'ext-$id',
      'connectedAt': '2026-11-01T00:00:00.000Z',
      'directPostEnabled': true,
    };

Map<String, Object?> _off(String platform) =>
    {'platform': platform, 'connected': false};

Map<String, Object?> _set(int number,
        {Object? name,
        bool locked = false,
        bool primary = false,
        List<Map<String, Object?>> connections = const []}) =>
    {
      'setNumber': number,
      'name': name,
      'locked': locked,
      'primary': primary,
      'connections': connections,
    };

Map<String, Object?> _setsPayload({bool enabled = true}) => {
      'status': 'ok',
      'multiAccountEnabled': enabled,
      'accountSetLimit': 2,
      'accountSetMax': 3,
      'connections': [_tikTok('c1', _revA, '@shop_a'), _off('YOUTUBE_SHORTS')],
      'accountSets': [
        _set(3, locked: true, connections: [_tikTok('c3', _revA, '@shop_c')]),
        _set(1, name: '  Shop A  ', primary: true, connections: [
          _tikTok('c1', _revA, '@shop_a'),
          _off('YOUTUBE_SHORTS'),
        ]),
        _set(2, connections: [_tikTok('c2', _revB, '@shop_b')]),
      ],
    };

Future<(HttpServer, Future<void>)> _serve(
    Future<void> Function(HttpRequest request) handle) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final task = () async {
    await for (final request in server) {
      await handle(request);
      await request.response.close();
    }
  }();
  return (server, task);
}

void _json(HttpRequest request, Map<String, Object?> body, {int status = 200}) {
  request.response
    ..statusCode = status
    ..headers.contentType = ContentType.json
    ..write(jsonEncode(body));
}

PostDeeApiClient _client(HttpServer server) => PostDeeApiClient(
    baseUrl: 'http://${server.address.address}:${server.port}');

Future<List<SocialConnectionResult>> _list(Map<String, Object?> payload) async {
  final (server, task) = await _serve((request) async => _json(request, payload));
  try {
    return await _client(server).listSocialConnections();
  } finally {
    await server.close(force: true);
    await task;
  }
}

void main() {
  group('connections parsing', () {
    test('an older payload reads as one account per channel', () async {
      final results = await _list({
        'status': 'ok',
        'connections': [_tikTok('c1', _revA, '@shop_a'), _off('YOUTUBE_SHORTS')],
      });
      expect(results.map((r) => r.platform), ['TIKTOK', 'YOUTUBE_SHORTS']);
      expect(results.first.connectionId, 'c1');
      expect(results.first.directPostEnabled, isTrue);
      expect(socialAccountSetsOf(results), isNull);
      // Callers always got a growable list.
      results.add(const SocialConnectionResult(
          platform: 'FACEBOOK_REELS', connected: false));
      expect(results, hasLength(3));
    });

    test('sets sent while the switch is off keep the single-account view',
        () async {
      final results = await _list(_setsPayload(enabled: false));
      expect(socialAccountSetsOf(results), isNull);
      expect(results.first.connectionId, 'c1');
    });

    test('the switch with no usable set keeps the single-account view',
        () async {
      final results = await _list({
        'status': 'ok',
        'multiAccountEnabled': true,
        'accountSets': [
          {'setNumber': 0, 'connections': []},
          {'setNumber': 1, 'connections': 'x'},
        ],
        'connections': [_tikTok('c1', _revA, '@shop_a')],
      });
      expect(socialAccountSetsOf(results), isNull);
    });

    test('account sets are read in number order with their plan limits',
        () async {
      final results = await _list(_setsPayload());
      final sets = socialAccountSetsOf(results)!;
      expect(results.first.connectionId, 'c1', reason: 'legacy list kept');
      expect(sets.accountSetLimit, 2);
      expect(sets.accountSetMax, 3);
      expect(sets.accountSets.map((s) => s.setNumber), [1, 2, 3]);
      expect(sets.accountSets.map((s) => s.name), ['Shop A', null, null]);
      expect(sets.accountSets.map((s) => s.locked), [false, false, true]);
      expect(sets.activeSets.map((s) => s.setNumber), [1, 2]);
      expect(sets.primarySet?.setNumber, 1);
      expect(sets.setNumbered(2)!.connectionFor('TIKTOK')!.connectionId, 'c2');
      expect(sets.setNumbered(2)!.connectionFor('YOUTUBE_SHORTS'), isNull);
      expect(sets.setNumbered(1)!.hasAccounts, isTrue);
    });

    test('the primary set comes first even when it is not set 1', () async {
      final payload = _setsPayload();
      payload['accountSets'] = [
        _set(1, connections: [_tikTok('c1', _revA, '@a')]),
        _set(2, primary: true, connections: [_tikTok('c2', _revB, '@b')]),
      ];
      final sets = socialAccountSetsOf(await _list(payload))!;
      expect(sets.activeSets.map((s) => s.setNumber), [2, 1]);
      expect(sets.primarySet?.setNumber, 2);
    });

    test('malformed sets, duplicates, long names and unknown channels are dropped',
        () async {
      final payload = _setsPayload();
      payload['accountSets'] = [
        _set(1, name: 'x' * 41, primary: true, connections: [
          _tikTok('c1', _revA, '@a'),
          _tikTok('dup', _revA, '@dup'),
          _off('SHOPEE_VIDEO'),
          {'platform': 7},
        ]),
        _set(1, name: 'second'),
        {'setNumber': 'two', 'connections': []},
        _set(11),
        _set(2, name: 7),
      ];
      final sets = socialAccountSetsOf(await _list(payload))!;
      expect(sets.accountSets.map((s) => s.setNumber), [1, 2]);
      expect(sets.accountSets.first.name, isNull);
      expect(sets.accountSets.first.connections.map((c) => c.connectionId),
          ['c1']);
      expect(sets.accountSets.last.name, isNull);
    });
  });

  group('readiness parsing', () {
    Map<String, Object?> entry(String platform, String id, String revision) => {
          'platform': platform,
          'state': 'ready',
          'connectionId': id,
          'connectionRevision': revision,
        };

    Future<List<SocialPublishingConnectionReadiness>> load(
        Map<String, Object?> payload) async {
      final (server, task) =
          await _serve((request) async => _json(request, payload));
      try {
        return await _client(server).loadSocialPublishingReadiness();
      } finally {
        await server.close(force: true);
        await task;
      }
    }

    test('an older answer has no sets', () async {
      final values = await load({
        'status': 'ok',
        'connections': [entry('TIKTOK', 'c1', _revA)],
      });
      expect(values.single.connectionId, 'c1');
      expect((values as SocialPublishingReadinessList).accountSets, isEmpty);
      expect(values.forSet(1), isNull);
    });

    test('each set carries its own entries', () async {
      final values = await load({
        'status': 'ok',
        'connections': [entry('TIKTOK', 'c1', _revA)],
        'accountSets': [
          {
            'setNumber': 1,
            'locked': false,
            'connections': [entry('TIKTOK', 'c1', _revA)],
          },
          {
            'setNumber': 2,
            'locked': false,
            'connections': [
              entry('TIKTOK', 'c2', _revB),
              entry('TIKTOK', 'dup', _revB),
              {'platform': 'SHOPEE_VIDEO', 'state': 'ready'},
            ],
          },
          {'setNumber': 3, 'locked': true, 'connections': []},
          {'setNumber': 2, 'connections': []},
          {'setNumber': 'x', 'connections': []},
        ],
      }) as SocialPublishingReadinessList;
      expect(values.single.connectionId, 'c1');
      expect(values.accountSets.map((s) => s.setNumber), [1, 2, 3]);
      expect(values.forSet(2)!.map((e) => e.connectionId), ['c2']);
      expect(values.accountSets.last.locked, isTrue);
    });
  });

  group('billing and posts', () {
    SubscriptionStatusResult subscription(Map<String, Object?> extra) =>
        SubscriptionStatusResult.fromJson({
          'userId': 'u',
          'plan': 'PRO',
          'status': 'ACTIVE',
          'canSchedule': true,
          'canUseAiCaptions': true,
          'canUseAnalytics': false,
          ...extra,
        });

    test('older subscription payloads mean one account set', () {
      final value = subscription({});
      expect(value.socialAccountSets, 1);
      expect(value.socialAccountSetsByPlan, isNull);
    });

    test('per-plan set counts are kept only for known plans and valid numbers',
        () {
      final value = subscription({
        'socialAccountSets': 2,
        'socialAccountSetsByPlan': {
          'BASIC': 1,
          'STARTER': 1,
          'PRO': 2,
          'BUSINESS': 3,
          'ENTERPRISE': 9,
          'FREE': 'x',
        },
      });
      expect(value.socialAccountSets, 2);
      expect(value.socialAccountSetsByPlan,
          {'BASIC': 1, 'STARTER': 1, 'PRO': 2, 'BUSINESS': 3});
      expect(subscription({'socialAccountSets': 99}).socialAccountSets, 1);
    });

    test('a post reads bound account names and older posts have none', () {
      final base = {
        'id': 'p',
        'createdAt': '2026-11-14T00:00:00.000Z',
        'platforms': ['TIKTOK'],
      };
      expect(PostSummaryResult.fromJson(base).platformAccountNames, isEmpty);
      final post = CalendarPostResult.fromJson({
        ...base,
        'platformAccountNames': {
          'TIKTOK': ' @shop_b ',
          'YOUTUBE_SHORTS': '',
          'SHOPEE_VIDEO': 'not a supported channel',
          'INSTAGRAM_REELS': 7,
        },
      });
      expect(post.platformAccountNames, {'TIKTOK': '@shop_b'});
    });

    test('a post request names its account set only when given one', () {
      const plain = CreatePostRequest(
          clientRequestId: 'r',
          caption: 'c',
          videoS3Key: 'k',
          platforms: ['TIKTOK']);
      expect(plain.toJson().containsKey('accountSet'), isFalse);
      expect(plain.toJson().containsKey('platformAccounts'), isFalse);
      const chosen = CreatePostRequest(
          clientRequestId: 'r',
          caption: 'c',
          videoS3Key: 'k',
          platforms: ['TIKTOK'],
          accountSet: 2);
      expect(chosen.toJson()['accountSet'], 2);
    });
  });

  group('requests', () {
    test('connect sends the set number only when given one', () async {
      final bodies = <Object?>[];
      final (server, task) = await _serve((request) async {
        expect(request.uri.path, '/social-connections/TIKTOK/connect');
        bodies.add(jsonDecode(await utf8.decodeStream(request)));
        _json(request, {'connectUrl': 'https://www.tiktok.com/auth'});
      });
      try {
        final client = _client(server);
        await client.createSocialConnectionLink('TIKTOK',
            returnTarget: 'android');
        await client.createSocialConnectionLink('TIKTOK',
            returnTarget: 'android', setNumber: 2);
        expect(bodies, [
          {'returnTarget': 'android'},
          {'returnTarget': 'android', 'setNumber': 2},
        ]);
      } finally {
        await server.close(force: true);
        await task;
      }
    });

    test('disconnect names one account only when asked', () async {
      final seen = <String>[];
      final (server, task) = await _serve((request) async {
        seen.add('${request.method} ${request.uri}');
        _json(request, {'status': 'ok'});
      });
      try {
        final client = _client(server);
        await client.disconnectSocialConnection('TIKTOK');
        await client.disconnectSocialConnection('TIKTOK',
            connectionId: 'c/2 &x');
        expect(seen, [
          'DELETE /social-connections/TIKTOK',
          'DELETE /social-connections/TIKTOK?connectionId=c%2F2+%26x',
        ]);
      } finally {
        await server.close(force: true);
        await task;
      }
    });

    test('active sets are sent with PUT and the answer is parsed', () async {
      final (server, task) = await _serve((request) async {
        expect(request.method, 'PUT');
        expect(request.uri.path, '/social-connections/account-sets/active');
        expect(request.headers.contentType?.mimeType, 'application/json');
        expect(jsonDecode(await utf8.decodeStream(request)), {
          'setNumbers': [2, 3]
        });
        _json(request, _setsPayload());
      });
      try {
        final results =
            await _client(server).setActiveSocialAccountSets([2, 3]);
        expect(socialAccountSetsOf(results)!.accountSets, hasLength(3));
      } finally {
        await server.close(force: true);
        await task;
      }
    });

    test('a rename trims the name and a blank name restores the default',
        () async {
      final seen = <String>[];
      final (server, task) = await _serve((request) async {
        expect(request.method, 'PATCH');
        seen.add('${request.uri.path} ${await utf8.decodeStream(request)}');
        _json(request, _setsPayload());
      });
      try {
        final client = _client(server);
        await client.renameSocialAccountSet(2, '  ร้าน B ');
        await client.renameSocialAccountSet(2, '   ');
        await client.renameSocialAccountSet(3, null);
        expect(seen, [
          '/social-connections/account-sets/2 {"name":"ร้าน B"}',
          '/social-connections/account-sets/2 {"name":null}',
          '/social-connections/account-sets/3 {"name":null}',
        ]);
      } finally {
        await server.close(force: true);
        await task;
      }
    });

    test('TikTok options are read for the chosen account', () async {
      final queries = <String>[];
      final (server, task) = await _serve((request) async {
        queries.add(request.uri.query);
        _json(request, {
          'status': 'ok',
          'connectionId': request.uri.queryParameters['connectionId'] ?? 'c1',
          'creatorInfoRevision': _revB,
          'creatorInfo': {
            'creatorAvatarUrl': 'https://example.test/a.png',
            'creatorUsername': 'shop_b',
            'creatorNickname': 'Shop B',
            'privacyLevelOptions': ['SELF_ONLY'],
            'commentDisabled': false,
            'duetDisabled': false,
            'stitchDisabled': false,
            'maxVideoPostDurationSec': 600,
          },
        });
      });
      try {
        final client = _client(server);
        expect((await client.loadTikTokPublishingOptions()).connectionId, 'c1');
        expect(
            (await client.loadTikTokPublishingOptions(connectionId: 'c2'))
                .connectionId,
            'c2');
        expect(queries, ['', 'connectionId=c2']);
      } finally {
        await server.close(force: true);
        await task;
      }
    });
  });
}
