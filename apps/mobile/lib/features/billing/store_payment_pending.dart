import 'package:flutter/foundation.dart';

/// Plan purchases waiting for a pay-later payment (launch audit 2026-12-08,
/// B8).
///
/// Some stores let a member pay later, for example at a convenience store in
/// Japan or Southeast Asia. The store then answers "payment pending": nothing
/// is charged yet, and the plan starts once the member pays. The plans screen
/// remembers this per account for the rest of the app session, so it keeps
/// saying so calmly (it is not an error), rechecks on request, and starts no
/// second purchase while the first may still go through.
class StorePaymentPendingNotes {
  StorePaymentPendingNotes._();

  static final _planByOwner = <String, String>{};

  /// The plan (`STARTER`, `PRO`, `BUSINESS`) waiting for [owner]'s payment,
  /// or null.
  static String? planFor(String? owner) =>
      owner == null ? null : _planByOwner[owner];

  static void note(String? owner, String plan) {
    if (owner == null) return;
    _planByOwner[owner] = plan.trim().toUpperCase();
  }

  /// Forgets the note once [activePlan] is the plan that was waiting, that
  /// is, the payment arrived. Returns whether it did.
  static bool settleWith(String? owner, String activePlan) {
    final waiting = planFor(owner);
    if (waiting == null || waiting != activePlan.trim().toUpperCase()) {
      return false;
    }
    _planByOwner.remove(owner);
    return true;
  }

  @visibleForTesting
  static void resetForTest() => _planByOwner.clear();
}
