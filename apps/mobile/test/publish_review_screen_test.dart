import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/cover_image_processor.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_review_screen.dart';

void main() {
  final previewBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIHWP4z8DwHwAFgAI/ScLbtAAAAABJRU5ErkJggg==',
  );

  Future<void> pumpSummary(
    WidgetTester tester, {
    String videoName = 'seller-clip.mp4',
    String? previewImagePath,
    Uint8List? previewImageBytes,
    CoverEditorResult? coverResult,
    String? videoAspectLabel = '9:16',
    List<SocialPlatform> platforms = const [SocialPlatform.tiktok],
    Map<SocialPlatform, String> connectionDisplayNames = const {
      SocialPlatform.tiktok: '@seller',
    },
    PlatformPublishSettings platformSettings = const PlatformPublishSettings(),
    VoidCallback? onPreview,
    bool tiktokDraftCaptionIncluded = true,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PublishReviewSummary(
              videoName: videoName,
              caption: 'แคปชั่นขายสินค้า',
              platforms: platforms,
              platformSettings: platformSettings,
              connectionDisplayNames: connectionDisplayNames,
              scheduledAt: null,
              previewImagePath: previewImagePath,
              previewImageBytes: previewImageBytes,
              videoAspectLabel: videoAspectLabel,
              coverResult: coverResult,
              onPreview: onPreview,
              tiktokDraftCaptionIncluded: tiktokDraftCaptionIncluded,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a picker id clip name is left out of the summary',
      (tester) async {
    await pumpSummary(tester, videoName: '1000001709.mp4');
    expect(find.text('1000001709.mp4'), findsNothing);
    expect(find.text('แคปชั่นขายสินค้า'), findsOneWidget);
    await pumpSummary(tester, videoName: 'โปรเสื้อยืด.mp4');
    expect(find.text('โปรเสื้อยืด.mp4'), findsOneWidget);
  });

  testWidgets('a TikTok draft without its caption says so in review',
      (tester) async {
    const draft = PlatformPublishSettings(
        tiktokPublishMode: TikTokPublishMode.inboxDraft);
    await pumpSummary(tester,
        platformSettings: draft, tiktokDraftCaptionIncluded: false);
    final note =
        find.byKey(const ValueKey('publish-review-tiktok-draft-no-caption'));
    expect(note, findsOneWidget);
    expect(tester.widget<Text>(note).data,
        'แคปชั่นจะไม่ถูกส่งไปกับร่างใน TikTok เขียนแคปชั่นในแอป TikTok ตอนโพสต์');

    // A connection that keeps the caption, and Direct Post, say nothing.
    await pumpSummary(tester, platformSettings: draft);
    expect(note, findsNothing);
    await pumpSummary(tester,
        platformSettings: const PlatformPublishSettings(
          tiktokPublishMode: TikTokPublishMode.directPost,
        ),
        tiktokDraftCaptionIncluded: false);
    expect(note, findsNothing);
  });

  testWidgets('review shows the effective caption for each selected platform',
      (tester) async {
    await pumpSummary(tester,
        platforms: const [SocialPlatform.tiktok, SocialPlatform.youtubeShorts],
        connectionDisplayNames: const {
          SocialPlatform.tiktok: '@seller',
          SocialPlatform.youtubeShorts: 'Seller channel',
        },
        platformSettings: const PlatformPublishSettings(
          usePlatformCaptions: true,
          platformCaptions: {
            SocialPlatform.tiktok: 'ข้อความสำหรับ TikTok',
            SocialPlatform.youtubeShorts: 'ข้อความสำหรับ YouTube',
          },
        ));
    expect(find.byKey(const ValueKey('publish-review-caption-TIKTOK')),
        findsOneWidget);
    expect(find.text('ข้อความสำหรับ TikTok'), findsOneWidget);
    expect(find.text('ข้อความสำหรับ YouTube'), findsOneWidget);
    expect(find.text('แคปชั่นขายสินค้า'), findsNothing);
    expect(find.text('ชื่อวิดีโอ: ข้อความสำหรับ YouTube'), findsOneWidget);
  });

  testWidgets('YouTube review shows the title and every explicit answer',
      (tester) async {
    await pumpSummary(
      tester,
      platforms: const [SocialPlatform.youtubeShorts],
      connectionDisplayNames: const {
        SocialPlatform.youtubeShorts: 'Seller channel',
      },
      platformSettings: const PlatformPublishSettings(
        youtubeTitle: 'รีวิวสินค้าจากร้านเรา',
        youtubeVisibility: YouTubeVisibility.public,
        youtubeMadeForKids: true,
        youtubeContainsSyntheticMedia: false,
      ),
    );
    expect(find.text('ชื่อวิดีโอ: รีวิวสินค้าจากร้านเรา'), findsOneWidget);
    expect(find.text('สาธารณะ (Public)'), findsOneWidget);
    expect(find.text('สำหรับเด็ก: ใช่'), findsOneWidget);
    expect(
        find.text('ภาพหรือเสียงจาก AI ที่ดูเหมือนจริง: ไม่มี'), findsOneWidget);
    // The tick is gone (2026-11-15); the passive certification line stays.
    expect(find.textContaining('กฎชุมชน YouTube:'), findsNothing);
    expect(find.byKey(const ValueKey('publish-review-youtube-notice')),
        findsOneWidget);
    expect(find.textContaining('ลิขสิทธิ์หรือความเป็นส่วนตัว'), findsOneWidget);
    expect(find.textContaining('รวมถึงกฎชุมชน'), findsOneWidget);
  });

  testWidgets('YouTube review never presents unanswered choices as accepted',
      (tester) async {
    await pumpSummary(
      tester,
      platforms: const [SocialPlatform.youtubeShorts],
      connectionDisplayNames: const {
        SocialPlatform.youtubeShorts: 'Seller channel',
      },
    );
    expect(find.text('ชื่อวิดีโอ: แคปชั่นขายสินค้า'), findsOneWidget);
    expect(find.text('สำหรับเด็ก: ยังไม่ระบุ'), findsOneWidget);
    expect(find.text('ภาพหรือเสียงจาก AI ที่ดูเหมือนจริง: ยังไม่ระบุ'),
        findsOneWidget);
    expect(find.textContaining('กฎชุมชน YouTube:'), findsNothing);
    expect(find.text('ตั้งค่า YouTube ยังไม่ครบ'), findsOneWidget);
  });

  testWidgets('Instagram review distinguishes feed sharing from Reels only',
      (tester) async {
    for (final share in [true, false]) {
      await pumpSummary(
        tester,
        platforms: const [SocialPlatform.instagramReels],
        connectionDisplayNames: const {
          SocialPlatform.instagramReels: '@seller',
        },
        platformSettings: PlatformPublishSettings(instagramShareToFeed: share),
      );
      expect(
        find.text(
            share ? 'Reels + ฟีด' : 'Reels อย่างเดียว'),
        findsOneWidget,
      );
      expect(find.textContaining('Instagram ตั้งเป็นส่วนตัวรายโพสต์ไม่ได้'),
          findsOneWidget);
      expect(find.byKey(const ValueKey('publish-review-youtube-notice')),
          findsNothing);
    }
  });

  testWidgets('Meta review shows explicit AI answers and optional omissions',
      (tester) async {
    for (final answer in <bool?>[true, false, null]) {
      await pumpSummary(
        tester,
        platforms: const [
          SocialPlatform.instagramReels,
          SocialPlatform.facebookReels,
        ],
        connectionDisplayNames: const {
          SocialPlatform.instagramReels: '@seller.instagram',
          SocialPlatform.facebookReels: 'Seller Page',
        },
        platformSettings: PlatformPublishSettings(
          instagramIsAiGenerated: answer,
          facebookIsAiGenerated: answer,
          facebookPublishMode: FacebookPublishMode.publish,
        ),
      );
      final label = answer == null
          ? 'ยังไม่ระบุ (ไม่บังคับ)'
          : answer
              ? 'ใช่'
              : 'ไม่ใช่';
      expect(find.text('สร้างโดย AI: $label'), findsNWidgets(2));
      expect(find.text('@seller.instagram'), findsOneWidget);
      expect(find.text('Seller Page'), findsOneWidget);
      expect(find.text('เผยแพร่บนเพจ'), findsOneWidget);
      expect(find.byKey(const ValueKey('publish-review-unknown-outcome')),
          findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('TikTok Direct review retains every publishing declaration',
      (tester) async {
    await pumpSummary(
      tester,
      platformSettings: const PlatformPublishSettings(
        tiktokPublishMode: TikTokPublishMode.directPost,
        tiktokPrivacyLevel: TikTokPrivacyLevel.publicToEveryone,
        tiktokCreatorInfoRevision:
            'aabbccddeeff00112233445566778899aabbccddeeff00112233445566778899',
        tiktokAllowComment: true,
        tiktokAllowDuet: false,
        tiktokAllowStitch: true,
        tiktokBrandContentToggle: true,
        tiktokBrandOrganicToggle: false,
        tiktokIsAigc: true,
        tiktokMusicUsageConfirmed: true,
        tiktokBrandedContentPolicyConfirmed: true,
        tiktokVideoDurationSeconds: 12,
      ),
    );
    expect(find.text('ความคิดเห็น: เปิด, Duet: ปิด, Stitch: เปิด'),
        findsOneWidget);
    expect(find.text('โปรโมตแบรนด์ตนเอง: ไม่ใช่'), findsOneWidget);
    expect(find.text('เนื้อหาที่มีผู้สนับสนุน: ใช่'), findsOneWidget);
    expect(find.text('สร้างโดย AI: ใช่'), findsOneWidget);
    expect(find.text('ข้อกำหนดการใช้เพลง TikTok: ยืนยันแล้ว'), findsOneWidget);
    expect(
        find.text('นโยบายเนื้อหาที่มีผู้สนับสนุน: ยืนยันแล้ว'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('YouTube terms opens the mobile terms URL without accepting',
      (tester) async {
    MethodCall? launched;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (call) async {
        launched = call;
        return true;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/url_launcher'), null));
    await pumpSummary(
      tester,
      platforms: const [SocialPlatform.youtubeShorts],
      connectionDisplayNames: const {
        SocialPlatform.youtubeShorts: 'Seller channel',
      },
    );
    final terms = find.byKey(const ValueKey('publish-review-youtube-terms'));
    await tester.ensureVisible(terms);
    await tester.tap(terms);
    await tester.pumpAndSettle();
    expect(launched?.method, 'launch');
    expect((launched?.arguments as Map)['url'], 'https://m.youtube.com/terms');
    // Opening the terms does not answer anything for the member.
    expect(find.text('ภาพหรือเสียงจาก AI ที่ดูเหมือนจริง: ยังไม่ระบุ'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('YouTube terms failure gives a visible recovery message',
      (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (_) async => throw PlatformException(code: 'not_available'),
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/url_launcher'), null));
    await pumpSummary(
      tester,
      platforms: const [SocialPlatform.youtubeShorts],
      connectionDisplayNames: const {
        SocialPlatform.youtubeShorts: 'Seller channel',
      },
    );
    final terms = find.byKey(const ValueKey('publish-review-youtube-terms'));
    await tester.ensureVisible(terms);
    await tester.tap(terms);
    await tester.pumpAndSettle();
    expect(
        find.textContaining('เปิดข้อกำหนด YouTube ไม่สำเร็จ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('complete channel details fit a narrow phone with large text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData.fromView(tester.view).copyWith(
            textScaler: const TextScaler.linear(2),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: PublishReviewSummary(
                videoName: 'seller-clip.mp4',
                caption: 'แคปชั่นขายสินค้า',
                platforms: const [
                  SocialPlatform.youtubeShorts,
                  SocialPlatform.instagramReels,
                  SocialPlatform.facebookReels,
                ],
                platformSettings: PlatformPublishSettings(
                  youtubeTitle: '😀' * 100,
                  youtubeMadeForKids: false,
                  youtubeContainsSyntheticMedia: true,
                  facebookPublishMode: FacebookPublishMode.pageDraft,
                ),
                connectionDisplayNames: const {
                  SocialPlatform.youtubeShorts: 'Seller channel',
                  SocialPlatform.instagramReels: '@seller',
                  SocialPlatform.facebookReels: 'Seller page',
                },
                scheduledAt: null,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(
        find.byKey(const ValueKey('publish-review-youtube-terms')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('scheduled Facebook drafts keep the Page destination and quota wording',
      () {
    final outcome = publishReviewOutcomeFor(
      SocialPlatform.facebookReels,
      settings: const PlatformPublishSettings(
          facebookPublishMode: FacebookPublishMode.pageDraft),
      scheduledAt: DateTime(2026, 10, 20, 15, 30),
    );
    expect(outcome, contains('ส่งเข้าร่าง Facebook Page เวลา'));
    expect(outcome, contains('Facebook Page'));
    expect(outcome, contains('ส่งไปจริงและใช้เครดิตโพสต์'));
    expect(outcome, isNot(contains('เผยแพร่เวลา')));
    expect(publishReviewPlatformLabel(SocialPlatform.facebookReels),
        'Facebook Reels');
  });

  testWidgets('summary shows a real poster without claiming a custom cover',
      (tester) async {
    await pumpSummary(tester, previewImageBytes: previewBytes);

    final image = tester.widget<Image>(
      find.byKey(const ValueKey('publish-review-preview-image')),
    );
    expect(image.image, isA<MemoryImage>());
    expect((image.image as MemoryImage).bytes, orderedEquals(previewBytes));
    expect(
        find.byKey(const ValueKey('publish-review-cover-image')), findsNothing);
    expect(
        find.byKey(const ValueKey('publish-review-cover-time')), findsNothing);
    expect(find.textContaining('หน้าปกเลือกจากวินาทีที่'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('summary accepts an existing poster file as a fallback',
      (tester) async {
    final directory = Directory.systemTemp.createTempSync('postdee-review-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final poster = File('${directory.path}/poster.png')
      ..writeAsBytesSync(previewBytes);
    await pumpSummary(tester, previewImagePath: poster.path);

    final image = tester.widget<Image>(
      find.byKey(const ValueKey('publish-review-preview-image')),
    );
    expect(image.image, isA<FileImage>());
    expect((image.image as FileImage).file.path, poster.path);
    expect(
        find.byKey(const ValueKey('publish-review-cover-time')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('custom cover takes precedence over the clip poster',
      (tester) async {
    final coverBytes = Uint8List.fromList(previewBytes);
    final cover = CoverEditorResult(
      localImagePath: 'custom-cover.png',
      sizeBytes: coverBytes.length,
      design: const CoverDesign(coverFrameTimeMs: 3200),
      imageBytes: coverBytes,
    );
    await pumpSummary(
      tester,
      previewImageBytes: previewBytes,
      previewImagePath: 'poster.png',
      coverResult: cover,
    );

    final image = tester.widget<Image>(
      find.byKey(const ValueKey('publish-review-cover-image')),
    );
    expect((image.image as MemoryImage).bytes, same(coverBytes));
    expect(find.byKey(const ValueKey('publish-review-preview-image')),
        findsNothing);
    expect(find.text('หน้าปกเลือกจากวินาทีที่ 3.2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('summary hides the aspect label when dimensions are unknown',
      (tester) async {
    await pumpSummary(tester, videoAspectLabel: null);
    expect(find.text('9:16'), findsNothing);

    await pumpSummary(tester, videoAspectLabel: '  ');
    expect(find.text('9:16'), findsNothing);

    await pumpSummary(tester, videoAspectLabel: '16:9');
    expect(find.text('16:9'), findsOneWidget);
    expect(find.text('9:16'), findsNothing);
  });

  testWidgets('empty destinations have a specific selection warning',
      (tester) async {
    await pumpSummary(tester, platforms: const []);
    expect(
      find.text('ยังไม่ได้เลือกช่องทาง กลับไปเลือกก่อนโพสต์'),
      findsOneWidget,
    );
    expect(find.textContaining('ของบางช่องทางไม่ได้'), findsNothing);

    await pumpSummary(
      tester,
      platforms: const [SocialPlatform.shopeeVideo],
      connectionDisplayNames: const {SocialPlatform.shopeeVideo: 'seller'},
    );
    expect(
      find.text(
          'ยังตรวจรูปแบบเผยแพร่ของบางช่องทางไม่ได้ กรุณากลับไปเลือกช่องทางอีกครั้ง'),
      findsOneWidget,
    );
    expect(find.textContaining('ยังไม่ได้เลือกช่องทาง'), findsNothing);
  });

  test('shared confirmation gate preserves destination and account checks', () {
    const settings = PlatformPublishSettings();
    expect(
      publishReviewCanConfirm(
        platforms: const [SocialPlatform.tiktok],
        platformSettings: settings,
        connectionDisplayNames: const {SocialPlatform.tiktok: '@seller'},
      ),
      isTrue,
    );
    expect(
      publishReviewCanConfirm(
        platforms: const [],
        platformSettings: settings,
        connectionDisplayNames: const {},
      ),
      isFalse,
    );
    expect(
      publishReviewCanConfirm(
        platforms: const [SocialPlatform.tiktok],
        platformSettings: settings,
        connectionDisplayNames: const {SocialPlatform.tiktok: '  '},
      ),
      isFalse,
    );
    expect(
      publishReviewCanConfirm(
        platforms: const [SocialPlatform.tiktok],
        platformSettings: const PlatformPublishSettings(
          tiktokPublishMode: TikTokPublishMode.directPost,
        ),
        connectionDisplayNames: const {SocialPlatform.tiktok: '@seller'},
      ),
      isFalse,
    );
    expect(
      publishReviewCanConfirm(
        platforms: const [SocialPlatform.youtubeShorts],
        platformSettings: settings,
        connectionDisplayNames: const {
          SocialPlatform.youtubeShorts: 'PostDee Channel',
        },
      ),
      isFalse,
    );
    expect(
      publishReviewCanConfirm(
        platforms: const [SocialPlatform.shopeeVideo],
        platformSettings: settings,
        connectionDisplayNames: const {SocialPlatform.shopeeVideo: 'seller'},
      ),
      isFalse,
    );
  });

  testWidgets('embedded summary has no route or duplicate confirmation',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PublishReviewSummary(
              videoName: 'seller-clip.mp4',
              caption: 'แคปชั่นขายสินค้า',
              platforms: [SocialPlatform.tiktok],
              connectionDisplayNames: {SocialPlatform.tiktok: '@seller'},
              scheduledAt: null,
            ),
          ),
        ),
      ),
    );

    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(ListView), findsNothing);
    expect(find.byKey(const ValueKey('publish-review-confirm')), findsNothing);
    expect(find.text('ตั้งเวลา'), findsOneWidget);
    expect(find.text('ลายน้ำร้าน'), findsNothing);
    expect(find.textContaining('ส่งเป็นร่างเข้า TikTok'), findsOneWidget);
  });

  testWidgets('hiding schedule keeps provider timing without watermark details',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PublishReviewSummary(
              videoName: 'seller-clip.mp4',
              caption: 'แคปชั่นขายสินค้า',
              platforms: const [SocialPlatform.tiktok],
              connectionDisplayNames: const {SocialPlatform.tiktok: '@seller'},
              scheduledAt: DateTime(2026, 8, 15, 18, 30),
              showSchedule: false,
            ),
          ),
        ),
      ),
    );

    expect(find.text('ตั้งเวลา'), findsNothing);
    expect(find.text('ลายน้ำร้าน'), findsNothing);
    expect(find.text('ปิด · TikTok ไม่รับลายน้ำ PostDee'), findsNothing);
    expect(find.byIcon(Icons.branding_watermark_outlined), findsNothing);
    expect(find.textContaining('ส่งเข้าร่าง TikTok เวลา'), findsOneWidget);
    expect(find.textContaining('ส่งไปจริงและใช้เครดิตโพสต์'), findsOneWidget);
  });

  testWidgets('summary previews the clip while retaining platform editing',
      (tester) async {
    var previews = 0;
    var platformEdits = 0;
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PublishReviewSummary(
                videoName: 'seller-clip.mp4',
                caption: 'แคปชั่นขายสินค้า',
                platforms: const [SocialPlatform.tiktok],
                connectionDisplayNames: const {
                  SocialPlatform.tiktok: '@seller'
                },
                scheduledAt: null,
                onPreview: () => previews += 1,
                onEditPlatforms: () => platformEdits += 1,
              ),
            ),
          ),
        ),
      );

      final preview = find.byKey(const ValueKey('publish-review-preview'));
      final thumbnail = find.byKey(const ValueKey('publish-review-thumbnail'));
      expect(find.text('พรีวิว'), findsOneWidget);
      expect(find.text('แก้คลิป'), findsNothing);
      expect(find.byKey(const ValueKey('publish-review-edit-video')),
          findsNothing);
      expect(find.byKey(const ValueKey('publish-review-edit-caption')),
          findsNothing);
      expect(find.text('แก้ไข'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^ดูตัวอย่างคลิป')), findsOneWidget);
      expect(tester.getTopLeft(preview).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(thumbnail).dy));
      await tester.tap(preview);
      expect(previews, 1);
      await tester.tap(thumbnail);
      expect(previews, 2);
      final edit = find.byKey(const ValueKey('publish-review-edit-platforms'));
      await tester.ensureVisible(edit);
      await tester.tap(edit);
      expect(platformEdits, 1);
      expect(find.byType(PublishReviewScreen), findsNothing);
      expect(
          find.byKey(const ValueKey('publish-review-confirm')), findsNothing);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets(
      'summary keeps preview visible but disabled without a clip action',
      (tester) async {
    for (final videoName in ['', 'seller-clip.mp4']) {
      await pumpSummary(tester, videoName: videoName);
      final preview = find.byKey(const ValueKey('publish-review-preview'));
      expect(find.text('พรีวิว'), findsOneWidget);
      expect(tester.widget<TextButton>(preview).onPressed, isNull);
      expect(
          find.byKey(const ValueKey('publish-review-thumbnail')), findsNothing);
      expect(find.byKey(const ValueKey('publish-review-edit-video')),
          findsNothing);
      expect(find.byKey(const ValueKey('publish-review-edit-caption')),
          findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('preview and channel editing fit narrow phones with large text',
      (tester) async {
    var previews = 0;
    var platformEdits = 0;
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData.fromView(tester.view).copyWith(
            textScaler: const TextScaler.linear(2),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: PublishReviewSummary(
                videoName: 'seller-clip-with-a-very-long-name.mp4',
                caption: 'แคปชั่นขายสินค้าที่ยาวเพื่อทดสอบหน้าจอขนาดเล็ก',
                platforms: const [SocialPlatform.tiktok],
                connectionDisplayNames: const {
                  SocialPlatform.tiktok: '@postdee-long-seller-account',
                },
                scheduledAt: DateTime(2026, 8, 15, 18, 30),
                onPreview: () => previews += 1,
                onEditPlatforms: () => platformEdits += 1,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final key in [
      'publish-review-preview',
      'publish-review-edit-platforms',
    ]) {
      final action = find.byKey(ValueKey(key));
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
    expect(previews, 1);
    expect(platformEdits, 1);
  });

  testWidgets('standalone review still returns explicit confirmation',
      (tester) async {
    bool? confirmed;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                confirmed = await Navigator.of(context).push<bool>(
                  MaterialPageRoute<bool>(
                    builder: (_) => const PublishReviewScreen(
                      videoName: 'seller-clip.mp4',
                      caption: 'แคปชั่นขายสินค้า',
                      platforms: [SocialPlatform.tiktok],
                      connectionDisplayNames: {
                        SocialPlatform.tiktok: '@seller',
                      },
                      scheduledAt: null,
                    ),
                  ),
                );
              },
              child: const Text('เปิดตรวจทาน'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('เปิดตรวจทาน'));
    await tester.pumpAndSettle();
    expect(confirmed, isNull);
    await tester.tap(find.byKey(const ValueKey('publish-review-confirm')));
    await tester.pumpAndSettle();

    expect(confirmed, isTrue);
    expect(find.byType(PublishReviewScreen), findsNothing);
    expect(find.text('เปิดตรวจทาน'), findsOneWidget);
  });

  testWidgets('shows the current publish outcome for all four destinations',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PublishReviewScreen(
          videoName: 'seller-clip.mp4',
          caption: 'แคปชั่นขายสินค้า',
          platforms: [
            SocialPlatform.tiktok,
            SocialPlatform.youtubeShorts,
            SocialPlatform.instagramReels,
            SocialPlatform.facebookReels,
          ],
          platformSettings: PlatformPublishSettings(
            youtubeTitle: 'คลิปขายสินค้า',
            youtubeMadeForKids: false,
            youtubeContainsSyntheticMedia: false,
            facebookPublishMode: FacebookPublishMode.pageDraft,
          ),
          connectionDisplayNames: {
            SocialPlatform.tiktok: '@seller',
            SocialPlatform.youtubeShorts: 'PostDee Channel',
            SocialPlatform.instagramReels: '@postdee.shop',
            SocialPlatform.facebookReels: 'PostDee Page',
          },
          scheduledAt: null,
        ),
      ),
    );

    expect(
      find.textContaining('ส่งเป็นร่างเข้า TikTok'),
      findsOneWidget,
    );
    expect(find.textContaining('ส่งไปจริงและใช้เครดิตโพสต์'), findsNWidgets(2));
    expect(find.text('ส่วนตัว (Private)'), findsOneWidget);
    expect(find.text('Reels + ฟีด'), findsOneWidget);
    expect(find.text('Facebook Reels'), findsOneWidget);
    expect(find.text('@seller'), findsOneWidget);
    expect(find.text('PostDee Channel'), findsOneWidget);
    expect(find.textContaining('เก็บเป็นร่างบนเพจ'), findsOneWidget);

    final confirm = tester.widget<FilledButton>(
      find.byKey(const ValueKey('publish-review-confirm')),
    );
    expect(confirm.onPressed, isNotNull);
  });

  testWidgets('shows the exact YouTube and Facebook choices', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PublishReviewScreen(
          videoName: 'seller-clip.mp4',
          caption: 'แคปชั่นขายสินค้า',
          platforms: [
            SocialPlatform.youtubeShorts,
            SocialPlatform.facebookReels,
          ],
          platformSettings: PlatformPublishSettings(
            youtubeTitle: 'คลิปขายสินค้า',
            youtubeVisibility: YouTubeVisibility.unlisted,
            youtubeMadeForKids: false,
            youtubeContainsSyntheticMedia: true,
            facebookPublishMode: FacebookPublishMode.publish,
          ),
          connectionDisplayNames: {
            SocialPlatform.youtubeShorts: 'PostDee Channel',
            SocialPlatform.facebookReels: 'PostDee Page',
          },
          scheduledAt: null,
        ),
      ),
    );

    expect(find.text('ไม่เป็นสาธารณะ (Unlisted)'), findsOneWidget);
    expect(find.text('ชื่อวิดีโอ: คลิปขายสินค้า'), findsOneWidget);
    expect(find.text('สำหรับเด็ก: ไม่ใช่'), findsOneWidget);
    expect(find.text('ภาพหรือเสียงจาก AI ที่ดูเหมือนจริง: มี'), findsOneWidget);
    expect(find.text('เผยแพร่บนเพจ'), findsOneWidget);
  });

  testWidgets('blocks unsupported TikTok direct mode', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PublishReviewScreen(
          videoName: 'seller-clip.mp4',
          caption: 'แคปชั่นขายสินค้า',
          platforms: [SocialPlatform.tiktok],
          platformSettings: PlatformPublishSettings(
            tiktokPublishMode: TikTokPublishMode.directPost,
          ),
          connectionDisplayNames: {
            SocialPlatform.tiktok: '@seller',
          },
          scheduledAt: null,
        ),
      ),
    );

    expect(find.text('ตั้งค่า TikTok ยังไม่ครบ'), findsOneWidget);
    final confirm = tester.widget<FilledButton>(
      find.byKey(const ValueKey('publish-review-confirm')),
    );
    expect(confirm.onPressed, isNull);
  });

  testWidgets('blocks incomplete YouTube compliance answers', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PublishReviewScreen(
          videoName: 'seller-clip.mp4',
          caption: 'แคปชั่นขายสินค้า',
          platforms: [SocialPlatform.youtubeShorts],
          connectionDisplayNames: {
            SocialPlatform.youtubeShorts: 'PostDee Channel',
          },
          scheduledAt: null,
        ),
      ),
    );

    expect(find.text('ตั้งค่า YouTube ยังไม่ครบ'), findsOneWidget);
    final confirm = tester.widget<FilledButton>(
      find.byKey(const ValueKey('publish-review-confirm')),
    );
    expect(confirm.onPressed, isNull);
  });

  testWidgets('uses send-to-draft wording for a scheduled provider draft',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PublishReviewScreen(
          videoName: 'seller-clip.mp4',
          caption: 'แคปชั่นขายสินค้า',
          platforms: const [SocialPlatform.tiktok],
          connectionDisplayNames: const {
            SocialPlatform.tiktok: '@seller',
          },
          scheduledAt: DateTime(2026, 8, 15, 18, 30),
        ),
      ),
    );

    expect(find.textContaining('ส่งเข้าร่าง TikTok เวลา'), findsOneWidget);
    expect(find.textContaining('เผยแพร่เวลา'), findsNothing);
  });

  testWidgets('blocks confirmation when a destination has no known outcome',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PublishReviewScreen(
          videoName: 'seller-clip.mp4',
          caption: 'แคปชั่นขายสินค้า',
          platforms: [SocialPlatform.shopeeVideo],
          connectionDisplayNames: {
            SocialPlatform.shopeeVideo: 'seller-1',
          },
          scheduledAt: null,
        ),
      ),
    );

    expect(find.text('ยังไม่ทราบรูปแบบเผยแพร่'), findsOneWidget);
    expect(
      find.text(
        'ยังตรวจรูปแบบเผยแพร่ของบางช่องทางไม่ได้ กรุณากลับไปเลือกช่องทางอีกครั้ง',
      ),
      findsOneWidget,
    );

    final confirm = tester.widget<FilledButton>(
      find.byKey(const ValueKey('publish-review-confirm')),
    );
    expect(confirm.onPressed, isNull);
  });

  testWidgets('blocks confirmation when target account identity is missing',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PublishReviewScreen(
          videoName: 'seller-clip.mp4',
          caption: 'แคปชั่นขายสินค้า',
          platforms: [SocialPlatform.tiktok],
          scheduledAt: null,
        ),
      ),
    );

    expect(find.text('ยังตรวจบัญชีของช่องทางนี้ไม่ได้'), findsOneWidget);
    expect(find.textContaining('รีเฟรชหรือเชื่อมต่ออีกครั้ง'), findsOneWidget);
    final confirm = tester.widget<FilledButton>(
      find.byKey(const ValueKey('publish-review-confirm')),
    );
    expect(confirm.onPressed, isNull);
  });

  testWidgets('summary remains readable on a narrow phone with large text',
      (tester) async {
    tester.view.physicalSize = const Size(393, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData.fromView(tester.view).copyWith(
            textScaler: const TextScaler.linear(2),
          ),
          child: PublishReviewScreen(
            videoName: 'seller-clip-with-a-very-long-name.mp4',
            caption: 'แคปชั่นขายสินค้าที่ยาวเพื่อทดสอบหน้าจอขนาดเล็ก',
            platforms: const [SocialPlatform.tiktok],
            connectionDisplayNames: const {
              SocialPlatform.tiktok: '@postdee-long-seller-account',
            },
            scheduledAt: DateTime(2026, 8, 15, 18, 30),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.fling(
      find.byType(ListView),
      const Offset(0, -1400),
      1200,
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('ตั้งเวลา'), findsOneWidget);
    expect(find.text('ลายน้ำร้าน'), findsNothing);
    expect(
        find.byKey(const ValueKey('publish-review-confirm')), findsOneWidget);
  });

  group('per-channel times', () {
    final facebookAt = DateTime(2026, 11, 15, 18, 30);
    const settings = PlatformPublishSettings(
      facebookPublishMode: FacebookPublishMode.pageDraft,
    );
    const identities = {
      SocialPlatform.tiktok: '@seller',
      SocialPlatform.facebookReels: 'PostDee Page',
    };

    String outcomeOf(WidgetTester tester, SocialPlatform platform) => tester
        .widget<Text>(find.descendant(
            of: find.byKey(
                ValueKey('publish-review-outcome-${platform.apiValue}')),
            matching: find.byType(Text)))
        .data!;

    Future<void> pump(WidgetTester tester,
        {DateTime? scheduledAt,
        Map<SocialPlatform, DateTime?>? platformScheduledAt}) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PublishReviewSummary(
              videoName: 'seller-clip.mp4',
              caption: 'แคปชั่นขายสินค้า',
              platforms: const [
                SocialPlatform.tiktok,
                SocialPlatform.facebookReels,
              ],
              platformSettings: settings,
              connectionDisplayNames: identities,
              scheduledAt: scheduledAt,
              platformScheduledAt: platformScheduledAt,
              showSchedule: false,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('each channel outcome follows its own time', (tester) async {
      await pump(tester, platformScheduledAt: {
        SocialPlatform.tiktok: null,
        SocialPlatform.facebookReels: facebookAt.toUtc(),
      });
      expect(outcomeOf(tester, SocialPlatform.facebookReels),
          'ส่งเข้าร่าง Facebook Page เวลา 15 พ.ย. 18:30 น. ส่งไปจริงและใช้เครดิตโพสต์');
      expect(outcomeOf(tester, SocialPlatform.tiktok),
          'ส่งเป็นร่างเข้า TikTok ส่งไปจริงและใช้เครดิตโพสต์');
      expect(find.byKey(const ValueKey('publish-review-unknown-outcome')),
          findsNothing);
    });

    testWidgets('a post-now channel ignores the shared time', (tester) async {
      await pump(tester, scheduledAt: facebookAt, platformScheduledAt: {
        SocialPlatform.tiktok: facebookAt.toUtc(),
        SocialPlatform.facebookReels: null,
      });
      expect(outcomeOf(tester, SocialPlatform.facebookReels),
          'เก็บเป็นร่างบนเพจ Facebook ส่งไปจริงและใช้เครดิตโพสต์');
      expect(outcomeOf(tester, SocialPlatform.tiktok),
          startsWith('ส่งเข้าร่าง TikTok เวลา 15 พ.ย. 18:30 น.'));
    });

    testWidgets('without per-channel times the shared time applies',
        (tester) async {
      await pump(tester, scheduledAt: facebookAt);
      expect(outcomeOf(tester, SocialPlatform.facebookReels),
          startsWith('ส่งเข้าร่าง Facebook Page เวลา 15 พ.ย. 18:30 น.'));
      expect(outcomeOf(tester, SocialPlatform.tiktok),
          startsWith('ส่งเข้าร่าง TikTok เวลา 15 พ.ย. 18:30 น.'));
    });

    test('the confirm rule reads each channel time', () {
      final times = {
        SocialPlatform.tiktok: null,
        SocialPlatform.facebookReels: facebookAt.toUtc(),
      };
      expect(
          publishReviewTimeFor(SocialPlatform.facebookReels,
              scheduledAt: null, platformScheduledAt: times),
          facebookAt.toUtc());
      expect(
          publishReviewTimeFor(SocialPlatform.tiktok,
              scheduledAt: facebookAt, platformScheduledAt: times),
          isNull);
      // A channel missing from the map keeps the shared time.
      expect(
          publishReviewTimeFor(SocialPlatform.youtubeShorts,
              scheduledAt: facebookAt, platformScheduledAt: times),
          facebookAt);
      expect(
          publishReviewCanConfirm(
            platforms: const [
              SocialPlatform.tiktok,
              SocialPlatform.facebookReels,
            ],
            platformSettings: settings,
            connectionDisplayNames: identities,
            platformScheduledAt: times,
          ),
          isTrue);
      expect(
          publishReviewCanConfirm(
            platforms: const [
              SocialPlatform.tiktok,
              SocialPlatform.shopeeVideo,
            ],
            platformSettings: settings,
            connectionDisplayNames: const {
              ...identities,
              SocialPlatform.shopeeVideo: 'seller-1',
            },
            platformScheduledAt: {
              ...times,
              SocialPlatform.shopeeVideo: facebookAt.toUtc(),
            },
          ),
          isFalse);
    });
  });
}
