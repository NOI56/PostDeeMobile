import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../uploader/kept_work_directory.dart';

/// Folder under the app support folder that reminder clips are downloaded
/// into. Android's share provider exposes this folder and nothing else
/// (`android/app/src/main/res/xml/reminder_share_paths.xml`), so a clip
/// stored anywhere else cannot be handed to another app.
const reminderClipsFolder = 'reminder_clips';

/// A reminder clip waits at most 7 days for the member; a day more covers a
/// member who opens the post just before it expires.
const reminderClipStaleAfter = Duration(days: 8);

/// `<app support>/reminder_clips`. On Android this is
/// `<files>/reminder_clips`: Flutter's app support folder is
/// `Context.getFilesDir()`, the folder the share provider's `files-path`
/// points into.
Future<Directory> reminderClipsRoot(
        {Future<Directory> Function()? supportDirectory}) =>
    keptWorkRoot(reminderClipsFolder, supportDirectory: supportDirectory);

/// A new folder in [reminderClipsRoot] for one download. Folders an earlier
/// app run left for longer than [reminderClipStaleAfter] are removed first.
Future<Directory> createReminderClipDirectory({
  Future<Directory> Function()? supportDirectory,
  DateTime Function()? now,
}) =>
    createKeptWorkDirectory(
      folder: reminderClipsFolder,
      prefix: 'reminder_',
      staleAfter: reminderClipStaleAfter,
      supportDirectory: supportDirectory,
      now: now,
    );

/// A phone app a reminder clip can be handed to.
enum ReminderTargetApp {
  instagram('com.instagram.android'),
  facebook('com.facebook.katana'),
  facebookLite('com.facebook.lite');

  const ReminderTargetApp(this.packageName);

  /// The Android package (ReminderShare.TARGET_PACKAGES).
  final String packageName;

  static ReminderTargetApp? fromPackageName(String name) {
    for (final app in values) {
      if (app.packageName == name) return app;
    }
    return null;
  }
}

/// Where a reminder post is finished, with the apps to try in order.
enum ReminderTarget {
  instagram([ReminderTargetApp.instagram]),
  facebook([ReminderTargetApp.facebook, ReminderTargetApp.facebookLite]);

  const ReminderTarget(this.apps);

  /// Apps that can finish this post, most preferred first.
  final List<ReminderTargetApp> apps;
}

/// How the clip reached the member, so the screen can say what to do next.
enum ReminderHandOffPath {
  /// The clip opened in [ReminderHandOff.app]'s share screen.
  sharedToApp,

  /// The clip was saved to the phone's videos and [ReminderHandOff.app]
  /// opened: the member picks the newest video there.
  savedAndOpenedApp,

  /// The phone's own share sheet opened: the target app is missing or
  /// refused the clip, and the member chooses where it goes.
  systemChooser,

  /// Nothing could take the clip.
  failed,

  /// The website and iOS cannot hand a file to a phone app: the member
  /// finishes on an Android phone.
  unsupported,
}

@immutable
class ReminderHandOff {
  const ReminderHandOff(
    this.path, {
    this.app,
    this.captionCopied = false,
    this.galleryUri,
    this.targetInstalled = true,
  });

  final ReminderHandOffPath path;

  /// False when no app of the [ReminderTarget] is installed on the phone, so
  /// the phone's share sheet opened because Instagram or Facebook is
  /// missing, not because it refused the clip.
  final bool targetInstalled;

  /// The app that received or opened, for [ReminderHandOffPath.sharedToApp]
  /// and [ReminderHandOffPath.savedAndOpenedApp].
  final ReminderTargetApp? app;

  /// Whether the caption is on the clipboard, ready to paste.
  final bool captionCopied;

  /// The saved video's content URI when it was saved to the phone's videos.
  final String? galleryUri;

  @override
  String toString() =>
      'ReminderHandOff($path, app: $app, captionCopied: $captionCopied, '
      'galleryUri: $galleryUri, targetInstalled: $targetInstalled)';
}

/// Dart side of ReminderShare.kt: hands a downloaded reminder clip to the
/// Instagram or Facebook app with the caption on the clipboard.
///
/// Only Android can do this. On the website and iOS every method answers
/// "not possible" without touching the platform. No method throws: platform
/// errors become `false`, `null` or an empty set.
class ReminderShareChannel {
  ReminderShareChannel({
    MethodChannel? channel,
    bool isWeb = kIsWeb,
    bool Function()? isAndroid,
    Future<void> Function(ClipboardData data)? setClipboard,
  })  : _channel = channel ?? defaultChannel,
        _supported = !isWeb && (isAndroid ?? _platformIsAndroid)(),
        _setClipboard = setClipboard ?? Clipboard.setData;

  static const defaultChannel =
      MethodChannel('com.postdee.postdee_mobile/reminder_share');

  final MethodChannel _channel;
  final bool _supported;
  final Future<void> Function(ClipboardData data) _setClipboard;

  /// Whether this build can hand clips to other apps.
  bool get isSupported => _supported;

  static bool _platformIsAndroid() => Platform.isAndroid;

  /// The target apps installed and enabled on this phone.
  Future<Set<ReminderTargetApp>> installedTargets() async {
    if (!_supported) return const <ReminderTargetApp>{};
    try {
      final names =
          await _channel.invokeListMethod<String>('installedTargets') ??
              const <String>[];
      return names
          .map(ReminderTargetApp.fromPackageName)
          .whereType<ReminderTargetApp>()
          .toSet();
    } on PlatformException {
      return const <ReminderTargetApp>{};
    } on MissingPluginException {
      return const <ReminderTargetApp>{};
    }
  }

  /// Opens [app]'s share screen with [file], or the phone's share sheet when
  /// [app] is null. True when a screen opened. [file] must be inside
  /// [reminderClipsRoot].
  Future<bool> shareVideo(File file, ReminderTargetApp? app) =>
      _invokeBool('shareVideo', {
        'path': file.path,
        'package': app?.packageName,
      });

  /// Copies [file] into the phone's videos (Movies/PostDee) as [name] and
  /// returns its content URI; null where that is not possible (Android 9
  /// and older, the website, iOS) or it failed.
  Future<String?> saveToGallery(File file, {required String name}) async {
    if (!_supported) return null;
    try {
      return await _channel.invokeMethod<String>('saveToGallery', {
        'path': file.path,
        'displayName': name,
      });
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Opens [app]; false when it is not installed or did not open.
  Future<bool> openApp(ReminderTargetApp app) =>
      _invokeBool('openApp', {'package': app.packageName});

  /// Puts [caption] on the clipboard, then gets [clip] to [target]:
  ///
  /// 1. share it into the first installed app of [ReminderTarget.apps]
  ///    (Facebook before Facebook Lite);
  /// 2. else, when one is installed, save it to the phone's videos and open
  ///    that app;
  /// 3. else the phone's share sheet.
  Future<ReminderHandOff> handOff({
    required File clip,
    required String caption,
    required ReminderTarget target,
  }) async {
    if (!_supported) {
      return const ReminderHandOff(ReminderHandOffPath.unsupported);
    }
    final captionCopied = await _copyCaption(caption);
    final installed = await installedTargets();
    final apps = [
      for (final app in target.apps)
        if (installed.contains(app)) app,
    ];
    for (final app in apps) {
      if (await shareVideo(clip, app)) {
        return ReminderHandOff(ReminderHandOffPath.sharedToApp,
            app: app, captionCopied: captionCopied);
      }
    }
    String? galleryUri;
    if (apps.isNotEmpty) {
      galleryUri = await saveToGallery(clip, name: _fileName(clip));
      if (galleryUri != null) {
        for (final app in apps) {
          if (await openApp(app)) {
            return ReminderHandOff(ReminderHandOffPath.savedAndOpenedApp,
                app: app, captionCopied: captionCopied, galleryUri: galleryUri);
          }
        }
      }
    }
    if (await shareVideo(clip, null)) {
      return ReminderHandOff(ReminderHandOffPath.systemChooser,
          captionCopied: captionCopied,
          galleryUri: galleryUri,
          targetInstalled: apps.isNotEmpty);
    }
    return ReminderHandOff(ReminderHandOffPath.failed,
        captionCopied: captionCopied,
        galleryUri: galleryUri,
        targetInstalled: apps.isNotEmpty);
  }

  Future<bool> _copyCaption(String caption) async {
    if (caption.trim().isEmpty) return false;
    try {
      await _setClipboard(ClipboardData(text: caption));
      return true;
    } catch (_) {
      // The clip still goes; the member types the caption instead.
      return false;
    }
  }

  Future<bool> _invokeBool(String method, Map<String, Object?> arguments) async {
    if (!_supported) return false;
    try {
      return await _channel.invokeMethod<bool>(method, arguments) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static String _fileName(File file) {
    final segments = file.uri.pathSegments;
    return segments.isEmpty ? 'PostDee clip' : segments.last;
  }
}
