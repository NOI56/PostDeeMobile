import 'dart:async';
import 'dart:ui' show DartPluginRegistrant;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'app.dart';
import 'core/auth/auth_session.dart';
import 'core/auth/firebase_bootstrap.dart';
import 'core/config/app_config.dart';
import 'core/localization/language_controller.dart';
import 'core/monitoring/postdee_firebase_monitoring.dart';
import 'core/monitoring/postdee_sentry_monitoring.dart';
import 'core/platform/ffmpeg_session_history.dart';
import 'core/platform/system_photo_picker.dart';
import 'core/theme/theme_controller.dart';
import 'features/auth/firebase_auth_language.dart';
import 'features/auth/firebase_session_restorer.dart';
import 'features/notifications/background_notification_inbox.dart';
import 'features/notifications/background_push_recorder.dart';
import 'features/notifications/firebase_push_messaging_gateway.dart';
import 'features/notifications/notification_history_store.dart';
import 'features/notifications/push_notification.dart';
import 'features/profile/profile_photo_store.dart';
import 'features/shared/post_thumbnail_server_upload.dart';
import 'features/shared/post_thumbnail_store.dart';

/// Handles push messages that arrive while the app is in the background or
/// terminated. The OS shows the notification; this runs in its own isolate
/// and only keeps a copy for the in-app list (see
/// [BackgroundNotificationInbox]). It starts nothing else and never throws.
@pragma('vm:entry-point')
Future<void> postDeeFirebaseMessagingBackgroundHandler(
  RemoteMessage message,
) async {
  try {
    // Saved preferences are a plugin, which this isolate must register.
    DartPluginRegistrant.ensureInitialized();
    await recordBackgroundPushNotification(
      pushNotificationMessageFromRemote(message),
    );
  } catch (_) {
    // The list misses this push, as before; the phone still showed it.
  }
}

/// Reloads the in-app notifications list whenever the app comes back.
AppLifecycleListener? _notificationListOnResume;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await runPostDeeWithSentry(
    config: PostDeeSentryConfig.fromEnvironment,
    appRunner: _startPostDee,
  );
}

Future<void> _startPostDee(bool sentryEnabled) async {
  // Clip and picture selection opens Android's own photo picker, the same on
  // every phone, instead of a gallery app the phone picks (often Google
  // Photos, whose online-only clips must download before the app gets them).
  useSystemPhotoPicker();
  // Video work (AI caption media, covers, clip splits) runs many FFmpeg jobs
  // at once; keep each one findable until it reports its result.
  unawaited(keepRunningFfmpegJobsFindable());
  // Post and draft tiles show small stills kept on the phone instead of
  // loading the clip each time, and a sent post's still is uploaded as its
  // server thumbnail. Widget tests leave this off.
  enablePostThumbnailUploads(store: PostThumbnailStore.instance);
  // The member's profile picture is kept on this device only (a file on a
  // phone, the browser's storage on the website). Widget tests leave this
  // off.
  ProfilePhotoStore.instance.enable();
  // The in-app notifications list keeps each signed-in account's last 30 days
  // on this phone, so it is still there after a restart. Widget tests leave
  // this off and keep the list in memory.
  if (!kIsWeb && AppConfig.enableFirebaseAuth) {
    // Pushes that arrive while the app is in the background or closed are
    // kept by the background handler for the account recorded here, and join
    // the list when the app loads it again, including on coming back.
    const inbox = BackgroundNotificationInbox();
    BackgroundNotificationInbox.enabled = inbox;
    inbox.trackSignedInOwner(PostDeeAuthSessionStore.instance);
    _notificationListOnResume ??= AppLifecycleListener(
      onResume: PostDeeNotificationCenter.instance.reloadSavedHistory,
    );
  }
  PostDeeNotificationCenter.instance
      .attachHistory(const SharedPreferencesNotificationHistoryStore());
  // The saved theme, the saved language and Firebase do not depend on each
  // other, so they load together: the first frame waits for the slowest one,
  // not for all three in a row. Both settings are still in place before
  // runApp, and a failure still stops start-up as before.
  final firebaseBootstrap = initializeFirebaseForPostDee();
  await Future.wait<void>([
    PostDeeThemeController.instance.loadSavedThemeMode(),
    PostDeeLanguageController.instance.loadSavedLocale(),
    firebaseBootstrap,
  ]);
  final firebaseBootstrapResult = await firebaseBootstrap;
  await configurePostDeeFirebaseMonitoring(
    firebaseBootstrapResult: firebaseBootstrapResult,
    enableDartCrashReporting: !sentryEnabled,
  );

  if (AppConfig.enableFirebaseAuth && firebaseBootstrapResult.isInitialized) {
    // Password reset and verification emails and the sign-in SMS code come
    // in the language the member chose in the app, not always English.
    followAppLanguageInFirebaseAuth(PostDeeLanguageController.instance);
  }

  // Register the FCM background handler only once Firebase is really set up, so
  // default (Firebase-off) builds are unaffected.
  if (AppConfig.enableFirebaseAuth && firebaseBootstrapResult.isInitialized) {
    FirebaseMessaging.onBackgroundMessage(
      postDeeFirebaseMessagingBackgroundHandler,
    );
  }

  runApp(
    PostDeeApp(
      firebaseBootstrapResult: firebaseBootstrapResult,
      showSplash: true,
      showStagingBadge: AppConfig.isStagingBuild,
    ),
  );
  if (AppConfig.enableFirebaseAuth && firebaseBootstrapResult.isInitialized) {
    // Paint the app before network-dependent restoration; the session listener
    // opens the signed-in shell when bounded restoration succeeds. The splash
    // holds while a saved sign-in restores, so it never flashes the login gate.
    unawaited(restoreFirebaseSession());
  }
}
