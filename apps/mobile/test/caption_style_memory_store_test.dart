import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/models/caption_writing_style.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/captions/caption_writing_style_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The account copy of the AI caption writing style (2026-11-22): slots per
// account set and caption language, a one-time upload of the phone copy, and
// the phone copy for an API without the account copy or while offline.

const _thai = CaptionStyleSlot(accountSet: 1, captionLanguage: 'th');
const _setTwo = CaptionStyleSlot(accountSet: 2, captionLanguage: 'auto');

class _FakeApi implements CaptionStyleMemoryApi {
  CaptionStyleMemoryResult memory = const CaptionStyleMemoryResult(
      stored: false, rememberEdits: true, slots: {});
  Object? loadError;
  Object? saveError;
  final calls = <String>[];
  final imports = <(CaptionStyleSlot, CaptionWritingStyleProfile)>[];
  Completer<void>? loadGate;

  CaptionStyleMemoryResult _stored(CaptionStyleMemoryResult next) =>
      memory = CaptionStyleMemoryResult(
          stored: true, rememberEdits: next.rememberEdits, slots: next.slots);

  @override
  Future<CaptionStyleMemoryResult> load() async {
    calls.add('load');
    await loadGate?.future;
    if (loadError != null) throw loadError!;
    return memory;
  }

  @override
  Future<CaptionStyleMemoryResult> saveSlot(
      CaptionStyleSlot slot, CaptionWritingStyle style) async {
    calls.add('slot $slot');
    if (saveError != null) throw saveError!;
    return _stored(CaptionStyleMemoryResult(
        stored: true,
        rememberEdits: memory.rememberEdits,
        slots: {...memory.slots, slot: style}));
  }

  @override
  Future<CaptionStyleMemoryResult> saveSettings(
      {required bool rememberEdits}) async {
    calls.add('settings $rememberEdits');
    if (saveError != null) throw saveError!;
    return _stored(CaptionStyleMemoryResult(
        stored: true, rememberEdits: rememberEdits, slots: memory.slots));
  }

  @override
  Future<CaptionStyleMemoryResult> importLegacy(
      CaptionStyleSlot slot, CaptionWritingStyleProfile profile) async {
    calls.add('import $slot');
    imports.add((slot, profile));
    if (memory.stored) return memory;
    return _stored(CaptionStyleMemoryResult(
        stored: true,
        rememberEdits: profile.rememberEdits,
        slots: {slot: profile.style}));
  }
}

AuthSession _session(String owner) =>
    AuthSession.authenticated(userId: owner, idToken: 'token-$owner');

void main() {
  late SharedPreferences preferences;
  late PostDeeAuthSessionStore sessions;
  late SharedPreferencesCaptionWritingStyleStore phone;

  Future<void> start(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    preferences = await SharedPreferences.getInstance();
    sessions = PostDeeAuthSessionStore(initialSession: _session('a'));
    phone = SharedPreferencesCaptionWritingStyleStore(
        preferences: preferences, sessionStore: sessions);
  }

  AccountCaptionWritingStyleStore account(_FakeApi api) =>
      AccountCaptionWritingStyleStore(
          api: api, phone: phone, sessionStore: sessions);

  String legacy(CaptionWritingStyleProfile profile) =>
      jsonEncode(profile.toJson());

  const oldPhoneCopy = CaptionWritingStyleProfile(
    style: CaptionWritingStyle(
        tone: CaptionWritingTone.friendly, examples: ['แคปชั่นเก่าของฉัน']),
    rememberEdits: false,
  );

  group('phone copy', () {
    test('the older copy becomes the first slot used; others start empty',
        () async {
      await start({'postdee.caption_writing_style.v1.a': legacy(oldPhoneCopy)});
      final first = await phone.load('a', slot: _thai);
      expect(first.style.examples, ['แคปชั่นเก่าของฉัน']);
      expect(first.style.tone, CaptionWritingTone.friendly);
      expect(first.rememberEdits, isFalse);
      expect(first.storedOnAccount, isFalse);
      final other = await phone.load('a', slot: _setTwo);
      expect(other.style.examples, isEmpty);
      // The switch belongs to the account, not to one slot.
      expect(other.rememberEdits, isFalse);
      expect((await phone.load('a', slot: _thai)).style.examples,
          ['แคปชั่นเก่าของฉัน']);
    });

    test('saving one slot keeps every other slot', () async {
      await start({});
      await phone.save(
          'a',
          const CaptionWritingStyleProfile(
              style: CaptionWritingStyle(examples: ['ไทย'])),
          slot: _thai);
      await phone.save(
          'a',
          const CaptionWritingStyleProfile(
              style: CaptionWritingStyle(
                  examples: ['บัญชีสอง'], pinnedExamples: ['บัญชีสอง'])),
          slot: _setTwo);
      expect((await phone.load('a', slot: _thai)).style.examples, ['ไทย']);
      final two = await phone.load('a', slot: _setTwo);
      expect(two.style.examples, ['บัญชีสอง']);
      expect(two.style.pinnedExamples, ['บัญชีสอง']);
    });

    test('account deletion clears every copy of that account only', () async {
      await start({
        'postdee.caption_writing_style.v1.a': legacy(oldPhoneCopy),
        'postdee.caption_writing_style.v1.b': legacy(oldPhoneCopy),
      });
      final api = _FakeApi();
      await account(api).load('a', slot: _thai);
      expect(preferences.getKeys(),
          containsAll(['postdee.caption_style_memory.v2.a']));
      await phone.clearForDeletedAccount('a');
      expect(preferences.getKeys(), {'postdee.caption_writing_style.v1.b'});
    });
  });

  group('account copy', () {
    test('the first load uploads the older phone copy once', () async {
      await start({'postdee.caption_writing_style.v1.a': legacy(oldPhoneCopy)});
      final api = _FakeApi();
      final store = account(api);
      final profile = await store.load('a', slot: _thai);
      expect(api.imports.single.$1, _thai);
      expect(api.imports.single.$2.style.examples, ['แคปชั่นเก่าของฉัน']);
      expect(profile.style.examples, ['แคปชั่นเก่าของฉัน']);
      expect(profile.rememberEdits, isFalse);
      expect(profile.storedOnAccount, isTrue);
      // A fresh store (another app start) does not upload again.
      api.memory = const CaptionStyleMemoryResult(
          stored: false, rememberEdits: true, slots: {});
      await account(api).load('a', slot: _thai);
      expect(api.imports, hasLength(1));
    });

    test('an account that already has a copy keeps it and other slots',
        () async {
      await start({});
      final api = _FakeApi()
        ..memory = CaptionStyleMemoryResult(
            stored: true,
            rememberEdits: true,
            slots: {
              _thai: const CaptionWritingStyle(examples: ['จากอีกเครื่อง'])
            });
      final profile = await account(api).load('a', slot: _thai);
      expect(api.imports, isEmpty);
      expect(profile.style.examples, ['จากอีกเครื่อง']);
      expect((await account(api).load('a', slot: _setTwo)).style.examples,
          isEmpty);
    });

    test('saving sends only what changed', () async {
      await start({});
      final api = _FakeApi();
      final store = account(api);
      final loaded = await store.load('a', slot: _thai);
      api.calls.clear();
      final edited = loaded.withAddedExample('ของฉันเอง');
      await store.save('a', edited, slot: _thai);
      expect(api.calls, ['slot 1|th']);
      api.calls.clear();
      await store.save('a', edited.copyWith(rememberEdits: false),
          slot: _thai);
      expect(api.calls, ['settings false']);
      final fresh = await account(api).load('a', slot: _thai);
      expect(fresh.style.examples, ['ของฉันเอง']);
      expect(fresh.rememberEdits, isFalse);
    });

    test('an API without the account copy keeps the phone copy', () async {
      await start({'postdee.caption_writing_style.v1.a': legacy(oldPhoneCopy)});
      final api = _FakeApi()
        ..loadError = const ApiException('Not found', statusCode: 404);
      final store = account(api);
      final profile = await store.load('a', slot: _thai);
      expect(profile.style.examples, ['แคปชั่นเก่าของฉัน']);
      expect(profile.storedOnAccount, isFalse);
      await store.save('a', profile.withAddedExample('เครื่องนี้'),
          slot: _thai);
      expect(api.calls, ['load']);
      expect((await phone.load('a', slot: _thai)).style.examples,
          ['เครื่องนี้', 'แคปชั่นเก่าของฉัน']);
    });

    test('offline loads read the last account copy and saving fails',
        () async {
      await start({});
      final api = _FakeApi()
        ..memory = CaptionStyleMemoryResult(
            stored: true,
            rememberEdits: true,
            slots: {
              _thai: const CaptionWritingStyle(examples: ['บนบัญชี'])
            });
      await account(api).load('a', slot: _thai);
      api
        ..loadError = const SocketException('offline')
        ..saveError = const SocketException('offline');
      final store = account(api);
      final offline = await store.load('a', slot: _thai);
      expect(offline.style.examples, ['บนบัญชี']);
      // Good for writing captions, never saved back over the account copy.
      expect(offline.provisional, isTrue);
      await expectLater(
          store.save('a', offline.withAddedExample('ไม่ถึงเซิร์ฟเวอร์'),
              slot: _thai),
          throwsA(isA<SocketException>()));
      // Nothing was kept only on this phone.
      expect((await store.load('a', slot: _thai)).style.examples, ['บนบัญชี']);
    });

    test('offline before any account copy reads this phone\'s own copy',
        () async {
      await start({'postdee.caption_writing_style.v1.a': legacy(oldPhoneCopy)});
      final api = _FakeApi()..loadError = const SocketException('offline');
      final offline = await account(api).load('a', slot: _thai);
      expect(offline.style.examples, ['แคปชั่นเก่าของฉัน']);
      expect(offline.provisional, isTrue);
      // Back online, the older copy still reaches the account once.
      api.loadError = null;
      final online = await account(api).load('a', slot: _thai);
      expect(online.provisional, isFalse);
      expect(online.style.examples, ['แคปชั่นเก่าของฉัน']);
      expect(api.imports, hasLength(1));
    });

    test('a second phone adds its examples where there is room', () async {
      await start({'postdee.caption_writing_style.v1.a': legacy(oldPhoneCopy)});
      final api = _FakeApi()
        ..memory = CaptionStyleMemoryResult(
            stored: true,
            rememberEdits: true,
            slots: {
              _thai: const CaptionWritingStyle(
                  tone: CaptionWritingTone.playful,
                  examples: ['จากเครื่องแรก'],
                  pinnedExamples: ['จากเครื่องแรก'])
            });
      final profile = await account(api).load('a', slot: _thai);
      expect(api.imports, isEmpty);
      expect(profile.style.examples, ['จากเครื่องแรก', 'แคปชั่นเก่าของฉัน']);
      // The account's choices and pins stay.
      expect(profile.style.tone, CaptionWritingTone.playful);
      expect(profile.style.pinnedExamples, ['จากเครื่องแรก']);
      // This phone had remembering off; that choice wins.
      expect(profile.rememberEdits, isFalse);
      api.calls.clear();
      await account(api).load('a', slot: _thai);
      expect(api.calls, ['load'], reason: 'nothing to bring the second time');
    });

    test('slots saved while the API had no account copy reach it later',
        () async {
      await start({});
      final api = _FakeApi()
        ..loadError = const ApiException('Not found', statusCode: 404);
      final before = account(api);
      await before.load('a', slot: _setTwo);
      await before.save(
          'a',
          const CaptionWritingStyleProfile(
              style: CaptionWritingStyle(
                  examples: ['ตอนยังไม่มีบนบัญชี'],
                  pinnedExamples: ['ตอนยังไม่มีบนบัญชี'])),
          slot: _setTwo);
      // The API now has the account copy, and another phone saved first.
      api
        ..loadError = null
        ..memory = CaptionStyleMemoryResult(
            stored: true,
            rememberEdits: true,
            slots: {
              _thai: const CaptionWritingStyle(examples: ['อีกเครื่อง'])
            });
      final store = account(api);
      final two = await store.load('a', slot: _setTwo);
      expect(two.style.examples, ['ตอนยังไม่มีบนบัญชี']);
      expect(two.style.pinnedExamples, ['ตอนยังไม่มีบนบัญชี']);
      expect((await store.load('a', slot: _thai)).style.examples,
          ['อีกเครื่อง']);
    });

    test('a sign-in change during a load never returns another account',
        () async {
      await start({});
      final api = _FakeApi()..loadGate = Completer<void>();
      final loading = account(api).load('a', slot: _thai);
      final assertion =
          expectLater(loading, throwsA(isA<AuthSessionChangedException>()));
      sessions.signIn(_session('b'));
      api.loadGate!.complete();
      await assertion;
      expect(api.imports, isEmpty);
    });
  });
}
