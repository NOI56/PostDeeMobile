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
  // A platform sign-in page an installed app may take. TikTok's web sign-in
  // page never goes to the TikTok app; see the group at the end.
  final connectUri = Uri.parse(
    'https://accounts.google.com/o/oauth2/v2/auth?state=opaque%2Bstate%2Fvalue&redirect_uri=https%3A%2F%2Fapi.postpeer.dev%2Fcallback&code_challenge=original',
  );
  final tikTokAuthorizeUri = Uri.parse(
    'https://www.tiktok.com/v2/auth/authorize/?client_key=awtsuttnhf1xwn8y&scope=user.info.basic%2Cvideo.publish%2Cvideo.upload&response_type=code&redirect_uri=https%3A%2F%2Fapi.postdee.link%2Fsocial-connections%2Ftiktok%2Fcallback&state=opaque%2Bstate&code_challenge=original&code_challenge_method=S256',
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
          returnTarget:
              platform == TargetPlatform.iOS ? 'ios' : 'android',
          launchCustomTab: (_) async {
            calls++;
            return true;
          },
          launchAuthSession: (_, {required callbackScheme}) async {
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
  group('iPhone in-app sign-in sheet', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.iOS);

    for (final (returnTarget, scheme) in [
      ('ios', 'postdee'),
      ('ios-staging', 'postdee-staging'),
    ]) {
      test('$returnTarget opens the sheet with the $scheme return when no app '
          'takes the link', () async {
        final calls = <String>[];
        expect(
          await launchSocialConnectUrl(
            connectUri,
            returnTarget: returnTarget,
            launchCustomTab: (_) async => fail('Android only'),
            launchAuthSession: (uri, {required callbackScheme}) async {
              expect(uri.toString(), connectUri.toString());
              calls.add('sheet:$callbackScheme');
              return true;
            },
            launch: (uri, {required mode, required browserConfiguration}) async {
              expect(uri.toString(), connectUri.toString());
              calls.add(mode.name);
              return false;
            },
          ),
          isTrue,
        );
        expect(calls, ['externalNonBrowserApplication', 'sheet:$scheme']);
      });
    }

    test('an installed app that takes the link opens no sheet', () async {
      final modes = <LaunchMode>[];
      expect(
        await launchSocialConnectUrl(
          connectUri,
          returnTarget: 'ios',
          launchAuthSession: (_, {required callbackScheme}) async =>
              fail('The app took the link'),
          launch: (_, {required mode, required browserConfiguration}) async {
            modes.add(mode);
            return true;
          },
        ),
        isTrue,
      );
      expect(modes, [LaunchMode.externalNonBrowserApplication]);
    });

    for (final sheetThrows in [false, true]) {
      test('a sheet that cannot open ($sheetThrows) falls back to the external '
          'browser, never a web view', () async {
        final calls = <String>[];
        expect(
          await launchSocialConnectUrl(
            connectUri,
            returnTarget: 'ios',
            launchAuthSession: (_, {required callbackScheme}) async {
              calls.add('sheet');
              if (sheetThrows) throw PlatformException(code: 'UNAVAILABLE');
              return false;
            },
            launch: (_, {required mode, required browserConfiguration}) async {
              calls.add(mode.name);
              return mode == LaunchMode.externalApplication;
            },
          ),
          isTrue,
        );
        expect(calls,
            ['externalNonBrowserApplication', 'sheet', 'externalApplication']);
      });
    }

    test('without a return target the browser opens as before', () async {
      final modes = <LaunchMode>[];
      expect(
        await launchSocialConnectUrl(
          connectUri,
          launchAuthSession: (_, {required callbackScheme}) async =>
              fail('No return target, so no sheet'),
          launch: (_, {required mode, required browserConfiguration}) async {
            modes.add(mode);
            return mode == LaunchMode.externalApplication;
          },
        ),
        isTrue,
      );
      expect(modes, [
        LaunchMode.externalNonBrowserApplication,
        LaunchMode.externalApplication,
      ]);
    });

    test('a request that went stale while the app was asked opens no sheet',
        () async {
      var current = true;
      expect(
        await launchSocialConnectUrl(
          connectUri,
          returnTarget: 'ios',
          canContinue: () => current,
          launchAuthSession: (_, {required callbackScheme}) async =>
              fail('Stale request'),
          launch: (_, {required mode, required browserConfiguration}) async {
            current = false;
            return false;
          },
        ),
        isFalse,
      );
    });

    test('the sheet is for iPhone only', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      messenger.setMockMethodCallHandler(channel, (_) async => false);
      final calls = <String>[];
      expect(
        await launchSocialConnectUrl(
          connectUri,
          returnTarget: 'android',
          launchAuthSession: (_, {required callbackScheme}) async =>
              fail('Android uses its Custom Tab'),
          launchCustomTab: (_) async {
            calls.add('custom-tab');
            return true;
          },
          launch: (_, {required mode, required browserConfiguration}) async =>
              fail('The Custom Tab opened'),
        ),
        isTrue,
      );
      expect(calls, ['custom-tab']);
    });

    test('maps each return target to its app return scheme', () {
      expect(socialConnectReturnScheme('android'), 'postdee');
      expect(socialConnectReturnScheme('ios'), 'postdee');
      expect(socialConnectReturnScheme('android-staging'), 'postdee-staging');
      expect(socialConnectReturnScheme('ios-staging'), 'postdee-staging');
      expect(socialConnectReturnScheme(null), isNull);
      expect(socialConnectReturnScheme('web'), isNull);
    });

    test('the iOS Runner uses the system sign-in sheet and swallows the return',
        () async {
      final source = await File('ios/Runner/AppDelegate.swift').readAsString();
      expect(source, contains('import AuthenticationServices'));
      expect(source, contains('ASWebAuthenticationSession('));
      expect(source,
          contains('"com.postdee.postdee_mobile/social_connect_auth_session"'));
      expect(source, contains('prefersEphemeralWebBrowserSession = false'));
      expect(source, contains('registrar.addSceneDelegate(instance)'));
      expect(source, contains('@objc(scene:openURLContexts:)'));
      // Same allowlists as Android and connections_screen.dart.
      expect(source, contains('["postdee", "postdee-staging"]'));
      for (final domain in [
        'tiktok.com',
        'accounts.google.com',
        'instagram.com',
        'facebook.com',
        'postproxy.dev',
        'postpeer.dev',
      ]) {
        expect(source, contains('"$domain"'), reason: domain);
      }
      expect(source, contains(r'host == $0 || host.hasSuffix("." + $0)'));
      // Platforms forbid embedded web views for sign-in.
      for (final embedded in [
        'WKWebView',
        'UIWebView',
        'SFSafariViewController',
      ]) {
        expect(source, isNot(contains(embedded)), reason: embedded);
      }
    });
  });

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

  group("TikTok web sign-in page (PostDee's own TikTok app)", () {
    test('is recognised by host and path only', () {
      for (final url in [
        tikTokAuthorizeUri.toString(),
        'https://www.tiktok.com/v2/auth/authorize?client_key=x',
        'https://tiktok.com/v2/auth/authorize/',
        'https://WWW.TIKTOK.COM/V2/AUTH/AUTHORIZE/',
      ]) {
        expect(isTikTokWebAuthorizeUrl(Uri.parse(url)), isTrue, reason: url);
        expect(isTrustedSocialConnectUrl(url, SocialPlatform.tiktok), isTrue,
            reason: url);
      }
      for (final url in [
        connectUri.toString(),
        'https://www.tiktok.com/login',
        'https://www.tiktok.com/v2/auth/authorized',
        'https://www.tiktok.com.attacker.example/v2/auth/authorize/',
        'https://eviltiktok.com/v2/auth/authorize/',
        'http://www.tiktok.com/v2/auth/authorize/',
        'https://app.postproxy.dev/connect/tiktok',
      ]) {
        expect(isTikTokWebAuthorizeUrl(Uri.parse(url)), isFalse, reason: url);
      }
    });

    test('Android opens the TikTok-sized Custom Tab and never the TikTok app',
        () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return true;
      });
      expect(
        await launchSocialConnectUrl(
          tikTokAuthorizeUri,
          platform: SocialPlatform.tiktok,
          launch: (_, {required mode, required browserConfiguration}) async =>
              fail('The Custom Tab opened, so no external browser'),
        ),
        isTrue,
      );
      expect(calls.map((call) => call.method), ['launch']);
      expect(calls.single.arguments, {
        'url': tikTokAuthorizeUri.toString(),
        'heightFraction': socialConnectSheetHeightFraction(SocialPlatform.tiktok),
      });
    });

    test('Android without a Custom Tab falls back to the browser, not the app',
        () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return false;
      });
      expect(
        await launchSocialConnectUrl(
          tikTokAuthorizeUri,
          platform: SocialPlatform.tiktok,
          launch: (uri, {required mode, required browserConfiguration}) async {
            expect(uri.toString(), tikTokAuthorizeUri.toString());
            calls.add(mode.name);
            return true;
          },
        ),
        isTrue,
      );
      expect(calls, ['launch', 'externalApplication']);
    });

    test('iPhone opens the in-app sign-in sheet without asking the TikTok app',
        () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final calls = <String>[];
      expect(
        await launchSocialConnectUrl(
          tikTokAuthorizeUri,
          platform: SocialPlatform.tiktok,
          returnTarget: 'ios',
          launchCustomTab: (_) async => fail('Android only'),
          launchAuthSession: (uri, {required callbackScheme}) async {
            expect(uri.toString(), tikTokAuthorizeUri.toString());
            calls.add('sheet:$callbackScheme');
            return true;
          },
          launch: (_, {required mode, required browserConfiguration}) async {
            calls.add(mode.name);
            return true;
          },
        ),
        isTrue,
      );
      expect(calls, ['sheet:postdee']);
    });

    test('other platforms still try their installed app first', () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return call.method == 'launchApp';
      });
      for (final url in [
        'https://www.instagram.com/oauth/authorize?state=x',
        'https://www.facebook.com/dialog/oauth?state=x',
        connectUri.toString(),
      ]) {
        calls.clear();
        expect(await launchSocialConnectUrl(Uri.parse(url)), isTrue);
        expect(calls, ['launchApp'], reason: url);
      }
    });
  });
}
