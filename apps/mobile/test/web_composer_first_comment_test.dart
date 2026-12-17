import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';

import 'support/web_composer_fakes.dart';

// The website's create-post page follows the phone for the automatic first
// comment (round 2, 2026-12-17): an Instagram professional account or a
// Facebook Page whose connection says `firstCommentEnabled` takes the
// post's first comment; the note to self stays with reminder channels.

const _automaticHelper =
    'PostDee posts this comment for you right after the post goes up.';
const _bothHelper =
    'PostDee posts it for you on automatic channels. On reminder channels, copy and paste it yourself after posting.';
const _notAvailable =
    'Automatic first comments are not available for this account yet. Remove the first comment and try again.';

SocialConnectionResult _reminder(ReminderAccountKind kind) =>
    SocialConnectionResult(
      platform: kind.platform,
      connected: true,
      connectionId: 'rem-${kind.apiValue.toLowerCase()}',
      displayName: 'Me',
      deliveryMode: reminderDeliveryMode,
      accountKind: kind,
    );

/// The usual website connections, with Instagram saying whether PostDee
/// posts its first comment.
List<SocialConnectionResult> _connections({required bool instagramTakesIt}) => [
      for (final connection in allWebConnections())
        if (connection.platform == 'INSTAGRAM_REELS')
          SocialConnectionResult(
            platform: connection.platform,
            connected: true,
            displayName: connection.displayName,
            connectionId: connection.connectionId,
            firstCommentEnabled: instagramTakesIt,
          )
        else
          connection,
      _reminder(ReminderAccountKind.personal),
    ];

Finder _key(String key) => find.byKey(ValueKey(key));

String _plain(String text) =>
    text.replaceAll(postDeeWordJoiner, '').replaceAll(' ', ' ');

Finder _text(String value) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        _plain(widget.data ?? widget.textSpan?.toPlainText() ?? '') == value,
    description: 'text "$value"');

void main() {
  late FakeWebComposerGateway gateway;
  late FakeWebVideoPicker picker;
  late WebComposerHarness harness;
  final now = DateTime(2026, 12, 17, 10);

  setUp(() {
    gateway = FakeWebComposerGateway()
      ..connections = _connections(instagramTakesIt: true);
    picker = FakeWebVideoPicker();
    harness = WebComposerHarness(gateway, picker);
  });

  Future<void> type(WidgetTester tester, String key, String text) async {
    await tester.ensureVisible(_key(key));
    await tester.pumpAndSettle();
    await tester.enterText(_key(key), text);
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) async {
    useWebLayout();
    setWebScreen(tester, const Size(1280, 2600));
    await harness.pump(tester, initialCaption: 'Mango', now: () => now);
    await pickWebVideo(tester, picker, webVideo());
  }

  testWidgets(
      'an Instagram account that takes it shows the field without title or '
      'note and sends the trimmed comment', (tester) async {
    await open(tester);
    expect(_key('web-composer-reminder-texts'), findsNothing);
    await toggleChannel(tester, 'INSTAGRAM_REELS');
    expect(_key('web-composer-reminder-texts'), findsOneWidget);
    expect(_text('For reminder channels'), findsNothing);
    expect(_text('First comment'), findsOneWidget);
    expect(_text(_automaticHelper), findsOneWidget);
    expect(_key('web-composer-reminder-note'), findsNothing);
    expect(_text('0/2196'), findsOneWidget);
    await type(tester, 'web-composer-reminder-first-comment', '  LINE @shop ');

    await tester.tap(submitButton());
    await tester.pumpAndSettle();
    expect(gateway.posts.single.platformSettings, {
      'INSTAGRAM_REELS': {'shareToFeed': true, 'firstComment': 'LINE @shop'},
    });
    expect(gateway.posts.single.caption, 'Mango');
  });

  testWidgets('an account whose server does not say so never gets it',
      (tester) async {
    gateway.connections = _connections(instagramTakesIt: false);
    await open(tester);
    // Written while a reminder channel was chosen, then only Instagram left.
    await toggleChannel(tester, 'INSTAGRAM_PERSONAL');
    await type(tester, 'web-composer-reminder-first-comment', 'LINE @shop');
    await toggleChannel(tester, 'INSTAGRAM_PERSONAL');
    await toggleChannel(tester, 'INSTAGRAM_REELS');
    expect(_key('web-composer-reminder-texts'), findsNothing);

    await tester.tap(submitButton());
    await tester.pumpAndSettle();
    expect(gateway.posts.single.platformSettings, {
      'INSTAGRAM_REELS': {'shareToFeed': true},
    });
  });

  testWidgets(
      'with a reminder channel: no title, the combined helper, and each post '
      'gets its share', (tester) async {
    await open(tester);
    await toggleChannel(tester, 'INSTAGRAM_REELS');
    await toggleChannel(tester, 'INSTAGRAM_PERSONAL');
    expect(_text('For reminder channels'), findsNothing);
    expect(_text(_bothHelper), findsOneWidget);
    expect(_key('web-composer-reminder-note'), findsOneWidget);
    await type(tester, 'web-composer-reminder-first-comment', 'LINE @shop');
    await type(tester, 'web-composer-reminder-note', 'Song A');

    await tester.tap(submitButton());
    await tester.pumpAndSettle();
    expect(gateway.posts, hasLength(2));
    expect(gateway.posts[0].platformSettings, {
      'INSTAGRAM_REELS': {'shareToFeed': true, 'firstComment': 'LINE @shop'},
    });
    expect(gateway.posts[1].platformSettings, {
      'INSTAGRAM_PERSONAL': {'firstComment': 'LINE @shop', 'note': 'Song A'},
    });
  });

  testWidgets('reminder channels alone keep the section title', (tester) async {
    await open(tester);
    await toggleChannel(tester, 'INSTAGRAM_PERSONAL');
    expect(_text('For reminder channels'), findsOneWidget);
    expect(
        _text(
            'After you post, you can copy this comment and paste it under your post.'),
        findsOneWidget);
  });

  testWidgets(
      'a refusal from the server explains itself and reloads the channels',
      (tester) async {
    await open(tester);
    await toggleChannel(tester, 'INSTAGRAM_REELS');
    await type(tester, 'web-composer-reminder-first-comment', 'LINE @shop');
    gateway.postErrors.add(const ApiException('raw server text',
        statusCode: 409, code: 'FIRST_COMMENT_NOT_AVAILABLE'));
    final loadsBefore = gateway.connectionLoads;

    await tester.tap(submitButton());
    await tester.pumpAndSettle();
    expect(_key('web-composer-submit-error'), findsOneWidget);
    expect(_text(_notAvailable), findsOneWidget);
    expect(find.textContaining('raw server text'), findsNothing);
    expect(gateway.connectionLoads, greaterThan(loadsBefore));
  });
}
