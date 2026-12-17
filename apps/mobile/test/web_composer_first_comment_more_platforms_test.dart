import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';

import 'support/web_composer_fakes.dart';

// The website's create-post page follows the phone for the automatic first
// comment on TikTok, YouTube Shorts and Threads (round 3, 2026-12-17):
// TikTok takes it as a Direct Post that allows comments, at most 150
// characters with a note on its timing; Threads at most 500. A comment
// longer than a chosen channel takes keeps the post button off until it is
// shortened.

const _tikTokTooLong =
    'A first comment for TikTok can be at most 150 characters.';
const _threadsTooLong =
    'A first comment for Threads can be at most 500 characters.';
const _tikTokNote =
    'On TikTok the comment appears once TikTok has finished checking the clip, which can take from minutes to hours.';

/// The usual website connections plus Threads, each saying PostDee posts
/// its first comment.
List<SocialConnectionResult> _connections() => [
      for (final connection in [
        ...allWebConnections(),
        webConnection('THREADS'),
      ])
        SocialConnectionResult(
          platform: connection.platform,
          connected: true,
          displayName: connection.displayName,
          connectionId: connection.connectionId,
          connectionRevision: connection.connectionRevision,
          directPostEnabled: connection.directPostEnabled,
          directPostPublicOnly: connection.directPostPublicOnly,
          inboxDraftCaptionIncluded: connection.inboxDraftCaptionIncluded,
          pageDraftEnabled: connection.pageDraftEnabled,
          firstCommentEnabled: true,
        ),
    ];

Finder _key(String key) => find.byKey(ValueKey(key));

String _plain(String text) =>
    text.replaceAll(postDeeWordJoiner, '').replaceAll(' ', ' ');

Finder _text(String value) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        _plain(widget.data ?? widget.textSpan?.toPlainText() ?? '') == value,
    description: 'text "$value"');

String _fieldText(WidgetTester tester, String key) =>
    tester.widget<TextField>(_key(key)).controller!.text;

void main() {
  late FakeWebComposerGateway gateway;
  late FakeWebVideoPicker picker;
  late WebComposerHarness harness;
  final now = DateTime(2026, 12, 17, 10);

  setUp(() {
    gateway = FakeWebComposerGateway()..connections = _connections();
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

  /// Opens TikTok's settings, allows comments and saves.
  Future<void> allowTikTokComments(WidgetTester tester) async {
    await tapKey(tester, 'web-composer-settings-TIKTOK');
    await tapKey(tester, 'uploader-tiktok-allow-comment');
    await tester
        .tap(find.byKey(const ValueKey('uploader-platform-settings-save')));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'TikTok takes it once comments are allowed: 150 characters, the '
      'timing note, and the send', (tester) async {
    await open(tester);
    await toggleChannel(tester, 'TIKTOK');
    await saveTikTokDirectPost(tester);
    // Comments are off until the seller allows them.
    expect(_key('web-composer-reminder-texts'), findsNothing);

    await allowTikTokComments(tester);
    expect(_key('web-composer-reminder-texts'), findsOneWidget);
    expect(_text('0/150'), findsOneWidget);
    expect(_text(_tikTokNote), findsOneWidget);
    await type(tester, 'web-composer-reminder-first-comment', 'x' * 200);
    expect(
        _fieldText(tester, 'web-composer-reminder-first-comment'), 'x' * 150);

    expect(submitEnabled(tester), isTrue);
    await tester.tap(submitButton());
    await tester.pumpAndSettle();
    final tikTok = Map<String, Object?>.from(
        gateway.posts.single.platformSettings['TIKTOK'] as Map);
    expect(tikTok['publishMode'], 'DIRECT_POST');
    expect(tikTok['disableComment'], isFalse);
    expect(tikTok['firstComment'], 'x' * 150);
  });

  testWidgets(
      'a comment longer than TikTok or Threads takes keeps the post button '
      'off until it is shortened', (tester) async {
    await open(tester);
    await toggleChannel(tester, 'INSTAGRAM_REELS');
    expect(_text('0/2196'), findsOneWidget);
    await type(tester, 'web-composer-reminder-first-comment', 'x' * 600);

    await toggleChannel(tester, 'THREADS');
    expect(_text('600/500'), findsOneWidget);
    expect(_text(_threadsTooLong), findsNWidgets(2));
    expect(submitEnabled(tester), isFalse);

    // TikTok's shorter limit wins while both take it.
    await toggleChannel(tester, 'TIKTOK');
    await saveTikTokDirectPost(tester);
    await allowTikTokComments(tester);
    expect(_text('600/150'), findsOneWidget);
    expect(_text(_tikTokTooLong), findsNWidgets(2));
    expect(_text(_tikTokNote), findsNothing,
        reason: 'the too-long line stands in for the helper lines');
    await toggleChannel(tester, 'TIKTOK');

    await type(tester, 'web-composer-reminder-first-comment', 'x' * 450);
    expect(_text(_threadsTooLong), findsNothing);
    expect(_key('web-composer-reminder-first-comment-limit'), findsNothing);
    expect(submitEnabled(tester), isTrue);
    await tester.tap(submitButton());
    await tester.pumpAndSettle();
    final settings = gateway.posts.single.platformSettings;
    expect((settings['INSTAGRAM_REELS'] as Map)['firstComment'], 'x' * 450);
    expect((settings['THREADS'] as Map)['firstComment'], 'x' * 450);
  });

  testWidgets('YouTube takes it unless the clip is made for kids',
      (tester) async {
    await open(tester);
    await toggleChannel(tester, 'YOUTUBE_SHORTS');
    await saveYouTubeAnswers(tester);
    expect(_text('0/2196'), findsOneWidget);
    await type(tester, 'web-composer-reminder-first-comment', 'LINE @shop');

    await tapKey(tester, 'web-composer-settings-YOUTUBE_SHORTS');
    await tapKey(tester, 'web-composer-youtube-made-for-kids-yes');
    await tester
        .tap(find.byKey(const ValueKey('uploader-platform-settings-save')));
    await tester.pumpAndSettle();
    expect(_key('web-composer-reminder-texts'), findsNothing);

    await tester.tap(submitButton());
    await tester.pumpAndSettle();
    final youtube = Map<String, Object?>.from(
        gateway.posts.single.platformSettings['YOUTUBE_SHORTS'] as Map);
    expect(youtube['madeForKids'], isTrue);
    expect(youtube.containsKey('firstComment'), isFalse);
  });
}
