import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/localization/postdee_ui_languages.dart';

import 'support/line_break_expectations.dart';
import 'support/web_composer_fakes.dart';

// Audit 2026-12-15: when the AI cannot write a caption the server answers with
// an uncharged template ("[เขียนเรื่องที่เห็นจริงในคลิปของคุณที่นี่]") marked
// `isFallback`. The phone never shows that text; the website put it in the
// caption box, where it could be posted. The website now treats the answer
// the way the phone does: the caption stays as it was and a notice says the
// AI could not write this time and what it cost.

const _aiCaption = 'Fresh mango sticky rice, ready today\n\n#mango #dessert';
const _failed =
    'AI could not analyze the video. Your original text is unchanged. Please try again later.';
const _unclear =
    'AI could not identify enough content. Try a video with clearer speech or visuals. Your original text is unchanged.';
const _noCharge = ' No AI credits used.';

final _thai = RegExp(r'[฀-๿]');

void main() {
  late FakeWebComposerGateway gateway;
  late FakeWebVideoPicker picker;
  late WebComposerHarness harness;

  setUp(() {
    gateway = FakeWebComposerGateway();
    picker = FakeWebVideoPicker();
    harness = WebComposerHarness(gateway, picker);
  });

  Future<void> open(WidgetTester tester,
      {String? caption, String language = 'en'}) async {
    useWebLayout();
    setWebScreen(tester, const Size(1280, 2600));
    await harness.pump(tester, language: language, initialCaption: caption);
    await pickWebVideo(tester, picker, webVideo(bytes: 5 * 1024 * 1024));
  }

  String captionText(WidgetTester tester) => tester
      .widget<TextField>(find.byKey(const ValueKey('web-composer-caption')))
      .controller!
      .text;

  final notice = find.byKey(const ValueKey('web-composer-ai-error'));
  final reopen = find.byKey(const ValueKey('web-composer-ai-reopen-result'));
  final sheet = find.byKey(const ValueKey('uploader-shared-ai-preview'));

  Finder inNotice(String text) =>
      find.descendant(of: notice, matching: findDisplayText(text));

  testWidgets('the template of a failed AI answer never fills the caption',
      (tester) async {
    gateway.captionResult = webCaptionTemplate();
    await open(tester);

    await tapKey(tester, 'web-composer-ai-caption');

    expect(captionText(tester), isEmpty);
    expect(find.textContaining('เขียนเรื่องที่เห็นจริง'), findsNothing);
    expect(inNotice('$_failed$_noCharge'), findsOneWidget);
    // Nothing was written, so there is no saved answer to open or choose.
    expect(reopen, findsNothing);
    expect(sheet, findsNothing);
    expect(gateway.captionRequests, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the seller\'s own words stay and the template is not offered',
      (tester) async {
    gateway.captionResult = webCaptionTemplate();
    await open(tester, caption: 'Mango sticky rice');

    await tapKey(tester, 'web-composer-ai-caption');

    expect(captionText(tester), 'Mango sticky rice');
    expect(sheet, findsNothing);
    expect(reopen, findsNothing);
    expect(inNotice('$_failed$_noCharge'), findsOneWidget);
  });

  testWidgets('a clip the AI cannot make out says what to try',
      (tester) async {
    gateway.captionResult = webCaptionTemplate(reason: 'INSUFFICIENT_EVIDENCE');
    await open(tester);

    await tapKey(tester, 'web-composer-ai-caption');

    expect(captionText(tester), isEmpty);
    expect(inNotice('$_unclear$_noCharge'), findsOneWidget);
  });

  testWidgets('a charged template does not claim it was free', (tester) async {
    gateway.captionResult = webCaptionTemplate(charged: true);
    await open(tester);

    await tapKey(tester, 'web-composer-ai-caption');

    expect(captionText(tester), isEmpty);
    expect(inNotice(_failed), findsOneWidget);
    expect(find.textContaining('No AI credits used'), findsNothing);
  });

  testWidgets('an earlier paid answer stays after a later failed one',
      (tester) async {
    await open(tester);
    await tapKey(tester, 'web-composer-ai-caption');
    expect(captionText(tester), _aiCaption);
    expect(reopen, findsOneWidget);

    gateway.captionResult = webCaptionTemplate();
    await tapKey(tester, 'web-composer-ai-caption');

    expect(captionText(tester), _aiCaption);
    expect(inNotice('$_failed$_noCharge'), findsOneWidget);
    // The saved answer is still the paid one, never the template.
    await tapKey(tester, 'web-composer-ai-reopen-result');
    expect(find.descendant(of: sheet, matching: find.text(_aiCaption)),
        findsOneWidget);
    expect(find.textContaining('เขียนเรื่องที่เห็นจริง'), findsNothing);
  });

  testWidgets('a good answer after a failed one clears the notice',
      (tester) async {
    gateway.captionResult = webCaptionTemplate();
    await open(tester);
    await tapKey(tester, 'web-composer-ai-caption');
    expect(notice, findsOneWidget);

    gateway.captionResult = null;
    await tapKey(tester, 'web-composer-ai-caption');

    expect(notice, findsNothing);
    expect(captionText(tester), _aiCaption);
  });

  testWidgets('Thai shows the phone\'s own wording', (tester) async {
    gateway.captionResult = webCaptionTemplate();
    await open(tester, language: 'th');

    await tapKey(tester, 'web-composer-ai-caption');

    expect(
        inNotice(
            'AI วิเคราะห์คลิปไม่สำเร็จ ข้อความเดิมยังอยู่ ลองใหม่ได้ภายหลัง ไม่ใช้เครดิต AI'),
        findsOneWidget);
    expect(captionText(tester), isEmpty);
  });

  for (final language in postDeeUiLanguages
      .where((language) => !const ['th', 'en'].contains(language.code))) {
    testWidgets('${language.code} reads the notice in its own language',
        (tester) async {
      gateway.captionResult = webCaptionTemplate();
      await open(tester, language: language.code);

      await tapKey(tester, 'web-composer-ai-caption');

      final failed = translatePostDeeEnglish(language.code, _failed);
      final noCharge = translatePostDeeEnglish(language.code, _noCharge);
      expect(failed, isNot(_failed), reason: 'translated');
      expect(noCharge, isNot(_noCharge), reason: 'translated');
      expect(inNotice('$failed$noCharge'), findsOneWidget);
      final shown = tester
          .widgetList<Text>(
              find.descendant(of: notice, matching: find.byType(Text)))
          .map((text) => text.data ?? '')
          .join();
      expect(_thai.hasMatch(shown), isFalse, reason: shown);
      expect(captionText(tester), isEmpty);
    });
  }
}
