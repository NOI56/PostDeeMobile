import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/platforms/social_platform_kinds.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/uploader_localizations.dart';
import 'package:postdee_mobile/features/uploader/video_trim_localizations.dart';

Future<BuildContext> _context(WidgetTester tester, String language) async {
  late BuildContext result;
  await tester.pumpWidget(MaterialApp(
    locale: Locale(language),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate
    ],
    home: Builder(builder: (context) {
      result = context;
      return const SizedBox();
    }),
  ));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('known step zero copy is English at presentation time',
      (tester) async {
    final context = await _context(tester, 'en');
    expect(uploaderUsesThai(context), isFalse);
    for (final entry in const {
      'สร้างโพสต์ใหม่': 'Create post',
      'เลือกวิดีโอ': 'Choose a video',
      'เลือกหน้าปก': 'Choose cover',
      'เปลี่ยนหน้าปก': 'Change cover',
      'ดูคลิป': 'Watch',
      'เลือกวิดีโอจากเครื่องก่อน': 'Choose a video from your device first.',
      'เครดิตโพสต์คงเหลือ': 'Post credits remaining',
    }.entries) {
      expect(localizeUploaderMessage(context, entry.key), entry.value);
    }
  });

  testWidgets('strict wizard chrome keeps indexes and recognizes completion',
      (tester) async {
    final context = await _context(tester, 'en');
    // The number is the step's place: channels come first, the clip second.
    expect(localizeUploaderMessage(context, 'ขั้นตอนที่ 1 จาก 4 · เลือกช่องทาง'),
        'Step 1 of 4 · Choose channels');
    expect(localizeUploaderMessage(context, 'ขั้นตอนที่ 2 จาก 4 · เลือกคลิป'),
        'Step 2 of 4 · Choose video');
    expect(
        localizeUploaderMessage(
            context, 'ขั้นตอนที่ 4 จาก 4 · ตรวจทาน เสร็จแล้ว'),
        'Step 4 of 4 · Review · Completed');
    expect(localizeUploaderMessage(context, 'ฉบับร่าง (23)'), 'Drafts (23)');
    expect(localizeUploaderMessage(context, 'ถัดไป: เลือกคลิป'), 'Next: Video');
    expect(localizeUploaderMessage(context, 'ถัดไป: เขียนแคปชั่น'),
        'Next: Caption');
  });

  testWidgets(
      'legacy picker failure hides provider details without changing user data',
      (tester) async {
    final context = await _context(tester, 'en');
    const details = 'provider-code-42\nเลือกคลิป · /raw/คลิปของฉัน.mp4';
    expect(localizeUploaderMessage(context, 'เลือกวิดีโอไม่ได้: $details'),
        'Could not select the video. Please try again.');
    expect(localizeUploaderMessage(context, details), details);
  });

  testWidgets('known duration limits retain their original numeric values',
      (tester) async {
    final context = await _context(tester, 'en');
    expect(
        localizeUploaderMessage(context,
            'TikTok ต้องใช้คลิปยาวไม่เกิน 1 นาที 1 วินาที จึงโพสต์ช่องทางนี้ไม่ได้'),
        'TikTok requires a video no longer than 1 minute 1 second. This video cannot be posted to this channel.');
    expect(
        localizeUploaderMessage(
            context, 'TikTok ต้องใช้คลิปยาวไม่เกิน 37 วินาที'),
        'TikTok requires a video no longer than 37 seconds');
  });

  testWidgets(
      'recovery translates its known status and shows no post ID',
      (tester) async {
    final context = await _context(tester, 'en');
    expect(
        localizeUploaderMessage(context,
            'โพสต์นี้ส่งไปก่อนแล้ว จึงไม่ส่งซ้ำ ร่างยังอยู่ในเครื่อง\nส่งสำเร็จ'),
        'This post was already sent earlier, so it was not sent again. The draft is still on this device.\nSent');
  });

  testWidgets(
      'unknown strings remain raw and Thai fallback preserves known source copy',
      (tester) async {
    final context = await _context(tester, 'en');
    for (final raw in const [
      'customer caption แคปชั่นเดิม',
      'เลือกคลิป.mp4',
      'prefix เลือกวิดีโอจากเครื่องก่อน',
      'ขั้นตอนที่ 1 จาก 5 · เลือกคลิป',
      'ขั้นตอนที่ 1 จาก 4 · ตรวจทาน',
      'ฉบับร่าง (name)',
      'โพสต์นี้ส่งไปก่อนแล้ว จึงไม่ส่งซ้ำ ร่างยังอยู่ในเครื่อง\nunknown-status'
    ]) {
      expect(localizeUploaderMessage(context, raw), raw);
    }
    final thai = await _context(tester, 'th');
    expect(uploaderUsesThai(thai), isTrue);
    expect(localizeUploaderMessage(thai, 'สร้างโพสต์ใหม่'), 'สร้างโพสต์ใหม่');
  });

  testWidgets(
      'draft dialogs, storage errors and quota lifecycle use agreed copy',
      (tester) async {
    final context = await _context(tester, 'en');
    for (final entry in const {
      'เก็บโพสต์นี้ไว้ไหม?': 'Keep this post?',
      'แก้ไขต่อ': 'Keep editing',
      'ออกโดยไม่บันทึก': 'Leave without saving',
      'บันทึกและออก': 'Save and exit',
      'ลบฉบับร่างนี้?': 'Delete this draft?',
      'สำเนาคลิปและหน้าปกในฉบับร่างนี้จะถูกลบ คลิปต้นฉบับในเครื่องของคุณยังอยู่':
          'The copy of the video and cover kept in this draft will be deleted. The original video on your phone stays.',
      'ไฟล์คลิปนี้ใช้ไม่ได้ ลองเลือกคลิปอื่น':
          "This video file can't be used. Choose another video.",
      'เลือกคลิปจากเครื่องก่อนเลือกหน้าปก':
          'Choose a video from your phone before choosing the cover.',
      'บันทึกร่างไม่สำเร็จ ตรวจสอบพื้นที่ว่างในเครื่อง':
          'Could not save the draft. Check the free space on this device.',
      'บันทึกร่างในเครื่องไม่สำเร็จ':
          'Could not save the draft on this device.',
      'คุณเข้าสู่ระบบ PostDee ด้วยบัญชีอื่นแล้ว กรุณาปิดแล้วเปิดรายการฉบับร่างอีกครั้ง':
          "You're signed in to a different PostDee account now. Please reopen Drafts.",
      'กำลังอ่านความยาวคลิป...': 'Reading video duration...',
      'ยังอ่านความยาวคลิปไม่ได้ จะตรวจซ้ำก่อนส่ง':
          'Video duration is not available yet. It will be checked again before sending.',
      'กำลังโหลดเครดิตโพสต์...': 'Loading post credits...',
      'โหลดเครดิตโพสต์ไม่สำเร็จ': 'Could not load post credits.',
      'โหลดเครดิตโพสต์อีกครั้ง': 'Reload post credits',
      'ยืนยันเบอร์เพื่อรับเครดิตโพสต์ฟรี':
          'Verify your phone number to get free post credits',
    }.entries) {
      expect(localizeUploaderMessage(context, entry.key), entry.value);
    }
  });

  testWidgets(
      'all four wizard labels retain their exact index and completion state',
      (tester) async {
    final context = await _context(tester, 'en');
    // In the order the seller walks the steps.
    const titles = ['เลือกช่องทาง', 'เลือกคลิป', 'เขียนแคปชั่น', 'ตรวจทาน'];
    const english = [
      'Choose channels',
      'Choose video',
      'Write caption',
      'Review'
    ];
    for (var index = 0; index < titles.length; index++) {
      for (final completed in [false, true]) {
        final raw =
            'ขั้นตอนที่ ${index + 1} จาก 4 · ${titles[index]}${completed ? ' เสร็จแล้ว' : ''}';
        expect(localizeUploaderMessage(context, raw),
            'Step ${index + 1} of 4 · ${english[index]}${completed ? ' · Completed' : ''}');
      }
    }
  });

  testWidgets(
      'draft counts, channel grammar and frame clocks preserve captures',
      (tester) async {
    final context = await _context(tester, 'en');
    for (final count in ['0', '1', '23', '0007']) {
      expect(localizeUploaderMessage(context, 'ฉบับร่าง ($count)'),
          'Drafts ($count)');
      expect(localizeUploaderMessage(context, '$count ช่องทาง · เก็บในเครื่อง'),
          '$count ${count == '1' ? 'channel' : 'channels'} · Stored on this device');
    }
    for (final clock in ['00:00', '12:34', '01:02:03', '123:45:59']) {
      expect(localizeUploaderMessage(context, 'เลือกเฟรมที่ $clock'),
          'Selected frame at $clock');
    }
  });

  testWidgets(
      'duration family translates only exact known bases and known suffixes',
      (tester) async {
    final context = await _context(tester, 'en');
    const limits = {
      'TikTok ต้องใช้คลิปยาวไม่เกิน 1 วินาที':
          'TikTok requires a video no longer than 1 second',
      'TikTok ต้องใช้คลิปยาวไม่เกิน 2 วินาที':
          'TikTok requires a video no longer than 2 seconds',
      'TikTok ต้องใช้คลิปยาวไม่เกิน 1 นาที':
          'TikTok requires a video no longer than 1 minute',
      'TikTok ต้องใช้คลิปยาวไม่เกิน 10 นาที':
          'TikTok requires a video no longer than 10 minutes',
      'TikTok ต้องใช้คลิปยาวไม่เกิน 3 นาที 15 วินาที':
          'TikTok requires a video no longer than 3 minutes 15 seconds',
      'YouTube Shorts ต้องใช้คลิปยาวไม่เกิน 3 นาที':
          'YouTube Shorts requires a video no longer than 3 minutes',
      'Instagram Reels ต้องใช้คลิปยาวตั้งแต่ 3 วินาทีถึง 15 นาที':
          'Instagram Reels requires a video from 3 seconds to 15 minutes long',
      'Facebook Reels ต้องใช้คลิปยาวตั้งแต่ 3 วินาทีถึง 1 นาที 30 วินาที':
          'Facebook Reels requires a video from 3 seconds to 1 minute 30 seconds long',
    };
    const suffixes = {
      '': '',
      ' จึงโพสต์ช่องทางนี้ไม่ได้':
          '. This video cannot be posted to this channel.',
      ' กรุณายกเลิกช่องทางนี้หรือเลือกคลิปใหม่':
          '. Deselect this channel or choose another video.',
      ' เลือก “ตัดคลิปให้พอดี” หรือ “แบ่งเป็นหลายตอน” ด้านล่าง หรือเลือกคลิปใหม่':
          '. Choose “Trim video to fit” or “Split into parts” below, or choose another video.',
      ' เลือก “ตัดคลิปให้พอดี” ด้านล่าง หรือเลือกคลิปใหม่':
          '. Choose “Trim video to fit” below, or choose another video.',
      ' เลือก “แบ่งเป็นหลายตอน” ด้านล่าง หรือเลือกคลิปใหม่':
          '. Choose “Split into parts” below, or choose another video.',
      ' กรุณาตรวจรายการเดิมก่อนเริ่มรายการโพสต์ใหม่':
          '. Check the original submission before starting a new post request.',
    };
    for (final base in limits.entries) {
      for (final suffix in suffixes.entries) {
        expect(localizeUploaderMessage(context, '${base.key}${suffix.key}'),
            '${base.value}${suffix.value}');
      }
    }
  });

  testWidgets('a reminder channel is named in its own length message',
      (tester) async {
    for (final language in ['th', 'en', 'vi', 'tl', 'ja', 'es', 'pt']) {
      final context = await _context(tester, language);
      for (final platform in const [
        SocialPlatform.instagramPersonal,
        SocialPlatform.facebookProfile,
        SocialPlatform.facebookGroup,
      ]) {
        final problem = validatePlatformVideoDuration(
            platform: platform, durationSeconds: 1000)!;
        for (final suffix in const [
          '',
          ' กรุณายกเลิกช่องทางนี้หรือเลือกคลิปใหม่',
        ]) {
          final message =
              localizeUploaderMessage(context, '${problem.message}$suffix');
          expect(message, contains(platform.localizedLabel(language)),
              reason: language);
          expect(message, isNot(contains('Reels')), reason: language);
          expect(RegExp('[ก-๙]').hasMatch(message), language == 'th',
              reason: '$language: $message');
        }
      }
    }
  });

  testWidgets(
      'the clip step names the long-clip tiles by their titles in every '
      'language', (tester) async {
    const base = 'Threads ต้องใช้คลิปยาวไม่เกิน 5 นาที';
    for (final language in ['th', 'en', 'vi', 'tl', 'ja', 'es', 'pt']) {
      final context = await _context(tester, language);
      final trim = trimText(context, 'ตัดคลิปให้พอดี', 'Trim video to fit');
      final split =
          uploaderText(context, 'แบ่งเป็นหลายตอน', 'Split into parts');
      final both = localizeUploaderMessage(context,
          '$base เลือก “ตัดคลิปให้พอดี” หรือ “แบ่งเป็นหลายตอน” ด้านล่าง หรือเลือกคลิปใหม่');
      final trimOnly = localizeUploaderMessage(
          context, '$base เลือก “ตัดคลิปให้พอดี” ด้านล่าง หรือเลือกคลิปใหม่');
      final splitOnly = localizeUploaderMessage(
          context, '$base เลือก “แบ่งเป็นหลายตอน” ด้านล่าง หรือเลือกคลิปใหม่');
      for (final message in [both, trimOnly, splitOnly]) {
        expect(message.contains('ด้านล่าง'), language == 'th',
            reason: '$language: $message');
      }
      expect(both, allOf(contains(trim), contains(split)), reason: language);
      expect(trimOnly, allOf(contains(trim), isNot(contains(split))),
          reason: language);
      expect(splitOnly, allOf(contains(split), isNot(contains(trim))),
          reason: language);
    }
  });

  testWidgets(
      'all recovery statuses are translated and avoid public-publish claims',
      (tester) async {
    final context = await _context(tester, 'en');
    for (final entry in const {
      'PostDee รับแล้ว กำลังรอส่ง': 'Received by PostDee, waiting to send',
      'กำลังส่ง': 'Sending',
      'ส่งสำเร็จ': 'Sent',
      'ส่งสำเร็จเพียงบางช่องทาง': 'Partially sent',
      'ส่งไม่สำเร็จ กรุณาตรวจรายละเอียดในรายการโพสต์':
          'Failed. Check the post details',
      'กรุณาตรวจสถานะในรายการโพสต์': 'Check the status in your posts',
    }.entries) {
      final raw = 'โพสต์นี้ส่งไปก่อนแล้ว จึงไม่ส่งซ้ำ ร่างยังอยู่ในเครื่อง\n${entry.key}';
      final translated = localizeUploaderMessage(context, raw);
      expect(translated, 'This post was already sent earlier, so it was not sent again. The draft is still on this device.\n${entry.value}');
      expect(translated.contains('Published'), isFalse);
    }
  });

  testWidgets(
      'strict patterns leave near matches, provider HTML and later-page bodies raw',
      (tester) async {
    final context = await _context(tester, 'en');
    expect(
        localizeUploaderMessage(
            context, 'เลือกบัญชีปลายทางและตั้งค่าของแต่ละช่องทาง'),
        'Choose the accounts to post to and set up each channel.');
    expect(
        localizeUploaderMessage(
            context, 'ตรวจข้อมูลและเลือกเวลาที่ต้องการโพสต์'),
        'Review your details and choose when to post.');
    for (final raw in const [
      'ฉบับร่าง (7)\n',
      'prefix ฉบับร่าง (7)',
      'ฉบับร่าง (-1)',
      '1 ช่องทาง · เก็บในเครื่อง extra',
      'เลือกเฟรมที่ 60:99',
      'เลือกเฟรมที่ 00:03.mp4',
      // The clip is the second step, so this label can never appear.
      'ขั้นตอนที่ 1 จาก 4 · เลือกคลิป',
      'TikTok ต้องใช้คลิปยาวไม่เกิน 10 นาที extra',
      'unknown duration จึงโพสต์ช่องทางนี้ไม่ได้',
      'ตรวจทาน กรุณายกเลิกช่องทางนี้หรือเลือกคลิปใหม่',
      '<html>เลือกวิดีโอจากเครื่องก่อน</html>',
      '00:05 นาที · 512 ไบต์ · ชื่อฉบับร่าง',
    ]) {
      expect(localizeUploaderMessage(context, raw), raw);
    }
  });

  testWidgets('Thai leaves dynamic source messages unchanged', (tester) async {
    final context = await _context(tester, 'th');
    for (final raw in const [
      'ฉบับร่าง (7)',
      '1 ช่องทาง · เก็บในเครื่อง',
      'เลือกเฟรมที่ 00:03',
      'TikTok ต้องใช้คลิปยาวไม่เกิน 37 วินาที จึงโพสต์ช่องทางนี้ไม่ได้'
    ]) {
      expect(localizeUploaderMessage(context, raw), raw);
    }
    expect(uploaderText(context, 'ภาษาไทย', 'English'), 'ภาษาไทย');
  });

  testWidgets('non-Thai supported locales use English step-zero presentation',
      (tester) async {
    for (final language in ['en', 'zh', 'id', 'ms']) {
      final context = await _context(tester, language);
      expect(uploaderUsesThai(context), isFalse);
      expect(localizeUploaderMessage(context, 'สร้างโพสต์ใหม่'), 'Create post');
      expect(uploaderText(context, 'ภาษาไทย', 'English'), 'English');
    }
  });

  testWidgets('plain MaterialApp safely falls back to Thai', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (value) {
      context = value;
      return const UploaderText('สร้างโพสต์ใหม่');
    })));
    expect(uploaderUsesThai(context), isTrue);
    expect(find.text('สร้างโพสต์ใหม่'), findsOneWidget);
    expect(uploaderText(context, 'ภาษาไทย', 'English'), 'ภาษาไทย');
  });

  testWidgets('shared footer covers all steps without changing channel counts',
      (tester) async {
    final context = await _context(tester, 'en');
    for (final entry in const {
      'แคปชั่นแก้ไขได้': 'Caption can be edited',
      'กำลังตรวจบัญชี...': 'Checking accounts...',
      'ยืนยันตั้งเวลา': 'Confirm schedule',
      'แก้แคปชั่นก่อนส่ง': 'Edit the caption before sending',
      'ตรวจปลายทางก่อนส่ง': 'Check destinations before sending',
    }.entries) {
      expect(localizeUploaderMessage(context, entry.key), entry.value);
    }
    for (final count in ['0', '1', '12']) {
      final channels = '$count ${count == '1' ? 'channel' : 'channels'}';
      expect(localizeUploaderMessage(context, 'เลือกแล้ว $count ช่องทาง'),
          '$channels selected');
      expect(localizeUploaderMessage(context, 'ส่ง $count ช่องทาง'),
          'Send to $channels');
      expect(localizeUploaderMessage(context, 'ตั้งเวลา $count ช่องทาง'),
          'Schedule for $channels');
      expect(localizeUploaderMessage(context, 'ยืนยันส่ง $count ช่องทาง'),
          'Confirm send to $channels');
    }
    for (final raw in [
      'เลือกแล้ว x ช่องทาง',
      'ส่ง -1 ช่องทาง',
      'ยืนยันส่ง 2 ช่องทาง extra',
      'prefix ตั้งเวลา 2 ช่องทาง'
    ]) {
      expect(localizeUploaderMessage(context, raw), raw);
    }
  });

  testWidgets('leaf widgets follow live locale while customer text remains raw',
      (tester) async {
    final locale = ValueNotifier(const Locale('en'));
    addTearDown(locale.dispose);
    await tester.pumpWidget(ValueListenableBuilder<Locale>(
      valueListenable: locale,
      builder: (_, value, __) => MaterialApp(
        locale: value,
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate
        ],
        home: const Column(children: [
          UploaderText('เลือกคลิป',
              key: ValueKey('app-copy'),
              style: TextStyle(fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.fade),
          Text('เลือกคลิป', key: ValueKey('customer-draft-name')),
          Text('เลือกคลิป.mp4', key: ValueKey('raw-filename')),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Choose video'), findsOneWidget);
    final rendered = tester.widget<Text>(find.descendant(
        of: find.byKey(const ValueKey('app-copy')),
        matching: find.byType(Text)));
    expect(rendered.style!.fontWeight, FontWeight.w700);
    expect(rendered.textAlign, TextAlign.center);
    expect(rendered.maxLines, 3);
    expect(rendered.overflow, TextOverflow.fade);
    for (final language in ['th', 'en']) {
      locale.value = Locale(language);
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('customer-draft-name')))
              .data,
          'เลือกคลิป');
      expect(find.text('เลือกคลิป.mp4'), findsOneWidget);
      expect(find.text(language == 'th' ? 'เลือกคลิป' : 'Choose video'),
          language == 'th' ? findsNWidgets(2) : findsOneWidget);
    }
  });
}
