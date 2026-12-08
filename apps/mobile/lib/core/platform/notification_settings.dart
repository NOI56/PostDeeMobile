import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

typedef NotificationSettingsOpener = Future<bool> Function();

/// Opens the phone's notification settings for PostDee, so a member who
/// tapped "Don't allow" can turn post results back on (launch audit
/// 2026-12-08, B6).
///
/// Android asks MainActivity.kt for the app's notification page
/// (`Settings.ACTION_APP_NOTIFICATION_SETTINGS`); iOS opens PostDee's page
/// in the Settings app (`app-settings:`). Returns false when nothing opened,
/// including on the website and other platforms. Never throws.
class PostDeeNotificationSettings {
  PostDeeNotificationSettings._();

  // MainActivity's channel for opening things outside PostDee.
  static const _channel =
      MethodChannel('com.postdee.postdee_mobile/secure_custom_tabs');

  /// Tests may replace this and must restore it afterwards.
  static NotificationSettingsOpener opener = _platformOpener;

  static Future<bool> open() async {
    try {
      return await opener();
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _platformOpener() async {
    if (kIsWeb) return false;
    if (Platform.isAndroid) {
      return await _channel.invokeMethod<bool>('openNotificationSettings') ??
          false;
    }
    if (Platform.isIOS) {
      return launchUrl(Uri.parse('app-settings:'));
    }
    return false;
  }
}
