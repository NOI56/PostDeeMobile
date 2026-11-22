import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/age_confirmation/age_confirmation_screen.dart';
import 'package:postdee_mobile/features/notifications/notifications_screen.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'onboarding_english_test.dart' show loadOnboardingEnglishFonts;
import 'support/line_break_expectations.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart'
    show VideoEnglishFixture, videoEnglishOwner;

// Thai has no spaces, so Flutter may break a line between the two dictionary
// words of a compound the seller reads as one word ("ทุก|ที่"). The
// 2026-11-17 design review found such splits at 360 dp with 1.3x text and at
// 2.0x text on these screens.

const _small = Size(360, 740);
const _large = Size(393, 852);

Future<void> _useView(WidgetTester tester, Size size) async {
  await tester.runAsync(loadOnboardingEnglishFonts);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _app(Widget home, {double scale = 1}) => MaterialApp(
    locale: const Locale('th'),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: AppTheme.light,
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            disableAnimations: true, textScaler: TextScaler.linear(scale)),
        child: child!),
    home: home);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _ConnectedApi extends PostDeeApiClient {
  static const accounts = [
    SocialConnectionResult(
        platform: 'TIKTOK',
        connected: true,
        displayName: 'minimal.shop',
        connectionId: 'tt1'),
    SocialConnectionResult(
        platform: 'YOUTUBE_SHORTS',
        connected: true,
        displayName: 'Minimal Shop TH',
        connectionId: 'yt1'),
    SocialConnectionResult(
        platform: 'INSTAGRAM_REELS',
        connected: true,
        displayName: 'minimalshop.th',
        connectionId: 'ig1'),
    SocialConnectionResult(
        platform: 'FACEBOOK_REELS',
        connected: true,
        displayName: 'ร้านมินิมอล',
        connectionId: 'fb1'),
  ];

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async =>
      accounts;

  @override
  Future<List<SocialConnectionResult>> refreshSocialConnections() async =>
      accounts;
}

void main() {
  group('keepWordsTogether', () {
    test('joins the parts of known Thai compounds', () {
      expect(keepWordsTogether('ขายได้ทุกที่'), 'ขายได้ทุก⁠ที่');
      expect(keepWordsTogether('ยืนยันอายุก่อนใช้งาน'),
          'ยืนยันอายุก่อนใช้⁠งาน');
      expect(keepWordsTogether('ทุกช่องทาง'), 'ทุกช่อง⁠ทาง');
      // "ปี" belongs to the entry: alone, the breaker reads "ปีบ|ริ...".
      expect(keepWordsTogether('20 ปีบริบูรณ์'),
          '20 ปี⁠บริ⁠บูรณ์');
      expect(keepWordsTogether('บริบูรณ์'), 'บริ⁠บูรณ์');
      expect(keepWordsTogether('ผู้ให้บริการ AI ภายนอก'),
          'ผู้⁠ให้⁠บริการ AI ภายนอก');
    });

    test('keeps a number with the word after it', () {
      expect(keepWordsTogether('อายุ 18 ปี'), 'อายุ 18 ปี');
      expect(keepWordsTogether('เชื่อมต่อแล้ว 4/4 ช่องทาง'),
          'เชื่อมต่อแล้ว 4/4 ช่อง⁠ทาง');
      expect(keepWordsTogether('at least 18 (20 in Thailand)'),
          'at least 18 (20 in Thailand)');
    });

    test('leaves other text alone and is safe to repeat', () {
      expect(keepWordsTogether('Post once. Sell everywhere.'),
          'Post once. Sell everywhere.');
      final once = keepWordsTogether('ลงครั้งเดียว ขายได้ทุกที่ 4 ช่องทาง');
      expect(keepWordsTogether(once), once);
    });

    testWidgets('stops the line breaker from splitting a compound',
        (tester) async {
      await tester.runAsync(loadOnboardingEnglishFonts);
      const plain = 'ลงครั้งเดียว ขายได้ทุกที่';
      final glued = keepWordsTogether(plain);
      const style = TextStyle(
          fontFamily: 'Anuphan', fontSize: 26, fontWeight: FontWeight.w700);
      // The text before the compound is the same in both strings.
      final start = plain.indexOf('ทุกที่');
      bool splits(String text, double width) {
        final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: TextDirection.ltr)
          ..layout(maxWidth: width);
        final boxes = painter.getBoxesForSelection(
            TextSelection(baseOffset: start, extentOffset: text.length));
        painter.dispose();
        return boxes.map((box) => box.top.round()).toSet().length > 1;
      }

      var plainSplit = false;
      for (var width = 400.0; width >= 140; width -= 5) {
        plainSplit = plainSplit || splits(plain, width);
        expect(splits(glued, width), isFalse, reason: 'width $width');
      }
      expect(plainSplit, isTrue,
          reason: 'the plain headline should show the split this fixes');
    });
  });

  group('screens keep words whole on small phones and large text', () {
    setUp(() => SharedPreferences.setMockInitialValues(
        {'postdee_onboarding_seen': true}));
    tearDown(() {
      PostDeeAuthSessionStore.instance.clear();
      AppTheme.applyThemeMode(ThemeMode.light);
    });

    testWidgets('login headline keeps ทุกที่ together', (tester) async {
      await _useView(tester, _small);
      final language =
          PostDeeLanguageController(initialLocale: const Locale('th'));
      addTearDown(language.dispose);
      await tester.pumpWidget(
          _app(PostDeeShell(languageController: language), scale: 1.3));
      await _settle(tester);
      expectWordOnOneLine(
          tester, findDisplayText('ลงครั้งเดียว ขายได้ทุกที่'), 'ทุกที่');
    });

    testWidgets('age confirmation keeps ใช้งาน and ปีบริบูรณ์ together',
        (tester) async {
      await _useView(tester, _large);
      await tester.pumpWidget(_app(
          AgeConfirmationScreen(onConfirmed: () {}, onUnderAge: () {}),
          scale: 2));
      await _settle(tester);
      expectWordOnOneLine(
          tester, findDisplayText('ยืนยันอายุก่อนใช้งาน'), 'ใช้งาน');
      final body = find.byWidgetPredicate((widget) =>
          widget is Text && (widget.data ?? '').startsWith('PostDee เปิดให้'));
      expectWordOnOneLine(tester, body, 'ปีบริบูรณ์');
      expectWordOnOneLine(tester, body, 'นิติภาวะ');
    });

    testWidgets('notifications device note keeps ใช้งาน together',
        (tester) async {
      await _useView(tester, _small);
      await tester.pumpWidget(_app(
          NotificationsScreen(
              center: PostDeeNotificationCenter()
                ..add(PostDeeNotification(
                    title: 'โพสต์สำเร็จ',
                    body: 'ส่งครบแล้ว',
                    receivedAt: DateTime(2026, 11, 17, 9),
                    postId: 'p1'))),
          scale: 1.3));
      await _settle(tester);
      expectWordOnOneLine(
          tester,
          findDisplayText('รายการที่ได้รับบนอุปกรณ์นี้ในรอบการใช้งานนี้'),
          'ใช้งาน');
      // Holding one compound must not push the break into a neighbour.
      expectWordOnOneLine(
          tester,
          findDisplayText('รายการที่ได้รับบนอุปกรณ์นี้ในรอบการใช้งานนี้'),
          'รอบ');
    });

    testWidgets('connections keep channel names and handles whole',
        (tester) async {
      PostDeeAuthSessionStore.instance
          .signIn(const AuthSession(userId: 'seller', idToken: 'token'));
      await _useView(tester, _small);
      await tester
          .pumpWidget(_app(ConnectionsScreen(apiClient: _ConnectedApi()), scale: 1.3));
      await _settle(tester);
      expectWordOnOneLine(tester, findDisplayText('Instagram Reels'), 'Instagram');
      expectWordOnOneLine(tester, findDisplayText('minimalshop.th'), 'minimalshop.th');
      expectWordOnOneLine(
          tester, findDisplayText('เชื่อมต่อแล้ว 4/4 ช่องทาง'), 'ช่องทาง');
      expect(tester.takeException(), isNull);
    });

    testWidgets('create post keeps Back and the caption switch whole',
        (tester) async {
      PostDeeAuthSessionStore.instance.signIn(
          const AuthSession(userId: videoEnglishOwner, idToken: 'token'));
      await _useView(tester, _small);
      final fixture = VideoEnglishFixture(
          locale: const Locale('th'), scale: 1.3);
      fixture.initialVideo = fixture.makeVideo('clip.mp4');
      addTearDown(fixture.dispose);
      await fixture.mount(tester);
      await goToUploaderStep(tester, 1);
      await tester.pumpAndSettle();
      expectSingleLine(tester,
          find.descendant(
              of: find.byKey(const ValueKey('uploader-wizard-back')),
              matching: find.byType(Text)));
      final toggle = find.descendant(
          of: find.byKey(const ValueKey('uploader-platform-captions-toggle')),
          matching: findDisplayText('ใช้แคปชั่นแยกตามช่องทาง'));
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      expectWordOnOneLine(tester, toggle, 'ช่องทาง');
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('create post step names stay on one line at 2x text',
        (tester) async {
      PostDeeAuthSessionStore.instance.signIn(
          const AuthSession(userId: videoEnglishOwner, idToken: 'token'));
      await _useView(tester, _large);
      final fixture = VideoEnglishFixture(locale: const Locale('th'), scale: 2);
      addTearDown(fixture.dispose);
      await fixture.mount(tester);
      for (final name in ['คลิป', 'แคปชั่น', 'ช่องทาง', 'ตรวจทาน']) {
        expectSingleLine(
            tester,
            find.descendant(
                of: find.byKey(ValueKey('uploader-progress-${[
                  'คลิป',
                  'แคปชั่น',
                  'ช่องทาง',
                  'ตรวจทาน'
                ].indexOf(name)}')),
                matching: find.text(name)));
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
