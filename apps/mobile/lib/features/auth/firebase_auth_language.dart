import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:flutter/foundation.dart';

import '../../core/localization/language_controller.dart';
import '../../core/localization/postdee_ui_languages.dart';

/// Sets the language of the messages Firebase sends.
typedef FirebaseAuthLanguageSetter = Future<void> Function(String languageCode);

/// Firebase's language tag for an interface language code.
///
/// Firebase writes the password reset email, the email verification email
/// and the phone sign-in SMS in this language. It knows Filipino as `fil`
/// and has regional templates for Latin-American Spanish and Brazilian
/// Portuguese, which are the variants the app is written in. A code the app
/// does not offer gets English, the app's own fallback.
String firebaseAuthLanguageCode(String languageCode) =>
    switch (postDeeUiLanguageFor(languageCode)?.code) {
      null => 'en',
      'tl' => 'fil',
      'es' => 'es-419',
      'pt' => 'pt-BR',
      final code => code,
    };

/// Keeps the language of Firebase's emails and SMS codes in step with the
/// app's interface language (2026-12-17).
///
/// Before this, the app never told Firebase which language a member uses, so
/// every member got the project's template language (English). The language
/// lives only in this app session, so start-up calls this once Firebase is
/// ready; it sends the current language at once and again on every change.
/// A refused update is not shown to anyone: the message still goes out, in
/// the template language, and the next change or notification tries again.
/// Returns a function that stops following the controller.
VoidCallback followAppLanguageInFirebaseAuth(
  PostDeeLanguageController controller, {
  FirebaseAuthLanguageSetter? setLanguageCode,
}) {
  final setter = setLanguageCode ??
      (code) => firebase_auth.FirebaseAuth.instance.setLanguageCode(code);
  String? applied;

  Future<void> send(String code) async {
    try {
      await setter(code);
    } catch (_) {
      if (applied == code) applied = null;
    }
  }

  void apply() {
    final languageCode = controller.locale?.languageCode;
    if (languageCode == null) return;
    final code = firebaseAuthLanguageCode(languageCode);
    if (code == applied) return;
    applied = code;
    unawaited(send(code));
  }

  apply();
  controller.addListener(apply);
  return () => controller.removeListener(apply);
}
