import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/support/support_chat_media.dart';
import 'package:postdee_mobile/features/support/support_chat_screen.dart';
import 'package:postdee_mobile/features/support/support_picture.dart';

final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

class _MediaChat {
  final messages = <SupportMessageResult>[];
  final stickers = <(String, String)>[];
  final pictureIds = <String>[];
  final pictureLoads = <String>[];
  var typing = 0;
  var teamTyping = false;
  var failPictures = 0;
  Object pictureError = const ApiException('offline', statusCode: 503);
  Object? pickError;
  SupportPicture? picked = SupportPicture(_png, 'image/png');
  var _second = 0;

  SupportMessageResult add(SupportMessageResult message) {
    messages.add(message);
    return message;
  }

  DateTime get _at => DateTime(2026, 12, 3, 10, 0, _second++);

  Future<SupportChatResult> load({String? after}) async {
    final start = after == null ? 0 : int.parse(after);
    return SupportChatResult(
        messages: messages.sublist(start), cursor: '${messages.length}', teamTyping: teamTyping);
  }

  Future<SupportMessageResult> send({required String id, required String body}) async =>
      add(SupportMessageResult(id: id, sender: 'MEMBER', body: body, createdAt: _at));

  Future<SupportMessageResult> sendSticker({required String id, required String sticker}) async {
    stickers.add((id, sticker));
    return add(SupportMessageResult(
        id: id, sender: 'MEMBER', body: '', createdAt: _at, kind: 'STICKER', stickerId: sticker));
  }

  Future<SupportMessageResult> sendImage(
      {required String id, required Uint8List bytes, required String contentType}) async {
    pictureIds.add(id);
    if (failPictures > 0) {
      failPictures--;
      throw pictureError;
    }
    return add(SupportMessageResult(id: id, sender: 'MEMBER', body: '', createdAt: _at, kind: 'IMAGE',
        image: SupportImageResult(id: 'picture-$id', width: 1, height: 1)));
  }

  Future<Uint8List> loadImage(String id) async {
    pictureLoads.add(id);
    if (id == 'gone') throw const ApiException('expired', statusCode: 410, code: 'SUPPORT_IMAGE_EXPIRED');
    return _png;
  }

  Future<SupportPicture?> pick() async {
    if (pickError != null) throw pickError!;
    return picked;
  }
}

Widget _app(_MediaChat chat, {Locale locale = const Locale('th')}) {
  var next = 0;
  return MaterialApp(
    theme: AppTheme.light,
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: SupportChatScreen(
      loadChat: chat.load,
      sendMessage: chat.send,
      sendSticker: chat.sendSticker,
      sendImage: chat.sendImage,
      loadImage: chat.loadImage,
      sendTyping: () async => chat.typing++,
      pickPicture: chat.pick,
      requestTeam: () async {},
      loadServiceStatus: () async => const [],
      pollInterval: const Duration(seconds: 1),
      newMessageId: () => 'client-${next++}',
      now: () => DateTime(2026, 12, 3, 10, 5),
    ),
  );
}

void main() {
  testWidgets('sends a chosen sticker and shows it without a bubble', (tester) async {
    final chat = _MediaChat();
    await tester.pumpWidget(_app(chat));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('support-chat-sticker')));
    await tester.pumpAndSettle();
    expect(find.text('เลือกสติกเกอร์'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('support-sticker-thanks')));
    await tester.pumpAndSettle();
    expect(chat.stickers, [('client-0', 'thanks')]);
    expect(find.bySemanticsLabel('ขอบคุณ'), findsOneWidget);
    expect(find.byKey(const ValueKey('support-sticker-grid')), findsNothing);
  });

  testWidgets('sends a picture and retries it with the same id', (tester) async {
    final chat = _MediaChat()..failPictures = 1;
    await tester.pumpWidget(_app(chat));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('support-chat-picture')));
    await tester.pumpAndSettle();
    expect(chat.pictureIds, ['client-0']);
    expect(find.text('ส่งไม่สำเร็จ · แตะเพื่อส่งอีกครั้ง'), findsOneWidget);
    await tester.tap(find.text('ส่งไม่สำเร็จ · แตะเพื่อส่งอีกครั้ง'));
    await tester.pumpAndSettle();
    expect(chat.pictureIds, ['client-0', 'client-0']);
    expect(find.text('ส่งไม่สำเร็จ · แตะเพื่อส่งอีกครั้ง'), findsNothing);
    expect(chat.pictureLoads, ['picture-client-0']);
  });

  for (final (code, thai, english) in [
    ('SUPPORT_IMAGE_LIMIT', 'วันนี้ส่งรูปครบจำนวนแล้ว ลองส่งใหม่ภายหลัง',
        "You have reached today's picture limit. Try again later."),
    ('SUPPORT_IMAGES_UNAVAILABLE', 'ตอนนี้ยังส่งรูปไม่ได้ กรุณาลองใหม่ภายหลัง',
        'Pictures cannot be sent right now. Please try again later.'),
  ]) {
    testWidgets('explains $code', (tester) async {
      final chat = _MediaChat()
        ..failPictures = 1
        ..pictureError = ApiException('x', statusCode: 429, code: code);
      await tester.pumpWidget(_app(chat));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('support-chat-picture')));
      await tester.pumpAndSettle();
      expect(find.text(thai), findsOneWidget);
      await tester.pumpWidget(_app(_MediaChat()
        ..failPictures = 1
        ..pictureError = ApiException('x', statusCode: 429, code: code), locale: const Locale('en')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('support-chat-picture')));
      await tester.pumpAndSettle();
      expect(find.text(english), findsOneWidget);
    });
  }

  testWidgets('explains a picture that cannot be shrunk or opened', (tester) async {
    final chat = _MediaChat()..pickError = const SupportPictureException(SupportPictureProblem.tooDetailed);
    await tester.pumpWidget(_app(chat));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('support-chat-picture')));
    await tester.pumpAndSettle();
    expect(find.text('รูปนี้ใหญ่เกินไป กรุณาเลือกรูปอื่น'), findsOneWidget);
    chat.pickError = StateError('picker crashed');
    await tester.tap(find.byKey(const ValueKey('support-chat-picture')));
    await tester.pumpAndSettle();
    expect(find.text('เปิดรูปภาพไม่สำเร็จ กรุณาลองใหม่'), findsOneWidget);
    expect(chat.pictureIds, isEmpty);
  });

  testWidgets('loads each picture once and shows expired pictures as a note', (tester) async {
    final chat = _MediaChat()
      ..add(SupportMessageResult(id: 'a', sender: 'MEMBER', body: '', createdAt: DateTime(2026, 12, 3, 9),
          kind: 'IMAGE', image: const SupportImageResult(id: 'p1', width: 1200, height: 1600)))
      ..add(SupportMessageResult(id: 'b', sender: 'MEMBER', body: '', createdAt: DateTime(2026, 12, 3, 9, 1),
          kind: 'IMAGE', image: const SupportImageResult(id: 'p2', width: 10, height: 10, expired: true)))
      ..add(SupportMessageResult(id: 'c', sender: 'MEMBER', body: '', createdAt: DateTime(2026, 12, 3, 9, 2),
          kind: 'IMAGE', image: const SupportImageResult(id: 'gone', width: 10, height: 10)));
    await tester.pumpWidget(_app(chat));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(chat.pictureLoads, ['p1', 'gone']);
    expect(find.text('รูปหมดอายุแล้ว'), findsNWidgets(2));
    expect(find.byKey(const ValueKey('support-picture')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('support-picture')));
    await tester.pumpAndSettle();
    expect(find.byType(SupportPictureViewer), findsOneWidget);
  });

  testWidgets('draws stickers and pictures, not the stand-in text the server sends older apps', (tester) async {
    // The server fills `body` with an emoji for app builds that draw only text.
    final chat = _MediaChat();
    for (final json in [
      {'id': 's', 'sender': 'MEMBER', 'body': '👋', 'kind': 'STICKER', 'sticker': 'hello',
          'createdAt': '2026-12-03T02:00:00.000Z'},
      {'id': 'i', 'sender': 'MEMBER', 'body': '📷', 'kind': 'IMAGE',
          'image': {'id': 'p1', 'width': 10, 'height': 10, 'expired': false},
          'createdAt': '2026-12-03T02:01:00.000Z'},
    ]) {
      chat.add(SupportMessageResult.tryParse(json)!);
    }
    expect(chat.messages.map((message) => message.kind), ['STICKER', 'IMAGE']);
    await tester.pumpWidget(_app(chat));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.byType(SupportStickerImage), findsOneWidget);
    expect(find.byKey(const ValueKey('support-picture')), findsOneWidget);
    expect(find.text('👋'), findsNothing);
    expect(find.text('📷'), findsNothing);
  });

  testWidgets('shows the team typing while the chat says so', (tester) async {
    final chat = _MediaChat()..teamTyping = true;
    await tester.pumpWidget(_app(chat));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('support-team-typing')), findsOneWidget);
    chat.teamTyping = false;
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('support-team-typing')), findsNothing);
  });

  testWidgets('tells the team the member is typing, not on every key', (tester) async {
    final chat = _MediaChat();
    await tester.pumpWidget(_app(chat));
    await tester.pumpAndSettle();
    final input = find.byKey(const ValueKey('support-chat-input'));
    await tester.enterText(input, 'ส');
    await tester.enterText(input, 'สว');
    await tester.enterText(input, 'สวั');
    await tester.pump();
    expect(chat.typing, 1);
  });

  test('the typing signal waits between sends and starts over after a message', () {
    var now = DateTime(2026, 12, 3, 10);
    var sent = 0;
    final signal = SupportTypingSignal(() async => sent++, now: () => now);
    signal.textChanged('a');
    signal.textChanged('ab');
    expect(sent, 1);
    now = now.add(const Duration(seconds: 4));
    signal.textChanged('ab');
    expect(sent, 1, reason: 'the same text is not typing');
    signal.textChanged('abc');
    expect(sent, 2);
    signal.textChanged('');
    signal.messageSent();
    signal.textChanged('x');
    expect(sent, 3);
  });
}
