import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/models/link_in_bio_appearance.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

Map<String, Object?> _profile({bool published = true, String? path}) => {
      'storeName': 'ร้านมินา',
      'slug': 'mina-shop',
      'links': [
        {'id': 'shop', 'title': 'ร้านค้า', 'url': 'https://example.com/shop'}
      ],
      'isPublished': published,
      'publishedAt': published ? '2026-10-05T00:00:00.000Z' : null,
      'updatedAt': '2026-10-05T00:00:00.000Z',
      'publicPath': published ? (path ?? '/p/mina-shop') : null,
    };

Future<void> _withServer(
  Future<void> Function(PostDeeApiClient client) run,
  Future<Map<String, Object?>> Function(HttpRequest request) handle,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final subscription = server.listen((request) async {
    final body = await handle(request);
    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode(body));
    await request.response.close();
  });
  try {
    await run(PostDeeApiClient(
      baseUrl: 'http://${server.address.address}:${server.port}/api/',
    ));
  } finally {
    await subscription.cancel();
    await server.close(force: true);
  }
}

void main() {
  for (final method in ['GET', 'POST', 'DELETE']) {
    test('profile $method negotiates the 3D catalog before decoding', () async {
      String? observedMethod;
      String? observedCatalog;
      await _withServer((client) async {
        switch (method) {
          case 'GET':
            await client.loadLinkInBioProfile();
          case 'POST':
            await client.publishLinkInBioProfile(
                storeName: 'ร้านมินา',
                slug: 'mina-shop',
                links: const [
                  LinkInBioLinkResult(
                      id: 'shop',
                      title: 'ร้านค้า',
                      url: 'https://example.com/shop')
                ]);
          case 'DELETE':
            await client.unpublishLinkInBioProfile();
        }
      }, (request) async {
        observedMethod = request.method;
        observedCatalog = request.headers.value('X-PostDee-Profile-Catalog');
        return {
          'status': 'ok',
          'profile': _profile(published: method != 'DELETE')
        };
      });
      expect(observedMethod, method);
      expect(observedCatalog, '5');
    });
  }

  test('publish names the page it was made from only when asked to', () async {
    final bodies = <Map<String, Object?>>[];
    await _withServer((client) async {
      Future<void> publish(({DateTime? updatedAt})? madeFrom) =>
          client.publishLinkInBioProfile(
              storeName: 'ร้านมินา',
              slug: 'mina-shop',
              links: const [
                LinkInBioLinkResult(
                    id: 'shop',
                    title: 'ร้านค้า',
                    url: 'https://example.com/shop')
              ],
              madeFrom: madeFrom);
      await publish(null);
      await publish((updatedAt: null));
      await publish((updatedAt: DateTime.utc(2026, 12, 23, 1, 2, 3, 456)));
    }, (request) async {
      bodies.add((jsonDecode(await utf8.decoder.bind(request).join()) as Map)
          .cast<String, Object?>());
      return {'status': 'ok', 'profile': _profile()};
    });
    expect(bodies[0], isNot(contains('expectedUpdatedAt')));
    expect(bodies[1], containsPair('expectedUpdatedAt', null));
    expect(bodies[2],
        containsPair('expectedUpdatedAt', '2026-12-23T01:02:03.456Z'));
  });

  test('older profile responses receive legacy appearance defaults', () {
    final profile = LinkInBioProfileResult.fromJson(_profile(),
        apiBaseUri: Uri.parse('https://api.example.com'));
    expect(profile.appearance.toJson(), const LinkInBioAppearance().toJson());
  });

  test(
      'profile appearance and per-link options round trip without changing legacy link JSON',
      () {
    final appearance =
        LinkInBioAppearance.forTheme('shop').copyWith(featuredLinkId: 'shop');
    final json = _profile()..['appearance'] = appearance.toJson();
    json['links'] = [
      {
        'id': 'shop',
        'title': 'ร้านค้า',
        'url': 'https://example.com/shop',
        'category': 'สินค้า',
        'icon': 'shopee',
        'font': 'prompt',
        'textColor': '#ffffff',
        'buttonColor': '#e85d24'
      }
    ];
    final profile = LinkInBioProfileResult.fromJson(json,
        apiBaseUri: Uri.parse('https://api.example.com'));
    expect(profile.appearance.toJson(), appearance.toJson());
    expect(profile.links.single.toJson(), (json['links'] as List).single);
    expect(
        const LinkInBioLinkResult(
                id: 'a', title: 'เดิม', url: 'https://example.com')
            .toJson(),
        {'id': 'a', 'title': 'เดิม', 'url': 'https://example.com'});
  });

  for (final badAppearance in <Object?>[
    null,
    {},
    {'version': 2},
    {
      ...const LinkInBioAppearance().toJson(),
      'buttonColor': 'red;display:none'
    },
    {...const LinkInBioAppearance().toJson(), 'featuredLinkId': 'missing'},
  ]) {
    test(
        'rejects provided malformed or inconsistent profile appearance $badAppearance',
        () {
      expect(
          () => LinkInBioProfileResult.fromJson(
              _profile()..['appearance'] = badAppearance,
              apiBaseUri: Uri.parse('https://api.example.com')),
          throwsA(isA<ApiException>()));
    });
  }

  for (final badOptions in <Map<String, Object?>>[
    {'icon': 'script'},
    {'font': 'url(evil)'},
    {'textColor': 'red'},
    {'buttonColor': '#fff'},
    {'category': 'x' * 61},
    {'category': 123},
  ]) {
    test('rejects malformed link options $badOptions', () {
      expect(
          () => LinkInBioLinkResult.fromJson({
                'id': 'a',
                'title': 'ร้าน',
                'url': 'https://example.com',
                ...badOptions
              }),
          throwsA(isA<ApiException>()));
    });
  }

  // Audit run-4 finding ส3: the editor and the server accept email and phone
  // buttons, so reading a saved profile back must accept them too.
  for (final contact in [
    'mailto:shop+sales@example.com',
    'mailto:Seller+Deals@Example.com',
    'tel:+66812345678',
    'tel:0812345678',
  ]) {
    test('reads back a saved contact button $contact', () {
      final json = _profile()
        ..['links'] = [
          {'id': 'shop', 'title': 'ร้านค้า', 'url': 'https://example.com/shop'},
          {'id': 'contact', 'title': 'ติดต่อร้าน', 'url': contact},
        ];
      final profile = LinkInBioProfileResult.fromJson(json,
          apiBaseUri: Uri.parse('https://api.example.com'));
      expect(profile.links.map((link) => link.url),
          ['https://example.com/shop', contact]);
    });
  }

  for (final unsafe in [
    'javascript:alert(1)',
    'ftp://example.com/file',
    'https://user:secret@example.com',
    'example.com',
    'mailto:a@example.com,b@example.com',
    'mailto:shop@example.com?subject=hi',
    'mailto:shop@example.com?bcc=x@example.com',
    'tel:+66 81 234 5678',
    'tel:123',
    'tel:+66812345678;ext=1',
  ]) {
    test('still refuses an unsafe saved destination $unsafe', () {
      final json = _profile()
        ..['links'] = [
          {'id': 'bad', 'title': 'ปุ่ม', 'url': unsafe},
        ];
      expect(
          () => LinkInBioProfileResult.fromJson(json,
              apiBaseUri: Uri.parse('https://api.example.com')),
          throwsA(isA<ApiException>()));
    });
  }

  test('a page published with email and phone buttons loads again', () async {
    const links = [
      LinkInBioLinkResult(
          id: 'email', title: 'ส่งอีเมล', url: 'mailto:shop@example.com'),
      LinkInBioLinkResult(id: 'phone', title: 'โทรหาร้าน', url: 'tel:+66812345678'),
    ];
    Object? storedLinks;
    await _withServer((client) async {
      final published = await client.publishLinkInBioProfile(
          storeName: 'ร้านมินา', slug: 'mina-shop', links: links);
      expect(published.links.map((link) => link.url),
          ['mailto:shop@example.com', 'tel:+66812345678']);
      final loaded = await client.loadLinkInBioProfile();
      expect(loaded?.links.map((link) => link.url),
          ['mailto:shop@example.com', 'tel:+66812345678']);
    }, (request) async {
      if (request.method == 'POST') {
        final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
        storedLinks = body['links'];
      }
      return {
        'status': 'ok',
        'profile': _profile()..['links'] = storedLinks,
      };
    });
  });

  test(
      'publish sends optional appearance and rejects invalid styling before a request',
      () async {
    final appearance = LinkInBioAppearance.forTheme('pastel');
    await _withServer((client) async {
      final result = await client.publishLinkInBioProfile(
          storeName: 'ร้านมินา',
          slug: 'mina-shop',
          links: const [
            LinkInBioLinkResult(
                id: 'shop', title: 'ร้านค้า', url: 'https://example.com/shop')
          ],
          appearance: appearance);
      expect(result.appearance.themeId, 'pastel');
    }, (request) async {
      final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
      expect(body['appearance'], appearance.toJson());
      return {
        'status': 'ok',
        'profile': _profile()..['appearance'] = appearance.toJson()
      };
    });
    final client = PostDeeApiClient(baseUrl: 'http://127.0.0.1:1');
    await expectLater(
        client.publishLinkInBioProfile(
            storeName: 'ร้าน',
            slug: 'our-shop',
            links: const [
              LinkInBioLinkResult(
                  id: 'shop', title: 'ร้าน', url: 'https://example.com')
            ],
            appearance: const LinkInBioAppearance(buttonColor: 'unsafe')),
        throwsA(isA<ApiException>()));
  });
  test('rejects a double-hyphen slug even when its public path matches', () {
    final json = _profile()
      ..['slug'] = 'my--shop'
      ..['publicPath'] = '/p/my--shop';
    expect(
      () => LinkInBioProfileResult.fromJson(json,
          apiBaseUri: Uri.parse('https://api.example.com')),
      throwsA(isA<ApiException>()),
    );
  });

  test('loads confirmed profile and resolves public path on actual API origin',
      () async {
    await _withServer((client) async {
      final profile = await client.loadLinkInBioProfile();
      expect(profile!.storeName, 'ร้านมินา');
      expect(profile.publicUrl!.path, '/p/mina-shop');
      expect(profile.publicUrl!.host, '127.0.0.1');
      expect(profile.publicUrl!.scheme, 'http');
      expect(profile.publicUrl!.hasQuery, isFalse);
      expect(profile.links.single.title, 'ร้านค้า');
    }, (request) async {
      expect(request.method, 'GET');
      expect(request.uri.path, '/link-in-bio');
      await request.drain<void>();
      return {'status': 'ok', 'profile': _profile()};
    });
  });

  test(
      'null profile is a confirmed empty account, malformed success is rejected',
      () async {
    await _withServer((client) async {
      expect(await client.loadLinkInBioProfile(), isNull);
    }, (request) async => {'status': 'ok', 'profile': null});
    await _withServer((client) async {
      await expectLater(
          client.loadLinkInBioProfile(), throwsA(isA<ApiException>()));
    }, (request) async => {'status': 'ok'});
  });

  for (final path in [
    '//evil.example/p/mina-shop',
    'https://evil.example/p/mina-shop',
    '/p/another-shop',
    '/p/mina-shop?redirect=evil',
    '/p/mina-shop#fragment',
    '/other/mina-shop',
    '/p/my--shop',
  ]) {
    test('rejects untrusted public path $path', () async {
      await _withServer((client) async {
        await expectLater(
            client.loadLinkInBioProfile(), throwsA(isA<ApiException>()));
      }, (request) async => {'status': 'ok', 'profile': _profile(path: path)});
    });
  }

  test('publish serializes only entered real links and unpublish uses DELETE',
      () async {
    await _withServer((client) async {
      final published = await client.publishLinkInBioProfile(
        storeName: 'ร้านมินา',
        slug: 'mina-shop',
        links: const [
          LinkInBioLinkResult(
              id: 'shop', title: 'ร้านค้า', url: 'https://example.com/shop'),
        ],
      );
      expect(published.isPublished, isTrue);
      final unpublished = await client.unpublishLinkInBioProfile();
      expect(unpublished.isPublished, isFalse);
      expect(unpublished.publicUrl, isNull);
    }, (request) async {
      expect(request.uri.path, '/link-in-bio/publish');
      if (request.method == 'POST') {
        final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
        expect(body, {
          'storeName': 'ร้านมินา',
          'slug': 'mina-shop',
          'links': [
            {
              'id': 'shop',
              'title': 'ร้านค้า',
              'url': 'https://example.com/shop'
            }
          ],
        });
        return {'status': 'ok', 'profile': _profile()};
      }
      expect(request.method, 'DELETE');
      await request.drain<void>();
      return {'status': 'ok', 'profile': _profile(published: false)};
    });
  });

  group('short public store link', () {
    final apiBaseUri = Uri.parse('https://api.example.com');
    Map<String, Object?> withPublicUrl(Object? publicUrl,
            {bool published = true, String? path}) =>
        _profile(published: published, path: path)..['publicUrl'] = publicUrl;

    for (final url in [
      'https://postdee.link/mina-shop',
      'https://postdee.link/p/mina-shop',
      'https://api.example.com/p/mina-shop',
    ]) {
      test('shows the trusted server link $url', () {
        final profile = LinkInBioProfileResult.fromJson(withPublicUrl(url),
            apiBaseUri: apiBaseUri);
        expect(profile.publicUrl.toString(), url);
        expect(profile.publicPath, '/p/mina-shop');
      });
    }

    for (final url in <Object?>[
      null,
      42,
      '',
      'https://evil.example/mina-shop',
      'https://postdee.link.evil.example/mina-shop',
      'https://evilpostdee.link/mina-shop',
      'http://postdee.link/mina-shop',
      '//postdee.link/mina-shop',
      'postdee.link/mina-shop',
      'https://POSTDEE.LINK/mina-shop',
      'https://user@postdee.link/mina-shop',
      'https://postdee.link:8443/mina-shop',
      'https://postdee.link:443/mina-shop',
      'https://postdee.link/another-shop',
      'https://postdee.link/p/another-shop',
      'https://postdee.link/mina-shop/',
      'https://postdee.link//mina-shop',
      'https://postdee.link/other/mina-shop',
      'https://postdee.link/p/mina-shop/images/logo',
      'https://postdee.link/mina-shop?redirect=evil',
      'https://postdee.link/mina-shop#fragment',
      'https://postdee.link/MINA-SHOP',
      'https://api.example.com/mina-shop',
      'http://api.example.com/p/mina-shop',
    ]) {
      test('falls back to the API-host link for untrusted $url', () {
        final profile = LinkInBioProfileResult.fromJson(withPublicUrl(url),
            apiBaseUri: apiBaseUri);
        expect(profile.publicUrl.toString(),
            'https://api.example.com/p/mina-shop');
      });
    }

    test('keeps every public path guard when a trusted link is present', () {
      for (final path in [
        '//evil.example/p/mina-shop',
        'https://evil.example/p/mina-shop',
        '/p/another-shop',
        '/p/mina-shop?redirect=evil',
        '/p/mina-shop#fragment',
        '/other/mina-shop',
        '/mina-shop',
      ]) {
        expect(
            () => LinkInBioProfileResult.fromJson(
                withPublicUrl('https://postdee.link/mina-shop', path: path),
                apiBaseUri: apiBaseUri),
            throwsA(isA<ApiException>()),
            reason: path);
      }
    });

    test('an unpublished page never shows a link', () {
      final profile = LinkInBioProfileResult.fromJson(
          withPublicUrl('https://postdee.link/mina-shop', published: false),
          apiBaseUri: apiBaseUri);
      expect(profile.publicUrl, isNull);
      expect(profile.publicPath, isNull);
    });

    test('trusts only the configured public host', () {
      final custom = LinkInBioProfileResult.fromJson(
          withPublicUrl('https://links.example.com/mina-shop'),
          apiBaseUri: apiBaseUri,
          publicStoreLinkHost: 'links.example.com');
      expect(custom.publicUrl.toString(), 'https://links.example.com/mina-shop');
      final other = LinkInBioProfileResult.fromJson(
          withPublicUrl('https://postdee.link/mina-shop'),
          apiBaseUri: apiBaseUri,
          publicStoreLinkHost: 'links.example.com');
      expect(other.publicUrl.toString(), 'https://api.example.com/p/mina-shop');
      for (final host in ['', 'evil.example/x', 'localhost', '127.0.0.1']) {
        final unset = LinkInBioProfileResult.fromJson(
            withPublicUrl('https://$host/mina-shop'),
            apiBaseUri: apiBaseUri,
            publicStoreLinkHost: host);
        expect(unset.publicUrl.toString(),
            'https://api.example.com/p/mina-shop',
            reason: host);
      }
    });

    test('the client trusts postdee.link by default', () async {
      await _withServer((client) async {
        final profile = await client.loadLinkInBioProfile();
        expect(profile!.publicUrl.toString(), 'https://postdee.link/mina-shop');
      },
          (request) async => {
                'status': 'ok',
                'profile': withPublicUrl('https://postdee.link/mina-shop')
              });
    });
  });

  test('publish rejects a response that does not confirm publication',
      () async {
    await _withServer((client) async {
      await expectLater(
        client.publishLinkInBioProfile(
            storeName: 'ร้านมินา',
            slug: 'mina-shop',
            links: const [
              LinkInBioLinkResult(
                  id: 'shop', title: 'ร้านค้า', url: 'https://example.com/shop')
            ]),
        throwsA(isA<ApiException>()),
      );
    },
        (request) async =>
            {'status': 'ok', 'profile': _profile(published: false)});
  });
}
