import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/home/home_activity_section.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/shared/postdee_clip_art.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:video_player/video_player.dart';

final _now = DateTime.utc(2026, 10, 11, 3);

PublishDraft _draft(String id) => PublishDraft(
      version: publishDraftManifestVersion,
      id: id,
      ownerUserId: 'seller',
      submissionRequestId: 'submit-$id',
      createdAt: _now.subtract(const Duration(days: 1)),
      updatedAt: _now,
      videoPath: '/drafts/$id.mp4',
      videoName: '$id.mp4',
      videoSizeBytes: 100,
      caption: 'แคปชั่น $id',
      captionNeedsReview: false,
      aiGuidance: '',
      watermarkEnabled: true,
      platformApiValues: const {'TIKTOK'},
    );

class _StillThumbnailController extends VideoPlayerController {
  _StillThumbnailController() : super.asset('fake-home-thumbnail.mp4');
  @override
  Future<void> initialize() async {
    value = const VideoPlayerValue(
        duration: Duration(seconds: 10),
        size: Size(1080, 1920),
        isInitialized: true);
  }

  @override
  Future<void> pause() async {}
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> seekTo(Duration position) async {}
}

Widget _app(
  HomeActivitySection child, {
  bool reducedMotion = false,
}) =>
    MaterialApp(
      locale: const Locale('th'),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(disableAnimations: reducedMotion),
          child: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 390,
              child: SingleChildScrollView(child: child),
            ),
          ),
        ),
      ),
    );

HomeActivitySection _section({
  GlobalKey<HomeActivitySectionState>? key,
  bool isActive = true,
  int refreshToken = 0,
  bool? hasPosts = false,
  HomeDraftsLoader? loadDrafts,
}) =>
    HomeActivitySection(
      key: key,
      isActive: isActive,
      refreshToken: refreshToken,
      hasPosts: hasPosts,
      loadDrafts: loadDrafts ?? () async => [],
      loadClipGroups: () async => [],
      loadConnections: () async => [],
      loadScheduledPosts: () async => [],
      onCreatePost: () async {},
      onResumeDraft: (_) async {},
      now: () => _now,
      createDraftThumbnailController: (_) => _StillThumbnailController(),
    );

Finder get _art => find.byType(PostDeeClipChannelsArt);

bool get _anyBadge => SocialPlatform.values.any((platform) => find
    .byKey(PostDeeClipChannelsArt.badgeKey(platform))
    .evaluate()
    .isNotEmpty);

/// Pumps a little longer than one beat (plus the hero fade) and reports
/// whether any "sent" badge showed; it always ends with nothing running.
Future<bool> _beatPlays(WidgetTester tester) async {
  var played = false;
  final end =
      PostDeeClipChannelsArt.beatDuration + const Duration(milliseconds: 400);
  var elapsed = Duration.zero;
  while (elapsed < end) {
    await tester.pump(const Duration(milliseconds: 50));
    elapsed += const Duration(milliseconds: 50);
    played |= _anyBadge;
  }
  expect(_anyBadge, isFalse);
  expect(tester.binding.hasScheduledFrame, isFalse);
  return played;
}

void main() {
  setUp(() {
    AppTheme.applyThemeMode(ThemeMode.light);
    PostDeeAuthSessionStore.instance.signIn(
      AuthSession.authenticated(userId: 'seller', idToken: 'test-seller'),
    );
  });
  tearDown(() => PostDeeAuthSessionStore.instance.clear());

  for (final hasPosts in [false, true]) {
    testWidgets('the no-draft card shows the clip art (hasPosts: $hasPosts)',
        (tester) async {
      await tester
          .pumpWidget(_app(_section(hasPosts: hasPosts), reducedMotion: true));
      await tester.pumpAndSettle();
      expect(find.text(hasPosts ? 'สร้างโพสต์ใหม่' : 'เริ่มโพสต์แรกของคุณ'),
          findsWidgets);
      expect(_art, findsOneWidget);
      expect(find.byIcon(Icons.upload_file_outlined), findsNothing);
      final art = tester.getRect(find.byKey(PostDeeClipChannelsArt.groundKey));
      expect(art.height, 112);
      final button =
          tester.getRect(find.byKey(const ValueKey('home-create-post')));
      expect(art.center.dx, closeTo(button.center.dx, 0.01));
      final title = tester.getRect(
          find.text(hasPosts ? 'สร้างโพสต์ใหม่' : 'เริ่มโพสต์แรกของคุณ').first);
      expect(title.top - art.bottom, closeTo(16, 0.01));
    });
  }

  testWidgets('the draft card has no clip art', (tester) async {
    await tester.pumpWidget(_app(
        _section(loadDrafts: () async => [_draft('saved')]),
        reducedMotion: true));
    await tester.pumpAndSettle();
    expect(find.text('ทำโพสต์ต่อ'), findsOneWidget);
    expect(_art, findsNothing);
    expect(find.byIcon(Icons.upload_file_outlined), findsNothing);
  });

  testWidgets('plays once on first appearance, not on refresh or rebuild',
      (tester) async {
    final key = GlobalKey<HomeActivitySectionState>();
    await tester.pumpWidget(_app(_section(key: key)));
    expect(await _beatPlays(tester), isTrue);

    // A data refresh keeps the same card and does not replay.
    final refreshed = key.currentState!.refresh();
    expect(await _beatPlays(tester), isFalse);
    expect(await refreshed, isTrue);

    // A refresh token from the parent (pull-to-refresh) does not replay.
    await tester.pumpWidget(_app(_section(key: key, refreshToken: 1)));
    expect(await _beatPlays(tester), isFalse);

    // A plain parent rebuild, including a title change, does not replay.
    await tester
        .pumpWidget(_app(_section(key: key, refreshToken: 1, hasPosts: true)));
    expect(await _beatPlays(tester), isFalse);

    // Coming back from the background refreshes without a replay.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(await _beatPlays(tester), isFalse);
  });

  testWidgets('replays each time Home opens again', (tester) async {
    final key = GlobalKey<HomeActivitySectionState>();
    await tester.pumpWidget(_app(_section(key: key)));
    expect(await _beatPlays(tester), isTrue);

    await tester.pumpWidget(_app(_section(key: key, isActive: false)));
    expect(await _beatPlays(tester), isFalse);

    await tester.pumpWidget(_app(_section(key: key)));
    expect(await _beatPlays(tester), isTrue);

    await tester.pumpWidget(_app(_section(key: key, isActive: false)));
    await tester.pumpWidget(_app(_section(key: key)));
    expect(await _beatPlays(tester), isTrue);
  });

  testWidgets('leaving Home mid-beat stops at the resting picture',
      (tester) async {
    final key = GlobalKey<HomeActivitySectionState>();
    await tester.pumpWidget(_app(_section(key: key)));
    for (var i = 0; i < 30 && !_anyBadge; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(_anyBadge, isTrue);
    await tester.pumpWidget(_app(_section(key: key, isActive: false)));
    expect(_anyBadge, isFalse);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a draft that goes away in the same visit does not replay',
      (tester) async {
    final key = GlobalKey<HomeActivitySectionState>();
    var drafts = <PublishDraft>[];
    await tester
        .pumpWidget(_app(_section(key: key, loadDrafts: () async => drafts)));
    expect(await _beatPlays(tester), isTrue);
    drafts = [_draft('saved')];
    await key.currentState!.refresh();
    await tester.pumpAndSettle();
    expect(_art, findsNothing);
    drafts = [];
    final refreshed = key.currentState!.refresh();
    expect(await _beatPlays(tester), isFalse);
    expect(_art, findsOneWidget);
    expect(await refreshed, isTrue);
  });

  testWidgets('stays static with animations disabled', (tester) async {
    final key = GlobalKey<HomeActivitySectionState>();
    await tester.pumpWidget(_app(_section(key: key), reducedMotion: true));
    expect(await _beatPlays(tester), isFalse);
    expect(_art, findsOneWidget);
    await tester.pumpWidget(
        _app(_section(key: key, isActive: false), reducedMotion: true));
    await tester.pumpWidget(_app(_section(key: key), reducedMotion: true));
    expect(await _beatPlays(tester), isFalse);
  });

  testWidgets('a card that loads while Home is hidden waits for Home to open',
      (tester) async {
    final key = GlobalKey<HomeActivitySectionState>();
    final firstAnswer = Completer<List<PublishDraft>>();
    var calls = 0;
    Future<List<PublishDraft>> loadDrafts() =>
        calls++ == 0 ? firstAnswer.future : Future.value(const []);
    await tester.pumpWidget(_app(_section(key: key, loadDrafts: loadDrafts)));
    expect(_art, findsNothing);
    // Leave before the drafts answer arrives: the card then mounts hidden.
    await tester.pumpWidget(
        _app(_section(key: key, isActive: false, loadDrafts: loadDrafts)));
    firstAnswer.complete(const []);
    expect(await _beatPlays(tester), isFalse);
    expect(_art, findsOneWidget);
    await tester.pumpWidget(_app(_section(key: key, loadDrafts: loadDrafts)));
    expect(await _beatPlays(tester), isTrue);
  });
}
