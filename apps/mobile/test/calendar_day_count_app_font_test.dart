import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/calendar_day_count_harness.dart';

// The week strip's day counts with the app font, as a phone draws Thai and
// Latin text: the languages whose words fit keep them, the others switch to
// a short form or the number. Japanese is checked in
// `calendar_day_count_test.dart`: once this file loads the app font, the
// test engine draws Japanese glyphs narrower than a phone does.

void main() {
  setUpAll(() async {
    final anuphan = FontLoader('Anuphan');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      anuphan.addFont(
          rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
    }
    await anuphan.load();
    final prompt = FontLoader('Prompt');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      prompt.addFont(rootBundle.load('assets/fonts/prompt/Prompt-$weight.ttf'));
    }
    await prompt.load();
  });

  // Thai, English, Filipino and Portuguese fit and stay as they were;
  // Vietnamese uses its short form; Spanish has none and shows the number.
  const expected = {
    'th': ('1 โพสต์', '2 โพสต์'),
    'en': ('1 post', '2 posts'),
    'tl': ('1 post', '2 post'),
    'pt': ('1 post', '2 posts'),
    'vi': ('1 bài', '2 bài'),
    'es': ('1', '2'),
  };
  for (final width in const [361.0, 393.0, 412.0]) {
    for (final MapEntry(key: language, value: (one, two)) in expected.entries) {
      testWidgets('$language week strip counts at ${width}dp', (tester) async {
        await pumpCalendarWeek(tester, language: language, width: width);

        expect(calendarDayCountText(tester, 9), one);
        expect(calendarDayCountText(tester, 10), two);
        expectDayCountsReadableAndApart(tester, language);
      });
    }
  }
}
