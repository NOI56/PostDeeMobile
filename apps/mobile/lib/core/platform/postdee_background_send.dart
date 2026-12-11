import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What PostDee's sending notification shows. Every text is app-owned copy,
/// already in the interface language.
@immutable
class BackgroundSendStatus {
  const BackgroundSendStatus(
      {required this.title, required this.text, this.percent});

  final String title;
  final String text;

  /// 0 to 100; null shows a moving bar.
  final int? percent;

  Map<String, Object?> toArguments() =>
      {'title': title, 'text': text, 'percent': percent};

  @override
  bool operator ==(Object other) =>
      other is BackgroundSendStatus &&
      other.title == title &&
      other.text == text &&
      other.percent == percent;

  @override
  int get hashCode => Object.hash(title, text, percent);
}

/// The one-off notification left when a send ends while the member is in
/// another app: how it went, and a tap that opens PostDee.
@immutable
class BackgroundSendNotice {
  const BackgroundSendNotice(
      {required this.title, required this.text, this.needsAttention = false});

  final String title;
  final String text;

  /// True when the member has to act (a failed or stopped send): the notice
  /// then uses PostDee's alert channel, which pops up. A received post uses
  /// the quiet sending channel; its result push follows later.
  final bool needsAttention;

  Map<String, Object?> toArguments() => {
        'noticeTitle': title,
        'noticeText': text,
        'noticeNeedsAttention': needsAttention,
      };
}

typedef BackgroundSendCall = Future<Object?> Function(String method,
    [Map<String, Object?>? arguments]);

/// Keeps PostDee running while a post is prepared and sent, so the member
/// can switch to another app or turn the screen off (owner decision
/// 2026-12-11).
///
/// The work itself stays in Dart. Android (BackgroundSendService.kt) only
/// shows a sending notification and holds the phone awake, which tells it
/// the member started this work and is waiting for it; without that Android,
/// and HyperOS especially, may pause or stop PostDee in the background. On
/// the web and on iOS this does nothing and the send needs the app open, as
/// before. Nothing here ever throws into the send.
class PostDeeBackgroundSend {
  PostDeeBackgroundSend._();

  static const _channel =
      MethodChannel('com.postdee.postdee_mobile/background_send');

  /// Tests may replace these and must restore them afterwards.
  static BackgroundSendCall call = _platformCall;
  static bool Function() supported = _platformSupported;

  /// Android drops notification updates that come too often, so a percent
  /// that moves is shown at most this often. A new step shows at once.
  static const minUpdateInterval = Duration(seconds: 1);

  static PostDeeBackgroundSendSession? _active;

  /// True where a send can go on while the member is in another app.
  static bool get isSupported => supported();

  /// Starts the sending notification with [status]. Call it while PostDee is
  /// on screen: Android 12 and later refuse to start it from the background.
  ///
  /// Returns null where that is not possible (web, iOS, or Android said no);
  /// the send then goes on as before, with the app open.
  static Future<PostDeeBackgroundSendSession?> begin(
      BackgroundSendStatus status) async {
    if (!isSupported) return null;
    // One notification at a time: a send still open ends first.
    await _active?.end();
    try {
      if (await call('start', status.toArguments()) != true) return null;
    } catch (_) {
      return null;
    }
    return _active = PostDeeBackgroundSendSession._(status);
  }

  /// Removes a notice the member no longer needs because they came back to
  /// PostDee.
  static Future<void> clearNotice() async {
    if (!isSupported) return;
    await _quietly('clearNotice');
  }

  /// Forgets the open send without asking the platform. Tests only.
  @visibleForTesting
  static void resetForTest() => _active = null;

  static Future<void> _quietly(String method,
      [Map<String, Object?>? arguments]) async {
    try {
      await call(method, arguments);
    } catch (_) {/* The send goes on; only the notification is affected. */}
  }

  static bool _platformSupported() => !kIsWeb && Platform.isAndroid;

  static Future<Object?> _platformCall(String method,
          [Map<String, Object?>? arguments]) =>
      _channel.invokeMethod<Object?>(method, arguments);
}

/// One send shown in the sending notification. End it in every outcome.
class PostDeeBackgroundSendSession {
  PostDeeBackgroundSendSession._(this._shown) : _shownAt = clock.now();

  BackgroundSendStatus _shown;
  DateTime _shownAt;
  bool _ended = false;

  bool get isEnded => _ended;

  /// Shows [status]; see [PostDeeBackgroundSend.minUpdateInterval].
  void update(BackgroundSendStatus status) {
    if (_ended || status == _shown) return;
    final now = clock.now();
    final newStep = status.title != _shown.title || status.text != _shown.text;
    if (!newStep &&
        now.difference(_shownAt) < PostDeeBackgroundSend.minUpdateInterval) {
      return;
    }
    _shown = status;
    _shownAt = now;
    unawaited(PostDeeBackgroundSend._quietly('update', status.toArguments()));
  }

  /// Removes the sending notification and lets Android treat PostDee as an
  /// ordinary background app again. [notice], when given, is left in its
  /// place. Safe to call more than once.
  Future<void> end({BackgroundSendNotice? notice}) async {
    if (_ended) return;
    _ended = true;
    if (identical(PostDeeBackgroundSend._active, this)) {
      PostDeeBackgroundSend._active = null;
    }
    await PostDeeBackgroundSend._quietly(
        'stop', notice?.toArguments() ?? const <String, Object?>{});
  }
}
