import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_form_memory.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_gateway.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_open_send.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/line_break_expectations.dart';
import 'support/web_composer_fakes.dart';

// Full check 2026-12-23: the website posted the same clip twice when the
// answer to a send got lost and the page was opened again, or when a
// reminder channel was added before trying again.

const _owner = 'web-composer-lost-answer-owner';

/// Keeps posts by their request id and answers as the server does: the same
/// request again is the same post, another one under a used id is refused.
class _Server extends FakeWebComposerGateway implements WebComposerSendLookup {
  final made = <String, CreatePostRequest>{};

  /// The next answers that get lost after the post was made.
  int lostAnswers = 0;
  Object? lookupError;
  final lookups = <String>[];

  @override
  Future<QueuedPostResult> createPost(CreatePostRequest request) async {
    if (postErrors.isNotEmpty) {
      posts.add(request);
      throw postErrors.removeAt(0);
    }
    final earlier = made[request.clientRequestId];
    if (earlier != null && _content(earlier) != _content(request)) {
      posts.add(request);
      throw const ApiException('used',
          statusCode: 409, code: 'IDEMPOTENCY_KEY_REUSED');
    }
    made[request.clientRequestId] = request;
    final answer = await super.createPost(request);
    if (lostAnswers > 0) {
      lostAnswers -= 1;
      throw TimeoutException('answer lost');
    }
    return answer;
  }

  static String _content(CreatePostRequest request) => jsonEncode(
      {...request.toJson()}..remove('sendGroupId'));

  @override
  Future<bool> hasPost(String requestId) async {
    lookups.add(requestId);
    final error = lookupError;
    if (error != null) throw error;
    return made.containsKey(requestId);
  }

  List<List<String>> get madePlatforms =>
      [for (final request in made.values) request.platforms];
}

Finder _key(String value) => find.byKey(ValueKey(value));

String _captionText(WidgetTester tester) =>
    tester.widget<TextField>(_key('web-composer-caption')).controller!.text;

bool _switchOn(WidgetTester tester, String platform) => tester
    .widget<SwitchListTile>(_key('web-composer-channel-$platform'))
    .value;

void main() {
  late _Server server;
  late FakeWebVideoPicker picker;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: _owner, idToken: 'token'));
    server = _Server();
    picker = FakeWebVideoPicker();
  });
  tearDown(PostDeeAuthSessionStore.instance.clear);

  Future<void> open(WidgetTester tester,
      {String language = 'en',
      String? postAgainCaption,
      VoidCallback? onOpenCalendar}) async {
    useWebLayout();
    setWebScreen(tester, const Size(1280, 2600));
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigator,
      theme: AppTheme.light,
      locale: Locale(language),
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: const Scaffold(body: SizedBox.expand()),
    ));
    unawaited(navigator.currentState!.push<bool>(MaterialPageRoute<bool>(
      builder: (_) => WebComposerScreen(
        gateway: server,
        pickVideoFile: picker.call,
        probeVideo: fakeProbe(),
        openConnections: (_) async {},
        onOpenCalendar: onOpenCalendar,
        initialCaption: postAgainCaption,
        initialPlatformApiValues: {
          if (postAgainCaption != null) 'INSTAGRAM_REELS',
        },
      ),
    )));
    await tester.pumpAndSettle();
  }

  /// The browser tab is closed or loaded again: the page is gone.
  Future<void> closeTab(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  }

  Future<String?> stored() async =>
      (await SharedPreferences.getInstance()).getString(
          SharedPreferencesWebComposerFormStore.preferenceKey(_owner));

  Future<void> send(WidgetTester tester,
      {List<String> channels = const ['INSTAGRAM_REELS']}) async {
    await tester.enterText(_key('web-composer-caption'), 'Mango sticky rice');
    for (final channel in channels) {
      await toggleChannel(tester, channel);
    }
    await pickWebVideo(tester, picker, webVideo());
    await tapKey(tester, 'web-composer-submit');
  }

  const reached = 'Your last post reached PostDee. See its result in Calendar.';
  const alreadySent =
      'This post was already sent. Check Calendar before creating a new post.';

  testWidgets('a page opened again says the post arrived and starts empty',
      (tester) async {
    server.lostAnswers = 1;
    await open(tester);
    await send(tester);
    expect(_key('web-composer-submit-error'), findsOneWidget);
    await closeTab(tester);

    var calendarOpened = false;
    await open(tester, onOpenCalendar: () => calendarOpened = true);
    expect(findDisplayText(reached), findsOneWidget);
    expect(_captionText(tester), isEmpty);
    expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
    expect(_key('web-composer-restored'), findsNothing);
    expect(await stored(), isNull, reason: 'said once');

    // The next post is a new one.
    await send(tester);
    expect(_key('web-composer-success'), findsOneWidget);
    expect(server.made, hasLength(2));

    await closeTab(tester);
    server.lostAnswers = 1;
    await open(tester);
    expect(_key('web-composer-reached'), findsNothing);
    await send(tester);
    await closeTab(tester);
    await open(tester, onOpenCalendar: () => calendarOpened = true);
    await tapKey(tester, 'web-composer-reached-calendar');
    expect(calendarOpened, isTrue);
  });

  testWidgets('a post that never arrived comes back and goes out once',
      (tester) async {
    server.postErrors.add(TimeoutException('request lost'));
    await open(tester);
    await send(tester);
    await closeTab(tester);

    await open(tester);
    expect(_key('web-composer-reached'), findsNothing);
    expect(_captionText(tester), 'Mango sticky rice');
    expect(_switchOn(tester, 'INSTAGRAM_REELS'), isTrue);
    await pickWebVideo(tester, picker, webVideo());
    await tapKey(tester, 'web-composer-submit');
    expect(_key('web-composer-success'), findsOneWidget);
    expect(server.made, hasLength(1));
    // Under its first name, in case the first request still arrives.
    expect(server.posts.map((post) => post.clientRequestId).toSet(),
        hasLength(1));
    expect(await stored(), isNull);
  });

  testWidgets('without an answer about it the post is not made twice',
      (tester) async {
    server.lostAnswers = 1;
    await open(tester);
    await send(tester);
    await closeTab(tester);

    server.lookupError = TimeoutException('offline');
    await open(tester);
    expect(_captionText(tester), 'Mango sticky rice');
    await pickWebVideo(tester, picker, webVideo());
    await tapKey(tester, 'web-composer-submit');
    expect(findDisplayText(alreadySent), findsOneWidget);
    expect(server.made, hasLength(1));

    // Once the server answers, the next visit starts empty.
    await closeTab(tester);
    server.lookupError = null;
    await open(tester);
    expect(findDisplayText(reached), findsOneWidget);
    expect(_captionText(tester), isEmpty);
  });

  testWidgets('leaving the page after a lost answer still tells next time',
      (tester) async {
    server.lostAnswers = 1;
    await open(tester);
    await send(tester);
    await tapKey(tester, 'web-composer-close');
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(await stored(), isNot(contains('"caption":"Mango sticky rice","platforms"')),
        reason: 'the member chose not to keep the form');

    await open(tester);
    expect(findDisplayText(reached), findsOneWidget);
    expect(_captionText(tester), isEmpty);
    expect(await stored(), isNull);
  });

  testWidgets('a post again page tells it too', (tester) async {
    server.lostAnswers = 1;
    await open(tester, postAgainCaption: 'Mango sticky rice');
    await pickWebVideo(tester, picker, webVideo());
    await tapKey(tester, 'web-composer-submit');
    await closeTab(tester);

    await open(tester, postAgainCaption: 'Mango sticky rice');
    expect(findDisplayText(reached), findsOneWidget);
    expect(_captionText(tester), 'Mango sticky rice');
  });

  testWidgets('a caption changed after the send is kept as a new post',
      (tester) async {
    server.lostAnswers = 1;
    await open(tester);
    await send(tester);
    await tester.enterText(_key('web-composer-caption'), 'Coconut pancakes');
    await tester.pumpAndSettle();
    await closeTab(tester);

    await open(tester);
    expect(findDisplayText(reached), findsOneWidget);
    expect(_captionText(tester), 'Coconut pancakes');
    await pickWebVideo(tester, picker, webVideo(name: 'pancakes.mp4'));
    await tapKey(tester, 'web-composer-submit');
    expect(_key('web-composer-success'), findsOneWidget);
    expect([for (final post in server.made.values) post.caption],
        ['Mango sticky rice', 'Coconut pancakes']);
  });

  group('with reminder channels', () {
    setUp(() => server.connections = [
          ...allWebConnections(),
          webConnection('FACEBOOK_GROUP'),
        ]);

    testWidgets('one added before trying again does not repeat the rest',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester);
      await toggleChannel(tester, 'FACEBOOK_GROUP');
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.madePlatforms, [
        ['INSTAGRAM_REELS'],
        ['FACEBOOK_GROUP'],
      ]);
    });

    testWidgets('an automatic one added before trying again does not repeat '
        'the reminder', (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester, channels: const ['FACEBOOK_GROUP']);
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await tapKey(tester, 'web-composer-submit');
      expect(server.madePlatforms, [
        ['FACEBOOK_GROUP'],
        ['INSTAGRAM_REELS'],
      ]);
    });

    testWidgets('a page opened again sends only what did not arrive',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester,
          channels: const ['INSTAGRAM_REELS', 'FACEBOOK_GROUP']);
      expect(server.madePlatforms, [
        ['INSTAGRAM_REELS'],
      ]);
      await closeTab(tester);

      await open(tester);
      expect(_captionText(tester), 'Mango sticky rice');
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      expect(_switchOn(tester, 'FACEBOOK_GROUP'), isTrue);
      expect(
          find.textContaining(
              'Your automatic channels were sent, but the reminder channels were not.'),
          findsOneWidget);
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.madePlatforms, [
        ['INSTAGRAM_REELS'],
        ['FACEBOOK_GROUP'],
      ]);
      expect(server.made.values.last.sendGroupId, isNotNull);
    });
  });

  testWidgets('Thai line', (tester) async {
    server.lostAnswers = 1;
    await open(tester);
    await send(tester);
    await closeTab(tester);
    await open(tester, language: 'th');
    expect(
        findDisplayText('โพสต์ครั้งก่อนส่งถึง PostDee แล้ว ดูผลได้ในปฏิทิน'),
        findsOneWidget);
  });

  testWidgets('a page without an unanswered send asks nothing',
      (tester) async {
    await open(tester);
    await tester.enterText(_key('web-composer-caption'), 'Mango sticky rice');
    await tester.pumpAndSettle();
    await closeTab(tester);
    await open(tester);
    expect(_captionText(tester), 'Mango sticky rice');
    expect(server.lookups, isEmpty);
  });

  test('the kept send reads only what the page wrote', () {
    const send = WebComposerOpenSend(
      requestId: 'web-1',
      caption: 'Hi',
      acceptedParts: 1,
      posts: [
        (requestId: 'web-1:reminder', platforms: [SocialPlatform.facebookGroup]),
      ],
    );
    final form = WebComposerSavedForm.tryParse(jsonDecode(jsonEncode(
        const WebComposerSavedForm(caption: '', openSend: send).toJson())))!;
    expect(form.caption, isEmpty);
    expect(form.openSend!.requestId, 'web-1');
    expect(form.openSend!.caption, 'Hi');
    expect(form.openSend!.acceptedParts, 1);
    expect(form.openSend!.posts.single.requestId, 'web-1:reminder');
    expect(form.openSend!.posts.single.platforms,
        [SocialPlatform.facebookGroup]);

    for (final broken in <Object?>[
      null,
      'web-1',
      {...send.toJson(), 'requestId': ''},
      {...send.toJson(), 'posts': const <Object?>[]},
      {
        ...send.toJson(),
        'posts': [
          {'requestId': 'web-1:reminder', 'platforms': const ['UNKNOWN']}
        ]
      },
    ]) {
      expect(WebComposerOpenSend.tryParse(broken), isNull, reason: '$broken');
      expect(
          WebComposerSavedForm.tryParse(
              {'version': 1, 'caption': '', 'openSend': broken}),
          isNull);
    }
  });

  group('the look-up', () {
    ApiWebComposerGateway gateway(_RecoverClient client) =>
        ApiWebComposerGateway(client: client);

    test('an unused id is not found', () async {
      final client = _RecoverClient();
      expect(await gateway(client).hasPost('web-1:automatic'), isFalse);
      expect(client.asked.single.clientRequestId, 'web-1:automatic');
    });

    test('a used id is refused as another post, or answered', () async {
      expect(
          await gateway(_RecoverClient(
                  error: const ApiException('used',
                      statusCode: 409, code: 'IDEMPOTENCY_KEY_REUSED')))
              .hasPost('web-1:automatic'),
          isTrue);
      expect(
          await gateway(_RecoverClient(
                  answer: const QueuedPostResult(
                      id: 'post-1',
                      videoS3Key: '-',
                      platforms: ['INSTAGRAM_REELS'],
                      status: 'PUBLISHED')))
              .hasPost('web-1:automatic'),
          isTrue);
    });

    test('any other error stays unknown', () async {
      await expectLater(
          gateway(_RecoverClient(
                  error: const ApiException('later', statusCode: 503)))
              .hasPost('web-1:automatic'),
          throwsA(isA<ApiException>()));
    });
  });
}

class _RecoverClient extends PostDeeApiClient {
  _RecoverClient({this.answer, this.error});

  final QueuedPostResult? answer;
  final Object? error;
  final asked = <CreatePostRequest>[];

  @override
  Future<QueuedPostResult?> recoverPostSubmission(
      CreatePostRequest request) async {
    asked.add(request);
    if (error case final error?) throw error;
    return answer;
  }
}
