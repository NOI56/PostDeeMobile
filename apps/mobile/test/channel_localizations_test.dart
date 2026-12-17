import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/features/uploader/channel_localizations.dart';

Future<BuildContext> _context(WidgetTester tester, {String? language}) async {
  late BuildContext result;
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
      home: Builder(builder: (context) {
        result = context;
        return const SizedBox();
      })));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('Thai fallback and explicit Thai preserve original messages',
      (tester) async {
    for (final language in <String?>[null, 'th']) {
      final context = await _context(tester, language: language);
      expect(channelUsesThai(context), isTrue);
      expect(localizeChannelMessage(context, 'บันทึกการตั้งค่า'),
          'บันทึกการตั้งค่า');
      expect(channelText(context, 'ไทย', 'English'), 'ไทย');
    }
  });
  testWidgets('known app controls and validations render English',
      (tester) async {
    final context = await _context(tester, language: 'en');
    expect(
        localizeChannelMessage(context, 'บันทึกการตั้งค่า'), 'Save settings');
    expect(localizeChannelMessage(context, 'ยังอ่านชื่อบัญชีไม่ได้'),
        "Couldn't read the account name yet");
    expect(localizeChannelMessage(context, 'เลือกผู้ที่สามารถดูวิดีโอ TikTok'),
        'Choose who can view this TikTok video.');
    expect(localizeChannelMessage(context, 'เพิ่มชื่อวิดีโอ YouTube'),
        'Add a YouTube video title.');
  });
  testWidgets('closed TikTok Direct Post copy has Thai and English',
      (tester) async {
    const english = {
      tikTokDirectPostClosedMessage:
          'Direct Post to TikTok is not available yet. Send this video to TikTok as a draft instead.',
      tikTokDirectPostSwitchedMessage:
          'Direct Post to TikTok is not available yet. This video will be sent to TikTok as a draft.',
      tikTokDirectPostRefusedMessage:
          'Direct Post to TikTok is not available yet, so this post was not sent. Send it to TikTok as a draft instead and try again.',
    };
    var context = await _context(tester, language: 'th');
    for (final thai in english.keys) {
      expect(localizeChannelMessage(context, thai), thai);
    }
    context = await _context(tester, language: 'en');
    for (final entry in english.entries) {
      expect(localizeChannelMessage(context, entry.key), entry.value);
    }
  });
  testWidgets(
      'strict dynamic patterns preserve numeric values and unknown text',
      (tester) async {
    final context = await _context(tester, language: 'en');
    expect(localizeChannelMessage(context, 'เชื่อมต่อแล้ว 1 ช่องทาง'),
        '1 channel connected');
    expect(localizeChannelMessage(context, 'เชื่อมต่อแล้ว 4 ช่องทาง'),
        '4 channels connected');
    expect(localizeChannelMessage(context, 'โพสต์ตรง · เฉพาะฉัน'),
        'Direct post · Only me');
    for (final raw in [
      'provider: บันทึกการตั้งค่า',
      'เชื่อมต่อแล้ว 4 ช่องทาง\n',
      'โพสต์ตรง · ร้านของฉัน',
      'merchant supplied caption'
    ]) {
      expect(localizeChannelMessage(context, raw), raw);
    }
  });
  testWidgets(
      'the create-post channel count reads like Home in every language '
      '(2026-12-18)', (tester) async {
    const expected = {
      'en': 'Connected 2/5 channels',
      'vi': 'Đã kết nối 2/5 kênh',
      'tl': 'Nakakonekta ang 2/5 channel',
      'ja': '2/5チャンネル連携済み',
      'es': '2/5 canales conectados',
      'pt': '2/5 canais conectados',
    };
    for (final entry in expected.entries) {
      final context = await _context(tester, language: entry.key);
      expect(localizeChannelMessage(context, 'เชื่อมต่อแล้ว 2/5 ช่องทาง'),
          entry.value,
          reason: entry.key);
    }
    final context = await _context(tester, language: 'en');
    // Reminder kinds no longer raise the count past the channels listed,
    // but a larger count still translates.
    expect(localizeChannelMessage(context, 'เชื่อมต่อแล้ว 12/12 ช่องทาง'),
        'Connected 12/12 channels');
    expect(localizeChannelMessage(context, 'เชื่อมต่อแล้ว 2/5 ช่องทาง\n'),
        'เชื่อมต่อแล้ว 2/5 ช่องทาง\n');
  });
  testWidgets('known readiness prefixes preserve unknown provider payloads',
      (tester) async {
    final context = await _context(tester, language: 'en');
    expect(
        localizeChannelMessage(context, 'TikTok: ต้องเชื่อมบัญชีนี้อีกครั้งก่อนโพสต์'),
        'TikTok: Reconnect this account before posting');
    expect(
        localizeChannelMessage(context,
            'บัญชี Facebook Reels เปลี่ยนแล้ว กรุณารีเฟรชช่องทางและตรวจทานใหม่'),
        'The Facebook Reels account has changed. Refresh channels and review your settings again.');
    for (final raw in [
      'My store: ต้องเชื่อมบัญชีนี้อีกครั้งก่อนโพสต์',
      'TikTok: provider supplied detail',
      'บัญชี ร้านของฉัน เปลี่ยนแล้ว กรุณารีเฟรชช่องทางและตรวจทานใหม่'
    ]) {
      expect(localizeChannelMessage(context, raw), raw);
    }
  });
  testWidgets('remembered-settings and connection errors use exact app keys',
      (tester) async {
    final context = await _context(tester, language: 'en');
    expect(
        localizeChannelMessage(
            context, 'ตรวจสอบช่องทางที่เชื่อมต่อไม่สำเร็จ ลองใหม่อีกครั้ง'),
        'Could not check connected channels. Please try again.');
    expect(
        localizeChannelMessage(context,
            'ใช้การตั้งค่ากับคลิปนี้แล้ว แต่จำค่าไว้ใช้ครั้งถัดไปไม่สำเร็จ'),
        'Settings applied to this video, but they could not be remembered for next time.');
    expect(
        localizeChannelMessage(context,
            'โหลดค่าที่จำไว้ไม่สำเร็จ กรุณาเปิดตั้งค่าช่องทางเพื่อตรวจสอบก่อน'),
        'Could not load remembered settings. Open channel settings to review them first.');
    expect(
        localizeChannelMessage(
            context, 'ยังตรวจไม่ได้ว่าโพสต์ได้ไหม กด “ตรวจอีกครั้ง” ก่อนโพสต์'),
        "Couldn't check whether posting is allowed. Tap “Check again” before posting.");
  });
  testWidgets('policy fallback translates only the two actual public URLs',
      (tester) async {
    final context = await _context(tester, language: 'en');
    const prefix =
        'เปิดเงื่อนไข TikTok ไม่สำเร็จ ลองใหม่หรือเปิดลิงก์นี้ในเบราว์เซอร์: ';
    for (final url in [
      'https://www.tiktok.com/legal/page/global/music-usage-confirmation/en',
      'https://www.tiktok.com/legal/page/global/bc-policy/en'
    ]) {
      expect(localizeChannelMessage(context, '$prefix$url'),
          'Could not open TikTok terms. Try again or open this link in your browser: $url');
    }
    const unknown = '${prefix}https://unknown.example/raw';
    expect(localizeChannelMessage(context, unknown), unknown);
  });
  testWidgets('leaf locale changes never translate identical merchant text',
      (tester) async {
    final locale = ValueNotifier(const Locale('th'));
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
              ChannelText('บันทึกการตั้งค่า'),
              Text('บันทึกการตั้งค่า', key: ValueKey('raw-title'))
            ]))));
    await tester.pumpAndSettle();
    expect(find.text('บันทึกการตั้งค่า'), findsNWidgets(2));
    locale.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(find.text('Save settings'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('raw-title'))).data,
        'บันทึกการตั้งค่า');
    locale.value = const Locale('th');
    await tester.pumpAndSettle();
    expect(find.text('บันทึกการตั้งค่า'), findsNWidgets(2));
  });
  testWidgets('AI YouTube title copy has all four languages (2026-11-27)',
      (tester) async {
    const copy = {
      'AI ตั้งชื่อนี้จากคลิป': {
        'en': 'AI wrote this title from your clip.',
        'vi': 'AI đặt tiêu đề này từ clip của bạn.',
        'tl': 'Ginawa ng AI ang pamagat na ito mula sa clip mo.',
      },
      'เว้นว่างเพื่อใช้ชื่อที่ AI ตั้ง': {
        'en': 'Leave blank to use the title AI wrote.',
        'vi': 'Để trống để dùng tiêu đề AI đã đặt.',
        'tl': 'Iwanang blangko para gamitin ang pamagat na ginawa ng AI.',
      },
      'ใช้ชื่อที่ AI ตั้ง': {
        'en': 'Use AI title',
        'vi': 'Dùng tiêu đề AI đặt',
        'tl': 'Gamitin ang pamagat ng AI',
      },
    };
    var context = await _context(tester, language: 'th');
    for (final thai in copy.keys) {
      expect(localizeChannelMessage(context, thai), thai);
    }
    for (final language in ['en', 'vi', 'tl']) {
      context = await _context(tester, language: language);
      for (final entry in copy.entries) {
        expect(localizeChannelMessage(context, entry.key),
            entry.value[language], reason: '$language ${entry.key}');
      }
    }
  });
}
