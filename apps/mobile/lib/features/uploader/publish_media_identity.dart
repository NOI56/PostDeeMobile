import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import 'channel_trim.dart';

/// Hashes a whole file and returns its SHA-256 as lowercase hex, or null
/// when it cannot (then the Dart digest is used).
typedef FileSha256Reader = Future<String?> Function(String path);

const _fileDigestChannel =
    MethodChannel('com.postdee.postdee_mobile/file_digest');

final _sha256Hex = RegExp(r'^[0-9a-f]{64}$');

Future<String?> _platformFileSha256(String path) async {
  try {
    return await _fileDigestChannel
        .invokeMethod<String>('sha256', {'path': path});
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}

/// The platform digest used for large files: Android's (FileDigest.kt) and
/// iOS's (FileDigest in AppDelegate.swift, CryptoKit) run on the CPU's SHA
/// instructions, many times faster than Dart's on a phone (a 417 MB video
/// took about 18 s in Dart on a POCO M6 Pro). Tests may replace it; null
/// means Dart only.
FileSha256Reader? publishFileSha256Reader =
    Platform.isAndroid || Platform.isIOS ? _platformFileSha256 : null;

/// SHA-256 hex of [file]: the platform digest when it answers with a valid
/// digest, else Dart's streamed digest. Both give the same value.
Future<String> publishFileSha256(File file) async {
  final reader = publishFileSha256Reader;
  if (reader != null) {
    try {
      final hex = await reader(file.absolute.path);
      if (hex != null && _sha256Hex.hasMatch(hex)) return hex;
    } catch (_) {/* Fall back to Dart. */}
  }
  return (await sha256.bind(file.openRead()).first).toString();
}

/// Identifies source bytes and rendering choices independently of upload keys.
/// Hash files as streams so large videos do not need to fit in memory.
///
/// [watermarkEnabled] is the retired watermark's draft flag (retired
/// 2026-12-02; nothing applies it). It stays in the hashed input so the
/// fingerprints that drafts saved by earlier builds hold still match their
/// upload receipts; new saves and sends pass false.
Future<String> publishMediaContentFingerprint({
  required File videoFile,
  required bool watermarkEnabled,
  File? coverImageFile,
}) async {
  final videoDigest = await publishFileSha256(videoFile);
  final coverDigest = coverImageFile == null
      ? null
      : await sha256.bind(coverImageFile.openRead()).first;
  return sha256
      .convert(utf8.encode(jsonEncode([
        'postdee-source-media-v1',
        videoDigest,
        watermarkEnabled,
        coverDigest?.toString(),
      ])))
      .toString();
}

/// The fingerprint a trimmed channel's post carries: the draft's source
/// fingerprint plus the part's range in microseconds. The server matches a
/// retry by fingerprint, so each range is its own publishing intent and a
/// lost response is answered for exactly the part that was sent.
String trimmedMediaContentFingerprint({
  required String sourceFingerprint,
  required ChannelTrimRange range,
}) =>
    sha256
        .convert(utf8.encode(jsonEncode([
          'postdee-trimmed-media-v1',
          sourceFingerprint,
          (range.startSeconds * 1000000).round(),
          (range.endSeconds * 1000000).round(),
        ])))
        .toString();
