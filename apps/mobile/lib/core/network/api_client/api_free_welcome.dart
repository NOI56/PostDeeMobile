part of '../postdee_api_client.dart';

/// Where a member stands with the free plan's one-time welcome credits
/// (owner decision 2026-12-07): after verifying a phone number a Basic
/// member gets post and AI caption credits once, for a fixed number of days.
/// Nothing refills monthly. One grant per phone number and per account.
enum FreeWelcomeStatus {
  /// The member's plan is paid (purchase or trial); the grant does not apply.
  notApplicable,

  /// Basic without a verified phone number; nothing claimed yet.
  phoneRequired,

  /// The grant runs; its remaining counts may be 0 when used up.
  active,

  /// The grant ended; whatever was left is gone.
  expired,

  /// The verified number already received a grant on another (or a
  /// deleted) account, and this account has none.
  phoneAlreadyUsed;

  /// The API value (`ACTIVE`, ...), or null for anything this app does not
  /// know, so a newer server never unlocks or locks something by accident.
  static FreeWelcomeStatus? read(Object? value) => switch (value) {
        'NOT_APPLICABLE' => notApplicable,
        'PHONE_REQUIRED' => phoneRequired,
        'ACTIVE' => active,
        'EXPIRED' => expired,
        'PHONE_ALREADY_USED' => phoneAlreadyUsed,
        _ => null,
      };
}

/// `subscription.freeWelcome` and the Basic `freeWelcome` of
/// `GET /captions/quota`. Older servers send neither, and the app then
/// shows the earlier monthly free allowance as before.
class FreeWelcome {
  const FreeWelcome({
    this.postUnits = defaultPostUnits,
    this.aiCaptions = defaultAiCaptions,
    this.days = defaultDays,
    required this.status,
    this.startedAt,
    this.expiresAt,
    this.remainingPostUnits = 0,
    this.remainingAiCaptions = 0,
  });

  /// The offer the app names when the server does not say it (5 posts,
  /// 5 AI captions, 30 days).
  static const defaultPostUnits = 5;
  static const defaultAiCaptions = 5;
  static const defaultDays = 30;

  final int postUnits;
  final int aiCaptions;
  final int days;
  final FreeWelcomeStatus status;
  final DateTime? startedAt;

  /// When the grant ends (UTC); set while [status] is active or expired.
  final DateTime? expiresAt;
  final int remainingPostUnits;
  final int remainingAiCaptions;

  bool get isActive => status == FreeWelcomeStatus.active;

  /// Reads the object, or null when it is missing or its status is unknown.
  /// Malformed counts fall back to the default offer or to 0 left, so a bad
  /// value never shows more credits than the server grants.
  static FreeWelcome? read(Object? raw) {
    if (raw is! Map) return null;
    final status = FreeWelcomeStatus.read(raw['status']);
    if (status == null) return null;
    int positive(Object? value, int fallback) =>
        value is int && value > 0 && value <= 10000 ? value : fallback;
    int remaining(Object? value) =>
        value is int && value >= 0 && value <= 10000 ? value : 0;
    DateTime? date(Object? value) =>
        value is String ? DateTime.tryParse(value)?.toUtc() : null;
    final active = status == FreeWelcomeStatus.active;
    return FreeWelcome(
      postUnits: positive(raw['postUnits'], defaultPostUnits),
      aiCaptions: positive(raw['aiCaptions'], defaultAiCaptions),
      days: positive(raw['days'], defaultDays),
      status: status,
      startedAt: date(raw['startedAt']),
      expiresAt: date(raw['expiresAt']),
      remainingPostUnits: active ? remaining(raw['remainingPostUnits']) : 0,
      remainingAiCaptions: active ? remaining(raw['remainingAiCaptions']) : 0,
    );
  }
}
