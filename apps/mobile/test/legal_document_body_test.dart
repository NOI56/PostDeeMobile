import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/legal/legal_document_body.dart';
import 'package:postdee_mobile/features/legal/legal_document_screen.dart';
import 'package:postdee_mobile/features/legal/postdee_legal_translations.dart';

/// The body [LegalDocumentScreen] shows for a built-in document.
String _bodyFor(LegalDocument document, String code) => code == 'th'
    ? document.body
    : postDeeLegalBody(document.englishTitle!, code) ?? document.englishBody!;

Widget _app(Widget home, String code) => MaterialApp(
      theme: AppTheme.light,
      locale: Locale(code),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    );

void main() {
  group('parseLegalBody', () {
    const documents = {
      'privacy': PostDeeLegalDocuments.privacyPolicy,
      'terms': PostDeeLegalDocuments.termsOfService,
    };
    for (final MapEntry(key: name, value: document) in documents.entries) {
      for (final code in const ['th', 'en', 'vi', 'tl', 'ja']) {
        test('$name in $code reads back exactly and has its sections', () {
          final body = _bodyFor(document, code);
          final blocks = parseLegalBody(body);
          expect(joinLegalBlocks(blocks), body);
          // Intro paragraph first, then headed sections of bullets, then
          // the single-line contact and full-document blocks.
          expect(blocks.first.heading, isNull);
          final sections = blocks.where((block) => block.heading != null);
          expect(sections.length, greaterThanOrEqualTo(6));
          for (final section in sections) {
            expect(section.lines, isNotEmpty);
            expect(section.lines.every((line) => line.bullet), isTrue);
            expect(section.heading, isNot(startsWith('- ')));
          }
          expect(blocks.last.heading, isNull);
          expect(
              blocks.last.lines.single.text, contains('https://postdee.link/'));
        });
      }
    }

    test('any other shape reads back exactly and keeps every line', () {
      const odd = [
        '',
        '\n',
        '\n\n',
        '\n\n\n',
        'Heading only',
        '- lonely bullet',
        '- \n- ',
        'Heading\n- a\nplain after bullets\n- b',
        'Para one\nPara two\n\n\n\nHeading\n- x\n- y\n\n',
        '- first\nnot a heading\n- second',
        'Heading\n-not a bullet\n- bullet',
        ' - indented\n\n  \n\nTrailing',
      ];
      for (final body in odd) {
        final blocks = parseLegalBody(body);
        expect(joinLegalBlocks(blocks), body, reason: body);
      }
      final mixed =
          parseLegalBody('Heading\n- a\nplain after bullets\n- b').single;
      expect(mixed.heading, isNull);
      expect([
        for (final line in mixed.lines) (line.text, line.bullet)
      ], [
        ('Heading', false),
        ('a', true),
        ('plain after bullets', false),
        ('b', true),
      ]);
      final section = parseLegalBody('Heading\n- x\n- y').single;
      expect(section.heading, 'Heading');
      expect([for (final line in section.lines) line.text], ['x', 'y']);
    });
  });

  group('LegalDocumentScreen', () {
    for (final (code, heading, bullet) in const [
      (
        'th',
        'การใช้งานบริการ',
        'ใช้แอปเพื่อโพสต์คอนเทนต์ที่คุณมีสิทธิ์เผยแพร่เท่านั้น'
      ),
      (
        'en',
        'Using the service',
        'Only use the app to post content you have the right to publish.'
      ),
    ]) {
      testWidgets('Terms shows bold headings and separate bullets in $code',
          (tester) async {
        await tester.pumpWidget(_app(
            LegalDocumentScreen(
              document: PostDeeLegalDocuments.termsOfService,
              footer: TextButton(
                key: const ValueKey('legal-footer'),
                onPressed: () {},
                child: const Text('Footer'),
              ),
            ),
            code));
        await tester.pumpAndSettle();

        final headingText = tester.widget<Text>(find.text(heading));
        expect(headingText.style!.fontSize, AppTheme.fontBody);
        expect(headingText.style!.fontWeight, FontWeight.w700);
        expect(
            find.ancestor(
                of: find.text(heading),
                matching: find.byWidgetPredicate((widget) =>
                    widget is Semantics && widget.properties.header == true)),
            findsOneWidget);
        // The bullet sentence is its own text, without the "- " marker.
        final bulletText = tester.widget<Text>(find.text(bullet));
        expect(bulletText.style!.fontSize, AppTheme.fontLabel);
        expect(bulletText.style!.color, AppTheme.textSecondary);
        expect(find.text('- $bullet'), findsNothing);
        final row =
            find.ancestor(of: find.text(bullet), matching: find.byType(Row));
        expect(find.descendant(of: row.first, matching: find.text('•')),
            findsOneWidget);
        // A heading sits further from the text above it than from its own
        // first line.
        final headingRect = tester.getRect(find.text(heading));
        final body = find.byType(LegalDocumentBody);
        final texts = tester
            .widgetList<Text>(
                find.descendant(of: body, matching: find.byType(Text)))
            .toList();
        final index = texts.indexOf(headingText);
        final before = tester.getRect(find.byWidget(texts[index - 1]));
        final after = tester.getRect(find.byWidget(texts[index + 1]));
        expect(headingRect.top - before.bottom,
            greaterThan(after.top - headingRect.bottom));

        final scroll = find.descendant(
            of: find.byType(LegalDocumentScreen),
            matching: find.byType(Scrollable));
        final position = tester.state<ScrollableState>(scroll).position;
        position.jumpTo(position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('legal-footer')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the website draws the body at 15 px', (tester) async {
      PostDeeLayout.debugIsWebOverride = true;
      addTearDown(() => PostDeeLayout.debugIsWebOverride = null);
      await tester.pumpWidget(_app(
          const LegalDocumentScreen(
              document: PostDeeLegalDocuments.termsOfService),
          'en'));
      await tester.pumpAndSettle();
      final bullet = tester.widget<Text>(find.text(
          'Only use the app to post content you have the right to publish.'));
      expect(bullet.style!.fontSize, AppTheme.fontBody);
      expect(tester.takeException(), isNull);
    });
  });
}
