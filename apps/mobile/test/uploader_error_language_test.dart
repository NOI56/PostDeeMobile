import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_notice.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'uploader_caption_english_test.dart';
import 'uploader_channels_english_test.dart';
import 'uploader_video_english_test.dart';

const _apiMessages = <int, (String, String)>{
  401: (
    'กรุณาเข้าสู่ระบบใหม่ แล้วลองอีกครั้ง',
    'Please sign in again and retry.'
  ),
  429: (
    'มีคำขอมากเกินไป กรุณารอสักครู่แล้วลองใหม่',
    'Too many requests. Wait a moment and try again.'
  ),
  503: (
    'ระบบ PostDee ไม่พร้อมใช้งานชั่วคราว กรุณาลองใหม่ภายหลัง',
    'PostDee is temporarily unavailable. Please try again later.'
  ),
};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance.signIn(
        const AuthSession(userId: videoEnglishOwner, idToken: 'fake-token'));
  });
  tearDown(() {
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.light);
  });

  for (final language in ['th', 'en']) {
    for (final status in [400, 401, 429, 503]) {
      testWidgets('AI caption $status displays customer copy in $language',
          (tester) async {
        final fixture = CaptionEnglishFixture(locale: Locale(language))
          ..aiError = ApiException('raw-provider-error', statusCode: status);
        addTearDown(fixture.dispose);
        await fixture.mount(tester);
        await tapCaptionEnglishControl(tester, 'uploader-ai-generate-button');
        final expected = _apiMessages[status] ??
            (
              'ให้ AI คิดแคปชั่นไม่สำเร็จ กรุณาลองใหม่อีกครั้ง',
              'AI could not write a caption. Please try again.'
            );
        final notice = tester.widget<PostDeeNotice>(
            find.byKey(const ValueKey('uploader-ai-caption-info')));
        expect(notice.message, language == 'th' ? expected.$1 : expected.$2);
        expect(notice.message, isNot(contains('raw-provider')));
        expect(RegExp(r'[\u0E00-\u0E7F]').hasMatch(notice.message),
            language == 'th');
        expect(fixture.requests, hasLength(1));
        expect(tester.takeException(), isNull);
      });
    }

    for (final entry in _apiMessages.entries) {
      testWidgets(
          'caption templates ${entry.key} displays customer copy in $language',
          (tester) async {
        final fixture = CaptionEnglishFixture(locale: Locale(language))
          ..templateError = ApiException('Authenticated user is required',
              statusCode: entry.key);
        addTearDown(fixture.dispose);
        await fixture.mount(tester);
        await tapCaptionEnglishControl(tester, 'uploader-templates-panel');
        final load =
            find.text(language == 'th' ? 'โหลดเทมเพลต' : 'Load templates');
        await revealCaptionEnglishControl(tester, load);
        await tester.tap(load);
        await tester.pumpAndSettle();
        expect(find.text(language == 'th' ? entry.value.$1 : entry.value.$2),
            findsOneWidget);
        expect(find.text('Authenticated user is required'), findsNothing);
        expect(fixture.templateReads, 1);
        expect(fixture.requests, isEmpty);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('malformed readiness message is localized in $language',
        (tester) async {
      const thai = 'ตรวจสอบความพร้อมของช่องทางไม่สำเร็จ กรุณาลองอีกครั้ง';
      final fixture = ChannelsEnglishFixture(locale: Locale(language))
        ..connections = [channelEnglishConnections.first]
        ..readinessError = const ApiException(thai);
      addTearDown(fixture.dispose);
      await fixture.mount(tester);
      expect(
          find.text(language == 'th'
              ? thai
              : 'Could not check channel readiness. Please try again.'),
          findsOneWidget);
      expect(fixture.readinessReads, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
