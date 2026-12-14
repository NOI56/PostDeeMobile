import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/caption_quota_strip.dart';

import 'support/line_break_expectations.dart';
import 'support/web_composer_fakes.dart';

const _tooBig =
    'AI captions on the website work for MP4 clips up to 13.5 MB for now. Use the mobile app for bigger clips.';

void main() {
  late FakeWebComposerGateway gateway;
  late FakeWebVideoPicker picker;
  late WebComposerHarness harness;

  setUp(() {
    gateway = FakeWebComposerGateway();
    picker = FakeWebVideoPicker();
    harness = WebComposerHarness(gateway, picker);
  });

  Future<void> open(WidgetTester tester) async {
    useWebLayout();
    setWebScreen(tester, const Size(1280, 2600));
    await harness.pump(tester);
  }

  String captionText(WidgetTester tester) => tester
      .widget<TextField>(find.byKey(const ValueKey('web-composer-caption')))
      .controller!
      .text;

  testWidgets('a small MP4 is sent once for AI and the caption is filled',
      (tester) async {
    await open(tester);
    expect(find.byType(CaptionQuotaStrip), findsOneWidget);
    await pickWebVideo(tester, picker, webVideo(bytes: 5 * 1024 * 1024));
    await toggleChannel(tester, 'INSTAGRAM_REELS');

    await tapKey(tester, 'web-composer-ai-caption');

    final upload = gateway.uploadRequests.single;
    expect(upload.purpose, 'ai-caption-video');
    expect(upload.contentType, 'video/mp4');
    expect(upload.fileName, 'clip.mp4');
    expect(upload.sizeBytes, 5 * 1024 * 1024);
    expect(gateway.uploadSources.single, isA<XFileUploadSource>());
    final request = gateway.captionRequests.single;
    expect(request.videoS3Key, 'ai-captions/clip-1.mp4');
    expect(request.audioS3Key, isNull);
    expect(request.deleteAfterUse, isTrue);
    expect(request.captionTier, captionTierStandard);
    expect(request.expectedCredits, 1);
    expect(request.toJson()['deleteAfterUse'], isTrue);
    expect(request.toJson().containsKey('captionLanguage'), isFalse,
        reason: 'automatic output language');
    // The page has one shared caption, so it asks for no per-channel ones
    // (it sent the chosen channels and then ignored their captions).
    expect(request.platforms, isEmpty);
    expect(request.toJson().containsKey('platforms'), isFalse);
    expect(captionText(tester),
        'Fresh mango sticky rice, ready today\n\n#mango #dessert');
    expect(gateway.posts, isEmpty);
  });

  testWidgets('a clip over 13.5 MB explains itself and uploads nothing',
      (tester) async {
    await open(tester);
    await pickWebVideo(tester, picker, webVideo(bytes: 14 * 1024 * 1024));

    await tapKey(tester, 'web-composer-ai-caption');

    expect(findDisplayText(_tooBig), findsOneWidget);
    expect(gateway.uploadRequests, isEmpty);
    expect(gateway.captionRequests, isEmpty);
  });

  testWidgets('a MOV explains itself and uploads nothing', (tester) async {
    await open(tester);
    await pickWebVideo(tester, picker,
        webVideo(name: 'clip.mov', mimeType: 'video/quicktime', bytes: 1024));

    await tapKey(tester, 'web-composer-ai-caption');

    expect(findDisplayText(_tooBig), findsOneWidget);
    expect(gateway.uploadRequests, isEmpty);
  });

  testWidgets('402 from the AI shows the plan text and keeps the caption',
      (tester) async {
    await open(tester);
    await pickWebVideo(tester, picker, webVideo(bytes: 1024));
    await tester.enterText(
        find.byKey(const ValueKey('web-composer-caption')), 'My own words');
    gateway.captionError = const ApiException('ต้องใช้แพ็กเกจ',
        statusCode: 402, code: 'PAID_PLAN_REQUIRED');

    await tapKey(tester, 'web-composer-ai-caption');

    expect(find.text('AI captions are available on Starter and higher plans.'),
        findsOneWidget);
    expect(captionText(tester), 'My own words');
  });

  testWidgets('a free plan is told before anything is uploaded',
      (tester) async {
    gateway.subscription = webSubscription(
        plan: 'BASIC', canSchedule: false, canUseAiCaptions: false);
    await open(tester);
    expect(find.byType(CaptionQuotaStrip), findsNothing);
    await pickWebVideo(tester, picker, webVideo(bytes: 1024));

    await tapKey(tester, 'web-composer-ai-caption');

    expect(find.text('AI captions are available on Starter and higher plans.'),
        findsOneWidget);
    expect(gateway.uploadRequests, isEmpty);
  });
}
