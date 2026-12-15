import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/home/home_activity_section.dart';
import 'package:postdee_mobile/features/home/home_draft_thumbnail.dart';
import 'package:postdee_mobile/features/home/home_load_health.dart';
import 'package:postdee_mobile/features/platforms/social_platform_logo.dart';
import 'package:postdee_mobile/features/shared/postdee_date_format.dart';
import 'package:postdee_mobile/features/shared/postdee_skeleton.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/cover_image_processor.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:video_player/video_player.dart';

final _now = DateTime.utc(2026, 10, 11, 3);

PublishDraft _draft(
  String id, {
  String owner = 'seller',
  int age = 0,
  DateTime? updatedAt,
  String? caption,
  bool needsReview = false,
  Set<String>? platforms,
  PublishDraftCover? cover,
  String? clipGroupId,
  bool isClipGroupSource = false,
}) =>
    PublishDraft(
      version: publishDraftManifestVersion,
      id: id,
      ownerUserId: owner,
      submissionRequestId: 'submit-$id',
      createdAt: _now.subtract(const Duration(days: 1)),
      updatedAt: updatedAt ?? _now.subtract(Duration(minutes: age)),
      videoPath: '/drafts/$id.mp4',
      videoName: '$id.mp4',
      videoSizeBytes: 100,
      caption: caption ?? 'แคปชั่น $id',
      captionNeedsReview: needsReview,
      aiGuidance: '',
      watermarkEnabled: true,
      platformApiValues: platforms ?? const {'TIKTOK'},
      cover: cover,
      clipGroupId: clipGroupId,
      isClipGroupSource: isClipGroupSource,
    );

PostSummaryResult _post(String id, int minutes,
        {String status = 'QUEUED', bool scheduled = true}) =>
    PostSummaryResult(
      id: id,
      caption: 'โพสต์ $id',
      videoS3Key: 'uploads/seller/$id.mp4',
      platforms: const ['TIKTOK', 'YOUTUBE_SHORTS'],
      status: status,
      createdAt: _now.subtract(const Duration(days: 1)),
      scheduledAt: scheduled ? _now.add(Duration(minutes: minutes)) : null,
    );

void _signIn(String owner) => PostDeeAuthSessionStore.instance.signIn(
      AuthSession.authenticated(userId: owner, idToken: 'test-$owner'),
    );

Widget _app(HomeActivitySection child,
        {double textScale = 1,
        double width = 390,
        bool reducedMotion = true,
        bool tickerEnabled = true,
        Locale locale = const Locale('th')}) =>
    MaterialApp(
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: reducedMotion),
          child: TickerMode(
              enabled: tickerEnabled,
              child: Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: width,
                  child: SingleChildScrollView(child: child),
                ),
              )),
        ),
      ),
    );

HomeActivitySection _section({
  GlobalKey<HomeActivitySectionState>? key,
  bool isActive = true,
  int refreshToken = 0,
  bool? hasPosts,
  HomeDraftsLoader? loadDrafts,
  Future<List<ClipGroupDraft>> Function()? loadClipGroups,
  HomeConnectionsLoader? loadConnections,
  HomeUpcomingPostsLoader? loadScheduledPosts,
  Future<void> Function()? onCreatePost,
  Future<void> Function(PublishDraft)? onResumeDraft,
  VoidCallback? onOpenConnections,
  VoidCallback? onOpenCalendar,
  ValueChanged<PostSummaryResult>? onOpenPost,
  DateTime Function()? now,
  bool quietErrors = false,
  HomeLoadResultCallback? onLoadResult,
}) =>
    HomeActivitySection(
      key: key,
      isActive: isActive,
      refreshToken: refreshToken,
      hasPosts: hasPosts,
      loadDrafts: loadDrafts ?? () async => [],
      loadClipGroups: loadClipGroups,
      loadConnections: loadConnections ?? () async => [],
      loadScheduledPosts: loadScheduledPosts ?? () async => [],
      onCreatePost: onCreatePost ?? () async {},
      onResumeDraft: onResumeDraft ?? (_) async {},
      onOpenConnections: onOpenConnections,
      onOpenCalendar: onOpenCalendar,
      onOpenPost: onOpenPost,
      now: now ?? () => _now,
      createDraftThumbnailController: (_) => _StillThumbnailController(),
      quietErrors: quietErrors,
      onLoadResult: onLoadResult,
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
  @override
  Future<void> dispose() async {
    await super.dispose();
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pump();
}

void _resumeMotion(TestWidgetsFlutterBinding binding) {
  if (binding.lifecycleState == AppLifecycleState.paused) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  }
  if (binding.lifecycleState == AppLifecycleState.hidden) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  }
  if (binding.lifecycleState != AppLifecycleState.resumed) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }
}

double _heroOpacity(WidgetTester tester) {
  final opacity = find.byKey(const ValueKey('home-hero-content-opacity'));
  if (opacity.evaluate().isNotEmpty) {
    return tester.widget<Opacity>(opacity).opacity;
  }
  return tester
      .widget<FadeTransition>(find
          .descendant(
              of: find.byKey(const ValueKey('home-hero-owner-0')),
              matching: find.byType(FadeTransition))
          .last)
      .opacity
      .value;
}

void main() {
  setUp(() {
    AppTheme.applyThemeMode(ThemeMode.light);
    _signIn('seller');
  });
  tearDown(() => PostDeeAuthSessionStore.instance.clear());

  ClipGroupDraft savedGroup(String caption, {String owner = 'seller'}) =>
      ClipGroupDraft(
        id: 'set',
        ownerUserId: owner,
        sourceDraftId: 'original',
        title: 'Original clip',
        sharedCaption: caption,
        deliveryMode: ClipGroupDeliveryMode.immediate,
        createdAt: _now.subtract(const Duration(days: 1)),
        updatedAt: _now,
        revision: 1,
        items: [
          ClipGroupItem(
              draftId: 'part',
              index: 0,
              sourceStartSeconds: 0,
              sourceEndSeconds: 90,
              platformApiValues: const {'TIKTOK'}),
        ],
      );

  testWidgets('group preview shows shared text and resumes untouched source',
      (tester) async {
    final original = _draft('original',
        caption: 'Retained backup caption',
        clipGroupId: 'set',
        isClipGroupSource: true);
    final part = _draft('part', caption: 'Part override', clipGroupId: 'set');
    PublishDraft? resumed;
    await tester.pumpWidget(_app(_section(
        loadDrafts: () async => [original, part],
        loadClipGroups: () async => [savedGroup('Current group caption')],
        onResumeDraft: (draft) async => resumed = draft)));
    await tester.pumpAndSettle();
    expect(find.text('Current group caption'), findsOneWidget);
    expect(find.text('Retained backup caption'), findsNothing);
    await _tap(tester, 'home-resume-draft');
    await tester.pumpAndSettle();
    expect(resumed, same(original));
    expect(resumed!.caption, 'Retained backup caption');
    expect(original.videoPath, '/drafts/original.mp4');
  });

  testWidgets('group-only caption refresh replaces the Home preview',
      (tester) async {
    final key = GlobalKey<HomeActivitySectionState>();
    final original = _draft('original', caption: 'Unchanged source');
    var group = savedGroup('Shared before refresh');
    await tester.pumpWidget(_app(_section(
        key: key,
        loadDrafts: () async => [original],
        loadClipGroups: () async => [group])));
    await tester.pumpAndSettle();
    expect(find.text('Shared before refresh'), findsOneWidget);
    group = group.copyWith(sharedCaption: 'Shared after refresh', revision: 2);
    await key.currentState!.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Shared after refresh'), findsOneWidget);
    expect(find.text('Shared before refresh'), findsNothing);
    expect(original.caption, 'Unchanged source');
    expect(original.clipGroupId, isNull);
  });

  testWidgets('a group caption that looks like a file keeps its current title',
      (tester) async {
    final original = _draft('original', caption: 'Retained source caption');
    await tester.pumpWidget(_app(_section(
        loadDrafts: () async => [original],
        loadClipGroups: () async => [savedGroup('Summer sale.mp4')])));
    await tester.pumpAndSettle();
    expect(find.text('Summer sale.mp4'), findsOneWidget);
    expect(find.text('Retained source caption'), findsNothing);
    expect(original.caption, 'Retained source caption');
  });

  testWidgets('a late group display read cannot leak into a switched owner',
      (tester) async {
    final pending = Completer<List<ClipGroupDraft>>();
    await tester.pumpWidget(_app(_section(
      loadDrafts: () async => [_draft('original')],
      loadClipGroups: () => pending.future,
    )));
    await tester.pump();
    _signIn('buyer');
    pending.complete([savedGroup('Private seller group caption')]);
    await tester.pumpAndSettle();
    expect(find.text('Private seller group caption'), findsNothing);
    expect(find.text('แคปชั่น original'), findsNothing);
  });

  for (final mode in ['inactive', 'reduced', 'ticker', 'background']) {
    testWidgets('motion audit $mode stops a live hero fade without replay',
        (tester) async {
      _resumeMotion(tester.binding);
      addTearDown(() => _resumeMotion(tester.binding));
      final key = GlobalKey<HomeActivitySectionState>();
      final drafts = Completer<List<PublishDraft>>();
      Future<List<PublishDraft>> loadDrafts() => drafts.future;
      Widget host(bool blocked) => _app(
            _section(
              key: key,
              isActive: mode != 'inactive' || !blocked,
              loadDrafts: loadDrafts,
            ),
            reducedMotion: mode == 'reduced' && blocked,
            tickerEnabled: mode != 'ticker' || !blocked,
          );
      await tester.pumpWidget(host(false));
      drafts.complete([_draft('current')]);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(find.text('แคปชั่น current'), findsOneWidget);
      expect(_heroOpacity(tester), inExclusiveRange(0, 1));
      if (mode == 'background') {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.scheduleForcedFrame();
        await tester.pump();
      } else {
        await tester.pumpWidget(host(true));
      }
      expect(_heroOpacity(tester), 1);
      expect(find.text('แคปชั่น current'), findsOneWidget);
      if (mode == 'background') {
        _resumeMotion(tester.binding);
        await tester.pump();
      } else {
        await tester.pumpWidget(host(false));
      }
      expect(_heroOpacity(tester), 1);
      await tester.pump(const Duration(milliseconds: 30));
      expect(_heroOpacity(tester), 1);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('motion audit hero replacement removes previous actionable draft',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final key = GlobalKey<HomeActivitySectionState>();
    var current = _draft('old');
    final opened = <String>[];
    await tester.pumpWidget(_app(
      _section(
        key: key,
        loadDrafts: () async => [current],
        onResumeDraft: (draft) async => opened.add(draft.id),
      ),
      reducedMotion: false,
    ));
    await tester.pumpAndSettle();
    current = _draft('new');
    final refresh = key.currentState!.refresh();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('แคปชั่น old'), findsNothing);
    expect(find.text('แคปชั่น new'), findsOneWidget);
    expect(find.byKey(const ValueKey('home-resume-draft')), findsOneWidget);
    expect(find.bySemanticsLabel('ทำต่อ'), findsOneWidget);
    await _tap(tester, 'home-resume-draft');
    await tester.pumpAndSettle();
    expect(opened, ['new']);
    expect(await refresh, isTrue);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('starts the first post without requiring a connected channel',
      (tester) async {
    var created = 0;
    await tester.pumpWidget(_app(_section(
      hasPosts: false,
      onCreatePost: () async => created++,
    )));
    await tester.pumpAndSettle();

    expect(find.text('เริ่มโพสต์แรกของคุณ'), findsOneWidget);
    // Owner decision 2026-12-01: no gray line repeating the title and the
    // button, and no sub-line or lead icon under an empty channel count.
    expect(find.text('เลือกคลิป แล้วโพสต์ได้หลายช่องทาง'), findsNothing);
    expect(find.text('เชื่อมต่อแล้ว 0/5 ช่องทาง'), findsOneWidget);
    expect(find.text('เชื่อมต่อบัญชีเพื่อโพสต์บนโซเชียล'), findsNothing);
    expect(find.byIcon(Icons.link_rounded), findsNothing);
    await _tap(tester, 'home-create-post');
    expect(created, 1);
  });

  testWidgets('uses next-clip copy when the seller already has posts',
      (tester) async {
    await tester.pumpWidget(_app(_section(hasPosts: true)));
    await tester.pumpAndSettle();
    // The title and the button no longer say the same thing.
    expect(find.text('โพสต์คลิปถัดไป'), findsOneWidget);
    expect(find.text('สร้างโพสต์ใหม่'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('home-create-post')),
            matching: find.text('สร้างโพสต์ใหม่')),
        findsOneWidget);
    expect(find.text('เริ่มโพสต์แรกของคุณ'), findsNothing);
  });

  for (final entry in const {
    'en': ('Post your next clip', 'Create a new post'),
    'vi': ('Đăng video tiếp theo', 'Tạo bài đăng mới'),
    'tl': ('I-post ang susunod mong clip', 'Gumawa ng bagong post'),
  }.entries) {
    testWidgets('next-clip title is translated (${entry.key})', (tester) async {
      await tester.pumpWidget(
          _app(_section(hasPosts: true), locale: Locale(entry.key)));
      await tester.pumpAndSettle();
      expect(find.text(entry.value.$1), findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('home-create-post')),
              matching: find.text(entry.value.$2)),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a new member without a channel connects one first (C16)',
      (tester) async {
    await tester.pumpWidget(
        _app(_section(hasPosts: false, onOpenConnections: () {})));
    await tester.pumpAndSettle();
    expect(tester.widget(find.byKey(const ValueKey('home-manage-connections'))),
        isA<FilledButton>());
    expect(tester.widget(find.byKey(const ValueKey('home-create-post'))),
        isA<OutlinedButton>());
    expect(tester.takeException(), isNull);
  });

  testWidgets('with a channel connected, creating a post is the filled action',
      (tester) async {
    await tester.pumpWidget(_app(_section(
      hasPosts: false,
      loadConnections: () async => const [
        SocialConnectionResult(platform: 'TIKTOK', connected: true),
      ],
      onOpenConnections: () {},
    )));
    await tester.pumpAndSettle();
    expect(tester.widget(find.byKey(const ValueKey('home-create-post'))),
        isA<FilledButton>());
    expect(tester.widget(find.byKey(const ValueKey('home-manage-connections'))),
        isA<TextButton>());
  });

  testWidgets('connected channel logos share one row under the count',
      (tester) async {
    await tester.pumpWidget(_app(_section(
      loadConnections: () async => const [
        SocialConnectionResult(platform: 'TIKTOK', connected: true),
        SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: true),
        SocialConnectionResult(platform: 'INSTAGRAM_REELS', connected: true),
      ],
      onOpenConnections: () {},
    )));
    await tester.pumpAndSettle();
    expect(find.text('เชื่อมต่อแล้ว 3/4 ช่องทาง'), findsOneWidget);
    // Only the connections row; the no-draft card's clip art draws its own.
    final connectionsRow = find
        .ancestor(
            of: find.text('เชื่อมต่อแล้ว 3/4 ช่องทาง'), matching: find.byType(Row))
        .first;
    final logos = find.descendant(
        of: connectionsRow, matching: find.byType(SocialPlatformLogo));
    expect(logos, findsNWidgets(3));
    final rects = [
      for (var i = 0; i < 3; i++) tester.getRect(logos.at(i)),
    ];
    final countRect = tester.getRect(find.text('เชื่อมต่อแล้ว 3/4 ช่องทาง'));
    for (final rect in rects) {
      expect(rect.size, const Size(16, 16));
      expect(rect.center.dy, rects.first.center.dy);
      // Under the count, so the count keeps the row's full width.
      expect(rect.top, greaterThanOrEqualTo(countRect.bottom));
    }
    expect(rects.first.left, closeTo(countRect.left, 0.01),
        reason: 'The logo line starts where the count starts.');
    for (var i = 1; i < rects.length; i++) {
      // Side by side with a 4 px gap, so every logo shows its whole mark.
      expect(rects[i].left - rects[i - 1].right, closeTo(4, 0.01));
    }
    for (final label in ['TikTok', 'YouTube Shorts', 'Instagram Reels']) {
      expect(
          find.byWidgetPredicate(
              (widget) => widget is Semantics && widget.properties.label == label),
          findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'does not claim this is the first post while post history is unknown',
      (tester) async {
    await tester.pumpWidget(_app(_section()));
    await tester.pumpAndSettle();
    expect(find.text('เริ่มโพสต์แรกของคุณ'), findsNothing);
    expect(find.text('สร้างโพสต์ใหม่'), findsWidgets);
  });

  testWidgets('continues the latest saved draft of this owner only',
      (tester) async {
    PublishDraft? restored;
    var created = 0;
    final newest = _draft('newest', age: 1);
    await tester.pumpWidget(_app(_section(
      loadDrafts: () async => [
        _draft('older', age: 8),
        _draft('foreign', owner: 'someone-else'),
        newest,
      ],
      onResumeDraft: (draft) async => restored = draft,
      onCreatePost: () async => created++,
    )));
    await tester.pumpAndSettle();

    expect(find.text('ทำโพสต์ต่อ'), findsOneWidget);
    expect(find.text('ร่างที่บันทึกในเครื่องนี้'), findsOneWidget);
    expect(find.text('แคปชั่น newest'), findsOneWidget);
    expect(find.text('แคปชั่น foreign'), findsNothing);
    await _tap(tester, 'home-resume-draft');
    expect(restored, same(newest));
    await _tap(tester, 'home-create-post');
    expect(created, 1);
  });

  testWidgets('a draft without a caption is named by its save time, not a file',
      (tester) async {
    final draft = _draft('1000001914',
        caption: '', updatedAt: DateTime(2026, 11, 12, 14, 20));
    HomeActivitySection section() => _section(
        now: () => DateTime(2026, 11, 12, 15, 45),
        loadDrafts: () async => [draft]);
    await tester.pumpWidget(_app(section()));
    await tester.pumpAndSettle();
    expect(find.text('ฉบับร่าง วันนี้ 14:20'), findsOneWidget);
    expect(find.text('1000001914.mp4'), findsNothing);

    await tester.pumpWidget(_app(section(), locale: const Locale('en')));
    await tester.pumpAndSettle();
    expect(find.text('Draft from today, 14:20'), findsOneWidget);
    expect(find.text('1000001914.mp4'), findsNothing);
  });

  testWidgets('an older uncaptioned draft shows its local save date',
      (tester) async {
    final draft =
        _draft('old-clip', caption: '', updatedAt: DateTime(2026, 11, 9, 8, 5));
    await tester.pumpWidget(_app(_section(
        now: () => DateTime(2026, 11, 12, 15, 45),
        loadDrafts: () async => [draft])));
    await tester.pumpAndSettle();
    expect(find.text('ฉบับร่าง 9 พ.ย. 08:05'), findsOneWidget);
    expect(find.text('old-clip.mp4'), findsNothing);
  });

  testWidgets('an uncaptioned clip group is named by its save time',
      (tester) async {
    final source = _draft('1000001914',
        caption: '',
        clipGroupId: 'clip-group',
        isClipGroupSource: true,
        updatedAt: DateTime(2026, 11, 12, 14, 20));
    HomeActivitySection section() => _section(
        now: () => DateTime(2026, 11, 12, 15, 45),
        loadDrafts: () async => [source]);
    await tester.pumpWidget(_app(section()));
    await tester.pumpAndSettle();
    expect(find.text('ชุดคลิป วันนี้ 14:20'), findsOneWidget);
    expect(find.text('1000001914.mp4'), findsNothing);

    await tester.pumpWidget(_app(section(), locale: const Locale('en')));
    await tester.pumpAndSettle();
    expect(find.text('Clip set from today, 14:20'), findsOneWidget);
  });

  testWidgets('a draft caption still wins over the save time', (tester) async {
    await tester.pumpWidget(_app(_section(
        loadDrafts: () async =>
            [_draft('captioned', caption: 'ขายเสื้อลดราคา')])));
    await tester.pumpAndSettle();
    expect(find.text('ขายเสื้อลดราคา'), findsOneWidget);
    expect(find.textContaining('ฉบับร่าง '), findsNothing);
  });

  testWidgets('a caption that looks like a file name is still the draft title',
      (tester) async {
    await tester.pumpWidget(_app(_section(
        loadDrafts: () async =>
            [_draft('captioned', caption: 'Summer sale.mp4')])));
    await tester.pumpAndSettle();
    expect(find.text('Summer sale.mp4'), findsOneWidget);
    expect(find.textContaining('ฉบับร่าง '), findsNothing);
  });

  testWidgets('latest group member resumes the source as one saved group entry',
      (tester) async {
    PublishDraft? resumed;
    final source = _draft('original',
        age: 20, clipGroupId: 'clip-group', isClipGroupSource: true);
    await tester.pumpWidget(_app(_section(
      loadDrafts: () async => [
        source,
        _draft('unrelated', age: 5),
        _draft('part-1', age: 3, clipGroupId: 'clip-group'),
        _draft('part-2', age: 1, clipGroupId: 'clip-group'),
        _draft('foreign', owner: 'another-owner', clipGroupId: 'clip-group'),
      ],
      onResumeDraft: (draft) async => resumed = draft,
    )));
    await tester.pumpAndSettle();
    expect(find.text('ทำชุดคลิปต่อ'), findsOneWidget);
    expect(find.text('ชุดคลิปที่บันทึกไว้'), findsOneWidget);
    expect(find.text('ถัดไป: ตรวจทั้งชุด'), findsOneWidget);
    expect(find.text('แคปชั่น original'), findsOneWidget);
    expect(find.text('แคปชั่น part-2'), findsNothing);
    expect(find.text('แคปชั่น unrelated'), findsNothing);
    expect(find.text('แคปชั่น foreign'), findsNothing);
    expect(find.byKey(const ValueKey('home-resume-draft')), findsOneWidget);
    await _tap(tester, 'home-resume-draft');
    expect(resumed, same(source));
  });

  testWidgets('a newer unrelated draft outranks all older group members',
      (tester) async {
    PublishDraft? resumed;
    final unrelated = _draft('unrelated', age: 0);
    await tester.pumpWidget(_app(_section(
      loadDrafts: () async => [
        _draft('original',
            age: 20, clipGroupId: 'clip-group', isClipGroupSource: true),
        _draft('part-2', age: 2, clipGroupId: 'clip-group'),
        unrelated,
      ],
      onResumeDraft: (draft) async => resumed = draft,
    )));
    await tester.pumpAndSettle();
    expect(find.text('ชุดคลิปที่บันทึกไว้'), findsNothing);
    expect(find.text('แคปชั่น unrelated'), findsOneWidget);
    expect(find.text('ร่างที่บันทึกในเครื่องนี้'), findsOneWidget);
    await _tap(tester, 'home-resume-draft');
    expect(resumed, same(unrelated));
  });

  testWidgets(
      'a source-only group stays reachable without inventing a part count',
      (tester) async {
    PublishDraft? resumed;
    final source =
        _draft('original', clipGroupId: 'clip-group', isClipGroupSource: true);
    await tester.pumpWidget(_app(_section(
      loadDrafts: () async => [source],
      onResumeDraft: (draft) async => resumed = draft,
    )));
    await tester.pumpAndSettle();
    expect(find.text('ชุดคลิปที่บันทึกไว้'), findsOneWidget);
    expect(find.textContaining('0 คลิป'), findsNothing);
    expect(find.text('ถัดไป: ตรวจทั้งชุด'), findsOneWidget);
    await _tap(tester, 'home-resume-draft');
    expect(resumed, same(source));
  });

  // Real Staging test of PR #689 (2026-12-15): after every part of a set was
  // taken, Home still offered "ทำชุดคลิปต่อ / ถัดไป: ตรวจทั้งชุด" for its kept
  // source clip, which only opens the set's results.
  ClipGroupDraft finishedGroup({bool allAccepted = true}) => ClipGroupDraft(
        id: 'clip-group',
        ownerUserId: 'seller',
        sourceDraftId: 'original',
        title: 'Original clip',
        sharedCaption: 'Finished set caption',
        deliveryMode: ClipGroupDeliveryMode.scheduled,
        createdAt: _now.subtract(const Duration(days: 1)),
        updatedAt: _now,
        revision: 3,
        items: [
          ClipGroupItem(
              draftId: 'part-1',
              index: 0,
              sourceStartSeconds: 0,
              sourceEndSeconds: 90,
              platformApiValues: const {'YOUTUBE_SHORTS'},
              acceptedPostId: 'post-1'),
          ClipGroupItem(
              draftId: 'part-2',
              index: 1,
              sourceStartSeconds: 90,
              sourceEndSeconds: 180,
              platformApiValues: const {'YOUTUBE_SHORTS'},
              acceptedPostId: allAccepted ? 'post-2' : null),
        ],
      );

  testWidgets('a set whose every part was taken gives Home to the next draft',
      (tester) async {
    PublishDraft? resumed;
    final older = _draft('older', age: 30);
    await tester.pumpWidget(_app(_section(
      loadDrafts: () async => [
        _draft('original',
            age: 0, clipGroupId: 'clip-group', isClipGroupSource: true),
        older,
      ],
      loadClipGroups: () async => [finishedGroup()],
      onResumeDraft: (draft) async => resumed = draft,
    )));
    await tester.pumpAndSettle();
    expect(find.text('ทำชุดคลิปต่อ'), findsNothing);
    expect(find.text('Finished set caption'), findsNothing);
    expect(find.text('แคปชั่น older'), findsOneWidget);
    await _tap(tester, 'home-resume-draft');
    expect(resumed, same(older));
  });

  testWidgets('a finished set alone leaves Home without a draft to continue',
      (tester) async {
    await tester.pumpWidget(_app(_section(
      loadDrafts: () async => [
        _draft('original', clipGroupId: 'clip-group', isClipGroupSource: true),
      ],
      loadClipGroups: () async => [finishedGroup()],
    )));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-resume-draft')), findsNothing);
    expect(find.text('ทำชุดคลิปต่อ'), findsNothing);
  });

  testWidgets('a set with a part still to send stays the draft to continue',
      (tester) async {
    PublishDraft? resumed;
    final source =
        _draft('original', clipGroupId: 'clip-group', isClipGroupSource: true);
    await tester.pumpWidget(_app(_section(
      loadDrafts: () async => [
        source,
        _draft('part-2', age: 1, clipGroupId: 'clip-group'),
        _draft('older', age: 30),
      ],
      loadClipGroups: () async => [finishedGroup(allAccepted: false)],
      onResumeDraft: (draft) async => resumed = draft,
    )));
    await tester.pumpAndSettle();
    expect(find.text('ทำชุดคลิปต่อ'), findsOneWidget);
    expect(find.text('Finished set caption'), findsOneWidget);
    await _tap(tester, 'home-resume-draft');
    expect(resumed, same(source));
  });

  testWidgets('a group without its source resumes a stable local member',
      (tester) async {
    PublishDraft? resumed;
    final first = _draft('part-0', age: 5, clipGroupId: 'clip-group');
    await tester.pumpWidget(_app(_section(
      loadDrafts: () async => [
        _draft('part-2', age: 1, clipGroupId: 'clip-group'),
        first,
      ],
      onResumeDraft: (draft) async => resumed = draft,
    )));
    await tester.pumpAndSettle();
    expect(find.text('ชุดคลิปที่บันทึกไว้'), findsOneWidget);
    await _tap(tester, 'home-resume-draft');
    expect(resumed, same(first));
    expect(resumed!.clipGroupId, 'clip-group');
  });

  testWidgets('group labels and next action are translated into English',
      (tester) async {
    await tester.pumpWidget(_app(
        _section(
          loadDrafts: () async => [
            _draft('original',
                clipGroupId: 'clip-group', isClipGroupSource: true)
          ],
        ),
        locale: const Locale('en')));
    await tester.pumpAndSettle();
    expect(find.text('Continue your clip group'), findsOneWidget);
    expect(find.text('Saved clip group'), findsOneWidget);
    expect(find.text('Next: Review group'), findsOneWidget);
    expect(find.text('ชุดคลิปที่บันทึกไว้'), findsNothing);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('home-resume-draft')),
            matching: find.text('Review group')),
        findsOneWidget);
  });

  testWidgets('group entry fits small screens and enlarged text',
      (tester) async {
    await tester.pumpWidget(_app(
        _section(
          loadDrafts: () async => [
            _draft('long-source-name',
                clipGroupId: 'clip-group', isClipGroupSource: true)
          ],
        ),
        width: 320,
        textScale: 2));
    await tester.pumpAndSettle();
    expect(find.text('ชุดคลิปที่บันทึกไว้'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('counts each supported connected platform once', (tester) async {
    var opened = 0;
    await tester.pumpWidget(_app(_section(
      loadConnections: () async => const [
        SocialConnectionResult(platform: 'TIKTOK', connected: true),
        SocialConnectionResult(platform: 'TIKTOK', connected: true),
        SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: true),
        SocialConnectionResult(platform: 'INSTAGRAM_REELS', connected: false),
        SocialConnectionResult(platform: 'SHOPEE_VIDEO', connected: true),
      ],
      onOpenConnections: () => opened++,
    )));
    await tester.pumpAndSettle();
    expect(find.text('เชื่อมต่อแล้ว 2/4 ช่องทาง'), findsOneWidget);
    expect(find.textContaining('พร้อมโพสต์'), findsNothing);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('home-manage-connections')),
            matching: find.text('จัดการ')),
        findsOneWidget);
    await _tap(tester, 'home-manage-connections');
    expect(opened, 1);
  });

  testWidgets('an account that must be reconnected is not counted or shown',
      (tester) async {
    await tester.pumpWidget(_app(_section(
      loadConnections: () async => [
        const SocialConnectionResult(
            platform: 'TIKTOK', connected: true, reconnectRequired: true),
        SocialConnectionResult.fromJson(const {
          'platform': 'YOUTUBE_SHORTS',
          'connected': true,
        }),
        SocialConnectionResult.fromJson(const {
          'platform': 'INSTAGRAM_REELS',
          'connected': true,
          'reconnectRequired': true,
        }),
      ],
      onOpenConnections: () {},
    )));
    await tester.pumpAndSettle();
    expect(find.text('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);
    final connectionsRow = find
        .ancestor(
            of: find.text('เชื่อมต่อแล้ว 1/4 ช่องทาง'), matching: find.byType(Row))
        .first;
    final logos = find.descendant(
        of: connectionsRow, matching: find.byType(SocialPlatformLogo));
    expect(logos, findsOneWidget);
    expect(
        find.descendant(
            of: connectionsRow,
            matching: find.byWidgetPredicate((widget) =>
                widget is Semantics &&
                widget.properties.label == 'YouTube Shorts')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no connected channel turns the action into Connect',
      (tester) async {
    await tester.pumpWidget(_app(_section(
      loadConnections: () async => const [],
      onOpenConnections: () {},
    )));
    await tester.pumpAndSettle();
    expect(find.text('เชื่อมต่อแล้ว 0/5 ช่องทาง'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('home-manage-connections')),
            matching: find.text('เชื่อม')),
        findsOneWidget);
  });

  testWidgets('shows only the earliest future queued post', (tester) async {
    var calendarOpened = 0;
    await tester.pumpWidget(_app(_section(
      loadScheduledPosts: () async => [
        _post('later', 120),
        _post('past', -30),
        _post('published', 1, status: 'PUBLISHED'),
        _post('failed', 2, status: 'FAILED'),
        _post('no-time', 3, scheduled: false),
        _post('now', 0),
        _post('earliest', 30),
      ],
      onOpenCalendar: () => calendarOpened++,
    )));
    await tester.pumpAndSettle();
    expect(find.text('โพสต์ earliest'), findsOneWidget);
    for (final id in [
      'later',
      'past',
      'published',
      'failed',
      'no-time',
      'now'
    ]) {
      expect(find.text('โพสต์ $id'), findsNothing);
    }
    expect(find.text('TikTok · YouTube Shorts'), findsOneWidget);
    await _tap(tester, 'home-open-calendar');
    expect(calendarOpened, 1);
  });

  testWidgets(
      'shows the earliest future post from the bounded upcoming list',
      (tester) async {
    // The upcoming list starts two minutes before server time, earliest
    // first, so it can still hold a post that is already due here.
    await tester.pumpWidget(_app(_section(
      loadScheduledPosts: () async => [
        _post('just-due', -1),
        _post('earliest', 15),
        _post('later', 45),
      ],
    )));
    await tester.pumpAndSettle();
    expect(find.text('โพสต์ earliest'), findsOneWidget);
    expect(find.text('โพสต์ just-due'), findsNothing);
    expect(find.text('โพสต์ later'), findsNothing);
  });

  testWidgets('pending sources never look like empty or zero data',
      (tester) async {
    final drafts = Completer<List<PublishDraft>>();
    final connections = Completer<List<SocialConnectionResult>>();
    final posts = Completer<List<PostSummaryResult>>();
    await tester.pumpWidget(_app(_section(
      hasPosts: false,
      loadDrafts: () => drafts.future,
      loadConnections: () => connections.future,
      loadScheduledPosts: () => posts.future,
    )));
    expect(find.text('เชื่อมต่อแล้ว 0/4 ช่องทาง'), findsNothing);
    expect(find.text('ยังไม่มีโพสต์ตั้งเวลา'), findsNothing);
    expect(find.text('เริ่มโพสต์แรกของคุณ'), findsNothing);
    drafts.complete([]);
    connections.complete([]);
    posts.complete([]);
    await tester.pumpAndSettle();
  });

  testWidgets('a connections error retries without replacing it with zero',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(_section(loadConnections: () async {
      if (++calls == 1) throw StateError('network');
      return const [
        SocialConnectionResult(platform: 'TIKTOK', connected: true)
      ];
    })));
    await tester.pumpAndSettle();
    expect(find.text('ตรวจสอบช่องทางไม่ได้'), findsOneWidget);
    expect(find.text('เชื่อมต่อแล้ว 0/4 ช่องทาง'), findsNothing);
    await _tap(tester, 'home-retry-connections');
    await tester.pumpAndSettle();
    expect(find.text('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);
    expect(calls, 2);
  });

  testWidgets('a draft error does not masquerade as no saved draft',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(_section(
      hasPosts: false,
      loadDrafts: () async {
        if (++calls == 1) throw StateError('storage');
        return [_draft('recovered')];
      },
    )));
    await tester.pumpAndSettle();
    expect(find.text('ตรวจสอบร่างไม่ได้'), findsOneWidget);
    expect(find.text('เริ่มโพสต์แรกของคุณ'), findsNothing);
    await _tap(tester, 'home-retry-drafts');
    await tester.pumpAndSettle();
    expect(find.text('แคปชั่น recovered'), findsOneWidget);
  });

  testWidgets('a schedule error is distinct from an empty queue and retries',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(_section(loadScheduledPosts: () async {
      if (++calls == 1) throw StateError('network');
      return [_post('recovered', 60)];
    })));
    await tester.pumpAndSettle();
    expect(find.text('โหลดโพสต์ที่ตั้งเวลาไว้ไม่สำเร็จ'), findsOneWidget);
    expect(find.text('ยังไม่มีโพสต์ตั้งเวลา'), findsNothing);
    await _tap(tester, 'home-retry-upcoming');
    await tester.pumpAndSettle();
    expect(find.text('โพสต์ recovered'), findsOneWidget);
  });

  // Launch audit 2026-12-08, B13: the next scheduled post opens its details.
  testWidgets('the next scheduled post card opens the post', (tester) async {
    PostSummaryResult? opened;
    var calendarOpens = 0;
    await tester.pumpWidget(_app(_section(
      loadScheduledPosts: () async => [_post('next', 60)],
      onOpenPost: (post) => opened = post,
      onOpenCalendar: () => calendarOpens++,
    )));
    await tester.pumpAndSettle();
    await _tap(tester, 'home-open-calendar');
    await tester.pumpAndSettle();
    expect(calendarOpens, 1);
    expect(opened, isNull, reason: 'the calendar button keeps its own tap');
    await tester.tap(find.text('โพสต์ next'));
    await tester.pumpAndSettle();
    expect(opened?.id, 'next');
  });

  // Launch audit 2026-12-08, B15: Home's one notice stands in for the cards'
  // own errors when PostDee cannot be reached.
  testWidgets('quiet errors hide the server cards but keep the drafts retry',
      (tester) async {
    final results = <HomeLoadSource, Object?>{};
    await tester.pumpWidget(_app(_section(
      quietErrors: true,
      onLoadResult: (source, error) => results[source] = error,
      loadDrafts: () async => throw StateError('storage'),
      loadConnections: () async => throw const SocketException('offline'),
      loadScheduledPosts: () async => throw const SocketException('offline'),
    )));
    await tester.pumpAndSettle();
    expect(find.text('ตรวจสอบช่องทางไม่ได้'), findsNothing);
    expect(find.text('โหลดโพสต์ที่ตั้งเวลาไว้ไม่สำเร็จ'), findsNothing);
    expect(find.byKey(const ValueKey('home-retry-connections')), findsNothing);
    expect(find.byKey(const ValueKey('home-retry-upcoming')), findsNothing);
    expect(find.text('เชื่อมต่อแล้ว 0/4 ช่องทาง'), findsNothing);
    // Saved drafts are read on the phone, so their retry stays.
    expect(find.byKey(const ValueKey('home-retry-drafts')), findsOneWidget);
    expect(results.keys,
        containsAll([HomeLoadSource.connections, HomeLoadSource.scheduledPosts]));
    expect(results[HomeLoadSource.connections], isA<SocketException>());
    expect(tester.takeException(), isNull);
  });

  testWidgets('quiet errors keep a loaded next post without its retry row',
      (tester) async {
    var calls = 0;
    final key = GlobalKey<HomeActivitySectionState>();
    await tester.pumpWidget(_app(_section(
      key: key,
      quietErrors: true,
      loadScheduledPosts: () async {
        if (++calls > 1) throw const SocketException('offline');
        return [_post('kept', 60)];
      },
    )));
    await tester.pumpAndSettle();
    expect(await key.currentState!.refresh(), isFalse);
    await tester.pumpAndSettle();
    expect(find.text('โพสต์ kept'), findsOneWidget);
    expect(find.text('โหลดโพสต์ที่ตั้งเวลาไว้ไม่สำเร็จ'), findsNothing);
  });

  testWidgets('does not load hidden home and refreshes on activation',
      (tester) async {
    var calls = 0;
    Future<List<PublishDraft>> loader() async {
      calls++;
      return <PublishDraft>[];
    }

    await tester
        .pumpWidget(_app(_section(isActive: false, loadDrafts: loader)));
    await tester.pump();
    expect(calls, 0);
    await tester.pumpWidget(_app(_section(loadDrafts: loader)));
    await tester.pumpAndSettle();
    expect(calls, 1);
    await tester
        .pumpWidget(_app(_section(isActive: false, loadDrafts: loader)));
    await tester.pumpWidget(_app(_section(loadDrafts: loader)));
    await tester.pumpAndSettle();
    expect(calls, 2);
  });

  testWidgets(
      'refreshes saved drafts after the composer returns and blocks duplicate taps',
      (tester) async {
    final composer = Completer<void>();
    var draftLoads = 0;
    var created = 0;
    await tester.pumpWidget(_app(_section(
      loadDrafts: () async =>
          ++draftLoads == 1 ? [] : [_draft('saved-in-composer')],
      onCreatePost: () {
        created++;
        return composer.future;
      },
    )));
    await tester.pumpAndSettle();
    await _tap(tester, 'home-create-post');
    await _tap(tester, 'home-create-post');
    expect(created, 1);
    composer.complete();
    await tester.pumpAndSettle();
    expect(find.text('แคปชั่น saved-in-composer'), findsOneWidget);
    expect(draftLoads, 2);
  });

  testWidgets('refreshes on returning to the app', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(_section(loadConnections: () async {
      calls++;
      return [];
    })));
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(calls, 2);
  });

  testWidgets('late data from a former owner cannot overwrite the new owner',
      (tester) async {
    final oldDrafts = Completer<List<PublishDraft>>();
    final oldConnections = Completer<List<SocialConnectionResult>>();
    final oldPosts = Completer<List<PostSummaryResult>>();
    await tester.pumpWidget(_app(_section(
      loadDrafts: () =>
          PostDeeAuthSessionStore.instance.session.stableUserId == 'seller'
              ? oldDrafts.future
              : Future.value([_draft('new-owner', owner: 'buyer')]),
      loadConnections: () =>
          PostDeeAuthSessionStore.instance.session.stableUserId == 'seller'
              ? oldConnections.future
              : Future.value([]),
      loadScheduledPosts: () =>
          PostDeeAuthSessionStore.instance.session.stableUserId == 'seller'
              ? oldPosts.future
              : Future.value([_post('new-owner', 40)]),
    )));
    _signIn('buyer');
    await tester.pumpAndSettle();
    oldDrafts.complete([_draft('old-owner')]);
    oldConnections.complete(
        const [SocialConnectionResult(platform: 'TIKTOK', connected: true)]);
    oldPosts.complete([_post('old-owner', 1)]);
    await tester.pumpAndSettle();
    expect(find.text('แคปชั่น new-owner'), findsOneWidget);
    expect(find.text('โพสต์ new-owner'), findsOneWidget);
    expect(find.text('แคปชั่น old-owner'), findsNothing);
    expect(find.text('โพสต์ old-owner'), findsNothing);
    expect(find.text('เชื่อมต่อแล้ว 0/5 ช่องทาง'), findsOneWidget);
  });

  testWidgets(
      'sign-out clears loaded private content and disables draft action',
      (tester) async {
    await tester.pumpWidget(_app(_section(
      loadDrafts: () async => [_draft('private')],
      loadScheduledPosts: () async => [_post('private', 10)],
    )));
    await tester.pumpAndSettle();
    PostDeeAuthSessionStore.instance.clear();
    await tester.pump();
    expect(find.text('แคปชั่น private'), findsNothing);
    expect(find.text('โพสต์ private'), findsNothing);
    expect(find.byKey(const ValueKey('home-resume-draft')), findsNothing);
  });

  testWidgets(
      'refresh token reloads after changes elsewhere without rebuilding loaders',
      (tester) async {
    var calls = 0;
    Future<List<PublishDraft>> drafts() async => [];
    Future<List<SocialConnectionResult>> connections() async => [];
    Future<List<PostSummaryResult>> posts() async {
      calls++;
      return [_post('version-$calls', 30)];
    }

    HomeActivitySection section(int token) => _section(
          refreshToken: token,
          loadDrafts: drafts,
          loadConnections: connections,
          loadScheduledPosts: posts,
        );
    await tester.pumpWidget(_app(section(0)));
    await tester.pumpAndSettle();
    expect(find.text('โพสต์ version-1'), findsOneWidget);
    await tester.pumpWidget(_app(section(0)));
    await tester.pumpAndSettle();
    expect(calls, 1);
    await tester.pumpWidget(_app(section(1)));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('โพสต์ version-2'), findsOneWidget);
  });

  testWidgets(
      'an old request stays rejected when the same owner signs in again',
      (tester) async {
    final oldDrafts = Completer<List<PublishDraft>>();
    var calls = 0;
    await tester.pumpWidget(_app(_section(loadDrafts: () {
      calls++;
      if (calls == 1) return oldDrafts.future;
      final owner = PostDeeAuthSessionStore.instance.session.stableUserId!;
      return Future.value([_draft('current-$calls', owner: owner)]);
    })));
    _signIn('buyer');
    await tester.pumpAndSettle();
    _signIn('seller');
    await tester.pumpAndSettle();
    oldDrafts.complete([_draft('obsolete')]);
    await tester.pumpAndSettle();
    expect(find.text('แคปชั่น current-3'), findsOneWidget);
    expect(find.text('แคปชั่น obsolete'), findsNothing);
  });

  testWidgets('a refresh token shares an in-flight refresh for this owner',
      (tester) async {
    final oldPosts = Completer<List<PostSummaryResult>>();
    var calls = 0;
    Future<List<PublishDraft>> drafts() async => [];
    Future<List<SocialConnectionResult>> connections() async => [];
    Future<List<PostSummaryResult>> posts() {
      return ++calls == 1
          ? oldPosts.future
          : Future.value([_post('current', 50)]);
    }

    HomeActivitySection section(int token) => _section(
          refreshToken: token,
          loadDrafts: drafts,
          loadConnections: connections,
          loadScheduledPosts: posts,
        );
    await tester.pumpWidget(_app(section(0)));
    await tester.pump();
    await tester.pumpWidget(_app(section(1)));
    await tester.pumpAndSettle();
    expect(calls, 1);
    oldPosts.complete([_post('original-request', 5)]);
    await tester.pumpAndSettle();
    expect(find.text('โพสต์ original-request'), findsOneWidget);
    expect(find.text('โพสต์ current'), findsNothing);
  });

  testWidgets(
      'initial unknown work uses skeletons and a usable new-post action',
      (tester) async {
    final drafts = Completer<List<PublishDraft>>();
    final connections = Completer<List<SocialConnectionResult>>();
    final posts = Completer<List<PostSummaryResult>>();
    await tester.pumpWidget(_app(_section(
      loadDrafts: () => drafts.future,
      loadConnections: () => connections.future,
      loadScheduledPosts: () => posts.future,
    )));
    expect(find.byType(PostDeeSkeleton), findsWidgets);
    expect(find.byKey(const ValueKey('home-create-post')), findsOneWidget);
    drafts.complete([]);
    connections.complete([]);
    posts.complete([]);
    await tester.pumpAndSettle();
    expect(find.byType(PostDeeSkeleton), findsNothing);
  });

  testWidgets(
      'public refresh waits for all sources and coalesces simultaneous calls',
      (tester) async {
    final key = GlobalKey<HomeActivitySectionState>();
    final drafts = Completer<List<PublishDraft>>();
    final connections = Completer<List<SocialConnectionResult>>();
    final posts = Completer<List<PostSummaryResult>>();
    var draftLoads = 0;
    var connectionLoads = 0;
    var postLoads = 0;
    await tester.pumpWidget(_app(_section(
      key: key,
      loadDrafts: () {
        draftLoads++;
        return drafts.future;
      },
      loadConnections: () {
        connectionLoads++;
        return connections.future;
      },
      loadScheduledPosts: () {
        postLoads++;
        return posts.future;
      },
    )));
    final first = key.currentState!.refresh();
    final second = key.currentState!.refresh();
    expect(identical(first, second), isTrue);
    bool? result;
    unawaited(first.then((value) => result = value));
    drafts.complete([]);
    connections.complete([]);
    await tester.pump();
    expect(result, isNull);
    posts.complete([]);
    await tester.pumpAndSettle();
    expect(result, isTrue);
    expect([draftLoads, connectionLoads, postLoads], [1, 1, 1]);
  });

  testWidgets(
      'refresh preserves loaded cards and confirmed counts while pending',
      (tester) async {
    final key = GlobalKey<HomeActivitySectionState>();
    final drafts = Completer<List<PublishDraft>>();
    final connections = Completer<List<SocialConnectionResult>>();
    final posts = Completer<List<PostSummaryResult>>();
    var draftLoads = 0;
    var connectionLoads = 0;
    var postLoads = 0;
    await tester.pumpWidget(_app(_section(
      key: key,
      loadDrafts: () =>
          ++draftLoads == 1 ? Future.value([_draft('kept')]) : drafts.future,
      loadConnections: () => ++connectionLoads == 1
          ? Future.value(const [
              SocialConnectionResult(platform: 'TIKTOK', connected: true)
            ])
          : connections.future,
      loadScheduledPosts: () =>
          ++postLoads == 1 ? Future.value([_post('kept', 30)]) : posts.future,
    )));
    await tester.pumpAndSettle();
    final refresh = key.currentState!.refresh();
    await tester.pump();
    expect(find.text('แคปชั่น kept'), findsOneWidget);
    expect(find.text('โพสต์ kept'), findsOneWidget);
    expect(find.text('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);
    expect(find.byType(PostDeeSkeleton), findsNothing);
    drafts.complete([]);
    connections.complete([]);
    posts.complete([]);
    await tester.pumpAndSettle();
    expect(await refresh, isTrue);
  });

  testWidgets(
      'refresh returns false on any source error and retains known content',
      (tester) async {
    final key = GlobalKey<HomeActivitySectionState>();
    var calls = 0;
    await tester.pumpWidget(_app(_section(
      key: key,
      loadDrafts: () async => [_draft('kept')],
      loadConnections: () async {
        if (++calls > 1) throw StateError('network');
        return const [
          SocialConnectionResult(platform: 'TIKTOK', connected: true)
        ];
      },
    )));
    await tester.pumpAndSettle();
    final refresh = key.currentState!.refresh();
    await tester.pumpAndSettle();
    expect(await refresh, isFalse);
    expect(find.text('แคปชั่น kept'), findsOneWidget);
    expect(find.text('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);
    expect(find.text('ตรวจสอบช่องทางไม่ได้'), findsOneWidget);
  });

  testWidgets(
      'owner changes start an independent refresh and invalidate the old completion',
      (tester) async {
    final key = GlobalKey<HomeActivitySectionState>();
    final oldDrafts = Completer<List<PublishDraft>>();
    var calls = 0;
    await tester.pumpWidget(_app(_section(
        key: key,
        loadDrafts: () {
          calls++;
          return calls == 1
              ? oldDrafts.future
              : Future.value([_draft('buyer', owner: 'buyer')]);
        })));
    final oldRefresh = key.currentState!.refresh();
    _signIn('buyer');
    final newRefresh = key.currentState!.refresh();
    expect(identical(oldRefresh, newRefresh), isFalse);
    await tester.pumpAndSettle();
    expect(await newRefresh, isTrue);
    oldDrafts.complete([_draft('seller')]);
    await tester.pumpAndSettle();
    expect(await oldRefresh, isFalse);
    expect(find.text('แคปชั่น buyer'), findsOneWidget);
    expect(find.text('แคปชั่น seller'), findsNothing);
  });

  testWidgets(
      'all failed sources complete refresh with false and individual retry states',
      (tester) async {
    final key = GlobalKey<HomeActivitySectionState>();
    await tester.pumpWidget(_app(_section(
      key: key,
      loadDrafts: () async => throw StateError('storage'),
      loadConnections: () async => throw StateError('connections'),
      loadScheduledPosts: () async => throw StateError('scheduled'),
    )));
    final completion = key.currentState!.refresh();
    await tester.pumpAndSettle();
    expect(await completion, isFalse);
    expect(find.byKey(const ValueKey('home-retry-drafts')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('home-retry-connections')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-retry-upcoming')), findsOneWidget);
    expect(find.text('เชื่อมต่อแล้ว 0/4 ช่องทาง'), findsNothing);
    expect(find.byType(PostDeeSkeleton), findsNothing);
  });

  testWidgets('known empty sources remain confirmed content during a refresh',
      (tester) async {
    final key = GlobalKey<HomeActivitySectionState>();
    final drafts = Completer<List<PublishDraft>>();
    final connections = Completer<List<SocialConnectionResult>>();
    final posts = Completer<List<PostSummaryResult>>();
    var draftLoads = 0;
    var connectionLoads = 0;
    var postLoads = 0;
    await tester.pumpWidget(_app(_section(
      key: key,
      hasPosts: false,
      loadDrafts: () => ++draftLoads == 1 ? Future.value([]) : drafts.future,
      loadConnections: () =>
          ++connectionLoads == 1 ? Future.value([]) : connections.future,
      loadScheduledPosts: () =>
          ++postLoads == 1 ? Future.value([]) : posts.future,
    )));
    await tester.pumpAndSettle();
    final completion = key.currentState!.refresh();
    await tester.pump();
    expect(find.text('เริ่มโพสต์แรกของคุณ'), findsOneWidget);
    expect(find.text('เชื่อมต่อแล้ว 0/5 ช่องทาง'), findsOneWidget);
    expect(find.byType(PostDeeSkeleton), findsNothing);
    expect(find.text('โพสต์ถัดไป'), findsNothing);
    drafts.complete([]);
    connections.complete([]);
    posts.complete([]);
    await tester.pumpAndSettle();
    expect(await completion, isTrue);
  });

  testWidgets(
      'signed-out home does not start a refresh or keep loading skeletons',
      (tester) async {
    PostDeeAuthSessionStore.instance.clear();
    final key = GlobalKey<HomeActivitySectionState>();
    var calls = 0;
    await tester.pumpWidget(_app(_section(
      key: key,
      loadDrafts: () async {
        calls++;
        return [];
      },
    )));
    await tester.pumpAndSettle();
    expect(await key.currentState!.refresh(), isFalse);
    expect(calls, 0);
    expect(find.byType(PostDeeSkeleton), findsNothing);
    expect(find.byType(HomeDraftThumbnail), findsNothing);
  });

  for (final entry in <({String name, PublishDraft draft, String step})>[
    (
      name: 'blank caption',
      draft: _draft('blank', caption: ''),
      step: 'แคปชั่น'
    ),
    (
      name: 'caption review',
      draft: _draft('review', needsReview: true),
      step: 'แคปชั่น'
    ),
    (
      name: 'no channels',
      draft: _draft('channels', platforms: {}),
      step: 'ช่องทาง'
    ),
    // Create post asks for the channels first, so they come before the
    // caption.
    (
      name: 'no channels and a blank caption',
      draft: _draft('channels-blank', caption: '', platforms: {}),
      step: 'ช่องทาง'
    ),
    (
      name: 'no channels and a caption to review',
      draft: _draft('channels-review', needsReview: true, platforms: {}),
      step: 'ช่องทาง'
    ),
    (name: 'ready for review', draft: _draft('review-ready'), step: 'ตรวจทาน'),
  ]) {
    testWidgets('next action is derived from ${entry.name}', (tester) async {
      await tester
          .pumpWidget(_app(_section(loadDrafts: () async => [entry.draft])));
      await tester.pumpAndSettle();
      expect(find.text('ถัดไป: ${entry.step}'), findsOneWidget);
      final thumbnail =
          tester.widget<HomeDraftThumbnail>(find.byType(HomeDraftThumbnail));
      expect(thumbnail.videoPath, entry.draft.videoPath);
      expect(thumbnail.coverPath, isNull);
    });
  }

  testWidgets('draft frame sits beside its text and buttons share the bottom row',
      (tester) async {
    await tester.pumpWidget(
        _app(_section(loadDrafts: () async => [_draft('cover-layout')])));
    await tester.pumpAndSettle();
    final preview = tester.getRect(find.byType(HomeDraftThumbnail));
    final caption = tester.getRect(find.text('แคปชั่น cover-layout'));
    final primary =
        tester.getRect(find.byKey(const ValueKey('home-resume-draft')));
    final secondary =
        tester.getRect(find.byKey(const ValueKey('home-create-post')));
    // A 9:16 frame of the clip, not a wide band across the card.
    expect(preview.size, const Size(64, 114));
    expect(preview.right, lessThanOrEqualTo(caption.left));
    expect(preview.bottom, lessThanOrEqualTo(primary.top));
    expect(primary.top, secondary.top);
    expect(primary.right, lessThanOrEqualTo(secondary.left));
  });

  testWidgets('readable real saved cover is handed to the thumbnail',
      (tester) async {
    final directory = await tester
        .runAsync(() => Directory.systemTemp.createTemp('home-cover-test-'));
    final file = File('${directory!.path}${Platform.pathSeparator}cover.png');
    final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/Zb8AAAAASUVORK5CYII=');
    await tester.runAsync(() => file.writeAsBytes(bytes));
    try {
      final key = GlobalKey<HomeActivitySectionState>();
      await tester.pumpWidget(_app(_section(
          key: key,
          loadDrafts: () async => [
                _draft(
                  'real-cover',
                  cover: PublishDraftCover(
                      imagePath: file.path,
                      sizeBytes: bytes.length,
                      design: const CoverDesign(),
                      sourceKind: CoverSourceKind.videoFrame),
                )
              ])));
      // File.open/close completes outside Flutter's fake clock. Let each real
      // IO completion arrive, then flush the widget's queued continuations.
      for (var attempt = 0;
          attempt < 20 && find.byType(HomeDraftThumbnail).evaluate().isEmpty;
          attempt++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      final thumbnail =
          tester.widget<HomeDraftThumbnail>(find.byType(HomeDraftThumbnail));
      expect(thumbnail.coverPath, file.path);
      expect(thumbnail.videoPath, '/drafts/real-cover.mp4');
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() => directory.delete(recursive: true));
    }
  });

  testWidgets('a failed draft lookup still allows creating a fresh post',
      (tester) async {
    var created = 0;
    await tester.pumpWidget(_app(_section(
      loadDrafts: () async => throw StateError('storage unavailable'),
      onCreatePost: () async => created++,
    )));
    await tester.pumpAndSettle();
    await _tap(tester, 'home-create-post');
    expect(created, 1);
  });

  testWidgets('confirmed empty schedules do not add an unnecessary card',
      (tester) async {
    await tester.pumpWidget(_app(_section()));
    await tester.pumpAndSettle();
    expect(find.text('โพสต์ถัดไป'), findsNothing);
    expect(find.byKey(const ValueKey('home-open-calendar')), findsNothing);
  });

  testWidgets('narrow screens and larger text do not overflow', (tester) async {
    await tester.pumpWidget(_app(
        _section(
          loadDrafts: () async => [_draft('a-very-long-name-that-must-wrap')],
          loadScheduledPosts: () async =>
              [_post('a-very-long-name-that-must-wrap', 30)],
        ),
        width: 320,
        textScale: 2));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final locale in const [Locale('th'), Locale('en')]) {
    for (final later in [false, true]) {
      testWidgets(
          '${locale.languageCode} ${later ? 'later' : 'today'} upcoming post uses the shared date format',
          (tester) async {
        final post = _post('next', later ? 3 * 24 * 60 : 5);
        await tester.pumpWidget(_app(
            _section(loadScheduledPosts: () async => [post]),
            locale: locale));
        await tester.pumpAndSettle();
        final thai = locale.languageCode == 'th';
        final local = post.scheduledAt!.toLocal();
        final today = _now.toLocal();
        String two(int value) => value.toString().padLeft(2, '0');
        final time = '${two(local.hour)}:${two(local.minute)}';
        final months =
            thai ? postDeeThaiMonthsShort : postDeeEnglishMonthsShort;
        final isToday = local.day == today.day;
        // Same year as now, so the year is left out.
        expect(
            find.text(isToday
                ? '${thai ? 'วันนี้' : 'Today'} · $time'
                : '${local.day} ${months[local.month - 1]} · $time'),
            findsOneWidget);
        expect(find.textContaining('/2026'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
