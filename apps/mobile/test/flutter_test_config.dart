import 'dart:async';

import 'package:postdee_mobile/features/captions/ai_caption_consent.dart';
import 'package:postdee_mobile/features/captions/caption_settings_guide_store.dart';

import 'support/short_line_audit.dart';

/// Runs before every test file in this folder.
///
/// Most tests exercise AI captions after the seller has already agreed to the
/// one-time data-sharing question, so the default store answers "agreed".
/// `ai_caption_consent_test.dart` passes its own store to test the question.
///
/// Likewise most tests use the caption step after the first-visit guide to
/// the AI caption settings has been seen, so it does not cover the step.
/// `caption_settings_guide_test.dart` passes its own store to test the guide.
///
/// `support/short_line_audit.dart` adds an opt-in check for text that ends on
/// a lone short line; it does nothing unless the run asks for it.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  debugAiCaptionConsentStoreOverride = const _AlreadyAgreedConsentStore();
  debugCaptionSettingsGuideStoreOverride = const _AlreadySeenGuideStore();
  installShortLineAudit();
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

class _AlreadySeenGuideStore implements CaptionSettingsGuideStore {
  const _AlreadySeenGuideStore();

  @override
  Future<bool> hasSeen(String ownerUserId) async => true;

  @override
  Future<void> markSeen(String ownerUserId) async {}
}
