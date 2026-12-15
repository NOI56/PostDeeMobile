import 'dart:async';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_gateway.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_screen.dart';
import 'package:postdee_mobile/features/web_composer/web_video_file.dart';

final tikTokRevision = 'a' * 64;

SocialConnectionResult webConnection(String platform,
        {String suffix = '1', bool connected = true}) =>
    SocialConnectionResult(
      platform: platform,
      connected: connected,
      displayName: 'Shop $platform $suffix',
      connectionId: '${platform.toLowerCase()}-$suffix',
      connectionRevision: platform == 'TIKTOK' ? tikTokRevision : null,
      directPostEnabled: platform == 'TIKTOK',
      directPostPublicOnly: platform == 'TIKTOK',
      inboxDraftCaptionIncluded: platform != 'TIKTOK',
      pageDraftEnabled: platform != 'FACEBOOK_REELS',
    );

const webPlatformCodes = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS',
];

List<SocialConnectionResult> allWebConnections({String suffix = '1'}) => [
      for (final code in webPlatformCodes) webConnection(code, suffix: suffix),
    ];

/// Two account sets that both have all four channels; set 1 is primary.
SocialConnectionList twoAccountSets() => SocialConnectionList(
      allWebConnections(),
      multiAccountEnabled: true,
      accountSetLimit: 2,
      accountSets: [
        SocialAccountSet(
            setNumber: 1, primary: true, connections: allWebConnections()),
        SocialAccountSet(
            setNumber: 2, connections: allWebConnections(suffix: '2')),
      ],
    );

SubscriptionStatusResult webSubscription({
  String plan = 'PRO',
  bool canSchedule = true,
  bool canUseAiCaptions = true,
  int availablePostUnits = 100,
  bool requiresPhoneVerification = false,
}) =>
    SubscriptionStatusResult(
      userId: 'web-seller',
      plan: plan,
      status: 'ACTIVE',
      monthlyPostLimit: 120,
      remainingPostsThisMonth: availablePostUnits,
      availablePostUnits: availablePostUnits,
      canSchedule: canSchedule,
      canUseAiCaptions: canUseAiCaptions,
      canUseAnalytics: false,
      requiresPhoneVerification: requiresPhoneVerification,
    );

TikTokPublishingOptionsResult webTikTokOptions(
        {String connectionId = 'tiktok-1', int maxSeconds = 600}) =>
    TikTokPublishingOptionsResult(
      connectionId: connectionId,
      creatorInfoRevision: tikTokRevision,
      creatorInfo: TikTokCreatorInfo(
        creatorAvatarUrl: '',
        creatorUsername: 'shop',
        creatorNickname: 'Shop TikTok',
        privacyLevelOptions: const [TikTokPrivacyLevel.publicToEveryone],
        commentDisabled: false,
        duetDisabled: false,
        stitchDisabled: false,
        maxVideoPostDurationSec: maxSeconds,
      ),
    );

/// A picked browser file, without its bytes: only its size is real.
XFile webVideo({
  String name = 'clip.mp4',
  String? mimeType = 'video/mp4',
  int bytes = 12 * 1024 * 1024,
}) =>
    XFile.fromData(Uint8List(16),
        name: name, path: name, mimeType: mimeType, length: bytes);

class FakeWebComposerGateway implements WebComposerGateway {
  List<SocialConnectionResult> connections = allWebConnections();
  SubscriptionStatusResult subscription = webSubscription();
  CaptionQuotaResult captionQuota = const CaptionQuotaResult(
    plan: 'PRO',
    quota: RealClipCaptionQuota(
        limit: 30, usedThisMonth: 2, remainingThisMonth: 28),
  );
  TikTokPublishingOptionsResult Function(String? connectionId) tikTokOptions =
      (id) => webTikTokOptions(connectionId: id ?? 'tiktok-1');

  final tikTokOptionRequests = <String?>[];
  final uploadRequests = <CreateUploadRequest>[];
  final uploadSources = <UploadSource>[];
  final posts = <CreatePostRequest>[];
  final captionRequests = <GenerateRealClipCaptionRequest>[];

  /// Thrown, in order, by the next createPost calls.
  final postErrors = <Object>[];
  Object? captionError;

  /// Answered instead of the usual AI caption while set.
  RealClipCaptionResult? captionResult;

  /// Holds the video upload after it reported half its bytes.
  Completer<void>? uploadGate;

  /// Holds the AI caption answer until completed.
  Completer<void>? captionGate;

  /// Runs once the server accepted a post, like the server using credits.
  void Function(CreatePostRequest request)? onPostAccepted;

  /// Thrown by loadSubscription while set.
  Object? subscriptionError;

  int connectionLoads = 0;
  int subscriptionLoads = 0;

  @override
  Future<List<SocialConnectionResult>> loadConnections() async {
    connectionLoads += 1;
    return connections;
  }

  @override
  Future<SubscriptionStatusResult> loadSubscription() async {
    subscriptionLoads += 1;
    final error = subscriptionError;
    if (error != null) throw error;
    return subscription;
  }

  @override
  Future<CaptionQuotaResult> loadCaptionQuota() async => captionQuota;

  @override
  Future<TikTokPublishingOptionsResult> loadTikTokOptions(
      {String? connectionId}) async {
    tikTokOptionRequests.add(connectionId);
    return tikTokOptions(connectionId);
  }

  @override
  Future<UploadResult> uploadVideo({
    required CreateUploadRequest request,
    required UploadSource source,
    bool Function()? isCancelled,
    UploadProgressCallback? onProgress,
    UploadRetryCallback? onRetry,
  }) async {
    uploadRequests.add(request);
    uploadSources.add(source);
    final total = await source.length();
    onProgress?.call(total ~/ 2, total);
    final gate = uploadGate;
    if (gate != null) await gate.future;
    if (isCancelled?.call() ?? false) throw const UploadCancelledException();
    onProgress?.call(total, total);
    final n = uploadRequests.length;
    return UploadResult(
      id: 'upload-$n',
      videoS3Key: request.purpose == 'ai-caption-video'
          ? 'ai-captions/clip-$n.mp4'
          : 'videos/clip-$n.mp4',
      storageProvider: 'r2',
    );
  }

  @override
  Future<QueuedPostResult> createPost(CreatePostRequest request) async {
    posts.add(request);
    if (postErrors.isNotEmpty) throw postErrors.removeAt(0);
    onPostAccepted?.call(request);
    return QueuedPostResult(
      id: 'post-${posts.length}',
      videoS3Key: request.videoS3Key,
      platforms: request.platforms,
      status: request.scheduledAt == null ? 'PUBLISHING' : 'SCHEDULED',
    );
  }

  @override
  Future<RealClipCaptionResult> generateCaption(
      GenerateRealClipCaptionRequest request) async {
    captionRequests.add(request);
    final gate = captionGate;
    if (gate != null) await gate.future;
    final error = captionError;
    if (error != null) throw error;
    final answer = captionResult;
    if (answer != null) return answer;
    return const RealClipCaptionResult(
      caption: 'Fresh mango sticky rice, ready today',
      captionOptions: [],
      hooks: [],
      hashtags: ['mango', '#dessert'],
      seoKeywords: [],
      searchTitle: '',
      source: RealClipCaptionSource(
          videoS3Key: 'ai-captions/clip.mp4',
          mode: 'video',
          selectedFrameCount: 0),
      quota: RealClipCaptionQuota(
          limit: 30, usedThisMonth: 3, remainingThisMonth: 27),
      youtubeTitle: 'Mango sticky rice',
    );
  }
}

/// The text of the server's template when the AI could not write a caption.
const webCaptionTemplateText = '[เขียนเรื่องที่เห็นจริงในคลิปของคุณที่นี่]';

/// What the server answers when the AI could not write a caption: its
/// template, marked `isFallback`, normally without a charge.
RealClipCaptionResult webCaptionTemplate({
  String reason = 'PROVIDER_UNAVAILABLE',
  bool charged = false,
}) =>
    RealClipCaptionResult(
      caption: webCaptionTemplateText,
      captionOptions: const [webCaptionTemplateText],
      hooks: const [],
      hashtags: const [],
      seoKeywords: const [],
      searchTitle: '',
      model: 'local-real-clip-template',
      isFallback: true,
      fallbackReason: reason,
      source: const RealClipCaptionSource(
          videoS3Key: 'ai-captions/clip.mp4',
          mode: 'video',
          selectedFrameCount: 0),
      quota: RealClipCaptionQuota(
          limit: 30,
          usedThisMonth: 2,
          remainingThisMonth: 28,
          charged: charged),
    );

/// The page's picker answers with the queued files, one per tap.
class FakeWebVideoPicker {
  final files = <XFile?>[];

  Future<XFile?> call() async => files.isEmpty ? null : files.removeAt(0);
}

WebVideoProber fakeProbe({Duration duration = const Duration(seconds: 45)}) =>
    (file) async =>
        WebVideoProbe(duration: duration, size: const Size(1080, 1920));

void useWebLayout() {
  PostDeeLayout.debugIsWebOverride = true;
  addTearDown(() => PostDeeLayout.debugIsWebOverride = null);
}

void setWebScreen(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// Pumps a launcher that pushes the composer, so a test can read what the
/// page popped with.
class WebComposerHarness {
  WebComposerHarness(this.gateway, this.picker);

  final FakeWebComposerGateway gateway;
  final FakeWebVideoPicker picker;
  Object? popped = 'not popped';
  var calendarOpened = false;
  var connectionsOpened = 0;

  Future<void> pump(
    WidgetTester tester, {
    String language = 'en',
    WebVideoProber? probe,
    DateTime? initialScheduleDate,
    int? initialAccountSet,
    bool initialAccountSetRequired = false,
    String? initialCaption,
    Set<String> initialPlatformApiValues = const {},
    PlatformPublishSettings? initialPlatformSettings,
    DateTime Function()? now,
  }) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigator,
      theme: AppTheme.light,
      locale: Locale(language),
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: const Scaffold(body: SizedBox.expand()),
    ));
    unawaited(navigator.currentState!
        .push<bool>(MaterialPageRoute<bool>(
          builder: (_) => WebComposerScreen(
            gateway: gateway,
            pickVideoFile: picker.call,
            probeVideo: probe ?? fakeProbe(),
            openConnections: (_) async => connectionsOpened += 1,
            onOpenCalendar: () => calendarOpened = true,
            initialScheduleDate: initialScheduleDate,
            initialAccountSet: initialAccountSet,
            initialAccountSetRequired: initialAccountSetRequired,
            initialCaption: initialCaption,
            initialPlatformApiValues: initialPlatformApiValues,
            initialPlatformSettings: initialPlatformSettings,
            now: now ?? DateTime.now,
          ),
        ))
        .then((value) => popped = value));
    await tester.pumpAndSettle();
  }
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> pickWebVideo(
    WidgetTester tester, FakeWebVideoPicker picker, XFile file) async {
  picker.files.add(file);
  final change = find.byKey(const ValueKey('web-composer-change-video'));
  await tapKey(
      tester,
      change.evaluate().isEmpty
          ? 'web-composer-pick-video'
          : 'web-composer-change-video');
}

/// Opens TikTok's settings, which go out as a Direct Post whenever TikTok
/// offers it (owner decision 2026-12-15), and saves them.
Future<void> saveTikTokDirectPost(WidgetTester tester) async {
  await tapKey(tester, 'web-composer-settings-TIKTOK');
  expect(find.byKey(const ValueKey('uploader-tiktok-mode-direct')),
      findsNothing);
  await tester
      .tap(find.byKey(const ValueKey('uploader-platform-settings-save')));
  await tester.pumpAndSettle();
}

/// Opens YouTube's settings and answers both required questions with "no".
/// Who can view is fixed to public (owner decision 2026-12-15).
Future<void> saveYouTubeAnswers(WidgetTester tester) async {
  await tapKey(tester, 'web-composer-settings-YOUTUBE_SHORTS');
  expect(find.byKey(const ValueKey('web-composer-youtube-visibility')),
      findsNothing);
  expect(find.byKey(const ValueKey('uploader-youtube-visibility-public')),
      findsOneWidget);
  await tapKey(tester, 'web-composer-youtube-made-for-kids-no');
  await tapKey(tester, 'web-composer-youtube-synthetic-no');
  await tester
      .tap(find.byKey(const ValueKey('uploader-platform-settings-save')));
  await tester.pumpAndSettle();
}

Future<void> toggleChannel(WidgetTester tester, String platform) =>
    tapKey(tester, 'web-composer-channel-$platform');

Finder submitButton() => find.byKey(const ValueKey('web-composer-submit'));

bool submitEnabled(WidgetTester tester) =>
    tester.widget<FilledButton>(submitButton()).onPressed != null;
