import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/auth/auth_session.dart';
import '../../core/models/caption_writing_style.dart';
import '../../core/network/postdee_api_client.dart';

/// The AI caption writing style of one account, one saved style per
/// [CaptionStyleSlot] (account set and caption language).
abstract interface class CaptionWritingStyleStore {
  Future<CaptionWritingStyleProfile> load(String ownerUserId,
      {CaptionStyleSlot slot = CaptionStyleSlot.initial});
  Future<void> save(String ownerUserId, CaptionWritingStyleProfile profile,
      {CaptionStyleSlot slot = CaptionStyleSlot.initial});
  Future<void> clear(String ownerUserId);
}

/// The phone copy. Version 1 (one style per account, written by builds
/// before 2026-11-22) is read once and becomes the style of the first slot
/// used; version 2 keeps every slot. Version 2 also holds the last account
/// copy so the style still works offline.
class SharedPreferencesCaptionWritingStyleStore
    implements CaptionWritingStyleStore {
  const SharedPreferencesCaptionWritingStyleStore({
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
  static final Map<String, Future<void>> _ownerMutationTails = {};

  AuthSession get _session =>
      (_sessionStore ?? PostDeeAuthSessionStore.instance).session;
  String _key(String owner) =>
      'postdee.caption_writing_style.v1.${Uri.encodeComponent(owner)}';
  String _memoryKey(String owner) =>
      'postdee.caption_style_memory.v2.${Uri.encodeComponent(owner)}';
  String _importedKey(String owner) =>
      'postdee.caption_style_memory.imported.${Uri.encodeComponent(owner)}';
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

  Future<void> _serializeOwnerMutation(
    String owner,
    Future<void> Function() mutation,
  ) {
    final previous = _ownerMutationTails[owner] ?? Future<void>.value();
    final operation = previous.then((_) => mutation());
    // A failed write must not prevent a later clear from reaching storage.
    final tail =
        operation.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    _ownerMutationTails[owner] = tail;
    return operation.whenComplete(() {
      if (identical(_ownerMutationTails[owner], tail)) {
        _ownerMutationTails.remove(owner);
      }
    });
  }

  Map<String, Object?>? _readJson(SharedPreferences preferences, String key) {
    final value = preferences.getString(key);
    if (value == null) return null;
    try {
      final json = jsonDecode(value);
      return json is Map ? Map<String, Object?>.from(json) : null;
    } on FormatException {
      return null;
    }
  }

  /// The version 1 copy, or null when this phone never saved one.
  Future<CaptionWritingStyleProfile?> loadLegacy(String ownerUserId) async {
    final generation = _deletionGeneration;
    _requireOwner(ownerUserId, generation);
    final preferences = await _activePreferences;
    _requireOwner(ownerUserId, generation);
    final json = _readJson(preferences, _key(ownerUserId));
    if (json == null) return null;
    try {
      return CaptionWritingStyleProfile.fromJson(json);
    } on TypeError {
      return null;
    }
  }

  /// The phone's slots and whether they mirror the account copy.
  Future<({CaptionStyleMemoryResult memory, bool fromAccount})?> _readMemory(
      SharedPreferences preferences, String owner) async {
    final json = _readJson(preferences, _memoryKey(owner));
    if (json == null || json['version'] != 2) return null;
    final memory = CaptionStyleMemoryResult.tryParse(json['memory']);
    if (memory == null) return null;
    return (memory: memory, fromAccount: json['fromAccount'] == true);
  }

  Future<void> _writeMemory(SharedPreferences preferences, String owner,
      CaptionStyleMemoryResult memory,
      {required bool fromAccount, required int generation}) async {
    final value = jsonEncode({
      'version': 2,
      'fromAccount': fromAccount,
      'memory': memory.toJson(),
    });
    await _serializeOwnerMutation(owner, () async {
      _requireOwner(owner, generation);
      if (!await preferences.setString(_memoryKey(owner), value)) {
        throw StateError('Caption writing style could not be saved');
      }
      _requireOwner(owner, generation);
    });
  }

  /// The phone's slots; built from the version 1 copy the first time, which
  /// then belongs to [slot].
  Future<CaptionStyleMemoryResult> _phoneMemory(SharedPreferences preferences,
      String owner, CaptionStyleSlot slot, int generation) async {
    final stored = await _readMemory(preferences, owner);
    if (stored != null) return stored.memory;
    final legacyJson = _readJson(preferences, _key(owner));
    CaptionWritingStyleProfile? legacy;
    if (legacyJson != null) {
      try {
        legacy = CaptionWritingStyleProfile.fromJson(legacyJson);
      } on TypeError {
        legacy = null;
      }
    }
    final memory = CaptionStyleMemoryResult(
      stored: legacy != null,
      rememberEdits: legacy?.rememberEdits ?? true,
      slots: {if (legacy != null) slot: legacy.style},
    );
    if (legacy != null) {
      await _writeMemory(preferences, owner, memory,
          fromAccount: false, generation: generation);
    }
    return memory;
  }

  @override
  Future<CaptionWritingStyleProfile> load(String ownerUserId,
      {CaptionStyleSlot slot = CaptionStyleSlot.initial}) async {
    final generation = _deletionGeneration;
    _requireOwner(ownerUserId, generation);
    final preferences = await _activePreferences;
    _requireOwner(ownerUserId, generation);
    final memory =
        await _phoneMemory(preferences, ownerUserId, slot, generation);
    return memory.profileFor(slot, storedOnAccount: false);
  }

  @override
  Future<void> save(String ownerUserId, CaptionWritingStyleProfile profile,
      {CaptionStyleSlot slot = CaptionStyleSlot.initial}) async {
    final generation = _deletionGeneration;
    _requireOwner(ownerUserId, generation);
    final preferences = await _activePreferences;
    _requireOwner(ownerUserId, generation);
    final memory =
        await _phoneMemory(preferences, ownerUserId, slot, generation);
    await _writeMemory(
        preferences, ownerUserId, memory.withSlot(slot, profile),
        fromAccount: false, generation: generation);
  }

  /// The last account copy this phone saw, or null.
  Future<CaptionStyleMemoryResult?> readAccountCopy(String ownerUserId) async {
    final generation = _deletionGeneration;
    _requireOwner(ownerUserId, generation);
    final preferences = await _activePreferences;
    _requireOwner(ownerUserId, generation);
    final stored = await _readMemory(preferences, ownerUserId);
    return stored != null && stored.fromAccount ? stored.memory : null;
  }

  Future<void> writeAccountCopy(
      String ownerUserId, CaptionStyleMemoryResult memory) async {
    final generation = _deletionGeneration;
    _requireOwner(ownerUserId, generation);
    final preferences = await _activePreferences;
    _requireOwner(ownerUserId, generation);
    await _writeMemory(preferences, ownerUserId, memory,
        fromAccount: true, generation: generation);
  }

  Future<bool> wasImported(String ownerUserId) async {
    final generation = _deletionGeneration;
    _requireOwner(ownerUserId, generation);
    final preferences = await _activePreferences;
    _requireOwner(ownerUserId, generation);
    return preferences.getBool(_importedKey(ownerUserId)) == true;
  }

  Future<void> markImported(String ownerUserId) async {
    final generation = _deletionGeneration;
    _requireOwner(ownerUserId, generation);
    final preferences = await _activePreferences;
    await _serializeOwnerMutation(ownerUserId, () async {
      _requireOwner(ownerUserId, generation);
      await preferences.setBool(_importedKey(ownerUserId), true);
    });
  }

  Future<void> _removeAll(SharedPreferences preferences, String owner,
      String failure, void Function() check) async {
    for (final key in [_key(owner), _memoryKey(owner), _importedKey(owner)]) {
      check();
      if (!await preferences.remove(key)) throw StateError(failure);
    }
    check();
  }

  @override
  Future<void> clear(String ownerUserId) async {
    _requireOwner(ownerUserId, _deletionGeneration);
    final generation = ++_deletionGeneration;
    final preferences = await _activePreferences;
    _requireOwner(ownerUserId, generation);
    await _serializeOwnerMutation(
        ownerUserId,
        () => _removeAll(
            preferences,
            ownerUserId,
            'Caption writing style could not be cleared',
            () => _requireOwner(ownerUserId, generation)));
  }

  /// Called only after account DELETE succeeds, with the owner captured before
  /// the request. The auth session may already have been revoked by that point.
  /// The account copy goes with the account on the server.
  Future<void> clearForDeletedAccount(String capturedOwnerUserId) async {
    if (capturedOwnerUserId.trim().isEmpty) {
      throw ArgumentError.value(capturedOwnerUserId, 'capturedOwnerUserId');
    }
    _deletionGeneration++;
    final preferences = await _activePreferences;
    await _serializeOwnerMutation(
        capturedOwnerUserId,
        () => _removeAll(preferences, capturedOwnerUserId,
            'Deleted account caption writing style could not be cleared',
            () {}));
  }
}

/// The calls the account copy needs, so tests can answer without a server.
abstract interface class CaptionStyleMemoryApi {
  Future<CaptionStyleMemoryResult> load();
  Future<CaptionStyleMemoryResult> saveSlot(
      CaptionStyleSlot slot, CaptionWritingStyle style);
  Future<CaptionStyleMemoryResult> saveSettings({required bool rememberEdits});
  Future<CaptionStyleMemoryResult> importLegacy(
      CaptionStyleSlot slot, CaptionWritingStyleProfile profile);
}

class PostDeeCaptionStyleMemoryApi implements CaptionStyleMemoryApi {
  const PostDeeCaptionStyleMemoryApi(this.client);

  final PostDeeApiClient client;

  @override
  Future<CaptionStyleMemoryResult> load() => client.loadCaptionStyleMemory();

  @override
  Future<CaptionStyleMemoryResult> saveSlot(
          CaptionStyleSlot slot, CaptionWritingStyle style) =>
      client.saveCaptionStyleSlot(slot, style);

  @override
  Future<CaptionStyleMemoryResult> saveSettings(
          {required bool rememberEdits}) =>
      client.saveCaptionStyleSettings(rememberEdits: rememberEdits);

  @override
  Future<CaptionStyleMemoryResult> importLegacy(
          CaptionStyleSlot slot, CaptionWritingStyleProfile profile) =>
      client.importCaptionStyleMemory(slot, profile);
}

/// Keeps the style with the PostDee account so another phone or a reinstall
/// gets it back (owner decision 2026-11-22). The first load uploads this
/// phone's older copy once. An API without the account copy (404) keeps the
/// style on this phone as before; a network failure reads the last account
/// copy this phone saw, and saving then fails so nothing is lost silently.
class AccountCaptionWritingStyleStore implements CaptionWritingStyleStore {
  AccountCaptionWritingStyleStore({
    required this.api,
    this.phone = const SharedPreferencesCaptionWritingStyleStore(),
    PostDeeAuthSessionStore? sessionStore,
  }) : _sessionStore = sessionStore;

  final CaptionStyleMemoryApi api;
  final SharedPreferencesCaptionWritingStyleStore phone;
  final PostDeeAuthSessionStore? _sessionStore;
  final Map<String, CaptionStyleMemoryResult> _accountCopies = {};
  final Set<String> _phoneOnlyOwners = {};

  void _requireOwner(String owner) {
    final session = (_sessionStore ?? PostDeeAuthSessionStore.instance).session;
    if (owner.isEmpty ||
        !session.isSignedIn ||
        session.stableUserId != owner) {
      throw const AuthSessionChangedException();
    }
  }

  static bool _missingRoute(Object error) =>
      error is ApiException && error.statusCode == 404;

  Future<void> _remember(String owner, CaptionStyleMemoryResult memory) async {
    _accountCopies[owner] = memory;
    try {
      await phone.writeAccountCopy(owner, memory);
    } on AuthSessionChangedException {
      rethrow;
    } catch (_) {
      // The offline copy is a convenience; the account copy is saved.
    }
  }

  @override
  Future<CaptionWritingStyleProfile> load(String ownerUserId,
      {CaptionStyleSlot slot = CaptionStyleSlot.initial}) async {
    _requireOwner(ownerUserId);
    if (_phoneOnlyOwners.contains(ownerUserId)) {
      return phone.load(ownerUserId, slot: slot);
    }
    try {
      var memory = await api.load();
      _requireOwner(ownerUserId);
      if (!memory.stored && !await phone.wasImported(ownerUserId)) {
        final legacy = await phone.loadLegacy(ownerUserId);
        if (legacy != null) {
          memory = await api.importLegacy(slot, legacy);
          _requireOwner(ownerUserId);
        }
        await phone.markImported(ownerUserId);
      }
      await _remember(ownerUserId, memory);
      return memory.profileFor(slot);
    } on AuthSessionChangedException {
      rethrow;
    } catch (error) {
      if (_missingRoute(error)) {
        _phoneOnlyOwners.add(ownerUserId);
        return phone.load(ownerUserId, slot: slot);
      }
      final cached = await phone.readAccountCopy(ownerUserId);
      if (cached == null) rethrow;
      _accountCopies[ownerUserId] = cached;
      return cached.profileFor(slot);
    }
  }

  @override
  Future<void> save(String ownerUserId, CaptionWritingStyleProfile profile,
      {CaptionStyleSlot slot = CaptionStyleSlot.initial}) async {
    _requireOwner(ownerUserId);
    if (_phoneOnlyOwners.contains(ownerUserId)) {
      return phone.save(ownerUserId, profile, slot: slot);
    }
    try {
      final known = _accountCopies[ownerUserId];
      final knownStyle = known?.slots[slot];
      var memory = known;
      if (knownStyle == null ||
          jsonEncode(knownStyle.toStoredJson()) !=
              jsonEncode(profile.style.toStoredJson())) {
        memory = await api.saveSlot(slot, profile.style);
        _requireOwner(ownerUserId);
      }
      if (memory == null || memory.rememberEdits != profile.rememberEdits) {
        memory = await api.saveSettings(rememberEdits: profile.rememberEdits);
        _requireOwner(ownerUserId);
      }
      await _remember(ownerUserId, memory);
    } on AuthSessionChangedException {
      rethrow;
    } catch (error) {
      if (!_missingRoute(error)) rethrow;
      _phoneOnlyOwners.add(ownerUserId);
      await phone.save(ownerUserId, profile, slot: slot);
    }
  }

  @override
  Future<void> clear(String ownerUserId) async {
    _accountCopies.remove(ownerUserId);
    await phone.clear(ownerUserId);
  }
}
