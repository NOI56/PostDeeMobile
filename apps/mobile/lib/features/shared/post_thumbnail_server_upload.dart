import 'dart:io';
import 'dart:typed_data';

import '../../core/network/postdee_api_client.dart';
import 'post_thumbnail_store.dart';

/// The upload purpose the API checks for a post thumbnail: a `.jpg`
/// `image/jpeg` file of at most 256 KiB (API 2026-11-18+; older APIs treat
/// it as an ordinary image upload).
const postThumbnailUploadPurpose = 'post-thumbnail';

/// Sends a post's small still to PostDee as its own upload and answers its
/// storage key. The still is display-only: it is never the post's cover,
/// which Instagram and Facebook receive. Answers null for a still the API
/// would refuse; upload errors reach the caller.
Future<String?> uploadPostThumbnail(
  Uint8List jpeg, {
  required UploadCreator createUpload,
  required UploadFileSender uploadFile,
  Future<Directory> Function()? temporaryDirectory,
}) async {
  if (jpeg.isEmpty || jpeg.length > PostThumbnailStore.maxServerBytes) {
    return null;
  }
  final root = await (temporaryDirectory?.call() ??
      Future<Directory>.value(Directory.systemTemp));
  final folder = await root.createTemp('postdee-thumbnail-');
  try {
    final file =
        File('${folder.path}${Platform.pathSeparator}postdee-thumbnail.jpg');
    await file.writeAsBytes(jpeg, flush: true);
    final upload = await createAndUploadFileWithRetry(
      request: CreateUploadRequest(
        fileName: 'postdee-thumbnail.jpg',
        contentType: 'image/jpeg',
        sizeBytes: jpeg.length,
        purpose: postThumbnailUploadPurpose,
      ),
      file: file,
      createUpload: createUpload,
      uploadFile: uploadFile,
    );
    final key = upload.videoS3Key.trim();
    return key.isEmpty ? null : key;
  } finally {
    try {
      await folder.delete(recursive: true);
    } catch (_) {
      // The system clears its temporary folder.
    }
  }
}

/// Connects post thumbnails at app start: sent posts upload their still,
/// and new post requests carry its key.
void enablePostThumbnailUploads({
  PostThumbnailStore? store,
  PostDeeApiClient Function()? apiClient,
}) {
  final thumbnails = store ?? PostThumbnailStore.instance;
  PostDeeApiClient? client;
  PostDeeApiClient readClient() =>
      client ??= apiClient?.call() ?? PostDeeApiClient();
  thumbnails.enable(
    uploadToServer: (jpeg) => uploadPostThumbnail(
      jpeg,
      createUpload: (request) => readClient().createUpload(request),
      uploadFile: (upload, file) => readClient().uploadVideoFile(upload, file),
    ),
  );
  PostDeeApiClient.postThumbnailKeyResolver = (request) =>
      thumbnails.serverThumbnailKeyFor(
        videoS3Key: request.videoS3Key,
        coverImageS3Key: request.coverImageS3Key,
        frameTimeMs: request.coverFrameTimeMs,
      );
}
