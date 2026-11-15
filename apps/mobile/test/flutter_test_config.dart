import 'dart:async';

import 'package:postdee_mobile/features/captions/ai_caption_consent.dart';

/// Runs before every test file in this folder.
///
/// Most tests exercise AI captions after the seller has already agreed to the
/// one-time data-sharing question, so the default store answers "agreed".
/// `ai_caption_consent_test.dart` passes its own store to test the question.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  debugAiCaptionConsentStoreOverride = const _AlreadyAgreedConsentStore();
  await testMain();
}

class _AlreadyAgreedConsentStore implements AiCaptionConsentStore {
  const _AlreadyAgreedConsentStore();

  @override
  Future<bool> hasConsent(String ownerUserId) async => true;

  @override
  Future<void> saveConsent(String ownerUserId) async {}

  @override
  Future<void> withdrawConsent(String ownerUserId) async {}
}
