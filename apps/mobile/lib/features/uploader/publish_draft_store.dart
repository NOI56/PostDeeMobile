import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';

import '../../core/models/caption_language.dart';
import '../platforms/social_platform.dart';
import 'channel_trim.dart';
import 'clip_group_draft.dart';
import 'clip_group_draft_store.dart';
import 'cover_image_processor.dart';
import 'platform_publish_settings.dart';
import 'platform_publish_preflight.dart';
import 'platform_schedule_plan.dart';
import 'publish_draft.dart';
import 'publish_media_identity.dart';

abstract class PublishDraftStore {
  Future<PublishDraft> saveDraft(PublishDraftSaveRequest request);
  Future<PublishDraft?> loadDraft(String draftId);
  Future<List<PublishDraft>> listDrafts();
  Future<void> deleteDraft(String draftId);
  Future<void> deleteAllDrafts();
}

/// Stores that can change only a draft's clip-group membership, without
/// copying or re-hashing its media. Callers fall back to a full
/// [PublishDraftStore.saveDraft] when a store lacks this or returns null.
abstract interface class PublishDraftClipGroupMembershipStore {
  /// Returns null when the draft is missing or must be rewritten in full
  /// (for example an older manifest version).
  Future<PublishDraft?> updateClipGroupMembership(
    String draftId, {
    required String? clipGroupId,
    required bool isClipGroupSource,
    required DateTime updatedAt,
  });
}

/// Stores that can change only a draft's per-channel schedule plan, without
/// copying or re-hashing its media, so a checkpoint between two channel posts
/// stays small. Callers fall back to a full [PublishDraftStore.saveDraft]
/// when a store lacks this or returns null.
abstract interface class PublishDraftSchedulePlanStore {
  /// Replaces only the plan and `updatedAt`. Returns null when the draft is
  /// missing or must be rewritten in full (for example an older manifest
  /// version).
  Future<PublishDraft?> updatePlatformSchedulePlan(
    String draftId, {
    required PlatformSchedulePlan plan,
    required DateTime updatedAt,
  });
}

/// Stores that can write a draft's upload receipt without copying or
/// re-hashing its media, when that gives exactly the draft a full save of
/// the same request would give. Callers fall back to a full
/// [PublishDraftStore.saveDraft] when a store lacks this or returns null.
abstract interface class PublishDraftUploadReceiptStore {
  /// Writes [request]'s upload receipt and `updatedAt` in place. Returns null
  /// when the draft is missing, has another manifest version, or a full save
  /// of [request] would change anything else: other media files, another
  /// fingerprint, or any other field.
  Future<PublishDraft?> updateUploadReceipt(PublishDraftSaveRequest request);
}

class FilePublishDraftStore
    implements
        PublishDraftStore,
        PublishDraftClipGroupMembershipStore,
        PublishDraftSchedulePlanStore,
        PublishDraftUploadReceiptStore,
        ClipGroupDraftStore,
        ClipGroupDraftRollbackStore {
  FilePublishDraftStore({
    required Directory rootDirectory,
    required Directory ownerRootBoundary,
    required String ownerUserId,
    Future<void> Function()? beforePromotion,
    Future<void> Function(Directory directory)? deleteDraftDirectory,
  })  : _rootDirectory = rootDirectory,
        _ownerRootBoundary = ownerRootBoundary,
        _ownerUserId = ownerUserId,
        _beforePromotion = beforePromotion,
        _deleteDraftDirectory = deleteDraftDirectory;

  static final RegExp _safeId = RegExp(r'^[A-Za-z0-9_-]{1,80}$');
  static final RegExp _safeRelativePath = RegExp(
    r'^[A-Za-z0-9_.-]+(?:/[A-Za-z0-9_.-]+)*$',
  );
  static final RegExp _submissionRequestId = RegExp(
    r'^submit_[0-9a-f]{64}$',
  );

  final Directory _rootDirectory;
  final Directory _ownerRootBoundary;
  final String _ownerUserId;
  final Future<void> Function()? _beforePromotion;
  final Future<void> Function(Directory directory)? _deleteDraftDirectory;
  static final Map<String, Future<void>> _operationTails = {};

  /// The fingerprint this store last computed for each draft, and whether
  /// the cover image was hashed into it. Whether a cover digest went in
  /// changes the fingerprint, so a saved fingerprint equal to this one was
  /// made the same way.
  final Map<String, ({String fingerprint, bool includesCover})>
      _hashedFingerprints = {};
  late final _clipGroups = FileClipGroupDraftRepository(
    rootDirectory: _rootDirectory,
    ownerUserId: _ownerUserId,
    validateBoundary: _validateOwnerRootBoundary,
    serialize: <T>(Future<T> Function() operation) =>
        _runSerialized<T>('__clip_groups__', operation, validateId: false),
  );

  @override
  Future<ClipGroupDraft?> loadClipGroup(String id) =>
      _clipGroups.loadClipGroup(id);
  @override
  Future<List<ClipGroupDraft>> listClipGroups() => _clipGroups.listClipGroups();
  @override
  Future<ClipGroupDraft> saveClipGroup(ClipGroupDraft group,
          {required int? expectedRevision}) =>
      _clipGroups.saveClipGroup(group, expectedRevision: expectedRevision);
  @override
  Future<void> deleteClipGroup(String id) => _clipGroups.deleteClipGroup(id);

  @override
  Future<bool> deleteUnacceptedClipGroup(String id,
          {required int expectedRevision}) =>
      _clipGroups.deleteUnacceptedClipGroup(id,
          expectedRevision: expectedRevision);

  @override
  Future<PublishDraft> saveDraft(PublishDraftSaveRequest request) =>
      Future.sync(() => _runSerialized(request.id, () async {
            _validateId(request.id);
            await _validateSaveRequest(request);
            await _rootDirectory.create(recursive: true);

            final target = _draftDirectory(request.id);
            final next = _siblingDirectory(target, '.next');
            final backup = _siblingDirectory(target, '.backup');
            await _recoverIfNeeded(request.id);

            final hadTarget = await target.exists();
            await _deleteDirectoryIfExists(next);
            _throwIfSaveCancelled(request);
            await next.create(recursive: true);

            try {
              final manifest = await _materializeRequest(request, next);
              await File(_join(next.path, 'manifest.json')).writeAsString(
                jsonEncode(manifest),
                flush: true,
              );
              final validated = await _readDraft(next, request.id);
              if (validated == null) {
                throw const PublishDraftValidationException(
                  'Draft could not be validated before saving.',
                );
              }

              _throwIfSaveCancelled(request);
              await _beforePromotion?.call();
              // The last stop: once promotion starts the save completes.
              _throwIfSaveCancelled(request);
              var rotatedTarget = false;
              try {
                if (hadTarget) {
                  await _deleteDirectoryIfExists(backup);
                  await target.rename(backup.path);
                  rotatedTarget = true;
                }
                await next.rename(target.path);
                await _deleteDirectoryIfExists(backup);
              } catch (_) {
                if (rotatedTarget &&
                    !await target.exists() &&
                    await backup.exists()) {
                  try {
                    await backup.rename(target.path);
                  } catch (_) {
                    // Keep recovery artifacts when the filesystem cannot restore.
                  }
                }
                rethrow;
              }
              return (await _readDraft(target, request.id))!;
            } on PublishDraftSaveCancelledException {
              await _abandonCancelledSave(request, next);
              rethrow;
            } catch (_) {
              if (hadTarget) {
                await _deleteDirectoryIfExists(next);
              } else {
                await _dropUnfinishedFirstSave(request, next);
              }
              rethrow;
            }
          }));

  /// A first save that failed before its draft was complete (often a full
  /// phone) leaves nothing to recover, so its partial clip is deleted and a
  /// moved part goes back to the caller. A complete `.next` whose promotion
  /// failed stays for [_recoverIfNeeded]. Never throws: the save's own
  /// error is the one reported.
  Future<void> _dropUnfinishedFirstSave(
      PublishDraftSaveRequest request, Directory next) async {
    try {
      if (await _readDraft(next, request.id) != null) return;
    } catch (_) {
      return;
    }
    await _abandonCancelledSave(request, next);
  }

  /// Throws [PublishDraftSaveCancelledException] once [request]'s caller has
  /// stopped the save; never for a request without a cancel check. A check
  /// that throws counts as a stop, as in the clip split service.
  static void _throwIfSaveCancelled(PublishDraftSaveRequest request) {
    final isCancelled = request.isCancelled;
    if (isCancelled == null) return;
    bool stop;
    try {
      stop = isCancelled();
    } catch (_) {
      stop = true;
    }
    if (stop) throw const PublishDraftSaveCancelledException();
  }

  /// A stopped save keeps nothing new, nor does a first save that failed
  /// before its draft was complete ([_dropUnfinishedFirstSave]): a moved
  /// video goes back to the caller and the folder, which may hold a copy of
  /// a whole clip, is deleted. The draft folder itself was never touched.
  Future<void> _abandonCancelledSave(
      PublishDraftSaveRequest request, Directory next) async {
    final moved = File(_resolveRelative(next, _videoRelativePath(request)).path);
    try {
      if (request.moveVideoFile &&
          !await request.videoFile.exists() &&
          await moved.exists()) {
        await moved.rename(request.videoFile.path);
      }
    } catch (_) {
      // The caller's disposable part is lost with the folder below.
    }
    try {
      await _deleteDirectoryIfExists(next);
    } catch (_) {
      // The next save of this ID clears it first; the stop still stands.
    }
  }

  /// The plain `File.copy` unless [request] can be stopped; then a copy in
  /// chunks that asks between them, with both files closed on any exit.
  Future<void> _copyFile(
      PublishDraftSaveRequest request, File source, File target) async {
    if (request.isCancelled == null) {
      await source.copy(target.path);
      return;
    }
    final input = await source.open();
    try {
      final output = await target.open(mode: FileMode.writeOnly);
      try {
        final buffer = Uint8List(_cancellableCopyChunkBytes);
        while (true) {
          _throwIfSaveCancelled(request);
          final read = await input.readInto(buffer);
          if (read <= 0) break;
          await output.writeFrom(buffer, 0, read);
        }
      } finally {
        await output.close();
      }
    } finally {
      await input.close();
    }
  }

  static const _cancellableCopyChunkBytes = 4 * 1024 * 1024;

  @override
  Future<PublishDraft?> loadDraft(String draftId) =>
      Future.sync(() => _runSerialized(draftId, () => _loadLocked(draftId)));

  /// Reads one draft after finishing any interrupted save of it. The caller
  /// holds the store's lock.
  Future<PublishDraft?> _loadLocked(String draftId) async {
    _validateId(draftId);
    // A complete draft is returned from the read recovery already made, so
    // its manifest, video and cover are checked once instead of twice.
    final current = await _recoverIfNeeded(draftId);
    return current ?? _readDraft(_draftDirectory(draftId), draftId);
  }

  @override
  Future<PublishDraft?> updateClipGroupMembership(
    String draftId, {
    required String? clipGroupId,
    required bool isClipGroupSource,
    required DateTime updatedAt,
  }) =>
      _updateManifestInPlace(
        draftId,
        updatedAt: updatedAt,
        validate: () {
          if (clipGroupId != null && !isValidClipGroupId(clipGroupId)) {
            throw const PublishDraftValidationException(
              'Clip group ID is invalid.',
            );
          }
        },
        change: (manifest) {
          manifest
            ..remove('clipGroupId')
            ..remove('isClipGroupSource');
          if (clipGroupId != null) {
            manifest['clipGroupId'] = clipGroupId;
            manifest['isClipGroupSource'] = isClipGroupSource;
          }
        },
        invalidMessage:
            'Draft could not be validated after its clip group changed.',
      );

  @override
  Future<PublishDraft?> updatePlatformSchedulePlan(
    String draftId, {
    required PlatformSchedulePlan plan,
    required DateTime updatedAt,
  }) =>
      _updateManifestInPlace(
        draftId,
        updatedAt: updatedAt,
        change: (manifest) => manifest['platformSchedulePlan'] = plan.toJson(),
        invalidMessage:
            'Draft could not be validated after its schedule plan changed.',
      );

  @override
  Future<PublishDraft?> updateUploadReceipt(PublishDraftSaveRequest request) {
    late Map<String, Object?> replacement;
    return _updateManifestInPlace(
      request.id,
      updatedAt: request.updatedAt,
      accept: (current, manifest) {
        final built = _receiptOnlyManifest(request, current, manifest);
        if (built == null) return false;
        replacement = built;
        return true;
      },
      // Exactly the manifest a full save of [request] writes.
      change: (manifest) => manifest
        ..clear()
        ..addAll(replacement),
      invalidMessage:
          'Draft could not be validated after its upload receipt changed.',
    );
  }

  /// The manifest a full save of [request] would write over [current], or
  /// null unless that save would change only the upload receipt and
  /// `updatedAt`: [request] names the draft's own video and cover files, so
  /// their copies would be byte-identical; this store hashed those files for
  /// the saved fingerprint with the same watermark choice and the same use
  /// of the cover, so it would compute that fingerprint again; the receipt
  /// is bound to it; and every other field is as saved.
  Map<String, Object?>? _receiptOnlyManifest(
    PublishDraftSaveRequest request,
    PublishDraft current,
    Map<String, Object?> saved,
  ) {
    final receipt = request.uploadedMedia;
    final fingerprint = current.mediaContentFingerprint;
    final hashed = _hashedFingerprints[request.id];
    if (receipt == null ||
        fingerprint == null ||
        hashed == null ||
        hashed.fingerprint != fingerprint ||
        receipt.mediaContentFingerprint != fingerprint ||
        request.moveVideoFile ||
        !_isSamePath(request.videoFile.path, current.videoPath) ||
        (request.coverImageFile == null) != (request.coverDesign == null)) {
      return null;
    }
    Map<String, Object?>? cover;
    final coverImage = request.coverImageFile;
    if (coverImage != null) {
      final savedCover = current.cover;
      final savedCoverJson = saved['cover'];
      final source = request.coverSourceImageFile;
      final savedSource = savedCover?.sourceImagePath;
      final savedSourceSize =
          savedCoverJson is Map ? savedCoverJson['sourceImageSizeBytes'] : null;
      if (savedCover == null ||
          !_isSamePath(coverImage.path, savedCover.imagePath) ||
          (source == null) != (savedSource == null) ||
          (source != null &&
              (!_isSamePath(source.path, savedSource!) ||
                  savedSourceSize is! int))) {
        return null;
      }
      cover = _coverManifest(
        request,
        // Checked against the files when the draft was read above.
        sizeBytes: savedCover.sizeBytes,
        sourceImageSizeBytes: source == null ? null : savedSourceSize as int,
      );
    }
    if ((_fingerprintUsesCover(request) && cover != null) !=
        hashed.includesCover) {
      return null;
    }
    final manifest = _manifestFor(
      request,
      videoSizeBytes: current.videoSizeBytes,
      cover: cover,
      mediaContentFingerprint: fingerprint,
    );
    if (!manifest.containsKey('uploadedMedia')) return null;
    final Object? written;
    try {
      written = jsonDecode(jsonEncode(manifest));
    } on JsonUnsupportedObjectError {
      return null;
    }
    const receiptKeys = {'uploadedMedia', 'updatedAt'};
    bool isOther(String key) => !receiptKeys.contains(key);
    if (written is! Map ||
        !_sameJson(
          {
            for (final entry in written.entries)
              if (isOther(entry.key as String)) entry.key: entry.value,
          },
          {
            for (final entry in saved.entries)
              if (isOther(entry.key)) entry.key: entry.value,
          },
        )) {
      return null;
    }
    return manifest;
  }

  static bool _isSamePath(String a, String b) =>
      File(a).absolute.path == File(b).absolute.path;

  /// Whether two decoded JSON values hold the same data, in any key order.
  static bool _sameJson(Object? a, Object? b) {
    if (a is Map && b is Map) {
      return a.length == b.length &&
          a.entries.every((entry) =>
              b.containsKey(entry.key) && _sameJson(entry.value, b[entry.key]));
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_sameJson(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }

  /// Changes a few manifest keys plus `updatedAt` and nothing else, so the
  /// video, covers, upload receipt and media fingerprint stay as they are.
  /// Null when the draft is missing or needs a full save, including when
  /// [accept], given the saved draft and manifest before anything is
  /// written, says so.
  Future<PublishDraft?> _updateManifestInPlace(
    String draftId, {
    required DateTime updatedAt,
    required void Function(Map<String, Object?> manifest) change,
    required String invalidMessage,
    void Function()? validate,
    bool Function(PublishDraft current, Map<String, Object?> manifest)?
        accept,
  }) =>
      Future.sync(() => _runSerialized(draftId, () async {
            _validateId(draftId);
            validate?.call();
            await _recoverIfNeeded(draftId);
            final target = _draftDirectory(draftId);
            final current = await _readDraft(target, draftId);
            if (current == null ||
                current.version != publishDraftManifestVersion ||
                updatedAt.isBefore(current.createdAt)) {
              return null;
            }
            final manifestFile = File(_join(target.path, 'manifest.json'));
            final previous = await manifestFile.readAsString();
            final manifest = Map<String, Object?>.from(
              jsonDecode(previous) as Map,
            );
            if (accept != null && !accept(current, manifest)) return null;
            manifest['updatedAt'] = updatedAt.toUtc().toIso8601String();
            change(manifest);
            // Replace it by rename so a reader never sees a partly written
            // manifest.
            final pending = File(_join(target.path, 'manifest.json.update'));
            await pending.writeAsString(jsonEncode(manifest), flush: true);
            await pending.rename(manifestFile.path);
            final updated = await _readDraft(target, draftId);
            if (updated == null) {
              await manifestFile.writeAsString(previous, flush: true);
              throw PublishDraftValidationException(invalidMessage);
            }
            return updated;
          }));

  @override
  Future<List<PublishDraft>> listDrafts() async {
    _validateOwnerUserId();
    if (!await _rootDirectory.exists()) return const [];

    final ids = <String>{};
    await for (final entity in _rootDirectory.list(followLinks: false)) {
      if (entity is! Directory) continue;
      var name = _basename(entity.path);
      for (final suffix in const ['.next', '.backup']) {
        if (name.endsWith(suffix)) {
          name = name.substring(0, name.length - suffix.length);
        }
      }
      if (_safeId.hasMatch(name)) ids.add(name);
    }

    // One turn of the lock for the whole list, with the drafts read side by
    // side: each draft has its own folder, and reading them one after another
    // kept Home on the previous draft for seconds on a busy phone.
    final loaded = await _runSerialized(
      '__list__',
      () => Future.wait([for (final id in ids) _loadLocked(id)]),
      validateId: false,
    );
    final drafts = loaded.whereType<PublishDraft>().toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return List.unmodifiable(drafts);
  }

  @override
  Future<void> deleteDraft(String draftId) =>
      Future.sync(() => _runSerialized(draftId, () async {
            _validateId(draftId);
            final target = _draftDirectory(draftId);
            final artifacts = [
              target,
              _siblingDirectory(target, '.next'),
              _siblingDirectory(target, '.backup'),
            ];
            for (final artifact in artifacts) {
              try {
                final deleteDirectory =
                    _deleteDraftDirectory ?? _deleteDirectoryIfExists;
                await deleteDirectory(artifact);
              } catch (_) {
                // Try every artifact before checking the raw filesystem. A
                // partial delete must never be reported as a successful erase.
              }
            }
            final leftovers = <String>[];
            for (final artifact in artifacts) {
              final type = await FileSystemEntity.type(
                artifact.path,
                followLinks: false,
              );
              if (type != FileSystemEntityType.notFound) {
                leftovers.add(artifact.path);
              }
            }
            if (leftovers.isNotEmpty) {
              throw FileSystemException(
                'Draft files could not be deleted completely.',
                target.path,
              );
            }
          }));

  @override
  Future<void> deleteAllDrafts() =>
      Future.sync(() => _runSerialized('__all__', () async {
            _validateOwnerRootBoundary();
            final rootType = await FileSystemEntity.type(
              _rootDirectory.path,
              followLinks: false,
            );
            if (rootType == FileSystemEntityType.notFound) return;
            if (rootType != FileSystemEntityType.directory) {
              throw const PublishDraftValidationException(
                'Draft owner directory is unsafe.',
              );
            }
            await _rootDirectory.delete(recursive: true);
          }, validateId: false));

  Future<Map<String, Object?>> _materializeRequest(
    PublishDraftSaveRequest request,
    Directory next,
  ) async {
    final media = Directory(_join(next.path, 'media'));
    await media.create(recursive: true);

    final videoRelativePath = _videoRelativePath(request);
    final videoTarget = File(_resolveRelative(next, videoRelativePath).path);
    if (request.moveVideoFile) {
      try {
        // Same-volume rename: no second write of a large rendered part.
        await request.videoFile.rename(videoTarget.path);
      } on FileSystemException {
        await _copyFile(request, request.videoFile, videoTarget);
      }
    } else {
      await _copyFile(request, request.videoFile, videoTarget);
    }
    final videoSizeBytes = await videoTarget.length();

    Map<String, Object?>? cover;
    if (request.coverImageFile != null) {
      _throwIfSaveCancelled(request);
      final coverTarget =
          File(_resolveRelative(next, _coverRelativePath(request)).path);
      await request.coverImageFile!.copy(coverTarget.path);

      int? sourceSizeBytes;
      if (request.coverSourceImageFile != null) {
        final sourceTarget = File(
            _resolveRelative(next, _coverSourceRelativePath(request)!).path);
        await request.coverSourceImageFile!.copy(sourceTarget.path);
        sourceSizeBytes = await sourceTarget.length();
      }

      cover = _coverManifest(
        request,
        sizeBytes: await coverTarget.length(),
        sourceImageSizeBytes: sourceSizeBytes,
      );
    }

    _throwIfSaveCancelled(request);
    final usesCover = _fingerprintUsesCover(request);
    final mediaContentFingerprint = await publishMediaContentFingerprint(
      videoFile: videoTarget,
      watermarkEnabled: request.watermarkEnabled,
      fillsScreen: request.pictureFit == PublishPictureFit.fill,
      coverImageFile: usesCover && cover != null
          ? _resolveRelative(next, cover['imageRelativePath']! as String)
          : null,
      isCancelled: request.isCancelled,
    );
    _throwIfSaveCancelled(request);
    // Lets this draft's upload receipt be written in place later without
    // hashing these files again (see updateUploadReceipt).
    _hashedFingerprints[request.id] = (
      fingerprint: mediaContentFingerprint,
      includesCover: usesCover && cover != null,
    );
    return _manifestFor(
      request,
      videoSizeBytes: videoSizeBytes,
      cover: cover,
      mediaContentFingerprint: mediaContentFingerprint,
    );
  }

  String _videoRelativePath(PublishDraftSaveRequest request) =>
      'media/video${_safeExtension(request.videoFile.path, '.mp4')}';

  String _coverRelativePath(PublishDraftSaveRequest request) =>
      'media/cover${_safeExtension(request.coverImageFile!.path, '.jpg')}';

  String? _coverSourceRelativePath(PublishDraftSaveRequest request) =>
      request.coverSourceImageFile == null
          ? null
          : 'media/cover-source${_safeExtension(request.coverSourceImageFile!.path, '.png')}';

  /// The manifest's cover entry for [request]'s cover, whose copies hold
  /// [sizeBytes] and [sourceImageSizeBytes] bytes.
  Map<String, Object?> _coverManifest(
    PublishDraftSaveRequest request, {
    required int sizeBytes,
    required int? sourceImageSizeBytes,
  }) =>
      {
        'imageRelativePath': _coverRelativePath(request),
        'sizeBytes': sizeBytes,
        'durationMs': request.coverDurationMs,
        'sourceKind': request.coverSourceKind.name,
        'sourceImageRelativePath': _coverSourceRelativePath(request),
        'sourceImageSizeBytes': sourceImageSizeBytes,
        'sourceImageName': request.coverSourceImageName,
        'design': _coverDesignToJson(request.coverDesign!),
      };

  /// Whether [request]'s fingerprint hashes its cover image, when it has one.
  static bool _fingerprintUsesCover(PublishDraftSaveRequest request) =>
      // Keep historical non-Meta upload receipts bound to their original
      // digest. A new request has no receipt and includes the chosen image on
      // all channels.
      request.uploadedMedia == null ||
      request.uploadedMedia!.coverImageS3Key != null ||
      request.platformApiValues.any(
          (value) => value == 'INSTAGRAM_REELS' || value == 'FACEBOOK_REELS');

  /// The manifest a full save writes for [request], once its video copy
  /// holds [videoSizeBytes] bytes and its media hash to
  /// [mediaContentFingerprint].
  Map<String, Object?> _manifestFor(
    PublishDraftSaveRequest request, {
    required int videoSizeBytes,
    required Map<String, Object?>? cover,
    required String mediaContentFingerprint,
  }) {
    final platforms = request.platformApiValues.toList()..sort();
    final uploadedMedia = request.uploadedMedia;
    final submissionRequestId = _buildSubmissionRequestId(request.id);
    return {
      'version': publishDraftManifestVersion,
      'id': request.id,
      'ownerUserId': _ownerUserId,
      'submissionRequestId': submissionRequestId,
      'mediaContentFingerprint': mediaContentFingerprint,
      if (uploadedMedia != null &&
          uploadedMedia.mediaContentFingerprint == mediaContentFingerprint)
        'uploadedMedia': {
          'mediaContentFingerprint': mediaContentFingerprint,
          'videoS3Key': uploadedMedia.videoS3Key,
          'coverImageS3Key': uploadedMedia.coverImageS3Key,
          if (uploadedMedia.videoPreparationPolicy != null)
            'videoPreparationPolicy': uploadedMedia.videoPreparationPolicy,
          if (uploadedMedia.videoDurationSeconds != null)
            'videoDurationSeconds': uploadedMedia.videoDurationSeconds,
          if (uploadedMedia.videoMetadata != null)
            'videoMetadata': uploadedMedia.videoMetadata!.toJson(),
          // Written only when present, so other receipts keep their shape.
          ..._platformVideosToJson(uploadedMedia.platformVideoS3Keys,
              uploadedMedia.platformVideoMetadata),
          // Optional and absent from receipts without trimmed parts.
          if (uploadedMedia.videoRange != null)
            'videoRange': uploadedMedia.videoRange!.toJson(),
          if (uploadedMedia.additionalVideos.isNotEmpty)
            'additionalVideos': [
              for (final video in uploadedMedia.additionalVideos)
                _uploadedVideoToJson(video),
            ],
        },
      'createdAt': request.createdAt.toUtc().toIso8601String(),
      'updatedAt': request.updatedAt.toUtc().toIso8601String(),
      'videoName': request.videoName,
      'videoRelativePath': _videoRelativePath(request),
      'videoSizeBytes': videoSizeBytes,
      'videoWidth': request.videoWidth,
      'videoHeight': request.videoHeight,
      'caption': request.caption,
      'captionNeedsReview': request.captionNeedsReview,
      'aiGuidance': request.aiGuidance,
      'captionLanguage': request.captionLanguage,
      'watermarkEnabled': request.watermarkEnabled,
      'platformApiValues': platforms,
      'platformSettings': request.platformSettings.toDraftJson(),
      'scheduledAt': request.scheduledAt?.toUtc().toIso8601String(),
      'cover': cover,
      if (isValidClipGroupId(request.clipGroupId)) ...{
        'clipGroupId': request.clipGroupId,
        'isClipGroupSource': request.isClipGroupSource,
      },
      // Optional and absent from older manifests, so no version bump.
      if (request.platformSchedulePlan != null)
        'platformSchedulePlan': request.platformSchedulePlan!.toJson(),
      // Optional like the schedule plan; a draft without trims omits it.
      if (request.channelTrimPlan?.isNotEmpty ?? false)
        'channelTrimPlan': request.channelTrimPlan!.toJson(),
      // Optional too, and not media: the fingerprint above ignores it.
      if (request.accountSet != null) 'accountSet': request.accountSet,
      // Optional and not media, like the account set.
      if (request.aiCaptionResult != null)
        'aiCaptionResult': request.aiCaptionResult!.toJson(),
      // Optional: only "fill" is written, so a draft that keeps the whole
      // picture looks as before. It changes the files, so the fingerprint
      // above covers it.
      if (request.pictureFit.draftValue case final fit?) 'pictureFit': fit,
    };
  }

  static Map<String, Object?> _uploadedVideoToJson(
          PublishDraftUploadedVideo video) =>
      {
        'range': video.range?.toJson(),
        'videoS3Key': video.videoS3Key,
        if (video.videoPreparationPolicy != null)
          'videoPreparationPolicy': video.videoPreparationPolicy,
        if (video.videoDurationSeconds != null)
          'videoDurationSeconds': video.videoDurationSeconds,
        if (video.videoMetadata != null)
          'videoMetadata': video.videoMetadata!.toJson(),
        ..._platformVideosToJson(
            video.platformVideoS3Keys, video.platformVideoMetadata),
      };

  /// A file's per-destination copies, or nothing when it has none.
  static Map<String, Object?> _platformVideosToJson(
          Map<String, String> keys, Map<String, PublishMediaMetadata> metadata) =>
      {
        if (keys.isNotEmpty)
          'platformVideoS3Keys': {
            for (final platform in keys.keys.toList()..sort())
              platform: keys[platform],
          },
        if (metadata.isNotEmpty)
          'platformVideoMetadata': {
            for (final entry in metadata.entries) entry.key: entry.value.toJson(),
          },
      };

  /// Strict like the rest of the receipt: a damaged upload record makes the
  /// draft unreadable instead of silently forgetting an upload.
  PublishDraftUploadedVideo _uploadedVideoFromJson(Object? value,
      {required String? coverImageS3Key}) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid uploaded video');
    }
    final rawRange = value['range'];
    final range = rawRange == null ? null : ChannelTrimRange.fromJson(rawRange);
    if (rawRange != null && range == null) {
      throw const FormatException('Invalid uploaded video range');
    }
    final rawDuration = value['videoDurationSeconds'];
    if (rawDuration != null &&
        (rawDuration is! num || !rawDuration.isFinite || rawDuration <= 0)) {
      throw const FormatException('Invalid uploaded video duration');
    }
    final rawMetadata = value['videoMetadata'];
    if (rawMetadata != null && rawMetadata is! Map<String, dynamic>) {
      throw const FormatException('Invalid uploaded video metadata');
    }
    final videoS3Key = _requiredString(value, 'videoS3Key');
    final platformVideos = _readPlatformVideos(value,
        videoS3Key: videoS3Key, coverImageS3Key: coverImageS3Key);
    return PublishDraftUploadedVideo(
      range: range,
      videoS3Key: videoS3Key,
      videoPreparationPolicy: value['videoPreparationPolicy'] == null
          ? null
          : _requiredString(value, 'videoPreparationPolicy'),
      videoDurationSeconds: (rawDuration as num?)?.toDouble(),
      videoMetadata: rawMetadata == null
          ? null
          : PublishMediaMetadata.fromJson(rawMetadata as Map<String, dynamic>),
      platformVideoS3Keys: platformVideos.keys,
      platformVideoMetadata: platformVideos.metadata,
    );
  }

  /// Finishes an interrupted save of [draftId]. Returns the draft when its
  /// folder was already complete, or null when it had to be recovered (or
  /// there is nothing to recover) and must be read again.
  Future<PublishDraft?> _recoverIfNeeded(String draftId) async {
    final target = _draftDirectory(draftId);
    final next = _siblingDirectory(target, '.next');
    final backup = _siblingDirectory(target, '.backup');
    final targetDraft = await _readDraft(target, draftId);

    if (targetDraft != null) {
      await _deleteDirectoryIfExists(next);
      await _deleteDirectoryIfExists(backup);
      return targetDraft;
    }

    final nextDraft = await _readDraft(next, draftId);
    final backupDraft = await _readDraft(backup, draftId);

    if (nextDraft != null) {
      await _deleteDirectoryIfExists(target);
      await next.rename(target.path);
      await _deleteDirectoryIfExists(backup);
      return null;
    }
    if (backupDraft != null) {
      await _deleteDirectoryIfExists(target);
      await backup.rename(target.path);
      return null;
    }
    await _deleteUnfinishedNext(next);
    return null;
  }

  /// Deletes [next] when it never held a draft: a first save that stopped
  /// while the clip was copied in (the app was closed, or the phone ran out
  /// of space). No list shows such a folder, yet its partial clip kept the
  /// space for good (review 2026-12-10). The manifest is written last, so a
  /// folder without a readable one never held a draft; a folder whose
  /// manifest parses stays, since a newer app may own it. Every store
  /// operation of this owner runs in turn ([_runSerialized]), so no save is
  /// writing [next] meanwhile. Best effort: a failed delete is tried again
  /// the next time the drafts are read.
  Future<void> _deleteUnfinishedNext(Directory next) async {
    try {
      if (!await next.exists()) return;
      final manifest = File(_join(next.path, 'manifest.json'));
      if (await manifest.exists()) {
        try {
          jsonDecode(await manifest.readAsString());
          return;
        } on FormatException {
          // Cut off while it was written: the save never finished.
        }
      }
      await next.delete(recursive: true);
    } catch (_) {
      // Listing and loading drafts must not fail over leftover files.
    }
  }

  Future<PublishDraft?> _readDraft(
    Directory directory,
    String expectedId,
  ) async {
    if (!await directory.exists()) return null;
    final manifestFile = File(_join(directory.path, 'manifest.json'));
    if (!await manifestFile.exists()) return null;
    try {
      final decoded = jsonDecode(await manifestFile.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      final manifest = Map<String, Object?>.from(decoded);
      final manifestVersion = manifest['version'];
      if ((manifestVersion != publishDraftManifestVersion &&
              manifestVersion != legacyPublishDraftManifestVersion) ||
          manifest['id'] != expectedId ||
          manifest['ownerUserId'] != _ownerUserId) {
        return null;
      }
      final submissionRequestId = _requiredString(
        manifest,
        'submissionRequestId',
      );
      if (!_submissionRequestId.hasMatch(submissionRequestId)) return null;
      final fingerprint = manifest['mediaContentFingerprint'];
      if (fingerprint != null &&
          (fingerprint is! String ||
              !RegExp(r'^[0-9a-f]{64}$').hasMatch(fingerprint))) {
        return null;
      }
      PublishDraftUploadedMedia? uploadedMedia;
      final uploadedValue = manifest['uploadedMedia'];
      if (uploadedValue != null) {
        if (uploadedValue is! Map<String, dynamic> ||
            uploadedValue['mediaContentFingerprint'] != fingerprint ||
            fingerprint is! String) {
          return null;
        }
        final rawDuration = uploadedValue['videoDurationSeconds'];
        if (rawDuration != null &&
            (rawDuration is! num ||
                !rawDuration.isFinite ||
                rawDuration <= 0)) {
          return null;
        }
        final rawMetadata = uploadedValue['videoMetadata'];
        if (rawMetadata != null && rawMetadata is! Map<String, dynamic>) {
          return null;
        }
        final videoS3Key = _requiredString(uploadedValue, 'videoS3Key');
        final coverImageS3Key = uploadedValue['coverImageS3Key'] == null
            ? null
            : _requiredString(uploadedValue, 'coverImageS3Key');
        final platformVideos = _readPlatformVideos(uploadedValue,
            videoS3Key: videoS3Key, coverImageS3Key: coverImageS3Key);
        final rawRange = uploadedValue['videoRange'];
        final videoRange =
            rawRange == null ? null : ChannelTrimRange.fromJson(rawRange);
        if (rawRange != null && videoRange == null) return null;
        final rawAdditional = uploadedValue['additionalVideos'];
        if (rawAdditional != null && rawAdditional is! List) return null;
        final additionalVideos = [
          for (final value in (rawAdditional as List?) ?? const [])
            _uploadedVideoFromJson(value, coverImageS3Key: coverImageS3Key),
        ];
        uploadedMedia = PublishDraftUploadedMedia(
          mediaContentFingerprint: fingerprint,
          videoS3Key: videoS3Key,
          coverImageS3Key: coverImageS3Key,
          videoPreparationPolicy:
              uploadedValue['videoPreparationPolicy'] == null
                  ? null
                  : _requiredString(uploadedValue, 'videoPreparationPolicy'),
          videoDurationSeconds: (rawDuration as num?)?.toDouble(),
          videoMetadata: rawMetadata == null
              ? null
              : PublishMediaMetadata.fromJson(
                  rawMetadata as Map<String, dynamic>),
          platformVideoS3Keys: platformVideos.keys,
          platformVideoMetadata: platformVideos.metadata,
          videoRange: videoRange,
          additionalVideos: List.unmodifiable(additionalVideos),
        );
      }

      final videoRelativePath = _requiredString(manifest, 'videoRelativePath');
      final videoFile = _resolveRelative(directory, videoRelativePath);
      final expectedVideoSize = _requiredPositiveInt(
        manifest,
        'videoSizeBytes',
      );
      if (!await videoFile.exists() ||
          await videoFile.length() != expectedVideoSize) {
        return null;
      }

      final createdAt = DateTime.parse(_requiredString(manifest, 'createdAt'));
      final updatedAt = DateTime.parse(_requiredString(manifest, 'updatedAt'));
      final platformValues = manifest['platformApiValues'];
      if (platformValues is! List ||
          platformValues.any((value) => value is! String)) {
        return null;
      }
      if (manifestVersion == publishDraftManifestVersion &&
          !manifest.containsKey('platformSettings')) {
        return null;
      }
      final platformSettings = PlatformPublishSettings.fromDraftJson(
        manifest['platformSettings'],
        strict: manifestVersion == publishDraftManifestVersion,
      );

      PublishDraftCover? cover;
      final coverValue = manifest['cover'];
      if (coverValue != null) {
        if (coverValue is! Map<String, dynamic>) return null;
        cover = await _readCover(
          directory,
          Map<String, Object?>.from(coverValue),
        );
        if (cover == null) return null;
      }

      final rawGroupId = manifest['clipGroupId'];
      final groupId = rawGroupId is String && isValidClipGroupId(rawGroupId)
          ? rawGroupId
          : null;
      return PublishDraft(
        version: manifestVersion as int,
        id: expectedId,
        ownerUserId: _ownerUserId,
        submissionRequestId: submissionRequestId,
        mediaContentFingerprint: fingerprint as String?,
        uploadedMedia: uploadedMedia,
        clipGroupId: groupId,
        isClipGroupSource:
            groupId != null && manifest['isClipGroupSource'] == true,
        createdAt: createdAt,
        updatedAt: updatedAt,
        videoPath: videoFile.path,
        videoName: _requiredString(manifest, 'videoName'),
        videoSizeBytes: expectedVideoSize,
        videoWidth: _optionalPositiveInt(manifest['videoWidth']),
        videoHeight: _optionalPositiveInt(manifest['videoHeight']),
        caption: _requiredString(manifest, 'caption', allowEmpty: true),
        captionLanguage: readCaptionOutputLanguage(manifest['captionLanguage']),
        captionNeedsReview: manifest.containsKey('captionNeedsReview')
            ? _requiredBool(manifest, 'captionNeedsReview')
            : false,
        aiGuidance: _requiredString(
          manifest,
          'aiGuidance',
          allowEmpty: true,
        ),
        watermarkEnabled: _requiredBool(manifest, 'watermarkEnabled'),
        platformApiValues: Set.unmodifiable(platformValues.cast<String>()),
        platformSettings: platformSettings,
        scheduledAt: _optionalDateTime(manifest['scheduledAt']),
        cover: cover,
        // A damaged plan reads as null instead of hiding the whole draft.
        platformSchedulePlan:
            PlatformSchedulePlan.fromJson(manifest['platformSchedulePlan']),
        // Likewise a damaged trim plan reads as no plan.
        channelTrimPlan: _readChannelTrimPlan(manifest['channelTrimPlan']),
        accountSet: _readAccountSet(manifest['accountSet']),
        // A damaged answer reads as none instead of hiding the draft.
        aiCaptionResult:
            PublishDraftAiCaptionResult.fromJson(manifest['aiCaptionResult']),
        pictureFit: PublishPictureFit.fromDraftValue(manifest['pictureFit']),
      );
    } on FormatException {
      return null;
    } on PublishDraftValidationException {
      return null;
    } on TypeError {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  /// A set number, or null when absent (drafts saved before sets were
  /// remembered) or damaged, which posts through the current choice.
  static int? _readAccountSet(Object? value) =>
      value is int && value > 0 ? value : null;

  static ChannelTrimPlan? _readChannelTrimPlan(Object? json) {
    try {
      final plan = ChannelTrimPlan.fromJson(json);
      return plan == null || plan.isEmpty ? null : plan;
    } catch (_) {
      return null;
    }
  }

  Future<PublishDraftCover?> _readCover(
    Directory directory,
    Map<String, Object?> json,
  ) async {
    final imageFile = _resolveRelative(
      directory,
      _requiredString(json, 'imageRelativePath'),
    );
    final expectedImageSize = _requiredPositiveInt(json, 'sizeBytes');
    if (!await imageFile.exists() ||
        await imageFile.length() != expectedImageSize) {
      return null;
    }

    String? sourceImagePath;
    final sourceRelativePath = json['sourceImageRelativePath'];
    if (sourceRelativePath != null) {
      if (sourceRelativePath is! String) return null;
      final sourceFile = _resolveRelative(directory, sourceRelativePath);
      final expectedSourceSize = _requiredPositiveInt(
        json,
        'sourceImageSizeBytes',
      );
      if (!await sourceFile.exists() ||
          await sourceFile.length() != expectedSourceSize) {
        return null;
      }
      sourceImagePath = sourceFile.path;
    }

    final designValue = json['design'];
    if (designValue is! Map<String, dynamic>) return null;
    final sourceKindName = _requiredString(json, 'sourceKind');
    final sourceKind = CoverSourceKind.values
        .where((value) => value.name == sourceKindName)
        .firstOrNull;
    if (sourceKind == null) return null;

    return PublishDraftCover(
      imagePath: imageFile.path,
      sizeBytes: expectedImageSize,
      design: _coverDesignFromJson(Map<String, Object?>.from(designValue)),
      durationMs: _optionalPositiveInt(json['durationMs']),
      sourceKind: sourceKind,
      sourceImagePath: sourceImagePath,
      sourceImageName: json['sourceImageName'] as String?,
    );
  }

  Future<void> _validateSaveRequest(PublishDraftSaveRequest request) async {
    if (!await request.videoFile.exists() ||
        await request.videoFile.length() <= 0) {
      throw const PublishDraftValidationException(
        'A non-empty local video is required.',
      );
    }
    if (request.videoName.trim().isEmpty ||
        request.createdAt.isAfter(request.updatedAt) ||
        (request.accountSet != null && request.accountSet! < 1)) {
      throw const PublishDraftValidationException('Draft metadata is invalid.');
    }
    if ((request.coverImageFile == null) != (request.coverDesign == null)) {
      throw const PublishDraftValidationException(
        'Cover image and design must be saved together.',
      );
    }
    if (request.coverImageFile != null &&
        (!await request.coverImageFile!.exists() ||
            await request.coverImageFile!.length() <= 0)) {
      throw const PublishDraftValidationException(
          'Cover image is unavailable.');
    }
    if (request.coverSourceImageFile != null &&
        (!await request.coverSourceImageFile!.exists() ||
            await request.coverSourceImageFile!.length() <= 0)) {
      throw const PublishDraftValidationException(
        'Cover source image is unavailable.',
      );
    }
  }

  String _buildSubmissionRequestId(String draftId) {
    final stableDraftIdentity = '$_ownerUserId\u0000$draftId';
    return 'submit_${sha256.convert(utf8.encode(stableDraftIdentity))}';
  }

  Map<String, Object?> _coverDesignToJson(CoverDesign design) => {
        'coverFrameTimeMs': design.coverFrameTimeMs,
        'text': design.text,
        'fontFamily': design.fontFamily.name,
        'fontWeight': design.fontWeight,
        'fontSize': design.fontSize,
        'textColor': design.textColor.toARGB32(),
        'backgroundColor': design.backgroundColor.toARGB32(),
        'dx': design.dx,
        'dy': design.dy,
      };

  CoverDesign _coverDesignFromJson(Map<String, Object?> json) {
    final fontFamilyName = _requiredString(json, 'fontFamily');
    final fontFamily = CoverFontFamily.values
        .where((value) => value.name == fontFamilyName)
        .firstOrNull;
    if (fontFamily == null) {
      throw const PublishDraftValidationException('Unknown cover font.');
    }
    return CoverDesign(
      coverFrameTimeMs: _requiredNonNegativeInt(json, 'coverFrameTimeMs'),
      text: _requiredString(json, 'text', allowEmpty: true),
      fontFamily: fontFamily,
      fontWeight: _requiredPositiveInt(json, 'fontWeight'),
      fontSize: _requiredPositiveNumber(json, 'fontSize'),
      textColor: Color(_requiredNonNegativeInt(json, 'textColor')),
      backgroundColor: Color(_requiredNonNegativeInt(json, 'backgroundColor')),
      dx: _requiredFiniteNumber(json, 'dx'),
      dy: _requiredFiniteNumber(json, 'dy'),
    );
  }

  File _resolveRelative(Directory directory, String relativePath) {
    if (!_safeRelativePath.hasMatch(relativePath) ||
        relativePath.split('/').any((part) => part == '.' || part == '..')) {
      throw const PublishDraftValidationException(
        'Draft contains an unsafe media path.',
      );
    }
    return File(
      _joinAll([directory.path, ...relativePath.split('/')]),
    );
  }

  Directory _draftDirectory(String id) =>
      Directory(_join(_rootDirectory.path, id));

  Directory _siblingDirectory(Directory directory, String suffix) =>
      Directory('${directory.path}$suffix');

  Future<T> _runSerialized<T>(
    String id,
    Future<T> Function() operation, {
    bool validateId = true,
  }) {
    _validateOwnerUserId();
    if (validateId) _validateId(id);
    final serializationKey = _serializationKey();
    final previous = _operationTails[serializationKey] ?? Future<void>.value();
    final future = previous.catchError((_) {}).then<T>((_) => operation());
    final tail = future.then<void>((_) {}, onError: (_, __) {});
    _operationTails[serializationKey] = tail;
    return future.whenComplete(() {
      if (identical(_operationTails[serializationKey], tail)) {
        _operationTails.remove(serializationKey);
      }
    });
  }

  String _serializationKey() {
    final normalizedRoot = _rootDirectory.absolute.path.replaceAll('\\', '/');
    final platformRoot =
        Platform.isWindows ? normalizedRoot.toLowerCase() : normalizedRoot;
    return platformRoot;
  }

  void _validateOwnerRootBoundary() {
    final normalizedRoot = _normalizedAbsolutePath(_rootDirectory);
    final normalizedBoundary = _normalizedAbsolutePath(_ownerRootBoundary);
    final normalizedParent = _normalizedAbsolutePath(_rootDirectory.parent);
    if (normalizedRoot == normalizedBoundary ||
        normalizedParent != normalizedBoundary) {
      throw const PublishDraftValidationException(
        'Draft owner directory is outside its storage boundary.',
      );
    }
  }

  String _normalizedAbsolutePath(Directory directory) {
    var value = directory.absolute.path.replaceAll('\\', '/');
    while (value.length > 1 && value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return Platform.isWindows ? value.toLowerCase() : value;
  }

  void _validateOwnerUserId() {
    if (_ownerUserId.trim().isEmpty || _ownerUserId.length > 256) {
      throw const PublishDraftValidationException('Draft owner is invalid.');
    }
  }

  void _validateId(String id) {
    if (!_safeId.hasMatch(id)) {
      throw const PublishDraftValidationException('Draft ID is invalid.');
    }
  }

  Future<void> _deleteDirectoryIfExists(Directory directory) async {
    if (await directory.exists()) await directory.delete(recursive: true);
  }

  String _safeExtension(String path, String fallback) {
    final name = _basename(path);
    final dot = name.lastIndexOf('.');
    if (dot <= 0) return fallback;
    final extension = name.substring(dot).toLowerCase();
    return RegExp(r'^\.[a-z0-9]{1,8}$').hasMatch(extension)
        ? extension
        : fallback;
  }

  String _basename(String path) {
    final normalized = path.replaceAll('\\', '/');
    return normalized.substring(normalized.lastIndexOf('/') + 1);
  }

  String _join(String left, String right) =>
      '$left${Platform.pathSeparator}$right';

  String _joinAll(List<String> parts) => parts.join(Platform.pathSeparator);

  /// Reads a receipt's optional per-destination copies. Absent fields are an
  /// older receipt (no copies). Anything malformed rejects the receipt, as
  /// the server would reject the same map.
  ({Map<String, String> keys, Map<String, PublishMediaMetadata> metadata})
      _readPlatformVideos(
    Map<String, Object?> json, {
    required String videoS3Key,
    required String? coverImageS3Key,
  }) {
    const invalid = PublishDraftValidationException(
        'platformVideoS3Keys is invalid.');
    final rawKeys = json['platformVideoS3Keys'];
    final rawMetadata = json['platformVideoMetadata'];
    if (rawKeys == null) {
      if (rawMetadata != null) throw invalid;
      return (keys: const {}, metadata: const {});
    }
    if (rawKeys is! Map<String, dynamic> || rawKeys.isEmpty) throw invalid;
    final platformValues = {
      for (final platform in SocialPlatform.values) platform.apiValue
    };
    final keys = <String, String>{};
    for (final entry in rawKeys.entries) {
      final value = entry.value;
      if (!platformValues.contains(entry.key) ||
          value is! String ||
          value.trim().isEmpty ||
          value == videoS3Key ||
          value == coverImageS3Key) {
        throw invalid;
      }
      keys[entry.key] = value;
    }
    final metadata = <String, PublishMediaMetadata>{};
    if (rawMetadata != null) {
      if (rawMetadata is! Map<String, dynamic>) throw invalid;
      for (final entry in rawMetadata.entries) {
        final value = entry.value;
        if (!keys.containsValue(entry.key) || value is! Map<String, dynamic>) {
          throw invalid;
        }
        metadata[entry.key] = PublishMediaMetadata.fromJson(value);
      }
    }
    return (keys: Map.unmodifiable(keys), metadata: Map.unmodifiable(metadata));
  }

  String _requiredString(
    Map<String, Object?> json,
    String key, {
    bool allowEmpty = false,
  }) {
    final value = json[key];
    if (value is! String || (!allowEmpty && value.trim().isEmpty)) {
      throw PublishDraftValidationException('$key is invalid.');
    }
    return value;
  }

  int _requiredPositiveInt(Map<String, Object?> json, String key) {
    final value = json[key];
    if (value is! int || value <= 0) {
      throw PublishDraftValidationException('$key is invalid.');
    }
    return value;
  }

  bool _requiredBool(Map<String, Object?> json, String key) {
    final value = json[key];
    if (value is! bool) {
      throw PublishDraftValidationException('$key is invalid.');
    }
    return value;
  }

  int _requiredNonNegativeInt(Map<String, Object?> json, String key) {
    final value = json[key];
    if (value is! int || value < 0) {
      throw PublishDraftValidationException('$key is invalid.');
    }
    return value;
  }

  double _requiredPositiveNumber(Map<String, Object?> json, String key) {
    final value = json[key];
    if (value is! num || !value.isFinite || value <= 0) {
      throw PublishDraftValidationException('$key is invalid.');
    }
    return value.toDouble();
  }

  double _requiredFiniteNumber(Map<String, Object?> json, String key) {
    final value = json[key];
    if (value is! num || !value.isFinite) {
      throw PublishDraftValidationException('$key is invalid.');
    }
    return value.toDouble();
  }

  int? _optionalPositiveInt(Object? value) {
    if (value == null) return null;
    if (value is! int || value <= 0) {
      throw const PublishDraftValidationException('Numeric value is invalid.');
    }
    return value;
  }

  DateTime? _optionalDateTime(Object? value) {
    if (value == null) return null;
    if (value is! String) {
      throw const PublishDraftValidationException('Date value is invalid.');
    }
    return DateTime.parse(value);
  }
}
