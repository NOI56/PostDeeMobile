// Renders the "choose your account type" sheets that open before the
// Instagram and Facebook connection pages (owner pick 2026-12-16), in the
// seven scenes of the approved mockups, so the shipped sheets can be
// compared with them. Writes PNGs only when POSTDEE_UI_CAPTURE_DIR is set;
// otherwise it only checks that each scene draws without an error.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connect_account_type_sheet.dart';
import 'package:postdee_mobile/features/platforms/instagram_pro_account_guide.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/shared/postdee_sheet.dart';

const _directory = String.fromEnvironment('POSTDEE_UI_CAPTURE_DIR');
const _captureKey = ValueKey('type-picker-capture');

Finder _key(String value) => find.byKey(ValueKey(value));

class _Host {
  BuildContext? context;
}

Widget _app(_Host host, {bool dark = false}) {
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  return RepaintBoundary(
    key: _captureKey,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('th'),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: dark ? AppTheme.dark : AppTheme.light,
      home: Builder(builder: (context) {
        host.context = context;
        return Scaffold(
          body: DecoratedBox(
            decoration: AppTheme.screenBackground,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AppTheme.spaceLg),
                child: Align(
                  alignment: AlignmentDirectional.topStart,
                  child: Text('เชื่อมต่อช่องทาง', style: AppTheme.screenTitle),
                ),
              ),
            ),
          ),
        );
      }),
    ),
  );
}

Future<void> _fonts(WidgetTester tester) => tester.runAsync(() async {
      final anuphan = FontLoader('Anuphan');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        anuphan.addFont(
            rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
      }
      await anuphan.load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });

Future<void> _images(WidgetTester tester, BuildContext context) =>
    tester.runAsync(() async {
      for (final path in [
        'assets/images/platforms/instagram_reels.png',
        'assets/images/platforms/facebook_reels.png',
      ]) {
        await precacheImage(AssetImage(path), context);
      }
    });

Future<void> _capture(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  if (_directory.isEmpty) return;
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(_captureKey));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final output = Directory(_directory);
      await output.create(recursive: true);
      await File('${output.path}/$name.png')
          .writeAsBytes(data!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

Future<void> _render(
  WidgetTester tester,
  String name,
  Widget sheet, {
  bool dark = false,
  Future<void> Function()? then,
}) async {
  tester.view.physicalSize = const Size(393, 960);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await _fonts(tester);
  final host = _Host();
  await tester.pumpWidget(_app(host, dark: dark));
  await _images(tester, host.context!);
  showPostDeeSheet<void>(context: host.context!, builder: (_) => sheet).ignore();
  await tester.pumpAndSettle();
  if (then != null) {
    await then();
    await tester.pumpAndSettle();
  }
  await _capture(tester, name);
}

// The mockups showed Instagram with its Facebook route on.
const _instagram = ConnectAccountTypeSheet(
    platform: SocialPlatform.instagramReels, offersFacebookLogin: true);
const _facebook = ConnectAccountTypeSheet(platform: SocialPlatform.facebookReels);

void main() {
  testWidgets('Instagram picker', (tester) async {
    await _render(tester, '1-instagram-picker', _instagram);
  });

  testWidgets('Instagram picker with details', (tester) async {
    await _render(tester, '2-instagram-picker-details', _instagram,
        then: () => tester.tap(_key('connect-account-type-details')));
  });

  testWidgets('Instagram personal account steps', (tester) async {
    await _render(
        tester,
        '3-instagram-personal-steps',
        const InstagramProAccountGuide(
            initialPage: InstagramProAccountGuidePage.steps));
    expect(_key('instagram-pro-guide-steps'), findsOneWidget);
  });

  testWidgets('Facebook picker', (tester) async {
    await _render(tester, '4-facebook-picker', _facebook);
  });

  testWidgets('Facebook picker with details', (tester) async {
    await _render(tester, '5-facebook-picker-details', _facebook,
        then: () => tester.tap(_key('connect-account-type-details')));
  });

  testWidgets('Facebook profile or group', (tester) async {
    await _render(tester, '6-facebook-profile-or-group', _facebook,
        then: () => tester.tap(_key('connect-account-type-profile')));
    expect(_key('connect-account-type-page-only'), findsOneWidget);
  });

  testWidgets('Instagram picker dark', (tester) async {
    await _render(tester, '7-instagram-picker-dark', _instagram, dark: true);
  });
}
