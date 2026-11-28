import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/features/uploader/publish_submission_localizations.dart';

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
    }),
  ));
  await tester.pumpAndSettle();
  return context;
}

void main() {
  testWidgets('Thai and missing app delegate preserve submission messages',
      (tester) async {
    for (final language in <String?>[null, 'th']) {
      final context = await _context(tester, language);
      for (final raw in [
        'อัปโหลดหรือส่งโพสต์ไม่สำเร็จ',
        'ใส่ลายน้ำแล้ว · โพสต์นี้ส่งไปก่อนแล้ว · PostDee รับโพสต์สำหรับ 1 ช่องทางแล้ว กำลังส่ง: raw-id',
      ]) {
        expect(localizePublishSubmissionMessage(context, raw), raw);
      }
    }
  });
  testWidgets('English submission sheet uses app-owned copy', (tester) async {
    final context = await _context(tester, 'en');
    expect(localizePublishSubmissionMessage(context, 'อัปโหลดหรือส่งโพสต์ไม่สำเร็จ'),
        'Upload or sending problem');
    expect(localizePublishSubmissionMessage(context, 'รับทราบ'), 'OK');
    expect(
        localizePublishSubmissionMessage(
            context, 'TikTok รับสัดส่วนวิดีโอนี้ไม่ได้'),
        'TikTok cannot take this video shape');
  });
  for (final (code, expected) in const [
    (
      'vi',
      {
        'กำลังเตรียมวิดีโอ...': 'Đang chuẩn bị video...',
        'กำลังเตรียมวิดีโอสำหรับ Facebook...':
            'Đang chuẩn bị video cho Facebook...',
        'กำลังเตรียมวิดีโอสำหรับ YouTube และ Facebook...':
            'Đang chuẩn bị video cho YouTube và Facebook...',
        'กำลังอัปโหลดวิดีโอสำหรับ Instagram และ Facebook...':
            'Đang tải video lên cho Instagram và Facebook...',
        'TikTok รับสัดส่วนวิดีโอนี้ไม่ได้':
            'TikTok không nhận tỷ lệ khung hình của video này',
        'เครื่องนี้ยังเตรียมวิดีโอสำหรับ TikTok ไม่ได้ ลองใช้โทรศัพท์เครื่องอื่น':
            'Điện thoại này không chuẩn bị được video TikTok. Hãy thử điện thoại khác.',
        'แปลงวิดีโอแล้วภาพหรือเสียงไม่สมบูรณ์ จึงยังไม่อัปโหลด ลองเลือกวิดีโออื่นหรือใช้โทรศัพท์เครื่องอื่น':
            'Video sau khi chuyển đổi bị lỗi hình hoặc tiếng nên chưa tải lên. Chọn video khác hoặc thử điện thoại khác.',
        'เครื่องนี้ยังเตรียมวิดีโอสำหรับช่องทางที่เลือกไม่ได้ ลองใช้โทรศัพท์เครื่องอื่น':
            'Điện thoại này không chuẩn bị được video cho các kênh đã chọn. Hãy thử điện thoại khác.',
        'เตรียมวิดีโอสำหรับช่องทางที่เลือกไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่บนอุปกรณ์ที่รองรับ':
            'Không chuẩn bị được video cho các kênh đã chọn. Chưa tải lên gì. Thử lại hoặc dùng điện thoại khác.',
      }
    ),
    (
      'tl',
      {
        'กำลังเตรียมวิดีโอ...': 'Inihahanda ang video...',
        'กำลังเตรียมวิดีโอสำหรับ Facebook...':
            'Inihahanda ang video para sa Facebook...',
        'กำลังเตรียมวิดีโอสำหรับ YouTube และ Facebook...':
            'Inihahanda ang video para sa YouTube at Facebook...',
        'กำลังอัปโหลดวิดีโอสำหรับ Instagram และ Facebook...':
            'Ina-upload ang video para sa Instagram at Facebook...',
        'TikTok รับสัดส่วนวิดีโอนี้ไม่ได้':
            'Hindi tinatanggap ng TikTok ang hugis ng video na ito',
        'เครื่องนี้ยังเตรียมวิดีโอสำหรับ TikTok ไม่ได้ ลองใช้โทรศัพท์เครื่องอื่น':
            'Hindi maihanda sa phone na ito ang TikTok video. Subukan sa ibang phone.',
        'แปลงวิดีโอแล้วภาพหรือเสียงไม่สมบูรณ์ จึงยังไม่อัปโหลด ลองเลือกวิดีโออื่นหรือใช้โทรศัพท์เครื่องอื่น':
            'May problema sa larawan o tunog ang na-convert na video kaya hindi ito na-upload. Pumili ng ibang video o subukan sa ibang phone.',
        'เครื่องนี้ยังเตรียมวิดีโอสำหรับช่องทางที่เลือกไม่ได้ ลองใช้โทรศัพท์เครื่องอื่น':
            'Hindi maihanda sa phone na ito ang video para sa mga napiling channel. Subukan sa ibang phone.',
        'เตรียมวิดีโอสำหรับช่องทางที่เลือกไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่บนอุปกรณ์ที่รองรับ':
            'Hindi maihanda ang video para sa mga napiling channel. Walang na-upload. Subukan muli o gumamit ng ibang phone.',
      }
    ),
  ]) {
    testWidgets('$code localizes video preparation progress and errors',
        (tester) async {
      final context = await _context(tester, code);
      for (final entry in expected.entries) {
        expect(localizePublishSubmissionMessage(context, entry.key),
            entry.value,
            reason: entry.key);
      }
      // Only platform names may fill the channel list.
      const unknown = 'กำลังเตรียมวิดีโอสำหรับ ร้านของฉัน...';
      expect(localizePublishSubmissionMessage(context, unknown), unknown);
    });
  }

  for (final (code, expected) in const [
    (
      'th',
      'กำลังเตรียมวิดีโอสำหรับ YouTube และ Facebook... 45% · คลิปยาวอาจใช้เวลาหลายนาที'
    ),
    (
      'en',
      'Preparing the video for YouTube and Facebook... 45% · Long videos can take several minutes.'
    ),
    (
      'vi',
      'Đang chuẩn bị video cho YouTube và Facebook... 45% · Video dài có thể mất vài phút.'
    ),
    (
      'tl',
      'Inihahanda ang video para sa YouTube at Facebook... 45% · Maaaring abutin nang ilang minuto ang mahahabang video.'
    ),
  ]) {
    testWidgets('$code shows a preparation percent and the long-clip note',
        (tester) async {
      final context = await _context(tester, code);
      expect(
          localizePublishSubmissionMessage(context,
              'กำลังเตรียมวิดีโอสำหรับ YouTube และ Facebook... 45% · คลิปยาวอาจใช้เวลาหลายนาที'),
          expected);
      expect(
          localizePublishSubmissionMessage(context, 'กำลังเตรียมวิดีโอ... 7%'),
          switch (code) {
            'th' => 'กำลังเตรียมวิดีโอ... 7%',
            'en' => 'Preparing the video... 7%',
            'vi' => 'Đang chuẩn bị video... 7%',
            _ => 'Inihahanda ang video... 7%',
          });
    });
  }

  for (final (code, bare, staged) in const [
    (
      'th',
      'กำลังเตรียมวิดีโอและปรับสี...',
      'กำลังเตรียมวิดีโอและปรับสี... 45% · ขั้นที่ 1/2 · คลิปยาวอาจใช้เวลาหลายนาที'
    ),
    (
      'en',
      'Preparing the video and adjusting colors...',
      'Preparing the video and adjusting colors... 45% · Step 1 of 2 · Long videos can take several minutes.'
    ),
    (
      'vi',
      'Đang chuẩn bị video và điều chỉnh màu...',
      'Đang chuẩn bị video và điều chỉnh màu... 45% · Bước 1/2 · Video dài có thể mất vài phút.'
    ),
    (
      'tl',
      'Inihahanda ang video at inaayos ang kulay...',
      'Inihahanda ang video at inaayos ang kulay... 45% · Hakbang 1 sa 2 · Maaaring abutin nang ilang minuto ang mahahabang video.'
    ),
  ]) {
    testWidgets('$code localizes the HDR preparation line and its suffixes',
        (tester) async {
      final context = await _context(tester, code);
      expect(localizePublishSubmissionMessage(context, 'กำลังเตรียมวิดีโอและปรับสี...'),
          bare);
      expect(
          localizePublishSubmissionMessage(context,
              'กำลังเตรียมวิดีโอและปรับสี... 45% · ขั้นที่ 1/2 · คลิปยาวอาจใช้เวลาหลายนาที'),
          staged);
      expect(
          localizePublishSubmissionMessage(
              context, 'กำลังเตรียมวิดีโอและปรับสี... 7%'),
          '$bare 7%');
    });
  }

  testWidgets('English queued receipt preserves the exact raw post ID',
      (tester) async {
    final context = await _context(tester, 'en');
    expect(
      localizePublishSubmissionMessage(context,
          'ใส่ลายน้ำแล้ว · โพสต์นี้ส่งไปก่อนแล้ว · PostDee รับโพสต์สำหรับ 1 ช่องทางแล้ว กำลังส่ง: fake: ส่งสำเร็จ'),
      'Watermark applied · This post was already sent earlier · Received by PostDee for 1 channel · Sending now: fake: ส่งสำเร็จ',
    );
    const raw = 'provider message: PostDee รับโพสต์สำหรับ 1 ช่องทางแล้ว กำลังส่ง';
    expect(localizePublishSubmissionMessage(context, raw), raw);
  });

  testWidgets(
      'known submission, preparation and cover errors are localized exactly',
      (tester) async {
    final context = await _context(tester, 'en');
    for (final entry in _knownMessages.entries) {
      expect(localizePublishSubmissionMessage(context, entry.key), entry.value,
          reason: entry.key);
      final nearMatch = '${entry.key}\n';
      expect(localizePublishSubmissionMessage(context, nearMatch), nearMatch);
    }
    const title = 'ระบบรับงานโพสต์ยังไม่เปิดใช้งานในขณะนี้';
    expect(
      localizePublishSubmissionMessage(
          context, '$title วิดีโอยังไม่ได้อัปโหลด กรุณาลองใหม่ภายหลัง'),
      'Publishing is currently unavailable. The video has not been uploaded. Try again later.',
    );
    expect(
      localizePublishSubmissionMessage(context,
          '$title ยังไม่ได้สร้างโพสต์ และไฟล์วิดีโออาจถูกอัปโหลดไว้ชั่วคราว กรุณาลองใหม่ภายหลัง'),
      'Publishing is currently unavailable. No post was created, so nothing is public. A copy of the video may stay on our server for a short time. Try again later.',
    );
  });

  testWidgets(
      'receipt status, count, prefixes and cleanup warnings preserve IDs',
      (tester) async {
    final context = await _context(tester, 'en');
    final statuses = <String, String>{
      'กำลังส่ง': 'Sending post',
      'ส่งสำเร็จ': 'Post sent',
      'ส่งสำเร็จเพียงบางช่องทาง': 'Delivered to some channels',
      for (var count = 0; count <= 6; count++)
        'PostDee รับโพสต์สำหรับ $count ช่องทางแล้ว กำลังส่ง':
            'Received by PostDee for $count ${count == 1 ? 'channel' : 'channels'} · Sending now',
    };
    for (final prefix in const {
      '': '',
      'ใส่ลายน้ำแล้ว · ': 'Watermark applied · ',
      'โพสต์นี้ส่งไปก่อนแล้ว · ': 'This post was already sent earlier · ',
      'ใส่ลายน้ำแล้ว · โพสต์นี้ส่งไปก่อนแล้ว · ':
          'Watermark applied · This post was already sent earlier · ',
    }.entries) {
      for (final status in statuses.entries) {
        for (final warning in const {
          '': '',
          ' · ลบร่างแล้ว แต่รีเฟรชรายการร่างไม่สำเร็จ':
              ' · Draft deleted, but the draft list could not be refreshed.',
          ' · โพสต์เข้าคิวแล้ว แต่ลบร่างในเครื่องไม่สำเร็จ':
              ' · The post was queued, but the draft on this device could not be deleted.',
        }.entries) {
          for (final rawId in const [
            'post-123',
            'fake: ส่งสำเร็จ · provider suffix',
            ' โพสต์นี้ส่งไปก่อนแล้ว · ID\nunchanged ',
          ]) {
            expect(
              localizePublishSubmissionMessage(
                  context, '${prefix.key}${status.key}: $rawId${warning.key}'),
              '${prefix.value}${status.value}: $rawId${warning.value}',
            );
          }
        }
      }
    }
  });

  testWidgets('near receipts and unknown provider data remain raw',
      (tester) async {
    final context = await _context(tester, 'en');
    for (final raw in const [
      'PostDee รับโพสต์สำหรับ 7 ช่องทางแล้ว กำลังส่ง: post',
      'รับรายการ -1 ช่องทางแล้ว กำลังส่ง: post',
      'PostDee รับโพสต์สำหรับ 01 ช่องทางแล้ว กำลังส่ง: post',
      'รับรายการ 1.0 ช่องทางแล้ว กำลังส่ง: post',
      'PostDee รับโพสต์สำหรับ 1 ช่องทางแล้ว กำลังส่ง\n: post',
      'ระบบรับรายการ 1 ช่องทางแล้ว กำลังส่ง: post',
      'ส่งสำเร็จบางช่องทาง: post',
      'ส่งสำเร็จ: ',
      'กำลังส่ง:post',
      'ส่งสำเร็จ:  · ลบร่างแล้ว แต่รีเฟรชรายการร่างไม่สำเร็จ',
      'ใส่ลายน้ำแล้ว · ใส่ลายน้ำแล้ว · ส่งสำเร็จ: post',
      'โพสต์นี้ส่งไปก่อนแล้ว · โพสต์นี้ส่งไปก่อนแล้ว · ส่งสำเร็จ: post',
      'โพสต์นี้ส่งไปก่อนแล้ว · ใส่ลายน้ำแล้ว · ส่งสำเร็จ: post',
      'ส่งสำเร็จ: post · ลบร่างแล้ว แต่รีเฟรชรายการร่างไม่สำเร็จ · โพสต์เข้าคิวแล้ว แต่ลบร่างในเครื่องไม่สำเร็จ',
      'provider: ส่งสำเร็จ: raw-id',
      'custom filename ส่งสำเร็จ.mp4',
      'raw provider message\nระบบรับงานโพสต์ยังไม่เปิดใช้งานในขณะนี้',
      'ยังไม่ได้สร้างโพสต์: provider custom reason',
    ]) {
      expect(localizePublishSubmissionMessage(context, raw), raw);
    }
    expect(
        localizePublishSubmissionMessage(context,
            'ส่งสำเร็จ: post · ลบร่างแล้ว แต่รีเฟรชรายการร่างไม่สำเร็จ!'),
        'Post sent: post · ลบร่างแล้ว แต่รีเฟรชรายการร่างไม่สำเร็จ!');
  });

  testWidgets(
      'owned watermark failure hides raw encoder details in both languages',
      (tester) async {
    for (final language in ['th', 'en']) {
      final context = await _context(tester, language);
      for (final details in const [
        'FFmpeg return code: 1',
        '<encoder>\n/private/path/filename.mp4',
        'ส่งสำเร็จ',
      ]) {
        final raw = 'ใส่ลายน้ำวิดีโอไม่สำเร็จ: $details';
        expect(
            localizePublishSubmissionMessage(context, raw),
            language == 'th'
                ? 'ใส่ลายน้ำวิดีโอไม่สำเร็จ กรุณาลองใหม่'
                : 'Could not apply the watermark. Try again.');
      }
      for (final raw in const [
        'ใส่ลายน้ำวิดีโอไม่สำเร็จ: ',
        'provider: ใส่ลายน้ำวิดีโอไม่สำเร็จ: details',
        'ใส่ลายน้ำวิดีโอไม่สำเร็จ details',
      ]) {
        expect(localizePublishSubmissionMessage(context, raw), raw);
      }
    }
  });

  testWidgets(
      'stored submission text follows live locale without changing raw data',
      (tester) async {
    final locale = ValueNotifier(const Locale('th'));
    addTearDown(locale.dispose);
    const stored = 'PostDee รับโพสต์สำหรับ 1 ช่องทางแล้ว กำลังส่ง: raw: ส่งสำเร็จ';
    var renders = 0;
    await tester.pumpWidget(ValueListenableBuilder<Locale>(
      valueListenable: locale,
      builder: (_, value, __) => MaterialApp(
        locale: value,
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(builder: (context) {
          renders++;
          return Column(children: [
            Text(localizePublishSubmissionMessage(context, stored)),
            const Text(stored, key: ValueKey('raw-merchant-data')),
          ]);
        }),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text(stored), findsNWidgets(2));
    for (final language in ['en', 'id', 'ja']) {
      locale.value = Locale(language);
      await tester.pumpAndSettle();
      expect(
          find.text(
              'Received by PostDee for 1 channel · Sending now: raw: ส่งสำเร็จ'),
          findsOneWidget);
      expect(find.text(stored), findsOneWidget);
    }
    locale.value = const Locale('th');
    await tester.pumpAndSettle();
    expect(find.text(stored), findsNWidgets(2));
    expect(renders, greaterThan(1));
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('raw-merchant-data')))
            .data,
        stored);
  });

  // Watermark and trim percents, which file of the send it is, and the new
  // format and quality-limit messages, in every UI language.
  for (final (code, expected) in const [
    (
      'th',
      [
        'กำลังใส่ลายน้ำวิดีโอ... 45%',
        'กำลังตัดคลิป... 12% · คลิปยาวอาจใช้เวลาหลายนาที',
        'กำลังเตรียมวิดีโอสำหรับ Instagram... 45% · ขั้นที่ 2/3',
        'กำลังเตรียมวิดีโอ... · ขั้นที่ 1/2 · คลิปยาวอาจใช้เวลาหลายนาที',
        'ไฟล์วิดีโอนี้เป็นรูปแบบที่ยังโพสต์ไม่ได้ ยังไม่ได้อัปโหลด กรุณาเลือกวิดีโอ MP4 หรือ MOV',
        'วิดีโอนี้มีขนาดหรือคุณภาพสูงกว่าที่ Instagram รับได้ และเครื่องนี้ลดลงไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่ หรือเลือกวิดีโออื่นสำหรับ Instagram',
        'วิดีโอนี้มีขนาดหรือคุณภาพสูงกว่าที่ช่องทางที่เลือกรับได้ และเครื่องนี้ลดลงไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่ หรือเลือกคลิปที่สั้นลง',
      ]
    ),
    (
      'en',
      [
        'Applying watermark... 45%',
        'Trimming the video... 12% · Long videos can take several minutes.',
        'Preparing the video for Instagram... 45% · Step 2 of 3',
        'Preparing the video... · Step 1 of 2 · Long videos can take several minutes.',
        'This video file type cannot be posted. Nothing was uploaded. Choose an MP4 or MOV video.',
        'This video is too large or too sharp for Instagram, and this phone could not shrink it, so it was not uploaded. Try again or pick another video.',
        'This video is too large or too sharp for the selected channels, and this phone could not shrink it, so it was not uploaded. Try again or pick a shorter video.',
      ]
    ),
    (
      'vi',
      [
        'Đang thêm hình mờ... 45%',
        'Đang cắt video... 12% · Video dài có thể mất vài phút.',
        'Đang chuẩn bị video cho Instagram... 45% · Bước 2/3',
        'Đang chuẩn bị video... · Bước 1/2 · Video dài có thể mất vài phút.',
        'Loại tệp video này chưa đăng được. Chưa tải gì lên. Hãy chọn video MP4 hoặc MOV.',
        'Video quá lớn hoặc quá nét so với Instagram và điện thoại này không giảm được nên chưa tải lên. Thử lại hoặc chọn video khác.',
        'Video quá lớn hoặc quá nét so với các kênh đã chọn và điện thoại này không giảm được nên chưa tải lên. Thử lại hoặc chọn video ngắn hơn.',
      ]
    ),
    (
      'tl',
      [
        'Inilalagay ang watermark... 45%',
        'Tina-trim ang video... 12% · Maaaring abutin nang ilang minuto ang mahahabang video.',
        'Inihahanda ang video para sa Instagram... 45% · Hakbang 2 sa 3',
        'Inihahanda ang video... · Hakbang 1 sa 2 · Maaaring abutin nang ilang minuto ang mahahabang video.',
        'Hindi pa mai-post ang ganitong uri ng video file. Walang na-upload. Pumili ng MP4 o MOV na video.',
        'Masyadong malaki o malinaw ang video para sa Instagram at hindi ito mapaliit ng phone na ito kaya hindi na-upload. Subukan muli o pumili ng ibang video.',
        'Masyadong malaki o malinaw ang video para sa mga napiling channel at hindi ito mapaliit ng phone na ito kaya hindi na-upload. Subukan muli o pumili ng mas maikling video.',
      ]
    ),
  ]) {
    testWidgets(
        '$code localizes watermark and trim percents, steps and the format '
        'and quality-limit messages', (tester) async {
      final context = await _context(tester, code);
      const thai = [
        'กำลังใส่ลายน้ำวิดีโอ... 45%',
        'กำลังตัดคลิป... 12% · คลิปยาวอาจใช้เวลาหลายนาที',
        'กำลังเตรียมวิดีโอสำหรับ Instagram... 45% · ขั้นที่ 2/3',
        'กำลังเตรียมวิดีโอ... · ขั้นที่ 1/2 · คลิปยาวอาจใช้เวลาหลายนาที',
        'ไฟล์วิดีโอนี้เป็นรูปแบบที่ยังโพสต์ไม่ได้ ยังไม่ได้อัปโหลด กรุณาเลือกวิดีโอ MP4 หรือ MOV',
        'วิดีโอนี้มีขนาดหรือคุณภาพสูงกว่าที่ Instagram รับได้ และเครื่องนี้ลดลงไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่ หรือเลือกวิดีโออื่นสำหรับ Instagram',
        'วิดีโอนี้มีขนาดหรือคุณภาพสูงกว่าที่ช่องทางที่เลือกรับได้ และเครื่องนี้ลดลงไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่ หรือเลือกคลิปที่สั้นลง',
      ];
      for (var index = 0; index < thai.length; index++) {
        expect(localizePublishSubmissionMessage(context, thai[index]),
            expected[index],
            reason: thai[index]);
      }
    });
  }

  // A render tried again another way names its try with its own percent.
  for (final (code, expected) in const [
    (
      'th',
      [
        'กำลังเตรียมวิดีโอสำหรับ YouTube... 15% · ขั้นที่ 2/2 · ลองอีกแบบ 2/3',
        'กำลังใส่ลายน้ำวิดีโอ... 0% · ลองอีกแบบ 2/2 · คลิปยาวอาจใช้เวลาหลายนาที',
      ]
    ),
    (
      'en',
      [
        'Preparing the video for YouTube... 15% · Step 2 of 2 · Trying another way (2 of 3)',
        'Applying watermark... 0% · Trying another way (2 of 2) · Long videos can take several minutes.',
      ]
    ),
  ]) {
    testWidgets('$code localizes a render tried again another way',
        (tester) async {
      final context = await _context(tester, code);
      const thai = [
        'กำลังเตรียมวิดีโอสำหรับ YouTube... 15% · ขั้นที่ 2/2 · ลองอีกแบบ 2/3',
        'กำลังใส่ลายน้ำวิดีโอ... 0% · ลองอีกแบบ 2/2 · คลิปยาวอาจใช้เวลาหลายนาที',
      ];
      for (var index = 0; index < thai.length; index++) {
        expect(localizePublishSubmissionMessage(context, thai[index]),
            expected[index],
            reason: thai[index]);
      }
    });
  }
}

const _knownMessages = <String, String>{
  'ระบบรับงานโพสต์ยังไม่เปิดใช้งานในขณะนี้':
      'Publishing is currently unavailable',
  'วิดีโอยังไม่ได้อัปโหลด กรุณาลองใหม่ภายหลัง':
      'The video has not been uploaded. Try again later.',
  'ยังไม่ได้สร้างโพสต์ และไฟล์วิดีโออาจถูกอัปโหลดไว้ชั่วคราว กรุณาลองใหม่ภายหลัง':
      'No post was created, so nothing is public. A copy of the video may stay on our server for a short time. Try again later.',
  'ระบบรับงานโพสต์ยังไม่เปิดใช้งาน กรุณาลองใหม่ภายหลัง':
      'Publishing is temporarily unavailable. Please try again later.',
  'อัปโหลดหรือส่งโพสต์ไม่สำเร็จ': 'Upload or sending problem',
  'รับทราบ': 'OK',
  'TikTok รับสัดส่วนวิดีโอนี้ไม่ได้': 'TikTok cannot take this video shape',
  'ใช้วิดีโอแนวตั้ง 9:16 เช่น 1080x1920':
      'Use a vertical 9:16 video, such as 1080x1920.',
  'เลือกวิดีโอใหม่': 'Choose another video',
  'ปิด': 'Close',
  'กลับไปตรวจสอบ': 'Go back and check',
  'เลือกวิดีโอจริงจากเครื่องก่อนโพสต์': 'Choose a local video before posting.',
  'ไม่พบไฟล์วิดีโอในเครื่อง': 'The video file was not found on this device.',
  'ไฟล์วิดีโอไม่ถูกต้อง เลือกคลิปใหม่อีกครั้ง':
      'The video file is invalid. Choose another video.',
  'เวลาตั้งโพสต์ไม่ถูกต้อง กรุณาเลือกใหม่':
      'The scheduled time is invalid. Choose another time.',
  'เวลาตั้งโพสต์ต้องเป็นเวลาในอนาคต': 'The posting time must be in the future.',
  'ร่างนี้มีการอัปโหลดครั้งก่อนที่ยังไม่เสร็จ ร่างยังอยู่ ดูรายการโพสต์ก่อนส่งอีกครั้ง จะได้ไม่โพสต์ซ้ำ':
      'This draft has an unfinished earlier upload. The draft is kept. Check your post list before sending again, so it is not posted twice.',
  'กำลังใส่ลายน้ำวิดีโอ...': 'Applying watermark...',
  'กำลังเตรียมวิดีโอ...': 'Preparing the video...',
  'กำลังเตรียมวิดีโอสำหรับ Facebook...':
      'Preparing the video for Facebook...',
  'กำลังเตรียมวิดีโอสำหรับ YouTube และ Facebook...':
      'Preparing the video for YouTube and Facebook...',
  'กำลังอัปโหลดวิดีโอสำหรับ Instagram และ Facebook...':
      'Uploading the video for Instagram and Facebook...',
  'วิดีโอ TikTok ยังไม่ผ่านการตรวจ จึงหยุดก่อนอัปโหลด':
      'The video file made for TikTok came out faulty, so it was not uploaded.',
  'อ่านรายละเอียดคลิปไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่หรือเลือกคลิปอีกครั้ง':
      'Could not read the video details. Nothing was uploaded. Try again or choose the video again.',
  'ลิงก์อัปโหลดหมดอายุ กำลังลองใหม่...': 'The upload link expired. Retrying...',
  'กำลังอัปโหลดหน้าปก...': 'Uploading cover...',
  'บันทึกข้อมูลอัปโหลดไม่สำเร็จ กรุณาลองใหม่':
      'Could not save the upload information. Try again.',
  'โพสต์ที่เคยส่งไม่สำเร็จ เปิดรายละเอียดเพื่อดูสิ่งที่ต้องแก้ ร่างและข้อมูลอัปโหลดยังอยู่':
      'The earlier post was not sent. Open its details to see what needs fixing. The draft and upload are kept.',
  'ยังไม่แน่ใจว่าโพสต์นี้ส่งไปแล้วหรือยัง ดูรายการโพสต์ก่อนลองใหม่ จะได้ไม่โพสต์ซ้ำ':
      'We cannot tell yet whether this post went through. Check your post list before trying again, so it is not posted twice.',
  'โพสต์ครั้งก่อนส่งไม่สำเร็จ ร่างยังอยู่ในเครื่อง ตรวจช่องทางก่อนส่งอีกครั้ง':
      'The earlier post failed. The draft is still on this device. Check your channels before sending again.',
  'ร่างนี้เปลี่ยนไปจากที่เคยส่ง ร่างยังอยู่ในเครื่อง ตรวจช่องทางก่อนส่งอีกครั้ง':
      'This draft changed since the earlier send. The draft is still on this device. Check your channels before sending again.',
  'เชื่อมต่อ PostDee API ไม่ได้': 'Could not connect to PostDee.',
  'เกิดข้อผิดพลาดระหว่างสร้างโพสต์':
      'An error occurred while creating the post.',
  'ล้างไฟล์วิดีโอชั่วคราวไม่สำเร็จ กรุณาตรวจพื้นที่ว่างในเครื่อง':
      'Could not remove temporary video files. Check the free space on this device.',
  'ยังไม่ได้เลือกหน้าปก': 'No cover selected',
  'ยกเลิกการสร้างหน้าปกแล้ว': 'Cover creation was canceled.',
  'ไม่พบไฟล์วิดีโอสำหรับสร้างหน้าปก กรุณาเลือกวิดีโออีกครั้ง':
      'Video file not found. Choose your video again.',
  'ไม่พบรูปหน้าปก กรุณาเลือกรูปใหม่':
      'Cover image not found. Choose another image.',
  'สร้างภาพหน้าปกไม่สำเร็จ กรุณาลองเลือกเฟรมหรือรูปใหม่':
      'Could not create the cover image. Choose another frame or image.',
  'หยุดเตรียมวิดีโอ เพราะบัญชีหรือร่างเปลี่ยนแล้ว':
      'Video preparation stopped because the account or draft changed.',
  'หยุดเตรียมวิดีโอแล้ว': 'Video preparation stopped.',
  'เครื่องนี้ยังเตรียมวิดีโอสำหรับ TikTok ไม่ได้ ลองใช้โทรศัพท์เครื่องอื่น':
      'This phone cannot prepare videos for TikTok. Try another phone.',
  'เครื่องนี้ยังเตรียมวิดีโอสำหรับช่องทางที่เลือกไม่ได้ ลองใช้โทรศัพท์เครื่องอื่น':
      'This phone cannot prepare videos for the selected channels. Try another phone.',
  'เตรียมวิดีโอสำหรับช่องทางที่เลือกไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่บนอุปกรณ์ที่รองรับ':
      'Could not prepare the video for the selected channels. Nothing was uploaded. Try again or use another phone.',
  'ตรวจวิดีโอต้นฉบับไม่ได้ กรุณาเลือกไฟล์วิดีโอใหม่':
      'Could not check the original video. Choose another video file.',
  'วิดีโอยาวเกินระยะเวลาที่บัญชี TikTok นี้อนุญาต กรุณาเลือกคลิปที่สั้นลง':
      'This video exceeds the duration allowed by this TikTok account. Choose a shorter video.',
  'วิดีโอมีสัดส่วนกว้างหรือสูงเกินไป จึงปรับขนาดให้ TikTok รับไม่ได้ กรุณาเลือกวิดีโอใหม่':
      'This video is too wide or tall to resize for TikTok. Choose another video.',
  'เตรียมวิดีโอสำหรับ TikTok ไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่หรือใช้โทรศัพท์เครื่องอื่น':
      'Could not prepare the video for TikTok. Nothing was uploaded. Try again or use another phone.',
  'แปลงวิดีโอแล้วภาพหรือเสียงไม่สมบูรณ์ จึงยังไม่อัปโหลด ลองเลือกวิดีโออื่นหรือใช้โทรศัพท์เครื่องอื่น':
      'The converted video has a picture or sound problem, so it was not uploaded. Choose another video or try another phone.',
  'เตรียมวิดีโอสำหรับ TikTok ไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่':
      'Could not prepare the video for TikTok. Nothing was uploaded. Try again.',
  'ไม่พบไฟล์วิดีโอสำหรับใส่ลายน้ำ':
      'The video file for watermarking was not found.',
  'ใส่ลายน้ำแล้วแต่ไม่พบไฟล์ผลลัพธ์':
      'The watermark was applied, but the output file was not found.',
};
