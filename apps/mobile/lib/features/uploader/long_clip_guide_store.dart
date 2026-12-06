import 'package:shared_preferences/shared_preferences.dart';

/// Remembers, per signed-in account on this device, that the seller has seen
/// the guide to the long-clip actions on the clip step. It shows the first
/// time an account picks a clip that is too long for a connected channel
/// (owner decision 2026-12-06), and only once.
abstract interface class LongClipGuideStore {
  Future<bool> hasSeen(String ownerUserId);
  Future<void> markSeen(String ownerUserId);
}

class SharedPreferencesLongClipGuideStore implements LongClipGuideStore {
  const SharedPreferencesLongClipGuideStore({
    Future<SharedPreferences> Function()? loadPreferences,
  }) : _loadPreferences = loadPreferences;

  final Future<SharedPreferences> Function()? _loadPreferences;

  static String _key(String owner) =>
      'postdee.long_clip_guide.v1.${Uri.encodeComponent(owner)}';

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
LongClipGuideStore? debugLongClipGuideStoreOverride;

LongClipGuideStore resolveLongClipGuideStore(LongClipGuideStore? store) {
  if (store != null) return store;
  LongClipGuideStore? override;
  assert(() {
    override = debugLongClipGuideStoreOverride;
    return true;
  }());
  return override ?? const SharedPreferencesLongClipGuideStore();
}
