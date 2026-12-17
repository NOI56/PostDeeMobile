import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/posts/post_caption_edit_screen.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/uploader/reminder_post_texts_card.dart';

import 'post_caption_edit_screen_test.dart'
    show CaptionTestClient, captionTestApp, captionTestNow, captionTestPost;

// First comment and note to self on the caption editor of a scheduled
// reminder post (2026-12-18): prefilled from the first reminder platform's
// settings, limited by String.length (the composer's card), and sent in PATCH /posts/:id/caption
// only when changed (an emptied one as null).

Finder _key(String value) => find.byKey(ValueKey(value));

const _comment = 'ราคา 199 บาท ทักแชทได้เลย';
const _note = 'ใช้เพลงฮิต ใส่ข้อความบนคลิป';

PostSummaryResult _reminderPost({
  List<String> platforms = const ['TIKTOK', 'INSTAGRAM_PERSONAL'],
  Map<String, Object?>? settings,
}) =>
    captionTestPost(
        platforms: platforms,
        settings: settings ??
            const {
              'INSTAGRAM_PERSONAL': {'firstComment': _comment, 'note': _note},
            });

Future<CaptionTestClient> _open(WidgetTester tester, PostSummaryResult post,
    {String language = 'th'}) async {
  tester.view.physicalSize = const Size(420, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final client = CaptionTestClient(post);
  await tester.pumpWidget(captionTestApp(
      PostCaptionEditScreen(
          post: post, apiClient: client, now: () => captionTestNow),
      language: language));
  await tester.pumpAndSettle();
  return client;
}

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(_key('post-caption-save'));
  await tester.tap(_key('post-caption-save'));
  await tester.pumpAndSettle();
}

/// Text as the eye reads it: the line-break helpers add invisible joiners.
Finder _shown(String value) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        (widget.data ?? widget.textSpan?.toPlainText() ?? '')
            .replaceAll(postDeeWordJoiner, '')
            .contains(value),
    description: 'text showing "$value"');

String _fieldText(WidgetTester tester, String key) =>
    tester.widget<TextField>(_key(key)).controller!.text;

void main() {
  group('ReminderPostTexts', () {
    test('reads the first reminder platform of a post', () {
      final texts = ReminderPostTexts.of(_reminderPost(platforms: [
        'TIKTOK',
        'FACEBOOK_GROUP',
        'INSTAGRAM_PERSONAL'
      ], settings: {
        'TIKTOK': {'firstComment': 'never'},
        'FACEBOOK_GROUP': {'firstComment': _comment, 'note': _note},
        'INSTAGRAM_PERSONAL': {'firstComment': 'second'},
      }))!;
      expect(texts.firstComment, _comment);
      expect(texts.note, _note);

      final empty = ReminderPostTexts.of(
          _reminderPost(platforms: ['FACEBOOK_PROFILE'], settings: {}))!;
      expect(empty.firstComment, '');
      expect(empty.note, '');
      expect(ReminderPostTexts.of(captionTestPost()), isNull);
    });

    test('sends only what changed, trimmed, and an emptied text as null', () {
      const saved = ReminderPostTexts(firstComment: _comment, note: _note);
      expect(saved.changesFrom(saved), isEmpty);
      expect(
          const ReminderPostTexts(firstComment: ' $_comment \n', note: _note)
              .changesFrom(saved),
          isEmpty);
      expect(
          const ReminderPostTexts(firstComment: ' ใหม่ ', note: _note)
              .changesFrom(saved),
          {'firstComment': 'ใหม่'});
      expect(
          const ReminderPostTexts(firstComment: _comment, note: '  ')
              .changesFrom(saved),
          {'note': null});
      expect(
          const ReminderPostTexts(firstComment: 'a', note: 'b')
              .changesFrom(const ReminderPostTexts()),
          {'firstComment': 'a', 'note': 'b'});
    });
  });

  group('caption editor', () {
    testWidgets('a reminder post shows both fields filled from its settings',
        (tester) async {
      await _open(tester, _reminderPost());
      expect(find.text('สำหรับช่องทางแจ้งเตือน'), findsOneWidget);
      expect(find.text('คอมเมนต์แรก'), findsOneWidget);
      expect(find.text('โน้ตถึงตัวเอง'), findsOneWidget);
      expect(_shown('โน้ตนี้เห็นแค่คุณ ไม่ถูกโพสต์ออกไป'), findsOneWidget);
      expect(_fieldText(tester, 'post-caption-first-comment'), _comment);
      expect(_fieldText(tester, 'post-caption-note'), _note);
      expect(find.text('${_comment.length}/2200'), findsOneWidget);
      expect(find.text('${_note.length}/1000'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('empty fields show their hints', (tester) async {
      await _open(tester,
          _reminderPost(platforms: ['FACEBOOK_PROFILE'], settings: const {}));
      expect(_fieldText(tester, 'post-caption-first-comment'), '');
      expect(_shown('ไม่บังคับ เช่น ราคา ช่องทางติดต่อ หรือลิงก์ร้าน'),
          findsOneWidget);
      expect(_shown('ไม่บังคับ เช่น จะใช้เพลงไหน หรือใส่ข้อความอะไรบนคลิป'),
          findsOneWidget);
    });

    testWidgets('a post without a reminder channel has neither field',
        (tester) async {
      final client =
          await _open(tester, captionTestPost(platforms: ['TIKTOK']));
      expect(find.byType(ReminderPostTextsCard), findsNothing);
      expect(_key('post-caption-first-comment'), findsNothing);
      expect(find.text('สำหรับช่องทางแจ้งเตือน'), findsNothing);
      await tester.enterText(_key('post-caption-shared'), 'แคปชั่นใหม่');
      await _save(tester);
      expect(client.writes, 1);
      expect(client.sentReminderTexts, isEmpty);
    });

    testWidgets('a caption-only edit sends no reminder texts', (tester) async {
      final client = await _open(tester, _reminderPost());
      await tester.enterText(_key('post-caption-shared'), 'แคปชั่นใหม่');
      await _save(tester);
      expect(client.writes, 1);
      expect(client.sentCaption, 'แคปชั่นใหม่');
      expect(client.sentReminderTexts, isEmpty);
    });

    testWidgets('a changed comment and an emptied note are sent',
        (tester) async {
      final client = await _open(tester, _reminderPost());
      await tester.enterText(
          _key('post-caption-first-comment'), '  คอมเมนต์ใหม่ ');
      await tester.enterText(_key('post-caption-note'), '   ');
      await tester.pump();
      await _save(tester);
      expect(client.writes, 1);
      expect(client.sentReminderTexts,
          {'firstComment': 'คอมเมนต์ใหม่', 'note': null});
    });

    testWidgets('editing only the note makes the screen ask before leaving',
        (tester) async {
      final client = CaptionTestClient(_reminderPost());
      await tester.pumpWidget(captionTestApp(Builder(
          builder: (context) => Scaffold(
              body: TextButton(
                  child: const Text('open editor'),
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<PostSummaryResult>(
                          builder: (_) => PostCaptionEditScreen(
                              post: client.latest!,
                              apiClient: client,
                              now: () => captionTestNow))))))));
      await tester.tap(find.text('open editor'));
      await tester.pumpAndSettle();
      await tester.enterText(_key('post-caption-note'), 'โน้ตใหม่');
      await tester.pump();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('ทิ้งการแก้ไข?'), findsOneWidget);
    });

    testWidgets('Thai text stops at 1,000 code units in the note',
        (tester) async {
      await _open(tester,
          _reminderPost(platforms: ['INSTAGRAM_PERSONAL'], settings: const {}));
      // 'กี่' is three code units but one letter on screen.
      await tester.enterText(_key('post-caption-note'), 'กี่' * 400);
      await tester.pump();
      expect(_fieldText(tester, 'post-caption-note').length,
          lessThanOrEqualTo(1000));
      expect(find.text('1000/1000'), findsOneWidget);
    });

    testWidgets('a narrow dark screen with large text does not overflow',
        (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = CaptionTestClient(_reminderPost(settings: const {}));
      await tester.pumpWidget(captionTestApp(
          PostCaptionEditScreen(
              post: client.latest!,
              apiClient: client,
              now: () => captionTestNow),
          dark: true,
          textScale: 1.6));
      await tester.pumpAndSettle();
      await tester.ensureVisible(_key('post-caption-note'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('English copy', (tester) async {
      await _open(tester, _reminderPost(), language: 'en');
      expect(find.text('For reminder channels'), findsOneWidget);
      expect(find.text('First comment'), findsOneWidget);
      expect(find.text('Note to self'), findsOneWidget);
      expect(_shown('Only you see this note. It is never posted.'),
          findsOneWidget);
    });

    testWidgets('the post detail opens the editor for a reminder post',
        (tester) async {
      final client = CaptionTestClient(captionTestPost(
          platforms: ['INSTAGRAM_PERSONAL'],
          scheduledAt: DateTime.now().add(const Duration(hours: 2)),
          settings: const {
            'INSTAGRAM_PERSONAL': {'note': _note},
          }));
      await tester.pumpWidget(captionTestApp(PostDetailScreen(
          post: client.latest!, apiClient: client, refreshOnOpen: false)));
      await tester.pumpAndSettle();
      await tester.tap(_key('post-detail-edit-caption'));
      await tester.pumpAndSettle();
      expect(_fieldText(tester, 'post-caption-note'), _note);
    });
  });
}
