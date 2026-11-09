import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/clip_group_caption_chrome.dart';

/// The grouped-clip header follows the normal create-post header: a compact
/// title, no tagline, and a labeled "save draft" text button.
Widget _app(Locale locale) => MaterialApp(
      theme: AppTheme.light,
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        body: ClipGroupCaptionHeader(onBack: () {}, onSave: () {}, stage: 0),
      ),
    );

void main() {
  for (final (locale, title, save, tagline) in [
    (const Locale('th'), 'สร้างโพสต์', 'บันทึกร่าง', 'เตรียมคลิป แล้วตรวจทานก่อนส่ง'),
    (const Locale('en'), 'Create post', 'Save draft',
        'Prepare your clips, then review before sending.'),
  ]) {
    testWidgets('grouped clip header matches the create-post header ($locale)',
        (tester) async {
      await tester.pumpWidget(_app(locale));
      await tester.pumpAndSettle();

      expect(find.text(tagline), findsNothing);
      final titleText = tester.widget<Text>(find.text(title));
      expect(titleText.style?.fontSize, AppTheme.fontHeading);

      final saveButton = find.byKey(const ValueKey('clip-group-header-save'));
      expect(find.descendant(of: saveButton, matching: find.text(save)),
          findsOneWidget);
    });
  }
}
