import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';

import '../../core/auth/auth_session.dart';
import 'publish_draft.dart';
import 'publish_draft_store.dart';

typedef PublishDraftSupportDirectoryLoader = Future<Directory> Function();

Future<PublishDraftStore?> createPublishDraftStoreForSession({
  PostDeeAuthSessionStore? sessionStore,
  PublishDraftSupportDirectoryLoader? loadSupportDirectory,
  bool isWeb = kIsWeb,
}) async {
  final ownerUserId =
      (sessionStore ?? PostDeeAuthSessionStore.instance).session.stableUserId;
  if (ownerUserId == null) return null;

  // A browser has no app folder to keep clips in. The website shows what the
  // server has and keeps no drafts, so screens get an empty list instead of a
  // storage error.
  if (isWeb) return const BrowserPublishDraftStore();

  final supportDirectory = await (loadSupportDirectory ??
      () async => Directory((await getApplicationSupportDirectory()).path))();
  final ownerRootBoundary = Directory(
    _joinAll([supportDirectory.path, 'publish-drafts', 'v1']),
  );
  final ownerDirectory = Directory(
    _joinAll([ownerRootBoundary.path, _encodePathSegment(ownerUserId)]),
  );
  return FilePublishDraftStore(
    rootDirectory: ownerDirectory,
    ownerRootBoundary: ownerRootBoundary,
    ownerUserId: ownerUserId,
  );
}

/// The website's draft store: nothing is kept on the device.
///
/// Reading finds nothing and deleting has nothing to delete. Saving is an
/// error, because the website does not create posts yet and a draft that
/// silently vanished would be worse than a visible failure.
class BrowserPublishDraftStore implements PublishDraftStore {
  const BrowserPublishDraftStore();

  @override
  Future<List<PublishDraft>> listDrafts() async => const [];

  @override
  Future<PublishDraft?> loadDraft(String draftId) async => null;

  @override
  Future<void> deleteDraft(String draftId) async {}

  @override
  Future<void> deleteAllDrafts() async {}

  @override
  Future<PublishDraft> saveDraft(PublishDraftSaveRequest request) =>
      Future.error(
        UnsupportedError('Drafts are not kept on the website.'),
      );
}

String _encodePathSegment(String value) =>
    base64Url.encode(utf8.encode(value)).replaceAll('=', '');

String _joinAll(List<String> parts) => parts.join(Platform.pathSeparator);
