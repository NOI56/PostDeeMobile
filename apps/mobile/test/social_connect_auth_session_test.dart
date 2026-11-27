import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_connect_auth_session.dart';

// The iPhone opens a channel's connection page in the system's in-app
// sign-in sheet (ASWebAuthenticationSession in the iOS Runner). The sheet
// closing is only a signal to check the connection through the API.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('test/social_connect_auth_session');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final connectUri = Uri.parse('https://app.postproxy.dev/connect/abc');

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> iosSays(String method) => messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(MethodCall(method)),
        (_) {},
      );

  test('the app sheet talks to the iOS Runner channel', () {
    expect(SocialConnectAuthSession.defaultChannel.name,
        'com.postdee.postdee_mobile/social_connect_auth_session');
  });

  test('opens the page with its return scheme and stays open until it closes',
      () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    final session = SocialConnectAuthSession(channel: channel);
    var ended = 0;
    final subscription = session.ended.listen((_) => ended++);
    addTearDown(subscription.cancel);

    expect(await session.launch(connectUri, callbackScheme: 'postdee'), isTrue);
    expect(calls.single.method, 'launch');
    expect(calls.single.arguments,
        {'url': connectUri.toString(), 'callbackScheme': 'postdee'});
    expect(session.isOpen, isTrue);

    await iosSays('ended');
    await pumpEventQueue();
    expect(session.isOpen, isFalse);
    expect(ended, 1);
  });

  test('a sheet iOS could not open is not open', () async {
    messenger.setMockMethodCallHandler(channel, (_) async => false);
    final session = SocialConnectAuthSession(channel: channel);
    expect(
        await session.launch(connectUri, callbackScheme: 'postdee-staging'),
        isFalse);
    expect(session.isOpen, isFalse);
  });

  test('a channel failure is not open and reaches the caller', () async {
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'UNAVAILABLE');
    });
    final session = SocialConnectAuthSession(channel: channel);
    await expectLater(session.launch(connectUri, callbackScheme: 'postdee'),
        throwsA(isA<PlatformException>()));
    expect(session.isOpen, isFalse);
  });

  test('a second sheet does not open over the first', () async {
    var launches = 0;
    messenger.setMockMethodCallHandler(channel, (_) async {
      launches++;
      return true;
    });
    final session = SocialConnectAuthSession(channel: channel);
    expect(await session.launch(connectUri, callbackScheme: 'postdee'), isTrue);
    expect(
        await session.launch(connectUri, callbackScheme: 'postdee'), isFalse);
    expect(launches, 1);

    await iosSays('ended');
    await pumpEventQueue();
    expect(await session.launch(connectUri, callbackScheme: 'postdee'), isTrue);
    expect(launches, 2);
  });
}
