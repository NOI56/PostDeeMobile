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

  /// The request after the next one gets lost on its way.
  bool loseSecondRequest = false;
  Object? lookupError;

  /// Holds every look-up back until completed.
  Completer<void>? lookupGate;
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
    if (loseSecondRequest) {
      loseSecondRequest = false;
      postErrors.add(TimeoutException('request lost'));
    }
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
    await lookupGate?.future;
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
  late DateTime now;

  setUp(() {
    now = DateTime(2026, 12, 23, 10);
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
        now: () => now,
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

  Future<void> leave(WidgetTester tester) async {
    await tapKey(tester, 'web-composer-close');
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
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

    // Said now, so the next visit starts empty.
    await closeTab(tester);
    server.lookupError = null;
    await open(tester);
    expect(_key('web-composer-reached'), findsNothing);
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

  // The next groups: review of this fix, 2026-12-23.
  group('while PostDee is still being asked', () {
    testWidgets('the form is back and a video picked meanwhile stays',
        (tester) async {
      server.postErrors.add(TimeoutException('request lost'));
      await open(tester);
      await send(tester);
      await closeTab(tester);

      server.lookupGate = Completer<void>();
      await open(tester);
      expect(_captionText(tester), 'Mango sticky rice');
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isTrue);
      await pickWebVideo(tester, picker, webVideo());
      server.lookupGate!.complete();
      await tester.pumpAndSettle();
      expect(_captionText(tester), 'Mango sticky rice');
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.made, hasLength(1));
    });

    testWidgets('a post that arrived is taken off the page again',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester);
      await closeTab(tester);

      server.lookupGate = Completer<void>();
      await open(tester);
      await pickWebVideo(tester, picker, webVideo(name: 'next.mp4'));
      server.lookupGate!.complete();
      await tester.pumpAndSettle();
      expect(findDisplayText(reached), findsOneWidget);
      expect(_captionText(tester), isEmpty);
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      expect(_key('web-composer-restored'), findsNothing);
      expect(await stored(), isNull);
    });

    testWidgets('a channel ticked meanwhile keeps the words, without the rest',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester);
      await closeTab(tester);

      server.lookupGate = Completer<void>();
      await open(tester);
      await pickWebVideo(tester, picker, webVideo());
      await toggleChannel(tester, 'FACEBOOK_REELS');
      server.lookupGate!.complete();
      await tester.pumpAndSettle();
      expect(findDisplayText(reached), findsOneWidget);
      expect(_captionText(tester), 'Mango sticky rice');
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      await tapKey(tester, 'web-composer-submit');
      expect(server.madePlatforms, [
        ['INSTAGRAM_REELS'],
        ['FACEBOOK_REELS'],
      ]);
    });

    testWidgets('words changed meanwhile stay, as a new post', (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester);
      await closeTab(tester);

      server.lookupGate = Completer<void>();
      await open(tester);
      await tester.enterText(_key('web-composer-caption'), 'Coconut pancakes');
      await pickWebVideo(tester, picker, webVideo(name: 'pancakes.mp4'));
      server.lookupGate!.complete();
      await tester.pumpAndSettle();
      expect(findDisplayText(reached), findsOneWidget);
      expect(_captionText(tester), 'Coconut pancakes');
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.made, hasLength(2));
    });

    testWidgets('Post waits for the answer', (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester);
      await closeTab(tester);

      server.lookupGate = Completer<void>();
      await open(tester);
      await pickWebVideo(tester, picker, webVideo());
      final uploads = server.uploadRequests.length;
      await tester.tap(submitButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      server.lookupGate!.complete();
      await tester.pumpAndSettle();
      expect(server.uploadRequests, hasLength(uploads),
          reason: 'known before the clip is uploaded again');
      expect(server.made, hasLength(1));
      expect(findDisplayText(reached), findsOneWidget);
      expect(findDisplayText(alreadySent), findsOneWidget);
    });
  });

  group('when PostDee could not be asked at first', () {
    Future<void> openOffline(WidgetTester tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester);
      await closeTab(tester);
      server.lookupError = TimeoutException('offline');
      await open(tester);
      expect(_captionText(tester), 'Mango sticky rice');
    }

    testWidgets('another post goes out once it could be asked',
        (tester) async {
      await openOffline(tester);
      await tester.enterText(_key('web-composer-caption'), 'Coconut pancakes');
      await pickWebVideo(tester, picker, webVideo(name: 'pancakes.mp4'));
      server.lookupError = null;
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect([for (final post in server.made.values) post.caption],
          ['Mango sticky rice', 'Coconut pancakes']);
    });

    testWidgets('another post is not refused for good', (tester) async {
      await openOffline(tester);
      await tester.enterText(_key('web-composer-caption'), 'Coconut pancakes');
      await pickWebVideo(tester, picker, webVideo(name: 'pancakes.mp4'));
      await tapKey(tester, 'web-composer-submit');
      if (_key('web-composer-success').evaluate().isEmpty) {
        await tapKey(tester, 'web-composer-submit');
      }
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.made, hasLength(2));
    });

    testWidgets('the same post is found before its clip goes up again',
        (tester) async {
      await openOffline(tester);
      await pickWebVideo(tester, picker, webVideo());
      server.lookupError = null;
      final uploads = server.uploadRequests.length;
      await tapKey(tester, 'web-composer-submit');
      expect(server.uploadRequests, hasLength(uploads));
      expect(server.made, hasLength(1));
      expect(findDisplayText(alreadySent), findsOneWidget);
      expect(_captionText(tester), isEmpty);
    });

    testWidgets('a refusal is as good as the answer', (tester) async {
      await openOffline(tester);
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-submit');
      expect(findDisplayText(alreadySent), findsOneWidget);
      expect(find.text('View in Calendar'), findsNWidgets(2),
          reason: 'beside the line and beside the refusal');
      expect(_captionText(tester), isEmpty);
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      expect(server.made, hasLength(1));
      // The same words for the next clip: another post.
      await send(tester);
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.made, hasLength(2));
    });

    for (final (name, start) in [
      ('left', (WidgetTester tester) => leave(tester)),
      ('cleared', (WidgetTester tester) =>
          tapKey(tester, 'web-composer-restored-clear')),
    ]) {
      testWidgets('the same post written again after it was $name is found',
          (tester) async {
        await openOffline(tester);
        await start(tester);
        await closeTab(tester);
        await open(tester);
        expect(_captionText(tester), isEmpty);
        server.lookupError = null;
        await send(tester);
        expect(findDisplayText(alreadySent), findsOneWidget);
        expect(server.made, hasLength(1));
        expect(_captionText(tester), 'Mango sticky rice',
            reason: 'typed on this visit');
      });
    }

    testWidgets('a post again with the same words is stopped once',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester, postAgainCaption: 'Mango sticky rice');
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-submit');
      await closeTab(tester);

      server.lookupError = TimeoutException('offline');
      await open(tester, postAgainCaption: 'Mango sticky rice');
      await pickWebVideo(tester, picker, webVideo());
      server.lookupError = null;
      await tapKey(tester, 'web-composer-submit');
      expect(findDisplayText(alreadySent), findsOneWidget);
      expect(findDisplayText(reached), findsOneWidget);
      expect(server.made, hasLength(1));
      // Told now, the member may still want it a second time.
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.made, hasLength(2));
    });
  });

  testWidgets('a scheduled post that never arrived keeps its time',
      (tester) async {
    server.postErrors.add(TimeoutException('request lost'));
    await open(tester);
    await tester.enterText(_key('web-composer-caption'), 'Mango sticky rice');
    await toggleChannel(tester, 'INSTAGRAM_REELS');
    await pickWebVideo(tester, picker, webVideo());
    await tapKey(tester, 'web-composer-schedule-later');
    await tapKey(tester, 'web-composer-submit');
    final at = server.posts.single.scheduledAt;
    expect(at, isNotNull);
    await closeTab(tester);

    await open(tester);
    await pickWebVideo(tester, picker, webVideo());
    await tapKey(tester, 'web-composer-submit');
    expect(server.made.values.single.scheduledAt, at);

    // Clearing the form clears the time that came with it.
    await closeTab(tester);
    server.postErrors.add(TimeoutException('request lost'));
    await open(tester);
    await tester.enterText(_key('web-composer-caption'), 'Coconut pancakes');
    await toggleChannel(tester, 'INSTAGRAM_REELS');
    await pickWebVideo(tester, picker, webVideo());
    await tapKey(tester, 'web-composer-schedule-later');
    await tapKey(tester, 'web-composer-submit');
    await closeTab(tester);
    await open(tester);
    await tapKey(tester, 'web-composer-restored-clear');
    await send(tester);
    expect(_key('web-composer-success'), findsOneWidget);
    expect(server.made.values.last.scheduledAt, isNull);
  });

  group('with reminder channels', () {
    const both = ['INSTAGRAM_REELS', 'FACEBOOK_GROUP'];
    const partly =
        'Your last post reached PostDee, but it was not sent to: Facebook group';
    final halfSent = find.textContaining(
        'Your automatic channels were sent, but the reminder channels were not.');

    setUp(() => server.connections = [
          ...allWebConnections(),
          webConnection('FACEBOOK_GROUP'),
        ]);

    testWidgets('a half-sent post left behind lends nothing to the next one',
        (tester) async {
      server.loseSecondRequest = true;
      await open(tester);
      await send(tester, channels: both);
      expect(halfSent, findsOneWidget);
      await leave(tester);

      await open(tester);
      expect(_captionText(tester), isEmpty);
      await send(tester, channels: const ['FACEBOOK_REELS']);
      expect(_key('web-composer-success'), findsOneWidget);
      final first = server.made.values.first;
      final next = server.made.values.last;
      expect(next.platforms, ['FACEBOOK_REELS']);
      expect(next.sendGroupId, isNull);
      expect(next.clientRequestId, isNot(startsWith(first.sendGroupId!)));
    });

    testWidgets('nor after another unfinished visit in between',
        (tester) async {
      server.loseSecondRequest = true;
      await open(tester);
      await send(tester, channels: both);
      await leave(tester);

      server.lookupError = TimeoutException('offline');
      await open(tester);
      await tester.enterText(_key('web-composer-caption'), 'Coconut pancakes');
      await tester.pumpAndSettle();
      await closeTab(tester);

      await open(tester);
      expect(_captionText(tester), 'Coconut pancakes');
      await toggleChannel(tester, 'FACEBOOK_REELS');
      await pickWebVideo(tester, picker, webVideo(name: 'pancakes.mp4'));
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.made.values.last.sendGroupId, isNull);
    });

    testWidgets('nor to other words and another clip on the same page',
        (tester) async {
      server.loseSecondRequest = true;
      await open(tester);
      await send(tester, channels: both);
      expect(halfSent, findsOneWidget);
      await tester.enterText(_key('web-composer-caption'), 'Coconut pancakes');
      await toggleChannel(tester, 'FACEBOOK_REELS');
      await pickWebVideo(tester, picker, webVideo(name: 'pancakes.mp4'));
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      final groups = [
        for (final post in server.made.values) (post.caption, post.sendGroupId)
      ];
      expect(groups.map((group) => group.$1),
          ['Mango sticky rice', 'Coconut pancakes', 'Coconut pancakes']);
      expect(groups[1].$2, isNotNull);
      expect(groups[1].$2, groups[2].$2);
      expect(groups[1].$2, isNot(groups[0].$2));
    });

    testWidgets('a half-sent post says so at once, whatever PostDee answers',
        (tester) async {
      server.loseSecondRequest = true;
      await open(tester);
      await send(tester, channels: both);
      await closeTab(tester);

      server.lookupError = TimeoutException('offline');
      await open(tester);
      expect(halfSent, findsOneWidget);
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      expect(_switchOn(tester, 'FACEBOOK_GROUP'), isTrue);
      await closeTab(tester);

      server.lookupError = null;
      server.lookupGate = Completer<void>();
      await open(tester);
      expect(halfSent, findsOneWidget);
      server.lookupGate!.complete();
      await tester.pumpAndSettle();
      expect(halfSent, findsOneWidget);

      // A click into the caption changes nothing; other words do.
      await tapKey(tester, 'web-composer-caption');
      expect(halfSent, findsOneWidget);
      await tester.enterText(_key('web-composer-caption'), 'Coconut pancakes');
      await tester.pumpAndSettle();
      expect(halfSent, findsNothing);
    });

    testWidgets('sending the rest says what went wrong with it',
        (tester) async {
      server.loseSecondRequest = true;
      await open(tester);
      await send(tester, channels: both);
      await closeTab(tester);
      server.lookupError = TimeoutException('offline');
      await open(tester);
      await pickWebVideo(tester, picker, webVideo());
      server.lookupError = null;
      server.postErrors.add(TimeoutException('request lost'));
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-submit-error'), findsOneWidget);
      expect(halfSent, findsNothing);
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.madePlatforms, [
        ['INSTAGRAM_REELS'],
        ['FACEBOOK_GROUP'],
      ]);
    });

    testWidgets('a half that arrived after all is not said to be missing',
        (tester) async {
      server.loseSecondRequest = true;
      await open(tester);
      await send(tester, channels: both);
      // The reminder post gets there, but its answer gets lost.
      server.lostAnswers = 1;
      await tapKey(tester, 'web-composer-submit');
      expect(server.made, hasLength(2));
      await toggleChannel(tester, 'FACEBOOK_REELS');
      await closeTab(tester);

      await open(tester);
      expect(findDisplayText(reached), findsOneWidget);
      expect(halfSent, findsNothing);
      expect(_captionText(tester), 'Mango sticky rice');
      expect(_switchOn(tester, 'FACEBOOK_GROUP'), isFalse);
      expect(_switchOn(tester, 'FACEBOOK_REELS'), isTrue);
    });

    testWidgets('leaving says next time what did not go out', (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester, channels: both);
      await leave(tester);
      await open(tester);
      expect(findDisplayText(partly), findsOneWidget);
      expect(findDisplayText(reached), findsNothing);
      expect(_captionText(tester), isEmpty);
      expect(await stored(), isNull);
    });

    testWidgets('a post again page says what did not go out', (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester, channels: both);
      await closeTab(tester);
      await open(tester, postAgainCaption: 'Coconut pancakes');
      expect(findDisplayText(partly), findsOneWidget);
      expect(findDisplayText(reached), findsNothing);
      expect(_captionText(tester), 'Coconut pancakes');
    });

    testWidgets('a video picked before the answer does not hide the rest',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester, channels: both);
      await closeTab(tester);

      server.lookupGate = Completer<void>();
      await open(tester);
      await pickWebVideo(tester, picker, webVideo());
      server.lookupGate!.complete();
      await tester.pumpAndSettle();
      expect(halfSent, findsOneWidget);
      expect(_captionText(tester), 'Mango sticky rice');
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      expect(_switchOn(tester, 'FACEBOOK_GROUP'), isTrue);
      await tapKey(tester, 'web-composer-submit');
      expect(server.madePlatforms, [
        ['INSTAGRAM_REELS'],
        ['FACEBOOK_GROUP'],
      ]);
    });

    testWidgets('the rest of a scheduled post keeps its time', (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await tester.enterText(_key('web-composer-caption'), 'Mango sticky rice');
      for (final channel in both) {
        await toggleChannel(tester, channel);
      }
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-schedule-later');
      await tapKey(tester, 'web-composer-submit');
      final at = server.made.values.single.scheduledAt;
      expect(at, isNotNull);
      await closeTab(tester);

      await open(tester);
      expect(halfSent, findsOneWidget);
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.made.values.last.platforms, ['FACEBOOK_GROUP']);
      expect(server.made.values.last.scheduledAt, at);
    });

    testWidgets('a time that passed meanwhile is not brought back',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await tester.enterText(_key('web-composer-caption'), 'Mango sticky rice');
      for (final channel in both) {
        await toggleChannel(tester, channel);
      }
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-schedule-later');
      await tapKey(tester, 'web-composer-submit');
      await closeTab(tester);

      now = now.add(const Duration(days: 3));
      await open(tester);
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-submit');
      expect(server.made.values.last.platforms, ['FACEBOOK_GROUP']);
      expect(server.made.values.last.scheduledAt, isNull);
    });

    testWidgets('the automatic rest comes back when only the reminder arrived',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester, channels: const ['FACEBOOK_GROUP']);
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      server.postErrors.add(TimeoutException('request lost'));
      await tapKey(tester, 'web-composer-submit');
      await closeTab(tester);

      await open(tester);
      expect(halfSent, findsNothing);
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isTrue);
      expect(_switchOn(tester, 'FACEBOOK_GROUP'), isFalse);
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.madePlatforms, [
        ['FACEBOOK_GROUP'],
        ['INSTAGRAM_REELS'],
      ]);
    });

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
    final at = DateTime(2026, 12, 24, 18, 30);
    final send = WebComposerOpenSend(
      requestId: 'web-1',
      caption: 'Hi',
      acceptedParts: 1,
      scheduledAt: at,
      posts: const [
        (requestId: 'web-1:reminder', platforms: [SocialPlatform.facebookGroup]),
      ],
    );
    final form = WebComposerSavedForm.tryParse(jsonDecode(jsonEncode(
        WebComposerSavedForm(caption: '', openSend: send).toJson())))!;
    expect(form.caption, isEmpty);
    expect(form.openSend!.requestId, 'web-1');
    expect(form.openSend!.caption, 'Hi');
    expect(form.openSend!.acceptedParts, 1);
    expect(form.openSend!.scheduledAt, at);
    expect(form.openSend!.posts.single.requestId, 'web-1:reminder');
    expect(form.openSend!.posts.single.platforms,
        [SocialPlatform.facebookGroup]);

    for (final broken in <Object?>[
      null,
      'web-1',
      {...send.toJson(), 'requestId': ''},
      {...send.toJson(), 'posts': const <Object?>[]},
      {...send.toJson(), 'scheduledAt': 'soon'},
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
