import 'dart:async';
import 'dart:convert';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_form_memory.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_gateway.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_open_send.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_screen.dart';
import 'package:postdee_mobile/features/web_composer/web_video_file.dart';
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

  /// A request thought lost that gets there while the clip goes up again.
  CreatePostRequest? landsDuringUpload;

  /// Holds the credits read before a send until completed.
  Completer<void>? subscriptionGate;

  @override
  Future<SubscriptionStatusResult> loadSubscription() async {
    await subscriptionGate?.future;
    return super.loadSubscription();
  }

  /// Posts that ended as failed, by request id.
  final failed = <String>{};

  /// Holds the channel list back until completed.
  Completer<void>? connectionsGate;

  @override
  Future<List<SocialConnectionResult>> loadConnections() async {
    await connectionsGate?.future;
    return super.loadConnections();
  }

  @override
  Future<UploadResult> uploadVideo({
    required CreateUploadRequest request,
    required UploadSource source,
    bool Function()? isCancelled,
    UploadProgressCallback? onProgress,
    UploadRetryCallback? onRetry,
  }) {
    if (landsDuringUpload case final late?) {
      made[late.clientRequestId] = late;
      landsDuringUpload = null;
    }
    return super.uploadVideo(
        request: request,
        source: source,
        isCancelled: isCancelled,
        onProgress: onProgress,
        onRetry: onRetry);
  }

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
    if (failed.contains(request.clientRequestId)) {
      posts.add(request);
      throw const ApiException('failed',
          statusCode: 409, code: 'IDEMPOTENT_POST_FAILED');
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

/// The posting time the summary shows.
String _timeText(WidgetTester tester) => tester
    .widgetList<Text>(find.descendant(
        of: _key('web-composer-summary-time'),
        matching: find.byType(Text),
        matchRoot: true))
    .map((text) => text.data ?? text.textSpan?.toPlainText() ?? '')
    .join(' ');

/// Another clip than [webVideo]: another number of bytes.
XFile otherVideo() => webVideo(name: 'pancakes.mp4', bytes: 9 * 1024 * 1024);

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
      Set<String> postAgainChannels = const {'INSTAGRAM_REELS'},
      PlatformPublishSettings? postAgainSettings,
      Future<WebVideoProbe> Function(XFile file)? probe,
      DateTime? day,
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
        probeVideo: probe ?? fakeProbe(),
        openConnections: (_) async {},
        onOpenCalendar: onOpenCalendar,
        initialCaption: postAgainCaption,
        initialPlatformApiValues:
            postAgainCaption == null ? const {} : postAgainChannels,
        initialPlatformSettings: postAgainSettings,
        initialScheduleDate: day,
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

  /// A post arrived, its answer got lost, and the page opened again cannot
  /// ask PostDee about it.
  Future<void> openOffline(WidgetTester tester) async {
    server.lostAnswers = 1;
    await open(tester);
    await send(tester);
    await closeTab(tester);
    server.lookupError = TimeoutException('offline');
    await open(tester);
    expect(_captionText(tester), 'Mango sticky rice');
  }

  Future<void> write(WidgetTester tester, String caption) async {
    await tester.enterText(_key('web-composer-caption'), caption);
    await tester.pumpAndSettle();
  }

  const reached = 'Your last post reached PostDee. See its result in Calendar.';
  const notThisOne =
      'Your last post reached PostDee. This one has not been sent yet. Press the same button again to send it.';
  const cannotSay =
      'Could not check whether this clip was already sent. Check your internet connection and try again.';
  const alreadySent =
      'This post was already sent. Check Calendar before creating a new post.';
  const didFail =
      'Your last post reached PostDee, but posting failed. See why in Calendar.';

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
    final uploads = server.uploadRequests.length;
    await tapKey(tester, 'web-composer-submit');
    expect(findDisplayText(cannotSay), findsOneWidget);
    expect(findDisplayText(alreadySent), findsNothing);
    expect(server.uploadRequests, hasLength(uploads));
    expect(server.posts, hasLength(1));
    expect(_captionText(tester), 'Mango sticky rice');
    expect(_switchOn(tester, 'INSTAGRAM_REELS'), isTrue);

    // The same button asks again.
    server.lookupError = null;
    await tapKey(tester, 'web-composer-submit');
    expect(findDisplayText(alreadySent), findsOneWidget);
    expect(server.made, hasLength(1));

    // Said now, so the next visit starts empty.
    await closeTab(tester);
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

  testWidgets('words thrown away do not come back with a late answer',
      (tester) async {
    server.lostAnswers = 1;
    await open(tester);
    await send(tester);
    await closeTab(tester);

    server.lookupGate = Completer<void>();
    await open(tester);
    await write(tester, 'Mango sticky rice, fresh');
    await tapKey(tester, 'web-composer-close');
    await tester.tap(find.text('Leave'));
    await tester.pump();
    expect(_key('web-composer-screen'), findsOneWidget,
        reason: 'still closing');
    server.lookupGate!.complete();
    await tester.pumpAndSettle();
    expect(await stored(), isNot(contains('fresh')));

    await open(tester);
    expect(_captionText(tester), isEmpty);
    expect(findDisplayText(reached), findsOneWidget,
        reason: 'nobody saw it on the page that closed');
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

  testWidgets('a caption changed after the send is kept for the next post',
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
    // It still had the clip that was sent, so its channel is off.
    expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
    await toggleChannel(tester, 'INSTAGRAM_REELS');
    await pickWebVideo(tester, picker, otherVideo());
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
      await pickWebVideo(tester, picker, webVideo());
      server.lookupGate!.complete();
      await tester.pumpAndSettle();
      expect(findDisplayText(reached), findsOneWidget);
      expect(_captionText(tester), isEmpty);
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      expect(_key('web-composer-restored'), findsNothing);
      expect(await stored(), isNull);
    });

    testWidgets('an AI caption being written keeps its clip', (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester);
      await closeTab(tester);

      server.lookupGate = Completer<void>();
      server.captionGate = Completer<void>();
      await open(tester);
      await pickWebVideo(tester, picker, webVideo());
      await tester.tap(_key('web-composer-ai-caption'));
      await tester.pump(const Duration(milliseconds: 300));
      server.lookupGate!.complete();
      await tester.pump(const Duration(milliseconds: 300));
      expect(findDisplayText(reached), findsOneWidget);
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      server.captionGate!.complete();
      await tester.pumpAndSettle();
      expect(_key('web-composer-change-video'), findsOneWidget);
      expect(find.textContaining('Fresh mango sticky rice'), findsWidgets,
          reason: 'its credit is spent');
    });

    testWidgets('one not chosen yet keeps it too', (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester);
      await closeTab(tester);

      server.lookupError = TimeoutException('offline');
      await open(tester);
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-ai-caption');
      expect(find.textContaining('Fresh mango sticky rice'), findsWidgets);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      server.lookupError = null;
      await tapKey(tester, 'web-composer-submit');
      expect(findDisplayText(alreadySent), findsOneWidget);
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      expect(_key('web-composer-change-video'), findsOneWidget);
      await tapKey(tester, 'web-composer-ai-reopen-result');
      expect(find.textContaining('Fresh mango sticky rice'), findsWidgets,
          reason: 'its credit is spent');
    });

    testWidgets('the next clip chosen meanwhile keeps the form',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester);
      await closeTab(tester);

      server.lookupGate = Completer<void>();
      await open(tester);
      await pickWebVideo(tester, picker, otherVideo());
      server.lookupGate!.complete();
      await tester.pumpAndSettle();
      expect(findDisplayText(reached), findsOneWidget);
      expect(_captionText(tester), 'Mango sticky rice');
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isTrue);
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.made, hasLength(2));
    });

    testWidgets('corrected words stay, without the channel that was reached',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester);
      await closeTab(tester);

      server.lookupGate = Completer<void>();
      await open(tester);
      await write(tester, 'Mango sticky rice, fresh');
      server.lookupGate!.complete();
      await tester.pumpAndSettle();
      expect(findDisplayText(reached), findsOneWidget);
      expect(_captionText(tester), 'Mango sticky rice, fresh');
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
    });

    testWidgets('words written anew before the answer do not send it twice',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester);
      await closeTab(tester);

      server.lookupGate = Completer<void>();
      await open(tester);
      await write(tester, '');
      await write(tester, 'Mango sticky rice, fresh');
      server.lookupGate!.complete();
      await tester.pumpAndSettle();
      expect(findDisplayText(reached), findsOneWidget);
      expect(_captionText(tester), 'Mango sticky rice, fresh');
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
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
      await pickWebVideo(tester, picker, otherVideo());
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
    testWidgets('another post goes out once it could be asked',
        (tester) async {
      await openOffline(tester);
      await tester.enterText(_key('web-composer-caption'), 'Coconut pancakes');
      await pickWebVideo(tester, picker, otherVideo());
      server.lookupError = null;
      await tapKey(tester, 'web-composer-submit');
      expect(findDisplayText(notThisOne), findsOneWidget);
      expect(server.made, hasLength(1));
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect([for (final post in server.made.values) post.caption],
          ['Mango sticky rice', 'Coconut pancakes']);
    });

    testWidgets('another post is not refused for good', (tester) async {
      await openOffline(tester);
      await tester.enterText(_key('web-composer-caption'), 'Coconut pancakes');
      await pickWebVideo(tester, picker, otherVideo());
      await tapKey(tester, 'web-composer-submit');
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
      server.postErrors.add(TimeoutException('request lost'));
      await open(tester);
      await send(tester);
      await closeTab(tester);
      await open(tester);
      await pickWebVideo(tester, picker, webVideo());
      server.landsDuringUpload = server.posts.single;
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
      expect(_captionText(tester), 'Mango sticky rice');
      // Told now, the member may still want it a second time.
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.made, hasLength(2));
    });
  });

  // Second review of this fix, 2026-12-23: the page knew the earlier post by
  // its words alone, and could keep only one.
  testWidgets('channels read again meanwhile do not change what was pressed',
      (tester) async {
    server.connections = [
      webConnection('INSTAGRAM_REELS'),
      webConnection('FACEBOOK_REELS'),
    ];
    await open(tester);
    await write(tester, 'Mango sticky rice');
    await toggleChannel(tester, 'INSTAGRAM_REELS');
    await toggleChannel(tester, 'FACEBOOK_REELS');
    await pickWebVideo(tester, picker, webVideo());
    // A refusal that makes the page read its channels again.
    server.postErrors.add(const ApiException('reconnect',
        statusCode: 409, code: 'SOCIAL_ACCOUNT_RECONNECT_REQUIRED'));
    server.connectionsGate = Completer<void>();
    await tester.tap(_key('web-composer-submit'));
    await tester.pump(const Duration(seconds: 1));
    expect(_key('web-composer-submit-error'), findsOneWidget);

    // Post again, before the list is there: it says that one has to be
    // connected again.
    server.postErrors.add(TimeoutException('request lost'));
    server.connections = [
      webConnection('INSTAGRAM_REELS'),
      webConnection('FACEBOOK_REELS', connected: false),
    ];
    server.subscriptionGate = Completer<void>();
    await tester.tap(_key('web-composer-submit'));
    await tester.pump(const Duration(seconds: 1));
    server.connectionsGate!.complete();
    await tester.pump(const Duration(seconds: 1));
    server.subscriptionGate!.complete();
    await tester.pumpAndSettle();
    expect(server.posts, hasLength(2));
    expect(
        server.posts.last.platforms, ['INSTAGRAM_REELS', 'FACEBOOK_REELS']);
  });

  testWidgets('nor does the account the list no longer has', (tester) async {
    List<SocialConnectionResult> list({required bool withSecond}) =>
        SocialConnectionList(allWebConnections(),
            multiAccountEnabled: true,
            accountSetLimit: 2,
            accountSets: [
              SocialAccountSet(
                  setNumber: 1,
                  primary: true,
                  connections: allWebConnections()),
              if (withSecond)
                SocialAccountSet(
                    setNumber: 2,
                    connections: [webConnection('INSTAGRAM_REELS')]),
            ]);
    server.connections = list(withSecond: true);
    // An earlier post PostDee cannot tell about, so the next ones wait a
    // moment for that answer.
    server.lookupError = TimeoutException('offline');
    server.postErrors.add(TimeoutException('request lost'));
    await open(tester);
    await write(tester, 'Coconut pancakes');
    await toggleChannel(tester, 'FACEBOOK_REELS');
    await pickWebVideo(tester, picker, otherVideo());
    await tapKey(tester, 'web-composer-submit');

    server.lostAnswers = 1;
    await tapKey(tester, 'web-composer-account-set');
    await tapKey(tester, 'web-composer-account-set-option-2');
    await write(tester, 'Mango sticky rice');
    await toggleChannel(tester, 'INSTAGRAM_REELS');
    await pickWebVideo(tester, picker, webVideo());
    await tapKey(tester, 'web-composer-submit');
    expect(server.made.values.single.accountSet, 2);

    server.connectionsGate = Completer<void>();
    await tester
        .ensureVisible(_key('web-composer-connect-FACEBOOK_REELS'));
    await tester.tap(_key('web-composer-connect-FACEBOOK_REELS'));
    await tester.pump(const Duration(milliseconds: 300));
    server.lookupGate = Completer<void>();
    await tester.ensureVisible(_key('web-composer-submit'));
    await tester.tap(_key('web-composer-submit'));
    await tester.pump(const Duration(milliseconds: 300));
    server.connections = list(withSecond: false);
    server.connectionsGate!.complete();
    await tester.pump(const Duration(milliseconds: 300));
    server.lookupGate!.complete();
    await tester.pumpAndSettle();
    expect(_key('web-composer-success'), findsOneWidget);
    expect(server.made, hasLength(1), reason: 'the same post once more');
  });

  testWidgets('a post that failed is told so and can be sent again',
      (tester) async {
    server.lostAnswers = 1;
    await open(tester);
    await send(tester);
    server.failed.addAll(server.made.keys);
    await tapKey(tester, 'web-composer-submit');
    expect(findDisplayText(didFail), findsOneWidget);
    expect(findDisplayText(alreadySent), findsNothing);
    expect(_captionText(tester), 'Mango sticky rice');
    expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);

    await toggleChannel(tester, 'INSTAGRAM_REELS');
    await tapKey(tester, 'web-composer-submit');
    expect(_key('web-composer-success'), findsOneWidget);
    expect(server.made, hasLength(2));
  });

  group('the clip and its accounts tell which post it is', () {
    /// An earlier request got lost; the page opened again sends the same
    /// post, which arrives, but the answer gets lost this time.
    Future<void> tryAgainWithoutAnswer(WidgetTester tester) async {
      server.postErrors.add(TimeoutException('request lost'));
      await open(tester);
      await send(tester);
      await closeTab(tester);
      await open(tester);
      await pickWebVideo(tester, picker, webVideo());
      server.lostAnswers = 1;
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-submit-error'), findsOneWidget);
      expect(server.made, hasLength(1));
    }

    testWidgets('a try again without an answer is answered by the next one',
        (tester) async {
      await tryAgainWithoutAnswer(tester);
      final asked = server.lookups.length;
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.lookups, hasLength(asked), reason: 'the same post again');
      expect(server.made, hasLength(1));
    });

    testWidgets('and told when the words were corrected in between',
        (tester) async {
      await tryAgainWithoutAnswer(tester);
      await write(tester, 'Mango sticky rice, fresh');
      await tapKey(tester, 'web-composer-submit');
      expect(findDisplayText(alreadySent), findsOneWidget);
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      expect(_captionText(tester), 'Mango sticky rice, fresh');
      expect(server.made, hasLength(1));

      // Told now, the member may still want it, or write another post.
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.made, hasLength(2));
    });

    testWidgets('and told when the clip was chosen again in between',
        (tester) async {
      await tryAgainWithoutAnswer(tester);
      await write(tester, 'Mango sticky rice ');
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-submit');
      expect(findDisplayText(alreadySent), findsOneWidget);
      expect(server.made, hasLength(1));

      await write(tester, 'Coconut pancakes');
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await pickWebVideo(tester, picker, otherVideo());
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.made, hasLength(2));
    });

    testWidgets('a late one is told by the channels it went to',
        (tester) async {
      server.postErrors.add(TimeoutException('request lost'));
      await open(tester);
      await send(tester);
      await closeTab(tester);
      await open(tester);
      await toggleChannel(tester, 'FACEBOOK_REELS');
      await pickWebVideo(tester, picker, webVideo());
      server.landsDuringUpload = server.posts.single;
      await tapKey(tester, 'web-composer-submit');
      expect(findDisplayText(notThisOne), findsOneWidget);
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      expect(_switchOn(tester, 'FACEBOOK_REELS'), isTrue);
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.madePlatforms, [
        ['INSTAGRAM_REELS'],
        ['FACEBOOK_REELS'],
      ]);
    });

    testWidgets('another post does not make the page forget the earlier one',
        (tester) async {
      await openOffline(tester);
      await write(tester, 'Coconut pancakes');
      await pickWebVideo(tester, picker, otherVideo());
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.made, hasLength(2));
      await closeTab(tester);

      server.lookupError = null;
      await open(tester);
      expect(findDisplayText(reached), findsOneWidget);
      expect(_captionText(tester), isEmpty);
      expect(await stored(), isNull);
    });

    testWidgets('nor a second one without an answer', (tester) async {
      await openOffline(tester);
      await write(tester, 'Coconut pancakes');
      await pickWebVideo(tester, picker, otherVideo());
      server.lostAnswers = 1;
      await tapKey(tester, 'web-composer-submit');
      expect(server.made, hasLength(2));
      await closeTab(tester);

      server.lookupError = null;
      final asked = server.lookups.length;
      await open(tester);
      expect(server.lookups.skip(asked).toSet(), hasLength(2));
      expect(findDisplayText(reached), findsOneWidget);
      expect(_captionText(tester), isEmpty);
      expect(await stored(), isNull);
    });

    testWidgets('two sends of the same clip are both taken off',
        (tester) async {
      // PostDee gets both; neither answer comes back, and it cannot be asked.
      server.lostAnswers = 2;
      server.lookupError = TimeoutException('offline');
      await open(tester);
      await send(tester);
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await toggleChannel(tester, 'FACEBOOK_REELS');
      await tapKey(tester, 'web-composer-submit');
      expect(server.madePlatforms, [
        ['INSTAGRAM_REELS'],
        ['FACEBOOK_REELS'],
      ]);
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await closeTab(tester);

      server.lookupError = null;
      await open(tester);
      expect(findDisplayText(reached), findsOneWidget);
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      expect(_switchOn(tester, 'FACEBOOK_REELS'), isFalse);
      expect(_captionText(tester), isEmpty);
    });

    testWidgets('the next clip chosen after the send makes a post of its own',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester);
      await pickWebVideo(tester, picker, otherVideo());
      await closeTab(tester);

      await open(tester);
      expect(findDisplayText(reached), findsOneWidget);
      expect(_captionText(tester), 'Mango sticky rice');
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isTrue);
    });

    testWidgets('words corrected after the send are kept without the channel',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester);
      await write(tester, 'Mango sticky rice, fresh');
      await closeTab(tester);

      await open(tester);
      expect(findDisplayText(reached), findsOneWidget);
      expect(_captionText(tester), 'Mango sticky rice, fresh');
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      expect(findDisplayText('Your unfinished caption is back.'),
          findsOneWidget);
    });

    testWidgets('a clip that cannot be read leaves the form the one it had',
        (tester) async {
      server.lostAnswers = 1;
      var unreadable = false;
      await open(tester,
          probe: (file) async =>
              unreadable ? throw StateError('unreadable') : fakeProbe()(file));
      await send(tester);
      unreadable = true;
      await pickWebVideo(tester, picker, otherVideo());
      expect(_key('web-composer-video-error'), findsOneWidget);
      await closeTab(tester);

      await open(tester);
      expect(findDisplayText(reached), findsOneWidget);
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      expect(_captionText(tester), isEmpty);
    });

    testWidgets('a space typed after the send changes nothing',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester);
      await write(tester, 'Mango sticky rice \n');
      await closeTab(tester);

      await open(tester);
      expect(findDisplayText(reached), findsOneWidget);
      expect(_captionText(tester), isEmpty);
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      expect(await stored(), isNull);
    });

    testWidgets('corrected words do not send the same clip twice',
        (tester) async {
      await openOffline(tester);
      await write(tester, 'Mango sticky rice, fresh');
      await pickWebVideo(tester, picker, webVideo());
      server.lookupError = null;
      await tapKey(tester, 'web-composer-submit');
      expect(findDisplayText(alreadySent), findsOneWidget);
      expect(server.made, hasLength(1));
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      expect(_captionText(tester), 'Mango sticky rice, fresh');
    });

    testWidgets('nor while PostDee cannot be asked', (tester) async {
      await openOffline(tester);
      await write(tester, 'Mango sticky rice, fresh');
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-submit');
      expect(findDisplayText(cannotSay), findsOneWidget);
      expect(server.posts, hasLength(1));
    });

    testWidgets('nor when the phone converted it to another size',
        (tester) async {
      await openOffline(tester);
      await pickWebVideo(tester, picker, otherVideo());
      await tapKey(tester, 'web-composer-submit');
      expect(findDisplayText(cannotSay), findsOneWidget);
      expect(server.posts, hasLength(1));
    });

    testWidgets('the same words for the next clip are another post',
        (tester) async {
      await openOffline(tester);
      await pickWebVideo(tester, picker, otherVideo());
      server.lookupError = null;
      await tapKey(tester, 'web-composer-submit');
      // Told first, so the member never believes the earlier one failed.
      expect(findDisplayText(notThisOne), findsOneWidget);
      expect(findDisplayText(reached), findsOneWidget);
      expect(server.made, hasLength(1));
      expect(_captionText(tester), 'Mango sticky rice');
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isTrue);
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.made, hasLength(2));
    });

    testWidgets('another clip after a lost answer is not refused for good',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester);
      await pickWebVideo(tester, picker, otherVideo());
      final uploads = server.uploadRequests.length;
      await tapKey(tester, 'web-composer-submit');
      expect(findDisplayText(notThisOne), findsOneWidget);
      expect(server.uploadRequests, hasLength(uploads),
          reason: 'known before the clip is uploaded');
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.made, hasLength(2));
    });

    testWidgets('other channels for the same clip are not said to be sent',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester);
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await toggleChannel(tester, 'FACEBOOK_REELS');
      await tapKey(tester, 'web-composer-submit');
      expect(findDisplayText(notThisOne), findsOneWidget);
      expect(_switchOn(tester, 'FACEBOOK_REELS'), isTrue);
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.madePlatforms, [
        ['INSTAGRAM_REELS'],
        ['FACEBOOK_REELS'],
      ]);
    });

    testWidgets('and go out while PostDee cannot be asked', (tester) async {
      await openOffline(tester);
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await toggleChannel(tester, 'FACEBOOK_REELS');
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.made, hasLength(2));
      await closeTab(tester);
      server.lookupError = null;
      await open(tester);
      expect(findDisplayText(reached), findsOneWidget);
    });

    for (final (name, online) in [('told', true), ('not told', false)]) {
      testWidgets('another account is another post, $name', (tester) async {
        server.connections = twoAccountSets();
        await openOffline(tester);
        await tapKey(tester, 'web-composer-account-set');
        await tapKey(tester, 'web-composer-account-set-option-2');
        expect(_switchOn(tester, 'INSTAGRAM_REELS'), isTrue);
        await pickWebVideo(tester, picker, webVideo());
        if (online) {
          server.lookupError = null;
          await tapKey(tester, 'web-composer-submit');
          expect(findDisplayText(notThisOne), findsOneWidget);
          expect(findDisplayText(alreadySent), findsNothing);
          expect(_captionText(tester), 'Mango sticky rice');
          expect(_switchOn(tester, 'INSTAGRAM_REELS'), isTrue);
        }
        await tapKey(tester, 'web-composer-submit');
        expect(_key('web-composer-success'), findsOneWidget);
        expect([for (final post in server.made.values) post.accountSet],
            [1, 2]);
      });

      testWidgets('two YouTube posts without words are two posts, $name',
          (tester) async {
        PlatformPublishSettings titled(String title) => PlatformPublishSettings(
            youtubeTitle: title,
            youtubeMadeForKids: false,
            youtubeContainsSyntheticMedia: false);
        Future<void> openTitled(String title) => open(tester,
            postAgainCaption: '',
            postAgainChannels: const {'YOUTUBE_SHORTS'},
            postAgainSettings: titled(title));
        server.lostAnswers = 1;
        await openTitled('Clip A');
        await pickWebVideo(tester, picker, webVideo());
        await tapKey(tester, 'web-composer-submit');
        expect(server.made, hasLength(1));
        await closeTab(tester);

        server.lookupError = TimeoutException('offline');
        await openTitled('Clip B');
        await pickWebVideo(tester, picker, otherVideo());
        if (online) {
          server.lookupError = null;
          await tapKey(tester, 'web-composer-submit');
          expect(findDisplayText(notThisOne), findsOneWidget);
          expect(_switchOn(tester, 'YOUTUBE_SHORTS'), isTrue);
        }
        await tapKey(tester, 'web-composer-submit');
        expect(_key('web-composer-success'), findsOneWidget);
        expect(server.made, hasLength(2));
      });
    }

    testWidgets('clearing the page after a lost answer keeps it known',
        (tester) async {
      server.postErrors.add(TimeoutException('request lost'));
      await open(tester);
      await send(tester);
      await closeTab(tester);
      await open(tester);
      await pickWebVideo(tester, picker, webVideo());
      server.lostAnswers = 1;
      await tapKey(tester, 'web-composer-submit');
      expect(server.made, hasLength(1));
      await tapKey(tester, 'web-composer-restored-clear');
      expect(_captionText(tester), isEmpty);
      await closeTab(tester);

      await open(tester);
      expect(findDisplayText(reached), findsOneWidget);
      expect(_captionText(tester), isEmpty);
    });
  });

  group('the time that came back', () {
    Future<void> sendScheduled(WidgetTester tester) async {
      server.postErrors.add(TimeoutException('request lost'));
      await open(tester);
      await write(tester, 'Mango sticky rice');
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-schedule-later');
      await tapKey(tester, 'web-composer-submit');
      expect(server.posts.single.scheduledAt, isNotNull);
      await closeTab(tester);
    }

    Future<void> clearAndSend(WidgetTester tester) async {
      await tapKey(tester, 'web-composer-restored-clear');
      await send(tester);
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.made.values.last.scheduledAt, isNull);
    }

    testWidgets('is the one the form had last', (tester) async {
      server.lookupError = TimeoutException('offline');
      await sendScheduled(tester);
      await open(tester);
      expect(_timeText(tester), contains('18:30'));
      await tapKey(tester, 'web-composer-schedule-time-0900');
      await closeTab(tester);
      await open(tester);
      expect(_timeText(tester), contains('24 Dec · 09:00'));
      await tapKey(tester, 'web-composer-schedule-now');
      await closeTab(tester);
      await open(tester);
      expect(_timeText(tester), contains('Post now'));
    });

    testWidgets('keeps the day the page was opened for', (tester) async {
      server.lookupError = TimeoutException('offline');
      await sendScheduled(tester);
      await open(tester, day: DateTime(2026, 12, 30));
      expect(_timeText(tester), contains('30 Dec · 18:30'));
      server.lookupError = null;
      await clearAndSend(tester);
    });

    testWidgets('stays itself where it has passed on that day', (tester) async {
      server.lookupError = TimeoutException('offline');
      await sendScheduled(tester);
      await open(tester);
      await tapKey(tester, 'web-composer-schedule-time-0900');
      await closeTab(tester);
      await open(tester, day: now);
      expect(_timeText(tester), contains('24 Dec · 09:00'),
          reason: 'never at once although a time was set');
    });

    testWidgets('does not keep a post that arrived because of the day',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await write(tester, 'Mango sticky rice');
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-schedule-later');
      await tapKey(tester, 'web-composer-submit');
      await closeTab(tester);
      await open(tester, day: DateTime(2026, 12, 30));
      expect(findDisplayText(reached), findsOneWidget);
      expect(_captionText(tester), isEmpty);
      expect(_timeText(tester), contains('Post now'));
    });

    testWidgets('comes back with a form that was never sent',
        (tester) async {
      await open(tester);
      await write(tester, 'Mango sticky rice');
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await tapKey(tester, 'web-composer-schedule-later');
      await closeTab(tester);
      await open(tester);
      expect(_captionText(tester), 'Mango sticky rice');
      expect(_timeText(tester), contains('24 Dec · 18:30'),
          reason: 'never at once although a time was set');
    });

    testWidgets('goes with Clear after the words changed', (tester) async {
      await sendScheduled(tester);
      server.lookupGate = Completer<void>();
      await open(tester);
      await write(tester, 'Coconut pancakes');
      server.lookupGate!.complete();
      await tester.pumpAndSettle();
      await clearAndSend(tester);
    });

    testWidgets('stays with corrected words when its post arrived',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await write(tester, 'Mango sticky rice');
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-schedule-later');
      await tapKey(tester, 'web-composer-submit');
      final first = server.made.values.single;
      expect(first.scheduledAt, isNotNull);
      await write(tester, 'Mango sticky rice, fresh');
      await closeTab(tester);

      await open(tester);
      expect(findDisplayText(reached), findsOneWidget);
      expect(_captionText(tester), 'Mango sticky rice, fresh');
      await toggleChannel(tester, 'FACEBOOK_REELS');
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.made.values.last.scheduledAt, first.scheduledAt,
          reason: 'never at once although a time shows');
    });

    /// A scheduled send without an answer is back on the page, which cannot
    /// ask about it, and the member chooses another time.
    Future<void> chooseAnotherTime(WidgetTester tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await write(tester, 'Mango sticky rice');
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-schedule-later');
      await tapKey(tester, 'web-composer-submit');
      await closeTab(tester);
      server.lookupError = TimeoutException('offline');
      await open(tester);
      await tapKey(tester, 'web-composer-schedule-time-0900');
    }

    final another = DateTime(2026, 12, 24, 9);

    testWidgets('is the member\'s own once changed, and Clear leaves it',
        (tester) async {
      await chooseAnotherTime(tester);
      await tapKey(tester, 'web-composer-restored-clear');
      server.lookupError = null;
      await write(tester, 'Coconut pancakes');
      await toggleChannel(tester, 'FACEBOOK_REELS');
      await pickWebVideo(tester, picker, otherVideo());
      await tapKey(tester, 'web-composer-submit');
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.made.values.last.scheduledAt, another);
    });

    testWidgets('and an arrived post does not take it away', (tester) async {
      await chooseAnotherTime(tester);
      server.lookupError = null;
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-submit');
      expect(findDisplayText(alreadySent), findsOneWidget);
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      await toggleChannel(tester, 'FACEBOOK_REELS');
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.made.values.last.scheduledAt, another);
    });

    testWidgets('and after another try failed', (tester) async {
      await sendScheduled(tester);
      await open(tester);
      await pickWebVideo(tester, picker, webVideo());
      server.postErrors.add(TimeoutException('request lost'));
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-submit-error'), findsOneWidget);
      await clearAndSend(tester);
    });

    testWidgets('comes back with a space typed after the send',
        (tester) async {
      server.connections = [
        ...allWebConnections(),
        webConnection('FACEBOOK_GROUP'),
      ];
      server.lostAnswers = 1;
      await open(tester);
      await write(tester, 'Mango sticky rice');
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await toggleChannel(tester, 'FACEBOOK_GROUP');
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-schedule-later');
      await tapKey(tester, 'web-composer-submit');
      await write(tester, 'Mango sticky rice ');
      await closeTab(tester);

      await open(tester);
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-submit');
      final [first, rest] = server.made.values.toList();
      expect(rest.platforms, ['FACEBOOK_GROUP']);
      expect(rest.scheduledAt, first.scheduledAt);
      expect(rest.scheduledAt, isNotNull);
      expect(rest.sendGroupId, first.sendGroupId);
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
      await pickWebVideo(tester, picker, otherVideo());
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
      await pickWebVideo(tester, picker, otherVideo());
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
      // A click into the caption changes nothing; other words do.
      expect(halfSent, findsOneWidget);
      expect(_key('web-composer-reached'), findsNothing, reason: 'said once');
      await tapKey(tester, 'web-composer-caption');
      expect(halfSent, findsOneWidget);
      await write(tester, 'Coconut pancakes');
      expect(halfSent, findsNothing);
      await closeTab(tester);

      server.lookupError = TimeoutException('offline');
      await open(tester);
      expect(findDisplayText(partly), findsOneWidget);
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      expect(_switchOn(tester, 'FACEBOOK_GROUP'), isTrue);
      await closeTab(tester);

      server.lookupError = null;
      server.lookupGate = Completer<void>();
      await open(tester);
      expect(findDisplayText(partly), findsOneWidget);
      server.lookupGate!.complete();
      await tester.pumpAndSettle();
      expect(findDisplayText(partly), findsOneWidget);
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
      expect(findDisplayText(partly), findsOneWidget);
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
      expect(findDisplayText(partly), findsOneWidget);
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

    testWidgets('the rest keeps its time when the words were corrected',
        (tester) async {
      server.loseSecondRequest = true;
      await open(tester);
      await write(tester, 'Mango sticky rice');
      for (final channel in both) {
        await toggleChannel(tester, channel);
      }
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-schedule-later');
      await tapKey(tester, 'web-composer-submit');
      expect(halfSent, findsOneWidget);
      await write(tester, 'Mango sticky rice, fresh');
      await closeTab(tester);

      await open(tester);
      expect(findDisplayText(partly), findsOneWidget);
      expect(_captionText(tester), 'Mango sticky rice, fresh');
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      final [first, rest] = server.made.values.toList();
      expect(rest.platforms, ['FACEBOOK_GROUP']);
      expect(rest.caption, 'Mango sticky rice, fresh');
      expect(rest.scheduledAt, isNotNull);
      expect(rest.scheduledAt, first.scheduledAt);
      expect(rest.sendGroupId, first.sendGroupId);
    });

    testWidgets('a channel added to the rest is not said to be sent',
        (tester) async {
      server.loseSecondRequest = true;
      await open(tester);
      await send(tester, channels: both);
      expect(halfSent, findsOneWidget);
      await toggleChannel(tester, 'FACEBOOK_REELS');
      await closeTab(tester);

      await open(tester);
      expect(halfSent, findsNothing);
      expect(findDisplayText(partly), findsOneWidget);
      expect(_switchOn(tester, 'FACEBOOK_REELS'), isTrue);
      expect(_switchOn(tester, 'FACEBOOK_GROUP'), isTrue);
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.madePlatforms, [
        ['INSTAGRAM_REELS'],
        ['FACEBOOK_REELS'],
        ['FACEBOOK_GROUP'],
      ]);
      expect({for (final post in server.made.values) post.sendGroupId},
          hasLength(1));
    });

    testWidgets('a clip that cannot be read does not make it another post',
        (tester) async {
      server.loseSecondRequest = true;
      await open(tester);
      await send(tester, channels: both);
      await closeTab(tester);

      await open(tester, probe: (_) async => throw StateError('unreadable'));
      expect(findDisplayText(partly), findsOneWidget);
      await pickWebVideo(tester, picker, otherVideo());
      await closeTab(tester);

      await open(tester);
      expect(findDisplayText(partly), findsOneWidget);
      expect(_switchOn(tester, 'FACEBOOK_GROUP'), isTrue);
    });

    testWidgets('an automatic channel that is left is not said to be sent',
        (tester) async {
      server.loseSecondRequest = true;
      await open(tester);
      await send(tester, channels: both);
      // The reminder post gets there, but its answer gets lost.
      server.lostAnswers = 1;
      await tapKey(tester, 'web-composer-submit');
      expect(server.made, hasLength(2));
      await toggleChannel(tester, 'FACEBOOK_REELS');
      server.postErrors.add(TimeoutException('request lost'));
      await tapKey(tester, 'web-composer-submit');
      await closeTab(tester);

      server.lookupGate = Completer<void>();
      await open(tester);
      expect(halfSent, findsNothing);
      server.lookupGate!.complete();
      await tester.pumpAndSettle();
      expect(halfSent, findsNothing);
      expect(
          findDisplayText(
              'Your last post reached PostDee, but it was not sent to: Facebook Reels'),
          findsOneWidget);
      expect(_switchOn(tester, 'FACEBOOK_REELS'), isTrue);
      expect(_switchOn(tester, 'FACEBOOK_GROUP'), isFalse);
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.madePlatforms, [
        ['INSTAGRAM_REELS'],
        ['FACEBOOK_GROUP'],
        ['FACEBOOK_REELS'],
      ]);
    });

    testWidgets('another reminder channel is not taken for the one that arrived',
        (tester) async {
      server.connections = [
        ...allWebConnections(),
        webConnection('FACEBOOK_GROUP'),
        webConnection('FACEBOOK_PROFILE'),
      ];
      server.lostAnswers = 1;
      await open(tester);
      await send(tester, channels: const ['FACEBOOK_GROUP']);
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      server.postErrors.add(TimeoutException('request lost'));
      await tapKey(tester, 'web-composer-submit');
      await closeTab(tester);

      await open(tester);
      await toggleChannel(tester, 'FACEBOOK_PROFILE');
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(server.madePlatforms, [
        ['FACEBOOK_GROUP'],
        ['INSTAGRAM_REELS'],
        ['FACEBOOK_PROFILE'],
      ]);
    });

    testWidgets('an automatic post that failed is not said to be sent',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester, channels: both);
      server.failed.addAll(server.made.keys);
      await tapKey(tester, 'web-composer-submit');
      expect(halfSent, findsNothing);
      expect(findDisplayText(didFail), findsOneWidget);
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      expect(_switchOn(tester, 'FACEBOOK_GROUP'), isTrue);

      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      final [first, rest] = server.made.values.toList();
      expect(rest.platforms, ['FACEBOOK_GROUP']);
      expect(rest.sendGroupId, first.sendGroupId);
    });

    testWidgets('an emptied page keeps nothing of the post that arrived',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester, channels: const ['FACEBOOK_GROUP']);
      await closeTab(tester);
      server.lookupError = TimeoutException('offline');
      await open(tester);
      await pickWebVideo(tester, picker, webVideo());
      await tester.enterText(_key('web-composer-reminder-note'), 'Song A');
      await tester.pumpAndSettle();
      server.lookupError = null;
      await tapKey(tester, 'web-composer-submit');
      expect(findDisplayText(alreadySent), findsOneWidget);
      expect(_captionText(tester), isEmpty);
      expect(_key('web-composer-change-video'), findsNothing);

      await send(tester, channels: const ['FACEBOOK_GROUP']);
      expect(_key('web-composer-success'), findsOneWidget);
      expect(jsonEncode(server.made.values.last.toJson()),
          isNot(contains('Song A')));
    });

    testWidgets('one left out after a lost answer was sent all the same',
        (tester) async {
      server.lostAnswers = 1;
      await open(tester);
      await send(tester, channels: both);
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await tapKey(tester, 'web-composer-submit');
      expect(findDisplayText(partly), findsOneWidget);
      expect(findDisplayText(notThisOne), findsOneWidget);
      expect(server.made, hasLength(1));
      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      final [first, rest] = server.made.values.toList();
      expect(rest.platforms, ['FACEBOOK_GROUP']);
      expect(rest.sendGroupId, first.sendGroupId);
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
      expect(findDisplayText(partly), findsOneWidget);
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

  test('the kept sends read only what the page wrote', () {
    final at = DateTime(2026, 12, 24, 18, 30);
    final send = WebComposerOpenSend(
      requestId: 'web-1',
      caption: 'Hi',
      clipBytes: 1200,
      accountSet: 2,
      acceptedParts: 1,
      scheduledAt: at,
      posts: const [
        (requestId: 'web-1:reminder', platforms: [SocialPlatform.facebookGroup]),
      ],
    );
    WebComposerSavedForm? read(List<Object?> sends) =>
        WebComposerSavedForm.tryParse(jsonDecode(
            jsonEncode({'version': 1, 'caption': '', 'openSends': sends})));

    expect(send.earlierVisit, isFalse);
    final form = WebComposerSavedForm.tryParse(jsonDecode(jsonEncode(
        WebComposerSavedForm(
                caption: '', openSends: [send], clipBytes: 1200)
            .toJson())))!;
    expect(form.caption, isEmpty);
    expect(form.clipBytes, 1200);
    expect(form.without({'INSTAGRAM_REELS'}).clipBytes, 1200);
    expect(read([send.toJson()])!.clipBytes, isNull);
    final kept = form.openSends.single;
    expect(kept.earlierVisit, isTrue);
    expect(kept.requestId, 'web-1');
    expect(kept.caption, 'Hi');
    expect(kept.clipBytes, 1200);
    expect(kept.accountSet, 2);
    expect(kept.acceptedParts, 1);
    expect(kept.scheduledAt, at);
    expect(kept.posts.single.requestId, 'web-1:reminder');
    expect(kept.posts.single.platforms, [SocialPlatform.facebookGroup]);
    final plain = read([
      {...send.toJson()}
        ..remove('accountSet')
        ..remove('scheduledAt')
    ])!
        .openSends
        .single;
    expect(plain.accountSet, isNull);
    expect(plain.scheduledAt, isNull);

    for (final broken in <Object?>[
      null,
      'web-1',
      {...send.toJson(), 'requestId': ''},
      {...send.toJson()}..remove('clipBytes'),
      {...send.toJson(), 'accountSet': 'two'},
      {...send.toJson(), 'posts': const <Object?>[]},
      {...send.toJson(), 'scheduledAt': 'soon'},
      {
        ...send.toJson(),
        'posts': [
          {'requestId': 'web-1:reminder', 'platforms': const ['UNKNOWN']}
        ]
      },
    ]) {
      expect(read([broken]), isNull, reason: '$broken');
      // One that cannot be read does not take the others with it.
      expect(read([broken, send.toJson()])!.openSends.single.requestId, 'web-1');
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
