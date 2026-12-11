import 'dart:io';

import 'package:path_provider/path_provider.dart';

// Files Create post keeps across its steps (split parts, an edited clip, the
// chosen cover) live in folders under the app support folder.
//
// Android empties an app's cache folders whenever the phone runs low on
// storage, and `Directory.systemTemp` is one of them (`code_cache`): on a
// nearly full phone that happened about once a minute, so a clip or cover
// the seller had just made vanished before Save or Post. Android never
// purges the app support folder, so the app removes its own leftovers
// instead (removeStaleKeptWork).

// Folders this app run made, by name. Create post may hold a file of one
// for as long as it stays open, and each user of these folders deletes what
// it replaces or discards, so only folders an earlier run left (the app was
// closed or stopped meanwhile) count as leftovers.
final _keptWorkThisRun = <String>{};

String _folderName(String path) => path
    .split(RegExp(r'[\\/]'))
    .lastWhere((part) => part.isNotEmpty, orElse: () => path);

/// `<app support>/<folder>`, created when missing. Unlike the OS cache
/// folder, Android never empties it when storage runs low.
Future<Directory> keptWorkRoot(String folder,
    {Future<Directory> Function()? supportDirectory}) async {
  final support = await (supportDirectory ?? getApplicationSupportDirectory)();
  final root = Directory('${support.path}${Platform.pathSeparator}$folder');
  await root.create(recursive: true);
  return root;
}

/// Marks [directory] as made by this app run: [removeStaleKeptWork] never
/// removes it.
void keepWorkForThisRun(Directory directory) =>
    _keptWorkThisRun.add(_folderName(directory.path));

/// A new folder named [prefix]... in `<app support>/<folder>`, kept for this
/// app run. Leftovers in the same place are removed first.
Future<Directory> createKeptWorkDirectory({
  required String folder,
  required String prefix,
  required Duration staleAfter,
  Future<Directory> Function()? supportDirectory,
  DateTime Function()? now,
}) async {
  final root = await keptWorkRoot(folder, supportDirectory: supportDirectory);
  await removeStaleKeptWork(root,
      prefix: prefix, staleAfter: staleAfter, now: (now ?? DateTime.now)());
  final created = await root.createTemp(prefix);
  keepWorkForThisRun(created);
  return created;
}

// Folders whose leftovers this run has already looked for, as folder/prefix.
final _sweptThisRun = <String>{};

/// [removeStaleKeptWork] in `<app support>/<folder>` once per app run, so a
/// leftover an earlier run left goes even when nothing new is made there
/// (a seller who never edits a clip again). Later calls do nothing. Never
/// throws.
Future<void> removeStaleKeptWorkOncePerRun({
  required String folder,
  required String prefix,
  required Duration staleAfter,
  Future<Directory> Function()? supportDirectory,
  DateTime Function()? now,
}) async {
  if (!_sweptThisRun.add('$folder/$prefix')) return;
  try {
    final root = await keptWorkRoot(folder, supportDirectory: supportDirectory);
    await removeStaleKeptWork(root,
        prefix: prefix, staleAfter: staleAfter, now: (now ?? DateTime.now)());
  } catch (_) {
    // No app support folder here (tests, the web); nothing to remove.
  }
}

/// Removes the folders in [root] whose names start with [prefix] that this
/// run did not make and that are untouched for [staleAfter], judged by their
/// newest file (or the folder itself while it is empty), unless [keep] says
/// a folder is still in use. Other folders and files are left alone. Never
/// throws: a folder that cannot be read or removed is left for next time.
Future<void> removeStaleKeptWork(
  Directory root, {
  required String prefix,
  required Duration staleAfter,
  required DateTime now,
  Future<bool> Function(Directory folder)? keep,
}) async {
  try {
    if (!await root.exists()) return;
    await for (final entry in root.list(followLinks: false)) {
      if (entry is! Directory) continue;
      final name = _folderName(entry.path);
      if (!name.startsWith(prefix) || _keptWorkThisRun.contains(name)) {
        continue;
      }
      try {
        // A file being written keeps updating; judge by the newest one.
        DateTime? newest;
        await for (final item in entry.list(followLinks: false)) {
          final modified = (await item.stat()).modified;
          if (newest == null || modified.isAfter(newest)) newest = modified;
        }
        newest ??= (await entry.stat()).modified;
        if (now.difference(newest) <= staleAfter) continue;
        if (keep != null && await keep(entry)) continue;
        await entry.delete(recursive: true);
      } catch (_) {
        // Left for next time.
      }
    }
  } catch (_) {
    // Removing leftovers is best effort; it never blocks new work.
  }
}
