import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/captions/caption_ai_target_memory_store.dart';
import 'package:postdee_mobile/features/captions/caption_writing_style_store.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/platform_caption_fields.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/caption_test_navigation.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

const _tiktok = SocialPlatform.tiktok;
const _youtube = SocialPlatform.youtubeShorts;
const _instagram = SocialPlatform.instagramReels;

class _MemoryStore implements CaptionAiTargetMemoryStore {
  _MemoryStore([Map<SocialPlatform, bool> initial = const {}])
      : answers = {...initial};

  final Map<SocialPlatform, bool> answers;
  final owners = <String>[];

  @override
  Future<Map<SocialPlatform, bool>> load(String ownerUserId) async {
    owners.add(ownerUserId);
    return Map.of(answers);
  }

  @override
  Future<void> remember(
      String ownerUserId, Map<SocialPlatform, bool> choices) async {
    owners.add(ownerUserId);
    answers.addAll(choices);
  }
}

class _BrokenStore implements CaptionAiTargetMemoryStore {
  @override
  Future<Map<SocialPlatform, bool>> load(String ownerUserId) =>
      Future.error(StateError('preferences unavailable'));

  @override
  Future<void> remember(String ownerUserId, Map<SocialPlatform, bool> choices) =>
      Future.error(StateError('preferences unavailable'));
}

Finder _key(String key) => find.byKey(ValueKey(key));
Finder _target(SocialPlatform platform) =>
    _key('ai-caption-target-${platform.apiValue}');
bool _ticked(WidgetTester tester, SocialPlatform platform) =>
    tester.widget<FilterChip>(_target(platform)).selected;

RealClipCaptionResult _result(List<String> platforms) =>
    RealClipCaptionResult.fromJson({
      'caption': 'ข้อความกลางจาก AI',
      'captionOptions': <String>[],
      'hooks': <String>[],
      'hashtags': <String>[],
      'seoKeywords': <String>[],
      'searchTitle': 'รีวิวคลิป',
      'source': <String, Object?>{
        'videoS3Key': 'uploads/owner-a/clip.mp4',
        'mode': 'AUDIO_ONLY',
        'selectedFrameCount': 0,
      },
      'quota': <String, Object?>{
        'limit': 50,
        'usedThisMonth': 1,
        'remainingThisMonth': 49,
      },
      'platformCaptions': <String, Object?>{
        for (final platform in platforms)
          platform: <String, Object?>{
            'caption': 'AI สำหรับ $platform',
            'hashtags': <String>['#รีวิว'],
          },
      },
    });

class _Fixture {
  _Fixture({this.connections = _connections}) {
    file = File('${Directory.systemTemp.path}/postdee-ai-targets-'
        '${DateTime.now().microsecondsSinceEpoch}.mp4')
      ..writeAsBytesSync(List.filled(512, 1));
    addTearDown(() {
      if (file.existsSync()) file.deleteSync();
    });
  }

  late final File file;
  final List<SocialConnectionResult> connections;
  final requests = <GenerateRealClipCaptionRequest>[];

  Widget app() => MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: UploaderScreen(
            draftStore: TestPublishDraftStore(ownerUserId: 'owner-a'),
            initialVideoPath: file.path,
            initialVideoName: 'clip.mp4',
            initialVideoSizeBytes: 512,
            initialVideoWidth: 1080,
            initialVideoHeight: 1920,
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: () async => connections,
            loadCaptionQuota: () async => const CaptionQuotaResult(
              plan: 'STARTER',
              quota: RealClipCaptionQuota(
                  limit: 50, usedThisMonth: 0, remainingThisMonth: 50),
            ),
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'owner-a',
              plan: 'STARTER',
              status: 'ACTIVE',
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: false,
            ),
            createUpload: (request) async => UploadResult(
                id: 'upload',
                videoS3Key: 'uploads/owner-a/${request.fileName}',
                storageProvider: 's3'),
            uploadVideoFile: (_, __) async {},
            generateRealClipCaption: (request) async {
              requests.add(request);
              return _result(request.platforms);
            },
            captionWritingStyleStore:
                const SharedPreferencesCaptionWritingStyleStore(),
          ),
        ),
      );
}

const _connections = [
  SocialConnectionResult(platform: 'TIKTOK', connected: true),
  SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: true),
  SocialConnectionResult(platform: 'INSTAGRAM_REELS', connected: true),
];

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Chooses [channels] on the channels step, then opens "choose channels for
/// AI" from the caption step with separate captions on.
Future<void> _openTargets(
    WidgetTester tester, _Fixture fixture, List<SocialPlatform> channels) async {
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(fixture.app());
  await tester.pumpAndSettle();
  await goToUploaderStep(tester, 2);
  for (final platform in channels) {
    final channel = _key('uploader-platform-${platform.apiValue}');
    await tester.scrollUntilVisible(channel, 180,
        scrollable: uploaderMainScroll);
    await _tap(tester, channel);
  }
  await goToUploaderStep(tester, 1);
  final mode = _key('uploader-platform-captions-toggle');
  await revealCaptionControl(tester, mode);
  await tester.tap(mode);
  await tester.pumpAndSettle();
  final generate = _key('uploader-ai-generate-button');
  await revealCaptionControl(tester, generate);
  await tester.tap(generate);
  await tester.pumpAndSettle();
  expect(_key('uploader-ai-target-sheet'), findsOneWidget);
}

Widget _targets({
  required Set<SocialPlatform> selected,
  required ValueChanged<Set<SocialPlatform>> onChanged,
  required List<SocialPlatform> platforms,
}) =>
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: PlatformCaptionAiTargets(
            platforms: platforms,
            showBulkActions: true,
            selectedPlatforms: selected,
            onChanged: onChanged,
          ),
        ),
      ),
    );

void main() {
  group('the remembered choice on the phone', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('starts empty, then keeps each channel\'s last answer per account',
        () async {
      const store = SharedPreferencesCaptionAiTargetMemoryStore();
      expect(await store.load('owner-a'), isEmpty);

      await store.remember('owner-a', {_tiktok: true, _youtube: false});
      // A later post without YouTube keeps YouTube's older answer.
      await store.remember('owner-a', {_tiktok: false, _instagram: true});

      expect(await store.load('owner-a'),
          {_tiktok: false, _youtube: false, _instagram: true});
      expect(await store.load('owner-b'), isEmpty);
      expect(await store.load(''), isEmpty);
    });

    test('a damaged value reads as never chosen', () async {
      SharedPreferences.setMockInitialValues({
        'postdee.caption_ai_targets.v1.owner-a': 'not json',
        'postdee.caption_ai_targets.v1.owner-b':
            '{"TIKTOK": "yes", "YOUTUBE_SHORTS": true, "MYSPACE": true}',
      });
      const store = SharedPreferencesCaptionAiTargetMemoryStore();
      expect(await store.load('owner-a'), isEmpty);
      expect(await store.load('owner-b'), {_youtube: true});
    });

    test('deleting the account forgets only that account', () async {
      const store = SharedPreferencesCaptionAiTargetMemoryStore();
      await store.remember('owner-a', {_tiktok: true});
      await store.remember('owner-b', {_youtube: true});
      await store.clearForDeletedAccount('owner-a');
      expect(await store.load('owner-a'), isEmpty);
      expect(await store.load('owner-b'), {_youtube: true});
    });
  });

  group('which channels are ticked when the sheet opens', () {
    test('a remembered answer wins; others keep the post\'s choice', () {
      expect(
          preselectAiCaptionTargets(
              offered: const [_tiktok, _youtube, _instagram],
              remembered: const {_tiktok: false, _youtube: true},
              current: const {_tiktok, _instagram}),
          {_youtube, _instagram});
      expect(
          preselectAiCaptionTargets(
              offered: const [_tiktok, _youtube],
              remembered: const {},
              current: const {}),
          isEmpty);
    });

    test('a post with one channel always has it ticked', () {
      expect(
          preselectAiCaptionTargets(
              offered: const [_youtube],
              remembered: const {_youtube: false},
              current: const {}),
          {_youtube});
    });
  });

  group('the channel chips', () {
    testWidgets('show only the offered channels, with select and clear all',
        (tester) async {
      var selected = <SocialPlatform>{};
      await tester.pumpWidget(StatefulBuilder(
          builder: (context, setState) => _targets(
              platforms: const [_youtube, _tiktok],
              selected: selected,
              onChanged: (value) => setState(() => selected = value))));

      expect(_target(_tiktok), findsOneWidget);
      expect(_target(_youtube), findsOneWidget);
      expect(_target(_instagram), findsNothing);
      expect(_target(SocialPlatform.facebookReels), findsNothing);
      expect(_target(SocialPlatform.threads), findsNothing);
      expect(
          tester
              .widget<TextButton>(_key('ai-caption-target-clear-all'))
              .onPressed,
          isNull);

      await tester.tap(_key('ai-caption-target-select-all'));
      await tester.pump();
      expect(selected, {_tiktok, _youtube});
      expect(
          tester
              .widget<TextButton>(_key('ai-caption-target-select-all'))
              .onPressed,
          isNull);

      await tester.tap(_key('ai-caption-target-clear-all'));
      await tester.pump();
      expect(selected, isEmpty);
    });

    testWidgets('one channel needs no select all', (tester) async {
      await tester.pumpWidget(_targets(
          platforms: const [_tiktok], selected: const {}, onChanged: (_) {}));
      expect(_target(_tiktok), findsOneWidget);
      expect(_key('ai-caption-target-select-all'), findsNothing);
      expect(_key('ai-caption-target-clear-all'), findsNothing);
    });

    for (final (locale, selectAll, clearAll) in const [
      ('th', 'เลือกทั้งหมด', 'ล้างทั้งหมด'),
      ('en', 'Select all', 'Clear all'),
      ('vi', 'Chọn tất cả', 'Bỏ chọn tất cả'),
      ('tl', 'Piliin lahat', 'I-clear lahat'),
      ('ja', 'すべて選択', 'すべて解除'),
      ('es', 'Seleccionar todo', 'Quitar todo'),
      ('pt', 'Selecionar tudo', 'Limpar tudo'),
    ]) {
      testWidgets('select and clear all read in $locale', (tester) async {
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          locale: Locale(locale),
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: PlatformCaptionAiTargets(
              platforms: const [_tiktok, _youtube],
              showBulkActions: true,
              selectedPlatforms: const {_tiktok},
              onChanged: (_) {},
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(
            find.descendant(
                of: _key('ai-caption-target-select-all'),
                matching: find.text(selectAll)),
            findsOneWidget);
        expect(
            find.descendant(
                of: _key('ai-caption-target-clear-all'),
                matching: find.text(clearAll)),
            findsOneWidget);
      });
    }
  });

  group('choose channels for AI in create post', () {
    late CaptionAiTargetMemoryStore? previousStore;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AppTheme.applyThemeMode(ThemeMode.light);
      previousStore = debugCaptionAiTargetMemoryStoreOverride;
      addTearDown(
          () => debugCaptionAiTargetMemoryStoreOverride = previousStore);
      final sessions = PostDeeAuthSessionStore.instance;
      final previous = sessions.session;
      addTearDown(() =>
          previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
      sessions.signIn(
          AuthSession.authenticated(userId: 'owner-a', idToken: 'token-a'));
    });

    testWidgets('offers only the post\'s channels and remembers the choice',
        (tester) async {
      final memory = _MemoryStore();
      debugCaptionAiTargetMemoryStoreOverride = memory;
      final fixture = _Fixture();
      await _openTargets(tester, fixture, const [_tiktok, _youtube]);

      expect(_target(_tiktok), findsOneWidget);
      expect(_target(_youtube), findsOneWidget);
      expect(_target(_instagram), findsNothing);
      expect(_target(SocialPlatform.facebookReels), findsNothing);
      expect(_target(SocialPlatform.threads), findsNothing);
      expect(_ticked(tester, _tiktok), isFalse);
      expect(_ticked(tester, _youtube), isFalse);

      await _tap(tester, _key('ai-caption-target-select-all'));
      expect(_ticked(tester, _tiktok), isTrue);
      expect(_ticked(tester, _youtube), isTrue);

      await confirmCaptionTargets(tester);
      expect(fixture.requests.single.platforms,
          ['TIKTOK', 'YOUTUBE_SHORTS']);
      expect(memory.answers, {_tiktok: true, _youtube: true});
      expect(memory.owners.toSet(), {'owner-a'});
    });

    testWidgets('ticks what the seller chose last time', (tester) async {
      final memory = _MemoryStore({_tiktok: false, _youtube: true});
      debugCaptionAiTargetMemoryStoreOverride = memory;
      final fixture = _Fixture();
      await _openTargets(tester, fixture, const [_tiktok, _youtube, _instagram]);

      expect(_ticked(tester, _tiktok), isFalse);
      expect(_ticked(tester, _youtube), isTrue);
      // Never answered before: left as the post had it.
      expect(_ticked(tester, _instagram), isFalse);

      await _tap(tester, _target(_instagram));
      await confirmCaptionTargets(tester);
      expect(fixture.requests.single.platforms,
          ['YOUTUBE_SHORTS', 'INSTAGRAM_REELS']);
      expect(memory.answers,
          {_tiktok: false, _youtube: true, _instagram: true});
    });

    testWidgets(
        'AI writes once per brand and each Instagram kind gets that '
        'caption (2026-12-17)', (tester) async {
      debugCaptionAiTargetMemoryStoreOverride = _MemoryStore();
      final fixture = _Fixture(connections: const [
        SocialConnectionResult(platform: 'TIKTOK', connected: true),
        SocialConnectionResult(platform: 'INSTAGRAM_REELS', connected: true),
        SocialConnectionResult(
            platform: 'INSTAGRAM_PERSONAL',
            connected: true,
            deliveryMode: reminderDeliveryMode,
            accountKind: ReminderAccountKind.personal),
      ]);
      await _openTargets(tester, fixture,
          const [_tiktok, _instagram, SocialPlatform.instagramPersonal]);

      // Each kind is its own target, named by its kind.
      expect(_target(SocialPlatform.instagramPersonal), findsOneWidget);
      expect(
          find.descendant(
              of: _target(SocialPlatform.instagramPersonal),
              matching: find.text('Instagram ส่วนตัว')),
          findsOneWidget);
      await _tap(tester, _key('ai-caption-target-select-all'));
      await confirmCaptionTargets(tester);
      // The request names each brand once.
      expect(fixture.requests.single.platforms,
          ['TIKTOK', 'INSTAGRAM_REELS']);

      await _tap(tester, _key('uploader-platform-ai-apply'));
      for (final platform in const [
        'INSTAGRAM_REELS',
        'INSTAGRAM_PERSONAL',
      ]) {
        final field = _key('uploader-caption-$platform');
        await revealCaptionControl(tester, field);
        expect(tester.widget<TextField>(field).controller!.text,
            'AI สำหรับ INSTAGRAM_REELS\n\n#รีวิว',
            reason: platform);
      }
    });

    testWidgets('a broken memory still opens the sheet', (tester) async {
      debugCaptionAiTargetMemoryStoreOverride = _BrokenStore();
      final fixture = _Fixture();
      await _openTargets(tester, fixture, const [_tiktok, _youtube]);

      expect(_ticked(tester, _tiktok), isFalse);
      await _tap(tester, _key('ai-caption-target-select-all'));
      await confirmCaptionTargets(tester);
      expect(fixture.requests.single.platforms,
          ['TIKTOK', 'YOUTUBE_SHORTS']);
    });
  });
}
