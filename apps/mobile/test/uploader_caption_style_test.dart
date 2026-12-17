import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/models/caption_writing_style.dart';
import 'package:postdee_mobile/core/monitoring/postdee_analytics.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/captions/caption_writing_style_store.dart';
import 'package:postdee_mobile/features/shared/postdee_card.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/channel_ready_test_actions.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'support/caption_test_navigation.dart';
import 'support/line_break_expectations.dart';

const _styleButton = ValueKey('uploader-ai-style-button');
const _styleSheet = ValueKey('uploader-ai-style-sheet');
const _rememberSwitch = ValueKey('uploader-ai-style-remember');
const _captionField = ValueKey('uploader-caption-field');
const _generateButton = ValueKey('uploader-ai-generate-button');
int _videoSerial = 0;

File _video() {
  final file = File('${Directory.systemTemp.path}${Platform.pathSeparator}'
      'postdee-caption-style-${_videoSerial++}.mp4')
    ..writeAsBytesSync(List<int>.filled(512, 1));
  addTearDown(() {
    if (file.existsSync()) file.deleteSync();
  });
  return file;
}

class _StyleStore implements CaptionWritingStyleStore {
  // The first slot (account set 1, caption language auto) per owner.
  final profiles = <String, CaptionWritingStyleProfile>{};
  // Every other slot.
  final slotProfiles = <(String, CaptionStyleSlot), CaptionWritingStyleProfile>{};
  final loads = <String>[];
  final loadedSlots = <CaptionStyleSlot>[];
  final saves = <({
    String owner,
    CaptionWritingStyleProfile profile,
    CaptionStyleSlot slot,
  })>[];
  Future<CaptionWritingStyleProfile> Function(String)? onLoad;
  Future<void> Function(String, CaptionWritingStyleProfile)? onSave;

  CaptionWritingStyleProfile? _stored(String owner, CaptionStyleSlot slot) =>
      slot == CaptionStyleSlot.initial
          ? profiles[owner]
          : slotProfiles[(owner, slot)];

  @override
  Future<CaptionWritingStyleProfile> load(String ownerUserId,
      {CaptionStyleSlot slot = CaptionStyleSlot.initial}) async {
    loads.add(ownerUserId);
    loadedSlots.add(slot);
    return onLoad?.call(ownerUserId) ??
        _stored(ownerUserId, slot) ??
        const CaptionWritingStyleProfile();
  }

  @override
  Future<void> save(String ownerUserId, CaptionWritingStyleProfile profile,
      {CaptionStyleSlot slot = CaptionStyleSlot.initial}) async {
    await onSave?.call(ownerUserId, profile);
    saves.add((owner: ownerUserId, profile: profile, slot: slot));
    if (slot == CaptionStyleSlot.initial) {
      profiles[ownerUserId] = profile;
    } else {
      slotProfiles[(ownerUserId, slot)] = profile;
    }
  }

  @override
  Future<void> clear(String ownerUserId) async => profiles.remove(ownerUserId);
}

RealClipCaptionResult _aiResult({bool fallback = false}) =>
    RealClipCaptionResult(
      caption: 'ข้อความจาก AI',
      isFallback: fallback,
      captionOptions: const [],
      hooks: const [],
      hashtags: const ['#review'],
      seoKeywords: const [],
      searchTitle: 'คลิป',
      source: const RealClipCaptionSource(
        videoS3Key: 'uploads/owner-a/clip.mp4',
        mode: 'AUDIO_ONLY',
        selectedFrameCount: 0,
      ),
      quota: const RealClipCaptionQuota(
        limit: 50,
        usedThisMonth: 1,
        remainingThisMonth: 49,
      ),
    );

RealClipCaptionResult _platformResult() => RealClipCaptionResult(
      caption: 'ข้อความจาก AI',
      captionOptions: const [],
      hooks: const [],
      hashtags: const [],
      seoKeywords: const [],
      searchTitle: 'คลิป',
      source: const RealClipCaptionSource(
        videoS3Key: 'uploads/owner-a/clip.mp4',
        mode: 'AUDIO_ONLY',
        selectedFrameCount: 0,
      ),
      quota: const RealClipCaptionQuota(
        limit: 50,
        usedThisMonth: 1,
        remainingThisMonth: 49,
      ),
      platformCaptions: {
        for (final platform in const [
          'TIKTOK',
          'YOUTUBE_SHORTS',
          'INSTAGRAM_REELS',
          'FACEBOOK_REELS'
        ])
          platform: CaptionResult(
              caption: 'AI สำหรับ $platform', hashtags: const ['#รีวิว']),
      },
    );

class _Fixture {
  final store = _StyleStore();
  final draftStore = TestPublishDraftStore(ownerUserId: 'owner-a');
  final video = _video();
  final requests = <GenerateRealClipCaptionRequest>[];
  File? replacement;
  bool fallback = false;
  RealClipCaptionResult? generatedResult;
  ApiException? generationError;
  Completer<RealClipCaptionResult>? resultGate;
  int uploads = 0;
  int cancels = 0;
  double textScale = 1;
  List<SocialConnectionResult> connections = const [];

  /// The account details of a TikTok that can post directly
  /// ([_directTikTok]); null for every other test.
  TikTokPublishingOptionsResult? tikTokOptions;
  // Per-channel captions need the AI credit balance; the other tests keep
  // the unloaded balance they were written with.
  bool loadQuota = false;

  Widget app() => MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            // A Direct Post TikTok is checked against its own connection.
            loadSocialPublishingReadiness: tikTokOptions == null
                ? connectedPublishingReadinessForTests
                : () async => [
                      for (final connection in connections)
                        SocialPublishingConnectionReadiness(
                            platform: connection.platform,
                            state: SocialPublishingState.connected,
                            connectionId: connection.connectionId,
                            connectionRevision: connection.connectionRevision),
                    ],
            draftStore: draftStore,
            captionWritingStyleStore: store,
            loadCaptionQuota: loadQuota
                ? () async => const CaptionQuotaResult(
                      plan: 'STARTER',
                      quota: RealClipCaptionQuota(
                          limit: 50, usedThisMonth: 0, remainingThisMonth: 50),
                    )
                : null,
            loadSocialConnections: () async => connections,
            loadTikTokPublishingOptions:
                tikTokOptions == null ? null : () async => tikTokOptions!,
            loadTikTokDurationOptions:
                tikTokOptions == null ? null : () async => tikTokOptions!,
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'owner-a',
              plan: 'STARTER',
              status: 'ACTIVE',
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: false,
            ),
            initialVideoPath: video.path,
            initialVideoName: 'clip.mp4',
            initialVideoSizeBytes: video.lengthSync(),
            initialVideoWidth: 1080,
            initialVideoHeight: 1920,
            createUpload: (request) async {
              uploads++;
              return UploadResult(
                id: 'upload-$uploads',
                videoS3Key: 'uploads/owner-a/${request.fileName}',
                storageProvider: 's3',
              );
            },
            uploadVideoFile: (_, __) async {},
            generateRealClipCaption: (request) async {
              requests.add(request);
              if (generationError != null) throw generationError!;
              return resultGate?.future ??
                  generatedResult ??
                  _aiResult(fallback: fallback);
            },
            cancelRealClipCaption: (_,
                {required requestSent,
                required captionTier,
                required expectedCredits}) async {
              cancels++;
              return const CaptionGenerationCancelResult(
                  cancelled: true, chargedCredits: 1);
            },
            pickVideo: () async => PickedVideoFile(
              path: (replacement ?? video).path,
              name: 'replacement.mp4',
              sizeBytes: 512,
              width: 1080,
              height: 1920,
            ),
          ),
        ),
      );
}

Future<void> _pumpUi(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  final waiting = find.byKey(const ValueKey('uploader-ai-waiting-indicator'));
  // A gated AI request has an indeterminate spinner. Advance UI transitions
  // without waiting for a response that this test has deliberately withheld.
  for (var i = 0; i < 8 && waiting.evaluate().isNotEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  if (waiting.evaluate().isEmpty) await tester.pumpAndSettle();
}

Future<void> _show(WidgetTester tester, Finder finder) async {
  await revealCaptionControl(tester, finder);
  await _pumpUi(tester);
}

SocialConnectionResult _connection(String platform) => SocialConnectionResult(
    platform: platform,
    connected: true,
    displayName: 'ร้าน $platform',
    externalAccountId: 'owner-a-$platform');

const _tikTokRevision =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

/// A TikTok that can post directly, so who can view must be answered.
const _directTikTok = SocialConnectionResult(
    platform: 'TIKTOK',
    connected: true,
    directPostEnabled: true,
    connectionId: 'local-TIKTOK',
    connectionRevision: _tikTokRevision,
    displayName: 'ร้าน TIKTOK',
    externalAccountId: 'owner-a-TIKTOK');

const _directTikTokOptions = TikTokPublishingOptionsResult(
    connectionId: 'local-TIKTOK',
    creatorInfoRevision: _tikTokRevision,
    creatorInfo: TikTokCreatorInfo(
        creatorAvatarUrl: '',
        creatorUsername: 'seller',
        creatorNickname: 'ร้าน TIKTOK',
        privacyLevelOptions: [TikTokPrivacyLevel.selfOnly],
        commentDisabled: false,
        duetDisabled: false,
        stitchDisabled: false,
        maxVideoPostDurationSec: 600));

Finder get _review => find.byKey(const ValueKey('uploader-step-review'));

/// Opens the caption step. With [select], that channel is connected (unless
/// the fixture connects others) and chosen on the first step, so caption
/// Next can reach review, where an edited AI caption is remembered.
/// [afterSelect] answers or closes what choosing it opens.
Future<void> _showAiPanel(WidgetTester tester, _Fixture fixture,
    {String? select, Future<void> Function(WidgetTester)? afterSelect}) async {
  if (select != null && fixture.connections.isEmpty) {
    fixture.connections = [_connection(select)];
  }
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(fixture.app());
  await tester.pumpAndSettle();
  if (select != null) await _tap(tester, 'uploader-platform-$select');
  await afterSelect?.call(tester);
  await goToUploaderStep(tester, 1);
}

Future<void> _tap(WidgetTester tester, String key) async {
  final control = find.byKey(ValueKey(key));
  await tester.ensureVisible(control);
  await tester.pumpAndSettle();
  await tester.tap(control);
  await tester.pumpAndSettle();
}

Future<void> _generate(WidgetTester tester) async {
  await generateCaption(tester, settle: false);
  await _pumpUi(tester);
}

Future<void> _editAndNext(WidgetTester tester, String caption) async {
  await _show(tester, find.byKey(_captionField));
  await tester.enterText(find.byKey(_captionField), caption);
  await tester.tap(find.byKey(const ValueKey('uploader-wizard-next')));
  await tester.pumpAndSettle();
}

Future<void> _openStyle(WidgetTester tester) async {
  await _show(tester, find.byKey(_styleButton));
  await tester.tap(find.byKey(_styleButton));
  await tester.pumpAndSettle();
}

Future<void> _openAdvancedStyle(WidgetTester tester, _Fixture fixture) async {
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(fixture.app());
  await tester.pumpAndSettle();
  await goToUploaderStep(tester, 1);
  await _enableAdvancedCaptions(tester);
  await _openStyle(tester);
}

Future<void> _enableAdvancedCaptions(WidgetTester tester) async {
  final mode = find.byKey(const ValueKey('uploader-platform-captions-toggle'));
  await _show(tester, mode);
  await tester.tap(mode);
  await tester.pumpAndSettle();
}

Future<void> _tapStyleAction(WidgetTester tester, Finder action) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await tester.ensureVisible(action);
  await tester.pumpAndSettle();
  await tester.tap(action);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppTheme.applyThemeMode(ThemeMode.light);
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    addTearDown(() {
      previous.isSignedIn ? sessions.signIn(previous) : sessions.clear();
    });
    sessions.signIn(
        AuthSession.authenticated(userId: 'owner-a', idToken: 'token-a'));
  });

  testWidgets(
      'shared captions preview alternatives once and restore original text',
      (tester) async {
    final fixture = _Fixture()
      ..generatedResult = RealClipCaptionResult.fromJson({
        'caption': 'ตัวเลือกหลัก',
        'captionOptions': [
          'ตัวเลือกหลัก',
          'ตัวเลือกที่สอง',
          'ตัวเลือกที่สาม',
          'ไม่ควรแสดง'
        ],
        'hooks': <String>[],
        'hashtags': ['review'],
        'seoKeywords': <String>[],
        'searchTitle': '',
        'source': {
          'videoS3Key': 'uploads/owner-a/clip.mp4',
          'mode': 'AUDIO_ONLY',
          'selectedFrameCount': 0
        },
        'quota': {'limit': 50, 'usedThisMonth': 1, 'remainingThisMonth': 49}
      });
    await _showAiPanel(tester, fixture);
    await _show(tester, find.byKey(_captionField));
    await tester.enterText(find.byKey(_captionField), 'ข้อความร้านเดิม');
    await _generate(tester);
    expect(find.byKey(const ValueKey('uploader-shared-ai-preview')),
        findsOneWidget);
    expect(find.text('ไม่ควรแสดง'), findsNothing);
    final field = find.byKey(_captionField, skipOffstage: false);
    expect(tester.widget<TextField>(field).controller!.text, 'ข้อความร้านเดิม');
    await tester.tap(find.byKey(const ValueKey('uploader-shared-ai-option-1')));
    await tester.tap(find.byKey(const ValueKey('uploader-shared-ai-apply')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(_captionField)).controller!.text,
        'ตัวเลือกที่สอง\n\n#review');
    expect(fixture.requests, hasLength(1));
    final undo = find.byKey(const ValueKey('uploader-shared-ai-undo'));
    await _show(tester, undo);
    await tester.tap(undo);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(_captionField)).controller!.text,
        'ข้อความร้านเดิม');
  });

  testWidgets('dismissing the shared preview preserves existing writing',
      (tester) async {
    final fixture = _Fixture();
    await _showAiPanel(tester, fixture);
    await _show(tester, find.byKey(_captionField));
    await tester.enterText(find.byKey(_captionField), 'ข้อความที่อยากเก็บ');
    await _generate(tester);
    expect(find.byKey(const ValueKey('uploader-shared-ai-preview')),
        findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('uploader-shared-ai-close')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(_captionField)).controller!.text,
        'ข้อความที่อยากเก็บ');
    expect(find.byKey(const ValueKey('uploader-shared-ai-undo')), findsNothing);
  });

  testWidgets('fallback leaves manual or blank shared captions intact',
      (tester) async {
    final fixture = _Fixture()..fallback = true;
    await _showAiPanel(tester, fixture);
    await _generate(tester);
    expect(tester.widget<TextField>(find.byKey(_captionField)).controller!.text,
        isEmpty);
    await _show(tester, find.byKey(_captionField));
    await tester.enterText(find.byKey(_captionField), 'ข้อความร้านที่ตรวจแล้ว');
    await _generate(tester);
    expect(tester.widget<TextField>(find.byKey(_captionField)).controller!.text,
        'ข้อความร้านที่ตรวจแล้ว');
    expect(
        find.byKey(const ValueKey('uploader-shared-ai-preview')), findsNothing);
    expect(find.byKey(const ValueKey('uploader-caption-review-notice')),
        findsNothing);
    expect(find.byKey(const ValueKey('uploader-ai-caption-fallback')),
        findsOneWidget);
  });

  testWidgets('a timeout preserves writing and offers a truthful retry',
      (tester) async {
    final fixture = _Fixture()
      ..generationError = const ApiException('timeout',
          statusCode: 504, code: 'CAPTION_GENERATION_TIMEOUT');
    await _showAiPanel(tester, fixture);
    await _show(tester, find.byKey(_captionField));
    await tester.enterText(find.byKey(_captionField), 'ข้อความที่ร้านเขียนไว้');
    await _generate(tester);
    expect(tester.widget<TextField>(find.byKey(_captionField)).controller!.text,
        'ข้อความที่ร้านเขียนไว้');
    // The server refunds a timed-out request, so the retry says no credits are used.
    expect(find.text(aiCaptionBusyMessage), findsOneWidget);
    expect(
        find.byKey(const ValueKey('uploader-shared-ai-preview')), findsNothing);
  });

  testWidgets('owner changes dismiss a shared preview without applying it',
      (tester) async {
    final fixture = _Fixture();
    await _showAiPanel(tester, fixture);
    await _show(tester, find.byKey(_captionField));
    await tester.enterText(find.byKey(_captionField), 'ข้อความบัญชีแรก');
    await _generate(tester);
    expect(find.byKey(const ValueKey('uploader-shared-ai-preview')),
        findsOneWidget);
    PostDeeAuthSessionStore.instance.signIn(
        AuthSession.authenticated(userId: 'owner-b', idToken: 'token-b'));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('uploader-shared-ai-preview')), findsNothing);
    expect(tester.widget<TextField>(find.byKey(_captionField)).controller!.text,
        isNot(contains('ข้อความจาก AI')));
  });

  testWidgets('text changed behind a shared preview cannot be overwritten',
      (tester) async {
    final fixture = _Fixture();
    await _showAiPanel(tester, fixture);
    await _show(tester, find.byKey(_captionField));
    await tester.enterText(find.byKey(_captionField), 'ข้อความตอนเริ่ม');
    await _generate(tester);
    final field = find.byKey(_captionField, skipOffstage: false);
    tester.widget<TextField>(field).controller!.text =
        'ข้อความใหม่ระหว่างดูตัวอย่าง';
    await tester.tap(find.byKey(const ValueKey('uploader-shared-ai-apply')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(_captionField)).controller!.text,
        'ข้อความใหม่ระหว่างดูตัวอย่าง');
    expect(find.byKey(const ValueKey('uploader-shared-ai-undo')), findsNothing);
  });

  testWidgets('offers a compact style control inside AI settings',
      (tester) async {
    await _showAiPanel(tester, _Fixture());
    await openCaptionSettings(tester);
    expect(find.byKey(_styleButton), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-ai-style-summary')),
        findsOneWidget);
  });

  testWidgets('the AI settings style row names the tone and length it uses',
      (tester) async {
    await _showAiPanel(tester, _Fixture());
    await openCaptionSettings(tester);
    final summary = find.byKey(const ValueKey('uploader-ai-style-summary'));
    expect(
        find.descendant(of: find.byKey(_styleButton), matching: summary),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(_styleButton),
            matching: findDisplayText('สไตล์การเขียน')),
        findsOneWidget);
    expect(tester.widget<Text>(summary).data, 'น้ำเสียง: ให้ AI เลือก · สั้น');
  });

  testWidgets(
      'the style sheet names the caption language, shows a tone example and '
      'offers two real lengths', (tester) async {
    final fixture = _Fixture();
    await _showAiPanel(tester, fixture);
    await _openStyle(tester);
    expect(
        find.descendant(
            of: find.byKey(_styleSheet),
            matching: findDisplayText('ใช้กับแคปชั่นภาษา: ตามคลิป')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-ai-style-length-auto')),
        findsNothing);
    expect(find.byKey(const ValueKey('uploader-ai-style-length-short')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-ai-style-length-medium')),
        findsOneWidget);
    expect(findDisplayText('สั้น · 1–2 ประโยค'), findsOneWidget);
    expect(findDisplayText('ยาวขึ้น · 3–4 ประโยค'), findsOneWidget);
    expect(findDisplayText('ให้ AI เลือกตามคลิป'), findsOneWidget);
    final example =
        find.byKey(const ValueKey('uploader-ai-style-tone-example'));
    String exampleText() => tester
        .widgetList<Text>(find.descendant(of: example, matching: find.byType(Text)))
        .map((text) => text.data ?? text.textSpan!.toPlainText())
        .join()
        .replaceAll(postDeeWordJoiner, '')
        .replaceAll(' ', ' ');
    expect(exampleText(), contains(CaptionWritingTone.auto.example));
    await tester.tap(find.byKey(const ValueKey('uploader-ai-style-tone-friendly')));
    await tester.pumpAndSettle();
    expect(exampleText(), contains(CaptionWritingTone.friendly.example));
    await tester.tap(find.byKey(const ValueKey('uploader-ai-style-length-medium')));
    await tester.pumpAndSettle();
    await _tapStyleAction(
        tester, find.byKey(const ValueKey('uploader-ai-style-save')));
    expect(
        tester
            .widget<Text>(
                find.byKey(const ValueKey('uploader-ai-style-summary')))
            .data,
        'น้ำเสียง: เป็นกันเอง · ยาวขึ้น');
    await _generate(tester);
    expect(fixture.requests.single.toJson()['writingStyle'],
        allOf(containsPair('tone', 'friendly'), containsPair('length', 'medium')));
  });

  testWidgets('an automatic length saved earlier opens as short',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] = CaptionWritingStyleProfile.fromJson({
      'version': 1,
      'style': {'tone': 'auto', 'length': 'auto', 'examples': <String>[]},
      'rememberEdits': true,
    });
    await _showAiPanel(tester, fixture);
    await _openStyle(tester);
    expect(
        tester
            .widget<ChoiceChip>(
                find.byKey(const ValueKey('uploader-ai-style-length-short')))
            .selected,
        isTrue);
    await _tapStyleAction(
        tester,
        find.descendant(
            of: find.byKey(_styleSheet),
            matching: find.widgetWithText(TextButton, 'ยกเลิก')));
    await _generate(tester);
    expect(fixture.requests.single.toJson()['writingStyle'],
        containsPair('length', 'short'));
  });

  testWidgets('style sheet starts with remember edits enabled', (tester) async {
    await _showAiPanel(tester, _Fixture());
    await openCaptionSettings(tester);
    expect(find.byKey(_styleButton), findsOneWidget);
    await tester.ensureVisible(find.byKey(_styleButton));
    await tester.tap(find.byKey(_styleButton));
    await tester.pumpAndSettle();
    expect(find.byKey(_styleSheet), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.byKey(_rememberSwitch)).value,
        isTrue);
    expect(find.text('น้ำเสียง'), findsOneWidget);
    expect(find.text('ความยาว'), findsOneWidget);
    expect(find.text('Emoji'), findsNothing);
  });

  testWidgets('the style sheet has no emoji choice and AI asks for no emoji',
      (tester) async {
    final fixture = _Fixture();
    await _showAiPanel(tester, fixture);
    await _openStyle(tester);
    for (final value in ['auto', 'none', 'light']) {
      expect(find.byKey(ValueKey('uploader-ai-style-emoji-$value')),
          findsNothing);
    }
    await _tapStyleAction(
        tester,
        find.descendant(
            of: find.byKey(_styleSheet),
            matching: find.widgetWithText(TextButton, 'ยกเลิก')));
    expect(find.byKey(_styleSheet), findsNothing);
    expect(fixture.store.saves, isEmpty);
    expect(
        tester
            .widget<Text>(
                find.byKey(const ValueKey('uploader-ai-style-summary')))
            .data,
        'น้ำเสียง: ให้ AI เลือก · สั้น');
    await _generate(tester);
    expect(fixture.requests.single.toJson()['writingStyle'],
        containsPair('emoji', 'none'));
  });

  testWidgets('an emoji choice saved by an older build is no longer used',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] = CaptionWritingStyleProfile.fromJson({
      'version': 1,
      'style': {
        'tone': 'auto',
        'length': 'auto',
        'emoji': 'light',
        'examples': <String>[],
      },
      'rememberEdits': true,
      'emojiDefault': 'none',
    });
    await _showAiPanel(tester, fixture);
    await _openStyle(tester);
    await _tapStyleAction(
        tester,
        find.descendant(
            of: find.byKey(_styleSheet),
            matching: find.widgetWithText(TextButton, 'ยกเลิก')));
    expect(fixture.store.saves, isEmpty);
    expect(
        tester
            .widget<Text>(
                find.byKey(const ValueKey('uploader-ai-style-summary')))
            .data,
        'น้ำเสียง: ให้ AI เลือก · สั้น');
    await _generate(tester);
    expect(fixture.requests.single.toJson()['writingStyle'],
        containsPair('emoji', 'none'));
  });

  testWidgets('saves manual choices for the owner and passes them to AI',
      (tester) async {
    final fixture = _Fixture();
    await _showAiPanel(tester, fixture);
    await _openStyle(tester);
    for (final key in ['tone-playful', 'length-short']) {
      await tester.tap(find.byKey(ValueKey('uploader-ai-style-$key')));
      await tester.pumpAndSettle();
    }
    await _tapStyleAction(
        tester, find.byKey(const ValueKey('uploader-ai-style-save')));
    expect(fixture.store.saves.single.owner, 'owner-a');
    await _generate(tester);
    final style = fixture.requests.single.writingStyle!;
    expect(style.tone, CaptionWritingTone.playful);
    expect(style.length, CaptionWritingLength.short);
    expect(style.toJson()['emoji'], 'none');
  });

  testWidgets(
      'arriving at review from Caption Next learns a changed accepted AI '
      'caption',
      (tester) async {
    final fixture = _Fixture();
    await _showAiPanel(tester, fixture, select: 'TIKTOK');
    await _generate(tester);
    expect(fixture.store.saves, isEmpty);
    await _editAndNext(tester, 'ข้อความที่ฉันแก้ให้เป็นตัวเอง');
    expect(
        _review, findsOneWidget);
    expect(fixture.store.saves.single.profile.style.examples,
        ['ข้อความที่ฉันแก้ให้เป็นตัวเอง']);
    expect(fixture.store.saves.single.owner, 'owner-a');
  });

  testWidgets('a remembered edit says so and Undo restores the earlier memory',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] = const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(examples: ['ตัวอย่างเดิม']));
    await _showAiPanel(tester, fixture, select: 'TIKTOK');
    await _generate(tester);
    await _editAndNext(tester, 'ข้อความที่ฉันแก้ให้เป็นตัวเอง');
    expect(fixture.store.profiles['owner-a']!.style.examples,
        ['ข้อความที่ฉันแก้ให้เป็นตัวเอง', 'ตัวอย่างเดิม']);
    final toast = find.byKey(const ValueKey('postdee-undo-toast'));
    expect(toast, findsOneWidget);
    expect(
        find.descendant(
            of: toast,
            matching: find.text('จำสไตล์จากข้อความที่คุณแก้แล้ว (2/3)')),
        findsOneWidget);
    await tester.tap(find.descendant(of: toast, matching: find.text('เลิกทำ')));
    await tester.pumpAndSettle();
    expect(fixture.store.saves, hasLength(2));
    expect(fixture.store.profiles['owner-a']!.style.examples, ['ตัวอย่างเดิม']);
    await goToUploaderStep(tester, 1);
    await _openStyle(tester);
    expect(find.text('ตัวอย่างที่จำไว้ 1/3'), findsOneWidget);
  });

  testWidgets('Undo does not replace a memory that changed after the notice',
      (tester) async {
    final fixture = _Fixture();
    await _showAiPanel(tester, fixture, select: 'TIKTOK');
    await _generate(tester);
    await _editAndNext(tester, 'ข้อความที่ฉันแก้ให้เป็นตัวเอง');
    final undo = find.descendant(
        of: find.byKey(const ValueKey('postdee-undo-toast')),
        matching: find.text('เลิกทำ'));
    expect(undo, findsOneWidget);
    // The toast closes by itself after 4.5 s, sooner than the style sheet
    // round trip below, so keep its Undo action and run it afterwards.
    final undoAction = tester.widget<SnackBarAction>(find.descendant(
        of: find.byKey(const ValueKey('postdee-undo-toast')),
        matching: find.byType(SnackBarAction)));
    // The seller clears the memory from the style sheet before Undo runs.
    await goToUploaderStep(tester, 1);
    await _openStyle(tester);
    await _tapStyleAction(
        tester, find.byKey(const ValueKey('uploader-ai-style-clear')));
    await _tapStyleAction(tester, find.text('ยกเลิก'));
    final savesBeforeUndo = fixture.store.saves.length;
    undoAction.onPressed();
    await tester.pumpAndSettle();
    expect(fixture.store.saves, hasLength(savesBeforeUndo));
    expect(fixture.store.profiles['owner-a']!.style.examples, isEmpty);
  });

  testWidgets('the style sheet lists remembered examples and deletes one',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] = const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(examples: ['ตัวอย่างหนึ่ง', 'ตัวอย่างสอง']));
    await _showAiPanel(tester, fixture);
    await _openStyle(tester);
    final sheet = find.byKey(_styleSheet);
    expect(find.descendant(of: sheet, matching: find.text('ตัวอย่างหนึ่ง')),
        findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text('ตัวอย่างสอง')),
        findsOneWidget);
    await _tapStyleAction(tester,
        find.byKey(const ValueKey('uploader-ai-style-example-delete-1')));
    expect(fixture.store.saves.single.profile.style.examples,
        ['ตัวอย่างหนึ่ง']);
    expect(sheet, findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text('ตัวอย่างสอง')),
        findsNothing);
    expect(find.text('ตัวอย่างที่จำไว้ 1/3'), findsOneWidget);
    await _tapStyleAction(tester, find.text('ยกเลิก'));
    await _generate(tester);
    expect(fixture.requests.single.writingStyle!.examples, ['ตัวอย่างหนึ่ง']);
  });

  testWidgets('deleting an example does not commit staged style choices',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] = const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(examples: ['ตัวอย่างหนึ่ง']));
    await _showAiPanel(tester, fixture);
    await _openStyle(tester);
    await _tapStyleAction(
        tester, find.byKey(const ValueKey('uploader-ai-style-tone-playful')));
    await _tapStyleAction(tester,
        find.byKey(const ValueKey('uploader-ai-style-example-delete-0')));
    final deleted = fixture.store.saves.single.profile;
    expect(deleted.style.examples, isEmpty);
    expect(deleted.style.tone, CaptionWritingTone.auto);
    // The staged choice is still there to save or cancel.
    expect(
        tester
            .widget<ChoiceChip>(
                find.byKey(const ValueKey('uploader-ai-style-tone-playful')))
            .selected,
        isTrue);
    await _tapStyleAction(
        tester, find.byKey(const ValueKey('uploader-ai-style-save')));
    final saved = fixture.store.saves.last.profile;
    expect(saved.style.tone, CaptionWritingTone.playful);
    expect(saved.style.examples, isEmpty);
  });

  testWidgets('clearing all examples does not commit staged style choices',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] = const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(examples: ['ตัวอย่างหนึ่ง', 'ตัวอย่างสอง']));
    await _showAiPanel(tester, fixture);
    await _openStyle(tester);
    await _tapStyleAction(
        tester, find.byKey(const ValueKey('uploader-ai-style-length-medium')));
    await _tapStyleAction(
        tester, find.byKey(const ValueKey('uploader-ai-style-clear')));
    expect(fixture.store.saves.single.profile.style.examples, isEmpty);
    expect(fixture.store.saves.single.profile.style.length,
        CaptionWritingLength.short);
    await _tapStyleAction(tester, find.text('ยกเลิก'));
    expect(fixture.store.profiles['owner-a']!.style.length,
        CaptionWritingLength.short);
  });

  testWidgets('an empty memory explains how examples are added',
      (tester) async {
    await _showAiPanel(tester, _Fixture());
    await _openStyle(tester);
    final sheet = find.byKey(_styleSheet);
    expect(find.text('ตัวอย่างที่จำไว้ 0/3'), findsOneWidget);
    expect(
        find.descendant(
            of: sheet,
            matching: find.text(
                'แก้แคปชั่นที่ AI เขียนแล้วกดถัดไป ตัวอย่างจะขึ้นที่นี่')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-ai-style-clear')), findsNothing);
  });

  testWidgets('remember off says kept examples are not sent to AI',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] = const CaptionWritingStyleProfile(
      style: CaptionWritingStyle(examples: ['ตัวอย่างหนึ่ง']),
      rememberEdits: false,
    );
    await _showAiPanel(tester, fixture);
    await _openStyle(tester);
    const offNote = 'การจำปิดอยู่ ตัวอย่างเหล่านี้จะไม่ถูกส่งให้ AI';
    expect(find.text(offNote), findsOneWidget);
    await _tapStyleAction(tester, find.byKey(_rememberSwitch));
    expect(find.text(offNote), findsNothing);
  });

  testWidgets('each caption language keeps its own writing style',
      (tester) async {
    const thai = CaptionStyleSlot(captionLanguage: 'th');
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] = const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(examples: ['ตัวอย่างอัตโนมัติ']));
    fixture.store.slotProfiles[('owner-a', thai)] =
        const CaptionWritingStyleProfile(
            style: CaptionWritingStyle(
                tone: CaptionWritingTone.playful,
                examples: ['ตัวอย่างภาษาไทย']));
    await _showAiPanel(tester, fixture, select: 'TIKTOK');
    await openCaptionSettings(tester);
    final language = find.byKey(const ValueKey('uploader-caption-language'));
    await _show(tester, language);
    await tester.tap(language);
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('caption-language-search')), 'Thai');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('caption-language-option-th')));
    await tester.pumpAndSettle();
    await closeCaptionSheet(tester);
    await _generate(tester);
    final style = fixture.requests.single.writingStyle!;
    expect(style.examples, ['ตัวอย่างภาษาไทย']);
    expect(style.tone, CaptionWritingTone.playful);
    await _editAndNext(tester, 'แคปชั่นภาษาไทยที่ฉันแก้เองค่ะ');
    expect(fixture.store.saves.single.slot, thai);
    expect(fixture.store.saves.single.profile.style.examples,
        ['แคปชั่นภาษาไทยที่ฉันแก้เองค่ะ', 'ตัวอย่างภาษาไทย']);
    expect(fixture.store.profiles['owner-a']!.style.examples,
        ['ตัวอย่างอัตโนมัติ']);
  });

  testWidgets('the style sheet names the language whose style it edits',
      (tester) async {
    await _showAiPanel(tester, _Fixture());
    await _openStyle(tester);
    expect(
        find.descendant(
            of: find.byKey(_styleSheet),
            matching: findDisplayText('ใช้กับแคปชั่นภาษา: ตามคลิป')),
        findsOneWidget);
  });

  testWidgets('with two account sets the AI settings pick the set and its style',
      (tester) async {
    SocialConnectionResult tikTok(String id) => SocialConnectionResult(
          platform: 'TIKTOK',
          connected: true,
          connectionId: id,
          connectionRevision: id * 32,
          displayName: '@$id',
          externalAccountId: 'ext-$id',
          connectedAt: DateTime.utc(2026, 11, 1),
        );
    List<SocialConnectionResult> channels(SocialConnectionResult tikTok) => [
          tikTok,
          for (final platform in [
            'YOUTUBE_SHORTS',
            'INSTAGRAM_REELS',
            'FACEBOOK_REELS'
          ])
            SocialConnectionResult(platform: platform, connected: false),
        ];
    final one = SocialAccountSet(
        setNumber: 1, primary: true, connections: channels(tikTok('aa')));
    final two = SocialAccountSet(setNumber: 2, connections: channels(tikTok('bb')));
    const setTwo = CaptionStyleSlot(accountSet: 2);
    final fixture = _Fixture()
      ..connections = SocialConnectionList(one.connections,
          multiAccountEnabled: true,
          accountSetLimit: 2,
          accountSetMax: 3,
          accountSets: [one, two]);
    fixture.store.profiles['owner-a'] = const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(examples: ['สไตล์ร้านหนึ่ง']));
    fixture.store.slotProfiles[('owner-a', setTwo)] =
        const CaptionWritingStyleProfile(
            style: CaptionWritingStyle(examples: ['สไตล์ร้านสอง']));
    await _showAiPanel(tester, fixture);
    await openCaptionSettings(tester);
    final selector = find.descendant(
        of: find.byKey(const ValueKey('uploader-ai-account-set-selector')),
        matching: find.byKey(const ValueKey('uploader-account-set-selector-1')));
    await _show(tester, selector);
    expect(find.byKey(const ValueKey('uploader-ai-account-set-selector')),
        findsOneWidget);
    // The selector opens the account sheet; set 2 is picked there.
    await tester.tap(selector);
    await tester.pumpAndSettle();
    final option =
        find.byKey(const ValueKey('uploader-account-set-option-2'));
    await tester.ensureVisible(option);
    await tester.pumpAndSettle();
    await tester.tap(option);
    await tester.pumpAndSettle();
    final style = find.byKey(const ValueKey('uploader-ai-style-button'));
    await _show(tester, style);
    await tester.tap(style);
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byKey(_styleSheet),
            matching: findDisplayText('ใช้กับ บัญชี 2 · แคปชั่นภาษา: ตามคลิป')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(_styleSheet), matching: find.text('สไตล์ร้านสอง')),
        findsOneWidget);
    await _tapStyleAction(tester, find.text('ยกเลิก'));
    await closeCaptionSheet(tester);
    await _generate(tester);
    expect(fixture.requests.single.writingStyle!.examples, ['สไตล์ร้านสอง']);
  });

  testWidgets('a pinned example stays when a new edit is remembered',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] = const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(examples: ['หนึ่ง', 'สอง', 'สาม']));
    await _showAiPanel(tester, fixture, select: 'TIKTOK');
    await _openStyle(tester);
    await _tapStyleAction(tester,
        find.byKey(const ValueKey('uploader-ai-style-example-pin-2')));
    expect(fixture.store.saves.single.profile.style.pinnedExamples, ['สาม']);
    expect(find.byKey(const ValueKey('uploader-ai-style-examples-pinned')),
        findsOneWidget);
    expect(
        tester
            .widget<IconButton>(find
                .byKey(const ValueKey('uploader-ai-style-example-pin-2')))
            .isSelected,
        isTrue);
    await _tapStyleAction(tester, find.text('ยกเลิก'));
    await _generate(tester);
    await _editAndNext(tester, 'ข้อความที่ฉันแก้ให้เป็นตัวเอง');
    final learned = fixture.store.saves.last.profile.style;
    expect(learned.examples, ['ข้อความที่ฉันแก้ให้เป็นตัวเอง', 'หนึ่ง', 'สาม']);
    expect(learned.pinnedExamples, ['สาม']);
  });

  testWidgets('with three pinned examples nothing new is remembered',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] = const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(
            examples: ['หนึ่ง', 'สอง', 'สาม'],
            pinnedExamples: ['หนึ่ง', 'สอง', 'สาม']));
    await _showAiPanel(tester, fixture, select: 'TIKTOK');
    await _generate(tester);
    await _editAndNext(tester, 'ข้อความที่ฉันแก้ให้เป็นตัวเอง');
    expect(_review, findsOneWidget);
    expect(fixture.store.saves, isEmpty);
    expect(find.byKey(const ValueKey('postdee-undo-toast')), findsNothing);
    await goToUploaderStep(tester, 1);
    await _openStyle(tester);
    expect(find.byKey(const ValueKey('uploader-ai-style-examples-all-pinned')),
        findsOneWidget);
  });

  testWidgets('Undo after a second edit removes this caption\'s example',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] = const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(examples: ['ตัวอย่างเดิม']));
    await _showAiPanel(tester, fixture, select: 'TIKTOK');
    await _generate(tester);
    await _editAndNext(tester, 'แก้รอบแรกให้เป็นสไตล์ฉัน');
    await goToUploaderStep(tester, 1);
    await _editAndNext(tester, 'แก้รอบสองให้ตรงใจกว่าเดิมค่ะ');
    expect(fixture.store.profiles['owner-a']!.style.examples,
        ['แก้รอบสองให้ตรงใจกว่าเดิมค่ะ', 'ตัวอย่างเดิม']);
    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('postdee-undo-toast')),
        matching: find.text('เลิกทำ')));
    await tester.pumpAndSettle();
    expect(fixture.store.profiles['owner-a']!.style.examples, ['ตัวอย่างเดิม']);
  });

  testWidgets('an empty memory with remembering off says how to add one',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] =
        const CaptionWritingStyleProfile(rememberEdits: false);
    await _showAiPanel(tester, fixture);
    await _openStyle(tester);
    expect(find.text('การจำปิดอยู่ เพิ่มตัวอย่างของคุณเองได้ด้านล่าง'),
        findsOneWidget);
    expect(find.text('แก้แคปชั่นที่ AI เขียนแล้วกดถัดไป ตัวอย่างจะขึ้นที่นี่'),
        findsNothing);
  });

  testWidgets('an account copy says it is kept with the account',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] =
        const CaptionWritingStyleProfile(storedOnAccount: true);
    await _showAiPanel(tester, fixture);
    await _openStyle(tester);
    expect(
        find.text(keepWordsTogether(
            'จำเมื่อแก้แคปชั่น AI แล้วกดถัดไป เก็บกับบัญชีของคุณเพื่อใช้ได้ทุกเครื่อง '
            'และส่งเป็นตัวอย่างให้ผู้ให้บริการ AI ภายนอกทุกครั้งที่สร้างแคปชั่น')),
        findsOneWidget);
  });

  testWidgets('arriving at review records only the size of the edit',
      (tester) async {
    final events = <RecordedAnalyticsEvent>[];
    PostDeeAnalytics.instance
        .configure(isEnabled: true, logEvent: (event) async => events.add(event));
    addTearDown(() => PostDeeAnalytics.instance.configure(isEnabled: false));
    final fixture = _Fixture();
    await _showAiPanel(tester, fixture, select: 'TIKTOK');
    await _generate(tester);
    await _editAndNext(tester, 'ข้อความที่ฉันแก้ให้เป็นตัวเอง');
    final edit = events.singleWhere((event) => event.name == 'caption_ai_edit');
    expect(edit.parameters, {
      'edit_size': '21-80',
      'example_count': 0,
      'remember_edits': true,
      'caption_mode': 'shared',
      'learned': true,
    });
  });

  testWidgets('a failed load never opens the style sheet to save over it',
      (tester) async {
    final fixture = _Fixture();
    var failing = true;
    fixture.store.onLoad = (_) async {
      if (failing) throw StateError('offline');
      return const CaptionWritingStyleProfile(
          style: CaptionWritingStyle(examples: ['บนบัญชี']));
    };
    await _showAiPanel(tester, fixture);
    await openCaptionSettings(tester);
    final style = find.byKey(_styleButton);
    await _show(tester, style);
    await tester.tap(style);
    await tester.pumpAndSettle();
    expect(find.byKey(_styleSheet), findsNothing);
    expect(find.text('โหลดสไตล์การเขียนไม่สำเร็จ ตรวจอินเทอร์เน็ตแล้วลองใหม่'),
        findsOneWidget);
    expect(fixture.store.saves, isEmpty);
    // Opening it again loads again.
    failing = false;
    await _show(tester, style);
    await tester.tap(style);
    await tester.pumpAndSettle();
    expect(find.byKey(_styleSheet), findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(_styleSheet), matching: find.text('บนบัญชี')),
        findsOneWidget);
  });

  testWidgets('a provisional copy writes captions but is never saved over',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] = const CaptionWritingStyleProfile(
        provisional: true,
        style: CaptionWritingStyle(examples: ['สำเนาออฟไลน์']));
    await _showAiPanel(tester, fixture);
    await _generate(tester);
    expect(fixture.requests.single.writingStyle!.examples, ['สำเนาออฟไลน์']);
    await _editAndNext(tester, 'ข้อความที่ฉันแก้ให้เป็นตัวเอง');
    expect(fixture.store.saves, isEmpty);
  });

  testWidgets('a learned edit that cannot be saved says so on the next step',
      (tester) async {
    final fixture = _Fixture();
    await _showAiPanel(tester, fixture, select: 'TIKTOK');
    await _generate(tester);
    fixture.store.onSave = (_, __) async => throw const ApiException(
        'Too many', statusCode: 409, code: 'CAPTION_STYLE_SLOT_LIMIT');
    await _editAndNext(tester, 'ข้อความที่ฉันแก้ให้เป็นตัวเอง');
    expect(_review,
        findsOneWidget);
    final failure = find.byKey(const ValueKey('uploader-ai-style-save-failed'));
    expect(failure, findsOneWidget);
    expect(
        find.descendant(
            of: failure,
            matching: find.text('บันทึกไม่ได้ เก็บสไตล์ครบ 30 ชุดแล้ว (นับแยกตามบัญชีและภาษา)')),
        findsOneWidget);
  });

  testWidgets('the remember switch says examples go to the external AI',
      (tester) async {
    await _showAiPanel(tester, _Fixture());
    await _openStyle(tester);
    expect(
        find.text(keepWordsTogether(
            'จำเมื่อแก้แคปชั่น AI แล้วกดถัดไป เก็บในเครื่องนี้เฉพาะบัญชีของคุณ '
            'และส่งเป็นตัวอย่างให้ผู้ให้บริการ AI ภายนอกทุกครั้งที่สร้างแคปชั่น')),
        findsOneWidget);
  });

  for (final kind in [
    'manual',
    'unchanged AI',
    'fallback',
    'price and hashtag only',
    'typo fix',
  ]) {
    testWidgets('$kind never becomes a learned edit', (tester) async {
      final fixture = _Fixture()..fallback = kind == 'fallback';
      await _showAiPanel(tester, fixture, select: 'TIKTOK');
      if (kind != 'manual') await _generate(tester);
      if (kind == 'fallback') {
        expect(
            tester
                .widget<TextField>(find.byKey(_captionField))
                .controller!
                .text,
            isEmpty);
      }
      await _editAndNext(
          tester,
          switch (kind) {
            'unchanged AI' => 'ข้อความจาก AI\n\n#review',
            'price and hashtag only' => 'ข้อความจาก AI 199 บาท\n\n#ของดี',
            'typo fix' => 'ข้อความจากก AI\n\n#review',
            _ => 'ข้อความแก้แล้ว',
          });
      expect(_review, findsOneWidget);
      expect(fixture.store.saves, isEmpty);
      expect(find.byKey(const ValueKey('postdee-undo-toast')), findsNothing);
    });
  }

  testWidgets('tapping review in the progress bar learns too', (tester) async {
    final fixture = _Fixture();
    await _showAiPanel(tester, fixture, select: 'TIKTOK');
    await _generate(tester);
    await _show(tester, find.byKey(_captionField));
    await tester.enterText(
        find.byKey(_captionField), 'ข้อความที่ฉันแก้ให้เป็นตัวเอง');
    await goToUploaderStep(tester, 3);
    await tester.pumpAndSettle();
    expect(_review, findsOneWidget);
    expect(fixture.store.saves.single.profile.style.examples,
        ['ข้อความที่ฉันแก้ให้เป็นตัวเอง']);
    expect(find.byKey(const ValueKey('postdee-undo-toast')), findsOneWidget);
  });

  testWidgets(
      'caption Next sent back for a channel setting remembers nothing until '
      'review is reached', (tester) async {
    // TikTok Direct Post with who can view left unanswered: YouTube is
    // answered "no" when chosen (owner decision 2026-12-17) and Facebook
    // needs no answer (2026-12-15).
    final fixture = _Fixture()
      ..connections = [_directTikTok]
      ..tikTokOptions = _directTikTokOptions;
    await _showAiPanel(tester, fixture, select: 'TIKTOK',
        afterSelect: (tester) async {
      // Asked when TikTok is chosen, and left unanswered.
      expect(tikTokAudienceQuestion, findsOneWidget);
      await closeTikTokAudienceQuestion(tester);
    });
    await _generate(tester);
    await _editAndNext(tester, 'ข้อความที่ฉันแก้ให้เป็นตัวเอง');
    // TikTok is not finished, so review opens its settings; closed unsaved,
    // the seller is sent to the channels step and nothing is remembered.
    expect(find.byKey(const ValueKey('uploader-platform-settings-sheet')),
        findsOneWidget);
    expect(fixture.store.saves, isEmpty);
    await _tap(tester, 'uploader-platform-settings-cancel');
    expect(
        find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-platform-validation-TIKTOK')),
        findsOneWidget);
    expect(fixture.store.saves, isEmpty);
    expect(find.byKey(const ValueKey('postdee-undo-toast')), findsNothing);

    await _tap(tester, 'uploader-platform-settings-TIKTOK');
    await answerChannelSettingsSheets(tester);
    expect(find.byKey(const ValueKey('uploader-platform-settings-sheet')),
        findsNothing);
    await goToUploaderStep(tester, 3);
    expect(_review, findsOneWidget);
    expect(fixture.store.saves.single.profile.style.examples,
        ['ข้อความที่ฉันแก้ให้เป็นตัวเอง']);
    expect(find.byKey(const ValueKey('postdee-undo-toast')), findsOneWidget);
  });

  testWidgets('leaving the caption backwards remembers nothing',
      (tester) async {
    final fixture = _Fixture();
    await _showAiPanel(tester, fixture, select: 'TIKTOK');
    await _generate(tester);
    await _show(tester, find.byKey(_captionField));
    await tester.enterText(
        find.byKey(_captionField), 'ข้อความที่ฉันแก้ให้เป็นตัวเอง');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await _tap(tester, 'uploader-wizard-back');
    expect(find.byKey(const ValueKey('uploader-step-video')), findsOneWidget);
    await goToUploaderStep(tester, 2);
    expect(fixture.store.saves, isEmpty);
    expect(find.byKey(const ValueKey('postdee-undo-toast')), findsNothing);
  });

  testWidgets('a learned edit drops hashtags, links and phone numbers',
      (tester) async {
    final fixture = _Fixture();
    await _showAiPanel(tester, fixture, select: 'TIKTOK');
    await _generate(tester);
    await _editAndNext(
        tester,
        'ของดีบอกต่อนะคะ ทักไลน์ @myshop หรือโทร 081-234-5678\n'
        'https://shop.example.com\n\n#รีวิว #ของดี');
    expect(fixture.store.saves.single.profile.style.examples,
        ['ของดีบอกต่อนะคะ ทัก หรือโทร']);
  });

  testWidgets('editing the same clip again replaces its remembered example',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] = const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(examples: ['ตัวอย่างเดิม']));
    await _showAiPanel(tester, fixture, select: 'TIKTOK');
    await _generate(tester);
    await _editAndNext(tester, 'แก้รอบแรกให้เป็นสไตล์ฉัน');
    expect(fixture.store.profiles['owner-a']!.style.examples,
        ['แก้รอบแรกให้เป็นสไตล์ฉัน', 'ตัวอย่างเดิม']);
    await goToUploaderStep(tester, 1);
    await _editAndNext(tester, 'แก้รอบสองให้ตรงใจกว่าเดิมค่ะ');
    expect(fixture.store.profiles['owner-a']!.style.examples,
        ['แก้รอบสองให้ตรงใจกว่าเดิมค่ะ', 'ตัวอย่างเดิม']);
  });

  testWidgets('per-channel captions learn only the most edited channel',
      (tester) async {
    // Every channel is connected; the post goes to TikTok and Instagram, so
    // the AI writes for those two, the only channels it offers.
    final fixture = _Fixture()
      ..generatedResult = _platformResult()
      ..loadQuota = true
      ..connections = [
        for (final platform in const [
          'TIKTOK',
          'YOUTUBE_SHORTS',
          'INSTAGRAM_REELS',
          'FACEBOOK_REELS'
        ])
          _connection(platform)
      ];
    await _showAiPanel(tester, fixture, select: 'TIKTOK');
    await goToUploaderStep(tester, 2);
    await _tap(tester, 'uploader-platform-INSTAGRAM_REELS');
    await goToUploaderStep(tester, 1);
    await _enableAdvancedCaptions(tester);
    for (final platform in const ['TIKTOK', 'INSTAGRAM_REELS']) {
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final chip = find.byKey(ValueKey('ai-caption-target-$platform'));
      await _show(tester, chip);
      if (!tester.widget<FilterChip>(chip).selected) {
        await tester.tap(chip);
        await tester.pumpAndSettle();
      }
    }
    await generateCaption(tester);
    await tester.tap(find.byKey(const ValueKey('uploader-platform-ai-apply')));
    await tester.pumpAndSettle();
    expect(fixture.requests.single.writingStyle, isNotNull);
    Future<void> edit(String platform, String text) async {
      final field = find.byKey(ValueKey('uploader-caption-$platform'));
      await _show(tester, field);
      await tester.enterText(field, text);
      await tester.pump();
    }

    await edit('TIKTOK', 'AI สำหรับ TIKTOK นะคะ\n\n#รีวิว');
    await edit('INSTAGRAM_REELS', 'ไอจีเขียนเองทั้งหมดเลยค่ะ ชอบมาก');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final next = find.byKey(const ValueKey('uploader-wizard-next'));
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(_review,
        findsOneWidget);
    expect(fixture.store.saves.single.profile.style.examples,
        ['ไอจีเขียนเองทั้งหมดเลยค่ะ ชอบมาก']);
  });

  testWidgets('a pasted caption is cleaned, added and listed', (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] = const CaptionWritingStyleProfile(
      style: CaptionWritingStyle(
          tone: CaptionWritingTone.friendly, examples: ['ตัวอย่างเดิม']),
      rememberEdits: false,
    );
    await _showAiPanel(tester, fixture);
    await _openStyle(tester);
    await _tapStyleAction(
        tester, find.byKey(const ValueKey('uploader-ai-style-tone-playful')));
    await _tapStyleAction(
        tester, find.byKey(const ValueKey('uploader-ai-style-example-open')));
    await tester.enterText(
        find.byKey(const ValueKey('uploader-ai-style-example-field')),
        'แคปชั่นเก่าของฉันค่ะ #old https://x.co');
    await _tapStyleAction(
        tester, find.byKey(const ValueKey('uploader-ai-style-example-add')));
    final saved = fixture.store.saves.single.profile;
    expect(saved.style.examples, ['แคปชั่นเก่าของฉันค่ะ', 'ตัวอย่างเดิม']);
    // Adding saves the example only; the staged tone waits for Save.
    expect(saved.style.tone, CaptionWritingTone.friendly);
    expect(saved.rememberEdits, isFalse);
    expect(find.byKey(_styleSheet), findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(_styleSheet),
            matching: find.text('แคปชั่นเก่าของฉันค่ะ')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-ai-style-example-field')),
        findsNothing);
    expect(find.text('ตัวอย่างที่จำไว้ 2/3'), findsOneWidget);
  });

  testWidgets('pasting only tags or a duplicate explains why nothing was added',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] = const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(examples: ['ตัวอย่างเดิม']));
    await _showAiPanel(tester, fixture);
    await _openStyle(tester);
    final field = find.byKey(const ValueKey('uploader-ai-style-example-field'));
    final add = find.byKey(const ValueKey('uploader-ai-style-example-add'));
    await _tapStyleAction(
        tester, find.byKey(const ValueKey('uploader-ai-style-example-open')));
    // An empty box adds nothing and explains nothing.
    await _tapStyleAction(tester, add);
    expect(find.textContaining('ไม่มีข้อความที่ใช้เป็นตัวอย่างได้'), findsNothing);
    await tester.enterText(field, '#ของดี https://x.co 0812345678');
    await _tapStyleAction(tester, add);
    expect(
        find.text('ไม่มีข้อความที่ใช้เป็นตัวอย่างได้ '
            'หลังตัดแฮชแท็ก ลิงก์ อีเมล และเบอร์โทรออก'),
        findsOneWidget);
    await tester.enterText(field, 'ตัวอย่างเดิม #tag');
    await _tapStyleAction(tester, add);
    expect(find.text('มีตัวอย่างนี้อยู่แล้ว'), findsOneWidget);
    expect(fixture.store.saves, isEmpty);
  });

  testWidgets('the example box and its Add button scroll above the keyboard',
      (tester) async {
    final fixture = _Fixture();
    await _showAiPanel(tester, fixture);
    await _openStyle(tester);
    // A phone keyboard covers the lower 40% of the screen. The sheet reaches
    // the bottom edge of the test surface.
    final screenBottom = tester.getRect(find.byKey(_styleSheet)).bottom;
    final keyboard = screenBottom * 0.4;
    tester.view.viewInsets =
        FakeViewPadding(bottom: keyboard * tester.view.devicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await _tapStyleAction(
        tester, find.byKey(const ValueKey('uploader-ai-style-example-open')));
    // The box focuses itself; give the caret time to scroll into view.
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('uploader-ai-style-example-field'));
    final add = find.byKey(const ValueKey('uploader-ai-style-example-add'));
    final keyboardTop = screenBottom - keyboard;
    expect(MediaQuery.viewInsetsOf(tester.element(field)).bottom, keyboard);
    expect(tester.getRect(field).bottom, lessThanOrEqualTo(keyboardTop));
    expect(tester.getRect(add).bottom, lessThanOrEqualTo(keyboardTop));
  });

  testWidgets('a full memory asks to delete an example before adding',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] = const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(examples: ['หนึ่ง', 'สอง', 'สาม']));
    await _showAiPanel(tester, fixture);
    await _openStyle(tester);
    expect(find.byKey(const ValueKey('uploader-ai-style-example-open')),
        findsNothing);
    expect(find.text('เก็บได้สูงสุด 3 ตัวอย่าง ลบตัวอย่างเดิมก่อนเพิ่มใหม่'),
        findsOneWidget);
    await _tapStyleAction(tester,
        find.byKey(const ValueKey('uploader-ai-style-example-delete-0')));
    expect(find.byKey(const ValueKey('uploader-ai-style-example-open')),
        findsOneWidget);
  });

  testWidgets('remember off preserves memory but sends no learned examples',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] = const CaptionWritingStyleProfile(
      style: CaptionWritingStyle(examples: ['ตัวอย่างของฉัน']),
      rememberEdits: false,
    );
    await _showAiPanel(tester, fixture);
    await _generate(tester);
    expect(fixture.requests.single.writingStyle!.examples, isEmpty);
    await _editAndNext(tester, 'แก้ผล AI');
    expect(fixture.store.saves, isEmpty);
    expect(
        fixture.store.profiles['owner-a']!.style.examples, ['ตัวอย่างของฉัน']);
  });

  testWidgets('clear removes learned examples and keeps manual preferences',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] = const CaptionWritingStyleProfile(
      style: CaptionWritingStyle(
        tone: CaptionWritingTone.softSell,
        length: CaptionWritingLength.short,
        examples: ['ตัวอย่างส่วนตัว'],
      ),
      rememberEdits: false,
    );
    await _showAiPanel(tester, fixture);
    await _openStyle(tester);
    await _tapStyleAction(
        tester, find.byKey(const ValueKey('uploader-ai-style-clear')));
    final profile = fixture.store.saves.single.profile;
    expect(profile.style.examples, isEmpty);
    expect(profile.style.tone, CaptionWritingTone.softSell);
    expect(profile.style.length, CaptionWritingLength.short);
    expect(profile.rememberEdits, isFalse);
  });

  testWidgets('saving and restoring a draft never carries a learning baseline',
      (tester) async {
    final fixture = _Fixture();
    await _showAiPanel(tester, fixture);
    await _generate(tester);
    await _show(tester, find.byKey(_captionField));
    await tester.enterText(
        find.byKey(_captionField), 'ข้อความแก้ก่อนบันทึกร่าง');
    await tester.tap(find.byKey(const ValueKey('uploader-save-draft-button')));
    await tester.pumpAndSettle();
    expect(fixture.draftStore.drafts, hasLength(1));
    expect(fixture.store.saves, isEmpty);
    await tester.tap(find.byKey(const ValueKey('uploader-open-drafts')));
    await tester.pumpAndSettle();
    final open = find.byKey(
        ValueKey('publish-draft-${fixture.draftStore.drafts.keys.single}'));
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(_captionField)).controller!.text,
        'ข้อความแก้ก่อนบันทึกร่าง');
    await _editAndNext(tester, 'ข้อความแก้หลังเปิดร่าง');
    expect(fixture.store.saves, isEmpty);
  });

  testWidgets(
      'clip replacement clears the baseline even after review acknowledgement',
      (tester) async {
    final fixture = _Fixture()..replacement = _video();
    await _showAiPanel(tester, fixture);
    await _generate(tester);
    await goToUploaderStep(tester, 0);
    final picker = find.byKey(const ValueKey('uploader-video-preview-picker'));
    await _show(tester, picker);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 1);
    await _show(
        tester, find.byKey(const ValueKey('uploader-caption-reviewed')));
    await tester.tap(find.byKey(const ValueKey('uploader-caption-reviewed')));
    await tester.pumpAndSettle();
    await _editAndNext(tester, 'ข้อความให้ตรงกับคลิปใหม่');
    expect(fixture.store.saves, isEmpty);
  });

  testWidgets('a delayed owner load never exposes another account style',
      (tester) async {
    final fixture = _Fixture();
    final oldLoad = Completer<CaptionWritingStyleProfile>();
    fixture.store.onLoad = (owner) async => owner == 'owner-a'
        ? oldLoad.future
        : const CaptionWritingStyleProfile(
            style: CaptionWritingStyle(tone: CaptionWritingTone.directReview));
    await _showAiPanel(tester, fixture);
    PostDeeAuthSessionStore.instance.signIn(
        AuthSession.authenticated(userId: 'owner-b', idToken: 'token-b'));
    await tester.pumpAndSettle();
    oldLoad.complete(const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(
            tone: CaptionWritingTone.playful,
            examples: ['ตัวอย่างของบัญชีเก่า'])));
    await tester.pumpAndSettle();
    await _openStyle(tester);
    expect(
        tester
            .widget<ChoiceChip>(find
                .byKey(const ValueKey('uploader-ai-style-tone-direct_review')))
            .selected,
        isTrue);
    expect(
        tester
            .widget<ChoiceChip>(
                find.byKey(const ValueKey('uploader-ai-style-tone-playful')))
            .selected,
        isFalse);
    expect(fixture.store.loads, ['owner-a', 'owner-b']);
  });

  testWidgets('generation waits for style loading and keeps clip guards',
      (tester) async {
    final fixture = _Fixture()..replacement = _video();
    final loadGate = Completer<CaptionWritingStyleProfile>();
    fixture.store.onLoad = (_) => loadGate.future;
    await _showAiPanel(tester, fixture);
    await _generate(tester);
    expect(fixture.uploads, 0);
    await goToUploaderStep(tester, 0);
    final picker = find.byKey(const ValueKey('uploader-video-preview-picker'));
    await _show(tester, picker);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    // Another clip throws the running caption away: the seller confirms the
    // same warning as Cancel first.
    await tester.tap(find.byKey(const ValueKey('uploader-ai-cancel-confirm')));
    await tester.pumpAndSettle();
    expect(fixture.cancels, 1);
    loadGate.complete(const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(examples: ['ตัวอย่าง'])));
    await tester.pumpAndSettle();
    expect(fixture.uploads, 0);
    expect(fixture.requests, isEmpty);
  });

  testWidgets(
      'text edited while AI runs is never learned from a rejected result',
      (tester) async {
    final fixture = _Fixture()..resultGate = Completer<RealClipCaptionResult>();
    await _showAiPanel(tester, fixture);
    await _generate(tester);
    await _show(tester, find.byKey(_captionField));
    await tester.enterText(find.byKey(_captionField), 'ข้อความระหว่างรอ AI');
    fixture.resultGate!.complete(_aiResult());
    await tester.pumpAndSettle();
    await _editAndNext(tester, 'ข้อความระหว่างรอ AI');
    expect(fixture.store.saves, isEmpty);
  });

  testWidgets('cancelled style choices are not saved or sent to AI',
      (tester) async {
    final fixture = _Fixture();
    await _showAiPanel(tester, fixture);
    await _openStyle(tester);
    await tester
        .tap(find.byKey(const ValueKey('uploader-ai-style-tone-friendly')));
    await _tapStyleAction(tester, find.text('ยกเลิก'));
    expect(fixture.store.saves, isEmpty);
    await _generate(tester);
    expect(fixture.requests.single.writingStyle!.tone, CaptionWritingTone.auto);
  });

  testWidgets('failed local preference loading keeps AI working with defaults',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.onLoad = (_) async => throw StateError('Local read failed');
    await _showAiPanel(tester, fixture);
    await _generate(tester);
    expect(fixture.requests.single.writingStyle!.toJson(),
        const CaptionWritingStyle().toJson());
    await _editAndNext(tester, 'ข้อความแก้แล้ว');
    expect(fixture.store.saves, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'failed manual save stays open and retries without claiming success',
      (tester) async {
    final fixture = _Fixture();
    var fail = true;
    fixture.store.onSave = (_, __) async {
      if (fail) throw StateError('Local write failed');
    };
    await _showAiPanel(tester, fixture);
    await _openStyle(tester);
    await tester
        .tap(find.byKey(const ValueKey('uploader-ai-style-tone-friendly')));
    final save = find.byKey(const ValueKey('uploader-ai-style-save'));
    await _tapStyleAction(tester, save);
    expect(find.byKey(_styleSheet), findsOneWidget);
    expect(find.text('บันทึกสไตล์ไม่สำเร็จ กรุณาลองใหม่'), findsOneWidget);
    expect(fixture.store.saves, isEmpty);
    expect(
        tester
            .widget<Text>(
                find.byKey(const ValueKey('uploader-ai-style-summary')))
            .data,
        'น้ำเสียง: ให้ AI เลือก · สั้น');
    fail = false;
    await _tapStyleAction(tester, save);
    expect(find.byKey(_styleSheet), findsNothing);
    expect(fixture.store.saves.single.profile.style.tone,
        CaptionWritingTone.friendly);
  });

  testWidgets(
      'failed advanced style save retains staged guidance but cancel preserves the committed guidance',
      (tester) async {
    final fixture = _Fixture();
    final guidance =
        find.byKey(const ValueKey('uploader-ai-guidance-field')).last;
    final save = find.byKey(const ValueKey('uploader-ai-style-save'));
    await _openAdvancedStyle(tester, fixture);
    await tester.enterText(guidance, 'คำแนะนำที่บันทึกไว้');
    await _tapStyleAction(tester, save);
    expect(find.byKey(_styleSheet), findsNothing);
    expect(fixture.store.saves, hasLength(1));

    fixture.store.onSave =
        (_, __) async => throw StateError('Local write failed');
    await _openStyle(tester);
    await tester.enterText(guidance, 'คำแนะนำใหม่ที่ยังบันทึกไม่สำเร็จ');
    await _tapStyleAction(tester, save);
    expect(find.byKey(_styleSheet), findsOneWidget);
    expect(find.text('บันทึกสไตล์ไม่สำเร็จ กรุณาลองใหม่'), findsOneWidget);
    expect(tester.widget<TextField>(guidance).controller!.text,
        'คำแนะนำใหม่ที่ยังบันทึกไม่สำเร็จ');
    expect(fixture.store.saves, hasLength(1));

    await _tapStyleAction(tester, find.text('ยกเลิก'));
    await _openStyle(tester);
    expect(tester.widget<TextField>(guidance).controller!.text,
        'คำแนะนำที่บันทึกไว้');
    expect(fixture.requests, isEmpty);
    expect(fixture.uploads, 0);
    await _tapStyleAction(tester, find.text('ยกเลิก'));
  });

  testWidgets(
      'late advanced style save cannot commit guidance or dismiss a new owner sheet',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-b'] = const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(tone: CaptionWritingTone.directReview));
    final saveGate = Completer<void>();
    fixture.store.onSave = (_, __) => saveGate.future;
    final guidance =
        find.byKey(const ValueKey('uploader-ai-guidance-field')).last;
    final save = find.byKey(const ValueKey('uploader-ai-style-save'));
    await _openAdvancedStyle(tester, fixture);
    await tester.enterText(guidance, 'คำแนะนำของ A ที่ยังรอบันทึก');
    await tester
        .tap(find.byKey(const ValueKey('uploader-ai-style-tone-playful')));
    await _tapStyleAction(tester, save);
    expect(tester.widget<TextField>(guidance).readOnly, isTrue);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(fixture.store.saves, isEmpty);

    final sessions = PostDeeAuthSessionStore.instance;
    sessions.signIn(
        AuthSession.authenticated(userId: 'owner-b', idToken: 'token-b'));
    await tester.pumpAndSettle();
    expect(find.byKey(_styleSheet), findsNothing);
    // The injected draft store retains this form across owner changes; style
    // ownership still changes, so the stale save must not write into its text.
    await _openStyle(tester);
    expect(tester.widget<TextField>(guidance).controller!.text, isEmpty);

    saveGate.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(_styleSheet), findsOneWidget,
        reason: 'An old owner save must not close the new owner modal');
    expect(tester.widget<TextField>(guidance).controller!.text, isEmpty);
    expect(
        tester
            .widget<ChoiceChip>(find
                .byKey(const ValueKey('uploader-ai-style-tone-direct_review')))
            .selected,
        isTrue);
    expect(fixture.store.saves.single.owner, 'owner-a');
    await _tapStyleAction(tester, find.text('ยกเลิก'));

    sessions.signIn(
        AuthSession.authenticated(userId: 'owner-a', idToken: 'token-a-new'));
    await tester.pumpAndSettle();
    await _openStyle(tester);
    expect(tester.widget<TextField>(guidance).controller!.text, isEmpty);
    expect(fixture.requests, isEmpty);
    expect(fixture.uploads, 0);
    expect(tester.takeException(), isNull);
    await _tapStyleAction(tester, find.text('ยกเลิก'));
  });

  testWidgets(
      'clearing advanced style examples does not commit staged guidance',
      (tester) async {
    final fixture = _Fixture();
    fixture.store.profiles['owner-a'] = const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(examples: ['ตัวอย่างส่วนตัว']));
    final guidance =
        find.byKey(const ValueKey('uploader-ai-guidance-field')).last;
    final save = find.byKey(const ValueKey('uploader-ai-style-save'));
    await _openAdvancedStyle(tester, fixture);
    await tester.enterText(guidance, 'คำแนะนำที่บันทึกไว้');
    await _tapStyleAction(tester, save);
    await _openStyle(tester);
    await tester.enterText(guidance, 'คำแนะนำชั่วคราวระหว่างลบตัวอย่าง');
    await _tapStyleAction(
        tester, find.byKey(const ValueKey('uploader-ai-style-clear')));
    expect(find.byKey(_styleSheet), findsOneWidget);
    expect(fixture.store.saves.last.profile.style.examples, isEmpty);
    expect(tester.widget<TextField>(guidance).controller!.text,
        'คำแนะนำชั่วคราวระหว่างลบตัวอย่าง');
    await _tapStyleAction(tester, find.text('ยกเลิก'));
    await _openStyle(tester);
    expect(tester.widget<TextField>(guidance).controller!.text,
        'คำแนะนำที่บันทึกไว้');
    expect(fixture.requests, isEmpty);
    expect(fixture.uploads, 0);
    await _tapStyleAction(tester, find.text('ยกเลิก'));
  });

  testWidgets('late confirmed learning reloads memory for the replacement clip',
      (tester) async {
    final fixture = _Fixture()..replacement = _video();
    final saveGate = Completer<void>();
    fixture.store.onSave = (_, __) => saveGate.future;
    await _showAiPanel(tester, fixture, select: 'TIKTOK');
    await _generate(tester);
    await _editAndNext(tester, 'ข้อความแก้ของคลิปแรก');
    await goToUploaderStep(tester, 0);
    final picker = find.byKey(const ValueKey('uploader-video-preview-picker'));
    await _show(tester, picker);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    saveGate.complete();
    await tester.pumpAndSettle();
    // The prior confirmed edit may finish storing for its owner. Reload its
    // committed profile rather than applying the stale save snapshot.
    expect(fixture.store.saves.single.profile.style.examples,
        ['ข้อความแก้ของคลิปแรก']);
    await goToUploaderStep(tester, 1);
    await _generate(tester);
    expect(
        fixture.requests.last.writingStyle!.examples, ['ข้อความแก้ของคลิปแรก']);
    expect(fixture.store.loads, ['owner-a', 'owner-a']);
  });

  testWidgets('owner switch clears the accepted learning baseline',
      (tester) async {
    final fixture = _Fixture();
    await _showAiPanel(tester, fixture, select: 'TIKTOK');
    await _generate(tester);
    PostDeeAuthSessionStore.instance.signIn(
        AuthSession.authenticated(userId: 'owner-b', idToken: 'token-b'));
    await tester.pumpAndSettle();
    await _editAndNext(tester, 'ข้อความแก้หลังเปลี่ยนบัญชี');
    // Review is where an edit would be remembered, so reaching it is what
    // makes "nothing saved" mean the baseline was cleared.
    expect(_review, findsOneWidget);
    expect(fixture.store.saves, isEmpty);
    expect(fixture.store.loads, ['owner-a', 'owner-b']);
  });

  testWidgets('style sheet scrolls on a small phone with larger text',
      (tester) async {
    final fixture = _Fixture()..textScale = 1.3;
    await _showAiPanel(tester, fixture);
    await tester.binding.setSurfaceSize(const Size(390, 760));
    await tester.pumpAndSettle();
    await _openStyle(tester);
    final save = find.byKey(const ValueKey('uploader-ai-style-save'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.byKey(_styleSheet), findsNothing);
    expect(fixture.store.saves, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('A to B to A cannot accept the first account generation result',
      (tester) async {
    final fixture = _Fixture()..resultGate = Completer<RealClipCaptionResult>();
    await _showAiPanel(tester, fixture, select: 'TIKTOK');
    await _generate(tester);
    final sessions = PostDeeAuthSessionStore.instance;
    sessions.signIn(
        AuthSession.authenticated(userId: 'owner-b', idToken: 'token-b'));
    sessions.signIn(
        AuthSession.authenticated(userId: 'owner-a', idToken: 'token-a-new'));
    fixture.resultGate!.complete(_aiResult());
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(_captionField)).controller!.text,
        isEmpty);
    await _editAndNext(tester, 'ข้อความของรอบบัญชีใหม่');
    expect(_review, findsOneWidget);
    expect(fixture.store.saves, isEmpty);
  });

  testWidgets('pending confirmed edit save disables another Generate',
      (tester) async {
    final fixture = _Fixture();
    final saveGate = Completer<void>();
    fixture.store.onSave = (_, __) => saveGate.future;
    await _showAiPanel(tester, fixture, select: 'TIKTOK');
    await _generate(tester);
    await _editAndNext(tester, 'ข้อความที่กำลังจำ');
    await goToUploaderStep(tester, 1);
    expect(
        tester
            .widget<PostDeeGradientButton>(find.byKey(_generateButton))
            .onPressed,
        isNull);
    expect(fixture.requests, hasLength(1));
    saveGate.complete();
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<PostDeeGradientButton>(find.byKey(_generateButton))
            .onPressed,
        isNotNull);
  });
}
