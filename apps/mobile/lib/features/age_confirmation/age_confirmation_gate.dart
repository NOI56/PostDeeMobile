import 'dart:async';

import '../../core/auth/auth_session.dart';
import '../../core/monitoring/postdee_ad_measurement.dart';
import '../../core/network/postdee_api_client.dart';
import 'age_confirmation_store.dart';

typedef AgeConfirmationStatusLoader = Future<AgeConfirmationStatusResult>
    Function(AuthSessionBinding session);
typedef AgeConfirmationSender = Future<AgeConfirmationStatusResult> Function(
    AuthSessionBinding session);

/// Told each time a signed-in account passes the gate. [newAccount] is true
/// when the member has just confirmed on the age screen, which happens once
/// for a new account.
typedef AdultMemberListener = void Function({required bool newAccount});

enum AgeConfirmationDecision { confirmed, required }

/// Decides whether a signed-in account must see the age confirmation screen,
/// and records a confirmation locally first and on the server in the
/// background. Server failures never block the member or bring the screen
/// back; they are retried the next time the app reaches the signed-in state.
///
/// Create one per app run: it remembers, for that run, that an older server
/// has no age confirmation route.
class AgeConfirmationGate {
  AgeConfirmationGate({
    required AgeConfirmationStore store,
    required AgeConfirmationStatusLoader loadStatus,
    required AgeConfirmationSender sendConfirmation,
    this.serverCheckTimeout = const Duration(seconds: 6),
    DateTime Function()? clock,
    AdultMemberListener? onAdultMember,
  })  : _store = store,
        _loadStatus = loadStatus,
        _sendConfirmation = sendConfirmation,
        _clock = clock ?? DateTime.now,
        _onAdultMember = onAdultMember;

  /// The real app's gate: SharedPreferences plus the PostDee API, with every
  /// request bound to the session it was started for. A member who passes it
  /// starts the TikTok ad measurement of store builds that have one.
  factory AgeConfirmationGate.standard() => AgeConfirmationGate(
        store: const SharedPreferencesAgeConfirmationStore(),
        loadStatus: (session) =>
            PostDeeApiClient(sessionBinding: session).loadAgeConfirmation(),
        sendConfirmation: (session) =>
            PostDeeApiClient(sessionBinding: session).confirmAge(),
        onAdultMember: PostDeeAdMeasurement.instance.memberConfirmedAdult,
      );

  final AgeConfirmationStore _store;
  final AgeConfirmationStatusLoader _loadStatus;
  final AgeConfirmationSender _sendConfirmation;
  final DateTime Function() _clock;
  final AdultMemberListener? _onAdultMember;
  final Duration serverCheckTimeout;

  final Set<String> _confirmedThisRun = {};
  final Set<String> _sending = {};
  bool _serverLacksRoute = false;

  /// True when [ownerUserId] already passed the gate during this app run, so
  /// the shell can skip the loading screen on a later sign-in.
  bool isKnownConfirmed(String ownerUserId) =>
      _confirmedThisRun.contains(ownerUserId);

  Future<AgeConfirmationDecision> decide(
    String ownerUserId,
    AuthSessionBinding session,
  ) async {
    final decision = await _decide(ownerUserId, session);
    if (decision == AgeConfirmationDecision.confirmed) {
      _onAdultMember?.call(newAccount: false);
    }
    return decision;
  }

  Future<AgeConfirmationDecision> _decide(
    String ownerUserId,
    AuthSessionBinding session,
  ) async {
    final local = await _loadLocal(ownerUserId);
    if (local != null) {
      _confirmedThisRun.add(ownerUserId);
      if (!local.recordedOnServer) {
        unawaited(syncPending(ownerUserId, session));
      }
      return AgeConfirmationDecision.confirmed;
    }
    if (_confirmedThisRun.contains(ownerUserId)) {
      // Confirmed earlier in this run but the local save failed: keep the
      // member through and keep trying to record it.
      unawaited(_send(ownerUserId, session));
      return AgeConfirmationDecision.confirmed;
    }

    try {
      final status = await _loadStatus(session).timeout(serverCheckTimeout);
      if (status.confirmed) {
        _confirmedThisRun.add(ownerUserId);
        try {
          await _store.save(
            ownerUserId,
            AgeConfirmationRecord(
              confirmedAt: status.confirmedAt ?? _clock(),
              recordedOnServer: true,
            ),
          );
        } catch (_) {
          // The server already holds it; the next start asks again.
        }
        return AgeConfirmationDecision.confirmed;
      }
    } on ApiException catch (error) {
      if (error.statusCode == 404) _serverLacksRoute = true;
    } catch (_) {
      // Timeout, offline or a changed session: ask the member.
    }
    return AgeConfirmationDecision.required;
  }

  /// Saves the confirmation locally, then sends it in the background. The
  /// caller lets the member through without waiting for this future.
  Future<void> confirm(String ownerUserId, AuthSessionBinding session) async {
    _confirmedThisRun.add(ownerUserId);
    _onAdultMember?.call(newAccount: true);
    try {
      await _store.save(
        ownerUserId,
        AgeConfirmationRecord(confirmedAt: _clock(), recordedOnServer: false),
      );
    } catch (_) {
      // Still sent below; a recorded server answer covers the next start.
    }
    await _send(ownerUserId, session);
  }

  /// Sends a confirmation that is saved locally but not yet recorded.
  Future<void> syncPending(String ownerUserId, AuthSessionBinding session) =>
      _send(ownerUserId, session);

  Future<void> _send(String ownerUserId, AuthSessionBinding session) async {
    if (_serverLacksRoute || !_sending.add(ownerUserId)) return;
    try {
      final status = await _sendConfirmation(session);
      if (!status.confirmed) return;
      final local = await _loadLocal(ownerUserId);
      if (local != null && !local.recordedOnServer) {
        await _store.save(ownerUserId, local.markedRecorded());
      }
    } on ApiException catch (error) {
      // An older server without the route: nothing to record this run.
      if (error.statusCode == 404) _serverLacksRoute = true;
    } catch (_) {
      // Stays not recorded and is retried at the next signed-in start.
    } finally {
      _sending.remove(ownerUserId);
    }
  }

  /// Forgets [ownerUserId] after its account was deleted: the in-run memory
  /// and the device record. Throws when the device record could not be
  /// removed, so the caller can tell the member some data remains.
  Future<void> clearForDeletedAccount(String ownerUserId) async {
    _confirmedThisRun.remove(ownerUserId);
    await _store.clearForDeletedAccount(ownerUserId);
  }

  Future<AgeConfirmationRecord?> _loadLocal(String ownerUserId) async {
    try {
      return await _store.load(ownerUserId);
    } catch (_) {
      return null;
    }
  }
}
