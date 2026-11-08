import 'package:shared_preferences/shared_preferences.dart';

import '../../core/auth/auth_session.dart';
import '../../core/network/postdee_api_client.dart';

/// Remembers the last AI caption mode (Standard or Smart) per signed-in
/// account on this device. First use, unknown values and read failures are
/// Standard, so a broken preference never blocks or overcharges generation.
abstract interface class CaptionTierStore {
  Future<String> load(String ownerUserId);
  Future<void> save(String ownerUserId, String tier);
}

class SharedPreferencesCaptionTierStore implements CaptionTierStore {
  const SharedPreferencesCaptionTierStore({
    SharedPreferences? preferences,
    PostDeeAuthSessionStore? sessionStore,
    Future<SharedPreferences> Function()? loadPreferences,
  })  : _preferences = preferences,
        _sessionStore = sessionStore,
        _loadPreferences = loadPreferences;

  final SharedPreferences? _preferences;
  final PostDeeAuthSessionStore? _sessionStore;
  final Future<SharedPreferences> Function()? _loadPreferences;
  static int _deletionGeneration = 0;

  AuthSession get _session =>
      (_sessionStore ?? PostDeeAuthSessionStore.instance).session;
  String _key(String owner) =>
      'postdee.caption_tier.v1.${Uri.encodeComponent(owner)}';
  Future<SharedPreferences> get _activePreferences async =>
      _preferences ??
      await (_loadPreferences ?? SharedPreferences.getInstance)();

  void _requireOwner(String owner, int deletionGeneration) {
    if (owner.isEmpty ||
        !_session.isSignedIn ||
        _session.stableUserId != owner ||
        deletionGeneration != _deletionGeneration) {
      throw const AuthSessionChangedException();
    }
  }

  @override
  Future<String> load(String ownerUserId) async {
    final generation = _deletionGeneration;
    _requireOwner(ownerUserId, generation);
    final preferences = await _activePreferences;
    _requireOwner(ownerUserId, generation);
    return preferences.getString(_key(ownerUserId)) == captionTierSmart
        ? captionTierSmart
        : captionTierStandard;
  }

  @override
  Future<void> save(String ownerUserId, String tier) async {
    final generation = _deletionGeneration;
    _requireOwner(ownerUserId, generation);
    final preferences = await _activePreferences;
    _requireOwner(ownerUserId, generation);
    final value = tier == captionTierSmart ? captionTierSmart : captionTierStandard;
    if (!await preferences.setString(_key(ownerUserId), value)) {
      throw StateError('Caption mode could not be saved');
    }
  }

  /// Called only after account DELETE succeeds, with the owner captured before
  /// the request. The auth session may already have been revoked by that point.
  Future<void> clearForDeletedAccount(String capturedOwnerUserId) async {
    if (capturedOwnerUserId.trim().isEmpty) {
      throw ArgumentError.value(capturedOwnerUserId, 'capturedOwnerUserId');
    }
    _deletionGeneration++;
    final preferences = await _activePreferences;
    await preferences.remove(_key(capturedOwnerUserId));
  }
}
