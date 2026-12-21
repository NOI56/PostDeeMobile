import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/features/shared/postdee_time_zone_note.dart';

void main() {
  test('GMT labels cover whole, half and negative offsets', () {
    expect(postDeeGmtOffsetLabel(Duration.zero), 'GMT');
    expect(postDeeGmtOffsetLabel(const Duration(hours: 7)), 'GMT+7');
    expect(postDeeGmtOffsetLabel(const Duration(hours: 5, minutes: 30)),
        'GMT+5:30');
    expect(postDeeGmtOffsetLabel(const Duration(hours: 9)), 'GMT+9');
    expect(postDeeGmtOffsetLabel(const Duration(hours: -3)), 'GMT-3');
    expect(postDeeGmtOffsetLabel(const Duration(hours: -3, minutes: -30)),
        'GMT-3:30');
  });

  test('the time zone line is translated in every catalog language', () {
    const english = 'Times in your time zone (GMT+7)';
    for (final code in ['vi', 'tl', 'ja', 'es', 'pt']) {
      final translated = translatePostDeeEnglish(code, english);
      expect(translated, isNot(english), reason: code);
      expect(translated, contains('GMT+7'), reason: code);
    }
  });

  testWidgets('the line names the zone of the given moment', (tester) async {
    late String line;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        line = postDeeLocalTimeZoneNote(context, now: DateTime(2026, 12, 22));
        return const SizedBox();
      }),
    ));
    final zone = postDeeGmtOffsetLabel(DateTime(2026, 12, 22).timeZoneOffset);
    expect(line, contains(zone));
  });
}
