import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/notifications/firebase_push_messaging_gateway.dart';
import 'package:postdee_mobile/features/notifications/notifications_screen.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';
import 'package:postdee_mobile/features/reminders/reminder_clip_downloader.dart';
import 'package:postdee_mobile/features/reminders/reminder_finish_screen.dart';
import 'package:postdee_mobile/features/reminders/reminder_share_channel.dart';
import 'package:postdee_mobile/features/shared/postdee_copy_feedback.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';

import 'push_messaging_test.dart' show FakeFirebaseMessagingClient;

// Reminder channels (2026-12-16): the screen a reminder push opens. It
// downloads the clip, hands it and the caption to Instagram or Facebook
// through the share bridge, says what to do next for each way the clip got
// there, and records "I posted it" or (after a confirmation) "I didn't
// post". The website and iOS show the answers without the hand-off.

Finder _key(String value) => find.byKey(ValueKey(value));

String _plain(String text) =>
    text.replaceAll(postDeeWordJoiner, '').replaceAll(' ', ' ');

Finder _textContaining(String value) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        _plain(widget.data ?? widget.textSpan?.toPlainText() ?? '')
            .contains(value),
    description: 'text containing "$value"');

final _due = PostReminder(
  platform: 'INSTAGRAM_REELS',
  caption: 'ลดราคา 50% วันนี้เท่านั้น #โปรโมชั่น',
  state: ReminderState.due,
  displayName: 'ร้านของฉัน',
  accountKind: ReminderAccountKind.personal,
  videoDownloadUrl: Uri.parse('https://media.example.test/clip.mp4?sig=1'),
  notifiedAt: DateTime.utc(2026, 12, 16, 9),
  expiresAt: DateTime.utc(2026, 12, 23, 9),
);

PostReminder _row(ReminderState state,
        {String platform = 'INSTAGRAM_REELS', Uri? url}) =>
    PostReminder(
      platform: platform,
      caption: 'แคปชั่น',
      state: state,
      displayName: platform == 'FACEBOOK_REELS' ? 'กลุ่มแม่ค้า' : 'ร้านของฉัน',
      accountKind: platform == 'FACEBOOK_REELS'
          ? ReminderAccountKind.group
          : ReminderAccountKind.personal,
      videoDownloadUrl: url,
      confirmedAt:
          state == ReminderState.posted ? DateTime.utc(2026, 12, 16, 10) : null,
    );

class _Api extends PostDeeApiClient {
  _Api(this.rows);

  List<PostReminder> rows;
  Object? loadError;
  Object? answerError;
  var loads = 0;
  final answers = <(String, ReminderResult)>[];

  /// The member's plan; null fails the read, as when offline.
  String? plan = 'STARTER';
  var planReads = 0;

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async {
    planReads++;
    final value = plan;
    if (value == null) throw const ApiException('offline');
    return SubscriptionStatusResult(
        userId: 'owner-a',
        plan: value,
        status: 'ACTIVE',
        canSchedule: true,
        canUseAiCaptions: true,
        canUseAnalytics: false);
  }

  @override
  Future<PostReminders> loadPostReminders(String postId) async {
    loads++;
    final error = loadError;
    if (error != null) throw error;
    return PostReminders(postId: postId, postStatus: 'QUEUED', reminders: rows);
  }

  @override
  Future<ReminderResultAnswer> sendReminderResult(
      String postId, String platform, ReminderResult result) async {
    answers.add((platform, result));
    final error = answerError;
    if (error != null) throw error;
    final state = result == ReminderResult.posted
        ? ReminderState.posted
        : ReminderState.notPosted;
    return ReminderResultAnswer(
        postId: postId,
        postStatus: 'PUBLISHED',
        reminder: PostReminder(
            platform: platform,
            caption: '',
            state: state,
            confirmedAt: DateTime.utc(2026, 12, 16, 11)));
  }
}

class _Share extends ReminderShareChannel {
  _Share(this.path, {this.app, this.targetInstalled = true})
      : super(isWeb: false, isAndroid: () => true);

  ReminderHandOffPath path;
  ReminderTargetApp? app;
  bool targetInstalled;
  final handOffs = <({File clip, String caption, ReminderTarget target})>[];

  @override
  Future<ReminderHandOff> handOff({
    required File clip,
    required String caption,
    required ReminderTarget target,
  }) async {
    handOffs.add((clip: clip, caption: caption, target: target));
    return ReminderHandOff(path,
        app: app, captionCopied: true, targetInstalled: targetInstalled);
  }
}

class _Downloader implements ReminderClipDownloader {
  final downloads = <Uri>[];
  final deleted = <File>[];
  ReminderClipDownloadException? error;
  Completer<void>? gate;

  @override
  Future<File> download(Uri url,
      {required String fileName, ReminderClipProgress? onProgress}) async {
    downloads.add(url);
    onProgress?.call(0.4);
    final wait = gate;
    if (wait != null) await wait.future;
    final failure = error;
    if (failure != null) throw failure;
    return File('reminder_clips/test/$fileName');
  }

  @override
  Future<void> delete(File clip) async => deleted.add(clip);
}

Widget _app(Widget home, {Locale locale = const Locale('th')}) {
  AppTheme.applyThemeMode(ThemeMode.light);
  return MaterialApp(
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: AppTheme.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: child!,
    ),
    home: home,
  );
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester,
    {required _Api api,
    ReminderShareChannel? share,
    _Downloader? downloader,
    DateTime? scheduledAt,
    bool waitForDue = false,
    Locale locale = const Locale('th')}) async {
  tester.view.physicalSize = const Size(420, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_app(
      ReminderFinishScreen(
          key: UniqueKey(),
          postId: 'post-1',
          apiClient: api,
          shareChannel: share ?? _Share(ReminderHandOffPath.sharedToApp),
          downloader: downloader ?? _Downloader(),
          scheduledAt: scheduledAt,
          waitForDue: waitForDue),
      locale: locale));
  await tester.pumpAndSettle();
}

void main() {
  final clipboard = <String>[];

  setUp(() {
    clipboard.clear();
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'owner-a', idToken: 'token'));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.dark);
  });

  group('due reminder', () {
    testWidgets('shows the channel, caption, copy and the hand-off button',
        (tester) async {
      await _open(tester, api: _Api([_due]));
      expect(_key('reminder-finish-card-INSTAGRAM_REELS'), findsOneWidget);
      expect(_key('reminder-finish-state-DUE'), findsOneWidget);
      expect(find.text('ร้านของฉัน'), findsOneWidget);
      expect(find.text('Instagram ส่วนตัว'), findsOneWidget);
      expect(_key('reminder-finish-caption-INSTAGRAM_REELS'), findsOneWidget);
      expect(_textContaining('ตอบได้ถึง'), findsOneWidget);
      expect(_textContaining('คัดลอกแคปชั่นแล้วเปิด Instagram'), findsOneWidget);
      expect(_key('reminder-finish-android-only'), findsNothing);

      await _tap(tester, _key('reminder-finish-copy-INSTAGRAM_REELS'));
      expect(clipboard, [_due.caption]);
      expect(find.text('คัดลอกแล้ว'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    const expectedNext = {
      ReminderHandOffPath.sharedToApp: 'คลิปอยู่ใน Instagram แล้ว',
      ReminderHandOffPath.savedAndOpenedApp:
          'บันทึกคลิปลงคลังรูปแล้ว ใน Instagram เลือกคลิปล่าสุดจากคลังรูป',
      ReminderHandOffPath.systemChooser: 'เลือก Instagram จากรายการแอป',
      ReminderHandOffPath.failed: 'ส่งคลิปไปที่แอปไม่สำเร็จ',
    };
    for (final entry in expectedNext.entries) {
      testWidgets('hand-off by ${entry.key.name} says what to do next',
          (tester) async {
        final share = _Share(entry.key,
            app: entry.key == ReminderHandOffPath.sharedToApp ||
                    entry.key == ReminderHandOffPath.savedAndOpenedApp
                ? ReminderTargetApp.instagram
                : null);
        final downloader = _Downloader();
        await _open(tester,
            api: _Api([_due]), share: share, downloader: downloader);
        await _tap(tester, _key('reminder-finish-hand-off-INSTAGRAM_REELS'));

        expect(downloader.downloads, [_due.videoDownloadUrl]);
        final handOff = share.handOffs.single;
        expect(handOff.caption, _due.caption);
        expect(handOff.target, ReminderTarget.instagram);
        expect(handOff.clip.path, endsWith('.mp4'));
        final next =
            _key('reminder-finish-next-${entry.key.name}-INSTAGRAM_REELS');
        expect(next, findsOneWidget);
        expect(
            find.descendant(
                of: next,
                matching: _textContaining(entry.value),
                matchRoot: true),
            findsOneWidget);
        if (entry.key != ReminderHandOffPath.failed) {
          expect(
              find.descendant(
                  of: next,
                  matching: _textContaining('แคปชั่นคัดลอกไว้แล้ว'),
                  matchRoot: true),
              findsOneWidget);
        }
        // The button now opens the app again with the downloaded clip.
        expect(_textContaining('เปิด Instagram อีกครั้ง'), findsOneWidget);
      });
    }

    testWidgets('the default name shows once, a name of their own twice',
        (tester) async {
      PostReminder named(String? name) => PostReminder(
            platform: 'INSTAGRAM_REELS',
            caption: 'แคปชั่น',
            state: ReminderState.due,
            displayName: name,
            accountKind: ReminderAccountKind.personal,
          );
      // The name the name sheet starts with is the kind itself.
      await _open(tester, api: _Api([named('Instagram ส่วนตัว')]));
      final card = _key('reminder-finish-card-INSTAGRAM_REELS');
      expect(find.descendant(of: card, matching: find.text('Instagram ส่วนตัว')),
          findsOneWidget);

      await _open(tester, api: _Api([named('ร้านของฉัน')]));
      expect(find.descendant(of: card, matching: find.text('ร้านของฉัน')),
          findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Instagram ส่วนตัว')),
          findsOneWidget);
    });

    testWidgets('Facebook goes to the Facebook apps', (tester) async {
      final share = _Share(ReminderHandOffPath.sharedToApp,
          app: ReminderTargetApp.facebookLite);
      await _open(tester,
          api: _Api([
            _row(ReminderState.due,
                platform: 'FACEBOOK_REELS',
                url: Uri.parse('https://media.example.test/fb.mp4')),
          ]),
          share: share);
      expect(find.text('กลุ่ม Facebook'), findsOneWidget);
      await _tap(tester, _key('reminder-finish-hand-off-FACEBOOK_REELS'));
      expect(share.handOffs.single.target, ReminderTarget.facebook);
      expect(_key('reminder-finish-next-sharedToApp-FACEBOOK_REELS'),
          findsOneWidget);
    });

    // Since 2026-12-17 each reminder kind is a platform of its own; both
    // Facebook kinds open Facebook and are named by their kind.
    for (final (platform, label) in const [
      ('FACEBOOK_PROFILE', 'โปรไฟล์ Facebook'),
      ('FACEBOOK_GROUP', 'กลุ่ม Facebook'),
    ]) {
      testWidgets('$platform goes to the Facebook apps', (tester) async {
        final share = _Share(ReminderHandOffPath.sharedToApp,
            app: ReminderTargetApp.facebook);
        await _open(tester,
            api: _Api([
              PostReminder(
                platform: platform,
                caption: 'แคปชั่น',
                state: ReminderState.due,
                videoDownloadUrl: Uri.parse('https://media.example.test/fb.mp4'),
              ),
            ]),
            share: share);
        expect(find.text(label), findsWidgets);
        await _tap(tester, _key('reminder-finish-hand-off-$platform'));
        expect(share.handOffs.single.target, ReminderTarget.facebook);
        expect(_key('reminder-finish-next-sharedToApp-$platform'),
            findsOneWidget);
      });
    }

    testWidgets('an Instagram personal account goes to Instagram',
        (tester) async {
      final share = _Share(ReminderHandOffPath.sharedToApp,
          app: ReminderTargetApp.instagram);
      await _open(tester,
          api: _Api([
            PostReminder(
              platform: 'INSTAGRAM_PERSONAL',
              caption: 'แคปชั่น',
              state: ReminderState.due,
              videoDownloadUrl: Uri.parse('https://media.example.test/ig.mp4'),
            ),
          ]),
          share: share);
      expect(find.text('Instagram ส่วนตัว'), findsWidgets);
      await _tap(tester, _key('reminder-finish-hand-off-INSTAGRAM_PERSONAL'));
      expect(share.handOffs.single.target, ReminderTarget.instagram);
    });

    for (final locale in const [Locale('th'), Locale('en')]) {
      testWidgets(
          'a missing Instagram app says so and offers to send again '
          '(${locale.languageCode})', (tester) async {
        final share = _Share(ReminderHandOffPath.systemChooser,
            targetInstalled: false);
        await _open(tester, api: _Api([_due]), share: share, locale: locale);
        await _tap(tester, _key('reminder-finish-hand-off-INSTAGRAM_REELS'));
        final next =
            _key('reminder-finish-next-systemChooser-INSTAGRAM_REELS');
        final thai = locale.languageCode == 'th';
        expect(
            find.descendant(
                of: next,
                matching: _textContaining(thai
                    ? 'ไม่พบแอป Instagram ในเครื่องนี้ ติดตั้ง Instagram แล้วลองอีกครั้ง หรือส่งคลิปไปแอปอื่น'
                    : "Instagram isn't on this phone. Install Instagram and try again, or send the clip to another app."),
                matchRoot: true),
            findsOneWidget);
        expect(
            find.descendant(
                of: next,
                matching: _textContaining(
                    thai ? 'แคปชั่นคัดลอกไว้แล้ว' : 'The caption is copied.'),
                matchRoot: true),
            findsOneWidget);
        expect(
            _textContaining(thai
                ? 'เลือก Instagram จากรายการแอป'
                : 'Choose Instagram from the list of apps.'),
            findsNothing);
        expect(_textContaining(thai ? 'ส่งคลิปอีกครั้ง' : 'Send the clip again'),
            findsOneWidget);
        expect(
            _textContaining(
                thai ? 'เปิด Instagram อีกครั้ง' : 'Open Instagram again'),
            findsNothing);
        expect(share.handOffs, hasLength(1));
      });
    }

    testWidgets('shows progress while the clip downloads', (tester) async {
      final downloader = _Downloader()..gate = Completer<void>();
      await _open(tester, api: _Api([_due]), downloader: downloader);
      await tester.tap(_key('reminder-finish-hand-off-INSTAGRAM_REELS'));
      await tester.pump();
      expect(
          _key('reminder-finish-progress-INSTAGRAM_REELS'), findsOneWidget);
      expect(find.text('กำลังเตรียมคลิป 40%'), findsOneWidget);
      downloader.gate!.complete();
      await tester.pumpAndSettle();
      expect(_key('reminder-finish-progress-INSTAGRAM_REELS'), findsNothing);
    });

    testWidgets('a failed download offers to try again', (tester) async {
      final api = _Api([_due]);
      final share = _Share(ReminderHandOffPath.sharedToApp);
      final downloader = _Downloader()
        ..error = const ReminderClipDownloadException();
      await _open(tester, api: api, share: share, downloader: downloader);
      await _tap(tester, _key('reminder-finish-hand-off-INSTAGRAM_REELS'));
      expect(_key('reminder-finish-download-failed-INSTAGRAM_REELS'),
          findsOneWidget);
      expect(find.text('ลองอีกครั้ง'), findsOneWidget);
      expect(share.handOffs, isEmpty);
      expect(api.loads, 1);
    });

    testWidgets('a download that filled the phone says to free space',
        (tester) async {
      final downloader = _Downloader()
        ..error = const ReminderClipDownloadException(storageFull: true);
      await _open(tester, api: _Api([_due]), downloader: downloader);
      await _tap(tester, _key('reminder-finish-hand-off-INSTAGRAM_REELS'));
      expect(_textContaining('พื้นที่ในมือถือไม่พอ'), findsOneWidget);
      expect(_textContaining('ตรวจอินเทอร์เน็ต'), findsNothing);

      // The next failure is a connection again.
      downloader.error = const ReminderClipDownloadException();
      await _tap(tester, find.text('ลองอีกครั้ง'));
      expect(_textContaining('พื้นที่ในมือถือไม่พอ'), findsNothing);
      expect(_textContaining('ตรวจอินเทอร์เน็ต'), findsOneWidget);
    });

    testWidgets('a refused copy says so', (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          throw PlatformException(code: 'refused');
        }
        return null;
      });
      await _open(tester, api: _Api([_due]));
      await _tap(tester, _key('reminder-finish-copy-INSTAGRAM_REELS'));
      expect(find.text('คัดลอกไม่สำเร็จ ลองอีกครั้ง'), findsOneWidget);
      expect(
          tester
              .widget<PostDeeCopyLabel>(find.descendant(
                  of: _key('reminder-finish-copy-INSTAGRAM_REELS'),
                  matching: find.byType(PostDeeCopyLabel)))
              .copied,
          isFalse);
    });

    testWidgets('an expired link reads the reminders again', (tester) async {
      final api = _Api([_due]);
      final downloader = _Downloader()
        ..error = const ReminderClipDownloadException(expired: true);
      await _open(tester, api: api, downloader: downloader);
      await _tap(tester, _key('reminder-finish-hand-off-INSTAGRAM_REELS'));
      expect(api.loads, 2);
    });

    testWidgets('without a kept clip only the caption is offered',
        (tester) async {
      await _open(tester, api: _Api([_row(ReminderState.due)]));
      expect(_key('reminder-finish-no-clip-INSTAGRAM_REELS'), findsOneWidget);
      expect(_key('reminder-finish-hand-off-INSTAGRAM_REELS'), findsNothing);
      expect(_key('reminder-finish-copy-INSTAGRAM_REELS'), findsOneWidget);
      expect(_key('reminder-finish-posted-INSTAGRAM_REELS'), findsOneWidget);
    });
  });

  group('answers', () {
    testWidgets(
        '"I posted it" is saved and the clip stays for the app still '
        'uploading it',
        (tester) async {
      final api = _Api([_due]);
      final downloader = _Downloader();
      await _open(tester, api: api, downloader: downloader);
      await _tap(tester, _key('reminder-finish-hand-off-INSTAGRAM_REELS'));
      await _tap(tester, _key('reminder-finish-posted-INSTAGRAM_REELS'));

      expect(api.answers, [('INSTAGRAM_REELS', ReminderResult.posted)]);
      expect(_key('reminder-finish-state-POSTED'), findsOneWidget);
      expect(_key('reminder-finish-posted'), findsOneWidget);
      expect(_key('reminder-finish-posted-INSTAGRAM_REELS'), findsNothing);
      // Instagram may still read the shared file; the 8-day cleanup of the
      // next download removes it.
      expect(downloader.deleted, isEmpty);
      expect(find.text('บันทึกแล้ว ว่าคุณโพสต์แล้ว'), findsOneWidget);
    });

    testWidgets('"I didn\'t post" asks first, and Back changes nothing',
        (tester) async {
      final api = _Api([_due]);
      await _open(tester, api: api);
      await _tap(tester, _key('reminder-finish-not-posted-INSTAGRAM_REELS'));
      expect(find.text('ยืนยันว่ายังไม่ได้โพสต์?'), findsOneWidget);
      await _tap(tester, _key('reminder-not-posted-cancel'));
      expect(api.answers, isEmpty);
      expect(_key('reminder-finish-state-DUE'), findsOneWidget);

      await _tap(tester, _key('reminder-finish-not-posted-INSTAGRAM_REELS'));
      await _tap(tester, _key('reminder-not-posted-confirm'));
      expect(api.answers, [('INSTAGRAM_REELS', ReminderResult.notPosted)]);
      expect(_key('reminder-finish-state-NOT_POSTED'), findsOneWidget);
      expect(_key('reminder-finish-not-posted'), findsOneWidget);
    });

    for (final (plan, credit) in const [
      ('PRO', false),
      ('BUSINESS', false),
      ('STARTER', true),
      ('BASIC', true),
      (null, true),
    ]) {
      testWidgets(
          '"I didn\'t post" on ${plan ?? 'an unknown plan'} '
          '${credit ? 'warns' : 'says nothing'} about the credit',
          (tester) async {
        final api = _Api([_due])..plan = plan;
        await _open(tester, api: api);
        await _tap(tester, _key('reminder-finish-not-posted-INSTAGRAM_REELS'));
        final message = _plain(tester
            .widget<Text>(_key('reminder-not-posted-message'))
            .data!);
        expect(message,
            startsWith('PostDee จะบันทึกว่าโพสต์นี้ไม่ได้ขึ้น Instagram'));
        expect(message.contains('เครดิต'), credit);
        // The plan is read once, when a due reminder is on screen.
        expect(api.planReads, 1);
      });
    }

    testWidgets('the English question leaves out the credit on Pro',
        (tester) async {
      final api = _Api([_due])..plan = 'PRO';
      await _open(tester, api: api, locale: const Locale('en'));
      await _tap(tester, _key('reminder-finish-not-posted-INSTAGRAM_REELS'));
      expect(
          _plain(tester
              .widget<Text>(_key('reminder-not-posted-message'))
              .data!),
          "PostDee will record that this post didn't go up on Instagram. "
          "You can't change this later.");
    });

    testWidgets('a reminder not yet due does not read the plan',
        (tester) async {
      final api = _Api([_row(ReminderState.waiting)]);
      await _open(tester, api: api);
      expect(api.planReads, 0);
    });

    testWidgets('an answer already given elsewhere reads the post again',
        (tester) async {
      final api = _Api([_due])
        ..answerError = const ApiException('finished',
            statusCode: 409, code: 'REMINDER_ALREADY_FINISHED');
      await _open(tester, api: api);
      api.rows = [_row(ReminderState.posted)];
      await _tap(tester, _key('reminder-finish-posted-INSTAGRAM_REELS'));
      expect(api.loads, 2);
      expect(_key('reminder-finish-state-POSTED'), findsOneWidget);
    });
  });

  group('states', () {
    testWidgets('waiting, posted, not posted, expired and not sent',
        (tester) async {
      await _open(tester,
          api: _Api([
            _row(ReminderState.waiting),
            _row(ReminderState.posted, platform: 'FACEBOOK_REELS'),
          ]),
          scheduledAt: DateTime.utc(2026, 12, 20, 3));
      expect(_key('reminder-finish-waiting'), findsOneWidget);
      expect(_textContaining('PostDee จะเตือนเวลา'), findsOneWidget);
      expect(_key('reminder-finish-posted'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);

      for (final (state, key) in [
        (ReminderState.notPosted, 'reminder-finish-not-posted'),
        (ReminderState.expired, 'reminder-finish-expired'),
        (ReminderState.notSent, 'reminder-finish-not-sent'),
      ]) {
        await _open(tester, api: _Api([_row(state)]));
        expect(_key(key), findsOneWidget, reason: state.name);
        expect(_key('reminder-finish-state-${state.apiValue}'), findsOneWidget);
        expect(_key('reminder-finish-posted-INSTAGRAM_REELS'), findsNothing);
      }
    });

    testWidgets(
        'opened just after a send, a waiting reminder is read again until '
        'it is due', (tester) async {
      final api = _Api([_row(ReminderState.waiting)]);
      await _open(tester, api: api, waitForDue: true);
      expect(_textContaining('PostDee กำลังเตรียมโพสต์ รอสักครู่'),
          findsOneWidget);
      expect(_key('reminder-finish-hand-off-INSTAGRAM_REELS'), findsNothing);
      expect(api.loads, 1);

      await tester.pump(reminderDueCheckInterval);
      await tester.pumpAndSettle();
      expect(api.loads, 2);
      expect(_key('reminder-finish-waiting'), findsOneWidget);

      api.rows = [_due];
      await tester.pump(reminderDueCheckInterval);
      await tester.pumpAndSettle();
      expect(api.loads, 3);
      expect(_key('reminder-finish-state-DUE'), findsOneWidget);
      expect(_key('reminder-finish-hand-off-INSTAGRAM_REELS'), findsOneWidget);

      // Due: nothing more is read.
      await tester.pump(reminderDueCheckInterval * 3);
      await tester.pumpAndSettle();
      expect(api.loads, 3);
    });

    testWidgets('the reads stop after their limit and say the reminder comes',
        (tester) async {
      final api = _Api([_row(ReminderState.waiting)]);
      await _open(tester, api: api, waitForDue: true);
      for (var i = 0; i < reminderDueCheckLimit; i++) {
        await tester.pump(reminderDueCheckInterval);
        await tester.pumpAndSettle();
      }
      expect(api.loads, 1 + reminderDueCheckLimit);
      expect(_textContaining('PostDee จะเตือนเมื่อถึงเวลาโพสต์'), findsOneWidget);
      await tester.pump(reminderDueCheckInterval * 3);
      await tester.pumpAndSettle();
      expect(api.loads, 1 + reminderDueCheckLimit);
    });

    testWidgets('opened any other way, a waiting reminder is read once',
        (tester) async {
      final api = _Api([_row(ReminderState.waiting)]);
      await _open(tester, api: api);
      await tester.pump(reminderDueCheckInterval * 3);
      await tester.pumpAndSettle();
      expect(api.loads, 1);
      expect(_textContaining('PostDee จะเตือนเมื่อถึงเวลาโพสต์'), findsOneWidget);
    });

    testWidgets('English copy while a just-sent reminder is getting ready',
        (tester) async {
      await _open(tester,
          api: _Api([_row(ReminderState.waiting)]),
          waitForDue: true,
          locale: const Locale('en'));
      expect(_textContaining('PostDee is getting your post ready. One moment.'),
          findsOneWidget);
    });

    testWidgets('a failed load offers to try again', (tester) async {
      final api = _Api([_due])..loadError = const ApiException('offline');
      await _open(tester, api: api);
      expect(_key('reminder-finish-unavailable'), findsOneWidget);
      api.loadError = null;
      await _tap(tester, find.text('ลองใหม่'));
      expect(_key('reminder-finish-card-INSTAGRAM_REELS'), findsOneWidget);
    });

    testWidgets('the website and iPhone answer without the hand-off',
        (tester) async {
      final api = _Api([_due]);
      await _open(tester,
          api: api, share: ReminderShareChannel(isWeb: true));
      expect(_key('reminder-finish-android-only'), findsOneWidget);
      expect(_key('reminder-finish-hand-off-INSTAGRAM_REELS'), findsNothing);
      expect(_key('reminder-finish-copy-INSTAGRAM_REELS'), findsOneWidget);
      await _tap(tester, _key('reminder-finish-posted-INSTAGRAM_REELS'));
      expect(api.answers.single.$2, ReminderResult.posted);
    });

    testWidgets('English copy', (tester) async {
      await _open(tester, api: _Api([_due]), locale: const Locale('en'));
      expect(find.text('Post your reminder'), findsOneWidget);
      expect(_textContaining('Copy caption and open Instagram'), findsOneWidget);
      expect(find.text('I posted it'), findsOneWidget);
    });
  });

  group('push routing', () {
    const owner = AuthSession(userId: 'owner', idToken: 'owner-token');

    test('a tapped reminder push opens the finish screen, not post details',
        () async {
      final store = PostDeeAuthSessionStore(initialSession: owner);
      final client = FakeFirebaseMessagingClient();
      final reminders = <String>[];
      final posts = <String>[];
      final gateway = FirebasePushMessagingGateway(
        client: client,
        center: PostDeeNotificationCenter(),
        sessionStore: store,
        onOpenPost: posts.add,
        onOpenReminder: reminders.add,
      );
      await gateway.start();
      client.opened.add(const PushNotificationMessage(
          title: 'ถึงเวลาโพสต์',
          body: 'แตะเพื่อโพสต์',
          postId: 'post-9',
          userId: 'owner',
          type: postReminderPushType));
      await Future<void>.delayed(Duration.zero);
      expect(reminders, ['post-9']);
      expect(posts, isEmpty);

      // A delivery result still opens the post.
      client.opened.add(const PushNotificationMessage(
          title: 'โพสต์แล้ว',
          body: 'done',
          postId: 'post-10',
          userId: 'owner',
          type: 'publish_result'));
      await Future<void>.delayed(Duration.zero);
      expect(posts, ['post-10']);
      await gateway.dispose();
    });

    test('a reminder push that arrives in the app shows the banner',
        () async {
      final store = PostDeeAuthSessionStore(initialSession: owner);
      final client = FakeFirebaseMessagingClient();
      final banners = <PushNotificationMessage>[];
      final gateway = FirebasePushMessagingGateway(
        client: client,
        center: PostDeeNotificationCenter(),
        sessionStore: store,
        onForegroundPostResult: banners.add,
      );
      await gateway.start();
      client.foreground.add(const PushNotificationMessage(
          title: 'ถึงเวลาโพสต์',
          body: 'แตะเพื่อโพสต์',
          postId: 'post-9',
          userId: 'owner',
          type: postReminderPushType));
      await Future<void>.delayed(Duration.zero);
      expect(banners.single.type, postReminderPushType);
      await gateway.dispose();
    });

    testWidgets('a reminder in the notifications list opens the finish screen',
        (tester) async {
      final center = PostDeeNotificationCenter()
        ..add(PostDeeNotification(
            title: 'ถึงเวลาโพสต์ลง Instagram',
            body: 'แตะเพื่อโพสต์',
            receivedAt: DateTime.now(),
            postId: 'post-9',
            type: postReminderPushType));
      final reminders = <String>[];
      final posts = <String>[];
      await tester.pumpWidget(MaterialApp(
          home: NotificationsScreen(
              center: center,
              onOpenPost: posts.add,
              onOpenReminder: reminders.add)));
      await tester.tap(find.text('ถึงเวลาโพสต์ลง Instagram'));
      await tester.pump();
      expect(reminders, ['post-9']);
      expect(posts, isEmpty);
    });
  });
}
