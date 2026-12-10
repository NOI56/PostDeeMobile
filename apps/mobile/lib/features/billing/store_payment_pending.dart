import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Plan purchases waiting for a pay-later payment (launch audit 2026-12-08,
/// B8).
///
/// Some stores let a member pay later, for example at a convenience store in
/// Japan or Southeast Asia. The store then answers "payment pending": nothing
/// is charged yet, and the plan starts once the member pays. The plans screen
/// remembers this per account, so it keeps saying so calmly (it is not an
/// error), rechecks on request, and warns before a second purchase that could
/// be charged together with the first.
///
/// Since 2026-12-10 the note is also kept on the phone for [noteLifetime], so
/// closing and reopening the app no longer forgets it (outside review). It
/// warns and never blocks (owner decision): a member who cancelled the
/// pay-later payment at the store can still buy, because the store never
/// tells PostDee about a pending purchase.
class StorePaymentPendingNotes {
  StorePaymentPendingNotes._();

  /// How long a note outlives the purchase it came from. Pay-later payments
  /// that are not made expire at the store within days.
  static const noteLifetime = Duration(days: 7);

  static const _preferencesKey = 'postdee_store_payment_pending_v1';

  static final _notes = <String, ({String plan, DateTime notedAt})>{};
  static bool _restored = false;
  static Future<void>? _restoring;
  static Future<SharedPreferences> Function() _loadPreferences =
      SharedPreferences.getInstance;
  static DateTime Function() _now = DateTime.now;

  /// The plan (`STARTER`, `PRO`, `BUSINESS`) waiting for [owner]'s payment,
  /// or null.
  static String? planFor(String? owner) {
    if (owner == null) return null;
    final note = _notes[owner];
    if (note == null) return null;
    if (_now().difference(note.notedAt) >= noteLifetime) {
      _notes.remove(owner);
      unawaited(_save());
      return null;
    }
    return note.plan;
  }

  static void note(String? owner, String plan) {
    if (owner == null) return;
    _notes[owner] = (plan: plan.trim().toUpperCase(), notedAt: _now());
    unawaited(_save());
  }

  /// Forgets the note once [activePlan] is the plan that was waiting, that
  /// is, the payment arrived. Returns whether it did.
  static bool settleWith(String? owner, String activePlan) {
    final waiting = planFor(owner);
    if (waiting == null || waiting != activePlan.trim().toUpperCase()) {
      return false;
    }
    _notes.remove(owner);
    unawaited(_save());
    return true;
  }

  /// Reads the notes this phone kept from earlier app sessions, once per
  /// app session. A note made in this session wins over a saved one.
  static Future<void> restore() => _restoring ??= _restoreOnce();

  static Future<void> _restoreOnce() async {
    try {
      final preferences = await _loadPreferences();
      final raw = preferences.getString(_preferencesKey);
      if (raw == null) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final now = _now();
      for (final entry in decoded.entries) {
        final owner = entry.key;
        final value = entry.value;
        if (owner is! String || value is! Map) continue;
        final plan = value['plan'];
        final notedAt = DateTime.tryParse('${value['notedAt']}');
        if (plan is! String || plan.trim().isEmpty || notedAt == null) {
          continue;
        }
        if (now.difference(notedAt) >= noteLifetime) continue;
        _notes.putIfAbsent(
            owner, () => (plan: plan.trim().toUpperCase(), notedAt: notedAt));
      }
    } catch (_) {
      // A damaged or unreadable value reads as no note.
    } finally {
      _restored = true;
    }
  }

  static Future<void> _save() async {
    try {
      // Never write before the saved notes of other accounts were read.
      if (!_restored) await restore();
      final preferences = await _loadPreferences();
      final now = _now();
      final kept = {
        for (final entry in _notes.entries)
          if (now.difference(entry.value.notedAt) < noteLifetime)
            entry.key: {
              'plan': entry.value.plan,
              'notedAt': entry.value.notedAt.toUtc().toIso8601String(),
            },
      };
      if (kept.isEmpty) {
        await preferences.remove(_preferencesKey);
      } else {
        await preferences.setString(_preferencesKey, jsonEncode(kept));
      }
    } catch (_) {
      // The note still holds for this app session.
    }
  }

  /// Forgets [owner]'s note, on this phone too (account deletion). It reads
  /// the phone itself, so it never waits on an earlier session's read.
  static Future<void> forget(String? owner) async {
    if (owner == null) return;
    _notes.remove(owner);
    try {
      final preferences = await _loadPreferences();
      final raw = preferences.getString(_preferencesKey);
      if (raw == null) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map || !decoded.containsKey(owner)) return;
      decoded.remove(owner);
      if (decoded.isEmpty) {
        await preferences.remove(_preferencesKey);
      } else {
        await preferences.setString(_preferencesKey, jsonEncode(decoded));
      }
    } catch (_) {
      // A damaged value: drop it, nothing else is kept there.
      try {
        final preferences = await _loadPreferences();
        await preferences.remove(_preferencesKey);
      } catch (_) {}
    }
  }

  @visibleForTesting
  static void resetForTest({
    Future<SharedPreferences> Function()? loadPreferences,
    DateTime Function()? now,
  }) {
    _notes.clear();
    _restored = false;
    _restoring = null;
    _loadPreferences = loadPreferences ?? SharedPreferences.getInstance;
    _now = now ?? DateTime.now;
  }
}
