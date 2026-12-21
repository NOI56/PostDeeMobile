import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers on this device whether the website's Calendar was last shown
/// as a month or a week, so it opens the way the member left it. Only the
/// website uses it; the phone Calendar always opens on its week. A read or
/// write that fails leaves the month default, so a broken preference never
/// blocks the page.
abstract final class WebCalendarViewMemory {
  @visibleForTesting
  static const preferenceKey = 'postdee.web_calendar.view.v1';

  static const _week = 'week';
  static const _month = 'month';

  static bool _loaded = false;
  static bool? _weekView;

  /// The preference has been read (or written) in this session.
  static bool get isLoaded => _loaded;

  /// True for the week, false for the month, null before the first read or
  /// when nothing is stored.
  static bool? get cachedWeekView => _weekView;

  /// Reads the stored view once; later calls answer from memory.
  static Future<bool?> load() async {
    if (_loaded) return _weekView;
    try {
      final preferences = await SharedPreferences.getInstance();
      final stored = preferences.getString(preferenceKey);
      // A choice saved while this read ran wins.
      if (!_loaded) {
        _weekView = stored == _week
            ? true
            : stored == _month
                ? false
                : null;
        _loaded = true;
      }
    } catch (_) {
      // No preference store (or a broken one): keep the month default.
    }
    return _weekView;
  }

  static Future<void> save(bool weekView) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(preferenceKey, weekView ? _week : _month);
      _weekView = weekView;
      _loaded = true;
    } catch (_) {
      // Not remembered; the page still shows the chosen view.
    }
  }

  @visibleForTesting
  static void debugReset() {
    _loaded = false;
    _weekView = null;
  }
}
