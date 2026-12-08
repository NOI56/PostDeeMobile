import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/legal/japan_seller_notice.dart';
import 'package:postdee_mobile/features/profile/japan_seller_notice_visibility.dart';

/// The Japan seller notice (特定商取引法に基づく表記, owner 2026-12-03): the
/// link the paywall and Account show in every language, and the page the
/// website serves at /tokushoho.
void main() {
  Widget app(Locale locale, JapanSellerNoticeLauncher launch) {
    AppTheme.applyThemeMode(ThemeMode.light);
    return MaterialApp(
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light,
      home: Scaffold(
          body: Center(child: JapanSellerNoticeLink(launch: launch))),
    );
  }

  for (final (code, label) in const [
    ('th', 'ข้อมูลผู้ขายตามกฎหมายญี่ปุ่น'),
    ('en', 'Seller information (Japan)'),
    ('vi', 'Thông tin người bán (Nhật Bản)'),
    ('tl', 'Impormasyon ng nagbebenta (Japan)'),
    ('ja', '特定商取引法に基づく表記'),
  ]) {
    testWidgets('$code: the link opens the notice on the website',
        (tester) async {
      final opened = <Uri>[];
      await tester.pumpWidget(app(Locale(code), (uri) async {
        opened.add(uri);
        return true;
      }));
      await tester.tap(find.text(label));
      await tester.pump();
      expect(opened, [Uri.parse('https://postdee.app/tokushoho')]);
      expect(find.byType(SnackBar), findsNothing);
    });
  }

  testWidgets('says so when the page cannot open', (tester) async {
    await tester.pumpWidget(app(const Locale('ja'), (_) async => false));
    await tester.tap(find.text('特定商取引法に基づく表記'));
    await tester.pump();
    expect(find.text('ページを開けませんでした。もう一度お試しください。'), findsOneWidget);
  });

  test('the website ships the notice with the details the law asks for', () {
    expect(japanSellerNoticeUri.path, '/tokushoho');
    final page = File('web/tokushoho.html').readAsStringSync();
    expect(page, contains('<html lang="ja">'));
    for (final item in const [
      '特定商取引法に基づく表記',
      '販売事業者',
      'Engkarat Khanyai',
      '所在地',
      '電話番号',
      '請求があった場合には、遅滞なく電子メールにて開示いたします。',
      'postdee.support@gmail.com',
      '販売価格',
      '支払方法',
      '支払時期',
      'サービスの提供時期',
      '解約方法',
      '返品・返金',
    ]) {
      expect(page, contains(item), reason: item);
    }
    // Customer text names no outside provider (owner rule 2026-11-13).
    for (final name in const ['PostProxy', 'PostPeer', 'RevenueCat']) {
      expect(page, isNot(contains(name)), reason: name);
    }
  });

  test('Account lists the notice only in Japanese or for a +81 phone', () {
    expect(showsJapanSellerNotice(languageCode: 'ja'), isTrue);
    expect(
        showsJapanSellerNotice(
            languageCode: 'th', verifiedPhoneNumber: '+819012345678'),
        isTrue);
    expect(
        showsJapanSellerNotice(
            languageCode: 'en', verifiedPhoneNumber: '+66812345678'),
        isFalse);
    expect(showsJapanSellerNotice(languageCode: 'th'), isFalse);
    // Without Firebase (tests, mock sign-in) no phone is known.
    expect(signedInVerifiedPhoneNumber(), isNull);
  });
}
