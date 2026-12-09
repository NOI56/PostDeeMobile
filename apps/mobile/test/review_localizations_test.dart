import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/features/uploader/review_localizations.dart';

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
  testWidgets('Thai fallback is exact and non-Thai uses English',
      (tester) async {
    for (final language in <String?>[null, 'th', 'en', 'id']) {
      final context = await _context(tester, language);
      final thai = language == null || language == 'th';
      expect(reviewUsesThai(context), thai);
      expect(localizeReviewMessage(context, 'พรีวิว'),
          thai ? 'พรีวิว' : 'Preview');
      expect(reviewText(context, 'ไทย', 'English'), thai ? 'ไทย' : 'English');
    }
  });
  testWidgets('post credit shortage keeps Thai and translates to English',
      (tester) async {
    expect(
        localizeReviewMessage(
            await _context(tester, 'th'), postCreditShortageMessage),
        postCreditShortageMessage);
    expect(
        localizeReviewMessage(
            await _context(tester, 'en'), postCreditShortageMessage),
        postCreditShortageEnglishMessage);
  });
  testWidgets('strict outcomes retain draft destination, count and local clock',
      (tester) async {
    final context = await _context(tester, 'en');
    expect(localizeReviewMessage(context, 'โพสต์ไปยัง 1 ช่องทาง'),
        'Post to 1 channel');
    expect(localizeReviewMessage(context, 'โพสต์ไปยัง 4 ช่องทาง'),
        'Post to 4 channels');
    expect(
        localizeReviewMessage(
            context, 'ส่งเป็นร่างเข้า TikTok ส่งไปจริงและใช้เครดิตโพสต์'),
        'Send as draft to TikTok. This really sends the video and uses your post credits.');
    expect(
        localizeReviewMessage(context,
            'ส่งเข้าร่าง Facebook Page เวลา 30 ต.ค. 09:05 น. ส่งไปจริงและใช้เครดิตโพสต์'),
        'Send to Facebook Page drafts on 30 Oct at 09:05. This really sends the post and uses your post credits.');
    expect(
        localizeReviewMessage(
            context, 'โพสต์ตรง (เฉพาะฉัน) TikTok อาจประมวลผลหลายนาที'),
        'Direct post (Only me). TikTok may take several minutes to process.');
  });
  testWidgets('known answer details translate but unknown raw data never does',
      (tester) async {
    final context = await _context(tester, 'en');
    expect(localizeReviewMessage(context, 'สำหรับเด็ก: ไม่ใช่'),
        'Made for kids: No');
    expect(
        localizeReviewMessage(context, 'สร้างโดย AI: ยังไม่ระบุ (ไม่บังคับ)'),
        'AI-generated: Not specified (optional)');
    for (final raw in [
      'ชื่อวิดีโอ: พรีวิว',
      'provider: พรีวิว',
      'โพสต์ไปยัง 4 ช่องทาง\n',
      'ส่งเป็นร่างเข้า ร้านของฉัน ส่งไปจริงและใช้เครดิตโพสต์',
      'สำหรับเด็ก: ข้อมูลร้าน'
    ]) {
      expect(localizeReviewMessage(context, raw), raw);
    }
  });
  testWidgets(
      'schedule policy translates only limits from 1 to 365 days',
      (tester) async {
    final context = await _context(tester, 'en');
    // Starter 10, Pro 15, Business 30 (2026-12-09), or any whole number of
    // days the server names in maxScheduleAheadDays (read as 0 to 365).
    for (final days in [1, 10, 15, 30, 365]) {
      final base =
          'ตั้งเวลาโพสต์ล่วงหน้าได้สูงสุด $days วัน กรุณาเลือกเวลาใหม่';
      expect(localizeReviewMessage(context, base),
          'You can schedule posts up to $days days ahead. Choose another time.');
      expect(
          localizeReviewMessage(context,
              '$base หากเคยกดยืนยันแล้ว ให้ตรวจปฏิทินก่อนเริ่มโพสต์ใหม่'),
          'You can schedule posts up to $days days ahead. Choose another time. If you already confirmed, check Calendar before starting a new post.');
    }
    for (final days in ['0', '366', '999', '1000', '010']) {
      final raw = 'ตั้งเวลาโพสต์ล่วงหน้าได้สูงสุด $days วัน กรุณาเลือกเวลาใหม่';
      expect(localizeReviewMessage(context, raw), raw, reason: days);
      final planLine = 'แพ็กเกจ Pro ตั้งเวลาล่วงหน้าได้สูงสุด $days วัน';
      expect(localizeReviewMessage(context, planLine), planLine, reason: days);
    }
    expect(
        localizeReviewMessage(
            context, 'การตั้งเวลาโพสต์ต้องใช้แพ็กเกจแบบชำระเงิน (Starter ขึ้นไป)'),
        'Scheduling requires a paid plan (Starter or higher).');
    expect(
        localizeReviewMessage(
            context, 'ตรวจสอบแพ็กเกจไม่สำเร็จ กรุณาลองใหม่ก่อนตั้งเวลา'),
        'Could not verify your plan. Try again before scheduling.');
    expect(
        localizeReviewMessage(context,
            'Starter ตั้งเวลาล่วงหน้าได้ 10 วัน · Pro 15 วัน · Business 30 วัน กรุณาเลือกเวลาใหม่'),
        'Starter can schedule up to 10 days ahead, Pro up to 15 days and Business up to 30 days. Choose another time.');
    expect(
        localizeReviewMessage(
            context, 'แพ็กเกจ Pro ตั้งเวลาล่วงหน้าได้สูงสุด 15 วัน'),
        'Pro: schedule up to 15 days ahead');
    expect(
        localizeReviewMessage(context,
            'ตั้งเวลาโพสต์ล่วงหน้าได้สูงสุด 15 วัน กรุณาเลือกเวลาใหม่'),
        'You can schedule posts up to 15 days ahead. Choose another time.');
  });
  testWidgets(
      'phone verification explains free post units without changing Thai',
      (tester) async {
    final context = await _context(tester, 'en');
    expect(
        localizeReviewMessage(context, 'ยืนยันเบอร์โทรก่อน จึงจะใช้เครดิตฟรีได้'),
        'Verify your phone number to use your free credits.');
  });
  testWidgets('draft readiness accepts only an exact finite platform list',
      (tester) async {
    final context = await _context(tester, 'en');
    expect(
        localizeReviewMessage(context,
            'เชื่อมช่องทางที่เก็บไว้ในร่างให้ครบก่อนโพสต์: TikTok, Facebook Reels'),
        'Reconnect all channels saved in this draft before posting: TikTok, Facebook Reels');
    for (final raw in [
      'เชื่อมช่องทางที่เก็บไว้ในร่างให้ครบก่อนโพสต์: My shop',
      'เชื่อมช่องทางที่เก็บไว้ในร่างให้ครบก่อนโพสต์: TikTok, Unknown',
      'เชื่อมช่องทางที่เก็บไว้ในร่างให้ครบก่อนโพสต์: TikTok\n',
      'เชื่อมช่องทางที่เก็บไว้ในร่างให้ครบก่อนโพสต์: TikTok, TikTok'
    ]) {
      expect(localizeReviewMessage(context, raw), raw);
    }
  });
}
