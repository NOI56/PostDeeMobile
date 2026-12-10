import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../config/app_config.dart';

typedef AdMeasurementInvoker = Future<Object?> Function(
  String method,
  Map<String, Object?> arguments,
);

/// Tells TikTok which of PostDee's TikTok ads led to an install, a sign-up or
/// a purchase, through TikTok's App Events SDK
/// (android/app/src/main/kotlin/.../TikTokAdMeasurement.kt).
///
/// Off unless an Android store build sets the `TIKTOK_APP_ID` and
/// `TIKTOK_APP_SECRET` defines; the website, iOS and Staging builds never run
/// it. It starts only after a signed-in member passed the 18+ confirmation
/// (age_confirmation_gate.dart), so someone who never signs in, or says they
/// are under age, sends nothing.
/// It never sends a name, email, phone number, account id or content; the
/// privacy policy lists what the SDK itself adds. Failures never reach the
/// member.
class PostDeeAdMeasurement {
  PostDeeAdMeasurement({
    String tiktokAppId = AppConfig.tiktokAppId,
    String tiktokAppSecret = AppConfig.tiktokAppSecret,
    bool isStagingBuild = AppConfig.isStagingBuild,
    bool? isSupportedPlatform,
    AdMeasurementInvoker? invoke,
  })  : _tiktokAppId = tiktokAppId.trim(),
        _tiktokAppSecret = tiktokAppSecret.trim(),
        _isStagingBuild = isStagingBuild,
        _isSupportedPlatform = isSupportedPlatform ??
            (!kIsWeb && defaultTargetPlatform == TargetPlatform.android),
        _invoke = invoke ?? _invokeChannel;

  static final instance = PostDeeAdMeasurement();

  static const _channel =
      MethodChannel('com.postdee.postdee_mobile/ad_measurement');

  static final _tiktokAppIdPattern = RegExp(r'^\d{1,32}(,\d{1,32}){0,4}$');
  static final _tiktokAppSecretPattern = RegExp(r'^[A-Za-z0-9_-]{16,128}$');
  static final _productIdPattern = RegExp(r'^[a-z0-9_.]{1,64}$');
  static final _currencyPattern = RegExp(r'^[A-Z]{3}$');

  final String _tiktokAppId;
  final String _tiktokAppSecret;
  final bool _isStagingBuild;
  final bool _isSupportedPlatform;
  final AdMeasurementInvoker _invoke;

  Future<bool>? _start;
  bool _started = false;

  bool get isEnabled =>
      _isSupportedPlatform &&
      !_isStagingBuild &&
      _tiktokAppIdPattern.hasMatch(_tiktokAppId) &&
      _tiktokAppSecretPattern.hasMatch(_tiktokAppSecret);

  /// A signed-in member passed the 18+ confirmation. Starts measurement once
  /// per app run; [newAccount] (the member just confirmed on the age screen)
  /// also records a sign-up.
  Future<void> memberConfirmedAdult({required bool newAccount}) async {
    if (!isEnabled) return;
    final started = await (_start ??= _startOnce());
    if (started && newAccount) {
      await _track('Registration', const {});
    }
  }

  /// A Google Play purchase went through: a plan, a plan change or extra
  /// account sets. [price] and [currencyCode] are the store's own for the
  /// product. Nothing is sent before measurement started.
  Future<void> logPurchase({
    required String productId,
    required double price,
    required String currencyCode,
  }) async {
    if (!isEnabled || !_started) return;
    final id = productId.trim().toLowerCase();
    final currency = currencyCode.trim().toUpperCase();
    final properties = <String, Object?>{
      'content_type': 'subscription',
      if (_productIdPattern.hasMatch(id)) 'content_id': id,
    };
    if (price.isFinite && price >= 0 && _currencyPattern.hasMatch(currency)) {
      properties['value'] = (price * 100).roundToDouble() / 100;
      properties['currency'] = currency;
    }
    await _track('Purchase', properties);
  }

  Future<bool> _startOnce() async {
    try {
      final started = await _invoke('start', {
        'tiktokAppId': _tiktokAppId,
        'tiktokAppSecret': _tiktokAppSecret,
      });
      _started = started == true;
    } catch (_) {
      _started = false;
    }
    return _started;
  }

  Future<void> _track(String name, Map<String, Object?> properties) async {
    try {
      await _invoke('track', {'name': name, 'properties': properties});
    } catch (_) {
      // Measurement must never break signing up or buying.
    }
  }

  static Future<Object?> _invokeChannel(
    String method,
    Map<String, Object?> arguments,
  ) =>
      _channel.invokeMethod<Object?>(method, arguments);
}
