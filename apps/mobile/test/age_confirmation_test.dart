import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/app.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_ui_languages.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/age_confirmation/age_confirmation_gate.dart';
import 'package:postdee_mobile/features/age_confirmation/age_confirmation_store.dart';
import 'package:postdee_mobile/features/legal/legal_document_screen.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/line_break_expectations.dart';

const _ownerA = AuthSession(userId: 'age-owner-a', idToken: 'token-a');
const _ownerB = AuthSession(userId: 'age-owner-b', idToken: 'token-b');

const _thaiTitle = 'ยืนยันอายุก่อนใช้งาน';
const _thaiBody =
    'PostDee เปิดให้ใช้เฉพาะผู้ที่บรรลุนิติภาวะตามกฎหมายของประเทศที่อาศัยอยู่ และมีอายุไม่ต่ำกว่า 18 ปี (ในประเทศไทยคือ 20 ปีบริบูรณ์)';
const _thaiNote = 'เราไม่ถามวันเกิด และบันทึกเฉพาะเวลาที่คุณยืนยัน';
const _thaiConfirm = 'ยืนยันว่าฉันอายุถึงเกณฑ์';
const _thaiUnderAge = 'ฉันอายุยังไม่ถึง';
const _thaiUnderAgeMessage =
    'ขออภัย คุณยังใช้ PostDee ไม่ได้ เราจะออกจากระบบให้ หากต้องการให้ลบบัญชี ติดต่อ postdee.support@gmail.com';
const _englishTitle = 'Confirm your age';
const _englishBody =
    'PostDee is only for people who have reached the age of majority where they live and are at least 18 (20 in Thailand).';
const _englishNote =
    'We do not ask for your date of birth. We only record when you confirmed.';
const _englishConfirm = 'I confirm I meet the age requirement';
const _englishUnderAge = "I'm not old enough yet";
const _englishUnderAgeMessage =
    "Sorry, you can't use PostDee yet. You will be signed out. To have your account deleted, contact postdee.support@gmail.com.";

// Vietnamese and Filipino copy as shipped (proofreading pending).
const _newLocaleCopy = <String, List<String>>{
  'vi': [
    'Xác nhận độ tuổi của bạn',
    'PostDee chỉ dành cho người đã đủ tuổi thành niên theo pháp luật nơi họ sinh sống và ít nhất 18 tuổi (tại Thái Lan là 20 tuổi).',
    'Chúng tôi không hỏi ngày sinh của bạn. Chúng tôi chỉ ghi lại thời điểm bạn xác nhận.',
    'Tôi xác nhận mình đáp ứng yêu cầu về độ tuổi',
    'Tôi chưa đủ tuổi',
    'Điều khoản dịch vụ',
    'Chính sách quyền riêng tư',
    'Tiếng Việt',
  ],
  'tl': [
    'Kumpirmahin ang iyong edad',
    'Para lamang ang PostDee sa mga taong umabot na sa legal na edad ayon sa batas ng lugar na tinitirhan nila at hindi bababa sa 18 taong gulang (20 sa Thailand).',
    'Hindi namin hinihingi ang petsa ng iyong kapanganakan. Itinatala lang namin kung kailan ka nagkumpirma.',
    'Kinukumpirma kong pasok ako sa kinakailangang edad',
    'Hindi pa sapat ang edad ko',
    'Mga tuntunin ng serbisyo',
    'Patakaran sa privacy',
    'Filipino (Tagalog)',
  ],
};
const _newLocaleSheet = <String, List<String>>{
  'vi': [
    'Bạn chưa thể sử dụng PostDee',
    'Rất tiếc, bạn chưa thể sử dụng PostDee. Bạn sẽ được đăng xuất. Để yêu cầu xóa tài khoản, hãy liên hệ postdee.support@gmail.com.',
    'Đồng ý',
  ],
  'tl': [
    'Hindi mo pa magagamit ang PostDee',
    'Paumanhin, hindi mo pa magagamit ang PostDee. Isa-sign out ka namin. Para ipatanggal ang account mo, makipag-ugnayan sa postdee.support@gmail.com.',
    'OK',
  ],
};

class _MemoryStore implements AgeConfirmationStore {
  final records = <String, AgeConfirmationRecord>{};
  final saves = <String>[];

  @override
  Future<AgeConfirmationRecord?> load(String ownerUserId) async =>
      records[ownerUserId];

  @override
  Future<void> save(String ownerUserId, AgeConfirmationRecord record) async {
    saves.add(ownerUserId);
    records[ownerUserId] = record;
  }

  final clears = <String>[];
  bool failClear = false;

  @override
  Future<void> clearForDeletedAccount(String ownerUserId) async {
    clears.add(ownerUserId);
    if (failClear) throw StateError('storage unavailable');
    records.remove(ownerUserId);
  }
}

class _Server {
  final loads = <String?>[];
  final sends = <String?>[];
  Future<AgeConfirmationStatusResult> Function(String? owner)? onLoad;
  Future<AgeConfirmationStatusResult> Function(String? owner)? onSend;

  Future<AgeConfirmationStatusResult> load(AuthSessionBinding session) {
    loads.add(session.userId);
    return onLoad?.call(session.userId) ??
        Future.value(const AgeConfirmationStatusResult(confirmed: false));
  }

  Future<AgeConfirmationStatusResult> send(AuthSessionBinding session) {
    sends.add(session.userId);
    return onSend?.call(session.userId) ??
        Future.value(AgeConfirmationStatusResult(
            confirmed: true, confirmedAt: DateTime.utc(2026, 11, 13)));
  }
}

AgeConfirmationGate _gate(_MemoryStore store, _Server server,
        {Duration timeout = const Duration(seconds: 6)}) =>
    AgeConfirmationGate(
      store: store,
      loadStatus: server.load,
      sendConfirmation: server.send,
      serverCheckTimeout: timeout,
      clock: () => DateTime.utc(2026, 11, 13, 9),
    );

AgeConfirmationRecord _record({bool recorded = true}) => AgeConfirmationRecord(
    confirmedAt: DateTime.utc(2026, 11, 1), recordedOnServer: recorded);

final _nav = find.byKey(const ValueKey('postdee-reference-bottom-nav'));
final _ageScreen = find.byKey(const ValueKey('age-confirmation-screen'));
final _loading = find.byKey(const ValueKey('age-confirmation-loading'));
final _login = find.byKey(const ValueKey('login-email-sign-in'));
final _confirm = find.byKey(const ValueKey('age-confirmation-confirm'));
final _underAge = find.byKey(const ValueKey('age-confirmation-under-age'));

class _Harness {
  _Harness(this.gate,
      {String language = 'th', this.textScale = 1, this.deleteAccount})
      : language = PostDeeLanguageController(initialLocale: Locale(language));

  final AgeConfirmationGate? gate;
  final AccountDeleter? deleteAccount;
  final PostDeeLanguageController language;
  final double textScale;

  Widget app() => ListenableBuilder(
        listenable: language,
        builder: (_, __) => MaterialApp(
          locale: language.locale,
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: PostDeeShell(
            languageController: language,
            ageConfirmationGate: gate,
            deleteAccount: deleteAccount,
            checkAccountDeletionReady: () async => true,
            deleteLocalPublishDrafts: () async {},
            loadScheduledPosts: () async => const [],
            loadRecentPosts: () async => const [],
            loadSocialConnections: () async => const [],
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'age-owner',
              plan: 'BASIC',
              status: 'INACTIVE',
              remainingPostsThisMonth: 3,
              monthlyPostLimit: 3,
              canSchedule: false,
              canUseAiCaptions: false,
              canUseAnalytics: false,
            ),
          ),
        ),
      );
}

Future<_Harness> _open(
  WidgetTester tester,
  AgeConfirmationGate? gate, {
  AuthSession? session = _ownerA,
  String language = 'th',
  double textScale = 1,
  bool settle = true,
  AccountDeleter? deleteAccount,
}) async {
  SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
  PostDeeAuthSessionStore.instance.clear();
  if (session != null) PostDeeAuthSessionStore.instance.signIn(session);
  final harness = _Harness(gate,
      language: language, textScale: textScale, deleteAccount: deleteAccount);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    PostDeeAuthSessionStore.instance.clear();
    harness.language.dispose();
  });
  await tester.pumpWidget(harness.app());
  if (settle) await _settle(tester);
  return harness;
}

// The main shell keeps loading skeletons animating, so pumpAndSettle would
// never return once it is on screen; pump a bounded second instead.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('SharedPreferencesAgeConfirmationStore', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('keeps confirmations per account and survives sign-out', () async {
      const store = SharedPreferencesAgeConfirmationStore();
      PostDeeAuthSessionStore.instance.signIn(_ownerA);
      await store.save('age-owner-a', _record(recorded: false));
      PostDeeAuthSessionStore.instance.clear();

      final a = await store.load('age-owner-a');
      expect(a, isNotNull);
      expect(a!.confirmedAt, DateTime.utc(2026, 11, 1));
      expect(a.recordedOnServer, isFalse);
      expect(await store.load('age-owner-b'), isNull);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), {'postdee.age_confirmation.v1.age-owner-a'});
    });

    test('account deletion clears only that account', () async {
      const store = SharedPreferencesAgeConfirmationStore();
      await store.save('age-owner-a', _record());
      await store.save('age-owner-b', _record());
      await store.clearForDeletedAccount('age-owner-a');

      expect(await store.load('age-owner-a'), isNull);
      expect(await store.load('age-owner-b'), isNotNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), {'postdee.age_confirmation.v1.age-owner-b'});
    });

    test('corrupt or unconfirmed data reads as not confirmed', () async {
      SharedPreferences.setMockInitialValues({
        'postdee.age_confirmation.v1.broken': '{not json',
        'postdee.age_confirmation.v1.no': '{"confirmed":false,'
            '"confirmedAt":"2026-11-13T00:00:00.000Z"}',
        'postdee.age_confirmation.v1.no-time': '{"confirmed":true}',
        'postdee.age_confirmation.v1.list': '[true]',
      });
      const store = SharedPreferencesAgeConfirmationStore();
      for (final owner in ['broken', 'no', 'no-time', 'list', '']) {
        expect(await store.load(owner), isNull, reason: owner);
      }
    });

    test('a storage failure reads as not confirmed', () async {
      final store = SharedPreferencesAgeConfirmationStore(
          loadPreferences: () async => throw StateError('no storage'));
      expect(await store.load('age-owner-a'), isNull);
    });
  });

  group('AgeConfirmationGate.decide', () {
    late _MemoryStore store;
    late _Server server;
    setUp(() {
      store = _MemoryStore();
      server = _Server();
      PostDeeAuthSessionStore.instance.signIn(_ownerA);
    });
    tearDown(PostDeeAuthSessionStore.instance.clear);

    AuthSessionBinding session() =>
        PostDeeAuthSessionStore.instance.captureSession();

    test('a local confirmation passes without asking the server', () async {
      store.records['age-owner-a'] = _record();
      final decision = await _gate(store, server).decide('age-owner-a', session());
      expect(decision, AgeConfirmationDecision.confirmed);
      expect(server.loads, isEmpty);
      expect(server.sends, isEmpty);
    });

    test('an unrecorded local confirmation is sent in the background',
        () async {
      store.records['age-owner-a'] = _record(recorded: false);
      final send = Completer<AgeConfirmationStatusResult>();
      server.onSend = (_) => send.future;
      final decision = await _gate(store, server).decide('age-owner-a', session());
      expect(decision, AgeConfirmationDecision.confirmed);
      expect(server.sends, ['age-owner-a']);
      expect(store.records['age-owner-a']!.recordedOnServer, isFalse);
      send.complete(const AgeConfirmationStatusResult(confirmed: true));
      await pumpEventQueue();
      expect(store.records['age-owner-a']!.recordedOnServer, isTrue);
    });

    test('server confirmed is saved locally as recorded', () async {
      server.onLoad = (_) async => AgeConfirmationStatusResult(
          confirmed: true, confirmedAt: DateTime.utc(2026, 10, 2));
      final decision = await _gate(store, server).decide('age-owner-a', session());
      expect(decision, AgeConfirmationDecision.confirmed);
      expect(store.records['age-owner-a']!.recordedOnServer, isTrue);
      expect(store.records['age-owner-a']!.confirmedAt, DateTime.utc(2026, 10, 2));
    });

    for (final entry in <String,
        Future<AgeConfirmationStatusResult> Function(String?)>{
      'not confirmed': (_) async =>
          const AgeConfirmationStatusResult(confirmed: false),
      'an error': (_) async =>
          throw const ApiException('Request failed', statusCode: 500),
      'offline': (_) async => throw StateError('offline'),
      'an older server (404)': (_) async =>
          throw const ApiException('Not found', statusCode: 404),
    }.entries) {
      test('server answering ${entry.key} asks the member', () async {
        server.onLoad = entry.value;
        final decision =
            await _gate(store, server).decide('age-owner-a', session());
        expect(decision, AgeConfirmationDecision.required);
        expect(store.saves, isEmpty);
      });
    }

    test('a server that does not answer in time asks the member', () async {
      server.onLoad = (_) => Completer<AgeConfirmationStatusResult>().future;
      final decision =
          await _gate(store, server, timeout: const Duration(milliseconds: 20))
              .decide('age-owner-a', session());
      expect(decision, AgeConfirmationDecision.required);
    });
  });

  group('AgeConfirmationGate.confirm', () {
    late _MemoryStore store;
    late _Server server;
    setUp(() {
      store = _MemoryStore();
      server = _Server();
      PostDeeAuthSessionStore.instance.signIn(_ownerA);
    });
    tearDown(PostDeeAuthSessionStore.instance.clear);

    AuthSessionBinding session() =>
        PostDeeAuthSessionStore.instance.captureSession();

    test('saves locally first, then records on the server', () async {
      final send = Completer<AgeConfirmationStatusResult>();
      server.onSend = (_) => send.future;
      final confirming = _gate(store, server).confirm('age-owner-a', session());
      await pumpEventQueue();
      expect(store.records['age-owner-a']!.recordedOnServer, isFalse);
      expect(store.records['age-owner-a']!.confirmedAt,
          DateTime.utc(2026, 11, 13, 9));
      expect(server.sends, ['age-owner-a']);
      send.complete(const AgeConfirmationStatusResult(confirmed: true));
      await confirming;
      expect(store.records['age-owner-a']!.recordedOnServer, isTrue);
    });

    test('a failed send is retried on the next signed-in start', () async {
      server.onSend = (_) async =>
          throw const ApiException('Request failed', statusCode: 503);
      await _gate(store, server).confirm('age-owner-a', session());
      expect(store.records['age-owner-a']!.recordedOnServer, isFalse);

      // Next app run: a new gate over the same device storage.
      server.onSend = null;
      final decision =
          await _gate(store, server).decide('age-owner-a', session());
      await pumpEventQueue();
      expect(decision, AgeConfirmationDecision.confirmed);
      expect(server.sends, ['age-owner-a', 'age-owner-a']);
      expect(store.records['age-owner-a']!.recordedOnServer, isTrue);
    });

    test('an older server (404) is not retried during this run', () async {
      server.onSend = (_) async =>
          throw const ApiException('Not found', statusCode: 404);
      final gate = _gate(store, server);
      await gate.confirm('age-owner-a', session());
      expect(store.records['age-owner-a']!.recordedOnServer, isFalse);

      expect(await gate.decide('age-owner-a', session()),
          AgeConfirmationDecision.confirmed);
      await gate.syncPending('age-owner-a', session());
      await pumpEventQueue();
      expect(server.sends, ['age-owner-a']);
    });

    test('account deletion forgets the account in memory and on the device',
        () async {
      final gate = _gate(store, server);
      store.records['age-owner-b'] = _record();
      await gate.confirm('age-owner-a', session());
      expect(gate.isKnownConfirmed('age-owner-a'), isTrue);

      await gate.clearForDeletedAccount('age-owner-a');
      expect(gate.isKnownConfirmed('age-owner-a'), isFalse);
      expect(store.records.keys, ['age-owner-b']);
      expect(await gate.decide('age-owner-a', session()),
          AgeConfirmationDecision.required);
      expect(server.loads, ['age-owner-a']);
    });

    test('a failed device cleanup is reported to the caller', () async {
      final gate = _gate(store..failClear = true, server);
      await gate.confirm('age-owner-a', session());
      await expectLater(
          gate.clearForDeletedAccount('age-owner-a'), throwsStateError);
      expect(gate.isKnownConfirmed('age-owner-a'), isFalse);
    });
  });

  group('PostDeeShell age confirmation', () {
    testWidgets('no gate means no age screen for other embedders',
        (tester) async {
      await _open(tester, null);
      expect(_ageScreen, findsNothing);
      expect(_nav, findsOneWidget);
    });

    testWidgets('a local confirmation goes straight to the app',
        (tester) async {
      final store = _MemoryStore()..records['age-owner-a'] = _record();
      final server = _Server();
      await _open(tester, _gate(store, server));
      expect(_ageScreen, findsNothing);
      expect(_nav, findsOneWidget);
      expect(server.loads, isEmpty);
    });

    testWidgets('server confirmed goes to the app and is saved locally',
        (tester) async {
      final store = _MemoryStore();
      final server = _Server()
        ..onLoad = (_) async =>
            const AgeConfirmationStatusResult(confirmed: true);
      await _open(tester, _gate(store, server));
      expect(_ageScreen, findsNothing);
      expect(_nav, findsOneWidget);
      expect(store.records['age-owner-a']!.recordedOnServer, isTrue);
    });

    testWidgets('shows the loading look, not the app, while the server check '
        'runs, and asks after the 6 second timeout', (tester) async {
      final server = _Server()
        ..onLoad = (_) => Completer<AgeConfirmationStatusResult>().future;
      await _open(tester, _gate(_MemoryStore(), server), settle: false);
      await tester.pump();
      expect(_loading, findsOneWidget);
      expect(_nav, findsNothing);
      await tester.pump(const Duration(seconds: 5));
      expect(_loading, findsOneWidget);
      expect(_ageScreen, findsNothing);
      await tester.pump(const Duration(seconds: 2));
      await _settle(tester);
      expect(_ageScreen, findsOneWidget);
      expect(_nav, findsNothing);
    });

    for (final entry in <String,
        Future<AgeConfirmationStatusResult> Function(String?)>{
      'not confirmed': (_) async =>
          const AgeConfirmationStatusResult(confirmed: false),
      'an error': (_) async =>
          throw const ApiException('Request failed', statusCode: 500),
      'an older server (404)': (_) async =>
          throw const ApiException('Not found', statusCode: 404),
    }.entries) {
      testWidgets('server answering ${entry.key} shows the age screen',
          (tester) async {
        final server = _Server()..onLoad = entry.value;
        await _open(tester, _gate(_MemoryStore(), server));
        expect(_ageScreen, findsOneWidget);
        expect(_nav, findsNothing);
      });
    }

    testWidgets('Thai copy, legal links and the language switch',
        (tester) async {
      final harness = await _open(tester, _gate(_MemoryStore(), _Server()));
      for (final text in [
        _thaiTitle,
        _thaiBody,
        _thaiNote,
        _thaiConfirm,
        _thaiUnderAge,
        'ข้อกำหนดการใช้บริการ',
        'นโยบายความเป็นส่วนตัว',
      ]) {
        expect(findDisplayText(text), findsOneWidget, reason: text);
      }

      await tester.tap(find.byKey(const ValueKey('age-confirmation-terms')));
      await _settle(tester);
      expect(find.byType(LegalDocumentScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('age-confirmation-privacy')));
      await _settle(tester);
      expect(find.byType(LegalDocumentScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(_ageScreen, findsOneWidget);

      await tester
          .tap(find.byKey(const ValueKey('age-confirmation-language')));
      await _settle(tester);
      await tester.tap(find.text('English').last);
      await _settle(tester);
      expect(harness.language.locale, const Locale('en'));
      expect(findDisplayText(_englishTitle), findsOneWidget);
    });

    for (final code in ['vi', 'tl']) {
      testWidgets('$code copy on the screen and in the under-age sheet',
          (tester) async {
        final store = _MemoryStore();
        final server = _Server();
        await _open(tester, _gate(store, server), language: code);
        for (final text in _newLocaleCopy[code]!) {
          expect(findDisplayText(text), findsOneWidget, reason: text);
        }
        // No Thai or English fallback for app-owned copy.
        expect(findDisplayText(_englishTitle), findsNothing);
        expect(findDisplayText(_thaiTitle), findsNothing);

        await tester.tap(_underAge);
        await _settle(tester);
        for (final text in _newLocaleSheet[code]!) {
          expect(findDisplayText(text), findsOneWidget, reason: text);
        }
        await tester.tap(find.text(_newLocaleSheet[code]!.last));
        await _settle(tester);
        expect(_login, findsOneWidget);
        expect(store.saves, isEmpty);
        expect(server.sends, isEmpty);
      });
    }

    testWidgets('the language control offers every interface language',
        (tester) async {
      final harness = await _open(tester, _gate(_MemoryStore(), _Server()));
      await tester
          .tap(find.byKey(const ValueKey('age-confirmation-language')));
      await _settle(tester);
      final items = find.byWidgetPredicate((widget) => widget is PopupMenuItem<Locale>);
      expect(
          tester
              .widgetList<PopupMenuItem<Locale>>(items)
              .map((item) => item.value)
              .toList(),
          postDeeUiLocales);
      for (final name in ['ไทย', 'English', 'Tiếng Việt', 'Filipino (Tagalog)']) {
        expect(find.descendant(of: items, matching: find.text(name)),
            findsOneWidget, reason: name);
      }
      await tester.tap(find.descendant(
          of: items, matching: find.text('Filipino (Tagalog)')));
      await _settle(tester);
      expect(harness.language.locale, const Locale('tl'));
      expect(find.text('Kumpirmahin ang iyong edad'), findsOneWidget);
      expect(_ageScreen, findsOneWidget);
    });

    testWidgets('English copy', (tester) async {
      await _open(tester, _gate(_MemoryStore(), _Server()), language: 'en');
      for (final text in [
        _englishTitle,
        _englishBody,
        _englishNote,
        _englishConfirm,
        _englishUnderAge,
        'Terms of service',
        'Privacy policy',
      ]) {
        expect(findDisplayText(text), findsOneWidget, reason: text);
      }
      await tester.tap(_underAge);
      await _settle(tester);
      expect(find.text(_englishUnderAgeMessage), findsOneWidget);
      expect(find.text('OK'), findsOneWidget);
    });

    testWidgets('confirm lets the member through and records in the background',
        (tester) async {
      final store = _MemoryStore();
      final send = Completer<AgeConfirmationStatusResult>();
      final server = _Server()..onSend = (_) => send.future;
      await _open(tester, _gate(store, server));
      await tester.tap(_confirm);
      await _settle(tester);
      expect(_ageScreen, findsNothing);
      expect(_nav, findsOneWidget);
      expect(store.records['age-owner-a']!.recordedOnServer, isFalse);
      expect(server.sends, ['age-owner-a']);

      send.complete(const AgeConfirmationStatusResult(confirmed: true));
      await _settle(tester);
      expect(store.records['age-owner-a']!.recordedOnServer, isTrue);
    });

    testWidgets('a failed send shows nothing and keeps the member in',
        (tester) async {
      final store = _MemoryStore();
      final server = _Server()
        ..onSend = (_) async =>
            throw const ApiException('Request failed', statusCode: 500);
      await _open(tester, _gate(store, server));
      await tester.tap(_confirm);
      await _settle(tester);
      expect(_nav, findsOneWidget);
      expect(_ageScreen, findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(store.records['age-owner-a']!.recordedOnServer, isFalse);
    });

    testWidgets('confirming continues to onboarding when it was not seen',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      PostDeeAuthSessionStore.instance.signIn(_ownerA);
      final harness = _Harness(_gate(_MemoryStore(), _Server()));
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        PostDeeAuthSessionStore.instance.clear();
        harness.language.dispose();
      });
      await tester.pumpWidget(harness.app());
      await _settle(tester);
      expect(_ageScreen, findsOneWidget);
      await tester.tap(_confirm);
      await _settle(tester);
      expect(find.byKey(const ValueKey('onboarding-next')), findsOneWidget);
    });

    testWidgets('under age shows the message, signs out and records nothing',
        (tester) async {
      final store = _MemoryStore();
      final server = _Server();
      await _open(tester, _gate(store, server));
      await tester.tap(_underAge);
      await _settle(tester);
      expect(find.text(_thaiUnderAgeMessage), findsOneWidget);
      expect(PostDeeAuthSessionStore.instance.session.isSignedIn, isTrue);

      await tester.tap(find.text('ตกลง'));
      await _settle(tester);
      expect(PostDeeAuthSessionStore.instance.session.isSignedIn, isFalse);
      expect(_login, findsOneWidget);
      expect(store.saves, isEmpty);
      expect(server.sends, isEmpty);
    });

    testWidgets('the system back button does not skip the age screen',
        (tester) async {
      await _open(tester, _gate(_MemoryStore(), _Server()));
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(_ageScreen, findsOneWidget);
      expect(_nav, findsNothing);
    });

    testWidgets('each account confirms for itself; sign-out keeps it',
        (tester) async {
      final store = _MemoryStore();
      final server = _Server();
      await _open(tester, _gate(store, server));
      await tester.tap(_confirm);
      await _settle(tester);
      expect(_nav, findsOneWidget);

      PostDeeAuthSessionStore.instance.signIn(_ownerB);
      await _settle(tester);
      expect(_ageScreen, findsOneWidget);

      PostDeeAuthSessionStore.instance.clear();
      await _settle(tester);
      expect(_login, findsOneWidget);
      PostDeeAuthSessionStore.instance.signIn(_ownerA);
      await _settle(tester);
      expect(_nav, findsOneWidget);
      expect(_ageScreen, findsNothing);
      expect(store.records.keys, ['age-owner-a']);
    });

    testWidgets('a late answer for the previous account cannot let the next '
        'one through', (tester) async {
      final answers = <String?, Completer<AgeConfirmationStatusResult>>{};
      final server = _Server()
        ..onLoad = (owner) =>
            (answers[owner] = Completer<AgeConfirmationStatusResult>()).future;
      await _open(tester, _gate(_MemoryStore(), server), settle: false);
      await tester.pump();
      expect(_loading, findsOneWidget);

      PostDeeAuthSessionStore.instance.signIn(_ownerB);
      await tester.pump();
      expect(server.loads, ['age-owner-a', 'age-owner-b']);

      answers['age-owner-a']!
          .complete(const AgeConfirmationStatusResult(confirmed: true));
      await tester.pump();
      expect(_nav, findsNothing);
      expect(_loading, findsOneWidget);

      answers['age-owner-b']!
          .complete(const AgeConfirmationStatusResult(confirmed: false));
      await _settle(tester);
      expect(_ageScreen, findsOneWidget);
      expect(_nav, findsNothing);
    });

    Future<void> deleteFromAccount(WidgetTester tester) async {
      await tester.tap(find.descendant(
          of: _nav, matching: find.bySemanticsLabel('Account')));
      await _settle(tester);
      final deleteButton =
          find.widgetWithText(OutlinedButton, 'Delete account');
      await tester.scrollUntilVisible(deleteButton, 400,
          scrollable: find.byType(Scrollable).first);
      await _settle(tester);
      await tester.tap(deleteButton);
      await _settle(tester);
      tester
          .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Delete account permanently'))
          .onPressed!();
      await _settle(tester);
    }

    testWidgets('account deletion clears that account\'s confirmation',
        (tester) async {
      final store = _MemoryStore()
        ..records['age-owner-a'] = _record()
        ..records['age-owner-b'] = _record();
      final gate = _gate(store, _Server());
      var deletes = 0;
      await _open(tester, gate,
          language: 'en', deleteAccount: () async => deletes++);
      expect(_nav, findsOneWidget);

      await deleteFromAccount(tester);
      expect(deletes, 1);
      expect(store.clears, ['age-owner-a']);
      expect(store.records.keys, ['age-owner-b']);
      expect(gate.isKnownConfirmed('age-owner-a'), isFalse);
      expect(_login, findsOneWidget);
      expect(find.text('Account deleted and signed out'), findsOneWidget);
    });

    testWidgets('a failed confirmation cleanup keeps the deletion a success',
        (tester) async {
      final store = _MemoryStore()
        ..records['age-owner-a'] = _record()
        ..failClear = true;
      await _open(tester, _gate(store, _Server()),
          language: 'en', deleteAccount: () async {});

      await deleteFromAccount(tester);
      expect(store.clears, ['age-owner-a']);
      expect(_login, findsOneWidget);
      expect(
          find.text('Account deleted, but some data is still on this phone. '
              'Uninstall the app to remove it.'),
          findsOneWidget);
    });

    testWidgets('ordinary sign-out keeps the confirmation', (tester) async {
      final store = _MemoryStore()..records['age-owner-a'] = _record();
      await _open(tester, _gate(store, _Server()));
      PostDeeAuthSessionStore.instance.clear();
      await _settle(tester);
      expect(_login, findsOneWidget);
      expect(store.clears, isEmpty);
      expect(store.records.keys, ['age-owner-a']);
    });

    for (final language in ['th', 'en', 'vi', 'tl']) {
      testWidgets('fits a small phone at large text ($language)',
          (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        await _open(tester, _gate(_MemoryStore(), _Server()),
            language: language, textScale: 2);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(_underAge);
        await _settle(tester);
        expect(tester.takeException(), isNull);
        await tester.tap(_underAge);
        await _settle(tester);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the page background fills a tall phone below the buttons',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await _open(tester, _gate(_MemoryStore(), _Server()));
      // The content is shorter than the screen; the gradient must not stop
      // under the last button and leave a plain band below it.
      expect(
        tester.getSize(find.byKey(const ValueKey('age-confirmation-background'))),
        const Size(412, 915),
      );
    });
  });

  testWidgets('the real app asks a signed-in account without a confirmation',
      (tester) async {
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(
      userId: 'real-app-age-owner',
      idToken: 'real-app-token',
      email: 'age@example.com',
    ));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      PostDeeAuthSessionStore.instance.clear();
    });

    await tester.pumpWidget(const PostDeeApp(locale: Locale('en')));
    // The offline test server cannot confirm, so the check ends on the screen
    // within its 6 second timeout.
    for (var i = 0; i < 8 && _ageScreen.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await _settle(tester);
    expect(_ageScreen, findsOneWidget);
    expect(findDisplayText(_englishTitle), findsOneWidget);
    expect(_nav, findsNothing);
  });
}
