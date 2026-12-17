import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_ui_languages.dart';
import 'package:postdee_mobile/features/auth/firebase_auth_language.dart';

/// The emails and SMS codes Firebase sends for PostDee (password reset,
/// email verification, the phone sign-in code) follow the app's interface
/// language (2026-12-17). Before, the app never told Firebase the language,
/// so every member got the project's template language (English).
void main() {
  group('firebaseAuthLanguageCode', () {
    test('gives every interface language a Firebase language tag', () {
      // A new interface language must be added here on purpose
      // (docs/ADDING_A_UI_LANGUAGE.md): Firebase knows some languages only
      // by a regional tag, and an unknown tag falls back to English.
      expect({
        for (final language in postDeeUiLanguages)
          language.code: firebaseAuthLanguageCode(language.code),
      }, {
        'th': 'th',
        'en': 'en',
        'vi': 'vi',
        'tl': 'fil',
        'ja': 'ja',
        'es': 'es-419',
        'pt': 'pt-BR',
      });
    });

    test('reads aliases and ignores letter case', () {
      expect(firebaseAuthLanguageCode('fil'), 'fil');
      expect(firebaseAuthLanguageCode('PT'), 'pt-BR');
      expect(firebaseAuthLanguageCode('Es'), 'es-419');
    });

    test('falls back to English for a language the app does not offer', () {
      expect(firebaseAuthLanguageCode('ko'), 'en');
      expect(firebaseAuthLanguageCode(''), 'en');
    });
  });

  group('followAppLanguageInFirebaseAuth', () {
    test('sends the current language at once and every change after it',
        () async {
      final controller =
          PostDeeLanguageController(initialLocale: const Locale('th'));
      final sent = <String>[];

      final stop = followAppLanguageInFirebaseAuth(
        controller,
        setLanguageCode: (code) async => sent.add(code),
      );
      expect(sent, ['th']);

      await controller.setLocale(const Locale('pt'));
      await controller.setLocale(const Locale('ja'));
      expect(sent, ['th', 'pt-BR', 'ja']);

      stop();
      await controller.setLocale(const Locale('en'));
      expect(sent, ['th', 'pt-BR', 'ja']);
    });

    test('follows the saved language once it loads', () async {
      final controller = PostDeeLanguageController(
        preferenceStore: _MemoryLanguageStore(const Locale('vi')),
      );
      final sent = <String>[];
      followAppLanguageInFirebaseAuth(
        controller,
        setLanguageCode: (code) async => sent.add(code),
      );

      await controller.loadSavedLocale(preferredLocales: const []);

      expect(sent, ['th', 'vi']);
    });

    test('does not send the same language twice', () async {
      final controller =
          PostDeeLanguageController(initialLocale: const Locale('es'));
      final sent = <String>[];
      followAppLanguageInFirebaseAuth(
        controller,
        setLanguageCode: (code) async => sent.add(code),
      );

      // Choosing the language already in use still notifies nobody, and a
      // listener call with no change sends nothing.
      await controller.setLocale(const Locale('es'));
      controller.notifyListeners();

      expect(sent, ['es-419']);
    });

    test('a refused update never reaches the member and is tried again',
        () async {
      final controller =
          PostDeeLanguageController(initialLocale: const Locale('th'));
      final sent = <String>[];
      var refuse = true;
      followAppLanguageInFirebaseAuth(
        controller,
        setLanguageCode: (code) async {
          sent.add(code);
          if (refuse) throw StateError('Firebase is not ready');
        },
      );
      // Let the refused first update settle.
      await Future<void>.delayed(Duration.zero);

      refuse = false;
      controller.notifyListeners();
      await Future<void>.delayed(Duration.zero);

      expect(sent, ['th', 'th']);
    });

    test('a setter that throws at once does not stop the app', () {
      final controller =
          PostDeeLanguageController(initialLocale: const Locale('en'));

      expect(
        () => followAppLanguageInFirebaseAuth(
          controller,
          setLanguageCode: (_) => throw StateError('no Firebase app'),
        ),
        returnsNormally,
      );
    });
  });
}

class _MemoryLanguageStore implements PostDeeLanguagePreferenceStore {
  _MemoryLanguageStore(this._saved);

  Locale? _saved;

  @override
  Future<Locale?> loadLocale() async => _saved;

  @override
  Future<void> saveLocale(Locale locale) async => _saved = locale;
}
