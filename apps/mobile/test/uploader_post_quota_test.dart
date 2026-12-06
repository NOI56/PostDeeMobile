import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/post_quota_strip.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

SubscriptionStatusResult quota(
        {String owner = 'post-quota-a',
        int used = 12,
        int? remaining,
        bool missing = false}) =>
    SubscriptionStatusResult(
      userId: owner,
      plan: 'STARTER',
      status: 'ACTIVE',
      monthlyPostLimit: missing ? null : 120,
      usedPostsThisMonth: missing ? null : used,
      remainingPostsThisMonth: missing ? null : remaining ?? 120 - used,
      canSchedule: true,
      canUseAiCaptions: true,
      canUseAnalytics: false,
    );

void main() {
  late PickedVideoFile clip;
  var uploadCalls = 0;
  var postCalls = 0;
  var aiCalls = 0;
  setUp(() {
    uploadCalls = 0;
    postCalls = 0;
    aiCalls = 0;
    addTearDown(() {
      expect(uploadCalls, 0);
      expect(postCalls, 0);
      expect(aiCalls, 0);
    });
    SharedPreferences.setMockInitialValues({});
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(
        AuthSession.authenticated(userId: 'post-quota-a', idToken: 'token-a'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
    final file = File(
        '${Directory.systemTemp.path}/post-quota-${DateTime.now().microsecondsSinceEpoch}.mp4')
      ..writeAsBytesSync(List.filled(512, 1));
    addTearDown(() {
      if (file.existsSync()) file.deleteSync();
    });
    clip = PickedVideoFile(
        name: 'clip.mp4',
        path: file.path,
        sizeBytes: 512,
        width: 1080,
        height: 1920);
  });

  Future<void> pump(WidgetTester tester,
      {required UploaderSubscriptionLoader load,
      bool initialClip = true,
      bool clipStep = true,
      UploaderVideoPicker? pick}) async {
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: UploaderScreen(
      draftStore: TestPublishDraftStore(ownerUserId: 'post-quota-a'),
      initialVideoPath: initialClip ? clip.path : null,
      initialVideoName: initialClip ? clip.name : null,
      initialVideoSizeBytes: initialClip ? clip.sizeBytes : null,
      initialVideoWidth: initialClip ? 1080 : null,
      initialVideoHeight: initialClip ? 1920 : null,
      pickVideo: pick ?? () async => clip,
      loadPostQuota: load,
      loadSocialConnections: () async => const [],
      loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
      probePublishMedia: probeValidPublishMedia,
      createUpload: (_) async {
        uploadCalls++;
        throw StateError('Reading quota must not upload');
      },
      createPost: (_) async {
        postCalls++;
        throw StateError('Reading quota must not publish');
      },
      generateRealClipCaption: (_) async {
        aiCalls++;
        throw StateError('Reading quota must not spend AI credits');
      },
    ))));
    await tester.pumpAndSettle();
    // The post-credit strip sits on the clip step; a new post opens on the
    // channels step, which comes first.
    if (clipStep) await goToUploaderStep(tester, 0);
  }

  Future<void> show(WidgetTester tester, Finder finder,
      {double delta = 100}) async {
    await tester.scrollUntilVisible(finder, delta,
        scrollable: uploaderMainScroll);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
      'loads real monthly post units immediately before picking any clip',
      (tester) async {
    var reads = 0;
    await pump(tester, initialClip: false, clipStep: false, load: () async {
      reads++;
      return quota();
    });
    // Read on opening, while the seller is still choosing channels.
    expect(reads, 1);
    await goToUploaderStep(tester, 0);
    expect(reads, 1);
    await show(tester, find.byType(PostQuotaStrip));
    expect(find.text('เหลือ 108 เครดิตโพสต์'), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-video-preview-open')),
        findsNothing);
    await show(
        tester, find.byKey(const ValueKey('uploader-video-preview-picker')),
        delta: -100);
    await tester
        .tap(find.byKey(const ValueKey('uploader-video-preview-picker')));
    await tester.pumpAndSettle();
    await show(tester, find.byType(PostQuotaStrip));
    expect(reads, 2);
    expect(find.text('เหลือ 108 เครดิตโพสต์'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('initial clip loads quota but the strip stays on the clip step',
      (tester) async {
    await pump(tester, clipStep: false, load: () async => quota());
    expect(find.byKey(const ValueKey('uploader-step-platforms')),
        findsOneWidget);
    expect(find.byType(PostQuotaStrip), findsNothing);
    await goToUploaderStep(tester, 0);
    await show(tester, find.byType(PostQuotaStrip));
    await goToUploaderStep(tester, 1);
    expect(find.byType(PostQuotaStrip), findsNothing);
    await goToUploaderStep(tester, 0);
    expect(find.byType(PostQuotaStrip), findsOneWidget);
  });

  testWidgets('empty clip step shows initial loading and never invents zero',
      (tester) async {
    final pending = Completer<SubscriptionStatusResult>();
    await pump(tester, initialClip: false, load: () => pending.future);
    expect(find.byKey(const ValueKey('uploader-post-quota-loading')),
        findsOneWidget);
    expect(find.byType(PostQuotaStrip), findsNothing);
    pending.complete(quota());
    await tester.pumpAndSettle();
    expect(find.text('เหลือ 108 เครดิตโพสต์'), findsOneWidget);
  });

  testWidgets(
      'empty clip step retries failed quota without blocking video flow',
      (tester) async {
    var reads = 0;
    await pump(tester, initialClip: false, load: () async {
      if (++reads == 1) throw const ApiException('offline');
      return quota(used: 15);
    });
    final retry = find.byKey(const ValueKey('uploader-post-quota-retry'));
    await show(tester, retry);
    expect(find.byType(PostQuotaStrip), findsNothing);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(find.text('เหลือ 105 เครดิตโพสต์'), findsOneWidget);
    final picker = find.byKey(const ValueKey('uploader-video-preview-picker'));
    await show(tester, picker, delta: -100);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 1);
    expect(find.byKey(const ValueKey('uploader-step-caption')), findsOneWidget);
  });

  testWidgets(
      'missing quota fields and wrong-owner data show unavailable instead of numbers',
      (tester) async {
    var reads = 0;
    await pump(tester,
        load: () async =>
            ++reads == 1 ? quota(missing: true) : quota(owner: 'wrong-owner'));
    final retry = find.byKey(const ValueKey('uploader-post-quota-retry'));
    await show(tester, retry);
    expect(find.byType(PostQuotaStrip), findsNothing);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(retry, findsOneWidget);
    expect(find.byType(PostQuotaStrip), findsNothing);
  });

  // Business has no monthly post limit since 2026-11-24: its null counts are
  // a valid answer, not a failed read.
  testWidgets('Business null counts show unlimited posts instead of a retry',
      (tester) async {
    await pump(tester,
        load: () async => const SubscriptionStatusResult(
              userId: 'post-quota-a',
              plan: 'BUSINESS',
              status: 'ACTIVE',
              unlimitedPosts: true,
              usedPostsThisMonth: 4321,
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: false,
            ));
    await show(tester, find.byType(PostQuotaStrip));
    expect(find.text('โพสต์ไม่จำกัด'), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-post-quota-retry')),
        findsNothing);
    expect(find.textContaining('4321'), findsNothing);
  });

  testWidgets('resume refresh wins over an older in-flight read',
      (tester) async {
    final older = Completer<SubscriptionStatusResult>();
    var reads = 0;
    await pump(tester,
        initialClip: false,
        load: () =>
            ++reads == 1 ? older.future : Future.value(quota(used: 18)));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(find.text('เหลือ 102 เครดิตโพสต์'), findsOneWidget);
    older.complete(quota());
    await tester.pumpAndSettle();
    expect(find.text('เหลือ 102 เครดิตโพสต์'), findsOneWidget);
    expect(find.text('เหลือ 108 เครดิตโพสต์'), findsNothing);
  });

  testWidgets(
      'reselecting even the same clip refreshes without waiting for an older read',
      (tester) async {
    final older = Completer<SubscriptionStatusResult>();
    var reads = 0;
    await pump(tester,
        load: () =>
            ++reads == 1 ? older.future : Future.value(quota(used: 20)));
    final change = find.byKey(const ValueKey('uploader-video-preview-picker'));
    await show(tester, change);
    await tester.tap(change);
    await tester.pumpAndSettle();
    expect(reads, 2);
    older.complete(quota());
    await tester.pumpAndSettle();
    expect(find.text('เหลือ 100 เครดิตโพสต์'), findsOneWidget);
  });

  testWidgets('logout clears quota and ignores the old account response',
      (tester) async {
    final old = Completer<SubscriptionStatusResult>();
    var reads = 0;
    await pump(tester,
        load: () => ++reads == 1 ? Future.value(quota()) : old.future);
    expect(find.byType(PostQuotaStrip), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    PostDeeAuthSessionStore.instance.clear();
    await tester.pumpAndSettle();
    old.complete(quota(used: 20));
    await tester.pumpAndSettle();
    expect(find.byType(PostQuotaStrip), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a different clip rejects the earlier quota response',
      (tester) async {
    final older = Completer<SubscriptionStatusResult>();
    final replacement = File('${clip.path}.replacement.mp4')
      ..writeAsBytesSync(List.filled(512, 1));
    addTearDown(() {
      if (replacement.existsSync()) replacement.deleteSync();
    });
    var reads = 0;
    await pump(tester,
        load: () => ++reads == 1 ? older.future : Future.value(quota(used: 20)),
        pick: () async => PickedVideoFile(
            name: 'replacement.mp4',
            path: replacement.path,
            sizeBytes: 512,
            width: 1080,
            height: 1920));
    final change = find.byKey(const ValueKey('uploader-video-preview-picker'));
    await show(tester, change);
    await tester.tap(change);
    await tester.pumpAndSettle();
    expect(reads, 2);
    older.complete(quota());
    await tester.pumpAndSettle();
    expect(find.text('เหลือ 100 เครดิตโพสต์'), findsOneWidget);
    expect(find.text('เหลือ 108 เครดิตโพสต์'), findsNothing);
  });

  testWidgets('same-owner re-sign-in rejects quota from the previous session',
      (tester) async {
    final older = Completer<SubscriptionStatusResult>();
    var reads = 0;
    await pump(tester,
        load: () => ++reads == 1 ? older.future : Future.value(quota(used: 5)));
    PostDeeAuthSessionStore.instance.signIn(AuthSession.authenticated(
        userId: 'post-quota-a', idToken: 'new-session-token'));
    await tester.pumpAndSettle();
    expect(reads, 2);
    older.complete(quota());
    await tester.pumpAndSettle();
    expect(find.text('เหลือ 115 เครดิตโพสต์'), findsOneWidget);
    expect(find.text('เหลือ 108 เครดิตโพสต์'), findsNothing);
  });

  testWidgets('a disposed composer ignores a pending quota response',
      (tester) async {
    final pending = Completer<SubscriptionStatusResult>();
    await pump(tester, load: () => pending.future);
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    pending.complete(quota());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
