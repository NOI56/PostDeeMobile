import 'package:shared_preferences/shared_preferences.dart';

/// Remembers, per signed-in account on this device, that the seller has
/// opened the AI caption settings from the first-visit guide on the caption
/// step, or closed it with "Got it" (2026-12-21). Until then the guide
/// covers the step (owner decision 2026-11-22), so a new seller learns that
/// language, writing style and extra instructions can be set there.
abstract interface class CaptionSettingsGuideStore {
  Future<bool> hasSeen(String ownerUserId);
  Future<void> markSeen(String ownerUserId);
}

class SharedPreferencesCaptionSettingsGuideStore
    implements CaptionSettingsGuideStore {
  const SharedPreferencesCaptionSettingsGuideStore({
    Future<SharedPreferences> Function()? loadPreferences,
  }) : _loadPreferences = loadPreferences;

  final Future<SharedPreferences> Function()? _loadPreferences;

  static String _key(String owner) =>
      'postdee.caption_settings_guide.v1.${Uri.encodeComponent(owner)}';

  Future<SharedPreferences> _preferences() =>
      (_loadPreferences ?? SharedPreferences.getInstance)();

  /// An empty owner counts as seen: the guide is only for a known account.
  @override
  Future<bool> hasSeen(String ownerUserId) async {
    if (ownerUserId.isEmpty) return true;
    return (await _preferences()).getBool(_key(ownerUserId)) ?? false;
  }

  @override
  Future<void> markSeen(String ownerUserId) async {
    if (ownerUserId.isEmpty) return;
    await (await _preferences()).setBool(_key(ownerUserId), true);
  }

  /// Called only after account DELETE succeeds, with the owner captured
  /// before the request.
  Future<void> clearForDeletedAccount(String capturedOwnerUserId) async {
    if (capturedOwnerUserId.trim().isEmpty) return;
    await (await _preferences()).remove(_key(capturedOwnerUserId));
  }
}

/// Test-only replacement for the default store. Release builds ignore it.
CaptionSettingsGuideStore? debugCaptionSettingsGuideStoreOverride;

CaptionSettingsGuideStore resolveCaptionSettingsGuideStore(
    CaptionSettingsGuideStore? store) {
  if (store != null) return store;
  CaptionSettingsGuideStore? override;
  assert(() {
    override = debugCaptionSettingsGuideStoreOverride;
    return true;
  }());
  return override ?? const SharedPreferencesCaptionSettingsGuideStore();
}
