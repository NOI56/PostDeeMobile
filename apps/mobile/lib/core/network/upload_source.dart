import 'dart:io';

import 'package:cross_file/cross_file.dart';

/// Video bytes that can be uploaded in byte ranges.
///
/// The phone app uploads a [File] on disk; a browser has no `dart:io` file
/// and uploads a picked [XFile] instead. Multipart uploads read one part at a
/// time, so a source must never need to load the whole video into memory.
abstract interface class UploadSource {
  /// File name sent to the server, e.g. "clip.mp4".
  String get name;

  /// Size in bytes.
  Future<int> length();

  /// Bytes [start, end) of the file.
  Stream<List<int>> openRange(int start, int end);
}

/// An [UploadSource] backed by a file on the device.
class FileUploadSource implements UploadSource {
  FileUploadSource(this.file);

  final File file;

  @override
  String get name =>
      file.uri.pathSegments.isEmpty ? file.path : file.uri.pathSegments.last;

  @override
  Future<int> length() => file.length();

  @override
  Stream<List<int>> openRange(int start, int end) => file.openRead(start, end);
}

/// An [UploadSource] backed by a picked [XFile].
///
/// In a browser [XFile.openRead] slices the underlying Blob, so only the
/// requested range is read and it arrives as one chunk.
class XFileUploadSource implements UploadSource {
  XFileUploadSource(this.file);

  final XFile file;

  @override
  String get name => file.name;

  @override
  Future<int> length() => file.length();

  @override
  Stream<List<int>> openRange(int start, int end) => file.openRead(start, end);
}
