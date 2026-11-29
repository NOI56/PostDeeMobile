import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/features/uploader/publish_flow_localizations.dart';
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
              GlobalCupertinoLocalizations.delegate
            ],
      home: Builder(builder: (value) {
        context = value;
        return const SizedBox();
      })));
  await tester.pumpAndSettle();
  return context;
}

void main() {
  testWidgets('Thai and missing app delegate retain exact progress and results',
      (tester) async {
    for (final language in <String?>[null, 'th']) {
      final context = await _context(tester, language);
      expect(publishFlowUsesThai(context), isTrue);
      for (final raw in [
        'กำลังเตรียมข้อมูล',
        'กำลังดำเนินการสำหรับ 2 ช่องทาง',
        '50% · ความคืบหน้าตามขั้นตอน',
        'ส่งเป็นร่างแล้ว'
      ]) {
        expect(localizePublishFlowMessage(context, raw), raw);
      }
      expect(publishFlowText(context, 'ไทย', 'English'), 'ไทย');
    }
  });
  testWidgets('English progress stages and controls use canonical labels',
      (tester) async {
    final context = await _context(tester, 'en');
    expect(localizePublishFlowMessage(context, 'กำลังเตรียมข้อมูล'),
        'Preparing post');
    expect(localizePublishFlowMessage(context, 'กำลังอัปโหลดวิดีโอ'),
        'Uploading video');
    expect(
        localizePublishFlowMessage(context, 'PostDee รับโพสต์แล้ว'), 'PostDee has your post');
    expect(localizePublishFlowMessage(context, 'เสร็จสิ้น'), 'Done');
  });
  testWidgets(
      'English result counts and replay translate only recognized bodies',
      (tester) async {
    final context = await _context(tester, 'en');
    expect(
        localizePublishFlowMessage(
            context, 'PostDee รับโพสต์สำหรับ 2 ช่องทางแล้ว กำลังส่ง'),
        'PostDee has your post for 2 channels and is sending it now.');
    expect(localizePublishFlowMessage(context, '50% · ความคืบหน้าตามขั้นตอน'),
        '50% · Step progress');
    expect(
        localizePublishFlowMessage(
            context, 'โพสต์นี้ส่งไปก่อนแล้ว · PostDee รับโพสต์สำหรับ 1 ช่องทางแล้ว กำลังส่ง'),
        'This post was already sent earlier · PostDee has your post for 1 channel and is sending it now.');
    const raw = 'โพสต์นี้ส่งไปก่อนแล้ว · provider data';
    expect(localizePublishFlowMessage(context, raw), raw);
  });

  testWidgets('upload byte lines and retry notes translate piece by piece',
      (tester) async {
    final thai = await _context(tester, 'th');
    const line = 'อัปโหลดแล้ว 120 MB จาก 300 MB · '
        'สัญญาณไม่เสถียร กำลังส่งใหม่ (ครั้งที่ 2 จาก 3)';
    expect(localizePublishFlowMessage(thai, line), line);

    final context = await _context(tester, 'en');
    expect(localizePublishFlowMessage(context, '45% · ความคืบหน้าตามข้อมูลที่ส่ง'),
        '45% · Progress by data sent');
    expect(localizePublishFlowMessage(context, 'อัปโหลดแล้ว 2.5 MB จาก 8.1 MB'),
        'Uploaded 2.5 MB of 8.1 MB');
    expect(localizePublishFlowMessage(context, line),
        'Uploaded 120 MB of 300 MB · Connection is unstable. Sending again (try 2 of 3)');
    expect(
        localizePublishFlowMessage(context,
            'อัปโหลดแล้ว 0.0 KB จาก 0.5 KB · ลิงก์อัปโหลดหมดอายุ กำลังลองใหม่...'),
        'Uploaded 0.0 KB of 0.5 KB · The upload link expired. Retrying...');
    // Anything else after the sizes, or mixed units, stays as it is.
    for (final raw in [
      'อัปโหลดแล้ว 120 MB จาก 300 MB · provider data',
      'อัปโหลดแล้ว 120 KB จาก 300 MB',
      'อัปโหลดแล้ว MB จาก 300 MB',
    ]) {
      expect(localizePublishFlowMessage(context, raw), raw);
    }
  });

  testWidgets('all fixed stage, rail, action and outcome copy is exact',
      (tester) async {
    final context = await _context(tester, 'en');
    for (final entry in const {
      'กำลังตรวจความพร้อม': 'Checking readiness',
      'กำลังตรวจสอบแพ็กเกจ': 'Checking plan',
      'กำลังใส่ลายน้ำ': 'Applying watermark',
      'กำลังเชื่อมต่ออัปโหลดใหม่': 'Reconnecting upload',
      'กำลังอัปโหลดหน้าปก': 'Uploading cover',
      'กำลังสร้างคิวโพสต์': 'Creating post',
      'กำลังยืนยันรายการ': 'Finalizing post',
      'ความคืบหน้าตามขั้นตอน': 'Step progress',
      'ความคืบหน้าตามข้อมูลที่ส่ง': 'Progress by data sent',
      'เตรียมข้อมูล': 'Prepare',
      'อัปโหลด': 'Upload',
      'สร้างคิว': 'Queue',
      'เสร็จแล้ว': 'Done',
      'กำลังทำ': 'In progress',
      'รอขั้นตอน': 'Waiting',
      'ช่วงอัปโหลด เปอร์เซ็นต์ขยับตามข้อมูลที่ส่งจริง ช่วงอื่นขยับตามขั้นตอนงาน':
          'While uploading, the percentage follows the data actually sent. At other times, it follows the steps.',
      'เปิดหน้านี้ไว้ระหว่างเตรียมและส่ง ขั้นตอนนี้ยังยกเลิกไม่ได้':
          'Keep this screen open while your post is prepared and sent. This step cannot be cancelled.',
      'ยังยกเลิกไม่ได้ระหว่างส่งข้อมูล กรุณารอจนจบขั้นตอน':
          'You cannot cancel while data is being sent. Wait for this step to finish.',
      'บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดรายการโพสต์อีกครั้ง':
          'Your account has changed. Reopen the post list.',
      'เกิดข้อผิดพลาดระหว่างส่งโพสต์ กรุณาตรวจอินเทอร์เน็ตแล้วลองใหม่':
          'Something went wrong while sending your post. Check your internet and try again.',
      'ส่งโพสต์ไม่สำเร็จ': 'Could not send post',
      'ลองใหม่': 'Try again',
      'กลับไปตรวจสอบ': 'Go back and check',
      'ดูโพสต์นี้': 'View this post',
      'ส่งเป็นร่างแล้ว': 'Sent as draft',
      'ส่วนตัว': 'Private',
      'ไม่แสดงในรายการ': 'Unlisted',
      'เผยแพร่แล้ว': 'Published',
      'ผลยังไม่ยืนยัน': 'Delivery unconfirmed',
      'ส่งสำเร็จหลายรูปแบบ': 'Delivered with different visibility',
      'ส่งสำเร็จบางช่องทาง': 'Delivered to some channels',
      'กำลังส่ง': 'Sending post',
      'ส่งสำเร็จ': 'Post sent',
      'ส่งไม่สำเร็จ': 'Post not sent',
      'จัดคิวส่งตามเวลาแล้ว': 'Post scheduled',
      'ส่งสำเร็จบางช่องทาง เปิดรายละเอียดเพื่อดูว่าช่องทางไหนไม่สำเร็จ':
          'Only some channels succeeded. Open the post details to check the channels that failed.',
      'รายการนี้ส่งไม่สำเร็จ เปิดรายละเอียดเพื่อดูสิ่งที่ต้องแก้':
          'This post was not sent. Open the details to see what needs fixing.',
    }.entries) {
      expect(localizePublishFlowMessage(context, entry.key), entry.value);
    }
  });

  testWidgets(
      'counts zero through six retain each delivery state and replay body',
      (tester) async {
    final context = await _context(tester, 'en');
    for (var count = 0; count <= 6; count++) {
      final channels = '$count ${count == 1 ? 'channel' : 'channels'}';
      expect(
          localizePublishFlowMessage(
              context, 'กำลังดำเนินการสำหรับ $count ช่องทาง'),
          'Processing $channels');
      final messages = {
        '$count ช่องทางตอบกลับแล้ว แต่ยังบอกไม่ได้ว่าโพสต์ขึ้นแบบไหน ดูรายละเอียดโพสต์':
            '$channels replied, but we cannot tell yet how the post appears there. Check the post details.',
        'ส่งเป็นร่างในแอปของ $count ช่องทางแล้ว · ใช้เครดิตโพสต์แล้ว':
            'Sent to $channels as ${count == 1 ? 'a draft inside that app' : 'drafts inside those apps'} · Post credits were used.',
        'ระบบกำลังส่ง $count ช่องทาง กรุณาตรวจผลอีกครั้งในหน้ารายการโพสต์':
            'Sending to $channels. Check the result again in your post list.',
        'ส่ง $count ช่องทางสำเร็จแล้ว': 'Sent to $channels.',
        'PostDee รับโพสต์ตั้งเวลาสำหรับ $count ช่องทางแล้ว':
            'PostDee has your scheduled post for $channels.',
        'PostDee รับโพสต์สำหรับ $count ช่องทางแล้ว กำลังส่ง':
            'PostDee has your post for $channels and is sending it now.',
      };
      for (final outcome in const {
        'ส่งเป็นร่างแล้ว': 'Sent as draft',
        'ส่วนตัว': 'Private',
        'ไม่แสดงในรายการ': 'Unlisted',
        'เผยแพร่แล้ว': 'Published',
        'ผลยังไม่ยืนยัน': 'Delivery unconfirmed',
        'ส่งสำเร็จหลายรูปแบบ': 'Delivered with different visibility'
      }.entries) {
        messages['ส่ง $count ช่องทางสำเร็จ · ${outcome.key}'] =
            'Sent to $channels · ${outcome.value}';
      }
      for (final message in messages.entries) {
        expect(localizePublishFlowMessage(context, message.key), message.value);
        expect(
            localizePublishFlowMessage(
                context, 'โพสต์นี้ส่งไปก่อนแล้ว · ${message.key}'),
            'This post was already sent earlier · ${message.value}');
      }
    }
    for (final body in const {
      'ส่งสำเร็จบางช่องทาง เปิดรายละเอียดเพื่อดูว่าช่องทางไหนไม่สำเร็จ':
          'Only some channels succeeded. Open the post details to check the channels that failed.',
      'รายการนี้ส่งไม่สำเร็จ เปิดรายละเอียดเพื่อดูสิ่งที่ต้องแก้':
          'This post was not sent. Open the details to see what needs fixing.',
    }.entries) {
      expect(localizePublishFlowMessage(context, 'โพสต์นี้ส่งไปก่อนแล้ว · ${body.key}'),
          'This post was already sent earlier · ${body.value}');
    }
  });

  testWidgets(
      'known platform labels accept only six recognized outcome suffixes',
      (tester) async {
    final context = await _context(tester, 'en');
    for (final platform in [
      'TikTok',
      'YouTube Shorts',
      'Instagram Reels',
      'Facebook Reels',
      'Shopee Video',
      'Lazada Video'
    ]) {
      for (final outcome in const {
        'ส่งเป็นร่างแล้ว': 'Sent as draft',
        'ส่วนตัว': 'Private',
        'ไม่แสดงในรายการ': 'Unlisted',
        'เผยแพร่แล้ว': 'Published',
        'ผลยังไม่ยืนยัน': 'Delivery unconfirmed',
        'ส่งสำเร็จหลายรูปแบบ': 'Delivered with different visibility'
      }.entries) {
        expect(
            localizePublishFlowMessage(context, '$platform · ${outcome.key}'),
            '$platform · ${outcome.value}');
      }
    }
  });

  testWidgets(
      'strict progress percentages and near matches preserve unknown data',
      (tester) async {
    final context = await _context(tester, 'en');
    for (var percent = 0; percent <= 100; percent++) {
      expect(
          localizePublishFlowMessage(
              context, '$percent% · ความคืบหน้าตามขั้นตอน'),
          '$percent% · Step progress');
    }
    for (final raw in [
      '101% · ความคืบหน้าตามขั้นตอน',
      '-1% · ความคืบหน้าตามขั้นตอน',
      '05% · ความคืบหน้าตามขั้นตอน',
      '50.0% · ความคืบหน้าตามขั้นตอน',
      '50% · ความคืบหน้าตามขั้นตอน\n',
      'กำลังดำเนินการสำหรับ 7 ช่องทาง',
      'ส่ง 09 ช่องทางสำเร็จแล้ว',
      'ส่ง 2 ช่องทางสำเร็จ · provider outcome',
      'TikTok · ส่งสำเร็จบางช่องทาง',
      'My account · ส่งเป็นร่างแล้ว',
      'TikTok · provider outcome',
      'ส่งสำเร็จ filename.mp4',
      'provider detail\nส่งไม่สำเร็จ',
      'PostDee รับโพสต์สำหรับ 2 ช่องทางแล้ว กำลังส่ง\n',
      'โพสต์นี้ส่งไปก่อนแล้ว · ลองใหม่',
      'โพสต์นี้ส่งไปก่อนแล้ว · ส่งสำเร็จ',
      'โพสต์นี้ส่งไปก่อนแล้ว · โพสต์นี้ส่งไปก่อนแล้ว · PostDee รับโพสต์สำหรับ 2 ช่องทางแล้ว กำลังส่ง'
    ]) {
      expect(localizePublishFlowMessage(context, raw), raw);
    }
  });

  testWidgets(
      'non-Thai locales use English while typed text and result counts stay intact',
      (tester) async {
    for (final language in ['en', 'id', 'ms']) {
      final context = await _context(tester, language);
      expect(publishFlowUsesThai(context), isFalse);
      expect(publishFlowText(context, 'ไทย', 'English'), 'English');
      expect(localizePublishFlowMessage(context, 'PostDee รับโพสต์แล้ว'),
          'PostDee has your post');
      expect(
          localizePublishFlowMessage(
              context, 'PostDee รับโพสต์สำหรับ 1 ช่องทางแล้ว กำลังส่ง'),
          'PostDee has your post for 1 channel and is sending it now.');
    }
  });

  testWidgets(
      'stored Thai result follows live locale while identical raw text stays raw',
      (tester) async {
    final locale = ValueNotifier(const Locale('th'));
    addTearDown(locale.dispose);
    const stored = 'ส่งเป็นร่างแล้ว';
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
              PublishFlowText(stored),
              Text(stored, key: ValueKey('raw-post-data'))
            ]))));
    await tester.pumpAndSettle();
    expect(find.text(stored), findsNWidgets(2));
    locale.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(find.text('Sent as draft'), findsOneWidget);
    expect(find.text(stored), findsOneWidget);
    expect(
        tester.widget<Text>(find.byKey(const ValueKey('raw-post-data'))).data,
        stored);
    locale.value = const Locale('th');
    await tester.pumpAndSettle();
    expect(find.text(stored), findsNWidgets(2));
  });
  testWidgets('Cancel copy reads naturally in all four interface languages',
      (tester) async {
    const cases = <String, List<String>>{
      'ยกเลิกการส่ง': ['Cancel sending', 'Hủy gửi', 'Kanselahin ang pagpapadala'],
      'ส่งโพสต์ต่อ': ['Keep sending', 'Tiếp tục gửi', 'Ituloy ang pagpapadala'],
      'กำลังยกเลิก…': ['Cancelling…', 'Đang hủy…', 'Kinakansela…'],
      'ยกเลิกการส่งโพสต์นี้ไหม': [
        'Cancel sending this post?',
        'Hủy gửi bài đăng này?',
        'Kanselahin ang pagpapadala ng post na ito?',
      ],
      'ระบบจะหยุดก่อนสร้างโพสต์ ร่างยังอยู่ในเครื่อง ส่งใหม่ได้ภายหลัง': [
        'PostDee stops before the post is created. Your draft stays on this device, so you can send it later.',
        'PostDee sẽ dừng trước khi tạo bài đăng. Bản nháp vẫn còn trên thiết bị này để bạn gửi lại sau.',
        'Hihinto ang PostDee bago gawin ang post. Mananatili ang draft sa device na ito para maipadala mo ito mamaya.',
      ],
      'เปิดหน้านี้ไว้ระหว่างเตรียมและส่ง ยกเลิกได้จนกว่าจะเริ่มสร้างโพสต์':
          [
        'Keep this screen open while your post is prepared and sent. You can cancel until PostDee starts creating the post.',
        'Giữ màn hình mở khi chuẩn bị và gửi bài. Bạn có thể hủy cho đến khi PostDee bắt đầu tạo bài đăng.',
        'Panatilihing bukas ang screen habang inihahanda at ipinapadala ang post. Puwede kang magkansela hanggang simulan ng PostDee ang paggawa ng post.',
      ],
      'กำลังหยุดการส่ง ร่างยังอยู่ในเครื่อง': [
        'Stopping. Your draft is still on this device.',
        'Đang dừng. Bản nháp vẫn còn trên thiết bị này.',
        'Humihinto. Nasa device na ito pa rin ang iyong draft.',
      ],
      'เริ่มสร้างโพสต์แล้ว ยกเลิกไม่ได้ เปิดหน้านี้ไว้จนเสร็จ': [
        'PostDee has started creating the post, so it cannot be cancelled. Keep this screen open until it finishes.',
        'PostDee đã bắt đầu tạo bài đăng nên không thể hủy. Giữ màn hình mở đến khi xong.',
        'Sinimulan na ng PostDee ang paggawa ng post kaya hindi na makakansela. Panatilihing bukas ang screen hanggang matapos.',
      ],
      'เริ่มสร้างโพสต์แล้ว ยกเลิกไม่ได้ กรุณารอจนเสร็จ': [
        'PostDee has started creating the post, so it cannot be cancelled. Please wait until it finishes.',
        'PostDee đã bắt đầu tạo bài đăng nên không thể hủy. Vui lòng đợi đến khi xong.',
        'Sinimulan na ng PostDee ang paggawa ng post kaya hindi na makakansela. Hintaying matapos.',
      ],
      'กำลังยกเลิกการส่ง กรุณารอสักครู่': [
        'Cancelling. Please wait a moment.',
        'Đang hủy. Vui lòng đợi một chút.',
        'Kinakansela. Sandali lang.',
      ],
    };
    final thai = await _context(tester, 'th');
    for (final thaiCopy in cases.keys) {
      expect(localizePublishFlowMessage(thai, thaiCopy), thaiCopy);
    }
    const cancelled = 'ยกเลิกการส่งแล้ว ฉบับร่างยังอยู่ในเครื่อง';
    const cancelledTranslations = [
      'Sending cancelled. Your draft is still on this device.',
      'Đã hủy gửi. Bản nháp vẫn còn trên thiết bị này.',
      'Kinansela ang pagpapadala. Nasa device na ito pa rin ang iyong draft.',
    ];
    expect(localizeUploaderMessage(thai, cancelled), cancelled);
    for (final (index, language) in ['en', 'vi', 'tl'].indexed) {
      final context = await _context(tester, language);
      for (final MapEntry(key: thaiCopy, value: translations) in cases.entries) {
        expect(localizePublishFlowMessage(context, thaiCopy),
            translations[index],
            reason: '$language: $thaiCopy');
      }
      // The composer's note after a cancel.
      expect(localizeUploaderMessage(context, cancelled),
          cancelledTranslations[index],
          reason: language);
    }
  });

  testWidgets('the HDR colour note reads naturally in all four languages',
      (tester) async {
    const thai = 'ปรับสีวิดีโอ HDR นี้ไม่สำเร็จ โพสต์อาจดูซีดกว่าคลิปต้นฉบับ';
    expect(publishHdrToneMapSkippedNote, thai);
    for (final (language, expected) in const [
      ('th', thai),
      (
        'en',
        'The colors of this HDR video could not be adjusted, so the post may look paler than the original clip.'
      ),
      (
        'vi',
        'Không điều chỉnh được màu của video HDR này, nên bài đăng có thể trông nhạt hơn clip gốc.'
      ),
      (
        'tl',
        'Hindi naayos ang kulay ng HDR video na ito, kaya maaaring mas maputla ang post kaysa sa orihinal na clip.'
      ),
    ]) {
      final context = await _context(tester, language);
      expect(localizePublishFlowMessage(context, thai), expected,
          reason: language);
    }
  });
}
