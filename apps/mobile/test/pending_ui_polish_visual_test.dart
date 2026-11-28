import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/calendar/calendar_screen.dart';
import 'package:postdee_mobile/features/home/home_activity_section.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:video_player/video_player.dart';

const _captureDirectory = String.fromEnvironment('POSTDEE_UI_CAPTURE_DIR');
const _captureKey = ValueKey('ui-polish-capture');
final _now = DateTime(2026, 11, 12, 15, 45);
bool _fontsLoaded = false;
const _plan = SubscriptionStatusResult(
  userId: 'visual-owner',
  plan: 'PRO',
  status: 'ACTIVE',
  remainingPostsThisMonth: 248,
  monthlyPostLimit: 250,
  addonPostUnits: 100,
  addonAiCaptions: 50,
  availablePostUnits: 348,
  canSchedule: true,
  canUseAiCaptions: true,
  canUseAnalytics: false,
);

class _StillThumbnailController extends VideoPlayerController {
  _StillThumbnailController() : super.asset('test-thumbnail.mp4');
  @override
  Future<void> initialize() async {
    value = const VideoPlayerValue(
        duration: Duration(seconds: 10),
        size: Size(1080, 1920),
        isInitialized: true);
  }

  @override
  Future<void> pause() async {}
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> seekTo(Duration position) async {}
}

Widget _app(Widget child, {required String language, required bool dark}) =>
    MaterialApp(
      locale: Locale(language),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate
      ],
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2), disableAnimations: true),
        child: RepaintBoundary(key: _captureKey, child: child!),
      ),
      home: Scaffold(body: child),
    );

Future<void> _capture(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull, reason: name);
  if (_captureDirectory.isEmpty) return;
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(_captureKey));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final directory =
          await Directory(_captureDirectory).create(recursive: true);
      await File('${directory.path}${Platform.pathSeparator}$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: 'visual-owner', idToken: 'test')));
  tearDown(() {
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.light);
  });
  for (final language in ['th', 'en']) {
    for (final dark in [false, true]) {
      final variant = '$language-${dark ? 'dark' : 'light'}-320-2x';
      testWidgets('Home and Calendar polish fits $variant', (tester) async {
        if (!_fontsLoaded) {
          await tester.runAsync(() async {
            final font = FontLoader('Anuphan');
            for (final weight in ['Regular', 'SemiBold', 'Bold']) {
              font.addFont(
                  rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
            }
            await font.load();
            await (FontLoader('MaterialIcons')
                  ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
                .load();
          });
          _fontsLoaded = true;
        }
        await tester.binding.setSurfaceSize(const Size(320, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
        Widget app(Widget child) => _app(child, language: language, dark: dark);

        await tester.pumpWidget(app(HomeScreen(
          loadSubscription: () async => _plan,
          loadRecentPosts: () async => [],
          loadDrafts: () async => [],
          loadClipGroups: () async => [],
          loadConnections: () async => [],
          loadScheduledPosts: () async => [],
          loadLinkProfile: () async => null,
          loadServiceStatus: () async => const [],
          onCreatePost: () async {},
          now: () => _now,
        )));
        await tester.pumpAndSettle();
        final credit = find.byKey(const ValueKey('home-plan-subtitle'));
        await tester.ensureVisible(credit);
        await tester.pumpAndSettle();
        expect(
            find.text(language == 'th'
                ? 'เหลือ 348 เครดิตโพสต์'
                : '348 post credits left'),
            findsOneWidget);
        expect(find.byKey(const ValueKey('home-addon-balance')), findsNothing);
        await _capture(tester, '$variant-home-credit');

        final draft = PublishDraft(
          version: publishDraftManifestVersion,
          id: 'blank-caption',
          ownerUserId: 'visual-owner',
          submissionRequestId: 'draft-request',
          createdAt: _now,
          updatedAt: DateTime(2026, 11, 12, 14, 20),
          videoPath: '/drafts/1000001914.mp4',
          videoName: '1000001914.mp4',
          videoSizeBytes: 100,
          caption: '',
          aiGuidance: '',
          watermarkEnabled: true,
          platformApiValues: const {'TIKTOK'},
        );
        await tester.pumpWidget(app(SingleChildScrollView(
          child: HomeActivitySection(
            loadDrafts: () async => [draft],
            loadClipGroups: () async => [],
            loadConnections: () async => [],
            loadScheduledPosts: () async => [],
            onCreatePost: () async {},
            onResumeDraft: (_) async {},
            createDraftThumbnailController: (_) => _StillThumbnailController(),
            now: () => _now,
          ),
        )));
        await tester.pumpAndSettle();
        expect(
            find.text(language == 'th'
                ? 'ฉบับร่าง วันนี้ 14:20'
                : 'Draft from today, 14:20'),
            findsOneWidget);
        expect(find.text('1000001914.mp4'), findsNothing);
        await _capture(tester, '$variant-home-draft');

        await tester.pumpWidget(app(CalendarScreen(
          now: () => _now,
          loadScheduledPosts: () async => [],
          loadSubscription: () async => _plan,
          onAddPostForDate: (_) {},
        )));
        await tester.pumpAndSettle();
        expect(
            find.descendant(
                of: find.byKey(const ValueKey('calendar-add-post')),
                matching: find.byType(OutlinedButton)),
            findsOneWidget);
        await _capture(tester, '$variant-calendar');
      });
    }
  }
}
