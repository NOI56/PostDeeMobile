import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

/// Whether this is the iPhone, iPad or Mac app.
///
/// The website always answers false: `dart:io` cannot say which platform a
/// browser runs on (`Platform.isIOS` throws there), and the Apple-only work
/// this gates, native Sign in with Apple and its token revocation, is not on
/// the website.
bool runsOnAppleDevice({
  bool isWeb = kIsWeb,
  bool Function()? isAppleDevice,
}) {
  if (isWeb) return false;
  return (isAppleDevice ?? _isAppleDevice)();
}

bool _isAppleDevice() => Platform.isIOS || Platform.isMacOS;
