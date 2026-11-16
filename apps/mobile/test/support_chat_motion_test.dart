import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_motion.dart';
import 'package:postdee_mobile/features/support/support_chat_screen.dart';

// Motion round 2, item 6: the helper's typing dots and a new message fading
// and rising in once.
final _now = DateTime(2026, 11, 16, 10, 0, 30);

class _Chat {
  final messages = <SupportMessageResult>[];
  Object? sendError;
  Completer<SupportMessageResult>? sendGate;
  bool bot = false;

  SupportMessageResult message(String sender, String body,
      {String? id, DateTime? createdAt}) {
    final result = SupportMessageResult(
      id: id ?? 'server-${messages.length}',
      sender: sender,
      body: body,
      createdAt: createdAt ??
          _now
              .subtract(const Duration(minutes: 5))
              .add(Duration(seconds: messages.length)),
    );
    messages.add(result);
    return result;
  }

  Future<SupportChatResult> load({String? after}) async => SupportChatResult(
        messages: List.of(messages.skip(after == null ? 0 : int.parse(after))),
        cursor: '${messages.length}',
        botAvailable: bot,
      );

  Future<SupportMessageResult> send(
      {required String id, required String body}) async {
    if (sendError != null) throw sendError!;
    if (sendGate != null) return sendGate!.future;
    return message('MEMBER', body, id: id, createdAt: _now);
  }
}

Widget _app(_Chat chat,
    {Locale locale = const Locale('th'),
    Duration poll = const Duration(days: 1),
    bool reduceMotion = false}) {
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
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: child!,
    ),
    home: SupportChatScreen(
      loadChat: chat.load,
      sendMessage: chat.send,
      requestTeam: () async {},
      loadServiceStatus: () async => const [],
      pollInterval: poll,
      newMessageId: () => 'client-${next++}',
      now: () => _now,
    ),
  );
}

Finder _key(String value) => find.byKey(ValueKey(value));
Finder get _typing => _key('support-bot-typing');

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  expect(tester.takeException(), isNull);
  expect(tester.binding.hasScheduledFrame, isFalse);
}

/// The opacity and downward offset the entrance paints on a message row.
({double opacity, double dy}) _entrance(WidgetTester tester, String key) {
  final fade = tester.widget<PostDeeFade>(
      find.descendant(of: _key(key), matching: find.byType(PostDeeFade)).first);
  final transform = tester.widget<Transform>(
      find.descendant(of: _key(key), matching: find.byType(Transform)).first);
  return (
    opacity: fade.opacity,
    dy: transform.transform.getTranslation().y,
  );
}

List<double> _dotAlphas(WidgetTester tester) => [
      for (var i = 0; i < 3; i++)
        ((tester
                    .widget<DecoratedBox>(find
                        .descendant(
                            of: _key('support-bot-typing-dot-$i'),
                            matching: find.byType(DecoratedBox))
                        .first)
                    .decoration as BoxDecoration)
                .color!)
            .a,
    ];

Future<void> _sendText(WidgetTester tester, String body) async {
  await tester.enterText(_key('support-chat-input'), body);
  await tester.pump();
  await tester.tap(_key('support-chat-send'));
  await tester.pump();
}

/// The composer keeps focus after sending and its caret blinks, which
/// schedules frames of its own; drop focus before checking for frames.
Future<void> _settleCaret(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  // The field's own focus change animates briefly.
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  setUp(() => AppTheme.applyThemeMode(ThemeMode.light));

  group('typing indicator', () {
    _Chat waiting() => _Chat()
      ..bot = true
      ..message('MEMBER', 'โพสต์ไม่ขึ้น',
          createdAt: _now.subtract(const Duration(seconds: 10)));

    for (final (locale, label) in const [
      (Locale('th'), 'ผู้ช่วย AI กำลังพิมพ์…'),
      (Locale('en'), 'AI helper is typing…'),
    ]) {
      testWidgets('shows three dots with a ${locale.languageCode} label',
          (tester) async {
        final semantics = tester.ensureSemantics();
        await tester.pumpWidget(_app(waiting(), locale: locale));
        await tester.pump();
        await tester.pump();

        expect(_typing, findsOneWidget);
        expect(find.text(label), findsNothing);
        expect(find.bySemanticsLabel(label), findsOneWidget);
        for (var i = 0; i < 3; i++) {
          expect(_key('support-bot-typing-dot-$i'), findsOneWidget);
        }
        expect(_key('support-bot-typing-dot-3'), findsNothing);
        semantics.dispose();
        await _close(tester);
      });
    }

    testWidgets('pulses one dot after another in a bubble that keeps its size',
        (tester) async {
      await tester.pumpWidget(_app(waiting()));
      await tester.pump();
      await tester.pump();
      expect(_typing, findsOneWidget);
      expect(tester.binding.hasScheduledFrame, isTrue);

      final size = tester.getSize(_typing);
      final seen = <List<double>>[];
      for (final step in const [0, 150, 250, 400, 650]) {
        await tester.pump(Duration(milliseconds: step));
        expect(tester.getSize(_typing), size);
        seen.add(_dotAlphas(tester));
        expect(tester.binding.hasScheduledFrame, isTrue);
      }
      // At some moment the three dots are at different strengths, and each
      // dot changes over the cycle.
      expect(seen.any((alphas) => alphas.toSet().length == 3), isTrue);
      for (var dot = 0; dot < 3; dot++) {
        expect(seen.map((alphas) => alphas[dot]).toSet().length, greaterThan(1));
      }
      await _close(tester);
    });

    testWidgets('reduced motion shows still dots and schedules no frames',
        (tester) async {
      await tester.pumpWidget(_app(waiting(), reduceMotion: true));
      await tester.pump();
      await tester.pump();
      expect(_typing, findsOneWidget);
      final first = _dotAlphas(tester);
      expect(first.toSet(), hasLength(1));
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pump(const Duration(milliseconds: 500));
      expect(_dotAlphas(tester), first);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await _close(tester);
    });

    testWidgets('stops when the chat is removed', (tester) async {
      await tester.pumpWidget(_app(waiting()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(_typing, findsOneWidget);
      await _close(tester);
    });
  });

  group('new message entrance', () {
    testWidgets('history loaded with the screen is still on its first frame',
        (tester) async {
      final chat = _Chat()
        ..message('MEMBER', 'สวัสดี')
        ..message('TEAM', 'สวัสดีครับ');
      await tester.pumpWidget(_app(chat));
      await tester.pump();
      for (final key in ['support-message-server-0', 'support-message-server-1']) {
        expect(_entrance(tester, key), (opacity: 1.0, dy: 0.0));
      }
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      await _close(tester);
    });

    testWidgets('a polled reply fades and rises in once', (tester) async {
      final chat = _Chat()..message('MEMBER', 'โพสต์ไม่ขึ้น');
      await tester.pumpWidget(_app(chat, poll: const Duration(seconds: 1)));
      await tester.pump();
      await tester.pump();

      // An earlier timestamp sorts the reply above the member's message;
      // the message already on screen must not move or replay.
      chat.message('TEAM', 'ทีมงานรับเรื่องแล้ว',
          createdAt: _now.subtract(const Duration(minutes: 6)));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      const reply = 'support-message-server-1';
      expect(_key(reply), findsOneWidget);
      final start = _entrance(tester, reply);
      expect(start.opacity, lessThan(1));
      expect(start.dy, greaterThan(0));
      expect(_entrance(tester, 'support-message-server-0'),
          (opacity: 1.0, dy: 0.0));

      await tester.pump(const Duration(milliseconds: 60));
      final early = _entrance(tester, reply);
      expect(early.opacity, greaterThan(start.opacity));
      expect(early.dy, lessThan(start.dy));

      await tester.pump(PostDeeMotion.stateChange);
      expect(_entrance(tester, reply), (opacity: 1.0, dy: 0.0));
      expect(tester.binding.hasScheduledFrame, isFalse);

      // The next poll and its rebuild do not replay the entrance.
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(_entrance(tester, reply), (opacity: 1.0, dy: 0.0));
      expect(tester.binding.hasScheduledFrame, isFalse);
      await _close(tester);
    });

    testWidgets('a sent message enters once and its delivery does not replay',
        (tester) async {
      final chat = _Chat()..sendGate = Completer<SupportMessageResult>();
      await tester.pumpWidget(_app(chat));
      await tester.pump();
      await _sendText(tester, 'ช่วยดูหน่อย');
      const pending = 'support-pending-client-0';
      final start = _entrance(tester, pending);
      expect(start.opacity, lessThan(1));
      expect(start.dy, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_entrance(tester, pending), (opacity: 1.0, dy: 0.0));

      chat.sendGate!.complete(
          chat.message('MEMBER', 'ช่วยดูหน่อย', id: 'client-0', createdAt: _now));
      await tester.pump();
      expect(_key(pending), findsNothing);
      expect(_entrance(tester, 'support-message-client-0'),
          (opacity: 1.0, dy: 0.0));
      await _settleCaret(tester);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await _close(tester);
    });

    testWidgets('a message delivered at once still enters once',
        (tester) async {
      final chat = _Chat();
      await tester.pumpWidget(_app(chat));
      await tester.pump();
      await _sendText(tester, 'ส่งเลย');
      const delivered = 'support-message-client-0';
      expect(_key(delivered), findsOneWidget);
      expect(_entrance(tester, delivered).opacity, lessThan(1));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_entrance(tester, delivered), (opacity: 1.0, dy: 0.0));
      await _settleCaret(tester);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await _close(tester);
    });

    testWidgets('a retried message does not replay its entrance',
        (tester) async {
      final chat = _Chat()..sendError = const ApiException('offline', statusCode: 503);
      await tester.pumpWidget(_app(chat));
      await tester.pump();
      await _sendText(tester, 'ส่งไม่ออก');
      await tester.pumpAndSettle();
      const pending = 'support-pending-client-0';
      expect(find.text('ส่งไม่สำเร็จ · แตะเพื่อส่งอีกครั้ง'), findsOneWidget);
      expect(_entrance(tester, pending), (opacity: 1.0, dy: 0.0));

      chat
        ..sendError = null
        ..sendGate = Completer<SupportMessageResult>();
      await tester.tap(find.text('ส่งไม่ออก'));
      await tester.pump();
      expect(find.text('กำลังส่ง…'), findsOneWidget);
      expect(_entrance(tester, pending), (opacity: 1.0, dy: 0.0));

      chat.sendGate!.complete(
          chat.message('MEMBER', 'ส่งไม่ออก', id: 'client-0', createdAt: _now));
      await tester.pump();
      expect(_entrance(tester, 'support-message-client-0'),
          (opacity: 1.0, dy: 0.0));
      await tester.pumpAndSettle();
      await _close(tester);
    });

    testWidgets('reduced motion shows a new message at once', (tester) async {
      final chat = _Chat()..message('MEMBER', 'โพสต์ไม่ขึ้น');
      await tester.pumpWidget(
          _app(chat, poll: const Duration(seconds: 1), reduceMotion: true));
      await tester.pump();
      await tester.pump();
      chat.message('TEAM', 'ทีมงานรับเรื่องแล้ว');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(_entrance(tester, 'support-message-server-1'),
          (opacity: 1.0, dy: 0.0));
      expect(tester.binding.hasScheduledFrame, isFalse);
      await _close(tester);
    });

    testWidgets('the list still ends at the bottom after a new message',
        (tester) async {
      final chat = _Chat();
      for (var i = 0; i < 24; i++) {
        chat.message(i.isEven ? 'MEMBER' : 'TEAM', 'ข้อความที่ $i');
      }
      await tester.pumpWidget(_app(chat, poll: const Duration(seconds: 1)));
      await tester.pump();
      await tester.pump();
      final position = tester
          .state<ScrollableState>(find.descendant(
              of: _key('support-chat-list'), matching: find.byType(Scrollable)))
          .position;
      expect(position.maxScrollExtent, greaterThan(0));

      chat.message('TEAM', 'คำตอบล่าสุดจากทีมงาน', createdAt: _now);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('คำตอบล่าสุดจากทีมงาน'), findsOneWidget);
      expect(position.pixels, position.maxScrollExtent);
      expect(tester.getRect(_key('support-message-server-24')).bottom,
          lessThanOrEqualTo(tester.getRect(_key('support-chat-list')).bottom));
      await _close(tester);
    });
  });
}
