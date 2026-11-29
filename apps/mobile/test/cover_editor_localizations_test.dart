import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/features/uploader/cover_editor_localizations.dart';
import 'package:postdee_mobile/features/uploader/review_localizations.dart';
import 'package:postdee_mobile/features/uploader/uploader_localizations.dart';

Future<BuildContext> _context(WidgetTester tester, String? language) async {
  late BuildContext context;
  await tester.pumpWidget(MaterialApp(
      locale: language == null ? null : Locale(language),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: language == null
          ? null
          : const [
              PostDeeLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
      home: Builder(builder: (value) {
        context = value;
        return const SizedBox();
      })));
  await tester.pumpAndSettle();
  return context;
}

void main() {
  testWidgets(
      'Thai and missing app delegate retain exact editor and timeline copy',
      (tester) async {
    for (final language in <String?>[null, 'th']) {
      final context = await _context(tester, language);
      expect(coverEditorUsesThai(context), isTrue);
      expect(localizeCoverEditorMessage(context, 'เลือกหน้าปก'), 'เลือกหน้าปก');
      expect(coverEditorText(context, 'ไทย', 'English'), 'ไทย');
      expect(coverTimelineSemantics(context, '00:05', '01:10', 65),
          '00:05 จาก 01:10 เหลือ 65 วินาที');
      expect(coverRemainingTime(context, 65), 'เหลือ 65 วิ');
    }
  });

  testWidgets(
      'English editor labels and known processor failures translate exactly',
      (tester) async {
    final context = await _context(tester, 'en');
    expect(localizeCoverEditorMessage(context, 'เลือกหน้าปก'), 'Choose cover');
    expect(localizeCoverEditorMessage(context, 'เลือกเฟรมหน้าปกจากคลิป'),
        'Choose a cover frame');
    for (final removed in [
      'แต่งหน้าปก',
      'ข้อความบนหน้าปก (ไม่ใส่ก็ได้)',
      'ฟอนต์',
      'สีข้อความ',
      'ตำแหน่งข้อความ',
    ]) {
      expect(localizeCoverEditorMessage(context, removed), removed);
    }
    expect(
        localizeCoverEditorMessage(context, 'ไม่พบไฟล์วิดีโอสำหรับสร้างหน้าปก กรุณาเลือกวิดีโออีกครั้ง'),
        'Video file not found. Choose your video again.');
  });

  testWidgets('frame-only cover copy exists in all four interface languages',
      (tester) async {
    const expected = <String, Map<String, String>>{
      'เลือกหน้าปก': {
        'en': 'Choose cover',
        'vi': 'Chọn ảnh bìa',
        'tl': 'Pumili ng cover',
      },
      'เปลี่ยนหน้าปก': {
        'en': 'Change cover',
        'vi': 'Đổi ảnh bìa',
        'tl': 'Palitan ang cover',
      },
      'เลือกคลิปจากเครื่องก่อนเลือกหน้าปก': {
        'en': 'Choose a video from your phone before choosing the cover.',
        'vi': 'Chọn video trong điện thoại trước khi chọn ảnh bìa.',
        'tl': 'Pumili ng video mula sa phone bago pumili ng cover.',
      },
      'Instagram Reels: ใช้เฟรมที่เลือกเป็นหน้าปก': {
        'en': 'Instagram Reels: Uses the selected frame as the cover',
        'vi': 'Instagram Reels: Dùng khung hình đã chọn làm bìa',
        'tl': 'Instagram Reels: Gamit ang napiling frame bilang cover',
      },
      'TikTok: โพสต์ตรงใช้เฟรมที่เลือก ถ้าส่งเป็นร่างใน TikTok ให้เลือกหน้าปกใน TikTok': {
        'en': 'TikTok: Direct post uses the selected frame; for a TikTok '
            'draft, choose the cover in TikTok',
        'vi': 'TikTok: Đăng trực tiếp dùng khung hình đã chọn; với bản nháp '
            'TikTok, hãy chọn bìa trong TikTok',
        'tl': 'TikTok: Ginagamit ng direktang post ang napiling frame; sa '
            'TikTok draft, piliin ang cover sa TikTok',
      },
      'YouTube Shorts: เลือกหน้าปกในแอป YouTube': {
        'en': 'YouTube Shorts: Choose the cover in the YouTube app',
        'vi': 'YouTube Shorts: Chọn ảnh bìa trong ứng dụng YouTube',
        'tl': 'YouTube Shorts: Piliin ang cover sa YouTube app',
      },
      'TikTok ใช้เฟรมนี้เมื่อโพสต์ตรง ถ้าส่งเป็นร่างใน TikTok ให้เลือกหน้าปกใน TikTok': {
        'en': 'TikTok uses this frame for a direct post. For a TikTok draft, '
            'choose the cover in TikTok.',
        'vi': 'TikTok dùng khung hình này khi đăng trực tiếp. Với bản nháp '
            'TikTok, hãy chọn bìa trong TikTok.',
        'tl': 'Ginagamit ng TikTok ang frame na ito sa direktang post. Sa '
            'TikTok draft, piliin ang cover sa TikTok.',
      },
    };
    String localize(BuildContext context, String thai) {
      final cover = localizeCoverEditorMessage(context, thai);
      if (cover != thai) return cover;
      final review = localizeReviewMessage(context, thai);
      if (review != thai) return review;
      return localizeUploaderMessage(context, thai);
    }

    for (final language in ['th', 'en', 'vi', 'tl']) {
      final context = await _context(tester, language);
      for (final entry in expected.entries) {
        expect(
          localize(context, entry.key),
          language == 'th' ? entry.key : entry.value[language],
          reason: '$language: ${entry.key}',
        );
      }
    }
  });

  testWidgets(
      'English timeline preserves supplied clocks and uses singular and plural seconds',
      (tester) async {
    final context = await _context(tester, 'en');
    for (final seconds in [0, 1, 2, 65]) {
      expect(coverTimelineSemantics(context, '00:05', '01:10', seconds),
          '00:05 of 01:10, $seconds ${seconds == 1 ? 'second' : 'seconds'} remaining');
      expect(coverRemainingTime(context, seconds), '$seconds sec remaining');
    }
  });

  testWidgets(
      'frame choice, saving and known processor errors use exact canonical copy',
      (tester) async {
    final context = await _context(tester, 'en');
    for (final entry in const {
      'เลื่อนเลือกภาพจากคลิป': 'Slide to choose a frame from your video',
      'ภาพตัวอย่างจะเปลี่ยนตามตำแหน่งเวลา แล้วใช้ภาพนั้นเป็นหน้าปก':
          'Move the slider to preview a frame, then use it as your cover.',
      'กำลังสร้างหน้าปก...': 'Creating cover...',
      'ใช้หน้าปกนี้': 'Use this cover',
      'ยังเล่นคลิปตัวอย่างไม่ได้ แต่ยังเลือกเฟรมและสร้างหน้าปกได้':
          'Video preview is unavailable. You can still choose a frame and create a cover.',
      'สร้างหน้าปกไม่สำเร็จ กรุณาลองใหม่':
          'Could not create the cover. Please try again.',
      'ไม่พบหน้าปก กรุณาเลือกรูปใหม่':
          'Cover image not found. Choose another image.',
      'สร้างหน้าปกไม่สำเร็จ กรุณาเลือกเฟรมหรือรูปอื่น':
          'Could not create the cover image. Choose another frame or image.',
      'ตำแหน่งวิดีโอ': 'Video position',
    }.entries) {
      expect(localizeCoverEditorMessage(context, entry.key), entry.value);
    }
  });

  testWidgets(
      'non-Thai locales preserve typed clocks and remaining values in English',
      (tester) async {
    for (final language in ['en', 'id', 'ms']) {
      final context = await _context(tester, language);
      expect(coverEditorUsesThai(context), isFalse);
      expect(coverEditorText(context, 'ไทย', 'English'), 'English');
      expect(localizeCoverEditorMessage(context, 'ใช้หน้าปกนี้'),
          'Use this cover');
      expect(coverTimelineSemantics(context, '01:02:03', '04:05:06', 10983),
          '01:02:03 of 04:05:06, 10983 seconds remaining');
      expect(coverRemainingTime(context, 10983), '10983 sec remaining');
      expect(coverTimelineSemantics(context, '--:--', '00:00', 0),
          '--:-- of 00:00, 0 seconds remaining');
    }
  });

  testWidgets('unknown provider text, user data and near matches stay raw',
      (tester) async {
    final context = await _context(tester, 'en');
    for (final raw in [
      'codec error: สร้างหน้าปกไม่สำเร็จ กรุณาลองใหม่',
      'ไม่พบหน้าปก กรุณาเลือกรูปใหม่ (provider detail)',
      'native error\nไม่พบไฟล์วิดีโอสำหรับสร้างหน้าปก กรุณาเลือกวิดีโออีกครั้ง',
      'แต่งหน้าปก.mp4',
      '/ร้านของฉัน/สีข้อความ.png',
      'ลดวันนี้เท่านั้น 🎉',
      'ฟอนต์ ',
      'กำลังสร้างหน้าปก…',
      'เหลือ 12 วิ',
      'หน้าปกบนแต่ละช่องทาง'
    ]) {
      expect(localizeCoverEditorMessage(context, raw), raw);
    }
    expect(coverTimelineSemantics(context, 'ฟอนต์', 'แต่งหน้าปก', 2),
        'ฟอนต์ of แต่งหน้าปก, 2 seconds remaining');
  });

  testWidgets(
      'stored errors follow live language while identical cover text stays raw',
      (tester) async {
    final locale = ValueNotifier(const Locale('th'));
    addTearDown(locale.dispose);
    const storedError = 'สร้างหน้าปกไม่สำเร็จ กรุณาลองใหม่';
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
              CoverEditorText(storedError),
              Text(storedError, key: ValueKey('raw-cover-text'))
            ]))));
    await tester.pumpAndSettle();
    expect(find.text(storedError), findsNWidgets(2));
    locale.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(find.text('Could not create the cover. Please try again.'), findsOneWidget);
    expect(find.text(storedError), findsOneWidget);
    expect(
        tester.widget<Text>(find.byKey(const ValueKey('raw-cover-text'))).data,
        storedError);
    locale.value = const Locale('th');
    await tester.pumpAndSettle();
    expect(find.text(storedError), findsNWidgets(2));
  });
}
