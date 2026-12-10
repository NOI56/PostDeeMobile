import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import 'channel_trim.dart';
import 'publish_draft.dart';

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

/// How often a digest that can be stopped asks [publishFileSha256]'s
/// `isCancelled` while the platform digest, which cannot be interrupted,
/// runs (the clip splitter polls as often).
const publishFileSha256CancelPoll = Duration(milliseconds: 100);

const _dartDigestChunkBytes = 1024 * 1024;

/// SHA-256 hex of [file]: the platform digest when it answers with a valid
/// digest, else Dart's streamed digest. Both give the same value.
///
/// With [isCancelled], a true answer ends the digest with
/// [PublishDraftSaveCancelledException]: the platform digest is abandoned
/// (its answer is ignored) and Dart's stops reading and closes the file.
Future<String> publishFileSha256(File file,
    {bool Function()? isCancelled}) async {
  final reader = publishFileSha256Reader;
  if (isCancelled == null) {
    if (reader != null) {
      final hex = await _platformSha256(reader, file);
      if (hex != null) return hex;
    }
    return (await sha256.bind(file.openRead()).first).toString();
  }
  _throwIfCancelled(isCancelled);
  if (reader != null) {
    final hex =
        await _untilCancelled(_platformSha256(reader, file), isCancelled);
    if (hex != null) return hex;
  }
  return _dartSha256UnlessCancelled(file, isCancelled);
}

/// The platform digest, or null when it fails or answers something else.
Future<String?> _platformSha256(FileSha256Reader reader, File file) async {
  try {
    final hex = await reader(file.absolute.path);
    if (hex != null && _sha256Hex.hasMatch(hex)) return hex;
  } catch (_) {/* Fall back to Dart. */}
  return null;
}

/// A check that throws counts as a stop, as in the clip split service.
bool _cancelRequested(bool Function() isCancelled) {
  try {
    return isCancelled();
  } catch (_) {
    return true;
  }
}

void _throwIfCancelled(bool Function() isCancelled) {
  if (_cancelRequested(isCancelled)) {
    throw const PublishDraftSaveCancelledException();
  }
}

/// [work]'s answer, unless [isCancelled] answers true first.
Future<T> _untilCancelled<T>(Future<T> work, bool Function() isCancelled) {
  final result = Completer<T>();
  final poll = Timer.periodic(publishFileSha256CancelPoll, (_) {
    if (!result.isCompleted && _cancelRequested(isCancelled)) {
      result.completeError(const PublishDraftSaveCancelledException());
    }
  });
  work.then((value) {
    if (!result.isCompleted) result.complete(value);
  }, onError: (Object error, StackTrace stack) {
    if (!result.isCompleted) result.completeError(error, stack);
  });
  return result.future.whenComplete(poll.cancel);
}

/// Dart's digest read in chunks, asking [isCancelled] before each one.
Future<String> _dartSha256UnlessCancelled(
    File file, bool Function() isCancelled) async {
  final output = _DigestSink();
  final input = sha256.startChunkedConversion(output);
  final reader = await file.open();
  try {
    final buffer = Uint8List(_dartDigestChunkBytes);
    while (true) {
      _throwIfCancelled(isCancelled);
      final read = await reader.readInto(buffer);
      if (read <= 0) break;
      // The hash copies what it is given, so the buffer can be reused.
      input.add(Uint8List.sublistView(buffer, 0, read));
    }
  } finally {
    await reader.close();
  }
  input.close();
  return output.digest!.toString();
}

class _DigestSink implements Sink<Digest> {
  Digest? digest;

  @override
  void add(Digest data) => digest = data;

  @override
  void close() {}
}

/// Identifies source bytes and rendering choices independently of upload keys.
/// Hash files as streams so large videos do not need to fit in memory.
///
/// [watermarkEnabled] is the retired watermark's draft flag (retired
/// 2026-12-02; nothing applies it). It stays in the hashed input so the
/// fingerprints that drafts saved by earlier builds hold still match their
/// upload receipts; new saves and sends pass false.
///
/// [fillsScreen] is the seller's "fill the screen" choice for a landscape
/// clip (`PublishPictureFit.fill`), which makes other files from the same
/// clip. It is hashed only when true, so every other fingerprint is the one
/// earlier builds made.
Future<String> publishMediaContentFingerprint({
  required File videoFile,
  required bool watermarkEnabled,
  bool fillsScreen = false,
  File? coverImageFile,
  bool Function()? isCancelled,
}) async {
  final videoDigest =
      await publishFileSha256(videoFile, isCancelled: isCancelled);
  if (isCancelled != null) _throwIfCancelled(isCancelled);
  final coverDigest = coverImageFile == null
      ? null
      : await sha256.bind(coverImageFile.openRead()).first;
  return sha256
      .convert(utf8.encode(jsonEncode([
        'postdee-source-media-v1',
        videoDigest,
        watermarkEnabled,
        coverDigest?.toString(),
        if (fillsScreen) 'picture-fit:fill',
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
