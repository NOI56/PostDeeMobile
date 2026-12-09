import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

import 'support/web_composer_fakes.dart';

// Review 2026-12-10 (finding 1): "Post again to failed channels" from a post
// of Account 2 opened the page on Account 1, so the retry of one shop's post
// went to another shop's channels. The page now posts to the earlier post's
// account and, while that account cannot post, asks for a choice instead of
// using the primary account.

/// Account 1 (primary) and Account 2 have every channel; Account 3 is beyond
/// the plan.
SocialConnectionList _threeSets() => SocialConnectionList(
      allWebConnections(),
      multiAccountEnabled: true,
      accountSetLimit: 2,
      accountSetMax: 3,
      accountSets: [
        SocialAccountSet(
            setNumber: 1, primary: true, connections: allWebConnections()),
        SocialAccountSet(
            setNumber: 2, connections: allWebConnections(suffix: '2')),
        SocialAccountSet(
            setNumber: 3,
            locked: true,
            connections: allWebConnections(suffix: '3')),
      ],
    );

void main() {
  late FakeWebComposerGateway gateway;
  late FakeWebVideoPicker picker;
  late WebComposerHarness harness;

  setUp(() {
    gateway = FakeWebComposerGateway()..connections = _threeSets();
    picker = FakeWebVideoPicker();
    harness = WebComposerHarness(gateway, picker);
  });

  Future<void> postAgain(WidgetTester tester, int accountSet) async {
    useWebLayout();
    setWebScreen(tester, const Size(1280, 2600));
    await harness.pump(tester,
        initialAccountSet: accountSet,
        initialAccountSetRequired: true,
        initialCaption: 'Fresh prawns today',
        initialPlatformApiValues: const {'INSTAGRAM_REELS'});
    await pickWebVideo(tester, picker, webVideo());
  }

  testWidgets('post again from Account 2 posts to Account 2', (tester) async {
    await postAgain(tester, 2);

    expect(find.byKey(const ValueKey('web-composer-account-set')),
        findsOneWidget);
    expect(find.text('Account 2'), findsWidgets);
    expect(find.text('Shop INSTAGRAM_REELS 2'), findsOneWidget);
    expect(submitEnabled(tester), isTrue);
    await tester.tap(submitButton());
    await tester.pumpAndSettle();

    final request = gateway.posts.single;
    expect(request.accountSet, 2);
    expect(request.toJson()['accountSet'], 2);
    expect(request.platforms, ['INSTAGRAM_REELS']);
    expect(request.caption, 'Fresh prawns today');
    expect(tester.takeException(), isNull);
  });

  for (final gone in [
    (number: 3, why: 'beyond the plan'),
    (number: 4, why: 'removed'),
  ]) {
    testWidgets(
        'an earlier account ${gone.why} blocks posting until the member '
        'chooses an account', (tester) async {
      await postAgain(tester, gone.number);

      final notice =
          find.byKey(const ValueKey('web-composer-account-set-unavailable'));
      expect(notice, findsOneWidget);
      expect(
          find.descendant(
              of: notice,
              matching: find.text(
                  'Account ${gone.number}, saved with this post, can no '
                  'longer be used to post. Choose the account to post to.')),
          findsOneWidget);
      // The primary account's channels are not offered in its place.
      expect(find.byKey(const ValueKey('web-composer-account-set')),
          findsNothing);
      expect(
          find.byKey(const ValueKey('web-composer-channel-INSTAGRAM_REELS')),
          findsNothing);
      expect(submitEnabled(tester), isFalse);
      expect(
          find.text(
              'The chosen account has changed. Choose the account to post to again.'),
          findsWidgets);

      // Choosing on purpose clears the block; the failed channel comes back.
      await tester.tap(
          find.descendant(of: notice, matching: find.byType(TextButton)));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('web-composer-account-set-option-3')),
          findsNothing,
          reason: 'a locked account is not offered');
      await tapKey(tester, 'web-composer-account-set-option-1');
      expect(notice, findsNothing);
      expect(find.text('Shop INSTAGRAM_REELS 1'), findsOneWidget);
      expect(submitEnabled(tester), isTrue);
      await tester.tap(submitButton());
      await tester.pumpAndSettle();

      final request = gateway.posts.single;
      expect(request.accountSet, 1);
      expect(request.platforms, ['INSTAGRAM_REELS']);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('with account sets off, post again sends no account set',
      (tester) async {
    gateway.connections = allWebConnections();
    await postAgain(tester, 2);

    expect(find.byKey(const ValueKey('web-composer-account-set-unavailable')),
        findsNothing);
    await tester.tap(submitButton());
    await tester.pumpAndSettle();
    final request = gateway.posts.single;
    expect(request.accountSet, isNull);
    expect(request.toJson().containsKey('accountSet'), isFalse);
  });

  testWidgets('Calendar\'s account is still only a starting choice',
      (tester) async {
    useWebLayout();
    setWebScreen(tester, const Size(1280, 2600));
    // Not post again: an account that cannot post falls back to the primary
    // account, as before.
    await harness.pump(tester,
        initialAccountSet: 3, initialCaption: 'Fresh prawns today');
    await pickWebVideo(tester, picker, webVideo());
    expect(find.byKey(const ValueKey('web-composer-account-set-unavailable')),
        findsNothing);
    expect(find.byKey(const ValueKey('web-composer-account-set')),
        findsOneWidget);
    await toggleChannel(tester, 'INSTAGRAM_REELS');
    await tester.tap(submitButton());
    await tester.pumpAndSettle();
    expect(gateway.posts.single.accountSet, 1);
  });
}
