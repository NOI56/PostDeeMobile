import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/platform/postdee_background_send.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/publish_background_send.dart';
import 'package:postdee_mobile/features/uploader/publish_flow_localizations.dart';
import 'package:postdee_mobile/features/uploader/publish_flow_screen.dart';

/// Owner decision 2026-12-11: a member may leave PostDee while a post is
/// prepared and sent. The send screen keeps PostDee running with a sending
/// notification (BackgroundSendService.kt) and, when the send ends while the
/// member is in another app, leaves a notice saying how it went.
const _queued = QueuedPostResult(
  id: 'post-1',
  videoS3Key: 'uploads/video.mp4',
  platforms: ['TIKTOK'],
  status: 'QUEUED',
);

const _sendingTitle = 'PostDee กำลังส่งโพสต์';

void _moveTo(WidgetTester tester, List<AppLifecycleState> states) {
  for (final state in states) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

void _leaveApp(WidgetTester tester) => _moveTo(tester, const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);

void _returnToApp(WidgetTester tester) => _moveTo(tester, const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);

Widget _host(Widget screen, {Locale locale = const Locale('th')}) =>
    MaterialApp(
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: screen,
    );

PublishFlowScreen _screen(PublishOperation publish,
        {bool isScheduled = false, PublishCancellation? cancellation}) =>
    PublishFlowScreen(
      platforms: const [SocialPlatform.tiktok],
      isScheduled: isScheduled,
      cancellation: cancellation,
      publish: publish,
    );

String _notice(WidgetTester tester) => tester
    .widget<PublishFlowText>(
        find.byKey(const ValueKey('publish-flow-foreground-notice')))
    .message;

void main() {
  // Each call is [method, arguments], so maps compare by content.
  late List<List<Object?>> calls;
  late BackgroundSendCall previousCall;
  late bool Function() previousSupported;
  Object? startAnswer;

  setUp(() {
    calls = [];
    startAnswer = true;
    previousCall = PostDeeBackgroundSend.call;
    previousSupported = PostDeeBackgroundSend.supported;
    PostDeeBackgroundSend.supported = () => true;
    PostDeeBackgroundSend.call = (method, [arguments]) async {
      calls.add([method, arguments]);
      return method == 'start' ? startAnswer : null;
    };
  });

  tearDown(() {
    PostDeeBackgroundSend.call = previousCall;
    PostDeeBackgroundSend.supported = previousSupported;
    PostDeeBackgroundSend.resetForTest();
  });

  Iterable<List<Object?>> named(String method) =>
      calls.where((call) => call[0] == method);
  Iterable<Object?> methods() => calls.map((call) => call[0]);
  Map<String, Object?> argumentsOf(List<Object?> call) =>
      call[1]! as Map<String, Object?>;

  testWidgets('starts the sending notification and follows the progress',
      (tester) async {
    final operation = Completer<QueuedPostResult?>();
    late PublishProgressReporter report;
    await tester.pumpWidget(_host(_screen((reporter) {
      report = reporter;
      return operation.future;
    })));
    await tester.pump();

    expect(calls.first, [
      'start',
      {'title': _sendingTitle, 'text': 'กำลังเตรียมข้อมูล', 'percent': 5}
    ]);
    expect(_notice(tester),
        'ออกจากแอปได้ PostDee จะเตรียมและส่งต่อจนเสร็จ ขั้นตอนนี้ยังยกเลิกไม่ได้');

    report(const PublishFlowProgress(
        stage: PublishFlowStage.uploadingVideo, fraction: 0.55));
    await tester.pump();
    expect(named('update').last, [
      'update',
      {'title': _sendingTitle, 'text': 'กำลังอัปโหลดวิดีโอ', 'percent': 55}
    ]);

    operation.complete(_queued);
    await tester.pumpAndSettle();
    expect(calls.last, ['stop', <String, Object?>{}],
        reason: 'the member is looking at the done view, so no notice');
    expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
  });

  testWidgets('a clip set names its part in the notification', (tester) async {
    final operation = Completer<QueuedPostResult?>();
    await tester.pumpWidget(_host(_screen((report) {
      report(const PublishFlowProgress(
          stage: PublishFlowStage.uploadingVideo,
          fraction: 0.25,
          partLabel: 'ตอน 1/2'));
      return operation.future;
    })));
    await tester.pump();
    expect(argumentsOf(named('update').last)['text'],
        'ตอน 1/2 · กำลังอัปโหลดวิดีโอ');
    operation.complete(_queued);
    await tester.pumpAndSettle();
  });

  testWidgets('once the post request starts, the notice still lets them leave',
      (tester) async {
    final operation = Completer<QueuedPostResult?>();
    final cancellation = PublishCancellation();
    await tester.pumpWidget(_host(
        _screen((_) => operation.future, cancellation: cancellation)));
    await tester.pump();
    expect(_notice(tester),
        'ออกจากแอปได้ PostDee จะเตรียมและส่งต่อจนเสร็จ ยกเลิกได้จนกว่าจะเริ่มสร้างโพสต์');

    cancellation.commit();
    await tester.pump();
    expect(_notice(tester),
        'เริ่มสร้างโพสต์แล้ว ยกเลิกไม่ได้ ออกจากแอปได้ PostDee จะส่งต่อจนเสร็จ');
    operation.complete(_queued);
    await tester.pumpAndSettle();
  });

  for (final scheduled in [false, true]) {
    testWidgets(
        'a send accepted while the member is away leaves a quiet notice '
        '(scheduled: $scheduled)', (tester) async {
      final operation = Completer<QueuedPostResult?>();
      await tester.pumpWidget(
          _host(_screen((_) => operation.future, isScheduled: scheduled)));
      await tester.pump();
      _leaveApp(tester);
      operation.complete(_queued);
      await tester.pump();
      await tester.pump();

      expect(calls.last, [
        'stop',
        {
          'noticeTitle':
              scheduled ? 'ตั้งเวลาโพสต์แล้ว' : 'PostDee รับโพสต์แล้ว',
          'noticeText': 'แตะเพื่อดูผลการส่ง',
          'noticeNeedsAttention': false,
        }
      ]);
      _returnToApp(tester);
      await tester.pumpAndSettle();
      expect(named('clearNotice'), hasLength(1),
          reason: 'back in the app, the done view replaces the notice');
    });
  }

  testWidgets('a send that fails while the member is away asks them back',
      (tester) async {
    final operation = Completer<QueuedPostResult?>();
    await tester.pumpWidget(_host(_screen((_) => operation.future)));
    await tester.pump();
    _leaveApp(tester);
    operation.completeError(Exception('network'));
    await tester.pump();
    await tester.pump();

    expect(calls.last, [
      'stop',
      {
        'noticeTitle': 'ส่งโพสต์ไม่สำเร็จ',
        'noticeText': 'ร่างยังอยู่ในเครื่อง แตะเพื่อเปิดแล้วลองอีกครั้ง',
        'noticeNeedsAttention': true,
      }
    ]);
    _returnToApp(tester);
    await tester.pumpAndSettle();
  });

  testWidgets('a send stopped by a check while the member is away says so',
      (tester) async {
    final operation = Completer<QueuedPostResult?>();
    await tester.pumpWidget(_host(Builder(
      builder: (context) => TextButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => _screen((_) => operation.future))),
        child: const Text('open'),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pump();
    // The sending view's orbit keeps moving, so the page never settles.
    await tester.pump(const Duration(milliseconds: 500));
    _leaveApp(tester);
    // No result: the caller explains why (credits, phone check) in the app.
    operation.complete(null);
    await tester.pump();
    await tester.pump();

    expect(calls.last, [
      'stop',
      {
        'noticeTitle': 'PostDee หยุดส่งโพสต์นี้แล้ว',
        'noticeText': 'แตะเพื่อเปิดและดูรายละเอียด',
        'noticeNeedsAttention': true,
      }
    ]);
    _returnToApp(tester);
    await tester.pumpAndSettle();
  });

  testWidgets(
      'a send that fails in front of the member leaves no notice, '
      'and Try again starts a new notification', (tester) async {
    var attempts = 0;
    final second = Completer<QueuedPostResult?>();
    await tester.pumpWidget(_host(_screen((_) {
      attempts++;
      if (attempts == 1) return Future.error(Exception('network'));
      return second.future;
    })));
    await tester.pumpAndSettle();
    expect(methods(), ['start', 'stop']);
    expect(argumentsOf(calls.last), isEmpty);

    await tester.tap(find.text('ลองใหม่'));
    await tester.pump();
    await tester.pump();
    expect(methods(), ['start', 'stop', 'start']);
    second.complete(_queued);
    await tester.pumpAndSettle();
    expect(calls.last[0], 'stop');
  });

  testWidgets('closing the screen mid-send stops the notification',
      (tester) async {
    final operation = Completer<QueuedPostResult?>();
    await tester.pumpWidget(_host(_screen((_) => operation.future)));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(calls.last, ['stop', <String, Object?>{}]);
    operation.complete(null);
    await tester.pump();
  });

  testWidgets('a refused start keeps the keep-this-screen-open notice',
      (tester) async {
    startAnswer = false;
    final operation = Completer<QueuedPostResult?>();
    late PublishProgressReporter report;
    await tester.pumpWidget(_host(_screen((reporter) {
      report = reporter;
      return operation.future;
    })));
    await tester.pump();
    expect(_notice(tester),
        'เปิดหน้านี้ไว้ระหว่างเตรียมและส่ง ขั้นตอนนี้ยังยกเลิกไม่ได้');
    report(const PublishFlowProgress(
        stage: PublishFlowStage.uploadingVideo, fraction: 0.5));
    await tester.pump();
    operation.complete(_queued);
    await tester.pumpAndSettle();
    expect(methods(), ['start'], reason: 'nothing to update or stop');
  });

  testWidgets(
      'where it is not supported the screen asks nothing and keeps '
      'the keep-this-screen-open notice', (tester) async {
    PostDeeBackgroundSend.supported = () => false;
    final operation = Completer<QueuedPostResult?>();
    await tester.pumpWidget(_host(_screen((_) => operation.future)));
    await tester.pump();
    expect(_notice(tester),
        'เปิดหน้านี้ไว้ระหว่างเตรียมและส่ง ขั้นตอนนี้ยังยกเลิกไม่ได้');
    _leaveApp(tester);
    _returnToApp(tester);
    operation.complete(_queued);
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
  });

  testWidgets('the notification speaks English for an English member',
      (tester) async {
    final operation = Completer<QueuedPostResult?>();
    await tester.pumpWidget(_host(_screen((_) => operation.future),
        locale: const Locale('en')));
    await tester.pump();
    expect(calls.first[1], {
      'title': 'PostDee is sending your post',
      'text': 'Preparing post',
      'percent': 5,
    });
    final notice = tester.widget<Text>(find.descendant(
        of: find.byKey(const ValueKey('publish-flow-foreground-notice')),
        matching: find.byType(Text)));
    expect(notice.data,
        'You can leave the app. PostDee keeps preparing and sending until it finishes. This step cannot be cancelled.');

    _leaveApp(tester);
    operation.completeError(Exception('network'));
    await tester.pump();
    await tester.pump();
    expect(calls.last[1], {
      'noticeTitle': 'Could not send post',
      'noticeText':
          'Your draft is still on this device. Tap to open PostDee and try again.',
      'noticeNeedsAttention': true,
    });
    _returnToApp(tester);
    await tester.pumpAndSettle();
  });

  for (final code in ['vi', 'tl', 'ja', 'es', 'pt']) {
    testWidgets('the notification copy is translated for $code',
        (tester) async {
      final operation = Completer<QueuedPostResult?>();
      await tester.pumpWidget(
          _host(_screen((_) => operation.future), locale: Locale(code)));
      await tester.pump();
      final title = argumentsOf(calls.first)['title'];
      expect(title, isNot('PostDee is sending your post'));
      expect(title, isNot(_sendingTitle));

      _leaveApp(tester);
      operation.complete(_queued);
      await tester.pump();
      await tester.pump();
      final text = argumentsOf(calls.last)['noticeText'];
      expect(text, isNot('Tap to see the result.'));
      expect(text, isNot('แตะเพื่อดูผลการส่ง'));
      _returnToApp(tester);
      await tester.pumpAndSettle();
    });
  }

  group('the notices before the send say whether the app may be left', () {
    Future<(String, String)> read(WidgetTester tester, Locale locale) async {
      late String review;
      late String clips;
      await tester.pumpWidget(_host(
          Builder(builder: (context) {
            review = reviewSendNotice(context);
            clips = clipGroupSendNotice(context);
            return const SizedBox.shrink();
          }),
          locale: locale));
      return (review, clips);
    }

    testWidgets('on Android', (tester) async {
      expect(await read(tester, const Locale('th')), (
        'ออกจากแอปได้ PostDee จะเตรียมและส่งต่อจนเสร็จ ยกเลิกได้จนกว่าจะเริ่มสร้างโพสต์',
        'ออกจากแอปได้ PostDee จะเตรียมและส่งคลิปต่อจนเสร็จ',
      ));
      expect(await read(tester, const Locale('en')), (
        'You can leave the app. PostDee keeps preparing and sending until it finishes. You can cancel until PostDee starts creating the post.',
        'You can leave the app. PostDee keeps preparing and sending the clips until it finishes.',
      ));
    });

    testWidgets('elsewhere', (tester) async {
      PostDeeBackgroundSend.supported = () => false;
      expect(await read(tester, const Locale('th')), (
        'เปิดหน้านี้ไว้ระหว่างเตรียมและส่ง ยกเลิกได้จนกว่าจะเริ่มสร้างโพสต์',
        'เปิดหน้านี้ไว้ระหว่างเตรียมและส่งข้อมูล',
      ));
    });
  });
}
