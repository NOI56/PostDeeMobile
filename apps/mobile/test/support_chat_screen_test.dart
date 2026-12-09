import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/support/support_chat_email_panel.dart';
import 'package:postdee_mobile/features/support/support_chat_screen.dart';

class _FakeChat {
  final messages = <SupportMessageResult>[];
  final loadCursors = <String?>[];
  final sentIds = <String>[];
  Object? loadError;
  Object? sendError;
  var failSends = 0;
  var _minute = 0;
  var botAvailable = false;
  var botEnabled = true;
  var teamRequests = 0;
  var teamRequested = false;
  var canSend = true;

  SupportMessageResult message(String sender, String body, {String? id}) {
    final result = SupportMessageResult(
      id: id ?? 'server-${messages.length}',
      sender: sender,
      body: body,
      createdAt: DateTime(2026, 10, 28, 14, _minute++),
    );
    messages.add(result);
    return result;
  }

  Future<SupportChatResult> load({String? after}) async {
    loadCursors.add(after);
    if (loadError != null) throw loadError!;
    final start = after == null ? 0 : int.parse(after);
    return SupportChatResult(
      messages: messages.sublist(start),
      cursor: '${messages.length}',
      threadStatus: messages.isEmpty ? null : 'WAITING_TEAM',
      botAvailable: botAvailable,
      botEnabled: botEnabled,
      teamRequested: teamRequested,
      canSend: canSend,
    );
  }

  Future<void> requestTeam() async {
    teamRequests++;
    teamRequested = true;
  }

  Future<SupportMessageResult> send(
      {required String id, required String body}) async {
    sentIds.add(id);
    if (failSends > 0) {
      failSends--;
      throw sendError ?? const ApiException('offline', statusCode: 503);
    }
    final existing = messages.where((m) => m.id == id);
    return existing.isNotEmpty ? existing.first : message('MEMBER', body, id: id);
  }
}

Widget _app(_FakeChat chat,
    {Duration poll = const Duration(seconds: 5),
    DateTime? now,
    Locale locale = const Locale('th'),
    SupportEmailOpener? openEmail}) {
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
      requestTeam: chat.requestTeam,
      loadServiceStatus: () async => const [],
      pollInterval: poll,
      newMessageId: () => 'client-${next++}',
      now: () => now ?? DateTime(2026, 10, 28, 15),
      openEmail: openEmail,
    ),
  );
}

void main() {
  testWidgets('English chat localizes a generic loading failure', (tester) async {
    final chat = _FakeChat()..loadError = StateError('internal diagnostic');
    await tester.pumpWidget(_app(chat, locale: const Locale('en')));
    await tester.pumpAndSettle();
    expect(find.text('Could not load the chat. Please try again.'), findsOneWidget);
    expect(find.text('โหลดแชทไม่สำเร็จ กรุณาลองใหม่อีกครั้ง'), findsNothing);
  });

  testWidgets('reports whether a support chat is on screen', (tester) async {
    expect(SupportChatScreen.isOpen, isFalse);
    await tester.pumpWidget(_app(_FakeChat()));
    await tester.pumpAndSettle();
    expect(SupportChatScreen.isOpen, isTrue);
    await tester.pumpWidget(const SizedBox());
    expect(SupportChatScreen.isOpen, isFalse);
  });

  test('newSupportMessageId makes random version-4 UUIDs', () {
    final pattern = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
    final first = newSupportMessageId();
    expect(first, matches(pattern));
    expect(newSupportMessageId(), isNot(first));
  });

  testWidgets('shows the conversation with team replies labeled',
      (tester) async {
    final chat = _FakeChat()
      ..message('MEMBER', 'โพสต์ TikTok ไม่ขึ้น')
      ..message('TEAM', 'ทีมงานกำลังตรวจสอบให้');
    await tester.pumpWidget(_app(chat));
    await tester.pumpAndSettle();

    expect(find.text('แชทกับทีมงาน'), findsOneWidget);
    expect(find.text('โพสต์ TikTok ไม่ขึ้น'), findsOneWidget);
    expect(find.text('ทีมงานกำลังตรวจสอบให้'), findsOneWidget);
    expect(find.text('ทีมงาน PostDee'), findsOneWidget);
    expect(find.text('14:01'), findsOneWidget);
    expect(find.byKey(const ValueKey('support-chat-empty')), findsNothing);
  });

  for (final locale in const [Locale('th'), Locale('en')]) {
    testWidgets(
        'timestamps use the shared format in ${locale.languageCode}',
        (tester) async {
      final isThai = locale.languageCode == 'th';
      final chat = _FakeChat();
      // Stored as UTC, as the API sends it; shown in local time.
      chat.messages
        ..add(SupportMessageResult(
            id: 'server-today',
            sender: 'TEAM',
            body: 'today',
            createdAt: DateTime(2026, 10, 28, 9, 7).toUtc()))
        ..add(SupportMessageResult(
            id: 'server-earlier',
            sender: 'TEAM',
            body: 'earlier',
            createdAt: DateTime(2026, 10, 25, 18, 30).toUtc()))
        ..add(SupportMessageResult(
            id: 'server-last-year',
            sender: 'TEAM',
            body: 'last year',
            createdAt: DateTime(2025, 12, 31, 23, 45).toUtc()));
      await tester.pumpWidget(_app(chat, locale: locale));
      await tester.pumpAndSettle();

      expect(find.text('09:07'), findsOneWidget);
      expect(find.text(isThai ? '25 ต.ค. · 18:30' : '25 Oct · 18:30'),
          findsOneWidget);
      expect(
          find.text(isThai ? '31 ธ.ค. 2025 · 23:45' : '31 Dec 2025 · 23:45'),
          findsOneWidget);
      expect(find.textContaining('น.'), findsNothing);
      expect(find.textContaining('/'), findsNothing);
    });
  }

  testWidgets('sends with one id and retries that same id after a failure',
      (tester) async {
    final chat = _FakeChat()..failSends = 1;
    await tester.pumpWidget(_app(chat));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('support-chat-empty')), findsOneWidget);
    expect(
        tester
            .widget<IconButton>(find.byKey(const ValueKey('support-chat-send')))
            .onPressed,
        isNull);

    await tester.enterText(
        find.byKey(const ValueKey('support-chat-input')), '  ช่วยดูโพสต์ให้หน่อย  ');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('support-chat-send')));
    await tester.pumpAndSettle();
    expect(find.text('ส่งไม่สำเร็จ แตะเพื่อส่งอีกครั้ง'), findsOneWidget);
    expect(find.byKey(const ValueKey('support-chat-send-error')), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const ValueKey('support-chat-input'))).controller!.text, isEmpty);

    await tester.tap(find.text('ช่วยดูโพสต์ให้หน่อย'));
    await tester.pumpAndSettle();
    expect(chat.sentIds, ['client-0', 'client-0']);
    expect(find.text('ส่งไม่สำเร็จ แตะเพื่อส่งอีกครั้ง'), findsNothing);
    expect(find.byKey(const ValueKey('support-message-client-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('support-chat-send-error')), findsNothing);
  });

  testWidgets('a failed message can be removed instead of retried',
      (tester) async {
    final chat = _FakeChat()..failSends = 1;
    await tester.pumpWidget(_app(chat));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('support-chat-input')), 'ส่งไม่ออก');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('support-chat-send')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('ลบข้อความนี้'));
    await tester.pumpAndSettle();
    expect(find.text('ส่งไม่ออก'), findsNothing);
    expect(chat.sentIds, ['client-0']);
  });

  testWidgets('polls only for newer messages and shows new team replies',
      (tester) async {
    final chat = _FakeChat()..message('MEMBER', 'สวัสดีครับ');
    await tester.pumpWidget(_app(chat, poll: const Duration(seconds: 1)));
    await tester.pumpAndSettle();
    expect(chat.loadCursors, [null]);

    chat.message('TEAM', 'ทีมงานรับเรื่องแล้วครับ');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(chat.loadCursors, [null, '1']);
    expect(find.text('ทีมงานรับเรื่องแล้วครับ'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(chat.loadCursors.last, '2');
    expect(find.text('ทีมงานรับเรื่องแล้วครับ'), findsOneWidget);

    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    final pausedReads = chat.loadCursors.length;
    await tester.pump(const Duration(seconds: 3));
    expect(chat.loadCursors.length, pausedReads);
    for (final state in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(chat.loadCursors.length, pausedReads + 1);
  });

  testWidgets('explains the daily message limit', (tester) async {
    final chat = _FakeChat()
      ..failSends = 1
      ..sendError = const ApiException('limit',
          statusCode: 429, code: 'SUPPORT_MESSAGE_LIMIT');
    await tester.pumpWidget(_app(chat));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('support-chat-input')), 'อีกข้อความ');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('support-chat-send')));
    await tester.pumpAndSettle();
    expect(find.text('วันนี้ส่งข้อความครบจำนวนแล้ว รอทีมงานตอบกลับก่อน'),
        findsOneWidget);
  });

  testWidgets('the free plan reads the chat and emails the team instead of writing',
      (tester) async {
    final chat = _FakeChat()
      ..canSend = false
      ..botAvailable = true;
    chat.message('TEAM', 'ตอบทางอีเมลแล้วนะคะ');
    final opened = <Uri>[];
    var opens = true;
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(_app(chat, openEmail: (uri) async {
      opened.add(uri);
      return opens;
    }));
    await tester.pumpAndSettle();
    // History and team replies stay readable.
    expect(find.text('ตอบทางอีเมลแล้วนะคะ'), findsOneWidget);
    expect(find.byKey(const ValueKey('support-chat-input')), findsNothing);
    expect(find.byKey(const ValueKey('support-chat-intro')), findsNothing);
    expect(find.byKey(const ValueKey('support-chat-handoff')), findsNothing);
    expect(find.text('แชทกับทีมงานใช้ได้ในแพ็กเกจที่ชำระเงิน'), findsOneWidget);
    expect(find.text('postdee.support@gmail.com'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('support-chat-email-send')));
    await tester.pumpAndSettle();
    expect(opened.single.toString(), 'mailto:postdee.support@gmail.com?subject=PostDee');
    // No mail app: the address is copied instead.
    opens = false;
    await tester.tap(find.byKey(const ValueKey('support-chat-email-send')));
    await tester.pumpAndSettle();
    // The toast balances its line breaks, so match the words, not the spaces.
    expect(find.byKey(const ValueKey('support-email-copied')), findsOneWidget);
    expect(find.textContaining('เปิดแอปอีเมลไม่ได้'), findsOneWidget);
    expect(copied, ['postdee.support@gmail.com']);
    // Buying a plan while the chat is open brings the composer back.
    chat.canSend = true;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('support-chat-input')), findsOneWidget);
    expect(find.byKey(const ValueKey('support-chat-email-panel')), findsNothing);
  });

  testWidgets('the email panel fits a small phone with English text at 3x',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final chat = _FakeChat()..canSend = false;
    await tester.pumpWidget(_app(chat, locale: const Locale('en')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Chat with the team is part of the paid plans'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('support-chat-email-copy')));
    expect(find.byKey(const ValueKey('support-chat-email-send')).hitTestable(), findsOneWidget);
  });

  testWidgets('switches to the email panel when a send is refused for the plan',
      (tester) async {
    final chat = _FakeChat()
      ..failSends = 1
      ..sendError = const ApiException('paid only',
          statusCode: 403, code: supportChatPaidPlanRequiredCode);
    await tester.pumpWidget(_app(chat));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('support-chat-input')), 'ช่วยด้วย');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('support-chat-send')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('support-chat-email-panel')), findsOneWidget);
    expect(find.byKey(const ValueKey('support-chat-send-error')), findsNothing);
  });

  testWidgets('offers a retry when the chat cannot load', (tester) async {
    final chat = _FakeChat()
      ..message('TEAM', 'คำตอบเดิม')
      ..loadError = const ApiException('down', statusCode: 503);
    await tester.pumpWidget(_app(chat));
    await tester.pumpAndSettle();
    expect(find.text('คำตอบเดิม'), findsNothing);
    expect(find.text('ลองใหม่'), findsOneWidget);

    chat.loadError = null;
    await tester.tap(find.text('ลองใหม่'));
    await tester.pumpAndSettle();
    expect(find.text('คำตอบเดิม'), findsOneWidget);
  });

  testWidgets('labels Dot replies and lets the member ask for a person',
      (tester) async {
    final chat = _FakeChat()
      ..botAvailable = true
      ..message('MEMBER', 'โพสต์ TikTok ไม่ขึ้น')
      ..message('BOT', 'ตอนนี้ TikTok ส่งช้าค่ะ');
    await tester.pumpWidget(_app(chat));
    await tester.pumpAndSettle();

    expect(find.text('น้องดี · ผู้ช่วย AI'), findsOneWidget);
    expect(find.text('ตอบโดย AI · 14:01'), findsOneWidget);
    expect(find.textContaining('น้องดี ผู้ช่วย AI ตอบทันที'), findsOneWidget);
    expect(find.byKey(const ValueKey('support-bot-typing')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('support-chat-handoff')));
    await tester.pumpAndSettle();
    expect(chat.teamRequests, 1);
    expect(find.byKey(const ValueKey('support-chat-handoff')), findsNothing);
    expect(find.byKey(const ValueKey('support-chat-handed-off')), findsOneWidget);
    // Dot stays available while the chat waits for the team.
    expect(find.textContaining('น้องดี ผู้ช่วย AI ตอบทันที'), findsOneWidget);
    expect(find.textContaining('ระหว่างนี้ถามน้องดีต่อได้'), findsOneWidget);
  });

  testWidgets('shows Dot typing until its reply arrives by polling',
      (tester) async {
    final chat = _FakeChat()..botAvailable = true;
    await tester.pumpWidget(_app(chat,
        poll: const Duration(seconds: 1), now: DateTime(2026, 10, 28, 14, 0, 30)));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('support-chat-input')), 'ส่งไม่ได้ค่ะ');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('support-chat-send')));
    // The typing dots loop while Dot writes, so pump fixed time, not settle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('support-bot-typing')), findsOneWidget);

    chat.message('BOT', 'ลองส่งใหม่อีกครั้งได้ค่ะ');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('ลองส่งใหม่อีกครั้งได้ค่ะ'), findsOneWidget);
    expect(find.byKey(const ValueKey('support-bot-typing')), findsNothing);
  });

  testWidgets('hides Dot controls when Dot is switched off', (tester) async {
    final chat = _FakeChat()
      ..message('MEMBER', 'สวัสดี')
      ..message('BOT', 'คำตอบเก่าจาก Dot');
    await tester.pumpWidget(_app(chat));
    await tester.pumpAndSettle();
    expect(find.text('น้องดี · ผู้ช่วย AI'), findsOneWidget);
    expect(find.byKey(const ValueKey('support-chat-handoff')), findsNothing);
    expect(find.textContaining('น้องดี ผู้ช่วย AI ตอบทันที'), findsNothing);
  });
}
