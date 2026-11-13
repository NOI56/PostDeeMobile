import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/features/billing/paywall_screen.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_localizations.dart';
import 'package:postdee_mobile/features/shared/growth_tool_detail_sheet.dart';

void main() {
  for (final code in ['vi', 'tl']) {
    testWidgets(
        '$code feature message boundaries preserve unrelated and near-match copy',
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
        home: Builder(builder: (context) {
          for (final message in [
            'Home',
            'Use merchant-text',
            'Save draft (shop text)',
            'Step merchant-text of 3',
            'View all — merchant text',
          ]) {
            expect(localizeLinkInBioMessage(context, message), message);
            expect(localizeGrowthToolMessage(context, message), message);
            expect(localizePaywallMessage(context, message), message);
          }
          expect(localizeLinkInBioMessage(context, 'ข้อมูลร้าน'),
              code == 'vi' ? 'Thông tin cửa hàng' : 'Impormasyon ng tindahan');
          expect(localizePaywallMessage(context, 'แพ็กเกจปัจจุบัน'),
              code == 'vi' ? 'Gói hiện tại' : 'Kasalukuyang plan');
          return const SizedBox();
        }),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
