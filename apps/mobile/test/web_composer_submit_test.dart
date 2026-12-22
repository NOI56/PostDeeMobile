import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/shared/postdee_success_mark.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_screen.dart';

import 'support/web_composer_fakes.dart';

void main() {
  late FakeWebComposerGateway gateway;
  late FakeWebVideoPicker picker;
  late WebComposerHarness harness;
  final now = DateTime(2026, 11, 29, 10);

  setUp(() {
    gateway = FakeWebComposerGateway();
    picker = FakeWebVideoPicker();
    harness = WebComposerHarness(gateway, picker);
  });

  Future<void> readyInstagramPost(WidgetTester tester,
      {String language = 'en'}) async {
    useWebLayout();
    setWebScreen(tester, const Size(1280, 2600));
    await harness.pump(tester,
        language: language,
        initialCaption: 'Mango sticky rice\n#dessert',
        now: () => now);
    await pickWebVideo(tester, picker, webVideo());
    await toggleChannel(tester, 'INSTAGRAM_REELS');
    expect(submitEnabled(tester), isTrue);
  }

  testWidgets('sends every channel shape, the schedule and the account set',
      (tester) async {
    useWebLayout();
    setWebScreen(tester, const Size(1280, 2600));
    gateway.connections = twoAccountSets();
    await harness.pump(tester,
        initialCaption: 'Mango sticky rice\n#dessert', now: () => now);
    await pickWebVideo(tester, picker, webVideo());
    await tapKey(tester, 'web-composer-account-set');
    await tapKey(tester, 'web-composer-account-set-option-2');
    for (final code in webPlatformCodes) {
      await toggleChannel(tester, code);
    }
    await saveTikTokDirectPost(tester);
    await saveYouTubeAnswers(tester);
    await tapKey(tester, 'web-composer-schedule-later');
    await tapKey(tester, 'web-composer-schedule-time-0900');
    expect(find.text('Schedule 4 posts'), findsOneWidget);

    await tester.tap(submitButton());
    await tester.pumpAndSettle();

    final request = gateway.posts.single;
    expect(request.platforms, webPlatformCodes);
    expect(request.accountSet, 2);
    expect(request.caption, 'Mango sticky rice\n#dessert');
    expect(request.videoS3Key, 'videos/clip-1.mp4');
    final tomorrow = DateTime(2026, 11, 30, 9);
    expect(request.toJson()['scheduledAt'], tomorrow.toUtc().toIso8601String());
    expect(request.platformSettings, {
      'TIKTOK': {
        'publishMode': 'DIRECT_POST',
        'privacyLevel': 'PUBLIC_TO_EVERYONE',
        'creatorInfoRevision': tikTokRevision,
        'disableComment': true,
        'disableDuet': true,
        'disableStitch': true,
        'brandContentToggle': false,
        'brandOrganicToggle': false,
        'isAigc': false,
        'videoDurationSeconds': 45.0,
        'musicUsageConfirmed': true,
        'brandedContentPolicyConfirmed': false,
      },
      'YOUTUBE_SHORTS': {
        'title': 'Mango sticky rice',
        // Every post goes out public (owner decision 2026-12-15).
        'visibility': 'public',
        'madeForKids': false,
        'containsSyntheticMedia': false,
      },
      'INSTAGRAM_REELS': {'shareToFeed': true},
      'FACEBOOK_REELS': {'publishMode': 'PUBLISH'},
    });
    // The sheet and the final check both read set 2's TikTok account.
    expect(gateway.tikTokOptionRequests, ['tiktok-2', 'tiktok-2']);
    expect(find.text('Post scheduled'), findsOneWidget);
  });

  testWidgets('uploads the picked file as a byte source and shows progress',
      (tester) async {
    await readyInstagramPost(tester);
    gateway.uploadGate = Completer<void>();

    await tester.tap(submitButton());
    await tester.pump();
    await tester.pump();

    expect(find.text('Uploading video 50%'), findsOneWidget);
    expect(submitEnabled(tester), isFalse);
    final request = gateway.uploadRequests.single;
    expect(request.fileName, 'clip.mp4');
    expect(request.contentType, 'video/mp4');
    expect(request.sizeBytes, 12 * 1024 * 1024);
    expect(request.purpose, isNull);
    expect(request.width, 1080);
    expect(request.height, 1920);
    expect(gateway.uploadSources.single, isA<XFileUploadSource>());
    expect((gateway.uploadSources.single as XFileUploadSource).file.name,
        'clip.mp4');

    gateway.uploadGate!.complete();
    await tester.pumpAndSettle();
    expect(gateway.posts, hasLength(1));
    expect(find.text('Post sent'), findsOneWidget);
  });

  testWidgets('cancelling the upload keeps the form and sends nothing',
      (tester) async {
    await readyInstagramPost(tester);
    gateway.uploadGate = Completer<void>();
    await tester.tap(submitButton());
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('web-composer-cancel-upload')));
    await tester.pump();
    gateway.uploadGate!.complete();
    await tester.pumpAndSettle();

    expect(gateway.posts, isEmpty);
    expect(find.text('Upload stopped. Press Post to start again.'),
        findsOneWidget);
    expect(find.text('clip.mp4'), findsOneWidget);
    expect(submitEnabled(tester), isTrue);
  });

  testWidgets('a retry reuses the request id and the finished upload',
      (tester) async {
    await readyInstagramPost(tester);
    gateway.postErrors.add(const ApiException('server down', statusCode: 503));

    await tester.tap(submitButton());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('web-composer-submit-error')),
        findsOneWidget);
    expect(
        find.text(
            'PostDee is temporarily unavailable. Please try again later.'),
        findsOneWidget);
    expect(find.text('Mango sticky rice\n#dessert'), findsOneWidget,
        reason: 'the form stays');

    await tester.tap(submitButton());
    await tester.pumpAndSettle();

    expect(gateway.posts, hasLength(2));
    expect(gateway.posts[1].clientRequestId, gateway.posts[0].clientRequestId);
    expect(gateway.posts[0].clientRequestId,
        matches(RegExp(r'^[A-Za-z0-9._:-]{1,128}$')));
    expect(gateway.uploadRequests, hasLength(1));
    expect(find.text('Post sent'), findsOneWidget);
  });

  testWidgets('402 for a schedule shows the paid-plan text', (tester) async {
    await readyInstagramPost(tester);
    await tapKey(tester, 'web-composer-schedule-later');
    gateway.postErrors.add(const ApiException('ต้องใช้แพ็กเกจ',
        statusCode: 402, code: 'PAID_PLAN_REQUIRED'));

    await tester.tap(submitButton());
    await tester.pumpAndSettle();

    expect(find.text('Scheduling requires a paid plan (Starter or higher).'),
        findsOneWidget);
  });

  testWidgets('402 is shown in Thai for a Thai seller', (tester) async {
    await readyInstagramPost(tester, language: 'th');
    await tapKey(tester, 'web-composer-schedule-later');
    gateway.postErrors.add(const ApiException('Payment required',
        statusCode: 402, code: 'PAID_PLAN_REQUIRED'));

    await tester.tap(submitButton());
    await tester.pumpAndSettle();

    expect(
        find.text('การตั้งเวลาโพสต์ต้องใช้แพ็กเกจแบบชำระเงิน (Starter ขึ้นไป)'),
        findsOneWidget);
  });

  testWidgets('403 phone verification shows its text', (tester) async {
    await readyInstagramPost(tester);
    gateway.postErrors.add(const ApiException('Verify phone',
        statusCode: 403, code: 'PHONE_VERIFICATION_REQUIRED'));

    await tester.tap(submitButton());
    await tester.pumpAndSettle();

    expect(
        find.text(
            'Verify your phone number in the mobile app first to post on the free plan.'),
        findsOneWidget);
  });

  testWidgets('a free plan cannot switch to scheduling', (tester) async {
    gateway.subscription = webSubscription(
        plan: 'BASIC', canSchedule: false, canUseAiCaptions: false);
    await readyInstagramPost(tester);

    await tapKey(tester, 'web-composer-schedule-later');

    expect(find.text('Scheduling requires a paid plan (Starter or higher).'),
        findsOneWidget);
    expect(find.text('Post to 1 channel'), findsOneWidget);
  });

  testWidgets('success shows in place and pops true from Calendar',
      (tester) async {
    await readyInstagramPost(tester);

    await tester.tap(submitButton());
    await tester.pumpAndSettle();

    expect(find.byType(PostDeeSuccessMark), findsOneWidget);
    expect(find.text('Post sent'), findsOneWidget);
    expect(
        find.text('Sending to Instagram Reels. See how it goes in Calendar.'),
        findsOneWidget);
    await tapKey(tester, 'web-composer-open-calendar');

    expect(find.byType(WebComposerScreen), findsNothing);
    expect(harness.popped, isTrue);
    expect(harness.calendarOpened, isTrue);
  });

  testWidgets('another post starts a new request; closing then pops true',
      (tester) async {
    await readyInstagramPost(tester);
    await tester.tap(submitButton());
    await tester.pumpAndSettle();

    await tapKey(tester, 'web-composer-new-post');
    expect(
        find.byKey(const ValueKey('web-composer-pick-video')), findsOneWidget);
    await pickWebVideo(tester, picker, webVideo(name: 'second.mp4'));
    await tester.enterText(
        find.byKey(const ValueKey('web-composer-caption')), 'Second post');
    await tester.pumpAndSettle();
    await tester.tap(submitButton());
    await tester.pumpAndSettle();

    expect(gateway.posts, hasLength(2));
    expect(gateway.posts[1].clientRequestId,
        isNot(gateway.posts[0].clientRequestId));
    expect(gateway.uploadRequests, hasLength(2));

    await tapKey(tester, 'web-composer-close');
    expect(harness.popped, isTrue);
  });

  testWidgets(
      'each added reminder kind has its own row; a mixed send goes as an '
      'automatic post and one reminder post in one send group (2026-12-17)',
      (tester) async {
    SocialConnectionResult kind(ReminderAccountKind kind) =>
        SocialConnectionResult(
          platform: kind.platform,
          connected: true,
          connectionId: 'rem-${kind.apiValue.toLowerCase()}',
          displayName: 'Me',
          deliveryMode: reminderDeliveryMode,
          accountKind: kind,
        );
    gateway.connections = [
      ...allWebConnections(),
      kind(ReminderAccountKind.personal),
      kind(ReminderAccountKind.profile),
      kind(ReminderAccountKind.group),
    ];
    useWebLayout();
    setWebScreen(tester, const Size(1280, 2600));
    await harness.pump(tester,
        initialCaption: 'Mango sticky rice', now: () => now);
    await pickWebVideo(tester, picker, webVideo());
    for (final code in const [
      'INSTAGRAM_REELS',
      'INSTAGRAM_PERSONAL',
      'FACEBOOK_PROFILE',
      'FACEBOOK_GROUP',
    ]) {
      expect(find.byKey(ValueKey('web-composer-channel-$code')),
          findsOneWidget,
          reason: code);
      await toggleChannel(tester, code);
    }
    expect(find.text('Instagram personal account'), findsWidgets);
    expect(find.text('Facebook group'), findsWidgets);

    await tester.tap(submitButton());
    await tester.pumpAndSettle();

    expect(gateway.posts, hasLength(2));
    final automatic = gateway.posts[0];
    final reminder = gateway.posts[1];
    expect(automatic.platforms, ['INSTAGRAM_REELS']);
    expect(reminder.platforms,
        ['INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP']);
    expect(automatic.sendGroupId, isNotNull);
    expect(reminder.sendGroupId, automatic.sendGroupId);
    // A reminder kind's settings carry nothing but its caption.
    for (final code in reminder.platforms) {
      final settings = reminder.platformSettings[code];
      expect(settings == null || (settings as Map).keys.every((key) => key == 'caption'),
          isTrue,
          reason: '$code: $settings');
    }
  });

  group('half of a mixed send', () {
    // Notification audit 2026-12-22: the automatic post was accepted and the
    // reminder post was not, and the page said the whole post had failed. A
    // new post from there sent the automatic channels twice.
    Future<void> sendHalf(WidgetTester tester, Object error) async {
      gateway.connections = [
        ...allWebConnections(),
        const SocialConnectionResult(
          platform: 'INSTAGRAM_PERSONAL',
          connected: true,
          connectionId: 'rem-personal',
          displayName: 'Me',
          deliveryMode: reminderDeliveryMode,
          accountKind: ReminderAccountKind.personal,
        ),
      ];
      useWebLayout();
      setWebScreen(tester, const Size(1280, 2600));
      await harness.pump(tester,
          initialCaption: 'Mango sticky rice', now: () => now);
      await pickWebVideo(tester, picker, webVideo());
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await toggleChannel(tester, 'INSTAGRAM_PERSONAL');
      gateway.onPostAccepted = (_) {
        gateway.onPostAccepted = null;
        gateway.postErrors.add(error);
      };
      await tester.tap(submitButton());
      await tester.pumpAndSettle();
    }

    const partly =
        'Your automatic channels were sent, but the reminder channels were not. Press the same button again to send only the rest.';

    testWidgets('says what was sent, and the button sends only the rest',
        (tester) async {
      await sendHalf(tester, TimeoutException('answer lost'));

      final tried = List.of(gateway.posts);
      expect(tried.first.platforms, ['INSTAGRAM_REELS']);
      expect(find.textContaining(partly), findsOneWidget);
      expect(find.textContaining('took too long'), findsOneWidget);
      expect(find.text('Post sent'), findsNothing);
      expect(submitEnabled(tester), isTrue);

      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      final rest = gateway.posts.skip(tried.length).toList();
      expect(rest, hasLength(1));
      expect(rest.single.platforms, ['INSTAGRAM_PERSONAL']);
      // The same request as the one whose answer was lost, so a post the
      // server did take is answered and not made twice.
      final first = tried.first.clientRequestId;
      expect(rest.single.clientRequestId,
          first.replaceFirst(RegExp(r':automatic$'), ':reminder'));
      expect(rest.single.sendGroupId, tried.first.sendGroupId);
      expect(find.text('Post sent'), findsOneWidget);
    });

    testWidgets('a channel added afterwards is a post of its own',
        (tester) async {
      await sendHalf(tester, const ApiException('no', statusCode: 500));
      final tried = List.of(gateway.posts);

      await toggleChannel(tester, 'FACEBOOK_REELS');
      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      final rest = gateway.posts.skip(tried.length).toList();
      expect([for (final post in rest) post.platforms], [
        ['FACEBOOK_REELS'],
        ['INSTAGRAM_PERSONAL'],
      ]);
      expect(rest.first.clientRequestId, isNot(tried.first.clientRequestId));
    });

    testWidgets('a second half send still leaves the next one free to go',
        (tester) async {
      await sendHalf(tester, const ApiException('no', statusCode: 500));
      gateway.onPostAccepted = (_) {
        gateway.onPostAccepted = null;
        gateway.postErrors.add(const ApiException('no', statusCode: 500));
      };
      await toggleChannel(tester, 'FACEBOOK_REELS');
      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(find.textContaining(partly), findsOneWidget);

      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      // The server refuses an id that already carried other channels.
      final automatic = [
        for (final post in gateway.posts)
          if (!post.platforms.contains('INSTAGRAM_PERSONAL'))
            post.clientRequestId,
      ];
      expect(automatic, hasLength(3));
      expect(automatic.toSet(), hasLength(3));
      expect(gateway.posts.last.platforms, ['INSTAGRAM_PERSONAL']);
      expect(find.text('Post sent'), findsOneWidget);
    });

    testWidgets('a send that fails whole says nothing was sent',
        (tester) async {
      gateway.postErrors.add(const ApiException('no', statusCode: 500));
      await readyInstagramPost(tester);
      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(find.textContaining(partly), findsNothing);
    });
  });

  testWidgets('a reminder kind that is not added has no row', (tester) async {
    useWebLayout();
    setWebScreen(tester, const Size(1280, 2600));
    await harness.pump(tester, now: () => now);
    for (final code in const [
      'INSTAGRAM_PERSONAL',
      'FACEBOOK_PROFILE',
      'FACEBOOK_GROUP',
    ]) {
      expect(find.byKey(ValueKey('web-composer-channel-$code')), findsNothing);
    }
    expect(find.byKey(const ValueKey('web-composer-channel-INSTAGRAM_REELS')),
        findsOneWidget);
  });
}
