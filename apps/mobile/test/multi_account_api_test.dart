import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

// Several social accounts per channel (2026-11-14). Every new field is
// additive: an older API payload must read exactly as before.
final _revA = 'a' * 64;
final _revB = 'b' * 64;

Map<String, Object?> _tikTok({Object? accounts, Object? canAddAccount}) => {
      'platform': 'TIKTOK',
      'connected': true,
      'connectionId': 'c1',
      'connectionRevision': _revA,
      'displayName': '@shop_a',
      'externalAccountId': 'ext-a',
      'connectedAt': '2026-11-01T00:00:00.000Z',
      'directPostEnabled': true,
      if (accounts != null) 'accounts': accounts,
      if (canAddAccount != null) 'canAddAccount': canAddAccount,
    };

Map<String, Object?> _account(String id, String revision,
        {String? name, bool locked = false}) =>
    {
      'connectionId': id,
      'connectionRevision': revision,
      if (name != null) 'displayName': name,
      'externalAccountId': 'ext-$id',
      'connectedAt': '2026-11-02T00:00:00.000Z',
      'locked': locked,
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

void main() {
  group('connection parsing', () {
    test('an older payload means the top-level account only', () {
      final result = SocialConnectionResult.fromJson(_tikTok());
      expect(result.accounts, hasLength(1));
      expect(result.accounts.single.connectionId, 'c1');
      expect(result.accounts.single.connectionRevision, _revA);
      expect(result.accounts.single.label, '@shop_a');
      expect(result.accounts.single.locked, isFalse);
      expect(result.unlockedAccounts, hasLength(1));
      expect(result.accountLimit, 1);
      expect(result.multiAccountEnabled, isFalse);
      expect(result.canAddAccount, isFalse);
      expect(result.forAccount('c1'), same(result));
      expect(result.forAccount('unknown'), same(result));
    });

    test('a platform that is not connected has no accounts', () {
      final result = SocialConnectionResult.fromJson({
        'platform': 'YOUTUBE_SHORTS',
        'connected': false,
        'accounts': [_account('ghost', _revA)],
        'canAddAccount': true,
      }, accountLimit: 3, multiAccountEnabled: true);
      expect(result.accounts, isEmpty);
      expect(result.canAddAccount, isFalse);
    });

    test('the account list, lock and add rule are read defensively', () {
      final result = SocialConnectionResult.fromJson(
          _tikTok(accounts: [
            _account('c1', _revA, name: '@shop_a'),
            _account('c2', _revB, name: '@shop_b', locked: true),
            _account('c2', _revB, name: 'duplicate'),
            {'connectionId': '', 'locked': false},
            {'connectionId': 'x' * 257},
            'not-an-account',
            _account('c3', 'not-hex', name: '   '),
          ], canAddAccount: true),
          accountLimit: 2,
          multiAccountEnabled: true);
      expect(result.accounts.map((a) => a.connectionId), ['c1', 'c2', 'c3']);
      expect(result.accounts[1].locked, isTrue);
      expect(result.accounts[2].connectionRevision, isNull);
      // A blank display name falls back to the account ID.
      expect(result.accounts[2].label, 'ext-c3');
      expect(result.unlockedAccounts.map((a) => a.connectionId), ['c1', 'c3']);
      expect(result.canAddAccount, isTrue);
      expect(result.accountLimit, 2);

      final second = result.forAccount('c2');
      expect(second.connectionId, 'c2');
      expect(second.connectionRevision, _revB);
      expect(second.displayName, '@shop_b');
      expect(second.externalAccountId, 'ext-c2');
      expect(second.directPostEnabled, isTrue);
      expect(second.platform, 'TIKTOK');
      expect(second.accounts, hasLength(3));
    });

    test('canAddAccount needs the switch to be on', () {
      final result = SocialConnectionResult.fromJson(
          _tikTok(canAddAccount: true),
          accountLimit: 2,
          multiAccountEnabled: false);
      expect(result.canAddAccount, isFalse);
    });

    test('account limits outside 1..10 are ignored', () {
      expect(readSocialAccountLimit(2), 2);
      for (final value in [0, 11, -1, '2', 2.0, null]) {
        expect(readSocialAccountLimit(value), isNull);
      }
    });
  });

  group('readiness parsing', () {
    test('older entries have no accounts and keep their primary state', () {
      final value = SocialPublishingConnectionReadiness.fromJson({
        'platform': 'TIKTOK',
        'state': 'ready',
        'connectionId': 'c1',
        'connectionRevision': _revA,
      });
      expect(value.accounts, isEmpty);
      expect(value.locked, isFalse);
      expect(value.forAccount('c2'), same(value));
      expect(value.blocksPublishing, isFalse);
    });

    test('each account has its own state and a locked one blocks', () {
      final value = SocialPublishingConnectionReadiness.fromJson({
        'platform': 'TIKTOK',
        'state': 'ready',
        'connectionId': 'c1',
        'connectionRevision': _revA,
        'accounts': [
          {
            'connectionId': 'c1',
            'connectionRevision': _revA,
            'state': 'ready',
            'locked': false
          },
          {
            'connectionId': 'c2',
            'connectionRevision': _revB,
            'state': 'permission_missing',
            'reasonCode': 'PUBLISH_PERMISSION_MISSING',
            'locked': false
          },
          {
            'connectionId': 'c3',
            'connectionRevision': _revB,
            'state': 'ready',
            'reasonCode': 'provider-private',
            'locked': true
          },
        ],
      });
      expect(value.accounts, hasLength(3));
      final second = value.forAccount('c2');
      expect(second.connectionId, 'c2');
      expect(second.connectionRevision, _revB);
      expect(second.state, SocialPublishingState.permissionMissing);
      expect(second.reasonCode, 'PUBLISH_PERMISSION_MISSING');
      expect(second.blocksPublishing, isTrue);
      final third = value.forAccount('c3');
      expect(third.locked, isTrue);
      expect(third.reasonCode, isNull);
      expect(third.blocksPublishing, isTrue);
      expect(value.forAccount(null), same(value));
    });
  });

  group('subscription and post fields', () {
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

    test('older subscription payloads mean one account per channel', () {
      final value = subscription({});
      expect(value.socialAccountsPerPlatform, 1);
      expect(value.socialAccountsPerPlatformByPlan, isNull);
    });

    test('per-plan limits are kept only for known plans and valid numbers', () {
      final value = subscription({
        'socialAccountsPerPlatform': 2,
        'socialAccountsPerPlatformByPlan': {
          'BASIC': 1,
          'STARTER': 1,
          'PRO': 2,
          'BUSINESS': 3,
          'ENTERPRISE': 9,
          'FREE': 'x',
        },
      });
      expect(value.socialAccountsPerPlatform, 2);
      expect(value.socialAccountsPerPlatformByPlan,
          {'BASIC': 1, 'STARTER': 1, 'PRO': 2, 'BUSINESS': 3});
      expect(subscription({'socialAccountsPerPlatform': 99})
          .socialAccountsPerPlatform, 1);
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

    test('a post request names accounts only when some were chosen', () {
      const plain = CreatePostRequest(
          clientRequestId: 'r',
          caption: 'c',
          videoS3Key: 'k',
          platforms: ['TIKTOK']);
      expect(plain.toJson().containsKey('platformAccounts'), isFalse);
      const chosen = CreatePostRequest(
          clientRequestId: 'r',
          caption: 'c',
          videoS3Key: 'k',
          platforms: ['TIKTOK'],
          platformAccounts: {'TIKTOK': 'c2'});
      expect(chosen.toJson()['platformAccounts'], {'TIKTOK': 'c2'});
    });
  });

  group('requests', () {
    test('the connections list carries the plan limit to every platform',
        () async {
      final (server, task) = await _serve((request) async {
        expect(request.method, 'GET');
        expect(request.uri.path, '/social-connections');
        _json(request, {
          'status': 'ok',
          'accountLimit': 3,
          'multiAccountEnabled': true,
          'connections': [
            _tikTok(accounts: [_account('c1', _revA)], canAddAccount: true),
            {'platform': 'YOUTUBE_SHORTS', 'connected': false},
          ],
        });
      });
      try {
        final results = await _client(server).listSocialConnections();
        expect(results.map((r) => r.accountLimit), [3, 3]);
        expect(results.every((r) => r.multiAccountEnabled), isTrue);
        expect(results.first.canAddAccount, isTrue);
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

    test('active accounts are sent with PUT and the answer is parsed',
        () async {
      final (server, task) = await _serve((request) async {
        expect(request.method, 'PUT');
        expect(request.uri.path, '/social-connections/TIKTOK/active-accounts');
        expect(request.headers.contentType?.mimeType, 'application/json');
        final body = jsonDecode(await utf8.decodeStream(request));
        expect(body, {
          'connectionIds': ['c2', 'c1']
        });
        _json(request, {
          'status': 'ok',
          'accountLimit': 2,
          'multiAccountEnabled': true,
          'connections': [
            _tikTok(accounts: [
              _account('c2', _revB, name: '@shop_b'),
              _account('c1', _revA, name: '@shop_a'),
            ]),
          ],
        });
      });
      try {
        final results = await _client(server)
            .setActiveSocialAccounts('TIKTOK', ['c2', 'c1']);
        expect(results.single.accounts.map((a) => a.connectionId),
            ['c2', 'c1']);
        expect(results.single.accountLimit, 2);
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

    test('connect sends reconnectConnectionId only for a saved account',
        () async {
      final bodies = <Object?>[];
      final (server, task) = await _serve((request) async {
        bodies.add(jsonDecode(await utf8.decodeStream(request)));
        _json(request, {'connectUrl': 'https://www.tiktok.com/auth'});
      });
      try {
        final client = _client(server);
        await client.createSocialConnectionLink('TIKTOK',
            returnTarget: 'android');
        await client.createSocialConnectionLink('TIKTOK',
            returnTarget: 'android', reconnectConnectionId: 'c2');
        await client.createSocialConnectionLink('TIKTOK',
            reconnectConnectionId: '  ');
        await client.createSocialConnectionLink('TIKTOK',
            reconnectConnectionId: 'x' * 257);
        expect(bodies, [
          {'returnTarget': 'android'},
          {'returnTarget': 'android', 'reconnectConnectionId': 'c2'},
          <String, Object?>{},
          <String, Object?>{},
        ]);
      } finally {
        await server.close(force: true);
        await task;
      }
    });

    test('the limit-reached refusal carries the plan limit', () async {
      final (server, task) = await _serve((request) async {
        _json(
            request,
            {
              'code': 'SOCIAL_ACCOUNT_LIMIT_REACHED',
              'accountLimit': 2,
              'message': 'limit'
            },
            status: 409);
      });
      try {
        await expectLater(
            _client(server).createSocialConnectionLink('TIKTOK'),
            throwsA(isA<ApiException>()
                .having((e) => e.code, 'code', 'SOCIAL_ACCOUNT_LIMIT_REACHED')
                .having((e) => e.accountLimit, 'accountLimit', 2)));
      } finally {
        await server.close(force: true);
        await task;
      }
    });
  });
}
