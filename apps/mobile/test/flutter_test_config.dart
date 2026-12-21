import 'dart:async';

import 'package:postdee_mobile/features/captions/ai_caption_consent.dart';
import 'package:postdee_mobile/features/captions/caption_ai_target_memory_store.dart';
import 'package:postdee_mobile/features/captions/caption_episode_memory_store.dart';
import 'package:postdee_mobile/features/captions/caption_settings_guide_store.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/connect_first_guide_store.dart';
import 'package:postdee_mobile/features/uploader/long_clip_guide_store.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart'
    show debugChannelReadyToasts;
import 'package:postdee_mobile/features/uploader/uploader_step_order.dart';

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
/// The clip step's first-time guide to the long-clip actions is also seen,
/// so it does not cover a too-long clip. `uploader_long_clip_test.dart`
/// passes its own store to test the guide.
///
/// The channels step's "start here" bubble for a seller with nothing
/// connected is seen too, so it does not push the channels down.
/// `uploader_connect_first_guide_test.dart` sets its own store to test it.
///
/// The seller has never chosen channels for AI captions, so the choice
/// sheet opens with the post's own choice, as before it remembered.
/// `caption_ai_target_memory_test.dart` passes its own store to test it.
///
/// Split parts start with EP, as for a seller who never deleted it; the
/// clip-set tests in `uploader_clip_group_submission_test.dart` pass their
/// own memory to test learning it.
///
/// Create post's header may leave the channels step without its check, as
/// it could before 2026-12-10, so tests about the clip and caption steps
/// need not choose a channel first. `uploader_channels_first_test.dart`
/// turns the rule back on to test it.
///
/// Choosing a channel sets it up and says so in a toast that leaves by
/// itself (owner decision 2026-12-17). The toast is off here so it covers
/// nothing a test taps next; `uploader_channels_first_test.dart` turns it on
/// to test it.
///
/// `support/short_line_audit.dart` adds an opt-in check for text that ends on
/// a lone short line; it does nothing unless the run asks for it.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  debugAiCaptionConsentStoreOverride = const _AlreadyAgreedConsentStore();
  debugCaptionSettingsGuideStoreOverride = const _AlreadySeenGuideStore();
  debugLongClipGuideStoreOverride = const _AlreadySeenLongClipGuideStore();
  debugConnectFirstGuideStoreOverride = const _AlreadySeenConnectGuideStore();
  debugCaptionAiTargetMemoryStoreOverride = const _NoAiTargetMemoryStore();
  debugCaptionEpisodeMemoryStoreOverride = const _EpisodesOnStore();
  debugUploaderChannelsSkippable = true;
  debugChannelReadyToasts = false;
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

class _AlreadySeenLongClipGuideStore implements LongClipGuideStore {
  const _AlreadySeenLongClipGuideStore();

  @override
  Future<bool> hasSeen(String ownerUserId) async => true;

  @override
  Future<void> markSeen(String ownerUserId) async {}
}

class _AlreadySeenConnectGuideStore implements ConnectFirstGuideStore {
  const _AlreadySeenConnectGuideStore();

  @override
  Future<bool> hasSeen(String ownerUserId) async => true;

  @override
  Future<void> markSeen(String ownerUserId) async {}
}

class _NoAiTargetMemoryStore implements CaptionAiTargetMemoryStore {
  const _NoAiTargetMemoryStore();

  @override
  Future<Map<SocialPlatform, bool>> load(String ownerUserId) async => const {};

  @override
  Future<void> remember(
      String ownerUserId, Map<SocialPlatform, bool> choices) async {}
}

/// Split parts start with EP, as for a seller who never deleted it.
class _EpisodesOnStore implements CaptionEpisodeMemoryStore {
  const _EpisodesOnStore();

  @override
  Future<bool> load(String ownerUserId) async => true;

  @override
  Future<void> remember(String ownerUserId, bool addEpisodes) async {}
}
