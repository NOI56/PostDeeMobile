import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_localizations.dart';
import 'package:postdee_mobile/features/legal/legal_document_screen.dart';
import 'package:postdee_mobile/features/legal/postdee_legal_translations.dart';
import 'package:postdee_mobile/features/profile/edit_profile_screen.dart';
import 'package:postdee_mobile/features/profile/profile_draft_store.dart';
import 'package:postdee_mobile/features/shared/post_delivery_outcome.dart';
import 'package:postdee_mobile/features/shared/post_schedule_policy.dart';

void main() {
  test('new-language terms keep TikTok Direct conditional on PostDee availability', () {
    expect(postDeeLegalBody('Terms of service', 'vi'),
        contains('khi PostDee cho phép'));
    expect(postDeeLegalBody('Terms of service', 'tl'),
        contains('kung ginawang available ng PostDee'));
    for (final code in ['vi', 'tl']) {
      final body = postDeeLegalBody('Terms of service', code)!;
      for (final preserved in ['TikTok', 'Duet', 'Stitch', '10', '15', '30']) {
        expect(body, contains(preserved));
      }
    }
  });

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets(
        'edited profile survives all four locales on a small 2x screen ($theme)',
        (tester) async {
      tester.view.physicalSize = const Size(320, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final locale = ValueNotifier(const Locale('vi'));
      addTearDown(locale.dispose);
      await tester.pumpWidget(ValueListenableBuilder<Locale>(
        valueListenable: locale,
        builder: (context, value, _) => MaterialApp(
          locale: value,
          themeMode: theme,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const EditProfileScreen(
            initialDraft: ProfileDraft(
                displayName: 'Save draft', storeName: 'ร้านของฉัน Việt'),
            email: 'seller@example.com',
            emailVerified: true,
            // The website's editor, which has the store name field.
            showStoreName: true,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      final name = find.descendant(
          of: find.byKey(const ValueKey('edit-profile-display-name')),
          matching: find.byType(TextField));
      final shop = find.descendant(
          of: find.byKey(const ValueKey('edit-profile-store-name')),
          matching: find.byType(TextField));
      await tester.enterText(name, 'My edited name ภาษาไทย Việt');
      for (final code in ['tl', 'en', 'th', 'vi']) {
        locale.value = Locale(code);
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(name).controller!.text,
            'My edited name ภาษาไทย Việt');
        expect(
            tester.widget<TextField>(shop).controller!.text, 'ร้านของฉัน Việt');
        expect(tester.takeException(), isNull);
      }
    });
  }

  for (final code in ['vi', 'tl']) {
    for (final legal in [
      PostDeeLegalDocuments.privacyPolicy,
      PostDeeLegalDocuments.termsOfService
    ]) {
      testWidgets(
          '$code translates the legal draft while preserving its factual limits (${legal.englishTitle})',
          (tester) async {
        await tester.pumpWidget(MaterialApp(
          locale: Locale(code),
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: LegalDocumentScreen(document: legal),
        ));
        await tester.pumpAndSettle();
        final rendered = tester
            .widgetList<Text>(find.byType(Text))
            .map((widget) => widget.data ?? '')
            .join('\n');
        expect(rendered, contains('postdee.support@gmail.com'));
        expect(rendered, contains('18'));
        expect(rendered, contains('20'));
        expect(rendered, contains('ASEAN'));
        expect(rendered, contains('Google Play'));
        expect(rendered, isNot(contains('By using PostDee, you agree')));
        expect(rendered, isNot(contains('This short policy explains')));
        expect(RegExp(r'[\u0E00-\u0E7F]').hasMatch(rendered), isFalse);
        expect(rendered.length, greaterThan(4000));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
        '$code never replaces a supplied document merely because its title matches',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        locale: Locale(code),
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const LegalDocumentScreen(
            document: LegalDocument(
          title: 'Custom document',
          body: 'Original text',
          englishTitle: 'Privacy policy',
          englishBody: 'Merchant-supplied text: Save draft',
        )),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Merchant-supplied text: Save draft'), findsOneWidget);
    });

    testWidgets('$code localizes store controls without rewriting owner text',
        (tester) async {
      const merchantText = 'Save draft — cửa hàng của tôi';
      await tester.pumpWidget(MaterialApp(
        locale: Locale(code),
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(
            builder: (context) => Column(children: [
                  Text(linkInBioText(context, 'บันทึกร่าง', 'Save draft')),
                  Text(localizeLinkInBioMessage(
                      context, 'บันทึกร่างไม่สำเร็จ กรุณาลองใหม่')),
                  const Text(merchantText),
                ])),
      ));
      await tester.pumpAndSettle();
      expect(find.text(code == 'vi' ? 'Lưu bản nháp' : 'I-save ang draft'),
          findsOneWidget);
      expect(
          find.text(code == 'vi'
              ? 'Không thể lưu bản nháp. Vui lòng thử lại.'
              : 'Hindi ma-save ang draft. Subukan muli.'),
          findsOneWidget);
      expect(find.text(merchantText), findsOneWidget);
    });

    test('$code distinguishes live publishing from a platform draft', () {
      expect(postDeliveryOutcomeLabel('DRAFT', languageCode: code),
          code == 'vi' ? 'Đã gửi dạng nháp' : 'Ipinadalang draft');
      expect(postDeliveryOutcomeLabel('LIVE', languageCode: code),
          code == 'vi' ? 'Đã đăng' : 'Na-publish na');
      expect(
          getSchedulePaidPlanMessage(languageCode: code),
          code == 'vi'
              ? 'Cần gói trả phí (Starter trở lên) để lên lịch.'
              : 'Kailangan ng bayad na plan (Starter o mas mataas) para mag-iskedyul.');
    });
  }
}
