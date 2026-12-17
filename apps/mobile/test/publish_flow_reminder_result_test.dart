import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/shared/postdee_date_format.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/uploader/publish_flow_screen.dart';

// Reminder channels (2026-12-16; owner's emulator walk 2026-12-17): the
// send result of a post to reminder channels says a reminder is set, or
// that the post is ready for the member to post, never that PostDee will
// post it. A post sent now offers "โพสต์ตอนนี้", which opens where the
// member posts it. A mixed choice keeps the usual wording plus one line.

Finder _key(String value) => find.byKey(ValueKey(value));

String _plain(String text) =>
    text.replaceAll(postDeeWordJoiner, '').replaceAll('\u00A0', ' ');

String _textOf(WidgetTester tester, String key) =>
    _plain(tester.widget<Text>(_key(key)).data!);

Finder _text(String value) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        _plain(widget.data ?? widget.textSpan?.toPlainText() ?? '') == value,
    description: 'text "$value"');

QueuedPostResult _post(String id, List<String> platforms,
        {bool reminder = true, String status = 'QUEUED'}) =>
    QueuedPostResult(
      id: id,
      videoS3Key: 'uploads/shared.mp4',
      platforms: platforms,
      status: status,
      deliveryMode: reminder ? reminderDeliveryMode : null,
    );

Future<List<PublishFlowAction?>> _pump(
  WidgetTester tester, {
  required List<SocialPlatform> platforms,
  required QueuedPostResult post,
  bool isScheduled = false,
  DateTime? scheduledAt,
  Map<SocialPlatform, DateTime?>? separateSchedule,
  List<QueuedPostResult> separatePosts = const [],
  ValueChanged<String>? onOpenReminder,
  ValueChanged<String>? onViewPost,
  Locale locale = const Locale('th'),
}) async {
  tester.view.physicalSize = const Size(420, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final actions = <PublishFlowAction?>[];
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Builder(
      builder: (context) => Scaffold(
        body: FilledButton(
          onPressed: () => Navigator.of(context)
              .push<PublishFlowAction>(MaterialPageRoute(
                  builder: (_) => PublishFlowScreen(
                        platforms: platforms,
                        isScheduled: isScheduled,
                        scheduledAt: scheduledAt,
                        separateSchedule: separateSchedule,
                        readSeparatePosts: separateSchedule == null
                            ? null
                            : () => separatePosts,
                        onOpenReminder: onOpenReminder,
                        onViewPost: onViewPost,
                        publish: (_) async => post,
                      )))
              .then(actions.add),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return actions;
}

void main() {
  test('the post answer says whether it is a reminder post', () {
    QueuedPostResult read(Map<String, Object?> extra) =>
        QueuedPostResult.fromJson({
          'id': 'p',
          'videoS3Key': 'k',
          'platforms': ['INSTAGRAM_REELS'],
          'status': 'QUEUED',
          ...extra,
        });
    expect(read({'deliveryMode': 'REMINDER'}).isReminder, isTrue);
    expect(read({}).isReminder, isFalse);
    expect(read({'deliveryMode': 'SOMETHING'}).deliveryMode, isNull);
    // An answer with rows counts as a reminder post when every row is one.
    expect(
        read({
          'platformResults': [
            {
              'postId': 'p',
              'platform': 'INSTAGRAM_REELS',
              'status': 'PENDING',
              'deliveryMode': 'REMINDER',
              'memberAction': 'WAITING',
            },
          ],
        }).isReminder,
        isTrue);
  });

  group('scheduled', () {
    final at = DateTime.utc(2026, 12, 16, 14, 58);

    testWidgets('says the reminder is set and when it comes', (tester) async {
      final opened = <String>[];
      await _pump(tester,
          platforms: const [SocialPlatform.instagramReels],
          post: _post('post-r', const ['INSTAGRAM_REELS']),
          isScheduled: true,
          scheduledAt: at,
          onViewPost: opened.add);

      expect(_textOf(tester, 'publish-flow-reminder-title'),
          'ตั้งเวลาแจ้งเตือนแล้ว');
      expect(_textOf(tester, 'publish-flow-reminder-body'),
          'PostDee จะเตือนให้คุณโพสต์ 1 ช่องทาง');
      final when = postDeeDateTime(at.toLocal(), languageCode: 'th');
      expect(_textOf(tester, 'publish-flow-scheduled-at'), 'จะเตือน $when');
      expect(_text('ตั้งเวลาโพสต์แล้ว'), findsNothing);
      expect(find.textContaining('PostDee รับโพสต์'), findsNothing);
      expect(find.textContaining('จะโพสต์'), findsNothing);
      // Not due yet: the post page, not "post now".
      expect(_key('publish-flow-reminder-post-now'), findsNothing);
      await tester.tap(_key('publish-flow-view-post'));
      await tester.pumpAndSettle();
      expect(opened, ['post-r']);
    });

    testWidgets('English', (tester) async {
      await _pump(tester,
          platforms: const [
            SocialPlatform.instagramReels,
            SocialPlatform.facebookReels,
          ],
          post: _post('post-r', const ['INSTAGRAM_REELS', 'FACEBOOK_REELS']),
          isScheduled: true,
          scheduledAt: at,
          locale: const Locale('en'));
      expect(_textOf(tester, 'publish-flow-reminder-title'),
          'Reminder scheduled');
      expect(_textOf(tester, 'publish-flow-reminder-body'),
          'PostDee will remind you to post to 2 channels.');
      final when = postDeeDateTime(at.toLocal(), languageCode: 'en');
      expect(_textOf(tester, 'publish-flow-scheduled-at'),
          'Will remind you on $when');
    });

    testWidgets('Vietnamese', (tester) async {
      await _pump(tester,
          platforms: const [SocialPlatform.instagramReels],
          post: _post('post-r', const ['INSTAGRAM_REELS']),
          isScheduled: true,
          scheduledAt: at,
          locale: const Locale('vi'));
      expect(_textOf(tester, 'publish-flow-reminder-title'), 'Đã hẹn giờ nhắc');
      expect(_textOf(tester, 'publish-flow-reminder-body'),
          'PostDee sẽ nhắc bạn đăng lên 1 kênh.');
    });
  });

  group('sent now', () {
    testWidgets('offers to post now and finishes as usual', (tester) async {
      final reminders = <String>[];
      final actions = await _pump(tester,
          platforms: const [SocialPlatform.instagramReels],
          post: _post('post-now', const ['INSTAGRAM_REELS']),
          onOpenReminder: reminders.add);

      expect(_textOf(tester, 'publish-flow-reminder-title'),
          'พร้อมให้คุณโพสต์');
      expect(_textOf(tester, 'publish-flow-reminder-body'),
          'ส่งคลิปกับแคปชั่นไปที่แอป แล้วโพสต์เอง');
      expect(_key('publish-flow-scheduled-at'), findsNothing);
      expect(find.textContaining('กำลังส่ง'), findsNothing);
      expect(_key('publish-flow-view-post'), findsNothing);
      expect(
          find.descendant(
              of: _key('publish-flow-reminder-post-now'),
              matching: find.text('โพสต์ตอนนี้')),
          findsOneWidget);

      await tester.tap(_key('publish-flow-reminder-post-now'));
      await tester.pumpAndSettle();
      expect(reminders, ['post-now']);

      await tester.tap(_key('publish-flow-finish'));
      await tester.pumpAndSettle();
      expect(actions, [PublishFlowAction.finish]);
    });

    testWidgets('English', (tester) async {
      await _pump(tester,
          platforms: const [SocialPlatform.facebookReels],
          post: _post('post-now', const ['FACEBOOK_REELS']),
          onOpenReminder: (_) {},
          locale: const Locale('en'));
      expect(_textOf(tester, 'publish-flow-reminder-title'),
          'Ready for you to post');
      expect(_textOf(tester, 'publish-flow-reminder-body'),
          'Send the clip and caption to the app, then post it yourself.');
      expect(find.text('Post now'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
    });
  });

  testWidgets(
      'a mixed choice keeps the usual wording and names the reminder '
      'channels', (tester) async {
    final tiktok = _post('post-tt', const ['TIKTOK'], reminder: false);
    final instagram = _post('post-ig', const ['INSTAGRAM_REELS']);
    await _pump(tester,
        platforms: const [SocialPlatform.tiktok, SocialPlatform.instagramReels],
        post: instagram,
        separateSchedule: const {
          SocialPlatform.tiktok: null,
          SocialPlatform.instagramReels: null,
        },
        separatePosts: [tiktok, instagram]);

    expect(_key('publish-flow-reminder-title'), findsNothing);
    expect(_text('PostDee รับโพสต์แล้ว'), findsOneWidget);
    expect(_textOf(tester, 'publish-flow-reminder-note'),
        'PostDee จะเตือนให้คุณโพสต์ Instagram เองเมื่อถึงเวลา');
    expect(_key('publish-flow-reminder-post-now'), findsNothing);
    expect(_key('publish-flow-separate-rows'), findsOneWidget);
  });

  testWidgets('an automatic post is as before', (tester) async {
    await _pump(tester,
        platforms: const [SocialPlatform.tiktok],
        post: _post('post-tt', const ['TIKTOK'], reminder: false));
    expect(_key('publish-flow-reminder-title'), findsNothing);
    expect(_key('publish-flow-reminder-note'), findsNothing);
    expect(_key('publish-flow-reminder-post-now'), findsNothing);
    expect(_text('PostDee รับโพสต์แล้ว'), findsOneWidget);
    expect(_key('publish-flow-view-post'), findsOneWidget);
  });

  testWidgets('a reminder post that already ended reads as usual',
      (tester) async {
    await _pump(tester,
        platforms: const [SocialPlatform.instagramReels],
        post: _post('post-r', const ['INSTAGRAM_REELS'], status: 'FAILED'));
    expect(_key('publish-flow-reminder-title'), findsNothing);
    expect(_text('ส่งไม่สำเร็จ'), findsOneWidget);
  });
}
