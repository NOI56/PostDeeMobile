import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// One account's age self-declaration on this device. Only the confirmation
/// time is kept; PostDee never asks for a date of birth.
class AgeConfirmationRecord {
  const AgeConfirmationRecord({
    required this.confirmedAt,
    required this.recordedOnServer,
  });

  final DateTime confirmedAt;

  /// False until the server has accepted the confirmation, so it is sent
  /// again the next time the app reaches the signed-in state.
  final bool recordedOnServer;

  AgeConfirmationRecord markedRecorded() => AgeConfirmationRecord(
        confirmedAt: confirmedAt,
        recordedOnServer: true,
      );
}

/// Keeps the age confirmation per signed-in account. Signing out does not
/// clear it: the confirmation belongs to the account, not the session.
abstract interface class AgeConfirmationStore {
  /// Returns null when the account has not confirmed on this device, and for
  /// unreadable or corrupt data.
  Future<AgeConfirmationRecord?> load(String ownerUserId);

  Future<void> save(String ownerUserId, AgeConfirmationRecord record);

  /// Called only after account deletion succeeds. Ordinary sign-out keeps the
  /// confirmation.
  Future<void> clearForDeletedAccount(String ownerUserId);
}

class SharedPreferencesAgeConfirmationStore implements AgeConfirmationStore {
  const SharedPreferencesAgeConfirmationStore({
    Future<SharedPreferences> Function()? loadPreferences,
  }) : _loadPreferences = loadPreferences;

  final Future<SharedPreferences> Function()? _loadPreferences;

  static String keyFor(String ownerUserId) =>
      'postdee.age_confirmation.v1.${Uri.encodeComponent(ownerUserId)}';

  Future<SharedPreferences> get _preferences =>
      (_loadPreferences ?? SharedPreferences.getInstance)();

  @override
  Future<AgeConfirmationRecord?> load(String ownerUserId) async {
    if (ownerUserId.trim().isEmpty) return null;
    try {
      final raw = (await _preferences).getString(keyFor(ownerUserId));
      if (raw == null) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, Object?> || decoded['confirmed'] != true) {
        return null;
      }
      final confirmedAt = decoded['confirmedAt'];
      final parsed =
          confirmedAt is String ? DateTime.tryParse(confirmedAt) : null;
      if (parsed == null) return null;
      return AgeConfirmationRecord(
        confirmedAt: parsed,
        recordedOnServer: decoded['recordedOnServer'] == true,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(String ownerUserId, AgeConfirmationRecord record) async {
    if (ownerUserId.trim().isEmpty) {
      throw ArgumentError.value(ownerUserId, 'ownerUserId');
    }
    final saved = await (await _preferences).setString(
      keyFor(ownerUserId),
      jsonEncode({
        'confirmed': true,
        // Stored in UTC; shown, if ever, in the member's own time zone.
        'confirmedAt': record.confirmedAt.toUtc().toIso8601String(),
        'recordedOnServer': record.recordedOnServer,
      }),
    );
    if (!saved) throw StateError('Age confirmation could not be saved');
  }

  @override
  Future<void> clearForDeletedAccount(String ownerUserId) async {
    if (ownerUserId.trim().isEmpty) {
      throw ArgumentError.value(ownerUserId, 'ownerUserId');
    }
    final removed = await (await _preferences).remove(keyFor(ownerUserId));
    if (!removed) throw StateError('Age confirmation could not be cleared');
  }
}
