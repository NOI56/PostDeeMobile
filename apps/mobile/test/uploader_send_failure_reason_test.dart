import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/clip_file_gone_message.dart';
import 'package:postdee_mobile/features/uploader/device_storage_full.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/uploader_failure_messages.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/line_break_expectations.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart'
    show VideoEnglishFixture, videoEnglishOwner;

// Notification audit 2026-12-22: a send that broke because the connection
// dropped, the phone was full or something unknown went wrong said only
// "something went wrong while creating the post". Each now names what to do.

final _rev = 'a' * 64;

class _Fixture extends VideoEnglishFixture {
  _Fixture(this.postError, {super.locale = const Locale('th')}) {
    initialVideo = makeVideo('send-failure.mp4');
  }

  Object? postError;
  final posts = <CreatePostRequest>[];

  @override
  UploaderScreen screen() => UploaderScreen(
      fullScreen: true,
      draftStore: store,
      enableRevenueCatBilling: false,
      initialVideoPath: initialVideo!.path,
      initialVideoName: initialVideo!.name,
      initialVideoSizeBytes: initialVideo!.sizeBytes,
      initialVideoWidth: initialVideo!.width,
      initialVideoHeight: initialVideo!.height,
      initialVideoDurationSeconds: initialVideo!.durationSeconds,
      probePublishMedia: probeValidPublishMedia,
      loadSubscription: () async => quota,
      loadPostQuota: () async => quota,
      loadCaptionQuota: () async => const CaptionQuotaResult(
          plan: 'PRO',
          quota: RealClipCaptionQuota(
              limit: 120, usedThisMonth: 0, remainingThisMonth: 120)),
      loadSocialConnections: () async => [
            SocialConnectionResult(
                platform: 'INSTAGRAM_REELS',
                connected: true,
                connectionId: 'ig1',
                connectionRevision: _rev,
                displayName: '@shop',
                externalAccountId: 'ext-ig1'),
          ],
      loadSocialPublishingReadiness: () async => [
            SocialPublishingConnectionReadiness(
                platform: 'INSTAGRAM_REELS',
                state: SocialPublishingState.connected,
                connectionId: 'ig1',
                connectionRevision: _rev),
          ],
      checkPublishingReadiness: () async {},
      openPaywall: (_) async {},
      createUpload: (_) async => const UploadResult(
          id: 'upload',
          videoS3Key: 'uploads/send-failure/video.mp4',
          storageProvider: 'mock'),
      uploadVideoFile: (_, __) async {},
      createPost: (request) async {
        posts.add(request);
        if (postError case final error?) throw error;
        return QueuedPostResult(
            id: 'post-1',
            videoS3Key: request.videoS3Key,
            platforms: request.platforms,
            status: 'QUEUED');
      });
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _send(WidgetTester tester, _Fixture fixture) async {
  addTearDown(fixture.dispose);
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  await fixture.mount(tester);
  await goToUploaderStep(tester, 1);
  await tester.enterText(_key('uploader-caption-field'), 'caption');
  await goToUploaderStep(tester, 2);
  await tester.pumpAndSettle();
  await _tap(tester, _key('uploader-platform-INSTAGRAM_REELS'));
  await answerChannelSettingsSheets(tester);
  await goToUploaderStep(tester, 3);
  await _tap(tester, _key('publish-review-confirm'));
  await tester.pumpAndSettle();
  expect(fixture.posts, hasLength(1));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance.signIn(
        const AuthSession(userId: videoEnglishOwner, idToken: 'fake-token'));
  });
  tearDown(() {
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.light);
  });

  for (final (label, error, message) in [
    (
      'no internet',
      const SocketException('private host'),
      networkUnavailableMessage
    ),
    (
      'a connection dropped halfway',
      const HttpException('Connection closed before full header was received'),
      networkUnavailableMessage
    ),
    (
      'a broken secure connection',
      const HandshakeException('private certificate'),
      networkUnavailableMessage
    ),
    (
      'a full phone',
      const FileSystemException(
          'Write failed', 'clip.mp4', OSError('No space left on device', 28)),
      deviceStorageFullMessage
    ),
    ('an unknown problem', StateError('private detail'), postNotSentMessage),
  ]) {
    testWidgets('$label: the send says what happened and keeps the draft',
        (tester) async {
      final fixture = _Fixture(error);
      await _send(tester, fixture);

      expect(findDisplayText(message), findsWidgets);
      expect(find.textContaining('เกิดข้อผิดพลาด'), findsNothing);
      expect(find.textContaining('private'), findsNothing);
      expect(fixture.store.drafts, hasLength(1));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('English names an unknown problem and the kept draft',
      (tester) async {
    await _send(tester,
        _Fixture(StateError('private detail'), locale: const Locale('en')));
    expect(findDisplayText(postNotSentEnglishMessage), findsWidgets);
  });

  test('draft store problems become something the seller can do', () {
    String shown(String message) =>
        publishDraftProblemMessage(PublishDraftValidationException(message));
    expect(shown('Cover image is unavailable.'), draftCoverGoneMessage);
    expect(shown('Cover source image is unavailable.'), draftCoverGoneMessage);
    expect(shown('A non-empty local video is required.'),
        uploaderClipFileGoneMessage);
    expect(shown('Draft metadata is invalid.'), draftNotSavedMessage);
    const own = 'ร่างนี้เคยเริ่มส่งแล้ว ดูผลในรายการโพสต์ก่อนแก้ไข';
    expect(shown(own), own);
    expect(
        knownDraftProblemMessage(const PublishDraftValidationException(
            'Draft metadata is invalid.')),
        isNull);
  });

  test('which failures are a connection, and which may have been received', () {
    for (final error in const <Object>[
      SocketException('x'),
      HttpException('x'),
      HandshakeException('x'),
    ]) {
      expect(isConnectionFailure(error), isTrue);
      expect(isRequestResultUnknown(error), isTrue);
    }
    expect(isConnectionFailure(TimeoutException('x')), isFalse);
    expect(isRequestResultUnknown(TimeoutException('x')), isTrue);
    expect(
        isRequestResultUnknown(
            const ApiException('x', code: apiRequestTimeoutCode)),
        isTrue);
    expect(isRequestResultUnknown(const ApiException('x', statusCode: 409)),
        isFalse);
    expect(isRequestResultUnknown(StateError('x')), isFalse);
  });
}
