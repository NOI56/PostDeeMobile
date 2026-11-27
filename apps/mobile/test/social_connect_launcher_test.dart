import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(
    'com.postdee.postdee_mobile/secure_custom_tabs',
  );
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final connectUri = Uri.parse(
    'https://www.tiktok.com/v2/auth/authorize?state=opaque%2Bstate%2Fvalue&redirect_uri=https%3A%2F%2Fapi.postpeer.dev%2Fcallback&code_challenge=original',
  );

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('Android stops after an installed app opens the unchanged OAuth URL',
      () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      expect(call.arguments, {'url': connectUri.toString()});
      return true;
    });
    final opened = await launchSocialConnectUrl(
      connectUri,
      launchCustomTab: (_) async {
        calls.add('custom-tab');
        return true;
      },
      launch: (_, {required mode, required browserConfiguration}) async {
        calls.add('external');
        return true;
      },
    );
    expect(opened, isTrue);
    expect(calls, ['launchApp']);
  });

  for (final appThrows in [false, true]) {
    test('Android app launch rejection ($appThrows) falls back to a Custom Tab',
        () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        expect(call.arguments, {'url': connectUri.toString()});
        if (appThrows) throw PlatformException(code: 'APP_UNAVAILABLE');
        return false;
      });
      expect(
        await launchSocialConnectUrl(
          connectUri,
          launchCustomTab: (uri) async {
            expect(uri.toString(), connectUri.toString());
            calls.add('custom-tab');
            return true;
          },
          launch: (_, {required mode, required browserConfiguration}) async {
            calls.add('external');
            return true;
          },
        ),
        isTrue,
      );
      expect(calls, ['launchApp', 'custom-tab']);
    });
  }

  for (final customTabThrows in [false, true]) {
    test('Android secure browser rejection ($customTabThrows) falls back externally',
        () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        expect(call.arguments, {'url': connectUri.toString()});
        return false;
      });
      expect(
        await launchSocialConnectUrl(
          connectUri,
          launchCustomTab: (uri) async {
            expect(uri.toString(), connectUri.toString());
            calls.add('custom-tab');
            if (customTabThrows) throw StateError('Custom Tab unavailable');
            return false;
          },
          launch: (uri, {required mode, required browserConfiguration}) async {
            expect(uri.toString(), connectUri.toString());
            expect(mode, LaunchMode.externalApplication);
            calls.add('external');
            return true;
          },
        ),
        isTrue,
      );
      expect(calls, ['launchApp', 'custom-tab', 'external']);
    });
  }

  test('Android reports failure when every safe surface rejects the link',
      () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return false;
    });
    expect(
      await launchSocialConnectUrl(
        connectUri,
        launch: (_, {required mode, required browserConfiguration}) async {
          calls.add('external');
          expect(mode, LaunchMode.externalApplication);
          return false;
        },
      ),
      isFalse,
    );
    expect(calls, ['launchApp', 'launch', 'external']);
  });

  test('iOS tries a universal-link app before any browser', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final modes = <LaunchMode>[];
    expect(
      await launchSocialConnectUrl(
        connectUri,
        launchCustomTab: (_) async => throw StateError('Android only'),
        launch: (uri, {required mode, required browserConfiguration}) async {
          expect(uri.toString(), connectUri.toString());
          modes.add(mode);
          return true;
        },
      ),
      isTrue,
    );
    expect(modes, [LaunchMode.externalNonBrowserApplication]);
  });

  for (final appThrows in [false, true]) {
    test('iOS app launch rejection ($appThrows) falls back to the external browser',
        () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final modes = <LaunchMode>[];
      expect(
        await launchSocialConnectUrl(
          connectUri,
          launch: (uri, {required mode, required browserConfiguration}) async {
            expect(uri.toString(), connectUri.toString());
            modes.add(mode);
            if (mode == LaunchMode.externalNonBrowserApplication) {
              if (appThrows) throw StateError('Universal link unavailable');
              return false;
            }
            return true;
          },
        ),
        isTrue,
      );
      expect(modes, [
        LaunchMode.externalNonBrowserApplication,
        LaunchMode.externalApplication,
      ]);
    });
  }

  for (final platform in [
    TargetPlatform.windows,
    TargetPlatform.linux,
    TargetPlatform.macOS,
  ]) {
    test('desktop $platform uses only the external browser', () async {
      debugDefaultTargetPlatformOverride = platform;
      final modes = <LaunchMode>[];
      messenger.setMockMethodCallHandler(channel, (_) async {
        fail('Desktop must not call the Android channel');
      });
      expect(
        await launchSocialConnectUrl(
          connectUri,
          launch: (_, {required mode, required browserConfiguration}) async {
            modes.add(mode);
            return true;
          },
        ),
        isTrue,
      );
      expect(modes, [LaunchMode.externalApplication]);
    });
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    for (final unsafe in [
      'http://www.tiktok.com/authorize',
      'https://attacker.example/authorize',
      'https://www.tiktok.com@attacker.example/authorize',
      'https://user:password@www.tiktok.com/authorize',
      'https://tiktok.com.attacker.example/authorize',
      'https://accounts.google.com.attacker.example/authorize',
      'https://postproxy.dev.attacker.example/connect',
      'https://evilpostproxy.dev/connect',
      'http://app.postproxy.dev/connect',
      'intent://www.tiktok.com/authorize',
      'javascript:alert(1)',
    ]) {
      test('$platform rejects unsafe OAuth URI $unsafe before launching anything',
          () async {
        debugDefaultTargetPlatformOverride = platform;
        var calls = 0;
        messenger.setMockMethodCallHandler(channel, (_) async {
          calls++;
          return true;
        });
        final opened = await launchSocialConnectUrl(
          Uri.parse(unsafe),
          launchCustomTab: (_) async {
            calls++;
            return true;
          },
          launch: (_, {required mode, required browserConfiguration}) async {
            calls++;
            return true;
          },
        );
        expect(opened, isFalse);
        expect(calls, 0);
      });
    }
  }
  group('publishing provider connect pages', () {
    test('trust postproxy.dev and its subdomains for every platform', () {
      for (final platform in connectablePlatforms) {
        for (final url in [
          'https://postproxy.dev/connect/abc',
          'https://app.postproxy.dev/connect/abc',
          'https://APP.PostProxy.dev/connect/abc',
          // Kept for rollback to the previous provider.
          'https://app.postpeer.dev/connect/abc',
        ]) {
          expect(isTrustedSocialConnectUrl(url, platform), isTrue,
              reason: '$url for ${platform.apiValue}');
        }
      }
    });

    test('reject look-alikes and unsafe forms of postproxy.dev', () {
      for (final url in [
        'https://postproxy.dev.evil.com/connect',
        'https://evilpostproxy.dev/connect',
        'https://postproxy.devil.com/connect',
        'https://postproxy.dev@evil.com/connect',
        'https://user@app.postproxy.dev/connect',
        'http://app.postproxy.dev/connect',
        r'https://evil.com\.postproxy.dev/connect',
        '//app.postproxy.dev/connect',
      ]) {
        expect(isTrustedSocialConnectUrl(url, SocialPlatform.facebookReels),
            isFalse,
            reason: url);
      }
    });

    test('Android trusts the same provider hosts with exact-or-subdomain matching',
        () async {
      final source = await File(
        'android/app/src/main/kotlin/com/postdee/postdee_mobile/MainActivity.kt',
      ).readAsString();
      expect(source, contains('"postproxy.dev"'));
      expect(source, contains('"postpeer.dev"'));
      expect(source, contains(r'host == it || host.endsWith(".$it")'));
    });
  });

  group('connect page opens over PostDee on Android', () {
    test('taller sheets for Facebook and Instagram, at least half the screen',
        () {
      expect(socialConnectSheetHeightFraction(SocialPlatform.tiktok), 0.75);
      expect(
          socialConnectSheetHeightFraction(SocialPlatform.youtubeShorts), 0.75);
      expect(
          socialConnectSheetHeightFraction(SocialPlatform.facebookReels), 0.9);
      expect(
          socialConnectSheetHeightFraction(SocialPlatform.instagramReels), 0.9);
      expect(socialConnectSheetHeightFraction(null), 0.75);
      for (final platform in connectablePlatforms) {
        final fraction = socialConnectSheetHeightFraction(platform);
        expect(fraction, inInclusiveRange(0.5, 1.0));
      }
    });

    for (final platform in connectablePlatforms) {
      test('the native Custom Tab gets ${platform.apiValue}\'s sheet height',
          () async {
        final calls = <MethodCall>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          // No installed app takes the link, so the Custom Tab opens.
          return call.method == 'launch';
        });
        expect(
          await launchSocialConnectUrl(
            connectUri,
            platform: platform,
            launch: (_, {required mode, required browserConfiguration}) async =>
                fail('The Custom Tab opened, so no external browser'),
          ),
          isTrue,
        );
        expect(calls.map((call) => call.method), ['launchApp', 'launch']);
        expect(calls.first.arguments, {'url': connectUri.toString()});
        expect(calls.last.arguments, {
          'url': connectUri.toString(),
          'heightFraction': socialConnectSheetHeightFraction(platform),
        });
      });
    }

    test('Android draws a partial, action-green tab started for a result',
        () async {
      final source = await File(
        'android/app/src/main/kotlin/com/postdee/postdee_mobile/MainActivity.kt',
      ).readAsString();
      expect(source, contains('setInitialActivityHeightPx('));
      expect(source, contains('ACTIVITY_HEIGHT_ADJUSTABLE'));
      expect(source, contains('setBackgroundInteractionEnabled(false)'));
      expect(source, contains('startActivityForResult('));
      expect(source, contains('0xFF087F5B'));
      // The result carries nothing and must not reach the clip picker.
      expect(source,
          contains('if (requestCode == SOCIAL_CONNECT_TAB_REQUEST) return'));
    });
  });
}
