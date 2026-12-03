import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/support/support_chat_screen.dart';

// The chat tells the member the team will notify them of its reply, so a
// delivered message (or a request for the team) is when the app asks for
// notification permission. These tests cover when the screen asks; the shell
// tests cover that the ask goes through the app's one push gateway.

class _FakeChat {
  final messages = <SupportMessageResult>[];
  var failSends = 0;
  var botAvailable = false;
  var _minute = 0;

  SupportMessageResult message(String sender, String body, {String? id}) {
    final result = SupportMessageResult(
      id: id ?? 'server-${messages.length}',
      sender: sender,
      body: body,
      createdAt: DateTime(2026, 12, 3, 14, _minute++),
    );
    messages.add(result);
    return result;
  }

  Future<SupportChatResult> load({String? after}) async {
    final start = after == null ? 0 : int.parse(after);
    return SupportChatResult(
      messages: messages.sublist(start),
      cursor: '${messages.length}',
      threadStatus: messages.isEmpty ? null : 'WAITING_TEAM',
      botAvailable: botAvailable,
      botEnabled: true,
      teamRequested: false,
    );
  }

  Future<void> requestTeam() async {}

  Future<SupportMessageResult> send(
      {required String id, required String body}) async {
    if (failSends > 0) {
      failSends--;
      throw const ApiException('offline', statusCode: 503);
    }
    final existing = messages.where((m) => m.id == id);
    return existing.isNotEmpty
        ? existing.first
        : message('MEMBER', body, id: id);
  }
}

Widget _app(_FakeChat chat, Future<void> Function()? requestNotifications) {
  var next = 0;
  return MaterialApp(
    theme: AppTheme.light,
    locale: const Locale('en'),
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
      requestTeam: chat.requestTeam,
      loadServiceStatus: () async => const [],
      newMessageId: () => 'client-${next++}',
      now: () => DateTime(2026, 12, 3, 15),
      requestReplyNotifications: requestNotifications,
    ),
  );
}

Future<void> _send(WidgetTester tester, String text) async {
  await tester.enterText(
      find.byKey(const ValueKey('support-chat-input')), text);
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('support-chat-send')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('asks once per visit, after the first delivered message',
      (tester) async {
    final chat = _FakeChat();
    var asks = 0;
    await tester.pumpWidget(_app(chat, () async => asks++));
    await tester.pumpAndSettle();
    expect(asks, 0, reason: 'opening the chat asks for nothing');

    await _send(tester, 'My TikTok post is stuck');
    expect(asks, 1);
    await _send(tester, 'It has been an hour');
    expect(asks, 1, reason: 'the system prompt is not repeated per message');
    expect(chat.messages, hasLength(2));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a failed send does not ask; its successful retry does',
      (tester) async {
    final chat = _FakeChat()..failSends = 1;
    var asks = 0;
    await tester.pumpWidget(_app(chat, () async => asks++));
    await tester.pumpAndSettle();

    await _send(tester, 'Help with my plan');
    expect(find.byKey(const ValueKey('support-chat-send-error')),
        findsOneWidget);
    expect(asks, 0);

    await tester.tap(find.text('Help with my plan'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('support-chat-send-error')), findsNothing);
    expect(asks, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('asking the AI helper to bring in the team asks too',
      (tester) async {
    final chat = _FakeChat()
      ..botAvailable = true
      ..message('MEMBER', 'My post failed')
      ..message('BOT', 'TikTok is slow right now');
    var asks = 0;
    await tester.pumpWidget(_app(chat, () async => asks++));
    await tester.pumpAndSettle();
    expect(asks, 0);

    await tester.tap(find.byKey(const ValueKey('support-chat-handoff')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('support-chat-handed-off')),
        findsOneWidget);
    expect(asks, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a failing permission request never disturbs the chat',
      (tester) async {
    for (final failure in <Future<void> Function()>[
      () async => throw StateError('push unavailable'),
      () => throw StateError('thrown before any future'),
    ]) {
      final chat = _FakeChat();
      var asks = 0;
      await tester.pumpWidget(_app(chat, () {
        asks++;
        return failure();
      }));
      await tester.pumpAndSettle();

      await _send(tester, 'Hello team');
      expect(asks, 1);
      expect(tester.takeException(), isNull);
      expect(find.text('Hello team'), findsOneWidget);
      expect(find.byKey(const ValueKey('support-chat-send-error')),
          findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
