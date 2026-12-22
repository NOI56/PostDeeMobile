import 'dart:async';
import 'dart:io' show SocketException;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_publishing_motion.dart';
import 'package:postdee_mobile/features/uploader/post_video_preview_screen.dart';
// Replaces the native interface already used by url_launcher.
// ignore: depend_on_referenced_packages
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:video_player/video_player.dart';
// Replaces the native interface already used by video_player.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

const _id = 'english-detail-post';
final _created = DateTime(2026, 10, 27, 18, 5);

PostSummaryResult _post({
  String status = 'PUBLISHED',
  String caption = 'Product video',
  DateTime? createdAt,
  DateTime? scheduledAt,
  DateTime? publishedAt,
  List<String> platforms = const ['YOUTUBE_SHORTS'],
  List<PostPlatformResult> results = const [],
  Uri? videoUrl,
}) =>
    PostSummaryResult(
      id: _id,
      caption: caption,
      videoS3Key: '',
      platforms: platforms,
      status: status,
      createdAt: createdAt ?? _created,
      scheduledAt: scheduledAt,
      publishedAt: publishedAt,
      platformResults: results,
      videoUrl: videoUrl,
    );

class _Client extends PostDeeApiClient {
  _Client(this.latest);
  PostSummaryResult? latest;
  Object? readError;
  Object? publishError;
  Object? cancelError;
  Future<PostSummaryResult?>? readGate;
  Future<void>? writeGate;
  final reads = <bool>[];
  final published = <String>[];
  final canceled = <String>[];

  @override
  Future<PostSummaryResult?> getPostById(String postId,
      {bool includeMedia = false}) async {
    reads.add(includeMedia);
    if (readError != null) throw readError!;
    return readGate != null ? await readGate! : latest;
  }

  @override
  Future<void> publishPostNow(String postId) async {
    published.add(postId);
    await writeGate;
    if (publishError != null) throw publishError!;
  }

  @override
  Future<void> cancelPost(String postId) async {
    canceled.add(postId);
    await writeGate;
    if (cancelError != null) throw cancelError!;
  }
}

class _VideoPlatform extends VideoPlayerPlatform {
  final sources = <DataSource>[];
  final events = <int, StreamController<VideoEvent>>{};

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final id = sources.length + 1;
    sources.add(options.dataSource);
    events[id] = StreamController<VideoEvent>(onListen: () {
      events[id]!.add(VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(seconds: 10),
          size: const Size(1080, 1920)));
    });
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => events[playerId]!.stream;

  @override
  Future<void> dispose(int playerId) async => events[playerId]?.close();

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Future<void> pause(int playerId) async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const ColoredBox(color: Colors.blue);
}

class _LinkPlatform extends UrlLauncherPlatform {
  final launched = <String>[];
  Object? error;
  @override
  get linkDelegate => null;
  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    if (error case final error?) throw error;
    return false;
  }
}

/// Keeps the preview-frame player off the fake platform, so the platform
/// only records the full-screen preview's sources.
class _FrameController extends VideoPlayerController {
  _FrameController() : super.asset('fake-frame.mp4');

  @override
  Future<void> initialize() async {}
}

PostDetailScreen _detail(PostSummaryResult post,
        {_Client? api, bool refresh = false}) =>
    PostDetailScreen(
        key: const ValueKey('english-detail'),
        post: post,
        apiClient: api ?? _Client(post),
        refreshOnOpen: refresh,
        createVideoThumbnailController: (_) => _FrameController());

Widget _app(
  Widget detail, {
  Locale locale = const Locale('en'),
  double scale = 1,
  bool dark = false,
}) {
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  return MaterialApp(
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: dark ? AppTheme.dark : AppTheme.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
          disableAnimations: true, textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: detail,
  );
}

void _expectEnglish(WidgetTester tester) {
  for (final text in tester.widgetList<Text>(find.byType(Text))) {
    expect(text.data ?? text.textSpan?.toPlainText() ?? '',
        isNot(matches(RegExp(r'[\u0E00-\u0E7F]'))));
  }
  expect(tester.takeException(), isNull);
}

Future<void> _dispose(WidgetTester tester) =>
    tester.pumpWidget(const SizedBox.shrink());

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _openConfirmation(WidgetTester tester, {bool cancel = false}) =>
    _tap(
        tester,
        cancel
            ? find.byIcon(Icons.delete_outline)
            : find.byKey(const ValueKey('post-detail-publish-now')));

Finder _dialogText(String label) =>
    find.descendant(of: find.byType(AlertDialog), matching: find.text(label));

void _expectReadable(WidgetTester tester, Finder text) {
  final paragraph = tester.renderObject<RenderParagraph>(text);
  expect(paragraph.didExceedMaxLines, isFalse);
  expect(
      paragraph.size.height,
      greaterThanOrEqualTo(
          paragraph.getMinIntrinsicHeight(paragraph.size.width) - 0.5));
}

void main() {
  setUp(() => PostDeeAuthSessionStore.instance.signIn(const AuthSession(
      userId: 'english-detail-owner', idToken: 'fixture-token')));
  tearDown(PostDeeAuthSessionStore.instance.clear);
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.dark));

  for (final (code, reason) in const [
    ('vi', 'Hiện không thể đăng trực tiếp lên TikTok. Chưa gửi video nào đến TikTok. Hãy gửi video đến TikTok dưới dạng bản nháp.'),
    ('tl', 'Hindi available ngayon ang direktang pag-post sa TikTok. Walang video na naipadala sa TikTok. Ipadala ito sa TikTok bilang draft sa halip.'),
  ]) {
    testWidgets('$code explains closed TikTok Direct without implying a video was sent',
        (tester) async {
      const message = 'TikTok Direct Post is not available right now. No video was sent to TikTok. Send it to TikTok as a draft instead.';
      final post = _post(status: 'FAILED', caption: 'Home · original caption',
          platforms: const ['TIKTOK'], results: const [PostPlatformResult(
              postId: _id, platform: 'TIKTOK', status: 'FAILED', errorMessage: message)]);
      final api = _Client(post);
      await tester.pumpWidget(_app(_detail(post, api: api), locale: Locale(code)));
      await tester.pumpAndSettle();
      expect(find.textContaining(reason), findsOneWidget);
      expect(find.text('Home · original caption'), findsOneWidget);
      expect(find.textContaining(message), findsNothing);
      expect(api.published, isEmpty);
      expect(api.canceled, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('English detail translates its title and empty content',
      (tester) async {
    await tester
        .pumpWidget(_app(_detail(_post(caption: '', platforms: const []))));
    await tester.pumpAndSettle();
    for (final label in [
      'Post details',
      'Caption',
      'No caption',
      'Posting channels',
      'No channel information',
      'Preview unavailable',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.byTooltip('Refresh status'), findsOneWidget);
    _expectEnglish(tester);
  });

  testWidgets('English publish confirmation can decline without sending',
      (tester) async {
    final post = _post(status: 'QUEUED', scheduledAt: _created);
    final api = _Client(post);
    await tester.pumpWidget(_app(_detail(post, api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('post-detail-publish-now')));
    await tester.pumpAndSettle();
    expect(find.text('Post now?'), findsOneWidget);
    expect(
        find.text(
            'This post will be sent to all selected channels immediately.'),
        findsOneWidget);
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(api.published, isEmpty);
    expect(api.canceled, isEmpty);
    _expectEnglish(tester);
    await _dispose(tester);
  });

  testWidgets('stored detail read error changes language without another read',
      (tester) async {
    final post = _post();
    final api = _Client(post)..readError = StateError('private diagnostic');
    final detail = _detail(post, api: api, refresh: true);
    await tester.pumpWidget(_app(detail, locale: const Locale('th')));
    await tester.pumpAndSettle();
    expect(find.text('อัปเดตไม่สำเร็จ กำลังแสดงข้อมูลเดิม'), findsOneWidget);
    await tester.pumpWidget(_app(detail));
    await tester.pumpAndSettle();
    expect(find.text('Could not refresh. Showing previous information.'),
        findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.textContaining('private diagnostic'), findsNothing);
    expect(api.reads, [true]);
    _expectEnglish(tester);
    await tester.pumpWidget(_app(detail, locale: const Locale('th')));
    await tester.pumpAndSettle();
    expect(find.text('อัปเดตไม่สำเร็จ กำลังแสดงข้อมูลเดิม'), findsOneWidget);
    expect(api.reads, [true]);
  });

  for (final item in const {
    'PUBLISHED': 'Delivered',
    'QUEUED': 'Waiting to send',
    'PUBLISHING': 'Sending',
    'PARTIAL_PUBLISHED': 'Partly delivered',
    'FAILED': 'Failed',
  }.entries) {
    testWidgets('English detail keeps ${item.key} aggregate status honest',
        (tester) async {
      await tester.pumpWidget(_app(_detail(_post(status: item.key))));
      await tester.pumpAndSettle();
      expect(find.text(item.value), findsWidgets);
      expect(
          tester
              .widget<PostDeePublishingMotion>(
                  find.byType(PostDeePublishingMotion))
              .sending,
          item.key == 'PUBLISHING');
      expect(find.byKey(const ValueKey('post-detail-publishing-rail')),
          item.key == 'PUBLISHING' ? findsOneWidget : findsNothing);
      _expectEnglish(tester);
      await _dispose(tester);
    });
  }

  for (final item in const {
    'DRAFT': 'Sent as draft',
    'PRIVATE': 'Private',
    'UNLISTED': 'Unlisted',
    'LIVE': 'Published',
    'FUTURE_PROVIDER_OUTCOME': 'Result unknown',
  }.entries) {
    testWidgets(
        'English detail preserves ${item.key} outcomes and safe actions',
        (tester) async {
      const reference = 'https://fixture.invalid/provider-post';
      await tester.pumpWidget(_app(_detail(_post(results: [
        PostPlatformResult(
            postId: _id,
            platform: 'YOUTUBE_SHORTS',
            status: 'PUBLISHED',
            deliveryOutcome: item.key,
            externalPostId: reference),
      ]))));
      await tester.pumpAndSettle();
      expect(find.text(item.value), findsWidgets);
      final confirmedPublicType =
          const {'PRIVATE', 'UNLISTED', 'LIVE'}.contains(item.key);
      expect(find.byKey(const ValueKey('post-detail-open-analytics')),
          findsNothing);
      if (item.key == 'FUTURE_PROVIDER_OUTCOME') {
        expect(find.textContaining(reference), findsNothing);
        expect(find.byIcon(Icons.check_circle), findsNothing);
      } else {
        if (confirmedPublicType) {
          // A web link becomes an open button and a copy button.
          expect(find.textContaining(reference), findsNothing);
          expect(find.text('Open in YouTube Shorts'), findsOneWidget);
          expect(
              find.byKey(
                  const ValueKey('post-detail-copy-link-YOUTUBE_SHORTS')),
              findsOneWidget);
        } else {
          // The platform's own post number is not printed (launch audit
          // 2026-12-08, C9); a small button copies it for support.
          expect(find.textContaining(reference), findsNothing);
          expect(
              find.byKey(const ValueKey('post-detail-copy-id-YOUTUBE_SHORTS')),
              findsOneWidget);
          expect(find.text('Copy post ID'), findsOneWidget);
          expect(find.text('Open in YouTube Shorts'), findsNothing);
        }
      }
      if (item.key != 'LIVE') expect(find.text('Published'), findsNothing);
      _expectEnglish(tester);
    });
  }

  testWidgets('English sending badges use channel state after a locale change',
      (tester) async {
    final detail = _detail(_post(status: 'PUBLISHING', platforms: const [
      'TIKTOK',
      'YOUTUBE_SHORTS',
      'FACEBOOK_REELS'
    ], results: const [
      PostPlatformResult(
          postId: _id,
          platform: 'TIKTOK',
          status: 'PUBLISHED',
          deliveryOutcome: 'DRAFT'),
      PostPlatformResult(
          postId: _id, platform: 'YOUTUBE_SHORTS', status: 'PUBLISHING'),
    ]));
    await tester.pumpWidget(_app(detail, locale: const Locale('th')));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_app(detail));
    await tester.pumpAndSettle();
    final badges = tester.widgetList<PostDeePublishingBadge>(
        find.byType(PostDeePublishingBadge));
    expect(badges.where((badge) => badge.sending && badge.label == 'Sending'),
        hasLength(2));
    expect(find.text('Sent as draft'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Facebook Reels'), 160,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Awaiting result'), findsOneWidget);
    expect(find.byKey(const ValueKey('post-detail-publishing-rail')),
        findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    _expectEnglish(tester);
    await _dispose(tester);
  });

  testWidgets('dark sending badge and rail use the status tokens',
      (tester) async {
    final detail = _detail(_post(status: 'PUBLISHING', platforms: const [
      'TIKTOK',
      'YOUTUBE_SHORTS',
    ], results: const [
      PostPlatformResult(
          postId: _id, platform: 'YOUTUBE_SHORTS', status: 'PUBLISHING'),
    ]));
    await tester.pumpWidget(_app(detail, dark: true));
    await tester.pumpAndSettle();
    final badges = tester
        .widgetList<PostDeePublishingBadge>(
            find.byType(PostDeePublishingBadge))
        .where((badge) => badge.sending)
        .toList();
    expect(badges, isNotEmpty);
    // The channel row's badge used a fixed light mint box with brand-green
    // text (2.94:1) that stayed light in dark mode.
    for (final badge in badges) {
      expect(badge.background, isNot(const Color(0xFFE2F3EA)));
      expect(badge.foreground, isNot(const Color(0xFF0E9F6E)));
    }
    expect(
        badges.where((badge) =>
            badge.background == AppTheme.statusDoneBackground &&
            badge.foreground == AppTheme.statusDoneInk),
        isNotEmpty);
    final rail = tester.widget<PostDeePublishingRail>(find.descendant(
        of: find.byKey(const ValueKey('post-detail-publishing-rail')),
        matching: find.byType(PostDeePublishingRail)));
    expect(rail.color, AppTheme.statusDoneInk);
    await _dispose(tester);
  });

  testWidgets('unknown delivery stops sending motion without inventing success',
      (tester) async {
    await tester
        .pumpWidget(_app(_detail(_post(status: 'PUBLISHING', results: const [
      PostPlatformResult(
          postId: _id,
          platform: 'YOUTUBE_SHORTS',
          status: 'PUBLISHED',
          deliveryOutcome: 'FUTURE_PROVIDER_OUTCOME'),
    ]))));
    await tester.pumpAndSettle();
    expect(find.text('Result unknown'), findsWidgets);
    expect(
        tester
            .widget<PostDeePublishingMotion>(
                find.byType(PostDeePublishingMotion))
            .sending,
        isFalse);
    expect(find.byKey(const ValueKey('post-detail-publishing-rail')),
        findsNothing);
    expect(
        find.byKey(const ValueKey('post-detail-open-analytics')), findsNothing);
    _expectEnglish(tester);
    await _dispose(tester);
  });

  testWidgets(
      'missing channel results never inherit another channels draft success',
      (tester) async {
    await tester.pumpWidget(_app(_detail(_post(platforms: const [
      'TIKTOK',
      'YOUTUBE_SHORTS'
    ], results: const [
      PostPlatformResult(
          postId: _id,
          platform: 'TIKTOK',
          status: 'PUBLISHED',
          deliveryOutcome: 'DRAFT'),
    ]))));
    await tester.pumpAndSettle();
    expect(find.text('Awaiting result'), findsOneWidget);
    expect(find.text('Published'), findsNothing);
    expect(find.text('Delivered'), findsNothing);
    expect(
        find.byKey(const ValueKey('post-detail-open-analytics')), findsNothing);
    expect(
        find.byKey(const ValueKey('tiktok-draft-next-step')), findsOneWidget);
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('tiktok-draft-next-step')), 160,
        scrollable: find.byType(Scrollable).first);
    _expectEnglish(tester);
  });

  testWidgets('failed receipts take priority over stale delivery visibility',
      (tester) async {
    await tester
        .pumpWidget(_app(_detail(_post(status: 'FAILED', results: const [
      PostPlatformResult(
          postId: _id,
          platform: 'YOUTUBE_SHORTS',
          status: 'FAILED',
          deliveryOutcome: 'PRIVATE'),
    ]))));
    await tester.pumpAndSettle();
    expect(find.text('Failed'), findsNWidgets(2));
    expect(find.text('Private'), findsNothing);
    expect(
        find.byKey(const ValueKey('post-detail-open-analytics')), findsNothing);
    _expectEnglish(tester);
  });

  testWidgets(
      'partial delivery keeps successful and failed channel results separate',
      (tester) async {
    await tester.pumpWidget(
        _app(_detail(_post(status: 'PARTIAL_PUBLISHED', platforms: const [
      'TIKTOK',
      'YOUTUBE_SHORTS'
    ], results: const [
      PostPlatformResult(
          postId: _id,
          platform: 'TIKTOK',
          status: 'PUBLISHED',
          deliveryOutcome: 'PRIVATE'),
      PostPlatformResult(
          postId: _id,
          platform: 'YOUTUBE_SHORTS',
          status: 'FAILED',
          errorMessage:
              'Publishing to this platform failed. Please try again later.'),
    ]))));
    await tester.pumpAndSettle();
    expect(find.text('Partly delivered'), findsOneWidget);
    expect(find.text('Private'), findsOneWidget);
    expect(find.text('Failed'), findsOneWidget);
    expect(
        find.text(
            'Reason: Could not post to this channel. Please try again later.'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('post-detail-open-analytics')),
        findsNothing);
    _expectEnglish(tester);
  });

  for (final dateCase in ['created', 'scheduled', 'delivered']) {
    testWidgets('English $dateCase date stays Gregorian and local 24-hour',
        (tester) async {
      final post = _post(
          status: dateCase == 'scheduled' ? 'QUEUED' : 'PUBLISHED',
          createdAt: _created.toUtc(),
          scheduledAt: dateCase == 'scheduled' ? _created.toUtc() : null,
          publishedAt: dateCase == 'delivered' ? _created.toUtc() : null);
      await tester.pumpWidget(_app(_detail(post)));
      await tester.pumpAndSettle();
      final prefix = switch (dateCase) {
        'scheduled' => 'Scheduled',
        'delivered' => 'Delivered',
        _ => 'Created'
      };
      expect(find.text('$prefix 27 Oct 2026 · 18:05'), findsOneWidget);
      expect(find.textContaining('2569'), findsNothing);
      _expectEnglish(tester);
      await _dispose(tester);
    });
  }

  testWidgets('English refresh retry updates the owned rows and checked date',
      (tester) async {
    final post = _post();
    final api = _Client(post)..readError = StateError('private diagnostic');
    await tester.pumpWidget(_app(_detail(post, api: api, refresh: true)));
    await tester.pumpAndSettle();
    api.readError = null;
    api.latest = _post(caption: 'Updated owned caption');
    await _tap(tester, find.text('Try again'));
    expect(api.reads, [true, true]);
    expect(find.text('Updated owned caption'), findsOneWidget);
    expect(find.text('Could not refresh. Showing previous information.'),
        findsNothing);
    expect(find.textContaining('Last checked '), findsOneWidget);
    expect(api.published, isEmpty);
    expect(api.canceled, isEmpty);
    _expectEnglish(tester);
  });

  testWidgets('English unavailable post can be checked again without mutation',
      (tester) async {
    final post = _post();
    final api = _Client(null);
    await tester.pumpWidget(_app(_detail(post, api: api, refresh: true)));
    await tester.pumpAndSettle();
    expect(
        find.text(
            'This post is not available in your account. It may have been canceled or removed.'),
        findsOneWidget);
    expect(find.text('Product video'), findsNothing);
    api.latest = post;
    await _tap(tester, find.text('Check again'));
    expect(find.text('Product video'), findsOneWidget);
    expect(api.reads, [true, true]);
    expect(api.published, isEmpty);
    expect(api.canceled, isEmpty);
    _expectEnglish(tester);
  });

  for (final fails in [false, true]) {
    testWidgets(
        'English owner switch rejects pending ${fails ? 'error' : 'data'}',
        (tester) async {
      final gate = Completer<PostSummaryResult?>();
      final post = _post();
      final api = _Client(post)..readGate = gate.future;
      final detail = _detail(post, api: api, refresh: true);
      await tester.pumpWidget(_app(detail));
      await tester.pump();
      PostDeeAuthSessionStore.instance.signIn(const AuthSession(
          userId: 'another-detail-owner', idToken: 'other-token'));
      if (fails) {
        gate.completeError(StateError('previous owner failure'));
      } else {
        gate.complete(_post(caption: 'Previous owner private update'));
      }
      await tester.pumpAndSettle();
      expect(find.text('You are now signed in with another account. Open this screen again.'),
          findsOneWidget);
      expect(find.text('Product video'), findsNothing);
      expect(find.text('Previous owner private update'), findsNothing);
      expect(find.byKey(const ValueKey('post-detail-refresh')), findsNothing);
      _expectEnglish(tester);
      await tester.pumpWidget(_app(detail, locale: const Locale('th')));
      await tester.pumpAndSettle();
      expect(
          find.text('คุณเข้าสู่ระบบด้วยบัญชีอื่นแล้ว กรุณาเปิดหน้านี้อีกครั้ง'),
          findsOneWidget);
      expect(api.reads, [true]);
      expect(api.published, isEmpty);
      expect(api.canceled, isEmpty);
    });
  }

  testWidgets('user Thai caption survives English and Thai locale changes',
      (tester) async {
    const caption = 'สินค้าใหม่พร้อมส่งวันนี้';
    final post = _post(caption: caption);
    final api = _Client(post);
    final detail = _detail(post, api: api);
    await tester.pumpWidget(_app(detail));
    await tester.pumpAndSettle();
    expect(find.text(caption), findsOneWidget);
    await tester.pumpWidget(_app(detail, locale: const Locale('th')));
    await tester.pumpAndSettle();
    expect(find.text('รายละเอียดโพสต์'), findsOneWidget);
    expect(find.text(caption), findsOneWidget);
    await tester.pumpWidget(_app(detail));
    await tester.pumpAndSettle();
    expect(find.text('Post details'), findsOneWidget);
    expect(find.text(caption), findsOneWidget);
    expect(api.reads, isEmpty);
    expect(api.published, isEmpty);
    expect(api.canceled, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('English cancel confirmation declines without changing the queue',
      (tester) async {
    final post = _post(status: 'QUEUED', scheduledAt: _created);
    final api = _Client(post);
    await tester.pumpWidget(_app(_detail(post, api: api)));
    await tester.pumpAndSettle();
    await _openConfirmation(tester, cancel: true);
    expect(find.text('Cancel this post?'), findsOneWidget);
    expect(find.text('This post will not be sent and will leave your calendar.'),
        findsOneWidget);
    expect(_dialogText('Cancel post'), findsOneWidget);
    await _tap(tester, _dialogText('Keep post'));
    expect(
        find.byKey(const ValueKey('post-detail-publish-now')), findsOneWidget);
    expect(api.published, isEmpty);
    expect(api.canceled, isEmpty);
    _expectEnglish(tester);
    await _dispose(tester);
  });

  for (final cancel in [false, true]) {
    testWidgets(
        '${cancel ? 'Cancel' : 'Publish'} dialog follows language changes without a write',
        (tester) async {
      final post = _post(status: 'QUEUED', scheduledAt: _created);
      final api = _Client(post);
      final detail = _detail(post, api: api);
      await tester.pumpWidget(_app(detail));
      await tester.pumpAndSettle();
      await _openConfirmation(tester, cancel: cancel);
      final readsBefore = api.reads.length;
      await tester.pumpWidget(_app(detail, locale: const Locale('th')));
      await tester.pumpAndSettle();
      expect(find.text(cancel ? 'ยกเลิกโพสต์นี้?' : 'โพสต์ตอนนี้เลยไหม'),
          findsOneWidget);
      expect(_dialogText(cancel ? 'ไม่ยกเลิก' : 'ไม่'), findsOneWidget);
      expect(api.reads.length, readsBefore);
      await tester.pumpWidget(_app(detail));
      await tester.pumpAndSettle();
      expect(find.text(cancel ? 'Cancel this post?' : 'Post now?'),
          findsOneWidget);
      expect(api.reads.length, readsBefore);
      await _tap(tester, _dialogText(cancel ? 'Keep post' : 'No'));
      expect(api.published, isEmpty);
      expect(api.canceled, isEmpty);
      _expectEnglish(tester);
      await _dispose(tester);
    });
  }

  for (final cancel in [false, true]) {
    testWidgets(
        'English confirmed ${cancel ? 'cancel' : 'publish'} sends exactly one command and returns changed',
        (tester) async {
      final post = _post(status: 'QUEUED', scheduledAt: _created);
      final api = _Client(post);
      bool? changed;
      await tester.pumpWidget(_app(Builder(
          builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    changed = await Navigator.of(context).push<bool>(
                        MaterialPageRoute(
                            builder: (_) => _detail(post, api: api)));
                  },
                  child: const Text('Open detail'),
                ),
              ))));
      await _tap(tester, find.text('Open detail'));
      await _openConfirmation(tester, cancel: cancel);
      await _tap(tester, _dialogText(cancel ? 'Cancel post' : 'Post now'));
      expect(changed, isTrue);
      expect(cancel ? api.canceled : api.published, [_id]);
      expect(cancel ? api.published : api.canceled, isEmpty);
      expect(find.text('Open detail'), findsOneWidget);
    });
  }

  testWidgets('English pending command disables repeat actions and refresh',
      (tester) async {
    final post = _post(status: 'QUEUED', scheduledAt: _created);
    final gate = Completer<void>();
    final api = _Client(post)
      ..writeGate = gate.future
      ..publishError = StateError('response failed');
    await tester.pumpWidget(_app(_detail(post, api: api)));
    await tester.pumpAndSettle();
    await _openConfirmation(tester);
    await _tap(tester, _dialogText('Post now'));
    expect(find.text('Sending...'), findsOneWidget);
    final button = find.descendant(
        of: find.byKey(const ValueKey('post-detail-publish-now')),
        matching: find.byType(FilledButton));
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    expect(
        tester
            .widget<IconButton>(
                find.byKey(const ValueKey('post-detail-refresh')))
            .onPressed,
        isNull);
    expect(api.published, [_id]);
    gate.complete();
    await tester.pumpAndSettle();
    expect(
        find.text('Could not post now. Please try again.'), findsOneWidget);
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
    expect(api.published, [_id]);
    expect(api.canceled, isEmpty);
    _expectEnglish(tester);
    await _dispose(tester);
  });

  testWidgets('a lost answer to post now reads the post before saying more',
      (tester) async {
    final post = _post(status: 'QUEUED', scheduledAt: _created);
    Future<_Client> postNow(void Function(_Client api) prepare) async {
      final api = _Client(post)
        ..publishError = const SocketException('private host');
      prepare(api);
      await tester.pumpWidget(_app(_detail(post, api: api)));
      await tester.pumpAndSettle();
      await _openConfirmation(tester);
      await _tap(tester, _dialogText('Post now'));
      await tester.pumpAndSettle();
      expect(api.published, [_id]);
      expect(find.textContaining('private host'), findsNothing);
      return api;
    }

    // The post never left: the connection is the news.
    await postNow((_) {});
    expect(
        find.text(
            'Cannot connect to PostDee. Check your internet connection and try again.'),
        findsOneWidget);
    await _dispose(tester);

    // It did leave.
    await postNow((api) => api.latest = _post(status: 'PUBLISHING'));
    expect(
        find.text(
            'The post status has changed. Showing the latest information.'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('post-detail-publish-now')), findsNothing);
    await _dispose(tester);

    // Still offline: nobody knows yet.
    await postNow((api) => api.readError = const SocketException('offline'));
    expect(
        find.text(
            'We could not tell if this post was sent. Refresh when you are online before trying again.'),
        findsOneWidget);
    _expectEnglish(tester);
    await _dispose(tester);
  });

  for (final cancel in [false, true]) {
    testWidgets(
        'account change during ${cancel ? 'cancel' : 'publish'} confirmation prevents the command',
        (tester) async {
      final post = _post(status: 'QUEUED', scheduledAt: _created);
      final api = _Client(post);
      await tester.pumpWidget(_app(_detail(post, api: api)));
      await tester.pumpAndSettle();
      await _openConfirmation(tester, cancel: cancel);
      PostDeeAuthSessionStore.instance.signIn(
          const AuthSession(userId: 'new-confirm-owner', idToken: 'new-token'));
      await tester.pumpAndSettle();
      await _tap(tester, _dialogText(cancel ? 'Cancel post' : 'Post now'));
      expect(find.text('You are now signed in with another account. Open this screen again.'),
          findsOneWidget);
      expect(api.published, isEmpty);
      expect(api.canceled, isEmpty);
      _expectEnglish(tester);
      await _dispose(tester);
    });
  }

  for (final errorCase in [
    (
      label: 'missing schedule',
      error: const ApiException('provider diagnostic',
          code: scheduledPostNotFoundCode),
      message: 'Scheduled post not found. Return to All posts to check.'
    ),
    (
      label: 'unavailable queue',
      error: const ApiException('provider diagnostic',
          code: publishQueueUnavailableCode),
      message:
          'Posting is temporarily unavailable. Please try again later.'
    ),
    (
      label: 'unavailable publishing',
      error: const ApiException('provider diagnostic',
          code: socialPublishingUnavailableCode),
      message: 'Posting is temporarily unavailable. Please try again later.'
    ),
    (
      label: 'other API failure',
      error: const ApiException('provider diagnostic'),
      message: 'Could not post now. Please try again.'
    ),
    (
      label: 'daily limit',
      error: const ApiException('provider diagnostic',
          statusCode: 409,
          code: platformDailyLimitReachedCode,
          platformDailyLimit: PlatformDailyLimitDetails(
              platform: 'INSTAGRAM_REELS', limit: 50, accountSet: 1)),
      message:
          'Instagram Reels allows up to 50 posts per account each day. Choose another time.'
    ),
    (
      label: 'unexpected failure',
      error: StateError('provider diagnostic'),
      message: 'Could not post now. Please try again.'
    ),
  ]) {
    testWidgets(
        'English publish error explains ${errorCase.label} without retrying',
        (tester) async {
      final post = _post(status: 'QUEUED', scheduledAt: _created);
      final api = _Client(post)..publishError = errorCase.error;
      await tester.pumpWidget(_app(_detail(post, api: api)));
      await tester.pumpAndSettle();
      await _openConfirmation(tester);
      await _tap(tester, _dialogText('Post now'));
      expect(find.text(errorCase.message), findsOneWidget);
      expect(find.textContaining('provider diagnostic'), findsNothing);
      expect(api.published, [_id]);
      expect(api.canceled, isEmpty);
      _expectEnglish(tester);
      await _dispose(tester);
    });
  }

  for (final outcome in [
    'PUBLISHING',
    'REMOVED',
    'FAILED',
    'QUEUED',
    'READ_ERROR'
  ]) {
    testWidgets(
        'English ambiguous cancellation reconciles $outcome with one mutation',
        (tester) async {
      final queued = _post(status: 'QUEUED', scheduledAt: _created);
      final api = _Client(queued)
        ..cancelError = TimeoutException('lost response');
      await tester.pumpWidget(_app(_detail(queued, api: api, refresh: true)));
      await tester.pumpAndSettle();
      expect(api.reads, [true]);
      await _openConfirmation(tester, cancel: true);
      api.latest = switch (outcome) {
        'REMOVED' => null,
        'QUEUED' || 'READ_ERROR' => queued,
        _ => _post(status: outcome),
      };
      if (outcome == 'READ_ERROR') api.readError = StateError('offline');
      await _tap(tester, _dialogText('Cancel post'));
      final message = switch (outcome) {
        'PUBLISHING' =>
          'This post has started sending and cannot be canceled. Check its latest status.',
        'REMOVED' =>
          'This post is no longer listed. It may have been canceled or removed.',
        'FAILED' =>
          'The post status has changed. Showing the latest information.',
        'QUEUED' =>
          'Not canceled. This post is still scheduled and will be sent. Please try again.',
        _ =>
          'Could not check if this post was canceled. It may still be sent. Refresh when you are online.',
      };
      expect(find.text(message), findsOneWidget);
      expect(api.canceled, [_id]);
      expect(api.published, isEmpty);
      expect(api.reads, [true, false]);
      expect(
          find.byKey(const ValueKey('post-detail-publish-now')),
          const {'QUEUED', 'READ_ERROR'}.contains(outcome)
              ? findsOneWidget
              : findsNothing);
      _expectEnglish(tester);
      await _dispose(tester);
    });
  }

  // Server reasons, and the English the app shows for each.
  const shownReasons = {
    'Publishing to this platform failed. Please try again later.':
        'Could not post to this channel. Please try again later.',
    'TikTok rejected this video because its frame rate validation failed. Export the video again before retrying.':
        'TikTok did not accept this video file. Save it again from your editing app, then try again.',
    'TikTok publishing options changed. Review the account and publishing settings before trying again.':
        'Your TikTok account or its options changed. Open the channel settings, check them, then try again.',
    'TikTok publishing options could not be checked. No video was sent to TikTok. Review the settings before trying again.':
        'Could not check your TikTok account, so the video was not sent. Open the channel settings, then try again.',
    'Publishing result could not be confirmed. Check the platform before trying again.':
        'The result could not be confirmed. Check the channel before trying again.',
  };
  for (final message in const [
    'Publishing to this platform failed. Please try again later.',
    'TikTok rejected this video because its frame rate validation failed. Export the video again before retrying.',
    'TikTok publishing options changed. Review the account and publishing settings before trying again.',
    'TikTok publishing options could not be checked. No video was sent to TikTok. Review the settings before trying again.',
    'TikTok Direct Post is not available right now. No video was sent to TikTok. Send it to TikTok as a draft instead.',
    'Publishing result could not be confirmed. Check the platform before trying again.',
  ]) {
    testWidgets('English preserves the safe provider reason: $message',
        (tester) async {
      final post = _post(status: 'FAILED', platforms: const [
        'TIKTOK'
      ], results: [
        PostPlatformResult(
            postId: _id,
            platform: 'TIKTOK',
            status: 'FAILED',
            errorMessage: message),
      ]);
      final api = _Client(post);
      await tester.pumpWidget(_app(_detail(post, api: api)));
      await tester.pumpAndSettle();
      expect(find.text('Reason: ${shownReasons[message] ?? message}'),
          findsOneWidget);
      expect(find.text('How to check this channel'), findsOneWidget);
      expect(api.published, isEmpty);
      expect(api.canceled, isEmpty);
      _expectEnglish(tester);
    });
  }

  testWidgets(
      'English paid-plan failure explains the plan without channel review',
      (tester) async {
    await tester
        .pumpWidget(_app(_detail(_post(status: 'FAILED', results: const [
      PostPlatformResult(
          postId: _id,
          platform: 'YOUTUBE_SHORTS',
          status: 'FAILED',
          errorMessage: 'PAID_PLAN_REQUIRED'),
    ]))));
    await tester.pumpAndSettle();
    expect(
        find.text(
            'Reason: Your paid plan expired before the scheduled time, so this post was not sent. Renew your plan and create a new post.'),
        findsOneWidget);
    expect(find.textContaining('PAID_PLAN_REQUIRED'), findsNothing);
    expect(find.text('How to check this channel'), findsNothing);
    _expectEnglish(tester);
  });

  testWidgets(
      'English channel review explains checks without resending any channel',
      (tester) async {
    final post = _post(status: 'FAILED', platforms: const ['TIKTOK']);
    final api = _Client(post);
    final detail = _detail(post, api: api);
    await tester.pumpWidget(_app(detail));
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const ValueKey('post-detail-review-TIKTOK')));
    expect(find.text('Check TikTok before posting again'), findsOneWidget);
    expect(
        find.textContaining('Check this channel before posting again.'),
        findsOneWidget);
    expect(
        find.textContaining(
            'Nothing is sent from this screen. Choosing a channel that already succeeded creates a duplicate.'),
        findsOneWidget);
    expect(find.text('Check connections'), findsOneWidget);
    final before = api.reads.length;
    await tester.pumpWidget(_app(detail, locale: const Locale('th')));
    await tester.pumpAndSettle();
    expect(find.text('ตรวจ TikTok ก่อนส่งใหม่'), findsOneWidget);
    expect(api.reads.length, before);
    await tester.pumpWidget(_app(detail));
    await tester.pumpAndSettle();
    expect(find.text('Check TikTok before posting again'), findsOneWidget);
    await _tap(tester, find.text('Got it'));
    expect(api.published, isEmpty);
    expect(api.canceled, isEmpty);
    _expectEnglish(tester);
  });

  for (final uri in [
    'javascript:alert(1)',
    'file:///private/video.mp4',
    'https://user:password@fixture.invalid/video.mp4',
    '/relative/video.mp4',
    'http:video.mp4',
  ]) {
    testWidgets('English unsafe preview URL has no play action: $uri',
        (tester) async {
      final post = _post(videoUrl: Uri.parse(uri));
      final api = _Client(post);
      await tester.pumpWidget(_app(_detail(post, api: api)));
      await tester.pumpAndSettle();
      expect(find.text('Preview unavailable'), findsOneWidget);
      expect(find.byKey(const ValueKey('post-detail-preview')), findsNothing);
      expect(find.byIcon(Icons.play_circle_fill_rounded), findsNothing);
      expect(api.reads, isEmpty);
      _expectEnglish(tester);
    });
  }

  testWidgets('English preview re-signs before opening the submitted video',
      (tester) async {
    final oldPlatform = VideoPlayerPlatform.instance;
    final player = _VideoPlatform();
    VideoPlayerPlatform.instance = player;
    addTearDown(() => VideoPlayerPlatform.instance = oldPlatform);
    final cached = Uri.parse('https://fixture.invalid/expired.mp4');
    final fresh = Uri.parse('https://fixture.invalid/fresh.mp4');
    final post = _post(videoUrl: cached);
    final api = _Client(_post(videoUrl: fresh));
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(_app(_detail(post, api: api)));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp(r"\bView this post's video\b")),
          findsWidgets);
      await _tap(tester, find.byKey(const ValueKey('post-detail-preview')));
      expect(api.reads, [true]);
      expect(find.byType(PostVideoPreviewScreen), findsOneWidget);
      final screen = tester
          .widget<PostVideoPreviewScreen>(find.byType(PostVideoPreviewScreen));
      expect(screen.videoUrl, fresh);
      // The sent clip plays in the same look as the review preview.
      expect(screen.postPreview!.caption, 'Product video');
      expect(screen.postPreview!.channels.map((channel) => channel.platform),
          [SocialPlatform.youtubeShorts]);
      expect(find.byKey(const ValueKey('post-video-preview-immersive')),
          findsOneWidget);
      expect(find.text('Product video'), findsWidgets);
      expect(player.sources.map((source) => source.uri), [fresh.toString()]);
      expect(api.published, isEmpty);
      expect(api.canceled, isEmpty);
      expect(tester.takeException(), isNull);
      await _dispose(tester);
    } finally {
      semantics.dispose();
    }
  });

  for (final fails in [false, true]) {
    testWidgets(
        'English preview refuses a ${fails ? 'failed read' : 'new unsafe URL'} after re-signing',
        (tester) async {
      final post =
          _post(videoUrl: Uri.parse('https://fixture.invalid/cached.mp4'));
      final api =
          _Client(_post(videoUrl: Uri.parse('file:///private/video.mp4')));
      if (fails) api.readError = StateError('media unavailable');
      await tester.pumpWidget(_app(_detail(post, api: api)));
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const ValueKey('post-detail-preview')));
      expect(
          find.text(
              'The video preview is not ready. Please refresh the status and try again.'),
          findsOneWidget);
      expect(find.byType(PostVideoPreviewScreen), findsNothing);
      expect(api.reads, [true]);
      expect(api.published, isEmpty);
      expect(api.canceled, isEmpty);
      _expectEnglish(tester);
    });
  }

  testWidgets(
      'owner change during preview re-signing does not open old-account media',
      (tester) async {
    final gate = Completer<PostSummaryResult?>();
    final post =
        _post(videoUrl: Uri.parse('https://fixture.invalid/cached.mp4'));
    final api = _Client(post)..readGate = gate.future;
    await tester.pumpWidget(_app(_detail(post, api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('post-detail-preview')));
    await tester.pump();
    PostDeeAuthSessionStore.instance.signIn(
        const AuthSession(userId: 'preview-new-owner', idToken: 'new-token'));
    gate.complete(_post(
        videoUrl: Uri.parse('https://fixture.invalid/old-owner-fresh.mp4')));
    await tester.pumpAndSettle();
    expect(find.byType(PostVideoPreviewScreen), findsNothing);
    expect(find.text('You are now signed in with another account. Open this screen again.'),
        findsOneWidget);
    expect(api.reads, [true]);
    expect(api.published, isEmpty);
    expect(api.canceled, isEmpty);
    _expectEnglish(tester);
  });

  testWidgets('bare MaterialApp keeps existing Thai detail fallback',
      (tester) async {
    await tester.pumpWidget(MaterialApp(home: _detail(_post(caption: ''))));
    await tester.pumpAndSettle();
    expect(find.text('รายละเอียดโพสต์'), findsOneWidget);
    expect(find.text('(ไม่มีแคปชั่น)'), findsOneWidget);
    expect(find.text('ส่งสำเร็จ'), findsWidgets);
    expect(find.text('สร้างเมื่อ 27 ต.ค. 2026 · 18:05'), findsOneWidget);
    expect(find.text('Post details'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('English failed post-link opening reports a local action error',
      (tester) async {
    final previous = UrlLauncherPlatform.instance;
    final launcher = _LinkPlatform();
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = previous);
    const link = 'https://fixture.invalid/published-video';
    final post = _post(results: const [
      PostPlatformResult(
          postId: _id,
          platform: 'YOUTUBE_SHORTS',
          status: 'PUBLISHED',
          deliveryOutcome: 'LIVE',
          externalPostId: link),
    ]);
    final api = _Client(post);
    await tester.pumpWidget(_app(_detail(post, api: api)));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Open in YouTube Shorts'));
    expect(launcher.launched, [link]);
    expect(find.text('Could not open the post link.'), findsOneWidget);
    // A phone with no app for the link throws instead of answering.
    ScaffoldMessenger.of(tester.element(find.byType(PostDetailScreen)))
        .clearSnackBars();
    await tester.pumpAndSettle();
    launcher.error = PlatformException(code: 'ACTIVITY_NOT_FOUND');
    await _tap(tester, find.text('Open in YouTube Shorts'));
    expect(find.text('Could not open the post link.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(api.published, isEmpty);
    expect(api.canceled, isEmpty);
    _expectEnglish(tester);
  });

  testWidgets('English post link copies the URL and keeps it for readers',
      (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    const link = 'https://fixture.invalid/published-video';
    final post = _post(results: const [
      PostPlatformResult(
          postId: _id,
          platform: 'YOUTUBE_SHORTS',
          status: 'PUBLISHED',
          deliveryOutcome: 'LIVE',
          externalPostId: link),
    ]);
    await tester.pumpWidget(_app(_detail(post)));
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    expect(find.bySemanticsLabel(RegExp('Open in YouTube Shorts')),
        findsOneWidget);
    expect(
        tester
            .getSemantics(find.byKey(
                const ValueKey('post-detail-link-semantics-YOUTUBE_SHORTS')))
            .getSemanticsData()
            .hint,
        contains(link));
    semantics.dispose();
    final copy =
        find.byKey(const ValueKey('post-detail-copy-link-YOUTUBE_SHORTS'));
    expect(tester.widget<IconButton>(copy).tooltip, 'Copy link');
    await _tap(tester, copy);
    expect(copied, [link]);
    expect(tester.widget<IconButton>(copy).tooltip, 'Copied');
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(copy).tooltip, 'Copy link');
    _expectEnglish(tester);
  });

  testWidgets('a platform post number is copied, never printed',
      (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    const reference = 'provider-post-7421';
    final post = _post(platforms: const [
      'TIKTOK'
    ], results: const [
      PostPlatformResult(
          postId: _id,
          platform: 'TIKTOK',
          status: 'PUBLISHED',
          deliveryOutcome: 'DRAFT',
          externalPostId: reference),
    ]);
    await tester.pumpWidget(_app(_detail(post)));
    await tester.pumpAndSettle();
    expect(find.textContaining(reference), findsNothing);
    final copy = find.byKey(const ValueKey('post-detail-copy-id-TIKTOK'));
    await tester.ensureVisible(copy);
    await tester.pumpAndSettle();
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(copied, [reference]);
    final copiedLabel = find.byKey(const ValueKey('postdee-copied-label'));
    expect(tester.widget<Opacity>(copiedLabel).opacity, 1);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(tester.widget<Opacity>(copiedLabel).opacity, 0);
    _expectEnglish(tester);
  });

  testWidgets('English post link row fits 320dp at text scale 2',
      (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const link = 'https://fixture.invalid/published-video';
    final post = _post(results: const [
      PostPlatformResult(
          postId: _id,
          platform: 'INSTAGRAM_REELS',
          status: 'PUBLISHED',
          deliveryOutcome: 'LIVE',
          externalPostId: link),
    ], platforms: const ['INSTAGRAM_REELS']);
    await tester.pumpWidget(_app(_detail(post), scale: 2));
    await tester.pumpAndSettle();
    final open =
        find.byKey(const ValueKey('post-detail-open-link-INSTAGRAM_REELS'));
    await tester.scrollUntilVisible(open, 120,
        scrollable: find.byType(Scrollable).first);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(open).height, greaterThanOrEqualTo(48));
    final copy =
        find.byKey(const ValueKey('post-detail-copy-link-INSTAGRAM_REELS'));
    expect(tester.getSize(copy).width, greaterThanOrEqualTo(48));
    expect(tester.getSize(copy).height, greaterThanOrEqualTo(48));
  });

  for (final dark in [false, true]) {
    for (final status in ['PARTIAL_PUBLISHED', 'UNCONFIRMED']) {
      testWidgets(
          'English $status badge is readable at 320dp 2x ${dark ? 'dark' : 'light'} mode',
          (tester) async {
        tester.view.physicalSize = const Size(320, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(_app(
            _detail(_post(
                status: status == 'UNCONFIRMED' ? 'PUBLISHED' : status,
                platforms: const [],
                results: status == 'UNCONFIRMED'
                    ? const [
                        PostPlatformResult(
                            postId: _id,
                            platform: 'YOUTUBE_SHORTS',
                            status: 'PUBLISHED',
                            deliveryOutcome: 'FUTURE_PROVIDER_OUTCOME')
                      ]
                    : const [])),
            dark: dark,
            scale: 2));
        await tester.pumpAndSettle();
        _expectReadable(
            tester,
            find.text(status == 'UNCONFIRMED'
                ? 'Result unknown'
                : 'Partly delivered'));
        _expectEnglish(tester);
      });
    }

    testWidgets(
        'English scheduled detail and dialogs fit 320dp 2x ${dark ? 'dark' : 'light'} mode',
        (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final post = _post(status: 'QUEUED', scheduledAt: _created);
      final api = _Client(post);
      await tester
          .pumpWidget(_app(_detail(post, api: api), dark: dark, scale: 2));
      await tester.pumpAndSettle();
      _expectReadable(tester, find.text('Scheduled 27 Oct 2026 · 18:05'));
      _expectReadable(tester, find.text('Post now'));
      _expectEnglish(tester);
      for (final cancel in [false, true]) {
        await _openConfirmation(tester, cancel: cancel);
        expect(find.text(cancel ? 'Cancel this post?' : 'Post now?'),
            findsOneWidget);
        _expectReadable(
            tester, _dialogText(cancel ? 'Cancel post' : 'Post now'));
        _expectReadable(tester, _dialogText(cancel ? 'Keep post' : 'No'));
        _expectEnglish(tester);
        await _tap(tester, _dialogText(cancel ? 'Keep post' : 'No'));
      }
      expect(api.published, isEmpty);
      expect(api.canceled, isEmpty);
      await _dispose(tester);
    });

    testWidgets(
        'English failed-channel review fits 320dp 2x ${dark ? 'dark' : 'light'} mode',
        (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final post = _post(status: 'FAILED', platforms: const [
        'TIKTOK'
      ], results: const [
        PostPlatformResult(
            postId: _id,
            platform: 'TIKTOK',
            status: 'FAILED',
            errorMessage:
                'Publishing to this platform failed. Please try again later.'),
      ]);
      final api = _Client(post);
      await tester
          .pumpWidget(_app(_detail(post, api: api), dark: dark, scale: 2));
      await tester.pumpAndSettle();
      await _tap(
          tester, find.byKey(const ValueKey('post-detail-review-TIKTOK')));
      expect(find.text('Check TikTok before posting again'), findsOneWidget);
      _expectReadable(tester, find.text('Check TikTok before posting again'));
      _expectReadable(tester, find.text('Check connections'));
      _expectReadable(tester, find.text('Got it'));
      _expectEnglish(tester);
      await _tap(tester, find.text('Got it'));
      expect(api.published, isEmpty);
      expect(api.canceled, isEmpty);
      await _dispose(tester);
    });

    for (final missing in [false, true]) {
      testWidgets(
          'English ${missing ? 'unavailable' : 'read-error'} notice works at 320dp 2x ${dark ? 'dark' : 'light'} mode',
          (tester) async {
        tester.view.physicalSize = const Size(320, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final post = _post();
        final api = _Client(missing ? null : post);
        if (!missing) api.readError = StateError('offline');
        await tester.pumpWidget(
            _app(_detail(post, api: api, refresh: true), dark: dark, scale: 2));
        await tester.pumpAndSettle();
        final message = missing
            ? 'This post is not available in your account. It may have been canceled or removed.'
            : 'Could not refresh. Showing previous information.';
        _expectReadable(tester, find.text(message));
        final action = find.text(missing ? 'Check again' : 'Try again');
        _expectReadable(tester, action);
        _expectEnglish(tester);
        api.readError = null;
        api.latest = _post(caption: 'Recovered narrow detail');
        await _tap(tester, action);
        expect(find.text('Recovered narrow detail'), findsOneWidget);
        expect(api.reads, [true, true]);
        expect(api.published, isEmpty);
        expect(api.canceled, isEmpty);
        _expectEnglish(tester);
      });
    }
  }
}
