import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../platforms/social_platform.dart';

/// Remembers, per signed-in account on this device, which channels the
/// seller last asked AI to write separate captions for (owner request
/// 2026-12-11). Each channel keeps its own last answer: a channel the seller
/// ticked is ticked again next time, one they left out stays out, and a
/// channel that was not offered last time keeps its older answer.
abstract interface class CaptionAiTargetMemoryStore {
  /// The last answer per channel; empty when the seller has never chosen.
  Future<Map<SocialPlatform, bool>> load(String ownerUserId);

  /// Records [choices] (channel offered -> ticked) over the older answers.
  Future<void> remember(String ownerUserId, Map<SocialPlatform, bool> choices);
}

class SharedPreferencesCaptionAiTargetMemoryStore
    implements CaptionAiTargetMemoryStore {
  const SharedPreferencesCaptionAiTargetMemoryStore({
    Future<SharedPreferences> Function()? loadPreferences,
  }) : _loadPreferences = loadPreferences;

  final Future<SharedPreferences> Function()? _loadPreferences;

  static String _key(String owner) =>
      'postdee.caption_ai_targets.v1.${Uri.encodeComponent(owner)}';

  Future<SharedPreferences> _preferences() =>
      (_loadPreferences ?? SharedPreferences.getInstance)();

  /// Unknown channels and broken values are skipped, so a damaged
  /// preference only means nothing is ticked in advance.
  static Map<SocialPlatform, bool> _decode(String? raw) {
    if (raw == null || raw.isEmpty) return const {};
    Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException {
      return const {};
    }
    if (json is! Map) return const {};
    final choices = <SocialPlatform, bool>{};
    for (final platform in SocialPlatform.values) {
      final value = json[platform.apiValue];
      if (value is bool) choices[platform] = value;
    }
    return choices;
  }

  @override
  Future<Map<SocialPlatform, bool>> load(String ownerUserId) async {
    if (ownerUserId.isEmpty) return const {};
    return _decode((await _preferences()).getString(_key(ownerUserId)));
  }

  @override
  Future<void> remember(
      String ownerUserId, Map<SocialPlatform, bool> choices) async {
    if (ownerUserId.isEmpty || choices.isEmpty) return;
    final preferences = await _preferences();
    final merged = {
      ..._decode(preferences.getString(_key(ownerUserId))),
      ...choices,
    };
    await preferences.setString(_key(ownerUserId), jsonEncode({
      for (final platform in SocialPlatform.values)
        if (merged[platform] case final ticked?) platform.apiValue: ticked,
    }));
  }

  /// Called only after account DELETE succeeds, with the owner captured
  /// before the request.
  Future<void> clearForDeletedAccount(String capturedOwnerUserId) async {
    if (capturedOwnerUserId.trim().isEmpty) return;
    await (await _preferences()).remove(_key(capturedOwnerUserId));
  }
}

/// Test-only replacement for the default store. Release builds ignore it.
CaptionAiTargetMemoryStore? debugCaptionAiTargetMemoryStoreOverride;

CaptionAiTargetMemoryStore resolveCaptionAiTargetMemoryStore() {
  CaptionAiTargetMemoryStore? override;
  assert(() {
    override = debugCaptionAiTargetMemoryStoreOverride;
    return true;
  }());
  return override ?? const SharedPreferencesCaptionAiTargetMemoryStore();
}

/// The channels ticked when the "choose channels for AI" sheet opens.
///
/// [offered] are the post's own channels, in display order. A channel the
/// seller has answered before keeps that answer ([remembered]); any other
/// keeps the post's current choice ([current]). A post with one channel
/// always has it ticked: there is nothing else to choose.
Set<SocialPlatform> preselectAiCaptionTargets({
  required List<SocialPlatform> offered,
  required Map<SocialPlatform, bool> remembered,
  required Set<SocialPlatform> current,
}) {
  if (offered.length == 1) return {offered.single};
  return {
    for (final platform in offered)
      if (remembered[platform] ?? current.contains(platform)) platform,
  };
}
