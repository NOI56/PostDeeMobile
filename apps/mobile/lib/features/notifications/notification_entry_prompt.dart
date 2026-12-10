import 'package:shared_preferences/shared_preferences.dart';

/// Remembers on this phone that PostDee already asked for notification
/// permission when a signed-in member reached the app.
///
/// Owner decision 2026-12-10: the system prompt appears at the start, once,
/// not in the middle of sending a post. The bell on Home stays the retry.
class NotificationEntryPromptStore {
  const NotificationEntryPromptStore();

  static const askedKey = 'postdee_notifications_asked_on_entry';

  /// Claims the one entry ask: true the first time on this phone, false
  /// afterwards. When storage is unavailable (a plugin missing in tests) it
  /// answers false, so the prompt never appears unexpectedly.
  Future<bool> claimFirstAsk() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(askedKey) ?? false) return false;
      await prefs.setBool(askedKey, true);
      return true;
    } catch (_) {
      return false;
    }
  }
}
