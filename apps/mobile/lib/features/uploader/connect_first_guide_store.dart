import 'package:shared_preferences/shared_preferences.dart';

/// Remembers, per signed-in account on this device, that the seller has seen
/// the "start here" bubble under the channels step's status card. It shows
/// while an account has no channel connected yet (owner's pick 2026-12-21,
/// option C) and goes away for good once the seller taps "Got it" or the
/// card's "Connect" button.
abstract interface class ConnectFirstGuideStore {
  Future<bool> hasSeen(String ownerUserId);
  Future<void> markSeen(String ownerUserId);
}

class SharedPreferencesConnectFirstGuideStore
    implements ConnectFirstGuideStore {
  const SharedPreferencesConnectFirstGuideStore({
    Future<SharedPreferences> Function()? loadPreferences,
  }) : _loadPreferences = loadPreferences;

  final Future<SharedPreferences> Function()? _loadPreferences;

  static String _key(String owner) =>
      'postdee.connect_first_guide.v1.${Uri.encodeComponent(owner)}';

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
ConnectFirstGuideStore? debugConnectFirstGuideStoreOverride;

ConnectFirstGuideStore resolveConnectFirstGuideStore() {
  ConnectFirstGuideStore? override;
  assert(() {
    override = debugConnectFirstGuideStoreOverride;
    return true;
  }());
  return override ?? const SharedPreferencesConnectFirstGuideStore();
}
