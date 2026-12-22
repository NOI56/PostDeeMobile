import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The phone ran out of space while the app copied or made a clip file
/// (launch audit B11). Retrying the same thing cannot help, so the copy says
/// what to do instead of "try again".
const deviceStorageFullMessage =
    'พื้นที่ในมือถือไม่พอ ลบไฟล์ที่ไม่ใช้ แล้วลองอีกครั้ง';
const deviceStorageFullEnglishMessage =
    "Your phone is out of space. Delete files you don't need, then try again.";

/// The Android clip picker's error code for a copy that ran out of space
/// (`ClipPicker.kt`).
const clipPickerNoSpaceCode = 'no_space';

/// ENOSPC on Android, Linux, iOS and macOS.
const _enospc = 28;

/// Whether [error] says the phone has no space left: the clip picker's
/// [clipPickerNoSpaceCode], or a file error with ENOSPC.
bool isDeviceStorageFull(Object error) {
  if (error is PlatformException) return error.code == clipPickerNoSpaceCode;
  if (error is FileSystemException) {
    final text =
        '${error.message} ${error.osError?.message ?? ''}'.toLowerCase();
    return error.osError?.errorCode == _enospc ||
        text.contains('no space left');
  }
  return false;
}

/// What [isStorageFullAt] tries to write.
const _spaceProbeBytes = 4 * 1024 * 1024;

/// Replaces the disk write of [isStorageFullAt] in tests.
@visibleForTesting
Future<bool> Function(Directory directory)? debugStorageFullProbe;

/// Whether the phone has no space left at [directory]. A video renderer that
/// ran out of space reports only that it failed, never why, so its caller
/// asks here before it deletes the unfinished file, which still fills the
/// phone at that moment. Any other write problem answers false.
Future<bool> isStorageFullAt(Directory directory) async {
  final probe = debugStorageFullProbe;
  if (probe != null) return probe(directory);
  final file = File(
      '${directory.path}${Platform.pathSeparator}.postdee-space-check');
  try {
    await file.writeAsBytes(Uint8List(_spaceProbeBytes), flush: true);
    return false;
  } catch (error) {
    return isDeviceStorageFull(error);
  } finally {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {/* Removed with its folder. */}
  }
}
