import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/support/support_chat_screen.dart';

const _captureDirectory = String.fromEnvironment('POSTDEE_UI_CAPTURE_DIR', defaultValue: '');
const _captureKey = ValueKey('support-chat-media-visual-capture');

/// A wide, screenshot-like picture drawn in the test.
Future<Uint8List> _screenshotPicture() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(const Rect.fromLTWH(0, 0, 720, 1280), Paint()..color = const Color(0xFFF3F6F8));
  canvas.drawRect(const Rect.fromLTWH(0, 0, 720, 160), Paint()..color = const Color(0xFF0E9F6E));
  for (var row = 0; row < 6; row++) {
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(40, 220.0 + row * 170, 640, 130), const Radius.circular(24)),
        Paint()..color = row == 2 ? const Color(0xFFFFE1DC) : Colors.white);
  }
  final image = await recorder.endRecording().toImage(720, 1280);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  for (final dark in [false, true]) {
    testWidgets('support chat stickers, pictures and typing in ${dark ? 'dark narrow' : 'light'}', (tester) async {
      tester.view.physicalSize = dark ? const Size(320, 760) : const Size(400, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final previousTheme = AppTheme.isLightMode ? ThemeMode.light : ThemeMode.dark;
      addTearDown(() => AppTheme.applyThemeMode(previousTheme));
      AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
      late Uint8List picture;
      await tester.runAsync(() async {
        final fonts = FontLoader('Anuphan');
        for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
          fonts.addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
        }
        await fonts.load();
        await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
        picture = await _screenshotPicture();
      });
      final messages = [
        SupportMessageResult(id: 'm1', sender: 'MEMBER', body: 'โพสต์ลง TikTok ไม่ขึ้นครับ ดูหน้าจอนี้ได้ไหม',
            createdAt: DateTime(2026, 12, 3, 9, 12)),
        SupportMessageResult(id: 'm2', sender: 'MEMBER', body: '', kind: 'IMAGE',
            image: const SupportImageResult(id: 'p1', width: 720, height: 1280), createdAt: DateTime(2026, 12, 3, 9, 12)),
        SupportMessageResult(id: 'm3', sender: 'MEMBER', body: '', kind: 'STICKER', stickerId: 'question',
            createdAt: DateTime(2026, 12, 3, 9, 13)),
        SupportMessageResult(id: 'm4', sender: 'TEAM', body: 'ได้รับรูปแล้วครับ กำลังตรวจให้นะครับ',
            createdAt: DateTime(2026, 12, 3, 9, 20)),
        SupportMessageResult(id: 'm5', sender: 'MEMBER', body: '', kind: 'IMAGE',
            image: const SupportImageResult(id: 'old', width: 10, height: 10, expired: true), createdAt: DateTime(2026, 12, 3, 9, 21)),
        SupportMessageResult(id: 'm6', sender: 'MEMBER', body: '', kind: 'STICKER', stickerId: 'thanks',
            createdAt: DateTime(2026, 12, 3, 9, 22)),
      ];
      await tester.pumpWidget(RepaintBoundary(
        key: _captureKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: dark ? AppTheme.dark : AppTheme.light,
          locale: const Locale('th'),
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: SupportChatScreen(
            now: () => DateTime(2026, 12, 3, 15),
            loadChat: ({String? after}) async =>
                SupportChatResult(messages: after == null ? messages : const [], cursor: '6', teamTyping: true),
            sendMessage: ({required String id, required String body}) async => throw StateError('not sent'),
            loadImage: (id) async => picture,
            sendTyping: () async {},
            loadServiceStatus: () async => const [],
          ),
        ),
      ));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      }
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('support-team-typing')), findsOneWidget);
      final list = find.byKey(const ValueKey('support-chat-list'));
      await tester.drag(list, const Offset(0, 2000));
      await tester.pump(const Duration(milliseconds: 100));
      if (_captureDirectory.isEmpty) return;
      for (final (name, offset) in [('top', 0.0), ('bottom', -4000.0), ('stickers', 0.0)]) {
        if (offset != 0) await tester.drag(list, Offset(0, offset));
        if (name == 'stickers') {
          await tester.tap(find.byKey(const ValueKey('support-chat-sticker')));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(find.byKey(const ValueKey('support-sticker-close')), findsOneWidget);
        }
        await tester.pump(const Duration(milliseconds: 300));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
        await tester.pump(const Duration(milliseconds: 100));
        final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_captureKey));
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          await Directory(_captureDirectory).create(recursive: true);
          await File('$_captureDirectory/support-chat-media-${dark ? 'dark' : 'light'}-$name.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
        });
      }
    });
  }
}
