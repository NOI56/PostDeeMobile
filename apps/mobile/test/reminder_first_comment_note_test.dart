import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/reminders/reminder_clip_downloader.dart';
import 'package:postdee_mobile/features/reminders/reminder_finish_screen.dart';
import 'package:postdee_mobile/features/reminders/reminder_finish_texts.dart';
import 'package:postdee_mobile/features/reminders/reminder_share_channel.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';

// First comment and note to self (reminder channels, 2026-12-18): the
// reminder view carries both; the finish screen shows the note (once when
// every channel shares it) and offers to copy the first comment after the
// hand-off step. The note never reaches the clipboard or the caption.

Finder _key(String value) => find.byKey(ValueKey(value));

String _plain(String text) =>
    text.replaceAll(postDeeWordJoiner, '').replaceAll(' ', ' ');

Finder _textContaining(String value) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        _plain(widget.data ?? widget.textSpan?.toPlainText() ?? '')
            .contains(value),
    description: 'text containing "$value"');

const _comment = 'ราคา 199 บาท ทักแชทได้เลย\nline.me/ร้านของฉัน 😀';
const _note = 'ใช้เพลงฮิต ใส่ข้อความ "ลด 50%" บนคลิป';

PostReminder _reminder({
  String platform = 'INSTAGRAM_PERSONAL',
  ReminderState state = ReminderState.due,
  String? firstComment,
  String? note,
}) =>
    PostReminder(
      platform: platform,
      caption: 'แคปชั่นของ $platform',
      state: state,
      videoDownloadUrl: Uri.parse('https://media.example.test/$platform.mp4'),
      confirmedAt:
          state == ReminderState.posted ? DateTime.utc(2026, 12, 16, 10) : null,
      firstComment: firstComment,
      note: note,
    );

class _Api extends PostDeeApiClient {
  _Api(this.rows);

  final List<PostReminder> rows;

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      const SubscriptionStatusResult(
          userId: 'owner-a',
          plan: 'STARTER',
          status: 'ACTIVE',
          canSchedule: true,
          canUseAiCaptions: true,
          canUseAnalytics: false);

  @override
  Future<PostReminders> loadPostReminders(String postId) async =>
      PostReminders(postId: postId, postStatus: 'QUEUED', reminders: rows);

  @override
  Future<ReminderResultAnswer> sendReminderResult(
          String postId, String platform, ReminderResult result) async =>
      ReminderResultAnswer(
          postId: postId,
          postStatus: 'PUBLISHED',
          // The answer's row leaves the texts out.
          reminder: PostReminder(
              platform: platform,
              caption: '',
              state: ReminderState.posted,
              confirmedAt: DateTime.utc(2026, 12, 16, 11)));
}

class _Share extends ReminderShareChannel {
  _Share() : super(isWeb: false, isAndroid: () => true);

  final captions = <String>[];

  @override
  Future<ReminderHandOff> handOff({
    required File clip,
    required String caption,
    required ReminderTarget target,
  }) async {
    captions.add(caption);
    return const ReminderHandOff(ReminderHandOffPath.sharedToApp,
        app: ReminderTargetApp.instagram, captionCopied: true);
  }
}

class _Downloader implements ReminderClipDownloader {
  @override
  Future<File> download(Uri url,
          {required String fileName, ReminderClipProgress? onProgress}) async =>
      File('reminder_clips/test/$fileName');

  @override
  Future<void> delete(File clip) async {}
}

Future<_Share> _open(WidgetTester tester, List<PostReminder> rows,
    {Locale locale = const Locale('th'),
    Size size = const Size(420, 2400),
    bool dark = false,
    double textScale = 1}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  final share = _Share();
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: dark ? AppTheme.dark : AppTheme.light,
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            disableAnimations: true, textScaler: TextScaler.linear(textScale)),
        child: child!),
    home: ReminderFinishScreen(
        key: UniqueKey(),
        postId: 'post-1',
        apiClient: _Api(rows),
        shareChannel: share,
        downloader: _Downloader()),
  ));
  await tester.pumpAndSettle();
  return share;
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  group('reminder view parsing', () {
    test('reads the first comment and note when the server sends them', () {
      final reminder = PostReminder.tryParse({
        'platform': 'INSTAGRAM_PERSONAL',
        'caption': 'cap',
        'state': 'DUE',
        'firstComment': _comment,
        'note': _note,
      })!;
      expect(reminder.firstComment, _comment);
      expect(reminder.note, _note);
    });

    test('an older server, blank or non-text values give none', () {
      for (final raw in <Map<String, Object?>>[
        {},
        {'firstComment': null, 'note': null},
        {'firstComment': '  \n ', 'note': ''},
        {
          'firstComment': 12,
          'note': ['x']
        },
      ]) {
        final reminder = PostReminder.tryParse({
          'platform': 'FACEBOOK_GROUP',
          'caption': 'cap',
          'state': 'WAITING',
          ...raw,
        })!;
        expect(reminder.firstComment, isNull, reason: '$raw');
        expect(reminder.note, isNull, reason: '$raw');
      }
    });

    test('PostReminders keeps each channel\'s texts', () {
      final reminders = PostReminders.fromJson({
        'postId': 'p',
        'postStatus': 'QUEUED',
        'reminders': [
          {
            'platform': 'INSTAGRAM_PERSONAL',
            'caption': 'a',
            'state': 'DUE',
            'note': _note,
          },
          {'platform': 'FACEBOOK_PROFILE', 'caption': 'b', 'state': 'DUE'},
        ],
      });
      expect(reminders.reminders.map((r) => r.note), [_note, null]);
    });
  });

  group('shared note', () {
    test('one note when every channel has the same, none otherwise', () {
      expect(sharedReminderNote(const []), isNull);
      expect(
          sharedReminderNote([
            _reminder(note: _note),
            _reminder(platform: 'FACEBOOK_GROUP', note: _note),
          ]),
          _note);
      expect(
          sharedReminderNote([
            _reminder(note: _note),
            _reminder(platform: 'FACEBOOK_GROUP'),
          ]),
          isNull);
      expect(
          sharedReminderNote([
            _reminder(note: _note),
            _reminder(platform: 'FACEBOOK_GROUP', note: 'อื่น'),
          ]),
          isNull);
      expect(sharedReminderNote([_reminder()]), isNull);
    });
  });

  group('finish screen', () {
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

    testWidgets('nothing new shows when a post has neither', (tester) async {
      await _open(tester, [
        _reminder(),
        _reminder(platform: 'FACEBOOK_PROFILE', state: ReminderState.posted),
      ]);
      expect(find.text('โน้ตที่คุณจดไว้'), findsNothing);
      expect(_key('reminder-finish-note'), findsNothing);
      expect(find.byType(ReminderNoteBox), findsNothing);
      expect(find.byType(ReminderFirstCommentBox), findsNothing);
      expect(find.text('คัดลอกคอมเมนต์แรก'), findsNothing);
    });

    testWidgets('a note every channel shares shows once above the channels',
        (tester) async {
      await _open(tester, [
        _reminder(note: _note),
        _reminder(platform: 'FACEBOOK_GROUP', note: _note),
      ]);
      expect(_key('reminder-finish-note'), findsOneWidget);
      expect(find.text('โน้ตที่คุณจดไว้'), findsOneWidget);
      expect(find.text(_note), findsOneWidget);
      expect(find.byType(ReminderNoteBox), findsOneWidget);
      // Above the first channel's card.
      expect(
          tester.getTopLeft(_key('reminder-finish-note')).dy,
          lessThan(tester
              .getTopLeft(_key('reminder-finish-card-INSTAGRAM_PERSONAL'))
              .dy));
      expect(
          find.descendant(
              of: _key('reminder-finish-card-INSTAGRAM_PERSONAL'),
              matching: find.text(_note)),
          findsNothing);
    });

    testWidgets('different notes show in each channel\'s card', (tester) async {
      await _open(tester, [
        _reminder(note: _note),
        _reminder(platform: 'FACEBOOK_GROUP', note: 'โพสต์ตอนเย็น'),
        _reminder(platform: 'FACEBOOK_PROFILE'),
      ]);
      expect(_key('reminder-finish-note'), findsNothing);
      expect(find.text('โน้ตที่คุณจดไว้'), findsNWidgets(2));
      expect(
          find.descendant(
              of: _key('reminder-finish-card-INSTAGRAM_PERSONAL'),
              matching: find.text(_note)),
          findsOneWidget);
      expect(
          find.descendant(
              of: _key('reminder-finish-card-FACEBOOK_GROUP'),
              matching: find.text('โพสต์ตอนเย็น')),
          findsOneWidget);
      expect(_key('reminder-finish-note-FACEBOOK_PROFILE'), findsNothing);
    });

    testWidgets(
        'the first comment comes after the hand-off step and copies exactly',
        (tester) async {
      final share =
          await _open(tester, [_reminder(firstComment: _comment, note: _note)]);
      const copy = 'reminder-finish-copy-comment-INSTAGRAM_PERSONAL';
      expect(
          _key('reminder-finish-comment-INSTAGRAM_PERSONAL'), findsOneWidget);
      expect(find.text(_comment), findsOneWidget);
      expect(_textContaining('โพสต์เสร็จแล้ว วางคอมเมนต์นี้ใต้โพสต์ของคุณ'),
          findsOneWidget);
      // After the hand-off button, before the posted question.
      final handOffY = tester
          .getTopLeft(_key('reminder-finish-hand-off-INSTAGRAM_PERSONAL'))
          .dy;
      final commentY = tester.getTopLeft(_key(copy)).dy;
      final questionY = tester
          .getTopLeft(_key('reminder-finish-posted-INSTAGRAM_PERSONAL'))
          .dy;
      expect(commentY, greaterThan(handOffY));
      expect(commentY, lessThan(questionY));

      await _tap(tester, _key(copy));
      expect(clipboard, [_comment]);
      expect(find.descendant(of: _key(copy), matching: find.text('คัดลอกแล้ว')),
          findsOneWidget);
      // The caption's own button did not turn to "copied".
      expect(
          find.descendant(
              of: _key('reminder-finish-copy-INSTAGRAM_PERSONAL'),
              matching: find.text('คัดลอกแคปชั่น')),
          findsOneWidget);
      await tester.pump(const Duration(seconds: 3));

      // The caption copy and the hand-off never carry the note or comment.
      await _tap(tester, _key('reminder-finish-copy-INSTAGRAM_PERSONAL'));
      await _tap(tester, _key('reminder-finish-hand-off-INSTAGRAM_PERSONAL'));
      expect(clipboard, [_comment, 'แคปชั่นของ INSTAGRAM_PERSONAL']);
      expect(share.captions, ['แคปชั่นของ INSTAGRAM_PERSONAL']);
      expect(clipboard.any((text) => text.contains(_note)), isFalse);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('the first comment stays after the member says posted',
        (tester) async {
      await _open(tester, [_reminder(firstComment: _comment, note: _note)]);
      await _tap(tester, _key('reminder-finish-posted-INSTAGRAM_PERSONAL'));
      expect(_key('reminder-finish-posted'), findsOneWidget);
      expect(_key('reminder-finish-copy-comment-INSTAGRAM_PERSONAL'),
          findsOneWidget);
      expect(find.text(_note), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a waiting reminder shows the note but no comment button',
        (tester) async {
      await _open(tester, [
        _reminder(
            state: ReminderState.waiting, firstComment: _comment, note: _note)
      ]);
      expect(find.text(_note), findsOneWidget);
      expect(_key('reminder-finish-copy-comment-INSTAGRAM_PERSONAL'),
          findsNothing);
    });

    testWidgets('a narrow dark screen with large text does not overflow',
        (tester) async {
      await _open(
          tester,
          [
            _reminder(firstComment: _comment * 4, note: _note),
            _reminder(platform: 'FACEBOOK_GROUP', note: 'โพสต์ตอนเย็น'),
          ],
          size: const Size(320, 3000),
          dark: true,
          textScale: 1.6);
      expect(tester.takeException(), isNull);
      expect(find.text('คัดลอกคอมเมนต์แรก'), findsOneWidget);
    });

    testWidgets('English copy', (tester) async {
      await _open(tester, [_reminder(firstComment: _comment, note: _note)],
          locale: const Locale('en'));
      expect(find.text('Your note'), findsOneWidget);
      expect(find.text('Copy first comment'), findsOneWidget);
      expect(
          _textContaining(
              'Once it is posted, paste this comment under your post.'),
          findsOneWidget);
    });
  });
}
