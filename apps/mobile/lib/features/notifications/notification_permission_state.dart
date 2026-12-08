import 'package:flutter/foundation.dart';

/// Whether the phone lets PostDee show notifications, as far as the app
/// knows.
enum NotificationPermissionState { unknown, allowed, blocked }

/// Reads the system notification permission; true when it is allowed.
typedef NotificationPermissionReader = Future<bool> Function();

/// What the app knows about the system notification permission.
///
/// A member who tapped "Don't allow" was never told, and never got a post
/// result (launch audit 2026-12-08, B6). The push gateway reports here what
/// it learns, and the Notifications screen shows a card while notifications
/// are blocked and reads the setting again when the app comes back to the
/// front. Until a gateway attaches (Firebase off, tests) the state stays
/// unknown and nothing is shown.
class PostDeeNotificationPermission extends ChangeNotifier {
  PostDeeNotificationPermission();

  static final instance = PostDeeNotificationPermission();

  NotificationPermissionState _state = NotificationPermissionState.unknown;
  NotificationPermissionReader? _reader;
  VoidCallback? _onAllowedOnRecheck;
  int _openPrompts = 0;
  int _promptGeneration = 0;

  NotificationPermissionState get state => _state;

  /// Blocked, and no system prompt is open that could still allow it.
  bool get isBlocked =>
      _state == NotificationPermissionState.blocked && _openPrompts == 0;

  /// The push gateway hands over how to read the system setting.
  /// [onAllowedOnRecheck] runs when [refresh] finds notifications allowed,
  /// so a member who turned them on in Settings starts getting results
  /// without tapping the bell again.
  void attach({
    required NotificationPermissionReader read,
    VoidCallback? onAllowedOnRecheck,
  }) {
    _reader = read;
    _onAllowedOnRecheck = onAllowedOnRecheck;
  }

  /// Forgets [read] if it is still the attached reader (a method tear-off
  /// of the same object compares equal).
  void detach(NotificationPermissionReader read) {
    if (_reader != read) return;
    _reader = null;
    _onAllowedOnRecheck = null;
  }

  /// The system permission prompt is about to open. A read that finishes
  /// while it is open says nothing about the member's answer.
  void promptStarted() {
    _openPrompts += 1;
    _promptGeneration += 1;
    notifyListeners();
  }

  /// The prompt closed with [granted], or null when its answer is unknown.
  void promptFinished(bool? granted) {
    if (_openPrompts > 0) _openPrompts -= 1;
    if (granted == null) {
      notifyListeners();
    } else {
      _set(granted, notify: true);
    }
  }

  /// A read of the system setting outside a prompt.
  void report(bool granted) => _set(granted);

  /// Reads the system setting again, for example when the member comes back
  /// from Settings. Does nothing without an attached reader.
  Future<void> refresh() async {
    final read = _reader;
    if (read == null) return;
    final generation = _promptGeneration;
    final bool granted;
    try {
      granted = await read();
    } catch (_) {
      return;
    }
    if (generation != _promptGeneration ||
        _openPrompts > 0 ||
        read != _reader) {
      return;
    }
    _set(granted);
    if (granted) _onAllowedOnRecheck?.call();
  }

  void _set(bool granted, {bool notify = false}) {
    final next = granted
        ? NotificationPermissionState.allowed
        : NotificationPermissionState.blocked;
    if (next == _state && !notify) return;
    _state = next;
    notifyListeners();
  }

  /// Back to unknown with no reader. Tests only.
  @visibleForTesting
  void resetForTest() {
    _state = NotificationPermissionState.unknown;
    _reader = null;
    _onAllowedOnRecheck = null;
    _openPrompts = 0;
    _promptGeneration = 0;
  }
}
