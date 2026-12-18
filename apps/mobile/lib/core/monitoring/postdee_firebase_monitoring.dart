import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import '../auth/firebase_bootstrap.dart';
import '../config/app_config.dart';
import 'postdee_analytics.dart';
import 'postdee_handled_problems.dart';

typedef CrashErrorRecorder = Future<void> Function(
  Object error,
  StackTrace stackTrace, {
  required bool fatal,
});
typedef CrashCollectionSetter = Future<void> Function(bool enabled);
typedef FlutterErrorHandlerSetter = void Function(
  FlutterExceptionHandler handler,
);
typedef PlatformErrorHandlerSetter = void Function(
  bool Function(Object error, StackTrace stackTrace) handler,
);

Future<void> configurePostDeeFirebaseMonitoring({
  required FirebaseBootstrapResult firebaseBootstrapResult,
  bool enableFirebaseAuth = AppConfig.enableFirebaseAuth,
  bool enableDartCrashReporting = true,
  PostDeeAnalytics? analytics,
  AnalyticsEventLogger? logAnalyticsEvent,
  CrashErrorRecorder? recordCrashError,
  CrashCollectionSetter? setCrashCollectionEnabled,
  FlutterErrorHandlerSetter? setFlutterErrorHandler,
  PlatformErrorHandlerSetter? setPlatformErrorHandler,
  void Function(FlutterErrorDetails details)? presentFlutterError,
  HandledProblemRecorder? recordHandledProblem,
}) async {
  final analyticsReporter = analytics ?? PostDeeAnalytics.instance;
  final isMonitoringEnabled =
      enableFirebaseAuth && firebaseBootstrapResult.isInitialized;

  analyticsReporter.configure(
    isEnabled: isMonitoringEnabled,
    logEvent: isMonitoringEnabled
        ? (logAnalyticsEvent ?? _logFirebaseAnalyticsEvent)
        : null,
  );

  if (!isMonitoringEnabled) {
    PostDeeHandledProblems.configure(null);
    return;
  }

  // Crashlytics is not available on Flutter web. Keep web analytics enabled,
  // but do not let an unsupported crash reporter block Firebase sign-in before
  // the application has rendered its first screen.
  if (kIsWeb) {
    PostDeeHandledProblems.configure(null);
    return;
  }

  // Keep the existing native crash coverage even when Sentry owns Dart errors.
  // Sentry's Dart-only setup must not remove the baseline native collector.
  await (setCrashCollectionEnabled ?? _setFirebaseCrashCollectionEnabled)(true);
  // Handled problems (a preview a phone could not open) are non-fatal crash
  // reports either way, so they land beside that phone's native crashes.
  PostDeeHandledProblems.configure(
      recordHandledProblem ?? _recordFirebaseHandledProblem);
  if (!enableDartCrashReporting) {
    return;
  }
  final recordError = recordCrashError ?? _recordFirebaseCrashError;

  (setFlutterErrorHandler ?? _setFlutterErrorHandler)(
    (details) {
      (presentFlutterError ?? FlutterError.presentError)(details);
      unawaited(
        recordError(
          details.exception,
          details.stack ?? StackTrace.current,
          fatal: true,
        ),
      );
    },
  );

  (setPlatformErrorHandler ?? _setPlatformErrorHandler)(
    (error, stackTrace) {
      unawaited(recordError(error, stackTrace, fatal: true));
      return true;
    },
  );
}

Future<void> _logFirebaseAnalyticsEvent(RecordedAnalyticsEvent event) =>
    FirebaseAnalytics.instance.logEvent(
      name: event.name,
      parameters: event.parameters,
    );

Future<void> _setFirebaseCrashCollectionEnabled(bool enabled) =>
    FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(enabled);

Future<void> _recordFirebaseCrashError(
  Object error,
  StackTrace stackTrace, {
  required bool fatal,
}) =>
    FirebaseCrashlytics.instance.recordError(
      error,
      stackTrace,
      fatal: fatal,
    );

Future<void> _recordFirebaseHandledProblem(
  PostDeeHandledProblem problem,
  StackTrace stackTrace,
) =>
    FirebaseCrashlytics.instance.recordError(
      problem,
      stackTrace,
      reason: problem.kind,
      fatal: false,
    );

void _setFlutterErrorHandler(FlutterExceptionHandler handler) {
  FlutterError.onError = handler;
}

void _setPlatformErrorHandler(
  bool Function(Object error, StackTrace stackTrace) handler,
) {
  PlatformDispatcher.instance.onError = handler;
}
