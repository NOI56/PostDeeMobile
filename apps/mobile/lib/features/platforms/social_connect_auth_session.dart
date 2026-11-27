import 'dart:async';

import 'package:flutter/services.dart';

/// The iPhone's in-app sign-in sheet for connecting a channel: the system's
/// `ASWebAuthenticationSession`, opened by the iOS Runner
/// (`ios/Runner/AppDelegate.swift`). It is never an embedded web view, which
/// the platforms forbid for sign-in. The sheet closes by itself when the
/// connection page reaches PostDee's app return link, or when the seller
/// cancels it.
///
/// Neither way says whether a channel was connected: [ended] is only the
/// signal to check again through the authenticated API.
class SocialConnectAuthSession {
  SocialConnectAuthSession({MethodChannel channel = defaultChannel})
      : _channel = channel {
    _channel.setMethodCallHandler(_handleCall);
  }

  /// The channel the iOS Runner answers on.
  static const MethodChannel defaultChannel = MethodChannel(
    'com.postdee.postdee_mobile/social_connect_auth_session',
  );

  /// The app's one sheet.
  static final SocialConnectAuthSession instance = SocialConnectAuthSession();

  final MethodChannel _channel;
  final StreamController<void> _ended = StreamController<void>.broadcast();
  bool _isOpen = false;

  /// Whether a sheet is open over PostDee. The system's "Sign in" prompt
  /// before the sheet makes the app inactive for a moment, so while this is
  /// true app lifecycle changes are not the seller coming back.
  bool get isOpen => _isOpen;

  /// Fires each time an open sheet has closed.
  Stream<void> get ended => _ended.stream;

  /// Opens [uri] in the sheet and returns true once it is showing. The sheet
  /// closes when the page loads a link with [callbackScheme]. Returns false
  /// when the sheet cannot open (or one is already open), so the caller can
  /// use the system browser instead.
  Future<bool> launch(Uri uri, {required String callbackScheme}) async {
    if (_isOpen) return false;
    // Set before asking iOS: the "Sign in" prompt may arrive before the
    // answer does.
    _isOpen = true;
    try {
      final opened = await _channel.invokeMethod<bool>('launch', {
            'url': uri.toString(),
            'callbackScheme': callbackScheme,
          }) ??
          false;
      if (!opened) _isOpen = false;
      return opened;
    } on Object {
      _isOpen = false;
      rethrow;
    }
  }

  Future<void> _handleCall(MethodCall call) async {
    if (call.method != 'ended') {
      throw MissingPluginException('No handler for ${call.method}');
    }
    _isOpen = false;
    _ended.add(null);
  }
}
